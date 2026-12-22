//! Kani's proofs of ceres-core, run and recorded (`verify/kani/kani.sh`
//! runs this; `kani.sh help` lists its commands).
//!
//! A harness's verdict holds for the sources it was run on. `results.tsv`
//! keeps, per harness, the hash of those sources with the verdict, the time
//! and the solver, so that a rerun takes only what is not verified yet, and
//! a verdict can be traced to what it was about.
//!
//! The runs go in a second worktree (`KANI_WORKTREE`, made on first use), a
//! snapshot of this one with its uncommitted changes, so that the sources
//! here can change while a run is going: Kani compiles each harness from
//! the sources it finds.
//!
//! The sources a verdict is about: ceres-core's and ceres-netlist's `src/`
//! (every file git knows or would add) and manifests, and the workspace's
//! `Cargo.toml` and `Cargo.lock`. That is everything a harness could reach,
//! so any change there makes every verdict stale; the crates' tests and
//! examples are outside it. The hash is of what the compiler reads of them
//! (`canon`): the Rust files' tokens but comments and docs, the manifests'
//! values, and of `Cargo.lock` the two crates' packages and their
//! dependencies'. A comment, a doc, the layout (rustfmt's, where it moves no
//! token), a manifest's formatting or another crate's dependency leaves the
//! verdicts verified.
//!
//! A stale verdict can still hold: the change may not reach its harness.
//! `run` first compiles every harness (`cargo kani --only-codegen`) and
//! hashes each one's goto program in a canonical form (`program`), with its
//! attributes and Kani's, CBMC's and the solver's versions
//! (`run::program_hashes`); a harness whose last verdict passed on a program
//! of the same hash keeps it for these sources without running. The
//! program's hash is the verdict's last field. Each planted fault changes
//! its harness's program; a comment, or code a harness does not reach, does
//! not. `rerun` always runs.
//!
//! A verdict says nothing of a relation no state satisfies: every harness
//! would pass. The covers (`kani::cover!`) say which states the relation
//! has: `covers.tsv` keeps, per harness and program, each cover's status,
//! from the harness's results (`--output-into-files`; `covers`). A cover is
//! one of a function's, by its description; the helpers that hold them are
//! shared, and each harness takes some of their states. Every cover has to
//! be satisfied by a harness verified on these sources that has it, and
//! every harness that has covers has to satisfy one of them: else `run`
//! records it as vacuous, not as passed. A harness keeps its verdict only
//! with its covers recorded for its program (goto-instrument's
//! `--show-properties` lists those it has).
//!
//! A run is one `cargo kani` per harness, the longest first (by their last
//! seconds), without Kani's reachability checks unless `KANI_REACH_CHECKS`
//! is 1, at most `KANI_JOBS` at a time, each started when what it is likely
//! to take (the most it took last, with a margin: `results.tsv`'s last
//! field) fits the cap beside those running, under a memory cap they share, in a
//! systemd-run scope (`KANI_MEMORY`; no swap; without systemd-run nothing
//! runs, but with `KANI_MEMORY=none`), on `KANI_CORES` if given (taskset's
//! list), with `KANI_SOLVER` (Kissat, kissat-unsat). The CPU's harnesses
//! against the netlist's core (`SOLO`) run after the others,
//! `KANI_SOLO_JOBS` at a time. Unset, the three come from the memory
//! available as the run starts (`budget`), and the run says what it took. Without Kani's concrete playback: it
//! multiplies a harness's memory, and only a failing harness needs it, for
//! its counterexample:
//!
//! ```text
//! cargo kani -p ceres-core --harness NAME --exact \
//!     -Z concrete-playback --concrete-playback=print
//! ```

mod batch;
mod budget;
mod canon;
mod covers;
mod figures;
mod harnesses;
mod program;
mod records;
mod run;

use {
    anyhow::{Context, Result, bail},
    records::{
        COVERS_HEADER, PEAK, PROGRAM, RESULTS_HEADER, Recorded, SECONDS, SOLVER, State, Table,
        VERDICT, field, peak_of, peak_to_record, record, record_covers,
    },
    sha2::{Digest, Sha256},
    std::{
        collections::BTreeSet,
        ffi::{OsStr, OsString},
        fmt::Write as _,
        io::Write as _,
        path::{Path, PathBuf},
        process::{Command, ExitCode},
    },
};

