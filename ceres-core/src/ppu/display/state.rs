//! The line and frame state machine.
//!
//! The display sleeps for a number of dots between the points where
//! something observable happens. [`State`] names the code that runs when a
//! sleep ends; its values are SameBoy's `display_state` numbers, so a trace
//! can still be compared against SameBoy. The values above 199 are not
//! sleeps but loop heads the machine passes through.

use crate::widen::i32_of;
use {
    super::{
        LAST_LINE, LINE_LENGTH, LINES, MODE2_LENGTH,
        mode3::{Mode3Flow, mode3},
        model_ge_cgb_d, pos,
        window::Window,
    },
    crate::{
        interrupts::Interrupts,
        ppu::{Oam, Ppu, STAT_MODE_B, oam_bug::NO_ROW},
    },
};

/// Dots from `HBlankStart` to the HBlank HDMA request.
const HBLANK_HDMA_DELAY: u8 = 1;

/// The OAM scan index at which the CPU's VRAM and palette access changes
/// (SameBoy's 37).
const OAM_SCAN_UNLOCK_INDEX: u8 = 37;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
#[repr(u8)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) enum State {
    // The first line after the LCD is turned on: no OAM scan.
    #[default]
    LcdOn = 0,
    FirstLine = 23,
    FirstLineOamLock = 2,
    FirstLineMode3 = 34,
    FirstLinePalettesLock = 37,
    FirstLineVramLock = 38,

    // Lines 0..=143: the OAM scan (mode 2).
    LineOamWriteLock = 35,
    LineLy = 6,
    OamScanStart = 7,
    OamScanNext = 201,
    OamScanObject = 8,
    Mode3PalettesLock = 10,
    Mode3Start = 32,

    // Drawing (mode 3): the loop and the points it resumes at.
    Mode3 = 200,
    Mode3WindowDelay = 42,
    Mode3ObjectWait = 27,
    Mode3ObjectFetch = 41,
    Mode3ObjectAttributes = 20,
    Mode3ObjectLow = 39,
    Mode3ObjectHigh = 40,
    Mode3Pixel = 21,

    // HBlank (mode 0) and the end of the line.
    HBlankStart = 22,
    HBlankHdma = 33,
    HBlankPalettesUnlock = 36,
    LineEnd = 11,
    NextLine = 31,
    /// A line longer than 456 dots: mode 3 is cut off.
    Mode3Abort = 9,
    LongLineEnd = 43,
    /// The line after an aborted one starts straight in mode 3.
    AbortedLineStart = 28,

    // Lines 144..=152: VBlank (mode 1).
    VBlankLine = 210,
    VBlankLy = 26,
    VBlankLyCompare = 12,
    VBlankLineRest = 24,
    VBlankLineEnd = 13,

    // Line 153, where LY reads 0 early.
    Line153 = 220,
    Line153Ly = 19,
    Line153LyZero = 14,
    Line153Compare = 15,
    Line153CompareZero = 16,
    /// Writing to LYC during this period on a CGB has side effects.
    Line153LycGlitch = 29,
    FrameEnd = 17,
}

impl Ppu {
    /// Runs the code of the states whose sleep ended, until the next sleep.
    pub(super) fn step_state_machine(&mut self, ints: &mut Interrupts) {
        if !self.pace.wake() {
            return;
        }

        let mut state = self.pace.state;
        loop {
            let next = match state {
                State::LcdOn
                | State::FirstLine
                | State::FirstLineOamLock
                | State::FirstLineMode3
                | State::FirstLinePalettesLock
                | State::FirstLineVramLock => self.first_line(state),

                State::LineOamWriteLock
                | State::LineLy
                | State::OamScanStart
                | State::OamScanNext
                | State::OamScanObject
                | State::Mode3PalettesLock
                | State::Mode3Start => self.oam_scan(state),

                State::Mode3
                | State::Mode3WindowDelay
                | State::Mode3ObjectWait
                | State::Mode3ObjectFetch
                | State::Mode3ObjectAttributes
                | State::Mode3ObjectLow
                | State::Mode3ObjectHigh
                | State::Mode3Pixel => {
                    if matches!(
                        mode3(&mut self.core, &mut self.pace, state),
                        Mode3Flow::Done
                    ) {
                        self.mode3_done();
                    }
                    None
                }

                State::HBlankStart
                | State::HBlankHdma
                | State::HBlankPalettesUnlock
                | State::LineEnd
                | State::NextLine
                | State::Mode3Abort
                | State::LongLineEnd
                | State::AbortedLineStart => self.hblank(state),

                State::VBlankLine
                | State::VBlankLy
                | State::VBlankLyCompare
                | State::VBlankLineRest
                | State::VBlankLineEnd => self.vblank(ints, state),

                State::Line153
                | State::Line153Ly
                | State::Line153LyZero
                | State::Line153Compare
                | State::Line153CompareZero
                | State::Line153LycGlitch
                | State::FrameEnd => self.line_153(state),
            };
            match next {
                Some(next) => state = next,
                None => return,
            }
        }
    }

