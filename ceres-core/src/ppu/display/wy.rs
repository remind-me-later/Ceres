//! WY's match in the frame (`WyMatch`), which the window needs to start on
//! a line, and the match's sources: the check as a line and its scan start
//! (`Ppu::wy_check`), the check a write to WY or LCDC schedules, made on a
//! half dot of a cycle of eight (`Ppu::step_wy_match`), line 0's, decided
//! some dots into the frame (`Ppu::unit_start`), and CGB-C's, from its late
//! WY and LCDC (`Ppu::cgb_c_unit`). Mode 3 reads the match and writes none
//! of it.

use crate::widen::i32_of;
use {
    super::state::State,
    crate::ppu::{LCDC_ON_B, LCDC_WIN_EN_B, Ppu, PpuCore},
};

#[derive(Clone, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(super) struct WyMatch {
    /// WY matched LY in this frame.
    pub triggered: bool,
    /// A write to WY or LCDC asked for a check, not made yet.
    pub scheduled: bool,
    /// SameBoy's `wy_check_modulo`: half dots since the LCD was turned on,
    /// modulo 8 (a T-cycle each in double speed, two a dot in single speed).
    pub phase: u8,
    /// Dots until line 0's match is decided (0: none to come).
    pub line0_countdown: u8,
}

impl PpuCore {
    /// A write to WY or LCDC: a check at the cycle's next turn
    /// (`Ppu::step_wy_match`).
    pub(in crate::ppu) const fn schedule_wy_check(&mut self) {
        self.d.wy_match.scheduled = true;
    }
}

impl Ppu {
    /// WY against the line (against the line LY compares, on the DMG and in
    /// double speed): a match with the window on holds for the frame.
    pub(super) fn wy_check(&mut self) {
        if self.lcdc & LCDC_ON_B == 0 {
            return;
        }
        let comparison =
            if (!self.is_cgb_hardware() || self.double_speed()) && self.d.ly_for_comparison != -1 {
                i32_of(self.d.ly_for_comparison.to_le_bytes()[0])
            } else {
                i32_of(self.d.current_line)
            };
        if self.lcdc & LCDC_WIN_EN_B != 0 && i32_of(self.wy) == comparison {
            self.d.wy_match.triggered = true;
        }
    }

    /// Half a dot passes. SameBoy runs the scheduled WY check on a grid of
    /// 8 of them (counted from the moment the LCD was turned on), which sits
    /// at a different offset in each speed and hardware.
    #[expect(
        clippy::verbose_bit_mask,
        reason = "Aeneas (lean/) does not model trailing_zeros"
    )]
    pub(in crate::ppu) fn step_wy_match(&mut self) {
        self.d.wy_match.phase = (self.d.wy_match.phase + 1) & 7;
        if self.d.wy_match.scheduled && !self.d.wy_match.triggered {
            let offset = if self.double_speed {
                6
            } else if self.is_cgb_hardware() {
                0
            } else {
                2
            };
            if (self.d.wy_match.phase + offset) & 7 == 0 {
                self.d.wy_match.scheduled = false;
                self.wy_check();
                if self.pace.state == State::Mode3Pixel
                    && self.is_cgb_hardware()
                    && !self.double_speed()
                {
                    self.pace.window.wy_just_checked = true;
                }
            }
        }
    }
}
