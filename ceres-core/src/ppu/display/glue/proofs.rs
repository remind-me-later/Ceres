//! Kani's check of the glue's claims (`super`): from any DMG's PPU each
//! part's `_from` takes, its `_agrees` holds (`cargo kani -p ceres-core
//! --harness glue_`).
//!
//! The PPU is any DMG's (`any_dmg`), its memories too, OAM and the palettes,
//! and so is VRAM beside it, so each claim holds whatever they hold
//! (`glue-memories-through-hooks`). The frame buffers are left at power-on:
//! a `Frames` gives what it holds to the frontend alone
//! (`vblank-present-frame`). In the state machine's step mode 3's hooks
//! are stubbed (`hook_stubs!`, the stubs in `super::hooks`, which checks
//! that each can leave whatever its hook leaves, `glue-stubs-cover-hooks`):
//! VRAM's bytes are any, read by read, the object's push writes any object
//! FIFO and any `sel_glitch_data`, and a pixel's mixing any object FIFO and
//! LCD column, so the loop's dot must hold whatever they leave there; the
//! object fetch reads OAM as it is. The hooks get mode 3's state as
//! `&Mode3Run`, and not the pace (`mode3-hooks-keep-pace`). The interrupts
//! each part takes are any: the PPU only requests, and so never reads them.
//!
//! Each part keeps the line drawn and OAM, its byte `k` any (`keeps`), of
//! any OAM.

use {
    super::{
        clear_lands,
        dma::DmaSeen,
        dot_done, drawn_from, drawn_machine_agrees, drawn_machine_from, drawn_rest_agrees,
        drawn_rest_from, drawn_start_agrees, first_dot,
        hblank::{hblank_agrees, hblank_from, model_start},
        lcd::{
            first_agrees, first_enters, first_excludes, first_from, lcd_off_agrees, lcd_off_from,
            lcd_on_agrees, lcd_on_from,
        },
        machine_agrees, machine_from, mode3_of,
        scan::{
            ghost_at, ghost_starts, model_reads_oam, scan_at, scan_machine_agrees,
            scan_machine_from, scan_rest_agrees, scan_rest_from, scan_start_agrees,
            scan_start_from, tail_agrees, tail_from,
        },
        start_loop_ready, unit_rest_agrees, unit_rest_from, unit_start_agrees, unit_start_from,
        vblank::{vblank_agrees, vblank_from},
        wy::next_begins,
    },
    crate::{
        CgbMode, Model,
        ppu::{
            Ppu, PpuCore,
            display::{
                State,
                objects::{OamLatches, relation::CeresSide},
                pos,
            },
            rgba_buf::Frames,
        },
    },
};

/// A cover for each state a family's harnesses start from, with `$if`: in a
/// harness of its own that builds the start as they do and takes no step.
/// Beside the step each cover is a call of the solver on the whole step's
/// formula, a third to a half of a harness's time; without it they take
/// seconds together.
macro_rules! cover_states {
    ($if:expr, $state:expr, $($name:ident $what:literal),+ $(,)?) => {
        $(kani::cover!($if & matches!($state, State::$name), $what);)+
    };
}

/// A harness of the state machine's step, with mode 3's hooks stubbed
/// (`super::hooks`, which checks that each stub can leave what its hook
/// leaves): each such harness takes them all, so none is left out of one.
macro_rules! hook_stubs {
    ($(#[$attr:meta])* fn $name:ident() $body:block) => {
        $(#[$attr])*
        #[kani::stub(PpuCore::vram_read, crate::ppu::display::glue::hooks::any_byte)]
        #[kani::stub(PpuCore::overlay_object_row, crate::ppu::display::glue::hooks::any_overlay)]
        #[kani::stub(PpuCore::mixed_pixel, crate::ppu::display::glue::hooks::no_pixel)]
        #[kani::stub(PpuCore::fill_desynced_line, crate::ppu::display::glue::hooks::no_fill)]
        #[kani::stub(PpuCore::read_tile, crate::ppu::display::glue::hooks::any_read)]
        #[kani::stub(
            PpuCore::current_object_line_address,
            crate::ppu::display::glue::hooks::any_address
        )]
        fn $name() $body
    };
}

/// Any DMG-B's PPU in DMG mode at single speed (`in_line`'s, set: CBMC
/// would otherwise run the other models' arms), with any memories: OAM and
/// the palettes, the CGB's among them. VRAM is not the PPU's: each claim
/// that reads it takes any.
pub(super) fn any_dmg() -> Ppu {
    let mut ppu = Ppu::new(Model::DmgB);
    let oam: [u8; 0xA0] = kani::any();
    ppu.oam.bytes_mut().copy_from_slice(&oam);
    *ppu.oam.extra_mut() = kani::any();
    ppu.bcp = kani::any();
    ppu.ocp = kani::any();
    ppu.pace = kani::any();
    ppu.mode3 = kani::any();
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
// @discharges glue-memories-through-hooks
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
fn glue_unit_start() {
    let ppu = any_dmg();
    kani::assume(unit_start_from(&ppu));
    let wy = ppu.d.wy_match.triggered;
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, after) = unit_start_agrees(ppu, kani::any(), kani::any(), dma);
    kani::cover!(
        after.d.wy_match.triggered != wy,
        "WY matches before the state machine"
    );
    assert!(ok, "the unit changes the loop or a register");
}

