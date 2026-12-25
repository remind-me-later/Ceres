//! Kani proofs that ceres's mode 3 ends where the netlist's does, on the
//! DMG, while the window is idle, with any objects, and that
//! an armed window does not start before its WX
//! (`cargo kani -p ceres-core --harness netlist_mode3`).
//!
//! `NetPipeline` (`ceres_netlist::render_edge`) is render's background
//! pipeline and sprite fetch edge by edge; ceres-netlist's
//! `tests/render_edge.rs` checks it against the delta-cycle transcription,
//! `NetRender`, at every edge where the window is idle. Ceres's mode 3 loop
//! runs a dot's work in its first half dot, the netlist's pipeline takes
//! the dot's two edges; after both, the netlist's pipeline is a function of
//! ceres's loop and of a ghost (`relation::expected`, `relation::Ghost`): the
//! background's fetcher, first fetch and fine scroll follow from the FIFO's
//! length and the position (`relation::pipeline_at`), SCX does not enter them
//! (ceres's lead-in compares SCX two dots before the netlist's fine scroll,
//! with the SCX the netlist's latch then holds: `mapping-scx-write`), and
//! an object shifts them: ceres stops for it as its position plus 8 reaches
//! its X, the netlist two dots later, and the netlist goes on two dots after
//! ceres's push. The ghost keeps that history, updated from ceres's dot
//! alone: the pixels the netlist drew past ceres's, whether they stood
//! still, its fetcher's age in its tile, and the dots since ceres's push;
//! the netlist's sprite fetch is locked to ceres's reads, and its store
//! holds, X by X, the objects ceres has left (`relation::objects_agree`; the
//! dots' harnesses take one X, any: `relation::step_agrees_at`).
//!
//! `netlist_mode3_start` proves ceres's first dot of the loop (`Mode3Start`,
//! `h = 163`) from the netlist's pipeline as it is at the end of the dot
//! before (`relation::before_start`, `mapping-mode3-start`), with any SCX and
//! any objects the scan found (the scan's proofs: the store holds them).
//! The `netlist_mode3_dot_*` harnesses prove a dot from every related pair,
//! one per sleep of ceres's loop (and the fetch's start by the dots since
//! the last push), as one did not fit in 9 GB. They build the netlist's
//! side, `relation::expected` of what it carries over, rather than assume it
//! (`netlist_mode3_expected_carries`: every related pair's netlist is that),
//! and its inputs quiet, so that Kani folds what the relation pins; ceres's
//! side is any loop but for the flags the relation pins, and the ghost any
//! in the relation's shapes (`relation::shaped`). `netlist_mode3_dot_split`
//! checks that the harnesses take every related pair: from any loop,
//! netlist and ghost, a related pair is one of theirs, and the inputs the
//! relation's guard lets through are those they build. With any SCX in
//! the mixer and any write the CPU's bus can carry (`relation::writes`), both stay
//! related and mode 3 goes on, until ceres has drawn the line (its position
//! at 160); then ceres's `HBlankStart` runs in the next dot's first half
//! dot, and the netlist's mode 3 stops at the dot's second edge, a half dot
//! later (`mode3-end-background`, the part of `mapping-mode3-end` it
//! proves).
//!
//! The window is off there with LCDC's bit 5 clear, or set with WY not
//! matched yet in the frame (`relation::window::window_waiting`), LY not WY
//! and WY not written while the line runs.
//!
//! The `netlist_mode3_armed_*` harnesses prove the same dots with the window
//! armed (`mode3-window-armed`): LCDC's bit 5 set, WY matched in the frame on
//! both sides (ceres's `wy_triggered`, the netlist's REJO), WX held between
//! 0 and 165, and ceres's window check short of it. Both stay related, the
//! netlist's window waiting (no WX match, not in it), until ceres's check
//! reaches WX: the window starts in the next dot.
//!
//! The `netlist_mode3_window_*` and `netlist_mode3_inside_*` harnesses
//! prove the window's start and the window after it (`mode3-window-start`):
//! from the armed window with ceres's check at WX, through the nine dots in
//! which
//! ceres fetches the window's first tile and the netlist holds its pixels
//! and restarts its fetcher and fine scroll (`relation::window_starting`), and
//! inside the window to the line's end, both stay related, and the
//! netlist's mode 3 stops a dot after ceres has drawn the line.
//! At WX 0 the check fires in the line's first dot: with SCX's low bits not
//! 0 it waits a dot (`relation::window_delay_ok`), and SCX's discard runs in
//! the window (`relation::in_lead`), but for a lead-in that misses SCX
//! altogether, which the steps leave out (`wx0-lead-in-matches`).
//! Inside the window the objects are fetched as outside it, the ghost
//! keeping their history (`relation::background`), one harness per sleep
//! of an object's fetch; the window's column follows ceres's from its read
//! of a tile's last byte to the netlist's restart for the tile, which an
//! object's fetch holds back.
//! An object fetched just before the start holds the netlist in its first
//! two dots (`relation::start_history_ok`: its push, its fetcher's age);
//! from the start's seventh dot, ceres drawing again, an object stops it as
//! outside the window, the netlist two dots later (the ghost's history
//! again), and an object at WX + 1 stops ceres at the start's position
//! from its first dots, the window's first pixel not drawn
//! (`netlist_mode3_window_starting_wait`); it reads the
//! object past the start's nine dots.
//!
//! Ceres's side is its mode 3 loop (`mode3::mode3`), run on the display's
//! pace and mode 3's state (`relation::Mode3Loop`): the window's check runs
//! (`Mode3Run::mode3_window`), and the loop itself steps the window's
//! column and ends its first tile's fetch; it runs the window's pixel
//! insertion and the fetcher's window glitches too, which a held WX and
//! LCDC's bit never set off. The hooks the loop calls (`mode3::Mode3Ppu`)
//! cannot change the pace or mode 3's state: ceres's are `PpuCore`'s,
//! which holds neither, and get mode 3's to read (`mode3-hooks-keep-pace`).
//! What they change and the loop reads back is the tile the fetcher holds,
//! which it pushes onto the FIFO: here the
//! fetcher's read and the object's push leave the tiles the dot's input has
//! (`relation::Reads`), any, so the proofs hold for whatever ceres's reads
//! find; the object's reads and the pixels'
//! mixing do nothing. `relation::ceres_dot` wakes the loop as
//! `step_state_machine` does, and takes `mode3_done`'s sleep into
//! `HBlankStart`.
//!
//! The CPU's write of LCDC's object bit lands between two dots. With no object
//! at hand the pair stays related, the bit turned
//! (`netlist_mode3_objects_turned`).
//!
//! Turned off in an object's fetch, ceres's loop aborts the fetch at once. The
//! netlist's latch takes the write up to two dots later, and a sprite fetch
//! it has started runs to its end: `netlist_mode3_fetch_aborted` proves the
//! landing, the `netlist_mode3_aborted_*` harnesses the dots from there until
//! the netlist is done, the ghost keeping how far the latch lags and where the
//! sprite fetch is (`Ghost::lag`, `Ghost::runs_on`), and
//! `netlist_mode3_latches_landed` and `netlist_mode3_latches_aborted_*` OAM's
//! latches through both. Left out are an abort near the line's end or the
//! window's start (`relation::abort_ok`), a clear at position 0 that keeps
//! ceres from a fetch it has not begun (`relation::land_clear`), and the
//! objects turned on with one at hand.
//!
//! What it does not cover yet: the pixels the window draws, how it is armed
//! (ceres's WY match against the netlist's latch: a line that starts armed
//! is covered), WX 166, and writes of WX and LCDC's window bit (the loop
//! stops ceres's window as a tile's fetch starts with the bit clear,
//! `Mode3Run::window_before_fetch`); objects at X 0 to 7 with the window
//! starting at WX 0, the lead-in run in it (`lead-in-objects`: the cosim
//! walks them), an object's mode 0 pulse at X 167, and the writes of LCDC's
//! object bit the two paragraphs above leave out; line 0 after the LCD is
//! turned on, whose loop starts elsewhere; how a write
//! reaches ceres's mixer (`cpu_bus::write`'s hold of SCX's low bits,
//! measured); and the dispatch around the loop
//! (`ceres_dot`'s, copied from `step_state_machine` and `mode3_done`, as
//! `timing::relation` copies the timing's).

use {
    super::relation::{
        Before, DRAWS_AGAIN, Ghost, INSIDE, Latching, Mode3Loop, Reads, ceres_dot,
        clear_of_objects, clear_of_wx, clearing_agrees, clearing_keeps_latches, clearing_taken,
        drawn, expected, ids_held, latch_dot, latch_first_dot, latch_related, moving_wx_agrees,
        quiet, related, related_but_pipeline, related_near, related_near_but_pipeline, signed,
        start_agrees, start_before, step_agrees_at, turning_objects_agrees, window_live, writes,
    },
    crate::ppu::display::{
        Mode3, Mode3Writes,
        glue::scan::{start_holds_ids, start_ready, start_scanned},
        objects::OamLatches,
        state::State,
    },
    ceres_netlist::render_edge::{EdgeInputs, NetFetcher, NetPipeline, NetSpriteFetch},
};

fn any_inputs() -> EdgeInputs {
    EdgeInputs {
        clk: kani::any(),
        ppu_reset: kani::any(),
        hard_reset: kani::any(),
        lcdc: kani::any(),
        ly: kani::any(),
        hclk: kani::any(),
        mode1: kani::any(),
        line_start: kani::any(),
        stop_scan: kani::any(),
        ceno: kani::any(),
        cpu_wr_sync: kani::any(),
        addr: kani::any(),
        data: kani::any(),
    }
}

