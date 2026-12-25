//! Mode 3's pipeline against the netlist's (`bisim.rs`).
//!
//! Ceres's mode 3 loop runs a dot's work in the dot's first half dot (odd
//! `h`); the netlist's pipeline (`ceres_netlist::render_edge`) takes its two
//! edges, the clock rising at odd `h` and falling at even `h`. After both,
//! the netlist's background is a function of ceres's (`pipeline_at`): its
//! fetcher's count, its first fetch's flip-flops and its fine scroll follow
//! from the FIFO's length, which counts the dots of each tile; the pixel
//! counter, and the fine scroll's discard, follow from the position. Neither
//! depends on SCX: ceres's lead-in compares SCX's low bits with the position
//! two dots before the netlist's fine scroll compares them with its count,
//! and spends the two dots after its match at positions -7 and -6, which
//! the netlist spends discarding.
//!
//! SCX can change between the two compares. Ceres's mixer takes a write a
//! dot before the netlist's latch does (`mapping-scx-write`), so each of the
//! netlist's compares uses the SCX ceres's compared with: after ceres's dot,
//! the latch holds the mixer's SCX of the dot before, and takes this dot's in
//! the next. The relation keeps the two compares the netlist still has to
//! make, and that they come out as ceres's did (`reachable`).
//!
//! Objects shift the netlist's pixels against ceres's: ceres stops for one
//! as its position plus 8 reaches its X, the netlist's pixel counter (6
//! ahead) two dots later; the netlist's pixels then stand still while its
//! fetcher counts on, and go on two dots after ceres's push. `Ghost` keeps
//! what neither side holds of that, `Ghost::after` follows it from ceres's
//! dot, and `expected` is the netlist's pipeline from both: the background
//! at the position plus the pixels the netlist drew past, its fetcher at its
//! age, and its sprite fetch locked to ceres's reads. The rules were fitted
//! on joined dumps of both (35.5 million dots of 103 ROMs) before Kani
//! checked them.
//!
//! Ceres's side is its mode 3 loop itself (`mode3::mode3`), on the display's
//! pace (`Mode3Loop`): the loop runs all of the window's logic itself (its
//! check, its start, its pixel insertion, the glitches its fetcher's step
//! takes). Its hooks cannot change the pace (`Mode3Ppu`): the fetcher's read
//! and the object's push leave any tile in the fetcher, which the loop
//! pushes onto the FIFO, and the object's reads and the pixels' mixing do
//! nothing.
//! The window is off, armed, starting or started (`WindowPhase`,
//! `window_agrees`). Armed, ceres's check compares WX with its position plus
//! 7, the netlist's with its pixel counter (6 ahead) at the dot's rise, and
//! neither matches before ceres's check reaches WX. Then ceres clears its
//! FIFO and fetches the window's first tile for six dots, its position
//! held; the netlist draws one more pixel, holds its pixels for six dots as
//! its fetcher restarts and counts, and restarts its fine scroll with its
//! fetcher in the eighth dot (`window_starting`). From the tenth dot the
//! netlist's pipeline is the background's at ceres's position again, in the
//! window (`window_inside`). The ghost counts the dots and keeps the fine
//! scroll's count the start found, and the objects' history: an object
//! fetched just before the start holds the netlist in its first two dots,
//! and from its seventh an object stops ceres as outside the window.
//! At WX 0 the window starts in the line's first dot, before SCX's discard
//! unless SCX's low bits are 0: ceres waits a dot and then runs its lead-in
//! in the window (`in_lead`), as the netlist runs its fine scroll; with SCX's
//! low bits at 7 ceres inserts a blank pixel before its last pixel, which
//! the netlist counts as one of its tile (the ghost's `blank`).
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the steps yet (Charon does not take them)"
    )
)]
#![expect(
    clippy::option_if_let_else,
    clippy::manual_range_contains,
    reason = "Aeneas takes neither closures nor ranges"
)]

use {
    super::{Background, Popped},
    crate::ppu::{
        PX_WIDTH,
        display::{
            Mode3, Mode3Events, Mode3Run, Mode3Writes, Pace,
            bus::ReadOutputs,
            fetcher::{Fetcher, FetcherStep},
            fifo::Item,
            mode3::{self, Mode3Flow, Mode3Ppu},
            pos,
            state::State,
        },
    },
    ceres_netlist::render_edge::{
        EdgeInputs, NO_X, NetFetcher, NetPipeline, NetSpriteFetch, SLOTS,
    },
};

