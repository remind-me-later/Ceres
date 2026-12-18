//! Every relative link of the repository's documents resolves: the file it
//! names exists, and so does the heading its anchor names (see
//! `ceres_knowledge::links`, whose own tests plant each kind of break).

use ceres_knowledge::facts::repo_root;
use ceres_knowledge::links::{known, problems};

#[test]
fn documents_links_resolve() {
    let root = repo_root();
    let known = known(&root).expect("git ls-files");
    let documents = known
        .iter()
        .filter(|f| f.extension().is_some_and(|e| e == "md"));
    assert!(documents.count() > 20, "too few documents found");
    let problems = problems(&root, &known).expect("the documents");
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
}