/// A write that clears LCDC's object bit in an object's fetch aborts it, and
/// leaves the PPU as a dot does.
#[kani::proof]
#[kani::unwind(12)]
fn glue_clear_lands() {
    let mut ppu = any_dmg();
    ppu.pace.state = State::Mode3;
    ppu.pace.wait = 1;
    let early = kani::any();
    let fetching = ppu.mode3.run.fetching_object();
    let (ok, after) = clear_lands(ppu, kani::any(), kani::any(), kani::any(), early);
    kani::cover!(
        fetching & early & super::loop_of(&after).mode3.run.object_fetch_aborted,
        "a fetch under way aborted"
    );
    assert!(ok, "the write leaves the line otherwise");
}

/// The loop in `state`, between two of its dots.
fn between_dots(state: State) -> Ppu {
    let mut ppu = any_dmg();
    // The pace sleeps a dot at a time in mode 3, the loop at `state`.
    ppu.pace.state = State::Mode3;
    ppu.pace.wait = 1;
    ppu.mode3.resume = state;
    kani::assume(machine_from(&ppu));
    ppu
}

/// The state machine's step from the loop in `state`, between two of its
/// dots: the PPU it leaves.
fn machine_in(state: State) -> Ppu {
    machine_holds(between_dots(state))
}

/// The state machine's step, and the PPU it leaves. A cover of that PPU
/// costs a call of the solver on the whole step's formula, so each is in the
/// harnesses it takes the least in, and the others have none: all run the
/// same step with the same stubs, from the states `glue_machine_covers` and
/// `glue_machine_start_covers` show.
fn machine_holds(ppu: Ppu) -> Ppu {
    let (ok, after) = machine_agrees(ppu, &kani::any(), kani::any(), kani::any(), any_seen());
    assert!(ok, "the PPU's step is not the loop's");
    after
}

/// The step drew the line.
const fn drawn(after: &Ppu) -> bool {
    matches!(after.pace.state, State::HBlankStart)
}

/// The states the `machine_in` harnesses start from (`between_dots`).
#[kani::proof]
#[kani::unwind(12)]
fn glue_machine_covers() {
    let ppu = between_dots(kani::any());
    let beside = any_seen().runs;
    cover_states!(beside, ppu.mode3.resume,
        Mode3Pixel "after a pixel, beside an OAM DMA that runs",
        Mode3ObjectWait "an object waits, beside an OAM DMA that runs",
        Mode3ObjectFetch "an object's fetch, beside an OAM DMA that runs",
        Mode3ObjectAttributes "an object's attributes, beside an OAM DMA that runs",
        Mode3ObjectLow "an object's low byte, beside an OAM DMA that runs",
        Mode3ObjectHigh "an object's high byte, beside an OAM DMA that runs",
        Mode3WindowDelay "the window's delay, beside an OAM DMA that runs",
    );
    kani::cover!(
        mode3_of(&ppu).run.object_fetch_aborted,
        "an object's fetch aborted"
    );
}

hook_stubs! {
    /// The state machine's step after a pixel.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_pixel() {
        let after = machine_in(State::Mode3Pixel);
        kani::cover!(drawn(&after), "the line drawn");
    }
}

hook_stubs! {
    /// The state machine's step as an object's fetch waits for the tile.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_wait() {
        let after = machine_in(State::Mode3ObjectWait);
        kani::cover!(!drawn(&after), "the line goes on");
    }
}

hook_stubs! {
    /// The state machine's step as an object's fetch starts.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_fetch() {
        machine_in(State::Mode3ObjectFetch);
    }
}

hook_stubs! {
    /// The state machine's step after an object's attributes are read.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_attributes() {
        machine_in(State::Mode3ObjectAttributes);
    }
}

hook_stubs! {
    /// The state machine's step after an object's low byte is read.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_low() {
        machine_in(State::Mode3ObjectLow);
    }
}

hook_stubs! {
    /// The state machine's step after an object's high byte is read.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_high() {
        machine_in(State::Mode3ObjectHigh);
    }
}

hook_stubs! {
    /// The state machine's step in the window's start.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_window() {
        let after = machine_in(State::Mode3WindowDelay);
        kani::cover!(drawn(&after), "the line drawn");
    }
}

/// The loop's first dot from `state` (the scan's last sleep, or line 0's
/// last lock, `starts_loop`), WY matched in the frame or not (the window
/// armed or off).
fn before_loop(state: State, wy_triggered: bool) -> Ppu {
    let mut ppu = any_dmg();
    // As `first_dot` takes them, but set: CBMC takes an assumed value for
    // no constant, and would run every state's arm of the state machine,
    // and mode 3's loop from every step.
    ppu.pace.state = state;
    ppu.pace.wait = 1;
    ppu.mode3.run.window.wx_166_carry = false;
    ppu.mode3.run.window.no_pixel_insertion_glitch = false;
    ppu.mode3.run.window.started_after_line = false;
    ppu.mode3.run.bg.position = pos(-16);
    ppu.mode3.run.bg.insert_blank = false;
    ppu.mode3.run.window.wx_triggered = false;
    ppu.mode3.run.window.being_fetched = false;
    ppu.d.wy_match.triggered = wy_triggered;
    ppu.d.half_dot = true;
    kani::assume(machine_from(&ppu) & first_dot(&ppu));
    ppu
}

