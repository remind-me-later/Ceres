//! What runs Kani and its tools: the proofs' worktree, the harnesses'
//! programs and their hashes, and the harnesses' runs.

use {
    crate::{Config, covers, harnesses, hash16, program},
    anyhow::{Context, Result, bail},
    serde::Deserialize,
    std::{
        collections::HashMap,
        ffi::{OsStr, OsString},
        fmt::Write as _,
        fs::{self, File},
        io::Write,
        os::unix::ffi::OsStrExt,
        path::{Path, PathBuf},
        process::{ExitCode, Stdio},
        sync::{
            Condvar, Mutex,
            atomic::{AtomicUsize, Ordering},
        },
        time::{Duration, Instant},
    },
};

/// Whether `name` is a program on the tools' `PATH`.
pub fn on_path(config: &Config, name: &str) -> bool {
    std::env::split_paths(&config.path).any(|dir| dir.join(name).is_file())
}

/// Stops unless the runs can be capped: a shell without the host's PATH,
/// or another init, has no systemd-run, and four uncapped harnesses can
/// take the machine's memory. `KANI_MEMORY=none` runs them uncapped.
pub fn need_cap(config: &Config) -> Result<()> {
    if config.memory.is_empty() || config.jobs == 0 || config.solo_jobs == 0 {
        bail!("no memory budget from /proc/meminfo: set KANI_MEMORY, KANI_JOBS and KANI_SOLO_JOBS");
    }
    if config.memory != "none" && !on_path(config, "systemd-run") {
        bail!("no systemd-run for the memory cap (KANI_MEMORY=none runs uncapped)");
    }
    report(config);
    Ok(())
}

/// What the run takes of the machine, and from where.
pub fn report(config: &Config) {
    let from = |name: &str| {
        if std::env::var(name).is_ok_and(|v| !v.is_empty()) {
            " (set)"
        } else {
            ""
        }
    };
    if let Some(b) = &config.budget {
        eprintln!(
            "memory: {} available of {}",
            crate::budget::gib(b.available),
            crate::budget::gib(b.total)
        );
    }
    eprintln!(
        "runs: cap {}{}, at most {} at a time{}, {} of the CPU's{}",
        config.memory,
        from("KANI_MEMORY"),
        config.jobs,
        from("KANI_JOBS"),
        config.solo_jobs,
        from("KANI_SOLO_JOBS")
    );
}

/// Runs git in `dir`, and gives what it prints.
fn git(config: &Config, dir: &Path, args: &[&OsStr]) -> Result<Vec<u8>> {
    let out = config
        .command("git")
        .arg("-C")
        .arg(dir)
        .args(args)
        .stderr(Stdio::inherit())
        .output()
        .context("running git")?;
    if !out.status.success() {
        let shown: Vec<_> = args.iter().map(|a| a.to_string_lossy()).collect();
        bail!("git {} failed in {}", shown.join(" "), dir.display());
    }
    Ok(out.stdout)
}

