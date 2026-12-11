//! Where ceres's DMG sets the CPU's VRAM and OAM locks on the visible lines,
//! proved from its own code (`cargo kani -p ceres-core --harness
//! cpu_locks`).
//!
//! The gate tests (`ceres-test-runner/tests/vram_gate.rs` and
//! `oam_gate.rs`) hold ceres's locks to the netlist's rules at the positions
//! ceres's trace measured. On a visible line but line 0 after the LCD is
//! turned on, in half dots of the timing unit's clock:
//!
//! | h                 | VRAM          | OAM               |
//! | ----------------- | ------------- | ----------------- |
//! | 903 (line before) |               | read lock on      |
//! | 905 (line before) |               | write lock on too |
//! | 145               | read lock on  | write lock off    |
//! | 153               | write lock on | write lock on     |
//! | mode 3's end - 2  | both off      | both off          |
//!
//! and nothing else changes; after line 143, VBlank has no scan. In line 0
//! after the LCD is turned on, which has no scan: OAM's write lock at
//! h = 155, all four at 159, all off at mode 3's end - 2. Counted in
//! units (half dots) as the trace counts them (the unit that changed a lock,
//! the unit that runs mode 3's loop's first dot, the unit that ends mode 3
//! for the timing unit):
//!
//! - `cpu_locks_at_scan_end` (Kani): from the scan's step for sprite 36,
//!   with any number of objects found, the locks change twice: 4 units on
//!   (the step for sprite 37: VRAM's read lock on, OAM's write lock off)
//!   and 12 on (the scan's end: all on); mode 3's loop starts 22 on, so 18
//!   and 10 units after the changes.
//! - `cpu_locks_at_mode3_end` (Kani): as mode 3's loop ends (`mode3_done`),
//!   all four fall, and `HBlankStart` ends mode 3 for the timing unit
//!   (`timing_mode3_end`) 2 units later, with nothing locked in between.
//! - `tests::lines_lock_as_measured` (not Kani: a line of the whole display
//!   with symbolic registers does not fit in 9 GB): from a visible line's
//!   start (`NextLine`, or `FrameEnd` for line 0) to the next line's, mode 3
//!   included, over every line and LCDC with the LCD on and OAMs of each
//!   kind, the locks change at units 6 and 8 (OAM's), 160 and 168 (the two
//!   above), as mode 3 ends, and nowhere else; mode 3's loop starts at 178.
//! - `cpu_locks_in_first_line` (Kani) and `tests::first_line_locks_as_measured`
//!   (the line whole, from `write_lcdc` turning the LCD on, every LCDC and
//!   OAMs of each kind): in line 0 after the LCD is turned on, OAM's write
//!   lock comes on 14 units before the loop starts, all four 10 before, and
//!   they fall as on the other lines; with the loop at h = 169 there
//!   (`mapping-mode3-start`), h = 155 and 159.
//!
//! - `tests::oam_locks_follow_the_state` (feature `verify`): OAM's two locks
//!   and the row the search accessed are, at every unit of a DMG's frames,
//!   as the state machine's state and the search's index have them
//!   (`glue::oam_locks_at`), which the glue's frames take, so that each glue
//!   claim proves them kept.
//!
//! With the loop's first dot at h = 163 (`mapping-mode3-start`), unit 0 is
//! h = 897 of the line before, so units 6, 8, 160 and 168 are h = 903, 905,
//! 145 and 153; mode 3's end is where the timing unit has it
//! (`mapping-mode3-end`). The line is not cut off (the 456-dot abort,
//! `Mode3Abort`, which skips `mode3_done` and the next line's scan, so that
//! the locks stay on): `dmg-lines-not-cut`.

#![expect(
    clippy::needless_bitwise_bool,
    reason = "relations for Kani: a lazy && or || is a branch for the solver"
)]

use {
    super::state::State,
    crate::{
        Model,
        interrupts::Interrupts,
        ppu::{LCDC_WIN_EN_B, Ppu},
    },
};

/// The CPU's locks: VRAM's read and write, OAM's read and write.
#[expect(
    clippy::struct_excessive_bools,
    reason = "one lock per memory and direction"
)]
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
struct Locks {
    vram_read: bool,
    vram_write: bool,
    oam_read: bool,
    oam_write: bool,
}

