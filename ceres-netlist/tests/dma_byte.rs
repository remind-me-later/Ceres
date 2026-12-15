//! What the OAM DMA copies, on `NetChip`.
//!
//! Gambatte's DMG OAM DMA ROMs run from the power-on. For each M-cycle,
//! from E, in which the DMA copies a byte, the byte OAM holds at the copy's
//! place as the M-cycle ends is held to its source's byte: from VRAM
//! (8000 to 9FFF), VRAM's as the M-cycle started, what the line in Lean takes
//! (`Sketch/DmgDmaVram.lean`, `mapping-dma-vram-byte`); from elsewhere, the
//! board's as the DMA's write ends (G), where the bus side's claim has the
//! board read (`memory::relation`, `mapping-dma-external-read`), or FF where
//! the board drives nothing (a cartridge's RAM not enabled), as the CPU's
//! read of floating pins takes.
//!
//! An M-cycle whose CPU access meets the DMA's bus is left out, as the
//! proofs leave it out: VRAM's beside a DMA from VRAM (`AccK0`), the
//! cartridge's or work RAM's beside one from the board
//! (`cpu-board-access-beside-dma`), and the board's copy in the M-cycle
//! after that one where the board drives nothing: the pins keep the CPU's
//! byte, and the proofs claim nothing after a known difference. So is one with the CPU halted, where the
//! DMA's clock (`dma_phi`, the data phase's complement) stays high and the
//! DMA stops: the composition's DMA steps in every M-cycle
//! (`dma-one-run-per-m-cycle`). Mode 3 is not left out: the DMA's address
//! alone is on VRAM's lines then (`render::settle`'s `vram_delta`).
//!
//! `cargo test -p ceres-netlist --release --test dma_byte -- --ignored
//! --nocapture`

#![expect(
    clippy::print_stderr,
    reason = "a test, which reports what it compared"
)]

use {
    ceres_netlist::{bus::BusPins, clocks::Phase, run::Run},
    std::{
        fs,
        path::{Path, PathBuf},
        thread,
    },
};

/// The edges each ROM runs: 0.29 s of the 4 MiHz crystal's half periods.
const EDGES: u64 = 2_437_000;

/// OAM's byte at its place `dest` (0 to 159).
fn oam_byte(run: &Run, dest: u8) -> Option<u8> {
    let word = usize::from(dest >> 1);
    let oam = &run.chip.render.oam;
    if dest & 1 == 0 {
        oam.ram_even.get(word).copied()
    } else {
        oam.ram_odd.get(word).copied()
    }
}

/// Whether `addr` is VRAM's.
fn in_vram(addr: u16) -> bool {
    (0x8000..0xA000).contains(&addr)
}

/// What the board drives for a read of `addr` with the DMA's pins: its
/// address, the chip select on A15, the read strobe low.
fn board_byte(run: &Run, addr: u16) -> Option<u8> {
    let pins = BusPins {
        a: addr,
        d: 0xFF,
        rd_n: false,
        wr_n: true,
        cs_n: addr & 0x8000 == 0,
    };
    run.memories.board.drive(&pins, false)
}

/// What the runs found, by the copy's source (VRAM's, the board's): copies
/// like the source's byte, copies not; the board's copies where it drove
/// nothing; the M-cycles left out for the CPU's access, for the one before
/// it, and for the CPU halted; and VRAM's copies with no VRAM seen as the M-cycle started (the
/// source turned to VRAM's within it, by a write to FF46).
#[derive(Default, Clone, Copy)]
struct Tally {
    alike: [u64; 2],
    differ: [u64; 2],
    alike_mode3: u64,
    undriven: u64,
    left_out: [u64; 2],
    kept: u64,
    halted: u64,
    unseen: u64,
}

impl Tally {
    fn add(&mut self, other: Self) {
        for k in 0..2 {
            self.alike[k] += other.alike[k];
            self.differ[k] += other.differ[k];
            self.left_out[k] += other.left_out[k];
        }
        self.alike_mode3 += other.alike_mode3;
        self.undriven += other.undriven;
        self.kept += other.kept;
        self.halted += other.halted;
        self.unseen += other.unseen;
    }
}

/// A copy seen as phase G ended: its source and place, whether mode 3 was
/// on, the byte it is held to, and whether the board drove nothing.
#[derive(Clone, Copy)]
struct Copied {
    src: u16,
    dest: u8,
    mode3: bool,
    expected: Option<u8>,
    undriven: bool,
}

