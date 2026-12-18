//! The decisions, `verify/knowledge/decisions.toml`: doc/decisions.md
//! written from them, and their references held to what they name.

use std::collections::BTreeSet;
use std::fs;
use std::path::Path;

use anyhow::{Context, Result};
use serde::Deserialize;

use crate::facts::anchor;
use crate::text::{paragraphs, wrap};

/// The decisions, oldest first.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Decisions {
    pub decision: Vec<Decision>,
}

/// A decision.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Decision {
    pub id: String,
    pub date: String,
    pub title: String,
    pub by: String,
    pub context: String,
    pub options: Vec<String>,
    pub decision: String,
    pub consequences: String,
    #[serde(default)]
    pub refs: Vec<String>,
}

impl Decision {
    /// Its heading in doc/decisions.md.
    #[must_use]
    pub fn heading(&self) -> String {
        format!("{}: {}", self.date, self.title)
    }
}

/// The decisions, from `verify/knowledge/decisions.toml` under `root`.
pub fn load(root: &Path) -> Result<Decisions> {
    let path = root.join("verify/knowledge/decisions.toml");
    let text = fs::read_to_string(&path).with_context(|| format!("reading {}", path.display()))?;
    toml::from_str(&text).with_context(|| format!("parsing {}", path.display()))
}

/// What a reference is written as in doc/decisions.md.
fn reference(r: &str, decisions: &Decisions) -> String {
    let (kind, id) = r.split_once(':').unwrap_or(("", r));
    match kind {
        "term" => format!("the term `{id}` ([glossary](glossary.md))"),
        "document" => format!("[{id}](../{id})"),
        "decision" => decisions.decision.iter().find(|d| d.id == id).map_or_else(
            || format!("the decision `{id}`"),
            |d| format!("[{}](#{})", d.title, anchor(&d.heading())),
        ),
        "fact" => format!("the fact `{id}`"),
        "assumption" => format!("the assumption `{id}`"),
        _ => format!("`{r}`"),
    }
}

/// doc/decisions.md, written from `decisions`, newest first.
#[must_use]
pub fn document(decisions: &Decisions) -> String {
    let mut lines = vec!["# Decisions".to_owned(), String::new()];
    lines.extend(wrap(
        "*Reference: the decisions that changed what the project takes as \
         given, newest first.*",
        "",
        "",
    ));
    lines.push(String::new());
    lines.extend(wrap(
        "Written from `verify/knowledge/decisions.toml` by `cargo run -p \
         ceres-knowledge -- decisions`: edit that file, not this one.",
        "",
        "",
    ));
    for d in decisions.decision.iter().rev() {
        lines.push(String::new());
        lines.push(format!("## {}", d.heading()));
        lines.push(String::new());
        lines.extend(wrap(&format!("**By:** {}.", d.by), "", ""));
        lines.push(String::new());
        lines.extend(paragraphs(&format!("**Context:** {}", d.context.trim())));
        lines.push(String::new());
        lines.push("**Options:**".to_owned());
        lines.push(String::new());
        for option in &d.options {
            lines.extend(wrap(option, "- ", "  "));
        }
        lines.push(String::new());
        lines.extend(paragraphs(&format!("**Decision:** {}", d.decision.trim())));
        lines.push(String::new());
        lines.extend(paragraphs(&format!(
            "**Consequences:** {}",
            d.consequences.trim()
        )));
        if !d.refs.is_empty() {
            let refs: Vec<String> = d.refs.iter().map(|r| reference(r, decisions)).collect();
            lines.push(String::new());
            lines.extend(wrap(
                &format!("**It changes or rests on:** {}.", refs.join(", ")),
                "",
                "",
            ));
        }
    }
    let mut out = lines.join("\n");
    out.push('\n');
    out
}

/// The names each kind of reference can name.
#[derive(Default)]
pub struct Names {
    pub terms: BTreeSet<String>,
    pub facts: BTreeSet<String>,
    pub assumptions: BTreeSet<String>,
    pub documents: BTreeSet<String>,
}

/// What does not hold together: an id that is not lower case or is
/// repeated, a date not YYYY-MM-DD, a reference that names nothing (a
/// decision must name an earlier one). One line per problem.
#[must_use]
pub fn problems(decisions: &Decisions, names: &Names) -> Vec<String> {
    let mut problems = Vec::new();
    let mut earlier = BTreeSet::new();
    for d in &decisions.decision {
        let id = &d.id;
        if id.is_empty()
            || !id
                .chars()
                .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_')
        {
            problems.push(format!("{id}: an id is lower case, digits and _"));
        }
        let date: Vec<&str> = d.date.split('-').collect();
        let digits = |s: &str, n: usize| s.len() == n && s.chars().all(|c| c.is_ascii_digit());
        if !(date.len() == 3 && digits(date[0], 4) && digits(date[1], 2) && digits(date[2], 2)) {
            problems.push(format!("{id}: the date {} is not YYYY-MM-DD", d.date));
        }
        if d.options.len() < 2 {
            problems.push(format!("{id}: a decision weighs two options at least"));
        }
        for r in &d.refs {
            let (kind, name) = r.split_once(':').unwrap_or(("", r));
            let known = match kind {
                "term" => names.terms.contains(name),
                "fact" => names.facts.contains(name),
                "assumption" => names.assumptions.contains(name),
                "document" => names.documents.contains(name),
                "decision" => earlier.contains(name),
                _ => false,
            };
            if !known {
                problems.push(format!("{id}: {r} names nothing (or no earlier decision)"));
            }
        }
        if !earlier.insert(id.clone()) {
            problems.push(format!("{id}: two decisions with this id"));
        }
    }
    problems
}

#[cfg(test)]
mod tests {
    use super::{Decision, Decisions, Names, problems};

    fn decision(id: &str, date: &str, refs: &[&str]) -> Decision {
        Decision {
            id: id.into(),
            date: date.into(),
            title: "t".into(),
            by: "b".into(),
            context: "c".into(),
            options: vec!["x".into(), "y".into()],
            decision: "d".into(),
            consequences: "e".into(),
            refs: refs.iter().map(|r| (*r).to_owned()).collect(),
        }
    }

    #[test]
    fn references_must_name_something() {
        let mut names = Names::default();
        names.terms.insert("object".into());
        let decisions = Decisions {
            decision: vec![
                decision("first", "2026-12-18", &["term:object", "decision:second"]),
                decision("second", "2026-12-1", &["decision:first", "fact:gone"]),
            ],
        };
        assert_eq!(
            problems(&decisions, &names),
            [
                "first: decision:second names nothing (or no earlier decision)",
                "second: the date 2026-12-1 is not YYYY-MM-DD",
                "second: fact:gone names nothing (or no earlier decision)",
            ]
        );
    }
}