mod ghost;
mod latches;

pub(crate) use latches::ids_at_rest;
mod objects;
mod pipeline;
mod window;
mod writes;

#[cfg(any(kani, test))]
pub(crate) use latches::*;
pub(crate) use {
    ghost::*,
    objects::clear_of_objects,
    pipeline::*,
    window::*,
    writes::{quiet, writes},
};
#[cfg_attr(
    not(test),
    expect(clippy::wildcard_imports, reason = "the check's parts share its items")
)]
use {objects::*, writes::*};

/// Ceres's mode 3 loop on the display's pace and mode 3's state alone: the
/// loop runs all of the window's logic itself (its check, its start, its
/// pixel insertion, the glitches its fetcher's step takes); the hooks read
/// mode 3's state and cannot change it (`Mode3Ppu`). Here the fetcher's read and the object's
/// push (the hooks that change what the fetcher holds) leave the tile the
/// dot's input has for each (`Reads`), which the loop pushes onto the FIFO:
/// the proofs take any, so they hold for whatever the PPU's reads find. The
/// other hooks do nothing, and no pixel is drawn.
///
/// Its pace is the state machine's, which sleeps in `State::Mode3` a dot at a
/// time while the loop counts its own sleep (`Mode3::resume`, `Mode3::wait`);
/// the relation takes the loop's sleep as one (`sleep`), as SameBoy counts
/// it.
#[cfg_attr(test, derive(Clone))]
pub(crate) struct Mode3Loop {
    pub pace: Pace,
    pub mode3: Mode3,
    /// SCX as the pixel mixer sees it, LCDC's object and window enables, and
    /// WX.
    pub mixer_scx: u8,
    pub objects_enabled: bool,
    pub window_enabled: bool,
    pub wx: u8,
    /// WY's match in the frame (`wy::WyMatch`), which the loop reads alone.
    pub wy_triggered: bool,
    /// The CPU's writes landing that the loop reads (`Mode3Writes`).
    pub writes: Mode3Writes,
}

impl Mode3Loop {
    /// Runs the loop from `resume`, its hooks beside the pace, the PPU's
    /// reads in the dot `reads`.
    pub(crate) fn run(&mut self, resume: State, reads: Reads) -> Mode3Flow {
        let mut hooks = self.hooks(reads);
        // What the reads write on the bus is not the relation's
        // (`ReadOutputs`): its hooks stub the reads.
        let mut out = ReadOutputs::NONE;
        mode3::mode3(&mut hooks, &(), &mut self.mode3, resume, &mut out)
    }

    /// A dot of mode 3 (`mode3::dot`), the PPU's reads in it `reads`, with
    /// no write since the last (the cosimulation makes them on the loop's
    /// state, `Mode3::take`).
    fn dot(&mut self, reads: Reads) -> Mode3Flow {
        let mut hooks = self.hooks(reads);
        let mut out = ReadOutputs::NONE;
        mode3::dot(
            &mut hooks,
            &(),
            &mut self.mode3,
            Mode3Events::default(),
            &mut out,
        )
    }

    const fn hooks(&self, reads: Reads) -> Hooks {
        Hooks {
            reads,
            mixer_scx: self.mixer_scx,
            objects_enabled: self.objects_enabled,
            window_enabled: self.window_enabled,
            wx: self.wx,
            wy_triggered: self.wy_triggered,
            writes: self.writes,
        }
    }

    /// The loop's sleep, as one (SameBoy's): in mode 3, the loop's point
    /// and its dots left, and the line's length as it is when the sleep
    /// ends; outside it (the line drawn, or not started), the pace. In
    /// mode 3 the pace counts the dots as they pass, so the length less
    /// the dots left is the pace's.
    pub(crate) const fn sleep(&self) -> Pace {
        let p = &self.pace;
        let (state, wait, cfl) = if matches!(p.state, State::Mode3) {
            let left = self.mode3.wait.wrapping_add(p.wait).wrapping_sub(1);
            (
                self.mode3.resume,
                left,
                p.cfl.wrapping_sub(p.wait).wrapping_add(left),
            )
        } else {
            (p.state, p.wait, p.cfl)
        };
        Pace {
            state,
            wait,
            cfl,
            scan_index: p.scan_index,
            size_change: p.size_change,
        }
    }

