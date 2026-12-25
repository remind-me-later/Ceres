//! Per-dot display engine, structured after SameBoy's `GB_display_run`.
//!
//! SameBoy models the PPU as a coroutine that sleeps for a fixed number of
//! dots between observable events. This module keeps the same shape: `state`
//! is the sleep the engine is currently in, `wait` is the number of dots
//! left in it, and the state machine in `state.rs` holds the code that
//! follows each sleep. Those and mode 3's timing are the display's pace
//! (`Pace`), which the PPU keeps apart from the rest (`Ppu::pace`), so that
//! what mode 3's loop asks of the PPU cannot change it.
//!
//! - `state.rs`: the line and frame state machine
//! - `objects.rs`: the mode 2 object search and the object fetch
//! - `fetcher.rs`: the background/window tile fetcher
//! - `window.rs`: window triggering and its glitches
//! - `mode3.rs`: the mode 3 drawing loop
//! - `fifo.rs` and `pixels.rs`: the pixel FIFOs, mixing and palette lookup
//! - `stat.rs`: the STAT interrupt line and LY=LYC
//! - `bus.rs`: the PPU's own memory accesses, the DMA/HDMA bus conflicts and
//!   the CPU-visible access locks

mod background;
mod bus;
mod cgb_c;
mod fetcher;
mod fifo;
#[cfg(any(kani, feature = "verify"))]
mod glue;
mod locks;
mod mode3;
mod objects;
mod pixels;
#[cfg(any(kani, test))]
mod proofs;
mod stat;
mod state;
mod state_timing;
mod timing;
mod window;
mod wy;

use crate::widen::i32_of;
use {
    crate::{CgbMode, Model, interrupts::Interrupts},
    background::Background,
    bus::PpuBus,
    cgb_c::CgbC,
    core::mem,
    fetcher::Fetcher,
    fifo::Fifo,
    objects::{OamLatches, ObjectFetch, ObjectSearch, SizeChange},
    window::Window,
    wy::WyMatch,
};

use super::{LCDC_WIN_EN_B, PX_HEIGHT, Ppu, PpuCore, STAT_MODE_B, oam_bug::NO_ROW};

pub(super) use state::State;

pub(super) const MODE2_LENGTH: i32 = 80;
/// The PPU addresses VRAM from 0 (0x8000 for the CPU), bank 1 after bank 0.
pub(super) const VRAM_BANK1: u16 = 0x2000;
/// The offset in a VRAM bank.
pub(super) const VRAM_OFFSET_MASK: u16 = VRAM_BANK1 - 1;
/// Two bytes for each of the 8 rows of a tile.
pub(super) const TILE_BYTES: u16 = 0x10;
pub(super) const LINE_LENGTH: i32 = 456;
/// The visible lines: VBlank starts with the next one.
pub(super) const LINES: u8 = PX_HEIGHT;
/// The last line of a frame.
pub(super) const LAST_LINE: u8 = 153;
pub(super) const LINES_PER_FRAME: u8 = LAST_LINE + 1;

/// The display's pace: the sleep the state machine is in, the line's
/// length so far, and the scan's place in OAM, which the state machine
/// counts and the CPU's locks read (`locks.rs`).
///
/// Mode 3's state is its own (`Mode3`), its sleep among it: through mode 3
/// the state machine sleeps in `State::Mode3` a dot at a time, and the
/// line's length counts each dot as it passes. The loop (`mode3::mode3`)
/// changes mode 3's state alone, and what it asks of the PPU
/// (`mode3::Mode3Ppu`) changes neither: the PPU keeps them apart from the
/// rest (`Ppu::pace`, `Ppu::mode3`, beside `PpuCore`), and the hooks are
/// the core's.
#[derive(Clone, Copy, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(super) struct Pace {
    /// The sleep the state machine is in.
    state: State,
    /// Dots left before the code following the current sleep runs.
    wait: i32,
    /// `cycles_for_line`: SameBoy's line-length accounting.
    cfl: i32,
    /// The OAM entry the mode 2 search is at.
    scan_index: u8,
    /// A CGB-C `OBJ_SIZE` write during this line's search (see
    /// `cgb_obj_size_write`).
    size_change: Option<SizeChange>,
}

