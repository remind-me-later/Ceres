//! The PPU's dot in mode 3 against the loop's (`background::relation`,
//! `Mode3Loop`): what joins the mode 3 proofs, which run the loop alone, to
//! the PPU (`cargo kani -p ceres-core --harness glue_`).
//!
//! The loop is the PPU's own (`mode3::mode3`), on its pace: what the PPU
//! holds of it (`loop_of`) is the pace, the fetcher and the registers the
//! loop's hooks give. A dot of the PPU is two units (`Ppu::run_display`,
//! half a dot each): each runs the LCD timing, the CGB-C's unit, the abort
//! and the countdowns (`unit_start`), the state machine in the dot's first
//! unit only, then the CGB-C's unit's end and the WY unit (`unit_end`).
//! From any DMG state in the loop, between two of its dots, a dot of the
//! PPU leaves what `loop_of` takes as the loop's dot (`ceres_dot`) does,
//! its reads the PPU's: the fetcher after the dot for its tile read, the
//! fetcher before for the object's push (the PPU's push leaves the fetcher
//! alone). The harnesses take the dot in three parts, which `run_display`
//! runs one after the other: the first unit up to the state machine
//! (`glue_unit_start`), the state machine's step against the loop's dot
//! (`glue_machine_*`), and the rest of the dot (`glue_unit_rest`); each
//! leaves the state the next takes, and the registers they read. The dot
//! differs from the loop's in:
//!
//! - The WY unit's counters (`wy_units`, `wy_check_scheduled`), which it
//!   runs in every unit and the loop never reads: `loop_of` leaves them
//!   out.
//! - A WY match in the dot (the scheduled check after a write to WY or
//!   LCDC, or line 0's decided afresh), in either part around the state
//!   machine: the window armed in the line, which the mode 3 proofs leave
//!   out (`window-armed-in-mode3`); left out here.
//! - The line's last dot: once the loop has drawn the line, the PPU also
//!   ends it (`Ppu::mode3_done`): the background back at the lead-in, the
//!   window's line done (`line_done`), and the fetcher's last byte kept if
//!   its fetch was cut off in the high byte. The harnesses check that too
//!   (`line_done`), for HBlank's relation to take.
//!
//! The first dot (`Mode3Start`) is mode 3's start, then the loop
//! (`ceres_first_dot`), from states where the window flags `Ppu::mode3_start`
//! resets are reset already, as the line between lines has to hold them:
//! WX 166's carry to the next line (which `rest`'s window at rest holds),
//! the pixel insertion's suppression by a write to LCDC as the window's
//! tile is fetched, and the window started after the line. It also takes
//! what the start's relation holds of ceres (`relation::start_before`):
//! the position at the lead-in's start, no blank pixel inserted, and the
//! window off or armed, not started.
//!
//! What the PPU's other state holds is any where the loop reads it (LCDC,
//! SCX, WX, WY, the line), and VRAM's bytes are any, read by read (a stub);
//! the rest is a DMG's after power-on, which reaches the pace only through
//! the WY unit and the hooks. The hooks' work on the core alone (the object's
//! row on the object FIFO, a pixel's mixing, the fill of the line's rest
//! as `mode3_done` ends it) is left out of the state machine's step: the
//! hooks get the pace as `&Pace` (`mode3-hooks-keep-pace`), and that work
//! writes neither the fetcher nor the registers. The LCD's column is at
//! the line's end. The line is short of the abort's
//! length (`dmg-lines-not-cut`).

use {
    super::{
        LINES, MODE2_LENGTH, Pace, PpuCore, State,
        background::Popped,
        background::relation::{Mode3Loop, Reads, ceres_dot, ceres_first_dot, length, objects_fit},
        fifo::{Item, PixelOut},
        mode3::Mode3Ppu,
        pos,
        window::Window,
    },
    crate::{
        Model,
        interrupts::Interrupts,
        ppu::{PX_WIDTH, Ppu},
    },
};

/// The longest a DMG line gets by mode 3's end (`dmg-lines-not-cut`).
const LONGEST_LINE: i32 = length::LONGEST + 7 * length::RESTART;