/// LCDC's object and window enables.
const LCDC_OBJ_EN: u8 = 2;
const LCDC_WIN_EN: u8 = 0x20;

/// Inputs as `relation::quiet` takes them in mode 3 for `l`, with the clock at
/// `clk`: built rather than assumed, so that Kani folds what they pin. LCDC's
/// other bits, LY, hclk, VBlank (with the window off) and the CPU's bus are
/// free. The objects' bit is still on in the dots before the netlist's latch
/// takes the write that aborted a fetch (`g.lag`, `relation::writes`).
fn quiet_inputs(l: &Mode3Loop, g: Ghost, clk: bool) -> EdgeInputs {
    let other: u8 = kani::any();
    let mut lcdc = other & !(LCDC_OBJ_EN | LCDC_WIN_EN);
    if l.objects_enabled | (g.lag >= 2) {
        lcdc |= LCDC_OBJ_EN;
    }
    if l.window_enabled {
        lcdc |= LCDC_WIN_EN;
    }
    EdgeInputs {
        clk,
        ppu_reset: false,
        hard_reset: false,
        lcdc,
        ly: kani::any(),
        hclk: kani::any(),
        mode1: !window_live(l) & kani::any::<bool>(),
        line_start: false,
        stop_scan: false,
        ceno: false,
        cpu_wr_sync: kani::any(),
        addr: kani::any(),
        data: kani::any(),
    }
}

/// What `relation::expected` carries over from the netlist, for `l`: the
/// latches, the sprite store, and the inputs after a dot (the clock low);
/// the window's flip-flops as `relation::window_agrees` has them (WY's match
/// and the window's line free where it allows; at rest, or as `expected` gives
/// them once the window started).
fn any_carried(l: &Mode3Loop, g: Ghost) -> NetPipeline {
    let armed = window_live(l);
    // The objects' bit any: the CPU's write of it, with no object at hand,
    // reaches the netlist's latch with the next edge (`relation::related`).
    let mut inputs = quiet_inputs(l, g, false);
    inputs.lcdc ^= LCDC_OBJ_EN * u8::from(kani::any::<bool>());
    NetPipeline {
        // The old one, any, where ceres has landed a write (`window_agrees`).
        wx: if armed & (g.window != 0) {
            l.wx
        } else {
            kani::any()
        },
        sary: armed & kani::any::<bool>(),
        wy_latch: armed,
        pyco: false,
        nunu: false,
        nopa: false,
        in_window: false,
        win_x: 0,
        rydy: false,
        sovy: false,
        inputs,
        ..any_pipeline()
    }
}

/// Any slots in the netlist's store and any list of ceres's search, which are
/// all the claim reads of the scan's two sides.
fn any_scanned() -> (NetSide, CeresSide) {
    let mut slots = [None; 10];
    let mut first = [None; 10];
    for (slot, entry) in slots.iter_mut().zip(&mut first) {
        *slot = kani::any::<bool>().then(kani::any);
        *entry = kani::any::<bool>().then(kani::any);
    }
    let latches = any_odd_latches();
    (
        NetSide {
            scan: NetScan {
                start_scan: false,
                anel: false,
                scanning: false,
                ceno: false,
                index: kani::any(),
                byba: true,
                doba: true,
                not_saving: true,
                count: 0,
            },
            latches,
            scanned: kani::any(),
            slots,
        },
        CeresSide {
            latches: OamLatches {
                y: kani::any(),
                x: kani::any(),
            },
            read: kani::any(),
            first,
            found: kani::any(),
        },
    )
}

fn any_odd_latches() -> NetOamLatches {
    NetOamLatches {
        first: kani::any(),
        second: kani::any(),
    }
}

fn any_pipeline() -> NetPipeline {
    NetPipeline {
        mode3: kani::any(),
        voga: kani::any(),
        px: kani::any(),
        fetcher: NetFetcher {
            count: kani::any(),
            lyzu: kani::any(),
            nyka: kani::any(),
            pory: kani::any(),
            pygo: kani::any(),
            started: kani::any(),
        },
        fine: kani::any(),
        puxa: kani::any(),
        nyze: kani::any(),
        discard: kani::any(),
        ryfa: kani::any(),
        rene: kani::any(),
        scx: kani::any(),
        wy: kani::any(),
        wx: kani::any(),
        sary: kani::any(),
        wy_latch: kani::any(),
        pyco: kani::any(),
        nunu: kani::any(),
        nopa: kani::any(),
        in_window: kani::any(),
        win_x: kani::any(),
        win_y: kani::any(),
        rydy: kani::any(),
        sovy: kani::any(),
        xs: kani::any(),
        fetched: kani::any(),
        sprite: NetSpriteFetch {
            sobu: kani::any(),
            suda: kani::any(),
            step: kani::any(),
            busy: kani::any(),
            tobu: kani::any(),
            vonu: kani::any(),
            seba: kani::any(),
            tyfo: kani::any(),
        },
        inputs: any_inputs(),
    }
}

/// Ceres's loop with any pace, fetched tile, mixer's SCX, enables and WX, in
/// the shapes the relation takes (`relation::shaped`) and with the flags it
/// pins as it pins them (`netlist_mode3_dot_split`: every related pair's
/// loop is one of these).
fn any_loop() -> Mode3Loop {
    let mut mode3: Mode3 = kani::any();
    let run = &mut mode3.run;
    kani::assume((run.objs.count <= run.objs.found) & (run.objs.found <= 10) & run.bg.fifo.sound());
    run.objects_turned_on = false;
    let w = &mut run.window;
    w.started_after_line = false;
    w.wx_166_interrupt_glitch = false;
    w.wy_just_checked = false;
    w.cgb_wx_glitch = false;
    let l = Mode3Loop {
        pace: kani::any(),
        mode3,
        mixer_scx: kani::any(),
        objects_enabled: kani::any(),
        window_enabled: kani::any(),
        wx: kani::any(),
        wy_triggered: kani::any(),
        // No write lands (`relation::quiet`).
        writes: Mode3Writes::default(),
    };
    // The sleeps the PPU has: the state machine's never at a point of the
    // loop, and in mode 3 a dot at a time while the loop sleeps at one of
    // its points (`Mode3Loop::sleep` takes them one for one to the
    // loop's sleep as SameBoy counts it).
    kani::assume(
        !super::relation::in_loop(l.pace.state)
            & (!matches!(l.pace.state, State::Mode3)
                | (l.pace.wait == 1) & super::relation::in_loop(l.mode3.resume)),
    );
    l
}

/// Where the window is in `dot_from`'s pairs.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Window {
    Off,
    /// On and not started: ceres's check short of WX (at it, the window
    /// starts), or past it on both sides (`WindowPhase::Passed`).
    Armed,
    /// Ten dots or more after ceres's check fired.
    Inside,
}

/// A dot from every related pair whose loop sleeps in `state`, `since_push`
/// dots after ceres's last object push if given, with the window where
/// `window` has it.
fn dot_from((state, since_push, window): (State, Option<u8>, Window)) {
    let (l, net, g) = dot_pair(state, since_push, window);
    // The cases the pairs reach are `netlist_mode3_dot_covers`'s.
    any_dot(l, net, g);
}

/// A dot from the pair, if it is `related_near` any one X: at that X, its
/// objects stay as many on both sides (`relation::step_agrees_at`).
fn any_dot(mut l: Mode3Loop, mut net: NetPipeline, g: Ghost) {
    let x: u8 = kani::any();
    let related = related_near_but_pipeline(&l, &net, g, x);
    // Some pair is related, so the proof is not vacuous.
    kani::cover!(related, "a related pair");
    if related {
        let rising = quiet_inputs(&l, g, true);
        let falling = quiet_inputs(&l, g, false);
        assert!(step_agrees_at(
            &mut l,
            &mut net,
            g,
            kani::any(),
            kani::any(),
            rising,
            falling,
            x
        ));
    }
}

/// Ceres's position is short of WX, or two past it or more: the window does not
/// start in the next dot.
fn off_wx(l: &Mode3Loop) -> bool {
    let at = signed(l.mode3.run.bg.position) + 7;
    (at < i16::from(l.wx)) | (at > i16::from(l.wx) + 1)
}

/// The pairs `dot_from` takes, related or not: the loop sleeps in `state`,
/// `since_push` dots after ceres's last object push if given, with the
/// window where `window` has it.
fn dot_pair(
    state: State,
    since_push: Option<u8>,
    window: Window,
) -> (Mode3Loop, NetPipeline, Ghost) {
    pair_in(state, since_push, window, false)
}

/// `dot_pair`'s pairs, or (`aborted`) those from a write that aborted a fetch
/// until the netlist is done with it (`Ghost::landed`): the objects are off in
/// ceres, whose loop goes on, and the netlist's sprite fetch runs to its end.
fn pair_in(
    state: State,
    since_push: Option<u8>,
    window: Window,
    aborted: bool,
) -> (Mode3Loop, NetPipeline, Ghost) {
    let mut l = any_loop();
    if aborted {
        l.objects_enabled = false;
    } else {
        l.mode3.run.object_fetch_aborted = false;
    }
    // The window's flags as `window_agrees` has them: WY matched if the
    // window is on, started inside it, its first tile fetched.
    let on = window != Window::Off;
    // Off, LCDC's bit may be set with WY not matched.
    l.window_enabled = on | kani::any::<bool>();
    l.wy_triggered = on;
    if window == Window::Armed {
        kani::assume(off_wx(&l));
    }
    // Started inside it (its first pixel not drawn for an object at WX + 1,
    // `window_inside_ok`: `being_fetched` any), not before.
    l.mode3.run.window.wx_triggered = window == Window::Inside;
    if window != Window::Inside {
        l.mode3.run.window.being_fetched = false;
    }
    // The sleep's dots left as `between_dots` has them.
    let wait = if matches!(state, State::Mode3ObjectAttributes | State::Mode3ObjectLow) {
        1 + i32::from(kani::any::<bool>())
    } else {
        1
    };
    l.sleep_in(state, wait);
    let mut g = if aborted {
        any_ghost_aborted()
    } else {
        any_ghost()
    };
    if let Some(since) = since_push {
        g.since_push = since;
    }
    // The ghost counts the window's dots once ceres's check fired.
    if window == Window::Inside {
        g.window = INSIDE;
    } else {
        g.window = 0;
        g.window_fine = 0;
    }
    // Every related pair's netlist is `expected` of what it carries over
    // (`netlist_mode3_expected_carries`).
    let net = expected(&l, &any_carried(&l, g), g);
    (l, net, g)
}