/// Mode 3's state: what its loop runs on (`Mode3Run`) and what the
/// background's fetcher read, which the state machine sets up at the line's
/// edges and the CPU's writes reach. The fetcher is apart from the run: the
/// loop's hooks write it, and only read the run.
#[derive(Clone, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
#[expect(
    clippy::field_scoped_visibility_modifiers,
    reason = "the PPU's writes reach the loop's state through its methods"
)]
pub(super) struct Mode3 {
    pub(super) run: Mode3Run,
    /// What the background's fetcher reads.
    fetcher: Fetcher,
    /// The loop's sleep, which it counts itself, a dot at a time, while the
    /// state machine sleeps in `State::Mode3` (`mode3::dot`): the point it
    /// resumes at, and the dots left before it does (`Pace::wait`'s count).
    resume: State,
    wait: i32,
}

/// What mode 3's loop runs on and its relation to the netlist models
/// (`background::relation`): the background's pipeline, the objects left
/// to draw, the object fetch and the window. The loop's hooks read it and
/// cannot change it.
#[derive(Clone, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(super) struct Mode3Run {
    bg: Background,
    objs: ObjectSearch,
    /// An object's tile is being fetched.
    fetching_object: bool,
    /// The DMG aborted the object fetch (LCDC's object bit fell).
    object_fetch_aborted: bool,
    /// The loop's last dot decided to fetch an object: a fetch the DMG
    /// aborts before the next dot never held the netlist's pixel counter,
    /// which the loop catches up (`mode3::mode3`).
    object_just_decided: bool,
    /// The DMG's objects' enable was set since the loop last ran: the pixel
    /// counter can count twice in the dot (`mode3::mode3`).
    objects_turned_on: bool,
    window: Window,
}

/// The CPU's writes mode 3's loop reads while they land, and does not
/// write: the PPU keeps them (`Display::mode3_writes`), and the loop takes
/// them as it takes the registers (`mode3::Mode3Ppu::writes`).
#[derive(Clone, Copy, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(super) struct Mode3Writes {
    /// A write to WX is landing (SameBoy's `wx_just_changed`).
    pub wx_just_changed: bool,
    /// A write that turns the window on is landing: the pixel pipeline sees
    /// the new enable a dot after the WY trigger does.
    pub window_enable_pending: bool,
    /// A write to LCDC's tile select is landing: a bitplane read in flight
    /// can take the other area's data.
    pub tile_sel_glitch: bool,
}

/// The writes that change mode 3's state, the CPU's and WY's check's: they
/// wait in `Display::mode3_events` for the state machine's next run, which
/// hands them to the loop's dot in mode 3 (`mode3::dot`) and applies them
/// itself in the other states (`Mode3::take`). Nothing reads what they
/// change before that run, so each lands where its write did; they change
/// fields apart, so their order is not kept.
#[derive(Clone, Copy, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(super) struct Mode3Events {
    /// The DMG's LCDC write landed its early bits
    /// (`Mode3Run::lcdc_landed_early`).
    pub lcdc_landed_early: bool,
    /// The DMG's objects' enable was cleared in an object's fetch in mode 3
    /// (`Mode3::abort_object_fetch`), decided as the write lands.
    pub abort_object_fetch: bool,
    /// The DMG's LCDC write turned the window off
    /// (`Mode3Run::note_window_disable`).
    pub window_disabled: bool,
    /// The CGB's LCDC write turned the window off
    /// (`Mode3::cancel_window_start`).
    pub cancel_window_start: bool,
    /// WY's check on the CGB matched right after a pixel
    /// (`Window::wy_just_checked`, `step_wy_match`).
    pub wy_just_checked: bool,
}

/// The rest of the display's state: what mode 3's hooks may change (the
/// fetchers' reads, the object FIFO, the LCD's column) and what the line's
/// timing keeps outside mode 3.
#[derive(Clone, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(super) struct Display {
    /// Double speed: the first T-cycle of the current dot already ran.
    half_dot: bool,
    /// Dots since the last `cycles_for_line` reset (diagnostics / injection).
    line_clock: i32,

    current_line: u8,
    lcd_x: u8,

    /// The PPU entered `HBlank` (SameBoy state 33); consumed by the HDMA.
    hblank_hdma_edge: bool,
    /// Dots until the HBlank HDMA request is raised (0: none pending).
    hblank_hdma_delay: u8,
    /// `line_clock` counts from the start of the current line (false on the
    /// first line after the LCD is turned on and after a cut off line).
    line_clock_valid: bool,
    /// The LCD was switched off with a non-zero STAT mode; consumed by the HDMA.
    lcd_off_hdma_edge: bool,

    oam_fifo: Fifo,
    /// The CPU's writes landing that mode 3's loop reads.
    mode3_writes: Mode3Writes,
    /// The writes to mode 3's state waiting for the state machine.
    mode3_events: Mode3Events,
    oam_latches: OamLatches,
    obj_fetch: ObjectFetch,
    /// The line the WY check compares with on the DMG and in double speed
    /// (SameBoy's `ly_for_comparison`); `-1` around LY changes.
    ly_for_comparison: i32,
    /// Line 153's comparison line changes in the second half of the current
    /// dot (CGB-C in double speed).
    line153_compare_pending: bool,
    /// A sprite at X 167 ended mode 3 for the interrupt in this dot, on the
    /// DMG: the line timing takes the end as the next dot starts, where the
    /// netlist's mode 0 pulses (`sprite-at-167-mode-0-pulse`).
    object_mode3_end: bool,
    cgb_c: CgbC,
    /// WY's match in the frame and its sources (`wy.rs`).
    wy_match: WyMatch,
    /// Double speed as it was when the state machine last set a lock that
    /// depends on it (`locks.rs` reads it, not the speed now).
    locks_double_speed: bool,
    /// The LCD timing and STAT interrupt (`timing.rs`).
    timing: timing::LcdTiming,
    bus: PpuBus,
}

