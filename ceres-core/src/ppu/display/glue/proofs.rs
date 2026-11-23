//! Kani's check of the glue's claims (`super`): from any DMG's PPU each
//! part's `_from` takes, its `_agrees` holds (`cargo kani -p ceres-core
//! --harness glue_`).
//!
//! The PPU is any (`any_dmg`) but its memories, VRAM, OAM, the palettes and
//! the frame buffers, which are a DMG's at power-on: only mode 3's hooks
//! read them (`glue-memories-through-hooks`), and those are stubbed in the
//! state machine's step. The stubs leave whatever the hooks could
//! (`glue-stubs-cover-hooks`): VRAM's bytes are any, read by read, and the
//! object's push writes any object FIFO and any `sel_glitch_data`, so the
//! loop's dot must hold whatever the push leaves there. The hooks' work
//! on the core alone (a pixel's mixing, the fill of the line's rest as
//! `mode3_done` ends it) is left out of the state machine's step: the
//! hooks get the pace as `&Pace` (`mode3-hooks-keep-pace`), and that work
//! writes neither the fetcher nor the registers. The interrupts each part takes
//! are any: the PPU only requests, and so never reads them.

use {
    super::{
        drawn_from, drawn_machine_agrees, drawn_machine_from, drawn_rest_agrees, drawn_rest_from,
        drawn_start_agrees, first_dot, machine_agrees, machine_from, unit_rest_agrees,
        unit_rest_from, unit_start_agrees, unit_start_from,
    },
    crate::{
        CgbMode, Model,
        ppu::{
            Ppu, PpuCore,
            display::{
                Pace, State,
                background::Popped,
                fifo::{Item, PixelOut},
                pos,
            },
        },
    },
};

/// The object's push (`overlay_object_row`), which writes the object FIFO
/// and the fetcher's `sel_glitch_data` (a byte of VRAM, or 0xFF while the
/// PPU's VRAM is blocked): any of both.
fn any_overlay(core: &mut PpuCore, _: &Pace) {
    core.d.oam_fifo = kani::any();
    core.d.fetcher.sel_glitch_data = kani::any();
}

/// The hooks' work on the core alone, which the harnesses of the state
/// machine's step leave out (`any_byte` aside, the hooks get the pace as
/// `&Pace`, and these write neither the fetcher nor the registers): a
/// pixel's mixing, and the fill of the line's rest.

fn no_pixel(_: &mut PpuCore, _: Item, _: Popped) -> Option<PixelOut> {
    None
}

fn no_fill(_: &mut PpuCore) {}

/// The fetcher's read, which leaves any fetcher (it writes the fetcher
/// alone), and an object's, which reads any byte at any address.
fn any_read(core: &mut PpuCore, _: &Pace) {
    core.d.fetcher = kani::any();
}

fn any_oam_byte(_: &PpuCore, _: u16) -> u8 {
    kani::any()
}

fn any_address(_: &PpuCore, _: &Pace) -> u16 {
    let address: u16 = kani::any();
    // In VRAM, either bank.
    kani::assume(address < 0x4000);
    address
}

/// VRAM's byte, any at each read.
fn any_byte(_: &mut PpuCore, _: u16) -> u8 {
    kani::any()
}

/// A harness of the state machine's step, with the stubs above: each
/// such harness takes them all, so none is left out of one.
macro_rules! hook_stubs {
    ($(#[$attr:meta])* fn $name:ident() $body:block) => {
        $(#[$attr])*
        #[kani::stub(PpuCore::vram_read, any_byte)]
        #[kani::stub(PpuCore::overlay_object_row, any_overlay)]
        #[kani::stub(PpuCore::mixed_pixel, no_pixel)]
        #[kani::stub(PpuCore::fill_desynced_line, no_fill)]
        #[kani::stub(PpuCore::read_tile, any_read)]
        #[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
        #[kani::stub(PpuCore::current_object_line_address, any_address)]
        fn $name() $body
    };
}

/// Any DMG-B's PPU in DMG mode at single speed (`in_line`'s, set: CBMC
/// would otherwise run the other models' arms), its memories at power-on.
fn any_dmg() -> Ppu {
    let mut ppu = Ppu::new(Model::DmgB);
    ppu.pace = kani::any();
    ppu.d = kani::any();
    ppu.bgp = kani::any();
    ppu.color_correction_mode = kani::any();
    ppu.lcdc = kani::any();
    ppu.ly = kani::any();
    ppu.lyc = kani::any();
    ppu.obp0 = kani::any();
    ppu.obp1 = kani::any();
    ppu.opri = kani::any();
    ppu.scx = kani::any();
    ppu.mixer_scx = kani::any();
    ppu.scy = kani::any();
    ppu.stat = kani::any();
    ppu.wx = kani::any();
    ppu.wy = kani::any();
    ppu.skip_units = kani::any();
    ppu.cgb_mode = CgbMode::Dmg;
    ppu.double_speed = false;
    ppu
}

/// The dot's first unit up to the state machine.
// @assumes dmg-lines-not-cut
// @assumes window-armed-in-mode3
// @assumes glue-memories-through-hooks
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
fn glue_unit_start() {
    let ppu = any_dmg();
    kani::assume(unit_start_from(&ppu));
    let wy = ppu.pace.window.wy_triggered;
    let (ok, after) = unit_start_agrees(ppu, kani::any());
    kani::cover!(
        after.pace.window.wy_triggered != wy,
        "WY matches before the state machine"
    );
    assert!(ok, "the unit changes the loop or a register");
}

/// The state machine's step from the loop in `state`, between two of its
/// dots; `ends`: the line can end in the step (after a pixel, or in the
/// window's start), and so must be seen to.
fn machine_in(state: State, ends: bool) {
    let mut ppu = any_dmg();
    ppu.pace.state = state;
    kani::assume(machine_from(&ppu));
    machine_holds(ppu, ends);
}

fn machine_holds(ppu: Ppu, ends: bool) {
    let (ok, after) = machine_agrees(ppu, kani::any());
    let drawn = matches!(after.pace.state, State::HBlankStart);
    if ends {
        kani::cover!(drawn, "the line drawn");
    }
    kani::cover!(!drawn, "the line goes on");
    kani::cover!(
        matches!(after.pace.state, State::Mode3ObjectAttributes),
        "an object fetched"
    );
    assert!(ok, "the PPU's step is not the loop's");
}

hook_stubs! {
    /// The state machine's step after a pixel.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_pixel() {
        machine_in(State::Mode3Pixel, true);
    }
}

hook_stubs! {
    /// The state machine's step as an object's fetch waits for the tile.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_wait() {
        machine_in(State::Mode3ObjectWait, false);
    }
}

