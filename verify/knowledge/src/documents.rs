//! Every Markdown document and its Diátaxis type,
//! `verify/knowledge/documents.toml`, held to the documents themselves.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{Context, Result};
use serde::Deserialize;

/// A document's kind.
#[derive(Clone, Copy, Debug, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "kebab-case")]
pub enum Kind {
    Tutorial,
    HowTo,
    Reference,
    Explanation,
    /// Not documentation (a licence).
    None,
}

impl Kind {
    /// The name the knowledge base's tables give it.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Tutorial => "tutorial",
            Self::HowTo => "how-to",
            Self::Reference => "reference",
            Self::Explanation => "explanation",
            Self::None => "none",
        }
    }

    /// How the document's type line begins.
    const fn line(self) -> Option<&'static str> {
        match self {
            Self::Tutorial => Some("*Tutorial:"),
            Self::HowTo => Some("*How-to guide:"),
            Self::Reference => Some("*Reference:"),
            Self::Explanation => Some("*Explanation:"),
            Self::None => None,
        }
    }
}

/// An entry.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Document {
    #[serde(rename = "type")]
    pub kind: Kind,
    pub records: Option<String>,
    pub generated: Option<String>,
}

/// The documents, by path.
pub type Documents = BTreeMap<String, Document>;

/// The documents, from `verify/knowledge/documents.toml` under `root`.
pub fn load(root: &Path) -> Result<Documents> {
    let path = root.join("verify/knowledge/documents.toml");
    let text = fs::read_to_string(&path).with_context(|| format!("reading {}", path.display()))?;
    toml::from_str(&text).with_context(|| format!("parsing {}", path.display()))
}

/// The first line after a document's title and the blank line under it.
fn type_line(text: &str) -> &str {
    text.lines()
        .skip_while(|l| !l.starts_with("# "))
        .skip(1)
        .find(|l| !l.trim().is_empty())
        .unwrap_or("")
}

/// What does not hold together, one line per problem.
///
/// A document git knows of that is not listed, a listed one that does not exist, a type line that is not the
/// entry's type, or a generated document whose source does not exist.
pub fn problems(root: &Path, documents: &Documents, known: &[PathBuf]) -> Result<Vec<String>> {
    let mut problems = Vec::new();
    for file in known
        .iter()
        .filter(|f| f.extension().is_some_and(|e| e == "md"))
    {
        let name = file.to_string_lossy();
        if !documents.contains_key(name.as_ref()) {
            problems.push(format!("{name}: not in documents.toml"));
        }
    }
    for (path, doc) in documents {
        let file = root.join(path);
        if !file.is_file() {
            problems.push(format!("{path}: no such document"));
            continue;
        }
        if let Some(source) = &doc.generated
            && !root.join(source).is_file()
        {
            problems.push(format!(
                "{path}: generated from {source}, which does not exist"
            ));
        }
        let text = fs::read_to_string(&file).with_context(|| format!("reading {path}"))?;
        let line = type_line(&text);
        match doc.kind.line() {
            Some(start) if !line.starts_with(start) => problems.push(format!(
                "{path}: its first line should begin \"{start}\" (a {}), not \"{line}\"",
                doc.kind.name()
            )),
            None if [
                "*Tutorial:",
                "*How-to guide:",
                "*Reference:",
                "*Explanation:",
            ]
            .iter()
            .any(|s| line.starts_with(s)) =>
            {
                problems.push(format!("{path}: has a type line but no type"));
            }
            _ => {}
        }
    }
    Ok(problems)
}

#[cfg(test)]
mod tests {
    use super::{Document, Documents, Kind, problems};
    use std::fs;
    use std::path::PathBuf;

    fn entry(kind: Kind) -> Document {
        Document {
            kind,
            records: None,
            generated: None,
        }
    }

    #[test]
    fn each_kind_of_problem_is_found() {
        let root =
            std::env::temp_dir().join(format!("ceres-knowledge-docs-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        fs::create_dir_all(&root).expect("the folder");
        fs::write(root.join("a.md"), "# A\n\n*Reference: a.*\n").expect("a");
        fs::write(root.join("b.md"), "# B\n\n*Explanation: b.*\n").expect("b");
        fs::write(root.join("c.md"), "# C\n\nNo type.\n").expect("c");
        let mut docs = Documents::new();
        docs.insert("a.md".into(), entry(Kind::Reference));
        docs.insert("b.md".into(), entry(Kind::HowTo));
        docs.insert("gone.md".into(), entry(Kind::Reference));
        let known: Vec<PathBuf> = ["a.md", "b.md", "c.md"].iter().map(PathBuf::from).collect();
        let found = problems(&root, &docs, &known).expect("the documents");
        let _ = fs::remove_dir_all(&root);
        assert_eq!(
            found,
            [
                "c.md: not in documents.toml",
                "b.md: its first line should begin \"*How-to guide:\" (a how-to), not \"*Explanation: b.*\"",
                "gone.md: no such document",
            ]
        );
    }
}
