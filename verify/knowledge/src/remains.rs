//! What remains of the whole-DMG proof, `verify/knowledge/remains.toml`:
//! doc/what-remains.md written from it, and its references held to what
//! they name.
//!
//! The text names things as `{kind:name}`, or `{kind:name|shown}` to show
//! other words, and each must name something that exists:
//!
//! - `assumption`, `fact`, `decision`, `term`: an entry of the knowledge
//!   base (a decision links to its heading in doc/decisions.md);
//! - `lean`: a declaration of `lean/Ceres` or `lean/Sketch`, by its full
//!   name or its last components;
//! - `rust`: an item of a tracked `.rs` file (a path by its last part), or a
//!   module's file;
//! - `file`: a file or folder git knows of (linked);
//! - `section`: `FILE#N`, the heading of FILE numbered N (`2.5`, `1b`),
//!   linked to its anchor.
//!
//! An item with a status (open, under way, done) has an id, and the items'
//! text in section `open-assumptions` names exactly the open assumptions
//! (its other paragraphs may name others).

use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Write as _;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{Context, Result};
use serde::Deserialize;

use crate::assumptions::{self, Evidence};
use crate::facts::{anchor, headings};
use crate::text::wrap;
use crate::{decisions, facts, lean, terms};

/// The document's source.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Remains {
    pub title: String,
    /// The line under the title, without its asterisks.
    pub summary: String,
    pub intro: String,
    pub section: Vec<Section>,
}

/// A section: a level 2 heading and its parts.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Section {
    pub id: String,
    pub title: String,
    #[serde(default)]
    pub part: Vec<Part>,
}

/// Paragraphs, then a list.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Part {
    pub text: Option<String>,
    #[serde(default)]
    pub numbered: bool,
    #[serde(default)]
    pub item: Vec<Item>,
}

/// A list's item, with its own list and a paragraph after it.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Item {
    pub id: Option<String>,
    pub status: Option<Status>,
    /// Bold, before the text.
    pub lead: Option<String>,
    #[serde(default)]
    pub text: String,
    #[serde(default)]
    pub item: Vec<Self>,
    pub after: Option<String>,
}

/// Where an item stands.
#[derive(Clone, Copy, Debug, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "kebab-case")]
pub enum Status {
    Open,
    UnderWay,
    Done,
}

impl Status {
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Open => "open",
            Self::UnderWay => "under-way",
            Self::Done => "done",
        }
    }
}

impl Remains {
    /// Every item, with the id of its section, depth first.
    #[must_use]
    pub fn items(&self) -> Vec<(&str, &Item)> {
        let mut out = Vec::new();
        for s in &self.section {
            for p in &s.part {
                out.extend(walk(&p.item).into_iter().map(|i| (s.id.as_str(), i)));
            }
        }
        out
    }

    /// Every text that can hold references, with the id of its section.
    fn texts(&self) -> Vec<(&str, &str)> {
        let mut out = vec![("", self.intro.as_str())];
        for s in &self.section {
            for p in &s.part {
                if let Some(t) = &p.text {
                    out.push((&s.id, t));
                }
            }
        }
        for (s, item) in self.items() {
            out.extend(item_texts(item).map(|t| (s, t)));
        }
        out
    }
}

/// The document's source, from `verify/knowledge/remains.toml` under `root`.
pub fn load(root: &Path) -> Result<Remains> {
    let path = root.join("verify/knowledge/remains.toml");
    let text = fs::read_to_string(&path).with_context(|| format!("reading {}", path.display()))?;
    toml::from_str(&text).with_context(|| format!("parsing {}", path.display()))
}

/// A reference in a text: `{kind:name}` or `{kind:name|shown}`.
#[derive(Debug, PartialEq, Eq)]
pub struct Ref<'a> {
    pub kind: &'a str,
    pub name: &'a str,
    pub shown: Option<&'a str>,
}

const KINDS: [&str; 8] = [
    "assumption",
    "fact",
    "decision",
    "term",
    "lean",
    "rust",
    "file",
    "section",
];

