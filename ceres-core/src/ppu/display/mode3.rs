//! Mode 3: the loop that fetches objects and pushes pixels to the LCD.

use {
    super::{
        LINES, Mode3, Mode3Events, Mode3Run, Mode3Writes,
        background::Popped,
        bus::ReadOutputs,
        fetcher::{Fetcher, FetcherStep},
        fifo::Item,
        state::State,
        window::Window,
    },
    crate::ppu::{
        ATTR_CGB_PALETTE, ATTR_DMG_PALETTE_B, ATTR_PRIORITY_B, ATTR_X_FLIP_B, LCDC_OBJ_EN_B,
        LCDC_WIN_EN_B, Oam, PX_WIDTH, Ppu, PpuCore, STAT_MODE_B, Vram,
    },
};

/// Dots the DMG's window start at WX = 166 adds before an object fetch at
/// the line's end: its first tile (6) and the next one, to the data (5).
const WINDOW_TILES_BEFORE_OBJECT: i32 = 11;

pub(super) enum Mode3Flow {
    Slept,
    Done,
}

/// The steps of the mode 3 loop. Each object takes 6 dots or more to fetch.
#[derive(Clone, Copy)]
enum Step {
    /// The top of the loop: the window may start here.
    WindowCheck,
    /// Drops the objects that were passed and starts the object fetch.
    Objects,
    NextObject,
    WaitForTile,
    ReadObjectAttributes,
    ReadObjectLow,
    ReadObjectHigh,
    PushObject,
    /// Pushes a pixel to the LCD (and the end of an aborted object fetch).
    OutputPixel,
    AfterPixel,
}

/// What mode 3's loop asks of the PPU besides the display's pace and mode
/// 3's state, which the loop changes: the registers it reads, the
/// fetchers' reads, the object's row and the pixels. The hooks read mode
/// 3's state and cannot change it or the pace: `PpuCore` does them, and
/// neither is the core's (`Ppu::pace`, `Ppu::mode3`).
/// The proofs against the netlist (`background::relation`) run the loop with
/// hooks that only change what the fetcher read, to anything.
pub(super) trait Mode3Ppu {
    /// The memory the fetchers read, which the loop only hands to them.
    type Memory;
    /// The objects are drawn (LCDC's bit 1, always on the CGB).
    fn objects_enabled(&self) -> bool;
    /// SCX as the pixel mixer sees it.
    fn mixer_scx(&self) -> u8;
    /// LCDC's window enable (bit 5).
    fn window_enabled(&self) -> bool;
    /// WX.
    fn wx(&self) -> u8;
    fn wy_triggered(&self) -> bool;
    /// The CPU's writes landing that the loop reads (`Mode3Writes`).
    fn writes(&self) -> Mode3Writes;
    /// CGB hardware (its window differs from the DMG's).
    fn cgb_hardware(&self) -> bool;
    /// The tile fetcher's read of this dot, into what it read.
    fn fetcher_read(
        &mut self,
        vram: &Self::Memory,
        run: &Mode3Run,
        fetcher: &mut Fetcher,
        out: &mut ReadOutputs,
    );
    /// The object fetch's reads: its attributes, its row's two bytes.
    /// An object waits for the background fetcher to be done with its tile,
    /// far enough on that the DMG's netlist has started the object's fetch.
    fn latch_object(&mut self, run: &Mode3Run, out: &ReadOutputs);
    fn read_object_attributes(&mut self, run: &Mode3Run, out: &ReadOutputs);
    fn read_object_low(&mut self, vram: &Self::Memory, run: &Mode3Run, out: &mut ReadOutputs);
    fn read_object_high(&mut self, vram: &Self::Memory, run: &Mode3Run, out: &mut ReadOutputs);
    /// The fetched object's row onto the object FIFO (and the byte the
    /// fetcher's tile select glitch takes).
    fn push_object(&mut self, vram: &Self::Memory, run: &Mode3Run, fetcher: &mut Fetcher);
    /// The background FIFO's pixel, mixed and drawn.
    fn mix_pixel(&mut self, item: Item, popped: Popped);
    /// The HBlank interrupt's source, before the STAT mode (`timing.rs`):
    /// `by_object` for a sprite at X 167, not the WX 166 glitch.
    fn signal_mode3_end(&mut self, by_object: bool);
}

