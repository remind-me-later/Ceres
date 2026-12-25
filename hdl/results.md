# Test ROM results of the oracle

*Reference: the test ROMs' results on dmg-sim and on ceres's transcriptions.
It is a log of records, to be moved into records.*

Results of `run-tests.sh` (the ROMs of [tests.txt](tests.txt)) on dmg-sim
with Icarus Verilog 13, from power-on with dmg-sim's quickboot ROM. The CPU
reaches the cartridge's entry point (`0100`) at 182.06 ms; the times are
from power-on. The column "dmg-sim's table" is the table in dmg-sim's
README, for the ROMs it lists.

## gbmicrotest

A test writes its result to `FF80`, the expected value to `FF81`, and `01`
(pass) or `FF` (fail) to `FF82`, as ceres's runner reads them. The interrupt
tests compare other values themselves, so `FF80` and `FF81` can differ when
they pass. dmg-sim's README lists no gbmicrotest.

| Test                    | Result | `FF80` | `FF81` | Finished |
| ----------------------- | :----: | :----: | :----: | -------: |
| div\_inc\_timing\_a     |   ✅   |   00   |   00   | 182.1 ms |
| div\_inc\_timing\_b     |   ✅   |   01   |   01   | 182.1 ms |
| hblank\_int\_scx0       |   ✅   |   2D   |   2D   | 182.3 ms |
| hblank\_int\_scx3       |   ✅   |   00   |   01   | 182.3 ms |
| line\_153\_ly\_a        |   ✅   |   98   |   98   | 198.7 ms |
| line\_153\_ly\_b        |   ✅   |   99   |   99   | 198.7 ms |
| line\_153\_ly\_c        |   ✅   |   00   |   00   | 198.7 ms |
| line\_153\_lyc\_a       |   ✅   |   81   |   81   | 198.7 ms |
| line\_153\_lyc\_b       |   ✅   |   85   |   85   | 198.7 ms |
| line\_153\_lyc\_int\_a  |   ✅   |   99   |   01   | 198.7 ms |
| line\_153\_lyc\_int\_b  |   ✅   |   FF   |   01   | 198.7 ms |
| stat\_write\_glitch\_l0\_a |   ✅   |   E2   |   E2   | 182.1 ms |
| stat\_write\_glitch\_l0\_b |   ✅   |   E2   |   E2   | 182.2 ms |
| stat\_write\_glitch\_l0\_c |   ✅   |   E0   |   E0   | 182.2 ms |
| stat\_write\_glitch\_l1\_a |   ✅   |   E0   |   E0   | 182.3 ms |
| stat\_write\_glitch\_l1\_b |   ✅   |   E2   |   E2   | 182.3 ms |
| timer\_tima\_reload\_256k\_a |   ✅   |   FF   |   FF   | 182.1 ms |
| timer\_tima\_write\_a    |   ✅   |   7F   |   7F   | 182.1 ms |
| timer\_tma\_write\_a     |   ✅   |   71   |   71   | 182.1 ms |
| timer\_tima\_phase\_a    |   ✅   |   FE   |   FE   | 182.1 ms |
| int\_timer\_halt         |   ✅   |   0F   |   0F   | 182.1 ms |
| dma\_0x1000             |   ✅   |   99   |   99   | 182.3 ms |
| dma\_0x9000             |   ✅   |   99   |   99   | 182.3 ms |
| dma\_timing\_a          |   ✅   |   81   |   81   | 182.1 ms |
| lcdon\_to\_stat2\_a      |   ✅   |   80   |   80   | 182.2 ms |
| lcdon\_to\_ly1\_a        |   ✅   |   00   |   00   | 182.2 ms |
| oam\_write\_l1\_a        |   ✅   |   F0   |   F0   | 182.3 ms |
| poweron\_stat\_026       |   ✅   |   86   |   86   | 182.1 ms |
| halt\_bug               |   ❌   |   18   |   14   | 182.1 ms |
| poweron\_oam\_000        |   ❌   |   FF   |   FF   | 182.1 ms |
| poweron\_dma\_000        |   ❌   |   00   |   FF   | 182.1 ms |
| halt\_op\_dupe\_delay     |   ❌   |   01   |   55   | 182.4 ms |
| stat\_write\_glitch\_l154\_d |   ❌   |   E1   |   E0   | 198.9 ms |

The readable model gets the same results. Where these, and the sweeps below,
part from ceres or from the hardware, the reason is a fact of
[facts.toml](../verify/knowledge/facts.toml), named here by its id:

- `halt_op_dupe_delay` and `stat_write_glitch_l154_d` fail on ceres, SameBoy
  and the netlist alike, with the same accesses (`halt-op-dupe-delay`,
  `stat-write-glitch-line-154`).
- `halt_bug`: the netlist counts as the timer is enabled, the DMG does not
  (`timer-enable-race`).
- `poweron_oam_000` and `poweron_dma_000`: dmg-sim starts every cell at 0
  (`power-on-state`).

GateBoy fails the line 153 and STAT write glitch tests, which the netlist
and ceres pass.

## Mooneye

A test ends with `LD B,B` and passes with the Fibonacci numbers 3, 5, 8, 13,
21 and 34 in B, C, D, E, H and L.

| Test                       | Result | dmg-sim's table | Finished  |
| -------------------------- | :----: | :-------------: | --------: |
| acceptance/di\_timing-GS   |   ✅   |       ✅        |  436.6 ms |
| acceptance/div\_timing     |   ✅   |       ✅        |  356.4 ms |
| acceptance/ei\_sequence    |   ✅   |       ✅        |  356.3 ms |
| acceptance/intr\_timing    |   ✅   |       ✅        |  356.3 ms |
| acceptance/oam\_dma\_timing |   ✅   |       ✅        |  406.4 ms |
| acceptance/timer/div\_write |   ✅   |       ✅        | 1038.2 ms |
| acceptance/timer/rapid\_toggle |   ✅   |       ✅        |  356.3 ms |
| acceptance/timer/tim01\_div\_trigger |   ✅   |       ✅        |  356.3 ms |
| acceptance/timer/tima\_reload |   ✅   |       ✅        |  356.6 ms |

The whole list took 2 hours 40 minutes with six tests at once.

