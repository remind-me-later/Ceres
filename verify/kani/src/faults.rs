//! The planted faults, `faults/*.patch`: each names a harness that must
//! fail with it applied, and is recorded as caught or missed.
//!
//! A fault caught stays caught while its patch and its harness's program
//! are unchanged (`Fault::key`), as a verdict holds while its program is.
//! The others run side by side, each in a worktree of its own beside the
//! proofs' (`trees`), as a patch changes the sources its harness is
//! compiled from.

use {
    crate::{
        Config,
        batch::{self, Job},
        budget, code, estimated, hash16,
        records::{
            PEAK, PROGRAM, Recorded, SECONDS, SOLVER, SOURCES, Table, VERDICT, field, peak_of,
            record,
        },
        run,
    },
    anyhow::{Context, Result},
    std::{
        collections::HashMap,
        path::{Path, PathBuf},
        process::{ExitCode, Stdio},
    },
};

/// A planted fault: its patch and the harness it names.
struct Fault {
    /// `fault/NAME`, as `results.tsv` has it.
    name: String,
    patch: PathBuf,
    /// The patch's hash.
    hash: String,
    /// The harness's bare name, as the patch gives it, and its path, if one
    /// harness has it.
    says: String,
    harness: Option<String>,
}

impl Fault {
    fn read(patch: PathBuf, harnesses: &[String]) -> Result<Self> {
        let text = std::fs::read_to_string(&patch)
            .with_context(|| format!("reading {}", patch.display()))?;
        // The harness the patch names, exactly (others' names may contain it).
        let says = text
            .lines()
            .find_map(|l| l.strip_prefix("# harness: "))
            .unwrap_or_default()
            .to_owned();
        let mut named = harnesses
            .iter()
            .filter(|n| n.rsplit("::").next() == Some(says.as_str()));
        let harness = match (named.next(), named.next()) {
            (Some(one), None) => Some(one.clone()),
            _ => None,
        };
        let stem = patch.file_stem().unwrap_or_default().to_string_lossy();
        Ok(Self {
            name: format!("fault/{stem}"),
            hash: hash16(text.as_bytes()),
            says,
            harness,
            patch,
        })
    }

    /// What the fault's verdict holds for: its harness's program, without
    /// the fault, and its patch.
    fn key(&self, program: &str) -> String {
        format!("{program}+{}", self.hash)
    }
}

/// Whether a fault's row holds: caught, on the same `key`, or, recorded
/// before the rows had one, on the same sources.
fn holds(row: Option<&[String]>, key: &str, sources: &str) -> bool {
    row.is_some_and(|row| {
        field(row, VERDICT) == "caught"
            && (field(row, PROGRAM) == key
                || field(row, PROGRAM) == "-" && field(row, SOURCES) == sources)
    })
}

/// The program of each harness the faults name: as `results.tsv` has it if
/// the harness was run on these sources, else as the worktree compiles it.
fn programs(
    config: &Config,
    faults: &[Fault],
    results: &Table,
    sources: &str,
) -> Result<HashMap<String, String>> {
    let recorded = |name: &String| {
        results
            .row_of(name)
            .filter(|row| field(row, SOURCES) == sources && field(row, PROGRAM) != "-")
            .map(|row| (name.clone(), field(row, PROGRAM).to_owned()))
    };
    let known: Option<HashMap<_, _>> = faults
        .iter()
        .filter_map(|f| f.harness.as_ref())
        .map(recorded)
        .collect();
    match known {
        Some(known) => Ok(known),
        None => Ok(run::program_hashes(config)?.hash),
    }
}

