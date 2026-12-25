mod color_palette;
mod display;
mod oam;
mod oam_bug;
mod rgba_buf;
#[cfg(feature = "debug")]
mod trace;
mod vram;

use crate::interrupts::Interrupts;
pub(crate) use color_palette::ColorPalette;
use display::{LINE_LENGTH, LINES, LINES_PER_FRAME};
pub(crate) use oam::Oam;
pub(crate) use oam_bug::unusable_index;
#[cfg(feature = "debug")]
pub use trace::{PpuEvent, PpuEventKind};
pub(crate) use vram::Vram;
use {
    crate::CgbMode,
    crate::Model,
    core::ops::{Deref, DerefMut},
    rgba_buf::Frames,
};

pub const PX_WIDTH: u8 = 160;
pub const PX_HEIGHT: u8 = 144;

// LCDC bits
/// DMG: background and window enable. CGB: their priority over objects.
pub(crate) const LCDC_BG_EN_B: u8 = 0x01;
pub(crate) const LCDC_OBJ_EN_B: u8 = 0x02;
/// Objects are 8x16.
pub(crate) const LCDC_OBJ_SIZE_B: u8 = 0x04;
/// The background uses the tile map at 0x9C00.
pub(crate) const LCDC_BG_MAP_B: u8 = 0x08;
/// The background and window use the tiles at 0x8000.
pub(crate) const LCDC_TILE_SEL_B: u8 = 0x10;
pub(crate) const LCDC_WIN_EN_B: u8 = 0x20;
/// The window uses the tile map at 0x9C00.
pub(crate) const LCDC_WIN_MAP_B: u8 = 0x40;
pub(crate) const LCDC_ON_B: u8 = 0x80;

// Tile attribute bits: OAM byte 3, and the background map attributes in
// VRAM bank 1 on the CGB.
/// The object goes behind background colors 1-3 (the background tile goes
/// over the objects on the CGB).
pub(crate) const ATTR_PRIORITY_B: u8 = 0x80;
pub(crate) const ATTR_Y_FLIP_B: u8 = 0x40;
pub(crate) const ATTR_X_FLIP_B: u8 = 0x20;
/// DMG mode: the object uses OBP1.
pub(crate) const ATTR_DMG_PALETTE_B: u8 = 0x10;
/// CGB: the tile is in VRAM bank 1.
pub(crate) const ATTR_BANK_B: u8 = 0x08;
/// CGB: the palette number.
pub(crate) const ATTR_CGB_PALETTE: u8 = 0x07;

// STAT bits
pub(crate) const STAT_MODE_B: u8 = 0x3;
pub(crate) const STAT_LYC_B: u8 = 0x4;
pub(crate) const STAT_IF_HBLANK_B: u8 = 0x8;
pub(crate) const STAT_IF_VBLANK_B: u8 = 0x10;
pub(crate) const STAT_IF_OAM_B: u8 = 0x20;
pub(crate) const STAT_IF_LYC_B: u8 = 0x40;

#[non_exhaustive]
#[derive(Clone, Copy, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub enum ColorCorrectionMode {
    CorrectCurves,
    Disabled,
    LowContrast,
    #[default]
    ModernBalanced,
    ModernBoostContrast,
    ReduceContrast,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Mode {
    HBlank = 0,
    VBlank = 1,
    OamScan = 2,
    Drawing = 3,
}

/// The PPU: the display's pace (`display::Pace`: the state machine's
/// sleep), mode 3's state (`display::Mode3`) and the rest, its core. Mode
/// 3's hooks (`display::mode3::Mode3Ppu`) are the core's, so they cannot
/// change the pace or mode 3's state; the code that runs them all (the
/// state machine, mode 3's loop, the writes that reach the pace or mode 3)
/// is the `Ppu`'s, which shows its core's fields and methods as its own
/// (`Deref`).
#[cfg_attr(test, derive(Clone))]
pub(crate) struct Ppu {
    pace: display::Pace,
    mode3: display::Mode3,
    core: PpuCore,
}

impl Deref for Ppu {
    type Target = PpuCore;

    #[inline]
    fn deref(&self) -> &PpuCore {
        &self.core
    }
}

