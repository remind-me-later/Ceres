# How ceres is verified

*Explanation: how ceres is verified, layer by layer, and what each layer is
checked against.*

Each layer checks the next against something more trusted:

1. **dmg-sim** (`external/reference-implementations/dmg-sim`), the
   gate-level simulation of the DMG-CPU B's netlist, is the oracle: test
   ROMs and the probes of `hdl/probes` run on it unchanged
   ([hdl/README.md](../hdl/README.md)).
2. **The readable model** (`hdl/rtl`), VHDL written block by block to be
   read, is checked against dmg-sim's recorded signals (`make check` in
   `hdl/`).
3. **ceres-netlist** transcribes the model's blocks into Rust, checked by
   replaying the model's traces through them
   ([ceres-netlist/README.md](../ceres-netlist/README.md)).
4. **ceres-core** is held to ceres-netlist block by block. Each block has
   a step relation (`relation.rs`), a co-simulation that checks it on
   concrete runs (`cosim.rs`, `cargo test -p ceres-core --features verify
   cosim`), and Kani proofs that it holds from every related state
   (`bisim.rs`); `proofs.rs` proves ceres's own rules
   ([verify/kani/README.md](../verify/kani/README.md)).
5. **Lean** (`lean/`) takes the Kani proofs as hypotheses and proves that
   the blocks agree forever and when wired together
   ([lean/README.md](../lean/README.md)).

How far the Lean side reaches: `lean/Sketch/Dmg.lean` composes the whole
DMG from one hypothesis a block, and its closing section, "What is open",
says what stands for each. The PPU's line is proved on the real lines
(ceres's PPU against the netlist's transcriptions, a dot at a time) for the
whole frame, with the LCD turned off and on and the CPU's writes to OAM
(`dmg_agrees_oam`, `lean/Sketch/DmgOam.lean`), but for the known
differences each step names; `dmg_agrees_blocks`
(`lean/Sketch/DmgDmaWired.lean`) takes the M-cycle blocks, the OAM DMA and the
bus side with it, and `DmgBlocks.lean` says what they still leave between
them. The top theorem, `dmg_agrees_cpu_map` (`lean/Sketch/DmgCpu.lean`),
closes these with the SM83, VRAM and the CPU's other memories, but for its
known differences. The pixels' colours and the APU are open;
[what-remains.md](what-remains.md) lists what else is.

What each proof assumes, and the evidence for it, is in the knowledge
base ([verify/knowledge/README.md](../verify/knowledge/README.md)), with
the facts about the hardware where the evidence is missing or
contradictory.
