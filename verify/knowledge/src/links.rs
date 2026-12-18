//! The documents' links: each relative link resolves.
//!
//! A relative link in a Markdown file names a file or folder that exists,
//! and a link to a Markdown file's anchor names one of that file's headings,
//! as GitHub makes them (`facts::anchor`; the second heading of a name takes
//! `-1`, the third `-2`). Links in code blocks and code spans are text, not
//! links. Links to the web are not followed.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Component, Path, PathBuf};
use std::process::Command;

use anyhow::{Context, Result, bail};

use crate::facts::{anchor, headings};

/// The Markdown files git knows of under `root`, tracked or new (not
/// ignored), as paths relative to it.
pub fn documents(root: &Path) -> Result<Vec<PathBuf>> {
    let out = Command::new("git")
        .args([
            "ls-files",
            "-z",
            "--cached",
            "--others",
            "--exclude-standard",
            "*.md",
        ])
        .current_dir(root)
        .output()
        .context("git ls-files")?;
    if !out.status.success() {
        bail!("git ls-files: {}", String::from_utf8_lossy(&out.stderr));
    }
    let list = String::from_utf8(out.stdout).context("git ls-files: not UTF-8")?;
    Ok(list
        .split('\0')
        .filter(|f| !f.is_empty() && root.join(f).is_file())
        .map(PathBuf::from)
        .collect())
}

/// The targets of a Markdown text's links, outside code blocks and code
/// spans: inline links' (`[text](target)`, without a title) and reference
/// definitions' (`[name]: target`).
fn targets(text: &str) -> Vec<String> {
    let mut found = Vec::new();
    let mut fenced = false;
    for line in text.lines() {
        if line.trim_start().starts_with("```") {
            fenced = !fenced;
            continue;
        }
        if fenced {
            continue;
        }
        // Code spans: drop what is between pairs of backticks.
        let prose: String = line
            .split('`')
            .enumerate()
            .filter(|(i, _)| i % 2 == 0)
            .map(|(_, part)| part)
            .collect::<Vec<_>>()
            .join(" ");
        let trimmed = prose.trim_start();
        if trimmed.starts_with('[')
            && let Some(close) = trimmed.find("]:")
        {
            if let Some(target) = trimmed[close + 2..].split_whitespace().next() {
                found.push(target.to_owned());
            }
            continue;
        }
        let mut rest = prose.as_str();
        while let Some(at) = rest.find("](") {
            let after = &rest[at + 2..];
            let end = after
                .find(|c: char| c == ')' || c.is_whitespace())
                .unwrap_or(after.len());
            found.push(after[..end].to_owned());
            rest = &after[end..];
        }
    }
    found
}

/// The anchors a Markdown text's headings give.
fn anchors(text: &str) -> BTreeSet<String> {
    let mut seen: BTreeMap<String, usize> = BTreeMap::new();
    let mut out = BTreeSet::new();
    for (_, heading) in headings(text) {
        let base = anchor(heading.trim_end_matches('#').replace('`', "").as_str());
        let count = seen.entry(base.clone()).or_insert(0);
        let numbered = if *count == 0 {
            base
        } else {
            format!("{base}-{count}")
        };
        *count += 1;
        out.insert(numbered);
    }
    out
}

/// `path` joined to `dir`, with `.` and `..` resolved, relative to the root.
fn resolve(dir: &Path, path: &str) -> PathBuf {
    let mut out = PathBuf::new();
    for part in dir.join(path).components() {
        match part {
            Component::ParentDir => {
                out.pop();
            }
            Component::CurDir => {}
            other => out.push(other),
        }
    }
    out
}