/// The state machine's step in the loop's first dot, split in two by WY's
/// match to fit Kani's memory. The first dot draws no line.
fn machine_start(state: State, wy_triggered: bool) -> Ppu {
    machine_holds(before_loop(state, wy_triggered))
}

/// The states the `machine_start` harnesses start from (`before_loop`).
#[kani::proof]
#[kani::unwind(12)]
fn glue_machine_start_covers() {
    let armed: bool = kani::any();
    let ppu = before_loop(kani::any(), armed);
    let beside = any_seen().runs;
    cover_states!(beside & armed, ppu.pace.state,
        Mode3Start "mode 3's start, the window armed, beside an OAM DMA that runs",
        FirstLineVramLock "line 0's mode 3, the window armed, beside an OAM DMA that runs",
    );
    cover_states!(beside & !armed, ppu.pace.state,
        Mode3Start "mode 3's start, the window off, beside an OAM DMA that runs",
        FirstLineVramLock "line 0's mode 3, the window off, beside an OAM DMA that runs",
    );
}

hook_stubs! {
    /// The first dot, the window off.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_start_off() {
        let after = machine_start(State::Mode3Start, false);
        kani::cover!(
            matches!(after.mode3.resume, State::Mode3ObjectAttributes),
            "an object fetched"
        );
    }
}

hook_stubs! {
    /// The first dot, the window armed.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_start_armed() {
        machine_start(State::Mode3Start, true);
    }
}

hook_stubs! {
    /// Line 0's first dot after the LCD is turned on, from its last lock,
    /// the window off.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_first_line_off() {
        machine_start(State::FirstLineVramLock, false);
    }
}

hook_stubs! {
    /// Line 0's first dot after the LCD is turned on, from its last lock,
    /// the window armed.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    // @discharges mode3-pace-is-the-loops
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_machine_first_line_armed() {
        machine_start(State::FirstLineVramLock, true);
    }
}

/// The dot's rest, from what the state machine's step leaves.
// @assumes dmg-lines-not-cut
// @assumes window-armed-in-mode3
// @discharges glue-memories-through-hooks
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
fn glue_unit_rest() {
    let ppu = any_dmg();
    kani::assume(unit_rest_from(&ppu));
    let wy = ppu.d.wy_match.triggered;
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, after) = unit_rest_agrees(ppu, kani::any(), kani::any(), dma);
    kani::cover!(
        after.d.wy_match.triggered != wy,
        "WY matches after the state machine"
    );
    assert!(ok, "the dot's rest changes the loop or a register");
}

/// The first unit of the dot once the loop has drawn the line.
// @assumes dmg-lines-not-cut
// @discharges glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_drawn_start() {
    let ppu = any_dmg();
    kani::assume(drawn_from(&ppu));
    kani::cover!(true, "a dot from a drawn line");
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, _) = drawn_start_agrees(ppu, kani::any(), kani::any(), dma);
    assert!(ok, "the state machine does not run");
}

hook_stubs! {
    /// `HBlankStart`'s step, once the loop has drawn the line.
    // @assumes dmg-lines-not-cut
    // @discharges glue-memories-through-hooks
    // @assumes glue-stubs-cover-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_drawn_machine() {
        let mut ppu = any_dmg();
        // Set: CBMC would otherwise run the state machine's other arms.
        ppu.pace.state = State::HBlankStart;
        kani::assume(drawn_machine_from(&ppu));
        kani::cover!(true, "HBlankStart's step");
        let dma = any_seen();
        kani::cover!(dma.runs, "beside an OAM DMA that runs");
        let (ok, _) = drawn_machine_agrees(ppu, &kani::any(), kani::any(), kani::any(), dma);
        assert!(ok, "HBlankStart's step leaves another state");
    }
}

/// The rest of the dot once the loop has drawn the line.
// @assumes dmg-lines-not-cut
// @discharges glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_drawn_rest() {
    let ppu = any_dmg();
    kani::assume(drawn_rest_from(&ppu));
    kani::cover!(true, "the drawn line's dot's rest");
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, _) = drawn_rest_agrees(ppu, kani::any(), kani::any(), dma);
    assert!(ok, "a state machine runs in the dot's rest");
}

/// Any model of the scan (`objects::relation::CeresSide`).
fn any_model() -> CeresSide {
    let mut first = [None; 10];
    for entry in &mut first {
        *entry = kani::any::<bool>().then(kani::any);
    }
    CeresSide {
        latches: OamLatches {
            y: kani::any(),
            x: kani::any(),
        },
        read: kani::any(),
        first,
        found: kani::any(),
    }
}

/// Any count of sprites found on a line.
fn any_count() -> usize {
    let n: usize = kani::any();
    kani::assume(n <= 10);
    n
}