The readable model, on its own (`MODEL=1 ./run-tests.sh`, see the
[README](how-to.md#running-the-readable-model)), gets every result of these tables, with
the same values, finished at the same times. It took 9 minutes.

## Pictures

`compare-ceres.sh` also compares the frames (see the
[README](how-to.md#comparing-ceres-with-the-model)). The 32 ROMs of Mealybug
Tearoom's `ppu/` directory, run for 0.5 s from quickboot, make the same
accesses on ceres and on the readable model in all of them. Their pictures:

- Identical in all frames (24), and `dmg-acid2` too.
- Different in all of their pictures (5), in this many pixels:
  `m3_bgp_change` 496, `m3_bgp_change_sprites` 328,
  `m3_lcdc_obj_en_change_variant` 144, `m3_window_timing` 138 and
  `m3_window_timing_wx_0` 144. Ceres matches the real DMG's screenshots
  there, the model matches dmg-sim (`bgp-write-in-mode-3`,
  `window-start-wx-written-every-line`).
- Nothing drawn after quickboot (3): `m3_lcdc_obj_en_change`,
  `m3_obp0_change` and `m3_scx_low_3_bits` need the state the real boot ROM
  leaves. With it (`BOOT=real`, 1.5 s) the two sides make the same accesses
  and draw the same picture; only four pictures of the boot logo's scroll
  differ, where the boot ROM writes SCY within a dot of the first tiles'
  fetch.

Where the screenshots (`*_dmg_blob.png`) can decide, both sides draw them
pixel for pixel in `m2_win_en_toggle`, `m3_scy_change`, `m3_scx_high_5_bits`,
`m3_wx_4/5/6_change`, `m3_wx_4_change_sprites`,
`m3_lcdc_obj_size_change(_scx)`, `m3_lcdc_win_en_change_multiple` and
`m3_lcdc_win_en_change_multiple_wx`. The model differs from dmg-sim on
purpose at a window start (`window-start-tile-register-pulse`).

## What the blocks show each other

`compare-ceres.sh` with `CUTS=1` (see the
[README](how-to.md#comparing-ceres-with-the-model)) over the 513 gbmicrotest ROMs,
from fastboot to their results (9 minutes, six at a time): 491 make the same
accesses; the 22 others are the read after HALT (7, since fixed in ceres)
and the power-on state (15). In 507, the IF, TIMA, DMA, LY, MODE, OAMB,
VRAMB and DIV changes are the same on both sides, but for changes an M-cycle
off their usual difference and brief ones (`sweep-cuts.sh`, 8 minutes,
eight at a time). Of the others, `500-scx-timing` and `minimal` differ in
their accesses (TIMA counts from the power-on state), and:

- `dma_basic`: STAT during an OAM DMA (`stat-during-oam-dma`).
- `oam_sprite_trashing`: writes OAM while the PPU reads it, which corrupts it
  on the real chip and in ceres, not in the netlist's plain OAM
  (`oam-corruption-bug`).
- The end of VBlank: ceres's STAT shows mode 0 for an M-cycle between mode 1
  and line 0's mode 2, where the model's samples go from 1 to 2. The reads
  agree: `probes/stat_vblank_end.asm` reads STAT in every M-cycle across it,
  and both sides read the same 400 values. The model's mode 0 falls between
  its points of sampling.
- The first mode 3 after the LCD is turned on comes an M-cycle sooner on
  ceres, within the M-cycle of sampling; gbmicrotest's `lcdon_to_stat3` ROMs
  pass on both sides.

### The lockstep oracle

`ceres-test-runner`'s example `lockstep` (see the
[README](how-to.md#comparing-ceres-with-the-model)) runs ceres and `NetChip` side
by side and compares their accesses, from tinyboot, VRAM zeroed, four at a
time:

| Suite                          | ROMs | Same accesses |    Time |
| ------------------------------ | ---: | ------------: | ------: |
| gbmicrotest (280000 M-cycles)  |  513 |           502 |  31 min |
| Mooneye (`SECS=2`)             |   54 |            51 |  21 min |
| Mealybug (`SECS=0.4`)          |   32 |            32 |   3 min |
| `tests.txt` (quickboot)        |   47 |            44 |   6 min |
| Gambatte's DMG ROMs (0.29 s)   | 1747 |          1643 | 108 min |
| Blargg's DMG ROMs              |   45 |            36 | 102 min |
| AGE's DMG ROMs                 |   14 |            11 |   2 min |
| Screen ROMs                    |   13 |            11 |   2 min |
| Mooneye's other three, same-suite's two | 5 |      5 |   2 min |

The gbmicrotest ROMs that differ are the power-on state (9 `poweron_*`
ROMs: OAM, FF46, OBP0, OBP1) and the timer's enable race in `halt_bug` and
`004-tima_boot_phase` (`timer-enable-race`, where ceres is the Game Boy);
Mooneye's are the three of the sweep below; `tests.txt`'s are `halt_bug`,
`poweron_oam_000` and `poweron_dma_000`. The first run also found
`mbc1_ram_banks` different: `NetChip`'s cartridge gave FF past the end of
its ROM, where the model's mirrors it, which no trace had shown.

Gambatte's 1747 DMG ROMs (the list of the sweep below, 304087 M-cycles
each) found two more places where `NetChip` parted from the model, each
traced from the power-on into `build/blocks/power-on`:

- `window/late_wy_1` (and its copy in `window/arg`): render took VBlank
  (`mode1`) 1 ns after the edge, with the line timing's other outputs,
  where the model has it 3 ns after (NYPE, then the VBlank flip-flop, both
  clocked from hclk). As a frame starts, WY's latch saw VBlank end while
  SARY still held the last line's match, and the window started.
- Four `oamdma` busy-push ROMs: a read of the cartridge's bus while nothing
  drove the pins gave the byte the board's keeper held (the CPU's last
  write). In the model the keeper's 0 bits meet the pads' pull-ups and are
  unknown, which reads as 1: FF, as on ceres. Where OAM's buses take such
  pins, the model's value is unknown and the replay does not compare it;
  the trace stops before the DMA copies them into OAM.

With the two fixed, 104 differ, all known:

| ROMs | What differs |
| ---: | ------------ |
|   95 | `oamdma`'s busy-push and busy-read ROMs (`bus-with-two-drivers`) |
|    3 | `srambankchange` (`dma-reads-external-bus-held`) |
|    3 | `readFE00`, `readFE45` (`dma-from-fe00-ff00`) |
|    1 | `oam_access/postread_scx3_2` (below) |
|    2 | `m2int_wxA6_spxA7_m0irq_2`, `10spritesPrLine_10xposA7_m0irq_2` |

The last two passed on ceres and failed on the model (0, not 2, on
`run-gambatte.sh`) since `mode-0-rises-after-lyc-flag` (a429c02a) delayed
mode 0's rise by 14 ns. As the pixel counter reaches 167, the sprite at X
A7 holds mode 3 again: on dmg-sim the counter's compare (XANO) ends mode 3
and the sprite's match (FEPO) stops it 3.9 to 4.7 ns later, so mode 0
(TARU) pulses 3.7 to 4.4 ns, and STAT's line rises 1.5 ns into it, which
sets IF. In the model the match came a delta after the compare, and the
inertial delay swallowed the delta-wide pulse. Now (fact and rule
`sprite-at-167-mode-0-pulse`) the match's rise reaches mode 3's stop 4 ns
late, and a pulse of mode 0 shorter than its delay is delayed whole, so
it keeps its width; the one a delta wide as the LCD is turned off in
VBlank still vanishes (`lcd-off-in-vblank-mode-0-source`). Both ROMs pass
on the model, as do `lycdisable_ff45_3` and the 12
`frame*_m0irq_count_scx*` ROMs. `NetChip` follows: render notes a mode 0
held through a nanosecond of an edge that ends without it, and its rise
raises STAT's line; the block traces record such a pulse, for the line
timing's replay. Both ROMs then make the same accesses and pictures on
ceres and `NetChip`.

The suites the sweeps had not run, with `--test` where the ROM reports
(Blargg's 45 DMG ROMs to 61 s, their `rom_singles` to 10 s; AGE's 14 DMG
ROMs; the 13 screen ROMs of `ceres-test-runner`: scribbltests, bully,
little-things, dmg-acid2, strikethrough, turtle-tests, mbc3-tester; and
wilbertpol's three Mooneye tests and same-suite's `div_write_trigger`
ROMs), and the four suites above again with the two fixes, found one more
place where `NetChip` parted from the model:

- AGE's `oam/oam-write-dmgC`: as mode 2 starts during a CPU write of OAM,
  OAM's address is the scan's for a few deltas, and the model writes the
  scan's word: index 39's, then index 0's, as the scan's index is reset a
  delta after it starts and reaches OAM a delta after mode 2 (`index_i`,
  then the port `index`, in `rtl/oam_scan.vhd`). `NetChip` had the index
  1 ns after mode 2, and wrote only index 39's word. The fix keeps the
  index with the scan's other outputs (2 ns) and passes it through two
  wires; the replay of every trace (433, and the power-on ones) finds no
  difference. (dmg-sim writes neither word; see below.)

The others are known:

| ROMs | What differs |
| ---: | ------------ |
|    6 | Blargg's `oam_bug` 2, 4, 5, 7, 8 and `dmg_sound` 10: the netlist has neither the OAM corruption bug nor wave RAM's (`oam-corruption-bug`, `wave-ram-corruption`) |
|    5 | Blargg's `dmg_sound.gb`, `oam_bug.gb`, `mem_timing-2.gb`, bully, AGE's `vram/vram-read-dmgC`: work RAM they never wrote (ceres's power-on blocks of FF and 00, the board's arbitrary bytes) |
|    1 | mbc3-tester: the board has no MBC3 |
|    2 | AGE's `oam-write-dmgC` (FE00) and `oam-read-dmgC-cgbBC` (FE00): the netlist, against a DMG-CPU C (below) |

A read of work RAM can only differ where the ROM never wrote it: every
write is compared, and only the CPU writes work RAM.

AGE's two OAM ROMs pass on ceres, and on a DMG-CPU C (their sources'
notes). Run on dmg-sim from fastboot, as the model is, with a probe of
work RAM's writes (where the ROMs keep their results):

- `oam-read-dmgC-cgbBC`: its 86th result (C055, the second read of the
  test with SCX 1 and delay 2, at the edge of line 0's mode 0) is FF on
  dmg-sim as on the model, 00 on ceres and on a DMG-CPU C, so the model
  follows the netlist.
- `oam-write-dmgC`: the third row of results with SCX 0 (C018 to C023),
  which AGE marks as depending on when the LCD was last turned off on a
  DMG-CPU C, and not so on its CGBs, is 00 81 81 81 ... on dmg-sim, and
  was 81 81 81 81 ... on the model; ceres, as the DMG-CPU C, has 81 00
  81 00 00 00 00 00 81 81 81 81. The phases recorded in dmg-sim
  (`make check`) part first as line 1's scan reads word 0. As mode 2
  starts during the CPU's write of FE02, the scan's address reaches OAM
  0.3 ns before the write strobe falls, and dmg-sim's RAM, whose column
  and row lines follow the address through large drivers, selects no
  word in that time: FE00 keeps 00. The model wrote the CPU's byte into
  the scan's words 39 and 0 for the deltas between its address and its
  strobe. Now (fact `oam-write-cut-by-mode-2`, rule
  `oam-write-selects-a-moment-late`) OAM's RAM selects a word 100 ps
  after its address, and a write reaches a word only once it is
  selected; gbmicrotest's `oam_write_l1_c`, whose write lands in the 1 ns
  between the scan and mode 3, still does. The model matches every phase
  of the ROM's recording, and the 15 recordings of OAM, DMA and sprites.

#### Pictures

The oracle compares the pictures too: ceres's as `bus_trace --frames` takes
them, `NetChip`'s from its LCD pins as the model's testbench reads them. The
first sweep over all the suites above (4 h 12 min) found 94 ROMs whose
pictures differ. 61 of them took one frame more on the chip: the frame
after the LCD is turned on. Both ceres's examples left it out always. S
does not start that frame, and the testbench takes it only as the rest of
a frame the LCD cut off, if it did not see the LCD off: if CPL did not fall
meanwhile. CPL follows DIV's bit 0 while the LCD is off, and the line
clock, low at first, once it is on, so it also falls if the LCD is turned
on as DIV's bit 0 is high. gbmicrotest's `reset_lcd_for_test` turns the
LCD off and on again within two M-cycles, mid-frame: the testbench does
not see that, and takes the next frame. The examples now do the same
(`lockstep`'s `Ceres::take_frame`, `bus_trace`'s `FrameTaker`), a step at
a time: the step's write to LCDC is its last M-cycle, so a fall of DIV's
bit within the step that turns the LCD on counts, and within the step
that turns it off does not. `compare-ceres.sh` agrees with the model on
the frames of `lcdon_to_ly1_a`, `lcdon_to_stat3_a`, `hblank_int_scx3` and
`ppu_spritex_vs_scx`, which turns the LCD off and on faster than a frame.

Two ROMs that draw the window, `ppu_win_vs_wx` and
`m3_lcdc_win_en_change_multiple_wx`, showed two places where `NetChip`'s
pins parted from the model's:

- The testbench wakes on every event of the pins, a pulse a few deltas long
  included: a write to LCDC's window bit cuts the dot clock, and CP with
  it, for 3 ns (`lcdc-write-latch-delay`), which is a pixel to it.
  `NetChip` gave the pins as an edge left them. Render now keeps their
  changes within an edge, delta by delta (`PinLog`,
  `NetRender::edge_with_pins`), and the oracle reads them in order.
- The pins are wires a few deltas behind the registers that drive them
  (BGP to the palette to LD; the shifters' bits to the sprite's priority to
  the pixel to LD; the pipe's clock to CP), and the registers' latches open
  on the CPU's write strobe three deltas after the clock, on the address and
  data the bus holds then. `NetChip` had the pins at once and the latches
  open on the edge, so a change of LD came a few deltas early, before or
  after a fall of CP as the model's did not. `Wires` now carries the pins
  and the strobe's delay line as the model's gates do.

With these, `NetChip`'s frames are the model's (`compare-ceres.sh`'s
`model-frames.txt`) byte for byte in the 12 ROMs where both were taken:
gbmicrotest's `lcdon_to_stat3_a`, `sprite_0_a`, `ppu_win_vs_wx` and
`oam_sprite_trashing`, Mealybug's `m3_lcdc_win_en_change_multiple_wx`,
`m3_bgp_change` and `m3_window_timing`, Gambatte's two `oamdmasrc80_halt`
ROMs below, `ppu_regs`, AGE's `m3-bg-bgp` and dmg-acid2. The replay of
every trace finds no difference.

The sweep again (4 h 37 min; the accesses as before) found 31 ROMs whose
pictures differ, each with as many frames on both sides, all known:

| ROMs | What differs |
| ---: | ------------ |
|   21 | gbmicrotest's `sprite_*`, `sprite4_*` and `ppu_spritex_vs_scx`: sprites drawn with OBP0 and OBP1 as they power up, which the ROMs never write (FF on ceres, 00 on the netlist; `power-on-state`) |
|    1 | gbmicrotest's `oam_sprite_trashing` (`oam-corruption-bug`) |
|    5 | Mealybug's `m3_bgp_change`, `m3_bgp_change_sprites`, `m3_lcdc_obj_en_change_variant` (`bgp-write-in-mode-3`), `m3_window_timing` and `m3_window_timing_wx_0` (`window-start-wx-written-every-line`): ceres matches the DMG's screenshots |
|    2 | AGE's `m3-bg-bgp` (38 pixels) and `ppu_regs` (2 pixels, black on ceres; `bgp-write-in-mode-3`) |
|    2 | Gambatte's `oamdmasrc80_halt_lycirq_read8000` and `_m2irq_read8000`: a picture before the result (below) |

Gambatte's two ROMs run an OAM DMA from VRAM through mode 3, and the
picture differs where the fetches meet it. The netlist puts the DMA's
address alone on VRAM's lines (`ma <= '0' & dma_addr` in
`rtl/vram_bus.vhd`), so the fetch reads the DMA's byte. Ceres, as
SameBoy, puts both addresses together
(`address |= self.d.bus.dma_src.wrapping_sub(offset) & VRAM_OFFSET_MASK` in
`ceres-core/src/ppu/display/bus.rs`). With the DMA's address alone on
ceres, `_lycirq_read8000`'s pictures are the chip's, and
`_m2irq_read8000`'s differ in 49 pixels, not 33: where the DMA's address
stands as the fetch reads differs too. No test seen so far decides it:
both ROMs pass on both sides, and their last pictures are the same.

### Mooneye, Mealybug and Gambatte

The same sweep, from tinyboot, over Mooneye's 54 DMG tests (both suites,
`TEST=mooneye`, `SECS=2`), Mealybug's 32 `ppu/` ROMs (`SECS=0.4`) and every
eighth of Gambatte's DMG tests (202, `SECS=0.29`), with `APU=0`:

| Suite    | ROMs | Same accesses | Same cuts |   Time |
| -------- | ---: | ------------: | --------: | -----: |
| Mooneye  |   54 |            51 |        47 | 68 min |
| Mealybug |   32 |            32 |        32 | 13 min |
| Gambatte |  202 |           185 |       198 | 54 min |

With the fixes the sweep led to, Mooneye's cuts are the same in 50.
Gambatte's 17 different accesses are its `oamdma` ROMs that push or read
while a DMA has the bus (`bus-with-two-drivers`); Mooneye's three read what
power-on leaves (`boot_hwio-G` reads FF46; `gpu/intr_0_timing` and
`intr_1_timing` print WRAM they never wrote). The cuts led to
`stat-or-at-vblank-end`, `lcd-off-in-vblank-mode-0-source`,
`lcd-off-at-line-start` and `window-wx-166`.

Mooneye's older tests (`mooneye-test-suite-wilbertpol`) end on the opcode
ED, which locks the CPU, not on `LD B,B`: `TEST=mooneye` does not end them
and they run for `SECS`.

### All of Gambatte's DMG tests

The same sweep over all 1747 of Gambatte's DMG ROMs (tinyboot, `SECS=0.29`,
`APU=0`, eight at a time: 9.5 hours): 1573 make the same accesses, 1711 have
the same cuts. Of the others, 129 are `oamdma` ROMs that push, read, call an
interrupt or RST while a DMA has the bus (`bus-with-two-drivers`; the other
230 of them are the same on both sides). Of the 77 left, 58 are the same
after the fixes the sweep led to (the read after a HALT cut short, in ceres;
`mode-0-rises-after-lyc-flag`, in the model) and with the APU for the 29
that read NR52 or wave RAM. Of the 19 that still differ, six are the DMA's
bus in the netlist (`dma-reads-external-bus-held`, `dma-from-fe00-ff00`).

The other 13 do not show on the screen: the 12 of them that are DMG tests
pass on the model (`run-gambatte.sh`, 2026-10-29), as on ceres, so the
differences below are in what the ROMs do not check:

- In their accesses (1): `oam_access/postread_scx3_2` (OAM read as mode 3
  ends: 00 on ceres, `FF` on the model, the byte render's address left in
  OAM's first latches, `oam-read-as-mode-3-ends`; with `xout1` in its name,
  Gambatte's own runner, which looks for `dmg08_out`, does not run it on the
  DMG).
- In MODE, OAMB and VRAMB (2): `oamdma/late_sp00x_2` and `late_sp39x_2`.
- In MODE only (4): `oamdma_late_halt_stat_1`,
  `oamdmasrc80_halt_lycirq_read8000`, `speedchange/key1_set` and
  `lyc153int_m2irq_ifw_2`.
- In IF only (6): `irq_precedence`'s `late_if_via_sp_if_1` and
  `late_m0irq_vs_tima_scx3_2` (and its `_halt_`), `m1`'s
  `lycint143_m1irq_late_retrigger_2`, `m2m1irq_ifw_2` and `m2m1irq_ifw_3`: a
  flag that rises in the M-cycle the CPU writes IF, which the two sides
  sample in another order.

## The tests that ceres ignores

Of the tests ceres ignores, the ones for CGB and MGB models do not apply to a
DMG-CPU B. The others, run on the model from the real boot ROM (6 s of
emulated time) and compared with the real DMG's screenshot where there is
one:

- Mealybug's `m3_lcdc_bg_en_change`: the model fails it in the same four
  pixels as ceres (`bg-enable-change-column-0`).
- Mealybug's eight DMG tests with no screenshot upstream: the model's picture
  is ceres's in all of them (`pictures-without-screenshots`).
- `age m3-bg-bgp` (DMG): the model is 40 pixels off the screenshot, ceres 2
  (`bgp-write-in-mode-3`).
- `little-things-gb tellinglys` (DMG): the model fails in the same 5064
  pixels as ceres.
- Blargg's `oam_bug` ROMs: not run. They take 50 to 100 s of emulated time
  and test the OAM corruption bug, which dmg-sim's default build does not
  have (`oam-corruption-bug`).
- gbmicrotest's `halt_op_dupe_delay` and `stat_write_glitch_l154_d`: as
  above.
- Gambatte's `gambatte_dmg` (ignored for its length): `hdl/run-gambatte.sh`
  runs its ROMs on the model and reads the digits as ceres does. Every eighth
  of the 1747 ROMs, 207 of them: 190 pass, 17 fail, all `oamdma`'s
  `busypush` and `busyread` (`bus-with-two-drivers`).

## Ceres's transcriptions of the timer, IF and OAM DMA

`trace-blocks.sh` over 169 ROMs (77 of gbmicrotest's timer, DIV and
interrupt ROMs and its 7 `dma_` ROMs, Mooneye's 13 timer, 12 interrupt and
6 OAM DMA tests, and 54 of Gambatte's: its 20 `irq_precedence` and 5 `m1`
IF-write ROMs, and 29 `oamdma` ROMs, among them the four that change the
source as a transfer runs; 13 GB), replayed by `netlist_replay` (70 s):
`NetTimer`, `NetIf` and `NetDma` match the model in all of the 598 million
phases. What the traces exercised:

| Rule                                         |  Times |
| -------------------------------------------- | -----: |
| TIMA overflows                               |  18296 |
| A write of DIV, TAC, TIMA, TMA               | 65681, 168, 133, 75 |
| A write of TIMA, or TMA, as TIMA reloads     |   2, 2 |
| TIMA counts as DIV or TAC is written         |     46 |
| An IF write, read, an interrupt entry        | 147, 37, 106 |
| A source rises as it is acknowledged         |      1 |
| An OAM DMA starts, ends                      | 64, 63 |
| FF46 written while a transfer runs           |      9 |
| A phase E with dma_phi held high (HALT)      | 149223 |

No trace has a source rising in the phase of an IF write: the replay does
not check that rule (the proofs do, on any rise).

The first runs differed in two ways, both in what the trace gave the
transcriptions, not in them. In phase E of a STAT write, the glitch's
request pulse is shorter than a phase, and a trace of the values at the
phases' ends missed the rise that set IF's flag: the traces now note every
rising edge. And in `oamdma_late_halt_stat_1`, which halts the CPU during a
transfer, the DMA's clock (`dma_phi`) stays high while the CPU is halted, so
the transfer waits; the replay now clocks `NetDma` by that signal. Four
faults planted in `NetTimer` and `NetIf` were each caught (TIMA counting on
the clock's rise; no overflow at the A edge; TMA taking the bus as the
write starts; a rise winning over the acknowledge, which only Gambatte's
`late_m0irq_retrigger_2` catches).

The proofs against ceres (`cargo kani -p ceres-core`) then showed where
ceres's OAM DMA parted from `NetDma`: it dropped the CPU's OAM writes in
the M-cycle after a write to FF46, where the netlist lets them through; a
restart's first two bytes differed; and a write in the M-cycle after
another one started the transfer over, where the netlist only takes the
new source. No test of the suites tells any of them apart, and ceres now
follows the netlist in all three (facts `dma-oam-write-after-start` and
`dma-restart-bytes`).

## Ceres's transcription of the line timing

`NetLcd` (`ceres-netlist/src/lcd_timing.rs`) transcribes
`lcd_timing.vhd`'s DMG part edge by edge: the clock's dividers, LX, the
line's end, LY and its reset in line 153, VBlank, LY = LYC's sample, the
latches of LYC and STAT's enables, and the STAT interrupt's line. The
traces now carry those flip-flops, the clock, the LCD's reset and the
modes. Over 169 of gbmicrotest's ROMs (line 153, LYC, STAT's write glitch,
the LCD turned on, the VBlank, OAM and line 144 interrupts; 1.2 GB),
`netlist_replay` finds `NetLcd` the model's in all 50.8 million phases:
every flip-flop, every rise of the interrupt's line (225), and every read
of STAT, LY and LYC (69). What it took:

- The CPU's phases are the PPU clock's edges, D where ceres's half dot is
  `h = 0` (mod 8) and H where it is 4, at which the LY = LYC sample
  falls. Ceres makes its accesses at `h = 0` (all 28 to these registers in
  60 of the ROMs), from the end of the first line after the LCD is turned
  on: in that line its clock runs 2 half dots off the CPU's (35 accesses at
  `h = 2`), until the pixel pipeline resyncs it at the line's end.
- A write's latches open in E while the data bus is still precharged:
  they take FF before the byte written, which is STAT's write glitch (117
  rises the first replay missed).