/// The text's pieces: plain text, and references (or what a `{` opens that
/// is not one, as an error).
enum Piece<'a> {
    Plain(&'a str),
    Ref(Ref<'a>),
    Bad(&'a str),
}

fn pieces(text: &str) -> Vec<Piece<'_>> {
    let mut out = Vec::new();
    let mut rest = text;
    while let Some(at) = rest.find('{') {
        out.push(Piece::Plain(&rest[..at]));
        let after = &rest[at + 1..];
        let Some(close) = after.find('}') else {
            out.push(Piece::Bad(&rest[at..]));
            return out;
        };
        let inner = &after[..close];
        let (body, shown) = match inner.split_once('|') {
            Some((b, s)) => (b, Some(s)),
            None => (inner, None),
        };
        match body.split_once(':') {
            Some((kind, name)) if KINDS.contains(&kind) && !name.is_empty() => {
                out.push(Piece::Ref(Ref { kind, name, shown }));
            }
            _ => out.push(Piece::Bad(&rest[at..at + close + 2])),
        }
        rest = &after[close + 1..];
    }
    out.push(Piece::Plain(rest));
    out
}

/// The references of a text.
#[must_use]
pub fn refs(text: &str) -> Vec<Ref<'_>> {
    pieces(text)
        .into_iter()
        .filter_map(|p| match p {
            Piece::Ref(r) => Some(r),
            _ => None,
        })
        .collect()
}

/// What the references can name.
#[derive(Debug, Default)]
pub struct Names {
    pub assumptions: BTreeSet<String>,
    pub open_assumptions: BTreeSet<String>,
    pub facts: BTreeSet<String>,
    pub terms: BTreeSet<String>,
    /// A decision's id, and its heading's anchor in doc/decisions.md.
    pub decisions: BTreeMap<String, String>,
    /// Full names of the Lean declarations.
    pub lean: BTreeSet<String>,
    /// Names of Rust items, and the stems of `.rs` files.
    pub rust: BTreeSet<String>,
    /// Files git knows of.
    pub files: BTreeSet<String>,
    /// A document's numbered headings: number to anchor.
    pub sections: BTreeMap<String, BTreeMap<String, String>>,
}

impl Names {
    /// Everything under `root`.
    pub fn read(root: &Path) -> Result<Self> {
        let mut names = Self::default();
        for (id, a) in assumptions::load(root)? {
            if a.evidence == Evidence::Open {
                names.open_assumptions.insert(id.clone());
            }
            names.assumptions.insert(id);
        }
        names.facts = facts::load(root)?.into_keys().collect();
        names.terms = terms::load(root)?.all().map(|t| t.id.clone()).collect();
        names.decisions = decisions::load(root)?
            .decision
            .iter()
            .map(|d| (d.id.clone(), anchor(&d.heading().replace('`', ""))))
            .collect();
        names.lean = lean::scan(root)?
            .decls
            .into_iter()
            .map(|d| d.full)
            .collect();
        let files: Vec<PathBuf> = crate::links::known(root)?;
        for f in &files {
            let path = f.to_string_lossy().into_owned();
            let extension = f.extension().and_then(|e| e.to_str());
            if extension == Some("rs") {
                let text = fs::read_to_string(root.join(f)).unwrap_or_default();
                names.rust.extend(rust_items(&text));
                if let Some(stem) = f.file_stem() {
                    names.rust.insert(stem.to_string_lossy().into_owned());
                }
            }
            if extension == Some("md") {
                let text = fs::read_to_string(root.join(f)).unwrap_or_default();
                let numbered = numbered_headings(&text);
                if !numbered.is_empty() {
                    names.sections.insert(path.clone(), numbered);
                }
            }
            names.files.insert(path);
        }
        Ok(names)
    }

    fn file_or_folder(&self, name: &str) -> bool {
        let folder = format!("{}/", name.trim_end_matches('/'));
        self.files.contains(name)
            || self
                .files
                .range(folder.clone()..)
                .next()
                .is_some_and(|f| f.starts_with(&folder))
    }

    fn lean_decl(&self, name: &str) -> bool {
        let suffix = format!(".{name}");
        self.lean.contains(name) || self.lean.iter().any(|d| d.ends_with(&suffix))
    }