impl Locks {
    const fn of(ppu: &Ppu) -> Self {
        let cpu = &ppu.core.d.cpu;
        Self {
            vram_read: cpu.vram_read_blocked,
            vram_write: cpu.vram_write_blocked,
            oam_read: cpu.oam_read_blocked,
            oam_write: cpu.oam_write_blocked,
        }
    }

    #[cfg(kani)]
    const fn same(self, other: Self) -> bool {
        (self.vram_read == other.vram_read)
            & (self.vram_write == other.vram_write)
            & (self.oam_read == other.oam_read)
            & (self.oam_write == other.oam_write)
    }
}

/// The scan's locks before sprite 37's step: OAM's, not VRAM's.
const SCANNING: Locks = Locks {
    vram_read: false,
    vram_write: false,
    oam_read: true,
    oam_write: true,
};
/// From sprite 37's step: VRAM's read lock, OAM's read lock alone.
const SCAN_TAIL: Locks = Locks {
    vram_read: true,
    vram_write: false,
    oam_read: true,
    oam_write: false,
};
const ALL: Locks = Locks {
    vram_read: true,
    vram_write: true,
    oam_read: true,
    oam_write: true,
};
/// The first line's first lock: OAM's write lock alone.
const OAM_WRITE: Locks = Locks {
    vram_read: false,
    vram_write: false,
    oam_read: false,
    oam_write: true,
};
const NONE: Locks = Locks {
    vram_read: false,
    vram_write: false,
    oam_read: false,
    oam_write: false,
};

/// The most dots a DMG line counts by the end of mode 3 with its lead-in
/// restarted at most seven times (`background::relation::length`).
#[cfg(kani)]
const LONGEST_LINE: i32 =
    super::background::relation::length::LONGEST + 7 * super::background::relation::length::RESTART;

/// A DMG with the LCD on and `line` visible, its locks open.
fn dmg_on_line(line: u8, lcdc: u8) -> Ppu {
    let mut ppu = Ppu::new(Model::DmgB);
    ppu.lcdc = lcdc | 0x80;
    ppu.d.current_line = line;
    ppu.ly = line;
    ppu.d.line_clock_valid = true;
    ppu
}

#[cfg(kani)]
const fn set(ppu: &mut Ppu, locks: Locks) {
    let cpu = &mut ppu.core.d.cpu;
    cpu.vram_read_blocked = locks.vram_read;
    cpu.vram_write_blocked = locks.vram_write;
    cpu.oam_read_blocked = locks.oam_read;
    cpu.oam_write_blocked = locks.oam_write;
}

/// Mode 3's loop runs its first dot in the coming unit.
const fn loop_starts(ppu: &Ppu) -> bool {
    matches!(ppu.pace.state(), State::Mode3Start) & (ppu.pace.wait == 1) & !ppu.core.d.half_dot
}

/// From the unit in which the scan's step for sprite 36 ran: the locks
/// change 4 units on and 12 on, to the scan's tail and to all, and the
/// loop starts 22 on.
// @assumes dmg-lines-not-cut
// @assumes scan-match-only-in-the-store
#[cfg(kani)]
#[kani::proof]
#[kani::unwind(25)]
fn cpu_locks_at_scan_end() {
    // What the scan matches reaches only the object store (`ObjectSearch::
    // consider` takes the store alone: scan-match-only-in-the-store), and a
    // symbolic match costs Kani 6 GB in the store's insertion, so the
    // sprites left (37 to 39, zeroed: tall objects, on) match nothing here,
    // on line 3; the test below runs every line and LCDC. How many objects
    // the scan found before them is any, the store full included.
    let mut ppu = dmg_on_line(3, 0x06);
    let found: usize = kani::any();
    kani::assume(found <= 10);
    ppu.pace.objs.count = found;
    set(&mut ppu, SCANNING);
    // Sprite 36's step ran in the unit before, the first of its dot, and
    // went on to sprite 37's: OamScanNext sleeps two dots.
    ppu.pace.objs.index = 37;
    ppu.pace.sleep(State::OamScanObject, 2);
    ppu.d.half_dot = true;
    let mut ints = Interrupts::default();

    // Unit 0 here is the step's unit + 1.
    let mut locks = SCANNING;
    let mut changes = 0;
    let mut loop_start = None;
    for unit in 0..24_u32 {
        if loop_starts(&ppu) {
            loop_start = Some(unit);
            break;
        }
        ppu.run_display(&mut ints);
        let now = Locks::of(&ppu);
        if !now.same(locks) {
            changes += 1;
            match unit {
                3 => assert!(now.same(SCAN_TAIL), "sprite 37's step"),
                11 => assert!(now.same(ALL), "the scan's end"),
                _ => panic!("a lock changes elsewhere"),
            }
            locks = now;
        }
    }
    assert!(changes == 2, "the locks do not change twice");
    assert!(
        loop_start == Some(21),
        "the loop does not start 22 units on"
    );
}