- A read is not the register's value at one moment. The core's data bus
  is precharged high and only pulled low while the read drives it, from E
  until the CPU takes it in the middle of H, so a read gives the AND of
  what the register showed over E to H: a bit that rises at H's edge (the
  LY = LYC flag, VBlank, a mode) is not seen, and one that falls is (LY's
  reset in line 153 reads 0). It is the DMG's counterpart of the CGB's
  `old & new` LY (fact `cgb-ly-read-during-increment`). (Where a bit rises
  during the read, the model's chip data bus shows X for that bit: the
  core keeps its precharged bus low there.)

The proofs (`cargo kani -p ceres-core --harness netlist_lcd`) then show
ceres's `LcdTiming` bisimilar to it: a free-running half dot, and an
M-cycle with any access to STAT, LY or LYC (the same byte read, STAT's
mode bits aside, and the same rises by the T-cycles IF tells apart). Ceres
gets the reads' AND without modelling it: its DMG delays read the flag 3
half dots ahead (before the sample), LY 4 (after line 153's reset), and the
flag only while LY still equals LYC, and its DMG reads see VBlank only from
line 144. One difference is left, below what the CPU can see: an LYC write
raises ceres's line a half dot before the netlist's sample at H, within
the same T-cycle.

Turning the LCD off and on is proved too. Ceres's LCDC write lands 2 half
dots before its access (SameBoy's `cycle_write` for the DMG's LCDC), the
netlist's latch opens in E. Off, ceres runs 3 half dots before its reset,
to E: the same. On, ceres starts its clock at once, 2 half dots ahead of
the netlist's, whose line 0 begins at D; the pixel pipeline resyncs it at
the line's end, the only line where the resync moves it (from 895 to 893;
on every other line ceres's clock is at 893 already). One difference: with
LYC 0, its enable on and the flag clear, ceres raises the STAT line in the
M-cycle before the write's, the netlist at H, after its first sample.
`probes/lcd_on_lyc0.asm` shows the CPU cannot see it: both enter the
handler after the same instruction, as in that M-cycle the CPU is writing
LCDC. The HBlank source is proved with where mode 3 ends as an input, the
same on both sides: render's mode 0 rises a half dot after ceres's pixel
pipeline ends mode 3 (11,020 lines of 13 ROMs' traces, all on even half
dots between 500 and 720), and falls at the scan's line start, 906, but
after line 143, where VBlank masks it at 908. STAT's mode bits (the OAM
scan's and render's) are not proved yet, nor the pixel pipeline with the
window or the objects (its background part is, below).

