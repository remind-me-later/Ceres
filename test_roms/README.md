# Draft test ROMs

Drafts of test ROMs for the failures that comparing Ceres with the readable
model of the DMG (`hdl/`) and with Mealybug Tearoom's screenshots turned up
(see [hdl/results.md](../hdl/results.md)). They are written in RGBDS (1.0 is
tested), one failure to a ROM, each small enough to read in a sitting, with
the schedule of the writes counted in M-cycles by the macros of
[common.inc](common.inc), which refuse to assemble a write that would land
late.

These are drafts: no ROM here has a screenshot of a real DMG yet. What each
one expects comes from the netlist (the model follows it, and where Mealybug's
screenshots of the real DMG can be compared, it agrees with them), or, for
`sprite_bit_planes`, from the hardware's definition of a tile. Before a ROM
becomes a test of Ceres it needs a capture from a DMG, which replaces
"expected" below.

## Building and running

```bash
make                 # all the ROMs, with rgbasm, rgblink and rgbfix
../hdl/compare-ceres.sh test_roms/win_off_during_tile_fetch.gb 0.12
```

The ROMs clear and load all the VRAM they use, so the fastboot of `hdl/` (the
default of `compare-ceres.sh`) does. The picture of each is steady after the
first frames; `compare-ceres.sh` compares the pictures of ceres and of the
model frame by frame. Mealybug's ROMs, and these, are tests of a picture, not
of a register, so nothing in them reports a result: a test in
`ceres-test-runner/tests` takes the screenshot after a few frames and
compares it (see `mealybug_tests.rs`).

## The ROMs

| ROM | Failure it catches | Today: model vs ceres | Before the fix |
| --- | --- | :---: | :---: |
| [sprite_bit_planes](sprite_bit_planes.asm) | The readable model took the two bit planes of a sprite's pixels the wrong way round (fixed in `43ae47da`) | same | model: 192 pixels |
| [win_off_during_tile_fetch](win_off_during_tile_fetch.asm) | The window turned off while the fetcher is in a tile that began in it: ceres chose the map and the row when the fetch began (fixed in `9429e718`) | 90 pixels | ceres: 900 pixels |
| [win_enabled_after_wx_match](win_enabled_after_wx_match.asm) | The window enabled a moment after WX matched: ceres, like SameBoy, stepped the LCD column back (fixed in `9429e718`) | same | ceres: 18 pixels |
| [bgp_write_across_pixels](bgp_write_across_pixels.asm) | A write to BGP in the middle of a line: the real chip leaves a black pixel at the change, ceres draws it, the model does not | 144 pixels | (not fixed) |

The numbers are pixels that differ in the last picture, of 23040, measured
with `hdl/compare-ceres.sh` and, for the "before", with ceres and the model as
they were before the commit named.

What each ROM expects is in its header: for the first three, the pixels of a
line or the columns where the window starts, by the line's number; for the
BGP ROM, the black pixel before the first dark gray in each of its eight
lines.

### What the numbers say

- `win_off_during_tile_fetch` still differs: in the line whose WX is 4 (mod
  8), ceres reads the window's row where the model, following the netlist,
  reads the background's. It looks like one dot in the order of the write and
  the data read; it is not diagnosed. The model has the support of one
  screenshot (Mealybug's `m3_lcdc_win_en_change_multiple_wx`, which it draws
  pixel for pixel), not of one of this ROM.
- `bgp_write_across_pixels` is the one where the model is the one that is
  wrong. In Mealybug's `m3_bgp_change` the screenshot has the black pixel and
  ceres matches it; the model and dmg-sim show FF on the register for 39 ns
  but take no pixel in that moment. Until the model is made to draw it, a test
  of this ROM expecting the pixel fails on the model, which is what it is for.

## OAM read by the CPU while the PPU owns it

Two ROMs read OAM from the CPU at chosen M-cycles of mode 2. They are not
pictures to compare: what they show is in the bus traces (`compare-ceres.sh`
with `CUTS=1`, which also gives STAT's mode changes to place the reads).

### oam_bug_read_rows

[oam_bug_read_rows](oam_bug_read_rows.asm) fills OAM with distinct bytes
(byte i is i + 1), reads `$FE00` once, `READ_DELAY` M-cycles after the LYC
interrupt's wake-up on line 39 (109 + k is M-cycle k of line 40's mode 2),
and reads all of OAM in VBlank, so the traces list every corrupted byte.

