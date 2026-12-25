//! WY's match in the frame, ceres's (`WyMatch`), against the netlist's (REJO):
//! both check WY against the line once an M-cycle, with the window on, the
//! netlist as hclk rises (`background::relation::rest::wy_edge_agrees`), ceres
//! where the grid of eight half dots turns, if a write asked for a check, and
//! as a line's scan starts. A match holds for the frame, whatever WY and LCDC
//! are after it, so neither side's follows from the registers: what the PPU's
//! dots keep (`wy_follows`, of `Kept`) is that ceres's is, in an M-cycle, the
//! match it began with (`Began`), and from its check on that or the line's.

use {
    super::{
        super::{LINE_LENGTH, state::State},
        hblank::{LINE_H, hblank_at},
        lcd::{first_at, first_dot_of},
        line_clock,
        scan::timing_at,
        vblank::vblank_at,
    },
    crate::{
        CgbMode, Model,
        ppu::{LCDC_ON_B, LCDC_WIN_EN_B, LINES, Ppu},
        widen::i32_of,
    },
};

/// The clock (`line_clock`) of the dot `NextLine` runs in: from there VBlank's
/// first line is drawn.
const NEXT_LINE: i32 = 2 * LINE_LENGTH - 16;

/// An M-cycle's begin, `run` half dots ago (0 to 8, even), with the frame's
/// match as the netlist's latch had it.
#[derive(Clone, Copy)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) struct Began {
    pub matched: bool,
    pub run: u8,
}

/// A dot on.
pub(crate) const fn dot_on(began: Began) -> Began {
    Began {
        matched: began.matched,
        run: began.run.wrapping_add(2),
    }
}

/// WY matches the line the M-cycle checks, `run` half dots into it, the window
/// on: the line drawn, or, as it starts, the one before, up to the M-cycle its
/// scan starts in.
const fn hits(dmg: &Ppu, run: u8) -> bool {
    let line = dmg.core.d.current_line;
    let before = match dmg.pace.state {
        State::LineOamWriteLock | State::LineLy => line != 0,
        State::OamScanStart => (line != 0) & (run != 0),
        _ => false,
    };
    let checked = if before { line - 1 } else { line };
    (dmg.core.lcdc & LCDC_WIN_EN_B != 0) & (dmg.core.wy == checked)
}

/// The line the match compares with (`ly_for_comparison`) is the one checked.
const fn compares(dmg: &Ppu) -> bool {
    let line = dmg.core.d.current_line;
    let compared = dmg.core.d.ly_for_comparison;
    match dmg.pace.state {
        State::LineOamWriteLock | State::LineLy if line != 0 => compared == i32_of(line) - 1,
        State::OamScanStart if line != 0 => compared == -1,
        // Cut lines (`dmg-lines-not-cut`).
        State::LongLineEnd | State::Mode3Abort | State::AbortedLineStart => false,
        _ => compared == i32_of(line),
    }
}

/// `wy_follows` on a visible line, line 0's match decided: up to the check the
/// match is the one the M-cycle began with, and the check is to come if it
/// would change it; from the check on, that or the line's.
const fn checked(dmg: &Ppu, matched: bool, run: u8) -> bool {
    let m = &dmg.core.d.wy_match;
    let hit = hits(dmg, run);
    // The scan's start checks too.
    let starts = matches!(dmg.pace.state, State::OamScanStart) & (run == 0);
    let to_come = m.scheduled | starts;
    let before = (m.triggered == matched) & (m.triggered | !hit | to_come);
    let after = m.triggered == (matched | hit);
    if run == 0 {
        before
    } else if run == 2 {
        before | after
    } else {
        after
    }
}

/// `wy_follows` in VBlank and at the frame's end: no match, but in the M-cycles
/// up to the one the netlist drops it in; ceres's own is dropped as the frame
/// ends.
fn vblank_follows(dmg: &Ppu, began: Began) -> bool {
    let clock = line_clock(dmg);
    let first = (dmg.core.d.current_line == LINES)
        & ((clock > NEXT_LINE) | (clock == 0) & (began.run == 8));
    let compared = match dmg.pace.state {
        State::Line153LycGlitch | State::FrameEnd => dmg.core.d.ly_for_comparison == 0,
        _ => true,
    };
    (!began.matched | first) & compared
}

/// The states of a line's start, to its scan's first sprite: line 0's match is
/// decided in them.
const fn frame_starts(dmg: &Ppu) -> bool {
    match dmg.pace.state {
        State::LineOamWriteLock | State::LineLy | State::OamScanStart => true,
        State::OamScanObject => dmg.pace.scan_index == 0,
        _ => false,
    }
}

/// The M-cycles start where the line's clock is a multiple of eight half dots,
/// and the grid of the scheduled check two into its eight.
fn on_grid(dmg: &Ppu, run: u8) -> bool {
    let clock = if dmg.core.d.half_dot {
        line_clock(dmg) - 1
    } else {
        line_clock(dmg)
    };
    (dmg.core.d.wy_match.phase == (run + 2) & 7) & (clock & 7 == i32_of(run & 7))
}