    /// The loop sleeps in `state` with `wait` dots left, a point of mode
    /// 3's loop (between two dots), or the pace's.
    #[cfg(any(kani, test))]
    pub(crate) fn sleep_in(&mut self, state: State, wait: i32) {
        if in_loop(state) {
            // The line's length, as `sleep` has it, stays what it was.
            self.pace.cfl = self.pace.cfl.wrapping_sub(wait).wrapping_add(1);
            self.pace.state = State::Mode3;
            self.pace.wait = 1;
            self.mode3.sleep(state, wait);
        } else {
            self.pace.state = state;
            self.pace.wait = wait;
        }
    }
}

/// A point of mode 3's loop, which counts its sleep itself.
#[cfg(any(kani, test))]
pub(crate) const fn in_loop(state: State) -> bool {
    matches!(
        state,
        State::Mode3WindowDelay
            | State::Mode3ObjectWait
            | State::Mode3ObjectFetch
            | State::Mode3ObjectAttributes
            | State::Mode3ObjectLow
            | State::Mode3ObjectHigh
            | State::Mode3Pixel
    )
}

/// What the fetcher holds after the PPU's reads in a dot: its tile read
/// (`Mode3Ppu::fetcher_read`), and the object's push (`push_object`). A
/// dot's loop takes each at most once: each read ends the dot, and the
/// push is the dot's first step (it resumes the loop).
#[derive(Clone)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) struct Reads {
    pub read: Fetcher,
    pub pushed: Fetcher,
}

impl Reads {
    /// Reads that leave the fetcher as it is.
    #[cfg(test)]
    pub(crate) fn keeping(f: &Fetcher) -> Self {
        Self {
            read: f.clone(),
            pushed: f.clone(),
        }
    }
}

/// The loop's hooks: its registers, and the reads they leave in the
/// fetcher they are given.
struct Hooks {
    reads: Reads,
    mixer_scx: u8,
    objects_enabled: bool,
    window_enabled: bool,
    wx: u8,
    wy_triggered: bool,
    writes: Mode3Writes,
}

impl Mode3Ppu for Hooks {
    type Memory = ();

    fn objects_enabled(&self) -> bool {
        self.objects_enabled
    }

    fn mixer_scx(&self) -> u8 {
        self.mixer_scx
    }

    fn window_enabled(&self) -> bool {
        self.window_enabled
    }

    fn wx(&self) -> u8 {
        self.wx
    }

    fn wy_triggered(&self) -> bool {
        self.wy_triggered
    }

    fn writes(&self) -> Mode3Writes {
        self.writes
    }

    fn cgb_hardware(&self) -> bool {
        false
    }

    fn fetcher_read(&mut self, &(): &(), _: &Mode3Run, fetcher: &mut Fetcher, _: &mut ReadOutputs) {
        *fetcher = self.reads.read.clone();
    }

    fn latch_object(&mut self, _: &Mode3Run, _: &ReadOutputs) {}
    fn read_object_attributes(&mut self, _: &Mode3Run, _: &ReadOutputs) {}

    fn read_object_low(&mut self, &(): &(), _: &Mode3Run, _: &mut ReadOutputs) {}

    fn read_object_high(&mut self, &(): &(), _: &Mode3Run, _: &mut ReadOutputs) {}

    fn push_object(&mut self, &(): &(), _: &Mode3Run, fetcher: &mut Fetcher) {
        *fetcher = self.reads.pushed.clone();
    }

    fn mix_pixel(&mut self, _: Item, _: Popped) {}

    fn signal_mode3_end(&mut self, _: bool) {}
}

/// A dot of ceres's mode 3: the sleep it is in passes a dot, and when it
/// ends the loop runs (`step_state_machine`); once the line is drawn,
/// `HBlankStart` runs a dot later (`mode3_done`'s sleep: the rest of it
/// starts the next line), the PPU's reads in it `reads`.
pub(crate) fn ceres_dot(l: &mut Mode3Loop, reads: Reads) {
    if !l.pace.wake() {
        return;
    }
    match l.dot(reads) {
        Mode3Flow::Slept => l.pace.sleep_in_line(State::Mode3, 1),
        Mode3Flow::Done => l.pace.sleep_in_line(State::HBlankStart, 1),
    }
}

