//! Every file of the Lean proofs is built: `Ceres.lean` and `Sketch.lean` reach
//! it by imports. `lake build` skips one they do not reach without a word, and
//! a proof that no longer holds stays unseen in it.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::Path;

use ceres_knowledge::facts;

/// The modules a Lean file imports.
fn imports(path: &Path) -> Vec<String> {
    let text = fs::read_to_string(path).expect("a Lean file");
    text.lines()
        .map(|l| l.strip_prefix("public ").unwrap_or(l))
        .filter_map(|l| l.strip_prefix("import "))
        .map(|m| m.trim().to_owned())
        .collect()
}

/// Adds to `files` each Lean file under `dir`, by its module's name, with what
/// it imports.
fn modules(lean: &Path, dir: &Path, files: &mut BTreeMap<String, Vec<String>>) {
    for entry in fs::read_dir(dir).expect("a folder of the proofs") {
        let path = entry.expect("an entry").path();
        if path.is_dir() {
            modules(lean, &path, files);
        } else if path.extension().is_some_and(|e| e == "lean") {
            let module = path.strip_prefix(lean).expect("a file under lean/");
            let name = module.with_extension("");
            let name = name.to_str().expect("UTF-8").replace('/', ".");
            files.insert(name, imports(&path));
        }
    }
}

#[test]
fn the_roots_reach_every_file() {
    let lean = facts::repo_root().join("lean");
    let mut files = BTreeMap::new();
    let mut left = Vec::new();
    for root in ["Ceres", "Sketch"] {
        modules(&lean, &lean.join(root), &mut files);
        left.extend(imports(&lean.join(root).with_extension("lean")));
    }
    let mut reached = BTreeSet::new();
    while let Some(module) = left.pop() {
        if let Some(imports) = files.get(&module)
            && reached.insert(module)
        {
            left.extend(imports.iter().cloned());
        }
    }
    let missed: Vec<_> = files.keys().filter(|f| !reached.contains(*f)).collect();
    assert!(
        missed.is_empty(),
        "neither lean/Ceres.lean nor lean/Sketch.lean reaches {missed:?}"
    );
}
