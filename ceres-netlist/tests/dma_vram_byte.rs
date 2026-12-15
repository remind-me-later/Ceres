//! What the OAM DMA copies from VRAM, on `NetChip`.
//!
//! Gambatte's OAM DMA ROMs with their source in VRAM (`oamdma_src80`..`9F`,
//! the DMG's) run from the power-on. For each M-cycle, from E, in which the
//! DMA copies a byte from VRAM, the byte OAM holds at the copy's place as the
//! M-cycle ends is held to VRAM's byte at the copy's source as the M-cycle
//! started: what the line in Lean takes (`Sketch/DmgDmaVram.lean`). An
//! M-cycle whose CPU access is VRAM's is left out: the line leaves it out too
//! (a CPU access of VRAM beside a DMA is a known difference). So is one with
//! the CPU halted, where the DMA's clock (`dma_phi`, the data phase's
//! complement) stays high and the DMA stops: the composition's DMA steps in
//! every M-cycle (`dma-one-run-per-m-cycle`). Mode 3 is not left out: the
//! DMA's address alone is on VRAM's lines then (`render::settle`'s
//! `vram_delta`).
//!
//! `cargo test -p ceres-netlist --release --test dma_vram_byte -- --ignored
//! --nocapture`

#![expect(
    clippy::print_stderr,
    reason = "a test, which reports what it compared"
)]

use {
    ceres_netlist::{clocks::Phase, run::Run},
    std::{fs, path::Path},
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

/// What a ROM's run found: copies like VRAM's byte, copies not, and the
/// M-cycles left out for the CPU's VRAM access and for the CPU halted; with
/// mode 3 on as the copy is, the first two again.
#[derive(Default)]
struct Tally {
    alike: u64,
    differ: u64,
    left_out: u64,
    halted: u64,
    alike_mode3: u64,
    differ_mode3: u64,
}

/// A ROM's run, tallied. `shift` moves the source the byte is held to (0 for
/// the rule; another value plants a fault).
fn run(rom: Vec<u8>, boot_rom: Vec<u8>, shift: u16, tally: &mut Tally) {
    let mut run = Run::new(rom, boot_rom);
    // VRAM as the M-cycle started, while a transfer from VRAM is on.
    let mut vram_at_e: Option<Box<[u8; 0x2000]>> = None;
    // The copy's source and place, as phase G ends; whether mode 3 was on.
    let mut copy: Option<(u16, u8, bool)> = None;
    let mut cpu_vram = false;
    let mut halted = false;
    let mut before = Phase::D;
    for _ in 0..EDGES {
        let access = run.step();
        let phase = run.chip.clocks.phase();
        let entered = phase != before;
        before = phase;
        if let Some(access) = access
            && (0x8000..0xA000).contains(&access.addr)
        {
            cpu_vram = true;
        }
        halted |= !run.chip.core_out.halt_n;
        if entered && matches!(phase, Phase::H) {
            copy = run
                .chip
                .dma
                .oam_write()
                .filter(|(src, _)| (0x8000..0xA000).contains(src))
                .map(|(src, dest)| (src, dest, run.chip.render.mode3));
        }
        if !(entered && matches!(phase, Phase::E)) {
            continue;
        }
        // The M-cycle before ended: hold its copy to VRAM as it started.
        if let (Some((src, dest, mode3)), Some(vram)) = (copy.take(), &vram_at_e)
            && run.booted
            && dest < 160
        {
            if halted {
                tally.halted += 1;
            } else if cpu_vram {
                tally.left_out += 1;
            } else {
                let at = usize::from(src.wrapping_add(shift) & 0x1FFF);
                let alike = oam_byte(&run, dest) == vram.get(at).copied();
                match (alike, mode3) {
                    (true, false) => tally.alike += 1,
                    (false, false) => tally.differ += 1,
                    (true, true) => tally.alike_mode3 += 1,
                    (false, true) => tally.differ_mode3 += 1,
                }
            }
        }
        cpu_vram = false;
        halted = false;
        let from_vram = run.chip.dma.source >> 5 == 0b100;
        vram_at_e = (run.chip.dma.enabled & from_vram).then(|| run.memories.vram.clone());
    }
}

/// The ROMs: Gambatte's DMG OAM DMA ROMs from VRAM.
#[expect(clippy::expect_used, reason = "a test, which needs its files")]
fn roms(root: &Path) -> Vec<std::path::PathBuf> {
    let dir = root.join("external/test-roms/gambatte/oamdma");
    let mut roms: Vec<_> = fs::read_dir(dir)
        .expect("the ROMs' directory")
        .map(|entry| entry.expect("a ROM").path())
        .filter(|path| {
            let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("");
            (name.contains("src8") || name.contains("src9")) && name.contains("dmg08")
        })
        .collect();
    roms.sort();
    roms
}

/// The tally over every ROM, the source moved by `shift`.
#[expect(clippy::expect_used, reason = "a test, which needs its files")]
fn tally_all(shift: u16) -> Tally {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let boot_rom =
        fs::read(root.join("external/reference-implementations/dmg-sim/boot/quickboot.bin"))
            .expect("dmg-sim's quick boot ROM");
    let roms = roms(&root);
    assert!(!roms.is_empty(), "no ROMs");
    let mut tally = Tally::default();
    for rom in &roms {
        run(
            fs::read(rom).expect("a ROM"),
            boot_rom.clone(),
            shift,
            &mut tally,
        );
    }
    eprintln!(
        "{} ROMs, source moved by {shift}: {} copies alike, {} not; in mode 3 {} alike, {} not; {} \
         left out for the CPU's VRAM access, {} for the CPU halted",
        roms.len(),
        tally.alike,
        tally.differ,
        tally.alike_mode3,
        tally.differ_mode3,
        tally.left_out,
        tally.halted
    );
    tally
}

#[test]
#[ignore = "needs the test ROMs and dmg-sim's boot ROM"]
fn dma_copies_vram_as_the_m_cycle_starts() {
    let tally = tally_all(0);
    assert!(tally.alike > 0, "no copy from VRAM seen");
    assert_eq!(
        tally.differ + tally.differ_mode3,
        0,
        "copies unlike VRAM's byte"
    );
}