/// The `position_in_line` of a signed position: like SameBoy's `uint8_t`,
/// the lead-in positions -16..=-1 are 240..=255.
pub(super) const fn pos(signed: i8) -> u8 {
    signed.cast_unsigned()
}

impl Pace {
    /// Sleep for `n` dots; the code of state `id` runs afterwards.
    #[inline]
    pub(super) const fn sleep(&mut self, id: State, n: i32) {
        self.state = id;
        self.wait = n;
    }

    /// Sleep for `n` dots that count towards the length of the line.
    #[inline]
    pub(super) const fn sleep_in_line(&mut self, id: State, n: i32) {
        // Wrapping, though a line never gets near it: mode 3's proofs take
        // any count (lean/: a panic would be a step that fails).
        self.cfl = self.cfl.wrapping_add(n);
        self.sleep(id, n);
    }

    /// A dot of the sleep passes: whether it ended, and the code that follows
    /// it runs (`wait` dots remain, it ends when they reach zero).
    #[inline]
    pub(super) const fn wake(&mut self) -> bool {
        if self.wait > 0 {
            self.wait -= 1;
        }
        self.wait == 0
    }

    pub(super) const fn restart(&mut self) {
        self.state = State::LcdOn;
        self.wait = 0;
        self.cfl = 0;
    }

    pub(super) const fn state(&self) -> State {
        self.state
    }
}

impl Mode3Events {
    /// No write (`Default`'s, written out: Aeneas does not model
    /// `mem::take`).
    pub(super) const NONE: Self = Self {
        lcdc_landed_early: false,
        abort_object_fetch: false,
        window_disabled: false,
        cancel_window_start: false,
        wy_just_checked: false,
    };
}

impl Mode3 {
    /// The writes since the state machine last ran (`Mode3Events`).
    pub(super) const fn take(&mut self, events: Mode3Events) {
        if events.lcdc_landed_early {
            self.run.lcdc_landed_early();
        }
        if events.abort_object_fetch {
            self.abort_object_fetch();
        }
        if events.window_disabled {
            self.run.note_window_disable();
        }
        if events.cancel_window_start {
            self.cancel_window_start();
        }
        if events.wy_just_checked {
            self.run.window.wy_just_checked = true;
        }
    }

    /// The DMG's objects' enable cleared in an object's fetch, in mode 3:
    /// the fetch is dropped, and the loop's sleep cut short, so that it
    /// resumes the next dot (the line's length counts the dots as they
    /// pass).
    pub(super) const fn abort_object_fetch(&mut self) {
        self.wait = 1;
        self.run.object_fetch_aborted = true;
    }

    /// The loop sleeps `n` dots, and resumes at `id`.
    pub(super) const fn sleep(&mut self, id: State, n: i32) {
        self.resume = id;
        self.wait = n;
    }

    /// The loop starts on the line: it runs from its top in this dot.
    pub(super) const fn start_loop(&mut self) {
        self.resume = State::Mode3;
        self.wait = 0;
    }

    /// The loop sleeps after a pixel (SameBoy's state 21).
    pub(super) const fn after_pixel(&self) -> bool {
        matches!(self.resume, State::Mode3Pixel)
    }
}

impl Mode3Run {
    pub(super) const fn position_in_line(&self) -> u8 {
        self.bg.position
    }

    pub(super) const fn fetching_object(&self) -> bool {
        self.fetching_object
    }