/// Line 0 after the LCD is turned on, from the last dot of FirstLine's
/// sleep (FirstLine unlocked all; the test below runs the sleep): OAM's
/// write lock comes on, then all, and the loop starts 14 units after the
/// first change and 10 after the second.
#[cfg(kani)]
#[kani::proof]
#[kani::unwind(26)]
fn cpu_locks_in_first_line() {
    let mut ppu = dmg_on_line(0, kani::any::<u8>() & 0x06);
    ppu.d.line_clock_valid = false;
    // FirstLine's sleep has a dot left, from the unit before.
    ppu.pace.sleep(State::FirstLineOamLock, 1);
    ppu.d.half_dot = true;
    let mut ints = Interrupts::default();

    let mut locks = NONE;
    let (mut oam_write_on, mut all_on, mut loop_start) = (None, None, None);
    for unit in 0..24_u32 {
        let state = ppu.pace.state();
        ppu.run_display(&mut ints);
        let now = Locks::of(&ppu);
        if !now.same(locks) {
            if oam_write_on.is_none() {
                assert!(now.same(OAM_WRITE), "OAM's write lock first");
                oam_write_on = Some(unit);
            } else {
                assert!(all_on.is_none() & now.same(ALL), "then all, once");
                all_on = Some(unit);
            }
            locks = now;
        }
        if matches!(state, State::FirstLineVramLock)
            & !matches!(ppu.pace.state(), State::FirstLineVramLock)
        {
            loop_start = Some(unit);
            break;
        }
    }
    let (Some(oam), Some(all), Some(start)) = (oam_write_on, all_on, loop_start) else {
        panic!("the first line does not reach mode 3");
    };
    assert!(start - oam == 14, "OAM's write lock is not 14 units ahead");
    assert!(start - all == 10, "the locks are not all on 10 units ahead");
}

/// As mode 3's loop ends: all the locks fall, and the timing unit's mode 3
/// ends 2 units later.
// @assumes dmg-lines-not-cut
// @assumes locks-with-mode-0-pulse
// @assumes locks-with-wx-166-glitch
#[cfg(kani)]
#[kani::proof]
#[kani::unwind(6)]
fn cpu_locks_at_mode3_end() {
    let line: u8 = kani::any();
    kani::assume(line < super::LINES);
    let mut ppu = dmg_on_line(line, kani::any::<u8>() & 0x06);
    // Line 0 after the LCD is turned on does not count its clock from the
    // line's start.
    ppu.d.line_clock_valid = kani::any();
    set(&mut ppu, ALL);
    // The loop drew the line. The line's length so far (`cycles_for_line`)
    // is read in these units only by the abort's comparison: here the
    // longest a DMG line gets (dmg-lines-not-cut), which a shorter one
    // passes too. Left symbolic, it costs Kani 6 GB.
    ppu.d.lcd_x = crate::PX_WIDTH;
    ppu.pace.cfl = LONGEST_LINE;
    // The unit in which the loop ended, the first of its dot.
    ppu.d.half_dot = true;
    ppu.mode3_done();
    assert!(Locks::of(&ppu).same(NONE), "the locks do not fall");

    let mut ints = Interrupts::default();
    let mut end = None;
    for unit in 1..5_u32 {
        ppu.run_display(&mut ints);
        assert!(Locks::of(&ppu).same(NONE), "a lock comes on");
        if ppu.timing_mode3_ending() {
            end = Some(unit);
            break;
        }
    }
    assert!(end == Some(2), "mode 3 does not end 2 units after");
}