/// The first unit of a dot of the scan, `n` sprites found.
fn scan_start_with(n: usize) {
    let mut ppu = any_dmg();
    let mut model = any_model();
    // Set: the search's loops run to it.
    ppu.mode3.run.objs.count = n;
    model.found = n;
    let h: i32 = kani::any();
    kani::assume(scan_start_from(&ppu, &model, h));
    kani::cover!(h & 3 == 1, "a dot that reads");
    kani::cover!(h & 3 == 3, "a dot that waits");
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let gx: [u8; 40] = kani::any();
    kani::cover!(ghost_at(&ppu, &model, &gx), "the ghost of the latched X");
    let (ok, _) = scan_start_agrees(ppu, &model, h, kani::any(), kani::any(), dma, &gx);
    assert!(ok, "the state machine does not run");
}

/// A read or a wait of the scan before the state machine's step, `n` sprites
/// found: the PPU, the model and the half dot.
fn before_scan_step(n: usize) -> (Ppu, CeresSide, i32) {
    let mut ppu = any_dmg();
    // Set: CBMC would otherwise run the state machine's other arms, and
    // the search's loops run to the count.
    ppu.pace.state = State::OamScanObject;
    ppu.mode3.run.objs.count = n;
    let mut model = any_model();
    model.found = n;
    let h: i32 = kani::any();
    kani::assume(scan_machine_from(&ppu, &model, h));
    (ppu, model, h)
}

/// The state machine's step in a dot of the scan, `n` sprites found.
fn scan_machine_with(n: usize) {
    let (ppu, model, h) = before_scan_step(n);
    let (ok, ..) = scan_machine_agrees(
        ppu,
        &kani::any(),
        model,
        h,
        kani::any(),
        kani::any(),
        any_seen(),
        kani::any(),
    );
    assert!(ok, "the search's step is not the model's");
}

/// The states `glue_scan_machine` starts from (`before_scan_step`).
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_machine_covers() {
    let n = any_count();
    let (ppu, model, h) = before_scan_step(n);
    let reads = h & 3 == 1;
    let hidden = any_seen().runs;
    let gx: [u8; 40] = kani::any();
    kani::cover!(reads & (n == 9), "a read with room for one more");
    kani::cover!(reads & hidden, "a read an OAM DMA hides");
    kani::cover!(
        ghost_at(&ppu, &model, &gx) & reads & hidden & (n == 9),
        "a read an OAM DMA hides, the ghost held, room for one more"
    );
}

/// The rest of a dot of the scan, `n` sprites found.
fn scan_rest_with(n: usize) {
    let mut ppu = any_dmg();
    let mut model = any_model();
    ppu.mode3.run.objs.count = n;
    model.found = n;
    let h: i32 = kani::any();
    kani::assume(scan_rest_from(&ppu, &model, h));
    kani::cover!(true, "a dot's rest");
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let gx: [u8; 40] = kani::any();
    kani::cover!(ghost_at(&ppu, &model, &gx), "the ghost of the latched X");
    let (ok, _) = scan_rest_agrees(ppu, &model, h, kani::any(), kani::any(), dma, &gx);
    assert!(
        ok,
        "a state machine runs in the dot's rest, or it leaves another state"
    );
}

/// The first unit of a dot of the scan.
// @discharges glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_start() {
    scan_start_with(any_count());
}

/// What ceres's model reads at a read dot of the scan (`scan::model_reads_oam`):
/// OAM's Y of the search's sprite, as it was at the dot's start.
// @discharges glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_model_reads() {
    let mut ppu = any_dmg();
    let mut model = any_model();
    let n = any_count();
    ppu.mode3.run.objs.count = n;
    model.found = n;
    let h: i32 = kani::any();
    kani::cover!(scan_at(&ppu, &model, h) & (h % 4 == 1), "a dot that reads");
    kani::cover!(
        scan_at(&ppu, &model, h) & (h == 153),
        "the scan's last read"
    );
    let dma = any_seen();
    kani::cover!(
        scan_at(&ppu, &model, h) & (h % 4 == 1) & dma.runs,
        "a read beside an OAM DMA that runs"
    );
    assert!(model_reads_oam(ppu, &model, h, kani::any(), dma));
}

/// The ghost of the latched X at the scan's first dot (`scan::ghost_starts`).
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_ghost_starts() {
    let mut ppu = any_dmg();
    // Set: the search's loops run to it.
    ppu.mode3.run.objs.count = any_count();
    kani::cover!(
        scan_at(&ppu, &model_start(&ppu), -3),
        "the scan's first dot"
    );
    assert!(ghost_starts(&ppu));
}

/// At mode 3's first dot ceres's loop is ready to start
/// (`glue::start_loop_ready`), after the scan or on line 0.
#[kani::proof]
#[kani::unwind(12)]
fn glue_start_loop_ready() {
    let ppu = any_dmg();
    let starts = dot_done(&ppu) & first_dot(&ppu);
    kani::cover!(
        starts & matches!(ppu.pace.state, State::Mode3Start) & (ppu.mode3.run.objs.count == 10),
        "after the scan, a full line"
    );
    kani::cover!(
        starts & matches!(ppu.pace.state, State::FirstLineVramLock),
        "on line 0 after the LCD is turned on"
    );
    assert!(start_loop_ready(&ppu));
}

