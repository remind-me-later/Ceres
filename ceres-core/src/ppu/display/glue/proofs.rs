//! Kani's check of the glue's claims (`super`): from any DMG's PPU each
//! part's `_from` takes, its `_agrees` holds (`cargo kani -p ceres-core
//! --harness glue_`).
//!
//! The PPU is any (`any_dmg`) but its memories, VRAM, OAM and the palettes,
//! which are a DMG's at power-on: only mode 3's hooks read them
//! (`glue-memories-through-hooks`), and those are stubbed in the state
//! machine's step. The frame buffers need no such argument: a `Frames`
//! gives what it holds to the frontend alone (`vblank-present-frame`). The stubs leave whatever the hooks could
//! (`glue-stubs-cover-hooks`): VRAM's bytes are any, read by read, and the
//! object's push writes any object FIFO and any `sel_glitch_data`, so the
//! loop's dot must hold whatever the push leaves there. The hooks' work
//! on the core alone (a pixel's mixing, the fill of the line's rest as
//! `mode3_done` ends it) is left out of the state machine's step: the
//! hooks get the pace as `&Pace` (`mode3-hooks-keep-pace`), and that work
//! writes neither the fetcher nor the registers. The interrupts each part takes
//! are any: the PPU only requests, and so never reads them.
//!
//! Each part keeps the line drawn and OAM, its byte `k` any (`keeps`): mode
//! 3's harnesses check that of the OAM at power-on, the scan's and HBlank's
//! (`any_scan_dmg`) of any. No code a dot runs writes OAM (the OAM DMA, the
//! CPU's OAM bug and the debugger do), so the claim is of any OAM
//! (`glue-memories-through-hooks`).

use {
    super::{
        dma::DmaSeen,
        drawn_from, drawn_machine_agrees, drawn_machine_from, drawn_rest_agrees, drawn_rest_from,
        drawn_start_agrees, first_dot,
        hblank::{hblank_agrees, hblank_at, hblank_from, model_start},
        lcd::{
            first_agrees, first_at, first_enters, first_excludes, first_from, lcd_off_agrees,
            lcd_off_from, lcd_on_agrees, lcd_on_from, off_at,
        },
        machine_agrees, machine_from,
        oam::{read_keeps, write_keeps},
        scan::{
            ghost_at, ghost_starts, model_reads_oam, scan_at, scan_machine_agrees,
            scan_machine_from, scan_rest_agrees, scan_rest_from, scan_start_agrees,
            scan_start_from, tail_agrees, tail_from,
        },
        unit_rest_agrees, unit_rest_from, unit_start_agrees, unit_start_from,
        vblank::{vblank_agrees, vblank_at, vblank_from},
    },
    crate::{
        CgbMode, Model,
        ppu::{
            Ppu, PpuCore,
            display::{
                Pace, State,
                background::Popped,
                fifo::{Item, PixelOut},
                objects::{OamLatches, relation::CeresSide},
                pos,
            },
            rgba_buf::Frames,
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

/// A byte of OAM as the sprite fetch reads it: any, the same at each read of
/// an address in a dot (`latches_follow` reads it again). A sprite's tile and
/// its attributes are any two (registers no dot of the PPU writes), told
/// apart by sprite.
fn any_oam_byte(core: &PpuCore, addr: u16) -> u8 {
    let salt = if addr & 1 == 0 { core.obp0 } else { core.obp1 };
    salt.wrapping_add(addr.to_le_bytes()[0] >> 2)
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
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, after) = unit_start_agrees(ppu, kani::any(), kani::any(), dma);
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
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, after) = machine_agrees(ppu, kani::any(), kani::any(), dma);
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

/// The state machine's step in the loop's first dot from `state` (the
/// scan's last sleep, or line 0's last lock, `starts_loop`), WY matched in
/// the frame or not (the window armed or off): split in two to fit Kani's
/// memory.
fn machine_start(state: State, wy_triggered: bool) {
    let mut ppu = any_dmg();
    // As `first_dot` takes them, but set: CBMC takes an assumed value for
    // no constant, and would run every state's arm of the state machine,
    // and mode 3's loop from every step.
    ppu.pace.state = state;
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
        machine_start(State::Mode3Start, false);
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
        machine_start(State::Mode3Start, true);
    }
}

hook_stubs! {
    /// Line 0's first dot after the LCD is turned on, from its last lock,
    /// the window off.
    // @assumes dmg-lines-not-cut
    // @assumes mode3-hooks-keep-pace
    // @assumes glue-memories-through-hooks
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
    // @assumes glue-memories-through-hooks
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
// @assumes glue-memories-through-hooks
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
fn glue_unit_rest() {
    let ppu = any_dmg();
    kani::assume(unit_rest_from(&ppu));
    let wy = ppu.pace.window.wy_triggered;
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, after) = unit_rest_agrees(ppu, kani::any(), kani::any(), dma);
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
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, _) = drawn_start_agrees(ppu, kani::any(), kani::any(), dma);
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
        let dma = any_seen();
        kani::cover!(dma.runs, "beside an OAM DMA that runs");
        let (ok, _) = drawn_machine_agrees(ppu, kani::any(), kani::any(), dma);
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
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, _) = drawn_rest_agrees(ppu, kani::any(), kani::any(), dma);
    assert!(ok, "a state machine runs in the dot's rest");
}