/// The loop the PPU holds: its pace without the WY unit's counters, the
/// fetcher, and the registers the loop's hooks give.
fn loop_of(ppu: &Ppu) -> Mode3Loop {
    let mut pace = ppu.pace.clone();
    pace.window.wy_units = 0;
    pace.window.wy_check_scheduled = false;
    pace.window.line0_wy_countdown = 0;
    Mode3Loop {
        pace,
        fetcher: ppu.d.fetcher.clone(),
        mixer_scx: ppu.core.mixer_scx(),
        objects_enabled: ppu.core.objects_enabled(),
        window_enabled: ppu.core.window_enabled(),
        wx: ppu.core.wx(),
    }
}

fn same(a: &Mode3Loop, b: &Mode3Loop) -> bool {
    (a.pace == b.pace)
        & (a.fetcher == b.fetcher)
        & (a.mixer_scx == b.mixer_scx)
        & (a.objects_enabled == b.objects_enabled)
        & (a.window_enabled == b.window_enabled)
        & (a.wx == b.wx)
}

/// The loop's sleeps between two of its dots, but the line's end
/// (`relation::between_dots` without `HBlankStart`).
const fn in_loop(pace: &Pace) -> bool {
    match pace.state {
        State::Mode3Pixel
        | State::Mode3ObjectWait
        | State::Mode3ObjectFetch
        | State::Mode3ObjectHigh
        | State::Mode3WindowDelay => pace.wait == 1,
        State::Mode3ObjectAttributes | State::Mode3ObjectLow => (pace.wait == 1) | (pace.wait == 2),
        _ => false,
    }
}

/// What `Ppu::mode3_done` does to the loop as it ends the line on `line`.
fn line_done(l: &mut Mode3Loop, line: u8) {
    if l.pace.bg.end_line() {
        l.fetcher.data[1] = l.fetcher.data[0];
    }
    if line == LINES - 1 {
        l.pace.window.line = Window::NO_LINE;
    }
    l.pace.window.line_done(false, l.wx);
}

/// The hooks' work on the core alone, which the harnesses of the state
/// machine's step leave out (`any_byte` aside, the hooks get the pace as
/// `&Pace`, and these write neither the fetcher nor the registers): the
/// object's row on the object FIFO, a pixel's mixing, and the fill of
/// the line's rest.
fn no_overlay(_: &mut PpuCore, _: &Pace) {}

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

/// A DMG, with the LCD on, on a visible line, with what the loop reads of
/// its registers any, and its pace and fetcher any, between two dots
/// (the dot's first unit next), the line short of the abort's length; the
/// objects and the FIFO in the shapes the loop takes (`relation::shaped`).
fn any_dmg(longest: i32) -> Ppu {
    let mut ppu = Ppu::new(Model::DmgB);
    ppu.pace = kani::any();
    ppu.d.fetcher = kani::any();
    ppu.lcdc = kani::any::<u8>() | 0x80;
    ppu.scx = kani::any();
    ppu.mixer_scx = kani::any();
    ppu.scy = kani::any();
    ppu.wx = kani::any();
    ppu.wy = kani::any();
    let line: u8 = kani::any();
    kani::assume(line < LINES);
    ppu.d.current_line = line;
    ppu.ly = line;
    ppu.d.ly_for_comparison = kani::any();
    ppu.d.line_clock_valid = kani::any();
    ppu.d.lcd_x = PX_WIDTH;
    // The flags the mode 3 relation holds clear (`window_agrees`,
    // `related_but_pipeline`), as its harnesses take them
    // (`background::bisim::any_loop`).
    ppu.pace.object_fetch_aborted = false;
    let w = &mut ppu.pace.window;
    w.started_after_line = false;
    w.wx_166_interrupt_glitch = false;
    w.enable_pending = false;
    w.wy_just_checked = false;
    w.wx_just_changed = false;
    w.cgb_wx_glitch = false;
    let pace = &ppu.pace;
    kani::assume(
        (pace.cfl >= MODE2_LENGTH)
            & (pace.cfl <= longest)
            & (pace.window.wy_units <= 7)
            & (pace.window.tile_x <= 0x1F)
            & pace.bg.fifo.sound()
            && objects_fit(&loop_of(&ppu)),
    );
    ppu
}

