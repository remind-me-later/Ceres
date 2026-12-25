//! The LCD turned off, as the line's dot takes it: the CPU's LCDC write
//! clearing bit 7 (`Ppu::write_lcdc`) resets the PPU's state machine to
//! `LcdOn` (`lcd_off`), and from there the display does not run
//! (`tick_t_cycle` returns before `run_display`) until a write sets it
//! again. The line takes the LCD's switch as a bit of each dot's input, the
//! same on both sides (where the write lands in an M-cycle is the dots'
//! mapping, `mapping-lcd-switch-dot`).
//!
//! The claim (`lcd_off_agrees`): from any DMG-B's PPU in DMG mode at single
//! speed with the LCD on (`lcd_off_from`), the write leaves it off
//! (`off_at`), OAM as it was.
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the claims (Charon takes them)"
    )
)]
use {
    super::{
        Any, Kept, after_dot, dot_done, first_dot,
        hblank::hblank_at,
        keeps, kept_of, latches_are, latches_of, mode3_of, oam_locks_at,
        scan::{frame_ok, line_ready},
        unit_start_from,
        vblank::vblank_at,
        wy::Began,
    },
    crate::{
        CgbMode, Model,
        interrupts::Interrupts,
        memory::DmaPhase,
        ppu::{
            LCDC_ON_B, Ppu, Vram,
            display::{MODE2_LENGTH, State, objects::relation::Line},
        },
    },
};

/// A DMG-B's PPU in DMG mode at single speed, as the glue takes it.
fn dmg_frame(dmg: &Ppu) -> bool {
    (dmg.model == Model::DmgB) & matches!(dmg.cgb_mode, CgbMode::Dmg) & !dmg.double_speed
}

/// The PPU in the frame the glue takes, the LCD on (`frame_ok`): where the
/// line's dot can turn it off.
pub(crate) fn lcd_off_from(dmg: &Ppu) -> bool {
    frame_ok(dmg)
}

/// The PPU with the LCD off, as turning it off leaves it: its state machine
/// at `LcdOn`, not sleeping, on line 0, its line clock not valid (the clock
/// to run ahead on line 0, `clock_lead`), which turning the LCD on starts
/// from; and what the glue's frame takes of it that the LCD off keeps (the
/// line ready, `line_ready`; no DMA nor HDMA; no line 153 compare; no object
/// fetch; the LCD timing off; the CPU's locks as the state has them,
/// `oam_locks_at`).
pub(crate) fn off_at(dmg: &Ppu) -> bool {
    let bus = &dmg.d.bus;
    dmg_frame(dmg)
        & (dmg.lcdc & LCDC_ON_B == 0)
        & matches!(dmg.pace.state, State::LcdOn)
        & (dmg.pace.wait == 0)
        & (dmg.d.current_line == 0)
        & !dmg.d.line_clock_valid
        & !dmg.d.line153_compare_pending
        & !dmg.d.object_mode3_end
        & !bus.oam_ppu_blocked
        & matches!(bus.dma_phase, DmaPhase::Idle)
        & !bus.dma_runs
        & !bus.hdma_in_progress
        & !mode3_of(dmg).run.fetching_object()
        & !dmg.d.timing.is_on()
        & line_ready(dmg)
        & oam_locks_at(dmg)
}

/// `k`, no match in the frame, an M-cycle at its start: with the LCD off all
/// are alike, and the write that turns it on or off lands as one ends.
const fn unmatched(k: Any) -> Any {
    Any {
        byte: k.byte,
        began: Began {
            matched: false,
            run: 0,
        },
    }
}

/// The LCD turned off: the CPU's LCDC write clearing bit 7 alone leaves the
/// PPU off (`off_at`), drawing line 0 (LCDC's object size as it was), OAM's
/// byte `k` and its latches as they were.
pub(crate) fn lcd_off_agrees(mut dmg: Ppu, mut ints: Interrupts, k: Any) -> (bool, Ppu) {
    let k = unmatched(k);
    let was = kept_of(&dmg, k);
    let latches = latches_of(&dmg);
    dmg.write_lcdc(dmg.lcdc & !LCDC_ON_B, &mut ints);
    let line0 = Kept {
        line: Line {
            ly: 0,
            tall: was.line.tall,
        },
        byte: was.byte,
        registers: was.registers,
        // No match either, whatever there was.
        wy: true,
        mixer_scx: was.mixer_scx,
    };
    (
        off_at(&dmg) & keeps(&dmg, line0, k) & latches_are(&dmg, latches),
        dmg,
    )
}

