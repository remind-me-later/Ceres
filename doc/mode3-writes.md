# Mode 3's register writes, a design

*Explanation: a design note on mode 3's register writes in the proof. It also
holds records of measurements, to be moved out.*

Part 2.5 of `proof-plan.md`, designed with part 7 (the pixels), which change
the same relation. Written 2026-12-17, for approval: nothing here is built.
The figures are the reach probe's record (`verify/probe/reach.tsv`) on that
day.

## What it frees

Two known differences stand for these writes, and they fall together:

- `KReg` (`Sketch/DmgCpu.lean`): a write of LCDC's bits 1, 2 or 5, WY or WX
  with the LCD on reaches no block on either side (both drop it), and WX
  parked past 165 with the LCD off.
- `DotK` (`Ceres/Bisim/Mode3.lean`), mode 3's guard: a dot whose inputs
  `relation::quiet` turns away, among them an edge where the netlist's LCDC
  object or window bit is not ceres's, or a strobe on WX with the window on
  (until the relation took them: `writes_wx`).

70 ROMs meet `KReg` and 55 the guard, all 55 among the 70: a write in mode 3
meets both. 64 ROMs meet no other known difference, so taking the writes
frees 64 (to 1,006 of 1,085), and taking either alone frees 9 or none. By the
register a ROM writes, taken one at a time:

| Register | ROMs freed |
|---|---|
| LCDC bit 1, the objects' enable | 44 |
| LCDC bit 2, their size | 2 |
| WY | 1 |
| WX | 8 |
| LCDC bit 5, the window's enable | 6 |
| WX parked past 165 | 3 |

So the objects' enable comes first. Of its 44 ROMs, 30 change the bit in mode
3 only, 11 in mode 3 and outside it, 3 outside it only; 39 are gambatte's
`sprites`.

## Where each side takes a write