/// The sleeps and windows of the `dot_from` harnesses, as `dot_from` takes
/// them.
const DOT_PAIRS: [(State, Option<u8>, Window); 25] = [
    (State::Mode3Pixel, None, Window::Off),
    (State::Mode3ObjectWait, None, Window::Off),
    (State::Mode3ObjectFetch, Some(0), Window::Off),
    (State::Mode3ObjectFetch, Some(1), Window::Off),
    (State::Mode3ObjectFetch, Some(2), Window::Off),
    (State::Mode3ObjectAttributes, None, Window::Off),
    (State::Mode3ObjectLow, None, Window::Off),
    (State::Mode3ObjectHigh, None, Window::Off),
    (State::HBlankStart, None, Window::Off),
    (State::Mode3Pixel, None, Window::Armed),
    (State::Mode3ObjectWait, None, Window::Armed),
    (State::Mode3ObjectFetch, Some(0), Window::Armed),
    (State::Mode3ObjectFetch, Some(1), Window::Armed),
    (State::Mode3ObjectFetch, Some(2), Window::Armed),
    (State::Mode3ObjectAttributes, None, Window::Armed),
    (State::Mode3ObjectLow, None, Window::Armed),
    (State::Mode3ObjectHigh, None, Window::Armed),
    (State::Mode3ObjectWait, None, Window::Inside),
    (State::Mode3ObjectFetch, Some(0), Window::Inside),
    (State::Mode3ObjectFetch, Some(1), Window::Inside),
    (State::Mode3ObjectFetch, Some(2), Window::Inside),
    (State::Mode3ObjectAttributes, None, Window::Inside),
    (State::Mode3ObjectLow, None, Window::Inside),
    (State::Mode3ObjectHigh, None, Window::Inside),
    // Past WX alone.
    (State::HBlankStart, None, Window::Armed),
];

/// The sleeps and windows of the `aborted_from` harnesses. The loop sleeps at
/// the abort in the state it finds the fetch in, and after it at a pixel.
const ABORTED_PAIRS: [(State, Window); 15] = [
    (State::Mode3Pixel, Window::Off),
    (State::Mode3ObjectWait, Window::Off),
    (State::Mode3ObjectFetch, Window::Off),
    (State::Mode3ObjectAttributes, Window::Off),
    (State::Mode3ObjectLow, Window::Off),
    (State::Mode3Pixel, Window::Armed),
    (State::Mode3ObjectWait, Window::Armed),
    (State::Mode3ObjectFetch, Window::Armed),
    (State::Mode3ObjectAttributes, Window::Armed),
    (State::Mode3ObjectLow, Window::Armed),
    (State::Mode3Pixel, Window::Inside),
    (State::Mode3ObjectWait, Window::Inside),
    (State::Mode3ObjectFetch, Window::Inside),
    (State::Mode3ObjectAttributes, Window::Inside),
    (State::Mode3ObjectLow, Window::Inside),
];

/// A dot from every related pair of `ABORTED_PAIRS`' `i`th, until the netlist
/// is done with the fetch.
fn aborted_from(i: usize) {
    let (state, window) = ABORTED_PAIRS[i];
    let (l, net, g) = pair_in(state, None, window, true);
    any_dot(l, net, g);
}

/// The related pairs of the `dot_from` harnesses reach each case below: a
/// harness of its own, without the dot, as the covers took a third of
/// theirs.
// @assumes transcription-render-edge
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_covers() {
    let i: usize = kani::any();
    kani::assume(i < DOT_PAIRS.len());
    let (state, since_push, window) = DOT_PAIRS[i];
    let (l, net, g) = dot_pair(state, since_push, window);
    let last_scx = l.mixer_scx;
    let bg = &l.mode3.run.bg;
    let p = signed(bg.position);
    let related = related_but_pipeline(&l, &net, g);
    kani::cover!(
        related & l.objects_enabled & matches!(l.sleep().state, State::Mode3ObjectWait),
        "object waits for the tile"
    );
    kani::cover!(related & (g.since_push == 0), "object pushed");
    kani::cover!(
        related & (g.since_push == 2) & (g.age == 7) & (bg.fifo.len() < 7),
        "netlist's fetcher ahead"
    );
    kani::cover!(related & (l.mode3.run.objs.count >= 2), "two objects left");
    kani::cover!(related & (p == -15), "unmatched lead-in");
    kani::cover!(related & (p == -16), "lead-in restarted");
    kani::cover!(
        related & (p <= -9) & (net.scx & 7 != last_scx & 7),
        "SCX written in the lead-in"
    );
    kani::cover!(related & (p == -6), "netlist still discards");
    kani::cover!(related & (p == 160), "line drawn");
    kani::cover!(related & (bg.fifo.len() == 1) & (p > 0), "push next dot");
    kani::cover!(
        related & (window == Window::Off) & l.window_enabled,
        "the window on, WY not matched in the frame"
    );
    kani::cover!(
        related & (window == Window::Armed) & (p + 8 == i16::from(l.wx)),
        "WX in the next dot"
    );
    kani::cover!(
        related & (window == Window::Armed) & (p + 7 > i16::from(l.wx)),
        "the window on, WX passed"
    );
    kani::cover!(
        related & (window == Window::Armed) & (p == 160),
        "the line drawn, the window on and not started"
    );
    kani::cover!(
        related & (window == Window::Inside) & (g.since_push == 0),
        "object pushed in the window"
    );
    kani::cover!(
        related & (window == Window::Inside) & l.mode3.run.window.being_fetched,
        "the window's first pixel held for an object"
    );
}

/// What `expected` gives keeps what it carries over from the netlist: it
/// is its own `expected`. A pair is related if and only if its netlist is
/// `expected` of itself and `related_but_pipeline` holds, so the dot
/// harnesses, which take the netlist as `expected` gives it, cover every
/// related pair.
// @assumes transcription-render-edge
// @discharges mode3-end-background
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_expected_carries() {
    let l = any_loop();
    let g = if kani::any() {
        any_ghost()
    } else {
        any_ghost_aborted()
    };
    let net = expected(&l, &any_pipeline(), g);
    assert!(net == expected(&l, &net, g));
}

/// The latches' sprites stay related (`relation::latch_related`) through a
/// dot from a related pair, whatever the store's slots hold that holds
/// ceres's objects.
fn latches_dot(mut l: Mode3Loop, mut net: NetPipeline, g: Ghost) {
    let mut s: Latching = kani::any();
    let related = related_but_pipeline(&l, &net, g) && latch_related(&l, &net, &s, g);
    // Some pair is related, so the proof is not vacuous.
    kani::cover!(related, "a related pair");
    if related {
        let rising = quiet_inputs(&l, g, true);
        let falling = quiet_inputs(&l, g, false);
        let before = Before::of(&l);
        latch_dot(
            &mut l,
            &mut net,
            &mut s,
            kani::any(),
            kani::any(),
            rising,
            falling,
        );
        assert!(latch_related(
            &l,
            &net,
            &s,
            g.after(before, &l.sleep(), &l.mode3.run)
        ));
    }
}

/// `latches_dot` from the `i`th of `DOT_PAIRS`, as `dot_pair` builds them.
fn latches_from(i: usize) {
    let (state, since_push, window) = DOT_PAIRS[i];
    let (l, net, g) = dot_pair(state, since_push, window);
    latches_dot(l, net, g);
}

/// `latches_dot` from the `i`th of `ABORTED_PAIRS`, as `pair_in` builds them.
fn latches_aborted(i: usize) {
    let (state, window) = ABORTED_PAIRS[i];
    let (l, net, g) = pair_in(state, None, window, true);
    latches_dot(l, net, g);
}