/// What the WY unit and `mode3_done` read of the PPU outside `loop_of`.
fn registers(ppu: &Ppu) -> (u8, u8, u8, i32) {
    (
        ppu.lcdc,
        ppu.wy,
        ppu.d.current_line,
        ppu.d.ly_for_comparison,
    )
}

/// The longest sleep of the loop: an object's fetch as the window starts.
const MOST_SLEPT: i32 = 12;

/// The states the state machine's step from the loop leaves: one of the
/// loop's sleeps, or the line's end, of a dot to `MOST_SLEPT`.
const fn after_step(pace: &Pace) -> bool {
    let sleeps = matches!(
        pace.state,
        State::Mode3Pixel
            | State::Mode3ObjectWait
            | State::Mode3ObjectFetch
            | State::Mode3ObjectAttributes
            | State::Mode3ObjectLow
            | State::Mode3ObjectHigh
            | State::Mode3WindowDelay
            | State::HBlankStart
    );
    sleeps & (pace.wait >= 1) & (pace.wait <= MOST_SLEPT)
}

/// The dot's first unit up to the state machine (`Ppu::unit_start`), from
/// the loop between two of its dots or from its first: the state machine
/// runs, and what the loop has of the PPU and the registers are as they
/// were, unless WY matched (line 0's match decided afresh).
fn start_keeps(mut ppu: Ppu) {
    let before = loop_of(&ppu);
    let regs = registers(&ppu);
    let mut ints = Interrupts::default();
    let runs = ppu.unit_start(&mut ints);
    assert!(runs & ppu.d.half_dot, "the state machine does not run");
    if ppu.pace.window.wy_triggered != before.pace.window.wy_triggered {
        kani::cover!(true, "WY matches before the state machine");
        return;
    }
    assert!(same(&before, &loop_of(&ppu)), "the unit changes the loop");
    assert!(registers(&ppu) == regs, "the unit writes a register");
}

/// The state machine's step (`Ppu::step_state_machine`) in the dot's first
/// unit, from the loop between two of its dots or from its first, against
/// the loop's dot: the same, or, the line drawn, the same once `line_done`
/// ends it; leaving the registers, and a state the dot's rest takes
/// (`rest_keeps`), the line as many dots longer as it sleeps.
fn machine_agrees(mut ppu: Ppu) {
    ppu.d.half_dot = true;
    let mut l = loop_of(&ppu);
    let pushed = ppu.d.fetcher.clone();
    let regs = registers(&ppu);
    let cfl = ppu.pace.cfl;
    let first = matches!(ppu.pace.state, State::Mode3Start);
    let mut ints = Interrupts::default();
    ppu.step_state_machine(&mut ints);
    let reads = Reads {
        read: ppu.d.fetcher.clone(),
        pushed,
    };
    if first {
        ceres_first_dot(&mut l, reads);
    } else {
        ceres_dot(&mut l, reads);
    }
    let drawn = matches!(l.pace.state, State::HBlankStart);
    kani::cover!(drawn, "the line drawn");
    kani::cover!(!drawn, "the line goes on");
    kani::cover!(
        matches!(l.pace.state, State::Mode3ObjectAttributes),
        "an object fetched"
    );
    if drawn {
        line_done(&mut l, regs.2);
    }
    assert!(same(&l, &loop_of(&ppu)), "the PPU's step is not the loop's");
    assert!(registers(&ppu) == regs, "the step writes a register");
    assert!(
        after_step(&ppu.pace) && (ppu.pace.cfl - ppu.pace.wait <= cfl),
        "the step leaves a state the dot's rest does not take"
    );
}

/// The dot's rest after the state machine's step (`Ppu::unit_end`, then
/// the second unit, which runs no state machine): what the loop has of
/// the PPU and the registers are as they were, unless WY matched.
fn rest_keeps(mut ppu: Ppu) {
    ppu.d.half_dot = true;
    let before = loop_of(&ppu);
    let regs = registers(&ppu);
    let mut ints = Interrupts::default();
    ppu.unit_end();
    let runs = ppu.unit_start(&mut ints);
    ppu.unit_end();
    assert!(!runs & !ppu.d.half_dot, "the state machine runs again");
    if ppu.pace.window.wy_triggered != before.pace.window.wy_triggered {
        kani::cover!(true, "WY matches after the state machine");
        return;
    }
    assert!(
        same(&before, &loop_of(&ppu)),
        "the dot's rest changes the loop"
    );
    assert!(registers(&ppu) == regs, "the dot's rest writes a register");
}