## Ceres's transcription of the OAM scan

`NetScan` (`ceres-netlist/src/oam_scan.rs`) transcribes
`oam_scan.vhd` edge by edge, on `NetLcd`'s clocks: the scan's start at
the line's end, the sprite index, the stop that starts mode 3, the Y
comparator, and the count of saved sprites that picks the slot of each
save. The traces now carry its flip-flops, the save strobes, the Y the
comparator sees and LCDC bit 2. Over the 123 ROMs traced with them
(gbmicrotest's 62 sprite, OAM and mode 2 ROMs, Gambatte's 20 sprite ROMs,
18 late OAM DMA ROMs and 23 `late_sizechange` ROMs), `netlist_replay`
finds `NetScan` the model's in every phase: 73,950 saves, 147,423 stops,
and 17 changes of LCDC bit 2 during a scan.

The comparator is a window behind the index: as `wuvu` rises, OAM's
second latches take the Y read in the window before (`oam.vhd`'s
precharge is `wosu and wuvu` in mode 2), and the sprite store latches that
window's index (`sprite_store.vhd`'s `scanned`). `ceno` is still low in
index 0's window, so sprite i is compared and saved in index i + 1's
window, at half dots `4i - 1` and `4i` of the line, and sprite 39 in the
window after index 39, before `ceno` falls. No save comes with index 00:
the first of a trace comes with index 01 in 58 of them.

The proofs (`cargo kani -p ceres-core --harness netlist_scan`, 4
harnesses, 5 minutes) then show:

- the comparator, Y plus LY's complement, is ceres's `on_line` for every
  Y, visible line and height;
- a whole scan, from the line's end to mode 3, with any 40 Ys and a write
  of LCDC bit 2 in any M-cycle around it, saves the first ten sprites on
  the line in index order, one slot each, with the heights ceres's search
  reads, and ends as it started;
- a whole scan while an OAM DMA runs, from any M-cycle to any later one,
  with the CPU halted in any of them: the netlist's comparator and ceres's
  search see the same Y for every sprite, from any Y OAM's latches hold as
  the scan starts, and the netlist saves the sprites ceres finds;
- a step of ceres's search keeps a sprite when it is on the line and the
  list has room, and keeps the rest: sprite after sprite, the same ten.

The write's timing: ceres lands the DMG's LCDC write 2 half dots before
its access (the object search sees OBJ_SIZE with the second of
`DmgLcdc`'s two writes), the netlist's LCDC changes in phase E, 1 half dot
after it (all 46 changes of bit 2 in the traces, 17 of them during a
scan, come in E). Ceres reads sprite i at `4i - 3` (all 677,840 reads of
six runs of `late_sizechange` ROMs), so both give sprite i the new height
from `i = 2m + 1` on, for the access at `8m`, and a save never sees half a
write. A read a dot later, or a netlist write in the next phase A,
fails the proof. Not proved: the half dot of ceres's reads (its state
machine is outside the proof), the CPU addressing OAM during the scan, what
the latches hold as the scan starts (the fetch of the line before, measured
below), the scan of line 0 after the LCD is turned on, and the order of the
saved sprites for the fetch.

OAM DMA hides OAM from the scan, which goes on (fact
`oam-scan-during-dma`). `NetOamLatches` transcribes OAM's two stages of
latches of the Y: the DMA turns mode 2 off for OAM, so the first latches,
open while the scan reads (`wosu` low), close and keep the last Y read;
the second take the first while `dma_phi` is high. The traces now carry
the first latches and the sprite fetch's strobes, and the replay finds the
latches the model's in every phase (274,491 in which the second take a new
Y, 2,885 with the DMA hiding OAM; the phases where the CPU addresses OAM
are left out, its read strobe is not traced). The DMA's run changes at the
A edge, `8m + 5`, which is ceres's read of sprite `2m + 2`: that sprite is
still compared with its own Y, and the ones after it with its Y until the
run ends. Ceres's search hides a read when its DMA has written a byte, and
ceres steps its DMA at the A edge (the DMA proof's mapping), after a read
at that half dot: in all of Gambatte's DMG `late_sp` traces, the run rose
in index k's window and ceres hid from sprite k + 1 (k = 0, 2, 38), and
fell there and ceres hid up to k (k = 0, 2). Comparing the Y each sprite
is compared with, scan by scan, the model and ceres agree in every scan of
those ROMs but one, in two of them.

That scan, and two more cases, were where ceres's search departed from
the netlist around OAM DMA, as SameBoy does; no test tells either way.
Ceres follows the netlist in all three since 2026-10-29 (facts
`oam-fetch-during-dma`, `oam-scan-during-dma-restart`,
`oam-scan-during-halted-dma`), and the suites pass as before:

- The sprite fetch during a DMA: the netlist's first latches take the data
  lines, which carry the DMA's byte (from the cartridge bus or VRAM), and
  both latches get it; ceres's fetch read the OAM pair at the DMA's write
  position. That sets what the next line's scan compares while the DMA
  hides OAM: in `late_sp00x_2` and `late_sp39x_2`, `10` in the model, which
  puts every sprite of line 4 on the line, and `A0` in ceres, which put
  none there (the ROMs' results do not depend on that line).
  `probes/dma_fetch.asm` copies bytes that name themselves, with sprites on
  every line: in all 1666 of the model's fetches during its DMAs, the
  latches took the source byte at the DMA's count as the read ended, in
  every phase. The model's latches close two dots after ceres's read, and
  ceres's PPU runs an M-cycle before its DMA copies, so ceres's fetch takes
  the byte its DMA copies by the end of the chunk the PPU is running
  (`oam_read_fetch`, with `dma_byte_after`): the same byte in all 1666, and
  the late_sp scans now agree in every scan.
- A DMA restarted while it runs: the netlist's run stays on, so the scan
  keeps comparing the held Y and STAT shows mode 0; ceres's DMA was in its
  start-up again (`DmaPhase::written` is `None`), so for two M-cycles its
  search read OAM and STAT showed mode 2. `Dma::runs` is now the
  netlist's run, proved in the DMA's harness after the access and after
  the M-cycle; the first proof of it found one more case, a write to FF46
  in the transfer's last step, which starts it afresh in ceres (no byte 0
  copied again) while the netlist's run stays on until the next A edge.
- A DMA while the CPU is halted: `dma_phi` stays high, the run stays on and
  the scan compares the held Y; ceres's DMG skipped the search there (from
  SameBoy, which notes that units before the CGB vary). The CGBs keep that
  rule. `netlist_scan_dma` covers a halt of any length during the DMA.

## Ceres's background pipeline

Kani cannot run `NetRender`, which settles each edge delta cycle by delta
cycle: one edge, all of it concrete, did not finish in six minutes (5 GB).
`NetPipeline` (`ceres-netlist/src/render_edge.rs`) is the part of render
that decides where mode 3 ends while the window and the sprites are idle
(the pixel counter, the fetcher's count, the first fetch's flip-flops, the
fine scroll, mode 3's latch, SCX), settled in nanosecond stages as the
inputs arrive; Kani steps it from any state in under a second.
`tests/render_edge.rs` steps it from `NetRender`'s state at every such edge
of `NetChip`'s runs of 503 ROMs and finds `NetRender`'s after it on all
774,877,134 (228,708,634 in mode 3). Ceres's side ran no better
symbolically on the whole PPU (a dot with its position, FIFO and SCX free:
over ten minutes, 9 GB), so its pipeline moved into `Background`
(`ceres-core/src/ppu/display/background/`), which the PPU calls in the same
order (the A/V hash of 190 game runs and the suites unchanged).

After each dot (both edges), the netlist's pipeline is a function of
ceres's `Background`, the same for every SCX (all 1,364 dumped dots of
`hblank_int_scx0` to 7): the fetcher's count, the first fetch's flip-flops
and the fine scroll follow from the FIFO's length, the pixel counter (6
ahead) and the discard from the position. Ceres's lead-in matches SCX's low
bits two dots before the netlist's fine scroll does, and spends them at
positions -7 and -6, which the netlist spends discarding. With the
invariant that ties a match to the FIFO (`p + len + SCX = 0`, mod 8),
`netlist_background_dot` proves a dot from every related pair (7 s), and
`netlist_background_start` the loop's first dot (`h = 163`) from the
netlist's state at 162, measured on all 644,588 background-only line
starts of the sweep (mode 3 rising at 154 every time). Render's mode 0
rises a half dot after ceres's `HBlankStart`. Planted faults are caught: a
lead-in compare with SCX + 1, a push a dot early, the netlist's fine scroll
compared with SCX + 1. Left out: the window, the objects, and line 0 after
the LCD is turned on, whose loop starts at 169.

