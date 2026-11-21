//! The window: the WY trigger, the WX start and their glitches.

use crate::widen::i32_of;
use {
    super::{
        Pace,
        fetcher::{Fetcher, FetcherStep},
        fifo::Fifo,
        pos,
        state::State,
    },
    crate::ppu::{LCDC_ON_B, LCDC_WIN_EN_B, Ppu},
};

#[expect(
    clippy::struct_excessive_bools,
    reason = "Independent trigger and glitch flags"
)]
#[derive(Clone)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(super) struct Window {
    /// The window line being drawn (`Window::NO_LINE` before the first one).
    pub line: u8,
    pub tile_x: u8,
    /// The window started on this line.
    pub wx_triggered: bool,
    /// WY matched LY in this frame.
    pub wy_triggered: bool,
    /// The window started and no pixel came out since: its first tile is
    /// being fetched.
    pub being_fetched: bool,
    pub wy_check_scheduled: bool,
    /// Dots until the WY trigger of line 0 is decided (0: not pending).
    pub line0_wy_countdown: u8,
    /// SameBoy's `wy_check_modulo`: time since the LCD was turned on modulo 8,
    /// in units of half a dot (a T-cycle in double speed, two per dot in
    /// single speed).
    pub wy_units: u8,
    pub wy_just_checked: bool,
    pub cgb_wx_glitch: bool,
    pub no_pixel_insertion_glitch: bool,
    pub wx_166_interrupt_glitch: bool,
    /// On the DMG, the window started after the line's last pixel (WX =
    /// 166): an object fetched there waits for the window's first tiles.
    // @fact window-wx-166
    pub started_after_line: bool,
    /// On the DMG, WX was 166 at the end of a line after WY matched: the next
    /// line starts in the window if the window is on when its mode 3 starts.
    pub wx_166_carry: bool,
    /// A CPU write to WX is landing (SameBoy's `wx_just_changed`).
    pub wx_just_changed: bool,
    /// A CPU write that turns the window on is landing: the pixel pipeline
    /// sees the new enable a dot after the WY trigger does.
    pub enable_pending: bool,
    /// The background FIFO and fetcher (its step, and what it read) as the
    /// window start found them, for a CGB window start that is called off.
    pub saved: Option<(Fifo, FetcherStep, Fetcher)>,
}

impl Window {
    /// `line` before the first window line: it wraps to 0 when the window
    /// starts.
    pub(super) const NO_LINE: u8 = 0xFF;

    /// Mode 3's end (`mode3_done`): the window no longer started; on the
    /// DMG, WX 166 after WY matched carries the start to the next line.
    pub(super) const fn line_done(&mut self, cgb: bool, wx: u8) {
        self.wx_triggered = false;
        self.wx_166_carry = !cgb && self.wy_triggered && wx == 166;
    }
}

impl Default for Window {
    fn default() -> Self {
        Self {
            line: Self::NO_LINE,
            tile_x: 0,
            wx_triggered: false,
            wy_triggered: false,
            being_fetched: false,
            wy_check_scheduled: false,
            line0_wy_countdown: 0,
            wy_units: 0,
            wy_just_checked: false,
            cgb_wx_glitch: false,
            no_pixel_insertion_glitch: false,
            wx_166_interrupt_glitch: false,
            started_after_line: false,
            wx_166_carry: false,
            wx_just_changed: false,
            enable_pending: false,
            saved: None,
        }
    }
}

