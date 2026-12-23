//! The plan's records, `verify/knowledge/plan.toml`.
//!
//! The state of each part, written into its region of doc/proof-plan.md, and
//! part 10's steps, into theirs of doc/cheaper-proofs.md (the rest of both is
//! prose, edited as such), and held to what they name.
//!
//! A part's row names a numbered heading of the plan, and links to it. Its
//! text and the steps' name things as `{kind:name}`, as
//! `remains.toml`'s do (`crate::remains`).

use std::collections::BTreeSet;
use std::fmt::Write as _;
use std::fs;
use std::path::Path;

use anyhow::{Context, Result};
use serde::Deserialize;

use crate::remains::{Item, Names, item_problems, item_texts, list, resolve, text_problems, walk};

/// The plan's document, whose status table the records write.
pub const DOCUMENT: &str = "doc/proof-plan.md";
/// The document whose list of part 10's steps they write.
pub const STEPS_DOCUMENT: &str = "doc/cheaper-proofs.md";

/// The plan's records.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Plan {
    pub part: Vec<Part>,
    /// Part 10's steps, in order.
    pub step: Vec<Item>,
    /// The Kani harnesses whose verdicts wait for a step.
    #[serde(default)]
    pub wait: Vec<Wait>,
}

/// Kani harnesses whose verdicts wait for a step of part 10.
///
/// The step runs them again: until it is done, a verdict of theirs
/// `kani.sh status` has as stale is not one the top theorem lacks
/// (`kani-claims-unverified`). Stale is also a verdict failed on other
/// sources: the harnesses are not run until the step, and what is run of
/// them meanwhile is said where it is.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Wait {
    /// The step's id.
    pub step: String,
    /// The harnesses' paths begin with one of these.
    pub harnesses: Vec<String>,
    /// Why they wait.
    pub text: String,
}

/// A part's row in the status table.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Part {
    /// Its heading's number (`1a`, `2.5`, `10`).
    pub number: String,
    /// A few words after the number.
    pub title: String,
    pub status: Status,
    /// What the state says beyond its word.
    pub text: String,
}

/// Where a part stands.
#[derive(Clone, Copy, Debug, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "kebab-case")]
pub enum Status {
    NotStarted,
    Designed,
    UnderWay,
    Done,
}

impl Status {
    #[must_use]
    pub const fn words(self) -> &'static str {
        match self {
            Self::NotStarted => "not started",
            Self::Designed => "designed",
            Self::UnderWay => "under way",
            Self::Done => "done",
        }
    }
}

/// The plan's records, from `verify/knowledge/plan.toml` under `root`.
pub fn load(root: &Path) -> Result<Plan> {
    let path = root.join("verify/knowledge/plan.toml");
    let text = fs::read_to_string(&path).with_context(|| format!("reading {}", path.display()))?;
    toml::from_str(&text).with_context(|| format!("parsing {}", path.display()))
}

/// The status table's lines.
#[must_use]
pub fn status_table(plan: &Plan, names: &Names) -> String {
    let anchors = names.sections.get(DOCUMENT);
    let mut out = String::from("| Part | State |\n|---|---|\n");
    for p in &plan.part {
        let number = anchors
            .and_then(|a| a.get(&p.number))
            .map_or_else(|| p.number.clone(), |a| format!("[{}](#{a})", p.number));
        let text = resolve(p.text.trim(), names);
        let joint = if text.is_empty() || text.starts_with([',', ';', ':', '.']) {
            ""
        } else {
            " "
        };
        let _ = writeln!(
            out,
            "| {number} {} | {}{joint}{text} |",
            resolve(&p.title, names),
            p.status.words()
        );
    }
    out
}

/// Part 10's steps, as a numbered list.
#[must_use]
pub fn steps(plan: &Plan, names: &Names) -> String {
    let mut lines = Vec::new();
    list(&plan.step, true, "", names, &mut lines);
    let mut out = lines.join("\n");
    out.push('\n');
    out
}

/// The regions the records write: the document, the region's name, its lines.
#[must_use]
pub fn regions(plan: &Plan, names: &Names) -> [(&'static str, &'static str, String); 2] {
    [
        (DOCUMENT, "plan.status", status_table(plan, names)),
        (STEPS_DOCUMENT, "plan.steps", steps(plan, names)),
    ]
}

