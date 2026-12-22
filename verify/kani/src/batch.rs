//! The harnesses' runs: a batch of them in the worktree under the memory
//! cap, each started when what it is likely to take fits beside those
//! running, on the fastest CPU free (`cpu_order`), and what each took,
//! measured as it runs (`Measure`).

use {
    crate::{Config, budget, harnesses, run::logged},
    anyhow::{Context, Result, bail},
    std::{
        cmp::Reverse,
        collections::HashMap,
        ffi::OsString,
        fmt::Write as _,
        fs::{self, File},
        io::Write,
        path::{Path, PathBuf},
        process::ExitCode,
        sync::{Condvar, Mutex},
        time::{Duration, Instant},
    },
};

/// A run of a batch: a harness, the name its files take (the harness's, or
/// a fault's, whose harness several faults may share), what it is likely to
/// take in MiB (`budget::estimate`), the solver (as Kani's `--solver` takes
/// it), and the patch to apply to its sources, if any.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Job {
    pub key: String,
    pub harness: String,
    pub mib: u64,
    pub solver: String,
    pub patch: Option<PathBuf>,
}

impl Job {
    /// As `run_jobs` leaves it to `batch`: a line of tab-separated fields.
    fn line(&self) -> String {
        let patch = self
            .patch
            .as_ref()
            .map_or_else(String::new, |p| p.display().to_string());
        let Self {
            key,
            harness,
            mib,
            solver,
            ..
        } = self;
        format!("{key}\t{harness}\t{mib}\t{solver}\t{patch}\n")
    }

    fn parse(line: &str) -> Result<Self> {
        let fields: Vec<&str> = line.split('\t').collect();
        let [key, harness, mib, solver, patch] = fields[..] else {
            bail!("not a batch's job: {line}");
        };
        Ok(Self {
            key: key.to_owned(),
            harness: harness.to_owned(),
            mib: mib.parse().context("a job's estimate")?,
            solver: solver.to_owned(),
            patch: (!patch.is_empty()).then(|| PathBuf::from(patch)),
        })
    }
}

/// Runs the harnesses `names` in the worktree, each with what it is likely
/// to take in MiB, with the proofs' solver (`run_jobs`): those that
/// finished, with their verdicts and what each took.
pub fn run_batch(
    config: &Config,
    names: &[(String, u64)],
    jobs: usize,
    suffix: &str,
) -> Result<Vec<harnesses::Ran>> {
    let list: Vec<Job> = names
        .iter()
        .map(|(name, mib)| Job {
            key: name.clone(),
            harness: name.clone(),
            mib: *mib,
            solver: config.solver.clone(),
            patch: None,
        })
        .collect();
    let mut ran = run_jobs(config, &list, jobs, suffix, &[])?;
    Ok(names
        .iter()
        .filter_map(|(name, _)| ran.remove(name))
        .flatten()
        .collect())
}

