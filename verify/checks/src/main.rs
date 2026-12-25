//! Which of the repository's checks a change has made stale, from one table
//! (`checks.toml`): what each check runs, the files it reads and the checks
//! it needs first.
//!
//! A check's key is the hash of the files it reads. Its last run is recorded
//! with the key it had, a failure as well as a pass, and counts only if the key
//! was the same as it started and as it ended. A check on another's output
//! (Lean's build, on the translation) reads the output itself, so one that has
//! not changed stales nothing after it. Checks that keep a record of their own
//! (Kani, the reach probe) are asked.

use {
    anyhow::{Context as _, Result, bail, ensure},
    serde::Deserialize,
    std::{
        collections::{BTreeMap, BTreeSet},
        env, fs,
        io::Write as _,
        path::{Path, PathBuf},
        process::{Command, ExitCode, Stdio},
        time::Instant,
    },
};

const TABLE: &str = "verify/checks/checks.toml";
const RECORDS: &str = "target/checks";
const HELP: &str = "\
usage: checks.sh [COMMAND]
  (none)     the stale checks, cheapest first; exits 1 if there is one
  all        every check, fresh or stale
  run ID...  runs checks and records how they went, each after what it needs
  go [OPTION...]
             runs the stale checks, cheapest first, until one fails; one that
             measures HEAD waits while the files it reads are uncommitted
  commit FILE [OPTION...]
             go, then commits the tracked files with the message FILE (a path
             from the root); then runs what waited for HEAD, and commits its
             record
options:
  --with ID  runs a milestone's check too
  --later ID leaves a check until after the commit
  --but ID   leaves it out; the message names it, and one left for later";

/// The table.
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Table {
    /// Files no check reads, as git's pathspecs.
    unread: Vec<String>,
    /// What checks a commit's message, by `sh`: `$COMMIT` is one that holds it
    /// alone.
    #[serde(default)]
    message: Option<String>,
    check: Vec<Check>,
}

/// A check.
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Check {
    id: String,
    /// What it runs, by `sh`.
    run: String,
    /// The files it reads, as git's pathspecs.
    reads: Vec<String>,
    /// What else its result depends on: a command's output, in its key.
    #[serde(default)]
    with: Option<String>,
    /// The command that says whether its own record is fresh, by its exit
    /// status: such a check has no key.
    #[serde(default)]
    fresh: Option<String>,
    /// The checks whose pass its result needs to mean anything.
    #[serde(default)]
    needs: Vec<String>,
    /// The checks worth running before it, though it does not need them.
    #[serde(default)]
    after: Vec<String>,
    /// It measures HEAD and not the working tree, so it follows the commit:
    /// the subject of the commit of its record.
    #[serde(default)]
    on_head: Option<String>,
    /// It runs at milestones of the work, not at every change: `go` leaves it
    /// out unless asked.
    #[serde(default)]
    milestone: bool,
    /// It writes some of the files it reads: a pass is of what it leaves.
    #[serde(default)]
    writes: bool,
    /// About how long it takes, in seconds.
    seconds: u32,
}

/// The checks a run leaves out or adds, by their ids.
#[derive(Default)]
struct Aside {
    /// Those of a milestone to run.
    with: BTreeSet<String>,
    /// Those that follow the commit.
    later: BTreeSet<String>,
    /// Those not run at all.
    but: BTreeSet<String>,
}

impl Aside {
    fn has(&self, id: &str) -> bool {
        self.later.contains(id) || self.but.contains(id)
    }

    /// The checks that measure HEAD wait for the commit while what they read is
    /// not in it.
    fn wait_for_head(&mut self, table: &Table, root: &Path) -> Result<()> {
        for c in table.check.iter().filter(|c| c.on_head.is_some()) {
            if !self.has(&c.id) && c.standing(root)? != Standing::Passed && c.uncommitted(root)? {
                println!("{}: after the commit", c.id);
                self.later.insert(c.id.clone());
            }
        }
        Ok(())
    }
}

/// How a check stands.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Standing {
    Passed,
    /// It failed on these very files: running it again tells nothing.
    Failed,
    Stale,
}

fn shell(root: &Path, command: &str) -> Command {
    let mut c = Command::new("sh");
    c.arg("-c")
        .arg(command)
        .current_dir(root)
        .stdin(Stdio::null());
    c
}

fn output(command: &mut Command) -> Result<String> {
    let out = command.stderr(Stdio::inherit()).output()?;
    ensure!(out.status.success(), "{command:?}: {}", out.status);
    Ok(String::from_utf8(out.stdout)?)
}

