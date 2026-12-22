//! The stubs the glue's harnesses put in place of mode 3's hooks in the
//! state machine's step (`proofs::hook_stubs!`), and Kani's check that each
//! can leave whatever its hook leaves (`glue-stubs-cover-hooks`): from any
//! DMG's PPU (`proofs::any_dmg`, its memories any), each hook changes only
//! what its stub leaves any, but for the frame buffers, which a `Frames`
//! gives to the frontend alone (`vblank-present-frame`), and each gives what
//! its stub can give. The hooks not stubbed (the object fetch's reads of OAM
//! and the HBlank interrupt's source) run as they are.

use {
    super::proofs::any_dmg,
    crate::memory::VRAM_START,
    crate::ppu::{
        Ppu, PpuCore,
        display::{
            Display, Mode3Run,
            background::Popped,
            bus::ReadOutputs,
            fetcher::Fetcher,
            fifo::{Item, PixelOut},
            mode3::Mode3Ppu,
        },
    },
};

/// What a read writes: any, but OAM only beside a DMA from VRAM.
fn any_outputs(core: &PpuCore, out: &mut ReadOutputs) {
    let oam = out.oam;
    *out = kani::any();
    if !beside_vram_dma(core) {
        out.oam = oam;
    }
}

fn beside_vram_dma(core: &PpuCore) -> bool {
    let bus = &core.d.bus;
    bus.dma_phase.written().is_some() && bus.dma_src & 0xE000 == VRAM_START
}

/// VRAM's byte (`PpuCore::vram_read`): any at each read, and any of what
/// the read leaves for the PPU to write after the dot (`ReadOutputs`).
pub(super) fn any_byte(core: &PpuCore, _: u16, out: &mut ReadOutputs) -> u8 {
    any_outputs(core, out);
    kani::any()
}

/// The tile fetcher's read (`PpuCore::read_tile`): any fetcher, and any of
/// what its VRAM reads leave for the PPU to write.
pub(super) fn any_read(core: &PpuCore, _: &Mode3Run, fetcher: &mut Fetcher, out: &mut ReadOutputs) {
    *fetcher = kani::any();
    any_outputs(core, out);
}

/// The object's push (`PpuCore::overlay_object_row`): any object FIFO and
/// any `sel_glitch_data` (a byte of VRAM, or 0xFF while the PPU's VRAM is
/// blocked).
pub(super) fn any_overlay(core: &mut PpuCore, _: &Mode3Run, fetcher: &mut Fetcher) {
    core.d.oam_fifo = kani::any();
    fetcher.sel_glitch_data = kani::any();
}

/// A pixel's mixing (`PpuCore::mixed_pixel`): any object FIFO (it pops one)
/// and any LCD column (it counts it), and no pixel, so nothing is drawn.
pub(super) fn no_pixel(core: &mut PpuCore, _: Item, _: Popped) -> Option<PixelOut> {
    core.d.oam_fifo = kani::any();
    core.d.lcd_x = kani::any();
    None
}

/// The fill of the line's rest (`PpuCore::fill_desynced_line`): any LCD
/// column, and nothing drawn.
pub(super) fn no_fill(core: &mut PpuCore) {
    core.d.lcd_x = kani::any();
}

/// An object row's address (`PpuCore::current_object_line_address`): any
/// in VRAM, either bank.
pub(super) fn any_address(_: &PpuCore, _: &Mode3Run) -> u16 {
    let address: u16 = kani::any();
    kani::assume(address < 0x4000);
    address
}

/// Two displays alike (`Display` has no `PartialEq`; each field is named,
/// so a field added is a field compared).
fn same_display(a: &Display, b: &Display) -> bool {
    let Display {
        half_dot,
        line_clock,
        current_line,
        lcd_x,
        hblank_hdma_edge,
        hblank_hdma_delay,
        line_clock_valid,
        lcd_off_hdma_edge,
        oam_fifo,
        mode3_writes,
        mode3_events,
        oam_latches,
        obj_fetch,
        ly_for_comparison,
        line153_compare_pending,
        object_mode3_end,
        cgb_c,
        wy_match,
        locks_double_speed,
        timing,
        bus,
    } = a;
    *half_dot == b.half_dot
        && *line_clock == b.line_clock
        && *current_line == b.current_line
        && *lcd_x == b.lcd_x
        && *hblank_hdma_edge == b.hblank_hdma_edge
        && *hblank_hdma_delay == b.hblank_hdma_delay
        && *line_clock_valid == b.line_clock_valid
        && *lcd_off_hdma_edge == b.lcd_off_hdma_edge
        && *oam_fifo == b.oam_fifo
        && *mode3_writes == b.mode3_writes
        && *mode3_events == b.mode3_events
        && *oam_latches == b.oam_latches
        && *obj_fetch == b.obj_fetch
        && *ly_for_comparison == b.ly_for_comparison
        && *line153_compare_pending == b.line153_compare_pending
        && *object_mode3_end == b.object_mode3_end
        && *cgb_c == b.cgb_c
        && *wy_match == b.wy_match
        && *locks_double_speed == b.locks_double_speed
        && *timing == b.timing
        && *bus == b.bus
}

