//! The facts list, `verify/knowledge/facts.toml`, holds together with the repository
//! (see `ceres_knowledge::facts`).

use ceres_knowledge::facts::{load, problems, repo_root};

#[test]
fn facts_hold_together() {
    let root = repo_root();
    let facts = load(&root).expect("verify/knowledge/facts.toml");
    let problems = problems(&root, &facts).expect("the repository");
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
}

#[test]
fn assumptions_parse() {
    let root = repo_root();
    let assumptions =
        ceres_knowledge::assumptions::load(&root).expect("verify/knowledge/assumptions.toml");
    assert!(!assumptions.is_empty(), "no assumptions");
    ceres_knowledge::assumptions::scan(&root).expect("ceres-core's sources");
}

#[test]
fn differences_are_found() {
    let found = ceres_knowledge::differences::scan(&repo_root()).expect("the Lean proofs");
    assert!(
        found
            .defs
            .iter()
            .any(|d| d.full == "ceres_core.sketch.dmg.line.KDot"),
        "KDot not found"
    );
    assert!(!found.tags.is_empty(), "no difference tags");
    assert!(!found.not_here.is_empty(), "no @not-here tags");
}

#[test]
fn races_hold_together() {
    let root = repo_root();
    let facts = load(&root).expect("verify/knowledge/facts.toml");
    let races = ceres_knowledge::races::load(&root).expect("verify/knowledge/races.toml");
    let problems = ceres_knowledge::races::problems(&races, &facts);
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
}

#[test]
fn rules_hold_together() {
    let root = repo_root();
    let facts = load(&root).expect("verify/knowledge/facts.toml");
    let races = ceres_knowledge::races::load(&root).expect("verify/knowledge/races.toml");
    let rules = ceres_knowledge::rules::load(&root).expect("verify/knowledge/rules.toml");
    let problems = ceres_knowledge::rules::problems(&rules, &facts, &races);
    assert!(problems.is_empty(), "\n{}", problems.join("\n"));
}