    /// Starts a visible line (lines 0..=143).
    pub(super) fn line_start(&mut self) {
        if !self.cgb_c_timing() {
            self.wy_check();
        }
        self.d.locks_double_speed = self.double_speed();
        self.d.cpu.oam_write_blocked = self.is_cgb_hardware() && !self.double_speed();
        self.pace.objs.accessed_oam_row = 0;
        self.pace.objs.size_change = None;
        self.sleep(State::LineOamWriteLock, 2);
    }

    /// The first line after the LCD is turned on: it has no OAM scan, and is
    /// shorter.
    fn first_line(&mut self, state: State) -> Option<State> {
        match state {
            State::LcdOn => {
                if !self.is_cgb_hardware() {
                    self.sleep(State::FirstLine, 1);
                    return None;
                }
                Some(State::FirstLine)
            }
            State::FirstLine => {
                self.d.current_line = 0;
                self.pace.window.line = Window::NO_LINE;
                self.d.wy_match.triggered = false;
                self.pace.bg.restart_line();
                self.d.ly_for_comparison = 0;
                self.stat &= !STAT_MODE_B;
                self.d.cpu.unlock_all();
                self.pace.cfl = MODE2_LENGTH - 4;
                self.d.line_clock = 0;
                self.sleep(State::FirstLineOamLock, MODE2_LENGTH - 4);
                None
            }
            State::FirstLineOamLock => {
                self.d.cpu.oam_write_blocked = true;
                self.pace.cfl += 2;
                self.sleep(State::FirstLineMode3, 2);
                None
            }
            State::FirstLineMode3 => {
                self.pace.objs.count = 0;
                self.pace.objs.found = 0;
                // Mode 0 is shorter on the first line 0.
                self.pace.cfl += 8;
                self.stat = (self.stat & !STAT_MODE_B) | 3;
                self.d.cpu.oam_write_blocked = true;
                self.d.cpu.oam_read_blocked = true;
                self.d.locks_double_speed = self.double_speed();
                // `|`, not `||`: Aeneas's Lean output (lean/) takes a lazy `||` as a
                // branch, whose arms it types apart.
                let vram_blocked = self.double_speed() | !self.is_cgb_hardware();
                self.d.cpu.vram_read_blocked = vram_blocked;
                self.d.cpu.vram_write_blocked = vram_blocked;
                self.sleep_in_line(State::FirstLinePalettesLock, 2);
                None
            }
            State::FirstLinePalettesLock => {
                self.d.cpu.cgb_palettes_blocked = true;
                self.sleep_in_line(State::FirstLineVramLock, 3);
                None
            }
            State::FirstLineVramLock => {
                self.d.cpu.vram_read_blocked = true;
                self.d.cpu.vram_write_blocked = true;
                self.pace.window.wx_triggered = false;
                self.pace.window.wx_166_carry = false;
                self.mode3_start();
                Some(State::Mode3)
            }
            _ => unreachable!(),
        }
    }

