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
            Mutex,
            atomic::{AtomicUsize, Ordering},
        },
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
        "runs: cap {}{}, {} at a time{}, {} of the CPU's{}",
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

/// Runs the harnesses `names` in the worktree, `jobs` at a time, logging to
/// `run{suffix}.log`; the harnesses that finished, with their verdicts. Each
/// harness's results are left in `result_output_dir/NAME`. One `cargo kani`
/// per harness, `jobs` at a time, all under the memory cap: Kani's driver
/// keeps the results of every harness it ran, the covers' traces among
/// them, until it ends, and the mode 3 harnesses' took it past 6 GB. This
/// tool runs them (`batch`), in the cap's scope, niced and on `KANI_CORES`.
pub fn run_batch(
    config: &Config,
    names: &[String],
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
    let list: String = names.iter().flat_map(|n| [n.as_str(), "\n"]).collect();
    fs::write(one.join("names"), list)?;
    if names.is_empty() {
        return Ok(Vec::new());
    }
    let mut args = vec![OsString::from("nice")];
    if let Some(cores) = &config.cores {
        args.extend(["taskset".into(), "-c".into(), cores.into()]);
    }
    args.push(std::env::current_exe()?.into());
    args.extend(["batch".into(), one.clone().into(), jobs.to_string().into()]);
    // A harness killed for its memory leaves no verdict, which the caller
    // reports.
    let _ = logged(config.capped(&args).current_dir(&config.wt), &log)?;
    let mut all = fs::OpenOptions::new().append(true).open(&log)?;
    let mut ran = Vec::new();
    for name in names {
        if let Ok(text) = fs::read(one.join(format!("{name}.log"))) {
            all.write_all(&text)?;
            ran.extend(harnesses::verdicts(&String::from_utf8_lossy(&text)));
        }
    }
    Ok(ran)
}

/// The batch's side (`batch DIR JOBS`, in the worktree, in the cap's
/// scope): the harnesses of `DIR/names`, `JOBS` at a time, each `cargo kani`
/// logging to `DIR/NAME.log`.
pub fn batch(config: &Config, args: &[String]) -> Result<ExitCode> {
    let [dir, jobs] = args else {
        bail!("usage: batch DIR JOBS");
    };
    let dir = PathBuf::from(dir);
    let jobs: usize = jobs.parse().context("the batch's jobs")?;
    let names: Vec<String> = fs::read_to_string(dir.join("names"))?
        .lines()
        .map(str::to_owned)
        .collect();
    let next = AtomicUsize::new(0);
    std::thread::scope(|scope| {
        for _ in 0..jobs.max(1) {
            scope.spawn(|| {
                while let Some(name) = names.get(next.fetch_add(1, Ordering::Relaxed)) {
                    let mut kani = config.command("cargo");
                    kani.args(["kani", "-p", "ceres-core", "--harness", name, "--exact"])
                        .args(["-j", "1", "--output-format", "terse"])
                        .args(["-Z", "unstable-options", "--output-into-files"])
                        .args(["--solver", &config.solver])
                        .args(config.flags());
                    if let Err(e) = logged(&mut kani, &dir.join(format!("{name}.log"))) {
                        eprintln!("{name}: {e:#}");
                    }
                }
            });
        }
    });
    Ok(ExitCode::SUCCESS)
}
