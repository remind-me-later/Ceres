//! The names in the documents' code spans: each names something.
//!
//! A code span in a Markdown document that holds one name shaped like an
//! identifier (with a `_`, a `-` or a capital after a lower case letter,
//! not starting or ending with `_` or `-`, and not a placeholder `X_...`)
//! must name something: a word of a file git knows of (Markdown, the
//! list and this file's test data aside), a
//! part of the name of such a file, or of a file or folder of the
//! submodules (`external/`, the test ROMs among them). A name that nothing
//! has, because it is another project's, is gone, or is planned, is listed
//! in `verify/knowledge/names.toml` with why. A listed name that exists
//! after all, or that no document cites any more, is a problem too, so the
//! list stays what the documents need.
//!
//! The documents written from a source (`documents.toml`'s `generated`)
//! are not read: their sources name what they cite as checked references.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::Path;

use anyhow::{Context, Result};
use serde::Deserialize;

/// The names nothing in the repository has, by why.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Listed {
    pub group: Vec<Group>,
}

/// Names of one kind, and why the documents may cite them.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Group {
    /// `external` (another project's), `gone` (was in the repository or
    /// its history) or `planned` (not built yet).
    pub kind: String,
    pub note: String,
    pub names: Vec<String>,
}

/// The list, which the words read leave out.
const LIST: &str = "verify/knowledge/names.toml";

/// The listed names, from `verify/knowledge/names.toml` under `root`.
pub fn load(root: &Path) -> Result<Listed> {
    let path = root.join(LIST);
    let text = fs::read_to_string(&path).with_context(|| format!("reading {}", path.display()))?;
    toml::from_str(&text).with_context(|| format!("parsing {}", path.display()))
}

/// Whether a code span's text is a name this check reads.
fn checked(name: &str) -> bool {
    let shaped = !name.is_empty()
        && name.starts_with(|c: char| c.is_ascii_alphabetic())
        && !name.ends_with(['_', '-'])
        && !name.starts_with("X_")
        && name
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-');
    let compound = name.contains(['_', '-'])
        || name
            .as_bytes()
            .windows(2)
            .any(|w| w[0].is_ascii_lowercase() && w[1].is_ascii_uppercase());
    shaped && compound
}

/// The names a Markdown text's code spans hold, with their lines, outside
/// fenced code blocks.
#[must_use]
pub fn code_names(text: &str) -> Vec<(usize, String)> {
    let mut out = Vec::new();
    let mut fenced = false;
    for (n, line) in text.lines().enumerate() {
        if line.trim_start().starts_with("```") {
            fenced = !fenced;
            continue;
        }
        if fenced {
            continue;
        }
        for (i, part) in line.split('`').enumerate() {
            if i % 2 == 1 && checked(part) {
                out.push((n + 1, part.to_owned()));
            }
        }
    }
    out
}

/// What a name can be found in.
#[derive(Debug, Default)]
pub struct Known {
    /// The words of the files git knows of, Markdown aside.
    pub words: BTreeSet<String>,
    /// The names of those files, and of the submodules' files and folders.
    pub file_names: Vec<String>,
}

impl Known {
    /// Everything under `root`; fails if the submodules are not there.
    pub fn read(root: &Path) -> Result<Self> {
        let mut known = Self::default();
        for f in crate::links::known(root)? {
            if let Some(name) = f.file_name() {
                known.file_names.push(name.to_string_lossy().into_owned());
            }
            if f.extension().is_some_and(|e| e == "md")
                || f == Path::new(LIST)
                || f.ends_with("verify/knowledge/src/spans.rs")
            {
                continue;
            }
            let bytes = fs::read(root.join(&f)).unwrap_or_default();
            if bytes.iter().take(8192).any(|&b| b == 0) {
                continue;
            }
            known.words.extend(words(&String::from_utf8_lossy(&bytes)));
        }
        let external = root.join("external");
        let before = known.file_names.len();
        walk(&external, &mut known.file_names)?;
        anyhow::ensure!(
            known.file_names.len() > before,
            "external/ has no files: the submodules are not checked out"
        );
        Ok(known)
    }