```bash
for k in $(seq 0 20); do
  rgbasm -D READ_DELAY=$((109 + k)) -o r$k.o oam_bug_read_rows.asm
  rgblink -o r$k.gb r$k.o && rgbfix -v -p 0xFF r$k.gb
done
BOOT=tiny CUTS=1 NOFRAMES=1 ../hdl/compare-ceres.sh test_roms/r16.gb 0.07
```

Measured (2026-12), the read in M-cycle k of mode 2:

| k | the model | ceres (SameBoy's rules) |
| --- | --- | --- |
| 0 | nothing | nothing |
| odd, 1 to 19 | nothing | row k takes row k - 1 |
| 2, 6, 10, 14, 18 | nothing | rows k - 2 and k take row k - 1 |
| 4, 8, 12 | nothing | rows k - 4, k - 2 and k take row k - 1 |
| 16 | nothing | rows 12, 14 and 16 take row 15, then row 0 takes row 16 (row 15's bytes: sprite 0 lost) |
| 20 | nothing | row 0 takes row 19 |
| 21 (mode 3) | nothing | nothing |

The model corrupts nothing: the netlist does not describe the bug (the
values come from the RAM's cells when two accesses meet, which is
electrical; `oam-corruption-bug` in `verify/knowledge/facts.toml`, and
[the OAM corruption bug](../doc/hardware-tests.md#the-oam-corruption-bug-and-the-wave-rams)).
So any ROM that reads or writes FExx in mode 2 differs between the model and
ceres for that reason alone. With distinct bytes, SameBoy's glitch formulas
come out as whole rows copied. A capture of this ROM on a DMG, for each k,
is the measurement that table needs; with other fills (rows whose bytes
differ in each bit) it would also show the formulas.

### oam_read_at_scan_end

[oam_read_at_scan_end](oam_read_at_scan_end.asm) reads OAM as the scan
stops, where its comparator still saves (CENO high; the netlist's half dots
153 to 161, `ScanTailCpu` in `lean/Sketch/DmgDma.lean`). The pipeline is in
mode 3 there, so OAM's mux gives sprite 39's tile and attributes, and the
CPU's read opens OAM's latches on them: the comparator takes sprite 39's
tile for its Y and the save its attributes for its X. The forty sprites are
alike (Y 0, X 80, tile 60, attributes 88), so on the model a black sprite
appears at X 80 to 87 on line 44, the one line of the sweep whose read
spans the scan's stop (hdl/trace-blocks.sh shows the comparator's Y go to
the tile there); ceres draws nothing. With every row alike, ceres's OAM bug
changes nothing.

```bash
make oam_read_at_scan_end.gb
BOOT=tiny PIXELS=1 ../hdl/compare-ceres.sh test_roms/oam_read_at_scan_end.gb 0.2
```

Measured (2026-12): the model's frames have the sprite on line 44 (a sprite
fetch at x80, mode 3 three M-cycles longer); ceres's have no sprite. The
fact is `cpu-read-as-scan-stops`, and what a capture would decide is in
[the hardware tests](../doc/hardware-tests.md#a-cpu-read-of-oam-as-the-oam-scan-stops).

## Failures that no ROM here catches yet

- **The first displayed picture differs in ceres** (16 of Mealybug's PPU
  ROMs, for instance a sprite on line 0 missing in `m3_lcdc_tile_sel_change`):
  the cause is not known, and a simple ROM (a sprite on line 0 and a write to
  LCDC in every line) did not reproduce it. The ROM needs the cause first.
- **The tile register at a window start** (the model takes the precharged
  bus when the window starts with the fetch counter at 3; dmg-sim does not;
  the real DMG does): the screenshots of Mealybug's `m3_scy_change` and
  `m3_lcdc_win_en_change_multiple_wx` show it, but a ROM with a window start
  in each of the phases of the fetcher, and one with WX written in every line
  as `m3_window_timing` does, did not show it in a picture of all one colour.
- **LCDC bit 2 written at the end of a sprite fetch** (the glitch of the
  write forced a bit of the address of the VRAM bus for 1 ns in the model):
  it shows on the pins only, never in a picture, so it is covered by the
  checks against dmg-sim (`hdl/probes/roms.txt`), not by a ROM that shows a
  picture.
- **A window that starts a pixel late** in `m3_window_timing` and
  `m3_window_timing_wx_0`, and the end of a line of
  `m3_lcdc_obj_en_change_variant`: Mealybug's screenshots and Ceres agree,
  the model and dmg-sim do not. A minimal ROM for them would write WX in every
  line as `m3_window_timing` does, at the dot where the model starts the
  window a pixel late; it is not drafted.
