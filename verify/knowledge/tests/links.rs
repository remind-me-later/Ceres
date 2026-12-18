//! Every relative link of the repository's documents resolves: the file it
//! names exists, and so does the heading its anchor names (see
//! `ceres_knowledge::links`, whose own tests plant each kind of break).

use ceres_knowledge::facts::repo_root;
use ceres_knowledge::links::{documents, problems};

#[test]
fn documents_links_resolve() {
    let root = repo_root();
    let docs = documents(&root).expect("git ls-files");
    assert!(docs.len() > 20, "only {} documents found", docs.len());
    let problems = problems(&root, &docs).expect("the documents");
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
}