/// The state machine's step from the loop in `state`, between two of its
/// dots.
fn machine_in(state: State) {
    let mut ppu = any_dmg(LONGEST_LINE);
    ppu.pace.state = state;
    // An object's fetch is of the nearest left (`relation::objects_ok`).
    let fetching = !matches!(state, State::Mode3Pixel | State::Mode3WindowDelay);
    kani::assume(in_loop(&ppu.pace) & (!fetching | (ppu.pace.objs.count >= 1)));
    machine_agrees(ppu);
}

/// The loop's first dot, from the scan's last sleep, the window flags
/// `mode3_start` resets reset, and ceres as the start's relation holds it.
fn first_dot(ppu: &Ppu) -> bool {
    let w = &ppu.pace.window;
    matches!(ppu.pace.state, State::Mode3Start)
        & (ppu.pace.wait == 1)
        & (ppu.pace.bg.position == pos(-16))
        & !ppu.pace.bg.insert_blank
        & !w.wx_triggered
        & !w.being_fetched
        & !w.wx_166_carry
        & !w.no_pixel_insertion_glitch
        & !w.started_after_line
}

/// The dot's first unit up to the state machine.
// @assumes dmg-lines-not-cut
// @assumes window-armed-in-mode3
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
fn glue_unit_start() {
    let ppu = any_dmg(LONGEST_LINE);
    kani::assume(in_loop(&ppu.pace) | first_dot(&ppu));
    start_keeps(ppu);
}

/// The state machine's step after a pixel.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_pixel() {
    machine_in(State::Mode3Pixel);
}

/// The state machine's step as an object's fetch waits for the tile.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_wait() {
    machine_in(State::Mode3ObjectWait);
}

/// The state machine's step as an object's fetch starts.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_fetch() {
    machine_in(State::Mode3ObjectFetch);
}

/// The state machine's step after an object's attributes are read.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_attributes() {
    machine_in(State::Mode3ObjectAttributes);
}

/// The state machine's step after an object's low byte is read.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_low() {
    machine_in(State::Mode3ObjectLow);
}

/// The state machine's step after an object's high byte is read.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_high() {
    machine_in(State::Mode3ObjectHigh);
}

/// The state machine's step in the window's start.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_window() {
    machine_in(State::Mode3WindowDelay);
}

/// The state machine's step in the loop's first dot, WY matched in the
/// frame or not (the window armed or off): split in two to fit Kani's
/// memory.
fn machine_start(wy_triggered: bool) {
    let mut ppu = any_dmg(LONGEST_LINE);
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
    kani::assume(first_dot(&ppu));
    machine_agrees(ppu);
}

/// The first dot, the window off.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_start_off() {
    machine_start(false);
}

/// The first dot, the window armed.
// @assumes dmg-lines-not-cut
// @assumes mode3-hooks-keep-pace
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
#[kani::stub(PpuCore::vram_read, any_byte)]
#[kani::stub(PpuCore::overlay_object_row, no_overlay)]
#[kani::stub(PpuCore::mixed_pixel, no_pixel)]
#[kani::stub(PpuCore::fill_desynced_line, no_fill)]
#[kani::stub(PpuCore::read_tile, any_read)]
#[kani::stub(PpuCore::oam_read_fetch, any_oam_byte)]
#[kani::stub(PpuCore::current_object_line_address, any_address)]
fn glue_machine_start_armed() {
    machine_start(true);
}

/// The dot's rest, from what the state machine's step leaves, the line
/// as many dots longer as it sleeps.
// @assumes dmg-lines-not-cut
// @assumes window-armed-in-mode3
// @discharges mode3-pace-is-the-loops
#[kani::proof]
#[kani::unwind(12)]
fn glue_unit_rest() {
    let ppu = any_dmg(LONGEST_LINE + MOST_SLEPT);
    kani::assume(after_step(&ppu.pace) && (ppu.pace.cfl - ppu.pace.wait <= LONGEST_LINE));
    rest_keeps(ppu);
}
