//! What the Lean proofs say of themselves: their declarations, and the tags
//! before them.
//!
//! Read from `lean/Ceres` (not its translation, `Gen`) and `lean/Sketch`,
//! with the namespaces around each declaration. A tag is in a comment, and on
//! the next declaration, of any kind.
//!
//! - `@assumes <id>` and `@discharges <id>`: what it takes as given and what
//!   it proves, as a Kani harness's tags (`assumptions`).
//! - `@kani <harness>...`: a `Kani...` claim, and the harnesses (as
//!   `kani.sh status` names them) that prove it.
//! - The known differences. A known difference (a `K`) is where a block's
//!   theorem says nothing: the proofs use only that it does not hold, so one
//!   that holds everywhere makes the theorem empty and no proof notices
//!   (`KDot` did, from 2026-11-26 to 2026-12-16). So each `def` of one says
//!   what it is: `@difference` (it has cases of its own, and a theorem shows
//!   it false somewhere it should be), `@difference-unshown` (the same, with
//!   no such theorem yet) or `@composes` (it only joins others: `wireK`,
//!   `iterateK`, ...). A theorem that shows some false says so with
//!   `@not-here` and their names (as short as is unique), each of which its
//!   statement names.
//!
//! The checks (`verify/knowledge/knowledge.dl`) refuse a `def` named like a
//! known difference without a tag, a `@difference` that no theorem shows
//! false, an `@difference-unshown` that one does, a `@not-here` that names
//! none, and a `Kani...` claim the proofs use with no verified harness.

use {
    crate::assumptions::{Claim, tag_ids},
    anyhow::{Context as _, Result},
    std::{
        fs, mem,
        path::{Path, PathBuf},
    },
};

/// A `def` or `abbrev`: its name with the namespaces around it, and where.
#[derive(Debug)]
pub struct Def {
    pub full: String,
    pub name: String,
    pub file: PathBuf,
    pub line: usize,
}

/// A difference tag and the declaration after it.
#[derive(Debug)]
pub struct DifferenceTag {
    /// `difference`, `difference-unshown` or `composes`.
    pub kind: &'static str,
    /// The declaration's full name ("" for none).
    pub decl: String,
    /// Its keyword (`def`, `theorem`, ...), "none" for none.
    pub keyword: String,
    pub file: PathBuf,
    pub line: usize,
}

/// A `@not-here` name and the theorem after it.
#[derive(Debug)]
pub struct NotHere {
    pub theorem: String,
    pub id: String,
    /// Whether the theorem's statement (to its `:=`) names it.
    pub stated: bool,
    pub file: PathBuf,
    pub line: usize,
}

/// A declaration: its full name, keyword and place.
#[derive(Debug)]
pub struct Decl {
    pub full: String,
    pub keyword: String,
    pub file: PathBuf,
    pub line: usize,
}

/// An `@assumes` or `@discharges` tag and the declaration after it.
#[derive(Debug)]
pub struct ClaimTag {
    pub claim: Claim,
    pub id: String,
    pub decl: String,
    pub file: PathBuf,
    pub line: usize,
}

/// A harness that a `@kani` tag names, and the declaration after it.
#[derive(Debug)]
pub struct KaniTag {
    pub decl: String,
    pub harness: String,
    pub file: PathBuf,
    pub line: usize,
}

/// What the Lean proofs say of themselves.
#[derive(Debug, Default)]
pub struct Lean {
    pub decls: Vec<Decl>,
    pub defs: Vec<Def>,
    pub tags: Vec<DifferenceTag>,
    pub not_here: Vec<NotHere>,
    pub claims: Vec<ClaimTag>,
    pub kani: Vec<KaniTag>,
}

const KINDS: [&str; 3] = ["difference-unshown", "difference", "composes"];

/// Reads `lean/Ceres` (not its translation, `Gen`) and `lean/Sketch`.
pub fn scan(root: &Path) -> Result<Lean> {
    let mut out = Lean::default();
    for dir in ["Ceres", "Sketch"] {
        collect(root, &root.join("lean").join(dir), &mut out)?;
    }
    Ok(out)
}

fn collect(root: &Path, dir: &Path, out: &mut Lean) -> Result<()> {
    let mut entries: Vec<_> = fs::read_dir(dir)
        .with_context(|| format!("reading {}", dir.display()))?
        .map(|e| e.map(|e| e.path()))
        .collect::<Result<_, _>>()?;
    entries.sort();
    for path in entries {
        if path.is_dir() {
            if path.file_name().and_then(|n| n.to_str()) != Some("Gen") {
                collect(root, &path, out)?;
            }
        } else if path.extension().and_then(|e| e.to_str()) == Some("lean") {
            let text =
                fs::read_to_string(&path).with_context(|| format!("reading {}", path.display()))?;
            let file = path.strip_prefix(root).unwrap_or(&path).to_path_buf();
            read_file(&text, &file, out);
        }
    }
    Ok(())
}

