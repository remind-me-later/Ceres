# Ceres

*How-to guide: building and running Ceres. It also holds reference (the key
bindings, the folders), to be split out.*

[![Test](https://github.com/remind-me-later/Ceres/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/remind-me-later/Ceres/actions/workflows/test.yml)
[![codecov](https://codecov.io/gh/remind-me-later/Ceres/branch/main/graph/badge.svg)](https://codecov.io/gh/remind-me-later/Ceres)

Some kind of GameBoy/Color emulator written in rust.

![logo](media/logo/ceres.webp)

## Screenshots

<p align="center" width="100%">
    <img width="25%" alt="Tetris" src="media/screenshots/tetris.webp">
    <img width="25%" alt="Pokémon Silver" src="media/screenshots/poke_silver.webp">
    <img width="25%" alt="Pokémon Crystal" src="media/screenshots/poke_crystal.webp">
    <img width="25%" alt="Zelda Link's Awakening" src="media/screenshots/links_awakening.webp">
    <img width="25%" alt="Zelda Oracle of Ages" src="media/screenshots/oracle_of_ages.webp">
</p>

## Frontends

The emulator has several frontends, the most complete and recommended is the
`gtk4` one. Other options are:

- `winit` a minimal cli frontend, shows an image but doesn't have any GUI,
  should work on Windows, Mac and Linux.
- `egui` uses the closs-platform `egui` library, should work on Windows, Mac and
  Linux.
- `gtk4` uses the `gtk4` toolkit, should work on Linux.

## Build

Required:

- [RGBDS toolchain](https://rgbds.gbdev.io/): To build GameBoy boot roms.

To build:

- After cloning the repo run `git submodule update --init --recursive`.
- Enter the `gb-bootroms` directory and `make`.
- In `Cargo.toml` select the frontend. For example, in case you want the gtk4
  frontend use `default-members = ["ceres-gtk"]`, the other options are
  `ceres-egui` and `ceres-winit`.
- In the root directory `cargo build`

### With Nix

`flake.nix` has every tool the repository uses, `hdl/` and `lean/`
included, at versions `flake.lock` pins: `nix develop`, or `direnv allow`
once for `.envrc`. Then, the first time:

- Nothing for Rust: rustup installs the version `rust-toolchain.toml` pins,
  with llvm-tools for coverage, on first use.
- For the Kani proofs, `cargo install --locked kani-verifier --version
  0.68.0` and `cargo kani setup`. On NixOS, Kani's CBMC needs
  `programs.nix-ld.enable = true`.

`verify/pure-shell.sh` checks that the shell, without your environment, has
every program the scripts call.

In Claude Code, a SessionStart hook (`.claude/hooks/devenv.sh`) gives every
command the dev shell, cached in `.direnv/claude-devenv.sh` and redone when
`flake.nix` or `flake.lock` changes, so commands need no `nix develop`
prefix. A session started before such a change keeps the old shell: run the
hook again, or start a new session.

## Quick start

- In the root directory `cargo run`.

## Key bindings

| Gameboy | Emulator |
| ------- | -------- |
| Dpad    | WASD     |
| A       | K        |
| B       | L        |
| Start   | M        |
| Select  | N        |

## Testing

The integration tests run the emulator on the ROMs of the
[Game Boy Test Roms](https://github.com/c-sp/gameboy-test-roms) collection
and check the registers, the serial output or the screen against the real
hardware's:

```sh
cargo test --package ceres-test-runner
```

| Suite                               | What it checks                                                                   | Passing      |
| ----------------------------------- | -------------------------------------------------------------------------------- | ------------ |
| Mooneye (and the Wilbertpol fork)   | CPU, timers, interrupts, OAM DMA, PPU timing, MBCs, boot state                   | 164 of 165   |
| Blargg                              | CPU instructions and timing, memory timing, interrupts, HALT bug, sound, OAM bug | 117 of 119   |
| SameSuite                           | APU, DMA, interrupts, PPU, SGB                                                   | 204 of 204   |
| Gambatte                            | LCD and STAT timing, timers, DMA, interrupts, HALT, sound                        | 4674 of 4674 |
| GBMicrotest                         | CPU, timer, DMA and PPU timing, to the cycle                                     | 480 of 482   |
| AGE                                 | LY, STAT, OAM and VRAM access, HALT, speed switch, mode 3 rendering              | 77 of 84     |
| Mealybug Tearoom Tests              | PPU registers changed in the middle of a line                                    | 66 of 89     |
| dmg-acid2, cgb-acid2, cgb-acid-hell | PPU rendering, pixel for pixel                                                   | 4 of 4       |
| Scribbltests, Turtle Tests          | STAT, LY=LYC and window timing                                                   | 14 of 14     |
| rtc3test, mbc3-tester               | MBC3 clock and banks                                                             | 12 of 12     |
| Little Things GB                    | First frame after the LCD turns on, joypad interrupt timing                      | 3 of 6       |
| BullyGB                             | Edge cases of the hardware                                                       | 1 of 2       |
| strikethrough                       | An OAM DMA quirk                                                                 | 3 of 3       |

A test is one ROM on one model, so a ROM that is checked on several models
counts once for each.

The tests that don't pass are marked `#[ignore]` in `ceres-test-runner/tests`,
each with its reason: most fail the same way in SameBoy, the reference Ceres
follows; a few are gaps (the MGB's OAM DMA quirk during HALT, seven Mealybug
ROMs not investigated yet); and 13 Mealybug ROMs have no reference screenshot
upstream.

## Documentation

- [Debugger](doc/debugger.md): a console debugger in the style of SameBoy's.
- [Tracing](doc/tracing.md): a per-instruction trace in Gameboy Doctor's
  format, to diff against other emulators.
- [Verification](doc/verification.md): how the oracle, the readable model,
  the transcriptions, the co-simulations, the Kani proofs and the Lean proofs
  fit together.
- [Facts](verify/knowledge/facts.toml): what is known about the hardware
  where the evidence is missing or contradictory, where ceres departs from
  the DMG-CPU B's netlist, or where a race decides, and what each rests on.
- [Hardware tests](doc/hardware-tests.md): what is left to measure on a
  real DMG or CGB.

## Folder organization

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
  [ceres-netlist/README.md](ceres-netlist/README.md)).
- `hdl` runs test ROMs on dmg-sim, the gate-level simulation of the DMG-CPU B
  netlist, as the reference for how the hardware behaves (see
  [hdl/README.md](hdl/README.md)).
- `verify/kani` runs ceres-core's Kani proofs and keeps their verdicts,
  `kani.sh` through the crate `ceres-kani` (see
  [verify/kani/README.md](verify/kani/README.md)); ceres-core's blocks hold
  their step relations (`relation.rs`), co-simulations (`cosim.rs`) and
  proofs (`bisim.rs`, `proofs.rs`).
- `verify/knowledge` is the knowledge base: the facts, the races, the rules
  and what the proofs assume, with the crate `ceres-knowledge` that checks
  them (see [verify/knowledge/README.md](verify/knowledge/README.md)).
- `lean` contains Lean proofs, built on the Kani proofs, that ceres's
  blocks are bisimilar to those transcriptions (see
  [lean/README.md](lean/README.md)).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for the development guide, code style,
and detailed testing instructions.

## Thanks

### Documentation

- [Pan Docs](https://gbdev.io/pandocs/)
- [Gameboy Bootstrap ROM](https://gbdev.gg8.se/wiki/articles/Gameboy_Bootstrap_ROM#Contents_of_the_ROM)
- [Gameboy Development Wiki](https://gbdev.gg8.se/wiki/articles/Main_Page)

### Tests

- [Game Boy Test Roms](https://github.com/c-sp/gameboy-test-roms)

### Reference

- [Gameboy Emulator in C# 8](https://github.com/DaveTCode/gameboy-emulator-dotnet)
- [GoBoy](https://github.com/Humpheh/goboy)
- [Mooneye GB](https://github.com/Gekkio/mooneye-gb)
- [retrio/gb](https://github.com/retrio/gb)
- [SameBoy](https://github.com/LIJI32/SameBoy)
- [GiiBiiAdvance](https://github.com/AntonioND/giibiiadvance)
- [MetroBoy/GateBoy](https://github.com/aappleby/metroboy/tree/master)
- [Furrtek schematics](https://github.com/furrtek/DMG-CPU-Inside)
- [dmg-schematics](https://github.com/msinger/dmg-schematics) and
  [dmg-sim](https://github.com/msinger/dmg-sim), the netlist and the
  simulation of the DMG-CPU B that `hdl` uses as its reference

### Hardware

- [Game Boy hardware database](https://gbhwdb.gekkio.fi/), the parts found on
  opened consoles: [DMG](https://gbhwdb.gekkio.fi/consoles/dmg/),
  [MGB](https://gbhwdb.gekkio.fi/consoles/mgb/) and
  [CGB](https://gbhwdb.gekkio.fi/consoles/cgb/)
- [gb-schematics](https://github.com/Gekkio/gb-schematics), schematics of the
  boards (DMG, MGB, MGL, SGB, AGS), measured from real ones