/// `kani.sh faults [--due] [NAME]`: the faults whose names contain `NAME`
/// that are due (no longer held by their last run), run and recorded, or
/// only listed. Fails if one is missed or stale, or listed.
pub fn command(config: &Config, args: &[String]) -> Result<ExitCode> {
    let due_only = args.iter().any(|a| a == "--due");
    let wanted = args
        .iter()
        .find(|a| *a != "--due")
        .map_or("", String::as_str);
    run::need_cap(config)?;
    run::sync(config)?;
    let sources = config.sources_hash(&config.wt)?;
    let (mut results, _) = config.load()?;
    let harnesses = config.harnesses()?;
    let mut faults = Vec::new();
    for patch in config.patches()? {
        let fault = Fault::read(patch, &harnesses)?;
        if fault.name.contains(wanted) {
            faults.push(fault);
        }
    }
    let programs = programs(config, &faults, &results, &sources)?;

    let mut failed = false;
    let mut due = Vec::new();
    for fault in &faults {
        let name = &fault.name;
        let Some(program) = fault.harness.as_ref().and_then(|h| programs.get(h)) else {
            println!("stale {name} (not one harness {})", fault.says);
            failed = true;
            continue;
        };
        // A patch that no longer applies is reported, and the rest run.
        if !applies(config, &fault.patch)? {
            println!("stale {name} (the patch does not apply: carry it over)");
            failed = true;
            continue;
        }
        let key = fault.key(program);
        let row = results.row_of(name).map(<[String]>::to_vec);
        match row {
            Some(row) if holds(Some(&row), &key, &sources) => {
                println!("caught {name} (recorded)");
                record(
                    &mut results,
                    name,
                    &Recorded {
                        sources: &sources,
                        verdict: "caught",
                        seconds: field(&row, SECONDS),
                        solver: field(&row, SOLVER),
                        program: &key,
                        peak: field(&row, PEAK),
                    },
                );
            }
            _ => due.push((fault, key)),
        }
    }
    if due_only {
        for (fault, _) in &due {
            println!("due {} ({})", fault.name, fault.says);
        }
        return Ok(code(failed || !due.is_empty()));
    }
    results.save()?;
    failed |= run_due(config, &sources, &due, &mut results)?;
    Ok(code(failed))
}

/// Whether `patch` applies to the worktree's sources.
fn applies(config: &Config, patch: &Path) -> Result<bool> {
    Ok(config
        .command("git")
        .arg("-C")
        .arg(&config.wt)
        .args(["apply", "--check"])
        .arg(patch)
        .stderr(Stdio::null())
        .status()
        .context("running git apply")?
        .success())
}

/// Runs the faults `due`, the longest first, and records them; whether one
/// was missed. One left without a verdict (its solver past the cap, which
/// stops every run beside it) runs again alone, with the proofs' solver.
fn run_due(
    config: &Config,
    sources: &str,
    due: &[(&Fault, String)],
    results: &mut Table,
) -> Result<bool> {
    let mut jobs: Vec<Job> = due
        .iter()
        .filter_map(|(fault, _)| {
            let harness = fault.harness.clone()?;
            let (solver, mib) = solver_and_memory(config, results, &fault.name, &harness);
            Some(Job {
                key: fault.name.replace('/', "-"),
                harness,
                mib,
                solver,
                patch: Some(fault.patch.clone()),
            })
        })
        .collect();
    let seconds = |job: &Job| -> f64 {
        let row = results.row_of(&job.harness);
        row.map_or(999_999.0, |row| field(row, SECONDS).parse().unwrap_or(0.0))
    };
    jobs.sort_by(|a, b| seconds(b).total_cmp(&seconds(a)));
    let trees = trees(config, config.jobs.min(jobs.len()))?;
    let mut ran = batch::run_jobs(config, &jobs, config.jobs, "-faults", &trees)?;
    let again: Vec<Job> = jobs
        .into_iter()
        .filter(|job| ran.get(&job.key).is_none_or(Vec::is_empty))
        .collect();
    for mut job in again {
        println!("{}: no verdict with {}, again alone", job.key, job.solver);
        job.solver.clone_from(&config.solver);
        // The cap's kill can leave a patch applied: the tree is synced anew,
        // once the processes it stopped are gone.
        run::sync(config)?;
        let trees = self::trees(config, 1)?;
        ran.extend(batch::run_jobs(config, &[job], 1, "-faults-again", &trees)?);
    }

    let mut missed = false;
    for (fault, key) in due {
        let one = ran
            .get(&fault.name.replace('/', "-"))
            .and_then(|r| r.first());
        let verdict = one.map_or("no verdict", |r| r.verdict.as_str());
        let outcome = if verdict == "fail" {
            "caught"
        } else {
            "missed"
        };
        missed |= outcome == "missed";
        let seconds = one.map_or("0", |r| r.seconds.as_str());
        let solver = one
            .and_then(|r| r.solver.as_deref())
            .unwrap_or(&config.solver);
        let measure = one.and_then(|r| r.measure);
        // Kani's verification time, the solver's nearly all, and the most
        // memory, as a harness's verdict has them; the wall time, the
        // compile's included, goes to the output.
        record(
            results,
            &fault.name,
            &Recorded {
                sources,
                verdict: outcome,
                seconds,
                solver,
                program: key,
                peak: &measure.map_or_else(String::new, |m| m.peak_mib.to_string()),
            },
        );
        let took = measure.map_or_else(
            || format!("{seconds}s"),
            |m| format!("{seconds}s verifying of {}s, {} MiB", m.wall, m.peak_mib),
        );
        println!(
            "{outcome} {} ({}: {verdict}; {solver}, {took})",
            fault.name, fault.says
        );
    }
    results.save()?;
    Ok(missed)
}