/// Runs the jobs `list` in the worktree, or, those with a patch, each in
/// one of the worktrees `trees` with its patch applied while it runs (at
/// least `jobs` of them, or one a job), at most `jobs` at a time, logging
/// to `run{suffix}.log`; what each job's run gave, by its key, with the
/// verdict and what it took (`Measure`). Each harness's results are left in
/// `result_output_dir/NAME`. One `cargo kani` per harness, all under the
/// memory cap: Kani's driver keeps the results of every harness it ran, the
/// covers' traces among them, until it ends, and the mode 3 harnesses' took
/// it past 6 GB. This tool runs them (`batch`), in the cap's scope, niced
/// and on `KANI_CORES`.
pub fn run_jobs(
    config: &Config,
    list: &[Job],
    jobs: usize,
    suffix: &str,
    trees: &[PathBuf],
) -> Result<HashMap<String, Vec<harnesses::Ran>>> {
    let log = config.logs.join(format!("run{suffix}.log"));
    let one = config.logs.join(format!("one{suffix}"));
    fs::create_dir_all(&config.logs)?;
    match fs::remove_dir_all(&one) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e.into()),
        _ => {}
    }
    fs::create_dir(&one)?;
    fs::write(
        one.join("jobs"),
        list.iter().map(Job::line).collect::<String>(),
    )?;
    let mut lines = String::new();
    for tree in trees {
        let _ = writeln!(lines, "{}", tree.display());
    }
    fs::write(one.join("trees"), lines)?;
    if list.is_empty() {
        return Ok(HashMap::new());
    }
    let mut args = vec![OsString::from("nice")];
    if let Some(cores) = &config.cores {
        args.extend(["taskset".into(), "-c".into(), cores.into()]);
    }
    args.push(std::env::current_exe()?.into());
    // The cap the batch schedules by: none uncapped, or in a form it does
    // not read (then `jobs` alone holds the runs).
    let cap = crate::budget::mib_of(&config.memory).unwrap_or(0);
    args.extend([
        "batch".into(),
        one.clone().into(),
        jobs.to_string().into(),
        cap.to_string().into(),
    ]);
    // A harness killed for its memory leaves no verdict, which the caller
    // reports.
    let _ = logged(config.capped(&args).current_dir(&config.wt), &log)?;
    let mut all = fs::OpenOptions::new().append(true).open(&log)?;
    let mut ran = HashMap::new();
    for job in list {
        if let Ok(text) = fs::read(one.join(format!("{}.log", job.key))) {
            all.write_all(&text)?;
            let measure = fs::read_to_string(one.join(format!("{}.measure", job.key)))
                .ok()
                .and_then(|text| Measure::parse(&text));
            let of_job = harnesses::verdicts(&String::from_utf8_lossy(&text))
                .into_iter()
                .map(|mut r| {
                    r.measure = measure;
                    r.solver = Some(job.solver.clone());
                    r
                })
                .collect();
            ran.insert(job.key.clone(), of_job);
        }
    }
    Ok(ran)
}

/// What a harness's run took, as its batch measured it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Measure {
    /// The most memory its processes took at once, in MiB (`measured`).
    pub peak_mib: u64,
    /// Its processes' CPU time and its own wall time, in seconds: from
    /// `cargo kani`'s start to its end, compiling the harness included.
    pub cpu: u64,
    pub wall: u64,
    /// The most harnesses running at once while it ran, itself among them.
    pub at_once: usize,
    /// The CPU it ran on, none where the batch had none free to pin it to.
    pub on: Option<u32>,
}

impl Measure {
    /// As the batch writes it to `NAME.measure`: the five, tab-separated,
    /// `-` for no CPU.
    fn line(&self) -> String {
        let on = self.on.map_or_else(|| "-".to_owned(), |c| c.to_string());
        format!(
            "{}\t{}\t{}\t{}\t{on}\n",
            self.peak_mib, self.cpu, self.wall, self.at_once
        )
    }

    fn parse(text: &str) -> Option<Self> {
        let mut f = text.trim().split('\t');
        let mut next = || f.next()?.parse::<u64>().ok();
        let (peak_mib, cpu, wall) = (next()?, next()?, next()?);
        let at_once = usize::try_from(next()?).ok()?;
        let on = match f.next()? {
            "-" => None,
            c => Some(c.parse().ok()?),
        };
        Some(Self {
            peak_mib,
            cpu,
            wall,
            at_once,
            on,
        })
    }
}

/// A CPU a harness may be pinned to: its number, its core's (the first CPU
/// of the core, which its siblings share) and its highest clock, in kHz.
#[derive(Clone, Copy, Debug)]
struct Cpu {
    id: u32,
    core: u32,
    max_khz: u64,
}

/// The CPUs in the order harnesses take them: each core's first CPU before
/// any core's second, since two harnesses on one core's two threads share
/// it, and the fastest cores first. On a hybrid CPU a harness on a
/// performance core took a little over half its time on an efficient one
/// (a glue harness, 248 s against 452 s), and the batch's first harnesses,
/// its longest, take them.
fn cpu_order(cpus: &[Cpu]) -> Vec<u32> {
    let mut keyed: Vec<_> = cpus
        .iter()
        .map(|c| {
            let sibling = cpus
                .iter()
                .filter(|o| o.core == c.core && o.id < c.id)
                .count();
            ((sibling, Reverse(c.max_khz), c.core, c.id), c.id)
        })
        .collect();
    keyed.sort_unstable();
    keyed.into_iter().map(|(_, id)| id).collect()
}

