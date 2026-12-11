//! The PPU's register latches on `NetChip`, as the CPU sees them: from the
//! power-on, LCDC, SCY, BGP, OBP0, OBP1, WY and WX hold at each M-cycle what
//! they held before it, or the byte the CPU's last write of the address put
//! there, and a read takes that byte (`mapping-render-registers`). It also
//! tallies the phase each latch changes in.
//!
//! The ROMs: Gambatte's `scy` and `dmgpalette_during_m3`, Mealybug's DMG PPU
//! ROMs and dmg-acid2.
//!
//! `cargo test -p ceres-netlist --release --test render_regs -- --ignored
//! --nocapture`

#![expect(
    clippy::print_stderr,
    reason = "a test, which reports what it compared"
)]

use {
    ceres_netlist::{Phase, run::Run},
    std::{
        collections::BTreeMap,
        fs,
        path::{Path, PathBuf},
    },
};

/// The edges each ROM runs: 0.29 s of the 4 MiHz crystal's half periods.
const EDGES: u64 = 2_437_000;
const REGISTERS: [u16; 7] = [0xFF40, 0xFF42, 0xFF47, 0xFF48, 0xFF49, 0xFF4A, 0xFF4B];

/// What was compared.
#[derive(Default)]
struct Tally {
    writes: u64,
    reads: u64,
    mcycles: u64,
    broken: u64,
    /// How often each register's latch changed in each phase.
    changes: BTreeMap<(u16, u8), u64>,
}

fn held(run: &Run, addr: u16) -> u8 {
    if addr == 0xFF40 {
        run.chip.control.lcdc
    } else {
        run.chip.render.read(addr).unwrap_or(0)
    }
}

/// A ROM's run, tallied.
fn run(rom: Vec<u8>, boot_rom: Vec<u8>, tally: &mut Tally) {
    let mut run = Run::new(rom, boot_rom);
    let mut expected = REGISTERS.map(|addr| held(&run, addr));
    let mut latched = expected;
    for _ in 0..EDGES {
        let access = run.step();
        let now = REGISTERS.map(|addr| held(&run, addr));
        for ((addr, new), old) in REGISTERS.into_iter().zip(now).zip(latched) {
            if new != old {
                *tally
                    .changes
                    .entry((addr, run.chip.clocks.phase() as u8))
                    .or_default() += 1;
            }
        }
        latched = now;
        if let Some(access) = access
            && let Some(i) = REGISTERS.iter().position(|&a| a == access.addr)
            && let Some(byte) = expected.get_mut(i)
        {
            if access.write {
                *byte = access.value;
                tally.writes += 1;
            } else {
                tally.reads += 1;
                tally.broken += u64::from(access.value != *byte);
            }
        }
        if matches!(run.chip.clocks.phase(), Phase::B) && run.mcycle.is_some() {
            tally.mcycles += 1;
            tally.broken += u64::from(now != expected);
        }
    }
}

#[expect(clippy::expect_used, reason = "a test, which needs its files")]
fn roms(root: &Path) -> Vec<PathBuf> {
    let mut roms = Vec::new();
    for (dir, wanted) in [
        ("external/test-roms/gambatte/scy", "dmg08"),
        ("external/test-roms/gambatte/window", "dmg08"),
        ("external/test-roms/gambatte/dmgpalette_during_m3", "dmg08"),
        ("external/test-roms/mealybug-tearoom-tests/ppu", ""),
        ("external/test-roms/dmg-acid2", ""),
    ] {
        for entry in fs::read_dir(root.join(dir)).expect("the ROMs' directory") {
            let path = entry.expect("a ROM").path();
            let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("");
            let is_rom = path
                .extension()
                .is_some_and(|ext| ext == "gb" || ext == "gbc");
            if is_rom && name.contains(wanted) {
                roms.push(path);
            }
        }
    }
    roms.sort();
    roms
}

#[test]
#[ignore = "needs the test ROMs and dmg-sim's boot ROM"]
#[expect(clippy::expect_used, reason = "a test, which needs its files")]
fn render_registers_hold_what_the_cpu_wrote() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let boot_rom =
        fs::read(root.join("external/reference-implementations/dmg-sim/boot/quickboot.bin"))
            .expect("dmg-sim's quick boot ROM");
    let roms = roms(&root);
    assert!(!roms.is_empty(), "no ROMs");

    let mut tally = Tally::default();
    for rom in &roms {
        run(fs::read(rom).expect("a ROM"), boot_rom.clone(), &mut tally);
    }

    eprintln!(
        "{} ROMs: {} writes, {} reads, {} M-cycles, {} broken",
        roms.len(),
        tally.writes,
        tally.reads,
        tally.mcycles,
        tally.broken
    );
    for ((addr, phase), count) in &tally.changes {
        eprintln!("{addr:04X} changed in phase {phase}: {count}");
    }
    assert!(tally.writes > 0, "no write compared");
    assert_eq!(tally.broken, 0, "a register held something else");
}