/// The loop's sleeps between two dots: a dot after its pixel, while an
/// object's fetch waits for the tile or reads (two dots for the attributes
/// and the low byte), or the line is drawn.
const fn between_dots(pace: &Pace) -> bool {
    match pace.state {
        State::Mode3Pixel
        | State::Mode3ObjectWait
        | State::Mode3ObjectFetch
        | State::Mode3ObjectHigh
        | State::Mode3WindowDelay
        | State::HBlankStart => pace.wait == 1,
        State::Mode3ObjectAttributes | State::Mode3ObjectLow => (pace.wait == 1) | (pace.wait == 2),
        _ => false,
    }
}

/// The line is drawn: `HBlankStart` runs in the next dot.
pub(crate) const fn drawn(pace: &Pace) -> bool {
    matches!(pace.state, State::HBlankStart)
}

/// SCX's address.
const SCX: u16 = 0xFF43;
/// WX's address.
pub(crate) const WX: u16 = 0xFF4B;
/// WY's address.
const WY: u16 = 0xFF4A;

/// LCDC's object and window enables.
const LCDC_OBJ_EN: u8 = 2;

const LCDC_WIN_EN: u8 = 0x20;

/// The objects a line holds; the X of the first one the proofs take with
/// the window starting in the lead-in (those before match in the lead-in),
/// and of the last the netlist fetches.
const MAX_OBJECTS: usize = 10;

const FIRST_OBJECT_X: u8 = 8;

const LAST_OBJECT_X: u8 = 167;

/// The sprite fetch's last step.
const SPRITE_DONE: u8 = 5;

/// The FIFO's length when it is full.
const FULL: u8 = 8;

/// The lead-in's first position, and the last one at which it can still
/// match SCX.
const LEAD_IN: i16 = -16;

const LAST_UNMATCHED: i16 = -9;

/// The positions the netlist spends discarding after ceres's match, and the
/// one at which its fine scroll matches.
const LAST_DISCARDED: i16 = -6;

const NET_MATCH: i16 = -5;

/// The pixel counter is ahead of ceres's position by this, once it counts.
const PX_AHEAD: i16 = 6;

/// The netlist's fine scroll is this minus the FIFO's length (mod 8), and its
/// fetcher's count stops at 5.
const FINE_AHEAD: u8 = 6;

const FETCH_DONE: u8 = 5;

/// Ceres's first dot of the loop (`Mode3Start`): mode 3 starts
/// (`mode3_start`, the background's part), then the loop, the PPU's reads
/// in it `reads`.
pub(crate) fn ceres_first_dot(l: &mut Mode3Loop, reads: Reads) {
    l.mode3.run.bg.start();
    if matches!(l.run(State::Mode3, reads), Mode3Flow::Slept) {
        l.pace.sleep_in_line(State::Mode3, 1);
    }
}

/// The first dot from the netlist's state before it, and ceres's after the
/// line before (its position back at the lead-in's start, and no blank pixel
/// inserted; the window idle or armed), with the mixer's SCX in this dot
/// (the loop has the dot before's, as in `step_agrees`), and any reads
/// of the PPU's: both related, and mode 3 goes on, held from the dot's first
/// edge.
pub(crate) fn start_agrees(
    l: &mut Mode3Loop,
    net: &mut NetPipeline,
    mixer_scx: u8,
    reads: Reads,
    rising: EdgeInputs,
    falling: EdgeInputs,
) -> bool {
    if !(start_before(l, net)
        & rising.clk
        & !falling.clk
        & quiet(&rising, l)
        & quiet(&falling, l)
        & writes(net, &rising, &falling, l.mixer_scx)
        & start_holds(l, net, &rising, &falling))
    {
        return true;
    }
    l.mixer_scx = mixer_scx;
    let snapshot = Before::of(l);
    ceres_first_dot(l, reads);
    net.edge(rising);
    let stopped_early = net.stop_mode3();
    let held = net.mode3;
    net.edge(falling);
    let rest = Ghost {
        age: 0,
        ..Ghost::at_rest(&l.mode3.run.bg)
    };
    held & !stopped_early
        & !net.stop_mode3()
        & related(l, net, rest.after(snapshot, &l.sleep(), &l.mode3.run))
}