fn os(args: &[&'static str]) -> Vec<&'static OsStr> {
    args.iter().map(|&a| OsStr::new(a)).collect()
}

/// Brings the worktree to this tree: its commit, its uncommitted changes and
/// the files git would add (of the sources).
pub fn sync(config: &Config) -> Result<()> {
    if !on_path(config, "pgrep") {
        bail!("no pgrep to tell whether a Kani run is going: not syncing");
    }
    for program in ["cbmc", "kani-driver"] {
        let going = config
            .command("pgrep")
            .args(["-x", program])
            .stdout(Stdio::null())
            .status()
            .context("running pgrep")?;
        if going.success() {
            bail!("a Kani run is going: not syncing the worktree");
        }
    }
    let (root, wt) = (&config.root, &config.wt);
    if !wt.is_dir() {
        let mut args = os(&["worktree", "add", "-q", "--detach"]);
        args.push(wt.as_os_str());
        args.push(OsStr::new("HEAD"));
        git(config, root, &args)?;
        // The boot ROMs ceres-core includes are a submodule's.
        let roms = Path::new("external/gb-bootroms/bin");
        std::os::unix::fs::symlink(root.join(roms), wt.join(roms))
            .context("linking the boot ROMs into the worktree")?;
    }
    git(config, wt, &os(&["reset", "-q", "--hard"]))?;
    let mut clean = os(&["clean", "-qfd", "--"]);
    clean.extend(crate::SOURCES.iter().map(OsStr::new));
    git(config, wt, &clean)?;
    let head = git(config, root, &os(&["rev-parse", "HEAD"]))?;
    let head = String::from_utf8_lossy(&head).trim().to_owned();
    let mut checkout = os(&["checkout", "-q", "--detach"]);
    checkout.push(OsStr::new(&head));
    git(config, wt, &checkout)?;
    let diff = git(config, root, &os(&["diff", "HEAD"]))?;
    let mut apply = config
        .command("git")
        .arg("-C")
        .arg(wt)
        .args(["apply", "--allow-empty", "--index", "--whitespace=nowarn"])
        .stdin(Stdio::piped())
        .spawn()
        .context("running git apply")?;
    apply
        .stdin
        .take()
        .context("git apply's input")?
        .write_all(&diff)?;
    if !apply.wait()?.success() {
        bail!("the worktree does not take this tree's changes (git apply)");
    }
    let mut others = os(&["ls-files", "-o", "--exclude-standard", "-z", "--"]);
    others.extend(crate::SOURCES.iter().map(OsStr::new));
    let untracked = git(config, root, &others)?;
    for path in untracked.split(|&b| b == 0).filter(|p| !p.is_empty()) {
        let rel = Path::new(OsStr::from_bytes(path));
        let to = wt.join(rel);
        if let Some(dir) = to.parent() {
            fs::create_dir_all(dir)?;
        }
        fs::copy(root.join(rel), &to).with_context(|| format!("copying {}", rel.display()))?;
    }
    Ok(())
}

/// What `cargo kani --only-codegen` leaves of each harness: its goto
/// program's file and its attributes (unwinding, solver, stubs) as Kani
/// wrote them.
#[derive(Deserialize)]
struct Metadata {
    proof_harnesses: Vec<MetaHarness>,
}

#[derive(Deserialize)]
struct MetaHarness {
    pretty_name: String,
    goto_file: Option<String>,
    attributes: Box<serde_json::value::RawValue>,
}

/// Each harness's program hash, and the covers its program has.
pub struct Programs {
    pub hash: HashMap<String, String>,
    pub covers: HashMap<String, Vec<[String; 2]>>,
}

/// The hash of each harness's program, as the worktree compiles it.
/// `cargo kani --only-codegen` compiles every harness to its own goto
/// program; goto-instrument dumps it, and `program::canonical` puts the dump
/// in a canonical form, which ignores the crate-wide numbering of statics
/// and globals and the source locations. The hash takes in the harness's
/// attributes as Kani records them (its unwinding, solver and stubs), Kani's
/// and CBMC's versions and the solver. A passing verdict whose program has
/// the same hash still holds: CBMC would be given the same program. The
/// covers each has, from goto-instrument's `--show-properties`. Both go to
/// the logs too (`programs`, `covers`).
pub fn program_hashes(config: &Config) -> Result<Programs> {
    fs::create_dir_all(&config.logs)?;
    let out = config
        .command("cargo")
        .args(["kani", "--version"])
        .current_dir(&config.wt)
        .stderr(Stdio::null())
        .output()
        .context("running cargo kani")?;
    let mut version = String::from_utf8_lossy(&out.stdout).replace('\n', " ");
    // An external solver's version, which Kani's does not tell.
    if let Some(bin) = config.solver.strip_prefix("bin=") {
        let first = config
            .command(bin)
            .arg("--version")
            .stderr(Stdio::null())
            .output()
            .map_or_else(
                |_| String::new(),
                |o| {
                    let text = String::from_utf8_lossy(&o.stdout).into_owned();
                    text.lines().next().unwrap_or_default().to_owned()
                },
            );
        version = format!("{version} {first}");
    }
    let kani_version = version.split_whitespace().nth(3).unwrap_or_default();
    let gi = config.goto_instrument.clone().unwrap_or_else(|| {
        config
            .kani_home
            .join(format!("kani-{kani_version}"))
            .join("bin/goto-instrument")
    });

    let mut codegen = vec![
        OsString::from("nice"),
        "cargo".into(),
        "kani".into(),
        "-p".into(),
    ];
    codegen.extend(["ceres-core".into(), "--only-codegen".into()]);
    codegen.extend(config.flags().into_iter().map(OsString::from));
    let log = config.logs.join("codegen.log");
    if !logged(config.capped(&codegen).current_dir(&config.wt), &log)?.success() {
        bail!("the harnesses do not compile (see {})", log.display());
    }

    let count = config.harnesses()?.len();
    let metadata = newest_metadata(&config.wt, count)?
        .with_context(|| format!("no metadata of every harness (see {})", log.display()))?;
    let harnesses: Vec<(String, PathBuf, String)> = metadata
        .proof_harnesses
        .into_iter()
        .filter_map(|h| {
            let goto = h.goto_file?;
            let goto = goto.strip_suffix(".symtab.out").unwrap_or(&goto).to_owned() + ".out";
            Some((
                h.pretty_name,
                PathBuf::from(goto),
                h.attributes.get().to_owned(),
            ))
        })
        .collect();

    let next = AtomicUsize::new(0);
    let done: Mutex<Vec<Option<Hashed>>> = Mutex::new((0..harnesses.len()).map(|_| None).collect());
    let tail = format!("{version}\n{}\n{}\n", config.solver, config.checks());
    std::thread::scope(|scope| {
        for _ in 0..config.jobs.max(1) {
            scope.spawn(|| {
                loop {
                    let i = next.fetch_add(1, Ordering::Relaxed);
                    let Some((_, goto, attributes)) = harnesses.get(i) else {
                        break;
                    };
                    let one = hash_one(config, &gi, goto, attributes, &tail);
                    done.lock()
                        .unwrap_or_else(std::sync::PoisonError::into_inner)[i] = Some(one);
                }
            });
        }
    });

    let mut programs = Programs {
        hash: HashMap::new(),
        covers: HashMap::new(),
    };
    let (mut list, mut covers_log) = (String::new(), String::new());
    let done = done
        .into_inner()
        .unwrap_or_else(std::sync::PoisonError::into_inner);
    for ((name, _, _), one) in harnesses.into_iter().zip(done) {
        let (hash, covers) = one.context("a harness's program was not hashed")??;
        let _ = writeln!(list, "{name} {hash}");
        for [function, description] in &covers {
            let _ = writeln!(covers_log, "{name}\t{function}\t{description}");
        }
        programs.hash.insert(name.clone(), hash);
        programs.covers.insert(name, covers);
    }
    fs::write(config.logs.join("programs"), list)?;
    fs::write(config.logs.join("covers"), covers_log)?;
    if programs.hash.is_empty() {
        bail!("no harness's program (see {})", log.display());
    }
    Ok(programs)
}

/// A harness's program hash and covers, or why there are none.
type Hashed = Result<(String, Vec<[String; 2]>)>;

/// The hash of one harness's program, and its covers.
fn hash_one(
    config: &Config,
    gi: &Path,
    goto: &Path,
    attributes: &str,
    tail: &str,
) -> Result<(String, Vec<[String; 2]>)> {
    let dump = tool_output(config, gi, "--show-goto-functions", goto)?;
    let mut text = program::canonical(&dump);
    while text.last() == Some(&b'\n') {
        text.pop();
    }
    text.push(b'\n');
    text.extend_from_slice(attributes.as_bytes());
    text.push(b'\n');
    text.extend_from_slice(tail.as_bytes());
    let properties = tool_output(config, gi, "--show-properties", goto)?;
    Ok((
        hash16(&text),
        covers::of_program(&String::from_utf8_lossy(&properties)),
    ))
}

/// What goto-instrument prints of a goto program.
fn tool_output(config: &Config, gi: &Path, what: &str, goto: &Path) -> Result<Vec<u8>> {
    let out = config
        .command(gi)
        .arg(what)
        .arg(goto)
        .stderr(Stdio::null())
        .output()
        .with_context(|| format!("running {}", gi.display()))?;
    if !out.status.success() {
        bail!("{} {what} {} failed", gi.display(), goto.display());
    }
    Ok(out.stdout)
}

/// The newest metadata of every harness (`count` of them): a run of some
/// harnesses (a counterexample's, by hand) leaves metadata of only those,
/// newer than a codegen that had nothing to rebuild.
fn newest_metadata(wt: &Path, count: usize) -> Result<Option<Metadata>> {
    let mut files: Vec<(std::time::SystemTime, PathBuf)> = Vec::new();
    // target/kani/TARGET/debug/build/ceres-core/HASH/out/*.kani-metadata.json
    for target in read_dir_or_none(&wt.join("target/kani"))? {
        for build in read_dir_or_none(&target.join("debug/build/ceres-core"))? {
            for file in read_dir_or_none(&build.join("out"))? {
                if file.to_string_lossy().ends_with(".kani-metadata.json") {
                    files.push((fs::metadata(&file)?.modified()?, file));
                }
            }
        }
    }
    files.sort_by_key(|f| std::cmp::Reverse(f.0));
    for (_, file) in files {
        let text = fs::read_to_string(&file)?;
        let metadata: Metadata =
            serde_json::from_str(&text).with_context(|| format!("reading {}", file.display()))?;
        if metadata.proof_harnesses.len() >= count {
            return Ok(Some(metadata));
        }
    }
    Ok(None)
}

fn read_dir_or_none(dir: &Path) -> Result<Vec<PathBuf>> {
    if !dir.is_dir() {
        return Ok(Vec::new());
    }
    match fs::read_dir(dir) {
        Ok(entries) => Ok(entries.filter_map(|e| e.ok().map(|e| e.path())).collect()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Vec::new()),
        Err(e) => Err(e).with_context(|| format!("reading {}", dir.display())),
    }
}

/// Runs `command` with what it prints in `log`.
fn logged(command: &mut std::process::Command, log: &Path) -> Result<std::process::ExitStatus> {
    let file = File::create(log).with_context(|| format!("writing {}", log.display()))?;
    command
        .stdout(file.try_clone()?)
        .stderr(file)
        .status()
        .context("running a command")
}

/// Runs the harnesses `names` in the worktree, each with what it is likely
/// to take in MiB (`budget::estimate`), at most `jobs` at a time, logging to
/// `run{suffix}.log`; the harnesses that finished, with their verdicts and
/// what each took (`Measure`). Each harness's results are left in
/// `result_output_dir/NAME`. One `cargo kani` per harness, all under the
/// memory cap: Kani's driver keeps the results of every harness it ran, the
/// covers' traces among them, until it ends, and the mode 3 harnesses' took
/// it past 6 GB. This tool runs them (`batch`), in the cap's scope, niced
/// and on `KANI_CORES`.
pub fn run_batch(
    config: &Config,
    names: &[(String, u64)],
    jobs: usize,
    suffix: &str,
) -> Result<Vec<harnesses::Ran>> {
    let log = config.logs.join(format!("run{suffix}.log"));
    let one = config.logs.join(format!("one{suffix}"));
    fs::create_dir_all(&config.logs)?;
    match fs::remove_dir_all(&one) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e.into()),
        _ => {}
    }
    fs::create_dir(&one)?;
    let mut list = String::new();
    for (name, mib) in names {
        let _ = writeln!(list, "{name}\t{mib}");
    }
    fs::write(one.join("names"), list)?;
    if names.is_empty() {
        return Ok(Vec::new());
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
    let mut ran = Vec::new();
    for (name, _) in names {
        if let Ok(text) = fs::read(one.join(format!("{name}.log"))) {
            all.write_all(&text)?;
            let measure = fs::read_to_string(one.join(format!("{name}.measure")))
                .ok()
                .and_then(|text| Measure::parse(&text));
            ran.extend(
                harnesses::verdicts(&String::from_utf8_lossy(&text))
                    .into_iter()
                    .map(|mut r| {
                        r.measure = measure;
                        r
                    }),
            );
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
}

impl Measure {
    /// As the batch writes it to `NAME.measure`: the four, tab-separated.
    fn line(&self) -> String {
        format!(
            "{}\t{}\t{}\t{}\n",
            self.peak_mib, self.cpu, self.wall, self.at_once
        )
    }

    fn parse(text: &str) -> Option<Self> {
        let mut f = text.trim().split('\t');
        let mut next = || f.next()?.parse::<u64>().ok();
        Some(Self {
            peak_mib: next()?,
            cpu: next()?,
            wall: next()?,
            at_once: usize::try_from(next()?).ok()?,
        })
    }
}

/// The harnesses a batch has started and finished, the MiB their estimates
/// take of the cap, and the most running at once while each ran.
struct Running {
    started: Vec<bool>,
    finished: Vec<bool>,
    count: usize,
    mib: u64,
    at_once: Vec<usize>,
}

impl Running {
    fn new(n: usize) -> Self {
        Self {
            started: vec![false; n],
            finished: vec![false; n],
            count: 0,
            mib: 0,
            at_once: vec![0; n],
        }
    }

    /// Harness `i` starts, taking `mib` of the cap: each one running sees
    /// one more beside it.
    fn start(&mut self, i: usize, mib: u64) {
        self.started[i] = true;
        self.count += 1;
        self.mib += mib;
        for j in 0..self.started.len() {
            if self.started[j] && !self.finished[j] {
                self.at_once[j] = self.at_once[j].max(self.count);
            }
        }
    }

    /// Harness `i` ends, giving back `mib`.
    fn finish(&mut self, i: usize, mib: u64) {
        self.finished[i] = true;
        self.count -= 1;
        self.mib -= mib;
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
/// scope): the harnesses of `DIR/names` (each with its estimate in MiB), in
/// their order, at most `JOBS` at a time, each started when its estimate
/// fits `CAP` MiB beside those running (`0`: no cap to schedule by), each
/// `cargo kani` logging to `DIR/NAME.log` and what it took to
/// `DIR/NAME.measure` (`Measure`).
pub fn batch(config: &Config, args: &[String]) -> Result<ExitCode> {
    let [dir, jobs, cap] = args else {
        bail!("usage: batch DIR JOBS CAP");
    };
    let dir = PathBuf::from(dir);
    let jobs: usize = jobs.parse().context("the batch's jobs")?;
    let cap: u64 = cap.parse().context("the batch's cap")?;
    let mut names = Vec::new();
    let mut estimates = Vec::new();
    for line in fs::read_to_string(dir.join("names"))?.lines() {
        let (name, mib) = line.split_once('\t').unwrap_or((line, "0"));
        names.push(name.to_owned());
        estimates.push(mib.parse::<u64>().context("a harness's estimate")?);
    }
    let running = Mutex::new(Running::new(names.len()));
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
                    r.start(i, estimates[i]);
                    drop(r);
                    let name = &names[i];
                    let mut kani = config.command("cargo");
                    kani.args(["kani", "-p", "ceres-core", "--harness", name, "--exact"])
                        .args(["-j", "1", "--output-format", "terse"])
                        .args(["-Z", "unstable-options", "--output-into-files"])
                        .args(["--solver", &config.solver])
                        .args(config.flags());
                    let took = measured(&mut kani, &dir.join(format!("{name}.log")));
                    let mut r = lock();
                    r.finish(i, estimates[i]);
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
                            };
                            let _ = fs::write(dir.join(format!("{name}.measure")), measure.line());
                        }
                        Err(e) => eprintln!("{name}: {e:#}"),
                    }
                }
            });
        }
    });
    Ok(ExitCode::SUCCESS)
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
        let mut r = Running::new(started.len());
        r.started = started.to_vec();
        r.count = started.iter().filter(|&&s| s).count();
        r.mib = mib;
        r
    }

    #[test]
    fn each_harness_keeps_the_most_running_beside_it() {
        let mut r = Running::new(3);
        r.start(0, 10);
        r.start(1, 10);
        r.finish(1, 10);
        r.start(2, 10);
        r.finish(0, 10);
        r.finish(2, 10);
        assert_eq!(r.at_once, [2, 2, 2]);
        assert_eq!((r.count, r.mib), (0, 0));
        let mut r = Running::new(2);
        r.start(0, 10);
        r.finish(0, 10);
        r.start(1, 10);
        assert_eq!(r.at_once, [1, 1]);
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
        };
        assert_eq!(Measure::parse(&m.line()), Some(m));
        assert_eq!(Measure::parse("1\t2"), None);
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