/// What does not hold together, one line per problem.
///
/// A part whose number is not a numbered heading of the plan or is
/// repeated, a step's id or status as `remains` refuses an item's, and a
/// reference that names nothing.
#[must_use]
pub fn problems(plan: &Plan, names: &Names) -> Vec<String> {
    let mut problems = Vec::new();
    let mut numbers = BTreeSet::new();
    let headings = names.sections.get(DOCUMENT);
    for p in &plan.part {
        if !headings.is_some_and(|h| h.contains_key(&p.number)) {
            problems.push(format!(
                "part {}: no heading of {DOCUMENT} has that number",
                p.number
            ));
        }
        if !numbers.insert(p.number.clone()) {
            problems.push(format!("part {}: two rows", p.number));
        }
        for text in [&p.title, &p.text] {
            text_problems(&format!("part {}", p.number), text, names, &mut problems);
        }
    }
    for w in &plan.wait {
        let what = format!("the harnesses waiting for {}", w.step);
        match walk(&plan.step)
            .into_iter()
            .find(|i| i.id.as_deref() == Some(w.step.as_str()))
        {
            None => problems.push(format!("{what}: no step has that id")),
            Some(i) if i.status == Some(crate::remains::Status::Done) => {
                problems.push(format!("{what}: the step is done, so they wait no more"));
            }
            Some(_) => {}
        }
        if w.harnesses.is_empty() {
            problems.push(format!("{what}: no harnesses"));
        }
        text_problems(&what, &w.text, names, &mut problems);
    }
    let mut ids = BTreeSet::new();
    for item in walk(&plan.step) {
        item_problems("a step", item, &mut ids, &mut problems);
        for text in item_texts(item) {
            text_problems(
                item.id.as_deref().unwrap_or("a step"),
                text,
                names,
                &mut problems,
            );
        }
    }
    problems
}

#[cfg(test)]
mod tests {
    use super::{Part, Plan, Status, problems, status_table};
    use crate::remains::{Item, Names};

    fn names() -> Names {
        let mut n = Names::default();
        n.sections.insert(
            super::DOCUMENT.into(),
            [("2.5".to_owned(), "25-the-rest".to_owned())].into(),
        );
        n.files.insert("lean/Sketch/DmgRegs.lean".into());
        n
    }

    fn part(number: &str, text: &str) -> Part {
        Part {
            number: number.into(),
            title: "registers".into(),
            status: Status::UnderWay,
            text: text.into(),
        }
    }

    fn step(id: Option<&str>, status: Option<crate::remains::Status>) -> Item {
        Item {
            id: id.map(str::to_owned),
            status,
            lead: None,
            text: "t".into(),
            item: Vec::new(),
            after: None,
        }
    }

    #[test]
    fn rows_link_their_headings() {
        let plan = Plan {
            part: vec![part("2.5", "({file:lean/Sketch/DmgRegs.lean})")],
            step: Vec::new(),
            wait: Vec::new(),
        };
        assert_eq!(
            status_table(&plan, &names()),
            "| Part | State |\n|---|---|\n| [2.5](#25-the-rest) registers | under way \
             ([`lean/Sketch/DmgRegs.lean`](../lean/Sketch/DmgRegs.lean)) |\n"
        );
        assert_eq!(problems(&plan, &names()), Vec::<String>::new());
    }

    #[test]
    #[expect(
        clippy::literal_string_with_formatting_args,
        reason = "the problems quote the references, which are in braces"
    )]
    fn each_break_is_found() {
        let plan = Plan {
            part: vec![
                part("2.6", "x"),
                part("2.5", "{lean:gone}"),
                part("2.5", "y"),
            ],
            step: vec![
                step(None, Some(crate::remains::Status::Done)),
                step(Some("a"), None),
                step(Some("a"), None),
                step(Some("d"), Some(crate::remains::Status::Done)),
            ],
            wait: vec![
                super::Wait {
                    step: "z".into(),
                    harnesses: vec!["m::".into()],
                    text: String::new(),
                },
                super::Wait {
                    step: "d".into(),
                    harnesses: Vec::new(),
                    text: String::new(),
                },
            ],
        };
        assert_eq!(
            problems(&plan, &names()),
            [
                "part 2.6: no heading of doc/proof-plan.md has that number",
                "part 2.5: {lean:gone} names nothing",
                "part 2.5: two rows",
                "the harnesses waiting for z: no step has that id",
                "the harnesses waiting for d: the step is done, so they wait no more",
                "the harnesses waiting for d: no harnesses",
                "a step: an item with a status has an id",
                "a: two entries with this id",
            ]
        );
    }
}
