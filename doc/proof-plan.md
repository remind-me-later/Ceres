# The rest of the whole-DMG proof, a design

*Explanation: the design of the rest of the whole-DMG proof, part by part.*

How to get from `dmg_agrees_cpu_map` (`lean/Sketch/DmgCpu.lean`) to a claim
about the whole DMG. `what-remains.md` lists what is missing; this orders it
and says how each part would be done. Each part says what is done.

## Status

<!-- @generated plan.status: from verify/knowledge/plan.toml, by cargo run -p ceres-knowledge -- plan -->
| Part | State |
|---|---|
| [1a](#1a-register-writes-are-dropped-not-excused) `KReg` | done ([`DmgCpu.lean`](../lean/Sketch/DmgCpu.lean)); now names LCDC's bits 1, 2, 5, WY and WX with the LCD on, and WX parked past 165 with it off |
| [1b](#1b-how-far-real-programs-get-measured) reach test | done ([`verify/probe`](../verify/probe), kept since 2026-12-17; `knowledge.sh check` refuses a figure its record no longer gives): 942<!-- @figure reach.free --> of 1,085<!-- @figure reach.roms --> ROMs (87%) meet no known difference, once three exclusions that held nearly everywhere were fixed |
| [1c](#1c-the-starting-states-checked-in-rust-not-stated-in-lean) starting states | done in Rust ([`power_on.rs`](../ceres-core/src/power_on.rs)): every relation holds at the boot ROM's third instruction; not stated in Lean |
| [2.2](#22-lcdcs-bits-0-3-4-and-6-lean-only-expected) LCDC's bits 0, 3, 4, 6; SCY; palettes | done ([`DmgRegs.lean`](../lean/Sketch/DmgRegs.lean)) |
| [2.3](#23-anything-with-the-lcd-off-lean-and-a-small-rust-change) LCD-off writes | done ([`DmgRegsOff.lean`](../lean/Sketch/DmgRegsOff.lean)) |
| [2.4](#24-measure-the-netlists-side) netlist's latches | done ([`render_regs.rs`](../ceres-netlist/tests/render_regs.rs)) |
| [2.5](#25-the-rest-by-phase-new-claims) registers, timing | under way (designed in [`mode3-writes.md`](mode3-writes.md), 2026-12-17, approved): the objects' enable first (44 of its 64 ROMs); the lockstep run of both machines done, the 64 agree |
| [3](#3-vram-into-the-line-and-the-memory-block-gone) VRAM, the memory block | done |
| [4](#4-the-line-timing-once) timing once | not started: assessed, little gain |
| [5](#5-the-joypad-and-the-serial-port) joypad, serial | done in the top theorem (`hJoySerial` is gone); the buttons held are a known difference |
| [6](#6-the-cpus-remaining-cases) CPU cases | under way: illegal opcodes, a request raised again in an entry, and the CPU's half of `next-access-from-reads` done; STOP and a halted CPU that does not stay left |
| [6b](#6b-the-theorems-parameters) the theorem's parameters | under way: `lineRegN`, `lineRegC` and `freeAt` done, `bytesC` left |
| [7](#7-the-pixels-designed-with-25-built-after-it) pixels | not started; the pipeline Kani takes has no fetch address yet |
| [8](#8-the-apu) APU | not started |
| [10](#10-cheaper-proofs-mode-3-owns-its-state) cheaper proofs | under way (designed 2026-12-19): mode 3 owns its state; steps 1 to 8 done (2026-12-19 to 2026-12-22; [10.3](proof-plan.md#103-steps), [10.7](proof-plan.md#107-step-4-in-detail-mode-3s-state-in-one-struct)); a witness for Kani's verdicts planned ([10.8](proof-plan.md#108-a-witness-for-each-verdict)) |
<!-- @end plan.status -->

The Kani claims behind this: 277 harnesses, planted faults 77 of 77 caught.

## 0. What "done" means

The theorem as it should end:

> From the states both machines have at power-on (or at the boot ROM's end),
> for any program and any board, ceres and the netlist give the CPU the same
> bytes and interrupts, M-cycle by M-cycle. Every known difference is one of
> a short list: a hardware fact, an open hardware question, or a case named
> in this list.

Pixels and sound are two further claims on top, so there are three
milestones:

- **M1, the machine the CPU sees**, but the APU: parts 1 to 6b. The register
  writes of 2.5 belong here: they change when mode 3 ends, which STAT shows.
- **M2, the pixels:** part 7.
- **M3, the APU:** part 8.

## 1. Make the claim honest (Lean and Rust tests, no Kani)

### 1a. Register writes are dropped, not excused

**Done.** `KReg` is in the top theorem; what it names has shrunk as part 2
took registers in (see its definition in `Sketch/DmgCpu.lean`). Part 5 has
since replaced the joypad's and the serial port's zeros. What follows is the
design as it was.

The line's M-cycle takes the OAM write and read, the DMA's byte, LCDC's bit
7 and SCX (`LineAcc`, `CerLineAcc`, `Ahead`). A CPU write to LCDC's bits 0
to 6, SCY, WY, WX or a palette reaches no block on either side: ceres's PPU
in the composed machine has no input for it, and the bus side takes the
access and ignores it. What answers their reads is the line's
output, so a read gives the old value on both sides.

The two sides agree, but the composed machine is not the DMG for such a
program, and no `K` says so. Add the `K` (`KReg`: a write to a PPU register
the line does not take), so the theorem says nothing there until part 2
takes the write in. STAT and LYC are taken by the line timing, and are not
in it.

The same check belongs to the other fixed inputs: the joypad's and serial
port's interrupt rises are zero (`decodeN`, `decodeC`), which part 5
replaces.

### 1b. How far real programs get (measured)

`Agree` says nothing past the first known difference of a run, so a rare
case early in every program costs more than a common one late in a few.

A probe in ceres's CPU bus records the first frame each case is met. It was
temporary until 2026-12-17; it is now `verify/probe` (`probe.sh run`, six
minutes), a patch applied in a worktree so that ceres-core and Kani's
verdicts are untouched, and its record, `reach.tsv`, is keyed to the sources
as Kani's verdicts are. It ran over the 1,085 `.gb` ROMs of
`external/test-roms`, 300 frames
each, as a DMG-CPU B from the state after the boot ROM, and again from
power-on (2026-12-15, not committed; the first run was 2026-12-11, before
part 2 and the illegal opcodes). `KReg` is its Lean definition; the other
cases are the CPU's access as the PPU's state shows it. Counts are ROMs:

| Case | All | Without gbmicrotest | Its only case |
|---|---|---|---|
| a VRAM access in a visible line's scan, before VRAM's read lock | 499 | 2 | 148 |
| the same at the scan's tail, from the lock (sprite 37) to mode 3 | 351 | 4 | 2 |
| `KReg` (LCDC's bits 1, 2, 5, WY, WX with the LCD on; WX parked) | 70 | 66 | 64 |
| STOP | 27 | 27 | 27 |
| the CPU on OAM in the scan | 19 | 11 | 6 |
| the CPU on OAM in line 0 | 13 | 6 | 0 |
| a CPU write to OAM beside the DMA | 8 | 8 | 8 |
| the LCD turned off in mode 3 | 5 | 5 | 0 |
| the DMA in a visible line's scan, in line 0's scan, from VRAM in mode 3 | 3, 1, 2 | 1, 0, 0 | 1 |
| VRAM or the board beside the DMA, FEA0's free read | 1 each | | |

467 ROMs (43%) meet none of these; without gbmicrotest, 456 of 572 (80%).
gbmicrotest is 513 of the 1,085, and its framework writes VRAM with the
LCD on through the whole scan: 497 of its ROMs meet the first row, 349 the
second as well. Taking the scan's VRAM accesses, both rows, frees 484 ROMs
(951 in all, 88%), then `KReg` 64 (1,015), then STOP 27 (1,042).

**Again on 2026-12-16**, after the scan's accesses were proved but its last
M-cycle start (3b, `CerKV`): the probe's scan case narrowed to a VRAM access
with ceres at `Mode3Start` (the state at h = 161). 103 ROMs meet it (100 of
them gbmicrotest's), 98 as their only case; 853 ROMs (79%) meet no known
difference, 397 of gbmicrotest's 513. Taking the last E then frees 98 (951),
then `KReg` 64 (1,015), STOP 27 (1,042), as before. The other rows are
unchanged. The last E was proved the same day (3b,
`Sketch/DmgVramStart.lean`), which by these counts leaves 951 ROMs (88%)
meeting no known difference. The next run shows that this was wrong.

**Mode 3's guard, and a stale clause (2026-12-16, third run).** The probe now
follows mode 3 dot by dot: the guard's conditions (`FedStartK`, `FedK`),
`lead_in_matches`, `CerK`, and `CerKV`'s cases. Its earlier columns came out
the same in all 1,085 ROMs.

*The guard.* 55<!-- @figure reach.case.guard --> ROMs meet it, all of them
ROMs that `KReg` takes out already,
so it costs no ROM of its own. A ROM can be in several rows:

| Condition | ROMs | Events |
|---|---|---|
| LCDC's object bit changed in mode 3 | 41 | 848,448 |
| WX changed in mode 3, the window on | 12 | 596,287 |
| WX written with its own value there (not `KReg`'s) | 4 | 2,372 |
| LCDC's window bit changed in mode 3 | 4 | 343,277 |
| WY matched in mode 3 (`WyMatchedD`) | 1 | 297 |
| the lead-in unmatched; more than 7 restarts; a strobe as the dot clock starts | 0 | 0 |

39 of the 41 are gambatte's `sprites`. Of the 64 ROMs whose only case is
`KReg`, 44 write nothing but the object bit, and 6 write only outside mode 3.
So 2.5 frees most by taking the object bit in mode 3 first.

*`CerKV`'s own cases.* A VRAM access at mode 3's last dot (7 ROMs) or in line
0's mode 3 start (6) were not counted before:
942<!-- @figure reach.free --> ROMs, not 951.

*Exclusions that held everywhere (fixed 2026-12-16).* The run's cases did not
fit the Lean definitions, and reading them showed three known differences that
held far from where they were meant. A known difference that holds makes
`Agree` say nothing from there on, and no proof notices, since each uses only
that it does *not* hold:

- `KDot`'s guards (since 2026-11-26) asked for nothing but a guard that is
  false. The start's is false at every dot but mode 3's first, so with the LCD
  on **every dot of mode 3, HBlank and VBlank was a known difference**
  (checked in Lean), and the top theorem said nothing past a program's first.
- `CerKV`, `WriteM` and `WriteK` also asked whether the line's copy of mode 3's
  loop is at `HBlankStart`. Mode 3's last dot leaves it there until the next
  scan, so every CPU access of VRAM and OAM in HBlank and VBlank was one.
- `ScanTailCpu` took the scan's last half dots on VBlank's lines too.

Each guard now holds only in mode 3, at the dot it is for; the loop's clause is
gone (`m3_undrawn`: in mode 3 the loop sleeps there only if the PPU does);
`ScanTailCpu` is a visible line's. No claim of Kani's or assumption was added. `Sketch/DmgNotK.lean`
keeps it so: at rest (HBlank, VBlank, the LCD off) a dot with no OAM write and
no DMA is no known difference (`rest_not_kddot`), nor is ceres's state one for
a VRAM access (`rest_not_cerKV`); both fail with the old clauses.

So the counts of the runs before held only of what was meant. With the fix,
942<!-- @figure reach.free --> ROMs by the probe. Not shown in Lean: that the
blocks' other known differences (timer, LCD timing, bus side, CPU) are false
where nothing happens (read, not proved); `knowledge.sh differences` lists
every known difference no theorem shows false yet
(27<!-- @figure kb.differences.unshown_top --> that the top theorem uses).

*Mode 3's guards (2026-12-17).* Whether they let an ordinary dot through was
not shown either, and showing it found a fourth hole: ceres's line took the
mixer's SCX from its dots in mode 3 only, so after a write of SCX's low bits in
the scan, HBlank, VBlank or with the LCD off, the next line's start held the
old one while the netlist's latch held the new, and the start's guard failed
(`start_stale`, proved before the fix). Ceres itself is right
(`write_scx` sets the mixer always); the model now takes it after each
M-cycle outside mode 3 (`cerMixer`, `rm_mixer`, `Sketch/DmgMixer.lean`). Then
`Sketch/DmgScx.lean`: SCX's latch changes by the strobe alone (`edge_scx`), the
line's M-cycle leaves it at the register, the LCD on or off, with a DMA or not
(`netSVF_ready`), each dot's inputs fit the guards (`ready_fits`,
`going_fits`) and a dot that fits is a known difference only by the lead-in at
WX 0, the eighth restart or WY matching (`mode3_not_kdot`, `start_not_kdot`).
Still hypotheses there, not shown: that ceres's loop holds the register's SCX
as an M-cycle starts in mode 3 (each dot sets it, `loopStep_mixer`, but the
step across the M-cycle's dots is not written out), that no CPU write's
strobe rises with the dot clock's start at 167 (`strobe_misses_start`,
measured 0 by the probe), the CPU writing no WX in mode 3 with the window on,
and the top theorem's `Agree` carrying `Ready` from power-on.

From power-on the counts are the same: the boot ROM meets no known
difference before the cartridge's entry. It writes the APU in every run
(its sound), which is `hApu`, a hypothesis, not a known difference; after
the boot ROM, 125 ROMs write the APU.

What this does not say:

- These are test ROMs, which seek out edge cases, not games.
- The probe does not see the CPU's halted cases, the scan's last dots on OAM
  (`ScanTailCpu`), or where the DMA scan's relation (`DScanL`) takes a DMA in
  the scan: the counts free are an upper bound.
- It reads ceres alone. The guard's conditions on the netlist's inputs are
  taken from the bus as `busAt` has it, not from a netlist run.

### 1c. The starting states (checked in Rust, not stated in Lean)

No theorem exhibits two related states, so nothing in Lean shows the premises
`RCpu`, `RS`, the blocks' relations and `SideRelated` hold together anywhere.

**Done in Rust** (2026-12-15): `ceres-core/src/power_on.rs` runs `NetChip`
from the power-on and a new ceres DMG from its own, both through the boot
ROM, and asks every relation of `dmg_agrees_cpu_map`'s premise (the APU's
aside), OAM's and VRAM's bytes whole, at the composition's instant: the CPU's of the core as a fetch's H ends, the
blocks' as D ends after it. They all hold at the fetch of the boot ROM's
third instruction (0004). Before it they do not:

- `LD SP,FFFE` and `XOR A` set SP, A and F, which the two power on with
  apart (the netlist's core FFFF and F0, ceres's 0). The boot ROM writes
  each before it reads it, so no program sees them.
- At the first fetch the core is still leaving its power-on halt.

The netlist's start is the chip's power-on with five things as ceres has
them, where the model's are a choice of dmg-sim's or unknown:

| What | Netlist | Start |
|---|---|---|
| `NetTimer::enable_race_counts` | set | clear, as the DMG ceres follows (fact `timer-enable-race`) |
| FF46 | 00 (dmg-sim's cells start at 0) | FF, ceres's (fact `power-on-state`) |
| OAM's bytes | FF (the same) | 00, ceres's (fact `power-on-state`) |
| the serial port's half clock | unknown until SC is written | 0, ceres's |
| VRAM's bytes | the testbench's pattern | 00, ceres's; the boot ROM clears VRAM |

And two fields stand apart between the machines and the claims, which the
test maps:

- The chip's core holds its ready latches set once it has started: its
  `clk_ready` is the clocks' `osc_stable`, high only while the chip waits,
  after the power-on or STOP. The claims hold `clk_ready` high and the
  latches clear. Their one reader, HALT's reset on ready's rise, sees
  neither: `netlist_sm83_ready_latches_inert` proves the core steps alike
  (`sm83-ready-latches-inert`).
- Ceres's idle OAM DMA keeps the T-cycles of the last advance in
  `Dma::cycles`, which the next write of FF46 clears before a run reads
  them. The claims' M-cycle leaves them 0, as the relation asks.

The 12-11 check had found `Ppu::new` leaving `cgb_mode` CGB until the first
T-cycle; 252d397a fixed it. The test fails with ceres's blocks an M-cycle
behind (the timer) and with the serial port's half clock at 1. The ready
latches' claim fails on a planted fault (`halt-reset-on-ready-level`).

**Not stated in Lean:** neither machine's start is a Lean term. `NetChip`'s
run and ceres's `Gb` are not translated, so a `dmg_agrees_boot` could only
take the relations at the start as premises, which `dmg_agrees_cpu_map`
already does. What is left is part 4: the composition holds each side's
line timing twice, where each machine has it once.

## 2. PPU registers into the line

The pattern OAM's writes followed:

1. The access carries the write (`LineAcc.reg : Option (Reg × U8)`).
2. Ceres: `Ppu`'s own write function, translated.
3. Netlist: the write drives `rest::Free`'s `addr`, `data` and
   `cpu_wr_sync`, which are already inputs of the line's dot. This also
   pins `freeN` (done since, 6b).
4. A claim per register and phase that the write keeps the phase's relation
   with the new value (as `oam_write::write_keeps`).
5. The dot each write lands in, measured (`mapping-lcdc-write` exists).

**Done for the palettes and SCY** (2026-12-11), more simply than the pattern:
nothing the line's relations read of ceres's PPU depends on them, so the write
is taken beside the line's M-cycle (`Ahead.regWrite`, `netRegW`, `cerRegW`)
and one Lean lemma (`rm_with`, `Sketch/DmgRegs.lean`) keeps the relation in
every phase, with no new claim. Reads of the four come from the line. The glue
claims' `Kept` holds the CPU's registers, so each dot is shown to leave them.

What is left is LCDC's bits 1, 2 and 5, WY and WX with the LCD on (`KReg`):
2.3 took them with the LCD off.

### 2.1 What those writes are (measured)

A temporary probe in a copy of ceres marked each write that changes a value,
over the same 1,085 ROMs, 300 frames each, from the state after the boot ROM
(2026-12-11, not committed). Counts are ROMs; the phase is STAT's mode as the
write lands.

| Changed | LCD off or turning on | Turning off | VBlank | HBlank | Scan | Mode 3 |
|---|---|---|---|---|---|---|
| LCDC bits 0, 3, 4, 6 | 464 | 439 | 337 | 1 | 111 | 14 |
| LCDC bit 1 (objects) | 108 | 9 | 13 | 7 | 2 | 41 |
| LCDC bit 2 (object size) | 41 | 30 | 2 | 0 | 1 | 2 |
| LCDC bit 5 (window) | 57 | 0 | 3 | 0 | 3 | 4 |
| WY, window off | 40 | 0 | 0 | 1 | 0 | 1 |
| WY, window on | 0 | 0 | 2 | 7 | 2 | 2 |
| WX, window off | 42 | 0 | 0 | 1 | 0 | 1 |
| WX, window on | 0 | 0 | 8 | 8 | 7 | 12 |

ROMs meeting no register difference, cumulatively:

| Taken | ROMs | |
|---|---|---|
| today | 603 | 56% |
| step 2.2: bits 0, 3, 4, 6 | 911 | 84% |
| step 2.3: anything with the LCD off | 1014 | 93% |
| then WY and WX with the window off, VBlank, turning off | 1017 | 94% |
| then HBlank | 1025 | 94% |
| then the scan | 1027 | 95% |
| then mode 3 | 1085 | 100% |

This counts register writes alone; the other differences of 1b still apply.
It also does not see WX above 165 with the window on (below).

### 2.2 LCDC's bits 0, 3, 4 and 6 (Lean only, expected)

**Done** (`Sketch/DmgRegs.lean`, `rm_with`, with `Kept` holding the registers).

They choose which pixels and which tiles, not when. Ceres's predicates read
LCDC's bits 1, 2, 5 and 7 and none of these, and the netlist's pipeline
(`render_edge`) reads bits 1 and 5 only. So the lemma is `rm_with`'s again,
for a new LCDC that agrees with the old on `0xA6`.

1. `cerRegW` through the translated `write_lcdc`. It also schedules a WY
   check and sets the CGB's copy of LCDC; show the predicates read neither.
2. `netRegW` sets `regs.lcdc`; reads of FF40 come from the line.
3. A write that turns the LCD on or off with these bits changed: the data
   bits, then the switch (`Sketch/DmgLcd.lean` keeps them today).
4. `KReg` compares FF40 under `0x26`.

Risk: a netlist relation that compares a latched copy of the whole LCDC
(`EdgeInputs`' equality does). Step 2 would show it, and then a claim is
needed after all.

### 2.3 Anything with the LCD off (Lean, and a small Rust change)

Nothing runs, so each register is free but for what `off_at` holds: WX not
166, and at most 165 with the window on (`ended_ready`). Take LCDC's bits 1,
2 and 5, WY and WX in the off phase, and in the write that turns the LCD on.
The boot ROM's writes are not of this kind: LCDC 0x91 changes only bits 0, 4
and 7, which 2.2 takes.

What the design found (2026-12-11), reading the code:

- The write is applied before the M-cycle when the LCD is off (nothing
  reads the registers then, and the write that turns it on carries its new
  bits into the first dot), after it when on. `KS` is then stated on the
  written state; `s_steps` changes little.
- The netlist's line holds the bits too: LCDC's object size in its `Line`
  (`line_of` reads it), WY and WX in the pipeline's latches (`reset_rest`
  ignores them), and `netRegW` writes them.
- `Ppu::write_lcdc` with the LCD off clears the object fetch if the objects
  bit goes from set to clear and `pace.fetching_object` holds, and ceres's
  `lcd_off` does not clear it: turned off mid-fetch, the off state has it
  set. `off_at` does not say otherwise. Either keep that write as `K`, or
  have `lcd_off` clear the flag and `off_at` hold it clear (Rust; reruns the
  harnesses that call `off_at`).
- `Ppu::write_wy` goes through `LateReg::write` if the LCD timing is on and
  `set` if off, and `off_at` does not give which. `off_at` should say the
  timing is off (Rust, the same rerun), or the lemma must prove the two
  alike through the translated loop.
- The Rust change of 558fdf50 (`LateReg::write` by index) was for this: Aeneas
  now translates `write_wy` and `write_wx`.

**Done.** The Rust half is d132f898, with part 3's glue rerun: `lcd_off`
clears the object fetch, `off_at` says it clear and the timing off. The Lean
half (2026-12-15) is `Sketch/DmgRegsOff.lean`: with the LCD off, `netRegW`
takes LCDC's bits 1, 2 and 5, WY and WX too (render's registers,
`line.tall`, `pipe.wy` and `pipe.wx`), `cerRegW` through the translated writes
(`Ppu::write_lcdc`, `Ppu::write_wy`, `PpuCore::write_wx`), and the off
phase's relation survives them (`rlcd_off_regW`) where WX stays as
`ended_ready` takes it (`offOk`). The line's M-cycle applies the write before
its dots with the LCD off (`netPre`, `cerPre`), after them with it on, so
the write turning the LCD on carries its bits into its first dot, and one
turning it off is taken after. `KReg` shrinks to the writes with the LCD on
and left on, and to WX parked at 166, or above 165 with the window on, with
it off.

### 2.4 Measure the netlist's side

**Done** (2026-12-11): `tests/render_regs.rs` covers FF40, FF4A and FF4B too
(166 ROMs, 61,276 writes, none broken), and every latch changes in phase E,
the write's dot (`mapping-render-registers`). Step 2.5 needs that dot.

### 2.5 The rest, by phase (new claims)

The largest known difference left: 64 ROMs meet only `KReg` (1b). Where the
gain is, from 2.1's cumulative table (register writes alone, 2026-12-11):

| Writes taken, in this order | ROMs gained |
|---|---|
| WY and WX with the window off, VBlank, turning off | 3 |
| HBlank | 8 |
| the scan | 2 |
| mode 3 | 58 |

So nearly all of it is mode 3, and the phases before it are worth little
alone.

What stands in the way, from the code:

- **Mode 3** (`background::relation::writes::quiet`): every edge has LCDC's
  object and window bits as ceres's loop has them, and with the window on no
  strobe on WX. A write lands on the two sides at different half dots
  (ceres's 2 before its access, `mapping-lcdc-write`; the netlist's latch in
  E), so the relation must hold between the two, as `writes` does for SCX.
- **The phases between** (`rest::holds_wy`): LCDC's window bit and WY's
  latch do not change between two edges, as what SARY takes.
- **The registers the line holds.** The netlist's side sees the write already:
  its strobe is up in the line's inputs (`freeAt`, 6b). LCDC's value there
  is the line's register, which drops what `KReg` names (`netRegW`), so the
  write has to reach it.

Order:

1. The object enable (LCDC bit 1) in mode 3: 41 ROMs change it there, the
   most of any of these, and it touches the sprite fetch and not the window.
2. The window's three (LCDC bit 5, WY, WX), one at a time, as SCX was. The
   window's start is the hardest part of the relation.
3. The object size (bit 2): 2 ROMs in mode 3, 1 in the scan.

Keep `KReg` for each until its claim is in.

Separately, the glue takes WX above 165 only with the window off
(`LAST_WX`). Programs park the window with such values; taking WX 167 to 255
as a window that never starts widens the predicate and needs the glue's
claims run again. Measure how often it happens first.

The design is `mode3-writes.md` (2026-12-17): `KReg` and mode 3's guard
fall together, and the objects' enable alone frees 44 of the 64 ROMs.

**Design it with part 7's fetches, then build it first.** Both change mode
3's relation, and the harnesses over it: `ppu::display::background`'s 87
(3.1 hours of solver time) and the glue's 66 (4.5 hours, `results.tsv`). One
note should say what the relation gains for both, the claims that are new,
the harnesses that rerun, and any new assumption or change to ceres, which
are the user's to decide.

## 3. VRAM into the line, and the memory block gone

As `memory-block.md` steps 3 and 4:

1. Measure the CPU's VRAM access dot (`mapping-vram-access`), as
   `tests/oam_gate.rs` did for OAM. **Done in effect:** both gate tests
   (`tests/vram_gate.rs` on the netlist and on ceres, `hdl/results.md`)
   already hold every access to one rule (write lands if mode 3 is off as
   E, F or G ends; read takes VRAM's byte if it is off as H ends), 1.39
   million accesses on ceres, and `ppu::display::proofs` proves ceres's
   lock positions. The entry is in `assumptions.toml`, assumed by ceres's
   reads and writes under its locks (`Ceres/Bisim/Vram.lean`:
   `read_vram_open`, `read_vram_locked` and the writes').

2. **Done in Rust (d132f898), run in Kani:** `glue::oam_locks_at` holds
   VRAM's two locks too (`vram_locks_of`, checked at every unit by
   `oam_locks_follow_the_state`, which fails if the table is a unit off), and
   `off_at` says the LCD timing is off and no object fetch runs
   (`lcd_off` clears it): 2.3's Rust change. (The locks are now functions
   of the state, `locks.rs`, and `oam_locks_at` keeps only what they take:
   part 10's step 2.) `Kept` does **not** gain a VRAM
   byte: a harness's memories were at power-on then, so a Kani claim of a
   VRAM byte would have said nothing (they are any since 2026-12-14,
   `glue-memories-through-hooks`); "a dot writes no VRAM"
   goes in as an assumption instead (measured), as the OAM's was (the writers are
   `write_vram`, `write_hdma` and `write_vbk` only, none run by
   `run_display`), with a unit test that runs a frame over random VRAM.
   `read_vram` and `write_vram` are translated.
   The Lean route, in order (each a commit):
   - 3a. **Done:** `NetLine` has `vram : Nat → U8` (7fcdcb93), and `VramCopy p n`
     (`p.core.vram.vbk = false` and the 8192 bytes alike). The dots keep VRAM
     by the measured assumption `ppu-keeps-vram` (`KeepsVram`, one hypothesis on
     ceres's PPU, not a conclusion in each glue theorem as `OamKept` is).
   - 3b. **Locks done** (`Sketch/DmgVram.lean`, `vram_lock`: free and held
     states). The netlist's side is its level of mode 3 at the M-cycle's edges
     (`lineMode3`, as `lineFrees` without the scan). `first_frees`,
     `idle_read_frees` give mode 3 low there (`oamFree` is `!scanning &&
     !mode3`); `mode3_first_held` gives mode 3 high at the first edge only,
     and a read needs it at the second dot's last edge (H), so mode 3's last
     dot (`HBlankStart`) stays `ReadK`, as for OAM. **The scan, done
     (2026-12-15, `Sketch/DmgVramScan.lean`):** the M-cycle's E falls at
     h = 1 mod 8. At a read dot the search's index is sprite `(h + 3) / 4`
     (`scan_pace_index`), so h = 145 is sprite 37's step and ceres's read
     lock comes on at sprite 38's (`vram_lock_scan`); mode 3's latch is high
     after the edges from 154 (`pipe_at_mode3`). To 145 both are open through
     the read's two dots; at 153 ceres reads FF under its lock and the
     netlist's latch is high as H ends, while the write lands on both (the
     latch still low as E ends, ceres's write lock off: `scan_vram_locks`).
     The netlist's side comes from the scan's flags and the pipeline's
     `pipe_at` (`scan_dot_mode3`, `scan_first_mode3`), whose claims the
     line already takes. **Its last E, h = 161, done (2026-12-16,
     `Sketch/DmgVramStart.lean`):** ceres is at `Mode3Start`, both locks on
     (`scan_vram_locks`); the M-cycle runs the scan's last dot (the latch set
     at both edges, as from 154) and mode 3's first. There Kani's start claim
     (`start_agrees`) asserts the latch past the first edge (`start_held`)
     and the pair related past the second (`related_mode3`), where the
     start's guard lets the edges through; where it does not, the dot is
     `StartK`, a known difference of the M-cycle's (`KM`), so no new one. The
     guard holds `start_before`, so the start relation comes with it
     (`startGuard_starting`, `start_held_both`, `scan_last_held`). The read
     and the write take it as mode 3's do (`HeldV`: mode 3, or the scan at
     161); `CerKV` loses its scan clause.
   - 3c. **Read done for the lock-free phases** (`Sketch/DmgVram.lean`:
     `vram_read_agrees`, off, line 0 before its OAM lock, HBlank, VBlank; now
     in `Sketch/DmgVramScan.lean` with the scan's, 3b). Its known
     differences take ceres's part from `CerKV`, not `WriteM` (the OAM bug
     is no VRAM access's). Mode 3's reads are done too
     (`Sketch/DmgVramM3.lean`: `vram_read_m3`, FF on both sides: ceres's lock is
     on, the netlist's latch set as H ends, which `step_agrees` now asserts of
     the dot's second edge: `mode3_dot`, `mode3_fed_held`, `mode3_held_both`).
     The mapping's entry is item 1's.
   - 3d. **Write done for the same phases** (`Sketch/DmgVramWrite.lean`:
     `netLands` low at E, F or G; `vram_write_agrees`, now in
     `Sketch/DmgVramScan.lean` with the scan's; `Sketch/DmgVramSet.lean`:
     `rm_sv`, the relation survives a VRAM change on ceres's side and the
     line's). The write is a state change before the M-cycle on both sides
     (ceres writes at its start), so `s_steps` is untouched. Mode 3's writes:
     `vram_write_m3`, none lands on either side.
   - 3e. **Done:** `Sketch/DmgVramAcc.lean` (`netSV`/`cerSV`, `sv_steps`,
     `KeepsVram` as a hypothesis), the top theorem takes the line's VRAM
     (`lineReadOf` covers 8000 to 9FFF, `vwriteN`/`vwriteC`, `hMemRead` gone).
     `hMem` itself stays a hypothesis (it is the whole external memory).
   - 3f. **Done (2026-12-15):** the DMA from VRAM reads the line's
     (`Sketch/DmgDmaVram.lean`, `mapping-dma-vram-byte`, measured by
     `ceres-netlist`'s `tests/dma_byte.rs`). Mode 3's fetches beside it
     stay a `K` (`dma-from-vram-fetch-address`); the DMA's own byte does not
     need one.
3. CPU reads and writes under the locks, then the DMA from VRAM (mode 3's
   stays a `K`: `dma-from-vram-fetch-address`).
4. The DMA's source byte from the bus side or the line, the CPU's OAM write
   from the access: `hMem`, `hMemRead`, `hLine` and `KMem` go. The writes
   are done (`oamWriteOf`, `vramWriteOf`, 2026-12-15) and `hMemRead` is
   gone; `hLine` is down to the DMA's byte (`hByte`), from the cartridge or
   work RAM only (3f takes VRAM's).
5. The DMA on the external bus. **Done (2026-12-15):** the bus side's claim
   takes the DMA's address on the pins and its read of the board
   (`mapping-dma-external-read`), and the bus side sits in the memory's
   place (`DmgCpu.lean`'s `bus_mem_steps`): `hMem`, `hByte` and the memory
   block are gone. A CPU access of the board beside the DMA's read is a
   known difference (`busMemK`, `cpu-board-access-beside-dma`).

**Predicate changes.** Any change to what the glue claims keep reruns the 66
glue harnesses, 4.5 hours of solver time (`verify/kani/results.tsv`). Done
once, for VRAM's locks. VRAM's byte is not in `Kept`: "the dots keep VRAM" is
the measured assumption `ppu-keeps-vram`, tested over random VRAM
(`KeepsVram`, a hypothesis of the top theorem). The harnesses take any
memories since 2026-12-14, so a claim of it is now possible, at the cost of a
rerun: take it with 2.5's, if wanted.

## 4. The line timing once

`NetLcd` and the line's `h` and `ly` are the netlist's timing twice; ceres's
likewise (`LcdTiming` is the block's copy and `ppu.display.timing` the PPU's).

**Looked at (2026-12-12), and not started:** it is a smaller gain and a bigger
job than first written. Gain: the top theorem quantifies over every related
state, the tied ones included, so the missing tie loses no case; it only
makes the claim about states that are one machine rather than two. Job: the
netlist's tie follows from ceres's by the existing relations (`related_at`
pins `(line, h)` from `NetLcd`'s flip-flops, `RLcd` pins the line's `h` and
`ly` to ceres's PPU), so only ceres's is needed: the block's `LcdTiming` equals
the PPU's, kept by every step. That is a claim that `run_display` moves the
PPU's `timing` as `ceres_m_cycle` moves the block's (a Kani claim over the
glue, a rerun of its harnesses) and a Lean lemma per phase. It was to come with
part 1c (the starting states); 1c is done without it.

## 5. The joypad and the serial port

**Joypad, done (the block):** `NetJoypad` (`ceres-netlist/src/joypad.rs`) is
the netlist's, taken out of `NetBus`; ceres's `Matrix` works to the M-cycle
as it does, and `netlist_joypad` (Kani, two planted faults) proves
`joypad::relation::step_agrees`; `Ceres/Bisim/Joypad.lean` has
`joypad_steps` in the `Steps` form. The proof found a real difference, and
ceres was changed to the hardware: the interrupt is requested when a
button is down at an A edge and was three M-cycles before (not when it is
pressed, nor when the select lines change), and a read of P1 sees the pins
as the last A edge latched them. Open, in the knowledge base: the model's
traces never hold a button (`transcription-joypad`, so a testbench that
drives `buttons` is needed), and that the machine's T-cycles are whole
M-cycles at each access (`joypad-phase-at-m-cycle-start`). STOP's wake-up
(`wakeup`) is part 6's.

**Serial port, done (the block):** `NetSerial` (`ceres-netlist/src/serial.rs`)
out of `NetBus`; ceres's `Port`, cut at the M-cycle; `netlist_serial` (Kani,
two planted faults) proves `serial::relation::step_agrees`;
`Ceres/Bisim/Serial.lean` has `serial_steps`. Kani found one more
difference, fixed in ceres: a write of SC while the master clock is high
shifts SB with the old SC but does not count that bit, so it cannot
complete a transfer (ceres counted it). The claim takes the divider's
bit's edges as inputs (by phase and by T-cycle) and covers those alike
(`in_scope`; the assumption `serial-edges-from-the-timer`, proved below).

**The timer gives the serial port its edges, done:** `NetTimer::m_cycle` gives
the divider's bit (bit 5 of the M-cycle count) before the M-cycle and after
each phase, and ceres's `ceres_m_cycle` the T-cycles in which the bit fell;
`timing::relation::step_agrees` asserts they fall alike
(`serial_edges_alike`, covers, two planted faults) and Lean wires the timer's
step in front of the serial port's (`Ceres/Bisim/TimerSerial.lean`,
`timer_serial_steps`): `Differs` is gone, given a CPU that never writes DIV
and SB or SC in one M-cycle (`Excl`). The proof found one more difference in
the claim, not in ceres: ceres's divider counts T-cycles, so its bit falls as
the M-cycle's last T-cycle ends, where the netlist's falls at the A edge (the
third). The serial port's edges and its interrupt's rise are matched there
(`serial_t_cycle`, and IF's `requests` puts the serial request in the last
T-cycle).

IF now takes the serial port's rises as an input, by phase on the netlist
and by T-cycle on ceres, as it takes the STAT line's (`same_rises`, in
`serial::relation`, Kani's `netlist_if_bisimulation` and
`ceres_timer_and_if_in_sequence`). `periph_steps` (`Ceres/Bisim/Periph.lean`)
chains the line timing, the timer and the serial port, the joypad and IF: the
serial port gets the divider's bit from the timer, the joypad's interrupt goes
into the other sources' rises at the A edge, IF takes both and the STAT line's,
and ceres's side keeps the timer and IF as `ceresJoint` runs them. Its known
differences are the line's, the timer's, and the buttons (`Differs`).

**Done in the top theorem:** `per3N`/`per3C` (`Sketch/DmgDmaWired.lean`) are
`periph_steps`, projected (`per_steps`: the old blocks' output shape and the
two reads, P1's and SB's or SC's), so `hJoySerial` is gone from
`dmg_agrees_blocks` and `dmg_agrees_cpu`. The `joyN` slot is empty (`noJoy`,
unit state and output), and the CPU's read of P1, SB and SC comes from the
chain's output (`readOfN`). The access's input is the blocks' with the serial
port's access, P1's and the buttons (`decodeN`, `decodeC`; `serialOf`,
`joyOf`), and `hPart` is `RAccP`: the old relation, the same extra accesses,
the divider mask 128, and that the CPU does not write DIV and SB or SC in one
M-cycle (`decode_excl`).

**What stays:** the buttons. The decoder holds none, and ceres's `press` and
`release` keep them in its state, so the theorem covers a machine whose
buttons are all up; any press is the known difference `Differs`. Holding the
driver's buttons in the access is the next step if wanted.

## 6. The CPU's remaining cases

- Illegal opcodes: done. The netlist's core locks for good (no access,
  whatever IF's lines, even with IME and a request); ceres clears IE and
  halts, and its halted step never samples a request. Kani proves the step
  that executes the opcode and a locked M-cycle (`netlist_sm83_lock_begins`,
  `netlist_sm83_locked`), Lean has a `locked` stage. The CPU is gone from the
  bus from there on: the blocks run on without it.
- STOP: still a known difference, and the only one 27 ROMs meet. It stops the
  oscillator and wakes through the joypad, so it is the clock block's and the
  joypad's as much as the CPU's, and needs a short design first:
  - the machine stopped, in the composition: every block holds, on both
    sides, and what ceres's blocks do meanwhile (`enter_stop` resets DIV);
  - the wake-up, with buttons the theorem now takes as all up: without one a
    stopped machine never leaves, which may be enough for a first claim;
  - the cases of `Sm83::stop` on a DMG: a button held as it enters, and a
    request pending, where the operand is not skipped.

  It retires `sm83-not-stopped` with it, and shares nothing with mode 3.
- A request raised again during interrupt entry: done. The three masks of
  the acknowledged bit (the claim's, the core's `int_before`, `flags`) were
  ceres's and Lean's own; Kani proves `entry_agrees` without them, and
  `netCpu` takes the lines as they are. `KCpu .entry` is `False`.
- A halted CPU that does not stay (`KCpu`): a request raised from E to H and
  gone as the M-cycle ends, which nothing makes while the CPU is halted. Left
  is proving that of IF's block (`sm83-requests-at-e`).
- `next-access-from-reads`, the CPU's half: done. What the probe may get
  wrong is IF as the M-cycle ends (a source raised in its last dot), and no
  stage's write depends on IF's lines (`writes_lines_free`), nor does a
  stage's choice look at them as its last M-cycle ends (`last_line_free`):
  they reach the next stage only as its lines before. Where they decide the
  next access (HALT's sample, the vector's fetch), it is a read or none.
  Lean: `next_write_from_reads` (`Ceres/Bisim/Sm83Ahead.lean`) for ceres,
  `probe_ahead_cpu` (`Sketch/DmgCpu.lean`) for both CPUs through
  `cpu_steps`. Two faults (`sm83-push-takes-if`, `sm83-halt-samples-late`)
  are caught. The instruction's claim takes a running CPU and leaves STOP
  out: STOP left by the joypad halts after its operand's read and samples
  IF as that M-cycle ends, so its next access does depend on that line,
  STOP being a known difference already.
- `next-access-from-reads`, the blocks' half: open. The probe's step and
  the real one must give the CPU the same byte and the same IF from E to H.
  The M-cycle blocks' are proved (`reads-before-the-last-dot`); the line's
  read and its STAT lines before the last dot not taking the next write,
  and the other blocks not taking it, are to be stated of `busAhead`.

## 6b. The theorem's parameters

`dmg_agrees_cpu_map` still takes some of the machine as parameters. It holds
for every choice, but speaks of the DMG only once they are the DMG's:

- **Done:** `locksN`, `locksC` and `regs`, what the CPU reads of LCDC, SCX, WY
  and WX, and `hLocks`, that the two agree. They are the line's own registers
  (`lineRegN`, `lineRegC`, `Sketch/DmgCpu.lean`), and `lineReg_alike` proves
  the hypothesis from the line's relation.
- **Done:** `freeN`, render's inputs besides the scan (LCDC, LY, hclk, mode 1
  and the CPU's bus). They are the line's and the access's (`freeAt`,
  `Sketch/DmgFree.lean`), with the dots measured (`mapping-line-inputs`,
  `mapping-render-bus`). They depend on the line's state, so the line's
  M-cycle takes its access as a function of it (`netSVF`). In mode 3 they
  are as the guard asks, but where the CPU writes WX (`freeEdge_quiet`), and
  the pipeline's SCX follows the register (`Sketch/DmgScx.lean`, 1b).
- `bytesC`: the bytes ceres's PPU sees the DMA copy (`dma-seen-is-input`).

## 7. The pixels (designed with 2.5, built after it)

Timing is proved, so split what is left in two:

1. **The same fetches.** Mode 3's relation gains the fetcher's and the
   sprite fetch's addresses, dot by dot. With equal VRAM and OAM, equal
   addresses give equal data.
2. **The same mixing.** A claim of the data path alone: FIFOs, priority and
   palettes, from equal bytes to the same two-bit colour at each pushed
   pixel. No timing in it.

The claim's output is the stream of pixels. What the first half starts from:

- **The netlist's side has no address yet.** `NetPipeline`, the pipeline Kani
  takes, holds what decides when mode 3 ends: not SCY, nor the tile's number,
  nor the sprite's row and attributes. The transcription has the address
  (`NetRender::ma`), so `NetPipeline` gains those fields and the same
  function, checked against it edge by edge in `tests/render_edge.rs`.
- **Ceres's side is stubbed.** The relation's loop has no memory: a fetch
  takes any bytes (`fetcher_read`) and the object's reads do nothing
  (`read_object_low` and the others), so it has to give their addresses.

Adding fields to `NetPipeline` changes every harness over it, 2.5's too:
the shared note decides whether they go in before 2.5's claims run.

## 8. The APU

The netlist's APU is transcribed (`NetApu`, about 2,200 lines) and replayed,
delta cycle by delta cycle, which Kani cannot step; render was the same, and
needed an edge-by-edge function first (`NetPipeline`). So:

1. Edge-by-edge functions of the control block and each channel, replayed
   against `NetApu`.
2. What the CPU reads: the registers' masks, NR52's channel bits (length,
   sweep overflow, DAC off), wave RAM while channel 3 plays. This closes
   `hApu`, and M3.
3. The channels' output values, last: a separate claim, up to the DAC.

It needs its own design note. Ceres's APU may well differ in many places, so
expect fixes in ceres as much as proofs.

## 9. What stays, and what to leave for later

- **Stays as `K`:** the OAM bug (`oam-corruption-bug`, open on hardware),
  the hardware facts where ceres follows the machine over the netlist.
- **Latches leftovers** (a DMA in mode 3, CPU reads of OAM in mode 3,
  latches along M-cycles, line 0's scan beside a DMA): small cases, each
  with real cost. Leave them unless part 1b shows programs reach them.
- **Ceres-side assumptions** that a claim or refactor could prove
  (`glue-stubs-cover-hooks`, `dma-seen-is-input`): fill-in work between
  larger parts. `vblank-present-frame` and `lcd-off-clears-frame` are done
  (typed): the frame buffers are a `Frames` that writes only itself and
  gives its bytes back to the frontend alone, and the glue's harnesses stub
  that read-back to fail, so Kani checks no dot or claim makes it.

## 10. Cheaper proofs: mode 3 owns its state

*Designed 2026-12-19, nothing built. It rests on the decision that ceres's
code may change to make the proofs cheaper
(`code_shaped_for_proofs`, [decisions.md](decisions.md)).*

Most of Kani's solver time goes to two families of harnesses
(`verify/kani/results.tsv`), about evenly: the glue
(`ppu::display::glue`), which holds the PPU's state machine to the loop
that mode 3's proofs run, and mode 3's relation to the netlist
(`ppu::display::background::bisim`). This part is about the glue.

### 10.1 What the glue pays for

The PPU already runs the loop the proofs run: `mode3()` is generic over
its hooks (`Mode3Ppu`), and the state machine calls it with `PpuCore`. The
glue's claims are about what is around the loop. The loop does not own
its state, and code outside it writes that state:

- The state is split between `Pace` and `Display` (the fetcher, the
  object fetch, the object FIFO, the OAM latches); `loop_of` gathers it.
- CPU writes reach into `Pace`: `set_wx_just_changed`,
  `set_window_enable_pending`, `lcdc_landed_early`, `schedule_wy_check`,
  `abort_object_fetch` (which moves `cfl` and `wait` too),
  `cancel_window_start` and `note_window_disable`.
- What runs in each half dot around the state machine writes it:
  `unit_start` cuts the line into `Mode3Abort` and counts line 0's WY
  check down; WY's scheduled check (`step_wy_match`) and `cgb_c_unit` set
  WY's match (`WyMatch` since step 1, `wy_triggered` in the window before) and
  `wy_just_checked`.
- The hooks write the rest of the PPU: a VRAM read keeps the HDMA's
  conflict address, and writes OAM beside a DMA from VRAM; the mixer pops
  the object FIFO and counts the LCD's column.

So each glue claim starts from any whole `Ppu` and shows, field by field,
what the dot leaves alone (`keeps`, `same_registers`, `latches_follow`,
`oam_locks_at`), with the hooks stubbed and each stub checked against its
hook (`glue-stubs-cover-hooks`), and the dot taken in three parts around
the state machine. It is the frame problem: proving what a step does not
change.

### 10.2 The design

Mode 3 owns its state, and meets the PPU at one call a dot:

```text
Mode3 { bg, the line's objects, fetcher, obj_fetch, oam_fifo, oam_latches,
        the window in the line, the loop's flags }
fn dot(&mut self, inputs: DotInputs, mem: &impl Mode3Memory) -> DotOutputs
  DotInputs:   the registers it reads, wy_triggered, the events since the
               last dot (the CPU's writes, the abort)
  Mode3Memory: VRAM and OAM reads, which write nothing
  DotOutputs:  the pixel to mix, mode 3's end, the addresses read (for the
               HDMA's and the DMA's conflicts), sel_glitch_data
```

What `dot` cannot write, Rust's borrow rules already say, so the frame
claims go. `Mode3Loop` becomes `Mode3`, and `loop_of`, `same` and the hook
stubs go. What is left of the glue is that the state machine calls `dot`
on mode 3's dots and on no other. Mode 3's relation to the netlist changes
only in names.

### 10.3 Steps

Each step keeps what ceres does: the test runner (DMG and CGB) passes,
the A/V hash is unchanged, and the proofs are run again. Where a step
computes what was stored, a Kani harness shows the old and the new agree,
on the DMG and the CGB both. That harness is ceres against ceres, the only
proof the CGB gets: there is no CGB netlist.

<!-- @generated plan.steps: from verify/knowledge/plan.toml, by cargo run -p ceres-knowledge -- plan -->
1. *Done.* **One WY match:** every source of a WY match in one struct whose
   output is `wy_triggered`: `wy_check`, the check scheduled after a write,
   line 0's countdown, and CGB-C's late WY and LCDC. They were in `Window`,
   `unit_start`, `advance_wy_unit` and `cgb_c_unit`. Done: `WyMatch`
   ([`display/wy.rs`](../ceres-core/src/ppu/display/wy.rs)) in `Display`, and
   mode 3 takes `wy_triggered` as an input (`Mode3Loop` holds it). CGB-C's
   late WY and LCDC stay in `CgbC`, whose clock delays them; the match they
   make is written to `WyMatch`.
2. *Done.* **The locks as a function of the state:** the CPU's OAM, VRAM and
   palette locks as `locks(state, index, model, double_speed)`, and the OAM
   row the search accessed as `oam_row(state, index, cgb)`
   ([`display/locks.rs`](../ceres-core/src/ppu/display/locks.rs)), not flags
   set at transitions. Done. The glue computed the DMG's (`oam_locks_of`,
   `vram_locks_of`, `oam_row_of`), which went with the flags. Two paths did
   not fit. The speed can change while a lock that depends on it is pending
   (the PPU runs through a speed switch's STOP): `Display` latches the speed
   where the state machine sets such a lock (`locks_double_speed`, five
   places, false on the DMG), and `locks` reads the latch. A line aborted in
   mode 3, or one that ends long, starts the next line straight in mode 3,
   without the scan that locks, so mode 3 ran with the locks the line before
   left: the maintainer chose to have it lock as any mode 3 does and VBlank
   unlock
   ([`aborted_lines_lock_as_mode3`](decisions.md#2026-12-19-a-line-aborted-in-mode-3-locks-as-any-mode-3-does-and-vblank-unlocks)),
   a change of behaviour on ROMs that hold a line past 456 dots. In three
   commits: the change of behaviour and the latch; `locks.rs` beside the
   flags, with a check that they agree; then the readers call the functions,
   the flags go, and the glue's lock invariant shrinks to a DMG, the search's
   index and the latch (`oam_locks_at`;
   [`Ceres/Bisim/Locks.lean`](../lean/Ceres/Bisim/Locks.lean) reads the locks
   off `locks` at the state). That they agreed was checked, while both stood
   (the second commit, 64e47764), at every T-cycle of DMG and CGB runs, with
   speed switches and lines cut short (`locks_follow_the_state`, which three
   planted faults failed: the aborted line's lock, a latch, the scan's index);
   the test went with the flags. No Kani harness compares them: on the DMG the
   glue's claims then prove the functions themselves against the netlist, and
   on the CGB one step of the state machine from any state runs the object
   search, mode 3's loop and the line's fill, which would all need stubs, for
   a claim the runs already check at every T-cycle. Kani ran once, after the
   third commit, and every harness passed; the step did not make the harnesses
   cheaper (the glue's and mode 3's against the netlist took a little longer),
   nor was it meant to: it is what steps 4 to 8 stand on.
3. *Done.* **Per-model timing tables** for the states outside mode 3: line
   153's delays, line 0's WY countdown, and the offset of the scheduled WY
   check. Done: `StateTiming`
   ([`display/state_timing.rs`](../ceres-core/src/ppu/display/state_timing.rs)),
   one row for the DMG and one for each speed of the CGB up to revision C and
   from revision D, read where `line_153`, `FrameEnd`, `wy_check` and
   `step_wy_match` branched on the model; the CPU's access delays were a table
   already (`timing`'s `Delays`). The DMG's row ignores the speed: a DMG never
   runs in double speed, and the glue's frames hold it single. The rows were
   checked against the branches they replace for every model and speed, by a
   test kept out of the tree (a planted wrong value failed it). What stays a
   branch is what the models do differently, not when: `LcdOn`'s extra dot,
   the CGB's line 0 keeping its mode bits, and the scan adding an object
   before or after its sleep. Kani ran after it: every harness it touched
   passes, the glue's alone (mode 3's did not change).
4. *Done.* **`Mode3` owns its state:** the fetcher, `obj_fetch`, `oam_fifo`
   and `oam_latches` leave `Display`; `Pace` keeps the state machine's
   `state`, `wait` and `cfl`. Done (2026-12-20) in two commits, the fetcher
   alone leaving `Display`;
   [10.7](proof-plan.md#107-step-4-in-detail-mode-3s-state-in-one-struct) says
   what was done and why.
5. *Done.* **Events for the CPU's writes:** the seven writes of
   [10.1](proof-plan.md#101-what-the-glue-pays-for) become events that `dot`
   takes. A write now lands within a half dot, where the CPU makes it, and
   each event must land exactly as it does. One that cannot is a change of
   behaviour, and goes to the maintainer. Done (2026-12-21) in three commits:
   the DMG's abort reaches mode 3 alone
   ([`dmg_cut_line_abort_drops`](decisions.md#2026-12-21-the-dmgs-abort-after-a-cut-off-line-follows-the-netlist-not-sameboy));
   the writes the loop only reads are its inputs (`Mode3Writes`); the writes
   to its state are events the state machine's next run hands it
   (`Mode3Events`).
6. *Done.* **Reads that write nothing:** the HDMA's conflict address and the
   OAM byte written beside a DMA from VRAM become outputs, which the PPU
   applies. Done (2026-12-21): the VRAM read takes the PPU by reference and
   gives what it writes as `ReadOutputs`, which the PPU applies after the dot.
7. *Done.* **Mode 3 in every dot:** its states stop sleeping one or two dots
   and count for themselves. The long sleeps (HBlank, VBlank) stay. Done first
   (2026-12-21): `Mode3` counts its sleep, and the state machine sleeps in
   mode 3 a dot at a time; the glue and Lean's translation waited for step 8.
8. *Done.* **The glue again:** rewrite it, run Kani, translate again (Aeneas)
   and put [`verify/changed.sh`](../verify/changed.sh)'s check of the
   translation back, and redo
   [`GlueDot.lean`](../lean/Ceres/Bisim/GlueDot.lean) and
   [`GlueNext.lean`](../lean/Ceres/Bisim/GlueNext.lean): the largest piece of
   work in this part. Done (2026-12-22): all 277 harnesses are verified, the
   translation is the sources', the top theorem builds on it, and all 77
   planted faults are caught (a milestone,
   [10.9](proof-plan.md#109-milestones-and-what-is-due-at-them)). The cheaper
   runs were tried
   ([10.6](proof-plan.md#106-cheaper-runs-of-the-same-harnesses)), and what
   waited for a run of every harness went with the last one.
<!-- @end plan.steps -->

Steps 1 to 3 stand on their own; 4 to 8 go together.

**Steps 5 to 8 as one change (2026-12-21).** Steps 5, 6 and 7 are done
as one change, in commits of their own, and the proofs run again once,
at step 8:

- **5 with 7**: the DMG's abort of an object's fetch
  (`abort_object_fetch`) cuts the fetch's sleep short, moving `Pace`'s
  `cfl` and `wait`; with mode 3 counting its own dots there is no sleep
  to cut, and the abort is an event the next dot reads. Apart, step 5
  would build into the sleeps what step 7 takes out; 7's counting comes
  first or with 5.
- **6 with 5**: the events are what `dot` takes and step 6's outputs
  what it gives; the hooks change shape once.
- **The glue's proofs wait for step 8**, by the maintainer's decision
  (2026-12-21): its harnesses and `GlueDot.lean`, `GlueNext.lean` would
  be mended after each step, for a glue step 8 rewrites. Until then each
  commit keeps the test runner (DMG and CGB), the A/V hash, the tests of
  ceres against ceres, the fault patches applying (`git apply --check`),
  and a sample of mode 3's harnesses against the netlist; how the glue
  is set aside is recorded here at the first commit. `hdl` is not merged
  while it is.
- **The faults and the covers at milestones** (the maintainer,
  2026-12-21): `kani.sh faults` runs, and the covers are checked, at the
  end of steps 5 to 7 and at step 8, not after each commit; a harness
  weakened between two is found at the next. The faults need nothing
  more. The covers do: Kani 0.68 has no option to leave them out, and
  `kani.sh` records a verdict only with its covers (a harness none of
  whose covers holds is vacuous, not passed). So the routine runs would
  build the harnesses with the covers compiled out (a macro of
  ceres-core's, under a `cfg` kani.sh sets), and record their verdicts as
  passed with the covers unchecked, which `kani.sh status` and
  `knowledge.sh check` take until the milestone; a program without its
  covers is another program, so the milestone runs all the harnesses
  again. Built only if it pays: first measured on the heaviest
  harnesses, with and without their covers (10.6 saw them take a large
  share of two glue harnesses' time, and no more was measured).
- **10.6's cheaper runs go into step 8**, whose harnesses are rewritten
  anyway: one run of Kani instead of one more.
- **What waits for a run of every harness goes into step 8's too**, if it
  is one. Taken with it (2026-12-22): Kissat 4.0.5 (`verify/kani/README.md`
  has its times), and clippy's kept findings (`lints_expected_in_place`),
  fixed but for `timer_if/relation.rs`'s `ceres_m_cycle_joint`, which takes
  every input of the M-cycle and says so, as `in_sequence` beside it does. A
  Kani with its pull request #5268 waits for its release.
- **Step 8's glue goes without a contract on `dot`**, by the maintainer's
  decision (2026-12-22, `step_8_without_the_contract`), which takes the
  place of the one for it (2026-12-21, `step_8_by_contract`): without
  mode 3's loop a machine harness takes 2 to 3 minutes and the contract
  would save little (10.6). The claims stay what they are, the step's
  equality with the loop's dot (`loop_dot`), mended for steps 5 to 7.

**Step 7, first (2026-12-21).** Mode 3 counts its own sleep: `Mode3`
holds the point its loop resumes at and the dots left (`resume`,
`wait`), which the loop sets (`Mode3::sleep`) where it slept the pace,
and `mode3::dot` counts a dot of it and runs the loop when it ends.
Through mode 3 the state machine sleeps in `State::Mode3` alone, a dot at
a time, and the line's length (`cfl`) counts each dot as it passes, not
the whole sleep at its start; `cfl - wait`, all the line's cut reads
(`Ppu::unit_start`), is the same at every half dot. The loop no longer
takes `Pace`, nor does the window's check (`mode3_window`), so step 8's
`dot` can name `Mode3` alone in its `modifies`. What read a point of the
loop from the pace reads it from `Mode3`: the CGB's WY check after a
pixel (`step_wy_match`, `Mode3::after_pixel`). The locks give every
point of mode 3 the same, `State::Mode3` among them.

- **The DMG's abort** (`abort_object_fetch`) cuts mode 3's own sleep
  short. Outside mode 3 it moves the pace's as before: a line cut off in
  an object's fetch (`Mode3Abort`) leaves `fetching_object` set into the
  next line, and a write that clears the objects' enable then shortens
  the state machine's sleep, HBlank's or VBlank's. That was kept as it
  was, SameBoy's, a change of behaviour being the maintainer's. Step 5's
  first commit drops it, by the maintainer's decision
  (`dmg_cut_line_abort_drops`, 2026-12-21): the write aborts an object's
  fetch only in mode 3 (`Mode3::abort_object_fetch`), so no CPU write
  reaches `Pace`, and the netlist's line timing is taken not to depend on
  the sprite fetch, an open assumption (`dmg-cut-line-fetch-ends`).
- **Mode 3's relation to the netlist** takes the loop's sleep as one, as
  SameBoy counts it: `Mode3Loop::sleep` is the loop's point, its dots
  left, and the line's length as it is when the sleep ends (in mode 3,
  the pace's length less its dots left, plus the loop's), and the
  harnesses set it with `Mode3Loop::sleep_in`. The relation's checks
  read `sleep()` where they read the pace, and nothing else changes in
  them; `ceres_dot` is the state machine's arm, and the first dot sleeps
  the pace as it does. The harnesses' loop (`any_loop`) takes the sleeps
  the PPU has, which `sleep` takes one for one to the loop's: the state
  machine never at a point of the loop, and in mode 3 a dot at a time
  with the loop at one of its points. Without it Kani took a pace in
  `Mode3` with mode 3 resuming at `Mode3Start`, which no PPU reaches, and
  `ceres_mode3_length_start` failed on the length's overflow.
- **Kept**: the test runner (DMG and CGB) and the A/V hash, ceres-core's
  tests with the cosimulations against the netlist, every fault patch
  applying (four, in the loop's sleeps, written again), and a sample of
  mode 3's harnesses against the netlist with a fault one of them
  catches (the measurements are in the commit).

**Step 5 (2026-12-21), the writes the loop only reads.** A write to WX
landing (`wx_just_changed`), one that turns the window on
(`window_enable_pending`) and one to LCDC's tile select
(`tile_sel_glitch`) were flags in mode 3's state that the CPU set and
the loop only read. They leave it for the display's `mode3_writes`
(`Mode3Writes`), which the CPU sets and the loop reads through its hooks
(`Mode3Ppu::writes`), as it reads the registers: they land where they
did, and are read where they were. The relation's loop carries them as
an input (`Mode3Loop::writes`), clear in the related pairs as before.

**Step 5 (2026-12-21), the writes to the loop's state.** Five writes
changed mode 3's state: `lcdc_landed_early` (clearing
`object_just_decided`), the DMG's abort (`wait`, `object_fetch_aborted`),
`note_window_disable` (`no_pixel_insertion_glitch`), the CGB's
`cancel_window_start` (the window start's FIFO, step and fetcher), and WY's
check after a pixel on the CGB (`wy_just_checked`, from `step_wy_match`).
Each now sets a flag of `Mode3Events`, kept in the display
(`Display::mode3_events`), and the state machine's next run takes them:
`dot` in mode 3 (`mode3::dot`'s third argument), `Mode3::take` in the
other states, before anything else in the run. Each lands where its
write did because nothing reads what it changes before that run: between
the write and the run come only the second half of a dot, `unit_start`
and `unit_end` (which read none of those fields), the long sleeps (which
run nothing) and the LCD off (which writes `fetching_object` alone); the
CPU's own reads (`fetching_object`, the position, `after_pixel`) are of
fields no event writes. A condition an event's write tested on the loop
is tested when it lands (`being_fetched`, and `cancel_window_start`'s),
on fields no run has changed since; the abort's, which tests the state
machine's state, is decided at the write. Events dropped outside mode 3
would not be exact (`being_fetched` outlives mode 3 when the window
starts after the line, `object_just_decided` a cut line, and
`mode3_start` clears `no_pixel_insertion_glitch`), hence `take`. The
five change fields apart, so their order is not kept. `schedule_wy_check`
writes WY's match alone, which the loop takes as an input since step 1:
with these, no write of the CPU's reaches mode 3's state. The relation's
dot takes no event, and the cosimulation makes its writes on the loop's
state as before, through the methods `take` calls.

**Step 6 (2026-12-21), the reads that write nothing.** The PPU's VRAM
read (`PpuCore::vram_read`) wrote three things beside the byte it gave:
the address the HDMA conflicts with, the CGB's fight with an OAM DMA from
VRAM (its address and flag), and the byte such a DMA leaves in OAM. It
now takes the PPU by reference and puts them in `ReadOutputs`, which the
dot gathers (`mode3::dot`'s fourth argument, passed to the hooks that
read) and the state machine applies right after it
(`PpuCore::apply_reads`), before `mode3_done` and anything else. Within
the dot a read sees what the reads before it left, as when they wrote:
the VRAM read takes the CGB's fight from the outputs if a read left it,
and the object fetch's OAM reads (`oam_read_fetch`, through
`oam_read_seeing`) see the byte a read left in OAM; the order matters at
`ReadObjectAttributes`, which steps the fetcher, a VRAM read, before it
reads the object's attributes. After the dot only the CPU's side reads
them (the HDMA's `take_hdma_conflict_addr`, the DMA's
`clear_dma_vram_conflict`, the CPU's OAM reads), between units. The
tile read (`read_tile`) takes the PPU by reference too, its trace moved
into the hook. The relation's hooks stub the reads and drop the outputs;
the glue's stubs give any outputs, and its two checks of the VRAM read's
stubs (`hook_vram_read`, `hook_read_tile`) check now that the read leaves
the PPU as it was. Rust's types say so already, so the two faults planted
for them (`hook-vram-read-writes-scx`, `hook-read-tile-writes-vram`) make
the read take the PPU by `&mut` again before it writes: without that they
do not compile.

**The glue set aside, 2026-12-21 to 2026-12-22.** From step 7's commit
until step 8 the glue's harnesses (`ppu::display::glue`) were not run, as
they held the PPU's step to the loop with the pace the loop no longer
sleeps. Lean's translation waited too, `verify/changed.sh` running
`lean/translate.sh translates` in place of `check`. Both are back.

What the frame claims cost, measured before the change (2026-12-21): the
glue's 66 harnesses at 0c9e89bf, again with the frame claims made true
(`keeps`, `latches_are`, `latches_follow`, `same_registers`, `same_dma`),
and again with the loop's comparison (`same`) too, each formula measured
by a stand-in solver that answers at once (its clauses; a proxy for
time, which no solve was run to give). No formula grew. Over the 66, the
clauses fell 3.0% and 4.4%, and weighted by each harness's recorded
seconds 3.8% and 5.6% (22,268 s to 21,417 and 21,017). All of it is in
the 11 `glue_machine_*` harnesses, a third of the glue's time (7,211 s):
11.3% and 16.8% there, 0.3% in the rest. So taking the frame claims out
is worth about a twentieth of the glue's time, if solving follows size;
what step 8 can gain beyond it is the machine harnesses no longer
running the loop's dot (`stub_verified`), which the contract's
prototype measures. (Rows and scripts: `verify/kani/screen/`.)

What the contract's prototype found (2026-12-21, in the throwaway
checkout `Ceres-contract`, commits ecb2224b and 61024f01, outside the
tree until step 8): mode 3's arm of the state machine apart as
`mode3_arm`, under a contract, and `glue_machine_pixel` again with it as
`stub_verified`.

- `-Z function-contracts` alone changes none of the 277 programs (their
  hashes, at a97dae90 and with the flag, in one checkout): step 8 turns
  it on at no rerun.
- The arm's `requires` is where `Pace::wake` leaves the machine
  harnesses' start (the wait taken, 1 to 0), beside the step's OAM DMA,
  which `in_frame` refuses and the harnesses put in before the step,
  and not from VRAM, so OAM leaves `modifies`. Its `ensures` takes the
  DMA too: as first written it was false, which a plain harness found.
- With the arm stubbed, the machine harness passes in 6 to 8 s and 530
  MB, where `glue_machine_pixel` took 1,027 s and 5.3 GB; its cover is
  satisfied, and it fails with the `ensures` planted empty.
- The arm under its `requires`, as a plain harness, takes 209 s and 3.1
  GB, and checks the `ensures` (with the flag, a plain call to a
  function with a contract checks them). The contract's proof
  (`proof_for_contract`), which checks the frame too, was killed for
  memory at 10.8 GB with its `ensures` empty, and with `modifies` three
  whole structs, and at 13.5 GB with the whole contract, past the budget
  by the maintainer's decision (`contract_proof_past_budget`), each about
  2.4 minutes in, before solving: Kani's instrumentation of the frame
  takes the memory, not the arm, and it grows steeply.
- `kani.sh` found only `#[kani::proof]` harnesses; the prototype's takes
  `#[kani::proof_for_contract(...)]` too, which step 8 needs.

So the contract's proof did not fit while the arm took `&mut Ppu`, and it
was not measured again: the contract was dropped (above).

### 10.4 The CGB: what folds into one path

| Now | Folded |
|---|---|
| The attribute byte read on CGB hardware only, and bank 1 added to the tile's address | the DMG's attribute read gives 0: one address path |
| `objects_enabled` is `\|\| is_cgb_hardware()` | a model's flag: objects fetched while disabled |
| Mode 3's end by an object a half dot late on the DMG, at once on the CGB | a delay of 1 or 0 |
| Line 153's delays, line 0's WY countdown, the scheduled WY check's offset, the compare delays | the timing tables (step 3) |
| The locks set by state, with CGB and double-speed variants | the locks' function (step 2); CGB-C's age delays stay as an adjustment on it |
| CGB-C's late WY and LCDC match in `cgb_c_unit` | a source of the one WY match (step 1) |
| CGB mode's palettes and priority | data in the mixer already; they stay there |

The window's and the objects' quirks are each model's own mechanisms, and
do not fold:

- **DMG**: `object_first`, `catch_up`, the window check again after an
  object's push at WX 0, `Mode3WindowDelay`, WX 0's pixel insertion, the
  `wx == position + 6` trigger, `started_after_line`, `wx_166_carry`, and
  the OAM latches while an object's fetch waits.
- **CGB**: `cgb_wx_glitch`, the FIFO saved for `cancel_window_start`, WX
  166 taken, and CGB-D's tile-select glitch with its Y kept at the tile's
  read.

They go behind a trait (`Pipeline`) with a DMG and a CGB implementation,
which share the fetcher's addresses, the FIFO, the mixer and the object
search. The DMG's is the one proved against dmg-sim; the CGB's has the
tests and the harnesses of old against new. The proved code then has no
branch on the model. Kani pays little for those branches (each harness
fixes the model), but Aeneas carries every one into Lean.

### 10.5 What is left out

- **The ghost**: holding the netlist's history (`Ghost`) in ceres helps
  only where ceres's pipeline works as the netlist's does. That changes
  what ceres does on writes in mode 3 ([mode3-writes.md](mode3-writes.md)),
  a decision of its own.
- **Speed**: the decision takes the proofs' cost over some speed, but not
  much. Ceres's benchmark is the A/V hash's run time
  (`ceres-test-runner/bench.sh`, since step 4); steps 2, 4, 5 and 7
  change the PPU's work in every dot or every CPU access, and are the ones
  to time. Step 2 went untimed: step 4's timing (10.7) takes it too, and
  found its cost in the `debug` build alone.
- **The gain**: none yet (10.7): after step 4 the glue's harnesses take
  2 % less of Kani's time and mode 3's bisimulation 1 % less. The steps
  that change the harnesses, from 5 on, are the ones to weigh it by.

### 10.6 Cheaper runs of the same harnesses

Measured once each, on 2026-12-18, in a separate worktree (kept as no
record): CBMC's statistics, a merged harness, a lower unwinding and two
solvers.

- **Covers**: each cover Kani satisfies is a solver call on the whole
  formula, and `kissat-unsat` starts each from nothing. In the two glue
  harnesses measured the covers took a large share of the solver's time,
  most of it in `glue_hblank_next_line`.
- **CaDiCaL**: incremental, so the covers after the first call cost
  little; on `glue_hblank_next_line` it was several times faster than
  `kissat-unsat`, with about twice the memory. Not yet tried on mode 3's
  hardest harnesses, where `verify/kani/README.md` records it slower.
- **One dot, two claims**: a harness that steps a dot once and checks both
  `netlist_mode3_dot_*`'s and `netlist_mode3_latches_*`'s claims took less
  time than the two apart, with no more memory.
- **The unwinding**: `unwind(11)` still proves `glue_hblank_next_line`, a
  smaller formula than `unwind(12)`'s. Each harness has its own least
  bound.
- **The noise**: a harness's solver time moves with its formula's layout,
  not only its size. After step 2, mode 3's harnesses against the
  netlist, whose code had not changed (only the struct they carry, with
  fewer fields), took much longer, and others shorter. A change's cost is
  read off the sum over many harnesses, or off one harness run alone
  before and after, not off one harness in a batch.

**Loops, and the plan for Kani's time (2026-12-22).** CBMC unrolls a loop
whose end it cannot tell to the harness's bound, the whole body in each
pass. Two loops over a `match` cost so: the state machine's
(`step_state_machine`), every state in each of 11 passes, and mode 3's
(`mode3`), every step in each. Both are straight code now, which keeps
what ceres does (`code_shaped_for_proofs`): a state leads on to at most
one other in a dot, which sleeps, so the state machine is two calls
(`run_state`), and a dot of mode 3 takes its steps in order, the pixel
counter's count (`count`) at most three times. An `assert!` states each
bound.

A first version took two counts for the most. The A/V hash, the test
runner and two of mode 3's harnesses passed on it; a test that ran the
loop and the new code on the same random states, and compared the states
they left and their calls of the PPU, found the third in seconds (after an
aborted fetch, whose count looks for no object). It is the check to make
of such a change: on the version kept, 13 million states, none different.

Seconds of one run each, before and after, beside one or two others (the
glue's harnesses with no event pending, see below; their "before" is
`results.tsv`'s but for `glue_hblank_ly`'s, on the last commit they passed
on):

| Harness | Before | After |
|---|---|---|
| `glue_hblank_ly` | 286 | 71 |
| `glue_vblank_ly` | 418 | 71 |
| `glue_scan_tail_153` | 751 | 181 |
| `netlist_mode3_dot_pixel` | 874 | 812 |
| `netlist_mode3_dot_wait` | 176 | 89 |

Alone on the machine the first two take 48 and 50. Mode 3 against the
netlist gains least: `netlist_mode3_dot_pixel`'s program is half as long
(291,048 steps of 584,405), but most of its time is one hard solver call.

A batch of both families, stopped before its end and so not recorded, adds
the seconds up over those that passed (`results.tsv`'s against the
batch's; the last row's code did not change, and shows the noise):

| Harnesses | Before | After |
|---|---|---|
| Mode 3 against the netlist, 55 | 18,965 | 13,861 |
| `ceres_mode3_length_*`, 4 | 1,796 | 527 |
| The glue's that passed, 16 | 2,206 | 553 |
| Others, 13 | 634 | 595 |

What is next, each measured on two or
three harnesses before step 8 takes it:

1. **Step 8's claims mended**, without the contract
   (`step_8_without_the_contract`): it was to spare the glue `dot`'s 1,000
   s and 5 GB a harness, and without the loop a harness takes 117 to 195
   s, about what the prototype's `ensures` took alone (209 s).
2. **A solver for each harness** in `kani.sh`: CaDiCaL proved
   `glue_hblank_ly` in 33 s where `kissat-unsat` took 96, and
   `glue_vblank_ly` in 40 s where it took 80 (both with the state
   machine's loop cut to four passes).
3. **One dot, two claims** and the covers in a harness of their own, on
   mode 3's harnesses.
4. **CaDiCaL on `netlist_bus_side`**, which takes 1,317 s and has 10 covers.

**2 to 4 measured (2026-12-22).** One run each, four at a time on the four
performance cores, in seconds; `netlist_bus_side`'s with Kissat is its
recorded run, alone:

| Harness | Kissat | CaDiCaL |
|---|---|---|
| `glue_machine_pixel` | 412 | 327 |
| `glue_machine_window` | 323 | 231 |
| `glue_machine_high` | 278 | 199 |
| `glue_scan_tail_153` | 251 | 262 |
| `glue_scan_machine` | 312 | 419 |
| `glue_hblank_next_line` | 78 | 26 |
| `netlist_bus_side` | 1,317 | 1,654 |

| One dot, two claims | The two apart | Merged |
|---|---|---|
| wait | 195 | 183 |
| attributes | 217 | 207 |
| fetch, as an object is pushed | 755 | 571 |

The scheduler simulated on the recorded times puts a full run at 98 minutes
once each harness's memory is known, 113 until then (117 harnesses have no
measured peak, and are taken to need 3.5 GiB or more). It leaves out how
runs slow each other down. CaDiCaL on `glue_machine_*` would take 3 minutes
off, on `glue_hblank_*` one more; the merged dots about 3, if they save the
6% the first two show, for a claim that Lean takes as two. So the solver
stays Kissat for every harness and the dots stay apart.

**The run of every harness (2026-12-22)**, with Kissat 4.0.5 and the lint
fixes: 212 harnesses in 92 minutes, then the CPU's 65, two at a time, in 37;
31,730 s of the harnesses' own time. The CPU's were first run three at a
time, which the cap killed: unmeasured, each was taken to need 3.5 GiB, and
the largest (`netlist_sm83_call_6`) takes 6.8. An unmeasured one now counts
as 7 GiB, and every harness's peak is recorded. The 77 faults took 55
minutes and are all caught; ten got no verdict side by side and gave theirs
run again alone.

**Step 8's Lean half (2026-12-22).** The translation is the sources' again,
and the proofs on it are mended up to the top theorem, whose statement and
hypotheses are the same. What it found and chose:

- **The loop's sleep is one total function**, `slept` (`Mode3.lean`), equal
  to the translated `Mode3Loop::sleep` (`sleep_eq`): the lemmas that read
  the loop's place from the pace read `slept`, with no hypothesis more.
- **Three claims of the glue said too little**, which Kani could not see and
  the Lean proofs did. `same` left out the pending writes that the loop now
  holds, so two loops it called the same could differ (`same_writes`).
  `dot_done` did not say that the PPU rests in the loop between two dots
  (`rests_in_loop`). `mode3_states` left out `State::Mode3`, where it rests.
  Each is stronger now, and the harnesses pass; the fault
  `mode3-dot-ends-the-tile-select-write` is caught by the first.
- **Two hypotheses are written by hand**, `KaniMode3Latches` and
  `KaniMode3LatchesStart` (`Mode3Latches.lean`), and still read the pace.
  They read `slept` now, as their harnesses do (`l.sleep()`,
  `background/bisim.rs`). The other hypotheses quote the translated claims,
  so the translation keeps them true to the harnesses; these two it does not.

**The glue takes pending events.** `glue_hblank_ly` and
`glue_scan_tail_153` failed on step 6's commit (`47e01a3a`): their PPU has
any `Mode3Events` pending, which the state machine's run takes and their
claims did not know. A CPU write can leave events pending outside mode 3
(an LCDC write that turns the window off always does), so the claims do
not assume there are none: they read mode 3 as its next run has it, the
events taken (`glue::mode3_of`), on both sides of the step.

`glue_machine_*`'s claim is out of date in two ways more, each the proof's
and not the PPU's (2026-12-22):

- **The loop's place.** Since step 7 the pace sleeps in `State::Mode3` and
  the loop's place is `Mode3`'s (`resume`, `wait`). `at_dot`,
  `unit_rest_from` and `latches_follow` still look for it in the pace, so
  the claim is false after every dot that does not end the line, and its
  start takes an object's fetch with no object. They read
  `Mode3Loop::sleep`, as the relation to the netlist does.
- **The stubs' writes.** Since step 6 a stubbed read leaves any
  `ReadOutputs`, so `apply_reads` writes any byte of OAM. A read writes OAM
  only beside a DMA from VRAM, which the claim leaves out: the stubs leave
  `out.oam` alone but there, and `hook_vram_read` and `hook_read_tile`
  check that the reads do.

Mended, with events pending, all 66 of the glue's harnesses pass
(2026-12-22) in 5,533 s where `results.tsv` had 22,268, the 11
`glue_machine_*` in 2,115 where it had 7,211. With mode 3's against the
netlist run again, all 277 are verified, in 26,663 s where a full run had
taken 50,815. Two planted faults came with it: a read that writes OAM
beside any DMA (`hook-vram-read-writes-oam`) and a dot of mode 3 that
drops the pending writes (`mode3-dot-drops-the-cpus-writes`). Dropped
outside mode 3 no harness sees them, and none should on a DMG: the
window's two act only on a window tile in flight, LCDC's early bits only
with an aborted fetch, and the abort is set in mode 3 alone.

`kani.sh times` adds up where the time goes, and `kani.sh log` ranks a
harness's loops by what is unrolled inside them, which is how mode 3's
was found.

**A second count only after a write (2026-12-23).** The netlist's pixel
counter counts twice in a dot of ceres's loop only after LCDC turns the
objects on, or aborts a fetch the dot before decided. The loop now knows
it (`Mode3Run::objects_turned_on`), so in every other dot the proofs skip
the second and third counts. The 17 costliest harnesses of mode 3 and the
glue, old and new at once on P cores: 8,106 s to 6,912 s, 15% less. After
a pixel or in the window's start it is 17 to 49%; in an object's fetch
from 11% more to 8% less, whose cost is the relation's. Ceres is as fast
(140.4 s against 140.9 s). The flag is set by LCDC's write itself: passed
with `Mode3Events`, which every dot takes, it cost ceres 2%.

A run's recorded seconds do not show such a change: this run's 149 changed
harnesses add up to as much as before (25,916 s against 25,731 s), as the
seconds depend on the core and on what runs beside. Time a change in
pairs, old and new at once on cores of one kind.

**The objects at one X (2026-12-23).** Nearly all of a dot of mode 3's cost
was one part of its relation: that the netlist's sprite store and ceres's
objects are as many at each X. Alone it took 540 s of an object's fetch
(`netlist_mode3_dot_fetch_pushed`), all else together 12. It counts both
sides at up to 21 Xs, before the dot and after. The dots' harnesses take one
X, any, instead (`relation::step_agrees_at`), and before the dot the Xs it
looks at: the netlist's pixel and the next. Lean makes it every X again:
where neither side has an object both count none (`objects_agree_iff`), so
the claim the line's proofs take, `Mode3Dot`, is a theorem now, from the
harnesses' `KaniMode3DotAt`. The 31 harnesses of the dots and the window
took 14,808 s, and take about 1,000. The case split
(`netlist_mode3_dot_split`) covers the pairs related near any X, which are
more than the related ones.

### 10.7 Step 4 in detail: mode 3's state in one struct

Step 4 moves state and nothing else: each dot does the same work on the
same values, from a new place. What it buys alone is small (the glue's
copy and comparison of the loop shrink to one struct's); it is what
steps 5 to 8 stand on, since a `Mode3` beside the PPU's other fields is
what the borrow checker can keep apart from them.

**What moves.** A struct `Mode3` becomes a field of `Ppu`, beside `pace`
and `core`, in two parts:

| Part | Fields | From |
|---|---|---|
| `Mode3::run`: what the loop runs and the mode 3 relation models | `bg`, `window`, the line's objects (`count`, `found`, `entries`), `fetching_object`, `object_fetch_aborted`, `object_just_decided` | `Pace` |
| | `fetcher` | `Display` |
| `Mode3::objects`: the object pipe, which the relation's hooks stub (`Reads`) | `obj_fetch`, `oam_fifo` | `Display` |

`Pace` keeps `state`, `wait` and `cfl`, and the scan's own of
`ObjectSearch`: its `index` and CGB-C's size change, which the scan
alone reads and the locks read (`locks.rs`). Two choices differ from
10.2's list, and are recorded here: the scan's index stays with the
state machine, whose loop it counts, and OAM's latches stay with OAM in
`PpuCore`, since three things share them (the CPU's reads open them, the
scan compares them, the object fetch reads through them) and none is
mode 3's alone.

**The loop's signature.** `mode3(m, pace, p, resume)`: the loop takes
`&mut Mode3` beside the pace and the hooks. The hooks that read or write
mode 3's state get the part they need (the tile read and the object
reads store into `m.run.fetcher` and `m.objects.obj_fetch`, the mixer
pops `m.objects.oam_fifo`), where they reach into `Display` now. The
state machine calls it with `&mut self.mode3`, `&mut self.pace` and
`&mut self.core`: `Ppu`'s fields apart, as `mode3(&mut self.core, &mut
self.pace, state)` already is, which Aeneas translates.

**What still writes it from outside.** Everything that does now, through
the new path, until step 5: the CPU's writes (`set_wx_just_changed`,
`set_window_enable_pending`, `lcdc_landed_early`,
`abort_object_fetch`, which moves the pace's `cfl` and `wait` too,
`cancel_window_start` and `note_window_disable`), the state machine at
the line's edges (line 0's states, `mode3_start`, `mode3_done`, the scan
filling the line's objects), and the WY unit (`wy_just_checked`). So the
glue's frame claims (`keeps`, `same_registers`, `latches_follow`,
`oam_locks_at`) stay as they are; they go with steps 5 to 8.

**The relation and the glue.** `Mode3Loop` holds the pace's three, a
`Mode3::run` and the registers; `loop_of` copies `Mode3::run` whole, and
`copy_pace`, `same` and `same_search` shrink to it and to the pace's
three. The relation's hooks write into the `Mode3::run` they are given,
not a fetcher of their own.

**Lean.** Translate again, then map the paths with a script, as step 2
did: `pace.bg`, `pace.window`, the line's objects and the loop's flags
to `mode3.run`, `core.d.fetcher` to `mode3.run.fetcher`, and
`core.d.obj_fetch` to `mode3.objects.obj_fetch`. That is about a fifth
of the proof files, nearly all in the mode 3 relation and the glue. What
the script does not settle is proved again by hand, the separable lemmas
by Haiku agents.

**Checks.** The tests, the A/V hash, and the speed: step 4 changes the
path of every field mode 3 touches in every dot, so the test runner's
release build is timed before and after (five runs each); the expected
change is none. The same runs at the commit before step 2 (e3c9a86a) time
step 2, which went untimed. Kani runs once, after the last commit: every
mode 3 harness against the netlist and every glue harness runs again,
since their programs change. The fault patches and the reach probe follow.

**Commits.** Two, each translated and with Lean building: first `Pace`'s
loop state into `Mode3::run` (`Pace` shrinks); then `Display`'s fetcher
and object pipe into `Mode3`, and Kani.

**As done (2026-12-20).** Done in 91d101d2 and 9369bb92, with four
choices that differ from the above:

- **The fetcher sits beside the run**, `Mode3 { run, fetcher }`, not in
  it. The tile's read and the object's push write it, and get it as
  `&mut Fetcher` beside `&Mode3Run`: the borrow checker then shows the
  hooks leave the rest of mode 3's state alone, as `mode3-hooks-keep-pace`
  says, and `Mode3Ppu::fetcher` goes. The relation's hooks write the
  fetcher they are given and keep no copy.
- **The object pipe stays in `Display`.** Only the hooks touch
  `obj_fetch` and `oam_fifo`; in `Mode3` they would be state the relation
  carries and stubs, for nothing the loop reads. They move when a later
  step needs them there.
- **The scan's index and CGB-C's size change are fields of `Pace`**
  (`scan_index`, `size_change`), and `ObjectSearch` keeps `count`, `found`
  and `entries`. The functions that read both the pace and the loop's
  state (`Ghost::after`, `object_ready`, `length::pending`) take
  `(pace, run)`.
- **The relation's field is `Mode3Loop::mode3`**, not `run`: Aeneas
  names a field and a method alike, and `Mode3Loop::run` is the method.

**The speed.** The A/V hash's runs (`avhash`, release, 8 jobs, every
test ROM) on an idle machine, interleaved, in seconds:

| Commit | What | Runs | Median |
|---|---|---|---|
| e3c9a86a | before step 2 | 5 | 153.4 |
| 0814bc6a, 64e47764 | step 2's first two commits | 3 each | 148.9, 148.5 |
| 8ca1fa36 | step 2's third: the locks read from the state | 3 | 203.8 |
| 9a7bb7b2 | after step 3 | 5 | 201.8 |
| 9369bb92 | after step 4 | 5 | 195.4 |
| ff1f4442 | `trace_unit` returning while the trace is off | 2 | 139.0 |

Step 4 costs nothing (3 % less), nor does step 3. Step 2's third commit
cost a third more, all of it in the `debug` feature, which the test
runner builds with and the frontends take only with `debugger`: there
`trace_unit` runs every half dot and reads the locks three times, which
the state now gives through `locks`, where it read three flags, before
`record` looks whether the trace is on. With that check first, ceres is
7 % faster than before step 2; the maintainer took it (2026-12-20), and
`set_trace` takes the locks the trace starts from (ff1f4442).

**Kani.** All 277 harnesses after step 4: 150 ran again and 127 were
kept, the most memory 7.1 GiB. The glue's harnesses took 22,268 s of
Kani's time where they took 22,680 (2 % less), mode 3's bisimulation
22,741 s where it took 22,859 (1 % less): moving the state alone makes
the proofs barely cheaper. The 74 faults are all
caught (twelve rebased onto the moved fields), and the reach probe, its
patch moved likewise, gives every ROM's row as before.

In Lean, `loop_of`'s proofs that peeled its binds one by one go through
two lemmas instead (`loop_of_parts`, `copy_mode3_parts` in
`GlueDot.lean`), so the next change to the loop's state changes those
two.

### 10.8 A witness for each verdict

Planned (2026-12-21), after step 8's contract tests (10.3): the runs of
part 10 go more and more to agents, and a verdict's only witness now is
`results.tsv`'s row, which `kani.sh` writes but a hand could too, and
`knowledge.sh check` would take. A check is worth it only if it is
faster than reading the logs by hand (the maintainer's measure):

- **The log kept**: `kani.sh` keeps each run's Kani log, compressed,
  under the worktree's `target/`, named by its hash, and the row records
  the hash.
- **`kani.sh audit`**: each verified row's log is there and its verdict
  line is the row's; a row from before has no log and is listed as
  unwitnessed, not refused. It takes seconds, where one row read by hand
  is an 8,000-line log. The logs are this machine's, so `knowledge.sh
  check`, which runs anywhere, does not call it: it is run after an
  agent's work.

Left out as slower than reading: Kissat's proofs of unsatisfiability
checked by a verified checker (`cake_lpr`), which takes about the
solver's time again, and a sample of an agent's runs run again. What a
run measures and what it means for the design stay read by hand. Done
already: `run`, `rerun` and `faults` refuse a solver outside Kani's and
`kissat-unsat`, so a stand-in that only measures formulas cannot record
a pass.

### 10.9 Milestones, and what is due at them

Decided (the maintainer, 2026-12-21), to build after step 8's contract
tests; generalizes 10.3's faults and covers at milestones.

- **A fault's result holds while its harness's program and its patch are
  unchanged**, as a verdict holds while its program is: `kani.sh faults`
  keys a fault's row by the two hashes and runs only the stale ones;
  `faults --due` lists them. *Done* (2026-12-22); before, any change of the
  sources staled them all. The stale ones run side by side too, each in a
  worktree of its own: 61 faults took 29 minutes, where the 16 before them,
  one at a time, had taken about 25.
- **A change to a harness's claim runs its faults at once**: its `_from`
  and `_agrees` functions, its stubs, its assumptions, its unwinding (the
  verification code: `glue/`, the `relation` and `bisim` modules, the
  `proofs` modules, the hook stubs). That is how a harness gets weaker,
  which is what the faults catch. `changed.sh` runs those, and reports
  the rest as due at the next milestone. The covers, once 10.3's
  mechanism exists, the same way.
- **A milestone** is a commit from which the harnesses' strength is
  relied on: one that marks a step or a part done in this plan (its
  status row, a step of 10.3: a `status` in `verify/knowledge/plan.toml`,
  which the check reads) or changes what `what-remains.md` says is
  proved; one that records verdicts the documents or the top theorem
  cite (a `chore(verify)` record, a figure of the faults or the
  harnesses); and the branch leaving `hdl` (a merge into `main`, a
  push). `knowledge.sh check` refuses the first two while faults are
  due; the third is run by hand.
- **Between two milestones**, any number of commits, each passing the
  checks of each change (`changed.sh`, the test runner, the A/V hash),
  but no more than one night's run due: the stale harnesses' and the
  due faults' times, as `kani.sh` estimates them from their last runs,
  past 8 hours call for a milestone next, which `changed.sh` says. The
  glue's harnesses waiting for step 8 do not count. A change
  of what ceres does ends the stretch, so that its effect is checked
  alone. The 8 hours are the maintainer's choice (2026-12-21), not
  measured: a night's run is where it started, to be changed when a
  milestone's runs or findings say otherwise. (A week since the last
  milestone as a reminder was dropped the same day: nothing would check
  it, `rules_reviewed`.) What a late finding costs
  is a bisection: log2 of the commits in runs of one fault.

## Order

Done: 1, 2.2 to 2.4, 3, 5, and part 6's illegal opcodes and
entry. What is left, in order:

| Step | What | New Kani | Size | Frees |
|---|---|---|---|---|
| 0 | the exclusions that held everywhere (1b) | no | small | done: before it the theorem said nothing past the first mode 3 |
| 1 | `mapping-vram-access` recorded (3) | no | small | done |
| 2 | `hLocks`, `regs`, `freeN` (6b) | no | small to medium | done: a theorem of the DMG's own registers |
| 3 | the design note for mode 3's relation (2.5 with 7) | no | small | written: `mode3-writes.md` |
| 4 | the timing register writes (2.5) | yes, and a rerun | large | 64 ROMs |
| 5 | STOP (6) | yes | medium, after its design | 27 ROMs |
| 6 | the rest of the CPU's driver: the blocks' half of `next-access-from-reads`, a halted CPU that stays (6) | perhaps | medium | |
| 7 | the CPU on OAM in the scan, line 0 and beside the DMA; the DMA in the scan (`what-remains.md`, 2 and 3) | not known | medium | 15 ROMs |
| 8 | the pixels (7) | yes | large | M2 |
| 9 | the APU (8) | yes | the largest | M3 |
| 10 | mode 3 owns its state (10); under way: its steps 1 to 7 done, 8 next, which the glue's proofs wait for | a rerun of the glue | large | the glue's solver time |

Step 5 depends on none of the others and can come before 3, or beside 4.
The APU's first step (its edge-by-edge functions) can start any time too.
Part 4 (the timing once) and the small cases of part 9 fill in between.
Part 10 depends on none of the others.

Sizes are judgements from the work done so far, not measurements.

## Decisions to take

1. **`KReg` now** (taken, done): the theorem gets weaker on paper and true
   to the machine.
2. **The starting point** (taken): power-on, from the boot ROM's third
   instruction (1c).
3. **M1 before pixels** (recommended): 2.5 is M1's, so mode 3's register
   writes are built before the pixels, from one design for both.
4. **STOP:** prove, or keep as a named difference. The illegal opcodes are
   proved.
5. **STOP or the register writes first:** STOP is smaller and apart from mode
   3; the registers free more ROMs.
6. **Code shaped for the proofs** (taken, `code_shaped_for_proofs` in
   [decisions.md](decisions.md)): ceres's code may change to make a proof
   cheaper, as long as its speed is not degraded much (10).