/// What the scan's step must not reach: mode 3's loop and end, HBlank,
/// VBlank, line 153 and the first line (`proofs`' stubs, and `no_hblank`);
/// reaching one fails the harness. Their code drops out of the program,
/// which CBMC would otherwise unroll in the state machine's loop.
fn no_hblank(_: &mut Ppu, _: State) -> Option<State> {
    panic!("HBlank in the scan")
}

macro_rules! scan_stubs {
    ($(#[$attr:meta])* fn $name:ident() $body:block) => {
        $(#[$attr])*
        #[kani::stub(crate::ppu::display::mode3::dot, crate::ppu::display::proofs::no_loop)]
        #[kani::stub(Ppu::mode3_done, crate::ppu::display::proofs::no_mode3_end)]
        #[kani::stub(Ppu::hblank, no_hblank)]
        #[kani::stub(Ppu::vblank, crate::ppu::display::proofs::no_vblank)]
        #[kani::stub(Ppu::line_153, crate::ppu::display::proofs::no_other_line)]
        #[kani::stub(Ppu::first_line, crate::ppu::display::proofs::no_other_line)]
        fn $name() $body
    };
}

scan_stubs! {
    /// The state machine's step in a dot of the scan.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_machine() {
        scan_machine_with(any_count());
    }
}

/// The rest of a dot of the scan.
// @discharges glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_rest() {
    scan_rest_with(any_count());
}

/// The scan's end at `h`, the search's state there set (CBMC would otherwise
/// run the state machine's other arms).
fn before_tail(h: i32, state: State) -> (Ppu, CeresSide) {
    let mut ppu = any_dmg();
    ppu.pace.state = state;
    let mut model = any_model();
    let n = any_count();
    ppu.mode3.run.objs.count = n;
    model.found = n;
    kani::assume(tail_from(&ppu, &model, h));
    (ppu, model)
}

/// A dot of the scan's end from `h`.
fn tail_with(h: i32, state: State) {
    let (ppu, model) = before_tail(h, state);
    let (ok, ..) = tail_agrees(
        ppu,
        &kani::any(),
        model,
        h,
        kani::any(),
        kani::any(),
        any_seen(),
        kani::any(),
    );
    assert!(
        ok,
        "the scan's end is not the model's, or misses mode 3's start"
    );
}

/// The states the `tail_with` harnesses start from (`before_tail`).
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_tail_covers() {
    let h: i32 = kani::any();
    let (ppu, model) = before_tail(h, kani::any());
    let gx: [u8; 40] = kani::any();
    let held = any_seen().runs & ghost_at(&ppu, &model, &gx);
    let state = ppu.pace.state;
    cover_states!(held & (h == 153), state,
        OamScanObject "the scan's last read, the ghost held, beside an OAM DMA that runs",
    );
    cover_states!(held & (h == 155), state,
        Mode3PalettesLock "the scan's end at 155, the ghost held, beside an OAM DMA that runs",
    );
    cover_states!(held & (h == 157), state,
        Mode3PalettesLock "the scan's end at 157, the ghost held, beside an OAM DMA that runs",
    );
    cover_states!(held & (h == 159), state,
        Mode3PalettesLock "the scan's end at 159, the ghost held, beside an OAM DMA that runs",
    );
    cover_states!(held & (h == 161), state,
        Mode3Start "the scan's end at 161, the ghost held, beside an OAM DMA that runs",
    );
}

scan_stubs! {
    /// The scan's last read.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_153() {
        tail_with(153, State::OamScanObject);
    }
}

scan_stubs! {
    /// The scan's end, sleeping into `Mode3PalettesLock`.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_155() {
        tail_with(155, State::Mode3PalettesLock);
    }
}

scan_stubs! {
    /// The scan's end, sleeping into `Mode3PalettesLock`.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_157() {
        tail_with(157, State::Mode3PalettesLock);
    }
}

scan_stubs! {
    /// `Mode3PalettesLock`'s step.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_159() {
        tail_with(159, State::Mode3PalettesLock);
    }
}

scan_stubs! {
    /// The last dot before mode 3's start.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_161() {
        tail_with(161, State::Mode3Start);
    }
}

/// A line cut off between mode 3 and the scan (`Mode3Abort`,
/// `LongLineEnd`), which these dots must not reach: its fill of the line's
/// rest, a loop over the pixels, which CBMC would otherwise unroll.
fn no_desync(_: &mut PpuCore) {
    panic!("the line cut off between mode 3 and the scan")
}