impl DerefMut for Ppu {
    #[inline]
    fn deref_mut(&mut self) -> &mut PpuCore {
        &mut self.core
    }
}

/// The PPU but the display's pace: its registers, OAM, palettes and frame
/// buffers, and the display's state outside the pace.
#[derive(Default)]
#[cfg_attr(any(kani, test), derive(Clone))]
pub(crate) struct PpuCore {
    model: Model,
    bcp: ColorPalette,
    bgp: u8,
    color_correction_mode: ColorCorrectionMode,
    /// CGB operating mode as last seen by the dot clock.
    cgb_mode: CgbMode,
    /// Whether the CPU is running in double speed (set by the dot clock).
    double_speed: bool,
    lcdc: u8,
    ly: u8,
    lyc: u8,
    oam: Oam,
    obp0: u8,
    obp1: u8,
    ocp: ColorPalette,
    opri: bool,
    frames: Frames,
    scx: u8,
    /// SCX as the pixel mixer sees it, for the fine scroll: on the DMG it
    /// takes a write's low bits a dot after the tile fetcher does.
    mixer_scx: u8,
    scy: u8,
    /// STAT as SameBoy keeps it: mode bits, LYC flag and the enable bits.
    stat: u8,
    wx: u8,
    wy: u8,
    d: display::Display,
    /// Half-dots the display already ran ahead of the CPU (see
    /// `Gb::ack_interrupt`) and must not run again.
    skip_units: u8,
    #[cfg(feature = "debug")]
    trace: trace::Trace,
}

impl Ppu {
    #[must_use]
    pub(crate) fn new(model: Model) -> Self {
        // Not deterministic on real hardware, but 00 (CGB) and FF (DMG) are
        // by far the most common power-on values.
        let obp = if model.is_cgb_hardware() { 0x00 } else { 0xFF };
        let mut core = PpuCore {
            model,
            // Before the first T-cycle hands the PPU the machine's mode.
            cgb_mode: CgbMode::from(model),
            obp0: obp,
            obp1: obp,
            ..PpuCore::default()
        };
        if model.is_cgb_hardware() {
            core.bcp.init_compat_palette();
            core.ocp.init_compat_palette();
        }
        Self {
            pace: display::Pace::default(),
            mode3: display::Mode3::default(),
            core,
        }
    }

    /// The core, for const functions, which cannot go through `Deref`.
    #[must_use]
    pub(crate) const fn core(&self) -> &PpuCore {
        &self.core
    }

    /// The core, for const functions, which cannot go through `DerefMut`.
    pub(crate) const fn core_mut(&mut self) -> &mut PpuCore {
        &mut self.core
    }
}

// IO
impl PpuCore {
    #[must_use]
    pub(crate) const fn pixel_data_rgba(&self) -> &[u8] {
        self.frames.pixel_data()
    }

    pub(crate) const fn set_color_correction_mode(&mut self, mode: ColorCorrectionMode) {
        self.color_correction_mode = mode;
    }

    #[must_use]
    pub(crate) const fn bcp(&self) -> &ColorPalette {
        &self.bcp
    }

    #[must_use]
    pub(crate) const fn bcp_mut(&mut self) -> &mut ColorPalette {
        &mut self.bcp
    }

    /// The HBlank HDMA request has been raised (the STAT mode bits turn to 0
    /// a couple of dots before).
    #[must_use]
    pub(crate) const fn hdma_period(&self) -> bool {
        matches!(self.mode(), Mode::HBlank) && self.d.hblank_hdma_pending() == 0
    }

    #[must_use]
    pub(crate) const fn mode(&self) -> Mode {
        match self.stat & STAT_MODE_B {
            0 => Mode::HBlank,
            1 => Mode::VBlank,
            2 => Mode::OamScan,
            _ => Mode::Drawing,
        }
    }

    #[must_use]
    pub(crate) const fn ocp(&self) -> &ColorPalette {
        &self.ocp
    }

    #[must_use]
    pub(crate) const fn ocp_mut(&mut self) -> &mut ColorPalette {
        &mut self.ocp
    }

    #[must_use]
    pub(crate) const fn read_bgp(&self) -> u8 {
        self.bgp
    }