/// Any DMG's PPU (`any_dmg`) with any OAM: the scan's search reads it.
fn any_scan_dmg() -> Ppu {
    let mut ppu = any_dmg();
    let oam: [u8; 0xA0] = kani::any();
    ppu.oam.bytes_mut().copy_from_slice(&oam);
    ppu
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
    let mut ppu = any_scan_dmg();
    let mut model = any_model();
    // Set: the search's loops run to it.
    ppu.pace.objs.count = n;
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

/// The state machine's step in a dot of the scan, `n` sprites found.
fn scan_machine_with(n: usize) {
    let mut ppu = any_scan_dmg();
    // Set: CBMC would otherwise run the state machine's other arms, and
    // the search's loops run to the count.
    ppu.pace.state = State::OamScanObject;
    ppu.pace.objs.count = n;
    let mut model = any_model();
    model.found = n;
    let h: i32 = kani::any();
    kani::assume(scan_machine_from(&ppu, &model, h));
    kani::cover!(
        (h & 3 == 1) & (ppu.pace.objs.count == 9),
        "a read with room for one more"
    );
    let dma = any_seen();
    kani::cover!(dma.runs & (h & 3 == 1), "a read an OAM DMA hides");
    let gx: [u8; 40] = kani::any();
    kani::cover!(
        ghost_at(&ppu, &model, &gx) & dma.runs & (h & 3 == 1) & (n == 9),
        "a read an OAM DMA hides, the ghost held, room for one more"
    );
    let (ok, ..) = scan_machine_agrees(ppu, model, h, kani::any(), kani::any(), dma, gx);
    assert!(ok, "the search's step is not the model's");
}

/// The rest of a dot of the scan, `n` sprites found.
fn scan_rest_with(n: usize) {
    let mut ppu = any_scan_dmg();
    let mut model = any_model();
    ppu.pace.objs.count = n;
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
// @assumes glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_start() {
    scan_start_with(any_count());
}

/// What ceres's model reads at a read dot of the scan (`scan::model_reads_oam`):
/// OAM's Y of the search's sprite, as it was at the dot's start.
// @assumes glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_model_reads() {
    let mut ppu = any_scan_dmg();
    let mut model = any_model();
    let n = any_count();
    ppu.pace.objs.count = n;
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
    let mut ppu = any_scan_dmg();
    // Set: the search's loops run to it.
    ppu.pace.objs.count = any_count();
    kani::cover!(
        scan_at(&ppu, &model_start(&ppu), -3),
        "the scan's first dot"
    );
    assert!(ghost_starts(&ppu));
}

