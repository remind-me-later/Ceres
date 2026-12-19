//! The state machine's timing outside mode 3 that differs by model and
//! speed: line 153's delays and what LY and its comparison show there,
//! line 0's WY countdown, and the scheduled WY check's offset and what it
//! compares with. One table a revision and speed (`StateTiming`), as
//! `timing` keeps the LCD's phases and the CPU's delays, so the state
//! machine reads data where it branched on the model.

use super::{PpuCore, model_ge_cgb_d};

/// A revision's and speed's timing of the states outside mode 3.
#[derive(Clone, Copy)]
pub(super) struct StateTiming {
    /// Dots from `Line153Ly` (LY reads 153) to `Line153LyZero`.
    pub line153_ly_wait: i32,
    /// LY reads 0 early, and the compare comes in the half dot before
    /// `Line153LyZero`'s work: the CGB up to revision C, in double speed.
    pub line153_early_ly_zero: bool,
    /// `Line153LyZero` resets LY to 0 (the others reset it at
    /// `Line153Compare`).
    pub line153_ly_zero_resets_ly: bool,
    /// Dots from `Line153LyZero` to `Line153Compare`.
    pub line153_compare_wait: i32,
    /// What LY=LYC compares with from `Line153Compare` (-1: nothing).
    pub line153_comparison: i32,
    /// Dots from `Line153Compare` to the compare with line 0.
    pub line153_compare_zero_wait: i32,
    /// Dots from the compare with line 0 to `Line153LycGlitch`.
    pub line153_rest_wait: i32,
    /// Dots into line 0 until its WY match is decided.
    pub line0_wy_countdown: u8,
    /// The scheduled WY check runs where `(phase + offset) & 7` is 0.
    pub wy_check_offset: u8,
    /// WY compares with the line LY=LYC compares with, where it compares
    /// with one (otherwise with the line drawn).
    pub wy_compares_ly: bool,
}

const DMG_STATE_TIMING: StateTiming = StateTiming {
    line153_ly_wait: 4,
    line153_early_ly_zero: false,
    line153_ly_zero_resets_ly: true,
    line153_compare_wait: 2,
    line153_comparison: -1,
    line153_compare_zero_wait: 5,
    line153_rest_wait: 11,
    line0_wy_countdown: 6,
    wy_check_offset: 2,
    wy_compares_ly: true,
};

/// The CGB up to revision C: the compare with line 0 a dot earlier, and
/// WY against the line drawn.
const CGB_C_STATE_TIMING: StateTiming = StateTiming {
    line153_compare_zero_wait: 4,
    line153_rest_wait: 12,
    line0_wy_countdown: 7,
    wy_check_offset: 0,
    wy_compares_ly: false,
    ..DMG_STATE_TIMING
};

/// The CGB up to revision C in double speed: LY reads 0 early.
const CGB_C_DOUBLE_SPEED_STATE_TIMING: StateTiming = StateTiming {
    line153_ly_wait: 3,
    line153_early_ly_zero: true,
    line153_ly_zero_resets_ly: false,
    line153_compare_wait: 3,
    line153_comparison: 153,
    line153_compare_zero_wait: 5,
    line153_rest_wait: 11,
    line0_wy_countdown: 8,
    wy_check_offset: 6,
    wy_compares_ly: true,
};

/// The CGB from revision D: LY reads 0 sooner, and compares with 153
/// longer.
const CGB_D_STATE_TIMING: StateTiming = StateTiming {
    line153_ly_wait: 2,
    line153_ly_zero_resets_ly: false,
    line153_compare_wait: 4,
    line153_comparison: 153,
    ..CGB_C_STATE_TIMING
};

/// The CGB from revision D in double speed.
const CGB_D_DOUBLE_SPEED_STATE_TIMING: StateTiming = StateTiming {
    line153_compare_zero_wait: 5,
    line153_rest_wait: 11,
    line0_wy_countdown: 8,
    wy_check_offset: 6,
    wy_compares_ly: true,
    ..CGB_D_STATE_TIMING
};

/// The timing of the states outside mode 3 for a model (`cgb`: CGB
/// hardware, `cgb_d`: revision D or later) and speed. The DMG has one
/// speed.
pub(super) const fn state_timing_of(cgb: bool, cgb_d: bool, double_speed: bool) -> StateTiming {
    if !cgb {
        DMG_STATE_TIMING
    } else if cgb_d {
        if double_speed {
            CGB_D_DOUBLE_SPEED_STATE_TIMING
        } else {
            CGB_D_STATE_TIMING
        }
    } else if double_speed {
        CGB_C_DOUBLE_SPEED_STATE_TIMING
    } else {
        CGB_C_STATE_TIMING
    }
}

impl PpuCore {
    /// The timing of the states outside mode 3 for the model and speed.
    pub(super) const fn state_timing(&self) -> StateTiming {
        state_timing_of(
            self.is_cgb_hardware(),
            model_ge_cgb_d(self.model),
            self.double_speed(),
        )
    }
}