    /// The DMG's LCDC write lands its early bits (`cpu_bus::write`'s
    /// `DmgLcdc`), a dot before the netlist latches it: a fetch it aborts
    /// was decided before the dot the latch follows, which the netlist's
    /// pixel counter stopped for (no catch-up, `mode3::mode3`).
    pub(super) const fn lcdc_landed_early(&mut self) {
        self.object_just_decided = false;
    }

    /// The loop passed an object in its last dot, with the objects off. It
    /// has not dropped that one yet, which is the next.
    pub(super) fn passed_object(&self) -> bool {
        let at = self.bg.object_match_x();
        self.objs.next().is_some_and(|e| e.x.wrapping_add(1) == at)
    }

    /// The DMG's objects are turned on: if the loop has just passed one, its
    /// next dot can count twice (`mode3::mode3`).
    pub(super) fn turn_objects_on(&mut self) {
        self.objects_turned_on = self.passed_object();
    }
}

impl Display {
    /// The CPU's writes landing that mode 3's loop reads, as the CPU sets
    /// them.
    pub(super) const fn mode3_writes_mut(&mut self) -> &mut Mode3Writes {
        &mut self.mode3_writes
    }

    /// The writes to mode 3's state, as the CPU and WY's check make them.
    pub(super) const fn mode3_events_mut(&mut self) -> &mut Mode3Events {
        &mut self.mode3_events
    }

    pub(super) const fn restart(&mut self) {
        self.half_dot = false;
        self.wy_match.phase = 0;
        self.cgb_c.restart();
    }

    pub(super) const fn half_dot(&self) -> bool {
        self.half_dot
    }

    pub(super) const fn line_clock_valid(&self) -> bool {
        self.line_clock_valid
    }

    pub(super) const fn line_clock(&self) -> i32 {
        self.line_clock
    }

    pub(super) const fn current_line(&self) -> u8 {
        self.current_line
    }

    /// Whether `HBlank` was entered since the last call.
    pub(super) const fn hblank_hdma_pending(&self) -> u8 {
        self.hblank_hdma_delay
    }

    pub(super) const fn take_hblank_hdma_edge(&mut self) -> bool {
        mem::replace(&mut self.hblank_hdma_edge, false)
    }

    /// Whether the LCD was switched off in a non-zero mode since the last call.
    pub(super) const fn take_lcd_off_hdma_edge(&mut self) -> bool {
        mem::replace(&mut self.lcd_off_hdma_edge, false)
    }
}

/// Steps a countdown that is idle at 0; true when it just ran out.
const fn count_down(counter: &mut u8) -> bool {
    if *counter == 0 {
        return false;
    }
    *counter -= 1;
    *counter == 0
}

/// Model helpers matching SameBoy's `gb->model` comparisons.
const fn model_ge_cgb_d(m: Model) -> bool {
    matches!(m, Model::CgbD | Model::CgbE | Model::Agb)
}

impl PpuCore {
    #[inline]
    pub(in crate::ppu) const fn is_cgb_hardware(&self) -> bool {
        self.model.is_cgb_hardware()
    }

    #[inline]
    pub(super) const fn cgb_mode_on(&self) -> bool {
        matches!(self.cgb_mode, CgbMode::Cgb)
    }

    #[inline]
    pub(super) const fn double_speed(&self) -> bool {
        self.double_speed
    }
}

impl Ppu {
    /// Sleep for `n` dots; the code of state `id` runs afterwards.
    #[inline]
    pub(super) const fn sleep(&mut self, id: State, n: i32) {
        self.pace.sleep(id, n);
    }

    /// Sleep for `n` dots that count towards the length of the line.
    #[inline]
    pub(super) const fn sleep_in_line(&mut self, id: State, n: i32) {
        self.pace.sleep_in_line(id, n);
    }

    pub(in crate::ppu) const fn lcd_off(&mut self) {
        let core = &mut self.core;
        core.d.lcd_off_hdma_edge = core.stat & STAT_MODE_B != 0;
        self.mode3.run.fetching_object = false;
        self.pace.cfl = 0;
        self.pace.state = State::LcdOn;
        self.pace.wait = 0;
        core.ly = 0;
        core.stat &= !STAT_MODE_B;
        core.d.current_line = 0;
        core.d.ly_for_comparison = 0;
        core.d.wy_match.triggered = false;
        core.d.wy_match.line0_countdown = 0;
        core.d.line_clock_valid = false;
        core.d.object_mode3_end = false;
    }