const USAGE: &str = "\
Kani's proofs of ceres-core, run and recorded.

  kani.sh list            the harnesses, by their full names
  kani.sh status          each harness: verified on these sources, stale
                          (verified on others) or never run, and the
                          covers none of them satisfies; exits 1 unless
                          all are verified and covered
  kani.sh run [NAME...]   run the harnesses that are not verified on these
                          sources (those whose names contain a NAME, if
                          given), but those whose program is unchanged,
                          and record their verdicts and covers; exits 1 if
                          one fails or a cover is not satisfied
  kani.sh rerun NAME...   run those harnesses again, verified or not
                          (run, rerun and rekey drop the verdicts of
                          harnesses and faults there are no longer)
  kani.sh faults [NAME]   the planted faults, faults/*.patch: each
                          names a harness that must fail with it applied,
                          and is recorded as caught or missed; exits 1 if
                          one is missed or no longer applies
  kani.sh sync            bring the proofs' worktree to this one
  kani.sh rekey           after a change to the programs' canonical form
                          (src/program.rs): each harness verified on these
                          sources takes its program's hash in the new form
                          (the program it ran on), its covers with it; runs
                          nothing (after a change to the sources' form,
                          src/canon.rs, `run` keeps the verdicts whose
                          program is unchanged)
  kani.sh programs        compile the harnesses in the worktree and print
                          each one's program hash and how many covers its
                          program has; runs nothing
  kani.sh canon           the sources' canonical form, which their hash is of
  kani.sh times [NAME...] the last runs' seconds and memory, added up for the
                          harnesses whose names contain each NAME, or by
                          module
  kani.sh log FILE...     each harness's log summed up: the verdict, the
                          solver's calls, what failed, and the loops with
                          the most unrolled inside them
  kani.sh budget          what a run would take of this machine now: its
                          memory cap and harnesses at a time, from the
                          memory available (or the variables below)

The environment: KANI_WORKTREE, KANI_JOBS, KANI_SOLO_JOBS, KANI_MEMORY,
KANI_CORES, KANI_SOLVER, KANI_REACH_CHECKS, KANI_PRELOAD, KANI_HOME,
KANI_GOTO_INSTRUMENT (see verify/kani/src/main.rs).
";

/// The CPU's harnesses against the netlist's core, which run after the
/// others, fewer at a time.
const SOLO: &str = "netlist_sm83_";
/// What the worktree takes of this one, and what a verdict's hash covers.
const SOURCES: &[&str] = &["ceres-core", "ceres-netlist", "Cargo.toml", "Cargo.lock"];
const HASHED: &[&str] = &[
    "ceres-core/src",
    "ceres-core/Cargo.toml",
    "ceres-netlist/src",
    "ceres-netlist/Cargo.toml",
    "Cargo.toml",
    "Cargo.lock",
];
/// The crates whose packages of `Cargo.lock` the hash takes.
const CRATES: &[&str] = &["ceres-core", "ceres-netlist"];

/// Where things are, and the runs' settings, from the environment.
pub struct Config {
    /// This directory (verify/kani) and the repository's.
    pub kani: PathBuf,
    pub root: PathBuf,
    /// The proofs' worktree, and the runs' logs in it.
    pub wt: PathBuf,
    pub logs: PathBuf,
    /// The harnesses at a time (0: no budget, set them).
    pub jobs: usize,
    pub solo_jobs: usize,
    /// The memory cap (systemd-run's MemoryMax), or `none` (empty: no budget).
    pub memory: String,
    /// The machine's budget, where the settings come from it.
    pub budget: Option<budget::Budget>,
    /// Where Kani installs CBMC and its toolchain (KANI_HOME, ~/.kani).
    pub kani_home: PathBuf,
    /// CBMC's SAT solver: Kissat for unsatisfiable formulas (kissat-unsat,
    /// an external solver from here), or KANI_SOLVER (cadical, kissat, ...,
    /// as Kani's `--solver` takes it).
    pub solver: String,
    /// Kani's reachability checks of each assertion, off unless
    /// KANI_REACH_CHECKS is 1: CBMC finds a trace for each one reached,
    /// which took most of a short harness's time and memory, and the covers
    /// (with their own checks) are what tells a harness holds of some state.
    pub reach: bool,
    pub cores: Option<String>,
    pub goto_instrument: Option<PathBuf>,
    /// A library each harness's processes load first (`LD_PRELOAD`), from
    /// KANI_PRELOAD: the dev shell's jemalloc, with which CBMC took a sixth
    /// less time and a tenth less memory than with glibc's allocator.
    pub preload: Option<PathBuf>,
    /// The tools' PATH: this directory's first (kissat-unsat).
    pub path: OsString,
}

fn env_or(name: &str, default: &str) -> String {
    std::env::var(name)
        .ok()
        .filter(|v| !v.is_empty())
        .unwrap_or_else(|| default.to_owned())
}

fn env_count(name: &str, default: usize) -> Result<usize> {
    match std::env::var(name) {
        Ok(v) if !v.is_empty() => v.parse().with_context(|| format!("{name} is no count")),
        _ => Ok(default),
    }
}

impl Config {
    fn from_env() -> Result<Self> {
        let kani = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let root = kani
            .parent()
            .and_then(Path::parent)
            .context("the repository of verify/kani")?
            .to_owned();
        let wt = std::env::var_os("KANI_WORKTREE")
            .filter(|v| !v.is_empty())
            .map_or_else(
                || {
                    let mut wt = root.clone().into_os_string();
                    wt.push("-kani");
                    PathBuf::from(wt)
                },
                PathBuf::from,
            );
        let home = std::env::var_os("HOME").map_or_else(PathBuf::new, PathBuf::from);
        let mut path = kani.clone().into_os_string();
        if let Some(rest) = std::env::var_os("PATH") {
            path.push(":");
            path.push(rest);
        }
        let cores = std::env::var("KANI_CORES").ok().filter(|v| !v.is_empty());
        let budget = budget::machine(cores.as_deref().and_then(budget::count_cores)).ok();
        let preload = std::env::var_os("KANI_PRELOAD")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from);
        if let Some(p) = preload.as_ref().filter(|p| !p.is_file()) {
            bail!("KANI_PRELOAD names no file: {}", p.display());
        }
        let (jobs, solo_jobs, memory) = budget.as_ref().map_or((0, 0, String::new()), |b| {
            (b.jobs, b.solo_jobs, budget::max(b.cap))
        });
        Ok(Self {
            logs: wt.join("target/kani-logs"),
            wt,
            jobs: env_count("KANI_JOBS", jobs)?,
            solo_jobs: env_count("KANI_SOLO_JOBS", solo_jobs)?,
            memory: env_or("KANI_MEMORY", &memory),
            budget,
            kani_home: std::env::var_os("KANI_HOME")
                .filter(|v| !v.is_empty())
                .map_or_else(|| home.join(".kani"), PathBuf::from),
            solver: env_or("KANI_SOLVER", "bin=kissat-unsat"),
            reach: std::env::var("KANI_REACH_CHECKS").is_ok_and(|v| v == "1"),
            cores,
            goto_instrument: std::env::var_os("KANI_GOTO_INSTRUMENT")
                .filter(|v| !v.is_empty())
                .map(PathBuf::from),
            preload,
            path,
            kani,
            root,
        })
    }

    fn results(&self) -> PathBuf {
        self.kani.join("results.tsv")
    }

    fn covers(&self) -> PathBuf {
        self.kani.join("covers.tsv")
    }

    /// Kani's flags for both its codegen and its runs: no reachability
    /// checks (but with KANI_REACH_CHECKS), and stubbing (`#[kani::stub]`,
    /// for the harnesses that replace what they must not reach with stubs
    /// that fail if reached; a harness without stubs compiles to the same
    /// program).
    fn flags(&self) -> Vec<&'static str> {
        let mut flags = Vec::new();
        if !self.reach {
            flags.push("--no-assertion-reach-checks");
        }
        flags.extend(["-Z", "stubbing"]);
        flags
    }

    /// The checks' setting, as a program's hash takes it.
    const fn checks(&self) -> &'static str {
        if self.reach {
            "reach-checks"
        } else {
            "no-reach-checks"
        }
    }

    /// A program, on the tools' PATH.
    fn command(&self, program: impl AsRef<OsStr>) -> Command {
        let mut command = Command::new(program);
        command.env("PATH", &self.path);
        command
    }

    /// `args` under the memory cap: in a systemd-run scope, no swap.
    fn capped(&self, args: &[OsString]) -> Command {
        if self.memory == "none" {
            let mut command = self.command(&args[0]);
            command.args(&args[1..]);
            command
        } else {
            let mut command = self.command("systemd-run");
            command
                .args(["--user", "--scope", "-q", "-p"])
                .arg(format!("MemoryMax={}", self.memory))
                .args(["-p", "MemorySwapMax=0"])
                .args(args);
            command
        }
    }

    /// The harnesses of ceres-core.
    fn harnesses(&self) -> Result<Vec<String>> {
        harnesses::find(&self.root.join("ceres-core/src"))
    }

    /// The canonical form of the sources, as the tree at `tree` has them.
    fn canonical(&self, tree: &Path) -> Result<Vec<u8>> {
        let mut args = vec![
            OsString::from("ls-files"),
            "-co".into(),
            "--exclude-standard".into(),
        ];
        args.extend(["-z".into(), "--".into()]);
        args.extend(HASHED.iter().map(OsString::from));
        let out = self
            .command("git")
            .arg("-C")
            .arg(tree)
            .args(&args)
            .output()
            .context("running git ls-files")?;
        if !out.status.success() {
            bail!("git ls-files failed in {}", tree.display());
        }
        let mut paths: Vec<String> = String::from_utf8(out.stdout)
            .context("the sources' paths")?
            .split('\0')
            .filter(|p| !p.is_empty())
            .map(str::to_owned)
            .collect();
        paths.sort_unstable();
        let crates: Vec<String> = CRATES.iter().map(|&c| c.to_owned()).collect();
        canon::form(tree, &paths, &crates)
            .with_context(|| format!("no canonical form of the sources in {}", tree.display()))
    }

    /// The hash of the sources, as the tree at `tree` has them.
    fn sources_hash(&self, tree: &Path) -> Result<String> {
        Ok(hash16(&self.canonical(tree)?))
    }

    fn load(&self) -> Result<(Table, Table)> {
        Ok((
            Table::load(&self.results(), RESULTS_HEADER)?,
            Table::load(&self.covers(), COVERS_HEADER)?,
        ))
    }

    /// The planted faults, `faults/*.patch`, in their names' order.
    fn patches(&self) -> Result<Vec<PathBuf>> {
        let mut patches: Vec<PathBuf> = std::fs::read_dir(self.kani.join("faults"))?
            .filter_map(|e| e.ok().map(|e| e.path()))
            .filter(|p| p.extension().is_some_and(|e| e == "patch") && p.is_file())
            .collect();
        patches.sort();
        Ok(patches)
    }
}

/// The first 16 hex digits of the SHA-256 of `bytes`.
#[must_use]
pub fn hash16(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    let mut hex = String::with_capacity(16);
    for b in &digest[..8] {
        let _ = write!(hex, "{b:02x}");
    }
    hex
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match dispatch(&args) {
        Ok(code) => code,
        Err(e) => {
            eprintln!("kani.sh: {e:#}");
            ExitCode::FAILURE
        }
    }
}

fn dispatch(args: &[String]) -> Result<ExitCode> {
    let config = Config::from_env()?;
    let rest = args.get(1..).unwrap_or_default();
    if matches!(
        args.first().map(String::as_str),
        Some("run" | "rerun" | "faults" | "batch")
    ) {
        recording_solver(&config.solver)?;
    }
    match args.first().map(String::as_str) {
        Some("list") => {
            for name in config.harnesses()? {
                println!("{name}");
            }
            Ok(ExitCode::SUCCESS)
        }
        Some("status") => status(&config),
        Some("sync") => {
            run::sync(&config)?;
            let hash = config.sources_hash(&config.wt)?;
            println!("the worktree {} is at {hash}", config.wt.display());
            Ok(ExitCode::SUCCESS)
        }
        Some("run") => run_command(&config, false, rest),
        Some("rerun") => run_command(&config, true, rest),
        Some("rekey") => rekey(&config),
        Some("faults") => faults(&config, rest.first().map_or("", String::as_str)),
        Some("programs") => {
            run::need_cap(&config)?;
            run::sync(&config)?;
            let programs = run::program_hashes(&config)?;
            let mut lines: Vec<String> = programs
                .hash
                .iter()
                .map(|(name, hash)| {
                    let covers = programs.covers.get(name).map_or(0, Vec::len);
                    format!("{name} {hash} {covers}")
                })
                .collect();
            lines.sort_unstable();
            for line in lines {
                println!("{line}");
            }
            Ok(ExitCode::SUCCESS)
        }
        Some("canon") => {
            std::io::stdout().write_all(&config.canonical(&config.root)?)?;
            Ok(ExitCode::SUCCESS)
        }
        Some("budget") => {
            run::report(&config);
            Ok(ExitCode::SUCCESS)
        }
        Some("times") => {
            print!("{}", figures::times(&config.load()?.0, rest));
            Ok(ExitCode::SUCCESS)
        }
        Some("log") => {
            for file in rest {
                let text = std::fs::read(file).with_context(|| format!("reading {file}"))?;
                print!("{}", figures::log(&String::from_utf8_lossy(&text)));
            }
            Ok(code(rest.is_empty()))
        }
        Some("batch") => batch::batch(&config, rest),
        _ => {
            print!("{USAGE}");
            Ok(ExitCode::from(2))
        }
    }
}

/// The solvers whose verdicts `run`, `rerun` and `faults` record: Kani's
/// own and `kissat-unsat`. Another `bin=` solver could be anything, such
/// as a stand-in that answers "unsatisfiable" to measure the formulas,
/// whose passes mean nothing; it runs outside kani.sh.
const RECORDING_SOLVERS: [&str; 4] = ["bin=kissat-unsat", "cadical", "kissat", "minisat"];

fn recording_solver(solver: &str) -> Result<()> {
    if !RECORDING_SOLVERS.contains(&solver) {
        bail!(
            "KANI_SOLVER {solver} is none of {}: its verdicts are not recorded",
            RECORDING_SOLVERS.join(", ")
        );
    }
    Ok(())
}

const fn code(failed: bool) -> ExitCode {
    if failed {
        ExitCode::FAILURE
    } else {
        ExitCode::SUCCESS
    }
}

/// Each harness's state on these sources, and the covers none satisfies.
fn status(config: &Config) -> Result<ExitCode> {
    let hash = config.sources_hash(&config.root)?;
    let (results, covers) = config.load()?;
    let mut lines = Vec::new();
    let mut all = true;
    for name in config.harnesses()? {
        let state = records::state(&results, &name, &hash);
        all &= state == State::Verified;
        lines.push(format!("{} {name}", state.word()));
    }
    lines.sort_unstable();
    for line in lines {
        println!("{line}");
    }
    let uncovered = records::uncovered(&results, &covers, &hash);
    for cover in &uncovered {
        println!("uncovered {cover}");
    }
    Ok(code(!all || !uncovered.is_empty()))
}

/// `run` (`rerun`): the harnesses not verified on these sources (all), of
/// those whose names contain one of `wanted` if any.
fn run_command(config: &Config, rerun: bool, wanted: &[String]) -> Result<ExitCode> {
    run::need_cap(config)?;
    run::sync(config)?;
    let hash = config.sources_hash(&config.wt)?;
    std::fs::create_dir_all(&config.logs)?;
    let (mut results, mut covers) = config.load()?;
    let todo: Vec<String> = config
        .harnesses()?
        .into_iter()
        .filter(|name| rerun || records::state(&results, name, &hash) != State::Verified)
        .filter(|name| wanted.is_empty() || wanted.iter().any(|w| name.contains(w.as_str())))
        .collect();
    let list: String = todo.iter().flat_map(|n| [n.as_str(), "\n"]).collect();
    std::fs::write(config.logs.join("todo"), list)?;
    println!("{} harnesses not verified on {hash}", todo.len());
    let failed = run_and_record(config, &hash, !rerun, todo, &mut results, &mut covers)?;
    prune(config, &mut results, &mut covers)?;
    Ok(code(failed))
}

/// The names, the longest first by their last recorded seconds (those
/// never run before all): run so, the jobs end together rather than one
/// waiting on the last long harness.
fn longest_first(results: &Table, mut names: Vec<String>) -> Vec<String> {
    let seconds = |name: &str| -> f64 {
        results
            .row_of(name)
            .map_or(999_999.0, |row| field(row, SECONDS).parse().unwrap_or(0.0))
    };
    names.sort_by(|a, b| seconds(b).total_cmp(&seconds(a)).then_with(|| a.cmp(b)));
    names
}

/// The names, each with what it is likely to take, in MiB, from the most
/// it took when last run (`budget::estimate`).
fn estimated(results: &Table, names: Vec<String>) -> Vec<(String, u64)> {
    names
        .into_iter()
        .map(|name| {
            let peak = results.row_of(&name).and_then(peak_of);
            let mib = budget::estimate(peak, name.contains(SOLO));
            (name, mib)
        })
        .collect()
}

/// Of the harnesses `todo`, those whose last verdict passed on a program of
/// the same hash, with their covers recorded for it if they have any, keep
/// it with the sources' new hash `hash`; the others, to run.
fn keep_unchanged(
    config: &Config,
    hash: &str,
    programs: &run::Programs,
    todo: Vec<String>,
    results: &mut Table,
    covers: &Table,
) -> Vec<String> {
    let mut to_run = Vec::new();
    for name in todo {
        let program = programs.hash.get(&name);
        let has_covers = programs.covers.get(&name).is_some_and(|c| !c.is_empty());
        let covered = program.is_some_and(|p| covers.rows_of(&name).any(|row| field(row, 1) == p));
        let row = results.row_of(&name).map(<[String]>::to_vec);
        match (program, row) {
            (Some(program), Some(row))
                if field(&row, VERDICT) == "pass"
                    && field(&row, PROGRAM) == program
                    && (!has_covers || covered) =>
            {
                record(
                    results,
                    &name,
                    &Recorded {
                        sources: hash,
                        verdict: "pass",
                        seconds: field(&row, SECONDS),
                        solver: &config.solver,
                        program,
                        peak: field(&row, PEAK),
                    },
                );
                println!("kept {name} (its program is unchanged)");
            }
            _ => to_run.push(name),
        }
    }
    to_run
}

/// Runs the harnesses `todo` and records their verdicts and covers. With
/// `keep`, a harness whose last verdict passed on a program of the same
/// hash, with its covers recorded for it if it has any, keeps it, with the
/// sources' new hash, and does not run. Whether one failed, ran no verdict,
/// or left a cover unsatisfied.
fn run_and_record(
    config: &Config,
    hash: &str,
    keep: bool,
    todo: Vec<String>,
    results: &mut Table,
    covers: &mut Table,
) -> Result<bool> {
    let programs = run::program_hashes(config)?;
    // Each harness's results, its covers' statuses among them, in a file
    // of its name, kept from both batches until their covers are recorded.
    match std::fs::remove_dir_all(config.wt.join("result_output_dir")) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e.into()),
        _ => {}
    }
    let todo = if keep {
        let to_run = keep_unchanged(config, hash, &programs, todo, results, covers);
        results.save()?;
        to_run
    } else {
        todo
    };
    let (solo, others): (Vec<String>, Vec<String>) =
        todo.iter().cloned().partition(|name| name.contains(SOLO));
    let mut ran = batch::run_batch(
        config,
        &estimated(results, longest_first(results, others)),
        config.jobs,
        "",
        &config.solver,
    )?;
    ran.extend(batch::run_batch(
        config,
        &estimated(results, longest_first(results, solo)),
        config.solo_jobs,
        "-solo",
        &config.solver,
    )?);

    let mut failed = false;
    for one in &ran {
        let program = programs.hash.get(&one.name).cloned().unwrap_or_default();
        let mut verdict = one.verdict.clone();
        let file = config.wt.join("result_output_dir").join(&one.name);
        if let Ok(text) = std::fs::read(&file) {
            let found = covers::of_results(&String::from_utf8_lossy(&text));
            // Covers, none satisfied: the harness holds of no state.
            if !found.is_empty() && !found.iter().any(|c| c[2] == "SATISFIED") && verdict == "pass"
            {
                "vacuous".clone_into(&mut verdict);
            }
            record_covers(covers, &one.name, &program, &found);
        }
        let old = results.row_of(&one.name).and_then(peak_of);
        let peak = one.measure.map_or_else(
            || old.map_or_else(String::new, |p| p.to_string()),
            |m| peak_to_record(old, m.peak_mib, verdict == "pass").to_string(),
        );
        record(
            results,
            &one.name,
            &Recorded {
                sources: hash,
                verdict: &verdict,
                seconds: &one.seconds,
                solver: &config.solver,
                program: &program,
                peak: &peak,
            },
        );
        if let Some(m) = one.measure {
            println!(
                "{verdict} {} ({}s, {} MiB, {} at once)",
                one.name, one.seconds, m.peak_mib, m.at_once
            );
            add_history(config, &one.name, &program, &verdict, &one.seconds, m)?;
        } else {
            println!("{verdict} {} ({}s)", one.name, one.seconds);
        }
        failed |= verdict != "pass";
    }
    results.save()?;
    covers.save()?;
    // A harness with no verdict: Kani stopped before it (killed for its
    // memory, or the build failed).
    for name in &todo {
        if !ran.iter().any(|one| &one.name == name) {
            println!(
                "no verdict {name} (see {} or run-solo.log)",
                config.logs.join("run.log").display()
            );
            failed = true;
        }
    }
    for cover in records::uncovered(results, covers, hash) {
        println!("uncovered {cover}");
        failed = true;
    }
    Ok(failed)
}

const HISTORY_HEADER: &str = "\
# Each harness's runs, appended by kani.sh run and rerun (not kept in git):
# when it ended (Unix seconds), the harness, its program's hash, the
# verdict, Kani's seconds, the run's wall and CPU seconds, the most memory
# it took in MiB, the most harnesses running at once while it ran, and the
# CPU it was pinned to (-: none).
";

/// Appends a harness's run to the logs' `history.tsv`, which keeps every
/// run, so that a harness's time alone and beside others can be compared.
fn add_history(
    config: &Config,
    name: &str,
    program: &str,
    verdict: &str,
    seconds: &str,
    m: batch::Measure,
) -> Result<()> {
    let path = config.logs.join("history.tsv");
    let new = !path.exists();
    let mut file = std::fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(&path)
        .with_context(|| format!("writing {}", path.display()))?;
    if new {
        file.write_all(HISTORY_HEADER.as_bytes())?;
    }
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs());
    writeln!(
        file,
        "{now}\t{name}\t{program}\t{verdict}\t{seconds}\t{}\t{}\t{}\t{}\t{}",
        m.wall,
        m.cpu,
        m.peak_mib,
        m.at_once,
        m.on.map_or_else(|| "-".to_owned(), |c| c.to_string())
    )?;
    Ok(())
}

/// Drops the verdicts and covers of the harnesses there are no longer
/// (removed or renamed) and of the faults whose patch is gone.
fn prune(config: &Config, results: &mut Table, covers: &mut Table) -> Result<()> {
    let mut names: BTreeSet<String> = config.harnesses()?.into_iter().collect();
    for patch in config.patches()? {
        if let Some(stem) = patch.file_stem() {
            names.insert(format!("fault/{}", stem.to_string_lossy()));
        }
    }
    for (table, file) in [(results, "results.tsv"), (covers, "covers.tsv")] {
        let dropped = table.retain(&names);
        if dropped > 0 {
            table.save()?;
            println!("dropped {dropped} lines of {file}: no such harness");
        }
    }
    Ok(())
}

/// After a change to the programs' canonical form: each harness verified on
/// these sources takes its program's hash in the new form, its covers with
/// it. The program's hash takes the solver: a verdict of another keeps its
/// own.
fn rekey(config: &Config) -> Result<ExitCode> {
    run::need_cap(config)?;
    run::sync(config)?;
    let hash = config.sources_hash(&config.wt)?;
    let programs = run::program_hashes(config)?;
    let (mut results, mut covers) = config.load()?;
    let mut rekeyed = 0;
    for name in config.harnesses()? {
        if records::state(&results, &name, &hash) != State::Verified {
            continue;
        }
        let row = results
            .row_of(&name)
            .map_or_else(Vec::new, <[String]>::to_vec);
        let old = field(&row, PROGRAM).to_owned();
        let Some(new) = programs.hash.get(&name) else {
            continue;
        };
        if *new == old || field(&row, SOLVER) != config.solver {
            continue;
        }
        record(
            &mut results,
            &name,
            &Recorded {
                sources: &hash,
                verdict: "pass",
                seconds: field(&row, SECONDS),
                solver: &config.solver,
                program: new,
                peak: field(&row, PEAK),
            },
        );
        let kept: Vec<[String; 3]> = covers
            .rows_of(&name)
            .filter(|r| field(r, 1) == old)
            .map(|r| [2, 3, 4].map(|i| field(r, i).to_owned()))
            .collect();
        record_covers(&mut covers, &name, new, &kept);
        rekeyed += 1;
    }
    results.save()?;
    covers.save()?;
    println!("{rekeyed} verdicts rekeyed on {hash}");
    prune(config, &mut results, &mut covers)?;
    Ok(ExitCode::SUCCESS)
}

/// The solver a fault's run takes: CaDiCaL, whose incremental solving
/// finds the failure and satisfies the covers after it cheaply (one fault,
/// 627 s with Kissat, 235 s with it), unless `KANI_SOLVER` names one, a
/// harness has no measured peak (`measured`: one CaDiCaL took past the cap
/// in 49 s), or one would pass the cap at the half again more memory it
/// takes (1.4 times Kissat's on that fault). A fault's verdict does not
/// depend on it.
fn fault_solver<'a>(config: &'a Config, names: &[(String, u64)], measured: bool) -> &'a str {
    let cap = budget::mib_of(&config.memory);
    let fits = names
        .iter()
        .all(|(_, mib)| cap.is_none_or(|cap| mib + mib / 2 <= cap));
    if std::env::var_os("KANI_SOLVER").is_none() && measured && fits {
        "cadical"
    } else {
        &config.solver
    }
}

/// The planted faults whose names contain `wanted`: each names a harness
/// that must fail with it applied, recorded as caught or missed.
fn faults(config: &Config, wanted: &str) -> Result<ExitCode> {
    run::need_cap(config)?;
    let mut missed = false;
    let (mut results, _) = config.load()?;
    let all = config.harnesses()?;
    for patch in config.patches()? {
        let Some(stem) = patch.file_stem() else {
            continue;
        };
        let fault = format!("fault/{}", stem.to_string_lossy());
        if !fault.contains(wanted) {
            continue;
        }
        let text = std::fs::read_to_string(&patch)?;
        let harness = text
            .lines()
            .find_map(|l| l.strip_prefix("# harness: "))
            .unwrap_or_default()
            .to_owned();
        run::sync(config)?;
        let hash = config.sources_hash(&config.wt)?;
        if results.row_of(&fault).is_some_and(|row| {
            field(row, records::SOURCES) == hash && field(row, VERDICT) == "caught"
        }) {
            println!("caught {fault} (recorded)");
            continue;
        }
        // A patch that no longer applies is reported, and the rest run.
        let applied = config
            .command("git")
            .arg("-C")
            .arg(&config.wt)
            .arg("apply")
            .arg(&patch)
            .status()
            .context("running git apply")?;
        if !applied.success() {
            println!("stale {fault} (the patch does not apply: carry it over)");
            missed = true;
            continue;
        }
        // The harness the patch names, exactly (others' names may contain it).
        let names: Vec<String> = all
            .iter()
            .filter(|n| n.rsplit("::").next() == Some(harness.as_str()))
            .cloned()
            .collect();
        let measured = names
            .iter()
            .all(|n| results.row_of(n).and_then(peak_of).is_some());
        let names = estimated(&results, names);
        let mut solver = fault_solver(config, &names, measured);
        let mut ran = batch::run_batch(config, &names, config.jobs, "", solver)?;
        // CaDiCaL past the cap: again with the proofs' solver.
        if ran.is_empty() && solver != config.solver {
            println!(
                "{fault}: no verdict with {solver} (its memory?), again with {}",
                config.solver
            );
            solver = &config.solver;
            ran = batch::run_batch(config, &names, config.jobs, "", solver)?;
        }
        let mut verdicts: Vec<&str> = ran.iter().map(|r| r.verdict.as_str()).collect();
        verdicts.sort_unstable();
        verdicts.dedup();
        let outcome = if verdicts == ["fail"] {
            "caught"
        } else {
            "missed"
        };
        missed |= outcome == "missed";
        // Kani's verification time, the solver's nearly all, and the most
        // memory, as a harness's verdict has them; the wall time, the
        // compile's included, goes to the output.
        let seconds = ran.first().map_or("0", |r| r.seconds.as_str());
        let measure = ran.first().and_then(|r| r.measure);
        let peak = measure.map_or_else(|| "-".to_owned(), |m| m.peak_mib.to_string());
        record(
            &mut results,
            &fault,
            &Recorded {
                sources: &hash,
                verdict: outcome,
                seconds,
                solver,
                program: "-",
                peak: &peak,
            },
        );
        results.save()?;
        let said = if verdicts.is_empty() {
            "no verdict".to_owned()
        } else {
            verdicts.join(" ")
        };
        let took = measure.map_or_else(
            || format!("{seconds}s"),
            |m| format!("{seconds}s verifying of {}s, {} MiB", m.wall, m.peak_mib),
        );
        println!("{outcome} {fault} ({harness}: {said}; {solver}, {took})");
    }
    run::sync(config)?;
    Ok(code(missed))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn records_only_known_solvers() {
        for solver in RECORDING_SOLVERS {
            assert!(recording_solver(solver).is_ok(), "{solver}");
        }
        for solver in ["bin=cnf-size", "bin=/tmp/kissat-unsat", "", "cadical "] {
            assert!(recording_solver(solver).is_err(), "{solver:?}");
        }
    }
}