/// The window's part of the fetch first (`Mode3Run::window_before_fetch`), then
/// the tile fetcher's read and its step, which pushes what it read; the
/// window's column steps with its tile's last read.
fn advance_fetcher<P: Mode3Ppu>(p: &mut P, vram: &P::Memory, m: &mut Mode3, out: &mut ReadOutputs) {
    let (enabled, wx, hw, wy) = (
        p.window_enabled(),
        p.wx(),
        p.cgb_hardware(),
        p.wy_triggered(),
    );
    m.run.window_before_fetch(enabled, wx, hw, wy);
    p.fetcher_read(vram, &m.run, &mut m.fetcher, out);
    let (cgb_wx_glitch, insertion_wx) = m.run.fetcher_glitches(enabled, wx, hw, wy);
    if matches!(m.run.bg.step, FetcherStep::DataHighT2) && m.run.window.wx_triggered {
        m.run.window.tile_x = (m.run.window.tile_x + 1) & 0x1F;
    }
    m.run
        .bg
        .advance(cgb_wx_glitch, insertion_wx, m.fetcher.row());
}

/// A dot of mode 3, which the state machine runs in each of them: a dot of
/// the loop's sleep passes, and when the sleep ends the loop runs from
/// where it resumes (`mode3`). `Slept` if the loop sleeps on (or only
/// counted a dot), `Done` once the line is drawn. The writes since the
/// last dot land first (`Mode3Events`).
pub(super) fn dot<P: Mode3Ppu>(
    p: &mut P,
    vram: &P::Memory,
    m: &mut Mode3,
    events: Mode3Events,
    out: &mut ReadOutputs,
) -> Mode3Flow {
    m.take(events);
    if m.wait > 0 {
        m.wait -= 1;
    }
    if m.wait > 0 {
        return Mode3Flow::Slept;
    }
    let resume = m.resume;
    mode3(p, vram, m, resume, out)
}