/// A ROM's run, tallied. `shift` moves the source the byte is held to (0 for
/// the rule; another value plants a fault).
fn run(rom: Vec<u8>, boot_rom: Vec<u8>, shift: u16) -> Tally {
    let mut tally = Tally::default();
    let mut run = Run::new(rom, boot_rom);
    // VRAM as the M-cycle started, while a transfer from VRAM is on.
    let mut vram_at_e: Option<Box<[u8; 0x2000]>> = None;
    let mut copy: Option<Copied> = None;
    let (mut cpu_vram, mut cpu_board, mut halted) = (false, false, false);
    // The M-cycle before left out a copy from the board for the CPU's access.
    let mut conflict_before = false;
    let mut before = Phase::D;
    for _ in 0..EDGES {
        let access = run.step();
        let phase = run.chip.clocks.phase();
        let entered = phase != before;
        before = phase;
        if let Some(access) = access {
            if in_vram(access.addr) {
                cpu_vram = true;
            } else if access.addr < 0xFE00 {
                cpu_board = true;
            } else {
                // The chip's own: OAM, I/O, HRAM.
            }
        }
        halted |= !run.chip.core_out.halt_n;
        if entered && matches!(phase, Phase::H) {
            copy = run.chip.dma.oam_write().map(|(src, dest)| {
                let at = src.wrapping_add(shift);
                let (expected, undriven) = if in_vram(src) {
                    let byte = vram_at_e
                        .as_ref()
                        .map(|vram| vram[usize::from(at & 0x1FFF)]);
                    (byte, false)
                } else {
                    let byte = board_byte(&run, at);
                    (Some(byte.unwrap_or(0xFF)), byte.is_none())
                };
                Copied {
                    src,
                    dest,
                    mode3: run.chip.render.mode3,
                    expected,
                    undriven,
                }
            });
        }
        if !(entered && matches!(phase, Phase::E)) {
            continue;
        }
        // The M-cycle before ended: hold its copy to its source's byte.
        if let Some(c) = copy.take()
            && run.booted
            && c.dest < 160
        {
            let k = usize::from(!in_vram(c.src));
            let conflict = if k == 0 { cpu_vram } else { cpu_board };
            let after = conflict_before;
            conflict_before = conflict && k == 1;
            if halted {
                tally.halted += 1;
            } else if conflict {
                tally.left_out[k] += 1;
            } else if after && c.undriven {
                tally.kept += 1;
            } else if let Some(expected) = c.expected {
                if oam_byte(&run, c.dest) == Some(expected) {
                    tally.alike[k] += 1;
                    if c.mode3 && k == 0 {
                        tally.alike_mode3 += 1;
                    }
                    if c.undriven {
                        tally.undriven += 1;
                    }
                } else {
                    tally.differ[k] += 1;
                }
            } else {
                tally.unseen += 1;
            }
        } else {
            conflict_before = false;
        }
        (cpu_vram, cpu_board, halted) = (false, false, false);
        let from_vram = run.chip.dma.source >> 5 == 0b100;
        vram_at_e = (run.chip.dma.enabled & from_vram).then(|| run.memories.vram.clone());
    }
    tally
}

/// The ROMs: Gambatte's DMG OAM DMA ROMs.
#[expect(clippy::expect_used, reason = "a test, which needs its files")]
fn roms(root: &Path) -> Vec<PathBuf> {
    let dir = root.join("external/test-roms/gambatte/oamdma");
    let mut roms: Vec<_> = fs::read_dir(dir)
        .expect("the ROMs' directory")
        .map(|entry| entry.expect("a ROM").path())
        .filter(|path| {
            let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("");
            name.contains("dmg08")
        })
        .collect();
    roms.sort();
    roms
}

/// The tally over every ROM, the source moved by `shift`, the ROMs shared
/// among threads.
#[expect(clippy::expect_used, reason = "a test, which needs its files")]
fn tally_all(shift: u16) -> Tally {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let boot_rom =
        fs::read(root.join("external/reference-implementations/dmg-sim/boot/quickboot.bin"))
            .expect("dmg-sim's quick boot ROM");
    let roms = roms(&root);
    assert!(!roms.is_empty(), "no ROMs");
    let threads = thread::available_parallelism().map_or(1, |n| n.get().min(8));
    let mut tally = Tally::default();
    thread::scope(|scope| {
        let handles: Vec<_> = (0..threads)
            .map(|t| {
                let (roms, boot_rom) = (&roms, &boot_rom);
                scope.spawn(move || {
                    let mut part = Tally::default();
                    for rom in roms.iter().skip(t).step_by(threads) {
                        part.add(run(fs::read(rom).expect("a ROM"), boot_rom.clone(), shift));
                    }
                    part
                })
            })
            .collect();
        for handle in handles {
            tally.add(handle.join().expect("a thread"));
        }
    });
    eprintln!(
        "{} ROMs, source moved by {shift}: from VRAM {} copies alike ({} in mode 3), {} not, {} \
         left out for the CPU's VRAM access, {} with no VRAM seen; from the board {} alike ({} \
         undriven, FF), {} not, {} left out for the CPU's access of the board, {} undriven after \
         one; {} left out for the CPU halted",
        roms.len(),
        tally.alike[0],
        tally.alike_mode3,
        tally.differ[0],
        tally.left_out[0],
        tally.unseen,
        tally.alike[1],
        tally.undriven,
        tally.differ[1],
        tally.left_out[1],
        tally.kept,
        tally.halted
    );
    tally
}

#[test]
#[ignore = "needs the test ROMs and dmg-sim's boot ROM"]
fn dma_copies_its_sources_byte() {
    let tally = tally_all(0);
    assert!(
        tally.alike[0] > 0 && tally.alike[1] > 0,
        "no copy seen from one of the sources"
    );
    assert_eq!(
        tally.differ[0] + tally.differ[1],
        0,
        "copies unlike their source's byte"
    );
}