/// What the dots from mode 3's end to the scan must not reach: mode 3's
/// loop and end, VBlank, line 153, the first line (`proofs`' stubs) and a
/// cut line (`no_desync`);
/// reaching one fails the harness.
macro_rules! hblank_stubs {
    ($(#[$attr:meta])* fn $name:ident() $body:block) => {
        $(#[$attr])*
        #[kani::stub(PpuCore::fill_desynced_line, no_desync)]
        #[kani::stub(crate::ppu::display::mode3::dot, crate::ppu::display::proofs::no_loop)]
        #[kani::stub(Ppu::mode3_done, crate::ppu::display::proofs::no_mode3_end)]
        #[kani::stub(Ppu::vblank, crate::ppu::display::proofs::no_vblank)]
        #[kani::stub(Ppu::line_153, crate::ppu::display::proofs::no_other_line)]
        #[kani::stub(Ppu::first_line, crate::ppu::display::proofs::no_other_line)]
        fn $name() $body
    };
}

/// Between mode 3's end and the scan's first read, the state machine in
/// `state`.
fn before_hblank(state: State) -> Ppu {
    let mut ppu = any_dmg();
    // Set: CBMC would otherwise run the state machine's other arms.
    ppu.pace.state = state;
    kani::assume(hblank_from(&ppu));
    ppu
}

/// A dot from mode 3's end to the scan's first read.
fn hblank_in(state: State) {
    let (ok, _) = hblank_agrees(
        before_hblank(state),
        &kani::any(),
        kani::any(),
        kani::any(),
        any_seen(),
    );
    assert!(ok, "the dot leaves another state");
}

/// The states the `hblank_in` harnesses start from (`before_hblank`).
#[kani::proof]
#[kani::unwind(12)]
fn glue_hblank_covers() {
    let ppu = before_hblank(kani::any());
    cover_states!(any_seen().runs, ppu.pace.state,
        HBlankHdma "HBlank's start, beside an OAM DMA that runs",
        HBlankPalettesUnlock "HBlank's rest, beside an OAM DMA that runs",
        LineEnd "the line's end, beside an OAM DMA that runs",
        NextLine "the next line, beside an OAM DMA that runs",
        LineOamWriteLock "the next line's OAM lock, beside an OAM DMA that runs",
        LineLy "the next line's LY, beside an OAM DMA that runs",
        OamScanStart "the scan's start, beside an OAM DMA that runs",
        OamScanObject "the scan's first wait, beside an OAM DMA that runs",
    );
}

hblank_stubs! {
    /// `HBlankHdma`'s sleep and step.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_hdma() {
        hblank_in(State::HBlankHdma);
    }
}

hblank_stubs! {
    /// `HBlankPalettesUnlock`'s sleep and step, to the line's end.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_unlock() {
        hblank_in(State::HBlankPalettesUnlock);
    }
}

hblank_stubs! {
    /// The sleep to the line's end, and `LineEnd`'s step.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_line_end() {
        hblank_in(State::LineEnd);
    }
}

hblank_stubs! {
    /// `NextLine`'s step, the next line's start.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_next_line() {
        hblank_in(State::NextLine);
    }
}

hblank_stubs! {
    /// `LineOamWriteLock`'s step.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_oam_lock() {
        hblank_in(State::LineOamWriteLock);
    }
}

hblank_stubs! {
    /// `LineLy`'s step.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_ly() {
        hblank_in(State::LineLy);
    }
}

hblank_stubs! {
    /// `OamScanStart`'s step, the search's start.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_scan_start() {
        hblank_in(State::OamScanStart);
    }
}

hblank_stubs! {
    /// The search's first wait, to its first read.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_lead() {
        hblank_in(State::OamScanObject);
    }
}

/// The frame's presentation, left out of VBlank's dots: it swaps and clears
/// the frame buffers alone, as its type has it, and CBMC would otherwise
/// clear one symbolically (`vblank-present-frame`).
fn no_present(_: &mut Frames) {}

/// The frame buffers' one read-back, for the frontend, which no dot and no
/// claim makes: stubbed to fail, so that a harness that reached it would
/// fail, and what the frame buffers hold can reach nothing it checks.
fn no_pixel_data(_: &Frames) -> &[u8] {
    panic!("the frame buffers are read back")
}

