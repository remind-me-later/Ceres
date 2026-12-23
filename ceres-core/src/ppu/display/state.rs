//! The line and frame state machine.
//!
//! The display sleeps for a number of dots between the points where
//! something observable happens. [`State`] names the code that runs when a
//! sleep ends; its values are SameBoy's `display_state` numbers, so a trace
//! can still be compared against SameBoy. The values above 199 are not
//! sleeps but loop heads the machine passes through. Mode 3's points
//! (`Mode3WindowDelay` to `Mode3Pixel`) are its loop's own sleep
//! (`Mode3::resume`): through mode 3 the machine sleeps in `Mode3`, a dot
//! at a time (`mode3::dot`).

use crate::widen::i32_of;
use {
    super::{
        LAST_LINE, LINE_LENGTH, LINES, MODE2_LENGTH, Mode3Events,
        bus::ReadOutputs,
        mode3::{self, Mode3Flow},
        pos,
        window::Window,
    },
    crate::{
        interrupts::Interrupts,
        ppu::{Oam, Ppu, STAT_MODE_B, Vram},
    },
};

/// Dots from `HBlankStart` to the HBlank HDMA request.
const HBLANK_HDMA_DELAY: u8 = 1;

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
    pub(super) fn step_state_machine(&mut self, vram: &Vram, ints: &mut Interrupts) {
        if !self.pace.wake() {
            return;
        }

        // The writes since the last run: the loop's dot takes them in mode
        // 3, mode 3 itself in the other states (`Mode3Events`).
        let pending = self.d.mode3_events_mut();
        let mut events = *pending;
        *pending = Mode3Events::NONE;
        let state = self.pace.state;
        if !matches!(state, State::Mode3) {
            self.mode3.take(events);
            events = Mode3Events::NONE;
        }
        // A state can lead on to another in the same dot, and that one always
        // sleeps (`FirstLine`, `OamScanNext`, `Mode3`, `VBlankLine` and
        // `Line153` are the ones led to). Two calls rather than a loop, which
        // the model checker unrolls to its bound, every state in each pass.
        if let Some(next) = self.run_state(vram, ints, state, events) {
            let after = self.run_state(vram, ints, next, events);
            assert!(after.is_none(), "a state led on to twice in a dot");
        }
    }

    /// Runs one state's code: it sleeps (`None`), or leads on to a state that
    /// runs in the same dot.
    fn run_state(
        &mut self,
        vram: &Vram,
        ints: &mut Interrupts,
        state: State,
        events: Mode3Events,
    ) -> Option<State> {
        match state {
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
                // The state machine sleeps in `Mode3` alone, a dot at a
                // time; the loop's points are its own sleep's
                // (`Mode3::resume`).
                // What the dot's reads wrote lands as it ends
                // (`ReadOutputs`).
                let mut out = ReadOutputs::NONE;
                let flow = mode3::dot(&mut self.core, vram, &mut self.mode3, events, &mut out);
                self.core.apply_reads(out);
                match flow {
                    Mode3Flow::Slept => self.sleep_in_line(State::Mode3, 1),
                    Mode3Flow::Done => self.mode3_done(),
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
        }
    }

    /// Starts a visible line (lines 0..=143).
    pub(super) fn line_start(&mut self) {
        if !self.cgb_c_timing() {
            self.wy_check();
        }
        self.d.locks_double_speed = self.double_speed();
        self.pace.size_change = None;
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
                self.mode3.run.window.line = Window::NO_LINE;
                self.d.wy_match.triggered = false;
                self.mode3.run.bg.restart_line();
                self.d.ly_for_comparison = 0;
                self.stat &= !STAT_MODE_B;
                self.pace.cfl = MODE2_LENGTH - 4;
                self.d.line_clock = 0;
                self.sleep(State::FirstLineOamLock, MODE2_LENGTH - 4);
                None
            }
            State::FirstLineOamLock => {
                self.pace.cfl += 2;
                self.sleep(State::FirstLineMode3, 2);
                None
            }
            State::FirstLineMode3 => {
                self.mode3.run.objs.count = 0;
                self.mode3.run.objs.found = 0;
                // Mode 0 is shorter on the first line 0.
                self.pace.cfl += 8;
                self.stat = (self.stat & !STAT_MODE_B) | 3;
                self.d.locks_double_speed = self.double_speed();
                self.sleep_in_line(State::FirstLinePalettesLock, 2);
                None
            }
            State::FirstLinePalettesLock => {
                self.sleep_in_line(State::FirstLineVramLock, 3);
                None
            }
            State::FirstLineVramLock => {
                self.mode3.run.window.wx_triggered = false;
                self.mode3.run.window.wx_166_carry = false;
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
                self.sleep(State::LineLy, 1);
                None
            }
            State::LineLy => {
                self.ly = self.d.current_line;
                self.d.locks_double_speed = self.double_speed();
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
                self.stat = (self.stat & !STAT_MODE_B) | 2;
                self.d.ly_for_comparison = i32_of(self.d.current_line);
                if !self.cgb_c_timing() {
                    self.wy_check();
                }
                self.mode3.run.objs.count = 0;
                self.mode3.run.objs.found = 0;
                self.pace.scan_index = 0;
                Some(State::OamScanNext)
            }
            State::OamScanNext => {
                // The CGB adds the object before the sleep.
                if self.is_cgb_hardware() {
                    self.add_object_from_index(self.pace.scan_index);
                }
                self.sleep(State::OamScanObject, 2);
                None
            }
            State::OamScanObject => {
                if !self.is_cgb_hardware() {
                    self.add_object_from_index(self.pace.scan_index);
                }
                self.pace.scan_index += 1;
                if self.pace.scan_index < Oam::OBJECTS {
                    return Some(State::OamScanNext);
                }
                self.pace.cfl = MODE2_LENGTH + 4;
                self.mode3.run.objs.found = self.mode3.run.objs.count;
                self.stat = (self.stat & !STAT_MODE_B) | 3;
                self.sleep_in_line(State::Mode3PalettesLock, 3);
                None
            }
            State::Mode3PalettesLock => {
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
                self.d.hblank_hdma_delay = HBLANK_HDMA_DELAY;
                self.sleep_in_line(State::HBlankHdma, 2);
                None
            }
            State::HBlankHdma => {
                self.d.locks_double_speed = self.double_speed();
                self.sleep_in_line(State::HBlankPalettesUnlock, 2);
                None
            }
            State::HBlankPalettesUnlock => {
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
                self.mode3.run.objs.count = self.mode3.run.objs.found;
                self.d.current_line += 1;
                self.wy_check();
                self.pace.cfl = 0;
                if self.d.current_line != LINES {
                    self.pace.cfl = 2;
                    self.sleep(State::AbortedLineStart, 2);
                    return None;
                }
                self.mode3.run.bg.restart_line();
                Some(State::VBlankLine)
            }
            State::AbortedLineStart => {
                self.ly = self.d.current_line;
                self.mode3.run.bg.position = pos(-15);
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

    /// Line 153: LY reads 0 for most of it, at a revision specific time
    /// (`state_timing`).
    fn line_153(&mut self, state: State) -> Option<State> {
        let t = self.state_timing();
        match state {
            State::Line153 => {
                self.d.ly_for_comparison = -1;
                self.sleep(State::Line153Ly, 2);
            }
            State::Line153Ly => {
                self.ly = LAST_LINE;
                self.sleep(State::Line153LyZero, t.line153_ly_wait);
            }
            State::Line153LyZero => {
                if t.line153_early_ly_zero {
                    // The compare comes in the half dot before this dot's work.
                    self.d.line153_compare_pending = true;
                    self.sleep(State::Line153Compare, t.line153_compare_wait);
                    return None;
                }
                if t.line153_ly_zero_resets_ly {
                    self.ly = 0;
                }
                self.d.ly_for_comparison = i32_of(LAST_LINE);
                self.sleep(State::Line153Compare, t.line153_compare_wait);
            }
            State::Line153Compare => {
                self.ly = 0;
                self.d.ly_for_comparison = t.line153_comparison;
                // The DMG compares with line 0 one dot later, and so does the
                // CGB in double speed.
                self.sleep(State::Line153CompareZero, t.line153_compare_zero_wait);
            }
            State::Line153CompareZero => {
                self.d.ly_for_comparison = 0;
                self.sleep(State::Line153LycGlitch, t.line153_rest_wait);
            }
            State::Line153LycGlitch => self.sleep(State::FrameEnd, LINE_LENGTH - 24),
            State::FrameEnd => {
                self.d.current_line = 0;
                self.d.wy_match.triggered = false;
                self.d.wy_match.line0_countdown = t.line0_wy_countdown;
                self.line_start();
            }
            _ => unreachable!(),
        }
        None
    }
}