/// `latches_dot` from the `i`th of `WINDOW_PAIRS`, as `window_pair` builds
/// them.
fn latches_in_window(i: usize) {
    let (window, object) = WINDOW_PAIRS[i];
    let (l, net, g, _) = window_pair(window, object);
    latches_dot(l, net, g);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_pixel() {
    latches_from(0);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_wait() {
    latches_from(1);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_fetch_pushed() {
    latches_from(2);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_fetch_after_push() {
    latches_from(3);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_fetch_after_two() {
    latches_from(4);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_attributes() {
    latches_from(5);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_low() {
    latches_from(6);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_high() {
    latches_from(7);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_drawn() {
    latches_from(8);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_drawn() {
    latches_from(24);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_pixel() {
    latches_from(9);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_wait() {
    latches_from(10);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_fetch_pushed() {
    latches_from(11);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_fetch_after_push() {
    latches_from(12);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_fetch() {
    latches_from(13);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_attributes() {
    latches_from(14);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_low() {
    latches_from(15);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_armed_high() {
    latches_from(16);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_inside_wait() {
    latches_from(17);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_inside_fetch_pushed() {
    latches_from(18);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_inside_fetch_after_push() {
    latches_from(19);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_inside_fetch() {
    latches_from(20);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_inside_attributes() {
    latches_from(21);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_inside_low() {
    latches_from(22);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_inside_high() {
    latches_from(23);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_window_reached() {
    latches_in_window(0);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_window_starting() {
    latches_in_window(1);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_window_starting_wait() {
    latches_in_window(2);
}

// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_window_inside() {
    latches_in_window(3);
}

/// The latches through a dot at a pixel, its fetch aborted.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_pixel() {
    latches_aborted(0);
}

/// The latches through a dot as it aborts a fetch that waits for the tile.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_wait() {
    latches_aborted(1);
}

/// The latches through a dot as it aborts a fetch that starts.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_fetch() {
    latches_aborted(2);
}

/// The latches through a dot as it aborts a fetch at the object's attributes.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_attributes() {
    latches_aborted(3);
}

/// The latches through a dot as it aborts a fetch at the object's low byte.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_low() {
    latches_aborted(4);
}

/// The latches through a dot at a pixel, its fetch aborted, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_armed_pixel() {
    latches_aborted(5);
}

/// The latches through a dot as it aborts a fetch that waits for the tile, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_armed_wait() {
    latches_aborted(6);
}

/// The latches through a dot as it aborts a fetch that starts, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_armed_fetch() {
    latches_aborted(7);
}

/// The latches through a dot as it aborts a fetch at the object's attributes, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_armed_attributes() {
    latches_aborted(8);
}

/// The latches through a dot as it aborts a fetch at the object's low byte, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_armed_low() {
    latches_aborted(9);
}

/// The latches through a dot at a pixel, its fetch aborted, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_inside_pixel() {
    latches_aborted(10);
}

/// The latches through a dot as it aborts a fetch that waits for the tile, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_inside_wait() {
    latches_aborted(11);
}

/// The latches through a dot as it aborts a fetch that starts, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_inside_fetch() {
    latches_aborted(12);
}

/// The latches through a dot as it aborts a fetch at the object's attributes, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_inside_attributes() {
    latches_aborted(13);
}

/// The latches through a dot as it aborts a fetch at the object's low byte, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_aborted_inside_low() {
    latches_aborted(14);
}

/// Ceres's first dot of the loop leaves the latches' sprites related, from
/// both sides' as they were (the scan's), the store holding ceres's
/// objects.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_start() {
    let mut l = any_loop();
    let mut net = any_pipeline();
    let mut s: Latching = kani::any();
    let mixer_scx = kani::any();
    let (rising, falling) = (any_inputs(), any_inputs());
    let starts = start_before(&l, &net)
        && ids_held(&l, &net, &s.ids, Ghost::at_rest(&l.mode3.run.bg))
        && (s.taken == s.read)
        && (s.lines < 40)
        && s.named
        && rising.clk
        && !falling.clk
        && quiet(&rising, &l)
        && quiet(&falling, &l)
        && writes(&net, &rising, &falling, l.mixer_scx);
    kani::cover!(starts, "a line's start");
    if starts {
        let before = Before::of(&l);
        latch_first_dot(
            &mut l,
            &mut net,
            &mut s,
            mixer_scx,
            kani::any(),
            rising,
            falling,
        );
        let rest = Ghost {
            age: 0,
            ..Ghost::at_rest(&l.mode3.run.bg)
        };
        assert!(latch_related(
            &l,
            &net,
            &s,
            rest.after(before, &l.sleep(), &l.mode3.run)
        ));
    }
}

/// The scan's end gives the latches' claim its store (`start_holds_ids`):
/// any list, slots and Xs.
// @assumes transcription-render-edge
#[kani::proof]
#[kani::unwind(41)]
fn netlist_mode3_latches_scanned() {
    // The loop any at all: the scan's facts say what they need of it.
    let l = Mode3Loop {
        pace: kani::any(),
        mode3: kani::any(),
        mixer_scx: kani::any(),
        objects_enabled: kani::any(),
        window_enabled: kani::any(),
        wx: kani::any(),

        wy_triggered: kani::any(),
        writes: kani::any(),
    };
    let net = any_pipeline();
    let (side, model) = any_scanned();
    let oam_x = kani::any();
    let h = kani::any();
    let odd = any_odd_latches();
    kani::cover!(
        start_scanned(&l.mode3.run.objs, &net, &side, odd, &model, &oam_x, h)
            & (l.mode3.run.objs.count == 10),
        "a full line's scan"
    );
    assert!(start_holds_ids(&l, &net, &side, odd, &model, &oam_x, h));
}

/// The scan's end leaves the two sides ready for mode 3 (`start_ready`), any
/// list, slots and Xs, wherever the registers and their latches are alike.
// @assumes transcription-render-edge
#[kani::proof]
#[kani::unwind(41)]
fn netlist_mode3_start_ready() {
    // The loop any at all: `loop_ready_to_start` says what it needs of it.
    let l = Mode3Loop {
        pace: kani::any(),
        mode3: kani::any(),
        mixer_scx: kani::any(),
        objects_enabled: kani::any(),
        window_enabled: kani::any(),
        wx: kani::any(),

        wy_triggered: kani::any(),
        writes: kani::any(),
    };
    let net = any_pipeline();
    let (side, model) = any_scanned();
    let oam_x = kani::any();
    let odd = any_odd_latches();
    let starts = start_scanned(&l.mode3.run.objs, &net, &side, odd, &model, &oam_x, 162)
        && start_before(&l, &net);
    kani::cover!(
        starts & window_live(&l) & (l.mode3.run.objs.count == 10),
        "a full line, the window armed"
    );
    kani::cover!(
        starts & l.window_enabled & !l.wy_triggered,
        "the window on, WY not matched in the frame"
    );
    assert!(start_ready(
        &l,
        &net,
        &side,
        odd,
        &model,
        &oam_x,
        kani::any(),
        kani::any()
    ));
}

/// Line 0 after the LCD is turned on leaves the two sides ready for mode 3
/// (`first_start_ready`), wherever the registers and their latches are alike.
// @assumes transcription-render-edge
#[kani::proof]
#[kani::unwind(41)]
fn netlist_mode3_first_start_ready() {
    let l = Mode3Loop {
        pace: kani::any(),
        mode3: kani::any(),
        mixer_scx: kani::any(),
        objects_enabled: kani::any(),
        window_enabled: kani::any(),
        wx: kani::any(),
        wy_triggered: kani::any(),
        writes: kani::any(),
    };
    let net = any_pipeline();
    kani::cover!(
        start_before(&l, &net) & first_pipe_at(&net, 166) & window_live(&l),
        "line 0, the window armed"
    );
    assert!(first_start_ready(&l, &net));
}

/// A dot from every related pair where the loop sleeps after a pixel.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_pixel() {
    dot_from(DOT_PAIRS[0]);
}

/// A dot from every related pair where an object's fetch waits for the tile.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_wait() {
    dot_from(DOT_PAIRS[1]);
}

/// A dot from every related pair where an object's fetch starts as ceres pushes the last.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_fetch_pushed() {
    dot_from(DOT_PAIRS[2]);
}

/// A dot from every related pair where an object's fetch starts a dot after ceres pushed the last.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_fetch_after_push() {
    dot_from(DOT_PAIRS[3]);
}

/// A dot from every related pair where an object's fetch starts.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_fetch() {
    dot_from(DOT_PAIRS[4]);
}

/// A dot from every related pair where an object's attributes are read.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_attributes() {
    dot_from(DOT_PAIRS[5]);
}

/// A dot from every related pair where an object's low byte is read.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_low() {
    dot_from(DOT_PAIRS[6]);
}

/// A dot from every related pair where an object's high byte is read.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_high() {
    dot_from(DOT_PAIRS[7]);
}

/// A dot from every related pair where the line is drawn.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_dot_drawn() {
    dot_from(DOT_PAIRS[8]);
}

/// A dot from every related pair with the window armed where the loop sleeps after a pixel.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_pixel() {
    dot_from(DOT_PAIRS[9]);
}

/// The dot after ceres drew the line, the window on and WX passed before it
/// could start.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges mode3-end-background
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_drawn() {
    dot_from(DOT_PAIRS[24]);
}

/// A dot from every related pair with the window armed where an object's fetch waits for the tile.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_wait() {
    dot_from(DOT_PAIRS[10]);
}

/// A dot from every related pair with the window armed where an object's fetch starts as ceres pushes the last.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_fetch_pushed() {
    dot_from(DOT_PAIRS[11]);
}

/// A dot from every related pair with the window armed where an object's fetch starts a dot after ceres pushed the last.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_fetch_after_push() {
    dot_from(DOT_PAIRS[12]);
}

/// A dot from every related pair with the window armed where an object's fetch starts.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_fetch() {
    dot_from(DOT_PAIRS[13]);
}

/// A dot from every related pair with the window armed where an object's attributes are read.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_attributes() {
    dot_from(DOT_PAIRS[14]);
}

/// A dot from every related pair with the window armed where an object's low byte is read.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_low() {
    dot_from(DOT_PAIRS[15]);
}

/// A dot from every related pair with the window armed where an object's high byte is read.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-armed
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_armed_high() {
    dot_from(DOT_PAIRS[16]);
}

/// A dot from every related pair inside the window where an object's fetch waits for the tile.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_inside_wait() {
    dot_from(DOT_PAIRS[17]);
}

/// A dot from every related pair inside the window where an object's fetch starts as ceres pushes the last.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_inside_fetch_pushed() {
    dot_from(DOT_PAIRS[18]);
}

/// A dot from every related pair inside the window where an object's fetch starts a dot after ceres pushed the last.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_inside_fetch_after_push() {
    dot_from(DOT_PAIRS[19]);
}