/// Where the state machine is between mode 3's end (`HBlankStart`, after
/// `mode3_done`) and the next line's loop, with the line's length so far
/// (`cycles_for_line`) short of the abort's (`dmg-lines-not-cut`): HBlank
/// counts to at most 454 before `HBlankPalettesUnlock` resets it; the scan
/// counts nothing until its last sprite, then `MODE2_LENGTH + 4` and the
/// sleeps to mode 3 (87 at `Mode3PalettesLock`, 89 at `Mode3Start`). The
/// line after is visible.
#[cfg(any(test, kani))]
const fn between_lines(state: State, wait: i32, cfl: i32, line: u8, index: u8) -> bool {
    let hblank = (line < super::LINES - 1) & (wait >= 0) & (wait <= super::LINE_LENGTH);
    let scan = (line < super::LINES) & (wait >= 0) & (wait <= 3);
    let last = super::MODE2_LENGTH + 4;
    match state {
        State::HBlankStart => hblank & (cfl >= 0) & (cfl <= 450),
        State::HBlankHdma => hblank & (cfl >= 0) & (cfl <= 452),
        State::HBlankPalettesUnlock => hblank & (cfl >= 0) & (cfl <= 454),
        State::LineEnd | State::NextLine => hblank & (cfl == 0),
        State::LineOamWriteLock | State::LineLy | State::OamScanStart => scan & (cfl == 0),
        State::OamScanObject => scan & (cfl == 0) & (index < 40),
        State::Mode3PalettesLock => scan & (cfl == last + 3),
        State::Mode3Start => scan & (cfl == last + 5) & (wait >= 1),
        _ => false,
    }
}

/// The background between lines as mode 3's first dot takes it
/// (`background::relation::start_before`): at the lead-in's start, no
/// blank pixel inserted, the FIFO sound, no object fetch aborted; and the
/// state machine on its way there.
#[cfg(any(test, kani))]
fn rests(ppu: &Ppu) -> bool {
    let pace = &ppu.pace;
    let bg = &pace.bg;
    (bg.position == super::pos(-16))
        & !bg.insert_blank
        & bg.fifo.sound()
        & !pace.object_fetch_aborted
        & between_lines(
            pace.state,
            pace.wait,
            pace.cfl,
            ppu.d.current_line,
            pace.objs.index,
        )
}

/// Ceres's window between lines, the frame's WY match standing at `f`
/// (`wy_triggered`, which takes WY and LCDC's bit 5 as no CPU write changes
/// them between lines): the line's flags at rest (`ceres_window_waits`'s, and
/// no WX 166 carry, no WY check scheduled or pending for line 0, its
/// grid's count in range); in HBlank
/// and to the next line's scan, the match at `f`, which takes the line's
/// (`f` already holds a match of the line ending, so the next line's first
/// check, against it, changes nothing); from the scan's start, `f` or the new
/// line's match. Line 0 starts from line 153, not from a line before.
#[cfg(any(test, kani))]
fn window_rests(ppu: &Ppu, f: bool) -> bool {
    let w = &ppu.pace.window;
    let en = ppu.lcdc & LCDC_WIN_EN_B != 0;
    let line = ppu.d.current_line;
    let compared = ppu.d.ly_for_comparison;
    let at_rest = !w.wx_triggered
        & !w.being_fetched
        & !w.started_after_line
        & !w.wx_166_interrupt_glitch
        & !w.enable_pending
        & !w.wy_just_checked
        & !w.wx_just_changed
        & !w.cgb_wx_glitch
        & !w.wx_166_carry
        & !w.wy_check_scheduled
        & (w.line0_wy_countdown == 0)
        // The grid of the WY check counts in 8 units.
        & (w.wy_units < 8);
    let frame = match ppu.pace.state {
        State::HBlankStart
        | State::HBlankHdma
        | State::HBlankPalettesUnlock
        | State::LineEnd
        | State::NextLine => {
            (w.wy_triggered == f) & (!en | (ppu.wy != line) | f) & (compared == i32::from(line))
        }
        State::LineOamWriteLock | State::LineLy => {
            let before = line.wrapping_sub(1);
            (line != 0)
                & (w.wy_triggered == f)
                & (!en | (ppu.wy != before) | f)
                & (compared == i32::from(before))
        }
        State::OamScanStart => (line != 0) & (w.wy_triggered == f) & (compared == -1),
        State::OamScanObject | State::Mode3PalettesLock | State::Mode3Start => {
            (w.wy_triggered == (f | en & (ppu.wy == line))) & (compared == i32::from(line))
        }
        _ => false,
    };
    at_rest & frame
}

