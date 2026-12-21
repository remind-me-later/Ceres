//! The knowledge base's sources, read and checked: the facts about the
//! hardware (`facts.toml`), the races of the readable model
//! (`races.toml`), the rules it follows beyond the die (`rules.toml`) and
//! what the proofs against the netlist assume (`assumptions.toml`), all in
//! this folder, what the Lean proofs say of themselves (`lean`), the
//! glossary's terms (`terms`), the documents and their types (`documents`),
//! the decisions (`decisions`), what remains of the whole-DMG proof
//! (`remains`) and the plan's records (`plan`), whether the documents' links resolve
//! and the names in their code spans exist (`spans`)
//! (`links`), and whether commit messages follow the convention
//! (`commits`). The binary prints lists from them and writes them as tables
//! for the Datalog program (`knowledge.sh`, `knowledge.dl`).

pub mod assumptions;
pub mod commits;
pub mod decisions;
pub mod documents;
pub mod facts;
pub mod lean;
pub mod links;
pub mod plan;
pub mod races;
pub mod remains;
pub mod rules;
pub mod spans;
pub mod terms;
pub mod text;

use std::path::PathBuf;

/// The test ROMs, which the facts' evidence names.
#[must_use]
pub fn test_roms_dir() -> PathBuf {
    facts::repo_root().join("external").join("test-roms")
}