/// What the dots from the last visible line's end to line 0's start must
/// not reach: mode 3's loop and end, the first line, a cut line, as the
/// HBlank glue's (`hblank_stubs`); VBlank's and line 153's states run, the
/// frame's presentation left out (`no_present`).
macro_rules! vblank_stubs {
    ($(#[$attr:meta])* fn $name:ident() $body:block) => {
        $(#[$attr])*
        #[kani::stub(PpuCore::fill_desynced_line, no_desync)]
        #[kani::stub(Frames::present, no_present)]
        #[kani::stub(Frames::pixel_data, no_pixel_data)]
        #[kani::stub(crate::ppu::display::mode3::dot, crate::ppu::display::proofs::no_loop)]
        #[kani::stub(Ppu::mode3_done, crate::ppu::display::proofs::no_mode3_end)]
        #[kani::stub(Ppu::first_line, crate::ppu::display::proofs::no_other_line)]
        fn $name() $body
    };
}

/// Any OAM DMA, as the PPU sees it.
fn any_seen() -> DmaSeen {
    DmaSeen {
        phase: kani::any(),
        runs: kani::any(),
        byte: kani::any(),
        phase_next: kani::any(),
        runs_next: kani::any(),
        byte_next: kani::any(),
        chunk_left: kani::any(),
        src: kani::any(),
        modulo: kani::any(),
    }
}

/// Between the last visible line's end and line 0's start, the state
/// machine in `state`.
fn before_vblank(state: State) -> Ppu {
    let mut ppu = any_dmg();
    // Set: CBMC would otherwise run the state machine's other arms.
    ppu.pace.state = state;
    kani::assume(vblank_from(&ppu));
    ppu
}

/// A dot from the last visible line's end to line 0's start.
fn vblank_in(state: State) {
    let (ok, _) = vblank_agrees(
        before_vblank(state),
        &kani::any(),
        kani::any(),
        kani::any(),
        any_seen(),
    );
    assert!(ok, "the dot leaves another state");
}

/// The states the `vblank_in` harnesses start from (`before_vblank`).
#[kani::proof]
#[kani::unwind(12)]
fn glue_vblank_covers() {
    let ppu = before_vblank(kani::any());
    cover_states!(any_seen().runs, ppu.pace.state,
        HBlankHdma "line 143's HBlank, beside an OAM DMA that runs",
        HBlankPalettesUnlock "line 143's rest, beside an OAM DMA that runs",
        LineEnd "line 143's end, beside an OAM DMA that runs",
        NextLine "VBlank's start, beside an OAM DMA that runs",
        VBlankLy "a VBlank line's LY, beside an OAM DMA that runs",
        VBlankLyCompare "a VBlank line's compare, beside an OAM DMA that runs",
        VBlankLineRest "a VBlank line's rest, beside an OAM DMA that runs",
        VBlankLineEnd "a VBlank line's end, beside an OAM DMA that runs",
        Line153Ly "line 153's LY, beside an OAM DMA that runs",
        Line153LyZero "line 153's LY at 0, beside an OAM DMA that runs",
        Line153Compare "line 153's compare, beside an OAM DMA that runs",
        Line153CompareZero "line 153's compare with 0, beside an OAM DMA that runs",
        Line153LycGlitch "line 153's glitch, beside an OAM DMA that runs",
        FrameEnd "the frame's end, beside an OAM DMA that runs",
    );
}

vblank_stubs! {
    /// Line 143's `HBlankHdma`.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_hdma() {
        vblank_in(State::HBlankHdma);
    }
}

vblank_stubs! {
    /// Line 143's `HBlankPalettesUnlock`, to the line's end.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_unlock() {
        vblank_in(State::HBlankPalettesUnlock);
    }
}

vblank_stubs! {
    /// Line 143's `LineEnd`.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_line_end() {
        vblank_in(State::LineEnd);
    }
}

vblank_stubs! {
    /// Line 143's `NextLine`, into VBlank.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_next_line() {
        vblank_in(State::NextLine);
    }
}

vblank_stubs! {
    /// VBlank's `VBlankLy`.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_ly() {
        vblank_in(State::VBlankLy);
    }
}

vblank_stubs! {
    /// VBlank's `VBlankLyCompare`.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_ly_compare() {
        vblank_in(State::VBlankLyCompare);
    }
}

vblank_stubs! {
    /// VBlank's `VBlankLineRest`, the line's rest.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_line_rest() {
        vblank_in(State::VBlankLineRest);
    }
}

vblank_stubs! {
    /// VBlank's `VBlankLineEnd`, into the next line.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_line_step() {
        vblank_in(State::VBlankLineEnd);
    }
}

vblank_stubs! {
    /// Line 153's `Line153Ly`.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_ly() {
        vblank_in(State::Line153Ly);
    }
}

vblank_stubs! {
    /// Line 153's `Line153LyZero`.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_ly_zero() {
        vblank_in(State::Line153LyZero);
    }
}

vblank_stubs! {
    /// Line 153's `Line153Compare`.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_compare() {
        vblank_in(State::Line153Compare);
    }
}

vblank_stubs! {
    /// Line 153's `Line153CompareZero`.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_compare_zero() {
        vblank_in(State::Line153CompareZero);
    }
}

vblank_stubs! {
    /// Line 153's `Line153LycGlitch`, the line's rest.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_glitch() {
        vblank_in(State::Line153LycGlitch);
    }
}

vblank_stubs! {
    /// `FrameEnd`, into line 0's start.
    // @discharges glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_frame_end() {
        vblank_in(State::FrameEnd);
    }
}

/// The frame buffer's clear, left out of the LCD's turning off: it writes
/// the frame buffers alone, as its type has it, and CBMC would otherwise
/// clear one symbolically (`lcd-off-clears-frame`).
fn no_clear(_: &mut Frames) {}

/// The LCD turned off (`lcd::lcd_off_agrees`): from any DMG-B's PPU in DMG
/// mode at single speed with the LCD on, and any OAM, the CPU's LCDC write
/// clearing bit 7 leaves it off, at `LcdOn`, OAM as it was.
// @assumes mapping-lcd-switch-dot
// @assumes lcd-off-clears-frame
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(Frames::clear_presented, no_clear)]
#[kani::stub(Frames::pixel_data, no_pixel_data)]
fn glue_lcd_off() {
    let ppu = any_dmg();
    kani::assume(lcd_off_from(&ppu));
    kani::cover!(true, "the LCD turned off");
    let (ok, _) = lcd_off_agrees(ppu, kani::any(), kani::any());
    assert!(ok, "the write leaves the PPU on");
}

