//! The harnesses of ceres-core, and the verdicts Kani gives them.

use {
    anyhow::{Context, Result},
    std::path::{Path, PathBuf},
};

/// The harnesses under `src` (ceres-core's), by their full names: each
/// function after a `#[kani::proof]`, with the module its file is. The files
/// in their paths' order (as bytes), the harnesses in each file's.
pub fn find(src: &Path) -> Result<Vec<String>> {
    let mut files = Vec::new();
    rust_files(src, &mut files)?;
    let mut found: Vec<(String, String)> = Vec::new();
    for file in files {
        let text = std::fs::read_to_string(&file)
            .with_context(|| format!("reading {}", file.display()))?;
        if !text.contains("#[kani::proof]") {
            continue;
        }
        let rel = file
            .strip_prefix(src)
            .unwrap_or(&file)
            .to_string_lossy()
            .into_owned();
        found.push((rel, text));
    }
    found.sort_by(|a, b| a.0.cmp(&b.0));
    let mut names = Vec::new();
    for (rel, text) in &found {
        let module = module_of(rel);
        names.extend(in_file(text).into_iter().map(|name| {
            if module.is_empty() {
                name
            } else {
                format!("{module}::{name}")
            }
        }));
    }
    Ok(names)
}

/// The `.rs` files under `dir`.
fn rust_files(dir: &Path, out: &mut Vec<PathBuf>) -> Result<()> {
    for entry in std::fs::read_dir(dir).with_context(|| format!("reading {}", dir.display()))? {
        let path = entry?.path();
        if path.is_dir() {
            rust_files(&path, out)?;
        } else if path.extension().is_some_and(|e| e == "rs") {
            out.push(path);
        }
    }
    Ok(())
}

/// A file's module, from its path under `src`: `a/b.rs` and `a/b/mod.rs`
/// are `a::b`, `lib.rs` the crate's root.
fn module_of(rel: &str) -> String {
    let path = rel.strip_suffix(".rs").unwrap_or(rel);
    let path = path.strip_suffix("/mod").unwrap_or(path);
    if path == "lib" {
        String::new()
    } else {
        path.replace('/', "::")
    }
}

/// The functions after a `#[kani::proof]` in a file's text: the first line
/// after it that declares one (`fn`, `pub fn`, `pub(crate) fn`).
fn in_file(text: &str) -> Vec<String> {
    let mut names = Vec::new();
    let mut proof = false;
    for line in text.lines() {
        if line.contains("#[kani::proof]") {
            proof = true;
        } else if proof && declares_fn(line) {
            // After the last `fn `, up to the parameters.
            let name = &line[line.rfind("fn ").map_or(0, |at| at + 3)..];
            names.push(name.split('(').next().unwrap_or(name).to_owned());
            proof = false;
        }
    }
    names
}

/// The line declares a function: `fn `, after `pub ` or `pub(word) `.
fn declares_fn(line: &str) -> bool {
    let rest = line.trim_start();
    let rest = match rest.strip_prefix("pub") {
        Some(after) => {
            if let Some(r) = after.strip_prefix(' ') {
                r
            } else if let Some(r) = after.strip_prefix('(')
                && let Some(close) = r.find(')')
                && close > 0
                && r[..close].bytes().all(|b| b.is_ascii_lowercase())
                && let Some(r) = r[close + 1..].strip_prefix(' ')
            {
                r
            } else {
                return false;
            }
        }
        None => rest,
    };
    rest.starts_with("fn ")
}

/// A harness that Kani finished: its verdict (`pass` or `fail`), its
/// seconds, rounded, and what it took, where its batch measured it
/// (`batch::run_batch`).
#[derive(Debug, PartialEq, Eq)]
pub struct Ran {
    pub name: String,
    pub verdict: String,
    pub seconds: String,
    pub measure: Option<crate::batch::Measure>,
    /// The solver its job named, where it named one.
    pub solver: Option<String>,
}