hook_stubs! {
    /// The state machine's step as an object's fetch starts.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_fetch() {
        machine_in(State::Mode3ObjectFetch, false);
    }
}

hook_stubs! {
    /// The state machine's step after an object's attributes are read.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_attributes() {
        machine_in(State::Mode3ObjectAttributes, false);
    }
}

hook_stubs! {
    /// The state machine's step after an object's low byte is read.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_low() {
        machine_in(State::Mode3ObjectLow, false);
    }
}

hook_stubs! {
    /// The state machine's step after an object's high byte is read.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_high() {
        machine_in(State::Mode3ObjectHigh, false);
    }
}

hook_stubs! {
    /// The state machine's step in the window's start.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_window() {
        machine_in(State::Mode3WindowDelay, true);
    }
}

/// The state machine's step in the loop's first dot, WY matched in the
/// frame or not (the window armed or off): split in two to fit Kani's
/// memory.
fn machine_start(wy_triggered: bool) {
    let mut ppu = any_dmg();
    // As `first_dot` takes them, but set: CBMC takes an assumed value for
    // no constant, and would run every state's arm of the state machine,
    // and mode 3's loop from every step.
    ppu.pace.state = State::Mode3Start;
    ppu.pace.wait = 1;
    ppu.pace.window.wx_166_carry = false;
    ppu.pace.window.no_pixel_insertion_glitch = false;
    ppu.pace.window.started_after_line = false;
    ppu.pace.bg.position = pos(-16);
    ppu.pace.bg.insert_blank = false;
    ppu.pace.window.wx_triggered = false;
    ppu.pace.window.being_fetched = false;
    ppu.pace.window.wy_triggered = wy_triggered;
    ppu.d.half_dot = true;
    kani::assume(machine_from(&ppu) & first_dot(&ppu));
    // The first dot draws no line.
    machine_holds(ppu, false);
}

hook_stubs! {
    /// The first dot, the window off.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_start_off() {
        machine_start(false);
    }
}

hook_stubs! {
    /// The first dot, the window armed.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_start_armed() {
        machine_start(true);
    }
}

/// The dot's rest, from what the state machine's step leaves.
// @assumes dmg-lines-not-cut
// @assumes window-armed-in-mode3
// @assumes glue-memories-through-hooks
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
fn glue_unit_rest() {
    let ppu = any_dmg();
    kani::assume(unit_rest_from(&ppu));
    let wy = ppu.pace.window.wy_triggered;
    let (ok, after) = unit_rest_agrees(ppu, kani::any());
    kani::cover!(
        after.pace.window.wy_triggered != wy,
        "WY matches after the state machine"
    );
    assert!(ok, "the dot's rest changes the loop or a register");
}

/// The first unit of the dot once the loop has drawn the line.
// @assumes dmg-lines-not-cut
// @assumes glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_drawn_start() {
    let ppu = any_dmg();
    kani::assume(drawn_from(&ppu));
    kani::cover!(true, "a dot from a drawn line");
    let (ok, _) = drawn_start_agrees(ppu, kani::any());
    assert!(ok, "the state machine does not run");
}

hook_stubs! {
    /// `HBlankStart`'s step, once the loop has drawn the line.
    // @assumes dmg-lines-not-cut
    // @assumes glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_drawn_machine() {
        let mut ppu = any_dmg();
        // Set: CBMC would otherwise run the state machine's other arms.
        ppu.pace.state = State::HBlankStart;
        kani::assume(drawn_machine_from(&ppu));
        kani::cover!(true, "HBlankStart's step");
        let (ok, _) = drawn_machine_agrees(ppu, kani::any());
        assert!(ok, "HBlankStart's step leaves another state");
    }
}

/// The rest of the dot once the loop has drawn the line.
// @assumes dmg-lines-not-cut
// @assumes glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_drawn_rest() {
    let ppu = any_dmg();
    kani::assume(drawn_rest_from(&ppu));
    kani::cover!(true, "the drawn line's dot's rest");
    let (ok, _) = drawn_rest_agrees(ppu, kani::any());
    assert!(ok, "a state machine runs in the dot's rest");
}
