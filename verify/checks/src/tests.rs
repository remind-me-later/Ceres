use super::*;

/// A repository of its own, with one file a check and a table.
fn repository(name: &str) -> PathBuf {
    let root = env::temp_dir().join(format!("ceres-checks-{name}-{}", std::process::id()));
    drop(fs::remove_dir_all(&root));
    fs::create_dir_all(root.join("verify/checks")).expect("the directory");
    fs::write(root.join(".gitignore"), "target\n").expect("a file");
    fs::write(root.join("a.rs"), "a").expect("a file");
    fs::write(root.join("b.lean"), "b").expect("a file");
    fs::write(
        root.join(TABLE),
        r#"
unread = ["verify/", ".gitignore"]
[[check]]
id = "rust"
run = "grep -q a a.rs"
reads = ["*.rs"]
seconds = 1
[[check]]
id = "lean"
run = "true"
reads = ["*.lean"]
needs = ["rust"]
seconds = 100
[[check]]
id = "edits"
run = "echo >>a.rs"
reads = ["*.rs"]
seconds = 1
"#,
    )
    .expect("the table");
    output(Command::new("git").args(["init", "-q"]).current_dir(&root)).expect("git init");
    root
}

fn standing(root: &Path, id: &str) -> Standing {
    let table = Table::read(root).expect("the table");
    let check = table.check.iter().find(|c| c.id == id).expect("the check");
    check.standing(root).expect("its standing")
}

fn ids(id: &str) -> Vec<String> {
    vec![id.to_owned()]
}

#[test]
fn a_check_is_stale_until_run_and_after_its_files_change() {
    let root = repository("stale");
    let table = Table::read(&root).expect("the table");
    assert_eq!(standing(&root, "rust"), Standing::Stale);
    // It needs a check that has not run.
    assert!(run(&table, &root, &ids("lean")).is_err());
    assert!(run(&table, &root, &ids("rust")).expect("a run"));
    assert_eq!(standing(&root, "rust"), Standing::Passed);
    assert!(run(&table, &root, &ids("lean")).expect("a run"));
    // A new file stales its check alone; the same content again does not.
    fs::write(root.join("c.rs"), "c").expect("a file");
    assert_eq!(standing(&root, "rust"), Standing::Stale);
    assert_eq!(standing(&root, "lean"), Standing::Passed);
    fs::remove_file(root.join("c.rs")).expect("the file");
    assert_eq!(standing(&root, "rust"), Standing::Passed);
    fs::remove_dir_all(&root).expect("the directory");
}

#[test]
fn a_failure_is_recorded_and_an_edit_as_it_runs_is_not() {
    let root = repository("fail");
    let table = Table::read(&root).expect("the table");
    assert!(!run(&table, &root, &ids("edits")).expect("a run"));
    assert_eq!(standing(&root, "edits"), Standing::Stale);
    fs::write(root.join("a.rs"), "z").expect("a file");
    assert!(!run(&table, &root, &ids("rust")).expect("a run"));
    assert_eq!(standing(&root, "rust"), Standing::Failed);
    fs::remove_dir_all(&root).expect("the directory");
}

#[test]
fn a_file_no_check_reads_is_named() {
    let root = repository("unread");
    let table = Table::read(&root).expect("the table");
    let none: [&str; 0] = [];
    assert_eq!(table.unclaimed(&root).expect("a list"), none);
    fs::write(root.join("d.py"), "d").expect("a file");
    assert_eq!(table.unclaimed(&root).expect("a list"), ["d.py"]);
    fs::remove_dir_all(&root).expect("the directory");
}

/// A repository with a commit and a table of its own: each check that runs
/// adds its name to `target/ran`.
fn committed(name: &str, checks: &str) -> (PathBuf, Table) {
    let root = repository(name);
    fs::write(
        root.join(TABLE),
        format!("unread = [\"verify/\", \".gitignore\"]\n{checks}"),
    )
    .expect("the table");
    for args in [
        &["config", "user.name", "a test"] as &[&str],
        &["config", "user.email", "test@example.com"],
        &["config", "commit.gpgsign", "false"],
        &["add", "-A"],
        &["commit", "-q", "-m", "start"],
    ] {
        git(&root, args).expect("git");
    }
    fs::create_dir_all(root.join("target")).expect("the directory");
    let table = Table::read(&root).expect("the table");
    (root, table)
}

fn check(id: &str, run: &str, more: &str) -> String {
    format!("[[check]]\nid = \"{id}\"\nrun = \"echo {id} >>target/ran; {run}\"\n{more}\n")
}

fn ran(root: &Path) -> Vec<String> {
    let text = fs::read_to_string(root.join("target/ran")).unwrap_or_default();
    text.lines().map(str::to_owned).collect()
}

fn subjects(root: &Path) -> Vec<String> {
    let log = git(root, &["log", "--format=%s"]).expect("the log");
    log.lines().map(str::to_owned).collect()
}