/// Runs SameBoy's mode 3 loop from `resume` (the sleep that ended) until it
/// sleeps again (`Mode3::sleep`) or the line is drawn.
pub(super) fn mode3<P: Mode3Ppu>(
    p: &mut P,
    vram: &P::Memory,
    m: &mut Mode3,
    resume: State,
    out: &mut ReadOutputs,
) -> Mode3Flow {
    // On the DMG, disabling objects aborts an object fetch (see
    // `abort_object_fetch_on_obj_disable`).
    let unless_aborted = |aborted: bool, step| {
        if aborted { Step::OutputPixel } else { step }
    };
    // On the DMG, the objects' enable written within a dot can leave the
    // netlist's pixel counter a count ahead of the loop, which it catches
    // up in the dot (`catch_up`: it pops a pixel and looks for an object
    // again before its fetcher steps). An abort of a fetch the last dot
    // decided: the netlist's counter never stopped for it.
    // @fact objects-enable-written-in-a-dot
    let catch_up = m.run.object_fetch_aborted && m.run.object_just_decided;
    // Only after such an abort, or once the objects are turned on, does the
    // counter count again in the dot.
    let can_count_again = catch_up | m.run.objects_turned_on;
    let mut dot = Dot {
        catch_up,
        can_count_again,
        stepped: false,
    };
    if m.run.object_fetch_aborted {
        latch_aborted_object(p, m, resume, catch_up, out);
    }
    m.run.object_just_decided = false;
    m.run.objects_turned_on = false;
    let mut step = match resume {
        State::Mode3WindowDelay => {
            m.run.mode3_window_activated();
            Step::Objects
        }
        State::Mode3ObjectWait => unless_aborted(m.run.object_fetch_aborted, Step::WaitForTile),
        State::Mode3ObjectFetch => {
            unless_aborted(m.run.object_fetch_aborted, Step::ReadObjectAttributes)
        }
        State::Mode3ObjectAttributes => {
            unless_aborted(m.run.object_fetch_aborted, Step::ReadObjectLow)
        }
        State::Mode3ObjectLow => unless_aborted(m.run.object_fetch_aborted, Step::ReadObjectHigh),
        State::Mode3ObjectHigh => Step::PushObject,
        State::Mode3Pixel => Step::AfterPixel,
        _ => Step::WindowCheck,
    };
    // The steps in the order a dot takes them, not a loop over them: the
    // model checker unrolls a loop to its bound, every step in each pass.
    match step {
        Step::WaitForTile => return wait_for_tile(p, vram, m, out, dot.stepped),
        Step::ReadObjectAttributes => {
            advance_fetcher(p, vram, m, out);
            p.read_object_attributes(&m.run, out);
            m.sleep(State::Mode3ObjectAttributes, 2);
            return Mode3Flow::Slept;
        }
        Step::ReadObjectLow => {
            p.read_object_low(vram, &m.run, out);
            m.sleep(State::Mode3ObjectLow, 2);
            return Mode3Flow::Slept;
        }
        Step::ReadObjectHigh => {
            m.run.fetching_object = false;
            p.read_object_high(vram, &m.run, out);
            m.sleep(State::Mode3ObjectHigh, 1);
            return Mode3Flow::Slept;
        }
        Step::PushObject => {
            p.push_object(vram, &m.run, &mut m.fetcher);
            m.run.objs.count -= 1;
            if !p.cgb_hardware() && p.wx() == 0 && !m.run.window.wx_triggered {
                // The DMG's window at WX 0 waited for the object at X 0:
                // it starts now, before a pixel comes out.
                // @fact window-wx-0-object-first
                step = Step::WindowCheck;
            } else {
                step = Step::NextObject;
            }
        }
        Step::AfterPixel => {
            if m.run.window.wx_166_interrupt_glitch {
                p.signal_mode3_end(false);
            }
            step = Step::WindowCheck;
        }
        Step::WindowCheck | Step::Objects | Step::NextObject | Step::OutputPixel => {}
    }
    if matches!(step, Step::WindowCheck) {
        let (enabled, wx, scx, hw, wy, writes) = (
            p.window_enabled(),
            p.wx(),
            p.mixer_scx(),
            p.cgb_hardware(),
            p.wy_triggered(),
            p.writes(),
        );
        // The DMG fetches an object at X 0 before its window starts
        // at WX 0: the window's first tile waits for the object.
        // @fact window-wx-0-object-first
        let object_first =
            !hw && wx == 0 && p.objects_enabled() && m.run.objs.next().is_some_and(|e| e.x == 0);
        if !object_first
            && m.run
                .mode3_window(enabled, wx, scx, hw, &m.fetcher, wy, writes)
        {
            m.sleep(State::Mode3WindowDelay, 1);
            return Mode3Flow::Slept;
        }
        step = Step::Objects;
    }
    if let Some(flow) = count(p, vram, m, out, &mut dot, step) {
        return flow;
    }
    // Never taken, as `count` asks for no second count then: it spares the
    // proofs the counts below in every other dot.
    if !can_count_again {
        return Mode3Flow::Slept;
    }
    // The catch-up's count. After an aborted fetch, whose count does not
    // look for objects, it can pass that object, and a third count follows.
    // The second and third look for objects before their pixel, so the third
    // passes none and ends the dot.
    if let Some(flow) = count(p, vram, m, out, &mut dot, Step::Objects) {
        return flow;
    }
    let flow = count(p, vram, m, out, &mut dot, Step::Objects);
    assert!(flow.is_some(), "a dot with a fourth count");
    flow.unwrap_or(Mode3Flow::Slept)
}

/// What a dot of the mode 3 loop carries from one count of the netlist's
/// pixel counter to a second (`count`).
struct Dot {
    /// The counter counts again in the dot (`mode3`).
    catch_up: bool,
    /// A write since the last dot can make it (`mode3`).
    can_count_again: bool,
    /// The fetcher has stepped in this dot.
    stepped: bool,
}

