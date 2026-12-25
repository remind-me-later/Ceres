//! The names in the documents' code spans name something the repository
//! has, or are listed in `verify/knowledge/names.toml` with why (see
//! `ceres_knowledge::spans`, whose own tests plant each kind of break).
//! It reads the submodules, so it runs where they are checked out
//! (`verify/checks/checks.sh`), not in CI.

use std::collections::BTreeMap;
use std::fs;

use ceres_knowledge::{documents, facts, spans};

#[test]
fn code_names_exist() {
    let root = facts::repo_root();
    let docs = documents::load(&root).expect("verify/knowledge/documents.toml");
    let texts: BTreeMap<String, String> = docs
        .iter()
        .filter(|(_, d)| d.generated.is_none())
        .map(|(path, _)| {
            let text = fs::read_to_string(root.join(path)).expect("a document");
            (path.clone(), text)
        })
        .collect();
    let known = spans::Known::read(&root).expect("the repository's files");
    let listed = spans::load(&root).expect("verify/knowledge/names.toml");
    let problems = spans::problems(&texts, &known, &listed);
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
}
