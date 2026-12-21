//! Prints the lists that the facts of `facts.toml` give: the open
//! questions and what settling them takes, where ceres departs from the
//! netlist and what that rests on, the races, and where the code tags each
//! fact. `tsv DIR` writes the facts, their tags, the races of `races.toml`,
//! the rules of `rules.toml`, and the assumptions of the proofs
//! (`assumptions.toml`) with ceres-core's harnesses and their tags, and the
//! Lean proofs' declarations with their tags, as tables, for the knowledge base (`knowledge.sh`).
//! `glossary`, `decisions` and `remains` print doc/glossary.md,
//! doc/decisions.md and doc/what-remains.md as their sources (`terms.toml`,
//! `decisions.toml`, `remains.toml`) write them; `plan` writes the plan's
//! records (`plan.toml`) into their regions of doc/proof-plan.md, in place; `commits BASE
//! [TIP]` prints the commits from BASE to TIP (HEAD) that break the commit
//! convention, and fails if there are any.
//!
//! Usage: `cargo run -p ceres-knowledge --
//! [open|netlist|races|tags|tsv DIR|glossary|decisions|remains|plan|commits BASE [TIP]]` (the
//! first four without an argument).

use ceres_knowledge::{
    assumptions, commits, decisions, documents,
    facts::{Emulators, Facts, Hardware, Need, Netlist, Race, load, repo_root, tags},
    lean, links, plan, races, remains, rules, terms,
};
use std::{collections::BTreeMap, fs, io::Write as _, path::Path};

const USAGE: &str = "usage: facts [open|netlist|races|tags|tsv DIR|glossary|decisions|remains|plan|commits BASE [TIP]]";

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let root = repo_root();
    let facts = load(&root).expect("verify/knowledge/facts.toml");
    match args.first().map(String::as_str) {
        None => {
            open(&facts);
            netlist(&facts);
            races(&facts);
            tagged(&facts);
        }
        Some("open") => open(&facts),
        Some("netlist") => netlist(&facts),
        Some("races") => races(&facts),
        Some("tags") => tagged(&facts),
        Some("tsv") if args.len() == 2 => tsv(&facts, Path::new(&args[1])),
        Some("glossary") => {
            let terms = terms::load(&root).expect("verify/knowledge/terms.toml");
            let known = links::known(&root).expect("git ls-files");
            let uses = terms::retired_uses(&root, &terms, &known).expect("the sources");
            print!("{}", terms::glossary(&terms, &uses));
        }
        Some("decisions") => {
            let found = decisions::load(&root).expect("verify/knowledge/decisions.toml");
            print!("{}", decisions::document(&found));
        }
        Some("plan") => {
            let found = plan::load(&root).expect("verify/knowledge/plan.toml");
            let names = remains::Names::read(&root).expect("the knowledge base and the sources");
            let path = root.join(plan::DOCUMENT);
            let mut text = fs::read_to_string(&path).expect("doc/proof-plan.md");
            for (name, lines) in plan::regions(&found, &names) {
                text = ceres_knowledge::text::with_region(&text, name, &lines)
                    .unwrap_or_else(|| panic!("doc/proof-plan.md has no region {name}"));
            }
            fs::write(&path, text).expect("doc/proof-plan.md");
        }
        Some("remains") => {
            let found = remains::load(&root).expect("verify/knowledge/remains.toml");
            let names = remains::Names::read(&root).expect("the knowledge base and the sources");
            print!("{}", remains::document(&found, &names));
        }
        Some("commits") if (2..=3).contains(&args.len()) => {
            let tip = args.get(2).map_or("HEAD", String::as_str);
            let found = commits::check(&args[1], tip).expect("git log");
            for line in &found {
                println!("{line}");
            }
            if !found.is_empty() {
                std::process::exit(1);
            }
        }
        Some(_) => {
            eprintln!("{USAGE}");
            std::process::exit(2);
        }
    }
}