    /// Whether `name` is a word of a file, or part of a file's name.
    #[must_use]
    pub fn has(&self, name: &str) -> bool {
        self.words.contains(name) || self.file_names.iter().any(|f| f.contains(name))
    }
}

/// The identifier-shaped words of a text.
fn words(text: &str) -> impl Iterator<Item = String> + '_ {
    text.split(|c: char| !(c.is_ascii_alphanumeric() || c == '_' || c == '-'))
        .filter(|w| !w.is_empty())
        .map(str::to_owned)
}

/// The names of the files and folders under `dir`, recursively.
fn walk(dir: &Path, out: &mut Vec<String>) -> Result<()> {
    let Ok(entries) = fs::read_dir(dir) else {
        return Ok(());
    };
    for entry in entries {
        let entry = entry?;
        out.push(entry.file_name().to_string_lossy().into_owned());
        if entry.file_type()?.is_dir() {
            walk(&entry.path(), out)?;
        }
    }
    Ok(())
}

/// What does not hold, one line per problem.
///
/// A document's code name that nothing has and the list does not hold, a
/// listed name that exists, and one no document cites. `docs` is each
/// document's path and text.
#[must_use]
pub fn problems(docs: &BTreeMap<String, String>, known: &Known, listed: &Listed) -> Vec<String> {
    let mut problems = Vec::new();
    let list: BTreeSet<&str> = listed
        .group
        .iter()
        .flat_map(|g| g.names.iter().map(String::as_str))
        .collect();
    for g in &listed.group {
        if !["external", "gone", "planned"].contains(&g.kind.as_str()) {
            problems.push(format!(
                "names.toml: the kind {} is not external, gone or planned",
                g.kind
            ));
        }
    }
    let mut cited = BTreeSet::new();
    for (path, text) in docs {
        for (line, name) in code_names(text) {
            if list.contains(name.as_str()) {
                cited.insert(name);
            } else if !known.has(&name) {
                problems.push(format!(
                    "{path}:{line}: `{name}` names nothing the repository has: \
                     correct it, or list it in verify/knowledge/names.toml"
                ));
            }
        }
    }
    for name in &list {
        if known.has(name) {
            problems.push(format!(
                "names.toml: {name} exists now: take it off the list"
            ));
        } else if !cited.contains(*name) {
            problems.push(format!(
                "names.toml: no document cites {name}: take it off the list"
            ));
        }
    }
    problems
}

#[cfg(test)]
mod tests {
    use super::{Group, Known, Listed, code_names, problems};
    use std::collections::BTreeMap;

    #[test]
    fn only_names_are_read() {
        let text = "`some_name` and `dot` and `x + y` and `SomeName` and `m3_`\n\
                    ```\n`in_code`\n```\n`X_from`, `some-id`";
        let names: Vec<String> = code_names(text).into_iter().map(|(_, n)| n).collect();
        assert_eq!(names, ["some_name", "SomeName", "some-id"]);
    }

    #[test]
    fn each_break_is_found() {
        let known = Known {
            words: ["latch_step".to_owned()].into(),
            file_names: vec!["late_sp39x_2_dmg08_out.gb".into()],
        };
        let listed = Listed {
            group: vec![Group {
                kind: "gone".into(),
                note: "n".into(),
                names: vec!["old_name".into(), "latch_step".into(), "never_cited".into()],
            }],
        };
        let docs: BTreeMap<String, String> = [(
            "a.md".to_owned(),
            "`latch_step`, `late_sp39x_2`, `old_name`, `latch_stop`".to_owned(),
        )]
        .into();
        assert_eq!(
            problems(&docs, &known, &listed),
            [
                "a.md:1: `latch_stop` names nothing the repository has: correct it, or \
                 list it in verify/knowledge/names.toml",
                "names.toml: latch_step exists now: take it off the list",
                "names.toml: no document cites never_cited: take it off the list",
            ]
        );
    }
}
