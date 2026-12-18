//! The glossary's terms, `verify/knowledge/terms.toml`: doc/glossary.md
//! written from them, and the uses left of the words they retire.

use std::collections::BTreeMap;
use std::fmt::Write as _;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{Context, Result};
use serde::Deserialize;

use crate::text::{paragraphs, wrap};

/// The glossary.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Terms {
    pub intro: String,
    pub section: Vec<Section>,
}

/// A heading of the glossary and its entries.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Section {
    pub title: String,
    pub term: Vec<Term>,
}

/// An entry.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Term {
    pub id: String,
    pub names: Vec<String>,
    pub definition: String,
    pub not: Option<String>,
    pub in_code: Option<String>,
    #[serde(default)]
    pub retire: Vec<String>,
    #[serde(default)]
    pub retire_in_code: Vec<String>,
}

impl Terms {
    /// Every entry, in order.
    pub fn all(&self) -> impl Iterator<Item = &Term> {
        self.section.iter().flat_map(|s| s.term.iter())
    }
}

/// The glossary, from `verify/knowledge/terms.toml` under `root`.
pub fn load(root: &Path) -> Result<Terms> {
    let path = root.join("verify/knowledge/terms.toml");
    let text = fs::read_to_string(&path).with_context(|| format!("reading {}", path.display()))?;
    toml::from_str(&text).with_context(|| format!("parsing {}", path.display()))
}

/// Where the retired words are counted: ceres-core's sources and the
/// documents, but the documents written from the knowledge base's sources,
/// which name the words on purpose.
fn counted(known: &[PathBuf]) -> (Vec<&PathBuf>, Vec<&PathBuf>) {
    let code = known
        .iter()
        .filter(|f| f.starts_with("ceres-core/src") && f.extension().is_some_and(|e| e == "rs"))
        .collect();
    let docs = known
        .iter()
        .filter(|f| f.extension().is_some_and(|e| e == "md"))
        .filter(|f| !matches!(f.to_str(), Some("doc/glossary.md" | "doc/decisions.md")))
        .collect();
    (code, docs)
}

/// The words of `text`: its runs of letters and digits, an identifier's
/// parts apart (at `_`, and where a lower-case letter meets a capital), in
/// lower case.
fn words(text: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut word = String::new();
    let mut last_lower = false;
    for c in text.chars() {
        if c.is_alphanumeric() {
            if c.is_uppercase() && last_lower && !word.is_empty() {
                out.push(std::mem::take(&mut word));
            }
            word.extend(c.to_lowercase());
            last_lower = c.is_lowercase() || c.is_ascii_digit();
        } else {
            if !word.is_empty() {
                out.push(std::mem::take(&mut word));
            }
            last_lower = false;
        }
    }
    if !word.is_empty() {
        out.push(word);
    }
    out
}

/// How often `retired` (a word, or a phrase with a space) is in `text`.
fn uses(text: &str, retired: &str) -> usize {
    if retired.contains(' ') {
        text.to_lowercase().matches(&retired.to_lowercase()).count()
    } else {
        let retired = retired.to_lowercase();
        words(text).iter().filter(|w| **w == retired).count()
    }
}

/// Each term's uses left of the words it retires, by its id (terms that
/// retire none are left out).
pub fn retired_uses(
    root: &Path,
    terms: &Terms,
    known: &[PathBuf],
) -> Result<BTreeMap<String, usize>> {
    let (code, docs) = counted(known);
    let read = |files: &[&PathBuf]| -> Result<Vec<String>> {
        files
            .iter()
            .map(|f| {
                fs::read_to_string(root.join(f)).with_context(|| format!("reading {}", f.display()))
            })
            .collect()
    };
    let code = read(&code)?;
    let docs = read(&docs)?;
    let mut out = BTreeMap::new();
    for term in terms.all() {
        if term.retire.is_empty() && term.retire_in_code.is_empty() {
            continue;
        }
        let count = |texts: &[String], words: &[String]| -> usize {
            words
                .iter()
                .map(|w| texts.iter().map(|t| uses(t, w)).sum::<usize>())
                .sum()
        };
        let n = count(&code, &term.retire)
            + count(&docs, &term.retire)
            + count(&code, &term.retire_in_code);
        out.insert(term.id.clone(), n);
    }
    Ok(out)
}