/// The two sides before the loop's first dot, as `start_agrees` takes
/// them: the netlist as `before_start` has it, ceres's position back at the
/// lead-in's start with no blank pixel inserted and no object being fetched,
/// the store holding ceres's objects, and the window off or armed on both
/// sides (`window_agrees`: the line starts armed when WY matched in the frame
/// on both, task 1.3). The scan's end, or line 0's, leaves them so wherever
/// `start_fits` holds (`glue::scan::start_ready`, `rest::first_start_ready`).
pub(crate) fn start_before(l: &Mode3Loop, net: &NetPipeline) -> bool {
    start_but_objects(l, net) && objects_agree(l, net, Ghost::at_rest(&l.mode3.run.bg))
}

/// `start_before`, its objects compared at `x` alone.
pub(crate) fn start_before_at(l: &Mode3Loop, net: &NetPipeline, x: u8) -> bool {
    start_but_objects(l, net) && objects_agree_at(l, net, Ghost::at_rest(&l.mode3.run.bg), x)
}

/// `start_before` but for the store's objects against ceres's.
fn start_but_objects(l: &Mode3Loop, net: &NetPipeline) -> bool {
    objects_fit(l) & l.mode3.run.bg.fifo.sound()
        && (!net.inputs.clk
            // The scan's end sleeps two dots into the loop's first (or, on
            // line 0 after the LCD is turned on, its last lock does).
            & matches!(l.sleep().state, State::Mode3Start | State::FirstLineVramLock)
            & (l.sleep().wait == 1)
            & quiet(&net.inputs, l)
            & latch_holds(net)
            & (*net == before_start(net))
            & (l.mode3.run.bg.position == pos(-16))
            & !l.mode3.run.bg.insert_blank
            & !l.mode3.run.fetching_object
            & !l.mode3.run.object_fetch_aborted
            & !l.mode3.run.object_just_decided
            & store_holds(net)
            & window_agrees(l, net, Ghost::at_rest(&l.mode3.run.bg))
            & starting_objects(l, net))
}

/// Ceres's side of `start_before`: its loop at its first dot, the background
/// at the lead-in's start, no object being fetched and the window not
/// started, whether WY matched in the frame or not.
pub(crate) const fn loop_ready_to_start(l: &Mode3Loop) -> bool {
    let run = &l.mode3.run;
    objects_fit(l)
        & run.bg.fifo.sound()
        & matches!(
            l.sleep().state,
            State::Mode3Start | State::FirstLineVramLock
        )
        & (l.sleep().wait == 1)
        & (run.bg.position == pos(-16))
        & !run.bg.insert_blank
        & !run.fetching_object
        & !run.object_fetch_aborted
        & !run.object_just_decided
        & !run.objects_turned_on
        & ceres_window_waits(l, l.wy_triggered, false)
}

/// What a ready start (`start_before`) asks of the registers and the
/// netlist's latches of them, which the scan's end does not give: LCDC's bits
/// as ceres has them in the edge before, SCX's latch what it strobed, the
/// window's match and WX alike (`window_agrees`), and no object at X 0 to 7
/// with the window starting at WX 0 (`lead-in-objects`).
pub(crate) const fn start_fits(l: &Mode3Loop, net: &NetPipeline) -> bool {
    let i = &net.inputs;
    let live = window_live(l);
    ((i.lcdc & LCDC_WIN_EN != 0) == l.window_enabled)
        & objects_as(i, l)
        & latch_holds(net)
        & (net.wy_latch == l.wy_triggered)
        & if live {
            !i.mode1
                & !(i.cpu_wr_sync & (i.addr == WX))
                & (net.wx == l.wx)
                & (l.wx <= LAST_WX)
                & ((l.wx != 0) | !lead_in_objects(l))
        } else {
            !net.sary & !net.wy_latch & (!l.window_enabled | (i.ly != net.wy))
        }
}

/// The last WX the armed window takes, from 0. At 0 ceres's check fires at
/// the lead-in's start unless SCX's low bits are 0, and the lead-in runs in
/// the window (`in_lead`); at 1 the window starts in the lead-in a pixel
/// before the netlist's fine scroll matches (`window_starting`); at 166 the
/// WX 166 glitch ends mode 3 early (`locks-with-wx-166-glitch`).
pub(in crate::ppu::display) const LAST_WX: u8 = 165;