/// The repository's files that match `specs`, tracked or new.
fn files(root: &Path, specs: &[String]) -> Result<Vec<String>> {
    let listed = output(
        Command::new("git")
            .args([
                "ls-files",
                "-z",
                "--cached",
                "--others",
                "--exclude-standard",
                "--",
            ])
            .args(specs)
            .current_dir(root),
    )?;
    let sorted: BTreeSet<_> = listed.split_terminator('\0').map(str::to_owned).collect();
    // A file deleted but not yet staged is listed still.
    Ok(sorted
        .into_iter()
        .filter(|f| root.join(f).is_file())
        .collect())
}

/// The hash of `text`, git's.
fn hash(root: &Path, args: &[&str], text: &str) -> Result<String> {
    let mut child = Command::new("git")
        .arg("hash-object")
        .args(args)
        .current_dir(root)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    let mut stdin = child.stdin.take().context("no stdin")?;
    let text = text.to_owned();
    // Written beside the read: git answers a path at a time.
    let writer = std::thread::spawn(move || stdin.write_all(text.as_bytes()));
    let out = child.wait_with_output()?;
    writer.join().ok().context("the writer panicked")??;
    ensure!(out.status.success(), "git hash-object: {}", out.status);
    Ok(String::from_utf8(out.stdout)?)
}

impl Check {
    /// The checks that come before it.
    fn before(&self) -> impl Iterator<Item = &String> {
        self.needs.iter().chain(&self.after)
    }

    /// Whether a file it reads is not as HEAD has it.
    fn uncommitted(&self, root: &Path) -> Result<bool> {
        let changed = output(
            Command::new("git")
                .args(["status", "--porcelain", "--"])
                .args(&self.reads)
                .current_dir(root),
        )?;
        Ok(!changed.is_empty())
    }

    /// What its result is of: the files it reads, its command, and `with`'s
    /// output.
    fn key(&self, root: &Path) -> Result<String> {
        let files = files(root, &self.reads)?;
        ensure!(!files.is_empty(), "{}: reads no file", self.id);
        let paths = files.join("\n") + "\n";
        let mut text = hash(root, &["--stdin-paths"], &paths)?;
        text += &paths;
        text += &self.run;
        if let Some(with) = &self.with {
            text += &output(&mut shell(root, with))?;
        }
        Ok(hash(root, &["--stdin"], &text)?.trim().to_owned())
    }

    fn record(&self, root: &Path) -> PathBuf {
        root.join(RECORDS).join(&self.id)
    }

    fn standing(&self, root: &Path) -> Result<Standing> {
        if let Some(fresh) = &self.fresh {
            let ok = shell(root, fresh)
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status()?
                .success();
            return Ok(if ok {
                Standing::Passed
            } else {
                Standing::Stale
            });
        }
        let Ok(record) = fs::read_to_string(self.record(root)) else {
            return Ok(Standing::Stale);
        };
        let key = self.key(root)?;
        Ok(match record.trim().split_once(' ') {
            Some((k, "pass")) if k == key => Standing::Passed,
            Some((k, "fail")) if k == key => Standing::Failed,
            _ => Standing::Stale,
        })
    }

    /// Runs it, and records how it went if its files are still the same and
    /// none of the checks before it is `aside`. Its command has `ID_LATER` set
    /// for each check that follows the commit.
    fn run(&self, root: &Path, aside: &Aside) -> Result<bool> {
        let before = self.key(root)?;
        let start = Instant::now();
        println!("{}: {}", self.id, self.run);
        let later = aside
            .later
            .iter()
            .map(|id| (id.to_uppercase().replace('-', "_") + "_LATER", "1"));
        let passed = shell(root, &self.run).envs(later).status()?.success();
        let took = start.elapsed().as_secs();
        let word = if passed { "pass" } else { "fail" };
        println!("{}: {word} ({took} s)", self.id);
        if self.fresh.is_some() {
            return Ok(passed);
        }
        let key = self.key(root)?;
        if key != before && !(self.writes && passed) {
            println!("{}: its files changed as it ran: not recorded", self.id);
            return Ok(false);
        }
        if self.before().any(|id| aside.has(id)) {
            return Ok(passed);
        }
        fs::create_dir_all(root.join(RECORDS))?;
        fs::write(self.record(root), format!("{key} {word}\n"))?;
        Ok(passed)
    }
}

impl Table {
    fn read(root: &Path) -> Result<Self> {
        let text = fs::read_to_string(root.join(TABLE)).context(TABLE)?;
        let table: Self = toml::from_str(&text).context(TABLE)?;
        let mut seen = BTreeSet::new();
        for c in &table.check {
            // The table's order is one the checks can run in.
            for n in c.before() {
                ensure!(seen.contains(n), "{}: {n} is not a check above it", c.id);
            }
            ensure!(seen.insert(c.id.clone()), "{}: twice", c.id);
        }
        Ok(table)
    }