/// A CPU write to OAM keeps what the glue takes of the PPU where writes
/// get through (`oam::write_keeps`), any write, the lock on or off.
// @assumes glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_oam_write_keeps() {
    let ppu = any_dmg();
    let addr: u16 = kani::any();
    kani::cover!(
        hblank_at(&ppu) & !ppu.d.cpu.oam_write_blocked & (addr >= 0xFE00) & (addr < 0xFEA0),
        "a write in HBlank"
    );
    kani::cover!(vblank_at(&ppu), "a write in VBlank");
    kani::cover!(off_at(&ppu), "a write with the LCD off");
    kani::cover!(first_at(&ppu), "a write on line 0");
    assert!(write_keeps(ppu, addr, kani::any()));
}

/// A CPU read of OAM that gets through keeps what the glue takes of the PPU
/// there (`oam::read_keeps`).
// @assumes glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_oam_read_keeps() {
    let ppu = any_dmg();
    let addr: u16 = kani::any();
    kani::cover!(
        hblank_at(&ppu) & (addr >= 0xFE00) & (addr < 0xFEA0),
        "a read in HBlank"
    );
    kani::cover!(vblank_at(&ppu), "a read in VBlank");
    kani::cover!(off_at(&ppu), "a read with the LCD off");
    kani::cover!(first_at(&ppu), "a read on line 0");
    assert!(read_keeps(ppu, addr));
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
        #[kani::stub(crate::ppu::display::mode3::mode3, crate::ppu::display::proofs::no_loop)]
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
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_machine() {
        scan_machine_with(any_count());
    }
}

/// The rest of a dot of the scan.
// @assumes glue-memories-through-hooks
#[kani::proof]
#[kani::unwind(12)]
fn glue_scan_rest() {
    scan_rest_with(any_count());
}

/// A dot of the scan's end from `h`, the search's state there set (CBMC
/// would otherwise run the state machine's other arms).
fn tail_with(h: i32, state: State) {
    let mut ppu = any_scan_dmg();
    ppu.pace.state = state;
    let mut model = any_model();
    let n = any_count();
    ppu.pace.objs.count = n;
    model.found = n;
    kani::assume(tail_from(&ppu, &model, h));
    kani::cover!(true, "a dot of the scan's end");
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let gx: [u8; 40] = kani::any();
    kani::cover!(ghost_at(&ppu, &model, &gx), "the ghost of the latched X");
    let (ok, ..) = tail_agrees(ppu, model, h, kani::any(), kani::any(), dma, gx);
    assert!(
        ok,
        "the scan's end is not the model's, or misses mode 3's start"
    );
}

scan_stubs! {
    /// The scan's last read.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_153() {
        tail_with(153, State::OamScanObject);
    }
}

scan_stubs! {
    /// The scan's end, sleeping into `Mode3PalettesLock`.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_155() {
        tail_with(155, State::Mode3PalettesLock);
    }
}

scan_stubs! {
    /// The scan's end, sleeping into `Mode3PalettesLock`.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_157() {
        tail_with(157, State::Mode3PalettesLock);
    }
}

scan_stubs! {
    /// `Mode3PalettesLock`'s step.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_scan_tail_159() {
        tail_with(159, State::Mode3PalettesLock);
    }
}

scan_stubs! {
    /// The last dot before mode 3's start.
    // @assumes glue-memories-through-hooks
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
        #[kani::stub(crate::ppu::display::mode3::mode3, crate::ppu::display::proofs::no_loop)]
        #[kani::stub(Ppu::mode3_done, crate::ppu::display::proofs::no_mode3_end)]
        #[kani::stub(Ppu::vblank, crate::ppu::display::proofs::no_vblank)]
        #[kani::stub(Ppu::line_153, crate::ppu::display::proofs::no_other_line)]
        #[kani::stub(Ppu::first_line, crate::ppu::display::proofs::no_other_line)]
        fn $name() $body
    };
}