The CPU's write of FF40 at an M-cycle whose access is at `h` (D, `h = 0 mod
8`; its phases A to H at `h - 3` to `h + 4`):

- **Ceres** lands it in two steps (`cpu_bus::write`'s `DmgLcdc`): every bit
  at B, 2 half dots before the access (`h - 2`, `mapping-lcdc-write`); a dot
  before that (`h - 4`), the fetcher's bits, and a clear of the objects' bit
  if an object's fetch is under way or the position is 0 (not on the MGB).
  `Ppu::write_lcdc` aborts an object fetch under way when the bit goes from
  set to clear (`abort_object_fetch_on_obj_disable`). Step 2 found the early
  step: without it the cosim parts from both machines. Mode 3's loop reads
  the bit in three steps (`display/mode3.rs`): whether the next object starts
  a fetch (`NextObject`), whether an object at X 0 holds the pixels
  (`OutputPixel`), and the window's start at WX 0 (`WindowCheck`). Outside
  mode 3 nothing of the line's timing reads it; the pixel mixer does.
- **The netlist** latches it as E starts (`h + 1`), three half dots after
  ceres's second step and five after its first
  (`mapping-render-registers`). Its pipeline reads the latch from its
  inputs (`EdgeInputs::lcdc`). Its scan reads bit 2, not bit 1.
- **The line** dropped it on both sides with the LCD on (`netRegW`,
  `cerRegW`, `Sketch/DmgRegsRest.lean`): that was `KReg`.
- **Mode 3's relation** asks of each edge that the netlist's bit be the
  loop's (`quiet`), so a dot that carries the change is the guard's.

SCX is the one register mode 3's relation takes across a write, and it is the
pattern: ceres's mixer takes it a dot before the netlist's latch
(`mapping-scx-write`), the dot's input carries the mixer's SCX (as `mixer_scx`
in `step_agrees`), `writes` ties the data bus to it while SCX's address is
strobed, and `reachable` keeps the compares the netlist still has to make
with the value ceres compared with.

## The question first: do the two agree?

Ceres takes the bit three half dots before the netlist, and decides on an
object two dots before the netlist does: it stops as its position plus 8
reaches the object's X, the netlist's pixel counter (6 ahead) two dots later
(`relation/mod.rs`). A write that lands between the two decisions could have
the two sides decide apart. Ceres passes every gambatte ROM on the DMG,
`sprites` included, and the netlist is the chip; but those ROMs judge what
the screen shows, and the top theorem speaks of what the CPU sees (the
`m3stat` ROMs read STAT, so mode 3's length is in it). Nothing has compared
the two machines with these writes: the mode 3 cosim walks lines with SCX
alone, and the probe reads ceres alone.

So the first step measures, before any relation is written:

1. **A lockstep run of the two machines** (a Rust test, no Kani, no change to
   ceres; `ceres-core/src/lockstep.rs`): from the start `power_on.rs`
   relates, both run the boot ROM and then a test ROM; every access the CPU
   makes must be the same on both, its address, byte and direction, and its
   time, keeping the gap the first access has; the first difference is
   reported with the accesses before it. It runs on the 64 ROMs above, which
   meet no other known
   difference, so a difference there is one of these writes, or a hole the
   proofs have not seen. Kept, it also checks the whole machine on every ROM
   the probe counts free.
2. **The cosim with a write in the line** (`background/cosim.rs`): LCDC's
   bit 1 changed at each half dot of mode 3, against an object at each X, on
   each side at its own landing. Where the outcome is the same it shows the
   clauses the relation needs; where not, the dot that parts them.

If the two agree, the relation is built as below. If they part, the
difference is between ceres and the netlist: which one the hardware follows
is a fact to find (`facts.toml`), and what to do (change ceres, or name a
known difference) is the user's decision.

**Step 1's result** (2026-12-17): the 64 agree, and so does one ROM the
probe counts free (`mooneye … timer/div_write`): every access and its time,
through the boot ROM and the 300 frames after it, 5,266,800 M-cycles each.
So the writes these ROMs make (44 of them the objects' enable) change nothing
the CPU sees on either machine where they land apart, or they land alike: the
relation is built as below, and step 2 shows which. The run catches a ceres
that never fetches an object (it parts at the STAT read of
`10spritesPrLine_10xposA7_m3stat_1`) and a NOP one M-cycle long (every ROM
parts at its first NOP, 4 T-cycles late). It is blind to what only the screen
shows: forcing the objects' enable on in ceres parts nothing in two `sprites`
ROMs that judge the screen, so the pixels stay part 7's.

The run also compares each line's end of mode 3 (ceres's `Mode3End` against
the netlist's mode 0), which the CPU sees only where a read falls on its dot.
On 26 gambatte `late_disable`/`late_enable` sprite ROMs and three free ones, 30
frames each, every end agrees (about 52,000 lines a ROM). Those ROMs clear the
enable in an object's fetch: with ceres's abort taken out they part at a STAT
read.

**A parting that was the run's own.** On
`age-test-roms/halt/halt-m0-interrupt-dmgC-cgbBCE`, which the probe counts
free, the run first parted on line 11: the mode 0 interrupt rises in HALT's
fetch (its phase H, ceres's T-cycle 2, on both), and both take the HALT bug,
reading the next opcode twice. Ceres reads it once more in the first of those
M-cycles, the HALT's own read, whose time it drops (`Sm83::halt`), and the run
took that read for one of the netlist's. It now merges a ceres access timed
in the M-cycle of the one before, as `sm83::cosim`'s bus does. On the netlist
alone, a request raised at any edge from the HALT's fetch up to the C after it
gives the HALT bug, and from that D on the core halts for an M-cycle and
wakes (a poke of IF between edges, not a source's rise). The evidence for
`sm83-requests-at-e` (open) raises the lines at E only.

**Two differences the ends found.** Two things in the run hid them. A
sprite at X 167 ends mode 3 twice on each side, and the run paired a line's
ends in order. Ceres ends it for the interrupt as the pixel counter meets the
sprite, then for STAT (`mode3.rs`), once per such sprite. The netlist's
mode 0 pulses within an edge, then rises (`sprite-at-167-mode-0-pulse`). The
run now takes a line's ends together. It compares the first, the pulse or the
early end, apart from the last, where mode 0 stays. The last ends agree on
every ROM run. The early ones are all the netlist's a dot late: 188 lines on
the 14 gambatte DMG ROMs with sprites at X 167, and 25,044 on ROMs made for
it. Those put a sprite at X 167 on each line, set SCX 0 to 7, and HALT for
the mode 0 interrupt each line, for 30 frames. At SCX 1 and 5 the dot
crosses an M-cycle, and ceres wakes an M-cycle before the netlist, on
line 1. `hdl/probes/sprite_x167_wake.asm` is those eight in one ROM, SCX one
more each frame and the sprites at X 166 from the ninth, in the lockstep
run's calibration (`verify/lockstep/calibration.tsv`). With the sprites at
X 166 all eight agree. Gambatte's ROMs have SCX 0, where both sides' request
falls in the same M-cycle. Since 2026-12-18 ceres's DMG takes that end as the
next dot starts (`Display::object_mode3_end`): every early end agrees, and
the probe ROM agrees at every SCX, its A/V hash and test runner unchanged.
No proof covers the early end: the line timing's input leaves the pulse out
(`timing/bisim.rs`), and the probe does not count a sprite at X 167.

The other is the OAM DMA that HALT pauses, in
`mooneye-test-suite/madness/mgb_oam_dma_halt_sprites`. The probe counts it
free. Halted while the DMA copies entry 0's tile byte (1A), the scan
compares OAM's latches on every line, as the fact
`oam-scan-during-halted-dma` has it on both sides. Line 143 shows its
`9F A7` entry, a sprite at X 167, and that sprite's fetch reloads the
latches. Ceres's take FF, the byte the DMA copied last (`oam_read_fetch`,
with no next byte while the DMA is paused). The netlist's take 1A, the byte
the paused DMA holds for its write. From the next frame the netlist's scan
finds ten sprites (Y 1A) on lines 10 to 17, ceres's none: mode 3 ends 63
dots apart there. The CPU, halted for good, sees nothing. The proofs leave a
halted DMA out (`dma-one-run-per-m-cycle`), and the probe has no case for
it. Since 2026-12-18 ceres's DMG takes the byte the paused copy holds
(`dma_byte_after`): every line's ends agree for 30 frames, as on Gambatte's
four ROMs that halt in an OAM DMA, and the screen shows the netlist's
sprite, its pixels at x 19 to 24, y 10 to 15. The MGB's photo has its stray
sprite at x 83 to 88, y 42 to 47, so the test stays ignored. The A/V hash is
unchanged.

**Step 2, so far** (`background/cosim.rs`, `objects_enable_written_in_mode3`,
ignored: a measurement): the enable written each way at each dot of mode 3,
against objects at 31 X (one, two alike, two adjacent) and each SCX: 256,218
lines. With ceres's two-step landing, the line of
`sprite_late_disable_spx18_1` (X 24, cleared at its dot 27) ends as both
machines end it. 2,151 lines still part, by a dot or more: mid-line, setting
the enable a dot or two after ceres's decision (496; the netlist's pixel
counter skips a count) and clearing it at a second adjacent object (768); and
objects at X 0 to 7 (485) and 160 to 167 (402). None is yet seen on the whole
machines, and the landing was wrong once: each needs a whole-machine case
before it counts as a difference.

**Step 2 on the whole machines** (2026-12-18,
`hdl/probes/obj_en_mode3.asm`, the lockstep run at 115 frames): 18 bands
of the cosim's objects, the write an M-cycle later on each line of a band,
each SCX and each way, from ceres's dot 79 of the line to 299. The CPU's
accesses agree (the ROM reads nothing of the PPU's); of 64,077 lines' ends
paired, 135 are apart. Each line is the cosim's case at its dot 88 before
ceres's line clock at the write, and on the 15,951 lines compared (those
not in or after a run-on line, below) the cosim's verdict is the whole
machines' on all but 6: the 58 lines the netlist ends a dot early, the 32
and 7 at one half dot, and the 2 at 22 and 16 half dots. The 6 are objects
at X 0 to 2 with the enable set, where the cosim has the netlist 14 to 32
half dots late and the machines 2 early or agree: the cosim's own, in the
lead-in.

The lockstep run showed one more until the fixes below (a run-on of
`NetChip`'s and the model's, not dmg-sim's), which the cosim stops short of: the
enable cleared in the fetch of an object at X 166 or 167, once the pixel
counter has passed 167 (mode 0's pulse, `sprite-at-167-mode-0-pulse`).
The fetch stops, `NetChip`'s counter runs on to 255 and round, and its
mode 3 ends only as the counter meets 167 again, some 85 dots into the
next line (33 lines, and 3 line 0s after line 143). Ceres ends the line as
the fetch stops. Each such line comes after one at one half dot, where both
comparers pair the pulse as the end: 36 of those 39 lines. Of the other 3,
one is line 143, whose next is VBlank's (no end compared), and two set the
enable at an object at X 166.

**Against dmg-sim** (2026-12-18): the ROM built with `-D START=8` and
`-D START=80` (frames 8 to 10, 80 to 82) ran on dmg-sim from
`build/fastboot.bin` for 0.09 s with the phase probe, and `NetChip` from
the same boot ROM. Mode 3's fall, in half dots from LY's change, is the
same on both on every line but the 26 the run-on touches (13 that run
on, with no fall, and the 13 they run into) and the line of frame 10 at 22
half dots, where dmg-sim's is ceres's. Against ceres's ends
(less a constant 9 half dots, which 832 of the 858 lines have), dmg-sim's
are:

- a dot early on 11 lines: the lockstep run's -2 lines of these frames,
  set and cleared, objects at X 0 to 160;
- a dot late on 15 lines, the enable cleared at an object at X 166 or 167:
  dmg-sim does not run on, and ends mode 3 a dot after ceres.

So the run-on is `NetChip`'s, and the readable model's (`make check`
against these recordings departs first in mode 3 and the pixel counter at
frame 80's line 125, the first such write, and at frame 10's line 71),
not dmg-sim's. Both are races at the pixel clock: `find-runts.sh` on the
model finds pulses at `render.dot`, `clkpipe` and `segu`, which clock the
pixel counter, 1 ns at the shortest in frames 8 to 10 and of no width (a
delta cycle) in frames 80 to 82, as the write changes the objects' match
within a dot. The check also finds the model's SEBA a phase apart from
dmg-sim's on every line with an object at X 167, with no write.

**Following dmg-sim** (2026-12-18). Three gates of dmg-sim, with their
delays, settle it; the model (`rtl/render.vhd`), `NetChip`'s render and
`NetPipeline` (`render_edge.rs`) now have them:

- VYBO, the dot clock's gate, takes the counter at 167 (XANO) as well as
  the match: as the match falls at 167, mode 3's stop rises a gate later,
  and the gap between them, a pulse of no width at the dot clock, was the
  run-on. dmg-sim's NOR has no gap.
- SEBA, the object fetch's last flip-flop, is reset as mode 3 falls, as
  TOBU and VONU are.
- SACU, the pipe clock, falls 2 ns after its input and swallows a shorter
  low pulse. At the counter's carry from 15 to 16, its low half wraps a
  tco before the high half counts, and an object at 16 drops the match
  for that time: dmg-sim's SEGU dips for 4.3 ns, which reaches the fine
  count (PECU) and not the pixel counter. The model's 1 ns dip did both.
  `NetChip` takes LCDC 3 ns after the edge, as the model's latch does,
  which the 2 ns fall needs.

`make check` on the two recordings now finds 32,237 differences (906,061
before), none in mode 3, the pixel counter or the fetches: OAM's address
in mode 3 on 47 lines of frames 8 to 10, and the object fetch's data on 13
lines of frames 80 to 82. `NetChip`'s mode 3 falls where dmg-sim's does on
all 1,258 lines.

Ceres follows (`mode3.rs`, `catch_up`; `objects-enable-written-in-a-dot`):
its loop counts twice in a dot where the netlist's pixel counter does, in
the dot after an object it passed with the objects off, with the enable
now on, and in the dot after a fetch it decided, aborted by the write's
late landing (`Mode3Run::lcdc_landed_early` tells the early one from the
late). The cosim disagrees on 310 lines of 256,218 (2,151 before), the
lockstep run on 60 of 64,077 last ends and 2 of 1,353 early ones (135
before), all by half a dot. In both, what is left is the enable written at
an object at X 166 or 167, where the write itself ends mode 3: the
netlist's end falls on the half dot of the write's latch, and ceres's ends
only on a dot's first half dot (306 of the cosim's lines). The cosim's
other 4 set the enable at objects at X 15 and 16 at SCX 0 and 7, where the
carry's dip moves the fine count; the whole machines have shown none of
them.

## The relation for the objects' enable

**With no object at hand: done** (2026-12-24). A native run of the relation
over a line with the bit written at each dot (window off) showed where the
two sides part: only with an object at hand, a set 0 to 2 dots after ceres's
decision or a clear from the decision until its fetch is over. Elsewhere
neither pipeline reads the bit, so the write needs no input of the dot's:

- **The relation holds whichever way the bit is** (`relation::related`). The
  sprite store agrees with ceres's objects with the objects off too, from
  ceres's position on (`compared_from`): what lies behind it is passed, by
  ceres a dot after and by the netlist two dots later.
- **`clear_of_objects`** says no object is at hand: ceres fetches none, the
  netlist's pixels stand where its own do, and neither side holds one from
  the netlist's pixel counter to ceres's position. A line with objects at X 0
  to 7 is taken past its lead-in only, and not with the window armed; so is
  the window once it has drawn past WX: their clauses read the bit.
- **The claim** (`turning_objects_agrees`,
  `netlist_mode3_objects_turned`): a related pair clear of objects stays
  related, the bit turned. The netlist's latch takes the write with the next
  dot's first edge, so between the two the last inputs' bit may be the old
  one, only while no object is at hand. The planted fault
  `objects-turned-beside-one` leaves out an object the netlist still holds.
- **Ceres** notes the objects turned on (`Mode3Run::turn_objects_on`) only
  where it matters, an object just passed: elsewhere the flag changed
  nothing, and the write now leaves the loop as it is but for the bit.
- **Lean**: the line takes the write after its M-cycle's dots
  (`loopAfter`, `rm_regW`), and `KObj` names one with an object at hand
  at the M-cycle's end (`Clear` fails). Ceres lands it up to two dots before
  that end: `objects_turned_with_none_at_hand` runs both and finds the same
  loop and the same netlist at every dot after, on 216 lines, each way.

**What it changed in ceres** (2026-12-24, `netlist_over_sameboy_in_aborted_fetch`):
fitting the abort natively showed two departures from the netlist, which the
maintainer chose to follow. A second object at the same X was not marked as
fetched, as in SameBoy, so a clear did not abort it; and OAM's latches took an
object as it waited for its tile, though the netlist's fetch never started.

**A clear in an object's fetch: done** (2026-12-24). It aborts ceres's
(`object_fetch_aborted`), while the netlist's sprite fetch runs on by itself
as its pixels go on.

- **The ghost** follows the two sides apart: `lag`, the dots until the
  netlist's latch has the write (3 where ceres landed it before the M-cycle's
  third dot, 2 before its last), and `runs_on`, the netlist's sprite fetch
  past the abort. `related` takes an aborted fetch as long as they last.
- **The bound** (`abort_ok`): the netlist is done with the fetch before
  ceres's loop, a pixel a dot, reaches the window's start or the line's end;
  and on a line with the window on, no object was at X 0 to 7.
- **The claims**: the write lands between two dots and the pair is related
  still (`clearing_agrees`, `netlist_mode3_fetch_aborted`), every dot claim
  holds with the two apart, and ceres's whole PPU is after the landing what
  its loop is (`clear_lands`, `glue_clear_lands`). Four planted faults
  (`aborted-fetch-*`, `clear-aborts-no-fetch`).
- **Lean**: the write lands within the M-cycle, before the third dot or the
  last (`DmgLand.lean`). From there to the M-cycle's end the CPU's register
  still has the old bit in the netlist, so the line is related to it with the
  bit cleared (`seenBy`), which none of its dots reads
  (`netDDotR_reg`). `KLand` names a landing the bound leaves out.
- **Left out by `KLand`** too: a clear landed with the rest at position 0,
  where ceres's bus may have landed it early and kept the fetch off
  (`fifo_position() == 0`), so its loop is not the one that aborts it.

**A set near an object: next** (`KObj`). The dot or two in which one side has
decided on the object with the old bit and the other has not, and ceres's
second count in a dot as the objects turn on (`objects_turned_on`).

Measured with a temporary test (2026-12-24, not kept): the bit set at each
dot of eight lines with one to three objects, each SCX, the window off, and
the dots after it in which the pair is not `related` as it now stands, by
the nearest object's X less 8 and less ceres's position:

| X | Dots apart | Lines |
|---|---|---|
| -2 | the write's own | 72 |
| -1, just passed | 3 to 8, or to the line's end or the next object (12) | 80 |
| 0 | the write's and the next | 96 |
| 1 | the one after the write's | 72 |
| any other to 6 | none | 592 |

So X -2, 0 and 1 are the netlist's latch trailing ceres's write, which `lag`
already counts for a clear. At X -1 both sides count twice
(`objects-enable-written-in-a-dot`), and are apart the longer the earlier
the fetcher is in its tile. On 2 of those 80 the line ended a dot apart, both
with the write as a tile ends and another object 2 or 6 past the first: these
need a clause that leaves them out, unless ceres is changed to follow the
netlist there.

## The window's three: where the two part

Measured first, as the objects' enable was (2026-12-25): the cosim
`window_written_in_mode3` writes each of the three at the dots of mode 3 where
a CPU can, on lines of 14 WX, each SCX, with no object, one at X 20 or two at 60
and 61, and compares how the line ends on ceres's loop and on the netlist's
pipeline.

**The CPU reaches one dot of four.** Lines start on an M-cycle, so an access in
mode 3 always falls before a dot of the loop that is a multiple of four from
its first. Walked at every dot, three in four of the partings away from WX 0
are of writes no program makes.

**They part on 377 of 259,879 lines:**

| Where | Lines | With no object |
|---|---|---|
| WX 0, before the write or after it | 283 | 100 |
| WY's match made as WX's pixel comes, or the dot after | 52 | 0 |
| WX moved once the window has started, to a pixel still to come or from 8 | 34 | 0 |
| The bit set again as the line ends, WX 165 | 8 | 2 |

The ends are one dot apart on 125 of them, and up to eight on the others. On 18
more, with WX 166 and WY's match made at the line's last pixel, the ends are
alike and the netlist alone starts the window: only the pixels can tell.

**The whole machines part there too.** Two ROMs make such writes from the CPU
(`hdl/probes/win_mode3.asm`, 18 bands of lines, and `win_match_mode3.asm`, a
line a frame), run in lockstep: on the bands, the 83 lines the cosim has apart
are the 83 the machines have apart, by as many half dots, and none else; of the
19 frames, the 17 it has apart are, and its two controls are not. So the cosim's
landings are the machines', and what it finds alike is.

**Ceres stays as it is.** No console test tells which side is right
(`window-written-in-mode3`), and the netlist's answer hangs on when a register's
latch opens against the pixel clock, where the one case with screenshots has
ceres right (`window-start-wx-written-every-line`): what
`netlist_over_sameboy_untested` leaves to a console.

**So the relation takes the rest**, and `KWin` names what is left, narrower than
today, where it names every one of these writes in mode 3: a write with WX 0 on
either side of it, a match made within two dots of WX's pixel, WX moved with an
object still to come and the window started, and the bit set again at the
line's end.

### The relation, in three steps

What today's relation makes of the lines that agree, walked with the cosim's
writes on them (2026-12-25, a temporary change, not kept): at each dot from the
write to the line's end, whether the pair is `related` as it now stands.

| The write | Lines |
|---|---|
| Related at every dot after it | 113,699 |
| Leaves the window on with WX behind the pixels | 71,654 |
| Turns the bit off, the window not started | 6,811 |
| Moves WX inside the window | 42,857 |
| Turns the bit off, the window started | 8,481 |
| Moves WX in the dots of the window's start | 7,992 |
| Any other, most of them at WX 0 | 7,990 |

1. **The window away from the pixels** (the first two rows, 71 % of the lines
   written), WX first, as built below. LCDC's bit set and WY's match made come
   after it, each with its own landing. The third row is not of them, as this
   list first had it: with the bit off and WY matched the DMG still inserts a
   blank pixel where the window's WX comes (`Mode3Run::fetcher_glitches`), and
   the netlist's match (PYCO, NUNU) still rises. It goes with a line that
   starts so (`start_fits`), a step of its own.
2. **Inside the window** (the next two): WX moved, where it matches again as a
   tile starts or never, and the bit cleared, which the netlist takes at once
   and ceres as the next tile's fetch starts.
3. **The start's own dots, and WX 0**, as far as they pay: what is left stays
   in `KWin`.

Each step narrows `KWin` by itself, and the probe counts the ROMs it frees.

### WX moved, the window clear of it

- **A phase more** (`WindowPhase::Passed`): the window on, WY matched, and both
  sides past WX. It does not start on the line, the netlist's match being an
  equality, and both draw the background as with the bit off.
- **The latch trails.** Ceres has the new WX as the M-cycle ends, and the
  netlist's latch takes it with the next dot's first edge. Between the two
  `related` lets the latch hold the old one while the window waits
  (`window_agrees`), and the dot must bring ceres's (`window_holds`), as with
  SCX. Two things it asks, each found by a claim that failed without it: the
  netlist's pixel counter is not at the old WX, whose match is up by then, and
  no aborted fetch runs on.
- **The strobe meets the byte before.** The bus changes its address and data a
  few nanoseconds after the strobe rises, so a strobe that finds WX's address
  already there opens the latch on that edge's byte. The guard asks that it be
  0xFF, which no pixel matches and the bus holds between two accesses
  (`writes_wx`, `busAt`); with any byte the aborted fetches' claims failed.
- **Not in the loop's first dot**: there the guard takes no strobe of WX with
  the window on, in its edges or the one before (`start_holds`).
  `StartOpen` leaves such a write out already.
- **`clear_of_wx`**: the window waits, and ceres's position is short of the new
  WX or four past it. Two past is enough where the M-cycle ends, but ceres
  lands the write up to two dots before, and would have been at the new WX
  then.
- **The claims**: a related pair clear of the move stays related
  (`moving_wx_agrees`, `netlist_mode3_wx_moved`); the dot that brings the write
  is any other dot's (`netlist_mode3_armed_pixel` and the rest); and a dot
  between ceres's landing and the M-cycle's end goes alike with either WX
  (`netlist_mode3_wx_unread`). Each has a planted fault, and so do the two
  guards.
- **Lean**: the line takes the write after its M-cycle's dots (`loopW`,
  `rm_regW`), and `KWin` names one the window is not clear of (`ClearWx`
  fails).

### The writes nothing reads

What the ROMs held by WY do (2026-12-25, the probe with each write's state
printed): none makes the match in mode 3. `window_y_trigger` and
`window_y_trigger_wx_offscreen` write WY after it matched in the frame, and
gbmicrotest's `temp` writes WY and WX with the window off. `KWin` named them
because it asked only whether the register changed.

- **WX, the window unable to start** (bit 5 clear, or WY not matched): both
  sides leave it unread, so `clear_of_wx` takes any move up to WX 165, and the
  two Kani claims of a move cover it. With bit 5 clear and WY matched the DMG
  reads WX for its blank pixel, but such a pair is not `related` yet.
- **WY, with bit 5 clear or its match made**: ceres's loop holds the match and
  not WY, and the netlist's latch of the match (REJO) holds for the frame. So
  the line stays related whatever WY is (`m3f_wy`, in Lean alone), and no
  match is missed (`HitHeld`). `UnreadWy` is the condition.
- **Still named**: WY written with the window on and not matched, whether or not
  the new one matches. That is the landing of the match, with the bit's.

`fairylake` is the one ROM that makes the match in mode 3: it sets bit 5 on
WY's line with ceres at pixel 105 and WX 7, far past it.

**The objects' size** comes after, with an addendum here: the scan reads it as
well. WX parked past 165 is the glue's `LAST_WX`: taking WX 167 to 255 as a window
that never starts widens its predicate and reruns its claims.

## With the pixels (part 7)

The pixels need the fetches' addresses, which `NetPipeline` does not have:
LCDC's bits 3 and 4, SCY, the window's line, and the mixing's palettes and
priority. Part 2.5 should not build them. It should give mode 3's dot one
input for every register the loop reads as the dot runs (SCX, LCDC, WY, WX
now; SCY, the palettes, LCDC's bits 0, 3, 4 and 6 with part 7), each with
its landing on both sides, so that part 7 adds fields to it and not a new
pattern.

## Left from the guard's work

`69541c8d` left these in `Sketch/DmgScx.lean`:

- that ceres's loop holds the register's SCX as an M-cycle starts in mode 3
  (`loopStep_mixer` across the M-cycle's dots): the per-dot input above makes
  it a lemma about every register, so it is done with step 4 below;
- that the top theorem's `Agree` carries `Ready` from power-on: the lockstep
  run's start is `power_on.rs`'s, where `Ready` can be checked as the other
  relations are;
- `strobe_misses_start`, measured 0 by the probe: kept as it is.

## The cost

- **The lockstep run** (step 1): the netlist runs the boot ROM too, about
  330 s a ROM on one thread at 300 frames; 16 jobs on this machine do about
  4 times one thread's work. The 64 took 86 minutes, all the free ROMs would
  take about 21 hours (`ceres-core/src/lockstep.rs`, "What it costs").
- **Kani**: changing mode 3's relation reruns `ppu::display::background`'s 87
  harnesses (1.2 hours of solver time) and the glue's 66 (2.2 hours), with new
  dot harnesses for the write (`results.tsv`, on 2026-12-23).
- **Lean**: `Ceres/Bisim/Mode3.lean` and `Mode3Fed.lean`, a lemma file as
  `DmgScx.lean`, `DmgRegsOff.lean`'s writes, `KReg`.
- **Ceres**: the loop reads the enable through its hooks; its second count
  in a dot (`catch_up`, 2026-12-18, above) is a new flag in the pace
  (`object_just_decided`), which the relation leaves free while it pins
  `object_fetch_aborted`, the only flag it acts with.
- **Assumptions**: a measured mapping of the bit's landing on each side, as
  `mapping-scx-write` is (from step 1's and step 2's runs). No open one is
  foreseen; one would be the user's to approve.

## Steps

1. The lockstep run (above), on the 64 ROMs (done: they agree), then on all
   of them (some 21 hours, in parts).
2. The cosim with LCDC's bit 1 written in the line.
3. The relation's new clauses and dot harnesses, in Rust; their planted
   faults; the reruns.
4. Lean: the per-dot input, the line's write, `KReg` and the guard. **Outside
   mode 3: done**, **in mode 3 with no object at hand: done** and **a clear
   in an object's fetch: done** (all 2026-12-24): `KReg` no longer names bit
   1, `KObj` names a set near an object and `KLand` a fetch that ends too
   late, which steps 3 and 4 are to retire.
5. The probe run again: the figures should gain the 44.
6. The window's three, the size and WX parked, each designed here first. **The
   window's three outside mode 3: done** (2026-12-25): WX in Lean alone, WY and
   bit 5 with WY's match followed through each M-cycle
   (`glue::wy::wy_follows`). In mode 3, measured and designed the same day:
   **WX moved with the window clear of it: done** (2026-12-25), and so are **WX
   and WY where nothing reads them**; LCDC's bit set and WY's match made with WX
   behind come next.