/// When a state of line 0 after the LCD is turned on runs next, as the dot
/// counted from the one whose start the CPU's LCDC write landed at (`0`,
/// `LcdOn`'s), and the most dots its sleep takes to it: `FirstLine` at the
/// dot after, then the line's OAM lock, mode 3's mode bits, the palettes'
/// lock and VRAM's, whose run starts mode 3's loop (`84`). Another state's:
/// none (-1).
pub(crate) const fn first_run(state: State) -> (i32, i32) {
    match state {
        State::FirstLine => (1, 1),
        State::FirstLineOamLock => (MODE2_LENGTH - 3, MODE2_LENGTH - 4),
        State::FirstLineMode3 => (MODE2_LENGTH - 1, 2),
        State::FirstLinePalettesLock => (MODE2_LENGTH + 1, 2),
        State::FirstLineVramLock => (MODE2_LENGTH + 4, 3),
        _ => (-1, 0),
    }
}

/// The line's length (`cfl`) each of line 0's states holds while it sleeps:
/// `FirstLine` sets it, each sleep after adds to it (mode 0 is shorter on
/// line 0).
const fn first_cfl(state: State) -> i32 {
    match state {
        State::FirstLine => 0,
        State::FirstLineOamLock => MODE2_LENGTH - 4,
        State::FirstLineMode3 => MODE2_LENGTH - 2,
        State::FirstLinePalettesLock => MODE2_LENGTH + 8,
        _ => MODE2_LENGTH + 11,
    }
}

/// The dot of line 0 a PPU in one of its states starts (`first_run`, less
/// the sleep left); none (-1) for another state or a sleep beyond its most.
pub(crate) const fn first_dot_of(dmg: &Ppu) -> i32 {
    let (run, most) = first_run(dmg.pace.state);
    if (run < 0) | (dmg.pace.wait < 1) | (dmg.pace.wait > most) {
        return -1;
    }
    run - (dmg.pace.wait - 1)
}

/// A dot's start in line 0 after the LCD is turned on, before mode 3's
/// loop: in the frame the glue takes, on line 0, one of line 0's states at
/// the line's length it holds, its sleep within the most it takes, and the
/// LCD timing's clock where that dot puts it, two half dots a dot from the
/// write (`2 * first_dot_of`): a dot ahead of the netlist's, whose reset
/// falls a dot after the write lands (`mapping-lcd-switch-dot`); the line
/// clock not valid up to the line's end (`clock_lead`); no objects found once
/// `FirstLineMode3` has run.
pub(crate) fn first_at(dmg: &Ppu) -> bool {
    if !frame_ok(dmg) {
        return false;
    }
    let pace = &dmg.pace;
    let m3 = &mode3_of(dmg).run;
    let (run, most) = first_run(pace.state);
    if (run < 0) | (pace.wait < 1) | (pace.wait > most) {
        return false;
    }
    (dmg.d.current_line == 0)
        & !dmg.d.line_clock_valid
        & (pace.cfl == first_cfl(pace.state))
        // `FirstLineMode3`'s run clears the objects found (none: no scan).
        & (!matches!(
            pace.state,
            State::FirstLinePalettesLock | State::FirstLineVramLock
        ) | ((m3.objs.count == 0) & (m3.objs.found == 0)))
        & (dmg.d.timing.position().half_dot == 2 * first_dot_of(dmg))
        & !dmg.d.half_dot
}

/// What a dot of line 0 before mode 3's loop starts from: its first dot, the
/// loop's, is mode 3's (`84`).
pub(crate) fn first_from(dmg: &Ppu) -> bool {
    first_at(dmg) & (first_dot_of(dmg) < MODE2_LENGTH + 4)
}