/// What a unit between lines must not reach (`background_rests_between_lines`'s
/// stubs): mode 3's loop and its end, VBlank, line 153 and the first line;
/// reaching one fails the harness. Their code drops out of the program, which
/// is what lets Kani take a unit from any state between lines: with the sleep
/// and the line's length symbolic, its symbolic execution cannot rule them out
/// on its own and unrolls them.
#[cfg(kani)]
pub(super) fn no_loop<P: super::mode3::Mode3Ppu>(
    _p: &mut P,
    _pace: &mut super::Pace,
    _resume: State,
) -> super::mode3::Mode3Flow {
    panic!("mode 3's loop runs between lines")
}

#[cfg(kani)]
pub(super) fn no_mode3_end(_p: &mut Ppu) {
    panic!("mode 3 ends between lines")
}

#[cfg(kani)]
pub(super) fn no_vblank(_p: &mut Ppu, _ints: &mut Interrupts, _state: State) -> Option<State> {
    panic!("VBlank between visible lines")
}

#[cfg(kani)]
pub(super) fn no_other_line(_p: &mut Ppu, _state: State) -> Option<State> {
    panic!("line 153 or the first line between visible lines")
}

/// The scan's look at a sprite, which reaches only the object store and
/// OAM's latches (scan-match-only-in-the-store), neither of which `rests`
/// reads nor the state machine between lines.
#[cfg(kani)]
const fn store_only(_p: &mut Ppu, _index: u8) {}

/// A unit between lines (`rests`): from any state between mode 3's end and
/// the next line's loop, with any sleep, line length, sprite index and
/// background that `rests` lets through, on any visible line and LCDC, the
/// unit keeps the background at rest and the state machine on its way, or
/// leaves the loop to start in the next (`loop_starts`, which
/// `background::relation::start_before` takes). It runs no abort: the line's
/// length stays short of it.
// @assumes scan-match-only-in-the-store
// @discharges ceres-rests-between-lines
#[cfg(kani)]
#[kani::proof]
#[kani::unwind(11)]
#[kani::stub(super::mode3::mode3, no_loop)]
#[kani::stub(Ppu::mode3_done, no_mode3_end)]
#[kani::stub(Ppu::vblank, no_vblank)]
#[kani::stub(Ppu::line_153, no_other_line)]
#[kani::stub(Ppu::first_line, no_other_line)]
#[kani::stub(Ppu::add_object_from_index, store_only)]
fn background_rests_between_lines() {
    let line: u8 = kani::any();
    let mut ppu = dmg_on_line(line, kani::any());
    ppu.pace.bg = kani::any();
    ppu.pace.state = kani::any();
    ppu.pace.wait = kani::any();
    ppu.pace.cfl = kani::any();
    ppu.pace.objs.index = kani::any();
    ppu.pace.object_fetch_aborted = kani::any();
    ppu.d.half_dot = kani::any();
    kani::assume(rests(&ppu) & !loop_starts(&ppu));
    kani::cover!(matches!(ppu.pace.state, State::HBlankStart), "mode 3 ended");
    kani::cover!(matches!(ppu.pace.state, State::NextLine), "the next line");
    kani::cover!(matches!(ppu.pace.state, State::OamScanObject), "the scan");
    kani::cover!(
        matches!(ppu.pace.state, State::Mode3Start),
        "the scan's end"
    );
    let mut ints = Interrupts::default();
    ppu.run_display(&mut ints);
    kani::cover!(loop_starts(&ppu), "the loop starts next");
    assert!(rests(&ppu) | loop_starts(&ppu));
}