    fn knows(&self, r: &Ref) -> bool {
        match r.kind {
            "assumption" => self.assumptions.contains(r.name),
            "fact" => self.facts.contains(r.name),
            "decision" => self.decisions.contains_key(r.name),
            "term" => self.terms.contains(r.name),
            "lean" => self.lean_decl(r.name),
            "rust" => self
                .rust
                .contains(r.name.rsplit("::").next().unwrap_or(r.name)),
            "file" => self.file_or_folder(r.name),
            "section" => r.name.split_once('#').is_some_and(|(file, n)| {
                self.sections.get(file).is_some_and(|s| s.contains_key(n))
            }),
            _ => false,
        }
    }
}

/// The names a Rust text declares (`fn`, `struct`, `enum`, `const`,
/// `static`, `type`, `mod`, `trait`), and an enum's variants (the first
/// word of each line directly inside its braces).
fn rust_items(text: &str) -> BTreeSet<String> {
    const KEYWORDS: [&str; 8] = [
        "fn", "struct", "enum", "const", "static", "type", "mod", "trait",
    ];
    let ident = |word: &str| -> String {
        word.chars()
            .take_while(|c| c.is_alphanumeric() || *c == '_')
            .collect()
    };
    let mut out = BTreeSet::new();
    // The depth of braces inside the enum being read, if one is.
    let mut in_enum: Option<usize> = None;
    for line in text.lines() {
        let words: Vec<&str> = line.split_whitespace().collect();
        if let Some(depth) = in_enum {
            if depth == 1
                && let Some(first) = words.first()
                && !first.starts_with("//")
                && !first.starts_with('#')
            {
                let name = ident(first);
                if !name.is_empty() {
                    out.insert(name);
                }
            }
            let opened = line.matches('{').count();
            let closed = line.matches('}').count();
            let now = (depth + opened).saturating_sub(closed);
            in_enum = (now > 0).then_some(now);
        }
        for pair in words.windows(2) {
            if KEYWORDS.contains(&pair[0]) {
                let name = ident(pair[1]);
                if !name.is_empty() {
                    out.insert(name);
                }
                if pair[0] == "enum" && in_enum.is_none() && line.contains('{') {
                    in_enum = Some(line.matches('{').count() - line.matches('}').count());
                    in_enum = in_enum.filter(|&d| d > 0);
                }
            }
        }
    }
    out
}

/// A Markdown text's numbered headings (`## 2.5 The rest`, `### 1b. How`):
/// the number, and the heading's anchor.
fn numbered_headings(text: &str) -> BTreeMap<String, String> {
    let mut out = BTreeMap::new();
    for (_, heading) in headings(text) {
        let number: String = heading
            .chars()
            .take_while(|c| c.is_ascii_alphanumeric() || *c == '.')
            .collect();
        let number = number.trim_end_matches('.');
        let rest = &heading[number.len()..];
        if number.starts_with(|c: char| c.is_ascii_digit())
            && (rest.starts_with(' ') || rest.starts_with(". "))
        {
            out.entry(number.to_owned())
                .or_insert_with(|| anchor(&heading.replace('`', "")));
        }
    }
    out
}

/// A path as the document in doc/ links to it.
fn from_doc(path: &str) -> String {
    path.strip_prefix("doc/")
        .map_or_else(|| format!("../{path}"), str::to_owned)
}

/// A reference as the document shows it.
fn show(r: &Ref, names: &Names) -> String {
    let code = |s: &str| format!("`{s}`");
    match r.kind {
        "decision" => {
            let shown = r.shown.map_or_else(|| code(r.name), str::to_owned);
            names
                .decisions
                .get(r.name)
                .map_or_else(|| shown.clone(), |a| format!("[{shown}](decisions.md#{a})"))
        }
        "term" => {
            let shown = r.shown.map_or_else(|| code(r.name), str::to_owned);
            format!("[{shown}](glossary.md)")
        }
        "file" => {
            let shown = r.shown.map_or_else(
                || code(r.name.strip_prefix("doc/").unwrap_or(r.name)),
                str::to_owned,
            );
            format!("[{shown}]({})", from_doc(r.name))
        }
        "section" => {
            let (file, n) = r.name.split_once('#').unwrap_or((r.name, ""));
            let base = file.rsplit('/').next().unwrap_or(file);
            let shown = r
                .shown
                .map_or_else(|| format!("`{base}`, {n}"), str::to_owned);
            let target = names
                .sections
                .get(file)
                .and_then(|s| s.get(n))
                .map_or_else(|| from_doc(file), |a| format!("{}#{a}", from_doc(file)));
            format!("[{shown}]({target})")
        }
        _ => r.shown.map_or_else(|| code(r.name), str::to_owned),
    }
}

