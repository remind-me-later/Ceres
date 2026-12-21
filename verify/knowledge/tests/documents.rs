//! The documents and the knowledge base's sources they are written from
//! hold together: every document is listed with its type, the glossary and
//! the decisions and what remains are as their sources write them, and
//! their references name what exists (see `ceres_knowledge::documents`,
//! `terms`, `decisions` and `remains`, whose own tests plant each kind of
//! break).

use std::collections::BTreeSet;
use std::fs;

use ceres_knowledge::text::{region, without_figures};
use ceres_knowledge::{assumptions, decisions, documents, facts, links, plan, remains, terms};

#[test]
fn documents_are_listed_with_their_types() {
    let root = facts::repo_root();
    let known = links::known(&root).expect("git ls-files");
    let docs = documents::load(&root).expect("verify/knowledge/documents.toml");
    let problems = documents::problems(&root, &docs, &known).expect("the documents");
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
}

#[test]
fn glossary_is_its_source() {
    let root = facts::repo_root();
    let found = terms::load(&root).expect("verify/knowledge/terms.toml");
    let problems = terms::problems(&found);
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
    let known = links::known(&root).expect("git ls-files");
    let uses = terms::retired_uses(&root, &found, &known).expect("the sources");
    let written = terms::glossary(&found, &uses);
    let there = fs::read_to_string(root.join("doc/glossary.md")).expect("doc/glossary.md");
    assert!(
        without_figures(&written) == without_figures(&there),
        "doc/glossary.md is not what verify/knowledge/terms.toml writes: \
         cargo run -p ceres-knowledge -- glossary > doc/glossary.md"
    );
}

#[test]
fn decisions_are_their_source() {
    let root = facts::repo_root();
    let found = decisions::load(&root).expect("verify/knowledge/decisions.toml");
    let names = decisions::Names {
        terms: terms::load(&root)
            .expect("verify/knowledge/terms.toml")
            .all()
            .map(|t| t.id.clone())
            .collect(),
        facts: facts::load(&root)
            .expect("facts.toml")
            .into_keys()
            .collect(),
        assumptions: assumptions::load(&root)
            .expect("assumptions.toml")
            .into_keys()
            .collect(),
        documents: documents::load(&root)
            .expect("documents.toml")
            .into_keys()
            .collect::<BTreeSet<_>>(),
    };
    let problems = decisions::problems(&found, &names);
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
    let there = fs::read_to_string(root.join("doc/decisions.md")).expect("doc/decisions.md");
    assert!(
        decisions::document(&found) == there,
        "doc/decisions.md is not what verify/knowledge/decisions.toml writes: \
         cargo run -p ceres-knowledge -- decisions > doc/decisions.md"
    );
}

#[test]
fn what_remains_is_its_source() {
    let root = facts::repo_root();
    let found = remains::load(&root).expect("verify/knowledge/remains.toml");
    let names = remains::Names::read(&root).expect("the knowledge base and the sources");
    let problems = remains::problems(&found, &names);
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
    let written = remains::document(&found, &names);
    let there = fs::read_to_string(root.join("doc/what-remains.md")).expect("doc/what-remains.md");
    assert!(
        without_figures(&written) == without_figures(&there),
        "doc/what-remains.md is not what verify/knowledge/remains.toml writes: \
         cargo run -p ceres-knowledge -- remains > doc/what-remains.md"
    );
}

#[test]
fn plan_is_its_source() {
    let root = facts::repo_root();
    let found = plan::load(&root).expect("verify/knowledge/plan.toml");
    let names = remains::Names::read(&root).expect("the knowledge base and the sources");
    let problems = plan::problems(&found, &names);
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
    let there = fs::read_to_string(root.join(plan::DOCUMENT)).expect("doc/proof-plan.md");
    for (name, lines) in plan::regions(&found, &names) {
        let found = region(&there, name).unwrap_or_else(|| panic!("no region {name}"));
        assert!(
            without_figures(&lines) == without_figures(found),
            "doc/proof-plan.md's region {name} is not what verify/knowledge/plan.toml \
             writes: cargo run -p ceres-knowledge -- plan"
        );
    }
}