    #[must_use]
    pub(crate) const fn read_lcdc(&self) -> u8 {
        self.lcdc
    }

    /// LY as the CPU reads it.
    #[must_use]
    pub(crate) const fn cpu_read_ly(&self) -> u8 {
        self.timing_read_ly()
    }

    /// STAT as the CPU reads it. STAT's mode 2 is the object search's flag
    /// gated by the OAM DMA's: once a DMA has written its first byte the
    /// search goes on, but STAT shows mode 0, as it hides from the OAM bus
    /// (the DMG-CPU B's netlist, ACYL). The CGB is taken to do the same: no
    /// test says otherwise.
    #[must_use]
    pub(crate) const fn cpu_read_stat(&self) -> u8 {
        let stat = self.timing_read_stat(self.read_stat());
        if self.dma_hides_object_search() && stat & STAT_MODE_B == Mode::OamScan as u8 {
            stat & !STAT_MODE_B
        } else {
            stat
        }
    }

    /// Whether `HBlank` was entered since the last call.
    pub(crate) const fn take_hblank_hdma_edge(&mut self) -> bool {
        self.d.take_hblank_hdma_edge()
    }

    /// Whether the LCD was switched off in a non-zero mode since the last call.
    pub(crate) const fn take_lcd_off_hdma_edge(&mut self) -> bool {
        self.d.take_lcd_off_hdma_edge()
    }

    #[must_use]
    pub(crate) const fn read_lyc(&self) -> u8 {
        self.lyc
    }

    #[must_use]
    pub(crate) const fn read_obp0(&self) -> u8 {
        self.obp0
    }

    #[must_use]
    pub(crate) const fn read_obp1(&self) -> u8 {
        self.obp1
    }

    #[must_use]
    pub(crate) const fn read_opri(&self) -> u8 {
        // The unused bits read 1.
        self.opri as u8 | 0xFE
    }

    #[must_use]
    pub(crate) const fn read_scx(&self) -> u8 {
        self.scx
    }

    #[must_use]
    pub(crate) const fn read_scy(&self) -> u8 {
        self.scy
    }

    #[must_use]
    pub(crate) const fn read_stat(&self) -> u8 {
        // The unused bits read 1.
        self.stat | 0x80
    }

    #[must_use]
    pub(crate) const fn read_wx(&self) -> u8 {
        self.wx
    }

    #[must_use]
    pub(crate) const fn read_wy(&self) -> u8 {
        self.wy
    }

    #[cfg_attr(
        not(feature = "debug"),
        expect(clippy::missing_const_for_fn, reason = "The debug build traces it")
    )]
    pub(crate) fn write_lyc(&mut self, val: u8) {
        #[cfg(feature = "debug")]
        self.trace_write(0xFF45, val);
        self.write_lyc_reg(val);
    }

    #[cfg_attr(
        not(feature = "debug"),
        expect(clippy::missing_const_for_fn, reason = "the debug feature traces it")
    )]
    pub(crate) fn write_bgp(&mut self, val: u8) {
        #[cfg(feature = "debug")]
        self.trace_write(0xFF47, val);
        self.bgp = val;
    }

    pub(crate) const fn write_obp0(&mut self, val: u8) {
        self.obp0 = val;
    }

    pub(crate) const fn write_obp1(&mut self, val: u8) {
        self.obp1 = val;
    }

    pub(crate) const fn write_opri(&mut self, val: u8) {
        self.opri = val & 1 != 0;
    }

    #[cfg_attr(
        not(feature = "debug"),
        expect(clippy::missing_const_for_fn, reason = "the debug feature traces it")
    )]
    pub(crate) fn write_scx(&mut self, val: u8) {
        #[cfg(feature = "debug")]
        self.trace_write(0xFF43, val);
        self.scx = val;
        self.mixer_scx = val;
    }

    /// The low bits of SCX that the pixel mixer still sees during a write.
    pub(crate) const fn hold_mixer_scx_low(&mut self, old: u8) {
        self.mixer_scx = (self.scx & !7) | (old & 7);
    }

    pub(crate) const fn release_mixer_scx(&mut self) {
        self.mixer_scx = self.scx;
    }

    #[cfg_attr(
        not(feature = "debug"),
        expect(clippy::missing_const_for_fn, reason = "the debug feature traces it")
    )]
    pub(crate) fn write_scy(&mut self, val: u8) {
        #[cfg(feature = "debug")]
        self.trace_write(0xFF42, val);
        self.scy = val;
    }

    #[cfg_attr(
        not(feature = "debug"),
        expect(clippy::missing_const_for_fn, reason = "The debug build traces it")
    )]
    pub(crate) fn write_stat(&mut self, val: u8, ints: &mut Interrupts) {
        #[cfg(feature = "debug")]
        self.trace_write(0xFF41, val);
        self.write_stat_reg(val, ints);
        #[cfg(feature = "debug")]
        self.trace_requests(ints);
    }

    #[cfg_attr(
        not(feature = "debug"),
        expect(clippy::missing_const_for_fn, reason = "the debug feature traces it")
    )]
    pub(crate) fn write_wx(&mut self, val: u8) {
        #[cfg(feature = "debug")]
        self.trace_write(0xFF4B, val);
        self.wx = val;
    }
}