/// The open questions, then how many of them each need serves.
fn open(facts: &Facts) {
    println!("Open questions:");
    let mut served: BTreeMap<Need, Vec<&str>> = BTreeMap::new();
    for (id, fact) in facts.iter().filter(|(_, f)| !f.open.is_empty()) {
        let needs: Vec<_> = fact.needs.iter().map(|n| n.name()).collect();
        println!("  {id}: {}", fact.title);
        println!("      needs {}", needs.join(", "));
        for need in &fact.needs {
            served.entry(*need).or_default().push(id);
        }
    }
    println!("\nWhat to get, by how many open facts it serves:");
    let mut served: Vec<_> = served.into_iter().collect();
    served.sort_by_key(|(_, ids)| std::cmp::Reverse(ids.len()));
    for (need, ids) in served {
        println!("  {:26} {:2}", need.name(), ids.len());
    }
    println!();
}

/// Where ceres departs from the netlist, and what each departure rests on.
fn netlist(facts: &Facts) {
    println!("Where ceres departs from the netlist:");
    for (id, fact) in facts.iter().filter(|(_, f)| f.netlist == Netlist::Differs) {
        let rests_on = match (fact.hardware, fact.open.is_empty()) {
            (Hardware::Same, true) => "hardware tests".to_owned(),
            (Hardware::Same, false) => "hardware tests, open".to_owned(),
            (_, false) => "nothing yet: open".to_owned(),
            (_, true) => "nothing".to_owned(),
        };
        println!("  {id}: {} ({rests_on})", fact.title);
    }
    println!();
}

/// The facts whose outcome hangs on a race, the width races first.
fn races(facts: &Facts) {
    println!("Races:");
    let mut raced: Vec<_> = facts
        .iter()
        .filter_map(|(id, f)| f.race.map(|race| (race, id, f)))
        .collect();
    raced.sort_by_key(|(race, id, _)| (*race != Race::Width, *id));
    for (race, id, fact) in raced {
        println!("  {:5} {id}: {}", race.name(), fact.title);
    }
    println!();
}

/// Where the code tags each fact, and the facts no code tags.
fn tagged(facts: &Facts) {
    let tags = tags(&repo_root()).expect("the repository");
    println!("Tags:");
    for id in facts.keys() {
        let places: Vec<_> = tags
            .iter()
            .filter(|t| &t.id == id)
            .map(|t| format!("{}:{}", t.file.display(), t.line))
            .collect();
        if places.is_empty() {
            println!("  {id}: (untagged)");
        } else {
            println!("  {id}: {}", places.join(", "));
        }
    }
}

/// A table for the knowledge base: a row per line, the fields apart by
/// tabs (which, like line breaks, the fields cannot hold).
fn table(dir: &Path, name: &str, rows: impl IntoIterator<Item = Vec<String>>) {
    let path = dir.join(format!("{name}.tsv"));
    let mut file = fs::File::create(&path).expect("the table");
    for row in rows {
        let fields: Vec<_> = row.iter().map(|f| f.replace(['\t', '\n'], " ")).collect();
        writeln!(file, "{}", fields.join("\t")).expect("the table");
    }
}

/// `entity.signal` as its two fields (`tco` stands for every flip-flop).
fn split_signal(name: &str) -> Vec<String> {
    let (entity, signal) = name.split_once('.').unwrap_or(("", name));
    vec![entity.to_owned(), signal.to_owned()]
}

/// The facts, their lists and tags, the races and the rules, as tables.
fn tsv(facts: &Facts, dir: &Path) {
    fs::create_dir_all(dir).expect("the directory");
    let opt = |s: Option<&str>| s.unwrap_or("").to_owned();
    table(
        dir,
        "fact",
        facts.iter().map(|(id, f)| {
            vec![
                id.clone(),
                f.title.clone(),
                f.netlist.name().to_owned(),
                f.hardware.name().to_owned(),
                opt(f.emulators.map(Emulators::name)),
                opt(f.race.map(Race::name)),
                opt(f.note.as_deref()),
            ]
        }),
    );
    let each = |list: fn(&ceres_knowledge::facts::Fact) -> Vec<String>| {
        facts
            .iter()
            .flat_map(move |(id, f)| list(f).into_iter().map(move |v| vec![id.clone(), v]))
            .collect::<Vec<_>>()
    };
    table(
        dir,
        "fact_model",
        each(|f| f.models.iter().map(|m| m.name().to_owned()).collect()),
    );
    table(dir, "fact_test", each(|f| f.tests.clone()));
    table(dir, "fact_open", each(|f| f.open.clone()));
    table(
        dir,
        "fact_need",
        each(|f| f.needs.iter().map(|n| n.name().to_owned()).collect()),
    );
    let tags = tags(&repo_root()).expect("the repository");
    table(
        dir,
        "fact_tag",
        tags.iter().map(|t| {
            vec![
                t.id.clone(),
                t.file.display().to_string(),
                t.line.to_string(),
            ]
        }),
    );
    race_tables(dir);
    rule_tables(dir);
    document_tables(dir);
    let found = lean::scan(&repo_root()).expect("the Lean proofs");
    assumption_tables(dir, &found);
    lean_tables(dir, &found);
}