/// The CPUs this process may run on (`/proc/self/status`'s
/// `Cpus_allowed_list`: the batch's taskset, `KANI_CORES`), with their
/// cores and clocks from sysfs; none where it cannot read them.
fn machine_cpus() -> Vec<Cpu> {
    let allowed = fs::read_to_string("/proc/self/status").ok().and_then(|s| {
        s.lines()
            .find_map(|l| l.strip_prefix("Cpus_allowed_list:"))
            .and_then(|l| budget::cpu_list(l.trim()))
    });
    let read = |id: u32, file: &str| {
        fs::read_to_string(format!("/sys/devices/system/cpu/cpu{id}/{file}")).ok()
    };
    allowed
        .unwrap_or_default()
        .into_iter()
        .map(|id| Cpu {
            id,
            core: read(id, "topology/thread_siblings_list")
                .and_then(|l| budget::cpu_list(l.trim())?.into_iter().min())
                .unwrap_or(id),
            max_khz: read(id, "cpufreq/cpuinfo_max_freq")
                .and_then(|f| f.trim().parse().ok())
                .unwrap_or(0),
        })
        .collect()
}

/// The harnesses a batch has started and finished, the MiB their estimates
/// take of the cap, the most running at once while each ran, and the CPUs
/// to pin them to (`cpu_order`), each with whether a harness has it.
struct Running {
    started: Vec<bool>,
    finished: Vec<bool>,
    count: usize,
    mib: u64,
    at_once: Vec<usize>,
    cpus: Vec<(u32, bool)>,
}

impl Running {
    fn new(n: usize, cpus: &[u32]) -> Self {
        Self {
            started: vec![false; n],
            finished: vec![false; n],
            count: 0,
            mib: 0,
            at_once: vec![0; n],
            cpus: cpus.iter().map(|&c| (c, false)).collect(),
        }
    }

    /// Harness `i` starts, taking `mib` of the cap and the first CPU free
    /// (none if none is): each one running sees one more beside it.
    fn start(&mut self, i: usize, mib: u64) -> Option<u32> {
        self.started[i] = true;
        self.count += 1;
        self.mib += mib;
        for j in 0..self.started.len() {
            if self.started[j] && !self.finished[j] {
                self.at_once[j] = self.at_once[j].max(self.count);
            }
        }
        let (cpu, taken) = self.cpus.iter_mut().find(|(_, taken)| !*taken)?;
        *taken = true;
        Some(*cpu)
    }

    /// Harness `i` ends, giving back `mib` and its CPU `on`.
    fn finish(&mut self, i: usize, mib: u64, on: Option<u32>) {
        self.finished[i] = true;
        self.count -= 1;
        self.mib -= mib;
        if let Some((_, taken)) = self.cpus.iter_mut().find(|(c, _)| Some(*c) == on) {
            *taken = false;
        }
    }
}

/// The next harness to start: the first not started whose estimate fits
/// the cap beside those running (`cap` 0: any), or any with none running;
/// none if all have started or none fits yet.
fn next_to_start(running: &Running, estimates: &[u64], cap: u64) -> Option<usize> {
    (0..estimates.len()).find(|&i| {
        !running.started[i] && (cap == 0 || running.count == 0 || running.mib + estimates[i] <= cap)
    })
}