SCX written during mode 3 is proved too. A write that changes SCX's low
bits reaches ceres's mixer two half dots before the netlist's write strobe
rises (all 184,785 such writes of the 134 ROMs that write SCX on a visible
line, 110,344 of them in mode 3), so each of the netlist's fine scroll
compares, two dots behind ceres's, uses the SCX ceres's used. The relation
no longer ties a match to SCX: it keeps the netlist's two pending compares,
the latch holding the mixer's SCX of the dot before, and that they come out
as ceres's did; a write that makes ceres's lead-in miss every position
sends it back to -16 (gambatte's `scx_m3_extend`), where the netlist's
first fetch is long done. Kani found two buses the CPU does not drive: a
strobe that leaves SCX's address as it rises, and one rising with the
netlist's dot clock at `h = 167`, where the latch takes the bus's 0xFF a
nanosecond before the fine scroll's first compare. `tests/render_edge.rs`
now checks the strobes: all 179,262 of its 508 ROMs rise at `h = 1` (mod
8) after an edge with SCX's address and 0xFF, and last three edges (with no
difference on 783,279,398 edges). The dot takes 9 s; planted faults are
caught (ceres's mixer a dot late, the netlist's latch shut in mode 3).

For the objects, `NetPipeline` takes render's sprite fetch too: the sprite
store's X and fetched slots, SOBU and SUDA, the fetch's steps, TAKA, TOBU,
VONU, SEBA and TYFO, and the match's 4 ns to mode 3's stop. It matches
`NetRender` on every edge with the window idle and no sprite saved, over
638 ROMs (1,046,338,660 edges, 32,402 sprite fetches), and every
window-idle line start (868,141) is `before_start` with the fetch at rest
(its steps at 5, TAKA and TYFO set). On ceres's side the proofs now run
its mode 3 loop itself: `mode3::mode3` is generic over what it asks of the
PPU (`Mode3Ppu`), and `background::relation::Mode3Loop` runs it on a
`Display` alone, with nothing read and the window idle (the A/V hash and
the suites unchanged). The background proof passes on it (the dot in 27 s,
the start in 22 s), and catches a loop that steps the fetcher before the
pop.

The objects are proved too, at X 8 or more with LCDC's object bit held
(those in the lead-in, an object's mode 0 pulse at X 167 and the bit's
writes are left out). Ceres stops for an object as its position plus 8
reaches the object's X; the netlist's pixel counter, 6 ahead of the
position, reaches it two dots later, and goes on two dots after ceres's
push. In between, the netlist's pixels stand still while its fetcher
counts on, and its sprite fetch's steps are locked to ceres's reads
(SOBU in the attributes' second dot, its last step and the slot fetched a
dot after ceres's push). Joined dumps of both (ceres's loop state after
each dot, the netlist's pipeline at the dot's end) over 103 sprite ROMs
showed the netlist a function of ceres's state and of a history neither
keeps, which the proof carries as a ghost, updated from ceres's dot alone:
the pixels the netlist drew past ceres's (0 to 2), whether they stood
still in the last dot, the netlist's fetcher's age in its tile, and the
dots since ceres's last push. The ghost's rules reproduce the netlist on
all 35,503,862 joined dots but those of five ROMs outside the proof's
scope (objects at X 1, and `oam_sprite_trashing`, whose CPU corrupts OAM
during the scan). The relation then is the background's at the position
plus the extra pixels, the fetcher's flip-flops from its age, RENE taking
RYFA while the pixels stand still, and the sprite fetch from ceres's
phase; the netlist's store holds, X by X, the objects ceres has left (and
the one it pushed in this dot). Kani's counterexamples gave the ghost's
consistency with ceres's phase and where ceres's fetcher can be (each
checked on the dumps first). One harness took over 9 GB, so the dot is
proved in eleven, one per ceres sleep (and the fetch's start by the dots
since the last push), each 5 to 7.7 GB and 1 to 21 minutes; the start
takes any objects the scan found. Planted faults are caught: ceres's low
byte read a dot short, and the netlist's SOBU without TAKA.

For the window, `NetPipeline` takes render's window too: WY and WX (latched
as SCX is), SARY and the frame's latch, PYCO, NUNU, NOPA, the in-window
latch, the window's column and line counters, RYDY and SOVY, with LY,
hclk and VBlank as inputs. Its start resets the fetcher and the first
fetch's NYKA and PORY, RYDY holds the dot clock and the sprite request,
SOVY restarts the fetcher; RYFA takes the fine scroll's 7 only without a
WX match, and SARY the WY match with the LY before hclk's rise. One delta
race of render's had to be kept: the chip's reset clears NOPA at once and
the window a delta later, so the fetcher's count resets as the LCD is
turned off in the window. It matches `NetRender` on every edge where the
scan saves no sprite over 803 ROMs (1,349,372,892 edges, 89,648,743 with
the window in 198 ROMs). The mode 3 proof takes the window off for now
(LCDC's bit 5 clear, the netlist's window at rest).

