# The rest of the whole-DMG proof, a design

*Explanation: the design of the rest of the whole-DMG proof, part by part.*

How to get from `dmg_agrees_cpu_map` (`lean/Sketch/DmgTop.lean`) to a claim
about the whole DMG. `what-remains.md` lists what is missing; this orders it
and says how each part would be done. Each part says what is done.

## Status

<!-- @generated plan.status: from verify/knowledge/plan.toml, by cargo run -p ceres-knowledge -- plan -->
| Part | State |
|---|---|
| [1a](#1a-register-writes-are-dropped-not-excused) `KReg` | done ([`DmgCpu.lean`](../lean/Sketch/DmgCpu.lean)); now names LCDC's bit 2 with the LCD on, and WX parked past 165 |
| [1b](#1b-how-far-real-programs-get-measured) reach test | done ([`verify/probe`](../verify/probe), kept since 2026-12-17; `knowledge.sh check` refuses a figure its record no longer gives): 979<!-- @figure reach.free --> of 1,085<!-- @figure reach.roms --> ROMs (87%) meet no known difference, once three exclusions that held nearly everywhere were fixed |
| [1c](#1c-the-starting-states-checked-in-rust-not-stated-in-lean) starting states | done in Rust ([`power_on.rs`](../ceres-core/src/power_on.rs)): every relation holds at the boot ROM's third instruction; not stated in Lean |
| [2.2](#22-lcdcs-bits-0-3-4-and-6-lean-only-expected) LCDC's bits 0, 3, 4, 6; SCY; palettes | done ([`DmgRegs.lean`](../lean/Sketch/DmgRegs.lean)) |
| [2.3](#23-anything-with-the-lcd-off-lean-and-a-small-rust-change) LCD-off writes | done ([`DmgRegsOff.lean`](../lean/Sketch/DmgRegsOff.lean)) |
| [2.4](#24-measure-the-netlists-side) netlist's latches | done ([`render_regs.rs`](../ceres-netlist/tests/render_regs.rs)) |
| [2.5](#25-the-rest-by-phase-new-claims) registers, timing | under way (designed in [`mode3-writes.md`](mode3-writes.md), 2026-12-17, approved): the objects' enable first; taken outside mode 3 and in it, but for a set near an object (`KObj`) and a clear in a fetch the netlist ends too late (`KLand`); the window's three taken outside mode 3, and in it WX with the window clear of the move, and WX and WY where nothing reads them (`KWin`); the lockstep run of both machines done, the 64 ROMs agree |
| [3](#3-vram-into-the-line-and-the-memory-block-gone) VRAM, the memory block | done |
| [4](#4-the-line-timing-once) timing once | not started: assessed, little gain |
| [5](#5-the-joypad-and-the-serial-port) joypad, serial | done in the top theorem (`hJoySerial` is gone); the buttons held are a known difference |
| [6](#6-the-cpus-remaining-cases) CPU cases | under way: illegal opcodes, a request raised again in an entry, and both halves of `next-access-from-reads` done; STOP and a halted CPU that does not stay left |
| [6b](#6b-the-theorems-parameters) the theorem's parameters | under way: `lineRegN`, `lineRegC` and `freeAt` done, `bytesC` left |
| [7](#7-the-pixels-designed-with-25-built-after-it) pixels | not started; the pipeline Kani takes has no fetch address yet |
| [8](#8-the-apu) APU | not started |
| [10](#10-cheaper-proofs) cheaper proofs | under way (designed 2026-12-19): mode 3 owns its state, done (steps 1 to 8, 2026-12-19 to 2026-12-22: [`cheaper-proofs.md`](cheaper-proofs.md)); left: the glue and the bus side, measured first, and a witness for Kani's verdicts ([10.1](proof-plan.md#101-a-witness-for-each-verdict)) |
<!-- @end plan.status -->

The Kani claims behind this: 319<!-- @figure kb.kani.verified --> of
319<!-- @figure kb.kani.harnesses --> harnesses verified, planted faults
95<!-- @figure kb.kani.caught --> of 95<!-- @figure kb.kani.faults --> caught.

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

*The guard.* 55 ROMs meet it, all of them ROMs that `KReg` takes out already,
so it costs no ROM of its own. Since 2026-12-24 the object bit's row is
`KObj`'s, and the guard has 16<!-- @figure reach.case.guard --> ROMs. A ROM can
be in several rows:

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
942 ROMs, not 951.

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
942 ROMs by the probe (979<!-- @figure reach.free --> on 2026-12-24, 2.5). Not
shown in Lean: that the blocks' other known differences (timer, LCD timing, bus
side, CPU) are false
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
`Sketch/DmgScx.lean`: SCX's latch changes by the strobe alone (`edge_latch`), the
line's M-cycle leaves it at the register, the LCD on or off, with a DMA or not
(`netSVF_ready`), each dot's inputs fit the guards (`ready_fits`,
`going_fits`) and a dot that fits is a known difference only by the lead-in at
WX 0, the eighth restart or WY matching (`mode3_not_kdot`, `start_not_kdot`).
Still hypotheses there, not shown: that ceres's loop holds the register's SCX
as an M-cycle starts in mode 3 (each dot sets it, `loopStep_mixer`, but the
step across the M-cycle's dots is not written out), that no CPU write's
strobe rises with the dot clock's start at 167 (`strobe_misses_start`,
measured 0 by the probe), the CPU writing no WX in mode 3 with the window on.
The top theorem's `Agree` carries `Ready` since 2026-12-25 (below).

*The registers from line to line (2026-12-24).* A ready start asks that the
netlist's latches of the registers are ceres's (`start_fits`). The argument on
SCX's latch now takes WY's and WX's too (`edge_latch`, `netSVF_ready`), and
`HeldRegs.step` (`Sketch/DmgLatchRegs.lean`) keeps the three from M-cycle to
M-cycle: a write of WY or WX that the line does not take is `KReg`'s, which the
top theorem leaves out already. The window's WY match too, on both sides: the
netlist's from one edge of any pipeline (`wy_edge_agrees`) on the line's timing
(`netSVF_wy`, `Sketch/DmgWy.lean`), ceres's in each claim of the glue
(`glue::wy::wy_follows`), which the line's relation carries.

*The top theorem carries them (2026-12-25).* `LineHeld` (`Sketch/DmgHeld.lean`)
is what the line holds between M-cycles: the three latches, the WY match, WX
where the LCD off takes it, and ceres's mixer at the line's SCX where mode 3
may start. An M-cycle keeps it but where its access is `KReg`'s
(`LineHeld.step`), and the access the latches are ready for is the one the
probe finds, so `probe_is_next` enters the proof. The M-cycle in which mode 3
starts begins before it, at `161`, so what holds there gives the start's guard
(`ksvf_smaller`, `Sketch/DmgStart.lean`). The top theorem's known difference at
a start is then `StartLeft`, two cases then: the window at WX 0 beside an object
at X 0 to 7, and a write of WX or WY in the start's very dot (2.5 adds a third,
the window off in a frame that has matched WY). It takes one premise
more, that the first state holds `LineHeld`, which 1c checks: at power-on the
LCD is off, and `LineHeld.lcd_off` says what is left to ask.

The probe counts a start as `StartLeft` has it since then. A write of WX or WY in
the start's dot: 3 ROMs, each one that `KReg` takes out too; the window at WX 0
beside such an object: none. The starts with the registers not alike that it
counted before come in no ROM without a write `KReg` drops, as `LineHeld` has it.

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

**Done in Rust** (2026-12-15): `ceres-core/src/power_on.rs` runs `NetChip` from
the power-on and a new ceres DMG from its own, both through the boot ROM, and
asks every relation of `dmg_agrees_cpu_map`'s premise (the APU's aside), what
the line holds (`LineHeld`), OAM's and VRAM's bytes whole, at the composition's
instant: the CPU's of the core as a fetch's H ends, the blocks' as D ends after
it. They all hold at the fetch of the boot ROM's third instruction (0004).
Before it they do not:

- `LD SP,FFFE` and `XOR A` set SP, A and F, which the two power on with
  apart (the netlist's core FFFF and F0, ceres's 0). The boot ROM writes
  each before it reads it, so no program sees them.
- At the first fetch the core is still leaving its power-on halt.

The netlist's start is the chip's power-on with six things as ceres has
them, where the model's are a choice of dmg-sim's or unknown:

| What | Netlist | Start |
|---|---|---|
| `NetTimer::enable_race_counts` | set | clear, as the DMG ceres follows (fact `timer-enable-race`) |
| FF46 | 00 (dmg-sim's cells start at 0) | FF, ceres's (fact `power-on-state`) |
| OBP0 and OBP1 | 00 (the same) | FF, ceres's (fact `power-on-state`) |
| OAM's bytes | FF (the same) | 00, ceres's (fact `power-on-state`) |
| the serial port's half clock | unknown until SC is written | 0, ceres's |
| VRAM's bytes | the testbench's pattern | 00, ceres's; the boot ROM clears VRAM |

Until 2026-12-25 the test left out part of the line's relation with the LCD off
(`RLcd`'s `.off`): the scan and the pipeline as the reset holds them, the PPU's
registers alike, and ceres's WY match. Asking for them found OBP0 and OBP1
apart, FF in ceres and 00 in the model. No boot ROM writes them and the netlist
does not say what they hold, so the start takes ceres's. Each new check fails
on a planted fault.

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

What is left is LCDC's bit 2 with the LCD on (`KReg`), bit 5, WY and WX in mode
3 (`KWin`, but WX with the window clear of the move, and WX and WY where nothing
reads them), and bit 1 in mode 3 near an object (`KObj`, `KLand`): 2.3 took them
with the LCD off, and 2.5 the rest of the window's and of bit 1.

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
phase's relation survives them (`rlcd_off_with`) where WX stays as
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

1. The object enable (LCDC bit 1) in mode 3: 41 ROMs changed it there, the
   most of any of these, and it touches the sprite fetch and not the window.
2. The window's three (LCDC bit 5, WY, WX), one at a time, as SCX was. The
   window's start is the hardest part of the relation.
3. The object size (bit 2): 2 ROMs in mode 3, 1 in the scan.

Keep `KReg` for each until its claim is in.

**The objects' enable outside mode 3: done** (2026-12-24), in Lean alone. The
line's relation reads the bit only where ceres's PPU is in mode 3
(`m3State`), so elsewhere `rm_with` carries it as it does the palettes. A
change in mode 3 is a known difference of the line's own step (`KObj`, in
`KS`): the machines take the write there too, and the step is claimed only
where they agree, so Lean checks what is left out, where `KReg` only names a
write both sides drop. `KObj` looks at mode 3 where the M-cycle before the
write starts and where it ends, for ceres lands the write up to two dots
before that end. `rest_not_kObj` shows it false in HBlank and VBlank.
By the probe, `KReg` now takes out 8<!-- @figure reach.case.kreg --> ROMs (70
before) and `KObj` 41 as it then was, all of the latter as
their only case; three ROMs come free, those of the 44 that write the bit
only outside mode 3.

**WX outside mode 3: done** (2026-12-25), in Lean alone. Outside mode 3 the
line's relation reads WX and LCDC's window bit of ceres's PPU in one place, the
line held ready for mode 3 (`ended_ready`: WX not 166, and at most 165 with the
window on, `offOk`), so a write that leaves it so keeps the relation in every
other phase (`rm_rest`, `Sketch/DmgRegsRest.lean`), and both machines take it.
`KReg` keeps the writes `offOk` refuses, and a change in mode 3 is a known
difference of the line's step (`KWin`), which `KReg` named before.
`rest_not_kWin` shows it false in HBlank and VBlank.

**WY and the window's bit outside mode 3: done** (2026-12-25). The two sides
check WY against the line at different dots, so a write between them parts the
matches for up to an M-cycle, and the line's relation no longer reads them.
What agrees is each M-cycle's end, measured first: on a visible line the match
is then the one it began with, or the line's own with the registers as the
M-cycle held them. The netlist's half is `netSVF_wy` (`latchedN`,
`Sketch/DmgWy.lean`). Ceres's is `glue::wy::wy_follows`, the match an M-cycle
began with followed through its four dots, which each claim of the glue keeps,
and one more claim (`glue_wy_next_begins`) starts the next M-cycle
(`follow_svf`, `Sketch/DmgWyCeres.lean`). `LineHeld` holds both between
M-cycles, and that a line in mode 3 with the window on, WY its line, has
matched.

A write that clears bit 5 after WY has matched leaves both sides with the
window off and the match held as mode 3 starts, and the start's guard takes the
window off only with no match (`start_fits`). That is a third case of
`StartLeft`, narrower than before, when `KReg` took out the write itself.
Widening the guard belongs with the window's three in mode 3. By the probe
16<!-- @figure reach.case.win_near_m3 --> ROMs meet `KWin`.

**WX in mode 3, the window clear of the move: done** (2026-12-25). Where the
window has not started and ceres's position is short of the new WX or past it,
the pair stays related (`clear_of_wx`, `KaniWxMoved`), with a phase for a window
both sides are past (`WindowPhase::Passed`), and the netlist's latch a dot
behind ceres's WX. In Lean the PPU's WX moves with the loop's
(`Sketch/DmgWxMoved.lean`), and `KWin` names a write of WX in mode 3 only where
`ClearWx` fails. The design and what is left are in
[`mode3-writes.md`](mode3-writes.md).

**WX and WY in mode 3 where nothing reads them: done** (2026-12-25). No ROM held
by a write of WY makes its match in mode 3: they write it matched already, or with
the window off. Then neither side reads WY, nor WX with the window unable to
start, so the line takes them (`WinTaken`): WX by the claims above, whose
`clear_of_wx` now takes any move there, and WY in Lean alone (`m3f_wy`).

**In mode 3 with no object at hand: done** (2026-12-24). The two pipelines
read the bit only where one side is fetching an object, or holds one from
the netlist's pixel counter to ceres's position (`clear_of_objects`).
Elsewhere a related pair stays related with the bit turned, which one new
Kani claim shows (`netlist_mode3_objects_turned`), and the line takes the
write (`loopAfter`, `rm_regW`). `KObj` now names a write whose M-cycle ends
with an object at hand; `clear_not_kObj` shows it false at any other end in
mode 3. Fourteen ROMs come free by the probe, and `KObj` took out 27 as it
then was, each by it alone: they write the bit at an object, mostly to clear
it in the fetch ([`mode3-writes.md`](mode3-writes.md)).

**Cleared in an object's fetch: done** (2026-12-24). Ceres aborts its fetch
as the write lands, up to two dots before the M-cycle's end, and the
netlist's runs on: the relation's ghost follows it to its end, and Lean
lands the write between two of the M-cycle's dots (`Sketch/DmgLand.lean`).
`KLand` names a fetch that ends too late to follow, by the window's start or
the line's end, and `KObj` what is left: a set near an object, mostly.
Kani's claims of mode 3's dots hold with the two sides apart, and one more
covers ceres's whole PPU as the write lands
([`mode3-writes.md`](mode3-writes.md)). Nineteen ROMs come free by the probe,
and the two take out 8<!-- @figure reach.case.obj_m3 -->, each alone: four
clear the bit in a fetch, two set it near an object, two do both.

Separately, the glue takes WX above 165 only with the window off
(`LAST_WX`). Programs park the window with such values; taking WX 167 to 255
as a window that never starts widens the predicate and needs the glue's
claims run again. Measure how often it happens first.

The design is `mode3-writes.md` (2026-12-17): `KReg` and mode 3's guard
fall together, and the objects' enable alone frees 44 of the 64 ROMs.

**Design it with part 7's fetches, then build it first.** Both change mode
3's relation, and the harnesses over it: `ppu::display::background`'s 86
(1.2 hours of solver time) and the glue's 66 (2.2 hours, `results.tsv` on
2026-12-23). One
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
   - 3a. **Done:** `NetLine` has `vram : Nat → U8` (7fcdcb93), and
     `VramCopy m n` (the bank the first and the 8192 bytes alike). The dots
     keep VRAM by their types since 2026-12-23 (`ppu-keeps-vram`): ceres holds
     it beside the PPU, which takes it as `&Vram`. It was a hypothesis until
     then.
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
     `Sketch/DmgVramScan.lean` with the scan's; `rm_withVrams`, the
     relation survives a VRAM change on ceres's side and the line's).
     The write is a state change before the M-cycle on both sides
     (ceres writes at its start), so `s_steps` is untouched. Mode 3's writes:
     `vram_write_m3`, none lands on either side.
   - 3e. **Done:** `Sketch/DmgVramAcc.lean` (`netSV`/`cerSV`, `sv_steps`),
     the top theorem takes the line's VRAM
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
glue harnesses, 2.2 hours of solver time (`verify/kani/results.tsv` on
2026-12-23). Done
once, for VRAM's locks. That the dots keep VRAM needs no claim: ceres's types
say it (`ppu-keeps-vram`).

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
`dmg_blocks_steps`. The `joyN` slot is empty (`noJoy`,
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

- `next-access-from-reads`, the blocks' half: done, of any state of the
  netlist's and in Lean alone (`Sketch/DmgProbe.lean`). The next access's
  address is on the bus from the third dot on, the strobe low, and render's
  pipeline does not take it there (`edge_quiet`, `Ceres/Bisim/EdgeQuiet.lean`),
  so the line gives the same byte and ends mode 3 in the same of the first
  three dots (`netSVF_ahead`); the M-cycle blocks' reads and IF as H ends do
  not depend on the last (`perN_last`, `Ceres/Bisim/LastEdge.lean`). So the bus
  gives the CPU the same whatever it does next (`bus_ahead`), and the probe
  finds the access both CPUs make (`probe_is_next`). The top theorem's proof
  uses it since 2026-12-25: the netlist's
  latches are held from one M-cycle to the next only if the address the bus
  ends on is the next access's. Left is saying it in the theorem's statement.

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

## 10. Cheaper proofs

Mode 3 owns its state, and the state machine and mode 3's loop are straight
code: the eight steps are done, and [cheaper-proofs.md](cheaper-proofs.md)
is their record, with what each was measured to give. Ceres may change to
make a proof cheaper (`code_shaped_for_proofs`,
[decisions.md](decisions.md)).

What is left:

- **The CPU's harnesses**: in the one measured (`netlist_sm83_jr_3`,
  2026-12-23) 107 s of 124 go to unrolling the program, before any solver.
- **The glue's claims themselves** (`glue_scan_machine`, `glue_machine_*`),
  now that their covers are apart.
- **The line's position kept once**, not in the state machine and in mode 3
  both: only once what it would save is measured.
- **A witness for each verdict** (10.1), and what is left of the milestones
  (10.2).

A run's recorded seconds (`results.tsv`) do not show what a change gives:
they depend on the core and on what runs beside. Time it in pairs, old and
new at once, on cores of one kind.

### 10.1 A witness for each verdict

Planned (2026-12-21), after step 8, which is done: the runs of part 10
go more and more to agents, and a verdict's only witness now is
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

### 10.2 Milestones, and what is due at them

Decided (the maintainer, 2026-12-21), to build after step 8. It
generalizes the faults and covers at milestones of
[cheaper-proofs.md](cheaper-proofs.md), section 3.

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
  which is what the faults catch. `kani.sh faults NAME` runs one, `checks.sh
  go --with faults` those due, and `go` alone says that some are, for the
  next milestone. The covers the same
  way, once they can be left out of a run (cheaper-proofs.md, section 3).
- **A milestone** is a commit from which the harnesses' strength is
  relied on: one that marks a step or a part done in this plan (its
  status row, a step of part 10: a `status` in `verify/knowledge/plan.toml`,
  which the check reads) or changes what `what-remains.md` says is
  proved; one that records verdicts the documents or the top theorem
  cite (a `chore(verify)` record, a figure of the faults or the
  harnesses); and the branch leaving `hdl` (a merge into `main`, a
  push). `knowledge.sh check` refuses the first two while faults are
  due; the third is run by hand.
- **Between two milestones**, any number of commits, each passing the
  checks of each change (`verify/checks/checks.sh`),
  but no more than one night's run due: the stale harnesses' and the
  due faults' times, as `kani.sh` estimates them from their last runs,
  past 8 hours call for a milestone next. The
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
| 6 | the rest of the CPU's driver: `next-access-from-reads` in the top theorem's statement, a halted CPU that stays (6) | perhaps | medium | |
| 7 | the CPU on OAM in the scan, line 0 and beside the DMA; the DMA in the scan (`what-remains.md`, 2 and 3) | not known | medium | 15 ROMs |
| 8 | the pixels (7) | yes | large | M2 |
| 9 | the APU (8) | yes | the largest | M3 |
| 10 | the proofs made cheaper (10): mode 3 owns its state, done; the glue and the bus side next, measured first | a rerun of what changes | medium | Kani's time |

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