/// The window between lines (`window_rests`): from any state between lines
/// (`rests`), with any WY, LCDC and frame's match `f`, a unit keeps the
/// window's flags at rest and the match where `window_rests` has it: `f` to
/// the scan's start, then `f` or the new line's match, as mode 3's first dot
/// takes it (`ceres_window_waits`).
// @assumes scan-match-only-in-the-store
// @discharges ceres-window-between-lines
#[cfg(kani)]
#[kani::proof]
#[kani::unwind(11)]
#[kani::stub(super::mode3::mode3, no_loop)]
#[kani::stub(Ppu::mode3_done, no_mode3_end)]
#[kani::stub(Ppu::vblank, no_vblank)]
#[kani::stub(Ppu::line_153, no_other_line)]
#[kani::stub(Ppu::first_line, no_other_line)]
#[kani::stub(Ppu::add_object_from_index, store_only)]
fn window_rests_between_lines() {
    let line: u8 = kani::any();
    let mut ppu = dmg_on_line(line, kani::any());
    ppu.pace.bg = kani::any();
    ppu.pace.state = kani::any();
    ppu.pace.wait = kani::any();
    ppu.pace.cfl = kani::any();
    ppu.pace.objs.index = kani::any();
    ppu.pace.object_fetch_aborted = kani::any();
    ppu.pace.window = kani::any();
    ppu.wy = kani::any();
    ppu.d.ly_for_comparison = kani::any();
    ppu.d.half_dot = kani::any();
    let f: bool = kani::any();
    kani::assume(rests(&ppu) & !loop_starts(&ppu) & window_rests(&ppu, f));
    kani::cover!(
        matches!(ppu.pace.state, State::NextLine) & (ppu.pace.wait == 1),
        "the next line starts"
    );
    let arms = !f & (ppu.lcdc & LCDC_WIN_EN_B != 0) & (ppu.wy == line);
    let mut ints = Interrupts::default();
    ppu.run_display(&mut ints);
    kani::cover!(arms & ppu.pace.window.wy_triggered, "WY matches the line");
    assert!(window_rests(&ppu, f));
}

#[cfg(test)]
mod tests {
    use {
        super::*,
        alloc::{format, vec::Vec},
    };

    /// A small xorshift, for OAMs of each kind.
    #[expect(clippy::cast_possible_truncation, reason = "the low byte")]
    fn bytes(seed: u32, out: &mut [u8]) {
        let mut x = seed | 1;
        for byte in out {
            x ^= x << 13;
            x ^= x >> 17;
            x ^= x << 5;
            *byte = x as u8;
        }
    }

    /// The glue's OAM locks (`glue::oam_locks_at`) hold at every unit of a
    /// DMG's frames, from the LCD turned on, OAMs of each kind and every
    /// LCDC, and again after the LCD is turned off and on mid-frame.
    #[test]
    #[cfg(feature = "verify")]
    fn oam_locks_follow_the_state() {
        let units = 2 * 70_224 * 3;
        for lcdc in (0x80..=0xFF_u8).step_by(3) {
            let mut ppu = Ppu::new(Model::DmgB);
            bytes(u32::from(lcdc) * 6151, ppu.oam_mut().bytes_mut());
            ppu.scx = lcdc;
            ppu.wy = lcdc / 3;
            ppu.wx = lcdc.wrapping_mul(7) % 160;
            let mut ints = Interrupts::default();
            ppu.write_lcdc(lcdc, &mut ints);
            for unit in 0..units {
                if unit == units / 2 + u32::from(lcdc) * 37 {
                    ppu.write_lcdc(lcdc & 0x7F, &mut ints);
                    assert!(
                        super::super::glue::oam_locks_at(&ppu),
                        "LCDC {lcdc:02X}, off"
                    );
                    ppu.write_lcdc(lcdc, &mut ints);
                }
                assert!(
                    super::super::glue::oam_locks_at(&ppu),
                    "LCDC {lcdc:02X}, unit {unit}: {:?} index {} row {}, {:?}",
                    ppu.pace.state(),
                    ppu.pace.objs.index,
                    ppu.pace.objs.accessed_oam_row,
                    Locks::of(&ppu),
                );
                ppu.run_display(&mut ints);
            }
        }
    }

    /// A DMG's PPU writes no byte of VRAM: not in its dots, nor in the CPU's
    /// writes of its registers, nor in its OAM reads and writes (`glue-
    /// memories-through-hooks`; Lean takes it as `KeepsVram`). VRAM holds
    /// random bytes, and every LCDC runs two frames (with each register
    /// written along them, and the LCD turned off and on mid-frame).
    #[test]
    #[cfg(feature = "verify")]
    fn the_ppu_keeps_vram() {
        let units = 2 * 70_224 * 3;
        for lcdc in (0x80..=0xFF_u8).step_by(5) {
            let mut ppu = Ppu::new(Model::DmgB);
            let mut seed = [0_u8; 0x4000];
            bytes(u32::from(lcdc) * 977, &mut seed);
            ppu.vram_mut().bytes_mut().copy_from_slice(&seed);
            bytes(u32::from(lcdc) * 6151, ppu.oam_mut().bytes_mut());
            let mut ints = Interrupts::default();
            ppu.write_lcdc(lcdc, &mut ints);
            for unit in 0..units {
                match unit % 20_011 {
                    1 => ppu.write_scy(lcdc ^ 0x5A),
                    2 => ppu.write_bgp(lcdc ^ 0xA5),
                    3 => ppu.write_wx(lcdc / 2),
                    4 => ppu.write_wy(lcdc / 3),
                    5 => ppu.write_lcdc(lcdc ^ 0x0F, &mut ints),
                    6 => ppu.write_lcdc(lcdc & 0x7F, &mut ints),
                    7 => ppu.write_lcdc(lcdc, &mut ints),
                    _ => {}
                }
                ppu.run_display(&mut ints);
            }
            assert_eq!(
                ppu.vram().bytes(),
                &seed[..],
                "LCDC {lcdc:02X}: VRAM changed"
            );
        }
    }