/// One open scope: a namespace's components, or a section (none).
type Scope = Vec<String>;

/// The tags read and not yet on a declaration, with their lines.
#[derive(Default)]
struct Pending {
    kinds: Vec<(&'static str, usize)>,
    ids: Vec<(String, usize)>,
    claims: Vec<(Claim, String, usize)>,
    kani: Vec<(String, usize)>,
}

fn read_file(text: &str, file: &Path, out: &mut Lean) {
    let lines: Vec<&str> = text.lines().collect();
    let mut scopes: Vec<Scope> = Vec::new();
    let mut pending = Pending::default();
    let mut in_comment = false;
    for (index, line) in lines.iter().enumerate() {
        if in_comment {
            if line.contains("-/") {
                in_comment = false;
            }
            continue;
        }
        let trimmed = line.trim_start();
        if let Some(comment) = trimmed.strip_prefix("--") {
            if let Some(kind) = difference_kind(comment) {
                pending.kinds.push((kind, index + 1));
            }
            for id in names_after(comment, "@not-here ") {
                pending.ids.push((id.to_owned(), index + 1));
            }
            for harness in names_after(comment, "@kani ") {
                pending.kani.push((harness.to_owned(), index + 1));
            }
            for claim in Claim::ALL {
                for id in tag_ids(comment, claim.tag()) {
                    pending.claims.push((claim, id.to_owned(), index + 1));
                }
            }
            continue;
        }
        if let Some(at) = line.find("/-") {
            if !line[at..].contains("-/") {
                in_comment = true;
            }
            if at == 0 {
                continue;
            }
        }
        if line.starts_with(char::is_whitespace) {
            continue;
        }
        let words: Vec<&str> = line.split_whitespace().collect();
        match words.as_slice() {
            ["namespace", name, ..] => {
                scopes.push(name.split('.').map(str::to_owned).collect());
                continue;
            }
            ["section", ..] | ["noncomputable", "section", ..] => {
                scopes.push(Vec::new());
                continue;
            }
            ["end", ..] => {
                scopes.pop();
                continue;
            }
            _ => {}
        }
        let Some((keyword, name)) = declaration(line) else {
            continue;
        };
        let full = scopes
            .iter()
            .flatten()
            .map(String::as_str)
            .chain(std::iter::once(name))
            .collect::<Vec<_>>()
            .join(".");
        let at = Place {
            file,
            line: index + 1,
        };
        declare(out, &mut pending, at, keyword, &full, &lines[index..]);
    }
    let at = Place { file, line: 0 };
    declare(out, &mut pending, at, "none", "", &[]);
}

/// A declaration's file and line.
#[derive(Clone, Copy)]
struct Place<'a> {
    file: &'a Path,
    line: usize,
}

/// Puts the pending tags on the declaration `full` (`keyword` "none" and
/// `full` "" for none) at `at`, whose lines start at `from`, and records it
/// if it is a `def`.
fn declare(
    out: &mut Lean,
    pending: &mut Pending,
    at: Place,
    keyword: &str,
    full: &str,
    from: &[&str],
) {
    for (kind, line) in mem::take(&mut pending.kinds) {
        out.tags.push(DifferenceTag {
            kind,
            decl: full.to_owned(),
            keyword: keyword.to_owned(),
            file: at.file.to_path_buf(),
            line,
        });
    }
    for (claim, id, line) in mem::take(&mut pending.claims) {
        out.claims.push(ClaimTag {
            claim,
            id,
            decl: full.to_owned(),
            file: at.file.to_path_buf(),
            line,
        });
    }
    for (harness, line) in mem::take(&mut pending.kani) {
        out.kani.push(KaniTag {
            decl: full.to_owned(),
            harness,
            file: at.file.to_path_buf(),
            line,
        });
    }
    if keyword != "none" {
        out.decls.push(Decl {
            full: full.to_owned(),
            keyword: keyword.to_owned(),
            file: at.file.to_path_buf(),
            line: at.line,
        });
    }
    if matches!(keyword, "theorem" | "none") {
        let statement = statement(from);
        for (id, line) in mem::take(&mut pending.ids) {
            let last = id.rsplit('.').next().unwrap_or(&id);
            out.not_here.push(NotHere {
                stated: names(&statement, last),
                theorem: full.to_owned(),
                id,
                file: at.file.to_path_buf(),
                line,
            });
        }
    }
    if matches!(keyword, "def" | "abbrev") {
        out.defs.push(Def {
            full: full.to_owned(),
            name: full.rsplit('.').next().unwrap_or(full).to_owned(),
            file: at.file.to_path_buf(),
            line: at.line,
        });
    }
}

/// The difference tag a comment holds, if one.
fn difference_kind(comment: &str) -> Option<&'static str> {
    let at = comment.find('@')?;
    let word: String = comment[at + 1..]
        .chars()
        .take_while(|c| c.is_ascii_lowercase() || *c == '-')
        .collect();
    KINDS.into_iter().find(|k| *k == word)
}

