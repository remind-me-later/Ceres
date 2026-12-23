# Cheaper proofs: mode 3 owns its state

*Explanation: the record of the proof plan's part 10, how ceres's mode 3 was
reshaped so that its proofs cost less: the design, its steps, and what each
was measured to give.*

Done 2026-12-19 to 2026-12-22, and added to since. It rests on the decision
that ceres's code may change to make the proofs cheaper
(`code_shaped_for_proofs`, [decisions.md](decisions.md)). What is still to do
is in [the plan's part 10](proof-plan.md). These sections were the plan's
10.1 to 10.7: a commit's "10.3" before 2026-12-23 is section 3 here.

When it was designed, most of Kani's solver time went to two families of
harnesses, about evenly: the glue (`ppu::display::glue`), which holds the
PPU's state machine to the loop that mode 3's proofs run, and mode 3's
relation to the netlist (`ppu::display::background::bisim`). The design is
about the glue.

## 1. What the glue pays for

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

## 2. The design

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

## 3. Steps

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
   alone leaving `Display`; [section
   7](cheaper-proofs.md#7-step-4-in-detail-mode-3s-state-in-one-struct) says
   what was done and why.
5. *Done.* **Events for the CPU's writes:** the seven writes of [section
   1](cheaper-proofs.md#1-what-the-glue-pays-for) become events that `dot`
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
   planted faults are caught (a milestone, [the plan's
   10.2](proof-plan.md#102-milestones-and-what-is-due-at-them)). The cheaper
   runs were tried ([section
   6](cheaper-proofs.md#6-cheaper-runs-of-the-same-harnesses)), and what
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
  harnesses, with and without their covers (section 6 saw them take a large
  share of two glue harnesses' time, and no more was measured).
- **Section 6's cheaper runs go into step 8**, whose harnesses are rewritten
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
  would save little (section 6). The claims stay what they are, the step's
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
for them (`hook-vram-read-writes-scx`, `hook-read-tile-writes-scy`) make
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

## 4. The CGB: what folds into one path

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

## 5. What is left out

- **The ghost**: holding the netlist's history (`Ghost`) in ceres helps
  only where ceres's pipeline works as the netlist's does. That changes
  what ceres does on writes in mode 3 ([mode3-writes.md](mode3-writes.md)),
  a decision of its own.
- **Speed**: the decision takes the proofs' cost over some speed, but not
  much. Ceres's benchmark is the A/V hash's run time
  (`ceres-test-runner/bench.sh`, since step 4); steps 2, 4, 5 and 7
  change the PPU's work in every dot or every CPU access, and are the ones
  to time. Step 2 went untimed: step 4's timing (section 7) takes it too, and
  found its cost in the `debug` build alone.
- **The gain**: none yet (section 7): after step 4 the glue's harnesses take
  2 % less of Kani's time and mode 3's bisimulation 1 % less. The steps
  that change the harnesses, from 5 on, are the ones to weigh it by.

## 6. Cheaper runs of the same harnesses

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

**The covers apart from the step (2026-12-23).** CBMC decides each cover by
a call of the solver on the harness's whole formula, the step's included,
though most covers look only at the state before it. In seconds, one run
each on a performance core:

| Harness | All | Its covers | Its claim |
|---|---|---|---|
| `netlist_bus_side` | 757 | 595 | 157 |
| `glue_machine_pixel` | 263 | 82 | 135 |
| `glue_hblank_ly` | 59 | 30 | 17 |
| `glue_line153_compare` | 74 | 38 | 20 |
| `glue_scan_tail_153` | 190 | 39 | 135 |
| `glue_scan_machine` | 190 | 18 | 162 |

Without the step the bus side's ten take under a second together, and
HBlank's eight states nine. So the glue's families and the bus side have
harnesses of covers alone (`glue_*_covers`, `netlist_bus_side_covers`), from
the same function that builds the start of the step's harnesses. What a step
leaves (the line drawn, an object fetched) is still shown beside it, once or
twice, not in all 11 `glue_machine_*`, which run one step with one set of
stubs. Mode 3's latches and the CPU stay as they are: their covers take 2 to 5
seconds.

Comparing HRAM at one byte, any, as mode 3's objects are at one X, made
`netlist_bus_side`'s claim slower: 456 s against 157.

**The CPU's OAM write in Lean (2026-12-23).** That a write to OAM keeps the
glue's states was two harnesses' (`glue_oam_write_keeps_*`, 581 s, and 7.2
GB each, with VRAM at power-on to fit). It is a theorem now: the write
changes OAM alone (`OamWrite.lean`'s `write_same`), and the states do not read
it. The mistake planted for the two harnesses (the write flips LCDC's object
size) breaks that theorem instead, tried once on 2026-12-23. The CPU's OAM
read went the same way (`glue_oam_read_keeps`): it changes OAM's latches
alone, and its planted mistake breaks `OamRead.lean`. That the glue's states
read none of these memories is said once, in `MemFrame.lean`.

**OAM's own functions (2026-12-23).** That the write changes OAM alone took
some 250 lines of Lean at first, down through the OAM bug's helpers and their
loops, as each took the whole PPU by `&mut self`. They are `Oam`'s functions
now, and take the model and the search's row by value (`Search`,
`ppu/oam_bug.rs`): Aeneas gives them an OAM and takes one back, so the
theorem is the PPU's entry point alone, a dozen lines. A bound kept behind a
constructor would not help so: Kani takes any bits for a field, and Lean sees
the plain field. What helps is what a type cannot say or reach.

**The core's clocks kept running (2026-12-23).** The CPU's proofs are symbolic
execution, not solving: 107 s of `netlist_sm83_jr_3`'s 124, for 35 evaluations
of the core in three M-cycles. The M-cycle passes over the phases whose clocks
repeat (`repeats_clocks`), but only while the clocks run, which CBMC could not
tell: every proof let the core halt. Of the instructions' and the interrupt
entry's, only HALT's does now. For the others each phase asserts that the core
keeps its clocks running, and Lean takes such a run for one that may halt
(`MayHalt.lean`). Timed in pairs: that harness 103 s to 69,
`netlist_sm83_nop_jp_hl_di_ei`, of one M-cycle, the same 50. The adder's,
shifter's and incrementer's loops as arithmetic on whole bytes would take 13 s
more off the first, but `ceres-netlist` would no longer show the chip's gates
bit by bit: not done.

**The board's memories of one byte (2026-12-23).** The bus side's proofs take
a board that answers every read with one byte, any (`uniform_board`), and held
it in two memories of 8 KiB, work RAM and the cartridge's: 19 million clauses
of `netlist_bus_side`, which are 330 thousand with memories of one byte that
every address reads and writes, as the ROM already was. Alone, the claim went
from 463 s to 4. What an M-cycle writes shows at every address then, which the
claim holds with. The netlist's own memories are as large as before, and
mirror only if made smaller.

**Kissat's setting (2026-12-23): left as it is.** On the 19 million clauses
Kissat's default took 209 s where its setting for unsatisfiable formulas
(`kissat-unsat`) took 458. On eight of the slowest proofs left, both run at
once on each formula, they come out even: 940 s with the default and 954 with
`kissat-unsat` in all, the default ahead on three and behind on five. The
default is faster on `glue_machine_high` (87 s against 140),
`glue_machine_wait` and `ceres_mode3_length_off`, slower on `netlist_scan_dma`
(123 against 88) and `glue_scan_machine` (281 against 236). The better one of
each would save a tenth, by one run each: not worth a choice per proof.

**Whether the CPU is halted, in one enum (2026-12-23).** The CPU kept two flags,
halted and just halted, of which the second counted only with the first. They
are one enum now (`Halted`: no, its first step to come, past it), so the state
that means nothing cannot be written. The HALT bug and the opcode read ahead
stay fields of their own: over the test ROMs a halted CPU has each with and
without the other. This is for reading, not for speed: ceres takes 0.4 % longer
in 20 pairs of runs, which is within their spread.

**VRAM beside the PPU (2026-12-23).** That ceres's PPU writes no VRAM was
measured by a unit test and a hypothesis of the top theorem. The machine holds
VRAM itself now, and the PPU's dots take it as `&Vram`, so the compiler shows
it: the hypothesis is gone, and with it the 217 lines of Lean that showed that
the line's relation reads no VRAM inside the PPU. Two planted faults that had
the PPU write VRAM no longer compile; two others took their places
(`hook-read-tile-writes-scy`, `machine-reads-vram`). Ceres's speed: the
default build takes 4.6 % longer on Blargg's ROMs (20 pairs of runs) and about
5 % more cycles on Mealybug's. That is where the compiler places the code, not
the reference: with blocks aligned to 32 bytes in both versions it is 3 to 4 %
slower, to 16 bytes 2 to 3 % faster, and the old version alone moves 6 %
between the two.

## 7. Step 4 in detail: mode 3's state in one struct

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
section 2's list, and are recorded here: the scan's index stays with the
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