/// The batch's side (`batch DIR JOBS CAP`, in the worktree, in the cap's
/// scope): the jobs of `DIR/jobs` (`Job`), in their order, at most `JOBS`
/// at a time, each started when its estimate fits `CAP` MiB beside those
/// running (`0`: no cap to schedule by), pinned to the first CPU free in
/// `cpu_order`, each `cargo kani` logging to `DIR/KEY.log` and what it took
/// to `DIR/KEY.measure` (`Measure`), with `KANI_PRELOAD`
/// (`Config::preload`) for its processes. A job with a patch takes one of
/// `DIR/trees`, the worktrees for them, while it runs.
pub fn batch(config: &Config, args: &[String]) -> Result<ExitCode> {
    let [dir, jobs, cap] = args else {
        bail!("usage: batch DIR JOBS CAP");
    };
    let dir = PathBuf::from(dir);
    let jobs: usize = jobs.parse().context("the batch's jobs")?;
    let cap: u64 = cap.parse().context("the batch's cap")?;
    let list = fs::read_to_string(dir.join("jobs"))?
        .lines()
        .map(Job::parse)
        .collect::<Result<Vec<Job>>>()?;
    let estimates: Vec<u64> = list.iter().map(|job| job.mib).collect();
    let trees = Mutex::new(
        fs::read_to_string(dir.join("trees"))?
            .lines()
            .map(PathBuf::from)
            .collect::<Vec<_>>(),
    );
    let running = Mutex::new(Running::new(list.len(), &cpu_order(&machine_cpus())));
    let freed = Condvar::new();
    let lock = || {
        running
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner)
    };
    std::thread::scope(|scope| {
        for _ in 0..jobs.max(1) {
            scope.spawn(|| {
                loop {
                    let mut r = lock();
                    let i = loop {
                        if r.started.iter().all(|&s| s) {
                            return;
                        }
                        if let Some(i) = next_to_start(&r, &estimates, cap) {
                            break i;
                        }
                        r = freed
                            .wait(r)
                            .unwrap_or_else(std::sync::PoisonError::into_inner);
                    };
                    let on = r.start(i, estimates[i]);
                    drop(r);
                    let job = &list[i];
                    let took = run_one(config, job, on, &dir, &trees);
                    let mut r = lock();
                    r.finish(i, estimates[i], on);
                    let at_once = r.at_once[i];
                    drop(r);
                    freed.notify_all();
                    match took {
                        Ok((peak_kib, cpu, wall)) => {
                            let measure = Measure {
                                peak_mib: peak_kib.div_ceil(1024),
                                cpu,
                                wall,
                                at_once,
                                on,
                            };
                            let to = dir.join(format!("{}.measure", job.key));
                            let _ = fs::write(to, measure.line());
                        }
                        Err(e) => eprintln!("{}: {e:#}", job.key),
                    }
                }
            });
        }
    });
    Ok(ExitCode::SUCCESS)
}

/// Runs a job on the CPU `on`, if one is free, logging to `dir`: with a
/// patch, in one of `trees` that no other job has, which takes the patch
/// and gives it back; what it took (`measured`).
fn run_one(
    config: &Config,
    job: &Job,
    on: Option<u32>,
    dir: &Path,
    trees: &Mutex<Vec<PathBuf>>,
) -> Result<(u64, u64, u64)> {
    let mut kani = on.map_or_else(
        || config.command("cargo"),
        |cpu| {
            let mut pinned = config.command("taskset");
            pinned.args(["-c", &cpu.to_string(), "cargo"]);
            pinned
        },
    );
    if let Some(preload) = &config.preload {
        kani.env("LD_PRELOAD", preload);
    }
    kani.args(["kani", "-p", "ceres-core"])
        .args(["--harness", &job.harness, "--exact"])
        .args(["-j", "1", "--output-format", "terse"])
        .args(["-Z", "unstable-options", "--output-into-files"])
        .args(["--solver", &job.solver])
        .args(config.flags());
    let log = dir.join(format!("{}.log", job.key));
    let Some(patch) = &job.patch else {
        return measured(&mut kani, &log);
    };
    let pool = || {
        trees
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner)
    };
    let tree = pool().pop().context("no worktree free for a patch")?;
    let took = patched(config, &tree, patch, || {
        measured(kani.current_dir(&tree), &log)
    });
    // A tree that does not give the patch back holds the wrong sources: it
    // takes no other job.
    if took.is_ok() {
        pool().push(tree);
    }
    took
}

