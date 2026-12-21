//! Each check of `knowledge.dl` on a small world of its own: on the good one
//! it finds nothing, and with one row planted it finds it. A check with no
//! world here fails the test, so a new check comes with its own.
//!
//! Needs Soufflé (`souffle`), as `knowledge.sh` does: the dev shell has it.

use ceres_knowledge::facts::repo_root;
use std::{
    collections::BTreeSet,
    fs,
    path::{Path, PathBuf},
    process::Command,
};

/// Rows of a table: its name, and each row's fields.
type Rows = &'static [(&'static str, &'static [&'static str])];

/// A check's worlds: the rows of the good one, and the rows the bad one adds.
struct World {
    check: &'static str,
    good: Rows,
    bad: Rows,
}

/// The rules for `dmg` with a tag in its top, applied.
const APPLIED: Rows = &[
    ("tree_model", &["dmg"]),
    ("rule", &["r", "a rule", "kind", "applied", "test"]),
    ("rule_model", &["r", "dmg"]),
    ("rule_tag", &["r", "rtl/top.vhd", "1", "dmg_cpu_b", "all"]),
];

const WORLDS: &[World] = &[
    World {
        check: "assumptions-naming-nothing",
        good: &[
            ("assumption", &["a", "A", "open", "how"]),
            ("harness", &["h", "f.rs", "1"]),
            ("harness_tag", &["h", "assumes", "a", "f.rs", "1"]),
        ],
        bad: &[("harness_tag", &["h", "assumes", "nothing", "f.rs", "2"])],
    },
    World {
        check: "assumptions-without-evidence",
        good: &[
            ("assumption", &["a", "A", "open", "how"]),
            ("harness", &["h", "f.rs", "1"]),
            ("harness_tag", &["h", "assumes", "a", "f.rs", "1"]),
            // Used through the assumption that keeps its case out.
            ("assumption", &["c", "C", "open", "how"]),
            ("assumption_outside", &["c", "a"]),
        ],
        bad: &[
            ("assumption", &["b", "B", "proved", ""]),
            ("harness_tag", &["h", "assumes", "b", "f.rs", "2"]),
        ],
    },
    World {
        check: "harnesses-stating-nothing",
        good: &[
            ("harness", &["netlist_a", "f.rs", "1"]),
            ("harness_tag", &["netlist_a", "assumes", "a", "f.rs", "1"]),
        ],
        bad: &[("harness", &["netlist_b", "f.rs", "9"])],
    },
    World {
        check: "proofs-resting-on-themselves",
        good: &[
            ("harness_tag", &["h", "discharges", "a", "f.rs", "1"]),
            ("harness_tag", &["h", "assumes", "b", "f.rs", "1"]),
        ],
        bad: &[("assumption_rests", &["b", "a"])],
    },
    World {
        check: "applied-rules-off-their-models",
        good: APPLIED,
        bad: &[("rule_not_on", &["r", "dmg"])],
    },
    World {
        check: "races-not-reaching-their-facts",
        good: &[
            ("race_fact", &["race", "f"]),
            ("race_signal", &["race", "e", "a"]),
            ("anchor", &["fact", "f", "e", "b"]),
            ("flow", &["e", "a", "c"]),
            ("flow", &["e", "c", "b"]),
        ],
        bad: &[
            ("race_fact", &["race", "g"]),
            ("anchor", &["fact", "g", "e", "far"]),
        ],
    },
    World {
        check: "rules-not-on-nothing",
        good: &[
            ("rule_model", &["r", "dmg"]),
            ("rule_not_on", &["r", "cgb"]),
        ],
        bad: &[("rule_not_on", &["r", "dmg"])],
    },
    World {
        check: "applied-rules-without-tag",
        good: APPLIED,
        bad: &[
            ("rule", &["r2", "another", "kind", "applied", "test"]),
            ("rule_model", &["r2", "dmg"]),
        ],
    },
    World {
        check: "delays-without-verdict",
        good: &[
            ("tree_model", &["dmg"]),
            ("delay", &["rtl/a.vhd", "1", "e", "s", "1 ns"]),
            ("race", &["race", "R", "order", "e"]),
            ("race_model", &["race", "dmg"]),
            ("race_delay", &["race", "e", "s"]),
        ],
        bad: &[("delay", &["rtl/a.vhd", "2", "e", "t", "1 ns"])],
    },
    World {
        check: "facts-without-rule",
        good: &[
            ("tree_model", &["dmg"]),
            ("fact", &["f", "F", "differs", "same", "", "", ""]),
            ("fact_model", &["f", "dmg"]),
            ("rule_model", &["r", "dmg"]),
            ("rule_fact", &["r", "f"]),
        ],
        bad: &[
            ("fact", &["g", "G", "silent", "same", "", "", ""]),
            ("fact_model", &["g", "dmg"]),
        ],
    },
    World {
        check: "pulses-without-verdict",
        good: &[
            ("tree_model", &["dmg"]),
            ("control", &["e", "clock", "s"]),
            ("runt", &["rom", "e", "s", "p", "3", "4.5", "1.0", "low"]),
            ("race", &["race", "R", "width", "e"]),
            ("race_model", &["race", "dmg"]),
            ("race_signal", &["race", "e", "s"]),
        ],
        bad: &[
            ("control", &["e", "clock", "t"]),
            ("runt", &["rom", "e", "t", "p", "3", "4.5", "1.0", "low"]),
        ],
    },
    World {
        check: "races-naming-nothing",
        good: &[
            ("tree_model", &["dmg"]),
            ("race_model", &["race", "dmg"]),
            ("race_signal", &["race", "e", "s"]),
            ("signal", &["e", "s"]),
        ],
        bad: &[("race_signal", &["race", "e", "missing"])],
    },
    World {
        check: "rules-explaining-the-same",
        good: &[
            ("rule_fact", &["a", "f"]),
            ("rule_fact", &["b", "f"]),
            ("rule_fact", &["b", "g"]),
        ],
        bad: &[("rule_fact", &["a", "g"])],
    },
    World {
        check: "width-facts-without-race",
        good: &[
            ("tree_model", &["dmg"]),
            ("fact", &["f", "F", "same", "same", "", "width", ""]),
            ("fact_model", &["f", "dmg"]),
            ("race_model", &["race", "dmg"]),
            ("race_fact", &["race", "f"]),
        ],
        bad: &[
            ("fact", &["g", "G", "same", "same", "", "width", ""]),
            ("fact_model", &["g", "dmg"]),
        ],
    },
    World {
        check: "kani-claims-unverified",
        good: &[
            ("lean_def", &["n.KaniX", "KaniX", "a.lean", "1"]),
            ("lean_def", &["n.KaniY", "KaniY", "a.lean", "5"]),
            ("lean_uses", &["n.top", "n.KaniX"]),
            ("lean_uses", &["n.top", "n.KaniY"]),
            ("kani_tag", &["n.KaniX", "m::netlist_x", "a.lean", "1"]),
            ("kani_tag", &["n.KaniY", "m::fam_*", "a.lean", "5"]),
            ("kani_status", &["verified", "m::netlist_x", "netlist_x"]),
            ("kani_status", &["verified", "m::fam_a", "fam_a"]),
            // A stale verdict that waits for a step of the plan.
            ("lean_def", &["n.KaniW", "KaniW", "a.lean", "9"]),
            ("lean_uses", &["n.top", "n.KaniW"]),
            ("kani_tag", &["n.KaniW", "w::netlist_w", "a.lean", "9"]),
            ("kani_status", &["stale", "w::netlist_w", "netlist_w"]),
            ("kani_wait", &["w::", "step"]),
        ],
        bad: &[("kani_status", &["stale", "m::fam_b", "fam_b"])],
    },
    World {
        check: "lean-names-unknown",
        good: &[
            ("lean_decl", &["n.t", "Sketch.A", "theorem"]),
            (
                "harness_tag",
                &["n.t", "assumes", "a", "lean/Sketch/A.lean", "1"],
            ),
            (
                "harness_tag",
                &["netlist_x", "assumes", "a", "ceres-core/src/x.rs", "1"],
            ),
        ],
        bad: &[(
            "harness_tag",
            &["n.u", "assumes", "a", "lean/Sketch/A.lean", "9"],
        )],
    },
    World {
        check: "lean-axioms-off",
        good: &[("lean_decl", &["n.t", "Sketch.A", "theorem"])],
        bad: &[("lean_axiom", &["n.t", "sorryAx"])],
    },
    World {
        check: "measure-copies-changed",
        good: &[
            (
                "difference_tag",
                &["n.KFoo", "difference-unshown", "def", "a.lean", "3"],
            ),
            ("lean_uses", &["n.top", "n.KFoo"]),
            ("lean_meaning", &["n.KFoo", "17"]),
            ("measure_lean", &["reach", "n.KFoo", "17"]),
        ],
        bad: &[("lean_meaning", &["n.KFoo", "18"])],
    },
    World {
        check: "doc-figures-off",
        good: &[
            ("measure", &["reach", "fresh"]),
            ("measure_figure", &["reach", "free", "942"]),
            ("doc_figure", &["doc/a.md", "3", "reach", "free", "942"]),
        ],
        bad: &[("doc_figure", &["doc/a.md", "9", "reach", "free", "951"])],
    },
    World {
        check: "differences-untagged",
        good: &[
            ("lean_def", &["n.KFoo", "KFoo", "a.lean", "1"]),
            ("lean_def", &["n.KaniFoo", "KaniFoo", "a.lean", "2"]),
            (
                "difference_tag",
                &["n.KFoo", "composes", "def", "a.lean", "1"],
            ),
        ],
        bad: &[("lean_def", &["n.Differs", "Differs", "a.lean", "3"])],
    },
    World {
        check: "not-here-naming-nothing",
        good: &[
            ("lean_def", &["n.KFoo", "KFoo", "a.lean", "1"]),
            ("def_suffix", &["n.KFoo", "KFoo"]),
            (
                "difference_tag",
                &["n.KFoo", "difference", "def", "a.lean", "1"],
            ),
            ("not_here_tag", &["n.t", "KFoo", "a.lean", "5"]),
            ("lean_states", &["n.t", "n.KFoo"]),
        ],
        bad: &[("not_here_tag", &["n.t", "KBar", "a.lean", "5"])],
    },
    World {
        check: "differences-never-false",
        good: &[
            ("lean_def", &["n.KFoo", "KFoo", "a.lean", "1"]),
            ("def_suffix", &["n.KFoo", "KFoo"]),
            (
                "difference_tag",
                &["n.KFoo", "difference", "def", "a.lean", "1"],
            ),
            ("not_here_tag", &["n.t", "KFoo", "a.lean", "5"]),
            ("lean_states", &["n.t", "n.KFoo"]),
        ],
        bad: &[
            ("lean_def", &["n.KBar", "KBar", "a.lean", "7"]),
            (
                "difference_tag",
                &["n.KBar", "difference", "def", "a.lean", "7"],
            ),
        ],
    },
];