/// Ceres's window check compares WX with its position plus this.
const WX_AHEAD: i16 = 7;

/// The window's column counter's bits.
const WIN_X_MASK: u8 = 0x1F;

/// Ceres's loop and the netlist's pipeline after a dot (at even `h`), with
/// the mixer's SCX in the dot and the ghost.
pub(crate) fn related(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    related_but_pipeline(l, net, g) && (*net == expected(l, net, g))
}

/// `related` but for the pipeline's own flip-flops, which `expected` gives
/// from ceres's loop, the ghost and what it carries over from `net` (the
/// latches, the sprite store, the window's flip-flops, the inputs), in the
/// shapes it takes (`shaped`).
pub(crate) fn related_but_pipeline(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    related_but_objects(l, net, g) && objects_agree(l, net, g)
}

/// Turning the objects on or off with none at hand (`clear_of_objects`), as
/// the CPU's write lands between two dots, leaves a related pair related, the
/// netlist's inputs those of the dot before.
pub(crate) fn turning_objects_agrees(l: &mut Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    if !(related(l, net, g) && clear_of_objects(l, net, g)) {
        return true;
    }
    l.objects_enabled = !l.objects_enabled;
    related(l, net, g)
}

/// The window clear of a write that moves WX to `wx`, both up to `LAST_WX`: it
/// cannot start on the line (`window_live`), and nothing reads WX; or it is on
/// and not started, and ceres's position short of the new WX or two past it, two
/// dots before too: ceres's bus lands the write up to two dots before the
/// M-cycle's end, and those dots go alike with either WX
/// (`netlist_mode3_wx_unread`). Nor is the netlist's pixel counter at the old WX
/// then, which an object that stops ceres short of it lets it reach. An object at
/// X 0 to 7 is left out with WX 0, as the relation has it (`objects_ok`), and so
/// is WX 0, old or new, before the pixels are past it, where SCX's discard waits
/// for the window.
pub(crate) const fn clear_of_wx(l: &Mode3Loop, net: &NetPipeline, g: Ghost, wx: u8) -> bool {
    let at = signed(l.mode3.run.bg.position) + WX_AHEAD;
    (l.wx <= LAST_WX)
        & (wx <= LAST_WX)
        & (!window_live(l)
            | (g.window == 0)
                & (net.wx == l.wx)
                & (net.px != net.wx)
                & !waits_for_discard(l)
                & ((at < wx as i16) & (wx != 0) | (at > wx as i16 + 3))
                & ((l.wx != 0) | past_wx(l))
                & ((wx != 0) | !lead_in_objects(l) & !g.rerun)
                & settled(g))
}

/// Moving WX with the window clear of it (`clear_of_wx`), as the CPU's write
/// lands between two dots, leaves a related pair related, the netlist's latch
/// at the old one until the next dot's first edge.
pub(crate) fn moving_wx_agrees(l: &mut Mode3Loop, net: &NetPipeline, g: Ghost, wx: u8) -> bool {
    if !(related(l, net, g) && clear_of_wx(l, net, g, wx)) {
        return true;
    }
    l.wx = wx;
    related(l, net, g)
}

/// Ceres's landing of a write that clears LCDC's object bit, as the loop sees
/// it (`cpu_bus::write`'s `DmgLcdc`, `Ppu::write_lcdc`): `early`, a dot
/// before the rest, if it aborts a fetch under way. The ghost follows the
/// netlist from an abort, whose latch takes the write two dots after the early
/// landing (`Ghost::landed`).
///
/// Left out: at position 0 the write lands early with no fetch under way too.
/// If the loop would decide one in its next dot, the write keeps it off,
/// though the netlist may start it (the cosim leaves it out).
pub(crate) const fn land_clear(l: &mut Mode3Loop, g: Ghost, early: bool) -> Ghost {
    let aborts = l.mode3.run.fetching_object;
    if !l.objects_enabled | early & !aborts {
        return g;
    }
    let after = if aborts {
        g.landed(l, if early { 3 } else { 2 })
    } else {
        g
    };
    if aborts {
        land_abort(l, early);
    } else {
        l.objects_enabled = false;
    }
    after
}

/// `land_clear`'s loop, where the write aborts a fetch.
pub(crate) const fn land_abort(l: &mut Mode3Loop, early: bool) {
    l.mode3.abort_object_fetch();
    if early {
        l.mode3.run.lcdc_landed_early();
    }
    l.objects_enabled = false;
}