/// The names after a comment's `tag` (`@not-here `, `@kani `): Lean names,
/// or Rust paths (a family's ending in `*`).
fn names_after<'a>(comment: &'a str, tag: &str) -> impl Iterator<Item = &'a str> {
    let rest = comment
        .find(tag)
        .map_or("", |at| &comment[at + tag.len()..]);
    rest.split_whitespace().take_while(|w| {
        w.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '_' | '.' | '\'' | ':' | '*'))
    })
}

/// A top-level declaration's keyword and name, past its modifiers and
/// attributes.
fn declaration(line: &str) -> Option<(&str, &str)> {
    let mut rest = line.trim_start();
    while let Some(after) = rest.strip_prefix("@[") {
        rest = after[after.find(']')? + 1..].trim_start();
    }
    let mut words = rest.split_whitespace();
    let mut word = words.next()?;
    while matches!(
        word,
        "private" | "protected" | "noncomputable" | "partial" | "unsafe"
    ) {
        word = words.next()?;
    }
    let keyword = match word {
        "def" | "abbrev" | "theorem" | "lemma" | "structure" | "inductive" | "instance"
        | "class" | "opaque" | "axiom" => word,
        _ => return None,
    };
    let name = words.next()?;
    let end = name
        .find(|c: char| !(c.is_alphanumeric() || matches!(c, '_' | '.' | '\'')))
        .unwrap_or(name.len());
    (end > 0).then(|| {
        (
            if keyword == "lemma" {
                "theorem"
            } else {
                keyword
            },
            &name[..end],
        )
    })
}

/// A theorem's statement: its lines to the first `:=`.
fn statement(lines: &[&str]) -> String {
    let mut text = String::new();
    for line in lines {
        if let Some(at) = line.find(":=") {
            text.push_str(&line[..at]);
            break;
        }
        text.push_str(line);
        text.push(' ');
    }
    text
}

/// Whether `text` holds `name` as a whole word.
fn names(text: &str, name: &str) -> bool {
    let word = |c: char| c.is_alphanumeric() || c == '_' || c == '\'';
    text.match_indices(name)
        .any(|(at, _)| !text[..at].ends_with(word) && !text[at + name.len()..].starts_with(word))
}

#[cfg(test)]
mod tests {
    use super::{Lean, declaration, difference_kind, names, names_after, read_file};
    use std::path::Path;

    #[test]
    fn declarations_are_found() {
        assert_eq!(
            declaration("noncomputable def KDot (n : NetLine) : Prop :="),
            Some(("def", "KDot"))
        );
        assert_eq!(
            declaration("@[simp] private theorem a_b : x = x := rfl"),
            Some(("theorem", "a_b"))
        );
        assert_eq!(declaration("/-- def not_this -/"), None);
    }

    #[test]
    fn tags_are_read() {
        assert_eq!(difference_kind(" @difference"), Some("difference"));
        assert_eq!(
            difference_kind(" @difference-unshown"),
            Some("difference-unshown")
        );
        assert_eq!(difference_kind(" @differences"), None);
        let ids: Vec<_> =
            names_after(" @not-here KDot bus_side.KDma (at rest)", "@not-here ").collect();
        assert_eq!(ids, ["KDot", "bus_side.KDma"]);
    }

    #[test]
    fn statements_name_whole_words() {
        assert!(names("¬ KDot n c i j", "KDot"));
        assert!(!names("¬ KDotD n c i j", "KDot"));
    }

    #[test]
    fn files_are_read() {
        let text = "namespace a.b\n-- @difference\ndef K1 : Prop := True\n\
            section\n-- @not-here K1\ntheorem t (h : x) :\n  ¬ K1 := by\n  simp\nend\n\
            end a.b\ndef c : Nat := 0\n";
        let mut out = Lean::default();
        read_file(text, Path::new("f.lean"), &mut out);
        assert_eq!(out.defs[0].full, "a.b.K1");
        assert_eq!(out.defs[1].full, "c");
        assert_eq!(out.tags[0].decl, "a.b.K1");
        assert_eq!(out.not_here[0].theorem, "a.b.t");
        assert!(out.not_here[0].stated);
        assert_eq!(out.decls.len(), 3);
    }

    #[test]
    fn claims_and_harnesses_go_to_the_next_declaration() {
        let text = "namespace n\n/-- A claim. -/\n-- @kani a::b::netlist_x a::y\n\
            -- @assumes some-thing\ndef KaniX : Prop := True\nend n\n";
        let mut out = Lean::default();
        read_file(text, Path::new("f.lean"), &mut out);
        let harnesses: Vec<_> = out.kani.iter().map(|k| k.harness.as_str()).collect();
        assert_eq!(harnesses, ["a::b::netlist_x", "a::y"]);
        assert_eq!(out.kani[0].decl, "n.KaniX");
        assert_eq!(out.claims[0].id, "some-thing");
        assert_eq!(out.claims[0].decl, "n.KaniX");
    }
}