/// A dot from every related pair inside the window where an object's fetch starts.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_inside_fetch() {
    dot_from(DOT_PAIRS[20]);
}

/// A dot from every related pair inside the window where an object's attributes are read.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_inside_attributes() {
    dot_from(DOT_PAIRS[21]);
}

/// A dot from every related pair inside the window where an object's low byte is read.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_inside_low() {
    dot_from(DOT_PAIRS[22]);
}

/// A dot from every related pair inside the window where an object's high byte is read.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_inside_high() {
    dot_from(DOT_PAIRS[23]);
}

/// A dot from every related pair where the loop sleeps at a pixel, its fetch aborted.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_pixel() {
    aborted_from(0);
}

/// A dot from every related pair where the loop aborts a fetch that waits for the tile.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_wait() {
    aborted_from(1);
}

/// A dot from every related pair where the loop aborts a fetch as it starts.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_fetch() {
    aborted_from(2);
}

/// A dot from every related pair where the loop aborts a fetch at the object's attributes.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_attributes() {
    aborted_from(3);
}

/// A dot from every related pair where the loop aborts a fetch at the object's low byte.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_low() {
    aborted_from(4);
}

/// A dot from every related pair where the loop sleeps at a pixel, its fetch aborted, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_armed_pixel() {
    aborted_from(5);
}

/// A dot from every related pair where the loop aborts a fetch that waits for the tile, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_armed_wait() {
    aborted_from(6);
}

/// A dot from every related pair where the loop aborts a fetch as it starts, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_armed_fetch() {
    aborted_from(7);
}

/// A dot from every related pair where the loop aborts a fetch at the object's attributes, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_armed_attributes() {
    aborted_from(8);
}

/// A dot from every related pair where the loop aborts a fetch at the object's low byte, the window armed.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_armed_low() {
    aborted_from(9);
}

/// A dot from every related pair where the loop sleeps at a pixel, its fetch aborted, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_inside_pixel() {
    aborted_from(10);
}

/// A dot from every related pair where the loop aborts a fetch that waits for the tile, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_inside_wait() {
    aborted_from(11);
}

/// A dot from every related pair where the loop aborts a fetch as it starts, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_inside_fetch() {
    aborted_from(12);
}

/// A dot from every related pair where the loop aborts a fetch at the object's attributes, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_inside_attributes() {
    aborted_from(13);
}

/// A dot from every related pair where the loop aborts a fetch at the object's low byte, in the window.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_aborted_inside_low() {
    aborted_from(14);
}

/// A dot from every related pair with the window on, the objects on or
/// off, `window` dots after ceres's window check fired if given (0: armed, with
/// the check at WX; `INSIDE`: ten or more), any of the first nine if not;
/// the loop sleeps after a pixel, or has drawn the line, or (`object`)
/// sleeps in an object's fetch there.
fn window_dot((window, object): (Option<u8>, Option<State>)) {
    let (l, net, g, _) = window_pair(window, object);
    // The cases the pairs reach are `netlist_mode3_window_covers`'s.
    any_dot(l, net, g);
}

/// The pairs `window_dot` takes, related or not, and whether ceres's loop
/// waits a dot for SCX's discard.
fn window_pair(window: Option<u8>, object: Option<State>) -> (Mode3Loop, NetPipeline, Ghost, bool) {
    let mut l = any_loop();
    l.mode3.run.object_fetch_aborted = false;
    // At WX 0 with SCX's low bits not 0, the check fired in the line's
    // first dot and the loop waits a dot (`relation::window_delay_ok`).
    let delay = (window == Some(0)) & object.is_none() & kani::any::<bool>();
    let state = if let Some(state) = object {
        state
    } else if delay {
        State::Mode3WindowDelay
    } else if kani::any() {
        State::Mode3Pixel
    } else {
        State::HBlankStart
    };
    // The sleep's dots left as `between_dots` has them.
    let wait = if matches!(
        object,
        Some(State::Mode3ObjectAttributes | State::Mode3ObjectLow)
    ) {
        1 + i32::from(kani::any::<bool>())
    } else {
        1
    };
    l.sleep_in(state, wait);
    l.window_enabled = true;
    l.wy_triggered = true;
    let mut g = any_ghost();
    if let Some(dots) = window {
        g.window = dots;
    } else {
        kani::assume((g.window >= 1) & (g.window < INSIDE));
    }
    let p = signed(l.mode3.run.bg.position);
    if g.window == 0 {
        g.window_fine = 0;
        kani::assume((p + 7 == i16::from(l.wx)) | delay);
    }
    let net = expected(&l, &any_carried(&l, g), g);
    (l, net, g, delay)
}

/// The windows and sleeps of the `window_dot` harnesses, as `window_dot`
/// takes them.
const WINDOW_PAIRS: [(Option<u8>, Option<State>); 4] = [
    (Some(0), None),
    (None, None),
    (None, Some(State::Mode3ObjectWait)),
    (Some(INSIDE), None),
];

/// The related pairs of the `window_dot` harnesses reach each case below,
/// in a harness of its own as `netlist_mode3_dot_covers`.
// @assumes transcription-render-edge
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_window_covers() {
    let i: usize = kani::any();
    kani::assume(i < WINDOW_PAIRS.len());
    let (window, object) = WINDOW_PAIRS[i];
    let (l, net, g, delay) = window_pair(window, object);
    let waits = object == Some(State::Mode3ObjectWait);
    let p = signed(l.mode3.run.bg.position);
    let related = related_but_pipeline(&l, &net, g);
    let drawn = matches!(l.sleep().state, State::HBlankStart);
    kani::cover!(related & (g.window == 0) & !delay, "the check reaches WX");
    kani::cover!(related & delay, "the window waits for SCX's discard");
    kani::cover!(
        related & (l.wx == 0) & (g.window != 0) & (p < -7),
        "the lead-in in the window"
    );
    kani::cover!(related & g.blank, "a blank pixel drawn");
    kani::cover!(related & (g.window == 1), "the window's first dot");
    kani::cover!(related & (g.window == 6), "the window's row pushed");
    kani::cover!(related & (g.window == 9), "the start's last dot");
    kani::cover!(related & (g.window == 8) & drawn, "line drawn in the start");
    kani::cover!(related & (g.window == INSIDE) & !drawn, "in the window");
    kani::cover!(
        related & (g.window == INSIDE) & (l.mode3.run.window.tile_x == 0),
        "the window's column wrapped"
    );
    kani::cover!(
        related & (g.window == INSIDE) & drawn,
        "line drawn in the window"
    );
    kani::cover!(
        related & waits & (g.window < DRAWS_AGAIN),
        "an object at WX + 1 stops the start"
    );
    kani::cover!(
        related & waits & (g.window == 9) & !l.mode3.run.window.being_fetched,
        "an object stops the start's pixels"
    );
    kani::cover!(
        related & waits & (l.wx >= 1) & (l.wx <= 6) & (p < 0),
        "an object stops the start in the lead-in"
    );
}

/// A dot from every related pair with the window armed and ceres's check at
/// WX: the window starts.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_window_reached() {
    window_dot(WINDOW_PAIRS[0]);
}

/// A dot from every related pair in the nine dots of the window's start.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_window_starting() {
    window_dot(WINDOW_PAIRS[1]);
}

/// A dot from every related pair in the nine dots of the window's start
/// where ceres waits for the tile to fetch an object.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_window_starting_wait() {
    window_dot(WINDOW_PAIRS[2]);
}

/// A dot from every related pair in the window, past its start.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes wx0-lead-in-matches
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges mode3-window-start
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_window_inside() {
    window_dot(WINDOW_PAIRS[3]);
}

/// Any ghost in the shapes the relation takes (`relation::shaped`), with no
/// fetch that ceres aborted and the netlist runs on with.
fn any_ghost() -> Ghost {
    let mut g = any_ghost_shaped();
    g.lag = 0;
    g.runs_on = 0;
    g
}

/// Any ghost in those shapes with such a fetch.
fn any_ghost_aborted() -> Ghost {
    let g = any_ghost_shaped();
    kani::assume((g.lag != 0) | (g.runs_on != 0));
    g
}

fn any_ghost_shaped() -> Ghost {
    let g = free_ghost();
    kani::assume(
        (g.since_push <= 2)
            & (g.extra <= 2)
            & (g.age <= 7)
            & (g.window <= INSIDE)
            & (g.window_fine <= 7)
            & (g.lag <= 3)
            & (g.runs_on <= 6),
    );
    g
}

/// Any ghost.
fn free_ghost() -> Ghost {
    Ghost {
        rerun: kani::any(),
        since_push: kani::any(),
        extra: kani::any(),
        frozen: kani::any(),
        age: kani::any(),
        window: kani::any(),
        window_fine: kani::any(),
        blank: kani::any(),
        lag: kani::any(),
        runs_on: kani::any(),
    }
}

/// The CPU turns the objects on or off between two dots of mode 3, with none
/// at hand: a related pair stays related
/// (`relation::turning_objects_agrees`).
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_objects_turned() {
    let mut l = any_loop();
    let g = any_ghost();
    // Every related pair's netlist is `expected` of what it carries over
    // (`netlist_mode3_expected_carries`).
    let net = expected(&l, &any_carried(&l, g), g);
    // Some pair is taken, each way, so the proof is not vacuous.
    let taken = related(&l, &net, g) && clear_of_objects(&l, &net, g);
    kani::cover!(taken & l.objects_enabled, "the objects turned off");
    kani::cover!(taken & !l.objects_enabled, "the objects turned on");
    kani::cover!(
        taken & l.window_enabled & (g.window == INSIDE),
        "in the window"
    );
    assert!(turning_objects_agrees(&mut l, &net, g));
}

