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