/// A text with its references as the document shows them.
pub(crate) fn resolve(text: &str, names: &Names) -> String {
    let mut out = String::new();
    for p in pieces(text) {
        match p {
            Piece::Plain(s) | Piece::Bad(s) => out.push_str(s),
            Piece::Ref(r) => out.push_str(&show(&r, names)),
        }
    }
    out
}

/// Paragraphs wrapped after `indent`, a blank line between them.
fn paragraphs(text: &str, indent: &str, names: &Names, lines: &mut Vec<String>) {
    for (i, paragraph) in text.trim().split("\n\n").enumerate() {
        if i > 0 {
            lines.push(String::new());
        }
        lines.extend(wrap(&resolve(paragraph, names), indent, indent));
    }
}

/// A list, each item's text after its marker, its own list and the
/// paragraph after it indented under the text. A list with an item that
/// holds more than its text is loose (a blank line between items).
pub(crate) fn list(
    items: &[Item],
    numbered: bool,
    indent: &str,
    names: &Names,
    lines: &mut Vec<String>,
) {
    let loose = items
        .iter()
        .any(|i| !i.item.is_empty() || i.after.is_some());
    for (n, item) in items.iter().enumerate() {
        if loose && n > 0 {
            lines.push(String::new());
        }
        let marker = if numbered {
            format!("{}. ", n + 1)
        } else {
            "- ".to_owned()
        };
        let inner = format!("{indent}{}", " ".repeat(marker.len()));
        let mut text = String::new();
        match item.status {
            Some(Status::Done) => text.push_str("*Done.* "),
            Some(Status::UnderWay) => text.push_str("*Under way.* "),
            Some(Status::Open) | None => {}
        }
        if let Some(lead) = &item.lead {
            let _ = write!(text, "**{}** ", lead.trim());
        }
        text.push_str(item.text.trim());
        let mut first = true;
        for (i, paragraph) in text.trim().split("\n\n").enumerate() {
            if i > 0 {
                lines.push(String::new());
            }
            let start = if first {
                format!("{indent}{marker}")
            } else {
                inner.clone()
            };
            lines.extend(wrap(&resolve(paragraph, names), &start, &inner));
            first = false;
        }
        if !item.item.is_empty() {
            list(&item.item, false, &inner, names, lines);
        }
        if let Some(after) = &item.after {
            lines.push(String::new());
            paragraphs(after, &inner, names, lines);
        }
    }
}

/// doc/what-remains.md, written from `remains`.
#[must_use]
pub fn document(remains: &Remains, names: &Names) -> String {
    let mut lines = vec![format!("# {}", remains.title), String::new()];
    lines.extend(wrap(&format!("*{}*", remains.summary.trim()), "", ""));
    lines.push(String::new());
    lines.extend(wrap(
        "Written from `verify/knowledge/remains.toml` by `cargo run -p \
         ceres-knowledge -- remains`: edit that file, not this one.",
        "",
        "",
    ));
    lines.push(String::new());
    paragraphs(&remains.intro, "", names, &mut lines);
    for s in &remains.section {
        lines.push(String::new());
        lines.push(format!("## {}", s.title));
        for p in &s.part {
            if let Some(text) = &p.text {
                lines.push(String::new());
                paragraphs(text, "", names, &mut lines);
            }
            if !p.item.is_empty() {
                lines.push(String::new());
                list(&p.item, p.numbered, "", names, &mut lines);
            }
        }
    }
    let mut out = lines.join("\n");
    out.push('\n');
    out
}

/// The section whose references to assumptions must be the open ones.
const OPEN_ASSUMPTIONS: &str = "open-assumptions";

/// Whether an id is lower case, digits and `-`.
fn well_formed(id: &str) -> bool {
    !id.is_empty()
        && id
            .chars()
            .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-')
}