    /// Advance the display by one unit (half a dot, SameBoy's 8 MHz tick).
    ///
    /// SameBoy's state machine runs the code that follows a sleep as soon as
    /// the time slept is exceeded, so a dot's work runs at the first of its
    /// two units (`half_dot` says whether that already happened). It matters
    /// for the accesses that land between units: after a speed switch or in
    /// a split write in double speed.
    pub(in crate::ppu) fn run_display(&mut self, vram: &super::Vram, ints: &mut Interrupts) {
        if self.unit_start(ints) {
            self.step_state_machine(vram, ints);
        }
        self.unit_end();
    }

    /// The unit up to the state machine: the other units, the abort, and
    /// the countdowns of the dot's first unit; whether the state machine
    /// runs in it.
    fn unit_start(&mut self, ints: &mut Interrupts) -> bool {
        self.timing_unit(ints);
        self.cgb_c_unit();
        // Pre-run bookkeeping (top of GB_display_run).
        if self.d.wy_match.triggered {
            self.d.wy_match.scheduled = false;
        }

        // A line that would outgrow 456 dots is cut off (mode 3 abort).
        // `balance` is SameBoy's `display_cycles`.
        let balance = 2 - 2 * self.pace.wait - i32::from(self.d.half_dot);
        let cut =
            2 * self.pace.cfl + 1 + balance > 2 * LINE_LENGTH && self.pace.state != State::LcdOn;
        if cut {
            if self.pace.state == State::HBlankStart {
                self.stat &= !STAT_MODE_B;
            }
            self.pace.state = State::Mode3Abort;
            self.pace.wait = 0;
        }

        self.d.half_dot = !self.d.half_dot;
        if self.d.half_dot || cut {
            // Wrapping, as a release build does: only the traces and
            // `set_position` read it.
            self.d.line_clock = self.d.line_clock.wrapping_add(1);
            if count_down(&mut self.d.hblank_hdma_delay) {
                self.d.hblank_hdma_edge = true;
            }
            if mem::replace(&mut self.d.object_mode3_end, false) {
                self.timing_mode3_end();
            }
            if count_down(&mut self.d.wy_match.line0_countdown) {
                // The trigger of line 0 is decided afresh: a WY that
                // changed since the line began can also take it away.
                self.d.wy_match.triggered = self.lcdc & LCDC_WIN_EN_B != 0 && self.wy == 0;
            }
            return true;
        }
        if self.d.line153_compare_pending {
            self.d.line153_compare_pending = false;
            self.d.ly_for_comparison = i32_of(LAST_LINE);
        }
        // Nothing else runs in the second half of a dot.
        false
    }

    /// The unit after the state machine: the CGB-C's and the WY unit.
    fn unit_end(&mut self) {
        self.cgb_c_after_unit();
        self.step_wy_match();
    }
}

#[cfg(all(test, feature = "verify"))]
use ceres_netlist::{
    chip::NetChip, lcd_control::NetLcdControl, lcd_timing::NetLcd, render_edge::NetPipeline,
};

/// The display's relations at the machines' start (`crate::power_on`).
#[cfg(all(test, feature = "verify"))]
impl Display {
    /// What the line's relation asks with the LCD off (`RLcd .off` in
    /// `lean/Sketch/DmgLcd.lean`), by name, OAM's and VRAM's bytes aside: the
    /// PPU off, the chip's scan and pipeline as the LCD's reset holds them,
    /// the registers alike, ceres's WY match the line's.
    pub(crate) fn off_at_start(ppu: &super::Ppu, chip: &NetChip) -> [(&'static str, bool); 5] {
        let render = &chip.render;
        let registers = glue::CpuRegisters {
            lcdc: chip.control.lcdc & !super::LCDC_ON_B,
            scy: render.scy,
            scx: render.scx,
            wy: render.wy,
            wx: render.wx,
            bgp: render.bgp,
            obp0: render.obp0,
            obp1: render.obp1,
        };
        [
            ("PPU", glue::lcd::off_at(ppu)),
            (
                "the scan under the reset",
                chip.scan == objects::relation::first_scan(0),
            ),
            (
                "the pipeline under the reset",
                background::relation::rest::reset_rest(&NetPipeline::of(render)),
            ),
            (
                "the PPU's registers",
                glue::same_cpu_registers(glue::cpu_registers_of(ppu), registers),
            ),
            (
                "ceres's WY match",
                glue::wy::wy_follows(
                    ppu,
                    glue::wy::Began {
                        matched: false,
                        run: 0,
                    },
                ),
            ),
        ]
    }

    pub(crate) fn lcd_off_related(&self, lcd: NetLcd, control: NetLcdControl) -> bool {
        let net = timing::relation::Net {
            lcd,
            control,
            mode0: false,
        };
        timing::relation::related(&net, &self.timing)
    }
}