/// The solver a fault's run takes, and its likely memory in MiB: `CaDiCaL`,
/// whose incremental solving finds the failure and satisfies the covers
/// after it cheaply (one fault, 627 s with Kissat, 235 s with it), unless
/// `KANI_SOLVER` names one, the harness has no measured peak (one `CaDiCaL`
/// took past the cap in 49 s), or it would pass the cap at the half again
/// more memory it takes (1.4 times Kissat's on that fault). The memory is
/// the fault's own last peak with that solver, if it has one. A fault's
/// verdict does not depend on the solver.
fn solver_and_memory(
    config: &Config,
    results: &Table,
    fault: &str,
    harness: &str,
) -> (String, u64) {
    let cap = budget::mib_of(&config.memory);
    let measured = results.row_of(harness).and_then(peak_of).is_some();
    let mib = estimated(results, vec![harness.to_owned()])[0].1;
    let more = mib + mib / 2;
    let own = |solver: &str| {
        let row = results
            .row_of(fault)
            .filter(|row| field(row, SOLVER) == solver)?;
        Some(budget::estimate(Some(peak_of(row)?), false))
    };
    if std::env::var_os("KANI_SOLVER").is_none() && measured && cap.is_none_or(|cap| more <= cap) {
        ("cadical".to_owned(), own("cadical").unwrap_or(more))
    } else {
        (config.solver.clone(), own(&config.solver).unwrap_or(mib))
    }
}

/// `n` worktrees at these sources, for the faults' patches: beside the
/// proofs' worktree, made on first use and kept, as each has a build.
fn trees(config: &Config, n: usize) -> Result<Vec<PathBuf>> {
    let mut beside = config.wt.clone().into_os_string();
    beside.push("-faults");
    let trees: Vec<PathBuf> = (1..=n)
        .map(|i| Path::new(&beside).join(i.to_string()))
        .collect();
    for tree in &trees {
        run::sync_tree(config, tree)?;
    }
    Ok(trees)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn row(verdict: &str, sources: &str, program: &str) -> Vec<String> {
        ["fault/x", sources, verdict, "1", "cadical", program, "-"]
            .map(str::to_owned)
            .to_vec()
    }

    #[test]
    fn a_fault_holds_while_its_program_and_patch_do() {
        let holds = |row: Vec<String>| holds(Some(&row), "p+q", "s");
        assert!(holds(row("caught", "s", "p+q")));
        // The sources may change where the program and the patch do not.
        assert!(holds(row("caught", "old", "p+q")));
        assert!(!holds(row("caught", "s", "p+other")));
        assert!(!holds(row("caught", "s", "other+q")));
        assert!(!holds(row("missed", "s", "p+q")));
        // Recorded without a key: while the sources are the same.
        assert!(holds(row("caught", "s", "-")));
        assert!(!holds(row("caught", "old", "-")));
        assert!(!super::holds(None, "p+q", "s"));
    }
}
