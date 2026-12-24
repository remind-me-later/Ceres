//! WY's match in the frame, ceres's (`WyMatch`), with WY and LCDC's window bit
//! as they were when the LCD was turned on: on a visible line it is whether the
//! window is on and WY not past the line (`reached`), as the netlist's
//! (`background::relation::rest::wy_edge_agrees`). The PPU's dots keep it so
//! (`wy_follows`, of `Kept`).

use {
    super::super::{LINE_LENGTH, MODE2_LENGTH, state::State},
    crate::{
        ppu::{LCDC_ON_B, LCDC_WIN_EN_B, LINES, Ppu},
        widen::i32_of,
    },
};

/// WY matched on the line `line` or one before it, with the window on.
const fn reached(dmg: &Ppu, line: u8) -> bool {
    (dmg.core.lcdc & LCDC_WIN_EN_B != 0) & (dmg.core.wy <= line)
}

/// The match is the one the line `line` gives.
const fn matched(dmg: &Ppu, line: u8) -> bool {
    dmg.core.d.wy_match.triggered == reached(dmg, line)
}

/// Line 0's match is decided again by the line's last half dot but one, or was:
/// a dot moves the clock two half dots and counts one down, both in its first
/// unit, so by the dot that reads the scan's first sprite it is over.
const fn counting(dmg: &Ppu) -> bool {
    let count = i32_of(dmg.core.d.wy_match.line0_countdown);
    (count == 0) | (dmg.core.d.timing.position().half_dot <= 2 * LINE_LENGTH - 2 - 2 * count)
}

/// `wy_follows` on line 0 after the LCD is turned on, up to its mode 3: no
/// match until the check LCDC's write scheduled, on the grid's sixth half dot.
const fn first_follows(dmg: &Ppu) -> bool {
    let m = &dmg.core.d.wy_match;
    let to_check = !m.triggered & m.scheduled;
    match dmg.pace.state {
        State::LcdOn => to_check & (m.phase == 0),
        State::FirstLine => to_check & (m.phase <= 2),
        // Each dot slept of the state's `MODE2_LENGTH - 4` was two half dots of
        // the grid.
        _ => {
            let counted = match m.phase {
                0 | 1 => MODE2_LENGTH - 4,
                2 | 3 => MODE2_LENGTH - 5,
                _ => MODE2_LENGTH - 6,
            };
            matched(dmg, 0) | to_check & (m.phase <= 5) & (dmg.pace.wait >= counted)
        }
    }
}

/// `wy_follows` on line 0 of a frame, up to its scan's first sprite: the check
/// as the line starts, then the countdown's.
const fn line0_follows(dmg: &Ppu) -> bool {
    matched(dmg, 0) & counting(dmg) & (dmg.core.d.ly_for_comparison == 0)
}

/// `wy_follows` as another line starts, the match still the line before's.
const fn line_follows(dmg: &Ppu, line: u8) -> bool {
    let compared = dmg.core.d.ly_for_comparison;
    match dmg.pace.state {
        State::OamScanStart => (compared == -1) & (matched(dmg, line) | matched(dmg, line - 1)),
        _ => (compared == i32_of(line) - 1) & matched(dmg, line - 1),
    }
}