/// WY's match between M-cycles (`wy::next_begins`): what one leaves, the next
/// starts from, on any line.
#[kani::proof]
#[kani::unwind(12)]
fn glue_wy_next_begins() {
    let ppu = any_dmg();
    kani::cover!(ppu.d.wy_match.triggered, "a match in the frame");
    assert!(
        next_begins(&ppu, kani::any(), kani::any(), kani::any()),
        "the next M-cycle begins with another match"
    );
}

/// What line 0's dots after the LCD is turned on must not reach, short of
/// mode 3's loop: the loop and its end, a cut line's fill, the frame's
/// presentation; line 0's own states run (`first_line`).
macro_rules! first_stubs {
    ($(#[$attr:meta])* fn $name:ident() $body:block) => {
        $(#[$attr])*
        #[kani::stub(PpuCore::fill_desynced_line, no_desync)]
        #[kani::stub(Frames::present, no_present)]
        #[kani::stub(Frames::pixel_data, no_pixel_data)]
        #[kani::stub(crate::ppu::display::mode3::dot, crate::ppu::display::proofs::no_loop)]
        #[kani::stub(Ppu::mode3_done, crate::ppu::display::proofs::no_mode3_end)]
        #[kani::stub(Frames::clear_presented, no_clear)]
        fn $name() $body
    };
}

/// Line 0 after the LCD is turned on, short of mode 3's loop, the state
/// machine in `state`.
fn before_first(state: State) -> Ppu {
    let mut ppu = any_dmg();
    // Set: CBMC would otherwise run the state machine's other arms.
    ppu.pace.state = state;
    kani::assume(first_from(&ppu));
    ppu
}

/// A dot of line 0 after the LCD is turned on, short of mode 3's loop.
fn first_in(state: State) {
    let (ok, _) = first_agrees(before_first(state), &kani::any(), kani::any(), kani::any());
    assert!(ok, "the dot leaves another state");
}

/// The states the `first_in` harnesses start from (`before_first`).
#[kani::proof]
#[kani::unwind(12)]
fn glue_first_covers() {
    let ppu = before_first(kani::any());
    cover_states!(true, ppu.pace.state,
        FirstLine "line 0's first dot",
        FirstLineOamLock "line 0's OAM lock",
        FirstLineMode3 "line 0's mode 3 bits",
        FirstLinePalettesLock "line 0's palettes' lock",
        FirstLineVramLock "line 0's VRAM lock",
    );
}

first_stubs! {
    /// The LCD turned on (`lcd::lcd_on_agrees`): from the LCD off, the
    /// CPU's LCDC write setting bit 7 and the dot after it leave line 0's
    /// first dot's start.
    // @discharges glue-memories-through-hooks
    // @assumes lcd-off-clears-frame
    // @assumes mapping-lcd-switch-dot
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_lcd_on() {
        let ppu = any_dmg();
        kani::assume(lcd_on_from(&ppu));
        kani::cover!(true, "the LCD turned on");
        let (ok, _) = lcd_on_agrees(ppu, &kani::any(), kani::any(), kani::any());
        assert!(ok, "the write leaves another state");
    }
}

first_stubs! {
    /// Line 0's `FirstLine`.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_line() {
        first_in(State::FirstLine);
    }
}

first_stubs! {
    /// Line 0's `FirstLineOamLock`.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_oam_lock() {
        first_in(State::FirstLineOamLock);
    }
}

first_stubs! {
    /// Line 0's `FirstLineMode3`.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_mode3() {
        first_in(State::FirstLineMode3);
    }
}

first_stubs! {
    /// Line 0's `FirstLinePalettesLock`.
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_palettes_lock() {
        first_in(State::FirstLinePalettesLock);
    }
}

first_stubs! {
    /// Line 0's `FirstLineVramLock`, short of its run (mode 3's loop).
    // @discharges glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_vram_lock() {
        first_in(State::FirstLineVramLock);
    }
}

/// Line 0's dots before mode 3's loop are no other phase's
/// (`lcd::first_excludes`): no PPU is at both.
#[kani::proof]
#[kani::unwind(12)]
fn glue_first_excludes() {
    let ppu = any_dmg();
    kani::cover!(first_from(&ppu), "a dot of line 0");
    assert!(first_excludes(&ppu));
}

/// Line 0's mode 3 loop's first dot (`lcd::first_enters`): from its last
/// lock, the mode 3 glue's first dot's start.
#[kani::proof]
#[kani::unwind(12)]
fn glue_first_enters() {
    let mut ppu = any_dmg();
    // As line 0's dot 84 has them, set: CBMC would otherwise run every
    // state's arm.
    ppu.pace.state = State::FirstLineVramLock;
    ppu.pace.wait = 1;
    kani::cover!(super::lcd::first_at(&ppu), "line 0's dot 84");
    assert!(first_enters(&ppu), "line 0's loop starts elsewhere");
}