/// What does not resolve: one line per link, empty if all is well.
pub fn problems(root: &Path, documents: &[PathBuf]) -> Result<Vec<String>> {
    let mut problems = Vec::new();
    let mut cache: BTreeMap<PathBuf, BTreeSet<String>> = BTreeMap::new();
    for doc in documents {
        let text = fs::read_to_string(root.join(doc))
            .with_context(|| format!("reading {}", doc.display()))?;
        let dir = doc.parent().unwrap_or_else(|| Path::new(""));
        for target in targets(&text) {
            if target.contains("://") || target.starts_with("mailto:") {
                continue;
            }
            let (path, fragment) = target.split_once('#').unwrap_or((&target, ""));
            let file = if path.is_empty() {
                doc.clone()
            } else {
                resolve(dir, path)
            };
            if !root.join(&file).exists() {
                problems.push(format!("{}: {target}: no such file", doc.display()));
                continue;
            }
            if fragment.is_empty() || file.extension().is_none_or(|e| e != "md") {
                continue;
            }
            if !cache.contains_key(&file) {
                let linked = fs::read_to_string(root.join(&file))
                    .with_context(|| format!("reading {}", file.display()))?;
                cache.insert(file.clone(), anchors(&linked));
            }
            if !cache[&file].contains(fragment) {
                problems.push(format!(
                    "{}: {target}: no heading of {} gives that anchor",
                    doc.display(),
                    file.display()
                ));
            }
        }
    }
    Ok(problems)
}

#[cfg(test)]
mod tests {
    use super::{anchors, problems, targets};
    use std::fs;
    use std::path::{Path, PathBuf};

    /// A folder of documents, made afresh for one test.
    fn world(name: &str, files: &[(&str, &str)]) -> PathBuf {
        let root = std::env::temp_dir().join(format!(
            "ceres-knowledge-links-{name}-{}",
            std::process::id()
        ));
        let _ = fs::remove_dir_all(&root);
        for (path, text) in files {
            let file = root.join(path);
            fs::create_dir_all(file.parent().expect("a folder")).expect("the folder");
            fs::write(file, text).expect("the file");
        }
        root
    }

    fn found(root: &Path, docs: &[&str]) -> Vec<String> {
        let docs: Vec<PathBuf> = docs.iter().map(PathBuf::from).collect();
        let found = problems(root, &docs).expect("the documents");
        let _ = fs::remove_dir_all(root);
        found
    }

    const LINKED: &str = "# Title\n\n## The A/V hash\n\n## Notes\n\n## Notes\n";

    #[test]
    fn links_that_resolve_pass() {
        let root = world(
            "pass",
            &[
                ("doc/b.md", LINKED),
                (
                    "a.md",
                    "See [b](doc/b.md#the-av-hash), [the second](doc/b.md#notes-1),\n\
                     [the folder](doc/) and [here](#a).\n\n# A\n\n[r]: doc/b.md#notes\n",
                ),
            ],
        );
        assert_eq!(found(&root, &["a.md", "doc/b.md"]), Vec::<String>::new());
    }

    #[test]
    fn a_missing_file_is_found() {
        let root = world("file", &[("doc/b.md", "[gone](../c.md)\n")]);
        let problems = found(&root, &["doc/b.md"]);
        assert_eq!(problems, ["doc/b.md: ../c.md: no such file"]);
    }

    #[test]
    fn a_missing_anchor_is_found() {
        let root = world(
            "anchor",
            &[
                ("b.md", LINKED),
                ("a.md", "[b](b.md#notes-2) [r][x]\n\n[x]: b.md#gone\n"),
            ],
        );
        let problems = found(&root, &["a.md"]);
        assert_eq!(
            problems,
            [
                "a.md: b.md#notes-2: no heading of b.md gives that anchor",
                "a.md: b.md#gone: no heading of b.md gives that anchor",
            ]
        );
    }

    #[test]
    fn code_is_not_linked() {
        let text = "```md\n[a](gone.md)\n```\n\nIn `[b](gone.md)` and [c](here.md \"title\").\n";
        assert_eq!(targets(text), ["here.md"]);
    }

    #[test]
    fn repeated_headings_are_numbered() {
        let set = anchors(LINKED);
        assert!(set.contains("notes") && set.contains("notes-1") && set.contains("the-av-hash"));
    }
}