/// Two cores alike but in their frame buffers: VRAM, OAM and the unusable
/// area at byte `i` (any, so each byte), the rest whole.
fn alike(a: &PpuCore, b: &PpuCore, i: usize) -> bool {
    let PpuCore {
        model,
        bcp,
        bgp,
        color_correction_mode,
        cgb_mode,
        double_speed,
        lcdc,
        ly,
        lyc,
        oam,
        obp0,
        obp1,
        ocp,
        opri,
        frames: _,
        scx,
        mixer_scx,
        scy,
        stat,
        vram,
        wx,
        wy,
        d,
        skip_units,
        #[cfg(feature = "debug")]
            trace: _,
    } = a;
    *model == b.model
        && *bcp == b.bcp
        && *bgp == b.bgp
        && *color_correction_mode == b.color_correction_mode
        && *cgb_mode == b.cgb_mode
        && *double_speed == b.double_speed
        && *lcdc == b.lcdc
        && *ly == b.ly
        && *lyc == b.lyc
        && oam.bytes()[i % 0xA0] == b.oam.bytes()[i % 0xA0]
        && oam.extra()[i % 0x60] == b.oam.extra()[i % 0x60]
        && *obp0 == b.obp0
        && *obp1 == b.obp1
        && *ocp == b.ocp
        && *opri == b.opri
        && *scx == b.scx
        && *mixer_scx == b.mixer_scx
        && *scy == b.scy
        && *stat == b.stat
        && vram.bytes()[i % 0x4000] == b.vram.bytes()[i % 0x4000]
        && vram.read_vbk() == b.vram.read_vbk()
        && *wx == b.wx
        && *wy == b.wy
        && same_display(d, &b.d)
        && *skip_units == b.skip_units
}

/// Any DMG's PPU, its core and mode 3's state apart.
fn any_core() -> (PpuCore, Mode3Run) {
    let Ppu { mode3, core, .. } = any_dmg();
    (core, mode3.run)
}

/// A VRAM read changes only what its stub leaves any.
// @discharges glue-stubs-cover-hooks
#[kani::proof]
#[kani::unwind(161)]
fn hook_vram_read() {
    let (core, _) = any_core();
    let stub = core.clone();
    let mut out: ReadOutputs = kani::any();
    let oam = out.oam;
    let _ = core.vram_read(kani::any(), &mut out);
    assert!(
        beside_vram_dma(&core) || out.oam == oam,
        "the read writes OAM with no DMA from VRAM"
    );
    assert!(
        alike(&stub, &core, kani::any()),
        "the read leaves its stub's"
    );
}

/// The tile fetcher's read changes the fetcher and what its VRAM reads
/// write alone.
// @discharges glue-stubs-cover-hooks
#[kani::proof]
#[kani::unwind(161)]
fn hook_read_tile() {
    let (mut core, run) = any_core();
    let mut fetcher: Fetcher = kani::any();
    let stub = core.clone();
    let mut out: ReadOutputs = kani::any();
    let oam = out.oam;
    core.read_tile(&run, &mut fetcher, &mut out);
    assert!(
        beside_vram_dma(&core) || out.oam == oam,
        "the read writes OAM with no DMA from VRAM"
    );
    assert!(
        alike(&stub, &core, kani::any()),
        "the read leaves its stub's"
    );
}

/// The object's push changes the object FIFO and the fetcher's
/// `sel_glitch_data` alone.
// @discharges glue-stubs-cover-hooks
#[kani::proof]
#[kani::unwind(161)]
fn hook_overlay_object_row() {
    let (mut core, run) = any_core();
    let mut fetcher: Fetcher = kani::any();
    let mut stub = core.clone();
    let mut stub_fetcher = fetcher.clone();
    core.overlay_object_row(&run, &mut fetcher);
    stub.d.oam_fifo = core.d.oam_fifo;
    stub_fetcher.sel_glitch_data = fetcher.sel_glitch_data;
    assert!(
        alike(&stub, &core, kani::any()) && stub_fetcher == fetcher,
        "the push leaves its stub's"
    );
}

/// A pixel's mixing and drawing (`Mode3Ppu::mix_pixel`) changes the object
/// FIFO, the LCD column and the frame buffers alone.
// @discharges glue-stubs-cover-hooks
#[kani::proof]
#[kani::unwind(161)]
fn hook_mix_pixel() {
    let (mut core, _) = any_core();
    let mut stub = core.clone();
    let popped = match kani::any::<u8>() % 3 {
        0 => Popped::Restarted,
        1 => Popped::Dropped,
        _ => Popped::Shown,
    };
    core.mix_pixel(kani::any(), popped);
    stub.d.oam_fifo = core.d.oam_fifo;
    stub.d.lcd_x = core.d.lcd_x;
    assert!(
        alike(&stub, &core, kani::any()),
        "the pixel leaves its stub's"
    );
}

/// The fill of the line's rest changes the LCD column and the frame buffers
/// alone.
// @discharges glue-stubs-cover-hooks
#[kani::proof]
#[kani::unwind(161)]
fn hook_fill_desynced_line() {
    let (mut core, _) = any_core();
    let mut stub = core.clone();
    core.fill_desynced_line();
    stub.d.lcd_x = core.d.lcd_x;
    assert!(
        alike(&stub, &core, kani::any()),
        "the fill leaves its stub's"
    );
}

/// An object row's address is in VRAM (the function takes the core as
/// `&self`, so it writes nothing).
// @discharges glue-stubs-cover-hooks
#[kani::proof]
#[kani::unwind(161)]
fn hook_object_line_address() {
    let (core, run) = any_core();
    assert!(
        core.current_object_line_address(&run) < 0x4000,
        "an object row's address is in VRAM"
    );
}