/// doc/glossary.md, written from `terms` with each term's uses left of the
/// words it retires (`uses`, by id).
#[must_use]
pub fn glossary(terms: &Terms, uses: &BTreeMap<String, usize>) -> String {
    let mut lines = vec!["# Glossary".to_owned(), String::new()];
    lines.extend(wrap(
        "*Reference: the terms Ceres's documents and code use, each with one \
         meaning, and the words not to use for them.*",
        "",
        "",
    ));
    lines.push(String::new());
    lines.extend(wrap(
        "Written from `verify/knowledge/terms.toml` by `cargo run -p \
         ceres-knowledge -- glossary`: edit that file, not this one.",
        "",
        "",
    ));
    lines.push(String::new());
    lines.extend(paragraphs(&terms.intro));
    for section in &terms.section {
        lines.push(String::new());
        lines.push(format!("## {}", section.title));
        lines.push(String::new());
        for term in &section.term {
            let names: Vec<String> = term.names.iter().map(|n| format!("**{n}**")).collect();
            let mut entry = format!("{}: {}", names.join(", "), term.definition.trim());
            if let Some(not) = &term.not {
                let _ = write!(entry, " **Not:** {}", not.trim());
            }
            if let Some(code) = &term.in_code {
                let _ = write!(entry, " **In code:** {}", code.trim());
            }
            lines.extend(wrap(&entry, "- ", "  "));
        }
    }
    lines.push(String::new());
    lines.push("## Names still to change".to_owned());
    lines.push(String::new());
    lines.extend(wrap(
        "The code and the documents still use words this glossary retires. \
         Each count is of their uses in ceres-core's sources and in the \
         documents, as a word of prose or a part of an identifier; some of \
         the documents' may name a block of the readable model, which keeps \
         its own names.",
        "",
        "",
    ));
    lines.push(String::new());
    let retiring: Vec<&Term> = terms
        .all()
        .filter(|t| !t.retire.is_empty() || !t.retire_in_code.is_empty())
        .collect();
    for (i, term) in retiring.iter().enumerate() {
        let quoted = |words: &[String]| -> String {
            words
                .iter()
                .map(|w| format!("`{w}`"))
                .collect::<Vec<_>>()
                .join(", ")
        };
        let mut what = String::new();
        if !term.retire.is_empty() {
            what.push_str(&quoted(&term.retire));
        }
        if !term.retire_in_code.is_empty() {
            if !what.is_empty() {
                what.push_str(", and ");
            }
            let _ = write!(what, "{} in ceres-core", quoted(&term.retire_in_code));
        }
        let end = if i + 1 == retiring.len() { "." } else { ";" };
        let n = uses.get(&term.id).copied().unwrap_or(0);
        let item = format!(
            "{what} for *{}*: {n}<!-- @figure kb.retire.{} -->{end}",
            term.names.join(", "),
            term.id
        );
        lines.extend(wrap(&item, "- ", "  "));
    }
    lines.push(String::new());
    lines.extend(wrap(
        "A change that touches one of these names may rename it in the code \
         it touches. A change made only to rename, across the whole \
         repository, needs the A/V hash and, for ceres-core, the proofs.",
        "",
        "",
    ));
    let mut out = lines.join("\n");
    out.push('\n');
    out
}

/// What does not hold together in the glossary's source: one line per
/// problem.
#[must_use]
pub fn problems(terms: &Terms) -> Vec<String> {
    let mut problems = Vec::new();
    let mut seen = std::collections::BTreeSet::new();
    for term in terms.all() {
        if term.id.is_empty()
            || !term
                .id
                .chars()
                .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_')
        {
            problems.push(format!("{}: an id is lower case, digits and _", term.id));
        }
        if !seen.insert(term.id.as_str()) {
            problems.push(format!("{}: two terms with this id", term.id));
        }
        if term.names.is_empty() {
            problems.push(format!("{}: no name", term.id));
        }
    }
    problems
}

#[cfg(test)]
mod tests {
    use super::{uses, words};

    #[test]
    fn identifiers_are_split_into_words() {
        assert_eq!(
            words("is_fetching_sprite SpriteStore"),
            ["is", "fetching", "sprite", "sprite", "store"]
        );
    }

    #[test]
    fn retired_words_are_counted_as_words() {
        let text = "A sprite, two sprites, is_fetching_sprite, SpriteStore; spritely.";
        assert_eq!(uses(text, "sprite"), 3);
        assert_eq!(uses(text, "sprites"), 1);
        assert_eq!(
            uses("the CGB-C's unit and the cgb-c's Unit", "CGB-C's unit"),
            2
        );
    }
}