/// The CPU moves WX between two dots of mode 3, the window clear of it before
/// and after, or unable to start on the line: a related pair stays related
/// (`relation::moving_wx_agrees`).
// @assumes transcription-render-edge
// @assumes mapping-render-registers
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_wx_moved() {
    let mut l = any_loop();
    let g = any_ghost();
    // As `netlist_mode3_objects_turned` has it.
    let net = expected(&l, &any_carried(&l, g), g);
    let wx = kani::any();
    let taken = related(&l, &net, g) && clear_of_wx(&l, &net, g, wx);
    let at = signed(l.mode3.run.bg.position) + 7;
    kani::cover!(taken & !window_live(&l) & (wx != l.wx), "WX moved, unread");
    let taken = taken & window_live(&l);
    let (before, after) = (at < i16::from(l.wx), at < i16::from(wx));
    kani::cover!(taken & before & after, "WX moved, both still to come");
    kani::cover!(taken & before & !after, "WX moved behind the pixels");
    kani::cover!(taken & !before & after, "WX moved ahead, the old passed");
    kani::cover!(taken & !before & !after, "WX moved, both passed");
    assert!(moving_wx_agrees(&mut l, &net, g, wx));
}

/// Ceres lands a write of WX up to two dots before the M-cycle's end
/// (`cpu_bus::write`'s `WxDmg`), and the line's claims have it at its end. From
/// a related pair with the window on and not started, ceres's dot between the
/// two goes alike with the old WX and the new, where the old does not start the
/// window, and the new one is not at ceres's position, nor a pixel behind it, as
/// the dot starts, nor at it as the dot ends (`relation::clear_of_wx`, two dots
/// before). With the window off, or WY not matched, it does so with any two.
// @assumes transcription-render-edge
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_wx_unread() {
    let mut l = any_loop();
    let g = any_ghost();
    let net = expected(&l, &any_carried(&l, g), g);
    kani::assume(related(&l, &net, g) && (g.window == 0) & !drawn(&l.sleep()));
    let live = window_live(&l);
    let at = |l: &Mode3Loop| signed(l.mode3.run.bg.position) + 7;
    let wx = kani::any();
    let new = i16::from(wx);
    let mut early = Mode3Loop {
        mode3: l.mode3.clone(),
        wx,
        ..l
    };
    // The write is landing in the first of the dots.
    early.writes.wx_just_changed = kani::any();
    let reads: Reads = kani::any();
    let before = at(&l);
    ceres_dot(&mut l, reads.clone());
    ceres_dot(&mut early, reads);
    let after = at(&l);
    let clear = !live | (wx != 0) & (before < new) & (after < new) | (before > new + 1);
    if clear & !l.mode3.run.window.wx_triggered {
        kani::cover!(!live & (after + 1 == new), "the window unable to start");
        kani::cover!(before > new, "past the new WX");
        kani::cover!(after + 1 == new, "a pixel short of the new WX");
        kani::cover!(before != after, "a pixel drawn");
        assert!((early.pace == l.pace) & (early.mode3 == l.mode3));
    }
}

/// The CPU turns the objects off between two dots of mode 3 and ceres's loop
/// loses a fetch: a related pair is related again, the ghost following the
/// netlist from there (`relation::clearing_agrees`). `early` lands before the
/// M-cycle's third dot, the rest before its fourth.
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_fetch_aborted() {
    let mut l = any_loop();
    l.mode3.run.object_fetch_aborted = false;
    let g = any_ghost();
    let net = expected(&l, &any_carried(&l, g), g);
    let early: bool = kani::any();
    let taken = related(&l, &net, g) && clearing_taken(&l, &net, g, early);
    kani::cover!(taken & early, "landed early");
    kani::cover!(taken & !early, "landed with the rest");
    kani::cover!(taken & (g.window == INSIDE), "in the window");
    assert!(clearing_agrees(&mut l, &net, g, early));
}

/// OAM's latches through the same landing (`relation::clearing_keeps_latches`).
// @assumes transcription-render-edge
// @assumes mapping-lcdc-write
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_latches_landed() {
    let mut l = any_loop();
    l.mode3.run.object_fetch_aborted = false;
    let g = any_ghost();
    let net = expected(&l, &any_carried(&l, g), g);
    let s: Latching = kani::any();
    let early: bool = kani::any();
    kani::cover!(
        related(&l, &net, g)
            && clearing_taken(&l, &net, g, early)
            && latch_related(&l, &net, &s, g),
        "a fetch aborted"
    );
    assert!(clearing_keeps_latches(&mut l, &net, &s, g, early));
}

/// Ceres's first dot of the loop, from the netlist's state before it.
// @assumes transcription-render-edge
// @assumes mapping-mode3-start
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
#[kani::proof]
#[kani::unwind(12)]
fn netlist_mode3_start() {
    let mut l = any_loop();
    let mut net = any_pipeline();
    assert!(start_agrees(
        &mut l,
        &mut net,
        kani::any(),
        kani::any(),
        any_inputs(),
        any_inputs()
    ));
}

/// Every pair related near any X is one the dot harnesses take: from any
/// loop, netlist and ghost, `relation::related_near` holds only in the
/// shapes they build (`any_loop`, `any_ghost`, `any_carried`), with the loop's sleep and window
/// one of `DOT_PAIRS`' or `WINDOW_PAIRS`', whose harnesses take each; and the
/// inputs `relation::quiet` takes are `quiet_inputs`'. So together they prove
/// a dot from every related pair, with any inputs (lean/'s `KaniMode3DotAt`).
/// The same holds of the pairs `relation::start_before` takes and the
/// start's harness (lean/'s `KaniMode3Start`).
// @assumes transcription-render-edge
#[kani::proof]
#[kani::unwind(26)]
fn netlist_mode3_dot_split() {
    let l = Mode3Loop {
        pace: kani::any(),
        mode3: kani::any(),
        mixer_scx: kani::any(),
        objects_enabled: kani::any(),
        window_enabled: kani::any(),
        wx: kani::any(),

        wy_triggered: kani::any(),
        writes: kani::any(),
    };
    let net = any_pipeline();
    let g = free_ghost();
    if related_near(&l, &net, g, kani::any()) {
        assert!(
            built(&l, g),
            "the loop and the ghost are `any_loop`'s and `any_ghost`'s"
        );
        assert!(
            carried(&l, &net, g),
            "the netlist is `expected` of `any_carried`'s"
        );
        let mut taken = false;
        let mut i = 0;
        while i < DOT_PAIRS.len() {
            taken |= in_dot_pair(&l, g, DOT_PAIRS[i]);
            i += 1;
        }
        let mut i = 0;
        while i < WINDOW_PAIRS.len() {
            taken |= in_window_pair(&l, g, WINDOW_PAIRS[i]);
            i += 1;
        }
        let mut i = 0;
        while i < ABORTED_PAIRS.len() {
            taken |= in_aborted_pair(&l, g, ABORTED_PAIRS[i]);
            i += 1;
        }
        assert!(taken, "a harness takes the pair");
    }
    if start_before(&l, &net) {
        assert!(
            built(&l, Ghost::at_rest(&l.mode3.run.bg)),
            "the loop is `any_loop`'s"
        );
    }
    let i = any_inputs();
    if quiet(&i, &l) {
        assert!(quiet_built(&l, &i), "the inputs are `quiet_inputs`'");
    }
}

/// The loop as `any_loop` builds it, the ghost as `any_ghost` does.
fn built(l: &Mode3Loop, g: Ghost) -> bool {
    let w = &l.mode3.run.window;
    let objs = &l.mode3.run.objs;
    (g.since_push <= 2)
        & (g.extra <= 2)
        & (g.age <= 7)
        & (g.window <= INSIDE)
        & (g.window_fine <= 7)
        & (objs.count <= objs.found)
        & (objs.found <= 10)
        & l.mode3.run.bg.fifo.sound()
        & (g.lag <= 3)
        & (g.runs_on <= 6)
        & !l.mode3.run.objects_turned_on
        & !w.started_after_line
        & !w.wx_166_interrupt_glitch
        & !l.writes.window_enable_pending
        & !w.wy_just_checked
        & !l.writes.wx_just_changed
        & !w.cgb_wx_glitch
}

/// The netlist is `expected` of a netlist `any_carried` builds: `net` with
/// the window's flip-flops at rest.
fn carried(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    let c = NetPipeline {
        pyco: false,
        nunu: false,
        nopa: false,
        in_window: false,
        win_x: 0,
        rydy: false,
        sovy: false,
        ..*net
    };
    let armed = window_live(l);
    (!armed | (g.window == 0) | (c.wx == l.wx))
        & (armed | !c.sary)
        & (c.wy_latch == armed)
        & !c.inputs.clk
        & quiet_built_but_objects(l, &c.inputs)
        & (*net == expected(l, &c, g))
}

/// The inputs as `quiet_inputs` builds them, but for the clock.
fn quiet_built(l: &Mode3Loop, i: &EdgeInputs) -> bool {
    quiet_built_but_objects(l, i) & ((i.lcdc & LCDC_OBJ_EN != 0) == l.objects_enabled)
}

/// The inputs as `any_carried` builds the last dot's: the objects' bit any.
fn quiet_built_but_objects(l: &Mode3Loop, i: &EdgeInputs) -> bool {
    !i.ppu_reset
        & !i.hard_reset
        & !i.line_start
        & !i.stop_scan
        & !i.ceno
        & ((i.lcdc & LCDC_WIN_EN != 0) == l.window_enabled)
        & (!window_live(l) | !i.mode1)
}

/// No fetch that ceres aborted and the netlist runs on with.
const fn settled(l: &Mode3Loop, g: Ghost) -> bool {
    !l.mode3.run.object_fetch_aborted & (g.lag == 0) & (g.runs_on == 0)
}