/// A count of the pixel counter, from `step` (`Objects`, `NextObject` or
/// `OutputPixel`): the objects passed, the start of an object's fetch, the
/// pixel. `None` if the counter counts again in this dot.
fn count<P: Mode3Ppu>(
    p: &mut P,
    vram: &P::Memory,
    m: &mut Mode3,
    out: &mut ReadOutputs,
    dot: &mut Dot,
    mut step: Step,
) -> Option<Mode3Flow> {
    // An object passed with the objects off in the dot before.
    let mut passed = false;
    if matches!(step, Step::Objects) {
        let (wx, scx, hw) = (p.wx(), p.mixer_scx(), p.cgb_hardware());
        m.run.window_pixel_insertion(wx, scx, hw);
        // Drop the objects left of the current position, noting one
        // the dot before passed (it was not fetched).
        let match_x = m.run.bg.object_match_x();
        while m.run.objs.next().is_some_and(|e| e.x < match_x) {
            passed |= m
                .run
                .objs
                .next()
                .is_some_and(|e| e.x.wrapping_add(1) == match_x);
            m.run.objs.count -= 1;
        }
        m.run.fetching_object = true;
        step = Step::NextObject;
    }
    if matches!(step, Step::NextObject) {
        let enabled = p.objects_enabled();
        if let Some(obj) = m.run.objs.next()
            && enabled
            && obj.x == m.run.bg.object_match_x()
        {
            if obj.x == 167 {
                // The HBlank interrupt does not wait for the fetch of an
                // object at the right edge, unlike the STAT mode.
                p.signal_mode3_end(true);
            }
            m.run.object_just_decided = true;
            // A second object at the same X, too, whose fetch starts as the
            // first's ends: on the DMG the netlist's match falls with the
            // objects' enable whichever it fetches.
            // @fact object-fetch-aborted-at-same-x
            m.run.fetching_object |= !p.cgb_hardware();
            return Some(wait_for_tile(p, vram, m, out, dot.stepped));
        }
        // The objects turned on in the dot after one was passed:
        // on the DMG the netlist's match rose at it within the
        // dot, its counter counted, the match fell, and it
        // counted again.
        // Not in the proofs' builds, which run the loop from any state.
        #[cfg(any(test, not(any(kani, feature = "verify"))))]
        debug_assert!(
            dot.can_count_again || !(passed && enabled) || p.cgb_hardware(),
            "an object passed with the objects on"
        );
        dot.catch_up |= dot.can_count_again && passed && enabled && !p.cgb_hardware();
    }
    let enabled = p.objects_enabled();
    let scx = p.mixer_scx();
    m.run.object_fetch_aborted = false;
    m.run.fetching_object = false;
    // An object at X 0, not fetched yet, holds the pixels back.
    let held = enabled && m.run.objs.next().is_some_and(|e| e.x == 0);
    if !held && let Some((item, popped)) = m.run.bg.pop(scx, m.run.window.being_fetched) {
        if popped != Popped::Restarted {
            m.run.window.being_fetched = false;
        }
        p.mix_pixel(item, popped);
    }
    if dot.catch_up && m.run.bg.position != PX_WIDTH {
        // The netlist's second count in the dot. Its FIFO
        // loads the waiting tile as it empties: the fetcher
        // steps first if this count emptied it.
        dot.catch_up = false;
        if m.run.bg.fifo.is_empty() {
            advance_fetcher(p, vram, m, out);
            dot.stepped = true;
        }
        return None;
    }
    if !dot.stepped {
        advance_fetcher(p, vram, m, out);
    }
    if m.run.bg.position == PX_WIDTH {
        return Some(Mode3Flow::Done);
    }
    m.sleep(State::Mode3Pixel, 1);
    Some(Mode3Flow::Slept)
}

/// The DMG's fetch of an object, aborted while it waited for the background
/// fetcher's tile. The netlist's sprite fetch starts by itself once the tile
/// is done, if the match still holds: the objects' enable falls there two dots
/// after a write that landed early, one after one that did not (`late`). It
/// then opens OAM's latches on the sprite's tile and attributes, and runs to
/// its end, so they stay there for a scan that a DMA hides from OAM.
// @fact oam-latches-in-aborted-fetch
fn latch_aborted_object<P: Mode3Ppu>(
    p: &mut P,
    m: &Mode3,
    resume: State,
    late: bool,
    out: &ReadOutputs,
) {
    let tile_done = if late {
        FetcherStep::Push
    } else {
        FetcherStep::DataHighT2
    };
    if matches!(resume, State::Mode3ObjectWait | State::Mode3ObjectFetch)
        && m.run.bg.step >= tile_done
    {
        p.latch_object(&m.run, out);
    }
}

/// An object's fetch waits for the background fetcher's tile.
fn wait_for_tile<P: Mode3Ppu>(
    p: &mut P,
    vram: &P::Memory,
    m: &mut Mode3,
    out: &mut ReadOutputs,
    stepped: bool,
) -> Mode3Flow {
    let started_after_line = m.run.window.started_after_line;
    m.run.window.started_after_line = false;
    if started_after_line {
        // The window's start restarted the fetcher: the
        // object waits for the window's first tile and the
        // next one (the line ends after it, whatever the
        // fetcher holds).
        m.sleep(State::Mode3ObjectFetch, 1 + WINDOW_TILES_BEFORE_OBJECT);
    } else {
        // The background fetcher finishes its tile first.
        let next = if m.run.bg.step < FetcherStep::DataHighT2 || m.run.bg.fifo.is_empty() {
            State::Mode3ObjectWait
        } else {
            State::Mode3ObjectFetch
        };
        if !stepped {
            advance_fetcher(p, vram, m, out);
        }
        m.sleep(next, 1);
    }
    Mode3Flow::Slept
}

