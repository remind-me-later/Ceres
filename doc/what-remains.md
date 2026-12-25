# What remains of the whole-DMG proof, a sketch

*Reference: what stands between the proofs and the whole-DMG claim, part by
part.*

Written from `verify/knowledge/remains.toml` by `cargo run -p ceres-knowledge
-- remains`: edit that file, not this one.

A map of the distance between what is proved and the claim the work is for:
ceres's DMG, run on any program, does what the DMG-CPU B's netlist does, but
for differences each named and accounted for. DMG only; the CGB is out of
scope here.

## Where it stands

The top theorem is `dmg_agrees_cpu_map`
([`lean/Sketch/DmgTop.lean`](../lean/Sketch/DmgTop.lean)). It covers the
netlist's DMG and ceres's, an M-cycle at a time, each made of:

- the SM83;
- the PPU's line, from the LCD's switch through the scan, mode 3, HBlank and
  VBlank;
- OAM, with the CPU's reads and writes and the OAM DMA's writes;
- VRAM, with the CPU's reads and writes and the OAM DMA's reads (what stays a
  known difference is in section 3);
- the LCD timing, the timer and IF;
- the OAM DMA;
- the bus side: HRAM, the boot ROM and FF50, the undecoded I/O, and the board
  on the pins (work RAM, the cartridge), with the OAM DMA's reads of it (a CPU
  access of the board beside one is a known difference).

From related states, the two agree for ever on what the CPU sees, but where a
known difference (a `K`) excuses the step.

What it rests on:

- 319<!-- @figure kb.kani.harnesses --> Kani harnesses,
  319<!-- @figure kb.kani.verified --> of them verified on the current
  sources, and the Lean proofs on the translation of the same sources. Of
  95<!-- @figure kb.kani.faults --> planted faults,
  95<!-- @figure kb.kani.caught --> are caught;
- the knowledge base's assumptions: 47<!-- @figure kb.assumptions.proved -->
  proved, 32<!-- @figure kb.assumptions.measured --> measured,
  11<!-- @figure kb.assumptions.replayed --> replayed,
  5<!-- @figure kb.assumptions.typed --> typed,
  2<!-- @figure kb.assumptions.fact --> facts and
  18<!-- @figure kb.assumptions.open --> open;
- the hypotheses below, which stand for the blocks that have no claim yet.

## 1. Blocks with no claim (the theorem's hypotheses)

Each hypothesis, what it stands for, and what would discharge it:

- **`hApu`:** the APU, the largest block left: ceres's APU has no relation
  yet; it would be discharged channel by channel against the transcribed
  netlist.