    /// Lines 0..=143 up to mode 3: LY changes and the OAM scan.
    fn oam_scan(&mut self, state: State) -> Option<State> {
        match state {
            State::LineOamWriteLock => {
                self.d.cpu.oam_write_blocked = self.is_cgb_hardware();
                self.sleep(State::LineLy, 1);
                None
            }
            State::LineLy => {
                self.ly = self.d.current_line;
                self.d.locks_double_speed = self.double_speed();
                self.d.cpu.oam_read_blocked = !self.double_speed() || model_ge_cgb_d(self.model);
                self.d.ly_for_comparison = if self.d.current_line != 0 { -1 } else { 0 };
                // The mode bits clear a dot before mode 2 (the CGB's line 0
                // keeps them).
                if self.d.current_line != 0 || !self.is_cgb_hardware() {
                    self.stat &= !STAT_MODE_B;
                }
                self.sleep(State::OamScanStart, 1);
                None
            }
            State::OamScanStart => {
                self.cgb_c_scan_start();
                self.d.cpu.oam_read_blocked = true;
                self.d.cpu.oam_write_blocked = true;
                self.stat = (self.stat & !STAT_MODE_B) | 2;
                self.d.ly_for_comparison = i32_of(self.d.current_line);
                if !self.cgb_c_timing() {
                    self.wy_check();
                }
                self.pace.objs.count = 0;
                self.pace.objs.found = 0;
                self.pace.objs.index = 0;
                Some(State::OamScanNext)
            }
            State::OamScanNext => {
                // The CGB adds the object before the sleep.
                if self.is_cgb_hardware() {
                    self.add_object_from_index(self.pace.objs.index);
                }
                self.sleep(State::OamScanObject, 2);
                None
            }
            State::OamScanObject => {
                if !self.is_cgb_hardware() {
                    self.add_object_from_index(self.pace.objs.index);
                    self.pace.objs.accessed_oam_row = (self.pace.objs.index & !1) * 4 + 8;
                }
                if self.pace.objs.index == OAM_SCAN_UNLOCK_INDEX {
                    self.d.cpu.vram_read_blocked = !self.is_cgb_hardware();
                    self.d.cpu.vram_write_blocked = false;
                    self.d.cpu.cgb_palettes_blocked = false;
                    self.d.cpu.oam_write_blocked = self.is_cgb_hardware();
                }
                self.pace.objs.index += 1;
                if self.pace.objs.index < Oam::OBJECTS {
                    return Some(State::OamScanNext);
                }
                self.pace.cfl = MODE2_LENGTH + 4;
                self.pace.objs.accessed_oam_row = NO_ROW;
                self.pace.objs.found = self.pace.objs.count;
                self.stat = (self.stat & !STAT_MODE_B) | 3;
                self.d.cpu.vram_read_blocked = true;
                self.d.cpu.vram_write_blocked = true;
                self.d.cpu.cgb_palettes_blocked = false;
                self.d.cpu.oam_write_blocked = true;
                self.d.cpu.oam_read_blocked = true;
                self.sleep_in_line(State::Mode3PalettesLock, 3);
                None
            }
            State::Mode3PalettesLock => {
                self.d.cpu.cgb_palettes_blocked = true;
                self.sleep_in_line(State::Mode3Start, 2);
                None
            }
            State::Mode3Start => {
                self.mode3_start();
                Some(State::Mode3)
            }
            _ => unreachable!(),
        }
    }

    /// HBlank and the end of the visible lines, including the lines cut off
    /// in mode 3.
    fn hblank(&mut self, state: State) -> Option<State> {
        match state {
            State::HBlankStart => {
                self.timing_mode3_end();
                self.cgb_c_hblank();
                self.stat &= !STAT_MODE_B;
                self.d.cpu.unlock_oam_vram();
                self.d.hblank_hdma_delay = HBLANK_HDMA_DELAY;
                self.sleep_in_line(State::HBlankHdma, 2);
                None
            }
            State::HBlankHdma => {
                self.d.locks_double_speed = self.double_speed();
                self.d.cpu.cgb_palettes_blocked = !self.double_speed();
                self.sleep_in_line(State::HBlankPalettesUnlock, 2);
                None
            }
            State::HBlankPalettesUnlock => {
                self.d.cpu.cgb_palettes_blocked = false;
                if self.pace.cfl > LINE_LENGTH - 2 {
                    self.pace.cfl = 0;
                    self.sleep(State::LongLineEnd, LINE_LENGTH);
                } else {
                    let rest = LINE_LENGTH - self.pace.cfl - 2;
                    self.pace.cfl = 0;
                    self.sleep(State::LineEnd, rest);
                }
                None
            }
            State::LongLineEnd | State::Mode3Abort => {
                self.d.line_clock_valid = false;
                self.fill_desynced_line();
                self.pace.objs.count = self.pace.objs.found;
                self.d.current_line += 1;
                self.wy_check();
                self.pace.cfl = 0;
                if self.d.current_line != LINES {
                    self.pace.cfl = 2;
                    // The aborted line's mode 3 locks as any mode 3 does: its
                    // scan, which would lock, is skipped
                    // (`aborted_lines_lock_as_mode3`).
                    self.d.cpu.lock_all();
                    self.sleep(State::AbortedLineStart, 2);
                    return None;
                }
                self.pace.bg.restart_line();
                Some(State::VBlankLine)
            }
            State::AbortedLineStart => {
                self.ly = self.d.current_line;
                self.pace.bg.position = pos(-15);
                self.mode3_start();
                Some(State::Mode3)
            }
            State::LineEnd => {
                let line = self.d.current_line;
                self.timing_line_end(line);
                self.pace.cfl = 0;
                self.d.line_clock = 0;
                self.d.line_clock_valid = true;
                self.sleep(State::NextLine, 2);
                None
            }
            State::NextLine => {
                self.d.current_line += 1;
                if self.d.current_line < LINES {
                    self.line_start();
                    return None;
                }
                Some(State::VBlankLine)
            }
            _ => unreachable!(),
        }
    }