impl Mode3Ppu for PpuCore {
    type Memory = Vram;

    #[inline]
    fn objects_enabled(&self) -> bool {
        self.lcdc & LCDC_OBJ_EN_B != 0 || self.is_cgb_hardware()
    }

    #[inline]
    fn mixer_scx(&self) -> u8 {
        self.mixer_scx
    }

    #[inline]
    fn window_enabled(&self) -> bool {
        self.lcdc & LCDC_WIN_EN_B != 0
    }

    #[inline]
    fn wx(&self) -> u8 {
        self.wx
    }

    #[inline]
    fn wy_triggered(&self) -> bool {
        self.d.wy_match.triggered
    }

    #[inline]
    fn writes(&self) -> Mode3Writes {
        self.d.mode3_writes
    }

    #[inline]
    fn cgb_hardware(&self) -> bool {
        self.is_cgb_hardware()
    }

    fn fetcher_read(
        &mut self,
        vram: &Vram,
        run: &Mode3Run,
        fetcher: &mut Fetcher,
        out: &mut ReadOutputs,
    ) {
        #[cfg(feature = "debug")]
        if run.bg.step == FetcherStep::GetTileT1 {
            self.trace_tile_fetch(run.window.wx_triggered);
        }
        self.read_tile(vram, run, fetcher, out);
    }

    // What `read_object_attributes` leaves in OAM's latches, for a fetch
    // aborted before it (`latch_aborted_object`).
    // @fact oam-scan-during-dma
    fn latch_object(&mut self, run: &Mode3Run, out: &ReadOutputs) {
        if self.is_cgb_hardware() {
            return;
        }
        let base = u16::from(run.objs.fetched().index) * Oam::ENTRY_SIZE;
        self.d.oam_latches.y = self.oam_read_fetch(base + Oam::ENTRY_TILE, out);
        self.d.oam_latches.x = self.oam_read_fetch(base + Oam::ENTRY_ATTRIBUTES, out);
    }

    fn read_object_attributes(&mut self, run: &Mode3Run, out: &ReadOutputs) {
        let base = u16::from(run.objs.fetched().index) * Oam::ENTRY_SIZE;
        // The tile and the attributes go through the latches the search
        // reads Y and X into, and stay there.
        self.d.obj_fetch.tile = self.oam_read_fetch(base + Oam::ENTRY_TILE, out);
        self.d.obj_fetch.flags = self.oam_read_fetch(base + Oam::ENTRY_ATTRIBUTES, out);
        self.d.oam_latches.y = self.d.obj_fetch.tile;
        self.d.oam_latches.x = self.d.obj_fetch.flags;
    }

    fn read_object_low(&mut self, vram: &Vram, run: &Mode3Run, out: &mut ReadOutputs) {
        self.d.obj_fetch.line_address = self.current_object_line_address(run);
        self.d.obj_fetch.data[0] = self.vram_read(vram, self.d.obj_fetch.line_address, out);
    }

    fn read_object_high(&mut self, vram: &Vram, run: &Mode3Run, out: &mut ReadOutputs) {
        self.d.obj_fetch.line_address = self.current_object_line_address(run);
        self.d.obj_fetch.data[1] = self.vram_read(vram, self.d.obj_fetch.line_address + 1, out);
    }

    fn push_object(&mut self, vram: &Vram, run: &Mode3Run, fetcher: &mut Fetcher) {
        self.overlay_object_row(vram, run, fetcher);
    }

    fn mix_pixel(&mut self, item: Item, popped: Popped) {
        if let Some(out) = self.mixed_pixel(item, popped) {
            #[cfg(feature = "debug")]
            self.trace_pixel(out.lx);
            self.output_pixel(out);
        }
    }

