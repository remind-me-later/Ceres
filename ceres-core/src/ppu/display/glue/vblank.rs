//! The PPU's dots from the last visible line's end to line 0's start: the
//! end of line 143 (its HBlank, which runs as the other lines' up to
//! `NextLine`), VBlank's lines 144 to 152, and line 153, as the HBlank
//! glue (`hblank`) takes the PPU on either side.
//!
//! Line 143's end is the HBlank glue's states, the line's end taken as line
//! 142's (`hblank::hblank_line_at`), up to `NextLine`'s run at 896 (the
//! next line's -16), which goes on to VBlank. The state machine then runs
//! at half dots its states fix (`run_of`, counted on past the line's end
//! from 912): `VBlankLy` at 900, `VBlankLyCompare` at 904,
//! `VBlankLineRest` at 906, and `VBlankLineEnd` at the next line's 896,
//! where the line steps as at `NextLine`; line 153's `Line153Ly` at 900,
//! `Line153LyZero` at 908, `Line153Compare` at the next line's 0,
//! `Line153CompareZero` at 10, `Line153LycGlitch` at 32, and `FrameEnd`
//! at 896, which steps the line to 0 and starts its scan (`line_start`:
//! the HBlank glue's `LineOamWriteLock`, `hblank::hblank_at`). Between dots
//! the LCD timing's clock is the next run's, less the dots slept to it,
//! around the line's end; the line's length is 0 (`LineEnd` cleared it).
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the claims (Charon takes them)"
    )
)]
#![expect(
    clippy::needless_bitwise_bool,
    reason = "written for Aeneas (Lean), as the glue is: a lazy && is a branch"
)]

use {
    super::dma::{DmaSeen, put_dma, same_dma, seen_dma},
    super::{
        Kept,
        hblank::{ends_line, hblank_at, hblank_line_at},
        keeps, kept_of, latches_are, latches_of, line_clock,
        scan::frame_ok,
        ticked,
    },
    crate::{
        interrupts::Interrupts,
        ppu::{
            Ppu,
            display::{LAST_LINE, LINE_LENGTH, LINES, State, objects::relation::Line},
        },
    },
};

/// The half dots of a line.
const LINE_H: i32 = 2 * LINE_LENGTH;

/// The half dot at which the state machine next runs from one of VBlank's
/// states, counted from the start of the line its dot is on (past the
/// line's end from `LINE_H`), and the most dots its sleep takes to it;
/// another state's is none (-1).
pub(crate) const fn run_of(state: State) -> (i32, i32) {
    match state {
        State::VBlankLy | State::Line153Ly => (LINE_H - 12, 2),
        State::VBlankLyCompare => (LINE_H - 8, 2),
        State::VBlankLineRest => (LINE_H - 6, 1),
        State::VBlankLineEnd => (2 * LINE_H - 16, LINE_LENGTH - 5),
        State::Line153LyZero => (LINE_H - 4, 4),
        State::Line153Compare => (LINE_H, 2),
        State::Line153CompareZero => (LINE_H + 10, 5),
        State::Line153LycGlitch => (LINE_H + 32, 11),
        State::FrameEnd => (2 * LINE_H - 16, LINE_LENGTH - 24),
        _ => (-1, 0),
    }
}

/// The lines each of VBlank's states is on (the line a step runs from):
/// VBlank's lines for its own, line 153 for line 153's.
const fn lines_of(state: State) -> (u8, u8) {
    match state {
        State::VBlankLy | State::VBlankLyCompare | State::VBlankLineRest | State::VBlankLineEnd => {
            (LINES, LAST_LINE - 1)
        }
        _ => (LAST_LINE, LAST_LINE),
    }
}

/// A dot's start from the last visible line's end to line 0's start: line
/// 143's end as the HBlank glue has it, or one of VBlank's states on its
/// line, at the clock its next run and sleep put it.
pub(crate) fn vblank_at(dmg: &Ppu) -> bool {
    if !frame_ok(dmg) {
        return false;
    }
    let line = dmg.d.current_line;
    let pace = &dmg.pace;
    if ends_line(pace.state) {
        return (line == LINES - 1) & hblank_line_at(dmg, LINES - 2);
    }
    let (run, most) = run_of(pace.state);
    if (run < 0) | (pace.wait < 1) | (pace.wait > most) {
        return false;
    }
    let (first, last) = lines_of(pace.state);
    // The clock, around the line's end.
    let at = run - 2 * (pace.wait - 1);
    let at = if at >= LINE_H { at - LINE_H } else { at };
    (pace.cfl == 0)
        & (line >= first)
        & (line <= last)
        // Past line 0 the clock is the line's length's (`clock_lead`).
        & dmg.d.line_clock_valid
        & (dmg.d.timing.position().half_dot == at)
        & !dmg.d.half_dot
}

/// What a dot from the last visible line's end to line 0's start starts
/// from.
pub(crate) fn vblank_from(dmg: &Ppu) -> bool {
    vblank_at(dmg)
}

/// The next line's LY: one more, 0 after line 153.
const fn next_ly(ly: u8) -> u8 {
    if ly < LAST_LINE { ly + 1 } else { 0 }
}

/// A dot from the last visible line's end to line 0's start, the PPU's two
/// units (`run_display`): it leaves the next such dot's start, or, from
/// `FrameEnd`'s run, line 0's start as the HBlank glue has it
/// (`hblank_at`); the LCD timing's clock two half dots on, the line drawn as
/// it was but the next where the dot ran a line's step (the dot from 896:
/// `NextLine`, `VBlankLineEnd`, `FrameEnd`), and OAM and its latches as they
/// were (`Kept`).
///
/// It does so beside any OAM DMA the PPU sees (`dma`), which it leaves as it
/// was: put in for the dot, what the PPU saw put back after it.
pub(crate) fn vblank_agrees(
    mut dmg: Ppu,
    mut ints: Interrupts,
    k: u8,
    dma: DmaSeen,
) -> (bool, Ppu) {
    let starts = matches!(dmg.pace.state, State::FrameEnd) & (dmg.pace.wait == 1);
    let clock = line_clock(&dmg);
    let was = kept_of(&dmg, k);
    let latches = latches_of(&dmg);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    dmg.run_display(&mut ints);
    dmg.run_display(&mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let ok = if starts {
        hblank_at(&dmg)
    } else {
        vblank_at(&dmg)
    };
    let steps = clock == LINE_H - 16;
    let ly = if steps {
        next_ly(was.line.ly)
    } else {
        was.line.ly
    };
    let next = Kept {
        line: Line {
            ly,
            tall: was.line.tall,
        },
        byte: was.byte,
        registers: was.registers,
    };
    let kept = ticked(&dmg, clock + 2) & latches_are(&dmg, latches) & keeps(&dmg, next, k);
    (ok & kept & left, dmg)
}