/// The terms' uses left of the words they retire, the documents and their
/// types, and the decisions, as tables.
fn document_tables(dir: &Path) {
    let root = repo_root();
    let found = terms::load(&root).expect("verify/knowledge/terms.toml");
    let known = links::known(&root).expect("git ls-files");
    let uses = terms::retired_uses(&root, &found, &known).expect("the sources");
    table(
        dir,
        "retired_use",
        uses.iter().map(|(id, n)| vec![id.clone(), n.to_string()]),
    );
    let docs = documents::load(&root).expect("verify/knowledge/documents.toml");
    table(
        dir,
        "document",
        docs.iter().map(|(path, d)| {
            vec![
                path.clone(),
                d.kind.name().to_owned(),
                d.records.clone().unwrap_or_default(),
            ]
        }),
    );
    let plan = ceres_knowledge::plan::load(&root).expect("verify/knowledge/plan.toml");
    table(
        dir,
        "kani_wait",
        plan.wait
            .iter()
            .flat_map(|w| w.harnesses.iter().map(|h| vec![h.clone(), w.step.clone()])),
    );
    let made = decisions::load(&root).expect("verify/knowledge/decisions.toml");
    table(
        dir,
        "decision",
        made.decision
            .iter()
            .map(|d| vec![d.id.clone(), d.date.clone()]),
    );
}

/// The races and the signals and delays each covers, as tables.
fn race_tables(dir: &Path) {
    let races = races::load(&repo_root()).expect("verify/knowledge/races.toml");
    table(
        dir,
        "race",
        races.iter().map(|(id, r)| {
            vec![
                id.clone(),
                r.title.clone(),
                r.race.name().to_owned(),
                r.evidence.clone(),
            ]
        }),
    );
    let named = |names: fn(&races::Mechanism) -> &Vec<String>| {
        races
            .iter()
            .flat_map(move |(id, r)| {
                names(r).iter().map(move |n| {
                    let mut row = vec![id.clone()];
                    row.extend(split_signal(n));
                    row
                })
            })
            .collect::<Vec<_>>()
    };
    table(
        dir,
        "race_model",
        races.iter().flat_map(|(id, r)| {
            r.models
                .iter()
                .map(move |m| vec![id.clone(), m.name().to_owned()])
        }),
    );
    table(
        dir,
        "race_fact",
        races
            .iter()
            .flat_map(|(id, r)| r.facts.iter().map(move |f| vec![id.clone(), f.clone()])),
    );
    table(dir, "race_delay", named(|r| &r.delays));
    table(dir, "race_signal", named(|r| &r.signals));
}

/// The rules and the facts and races each explains, as tables.
fn rule_tables(dir: &Path) {
    let rules = rules::load(&repo_root()).expect("verify/knowledge/rules.toml");
    table(
        dir,
        "rule",
        rules.iter().map(|(id, r)| {
            vec![
                id.clone(),
                r.title.clone(),
                r.kind.name().to_owned(),
                r.status.name().to_owned(),
                r.evidence.clone(),
            ]
        }),
    );
    let each_rule = |list: fn(&rules::Rule) -> &Vec<String>| {
        rules
            .iter()
            .flat_map(move |(id, r)| list(r).iter().map(move |v| vec![id.clone(), v.clone()]))
            .collect::<Vec<_>>()
    };
    table(
        dir,
        "rule_model",
        rules.iter().flat_map(|(id, r)| {
            r.models
                .iter()
                .map(move |m| vec![id.clone(), m.name().to_owned()])
        }),
    );
    table(
        dir,
        "rule_not_on",
        rules.iter().flat_map(|(id, r)| {
            r.not_on
                .iter()
                .map(move |m| vec![id.clone(), m.name().to_owned()])
        }),
    );
    table(dir, "rule_fact", each_rule(|r| &r.facts));
    table(dir, "rule_race", each_rule(|r| &r.races));
}