impl Ppu {
    /// CGB palette RAM is blocked from the CPU while the PPU reads it.
    #[inline]
    #[must_use]
    pub(crate) fn is_cgb_palettes_accessible(&self) -> bool {
        !self.cgb_c_palettes_blocked(self.cpu_locks().cgb_palettes_blocked)
    }

    /// STOP-mode hooks (the PPU engine does not distinguish STOP yet).
    #[inline]
    pub(crate) const fn enter_stop_mode(&mut self) {
        self.block_ppu_accesses(true);
    }

    #[inline]
    pub(crate) const fn leave_stop_mode(&mut self) {
        self.block_ppu_accesses(false);
    }

    /// `position_in_line` as a signed value (-16..=160).
    #[must_use]
    pub(crate) const fn fifo_position(&self) -> i16 {
        let p = self.mode3.run.position_in_line();
        if p >= display::pos(-16) {
            p as i16 - 256
        } else {
            p as i16
        }
    }

    /// Set while a CPU write to WX is landing (SameBoy's `wx_just_changed`).
    #[inline]
    pub(crate) const fn set_wx_just_changed(&mut self, active: bool) {
        self.core.d.mode3_writes_mut().wx_just_changed = active;
    }

    /// Set while a CPU write to LCDC's tile select is landing: a bitplane
    /// read in flight can take the other area's data.
    #[inline]
    pub(crate) const fn set_tile_sel_glitch(&mut self, active: bool) {
        self.core.d.mode3_writes_mut().tile_sel_glitch = active;
    }

    /// Set while a CPU write that turns the window on is landing.
    #[inline]
    pub(crate) const fn set_window_enable_pending(&mut self, active: bool) {
        self.core.d.mode3_writes_mut().window_enable_pending = active;
    }

    #[must_use]
    pub(crate) const fn is_fetching_sprite(&self) -> bool {
        self.mode3.run.fetching_object()
    }

    /// The DMG's LCDC write has landed its early bits (`Mode3Run::lcdc_landed_early`).
    pub(crate) const fn lcdc_landed_early(&mut self) {
        self.core.d.mode3_events_mut().lcdc_landed_early = true;
    }

    /// The PPU is at the edge between HBlank and the OAM scan (SameBoy's
    /// display state 7), where some register writes behave differently.
    #[must_use]
    pub(crate) fn at_oam_scan_edge(&self) -> bool {
        self.pace.state() == display::State::OamScanStart
    }

    /// Advances the PPU by one CPU T-cycle: a dot in single speed, half of
    /// one in double speed.
    pub(crate) fn tick_t_cycle(
        &mut self,
        vram: &Vram,
        ints: &mut Interrupts,
        cgb_mode: CgbMode,
        double_speed: bool,
    ) {
        self.cgb_mode = cgb_mode;
        self.double_speed = double_speed;
        self.count_chunk_cycle();
        if self.lcdc & LCDC_ON_B == 0 {
            return;
        }
        for _ in 0..if double_speed { 1 } else { 2 } {
            if self.skip_units > 0 {
                self.skip_units -= 1;
                continue;
            }
            self.run_display(vram, ints);
            #[cfg(feature = "debug")]
            self.trace_unit(ints);
        }
    }