/// The harnesses Kani's terse output finished, one each per
/// `Verification Time:`, named by the `Checking harness` before it (that
/// of its thread, with several).
pub fn verdicts(log: &str) -> Vec<Ran> {
    let mut running: std::collections::HashMap<String, String> = std::collections::HashMap::new();
    let mut last = String::new();
    let mut verdict = String::new();
    let mut ran = Vec::new();
    for line in log.lines() {
        let fields: Vec<&str> = line.split_whitespace().collect();
        if line.contains("Checking harness") && thread_checking(line) {
            running.insert(fields[1].to_owned(), harness_of(&fields));
            continue;
        }
        if line.starts_with("Checking harness") {
            running.insert("one".to_owned(), harness_of(&fields));
            "one".clone_into(&mut last);
            continue;
        }
        if thread_alone(line) {
            fields[1].clone_into(&mut last);
            continue;
        }
        if line.contains("VERIFICATION:- ") {
            verdict = if fields.get(1) == Some(&"SUCCESSFUL") {
                "pass".to_owned()
            } else {
                "fail".to_owned()
            };
        }
        if line.starts_with("Verification Time:") {
            let time = fields.get(2).copied().unwrap_or_default();
            let seconds: f64 = time
                .strip_suffix('s')
                .unwrap_or(time)
                .parse()
                .unwrap_or(0.0);
            ran.push(Ran {
                name: running.get(&last).cloned().unwrap_or_default(),
                verdict: verdict.clone(),
                seconds: format!("{seconds:.0}"),
                measure: None,
                solver: None,
            });
        }
    }
    ran
}

/// The harness a `Checking harness NAME...` line names.
fn harness_of(fields: &[&str]) -> String {
    let name = fields.last().copied().unwrap_or_default();
    name.strip_suffix("...").unwrap_or(name).to_owned()
}

/// `Thread N: Checking harness`, anywhere in the line.
fn thread_checking(line: &str) -> bool {
    line.match_indices("Thread ").any(|(at, _)| {
        let rest = &line[at + 7..];
        let n = rest.bytes().take_while(u8::is_ascii_digit).count();
        n > 0 && rest[n..].starts_with(": Checking harness")
    })
}

/// `Thread N:` alone on its line (but spaces).
fn thread_alone(line: &str) -> bool {
    line.strip_prefix("Thread ").is_some_and(|rest| {
        let n = rest.bytes().take_while(u8::is_ascii_digit).count();
        n > 0
            && rest[n..]
                .strip_prefix(':')
                .is_some_and(|r| r.bytes().all(|b| b == b' '))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn modules_of_files() {
        assert_eq!(module_of("lib.rs"), "");
        assert_eq!(module_of("ppu/display/glue/mod.rs"), "ppu::display::glue");
        assert_eq!(
            module_of("ppu/display/glue/proofs.rs"),
            "ppu::display::glue::proofs"
        );
    }

    #[test]
    fn the_function_after_each_proof() {
        let text = "\
#[kani::proof]
#[kani::unwind(12)]
fn a() {}
fn not_one() {}
    #[kani::proof]
    pub(crate) fn b<T>(x: T) {}
vblank_stubs! {
    /// Line 143.
    #[kani::proof]
    fn c() {
        let f = |x| x;
    }
}
";
        assert_eq!(in_file(text), ["a", "b<T>", "c"]);
        assert!(!declares_fn("pub(Crate) fn x()"));
        assert!(declares_fn("pub fn x()"));
    }

    #[test]
    fn terse_output_gives_each_harness_its_verdict() {
        let one = "\
Checking harness ppu::bisim::netlist_rest_reset...
VERIFICATION RESULT:
 ** 0 of 1704 failed
VERIFICATION:- SUCCESSFUL
Verification Time: 3.7558122s
";
        assert_eq!(
            verdicts(one),
            [Ran {
                name: "ppu::bisim::netlist_rest_reset".to_owned(),
                verdict: "pass".to_owned(),
                seconds: "4".to_owned(),
                measure: None,
                solver: None,
            }]
        );
        let threads = "\
Thread 1: Checking harness a...
Thread 2: Checking harness b...
Thread 2:
VERIFICATION:- FAILED
Verification Time: 10.4s
Thread 1:
VERIFICATION:- SUCCESSFUL
Verification Time: 2s
";
        let got: Vec<(String, String, String)> = verdicts(threads)
            .into_iter()
            .map(|r| (r.name, r.verdict, r.seconds))
            .collect();
        assert_eq!(
            got,
            [
                ("b".to_owned(), "fail".to_owned(), "10".to_owned()),
                ("a".to_owned(), "pass".to_owned(), "2".to_owned()),
            ]
        );
    }
}