/// The writes `clearing_agrees` takes: one that aborts a fetch. Landed with the
/// rest it finds only a fetch the last dot decided: one before was aborted by
/// the early landing. SCX was not written in the dot before (`scx_holds`), nor is
/// a write of WX on its way to the netlist's latch (`window_agrees`): the CPU
/// writes one register in an M-cycle.
pub(crate) const fn clearing_taken(
    l: &Mode3Loop,
    net: &NetPipeline,
    g: Ghost,
    early: bool,
) -> bool {
    let run = &l.mode3.run;
    settled(g)
        & (l.mixer_scx & 7 == net.scx & 7)
        & (!window_live(l) | (net.wx == l.wx))
        & l.objects_enabled
        & run.fetching_object
        & (early | run.object_just_decided)
}

/// A write that clears LCDC's object bit and aborts a fetch of ceres's loop
/// lands between two dots of mode 3 (`land_clear`): the pair is related still,
/// where `abort_ok` has the netlist done with the fetch in time.
pub(crate) fn clearing_agrees(l: &mut Mode3Loop, net: &NetPipeline, g: Ghost, early: bool) -> bool {
    if !(related(l, net, g) && clearing_taken(l, net, g, early)) {
        return true;
    }
    let after = land_clear(l, g, early);
    !abort_ok(l, after) || related(l, net, after)
}

/// `related_but_pipeline` but for the objects (`objects_agree`).
fn related_but_objects(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    shaped(l, g)
        && (!net.inputs.clk
            & quiet_but_objects(&net.inputs, l)
            // The CPU's write reaches the netlist's latch with the next
            // dot's first edge.
            & (if g.lag != 0 {
                net.inputs.lcdc & LCDC_OBJ_EN != 0
            } else {
                objects_as(&net.inputs, l)
                    | clear_of_objects(l, net, g)
            })
            & abort_ok(l, g)
            & latch_holds(net)
            & (!window_live(l) | wx_latch_holds(net))
            & store_holds(net)
            & window_agrees(l, net, g)
            & between_dots(&l.sleep())
            & (drawn(&l.sleep()) == (l.mode3.run.bg.position == PX_WIDTH))
            & settling_ok(l, net.scx, g)
            & aborted_object_held(l, net, g)
            & fetch_flags_ok(l, g)
            & !l.mode3.run.objects_turned_on
            & reachable(l, net.scx, g))
}

/// `related`, its objects at `x` alone: a dot's end in `step_agrees_at`.
fn related_at(l: &Mode3Loop, net: &NetPipeline, g: Ghost, x: u8) -> bool {
    related_but_objects(l, net, g)
        && objects_agree_at(l, net, g, x)
        && (*net == expected(l, net, g))
}

/// `related`, its objects at `x`, and at the netlist's pixel and the next,
/// alone: where a dot looks for one.
pub(crate) fn related_near(l: &Mode3Loop, net: &NetPipeline, g: Ghost, x: u8) -> bool {
    related_near_but_pipeline(l, net, g, x) && (*net == expected(l, net, g))
}

/// `related_near` but for the pipeline's own flip-flops, as
/// `related_but_pipeline` is of `related`.
pub(crate) fn related_near_but_pipeline(l: &Mode3Loop, net: &NetPipeline, g: Ghost, x: u8) -> bool {
    related_but_objects(l, net, g)
        && objects_agree_at(l, net, g, x)
        && objects_agree_at(l, net, g, net.px)
        && objects_agree_at(l, net, g, net.px.wrapping_add(1))
}

/// A dot from related states (the caller's to check), with the mixer's SCX
/// in this one (the loop has the last dot's) and any reads of the PPU's:
/// both stay related, and mode 3 goes on; or, once ceres has drawn the
/// line (its `HBlankStart` runs in this dot's first half dot), the
/// netlist's mode 3 stops at the dot's second edge. Either way the
/// netlist's mode 3 latch (XYMU) is still set past the dot's first edge:
/// OAM stays mode 3's there (`mapping-oam-write`). And it is still set past
/// the dot's second edge, where it stops the dot after (VOGA clears it the
/// edge after mode 0 rises): a CPU read of VRAM takes FF as H ends.
pub(crate) fn step_agrees(
    l: &mut Mode3Loop,
    net: &mut NetPipeline,
    g: Ghost,
    mixer_scx: u8,
    reads: Reads,
    rising: EdgeInputs,
    falling: EdgeInputs,
) -> bool {
    step_in(l, net, g, mixer_scx, reads, rising, falling, None)
}