/// The dots left to line 0's decision, which each dot counts in its first unit,
/// by the clock.
fn counted(dmg: &Ppu) -> i32 {
    let clock = line_clock(dmg) + i32::from(dmg.core.d.half_dot);
    LINE_LENGTH - 1 - clock / 2
}

/// The PPU's match in the frame, `began` how the M-cycle did (0 to 8 half dots
/// ago): the grid of the scheduled check starts with the M-cycle; on line 0
/// the match is decided some dots into the frame (`line0_countdown`), whatever
/// it was; and with the LCD off there is none.
pub(crate) fn wy_follows(dmg: &Ppu, began: Began) -> bool {
    let d = &dmg.core.d;
    let m = &d.wy_match;
    let line = d.current_line;
    let count = m.line0_countdown;
    if dmg.core.lcdc & LCDC_ON_B == 0 {
        return !m.triggered & !began.matched & (count == 0) & (d.ly_for_comparison == 0);
    }
    let run = began.run;
    if (run > 8) | (run & 1 != 0) | !d.timing.sound() {
        return false;
    }
    if !on_grid(dmg, run) {
        return false;
    }
    if line >= LINES {
        return vblank_follows(dmg, began);
    }
    if count != 0 {
        return (line == 0)
            & frame_starts(dmg)
            & (counted(dmg) == i32_of(count))
            & !began.matched
            & (d.ly_for_comparison == 0);
    }
    if matches!(dmg.pace.state, State::FirstLine) {
        // The dot after the write, which an M-cycle starts with and none ends in.
        return (line == 0)
            & (run == 0)
            & !began.matched
            & !m.triggered
            & m.scheduled
            & (d.ly_for_comparison == 0);
    }
    // Line 0 starts with its match to come: the count above, or none yet.
    let undecided = (line == 0)
        & matches!(
            dmg.pace.state,
            State::LineOamWriteLock | State::LineLy | State::OamScanStart
        );
    // The scan starts with an M-cycle: its state sleeps no dot within one.
    let within = matches!(dmg.pace.state, State::OamScanStart) & (run & 7 != 0);
    !undecided & !within & compares(dmg) & checked(dmg, began.matched, run)
}

/// The match the netlist's latch holds as an M-cycle ends, `before` as it
/// began, on ceres's line and registers. The line's first half dots (`starts`)
/// end the line before's last M-cycle, which checked that one. VBlank holds
/// none.
pub(crate) const fn latched(dmg: &Ppu, starts: bool, before: bool) -> bool {
    let line = dmg.core.d.current_line;
    // One Boolean expression: an `if` whose arm is a comparison comes out of
    // Aeneas as a proposition.
    let visible = (starts & (line != 0) & (line <= LINES)) | (!starts & (line < LINES));
    let checked = if starts { line.wrapping_sub(1) } else { line };
    visible & (before | ((dmg.core.lcdc & LCDC_WIN_EN_B != 0) & (dmg.core.wy == checked)))
}

/// Mode 3's states, line 0's last lock among them, where its loop starts.
const fn in_mode3(state: State) -> bool {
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
            | State::FirstLineVramLock
    )
}

/// The scan's states between two dots.
const fn in_scan(state: State) -> bool {
    matches!(
        state,
        State::OamScanObject | State::Mode3PalettesLock | State::Mode3Start
    )
}

/// Where the line's relation has ceres's PPU as an M-cycle ends.
#[derive(Clone, Copy, Debug)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) enum Place {
    Scan,
    Mode3,
    /// A line's first dot is HBlank's too.
    HBlank,
    VBlank,
    /// Line 0 after the LCD is turned on.
    First,
}

/// Ceres's PPU at the line's half dot `h` (`-7` its first), as the glue of `place`
/// has it.
#[expect(clippy::manual_range_contains, reason = "Aeneas takes no ranges")]
fn placed(dmg: &Ppu, h: i32, place: Place) -> bool {
    let clock = if h == -7 {
        LINE_H - 8
    } else if (h < 1) | (h > LINE_H - 9) {
        return false;
    } else {
        h - 1
    };
    match place {
        Place::Scan => in_scan(dmg.pace.state) && (h != -7) && timing_at(dmg, h),
        Place::Mode3 => (h != -7) && in_mode3(dmg.pace.state),
        Place::HBlank => hblank_at(dmg) && line_clock(dmg) == clock,
        Place::VBlank => vblank_at(dmg) && line_clock(dmg) == clock,
        Place::First => first_at(dmg) && 2 * first_dot_of(dmg) - 1 == h,
    }
}

/// An M-cycle of a DMG that ends at the line's half dot `h`, the LCD on, WY's
/// match followed through it from `before`: the next begins with the netlist's
/// (`latched`).
pub(crate) fn next_begins(dmg: &Ppu, h: i32, place: Place, before: bool) -> bool {
    let ended = Began {
        matched: before,
        run: 8,
    };
    // The PPU the harness takes (`any_dmg`): the claim is of no other.
    let taken = (dmg.model == Model::DmgB)
        & matches!(dmg.cgb_mode, CgbMode::Dmg)
        & !dmg.double_speed
        & (dmg.core.lcdc & LCDC_ON_B != 0);
    if !(taken && wy_follows(dmg, ended) && placed(dmg, h, place)) {
        return true;
    }
    begins(dmg, latched(dmg, h == -7, before))
}