    /// Lines 144..=152.
    fn vblank(&mut self, ints: &mut Interrupts, state: State) -> Option<State> {
        match state {
            State::VBlankLine => {
                // Unlocked as after any HBlank, also after a line aborted in mode 3.
                self.d.cpu.unlock_all();
                self.d.ly_for_comparison = -1;
                self.sleep(State::VBlankLy, 2);
                None
            }
            State::VBlankLy => {
                self.ly = self.d.current_line;
                self.sleep(State::VBlankLyCompare, 2);
                None
            }
            State::VBlankLyCompare => {
                self.d.ly_for_comparison = i32_of(self.d.current_line);
                self.sleep(State::VBlankLineRest, 1);
                None
            }
            State::VBlankLineRest => {
                if self.d.current_line == LINES {
                    // Entering VBlank also triggers the OAM interrupt.
                    self.stat &= !STAT_MODE_B;
                    self.stat |= 1;
                    ints.request_vblank();
                    self.frames.present();
                }
                self.sleep(State::VBlankLineEnd, LINE_LENGTH - 5);
                None
            }
            State::VBlankLineEnd => {
                self.d.current_line += 1;
                if self.d.current_line < LAST_LINE {
                    Some(State::VBlankLine)
                } else {
                    Some(State::Line153)
                }
            }
            _ => unreachable!(),
        }
    }

    /// Line 153: LY reads 0 for most of it, at a revision specific time.
    fn line_153(&mut self, state: State) -> Option<State> {
        let cgb_d = model_ge_cgb_d(self.model);
        let early_lyzero = self.is_cgb_hardware() && !cgb_d && self.double_speed();
        match state {
            State::Line153 => {
                self.d.ly_for_comparison = -1;
                self.sleep(State::Line153Ly, 2);
            }
            State::Line153Ly => {
                self.ly = LAST_LINE;
                self.sleep(
                    State::Line153LyZero,
                    if cgb_d {
                        2
                    } else if early_lyzero {
                        3
                    } else {
                        4
                    },
                );
            }
            State::Line153LyZero => {
                if early_lyzero {
                    // The compare comes in the half dot before this dot's work.
                    self.d.line153_compare_pending = true;
                    self.sleep(State::Line153Compare, 3);
                    return None;
                }
                if !cgb_d && !self.double_speed() {
                    self.ly = 0;
                }
                self.d.ly_for_comparison = i32_of(LAST_LINE);
                self.sleep(State::Line153Compare, if cgb_d { 4 } else { 2 });
            }
            State::Line153Compare => {
                self.ly = 0;
                self.d.ly_for_comparison = if cgb_d || self.double_speed() {
                    153
                } else {
                    -1
                };
                // The DMG compares with line 0 one dot later, and so does the
                // CGB in double speed.
                let compare_zero = if self.is_cgb_hardware() && !self.double_speed() {
                    4
                } else {
                    5
                };
                self.sleep(State::Line153CompareZero, compare_zero);
            }
            State::Line153CompareZero => {
                self.d.ly_for_comparison = 0;
                let rest = if self.is_cgb_hardware() && !self.double_speed() {
                    12
                } else {
                    11
                };
                self.sleep(State::Line153LycGlitch, rest);
            }
            State::Line153LycGlitch => self.sleep(State::FrameEnd, LINE_LENGTH - 24),
            State::FrameEnd => {
                self.d.current_line = 0;
                self.d.wy_match.triggered = false;
                self.d.wy_match.line0_countdown = if self.double_speed() {
                    8
                } else if self.is_cgb_hardware() {
                    7
                } else {
                    6
                };
                self.line_start();
            }
            _ => unreachable!(),
        }
        None
    }
}