fn program() -> PathBuf {
    repo_root()
        .join("verify")
        .join("knowledge")
        .join("knowledge.dl")
}

/// The program's input tables' files.
fn inputs() -> Vec<String> {
    let text = fs::read_to_string(program()).expect("knowledge.dl");
    text.lines()
        .filter(|l| l.starts_with(".input "))
        .filter_map(|l| l.split("filename=\"").nth(1)?.split('"').next())
        .map(str::to_owned)
        .collect()
}

/// Runs the program on `rows` (every other table empty) in `dir`; the
/// checks' names, and the rows each finds.
fn run(dir: &Path, rows: &[Rows]) -> Vec<(String, usize)> {
    let tables = dir.join("tables");
    let out = dir.join("out");
    for d in [&tables, &out] {
        let _ = fs::remove_dir_all(d);
        fs::create_dir_all(d).expect("a folder");
    }
    for file in inputs() {
        fs::write(tables.join(file), "").expect("a table");
    }
    for (table, fields) in rows.iter().flat_map(|r| r.iter()) {
        let path = tables.join(format!("{table}.tsv"));
        let mut text = fs::read_to_string(&path).expect("a known table");
        text.push_str(&fields.join("\t"));
        text.push('\n');
        fs::write(&path, text).expect("a table");
    }
    let status = Command::new("souffle")
        .arg("-F")
        .arg(&tables)
        .arg("-D")
        .arg(&out)
        .arg(program())
        .status()
        .expect("souffle (the dev shell has it)");
    assert!(status.success(), "souffle failed");
    let checks = fs::read_to_string(out.join("checks.tsv")).expect("checks.tsv");
    checks
        .lines()
        .filter_map(|l| l.split('\t').next())
        .map(|name| {
            let found = fs::read_to_string(out.join(format!("{name}.tsv")))
                .map_or(0, |t| t.lines().count().saturating_sub(1));
            (name.to_owned(), found)
        })
        .collect()
}