    /// The locks that come in at each unit of a visible line's run.
    const OAM_READ: Locks = Locks {
        vram_read: false,
        vram_write: false,
        oam_read: true,
        oam_write: false,
    };

    #[test]
    #[expect(clippy::print_stderr, reason = "the test reports what it found")]
    #[expect(
        clippy::too_many_lines,
        reason = "one line's run, its checks unit by unit"
    )]
    fn lines_lock_as_measured() {
        let (mut lines, mut pulsed) = (0_u32, 0_u32);
        for line in 0..super::super::LINES {
            for lcdc in 0x80..=0xFF_u8 {
                for seed in 0..4_u32 {
                    let mut ppu = dmg_on_line(line, lcdc);
                    match seed {
                        // Every sprite on the line, in a row from X 8.
                        0 => {
                            for (i, byte) in ppu.oam_mut().bytes_mut().iter_mut().enumerate() {
                                *byte = match i % 4 {
                                    0 => line.wrapping_add(16),
                                    #[expect(
                                        clippy::cast_possible_truncation,
                                        reason = "40 sprites"
                                    )]
                                    1 => 8 + (i / 4) as u8 * 4,
                                    _ => 0,
                                };
                            }
                        }
                        1 => {}
                        _ => bytes(seed * 7919 + u32::from(line), ppu.oam_mut().bytes_mut()),
                    }
                    ppu.scx = lcdc;
                    ppu.wy = line;
                    ppu.wx = lcdc.wrapping_mul(3);
                    if line == 0 {
                        ppu.d.current_line = 0;
                        ppu.pace.sleep(State::FrameEnd, 1);
                    } else {
                        ppu.d.current_line = line - 1;
                        // As the line before's scan left it.
                        ppu.d.ly_for_comparison = i32::from(line - 1);
                        ppu.pace.sleep(State::NextLine, 1);
                    }
                    let mut ints = Interrupts::default();

                    let mut changes = Vec::new();
                    let (mut loop_start, mut end, mut first_end) = (None, None, None);
                    let mut locks = Locks::of(&ppu);
                    // The frame's WY match as the line before left it, then as
                    // mode 3 ends.
                    let mut frame = ppu.pace.window.wy_triggered;
                    let mut next_line = None;
                    for unit in 0..1000_u32 {
                        if loop_starts(&ppu) && loop_start.is_none() {
                            loop_start = Some(unit);
                        }
                        let state = ppu.pace.state();
                        let starting = matches!(state, State::NextLine) && ppu.pace.wait == 1;
                        if unit > 0 && starting && !ppu.d.half_dot {
                            next_line = Some(unit);
                            break;
                        }
                        if unit > 0 && matches!(state, State::VBlankLine) {
                            next_line = Some(unit);
                            break;
                        }
                        // Between the lines, nothing touches the background and
                        // the state machine goes on to the loop (`rests`, part of
                        // `mapping-mode3-start`).
                        let between = (line > 0 && loop_start.is_none())
                            || (end.is_some() && line < super::super::LINES - 1);
                        assert!(
                            !between || rests(&ppu),
                            "line {line}, LCDC {lcdc:02X}, OAM {seed}: unit {unit} does not rest"
                        );
                        if matches!(state, State::HBlankStart) && end.is_none() {
                            frame = ppu.pace.window.wy_triggered;
                        }
                        // The window at rest (`window_rests`), but WX 166's carry
                        // (`window-wx-166`), which the proofs leave out.
                        assert!(
                            !between || ppu.wx == 166 || window_rests(&ppu, frame),
                            "line {line}, LCDC {lcdc:02X}, OAM {seed}: unit {unit}: the window does not rest"
                        );
                        ppu.run_display(&mut ints);
                        // Mode 3's end: the unit in which HBlankStart runs
                        // (`timing_mode3_end`); the timing unit's first sight
                        // of an end, which a sprite at X 167 or the WX 166
                        // glitch brings earlier (a mode 0 pulse).
                        if matches!(state, State::HBlankStart)
                            && !matches!(ppu.pace.state(), State::HBlankStart)
                        {
                            end = Some(unit);
                        }
                        if ppu.timing_mode3_ending() && first_end.is_none() {
                            first_end = Some(unit);
                        }
                        let now = Locks::of(&ppu);
                        if now != locks {
                            changes.push((unit, now));
                            locks = now;
                        }
                    }
                    let what = format!("line {line}, LCDC {lcdc:02X}, OAM {seed}");
                    assert!(
                        end.is_some() && next_line.is_some(),
                        "{what}: the line does not end"
                    );
                    let end = end.unwrap_or_default();
                    assert_eq!(loop_start, Some(178), "{what}");
                    assert_eq!(
                        changes,
                        [
                            (6, OAM_READ),
                            (8, SCANNING),
                            (160, SCAN_TAIL),
                            (168, ALL),
                            (end - 2, NONE),
                        ],
                        "{what}"
                    );
                    if first_end != Some(end) {
                        pulsed += 1;
                    }
                    lines += 1;
                }
            }
        }
        assert_eq!(lines, 144 * 128 * 4);
        // The lines whose timing unit saw a mode 0 pulse before the end:
        // their locks are as on the others, from the end
        // (`locks-with-mode-0-pulse`).
        std::eprintln!("{lines} lines, {pulsed} with an early mode 0 pulse");
        assert!(pulsed > 0, "no line with a mode 0 pulse");
    }

    /// Line 0 after the LCD is turned on (`write_lcdc`), run whole to line
    /// 1's start: OAM's write lock comes on 14 units before the loop starts,
    /// all 10 before, all fall 2 before `HBlankStart`, and nothing else.
    #[test]
    fn first_line_locks_as_measured() {
        let mut seen = None;
        for lcdc in 0x80..=0xFF_u8 {
            for seed in 0..4_u32 {
                let mut ppu = Ppu::new(Model::DmgB);
                if seed > 0 {
                    bytes(seed * 104_729 + u32::from(lcdc), ppu.oam_mut().bytes_mut());
                }
                ppu.scx = lcdc;
                ppu.wx = lcdc.wrapping_mul(5);
                let mut ints = Interrupts::default();
                ppu.write_lcdc(lcdc, &mut ints);

                let mut changes = Vec::new();
                let (mut loop_start, mut end) = (None, None);
                let mut locks = Locks::of(&ppu);
                assert_eq!(locks, NONE);
                for unit in 0..1000_u32 {
                    let state = ppu.pace.state();
                    let next_line =
                        matches!(state, State::NextLine) && ppu.pace.wait == 1 && !ppu.d.half_dot;
                    if unit > 0 && next_line {
                        break;
                    }
                    ppu.run_display(&mut ints);
                    if matches!(state, State::FirstLineVramLock)
                        && !matches!(ppu.pace.state(), State::FirstLineVramLock)
                    {
                        loop_start = Some(unit);
                    }
                    if matches!(state, State::HBlankStart)
                        && !matches!(ppu.pace.state(), State::HBlankStart)
                    {
                        end = Some(unit);
                    }
                    let now = Locks::of(&ppu);
                    if now != locks {
                        changes.push((unit, now));
                        locks = now;
                    }
                }
                let what = format!("LCDC {lcdc:02X}, OAM {seed}");
                assert!(loop_start.is_some() && end.is_some(), "{what}: no mode 3");
                let start = loop_start.unwrap_or_default();
                let end = end.unwrap_or_default();
                assert_eq!(
                    changes,
                    [(start - 14, OAM_WRITE), (start - 10, ALL), (end - 2, NONE)],
                    "{what}"
                );
                assert!(seen.is_none_or(|s| s == start), "{what}: the loop moves");
                seen = Some(start);
            }
        }
    }
}