/// What `run` gives with `patch` applied to the worktree `tree`, taken back
/// after.
fn patched<T>(
    config: &Config,
    tree: &Path,
    patch: &Path,
    run: impl FnOnce() -> Result<T>,
) -> Result<T> {
    let apply = |reverse: &[&str]| -> Result<()> {
        let done = config
            .command("git")
            .arg("-C")
            .arg(tree)
            .arg("apply")
            .args(reverse)
            .arg(patch)
            .status()
            .context("running git apply")?;
        if !done.success() {
            bail!("{} does not apply in {}", patch.display(), tree.display());
        }
        Ok(())
    };
    apply(&[])?;
    let ran = run();
    apply(&["-R"])?;
    ran
}

/// Runs `command` with what it prints in `log`, and gives what its
/// processes took, sampled twice a second over the process and all its
/// descendants (cargo, Kani's driver, CBMC and its solver): the most
/// anonymous memory at once, in KiB (`RssAnon`, what the cap's kill counts
/// of a solver), and their CPU time and the wall time, in seconds.
fn measured(command: &mut std::process::Command, log: &Path) -> Result<(u64, u64, u64)> {
    let file = File::create(log).with_context(|| format!("writing {}", log.display()))?;
    let begun = Instant::now();
    let mut child = command
        .stdout(file.try_clone()?)
        .stderr(file)
        .spawn()
        .context("running a command")?;
    let (mut peak, mut ticks) = (0, 0);
    while child.try_wait()?.is_none() {
        let (kib, t) = tree_sample(child.id());
        peak = peak.max(kib);
        ticks = ticks.max(t);
        std::thread::sleep(Duration::from_millis(500));
    }
    let wall = begun.elapsed().as_secs_f64().round();
    #[expect(
        clippy::cast_possible_truncation,
        clippy::cast_sign_loss,
        reason = "seconds, rounded, of a run"
    )]
    let wall = wall as u64;
    Ok((peak, ticks.div_ceil(TICKS), wall))
}

/// `/proc`'s clock ticks a second (`USER_HZ`, 100 on Linux).
const TICKS: u64 = 100;