/// A dot from mode 3's end to the scan's first read, the state machine in
/// `state` (set: CBMC would otherwise run its other arms).
fn hblank_in(state: State) {
    let mut ppu = any_scan_dmg();
    ppu.pace.state = state;
    kani::assume(hblank_from(&ppu));
    kani::cover!(true, "a dot between mode 3 and the scan");
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, _) = hblank_agrees(ppu, kani::any(), kani::any(), dma);
    assert!(ok, "the dot leaves another state");
}

hblank_stubs! {
    /// `HBlankHdma`'s sleep and step.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_hdma() {
        hblank_in(State::HBlankHdma);
    }
}

hblank_stubs! {
    /// `HBlankPalettesUnlock`'s sleep and step, to the line's end.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_unlock() {
        hblank_in(State::HBlankPalettesUnlock);
    }
}

hblank_stubs! {
    /// The sleep to the line's end, and `LineEnd`'s step.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_line_end() {
        hblank_in(State::LineEnd);
    }
}

hblank_stubs! {
    /// `NextLine`'s step, the next line's start.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_next_line() {
        hblank_in(State::NextLine);
    }
}

hblank_stubs! {
    /// `LineOamWriteLock`'s step.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_oam_lock() {
        hblank_in(State::LineOamWriteLock);
    }
}

hblank_stubs! {
    /// `LineLy`'s step.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_ly() {
        hblank_in(State::LineLy);
    }
}

hblank_stubs! {
    /// `OamScanStart`'s step, the search's start.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_hblank_scan_start() {
        hblank_in(State::OamScanStart);
    }
}

hblank_stubs! {
    /// The search's first wait, to its first read.
    // @assumes glue-memories-through-hooks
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
        #[kani::stub(crate::ppu::display::mode3::mode3, crate::ppu::display::proofs::no_loop)]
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

/// A dot from the last visible line's end to line 0's start, the state
/// machine in `state` (set: CBMC would otherwise run its other arms).
fn vblank_in(state: State) {
    let mut ppu = any_scan_dmg();
    ppu.pace.state = state;
    kani::assume(vblank_from(&ppu));
    kani::cover!(true, "a dot of VBlank");
    let dma = any_seen();
    kani::cover!(dma.runs, "beside an OAM DMA that runs");
    let (ok, _) = vblank_agrees(ppu, kani::any(), kani::any(), dma);
    assert!(ok, "the dot leaves another state");
}

vblank_stubs! {
    /// Line 143's `HBlankHdma`.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_hdma() {
        vblank_in(State::HBlankHdma);
    }
}

vblank_stubs! {
    /// Line 143's `HBlankPalettesUnlock`, to the line's end.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_unlock() {
        vblank_in(State::HBlankPalettesUnlock);
    }
}

vblank_stubs! {
    /// Line 143's `LineEnd`.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_line_end() {
        vblank_in(State::LineEnd);
    }
}

vblank_stubs! {
    /// Line 143's `NextLine`, into VBlank.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_next_line() {
        vblank_in(State::NextLine);
    }
}

vblank_stubs! {
    /// VBlank's `VBlankLy`.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_ly() {
        vblank_in(State::VBlankLy);
    }
}

vblank_stubs! {
    /// VBlank's `VBlankLyCompare`.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_ly_compare() {
        vblank_in(State::VBlankLyCompare);
    }
}

vblank_stubs! {
    /// VBlank's `VBlankLineRest`, the line's rest.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_line_rest() {
        vblank_in(State::VBlankLineRest);
    }
}

vblank_stubs! {
    /// VBlank's `VBlankLineEnd`, into the next line.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_vblank_line_step() {
        vblank_in(State::VBlankLineEnd);
    }
}

vblank_stubs! {
    /// Line 153's `Line153Ly`.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_ly() {
        vblank_in(State::Line153Ly);
    }
}

vblank_stubs! {
    /// Line 153's `Line153LyZero`.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_ly_zero() {
        vblank_in(State::Line153LyZero);
    }
}

vblank_stubs! {
    /// Line 153's `Line153Compare`.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_compare() {
        vblank_in(State::Line153Compare);
    }
}