impl Ppu {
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
            self.pace.window.wy_triggered = true;
        }
    }

    /// Half a dot passes. SameBoy runs the scheduled WY check on a grid of
    /// 8 of them (counted from the moment the LCD was turned on), which sits
    /// at a different offset in each speed and hardware.
    #[expect(
        clippy::verbose_bit_mask,
        reason = "Aeneas (lean/) does not model trailing_zeros"
    )]
    pub(in crate::ppu) fn advance_wy_unit(&mut self) {
        self.pace.window.wy_units = (self.pace.window.wy_units + 1) & 7;
        if self.pace.window.wy_check_scheduled && !self.pace.window.wy_triggered {
            let offset = if self.double_speed {
                6
            } else if self.is_cgb_hardware() {
                0
            } else {
                2
            };
            if (self.pace.window.wy_units + offset) & 7 == 0 {
                self.pace.window.wy_check_scheduled = false;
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

    /// On CGB, disabling the window while its start is still in progress (its
    /// first tile not pushed yet) calls it off: the pixels go on from the
    /// background where they were instead of waiting for the window's tile.
    pub(in crate::ppu) const fn cancel_window_start(&mut self) {
        let pace = &mut self.pace;
        if pace.window.being_fetched
            && pace.window.wx_triggered
            && pace.bg.fifo.is_empty()
            && let Some((fifo, step, fetcher)) = pace.window.saved.take()
        {
            pace.window.wx_triggered = false;

            pace.bg.fifo = fifo;
            pace.bg.step = step;
            self.core.d.fetcher = fetcher;
        }
    }

    /// Called by the CPU's LCDC write handler: disabling the window while a
    /// window tile is being fetched suppresses the pixel-insertion glitch.
    pub(crate) const fn note_window_disable(&mut self, old: u8, new: u8) {
        if old & LCDC_WIN_EN_B != 0 && new & LCDC_WIN_EN_B == 0 && self.pace.window.being_fetched {
            self.pace.window.no_pixel_insertion_glitch = true;
        }
    }
}

impl Pace {
    fn update_wx_glitch(&mut self, enabled: bool, wx: u8, hw: bool) {
        if !hw {
            return;
        }
        if !enabled || !self.window.wy_triggered {
            self.window.cgb_wx_glitch = false;
            return;
        }
        let position = self.bg.position;
        if wx == 0 {
            // (position + 16 <= 8) in u8 arithmetic
            self.window.cgb_wx_glitch =
                position.wrapping_add(16) <= 8 || (position == pos(-7) && self.bg.fractional);
            return;
        }
        self.window.cgb_wx_glitch = position
            .wrapping_add(7)
            .wrapping_add(u8::from(self.window.being_fetched))
            == wx;
    }

    /// A blank pixel inserted as the window's WX matches again where a tile
    /// is pushed, with the mixer's SCX: on the CGB (and the DMG past WX 0)
    /// at the new tile's front; on the DMG at WX 0 a pixel earlier, before
    /// the last one of the tile before, whose pop comes to WX's position
    /// (-7) and lets the push go a dot later. The netlist loads the tile a
    /// dot late there, and an object at X 1 to 6 waits for its fetcher as
    /// the netlist's does.
    // @fact window-wx-0-blank-before-push
    pub(super) fn window_pixel_insertion(&mut self, wx: u8, scx: u8, hw: bool) {
        if !self.window.wx_triggered || self.window.being_fetched {
            return;
        }
        let position = self.bg.position;
        let insert = if !hw && wx == 0 {
            // The pop as `Background::pop` runs it: the lead-in's SCX match
            // lands at -7, as -8 does.
            let lands_at_wx =
                position == pos(-8) || position.wrapping_add(16) < 8 && position & 7 == scx & 7;
            lands_at_wx && self.bg.step == FetcherStep::Push && self.bg.fifo.len() == 1
        } else {
            wx == position.wrapping_add(7)
                && (!hw || wx == 0)
                && self.bg.step == FetcherStep::GetTileT1
                && self.bg.fifo.len() == 8
        };
        if insert {
            self.bg.insert_blank = true;
        }
    }

    /// The window's part of a fetcher's dot, before its read: the CGB's WX
    /// glitch is decided as a tile's fetch and each of its rows' reads
    /// start, and a window that LCDC turned off stops as a tile's fetch
    /// starts (the fetcher reads the background's tile).
    pub(super) fn window_before_fetch(&mut self, enabled: bool, wx: u8, hw: bool) {
        match self.bg.step {
            FetcherStep::GetTileT1 => {
                self.update_wx_glitch(enabled, wx, hw);
                if !enabled {
                    self.window.wx_triggered = false;
                }
            }
            FetcherStep::DataLowT1 | FetcherStep::DataHighT1 => {
                self.update_wx_glitch(enabled, wx, hw);
            }
            _ => {}
        }
    }

    /// What the fetcher's step takes of the window: the CGB's WX glitch, and
    /// WX if the DMG's window insertion glitch can happen as the fetcher
    /// pushes (the window triggered on WY but is off, and its disable did
    /// not land during a window tile's fetch).
    pub(super) const fn fetcher_glitches(
        &self,
        enabled: bool,
        wx: u8,
        hw: bool,
    ) -> (bool, Option<u8>) {
        let insertion_wx = if self.window.wy_triggered
            && !enabled
            && !hw
            && !self.window.no_pixel_insertion_glitch
        {
            Some(wx)
        } else {
            None
        };
        (self.window.cgb_wx_glitch, insertion_wx)
    }

    /// Window activation check at the top of a mode-3 iteration, with LCDC's
    /// window enable, WX and the mixer's SCX as the PPU has them, and what
    /// the fetcher read (the CGB keeps it, `Window::saved`). Returns `true`
    /// if the engine went to sleep (state 42).
    pub(super) fn mode3_window(
        &mut self,
        enabled: bool,
        wx: u8,
        mixer_scx: u8,
        hw: bool,
        fetcher: &Fetcher,
    ) -> bool {
        self.window.wx_166_interrupt_glitch = false;
        if self.window.wy_just_checked {
            self.window.wy_just_checked = false;
        } else if !self.window.wx_triggered
            && self.window.wy_triggered
            && enabled
            && !self.window.enable_pending
        {
            let position = self.bg.position;
            let should_activate = if wx == 0 {
                position == pos(-7)
                    || position == pos(-16) && mixer_scx & 7 != 0
                    || position >= pos(-15) && position <= pos(-8)
            } else if u16::from(wx) < 166 + u16::from(hw) {
                if wx == position.wrapping_add(7) {
                    true
                } else if !hw && wx == position.wrapping_add(6) && !self.window.wx_just_changed {
                    // The window starts a pixel after its WX matched, because
                    // it was off then (or WY had not triggered). SameBoy
                    // also steps the LCD column back here ("horizontal
                    // desync"), so that the window's first pixel overwrites
                    // the one before it; the DMG does not: the netlist and
                    // the screenshot of m3_lcdc_win_en_change_multiple_wx
                    // keep that pixel, and the window starts after it.
                    true
                } else {
                    false
                }
            } else {
                false
            };

            if should_activate {
                self.window.line = self.window.line.wrapping_add(1);
                self.window.tile_x = 0;
                self.window.saved = hw.then(|| (self.bg.fifo, self.bg.step, fetcher.clone()));
                self.bg.fifo.clear();
                // At WX 0 the window waits a dot for SCX's discard, which
                // runs in it, unless SCX already matched (-7): the netlist
                // starts it as with SCX 0 then, though SCX's low bits
                // changed (the relation's `in_lead`).
                if wx == 0 && mixer_scx & 7 != 0 && !hw && position != pos(-7) {
                    self.sleep_in_line(State::Mode3WindowDelay, 1);
                    return true;
                } else if wx == 166 {
                    self.window.wx_166_interrupt_glitch = true;
                } else {
                    // Nothing special about this window start.
                }
                self.mode3_window_activated();
            } else if !hw && wx == 166 && wx == position.wrapping_add(7) {
                // The DMG starts the window after the last pixel (its WX
                // match is latched at the last dot): only an object fetch
                // after it sees the window's fetches.
                self.window.line = self.window.line.wrapping_add(1);
                self.window.started_after_line = true;
            } else {
                // The window does not start here.
            }
        } else {
            // The window is already on, or is not being checked.
        }
        false
    }

    pub(super) const fn mode3_window_activated(&mut self) {
        self.window.wx_triggered = true;
        self.bg.step = FetcherStep::GetTileT1;
        self.window.being_fetched = true;
    }
}

/// On the DMG, with WY not matched in the frame (nor the window started on
/// the line), the mode 3 loop's window hooks (`mode3::mode3` reads LCDC's
/// window bit for them alone) do the same with the bit set as with it clear:
/// a line with the window on and WY not matched yet runs ceres's loop as
/// with the window off.
// @discharges window-waiting-is-off
#[cfg(kani)]
#[kani::proof]
#[kani::unwind(12)]
fn window_waiting_is_off() {
    let pace: Pace = kani::any();
    kani::assume(!pace.window.wy_triggered & !pace.window.wx_triggered);
    let wx: u8 = kani::any();
    let scx: u8 = kani::any();
    let fetcher: Fetcher = kani::any();
    let mut on = pace.clone();
    let mut off = pace;
    on.window_before_fetch(true, wx, false);
    off.window_before_fetch(false, wx, false);
    assert!(on == off);
    assert!(on.fetcher_glitches(true, wx, false) == off.fetcher_glitches(false, wx, false));
    let slept = on.mode3_window(true, wx, scx, false, &fetcher);
    assert!(slept == off.mode3_window(false, wx, scx, false, &fetcher));
    assert!(on == off);
    assert!(!on.window.wy_triggered & !on.window.wx_triggered);
}