/// Process `root` and its descendants, from `/proc` (nothing without it):
/// their anonymous memory, in KiB, and their CPU time in clock ticks, each
/// process's own and its reaped children's (`utime`, `stime`, `cutime`,
/// `cstime`): a child that ended counts in its parent's.
fn tree_sample(root: u32) -> (u64, u64) {
    let Ok(entries) = fs::read_dir("/proc") else {
        return (0, 0);
    };
    // Each process's parent and CPU time, from `/proc/PID/stat`: after the
    // command's closing parenthesis, the state (field 3), the parent (4)
    // and the times (14 to 17).
    let mut parent = HashMap::new();
    let mut cpu = HashMap::new();
    for entry in entries.flatten() {
        let Some(pid) = entry
            .file_name()
            .to_str()
            .and_then(|n| n.parse::<u32>().ok())
        else {
            continue;
        };
        let Ok(stat) = fs::read_to_string(entry.path().join("stat")) else {
            continue;
        };
        let Some((_, rest)) = stat.rsplit_once(')') else {
            continue;
        };
        let fields: Vec<&str> = rest.split_whitespace().collect();
        let number = |field: usize| fields.get(field - 3).and_then(|f| f.parse::<u64>().ok());
        if let Some(up) = number(4).and_then(|p| u32::try_from(p).ok()) {
            parent.insert(pid, up);
            cpu.insert(pid, (14..=17).filter_map(number).sum::<u64>());
        }
    }
    let in_tree = |mut pid: u32| loop {
        if pid == root {
            return true;
        }
        match parent.get(&pid) {
            Some(&p) if p != 0 && p != pid => pid = p,
            _ => return false,
        }
    };
    let tree: Vec<u32> = parent.keys().copied().filter(|&pid| in_tree(pid)).collect();
    let kib = tree
        .iter()
        .filter_map(|pid| fs::read_to_string(format!("/proc/{pid}/status")).ok())
        .filter_map(|status| {
            status
                .lines()
                .find_map(|l| l.strip_prefix("RssAnon:"))
                .and_then(|v| v.trim().strip_suffix("kB"))
                .and_then(|v| v.trim().parse::<u64>().ok())
        })
        .sum();
    let ticks = tree.iter().filter_map(|pid| cpu.get(pid)).sum();
    (kib, ticks)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn running(started: &[bool], mib: u64) -> Running {
        let mut r = Running::new(started.len(), &[]);
        r.started = started.to_vec();
        r.count = started.iter().filter(|&&s| s).count();
        r.mib = mib;
        r
    }

    #[test]
    fn a_job_reads_as_it_was_written() {
        let mut job = Job {
            key: "fault-x".to_owned(),
            harness: "a::b".to_owned(),
            mib: 1500,
            solver: "bin=kissat-unsat".to_owned(),
            patch: Some(PathBuf::from("/faults/x.patch")),
        };
        assert_eq!(Job::parse(job.line().trim_end_matches('\n')).unwrap(), job);
        job.patch = None;
        assert_eq!(Job::parse(job.line().trim_end_matches('\n')).unwrap(), job);
        assert!(Job::parse("a\t12").is_err());
    }

    #[test]
    fn a_patch_is_in_the_tree_only_while_its_job_runs() {
        let config = Config::from_env().unwrap();
        let dir = std::env::temp_dir().join(format!("ceres-kani-patched-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let (file, patch) = (dir.join("a"), dir.join("a.patch"));
        fs::write(&file, "one\n").unwrap();
        fs::write(
            &patch,
            "# harness: x\n--- a/a\n+++ b/a\n@@ -1 +1 @@\n-one\n+two\n",
        )
        .unwrap();
        let read = || Ok(fs::read_to_string(&file)?);
        assert_eq!(patched(&config, &dir, &patch, read).unwrap(), "two\n");
        assert_eq!(read().unwrap(), "one\n");
        // Taken back when the job fails too, and refused where it does not
        // apply.
        assert!(patched(&config, &dir, &patch, || -> Result<()> { bail!("no") }).is_err());
        assert_eq!(read().unwrap(), "one\n");
        fs::write(&file, "three\n").unwrap();
        assert!(patched(&config, &dir, &patch, read).is_err());
        fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn each_harness_keeps_the_most_running_beside_it() {
        let mut r = Running::new(3, &[]);
        r.start(0, 10);
        r.start(1, 10);
        r.finish(1, 10, None);
        r.start(2, 10);
        r.finish(0, 10, None);
        r.finish(2, 10, None);
        assert_eq!(r.at_once, [2, 2, 2]);
        assert_eq!((r.count, r.mib), (0, 0));
        let mut r = Running::new(2, &[]);
        r.start(0, 10);
        r.finish(0, 10, None);
        r.start(1, 10);
        assert_eq!(r.at_once, [1, 1]);
    }

    /// This machine's i5-1240P: four performance cores of two threads each
    /// (CPUs 0 to 7, 4.4 GHz), then eight efficient cores of one (8 to 15,
    /// 3.3 GHz).
    fn hybrid() -> Vec<Cpu> {
        (0..16)
            .map(|id| Cpu {
                id,
                core: if id < 8 { id & !1 } else { id },
                max_khz: if id < 8 { 4_400_000 } else { 3_300_000 },
            })
            .collect()
    }

    #[test]
    fn harnesses_take_the_fastest_cores_first_and_their_second_threads_last() {
        assert_eq!(
            cpu_order(&hybrid()),
            [0, 2, 4, 6, 8, 9, 10, 11, 12, 13, 14, 15, 1, 3, 5, 7]
        );
        // The efficient cores numbered first: the clocks decide.
        let flipped: Vec<Cpu> = hybrid()
            .into_iter()
            .map(|c| Cpu {
                id: (c.id + 8) % 16,
                core: (c.core + 8) % 16,
                ..c
            })
            .collect();
        assert_eq!(
            cpu_order(&flipped),
            [8, 10, 12, 14, 0, 1, 2, 3, 4, 5, 6, 7, 9, 11, 13, 15]
        );
        // KANI_CORES's taskset leaves some: the same order among them.
        let some: Vec<Cpu> = hybrid()
            .into_iter()
            .filter(|c| [1, 3, 9].contains(&c.id))
            .collect();
        assert_eq!(cpu_order(&some), [1, 3, 9]);
        // No clocks (no cpufreq): by core, first threads first.
        let flat: Vec<Cpu> = (0..4)
            .map(|id| Cpu {
                id,
                core: id / 2,
                max_khz: 0,
            })
            .collect();
        assert_eq!(cpu_order(&flat), [0, 2, 1, 3]);
    }

    #[test]
    fn a_harness_takes_the_first_cpu_free_and_gives_it_back() {
        let mut r = Running::new(4, &[0, 2, 8]);
        assert_eq!(r.start(0, 1), Some(0));
        assert_eq!(r.start(1, 1), Some(2));
        r.finish(0, 1, Some(0));
        assert_eq!(r.start(2, 1), Some(0));
        assert_eq!(r.start(3, 1), Some(8));
        // All taken: the next runs where Linux puts it.
        let mut r = Running::new(2, &[5]);
        assert_eq!(r.start(0, 1), Some(5));
        assert_eq!(r.start(1, 1), None);
        r.finish(1, 1, None);
        assert_eq!(r.cpus, [(5, true)]);
        // This machine's CPUs, read: each one once.
        let mut mine: Vec<u32> = cpu_order(&machine_cpus());
        mine.sort_unstable();
        mine.dedup();
        assert_eq!(mine.len(), machine_cpus().len());
    }

    #[test]
    fn a_busy_child_takes_cpu_time() {
        let log = std::env::temp_dir().join(format!("ceres-kani-test-{}.log", std::process::id()));
        // A shell's loop under `sh`, its child: a second or so of CPU.
        let mut busy = std::process::Command::new("sh");
        busy.args([
            "-c",
            "sh -c 'i=0; while [ $i -lt 1500000 ]; do i=$((i+1)); done'",
        ]);
        let (kib, cpu, wall) = measured(&mut busy, &log).unwrap();
        let _ = fs::remove_file(&log);
        assert!(kib > 0);
        assert!(cpu >= 1 && cpu <= wall + 1, "cpu {cpu}s, wall {wall}s");
    }

    #[test]
    fn a_measure_round_trips() {
        let m = Measure {
            peak_mib: 4100,
            cpu: 530,
            wall: 536,
            at_once: 2,
            on: Some(6),
        };
        assert_eq!(Measure::parse(&m.line()), Some(m));
        let m = Measure { on: None, ..m };
        assert_eq!(Measure::parse(&m.line()), Some(m));
        assert_eq!(Measure::parse("1\t2"), None);
        assert_eq!(Measure::parse("1\t2\t3\t4"), None);
    }

    #[test]
    fn a_harness_starts_where_it_fits() {
        let estimates = [6000, 5000, 1000];
        // None running: the first, however large.
        assert_eq!(
            next_to_start(&running(&[false; 3], 0), &estimates, 4000),
            Some(0)
        );
        // The first running: the second does not fit beside it, the third does.
        assert_eq!(
            next_to_start(&running(&[true, false, false], 6000), &estimates, 9000),
            Some(2)
        );
        // Nothing fits yet.
        assert_eq!(
            next_to_start(&running(&[true, false, true], 7000), &estimates, 9000),
            None
        );
        // No cap: in order.
        assert_eq!(
            next_to_start(&running(&[true, false, false], 6000), &estimates, 0),
            Some(1)
        );
        // A process's tree has at least itself, while it runs.
        assert!(tree_sample(std::process::id()).0 > 0);
    }
}