The window's first phase is proved: armed, before it starts
(`mode3-window-armed`). With LCDC's bit 5 set, WY matched in the frame on
both sides (ceres's `wy_triggered`, the netlist's REJO) and WX held
between 7 and 165, ceres's loop runs its own window check
(`Display::mode3_window`, moved off `Ppu` with LCDC's bit, WX and the
mixer's SCX as arguments; the A/V hash is unchanged), and both stay related
dot by dot, the netlist's window waiting, until ceres's check reaches WX.
The eight `netlist_mode3_armed_*` harnesses, one per sleep of the loop
(none for a drawn line: the window starts first), take 4 to 18 minutes
and 7 to 8.7 GB each. The one counterexample was a write: a strobe that
rises while the bus still carries WX's address from the edge before writes
WX, which the scope excluded until the relation took such writes
(`writes_wx`).

The dot harnesses now build the netlist's side instead of assuming it.
`relation::related` is `related_but_pipeline` and the netlist being
`relation::expected` of what it carries over (its latches, its sprite store,
the window's flip-flops, its inputs), so a harness takes the netlist as
`expected` gives it, with the inputs built quiet, and
`netlist_mode3_expected_carries` proves that every related pair's netlist
has that form (10 seconds). Kani folds what is built, where it only carries
what is assumed. Measured as before, the worst harness fell from 8.7 to
7.9 GB and `dot_pixel` from 25 to 17 minutes.

Most of that memory was not the proofs', though: those runs had Kani's
concrete playback on, which is only needed for a failing harness's
counterexample. Without it the harnesses measured alone take 1.2 to 2.5 GB:
`dot_drawn` 20 seconds, `start` 3 minutes, `dot_attributes` and `dot_low`
4 minutes, `dot_high` 19 minutes at 2.5 GB, nearly all of it in the SAT
solver (symbolic execution takes 5 to 18 seconds). Four at once still
passed the 9 GB cap after 20 minutes, so the heavy ones run fewer at a
time. On `dot_wait`, Kissat took 206 seconds where CaDiCaL took 235.

The window's start and the window after it are proved with the objects off
(`mode3-window-start`). Ceres's loop now ends the first tile's fetch
(`being_fetched`) and steps the window's column itself, where the pixel
mixer and the fetcher's read did (the A/V and state hashes are the same on
185 runs), so the loop the proof runs does all the window's start does.
`background/cosim.rs` runs that loop and `NetPipeline` side by side on whole
lines, concretely, and gave the start dot by dot from ceres's window check
firing:

| Dot | Ceres | Netlist |
|-----|-------|---------|
| 1 | FIFO cleared, position held, fetcher at its second step | one more pixel of the background (the pixel counter at WX) |
| 2 | fetches the window's tile | pixel counter at WX + 1; PYCO, NUNU, the window's latch, RYDY; fetcher restarts, NYKA and PORY low |
| 3 to 5 | fetches on | pixels and fine scroll held, fetcher counts; NOPA and SOVY from dot 3 |
| 6 | row pushed, the window's column steps | fetcher counts on |
| 7 | first pixel out, `being_fetched` ends | fetcher at 5 |
| 8 | pixel | SOVY without RYDY: fetcher and fine scroll restart (no RYFA, no PYGO), the window's column steps |
| 9 | pixel | pixel counter at WX + 2; PYCO, NUNU and SOVY fall, RENE stays low |
| 10 on | the background's loop | the background's pipeline at ceres's position, in the window |

Each side stalls six dots. What the netlist holds in dots 2 to 7 follows
from the dot and from its fine scroll's count in dot 1, which ceres's
cleared FIFO no longer gives: the ghost counts the dots and keeps that count
(`Ghost::window`, `window_fine`), and `relation::window_starting` and
`window_inside` are the netlist's pipeline from them. The netlist's column
is ceres's, a tile behind from ceres's read of a tile's last byte to the
netlist's restart for it. With WX at 164 or 165 the line is drawn inside the
start, and the netlist's mode 3 still stops a dot after ceres's.

The co-simulation asserts `related` at every dot of every such line (WX 7 to
165, each fine scroll, 0.4 seconds), and of the idle and armed lines with
objects; a second test takes each pair those lines reach with what a harness
leaves free at random (the bus, LCDC's other bits, LY, the latches, SCX writes).
Kani then proves a dot from every related pair: `netlist_mode3_window_reached`
(the check at WX), `_starting` (the nine dots) and `_inside`, about a minute and
2.5 GB each. Its two counterexamples were pairs no line reaches: a ninth dot
past the line's end (with WX at 165 the line is drawn after the eighth), and a
window's column beyond its five bits. Not proved yet: the window with objects
on, how a line starts armed (WY's trigger against REJO), WX 0 and 166 (1 to 6
are in since task 1.3), writes of WX and of LCDC's window bit, and the pixels.

The proofs take every state the relation allows, and the 803 ROMs reach
only some of them, so `tests/render_edge_free.rs` compares `NetPipeline`
with `NetRender` from states no ROM reaches: 2000 runs of three lines from
power-on, with random LCDC, sprite X, CPU writes of SCX, WY and WX, and
resets held as levels. Over 5,471,000 edges the two agree, with one
exception, which the test leaves out and counts: the edge where the LCD's
reset rises while mode 3 runs. Render's fetcher restart (TEVO) still sees
mode 3 in the delta before the reset clears it, and clears the fetcher's
count; the pipeline clears mode 3 first, and its count stays (56 of 1000
such edges differ, a few of them in the window's column, a sprite's slot
or the pixel counter). The proofs take no reset in mode 3, and the ROMs
turn the LCD off outside it, so nothing rests on that edge yet; the LCD
turned off in mode 3 will need the pipeline's reset in render's order.

All 22 mode 3 harnesses pass on this relation. Two at a time under the 9 GB
cap they take 92 minutes and 5.5 GB at the most; the longest are
`armed_high` (35 minutes), `dot_high` (29), `armed_pixel` (22) and
`dot_pixel` (18).

The proofs ran ceres's loop with three of the PPU's hooks stubbed, and a
survey of what each hook reads and writes showed that exactly those three
write what decides the timing, all of it the window's: the blank pixel
inserted as WX matches again, the window stopped as a tile's fetch starts
with LCDC's bit 5 clear (and the CGB's WX glitch, decided there), and the
glitches the fetcher's step takes as it pushes. They are `Display`'s now
(`window_pixel_insertion`, `window_before_fetch`, `fetcher_glitches`), with
LCDC's bit, WX and the hardware as arguments, and the loop calls them
itself: the hooks left write only data (the tile's bytes, the object's row,
the pixels, the buses' conflicts), and the proofs' loop runs all of the
window's logic. The A/V and state hashes are the same on 185 runs.

That the hooks write only data was then a survey's word, and the proofs
rested on it without saying so. The types say it now. What decides the
display's timing is one struct, `display::Pace`: the state machine's sleep
(`state`, `wait`, `cfl`), the background's pipeline (its position, the
FIFO, the fetcher's step), the objects left to draw, whether an object's
fetch runs or was aborted, and the window. The PPU holds it beside the
rest, `Ppu { pace, core }`, and the hooks are the core's (`impl Mode3Ppu
for PpuCore`): they get the pace as `&Pace`, and the loop takes the two
apart, `mode3(&mut self.core, &mut self.pace, state)`. What the fetcher
read moved to the core (`Fetcher`, its step stays in the pace), as did
OAM's latches, which the object fetch's read writes. The loop reads one
thing back from the hooks, the tile the fetcher holds, which it pushes
onto the FIFO; the proofs' hooks now set that to anything, at the
fetcher's read and the object's push, so the proofs hold for whatever
ceres's reads find. The assumption is `mode3-hooks-keep-pace`, with a new
kind of evidence, typed: the compiler checks it. The code that changes
both (the state machine, the register writes that reach the pace, the
object search) stays `Ppu`'s, which shows the core's fields and methods
through `Deref`. The A/V and state hashes are the same on 185 runs, and
the emulator runs 0.23% more instructions (1,162.1 G against 1,159.4 G
on 40 runs).

All 50 harnesses pass on it, and the six planted faults are caught. The
22 mode 3 harnesses take 18% less in all (9,566 s against 11,617 s), each
of them less, as Kani builds the pace rather than the whole display:
`armed_high` 1,786 s against 2,251, `dot_high` 1,607 against 1,953. The
CPU's harness (6.7 GB) and `armed_high` together went over the 9 GB cap,
so `kani.sh` runs the CPU's harnesses after the others, one at a time.

## Ceres's CPU and the core

Two spikes before the next phase of mode 3, to see what the CPU's side of
the proof takes.

The first compares ceres's instructions with the core's
(`ceres-core/src/sm83/relation.rs`). The core does an instruction's last work
while it fetches the next opcode, so an instruction ends, for the
comparison, with the M-cycle that fetches the next one: ceres executes the
opcode it holds and reads the next, and the core runs as many M-cycles from
the one after the first opcode's fetch. Each M-cycle's access must be the
same, and the two must be related again after the last (`boundary`): the
core's masters hold ceres's registers and flags (its slaves show them in
the next M-cycle's first phase), its IME latch is ceres's IME with EI's
delay already counted, and its control state is that of a fetch's end.

`sm83::cosim` runs that on a memory of random bytes: every opcode but HALT,
STOP and the eleven that are not instructions, and the 256 after the CB
prefix, from 400 random states each. All 199,583 runs agree, in 3 s. What
the core shows of IME (`seq.ime`) is not compared: after DI it still shows
1 where the latch holds 0, until the next M-cycle starts.

Kani then takes one class from every related pair of states:
`netlist_sm83_alu_a_r`, the 8-bit arithmetic and logic on A with a register
(56 opcodes), in 210 s with 6.7 GB at its peak. It passes with the core's
slaves, its opcode register, its M-cycle counter, W and Z and what it shows
of IME all free, so none of them counts between instructions, and it proves
that the core settles in three passes a phase, and two more once the memory
drives the bus. An access at IE's address is left out: the core's own
register answers there, and the first run failed on it. Two planted faults
go with it, one in ceres's ADC and one in the core's SBC.

What costs is building the model, not solving it: a phase of the core
(settled twice, four passes each) takes Kani 13 s and about 0.9 GB to
build and 1.5 s to solve, and it grows in step with the phases. The first
runs were killed at 9 GB: the harness unrolled seven M-cycles where the
class takes one, and then settled 64 passes in the one. Now the M-cycle
count is a constant of the class, the settle has no early exit
(`NetCore::settle_within`: every pass runs, and the last must change
nothing), and a phase whose data bus the memory leaves as it was is settled
once. By these figures an instruction of two M-cycles does not fit under
the cap as one harness: the longer classes need a harness per M-cycle with
a relation inside the instruction, or an M-cycle's transcription of the
core held to `NetCore` by test, as `NetPipeline` is to `NetRender`.

They fit now, as the core settles each phase in one pass
(`NetCore::settle_once`). The co-simulation showed why that can be: in
5.37 million settles nothing changed after the first pass, so of the three
passes a phase one did the work, one confirmed it and one was spare. Kani
did not take it from every related state at first, and two things were in
the way. The decoder's cache key moved in phase A's second pass (the first
moves the fetched opcode into the opcode register, the second decodes it),
though nothing else did; the key follows from the sequencer's fields, so
`settled` no longer compares it, which leaves `NetChip`'s settle as it was
(the full replay, 445 traces and 2.36 billion phases, finds no
difference). And from any state a second pass moves many things: the
transcription evaluates its parts in an order that is right once the core
is consistent. What holds is local, and that is what the instruction
harness needs: from a core settled in the phase before, with the NMI's
latches at rest, a phase's edges and one pass settle it, and so does one
pass once the memory drives the bus; a second pass changes neither the
core nor what it gives out (`sm83-settles-in-one-pass`, sixteen harnesses,
10 to 15 s each). The core between instructions is settled in phase H, so
by induction every phase's one pass is the settle, and the instruction
harness runs one pass a phase, unconfirmed; the co-simulation still
confirms each. The harness also builds what the relation pins into the
core, rather than assuming it, so that Kani folds it.

`netlist_sm83_alu_a_r` takes 47 s where it took 210, and
`netlist_sm83_ld_r_d8`, LD r,d8 in two M-cycles, the first longer class,
75 s; the CPU's 18 harnesses run one at a time in 6 minutes, 5.2 GB at the
most. Each M-cycle adds about 1.1 GB, so the classes of three and four
M-cycles should fit, and CALL's six would be near the cap.

CALL's did not fit at first: Kani was killed at 9 GB. What made it fit is
that the core's clocks change only in phases A, B, E and G. C and D give
it B's clocks again, F gives E's and H gives G's, and with the same clocks
and the same bus a settled core has nothing to move. The instruction
harness therefore passes over C, D, F and H (`relation::repeats_clocks`): it
keeps the phase before's outputs and asserts that the bus is the same
too. The co-simulation still settles them, and the four lemma harnesses
`netlist_sm83_settles_repeating_*` prove that nothing moves in them. With
that, ALU A,r takes 2.6 GB, PUSH no longer needs 7.4 GB, and CALL's six
M-cycles take 6.3 GB.

So every instruction ceres compares has a harness: 37 classes, which a
script checked against the opcodes and M-cycle counts of the
co-simulation's survey. A conditional class (JR, JP, CALL, RET cc) and the
CB prefix's classes take a harness per count. Each asserts that ceres's
count is one of the class's and assumes the harness's own, so that between
them they take every run. The 57 CPU harnesses (37 classes, 20 lemmas) run
one at a time in 39 minutes, from 30 s (one M-cycle) to 115 s (CALL), and a
third planted fault goes with them: CALL pushing the wrong return address.

The first full run failed RETI and the class of DI and EI, on IME. The
harness widened ceres's state to any `ime_toggle` (an EI just before) but
called `exec` alone. `run` applies that toggle before it executes an
instruction. After EI, then, DI left `ime ^ ime_toggle` set where ceres
clears it, and RETI the other way round. The co-simulation starts every
instruction with no toggle, so it never met that state. The harness now
takes the toggle as `run` does (`Sm83::take_ime_toggle`, which `run`
calls too), and both pass.

Interrupts are left out of those harnesses (`sm83-no-interrupt`). The core
decides an interrupt's entry in the data phase of the M-cycle that fetches
the next opcode, and ceres at the start of its step, before that fetch.
The two are the same edge: the core's request latch is open in phases A to
D and closes as E starts, and ceres's M-cycle starts at the netlist's E
(`mapping-m-cycle-at-e`). So both act on IF as that edge finds it.

A second co-simulation, `interrupts_agree_with_the_core`, holds them to
that. IF's lines are an input, rising as some M-cycle's phase E starts,
with IE and IME random. Ceres runs up to eight instructions from random
memory, a step at a time as the emulator does: EI's delay, the check
before the fetch, the dispatch. The core runs as many M-cycles. Each
M-cycle's access and each acknowledge must be the same. Of 49,971 runs,
8,029 dispatch an interrupt and none differ. That includes 128 in which the
dispatch's push lands on IE and takes the request away, so the core
acknowledges nothing and jumps to 0, as ceres does. IE answers at its own
address there; runs that touch IF's (29) are left out, as IF is its own
block. Two deliberate breaks show the test can fail: ceres finding IF an
M-cycle late (4,997 runs differ) and a wrong vector (4,407).

What the core looks like where a step's first M-cycle ends, surveyed by
that co-simulation, splits cleanly. Where ceres dispatches, the core is
`entering`, its registers ceres's with PC one on (its fetch moved PC; the
dispatch's first read did not). Where ceres fetches, it is not, and its
request latches can hold a request when IME is off, or set but not yet
shown (EI's delay). So the relation between instructions leaves the
latches free, but for a request with IME set and shown, which is an entry
(`relation::takes_interrupt`), and a second relation, `relation::entry_begins`,
holds where an entry begins. Both hold after every step of every run.

Kani then takes interrupts from every state. Every instruction harness
gets IF's lines free in each M-cycle, changing as phase E starts, with the
latches free at the start, and must end in `entry_begins` where ceres's
next step would dispatch (IME set before EI's toggle, and IF and IE sharing
a request as the fetch's E edge finds them), else in `boundary`, with no
acknowledge on the way. A new harness, `netlist_sm83_interrupt_entry`,
takes the entry from there: ceres's dispatch after its first read, and the
fetch at the vector, against the core's next five M-cycles, with any lines
from IF, and pushes anywhere but IF's address (they may write IE).
Accesses and acknowledges agree, and `boundary` holds at the vector's
opcode. The one-pass lemmas now take IF's lines too. `sm83-no-interrupt`
is split into `sm83-requests-at-e` (the lines change only at E, and the
CPU does not access IF) and `sm83-not-halted`.

On the way, the harness's bus and then the co-simulation's had ceres find
IF a half M-cycle late in the dispatch's last M-cycle: they ignored
ceres's `defer(2)`, so a higher request rising there took the vector on
ceres's side only (172 runs once requests could rise twice). Ceres's own
bus is at an access's start when the access returns, and its dispatch
reads IF and IE there, before the two dots it defers to the acknowledge:
where the core's latch closes. With both test buses tracking that, the
difference went, and a planted fault that reads them after the two dots
(`dispatch-chooses-the-vector-late`) is caught.

All 107 harnesses pass, and the eight planted faults are caught. The free
lines cost little: ALU A,r takes 37 s, `CALL` 123 s where it took 115, the
entry 87 s, and the CPU's 58 harnesses 44 minutes. HALT and STOP are what
the CPU's comparison still leaves out.

HALT then joined the interrupts' co-simulation (a run in four starts on
one). Two things were missing from the comparison, not from ceres. The
chip stops the core's clocks while the core holds `halt_n` low (`NetChip`
takes `clk_ena` from it): without that, the check's inputs ran the core on
through HALT. With it, the core's clocks are its `halt_n` as the phase
before left it, as on the chip. And ceres keeps HALT in time, not in
accesses: its HALT reads the next opcode and drops that read's time, so
the read and the fetch after it share an M-cycle, and a halted step
advances four dots with no access, sampling IF two dots in (at its start
in the first step after HALT). The co-simulation's bus now keeps ceres's
time as `cpu_bus` does (accesses at their M-cycle's start, deferred dots,
`advance`, `drop_deferred`), places each access in the M-cycle its time
falls in (two in one must be the same), and finds IF by where the time
is. The relation between instructions leaves HALT's delayed step free:
it is still set after the HALT bug's fetch, and the next A edge overwrites
it before it is read.

Of 49,962 runs, 13,048 halt, 1,143 hit the HALT bug, 3,447 wake to the
next instruction and 3,484 to a dispatch, and none differ. Breaking
ceres's halted steps to sample IF at their start makes 6,028 runs differ;
leaving out the HALT bug, 990.

Kani then takes HALT from every state, in four harnesses that follow
ceres's own code. Ceres's step is split, without a change in what it does
(the hardware tests and both co-simulations agree): `Sm83::begin` is the
step up to its instruction, which `sample` (the halted step's time and its
sample of IF) and `choose` (EI's toggle, the wake-up, the dispatch or the
fetch) make up. The instruction and entry harnesses now end through
`begin` too, rather than through a copy of its decision, and the
harnesses' memory keeps ceres's time as the co-simulation's does.

- `netlist_sm83_halt`: from HALT fetched, ceres executes it and the next
  step up to its instruction, which share HALT's M-cycle; the core runs
  one. Both halt (`relation::in_halt`), or with a request pending (the HALT
  bug) the next instruction or an entry begins, PC not moved on.
- `netlist_sm83_halted_from_halt` and `netlist_sm83_halted`: a halted
  M-cycle, from the core halting or halted. With no request both stay
  halted; with one, ceres has sampled it and the core latched it
  (`relation::waking`).
- `netlist_sm83_wake`: from there, ceres's choice and the core's next
  M-cycle: the next instruction or an entry begins.

As one harness, the halted step with its wake-up was killed at the 9 GB
cap twice: the core's clocks restart inside the M-cycle on a condition
the solver must carry. Split at ceres's sample, each piece takes 20 to 35
seconds and at most 3 GB. Three facts came out of the counterexamples,
each an unreachable state the first relations let in. A halted core holds
no request: with its clocks stopped, `data_phase` stays low and its
request latch is open the whole M-cycle, so it ends holding what ceres's
halted step sampled. The shown IME is its latch's while halted (it catches
up as HALT's M-cycle ends, and nothing changes it after). And ceres's EI
toggle is clear while halted, as the step that fetched HALT took it. Each
is pinned in the relation, and the harness before proves it. Two planted
faults go with them: HALT without its bug, and halted steps that sample IF
at their start.

Two things the halted harnesses brought in cost the others. With the
clocks taken from the core's `halt_n`, the clocks of a phase are something
Kani computes rather than a constant, and the phases passed over (C, D, F,
H) stopped folding: `CALL` went past the 9 GB cap. So a harness says
whether the core may halt (`Net::may_halt`); where it may not, each phase
asserts that `halt_n` stays high, and the clocks stay constant. `CALL` takes
7.4 GB that way (141 s). And the one-pass lemmas now take the clocks too, changing
only between A and B (the halt latch changes in A's pass), with the core
not stopped and HALT's step never sampled with a CB prefix pending: the
halt it sets clears the prefix, a second pass, but the step is sampled only
in HALT's M-cycle, which ends where the relations pin the prefix clear.

STOP is what the CPU's comparison leaves out (`sm83-not-stopped`): it
stops the oscillator, so its step and wake-up belong to the clock block's
and the joypad's composition as much as to the CPU.

All 111 harnesses pass, and the ten planted faults are caught; the CPU's
62 harnesses take 50 minutes, the four HALT ones 17 to 32 seconds each.

The second spike is a CPU access to VRAM. `ceres-netlist`'s
`tests/vram_gate.rs` runs the 43 ROMs that read and write VRAM around
mode 3 (Gambatte's `vram_m3` for the DMG, gbmicrotest's `vram` ROMs) on
`NetChip` and tallies each access by mode 3's level as each phase of its
M-cycle ends, against what became of it. Every access follows one rule: a
write lands if mode 3 is off as E, F or G ends (the write strobe's phases),
and a read takes VRAM's byte if mode 3 is off as H ends.

| Mode 3 in A to H | Reads           | Writes                |
| ---------------- | --------------- | --------------------- |
| `00000000`       | 20 through      | 14,390 through        |
| `00000111`       | 4 blocked       | 890 through           |
| `01111111`       | 1 blocked       | 1 blocked             |
| `11000000`       | 1 through       | none                  |
| `11110000`       | 3 through       | 1 through             |
| `11111100`       | 1 through       | none                  |
| `11111111`       | 10 blocked      | 5,425 blocked         |

(479,587 more writes do not tell: the byte was there already.) Mode 3
rises at the edge that starts F on these lines, so the write of that
M-cycle lands and its read does not, which ceres has as a read blocked
before a write (`OAM_SCAN_UNLOCK_INDEX`); the rise at B's edge is one line
only, probably line 0 after the LCD is turned on. Mode 3 falls at the edge
that starts C, E or G here (A's is the fourth of that parity), where the
rule lets a read and a write through alike. So the proof of an access
needs, of mode 3, its level at two points of the M-cycle and no more, and
the edges at which it can change. What the ROMs do not cover: a write in
an M-cycle where mode 3 falls at C's or G's edge, and any access where it
falls at A's; a sweep ROM (SCX 0 to 7 against a write and a read a cycle
apart) would fill the table.

`probes/vram_sweep.asm` is that ROM (`make build/vram_sweep.gb`), and the
four tallies now run it: it reads and writes VRAM (8010) and OAM (FE9E)
across mode 3's end, SCX 0 to 3 moving the end a dot at a time through
the four alignments it can fall on and a NOP sled the access an M-cycle at
a time, ten M-cycles from 3 before the end, every other line from mode 2's
interrupt (HALT, IME off), twice: without sprites and with tall sprites at
X 167 on every line. On the netlist the writes where mode 3 falls at C's
and at G's edge now appear (`11000000` and `11111100`, both landing, as the
rule has it), with OAM's the same, and every access follows the rules. A
fall at A's edge leaves an access's M-cycle with mode 3 off throughout and
the one before with it on throughout: the rule's plain cases, so nothing
was missing there.

Ceres follows the rule. `ceres-test-runner`'s `tests/vram_gate.rs` runs
the same ROMs on ceres, with the PPU trace's CPU accesses to VRAM, the
locks' changes and the timing unit's end of mode 3, and puts the netlist's
mode 3 on ceres's clock by the mappings: it rises at h = 154 and falls
two half dots after ceres's mode 3 ends. That is a half dot more than
`mapping-mode3-end` says of mode 0: render's mode 3 latch (XYMU) clears
the edge after mode 0 rises, through VOGA, on all 58,663 lines of the
netlist's runs. In line 0 after the LCD is turned on, accesses fall at h = 2
until the resync, and mode 3 rises at h = 160 (it falls as on the other
lines, on ceres's clock). All 1,388,944 accesses follow the rule, 354,687
of them with the LCD off and 39,833 in VBlank. The reads' patterns are the
netlist tally's, ROM by ROM.
(The first version left the trace's lines to the accesses, and then held a
whole frame after the boot ROM's LCD-on as its line 0.) A late read lock,
planted at the scan's end, fails the test.

The trace also shows where ceres's locks change. On the 70,098 visible
lines, the read lock comes on 9 half dots before mode 3 rises (OAM scan
index 37), the write lock 1 before, and both come off 2 before its end,
which is always odd. On the 74 first lines both come on at h = 159. At those
positions the test holds ceres's locks to the rule for every end of mode 3
and every access on the line's D edges, not only those the ROMs reach. They
agree: ceres's lock and the netlist's window part only at half dots no
access falls on (a write lock 1 early, a read lock 5 early and 1 late). So
ceres's VRAM gate is the netlist's, given the mappings and these lock
positions, which the PPU's state machine sets and the trace measured.

The positions of both gates' locks on the lines after the first are now
proved from ceres's code (`ppu::display::proofs`), counted in units as
the trace counts them. Kani: from the scan's step for sprite 36, with any
number of objects found, the locks change twice and nowhere else, 18 units
before mode 3's loop starts (VRAM's read lock on, OAM's write lock off)
and 10 before (all on) (`cpu_locks_at_scan_end`, 5 s); as the loop ends all
four fall, and the timing unit's mode 3 ends 2 units later
(`cpu_locks_at_mode3_end`, 2 s). A test runs each line whole, from its
start to the next line's, mode 3 included, on every line, every LCDC with
the LCD on and four kinds of OAM (73,728 lines, 0.9 s): the locks change
only at units 6 and 8 (OAM's read lock, then its write lock: h = 903 and
905 of the line before), 160 and 168 (h = 145 and 153), and 2 units before
`HBlankStart`; the loop starts at 178 (h = 163, `mapping-mode3-start`).
Those are the layouts the OAM and VRAM gate tests measured. VBlank's states
write no lock. Kani could not take the whole line: 180 units of the display
with symbolic registers passed 9 GB, and a symbolic line length alone, or a
symbolic sprite match (the store's insertion), cost 6 GB in a few units. A
sprite's match reaches only the object store, by the types
(`scan-match-only-in-the-store`). The proofs take no line cut off at 456
dots (`dmg-lines-not-cut`, proved for the lines mode 3's relation covers
with the lead-in restarted at most seven times, `lead-in-restarts-few`,
measured): ceres's abort skips `mode3_done` and the next line's scan, so
its locks would stay on.

The test found lines no gate ROM has: 256 whose timing unit sees mode 3
end early, at a mode 0 pulse (a sprite at X 167, the WX 166 glitch:
`sprite-at-167-mode-0-pulse`). Ceres's locks fall 2 units before
`HBlankStart` there too, 12 units after the pulse on a sprite fetch, but
the gate tests place the netlist's fall from the first end they see, the
pulse. On the netlist the latch holds through the pulse: `ceres-netlist`'s
`tests/mode0_pulse.rs` runs Gambatte's 10 DMG ROMs with a sprite at X 167
(80 s), and on all 124 pulses render's mode 3 latch (XYMU) stays up and
falls 13, 35 or 109 edges later. So the netlist, as ceres, holds VRAM and
OAM to the real end, and on those lines the gate tests would place the
fall at the pulse. The sweep ROM's second pass settles it: the lockstep
oracle runs it on ceres and `NetChip` side by side, and all 208,693
accesses are the same, the writes read back in HBlank. The gate tests set
those lines apart (626 lines, 118 accesses), and leave them to the oracle
(`locks-with-mode-0-pulse`, measured). The WX 166 glitch, which also ends
ceres's mode 3 for the timing unit early, is in no ROM
(`locks-with-wx-166-glitch`, open).

Line 0 after the LCD is turned on, which has no scan, is proved too
(`cpu_locks_in_first_line`, 5 s, and a test of the whole line from
`write_lcdc` turning the LCD on, every LCDC and four kinds of OAM): OAM's
write lock comes on 14 units before the loop starts and all four 10
before, h = 155 and 159 with the loop at 169, the first lines' layout the
gate tests measured; they fall as on the other lines. (15 of the trace's
first lines also show an unlock at h = 1, most likely the trace's own: it
looks at the locks only while the display runs, so it still holds those
of the moment the LCD was turned off, which `lcd_off` unlocked.)

OAM's gate goes the same way. `ceres-netlist`'s `tests/oam_gate.rs` runs
93 ROMs (Gambatte's DMG `oam_access`, gbmicrotest's `oam` ROMs but the
DMA ones, Mooneye's `mem_oam` and `intr_2_oam_ok_timing`, AGE's DMG
`oam-read` and `oam-write`) and tallies each CPU access to FE00-FE9F by
what held OAM as each phase ended: the scan, mode 3, an OAM DMA, or
nothing. A write lands if OAM is free as E, F or G ends, as for VRAM, and
in the nanosecond between the scan and mode 3 (`oam-write-as-mode-3-starts`:
the 6 writes in an M-cycle where the scan ends and mode 3 starts all land).
A read takes FF unless OAM is free as G and H end, where OAM drives the
CPU's bus; it then takes OAM's first latches, which its read strobe opens
up to F. So where mode 3 still held OAM as F ended, the latches hold the
byte at render's address, the sprite store's index lines, not the CPU's
(`oam-read-as-mode-3-ends`): two reads, one of them the `FF` of
`postread_scx3_2`.

`ceres-test-runner`'s `tests/oam_gate.rs` puts the holders on ceres's
clock: the scan from h = 906 of the line before (the scan's line start)
to 154, none in line 0 after the LCD is turned on, and mode 3 as for VRAM.
Ceres's 2,820 accesses fall in the netlist tally's patterns, and all
follow the rule but those two reads, where ceres takes OAM's byte. On the
148,832 visible lines followed by a scan, ceres's write lock is on from
h = 905 of the line before to 145 (scan index 37), off up to 153 (the gap
before mode 3), on to 2 half dots before mode 3's end. Its read lock (a
DMG read meets the write lock too) is on from 903 of the line before to the
same end. On the 177 first lines both are on from 155. At those positions
the test holds the locks to the rule for every end of mode 3 and every
access position. A write lock kept on through the gap fails it at the 6
writes and at 340 positions. What the CPU's address on FExx does to the
scan during mode 2 is the OAM corruption bug, which dmg-sim's plain SRAM
cannot show: `cpu-does-not-address-oam` now rests on `oam-corruption-bug`.

## Ceres's bus side

Kani (`memory::bisim::netlist_bus_side`, 5 s) holds ceres's HRAM
and boot ROM to `NetBus` for the accesses the DMG decodes itself, which
never reach the cartridge's pins: from any HRAM, any boot ROM image and
either mapping, an M-cycle that reads or writes HRAM, FF50, the boot ROM's
0000 to 00FF while it is mapped, or an address of FF00 to FF7F that no
block decodes (`dmg-undecoded-io`) gives the same read and leaves HRAM and
the mapping the same. `memory::tests::dmg_map_is_the_netlists` checks that
ceres's DMG routes those addresses so, for every one of them.

The netlist showed two places where ceres had parted from it, both seen
only by code that runs while the boot ROM is mapped, which no test ROM
reaches:

- FF50 reads FE while the boot ROM is mapped: TEPU's bit 0 is driven onto
  the bus (YULA YAZA, ZUFA ZADO), the other bits are precharged. Ceres read
  FF. SameBoy reads `0xFE | boot_rom_finished`.
- A write to 0000 to 00FF while the boot ROM is mapped does not leave the
  chip (TULO TUTU gate the core's request), so the cartridge's MBC never
  sees it. Ceres passed it to the MBC. The CGB keeps that, with no netlist
  to say otherwise.

Ceres also read OPRI (FF6C) on the DMG while the boot ROM was mapped; the
DMG has no OPRI, and FF6C now reads FF there. The A/V hash (171 ROMs) is
the same before and after.

What a read of the cartridge bus gives is the board's byte as the pins
hold it at the start of G, or FF where nothing drives them (the pads'
pull-ups against the keeper); which byte the cartridge drives is the
board's, not the chip's, and the lockstep oracle compares it above.

## The model's races

`find-runts.sh` over the 513 gbmicrotest ROMs (24 minutes) found pulses under 10
ns at 35 signals that control storage, and over Mooneye's 54 DMG tests,
Mealybug's 32 ROMs and Gambatte's 1747 DMG ROMs (from tinyboot, 24 hours) at 22
more: 57 in all. Each pulse, and each delay of `rtl/` (its `after` clauses), was
then given a verdict in [races.toml](../verify/knowledge/races.toml) by a
variant of the model: a pulse filtered where it is taken (an inertial delay a
little longer than the pulse), a delay set to 0 and to twice its value or more.
The ROMs that show the pulse (86 gbmicrotest ROMs for a delay, with Gambatte's
23 `late_sizechange` ROMs for LCDC's) ran on the variant, and their bus traces,
frames and results were compared with the model's. Where a filter also delays
the signal, a variant that only delays it (a `transport` delay) tells the two
apart; for the pulses of the second sweep, the 225 ROMs that show them ran on
both, with the sound channels' outputs compared too.
`../verify/knowledge/knowledge.sh check` now finds no delay, and no pulse under
10 ns, without a verdict, and no fact on a width race without its race.

The table is the sweep's of 2026-10-27 to 29. Races found since, of the CGB
and of mode 3's writes, bring `races.toml` to
17<!-- @figure kb.races.order --> order races and
14<!-- @figure kb.races.width --> width races. The latest is the pipe
clock's (`pipe-clock-swallows-the-carry-dip`, 2026-12-18): SACU's fall waits
2 ns, which swallows the object match's dip as the pixel counter carries
(4.3 ns on dmg-sim, against SACU's 5.8 ns) and lets through LCDC's 3 ns cut;
the 23 `late_sizechange` ROMs and `ppu_win_vs_wx` are unchanged.

| Verdict | Races                                                        |
| ------- | ------------------------------------------------------------ |
| order   | 17: the flip-flops' tco, the CPU's bus timings (scaled by 0.8 and 1.2), the VRAM address drivers, the fetcher's flags and cycles at a fetch start or window start, the window's start flag, the sprite load, the sprite store's priority, OAM's read strobes and precharge, the interrupt boundary, the sound channels' volume ripple, frequency counter reload, envelope tick and length expiry, channel 1's load and stop |
| width   | 10: the cartridge address latches, LCDC's latch delay, the OAM write between the scan and mode 3, mode 0 after the LY = LYC flag, STAT's mode 2 into mode 3, STAT's OR at VBlank's start and at its end, the tile register at a window start, the timer's clock at a TAC write, a BGP or WX write against the pixel clock |

Three of the width races are new facts, all on hardware tests that the
model and ceres pass:

- `lcdc-write-latch-delay`: LCDC's latch opens 3 ns after the CPU's strobe.
  With it opened at once, Gambatte's `late_sizechange2_sp00_2`,
  `late_sizechange2_sp02_2` and `late_sizechange_sp00_4` show 3, not the
  DMG-08's 0; at 6 ns nothing changes. The same latch turns the window on
  and cuts the dot clock for those 3 ns, the pulse at `dot`, `clkpipe` and
  `segu` in 165 ROMs: filtered, `ppu_win_vs_wx` draws differently.
- `oam-write-as-mode-3-starts`: OAM is free for 1 ns between the scan's end
  and mode 3, and `oam_write_l1_c` writes in it. With no gap, or with OAM's
  `free` flag or write strobes filtered, the write is lost; with the data
  drivers at 3 ns instead of 1, it writes `FF`.
- `stat-or-at-vblank-start`: at line 144, LY = LYC's flag (one flip-flop
  after hclk) falls 1 ns before mode 1 (two flip-flops after it) rises, and
  IF's flag takes the rise of STAT's line after the dip. With the request
  filtered, 7 of Gambatte's `lycint143_m1irq`, `lycint_m1intirq` and
  `m1irq` ROMs miss the DMG-08's interrupt. At VBlank's end the DMG takes
  no such dip (`stat-or-at-vblank-end`).

The two STAT races are one rule (`stat-flag-takes-a-flip-flops-dip`). On
the die the OR of STAT's sources dips at both ends of VBlank: at the end,
mode 1 raises the mode 2 source through two gates (TOLU, TAPA); at the
start, mode 1 rises a flip-flop after LY = LYC's flag falls. IF's flag
takes the second dip and not the first. `probes/stat_dips.asm` reads the
flag across both: the model and ceres read 00 and 02, as the
DMG-08's tests show, and dmg-sim, whose delays come from the layout, 02 and
02. The timer's clock fits the same line (its pulse of two multiplexers is
not taken); the tile register at a window start does not (it takes a pulse
of one gate), and keeps its own rule.

Most of the second sweep's pulses come from the sound channels, and end
themselves: a counter's overflow reloads it, an envelope's tick resets
itself, the last count of a length expires it and stops its clock. Channel
1's pulses show in every ROM from tinyboot, which plays the boot sound.

The BGP and WX writes of `bgp-write-in-mode-3` and
`window-start-wx-written-every-line`, where the netlist draws a pixel off
the screenshots, do not move with the CPU's delays scaled by 0.8 or 1.2:
the model has no delay near its own that reaches the hardware's outcome.