[Step 4 of `memory-block.md`](memory-block.md#4-what-is-left) is done: the
memory block is gone. The bus side sits in its place, before the line, and
serves the OAM DMA's reads of the board
([`lean/Sketch/DmgCpu.lean`](../lean/Sketch/DmgCpu.lean)'s `bus_mem_steps`),
so `hMem` and `hByte` went with it. What render takes besides the scan (LCDC,
LY, hclk, VBlank, the CPU's bus) is the line's and the access's
([`lean/Sketch/DmgFree.lean`](../lean/Sketch/DmgFree.lean)). The bytes ceres's
PPU sees the DMA copy (`bytesC`, `dma-seen-is-input`) are any function: the
theorem holds for every one, and speaks of the DMG once it is the DMG's
([`proof-plan.md`, 6b](proof-plan.md#6b-the-theorems-parameters)).

## 2. Gaps between the parts

The order and design of the work is in [`proof-plan.md`](proof-plan.md).

- **Some PPU register writes are dropped.** With the LCD on and left on, a
  write to LCDC's bit 2 (the objects' size) reaches no block on either side:
  the two sides agree, but on a machine that is not the DMG. The top theorem
  names such a write a known difference (`KReg`) until the line takes it
  ([`proof-plan.md`, 2.5](proof-plan.md#25-the-rest-by-phase-new-claims)).
  SCY, the palettes and LCDC's bits 0, 3, 4 and 6 are taken
  ([`lean/Sketch/DmgRegs.lean`](../lean/Sketch/DmgRegs.lean)), and so is bit 1
  (the objects) but in mode 3 for a set near an object (`KObj`) and a clear in
  a fetch that the netlist ends too late (`KLand`), and the window's (bit 5,
  WY and WX) but in mode 3, where WX is taken with the window clear of the
  move, and WX and WY where nothing on the line reads them (`KWin`,
  [`lean/Sketch/DmgWxMoved.lean`](../lean/Sketch/DmgWxMoved.lean)), known
  differences of the line's own step; and with the LCD off, or turned off or
  on by the write, bit 2 too
  ([`lean/Sketch/DmgRegsOff.lean`](../lean/Sketch/DmgRegsOff.lean),
  [2.3](proof-plan.md#23-anything-with-the-lcd-off-lean-and-a-small-rust-change)).
  WX parked at 166, or above 165 with the window on, is taken nowhere.

The closing section of
[`lean/Sketch/DmgBlocks.lean`](../lean/Sketch/DmgBlocks.lean) lists the
others:

- **The line timing is held twice on each side.** The M-cycle blocks hold it
  (`NetLcd`, `CeresLcd`) and the line holds it again (`NetLine`'s `h` and
  `ly`, ceres's PPU). Each pair is related across the machines, but nothing
  says the two copies on one side are one. The same goes for LCDC's enable.
  The theorem loses no case by it (it quantifies over every related state);
  closing it needs a claim that ceres's PPU moves its timing as the block does
  ([`proof-plan.md`, 4](proof-plan.md#4-the-line-timing-once)).
- **The OAM DMA as ceres's PPU sees it** is an input (`dma-seen-is-input`).
- *Under way.* **The next access's register writes** (LCDC's bit 7, SCX, SCY,
  the palettes) are found by a probe (`closeAhead`). It is the real machine
  only if the CPU's next write does not depend on the M-cycle's last dot
  (`next-access-from-reads`). The CPU's half is proved (`probe_ahead_cpu`,
  [`lean/Sketch/DmgCpu.lean`](../lean/Sketch/DmgCpu.lean)): on inputs alike in
  the byte and in IF from E to H, both CPUs' next accesses write the same, IF
  as the M-cycle ends aside. So is the blocks' (`bus_ahead`,
  [`lean/Sketch/DmgProbe.lean`](../lean/Sketch/DmgProbe.lean)): the netlist's
  bus gives the CPU that byte and that IF whatever it does next, and ceres's
  gives what the netlist's does, so the probe finds the access both CPUs make
  (`probe_is_next`), and the top theorem's proof uses it at each M-cycle. Left
  is saying it in the theorem's statement.

Under way: retiring `scan-latches-equal-at-start` and its X twin by proving
the netlist's OAM latches and ceres's the same as each scan starts. The
assumptions are taken by the scan's claims beside a DMA, where a DMA hides the
first reads and they keep what the latches held, so this comes before the DMA
in the scan (`KDma`).

- *Done.* **For quiet dots:** `latch_step`
  ([`lean/Sketch/DmgLatchLayer.lean`](../lean/Sketch/DmgLatchLayer.lean))
  keeps the latches' invariant beside the line's relation through every phase
  a line goes through with the LCD on: the scan reaches mode 3's start with
  both sides' alike, mode 3 keeps them, and they stay alike through HBlank and
  VBlank to the next scan. A dot is quiet where neither CPU address is on
  OAM's page and ceres's PPU sees no DMA. In HBlank and VBlank CPU writes to
  OAM are quiet too, and `latch_rest_read` takes a dot of a CPU read there.

- *Done.* **Along a run:** `latch_run_step`
  ([`lean/Sketch/DmgLatchRun.lean`](../lean/Sketch/DmgLatchRun.lean)) keeps
  the invariant beside the line's own step over quiet dots (`LatchQuiet`), and
  `latch_line_start` puts a visible line's start into `DScanL`. The scan's
  dots need nothing quiet: mode 3's start has both sides' latches alike
  whatever they held before, so after a dot that disturbs them the next line's
  mode 3 restores the invariant. HBlank's and VBlank's dots beside a DMA keep
  it too (`latch_dma_dot`, `latch_line_start_dma`).

- **Left:**
  - the LCD turned off part way through the scan, or in mode 3. The LCD off,
    its switching and line 0 after it are done (`latch_lcd`,
    [`lean/Sketch/DmgLatchLcd.lean`](../lean/Sketch/DmgLatchLcd.lean));
  - the netlist model holds its latches while the LCD is off even where the
    CPU reads OAM, which the chip's would open on: an OAM read with the LCD
    off needs the model's LCD-off dot changed;
  - the CPU on OAM in mode 3 and the scan, where the latches may differ until
    both next read OAM. In HBlank and VBlank, the read's dot
    (`latch_rest_read`) is not yet composed with ceres's read, which latches
    at its M-cycle's start;
  - dots beside a DMA in mode 3 and the scan. HBlank's and VBlank's are done
    with the CPU off OAM's page (`latch_rest_dma`,
    [`lean/Sketch/DmgLatchDma.lean`](../lean/Sketch/DmgLatchDma.lean)), as is
    the second latches catching up with the first (`latch_rest_level`);
  - *Under way.* the scan beside a DMA on the line. Its start is done: with
    the latches equal, the line's relation gives the DMA scan's
    (`gscan_of_line`,
    [`lean/Sketch/DmgScanDma.lean`](../lean/Sketch/DmgScanDma.lean)), as are
    all its dots, `-7` to `161` (`gscan_dot`), and its end into mode 3's start
    (`gscan_end`), as one step with the DMA's writes (`gscan_step`,
    `gscan_set`), which a DMA starting at any dot enters from a plain scan
    (`GPin`, [`lean/Sketch/DmgScanPin.lean`](../lean/Sketch/DmgScanPin.lean)).
    The top theorem takes it
    ([`lean/Sketch/DmgScanLcd.lean`](../lean/Sketch/DmgScanLcd.lean)): a dot
    is left out only where no way through it holds (`KDDot`), the line's
    phases' nor the scan's beside a DMA (`DScanL`, `KScanDot`). A dot's known
    difference (`KScan`) is the DMA's run changing where the scan does not
    take it;
  - the same along an M-cycle: `latch_run_step` is on the line and the LCD's
    switch, without the CPU's OAM writes and the DMA's;
  - the X twin (`scan-x-latches-equal-at-start`) measured by a probe kept in
    the tree, a DMA outside the scan included: it stays open until then (the
    maintainer, 2026-12-21), since the probe of 2026-12-10 that may have
    compared it was not kept.

## 3. Known differences to shrink

Each `K` is a place the theorem says nothing. Some are real differences
(facts), others are cases not proved yet.

A `K` that held everywhere would make the theorem empty unnoticed, so each
says in a tag whether a theorem shows it false somewhere
(`verify/knowledge/knowledge.sh differences`, checked by `knowledge.sh check`;
the figures here are the knowledge base's, which `knowledge.sh figures` writes
in). 6<!-- @figure kb.differences.shown --> are shown (`KDot`, `KDDot`,
`CerKV`), 29<!-- @figure kb.differences.unshown --> not yet
(`@difference-unshown`; 27<!-- @figure kb.differences.unshown_top --> of them
in the top theorem, as Lean says what it uses: on 2026-12-17 all but
`ScanDotK` and `ScanK`), 29<!-- @figure kb.differences.composes --> only join
others. What the top theorem rests on, through the declarations it uses and
the Kani harnesses of its claims, is `knowledge.sh top-assumptions`:
103<!-- @figure kb.top.assumptions --> assumptions,
16<!-- @figure kb.top.open --> of the 18<!-- @figure kb.assumptions.open -->
open ones (on 2026-12-17 all but `locks-with-wx-166-glitch`).

- **The line** (`KDot`, `KLcd`):
  - mode 3's guards. The first dot's (`StartK`) asks that the registers and
    the netlist's latches of them are alike as mode 3 starts: LCDC's bits,
    SCX's latch, WX and the window's match in the frame. The line holds them
    so from M-cycle to M-cycle (`LineHeld`), so of its cases two are left
    (`StartLeft`): the window at WX 0 beside an object at X 0 to 7, and a
    write of WX or WY in the start's very dot. The rest of a start, the
    objects, the store and the pipeline, follows from the scan's end;
  - the lead-in not matching the mixer's SCX;
  - ceres's own `CerK` cases;
  - the LCD turned off in mode 3 (`lcd-off-in-mode3`, until `NetPipeline`
    covers the reset rising in mode 3).
  - the CPU on OAM at the scan's last dots (`ScanTailCpu` in `KLcd`,
    `cpu-read-as-scan-stops`), where the netlist's latches take sprite 39's
    tile and attributes.

- **VRAM** (`AccK0`, `ReadKV`, `WriteKV`, ceres's part `CerKV`): a CPU access
  at mode 3's last dot, in line 0 from its mode 3 step, or beside an OAM DMA.
  The scan's accesses are proved
  ([`lean/Sketch/DmgVramScan.lean`](../lean/Sketch/DmgVramScan.lean)): ceres's
  read lock comes on at sprite 38's step and mode 3 rises at the edge 154, so
  to h = 145 both sides are open, and at 153 the read is locked on both and
  the write lands on both. At its last M-cycle start (h = 161) both are
  locked, the netlist's latch held through mode 3's first dot by Kani's start
  claim ([`lean/Sketch/DmgVramStart.lean`](../lean/Sketch/DmgVramStart.lean)).
  Mode 3's other accesses are proved
  ([`lean/Sketch/DmgVramM3.lean`](../lean/Sketch/DmgVramM3.lean)).

- **OAM** (`WriteK`, `ReadK`):
  - the OAM bug: the scan's accesses and ceres's row glitches
    (`oam-corruption-bug`, open on hardware);
  - mode 3's last dot (`oam-read-as-mode-3-ends`);
  - line 0 after its OAM lock;
  - the unusable area's free reads (`unusable-area-reads`).

- **The OAM DMA** (`KDma`): a DMA in a visible line's scan, unless the state
  is also in the DMA scan's relation (`DScanL`, section 2) and the dot has no
  `KScanDot`, and in line 0's after the LCD is turned on (its mode 3 and
  HBlank are the line's). In mode 3 a DMA from VRAM is left out too: ceres's
  fetches beside it write OAM (`dma-from-vram-fetch-address`), which the
  glue's stubbed hooks do not have. This is the rest of [`memory-block.md`
  step 2](memory-block.md#2-oam-the-rest-of-the-lines-slice-3).

- **The CPU** (`KCpu`):
  - STOP, the one opcode outside the claims (the illegal ones lock both CPUs:
    `lock_begins_agrees`, `locked_agrees`);
  - a halted CPU that does not stay: a request gone again within the M-cycle,
    which nothing makes while it is halted, but no claim says so yet.

  Beyond `KCpu`, the theorem takes the core as never stopped
  (`sm83-not-stopped`).

- **The M-cycle blocks** (`Blocks3K`), and the probe's own (`closeAheadKD`).

## 4. Open assumptions

The 19 `open` entries in
[`verify/knowledge/assumptions.toml`](../verify/knowledge/assumptions.toml),
by kind. Ceres's PPU between its glue claims has none left (2026-12-14): the
frame buffers' are typed (`vblank-present-frame`, `lcd-off-clears-frame`), the
glue's harnesses take any memories (`glue-memories-through-hooks`), and
`ppu::display::glue::hooks` checks each of mode 3's hooks against the stub the
harnesses put in its place, panics included (`glue-stubs-cover-hooks`).

- **Ceres's machine around the PPU:**
  - `dma-seen-is-input`;
  - `dma-one-run-per-m-cycle`;
  - `scan-x-latches-equal-at-start` (being retired, section 2).

- **Cases left out of scope:**
  - `lead-in-objects`;
  - `wx0-lead-in-matches`;
  - `window-armed-in-mode3`;
  - `lcd-off-in-mode3`;
  - `locks-with-wx-166-glitch`;
  - `cpu-board-access-beside-dma`;
  - `sm83-not-stopped`;
  - `dmg-cut-line-fetch-ends` (a DMG line cut off, which the proofs do not
    reach within seven restarts of the lead-in).

  Each shrinks with a known difference proved or narrowed.

- **The composition:**
  - `cpu-reads-the-bus`;
  - `next-access-from-reads`;
  - `mapping-lcd-switch-dot`;
  - `sm83-requests-at-e`;
  - `joypad-phase-at-m-cycle-start`.

  `next-access-from-reads` is proved in both its halves, the CPU's
  (`sm83-writes-lines-free`) and the blocks', and used in the top theorem's
  proof, not yet said in its statement.

- **Transcriptions not yet replayed:** `transcription-net-line-off`,
  `transcription-joypad`.

## 5. Not compared at all

- **The pixels.** The line's relation holds timing, OAM and VRAM's bytes, not
  colours: the tiles, the objects' rows and priority, and the palettes. VRAM
  is in the line now; the pipeline Kani takes (`NetPipeline`) has no fetch
  address yet ([`proof-plan.md`,
  7](proof-plan.md#7-the-pixels-designed-with-25-built-after-it)).
- **The sound output.** It is the APU's, after `hApu`. The amplifier and the
  board's filter are an open question on hardware.
- **The starting states in Lean.**
  [`ceres-core/src/power_on.rs`](../ceres-core/src/power_on.rs) runs both
  machines from the power-on and finds every relation of the top theorem's
  premise holding at the boot ROM's third instruction (the APU's aside), with
  the netlist's start taking six power-on values from ceres ([`proof-plan.md`,
  1c](proof-plan.md#1c-the-starting-states-checked-in-rust-not-stated-in-lean)).
  No Lean theorem states it: neither machine's run is translated. The power-on
  contents of OAM and the registers no boot ROM writes are an open fact
  (`power-on-state`).

## 6. What the proof trusts

These are outside any theorem by nature, but each has its check:

- the netlist's transcription into Rust: replayed against the readable model,
  which `make check` holds to dmg-sim;
- Aeneas's translation of the Rust into Lean;
- Kani's bounded checks: the unwinding bounds and the covers that show each
  harness is not vacuous;
- the measured mappings: test ROM runs on both sides, each shown to fail on a
  planted fault;
- the facts where the netlist and the hardware part: ceres follows the
  hardware there, and each fact names its evidence or the open question that
  would settle it.

## A suggested order

Done: OAM, the OAM DMA in HBlank, VBlank, mode 3 and with the LCD off, VRAM's
CPU accesses, the register writes with the LCD off, the memory block (the bus
side in its place), the joypad and the serial port (but the buttons held,
which the theorem takes as all up), and the starting states, checked in Rust.

The order follows what each step frees, measured over the test ROMs
([`proof-plan.md`, 1b](proof-plan.md#1b-how-far-real-programs-get-measured),
2026-12-16):

1. *Under way.* **The timing register writes** ([`proof-plan.md`,
   2.5](proof-plan.md#25-the-rest-by-phase-new-claims)): 64 ROMs, nearly all
   in mode 3, with mode 3's guard. Its design is
   [`mode3-writes.md`](mode3-writes.md): the objects' enable first (44 ROMs).
   Its first step, a lockstep run of both machines, is done: the 64 ROMs
   agree. The cosim with the write found where the two disagree, and dmg-sim
   settled it (2026-12-18): the model and `NetChip` take three of its gates,
   and ceres's loop counts twice in a dot where the netlist does. Left: the
   write at an object at X 166 or 167, which ends mode 3 at its latch, half a
   dot from ceres's end (306 of the cosim's 256,218 lines); next, the relation
   with the write.
2. **The CPU's driver:** STOP (27 ROMs), which does not depend on step 1 and
   can come first, and `next-access-from-reads` in the top theorem's statement
   (its proof uses it).
3. **The CPU on OAM** in the scan and line 0, and beside the DMA: 14 ROMs.
4. *Under way.* **The OAM DMA in a visible line's scan** ([`memory-block.md`
   step 2](memory-block.md#2-oam-the-rest-of-the-lines-slice-3)), the latch
   work under way (section 2): one ROM meets it alone.
5. **The pixels.**
6. **The APU:** the largest block; its own plan. Every run from power-on
   writes it in the boot ROM.
7. **The line timing once** ([`proof-plan.md`,
   4](proof-plan.md#4-the-line-timing-once)).
8. **The line's known differences:** the window and the LCD turned off in mode
   3, each as the proofs reach them.

After steps 1 to 4, what is left for the whole DMG is the pixels, the APU, the
line's known differences and the composition's assumptions.

Beside the order, the proofs made cheaper ([`proof-plan.md`, part
10](proof-plan.md#10-cheaper-proofs)). Its eight steps are done: mode 3 owns
its state ([`cheaper-proofs.md`](cheaper-proofs.md) is their record). They
changed what ceres does in two places, an aborted line's locks
([`aborted_lines_lock_as_mode3`](decisions.md#2026-12-19-a-line-aborted-in-mode-3-locks-as-any-mode-3-does-and-vblank-unlocks))
and the DMG's abort of an object's fetch after a cut-off line
([`dmg_cut_line_abort_drops`](decisions.md#2026-12-21-the-dmgs-abort-after-a-cut-off-line-follows-the-netlist-not-sameboy)),
and no claim.