/// `wy_follows` where an M-cycle starts, which is where the CPU's writes land: a
/// write of WY or LCDC schedules the check that takes it (`schedule_wy_check`), so
/// the match is still the one the M-cycle begins with.
fn begins(dmg: &Ppu, matched: bool) -> bool {
    wy_follows(dmg, Began { matched, run: 0 })
}

#[cfg(test)]
mod tests {
    use {
        super::{super::line_clock, Began, NEXT_LINE, dot_on, latched, wy_follows},
        crate::{
            Model,
            interrupts::Interrupts,
            ppu::{LCDC_ON_B, LCDC_WIN_EN_B, Ppu, vram::Vram},
        },
    };

    /// The next of a sequence of bytes (xorshift).
    const fn next(seed: &mut u32) -> u32 {
        *seed ^= *seed << 13;
        *seed ^= *seed >> 17;
        *seed ^= *seed << 5;
        *seed
    }

    const fn began(matched: bool) -> Began {
        Began { matched, run: 0 }
    }

    /// Every dot of frames, WY and LCDC's window bit written between M-cycles,
    /// WY often to a line near the one drawn, and the LCD turned off and on.
    #[test]
    fn wy_follows_the_netlists_match() {
        let vram = Vram::default();
        let mut seed = 0x5EED_1234;
        let mut lines = [0_u32; 2];
        let mut changed = 0_u32;
        for run in 0..300_u32 {
            let mut ints = Interrupts::default();
            let mut ppu = Ppu::new(Model::DmgB);
            ppu.write_lcdc(0, &mut ints);
            for _ in 0..3 {
                let [wy, wx, lcdc, _] = next(&mut seed).to_le_bytes();
                ppu.write_wy(if run % 4 == 0 { 0 } else { wy % 160 });
                ppu.write_wx(if wx == 166 { 7 } else { wx });
                ppu.write_lcdc(lcdc | LCDC_ON_B, &mut ints);
                // The LCD comes on a dot before the M-cycle ends.
                ppu.run_display(&vram, &mut ints);
                ppu.run_display(&vram, &mut ints);
                let mut matched = false;
                assert!(wy_follows(&ppu, began(false)), "run {run}: on");
                for cycle in 0..next(&mut seed) % (114 * 400) {
                    let mut from = began(matched);
                    for dot in 0..4 {
                        ppu.run_display(&vram, &mut ints);
                        ppu.run_display(&vram, &mut ints);
                        from = dot_on(from);
                        assert!(
                            wy_follows(&ppu, from),
                            "run {run}, M-cycle {cycle}, dot {dot}: line {}, {:?} in {}, clock {}, \
                             WY {}, LCDC {:02X}, matched {} from {matched}, scheduled \
                             {}, phase {}, countdown {}, compared {}",
                            ppu.d.current_line,
                            ppu.pace.state as u8,
                            ppu.pace.wait,
                            line_clock(&ppu),
                            ppu.wy,
                            ppu.lcdc,
                            ppu.d.wy_match.triggered,
                            ppu.d.wy_match.scheduled,
                            ppu.d.wy_match.phase,
                            ppu.d.wy_match.line0_countdown,
                            ppu.d.ly_for_comparison,
                        );
                    }
                    matched = latched(&ppu, line_clock(&ppu) == NEXT_LINE + 8, matched);
                    lines[usize::from(matched)] += 1;
                    if next(&mut seed).is_multiple_of(if run % 2 == 0 { 8 } else { 400 }) {
                        let [which, wy, near, _] = next(&mut seed).to_le_bytes();
                        let line = ppu.d.current_line;
                        match which % 4 {
                            0 => ppu.write_lcdc(ppu.lcdc ^ LCDC_WIN_EN_B, &mut ints),
                            1 => ppu.write_lcdc(ppu.lcdc ^ 0x51, &mut ints),
                            2 => ppu.write_wy(wy),
                            _ => ppu.write_wy((line + near % 3).wrapping_sub(1)),
                        }
                        changed += 1;
                    }
                    assert!(
                        wy_follows(&ppu, began(matched)),
                        "run {run}, after M-cycle {cycle}: line {}, {:?} in {}, clock {}, matched \
                         {} for {matched}",
                        ppu.d.current_line,
                        ppu.pace.state as u8,
                        ppu.pace.wait,
                        line_clock(&ppu),
                        ppu.d.wy_match.triggered,
                    );
                }
                ppu.write_lcdc(ppu.lcdc & !LCDC_ON_B, &mut ints);
                assert!(wy_follows(&ppu, began(false)), "run {run}: off");
            }
        }
        assert!(
            lines.iter().all(|&n| n > 100_000) & (changed > 100_000),
            "both matched and not, and written: {lines:?}, {changed}"
        );
    }
}
