//! Integration tests using the Gambatte hardware test ROMs (see
//! `ceres_test_runner::gambatte` for how they report).
//!
//! Every ROM has to pass, on the DMG and on the CGB (4674 checks). A ROM is
//! done as soon as its result has been on screen for two frames, which takes a
//! few frames, not the 16 Gambatte's runner gives each one.
//!
//! The ROMs are split into shards, one test each, so that the test runner
//! spreads them over the cores: nextest runs every shard in its own process,
//! which also keeps threads from fighting over the coverage counters.

use {
    ceres_test_runner::gambatte::{jobs, roms_dir, run_rom},
    std::{fs, path::Path},
};

/// Runs the ROMs of the shard `shard` of `shards` (those whose place in the
/// sorted list of ROMs is `shard` modulo `shards`, so that every shard has
/// about the same mix).
fn check(cgb: bool, shard: usize, shards: usize) {
    let mut failures = Vec::new();
    let mut ran = 0;
    for job in jobs(cgb).into_iter().skip(shard).step_by(shards) {
        ran += 1;
        match run_rom(&job.path, cgb, &job.expected, false) {
            Some(shown) if shown.text == job.expected => {}
            Some(shown) => failures.push(format!(
                "{}: expected {}, shown {}",
                job.name, job.expected, shown.text
            )),
            None => failures.push(format!("{}: could not be loaded", job.name)),
        }
    }

    eprintln!("{ran} ROMs run, {} failures", failures.len());
    assert!(ran > 0, "shard {shard} of {shards} has no ROMs");
    assert!(failures.is_empty(), "failures: {failures:#?}");
}

/// One test per shard, `name = index`: the number of shards is the number of
/// tests listed, so list the indices from 0 without gaps.
macro_rules! shards {
    (@emit $count:expr, $cgb:expr; $($name:ident = $index:expr),*) => {
        $(
            #[test]
            fn $name() {
                check($cgb, $index, $count);
            }
        )*
    };
    ($cgb:expr; $($name:ident = $index:expr),* $(,)?) => {
        shards!(@emit [$($index),*].len(), $cgb; $($name = $index),*);
    };
}

shards! { false;
    gambatte_dmg_0 = 0,
    gambatte_dmg_1 = 1,
    gambatte_dmg_2 = 2,
    gambatte_dmg_3 = 3,
    gambatte_dmg_4 = 4,
    gambatte_dmg_5 = 5,
}

shards! { true;
    gambatte_cgb_0 = 0,
    gambatte_cgb_1 = 1,
    gambatte_cgb_2 = 2,
    gambatte_cgb_3 = 3,
    gambatte_cgb_4 = 4,
    gambatte_cgb_5 = 5,
    gambatte_cgb_6 = 6,
    gambatte_cgb_7 = 7,
    gambatte_cgb_8 = 8,
    gambatte_cgb_9 = 9,
}

/// The shards must not hide ROMs: the collection is the one the shards split.
#[test]
fn gambatte_roms_found() {
    let dmg = jobs(false).len();
    let cgb = jobs(true).len();
    assert!(dmg >= 1600, "only {dmg} DMG ROMs with an expected result");
    assert!(cgb >= 3000, "only {cgb} CGB ROMs with an expected result");
}

/// An interrupt that ends the wait of a speed switch drops the opcode STOP
/// read ahead for a pending HBlank transfer: the handler's own first opcode
/// runs, and the one read ahead after the return.
///
/// No ROM takes an interrupt there, so this patches one that has the opcode
/// (`inc a`, with A at 0x31) read ahead, and lets VBlank's handler double A
/// twice. The result is what Gambatte shows for the patched ROM; no console has
/// run it (`doc/hardware-tests.md`).
#[test]
fn gambatte_interrupt_drops_the_opcode_stop_read_ahead() {
    const ROM: &str = "dma/hdma_late_m3speedchange_inc_scx1_2_cgb04c_out02.gbc";
    // 31 doubled twice, then incremented. With the opcode also run in place of
    // the handler's first it is 65, and 32 with no interrupt taken.
    const EXPECTED: &str = "C5";

    let mut rom = fs::read(roms_dir().join(ROM)).expect("the ROM is there");
    let mut replace = |at: usize, old: &[u8], new: &[u8]| {
        let bytes = &mut rom[at..at + old.len()];
        assert_eq!(bytes, old, "the ROM at {at:04X}");
        bytes.copy_from_slice(new);
    };
    // VBlank's handler: add a, a; add a, a; reti.
    replace(0x40, &[0; 3], &[0x87, 0x87, 0xD9]);
    // ei, among the nops before the switch.
    replace(0x1010, &[0x00], &[0xFB]);
    // ld a, 30; ldff(00), a; xor a, a; ldff(ff), a; inc a; ldff(4d), a
    // becomes A at 31 in P1, IE (VBlank and more) and KEY1 (the switch).
    replace(
        0x1025,
        &[0x3E, 0x30, 0xE0, 0x00, 0xAF, 0xE0, 0xFF, 0x3C, 0xE0, 0x4D],
        &[0x3E, 0x31, 0xE0, 0x00, 0x00, 0xE0, 0xFF, 0x00, 0xE0, 0x4D],
    );
    let path = Path::new(env!("CARGO_TARGET_TMPDIR")).join("interrupt_drops_prefetch.gbc");
    fs::write(&path, &rom).expect("the patched ROM is written");

    let shown = run_rom(&path, true, EXPECTED, false).expect("the patched ROM loads");
    assert_eq!(shown.text, EXPECTED);
}