    /// On the DMG a sprite at X 167 ends mode 3 a dot later than the
    /// pixel counter's compare does here: the netlist's mode 0 pulses there,
    /// and STAT's line rises in it (`sprite-at-167-mode-0-pulse`;
    /// `hdl/probes/sprite_x167_wake.asm` shows it at SCX 1 and 5, where the
    /// dot crosses an M-cycle). The next dot's start takes it
    /// (`Display::object_mode3_end`). The CGB's and the WX 166 glitch's
    /// are SameBoy's.
    // @fact sprite-at-167-mode-0-pulse
    fn signal_mode3_end(&mut self, by_object: bool) {
        if by_object && !self.is_cgb_hardware() {
            self.d.object_mode3_end = true;
        } else {
            self.timing_mode3_end();
        }
    }
}

impl Ppu {
    pub(super) fn mode3_start(&mut self) {
        self.mode3.start_loop();
        self.mode3.run.objects_turned_on = false;
        self.mode3.run.window.no_pixel_insertion_glitch = false;
        self.mode3.run.bg.start();
        self.d.oam_fifo.clear();
        self.d.lcd_x = 0;
        self.mode3.run.window.started_after_line = false;
        // The DMG's WX match at the last line's end is held (PYCO, NUNU)
        // until this line's first pixel; LCDC bit 5 holds the window off
        // until then.
        let carry = self.mode3.run.window.wx_166_carry;
        self.mode3.run.window.wx_166_carry = false;
        if carry && self.lcdc & LCDC_WIN_EN_B != 0 {
            self.mode3.run.window.wx_triggered = true;
            self.mode3.run.window.tile_x = 1;
            self.mode3.run.window.line = self.mode3.run.window.line.wrapping_add(1);
        }
    }

    /// Code after the mode-3 loop breaks (`skip_slow_mode_3`).
    pub(super) fn mode3_done(&mut self) {
        if self.mode3.run.bg.end_line() {
            self.mode3.fetcher.data[1] = self.mode3.fetcher.data[0];
        }

        // The PPU and LCD desynced: fill the rest of the line with the last colour.
        self.fill_desynced_line();

        if self.d.current_line == LINES - 1 {
            self.mode3.run.window.line = Window::NO_LINE;
        }
        let cgb = self.is_cgb_hardware();
        let wy = self.d.wy_match.triggered;
        self.mode3.run.window.line_done(cgb, self.wx, wy);

        self.d.locks_double_speed = self.double_speed();
        if !self.double_speed() {
            self.stat &= !STAT_MODE_B;
        }

        self.sleep_in_line(State::HBlankStart, 1);
    }
}

impl PpuCore {
    pub(super) fn current_object_line_address(&self, run: &Mode3Run) -> u16 {
        self.object_line_address(
            run.objs.fetched().y,
            self.d.obj_fetch.tile,
            self.d.obj_fetch.flags,
        )
    }

    /// Overlays the fetched object row on the object FIFO.
    pub(super) fn overlay_object_row(
        &mut self,
        vram: &Vram,
        run: &Mode3Run,
        fetcher: &mut Fetcher,
    ) {
        let flags = self.d.obj_fetch.flags;
        let palette = if self.cgb_mode_on() {
            flags & ATTR_CGB_PALETTE
        } else {
            u8::from(flags & ATTR_DMG_PALETTE_B != 0)
        };
        let priority = if self.opri_index_priority() {
            run.objs.fetched().index
        } else {
            0
        };
        let [low, high] = self.d.obj_fetch.data;
        self.d.oam_fifo.overlay_object_row(
            low,
            high,
            palette,
            flags & ATTR_PRIORITY_B != 0,
            priority,
            flags & ATTR_X_FLIP_B != 0,
        );
        fetcher.sel_glitch_data = if self.d.bus.vram_ppu_blocked {
            0xFF
        } else {
            Self::vram_raw(vram, self.d.obj_fetch.line_address.wrapping_add(1))
        };
    }

    pub(super) fn fill_desynced_line(&mut self) {
        while self.d.lcd_x < PX_WIDTH {
            if self.d.current_line < LINES {
                let x = u32::from(self.d.lcd_x);
                let base = u32::from(self.d.current_line) * u32::from(PX_WIDTH);
                if x == 0 {
                    let rgb = self.desync_color();
                    self.frames.set_px(base, rgb);
                } else {
                    self.frames.copy_px(base + x - 1, base + x);
                }
            }
            self.d.lcd_x += 1;
        }
    }
}