#[test]
fn go_runs_the_cheapest_first_and_stops_at_a_failure() {
    let rust = "reads = [\"*.rs\"]";
    let (root, table) = committed(
        "go",
        &[
            check("slow", "true", &format!("{rust}\nseconds = 90")),
            check("quick", "grep -q a a.rs", &format!("{rust}\nseconds = 1")),
            check(
                "rare",
                "true",
                &format!("{rust}\nseconds = 1\nmilestone = true"),
            ),
            check(
                "last",
                "true",
                "reads = [\"*.lean\"]\nafter = [\"slow\"]\nseconds = 1",
            ),
        ]
        .concat(),
    );
    fs::write(root.join("a.rs"), "z").expect("a file");
    assert!(!go(&table, &root, &mut Aside::default()).expect("a run"));
    assert_eq!(ran(&root), ["quick"]);
    // Failed on these very files: not run again.
    assert!(!go(&table, &root, &mut Aside::default()).expect("a run"));
    assert_eq!(ran(&root), ["quick"]);
    fs::write(root.join("a.rs"), "a").expect("a file");
    assert!(go(&table, &root, &mut Aside::default()).expect("a run"));
    assert_eq!(ran(&root), ["quick", "quick", "slow", "last"]);
    let options = ["--with", "rare"].map(str::to_owned);
    let mut with = aside(&table, &options).expect("the options");
    assert!(go(&table, &root, &mut with).expect("a run"));
    assert_eq!(ran(&root), ["quick", "quick", "slow", "last", "rare"]);
    fs::remove_dir_all(&root).expect("the directory");
}

#[test]
fn commit_leaves_what_measures_head_until_after_it() {
    // `probe` records the commit's content of a.rs; `counts` copies the record
    // into a document, and `strict` wants them alike but while it is left.
    let (root, table) = committed(
        "commit",
        &[
            check(
                "probe",
                "git show HEAD:a.rs >b.lean",
                "reads = [\"*.rs\"]\nfresh = \"cmp -s a.rs b.lean\"\n\
                 on_head = \"chore: record the probe\"\nseconds = 9",
            ),
            check(
                "counts",
                "cp b.lean c.md",
                "reads = [\"*.lean\", \"*.md\"]\nafter = [\"probe\"]\nwrites = true\nseconds = 1",
            ),
            check(
                "strict",
                "[ -n \\\"$PROBE_LATER\\\" ] || cmp -s a.rs c.md",
                "reads = [\"*.rs\", \"*.md\"]\nafter = [\"counts\", \"probe\"]\nseconds = 1",
            ),
        ]
        .concat(),
    );
    fs::write(root.join("c.md"), "").expect("a file");
    git(&root, &["add", "-A"]).expect("git add");
    fs::write(root.join("a.rs"), "new").expect("a file");
    let message = root.join("target/message");
    let mut none = Aside::default();
    // The message has to say what it leaves.
    fs::write(&message, "feat: new\n").expect("the message");
    assert!(commit(&table, &root, &message, &mut none).is_err());
    assert_eq!(ran(&root), [""; 0]);
    fs::write(&message, "feat: new\n\nThe probe follows.\n\nBy: a test\n").expect("the message");
    // And a new file is added or removed by hand.
    fs::write(root.join("d.rs"), "d").expect("a file");
    assert!(commit(&table, &root, &message, &mut Aside::default()).is_err());
    fs::remove_file(root.join("d.rs")).expect("the file");
    assert!(commit(&table, &root, &message, &mut Aside::default()).expect("a commit"));
    assert_eq!(
        ran(&root),
        ["counts", "strict", "probe", "counts", "strict"]
    );
    assert_eq!(
        subjects(&root),
        ["chore: record the probe", "feat: new", "start"]
    );
    let record = git(&root, &["log", "-1", "--format=%b"]).expect("the log");
    assert!(
        record.contains("(feat: new)") && record.contains("By: a test"),
        "{record}"
    );
    assert_eq!(git(&root, &["show", "HEAD:c.md"]).expect("the file"), "new");
    assert_eq!(
        git(&root, &["status", "--porcelain"]).expect("the status"),
        ""
    );
    fs::remove_dir_all(&root).expect("the directory");
}

#[test]
fn a_failure_or_a_bad_message_commits_nothing() {
    let (root, mut table) = committed(
        "refused",
        &check(
            "rust",
            "grep -q a a.rs",
            "reads = [\"*.rs\", \"*.lean\"]\nseconds = 1",
        ),
    );
    table.message = Some("git log -1 --format=%s $COMMIT | grep -q '^feat'".to_owned());
    fs::write(root.join("a.rs"), "z").expect("a file");
    let message = root.join("target/message");
    fs::write(&message, "new\n").expect("the message");
    assert!(commit(&table, &root, &message, &mut Aside::default()).is_err());
    assert_eq!(ran(&root), [""; 0]);
    fs::write(&message, "feat: new\n").expect("the message");
    assert!(!commit(&table, &root, &message, &mut Aside::default()).expect("a run"));
    assert_eq!(ran(&root), ["rust"]);
    assert_eq!(subjects(&root), ["start"]);
    fs::remove_dir_all(&root).expect("the directory");
}

/// The repository's own table: each file is read by a check or named in
/// `unread`, and each check reads some file.
#[test]
fn the_table_leaves_no_file_out() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
    let table = Table::read(&root).expect("the table");
    let unclaimed = table.unclaimed(&root).expect("a list");
    assert!(unclaimed.is_empty(), "no check reads {unclaimed:?}");
    for c in &table.check {
        for spec in &c.reads {
            let found = files(&root, std::slice::from_ref(spec)).expect("a list");
            assert!(!found.is_empty(), "{}: no file matches {spec}", c.id);
        }
    }
}