/// `aborted_from` builds the loop and the ghost for `pair`.
fn in_aborted_pair(l: &Mode3Loop, g: Ghost, (state, window): (State, Window)) -> bool {
    !l.objects_enabled & ((g.lag != 0) | (g.runs_on != 0)) & in_pair(l, g, (state, None, window))
}

/// `dot_pair` builds the loop and the ghost for `pair`.
fn in_dot_pair(l: &Mode3Loop, g: Ghost, pair: (State, Option<u8>, Window)) -> bool {
    settled(l, g) & in_pair(l, g, pair)
}

/// The sleep and the window are `pair`'s, as `pair_in` builds them.
fn in_pair(
    l: &Mode3Loop,
    g: Ghost,
    (state, since_push, window): (State, Option<u8>, Window),
) -> bool {
    let w = &l.mode3.run.window;
    let on = window != Window::Off;
    let inside = window == Window::Inside;
    let two_dots = matches!(state, State::Mode3ObjectAttributes | State::Mode3ObjectLow);
    (l.sleep().state == state)
        & (l.window_enabled | !on)
        & (l.wy_triggered == on)
        & ((window != Window::Armed) | off_wx(l))
        & (w.wx_triggered == inside)
        & (inside | !w.being_fetched)
        & ((l.sleep().wait == 1) | two_dots & (l.sleep().wait == 2))
        & match since_push {
            Some(since) => g.since_push == since,
            None => true,
        }
        & if inside {
            g.window == INSIDE
        } else {
            (g.window == 0) & (g.window_fine == 0)
        }
}

/// `window_pair` builds the loop and the ghost for `pair`.
fn in_window_pair(l: &Mode3Loop, g: Ghost, (window, object): (Option<u8>, Option<State>)) -> bool {
    let state = l.sleep().state;
    let delay = (window == Some(0)) & object.is_none() & (state == State::Mode3WindowDelay);
    let two_dots = matches!(
        object,
        Some(State::Mode3ObjectAttributes | State::Mode3ObjectLow)
    );
    let p = signed(l.mode3.run.bg.position);
    (match object {
        Some(sleep) => state == sleep,
        None => delay | (state == State::Mode3Pixel) | (state == State::HBlankStart),
    }) & settled(l, g)
        & ((l.sleep().wait == 1) | two_dots & (l.sleep().wait == 2))
        & l.window_enabled
        & l.wy_triggered
        & match window {
            Some(dots) => g.window == dots,
            None => (g.window >= 1) & (g.window < INSIDE),
        }
        & ((g.window != 0) | (g.window_fine == 0) & ((p + 7 == i16::from(l.wx)) | delay))
}

use {
    super::relation::rest::{
        end_agrees, first_pipe_at, first_start_ready, hblank_agrees, hblank_rest, pipe_at,
        reset_rest, scan_agrees,
    },
    crate::ppu::display::objects::relation::{
        CeresSide, Line, NetSide, first_agrees, first_side_at, first_side_ends, off_agrees,
    },
    ceres_netlist::{oam::NetOamLatches, oam_scan::NetScan},
};

/// An edge of HBlank or VBlank (`relation::hblank_agrees`): out of mode 3,
/// with no line start and no stop, the pipeline rests.
// @assumes transcription-render-edge
// @discharges pipeline-rests
#[kani::proof]
#[kani::unwind(12)]
fn netlist_rest_hblank() {
    let p = any_pipeline();
    let i = any_inputs();
    kani::cover!(hblank_rest(&p) & i.mode1, "VBlank");
    kani::cover!(
        hblank_rest(&p) & p.voga & (p.px == 167),
        "HBlank after mode 3"
    );
    assert!(hblank_agrees(p, i));
}

/// The LCD off (`relation::rest::off_agrees`): from any scan, the pipeline
/// out of mode 3 in the scan's, HBlank's, VBlank's or the reset's shape,
/// the line's dot under the LCD's reset leaves the scan reset and the
/// pipeline as the reset holds it, at every dot it stays off.
// @assumes transcription-render-edge
// @discharges pipeline-resets
// @assumes lcd-off-in-mode3
// @assumes mapping-lcd-switch-dot
#[kani::proof]
#[kani::unwind(12)]
fn netlist_rest_reset() {
    let p = any_pipeline();
    let mut slots = [None; 10];
    for slot in &mut slots {
        *slot = kani::any::<bool>().then(kani::any);
    }
    let net = NetSide {
        scan: NetScan {
            start_scan: kani::any(),
            anel: kani::any(),
            scanning: kani::any(),
            ceno: kani::any(),
            index: kani::any(),
            byba: kani::any(),
            doba: kani::any(),
            not_saving: kani::any(),
            count: kani::any(),
        },
        latches: NetOamLatches {
            first: kani::any(),
            second: kani::any(),
        },
        scanned: kani::any(),
        slots,
    };
    let at = kani::any();
    kani::cover!(hblank_rest(&p), "turned off in HBlank or VBlank");
    kani::cover!(pipe_at(&p, at) & !p.mode3, "turned off in the scan");
    kani::cover!(reset_rest(&p), "held off");
    kani::cover!(first_pipe_at(&p, at) & !p.mode3, "turned off on line 0");
    assert!(off_agrees(
        net,
        p,
        kani::any(),
        at,
        kani::any(),
        kani::any()
    ));
}

/// Line 0's scan's side at mode 3's start is the ended scan's
/// (`objects::relation::first_side_ends`).
// @discharges pipeline-first-line
#[kani::proof]
#[kani::unwind(12)]
fn netlist_first_side_ends() {
    let mut slots = [None; 10];
    for slot in &mut slots {
        *slot = kani::any::<bool>().then(kani::any);
    }
    let net = NetSide {
        scan: NetScan {
            start_scan: kani::any(),
            anel: kani::any(),
            scanning: kani::any(),
            ceno: kani::any(),
            index: kani::any(),
            byba: kani::any(),
            doba: kani::any(),
            not_saving: kani::any(),
            count: kani::any(),
        },
        latches: NetOamLatches {
            first: kani::any(),
            second: kani::any(),
        },
        scanned: kani::any(),
        slots,
    };
    kani::cover!(first_side_at(&net, 166), "line 0's side at mode 3's start");
    assert!(first_side_ends(&net));
}

/// Line 0 after the LCD is turned on, edge by edge
/// (`objects::relation::first_agrees`): from the reset's (`h = 0`), the
/// scan's side and the pipeline take line 0's shapes at each edge, to the
/// pipeline as `before_start` has it at `166`, mode 3's start.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes transcription-render-edge
// @discharges pipeline-first-line
#[kani::proof]
#[kani::unwind(12)]
fn netlist_first_line_edge() {
    let mut slots = [None; 10];
    for slot in &mut slots {
        *slot = kani::any::<bool>().then(kani::any);
    }
    let net = NetSide {
        scan: NetScan {
            start_scan: kani::any(),
            anel: kani::any(),
            scanning: kani::any(),
            ceno: kani::any(),
            index: kani::any(),
            byba: kani::any(),
            doba: kani::any(),
            not_saving: kani::any(),
            count: kani::any(),
        },
        latches: NetOamLatches {
            first: kani::any(),
            second: kani::any(),
        },
        scanned: kani::any(),
        slots,
    };
    let p = any_pipeline();
    let h: i32 = kani::any();
    let shaped = first_side_at(&net, h) & first_pipe_at(&p, h);
    kani::cover!(shaped & (h == 0), "the reset's fall");
    kani::cover!(shaped & (h == 157), "mode 3's rise");
    kani::cover!(shaped & (h == 165), "mode 3's start");
    assert!(first_agrees(
        net,
        NetOamLatches {
            first: kani::any(),
            second: kani::any(),
        },
        p,
        kani::any(),
        h,
        Line {
            ly: kani::any(),
            tall: kani::any(),
        },
        kani::any(),
        kani::any()
    ));
}

/// Mode 3's end with the window off (`relation::end_agrees`): from every
/// related pair where the line is drawn, the stop and the rise after it
/// leave the pipeline at rest.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @discharges pipeline-rests
#[kani::proof]
#[kani::unwind(12)]
fn netlist_rest_end() {
    let (l, net, g) = dot_pair(State::HBlankStart, None, Window::Off);
    let related = related_but_pipeline(&l, &net, g);
    kani::cover!(related, "a related pair, the line drawn");
    if related {
        let rising = quiet_inputs(&l, g, true);
        let falling = quiet_inputs(&l, g, false);
        assert!(end_agrees(
            &l,
            net,
            g,
            kani::any(),
            rising,
            falling,
            any_inputs()
        ));
    }
}

/// Mode 3's end in the window (`relation::end_agrees`), from the pairs of
/// the `window_dot` harnesses where the line is drawn.
// @assumes transcription-render-edge
// @assumes mapping-scx-write
// @assumes mode3-hooks-keep-pace
// @assumes lead-in-objects
// @discharges pipeline-rests
#[kani::proof]
#[kani::unwind(12)]
fn netlist_rest_end_window() {
    let i: usize = kani::any();
    kani::assume(i < WINDOW_PAIRS.len());
    let (window, object) = WINDOW_PAIRS[i];
    kani::assume(object.is_none());
    let (l, net, g, _) = window_pair(window, object);
    kani::assume(matches!(l.sleep().state, State::HBlankStart));
    let related = related_but_pipeline(&l, &net, g);
    kani::cover!(related, "a related pair, the line drawn in the window");
    if related {
        let rising = quiet_inputs(&l, g, true);
        let falling = quiet_inputs(&l, g, false);
        assert!(end_agrees(
            &l,
            net,
            g,
            kani::any(),
            rising,
            falling,
            any_inputs()
        ));
    }
}

