# The hardware oracle and the readable model

*Explanation: the hardware oracle and the readable model.*

The reference for how the Game Boy's hardware behaves is the chip itself,
the DMG-CPU B, at the level of its logic cells:

- [dmg-schematics](https://github.com/msinger/dmg-schematics) (the submodule
  `external/docs/dmg-schematics`) is its netlist, traced from the die by
  Michael Singer: which cells there are, and how the wires connect them,
  with their length on the die.
- [dmg-sim](https://github.com/msinger/dmg-sim) (the submodule
  `external/reference-implementations/dmg-sim`) is the same author's
  SystemVerilog simulation of that netlist, run with Icarus Verilog: what
  each cell does, and its delays, computed from the transistor widths and
  the wire lengths, and fitted to measurements of a real chip.

This directory runs test ROMs on dmg-sim, unchanged, with probes of ours
compiled in next to it, and records what the netlist does. It is the oracle
for ceres and for [the readable model](#the-readable-model): VHDL that
describes the same hardware block by block, written to be read.

## Probes

The probes in `oracle/` are SystemVerilog modules that reach into dmg-sim by
hierarchical names. They do not change the simulation.

- `probe_pins.sv` traces the pins (`+PINS_FILE=<path>`).
- `probe_phases.sv` samples the signals that the readable model is checked
  against, once per phase (`+PHASES_FILE=<path>`).
- `probe_results.sv` recognises how a test ROM reports its result, and ends
  the simulation as soon as it is known (`+TEST=<kind>`,
  `+RESULT_FILE=<path>`, `+SERIAL_FILE=<path>`): Mooneye's registers at
  `LD B,B`, gbmicrotest's bytes at `FF80` to `FF82` in high RAM, and
  Blargg's text on the serial port.

## Limits

These come from dmg-sim:

- As in its default build, OAM and wave RAM use a simplified SRAM: the OAM
  corruption bug and the wave RAM corruption of Blargg's dmg_sound test 10
  are not reproduced.
- When OAM DMA and the reading of OAM drive the OAM data lines at once,
  which the gates cannot resolve, dmg-sim's testbench forces the lines to
  the values it expects.
- The delays are a model, fitted to measurements of one chip.
- Icarus 13 has no string method `tolower`, which dmg-sim uses only for its
  event files; the build comments it out in its copy of dmg-sim.

## Die images

The photos of the chips' dies. None is stored in the repository.

| Chip | Image | Layer, size | By, licence |
| ---- | ----- | ----------- | ----------- |
| DMG-CPU B | [siliconpr0n.org/map/nintendo/dmg-cpu-b/single](https://siliconpr0n.org/map/nintendo/dmg-cpu-b/single/): `nintendo_dmg-cpu-b_mcmaster_mz_mit20x.jpg`, `nintendo_dmg-cpu-b_mcmaster_s1-1_mit20x.jpg` | 20x | John McMaster; the dies that dmg-schematics' overlay of the cells is drawn on |
| CPU CGB B | [CPU Graveyard](https://happytrees.org/dieshots/Nintendo_-_CPU_CGB_B), from [Siliconinsider's post](https://x.com/Siliconinsid/status/1599887576797585408) | top metal, 1000×1070 | Antoine Bercovici, CC BY-NC-SA 4.0 |
| CPU CGB C | [CPU Graveyard](https://happytrees.org/dieshots/Nintendo_-_CPU-CGB_C); [siliconpr0n's map](https://siliconpr0n.org/map/nintendo/cpu-cgb-c/) (`mz_5x`, `mz_10x`) and [page](https://siliconpr0n.org/archive/doku.php?id=ryancor:nintendo:cpu-cgb-c) | top metal, 2047×2160 on CPU Graveyard | Ryan Cornateanu, CC BY 4.0 |
| "CPU CGB B" (die label CYUH54) | [siliconpr0n's map](https://siliconpr0n.org/map/nintendo/cpu-cgb-b/): [`nintendo_cpu-cgb-b_poly_10x.jpg`](https://siliconpr0n.org/map/nintendo/cpu-cgb-b/single/nintendo_cpu-cgb-b_poly_10x.jpg) (directory `drdecap_poly_10x`) | polysilicon, 10x, 6045×7755 | Dr Decap; siliconpr0n's wiki is CC BY 4.0 |

siliconpr0n.org answers scripts with 403; its CGB pages and the
polysilicon image were fetched through the Internet Archive
(`web.archive.org/web/2024id_/<url>`). What the CGB's images show, and why
they cannot be traced, is in
[doc/hardware-tests.md](../doc/hardware-tests.md#what-the-die-photos-show-of-the-chips-blocks).

## The readable model

`rtl/` describes the chip in VHDL, one file per block, in the words of
what each block does rather than of its cells. It also describes the CGB's
chip, from the same blocks with the CGB's differences, which
[cgb.md](cgb.md) lists with their sources; the tables here are the DMG's.

| File               | Block                                                    |
| ------------------ | -------------------------------------------------------- |
| `clocking.vhd`     | the phases A to H of an M-cycle                          |
| `clocks.vhd`       | the clocks and the resets                                |
| `divider.vhd`      | the divider and DIV (FF04)                               |
| `timer.vhd`        | TIMA, TMA and TAC (FF05 to FF07)                         |
| `interrupts.vhd`   | IF (FF0F)                                                |
| `serial.vhd`       | the serial port (FF01, FF02)                             |
| `joypad.vhd`       | the joypad (FF00)                                        |
| `test_mode.vhd`    | the test pins and FF60                                   |
| `boot_rom.vhd`     | the boot ROM and FF50                                    |
| `high_ram.vhd`     | high RAM                                                 |
| `external_bus.vhd` | the cartridge bus, and the precharge of the data bus     |
| `dma.vhd`          | OAM DMA (FF46)                                           |
| `lcd_control.vhd`  | LCDC (FF40) and the PPU's resets                         |
| `lcd_timing.vhd`   | lines and frames: LX, LY, LYC, STAT, the LCD's sync pins |
| `oam_scan.vhd`     | the OAM scan (mode 2)                                    |
| `sprite_store.vhd` | the ten sprites of the line, and their X matchers        |
| `oam.vhd`          | OAM, its buses and its latches                           |
| `render.vhd`       | mode 3: the fetcher, the window, the shifters, the pixel |
| `vram_bus.vhd`     | the VRAM bus                                             |
| `apu_control.vhd`  | the APU's power, clocks and frame sequencer; the mixer   |
| `apu_ch1.vhd`      | channel 1: square wave with a sweep (FF10 to FF14)       |
| `apu_ch2.vhd`      | channel 2: square wave (FF16 to FF19)                    |
| `apu_ch3.vhd`      | channel 3: wave RAM (FF1A to FF1E, FF30 to FF3F)         |
| `apu_ch4.vhd`      | channel 4: noise (FF20 to FF23)                          |
| `sm83.vhd`         | the CPU core: its blocks, its data bus and the bridge    |
| `sm83_decoder.vhd` | the first decoder: the step of the instruction           |
| `sm83_control.vhd` | the second and third decoders: the control lines         |
| `sm83_sequencer.vhd` | the opcode, the M-cycles, HALT, STOP and IME           |
| `sm83_registers.vhd` | the registers and the buses that read them             |
| `sm83_idu.vhd`     | the IDU: increments and decrements of 16 bits            |
| `sm83_alu.vhd`     | the ALU and the flags                                    |
| `sm83_interrupts.vhd` | IE, the interrupts' priority and vectors              |
| `dmg_cpu_b.vhd`    | the chip: the blocks wired together, behind its pins     |

`dmg_cpu_b.vhd` has the chip's pins, as dmg-sim's `dmg_cpu_b` has them.

The model keeps time in phases: every edge of the 4 MiHz clock starts one,
and eight of them, A to H, make an M-cycle (`clocking.vhd`). Registers
change at those edges, or at the edges of the signals that clock them in
the chip; latches are latches. Each behaviour carries a tag that says where
it comes from: `@hw die:` names the cells of the netlist that it describes.
A flip-flop's output changes 1 ns after its clock's edge (`tco`), so that
every flip-flop clocked by an edge, or by a clock derived from it, sees
the values from before the edge, as in the chip. Where the chip's
behaviour depends on which of two signals arrives first within a phase (a
glitch), the model says so in a comment, with a delay (`after`) of the
size dmg-sim has; buses that keep their value when nobody drives them get
a driver delay of 1 ns, so that the glitches of the model's zero-delay
logic do not reach them.

## Elsewhere

- [how-to.md](how-to.md): running the oracle and the model, comparing
  ceres with them, checking the model and finding its races.
- [ceres-netlist/README.md](../ceres-netlist/README.md): the Rust
  transcriptions of the model's blocks, and how the replay of the
  model's traces checks them.
- [verify/knowledge/README.md](../verify/knowledge/README.md): the
  knowledge base, what the proofs assume, and the rules beyond the die.
- [verify/kani/README.md](../verify/kani/README.md): running the Kani
  proofs; [verify/kani/reference.md](../verify/kani/reference.md): their
  records and their planted faults.
- [doc/verification.md](../doc/verification.md): how the oracle, the
  model, the transcriptions and the proofs fit together.