/// `step_agrees`, the objects after the dot at `x` alone. From a pair
/// `related_near` any `x`, it holds; so from a related one `step_agrees`
/// does, as `x` is any (lean/'s `mode3_dot_of_at`).
#[expect(clippy::too_many_arguments, reason = "`step_agrees`'s, and the X")]
pub(crate) fn step_agrees_at(
    l: &mut Mode3Loop,
    net: &mut NetPipeline,
    g: Ghost,
    mixer_scx: u8,
    reads: Reads,
    rising: EdgeInputs,
    falling: EdgeInputs,
    x: u8,
) -> bool {
    step_in(l, net, g, mixer_scx, reads, rising, falling, Some(x))
}

/// `step_agrees`, or, given an X, `step_agrees_at` it.
#[expect(clippy::too_many_arguments, reason = "`step_agrees`'s, and the X")]
fn step_in(
    l: &mut Mode3Loop,
    net: &mut NetPipeline,
    g: Ghost,
    mixer_scx: u8,
    reads: Reads,
    rising: EdgeInputs,
    falling: EdgeInputs,
    at: Option<u8>,
) -> bool {
    if !(rising.clk
        & !falling.clk
        & quiet_but_objects(&rising, l)
        & quiet_but_objects(&falling, l)
        & objects_lag(&rising, l, g)
        & objects_lag(&falling, l, g)
        & writes(net, &rising, &falling, l.mixer_scx)
        & window_holds(l, net, &rising, &falling)
        & lead_in_matches(l, mixer_scx)
        & scx_holds(l, g, mixer_scx, &rising))
    {
        return true;
    }
    let drawn = drawn(&l.sleep());
    let before = Before::of(l);
    l.mixer_scx = mixer_scx;
    if !drawn {
        ceres_dot(l, reads);
    }
    net.edge(rising);
    let stopped_early = net.stop_mode3();
    let held = net.mode3;
    net.edge(falling);
    if drawn {
        held & !stopped_early & net.stop_mode3() & net.mode3
    } else {
        held & !stopped_early
            & !net.stop_mode3()
            & net.mode3
            & related_in(l, net, g.after(before, &l.sleep(), &l.mode3.run), at)
    }
}

/// `related`, or, given an X, `related_at` it.
fn related_in(l: &Mode3Loop, net: &NetPipeline, g: Ghost, at: Option<u8>) -> bool {
    match at {
        None => related(l, net, g),
        Some(x) => related_at(l, net, g, x),
    }
}

/// A related pair (but the pipeline's own flip-flops) is in mode 3 on the
/// netlist's side: its mode 3 latch set, and not stopped. The dot that
/// stops it leaves the pair `Ended`, not related.
pub(crate) fn related_runs(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    !related_but_pipeline(l, net, g) | (!net.stop_mode3() & net.mode3)
}

/// The shapes the relation's checks take, checked before them: the
/// ghost's counts in their ranges, the objects `objects_fit`, and the FIFO
/// within its eight items. Past them the checks' own arithmetic and reads
/// would fail (in Lean, a relation that fails rather than holds), as would
/// ceres's pop; the dot harnesses build these shapes only
/// (`netlist_mode3_dot_split`).
pub(crate) const fn shaped(l: &Mode3Loop, g: Ghost) -> bool {
    (g.since_push <= 2)
        & (g.extra <= 2)
        & (g.age <= 7)
        & (g.window <= INSIDE)
        & (g.window_fine <= 7)
        & (g.lag <= 3)
        & (g.runs_on <= 6)
        & objects_fit(l)
        & l.mode3.run.bg.fifo.sound()
}

/// The objects left within those the search found, within a line's ten.
pub(crate) const fn objects_fit(l: &Mode3Loop) -> bool {
    (l.mode3.run.objs.count <= l.mode3.run.objs.found) & (l.mode3.run.objs.found <= MAX_OBJECTS)
}

/// The pipeline outside mode 3, from its end to the next line's start.
pub(crate) mod rest;

/// The line's length through mode 3, against the abort's.
pub(crate) mod length;