vblank_stubs! {
    /// Line 153's `Line153CompareZero`.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_compare_zero() {
        vblank_in(State::Line153CompareZero);
    }
}

vblank_stubs! {
    /// Line 153's `Line153LycGlitch`, the line's rest.
    // @assumes glue-memories-through-hooks
    // @assumes vblank-present-frame
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_line153_glitch() {
        vblank_in(State::Line153LycGlitch);
    }
}

vblank_stubs! {
    /// `FrameEnd`, into line 0's start.
    // @assumes glue-memories-through-hooks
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
    let ppu = any_scan_dmg();
    kani::assume(lcd_off_from(&ppu));
    kani::cover!(true, "the LCD turned off");
    let (ok, _) = lcd_off_agrees(ppu, kani::any(), kani::any());
    assert!(ok, "the write leaves the PPU on");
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
        #[kani::stub(crate::ppu::display::mode3::mode3, crate::ppu::display::proofs::no_loop)]
        #[kani::stub(Ppu::mode3_done, crate::ppu::display::proofs::no_mode3_end)]
        #[kani::stub(Frames::clear_presented, no_clear)]
        fn $name() $body
    };
}

/// A dot of line 0 after the LCD is turned on, short of mode 3's loop, the
/// state machine in `state` (set: CBMC would otherwise run its other arms).
fn first_in(state: State) {
    let mut ppu = any_scan_dmg();
    ppu.pace.state = state;
    kani::assume(first_from(&ppu));
    kani::cover!(true, "a dot of line 0");
    let (ok, _) = first_agrees(ppu, kani::any(), kani::any());
    assert!(ok, "the dot leaves another state");
}

first_stubs! {
    /// The LCD turned on (`lcd::lcd_on_agrees`): from the LCD off, the
    /// CPU's LCDC write setting bit 7 and the dot after it leave line 0's
    /// first dot's start.
    // @assumes glue-memories-through-hooks
    // @assumes lcd-off-clears-frame
    // @assumes mapping-lcd-switch-dot
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_lcd_on() {
        let ppu = any_scan_dmg();
        kani::assume(lcd_on_from(&ppu));
        kani::cover!(true, "the LCD turned on");
        let (ok, _) = lcd_on_agrees(ppu, kani::any(), kani::any());
        assert!(ok, "the write leaves another state");
    }
}

first_stubs! {
    /// Line 0's `FirstLine`.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_line() {
        first_in(State::FirstLine);
    }
}

first_stubs! {
    /// Line 0's `FirstLineOamLock`.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_oam_lock() {
        first_in(State::FirstLineOamLock);
    }
}

first_stubs! {
    /// Line 0's `FirstLineMode3`.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_mode3() {
        first_in(State::FirstLineMode3);
    }
}

first_stubs! {
    /// Line 0's `FirstLinePalettesLock`.
    // @assumes glue-memories-through-hooks
    #[kani::proof]
    #[kani::unwind(12)]
    fn glue_first_palettes_lock() {
        first_in(State::FirstLinePalettesLock);
    }
}

first_stubs! {
    /// Line 0's `FirstLineVramLock`, short of its run (mode 3's loop).
    // @assumes glue-memories-through-hooks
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
    let ppu = any_scan_dmg();
    kani::cover!(first_from(&ppu), "a dot of line 0");
    assert!(first_excludes(&ppu));
}

/// Line 0's mode 3 loop's first dot (`lcd::first_enters`): from its last
/// lock, the mode 3 glue's first dot's start.
#[kani::proof]
#[kani::unwind(12)]
fn glue_first_enters() {
    let mut ppu = any_scan_dmg();
    // As line 0's dot 84 has them, set: CBMC would otherwise run every
    // state's arm.
    ppu.pace.state = State::FirstLineVramLock;
    ppu.pace.wait = 1;
    kani::cover!(super::lcd::first_at(&ppu), "line 0's dot 84");
    assert!(first_enters(&ppu), "line 0's loop starts elsewhere");
}