/// `items` and their own lists, depth first.
pub(crate) fn walk(items: &[Item]) -> Vec<&Item> {
    let mut out = Vec::new();
    for item in items {
        out.push(item);
        out.extend(walk(&item.item));
    }
    out
}

/// An item's id that is ill formed or taken (`ids` holds those seen), and
/// a status without an id; `owner` names where the item is.
pub(crate) fn item_problems(
    owner: &str,
    item: &Item,
    ids: &mut BTreeSet<String>,
    problems: &mut Vec<String>,
) {
    match &item.id {
        Some(id) => {
            if !well_formed(id) {
                problems.push(format!("{id}: an id is lower case, digits and -"));
            }
            if !ids.insert(id.clone()) {
                problems.push(format!("{id}: two entries with this id"));
            }
        }
        None if item.status.is_some() => {
            problems.push(format!("{owner}: an item with a status has an id"));
        }
        None => {}
    }
}

/// A `{` that opens no reference, and a reference that names nothing, in
/// `text`; `owner` names where the text is.
pub(crate) fn text_problems(owner: &str, text: &str, names: &Names, problems: &mut Vec<String>) {
    for p in pieces(text) {
        match p {
            Piece::Bad(b) => problems.push(format!("{owner}: {b}: not a reference")),
            Piece::Ref(r) => {
                if !names.knows(&r) {
                    problems.push(format!("{owner}: {{{}:{}}} names nothing", r.kind, r.name));
                }
            }
            Piece::Plain(_) => {}
        }
    }
}

/// The texts of an item that can hold references.
pub(crate) fn item_texts(item: &Item) -> impl Iterator<Item = &str> {
    [
        item.lead.as_deref(),
        Some(item.text.as_str()),
        item.after.as_deref(),
    ]
    .into_iter()
    .flatten()
}

/// What does not hold together, one line per problem.
///
/// An id that is not lower case, digits and `-`, or is repeated; an item
/// with a status and no id; a part with nothing in it; a `{` that opens no
/// reference; a reference that names nothing; and section
/// `open-assumptions` naming other than the open assumptions.
#[must_use]
pub fn problems(remains: &Remains, names: &Names) -> Vec<String> {
    let mut problems = Vec::new();
    let mut ids = BTreeSet::new();
    for s in &remains.section {
        if !well_formed(&s.id) {
            problems.push(format!("{}: an id is lower case, digits and -", s.id));
        }
        if !ids.insert(s.id.clone()) {
            problems.push(format!("{}: two entries with this id", s.id));
        }
        for p in &s.part {
            if p.text.is_none() && p.item.is_empty() {
                problems.push(format!("{}: a part with neither text nor items", s.id));
            }
        }
    }
    for (s, item) in remains.items() {
        item_problems(s, item, &mut ids, &mut problems);
    }
    for (s, text) in remains.texts() {
        text_problems(s, text, names, &mut problems);
    }
    let mut open = BTreeSet::new();
    for (s, item) in remains.items() {
        if s == OPEN_ASSUMPTIONS {
            open.extend(
                refs(&item.text)
                    .into_iter()
                    .filter(|r| r.kind == "assumption")
                    .map(|r| r.name.to_owned()),
            );
        }
    }
    for missing in names.open_assumptions.difference(&open) {
        problems.push(format!(
            "{OPEN_ASSUMPTIONS}: the open assumption {missing} is not named"
        ));
    }
    for extra in open.difference(&names.open_assumptions) {
        problems.push(format!(
            "{OPEN_ASSUMPTIONS}: {extra} is not an open assumption"
        ));
    }
    problems
}

#[cfg(test)]
mod tests {
    use super::{Item, Names, Part, Ref, Remains, Section, Status, document, problems, refs};

    fn names() -> Names {
        let mut n = Names::default();
        n.assumptions.extend(["a-open".into(), "a-proved".into()]);
        n.open_assumptions.insert("a-open".into());
        n.lean.insert("Sketch.latch_step".into());
        n.files.insert("doc/proof-plan.md".into());
        n.files.insert("verify/kani/screen/run.sh".into());
        n.sections.insert(
            "doc/proof-plan.md".into(),
            [("2.5".to_owned(), "25-the-rest".to_owned())].into(),
        );
        n
    }

