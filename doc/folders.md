# Folders

*Reference: what each folder of the repository holds.*

- `ceres-core` contains the core emulator logic, such as cpu, apu and ppu
  emulation. In the future this module should work in no std environments.
- `ceres-std` contains code for audio, threading and rendering, for use with
  different frontends.
- `ceres-winit` contains the `winit` frontend.
- `ceres-egui` contains the `egui` frontend.
- `ceres-gtk` contains the `gtk` frontend.
- `ceres-test-runner` runs the test ROMs on ceres.
- `ceres-netlist` contains Rust transcriptions of the blocks of the readable
  netlist model (`hdl/rtl`), which ceres-core's Kani proofs hold ceres to,
  checked against the model's traces (see
  [ceres-netlist/README.md](../ceres-netlist/README.md)).
- `hdl` runs test ROMs on dmg-sim, the gate-level simulation of the DMG-CPU B
  netlist, as the reference for how the hardware behaves (see
  [hdl/README.md](../hdl/README.md)).
- `verify/checks` says which of the repository's checks are stale and runs
  them in order, `checks.sh` through the crate `ceres-checks` (see
  [verify/checks/README.md](../verify/checks/README.md)).
- `verify/kani` runs ceres-core's Kani proofs and keeps their verdicts,
  `kani.sh` through the crate `ceres-kani` (see
  [verify/kani/README.md](../verify/kani/README.md)); ceres-core's blocks hold
  their step relations (`relation.rs`), co-simulations (`cosim.rs`) and
  proofs (`bisim.rs`, `proofs.rs`).
- `verify/knowledge` is the knowledge base: the facts, the races, the rules
  and what the proofs assume, the glossary's terms, the documents and the
  decisions, with the crate `ceres-knowledge` that checks them (see [verify/knowledge/README.md](../verify/knowledge/README.md)).
- `lean` contains Lean proofs, built on the Kani proofs, that ceres's
  blocks are bisimilar to those transcriptions (see
  [lean/README.md](../lean/README.md)).