#[test]
fn each_check_finds_its_planted_row() {
    let dir = std::env::temp_dir().join(format!("ceres-knowledge-checks-{}", std::process::id()));
    let mut failures = Vec::new();
    let empty = run(&dir, &[]);
    for (check, found) in &empty {
        if *found != 0 {
            failures.push(format!(
                "{check}: finds {found} rows with every table empty"
            ));
        }
    }
    let named: BTreeSet<_> = WORLDS.iter().map(|w| w.check).collect();
    for (check, _) in &empty {
        if !named.contains(check.as_str()) {
            failures.push(format!("{check}: no world in tests/checks.rs"));
        }
    }
    for world in WORLDS {
        let count = |rows: &[Rows]| {
            run(&dir, rows)
                .into_iter()
                .find(|(c, _)| c == world.check)
                .map(|(_, n)| n)
        };
        match (count(&[world.good]), count(&[world.good, world.bad])) {
            (None, _) | (_, None) => failures.push(format!("{}: not a check", world.check)),
            (Some(good), Some(bad)) => {
                if good != 0 {
                    failures.push(format!(
                        "{}: finds {good} rows in the good world",
                        world.check
                    ));
                }
                if bad == 0 {
                    failures.push(format!("{}: misses the planted row", world.check));
                }
            }
        }
    }
    let _ = fs::remove_dir_all(&dir);
    assert!(failures.is_empty(), "\n{}", failures.join("\n"));
}