    /// The files neither a check reads nor `unread` names.
    fn unclaimed(&self, root: &Path) -> Result<Vec<String>> {
        let mut claimed: BTreeSet<_> = files(root, &self.unread)?.into_iter().collect();
        for c in &self.check {
            claimed.extend(files(root, &c.reads)?);
        }
        Ok(files(root, &[])?
            .into_iter()
            .filter(|f| !claimed.contains(f))
            .collect())
    }

    /// Each check with how it stands, in the table's order.
    fn standings(&self, root: &Path) -> Result<Vec<(&Check, Standing)>> {
        self.check
            .iter()
            .map(|c| Ok((c, c.standing(root)?)))
            .collect()
    }
}

fn time(seconds: u32) -> String {
    if seconds < 60 {
        format!("{seconds} s")
    } else {
        format!("{} min", seconds.div_ceil(60))
    }
}

fn list(table: &Table, root: &Path, all: bool) -> Result<bool> {
    let standings = table.standings(root)?;
    let passed: BTreeSet<_> = standings
        .iter()
        .filter(|(_, s)| *s == Standing::Passed)
        .map(|(c, _)| c.id.as_str())
        .collect();
    let mut shown: Vec<_> = standings
        .iter()
        .filter(|(_, s)| all || *s != Standing::Passed)
        .collect();
    let waits = |c: &Check| -> Vec<String> {
        c.needs
            .iter()
            .filter(|n| !passed.contains(n.as_str()))
            .cloned()
            .collect()
    };
    // What can run now, cheapest first, then what waits for another.
    shown.sort_by_key(|(c, _)| (!waits(c).is_empty(), c.seconds));
    for (c, s) in &shown {
        let word = match s {
            Standing::Passed => "fresh",
            Standing::Failed => "FAILED",
            Standing::Stale => "stale",
        };
        let mut note = String::new();
        let waits = waits(c);
        if !waits.is_empty() {
            note = format!("  needs {}", waits.join(", "));
        } else if *s != Standing::Passed {
            let first: Vec<_> = c
                .after
                .iter()
                .filter(|n| !passed.contains(n.as_str()))
                .cloned()
                .collect();
            if c.milestone {
                "  at a milestone".clone_into(&mut note);
            } else if !first.is_empty() {
                note = format!("  better after {}", first.join(", "));
            }
        }
        println!("{word:<7}{:<14}{:>7}{note}", c.id, time(c.seconds));
    }
    let unclaimed = table.unclaimed(root)?;
    for f in &unclaimed {
        println!("no check reads {f}: add it to one in {TABLE}, or to `unread`");
    }
    Ok(standings.len() == passed.len() && unclaimed.is_empty())
}

fn run(table: &Table, root: &Path, ids: &[String]) -> Result<bool> {
    ensure!(!ids.is_empty(), "run what?\n{HELP}");
    for id in ids {
        ensure!(table.check.iter().any(|c| c.id == *id), "no check {id}");
    }
    let mut ok = true;
    for c in table.check.iter().filter(|c| ids.contains(&c.id)) {
        for n in &c.needs {
            let need = table
                .check
                .iter()
                .find(|c| c.id == *n)
                .context("read checked it")?;
            if need.standing(root)? != Standing::Passed {
                bail!("{} needs {n}, which has not passed on these files", c.id);
            }
        }
        ok &= c.run(root, &Aside::default())?;
    }
    Ok(ok)
}

/// Runs the checks that have not passed, each after those it names, the
/// cheapest of them first: a failure stops it, and costs what ran before.
fn go(table: &Table, root: &Path, aside: &mut Aside) -> Result<bool> {
    let unclaimed = table.unclaimed(root)?;
    ensure!(unclaimed.is_empty(), "no check reads {unclaimed:?}");
    aside.wait_for_head(table, root)?;
    for c in table.check.iter().filter(|c| c.milestone) {
        if !aside.with.contains(&c.id) && c.standing(root)? != Standing::Passed {
            println!("{}: due at the next milestone", c.id);
        }
    }
    // What passed here and is not recorded, a check before it aside.
    let mut passed: BTreeMap<&str, String> = BTreeMap::new();
    loop {
        let mut open = Vec::new();
        for (c, standing) in table.standings(root)? {
            if standing == Standing::Passed
                || aside.has(&c.id)
                || c.milestone && !aside.with.contains(&c.id)
            {
                continue;
            }
            if passed.get(c.id.as_str()) == Some(&c.key(root)?) {
                continue;
            }
            if standing == Standing::Failed {
                println!("{}: failed on these very files (run it to see)", c.id);
                return Ok(false);
            }
            open.push(c);
        }
        let blocked = |c: &Check| -> bool { c.before().any(|id| open.iter().any(|o| o.id == *id)) };
        // The table has no cycle, so one is free if any is open.
        let Some(next) = open
            .iter()
            .filter(|c| !blocked(c))
            .min_by_key(|c| c.seconds)
        else {
            return Ok(true);
        };
        if let Some(n) = next.needs.iter().find(|n| aside.has(n)) {
            bail!("{} needs {n}, which is left out", next.id);
        }
        if !next.run(root, aside)? {
            return Ok(false);
        }
        if next.fresh.is_some() && next.standing(root)? != Standing::Passed {
            println!("{}: ran, and is still stale", next.id);
            return Ok(false);
        }
        passed.insert(&next.id, next.key(root)?);
    }
}