    /// Runs the display `cycles` T-cycles ahead of the CPU, which will not
    /// run those cycles again.
    pub(crate) fn run_ahead(
        &mut self,
        vram: &Vram,
        ints: &mut Interrupts,
        cgb_mode: CgbMode,
        double_speed: bool,
        cycles: i32,
    ) {
        if self.lcdc & LCDC_ON_B == 0 {
            return;
        }
        for _ in 0..cycles {
            self.tick_t_cycle(vram, ints, cgb_mode, double_speed);
        }
        let units = cycles * if double_speed { 1 } else { 2 };
        self.skip_units = self
            .skip_units
            .saturating_add(u8::try_from(units).unwrap_or(u8::MAX));
    }

    pub(crate) fn write_lcdc(&mut self, val: u8, ints: &mut Interrupts) {
        #[cfg(feature = "debug")]
        self.trace_write(0xFF40, val);
        let was_on = self.lcdc & LCDC_ON_B != 0;
        let is_on = val & LCDC_ON_B != 0;

        if !self.cgb_c_lcdc_tracked() {
            self.cgb_c_set_lcdc(val);
        }
        if is_on && !was_on {
            self.pace.restart();
            self.d.restart();
            self.timing_lcd_on(ints);
        } else if !is_on && was_on {
            self.lcd_off();
            self.timing_lcd_off(ints);
            self.frames.clear_presented();
        } else {
            // The LCD stays as it is.
        }

        // Disabling objects while an object is being fetched aborts the
        // fetch on non-CGB hardware.
        self.abort_object_fetch_on_obj_disable(val);
        self.note_objects_turned_on(val);
        if self.is_cgb_hardware() && self.lcdc & LCDC_WIN_EN_B != 0 && val & LCDC_WIN_EN_B == 0 {
            self.cancel_window_start();
        }

        self.lcdc = val;
        self.set_obj_size_fetch(val & LCDC_OBJ_SIZE_B != 0);
        self.schedule_wy_check();
        #[cfg(feature = "debug")]
        self.trace_requests(ints);
    }

    /// Place the PPU `dot` dots into `line` (post-boot state injection). The
    /// PPU is restarted as if the LCD had just been turned on and run forward.
    pub(crate) fn set_position(&mut self, vram: &Vram, line: u8, dot: i32) {
        if self.lcdc & LCDC_ON_B == 0 {
            return;
        }
        let mut ints = Interrupts::default();
        self.pace.restart();
        self.d.restart();
        self.timing_lcd_on(&mut ints);
        // `line_clock` restarts on every visible line and keeps running
        // through VBlank, starting from its first line.
        let base = i32::from(line.saturating_sub(LINES)) * LINE_LENGTH;
        // Two frames at most: a guard against a target never reached.
        for _ in 0..(2 * i32::from(LINES_PER_FRAME) * LINE_LENGTH) {
            if self.d.current_line() == line && self.d.line_clock() - base >= dot {
                break;
            }
            self.run_display(vram, &mut ints);
        }
        // Finish the dot the loop stopped in.
        if self.d.half_dot() {
            self.run_display(vram, &mut ints);
        }
    }

    pub(crate) fn write_wy(&mut self, val: u8) {
        self.cgb_c_write_wy(val);
        self.wy = val;
        self.schedule_wy_check();
    }
}

/// The PPU's relations at the machines' start (`crate::power_on`).
#[cfg(all(test, feature = "verify"))]
use ceres_netlist::{chip::NetChip, lcd_control::NetLcdControl, lcd_timing::NetLcd};

#[cfg(all(test, feature = "verify"))]
impl Ppu {
    pub(crate) fn off_at_start(&self, chip: &NetChip) -> [(&'static str, bool); 5] {
        display::Display::off_at_start(self, chip)
    }

    pub(crate) fn lcd_off_related(&self, lcd: NetLcd, control: NetLcdControl) -> bool {
        self.core.d.lcd_off_related(lcd, control)
    }
}