/// A dot of line 0 before mode 3's loop, the PPU's two units
/// (`run_display`): it leaves the next dot's start, the line drawn, OAM and
/// its latches as they were.
pub(crate) fn first_agrees(mut dmg: Ppu, vram: &Vram, mut ints: Interrupts, k: Any) -> (bool, Ppu) {
    let dot = first_dot_of(&dmg);
    let was = kept_of(&dmg, k);
    let latches = latches_of(&dmg);
    dmg.run_display(vram, &mut ints);
    dmg.run_display(vram, &mut ints);
    let ok = first_at(&dmg)
        & (first_dot_of(&dmg) == dot + 1)
        & keeps(&dmg, was, after_dot(k))
        & latches_are(&dmg, latches);
    (ok, dmg)
}

/// Mode 3's loop's first dot on line 0 (`84`), where line 0's last lock
/// runs (`FirstLineVramLock`), is the mode 3 glue's first dot's start
/// (`unit_start_from`), what a dot leaves (`dot_done`) at the loop's first
/// (`first_dot`), the line 91 dots long, the clock two half dots ahead of the
/// line's length (`clock_lead`).
pub(crate) fn first_enters(dmg: &Ppu) -> bool {
    if !(first_at(dmg) & (first_dot_of(dmg) == MODE2_LENGTH + 4)) {
        return true;
    }
    unit_start_from(dmg)
        & dot_done(dmg)
        & first_dot(dmg)
        & matches!(dmg.pace.state, State::FirstLineVramLock)
        & (dmg.pace.cfl == MODE2_LENGTH + 11)
}

/// What turning the LCD on starts from: the LCD off (`off_at`).
pub(crate) fn lcd_on_from(dmg: &Ppu) -> bool {
    off_at(dmg)
}

/// The LCD turned on: the CPU's LCDC write setting bit 7, then the PPU's
/// dot, leaves line 0's first dot's start after the write's (`first_at`,
/// dot 1), the line drawn (line 0, LCDC's object size), OAM and its latches
/// as they were.
pub(crate) fn lcd_on_agrees(
    mut dmg: Ppu,
    vram: &Vram,
    mut ints: Interrupts,
    k: Any,
) -> (bool, Ppu) {
    let k = unmatched(k);
    let was = kept_of(&dmg, k);
    let latches = latches_of(&dmg);
    dmg.write_lcdc(dmg.lcdc | LCDC_ON_B, &mut ints);
    dmg.run_display(vram, &mut ints);
    dmg.run_display(vram, &mut ints);
    let ok = first_at(&dmg)
        & (first_dot_of(&dmg) == 1)
        & keeps(&dmg, was, k)
        & latches_are(&dmg, latches);
    (ok, dmg)
}

/// The scan's glue's states: its reads' (`scan_at`) and its tail's
/// (`tail_at`).
const fn scan_states(state: State) -> bool {
    matches!(
        state,
        State::OamScanObject | State::Mode3Start | State::Mode3PalettesLock
    )
}

/// Mode 3's states, the line drawn's (`HBlankStart`) with them: where mode 3's
/// glue takes the PPU.
const fn mode3_states(state: State) -> bool {
    matches!(
        state,
        State::Mode3Start
            | State::Mode3
            | State::Mode3Pixel
            | State::Mode3ObjectWait
            | State::Mode3ObjectFetch
            | State::Mode3ObjectHigh
            | State::Mode3WindowDelay
            | State::Mode3ObjectAttributes
            | State::Mode3ObjectLow
            | State::HBlankStart
    )
}

/// Line 0's dots before mode 3's loop are no other phase's: no PPU at one
/// (`first_from`) is in the scan's glue's states or mode 3's, or where
/// HBlank's glue (`hblank_at`) or VBlank's (`vblank_at`) takes it.
pub(crate) fn first_excludes(dmg: &Ppu) -> bool {
    let state = dmg.pace.state;
    let other = scan_states(state) | mode3_states(state) | hblank_at(dmg) | vblank_at(dmg);
    !(first_from(dmg) & other)
}