    fn item(id: Option<&str>, status: Option<Status>, text: &str) -> Item {
        Item {
            id: id.map(str::to_owned),
            status,
            lead: None,
            text: text.into(),
            item: Vec::new(),
            after: None,
        }
    }

    fn remains(sections: Vec<Section>) -> Remains {
        Remains {
            title: "t".into(),
            summary: "Reference: s.".into(),
            intro: "i".into(),
            section: sections,
        }
    }

    fn section(id: &str, items: Vec<Item>) -> Section {
        Section {
            id: id.into(),
            title: "T".into(),
            part: vec![Part {
                text: None,
                numbered: false,
                item: items,
            }],
        }
    }

    #[test]
    fn an_enum_s_variants_are_items() {
        let items = super::rust_items(
            "pub enum State {\n    /// doc\n    LcdOn = 0,\n    #[default]\n    Scan { a: u8 },\n}\nfn after() {\n    Gone\n}\n",
        );
        assert!(
            ["State", "LcdOn", "Scan", "after"]
                .iter()
                .all(|n| items.contains(*n))
        );
        assert!(!items.contains("a") && !items.contains("Gone"));
    }

    #[test]
    fn references_are_read() {
        assert_eq!(
            refs("a {lean:K} and {file:doc/x.md|the plan}."),
            [
                Ref {
                    kind: "lean",
                    name: "K",
                    shown: None
                },
                Ref {
                    kind: "file",
                    name: "doc/x.md",
                    shown: Some("the plan")
                },
            ]
        );
    }

    #[test]
    fn what_holds_together_passes() {
        let r = remains(vec![
            section(
                "gaps",
                vec![item(
                    Some("one"),
                    Some(Status::Open),
                    "{lean:latch_step} ({section:doc/proof-plan.md#2.5}), \
                     {file:verify/kani/screen/}",
                )],
            ),
            section(
                "open-assumptions",
                vec![item(None, None, "{assumption:a-open}")],
            ),
        ]);
        assert_eq!(problems(&r, &names()), Vec::<String>::new());
    }

    #[test]
    #[expect(
        clippy::literal_string_with_formatting_args,
        reason = "the problems quote the references, which are in braces"
    )]
    fn each_break_is_found() {
        let r = remains(vec![
            section(
                "gaps",
                vec![
                    item(None, Some(Status::Done), "{lean:gone} {file:doc/no.md}"),
                    item(
                        Some("One"),
                        None,
                        "{section:doc/proof-plan.md#9} {oops} {lean:x",
                    ),
                    item(Some("gaps"), None, ""),
                ],
            ),
            section(
                "open-assumptions",
                vec![item(None, None, "{assumption:a-proved}")],
            ),
        ]);
        assert_eq!(
            problems(&r, &names()),
            [
                "gaps: an item with a status has an id",
                "One: an id is lower case, digits and -",
                "gaps: two entries with this id",
                "gaps: {lean:gone} names nothing",
                "gaps: {file:doc/no.md} names nothing",
                "gaps: {section:doc/proof-plan.md#9} names nothing",
                "gaps: {oops}: not a reference",
                "gaps: {lean:x: not a reference",
                "open-assumptions: the open assumption a-open is not named",
                "open-assumptions: a-proved is not an open assumption",
            ]
        );
    }

    #[test]
    fn references_are_shown_and_linked() {
        let mut nested = item(Some("one"), Some(Status::Done), "{lean:latch_step} holds.");
        nested.lead = Some("Lead.".into());
        nested.item = vec![item(None, None, "a"), item(None, None, "b")];
        nested.after = Some("After ({section:doc/proof-plan.md#2.5}).".into());
        let r = remains(vec![section("gaps", vec![nested, item(None, None, "c")])]);
        let doc = document(&r, &names());
        assert!(doc.contains(
            "- *Done.* **Lead.** `latch_step` holds.\n  - a\n  - b\n\n  After \
             ([`proof-plan.md`, 2.5](proof-plan.md#25-the-rest)).\n\n- c\n"
        ));
    }
}