/// The PPU's match in the frame is what WY, LCDC and its line give, as far as
/// the line has decided it: on line 0 after the LCD is turned on by the check
/// LCDC's write scheduled, in its first dots; on another, by the check as its
/// scan starts (`Ppu::wy_check`); line 0's again a few dots in
/// (`line0_countdown`). A check a write schedules changes nothing then.
pub(crate) const fn wy_follows(dmg: &Ppu) -> bool {
    let d = &dmg.core.d;
    let line = d.current_line;
    let compared = d.ly_for_comparison;
    let counted = d.wy_match.line0_countdown == 0;
    if dmg.core.lcdc & LCDC_ON_B == 0 {
        return !d.wy_match.triggered & counted & (compared == 0);
    }
    if line >= LINES {
        // VBlank's match is dropped as the frame ends.
        return match dmg.pace.state {
            State::Line153LycGlitch | State::FrameEnd => compared == 0,
            _ => true,
        };
    }
    match dmg.pace.state {
        State::LcdOn | State::FirstLine | State::FirstLineOamLock => {
            (line == 0) & counted & (compared == 0) & first_follows(dmg)
        }
        State::LineOamWriteLock | State::LineLy | State::OamScanStart => {
            if line == 0 {
                line0_follows(dmg)
            } else {
                counted & line_follows(dmg, line)
            }
        }
        State::OamScanObject if (line == 0) & (dmg.pace.scan_index == 0) => line0_follows(dmg),
        // Cut lines (`dmg-lines-not-cut`).
        State::LongLineEnd | State::Mode3Abort | State::AbortedLineStart => false,
        _ => counted & (compared == i32_of(line)) & matched(dmg, line),
    }
}

#[cfg(test)]
mod tests {
    use {
        super::wy_follows,
        crate::{
            Model,
            interrupts::Interrupts,
            ppu::{Ppu, vram::Vram},
        },
    };

    /// The next of a sequence of bytes (xorshift).
    const fn next(seed: &mut u32) -> u32 {
        *seed ^= *seed << 13;
        *seed ^= *seed >> 17;
        *seed ^= *seed << 5;
        *seed
    }

    /// Every dot of frames whose WY, WX and LCDC were written with the LCD off,
    /// the LCD turned off and on at any dot, and written meanwhile with bytes
    /// that change neither WY nor the window's bit.
    #[test]
    fn wy_follows_the_line() {
        let vram = Vram::default();
        let mut seed = 0x5EED_1234;
        let mut lines = [0_u32; 2];
        for run in 0..400_u32 {
            let mut ints = Interrupts::default();
            let mut ppu = Ppu::new(Model::DmgB);
            ppu.write_lcdc(0, &mut ints);
            assert!(wy_follows(&ppu), "off at the start");
            for _ in 0..3 {
                let [wy, wx, lcdc, _] = next(&mut seed).to_le_bytes();
                ppu.write_wy(match run % 4 {
                    0 => 0,
                    1 => wy % 8,
                    2 => 140 + wy % 16,
                    _ => wy,
                });
                ppu.write_wx(if wx == 166 { 7 } else { wx });
                ppu.write_lcdc(lcdc | 0x80, &mut ints);
                assert!(wy_follows(&ppu), "run {run}: as the LCD is turned on");
                let dots = next(&mut seed) % (456 * 200);
                for dot in 0..dots {
                    if next(&mut seed).is_multiple_of(64) {
                        if dot % 2 == 0 {
                            ppu.write_wy(ppu.wy);
                        } else {
                            ppu.write_lcdc(ppu.lcdc ^ 0x51, &mut ints);
                        }
                    }
                    ppu.run_display(&vram, &mut ints);
                    ppu.run_display(&vram, &mut ints);
                    lines[usize::from(ppu.d.wy_match.triggered)] += 1;
                    assert!(
                        wy_follows(&ppu),
                        "run {run}, dot {dot}: line {}, {:?} in {}, WY {}, LCDC {:02X}, matched \
                         {}, scheduled {}, phase {}, countdown {}, compared {}",
                        ppu.d.current_line,
                        ppu.pace.state as u8,
                        ppu.pace.wait,
                        ppu.wy,
                        ppu.lcdc,
                        ppu.d.wy_match.triggered,
                        ppu.d.wy_match.scheduled,
                        ppu.d.wy_match.phase,
                        ppu.d.wy_match.line0_countdown,
                        ppu.d.ly_for_comparison,
                    );
                }
                ppu.write_lcdc(ppu.lcdc & 0x7F, &mut ints);
                assert!(wy_follows(&ppu), "run {run}: as the LCD is turned off");
            }
        }
        assert!(
            lines.iter().all(|&n| n > 100_000),
            "both matched and not: {lines:?}"
        );
    }
}