/// The Lean proofs' `def`s, with every dotted end of each name, their
/// difference tags, their `@not-here` names and their `@kani` harnesses, as
/// tables.
fn lean_tables(dir: &Path, found: &lean::Lean) {
    let at = |file: &Path| file.display().to_string();
    table(
        dir,
        "lean_def",
        found.defs.iter().map(|d| {
            vec![
                d.full.clone(),
                d.name.clone(),
                at(&d.file),
                d.line.to_string(),
            ]
        }),
    );
    table(
        dir,
        "def_suffix",
        found.defs.iter().flat_map(|d| {
            let parts: Vec<&str> = d.full.split('.').collect();
            (0..parts.len())
                .map(|i| vec![d.full.clone(), parts[i..].join(".")])
                .collect::<Vec<_>>()
        }),
    );
    table(
        dir,
        "difference_tag",
        found.tags.iter().map(|t| {
            vec![
                t.decl.clone(),
                t.kind.to_owned(),
                t.keyword.clone(),
                at(&t.file),
                t.line.to_string(),
            ]
        }),
    );
    table(
        dir,
        "not_here_tag",
        found.not_here.iter().map(|n| {
            vec![
                n.theorem.clone(),
                n.id.clone(),
                at(&n.file),
                n.line.to_string(),
            ]
        }),
    );
    table(
        dir,
        "kani_tag",
        found.kani.iter().map(|k| {
            vec![
                k.decl.clone(),
                k.harness.clone(),
                at(&k.file),
                k.line.to_string(),
            ]
        }),
    );
}

/// The proofs' assumptions, what each points to, and the harnesses with
/// their tags, as tables.
fn assumption_tables(dir: &Path, found: &lean::Lean) {
    let root = repo_root();
    let assumptions = assumptions::load(&root).expect("verify/knowledge/assumptions.toml");
    table(
        dir,
        "assumption",
        assumptions.iter().map(|(id, a)| {
            vec![
                id.clone(),
                a.title.clone(),
                a.evidence.name().to_owned(),
                a.how.clone().unwrap_or_default(),
            ]
        }),
    );
    let each = |list: fn(&assumptions::Assumption) -> &Vec<String>| {
        assumptions
            .iter()
            .flat_map(move |(id, a)| list(a).iter().map(move |v| vec![id.clone(), v.clone()]))
            .collect::<Vec<_>>()
    };
    table(dir, "assumption_fact", each(|a| &a.facts));
    table(dir, "assumption_rests", each(|a| &a.rests_on));
    table(
        dir,
        "assumption_outside",
        assumptions
            .iter()
            .filter_map(|(id, a)| a.outside.as_ref().map(|o| vec![id.clone(), o.clone()])),
    );
    let (tags, harnesses) = assumptions::scan(&root).expect("ceres-core's sources");
    table(
        dir,
        "harness",
        harnesses
            .iter()
            .map(|h| (&h.name, &h.file, h.line))
            .chain(lean_proofs(found))
            .map(|(name, file, line)| {
                vec![name.clone(), file.display().to_string(), line.to_string()]
            }),
    );
    table(
        dir,
        "harness_tag",
        tags.iter()
            .map(|t| (&t.function, t.claim, &t.id, &t.file, t.line))
            .chain(
                found
                    .claims
                    .iter()
                    .map(|t| (&t.decl, t.claim, &t.id, &t.file, t.line)),
            )
            .map(|(function, claim, id, file, line)| {
                vec![
                    function.clone(),
                    claim.name().to_owned(),
                    id.clone(),
                    file.display().to_string(),
                    line.to_string(),
                ]
            }),
    );
}

/// The Lean proofs: every theorem, and the declarations a claim tag is on.
fn lean_proofs(found: &lean::Lean) -> impl Iterator<Item = (&String, &std::path::PathBuf, usize)> {
    found
        .decls
        .iter()
        .filter(|d| d.keyword == "theorem" || found.claims.iter().any(|t| t.decl == d.full))
        .map(|d| (&d.full, &d.file, d.line))
}