/// An edge of the scan (`relation::scan_agrees`): from the line's end to
/// mode 3's rise and `before_start`, the pipeline at each edge as
/// `relation::pipe_at` has it.
// @assumes transcription-render-edge
// @assumes scan-outputs
// @discharges pipeline-rests
#[kani::proof]
#[kani::unwind(12)]
fn netlist_rest_scan() {
    let p = any_pipeline();
    let h: i32 = kani::any();
    kani::cover!(pipe_at(&p, h) & (h == -7), "the line starts");
    kani::cover!(pipe_at(&p, h) & (h == 100), "the scan");
    kani::cover!(pipe_at(&p, h) & (h == 161), "before_start next");
    assert!(scan_agrees(p, h, kani::any()));
}

/// Ceres's background where mode 3 leaves it (`relation::rest::
/// drawn_agrees`), from every related pair where the line is drawn, with
/// the window off.
// @assumes transcription-render-edge
// @discharges ceres-drawn-rests
#[kani::proof]
#[kani::unwind(12)]
fn ceres_drawn_rests() {
    let (l, net, g) = dot_pair(State::HBlankStart, None, Window::Off);
    kani::cover!(
        related_but_pipeline(&l, &net, g),
        "a related pair, the line drawn"
    );
    assert!(super::relation::rest::drawn_agrees(&l, &net, g));
}

/// The same in the window, from the `window_dot` harnesses' pairs where the
/// line is drawn.
// @assumes transcription-render-edge
// @assumes lead-in-objects
// @discharges ceres-drawn-rests
#[kani::proof]
#[kani::unwind(12)]
fn ceres_drawn_rests_window() {
    let i: usize = kani::any();
    kani::assume(i < WINDOW_PAIRS.len());
    let (window, object) = WINDOW_PAIRS[i];
    kani::assume(object.is_none());
    let (l, net, g, _) = window_pair(window, object);
    kani::assume(matches!(l.sleep().state, State::HBlankStart));
    kani::cover!(
        related_but_pipeline(&l, &net, g),
        "a related pair, the line drawn in the window"
    );
    assert!(super::relation::rest::drawn_agrees(&l, &net, g));
}

use super::relation::rest::scan_keeps_xs;

/// The pipeline beside the store's saves (`relation::rest::scan_keeps_xs`):
/// whatever X the scan saves, the pipeline keeps `pipe_at`'s shapes and
/// `before_start`, and its edges keep the X but at the line's start.
// @assumes transcription-render-edge
// @discharges store-saves-x
#[kani::proof]
#[kani::unwind(12)]
fn netlist_rest_scan_xs() {
    let p = any_pipeline();
    let h: i32 = kani::any();
    kani::cover!(pipe_at(&p, h) & (h == -6), "the line starts");
    kani::cover!(pipe_at(&p, h) & (h == 162), "before_start");
    assert!(scan_keeps_xs(p, h, kani::any(), kani::any()));
}

/// Ceres's window where mode 3 leaves it (`relation::rest::
/// drawn_window_agrees`), from every related pair where the line is drawn,
/// with the window off.
// @assumes transcription-render-edge
// @discharges ceres-window-between-lines
#[kani::proof]
#[kani::unwind(12)]
fn ceres_drawn_window_off() {
    let (l, net, g) = dot_pair(State::HBlankStart, None, Window::Off);
    kani::cover!(
        related_but_pipeline(&l, &net, g),
        "a related pair, the line drawn"
    );
    assert!(super::relation::rest::drawn_window_agrees(&l, &net, g));
}

/// The same in the window, from the `window_dot` harnesses' pairs where the
/// line is drawn.
// @assumes transcription-render-edge
// @assumes lead-in-objects
// @discharges ceres-window-between-lines
#[kani::proof]
#[kani::unwind(12)]
fn ceres_drawn_window_on() {
    let i: usize = kani::any();
    kani::assume(i < WINDOW_PAIRS.len());
    let (window, object) = WINDOW_PAIRS[i];
    kani::assume(object.is_none());
    let (l, net, g, _) = window_pair(window, object);
    kani::assume(matches!(l.sleep().state, State::HBlankStart));
    kani::cover!(
        related_but_pipeline(&l, &net, g),
        "a related pair, the line drawn in the window"
    );
    assert!(super::relation::rest::drawn_window_agrees(&l, &net, g));
}

use super::relation::rest::{wy_edge_agrees, wy_reset_agrees};

/// An edge of any pipeline on the window's WY match
/// (`relation::rest::wy_edge_agrees`): SARY as hclk rises, REJO from it.
// @assumes transcription-render-edge
// @discharges pipeline-window-frame
#[kani::proof]
#[kani::unwind(12)]
fn netlist_wy_edge() {
    let p = any_pipeline();
    let i = any_inputs();
    let rises = !p.inputs.hclk & i.hclk & !i.ppu_reset;
    kani::cover!(rises & !p.sary & !i.mode1 & p.mode3, "hclk rises in mode 3");
    kani::cover!(rises & p.sary & i.mode1, "in VBlank, WY matched");
    assert!(wy_edge_agrees(p, i));
}

/// Under the PPU's reset (`relation::rest::wy_reset_agrees`): none.
// @assumes transcription-render-edge
// @discharges pipeline-window-frame
#[kani::proof]
#[kani::unwind(12)]
fn netlist_wy_reset() {
    let p = any_pipeline();
    let i = any_inputs();
    kani::cover!(i.ppu_reset & p.wy_latch, "WY matched as the reset comes");
    assert!(wy_reset_agrees(p, i));
}

/// A related pair within the budget has the line within its bound
/// (`relation::length::budget_bounds`), and a dot of ceres's loop from it
/// keeps the line's length within the budget
/// (`relation::length::dot_keeps_budget`), whatever the lead-in's restarts
/// so far.
fn length_from(l: Mode3Loop, net: &NetPipeline, g: Ghost) {
    let restarts: u8 = kani::any();
    let within =
        related_but_pipeline(&l, net, g) & super::relation::length::within_budget(&l, restarts);
    kani::cover!(within, "a related pair within the budget");
    kani::cover!(
        within & (restarts == 0) & (l.mode3.run.objs.count < l.mode3.run.objs.found),
        "an object left behind, the lead-in not restarted"
    );
    assert!(
        super::relation::length::budget_bounds(&l, net, g, restarts),
        "the line outgrows its budget's bound"
    );
    assert!(
        super::relation::related_runs(&l, net, g),
        "a related pair's mode 3 has stopped"
    );
    assert!(super::relation::length::dot_keeps_budget(
        l,
        net,
        g,
        kani::any(),
        kani::any(),
        restarts
    ));
}

/// The line's length through a dot of `dot_from`'s pairs from `from` to
/// `to`.
fn length_dot(from: usize, to: usize) {
    let i: usize = kani::any();
    kani::assume((from <= i) & (i < to));
    let (state, since_push, window) = DOT_PAIRS[i];
    let (l, net, g) = dot_pair(state, since_push, window);
    length_from(l, &net, g);
}

/// The line's length through a dot of `dot_from`'s pairs with the window
/// off.
// @assumes lead-in-restarts-few
// @assumes transcription-render-edge
// @discharges dmg-lines-not-cut
#[kani::proof]
#[kani::unwind(12)]
fn ceres_mode3_length_off() {
    length_dot(0, 9);
}

/// The line's length through a dot of `dot_from`'s pairs with the window
/// armed.
// @assumes lead-in-restarts-few
// @assumes transcription-render-edge
// @discharges dmg-lines-not-cut
#[kani::proof]
#[kani::unwind(12)]
fn ceres_mode3_length_armed() {
    length_dot(9, 17);
}

/// The line's length through a dot of `dot_from`'s pairs inside the
/// window.
// @assumes lead-in-restarts-few
// @assumes transcription-render-edge
// @discharges dmg-lines-not-cut
#[kani::proof]
#[kani::unwind(12)]
fn ceres_mode3_length_inside() {
    length_dot(17, DOT_PAIRS.len());
}

/// The line's length through a dot of `window_dot`'s pairs, the window's
/// start.
// @assumes lead-in-restarts-few
// @assumes transcription-render-edge
// @discharges dmg-lines-not-cut
#[kani::proof]
#[kani::unwind(12)]
fn ceres_mode3_length_window() {
    let i: usize = kani::any();
    kani::assume(i < WINDOW_PAIRS.len());
    let (window, object) = WINDOW_PAIRS[i];
    let (l, net, g, _) = window_pair(window, object);
    length_from(l, &net, g);
}

/// The line's length through the loop's first dot.
// @assumes transcription-render-edge
// @discharges dmg-lines-not-cut
#[kani::proof]
#[kani::unwind(12)]
fn ceres_mode3_length_start() {
    let l = any_loop();
    let net = any_pipeline();
    kani::cover!(
        super::relation::start_before(&l, &net) & (l.sleep().cfl == super::relation::length::START),
        "a start"
    );
    assert!(super::relation::length::start_keeps_budget(
        l,
        &net,
        kani::any(),
        kani::any()
    ));
}

/// The line's length through line 0's first dot after the LCD is turned on.
// @assumes transcription-render-edge
// @discharges dmg-lines-not-cut
#[kani::proof]
#[kani::unwind(12)]
fn ceres_mode3_length_first_line() {
    let l = any_loop();
    let net = any_pipeline();
    kani::cover!(
        super::relation::start_before(&l, &net)
            & (l.sleep().cfl == super::relation::length::START + 2),
        "line 0's start"
    );
    assert!(super::relation::length::first_start_keeps_budget(
        l,
        &net,
        kani::any(),
        kani::any()
    ));
}