fn git(root: &Path, args: &[&str]) -> Result<String> {
    output(Command::new("git").args(args).current_dir(root))
}

/// `go`, the commit, then what measures it and the commit of that record.
fn commit(table: &Table, root: &Path, file: &Path, aside: &mut Aside) -> Result<bool> {
    let text = fs::read_to_string(file).with_context(|| file.display().to_string())?;
    let path = file.to_str().context("the message's path")?;
    let new = git(root, &["ls-files", "--others", "--exclude-standard"])?;
    ensure!(new.is_empty(), "new files, to add or remove first:\n{new}");
    let changed = git(root, &["status", "--porcelain", "--untracked-files=no"])?;
    ensure!(!changed.is_empty(), "nothing to commit");
    if let Some(check) = &table.message {
        let held = git(
            root,
            &["commit-tree", "HEAD^{tree}", "-p", "HEAD", "-F", path],
        )?;
        let ok = shell(root, check).env("COMMIT", held.trim()).status()?;
        ensure!(ok.success(), "{path}: not a message to commit with");
    }
    aside.wait_for_head(table, root)?;
    for id in aside.later.iter().chain(&aside.but) {
        // Who runs the checks on this commit finds that one failing.
        ensure!(
            text.contains(id.as_str()),
            "{id} is left out, and {path} does not say so"
        );
    }
    if !go(table, root, aside)? {
        return Ok(false);
    }
    git(root, &["commit", "-q", "-a", "-F", path])?;
    print!("{}", git(root, &["log", "--oneline", "-1"])?);
    let mut records = Vec::new();
    for c in table.check.iter().filter(|c| aside.later.contains(&c.id)) {
        if !c.run(root, &Aside::default())? {
            return Ok(false);
        }
        records.extend(c.on_head.as_deref());
    }
    aside.later.clear();
    if !go(table, root, aside)? {
        return Ok(false);
    }
    let changed = git(root, &["status", "--porcelain"])?;
    if let Some(subject) = records.first()
        && !changed.is_empty()
    {
        let of = git(root, &["log", "-1", "--format=%h (%s)"])?;
        let trailers = git(root, &["interpret-trailers", "--parse", path])?;
        let body = format!("{subject}\n\nMeasured on {}.\n\n{trailers}", of.trim());
        git(root, &["commit", "-q", "-a", "-m", &body])?;
        print!("{}", git(root, &["log", "--oneline", "-1"])?);
    }
    Ok(true)
}

/// The options, `--but ID` and the like, as many as there are.
fn aside(table: &Table, args: &[String]) -> Result<Aside> {
    let mut aside = Aside::default();
    for pair in args.chunks(2) {
        let [option, id] = pair else {
            bail!("{HELP}");
        };
        ensure!(table.check.iter().any(|c| c.id == *id), "no check {id}");
        match option.as_str() {
            "--with" => aside.with.insert(id.clone()),
            "--later" => aside.later.insert(id.clone()),
            "--but" => aside.but.insert(id.clone()),
            _ => bail!("{HELP}"),
        };
    }
    Ok(aside)
}

fn main() -> Result<ExitCode> {
    let root =
        PathBuf::from(output(Command::new("git").args(["rev-parse", "--show-toplevel"]))?.trim());
    let args: Vec<String> = env::args().skip(1).collect();
    let table = Table::read(&root)?;
    let ok = match args.split_first().map(|(a, rest)| (a.as_str(), rest)) {
        None => list(&table, &root, false)?,
        Some(("all", [])) => list(&table, &root, true)?,
        Some(("run", ids)) => run(&table, &root, ids)?,
        Some(("go", options)) => go(&table, &root, &mut aside(&table, options)?)?,
        Some(("commit", [file, options @ ..])) => {
            let file = root.join(file);
            commit(&table, &root, &file, &mut aside(&table, options)?)?
        }
        Some(("help" | "--help", _)) => {
            println!("{HELP}");
            true
        }
        _ => bail!("{HELP}"),
    };
    Ok(if ok {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    })
}

#[cfg(test)]
mod tests;
