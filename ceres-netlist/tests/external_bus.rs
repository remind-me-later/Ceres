//! What the board's devices (the cartridge, work RAM) see of the CPU's
//! accesses, on `NetChip`.
//!
//! ROMs that read and write work RAM, the cartridge's RAM and the mapper's
//! registers run from the power-on, and every M-cycle (E to the next D) is
//! held to the rule ceres-core's bus side takes (`memory::relation`'s
//! `board_op`, which Kani proves of the bus side's phases):
//!
//! - a CPU read of the cartridge or work RAM shows its address on the pins
//!   as F ends, the board's devices addressed (A15 low, or the chip select),
//!   and takes in H what the board drives for those pins;
//! - a CPU write of them makes /WR rise once in the M-cycle, as H starts,
//!   with its address and byte on the pins before;
//! - any other M-cycle makes /WR rise nowhere.
//!
//! The M-cycles of an OAM DMA on the external bus are left out: it drives
//! the pins (fact `dma-reads-external-bus-held`).
//!
//! `cargo test -p ceres-netlist --release --test external_bus -- --ignored
//! --nocapture`

#![expect(
    clippy::print_stderr,
    reason = "a test, which reports what it compared"
)]

use {
    ceres_netlist::{Phase, bus::BusPins, chip::ChipInputs, run::Run},
    std::{fs, path::Path},
};

/// The edges each ROM runs: 0.5 s of the 4 MiHz crystal's half periods.
const EDGES: u64 = 4_200_000;

/// The board's devices are addressed: the cartridge's ROM (A15 low), or
/// what the chip select enables.
const fn addressed(pins: BusPins) -> bool {
    (pins.a & 0x8000 == 0) || !pins.cs_n
}

/// The access leaves the chip for the board, once the boot ROM is unmapped:
/// not VRAM, nor FE00 to FFFF.
const fn on_board(addr: u16) -> bool {
    (addr >> 13 != 0b100) && (addr >> 9 != 0x7F)
}

#[derive(Default)]
struct Tally {
    reads: u64,
    writes: u64,
    others: u64,
    wrong: Vec<String>,
}

/// An M-cycle from E: the pins as F ended and what the board drove for
/// them, the /WR rises with the pins before each, and the CPU's access.
#[derive(Default)]
struct Window {
    f_pins: Option<BusPins>,
    f_drive: Option<u8>,
    rises: Vec<(Phase, BusPins)>,
    access: Option<(bool, u16, u8)>,
    read: Option<u8>,
    dma: bool,
}

fn check(name: &str, w: &Window, tally: &mut Tally) {
    if w.dma {
        return;
    }
    let mut wrong = |what: String| {
        if tally.wrong.len() < 20 {
            tally.wrong.push(format!("{name}: {what}"));
        }
    };
    match w.access {
        Some((false, addr, _)) if on_board(addr) => {
            tally.reads += 1;
            let shown = w
                .f_pins
                .is_some_and(|p| addressed(p) && !p.rd_n && (p.a == addr));
            if !shown {
                wrong(format!("read {addr:04X}: pins in F {:?}", w.f_pins));
            }
            if w.read != w.f_drive {
                wrong(format!(
                    "read {addr:04X}: took {:?}, board drove {:?}",
                    w.read, w.f_drive
                ));
            }
            if !w.rises.is_empty() {
                wrong(format!("read {addr:04X}: /WR rose"));
            }
        }
        Some((true, addr, val)) if on_board(addr) => {
            tally.writes += 1;
            let once = matches!(w.rises.as_slice(),
                [(Phase::H, p)] if addressed(*p) && (p.a == addr) && (p.d == val));
            if !once {
                let rises: Vec<_> = w.rises.iter().map(|(_, p)| (p.a, p.d)).collect();
                wrong(format!(
                    "write {val:02X} to {addr:04X}: /WR rose at {rises:04X?}"
                ));
            }
        }
        _ => {
            tally.others += 1;
            if !w.rises.is_empty() {
                wrong(format!("{:04X?}: /WR rose", w.access));
            }
        }
    }
}

fn run(name: &str, rom: Vec<u8>, boot_rom: Vec<u8>, tally: &mut Tally) {
    let mut run = Run::new(rom, boot_rom);
    let mut window = Window::default();
    let mut wr_n = true;
    let mut pins_before = run.chip.bus.before.pins;
    for _ in 0..EDGES {
        run.edge += 1;
        let pins = ChipInputs::board(run.edge);
        let events = run.chip.edge(pins, &mut run.memories);
        let phase = run.chip.clocks.phase();
        let bus = events.bus.pins;
        if matches!(phase, Phase::E) {
            if run.chip.bus.unmapped {
                check(name, &window, tally);
            }
            window = Window::default();
        }
        window.dma |= run.chip.dma.run;
        if !wr_n & bus.wr_n {
            window.rises.push((phase, pins_before));
        }
        if matches!(phase, Phase::F) {
            window.f_pins = Some(bus);
            window.f_drive = run.memories.board.drive(&bus, false);
        }
        if matches!(phase, Phase::H)
            && events.clocks.data_phase
            && (events.core.rd || events.core.wr)
        {
            window.access = Some((events.core.wr, events.core.addr, events.core.db));
            window.read = events.read;
        }
        wr_n = bus.wr_n;
        pins_before = bus;
    }
}

#[test]
#[ignore = "needs the test ROMs and dmg-sim's boot ROM"]
#[expect(clippy::expect_used, reason = "a test, which needs its files")]
fn the_board_sees_the_cpu_s_accesses() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let boot_rom =
        fs::read(root.join("external/reference-implementations/dmg-sim/boot/quickboot.bin"))
            .expect("dmg-sim's quick boot ROM");
    let mut roms = Vec::new();
    for dir in [
        "external/test-roms/blargg/cpu_instrs/individual",
        "external/test-roms/blargg/mem_timing/individual",
    ] {
        for entry in fs::read_dir(root.join(dir)).expect("the ROMs' folder") {
            let path = entry.expect("an entry").path();
            if path.extension().is_some_and(|e| e == "gb") {
                roms.push(path);
            }
        }
    }
    roms.sort();
    assert!(!roms.is_empty(), "no ROMs");
    let mut tally = Tally::default();
    for rom in &roms {
        let name = rom.file_name().expect("a name").to_string_lossy();
        run(
            &name,
            fs::read(rom).expect("a ROM"),
            boot_rom.clone(),
            &mut tally,
        );
    }
    eprintln!(
        "{} ROMs: {} reads and {} writes of the board, {} other M-cycles",
        roms.len(),
        tally.reads,
        tally.writes,
        tally.others
    );
    for line in &tally.wrong {
        eprintln!("{line}");
    }
    assert!(tally.wrong.is_empty(), "M-cycles against the rule");
    assert!(
        (tally.reads > 0) && (tally.writes > 0),
        "no access of the board"
    );
}
