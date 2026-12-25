//! The ghost: the history neither pipeline keeps, and the shapes the relation allows.

#[cfg_attr(
    not(test),
    expect(clippy::wildcard_imports, reason = "the check's parts share its items")
)]
use super::*;

/// What the relation keeps besides the two pipelines: the history neither
/// holds. The harnesses take any; `Ghost::after` follows ceres's dot.
#[derive(Clone, Copy, PartialEq, Eq)]
pub(crate) struct Ghost {
    /// The lead-in went back to its start: the netlist's first fetch is
    /// long done.
    pub rerun: bool,
    /// Dots since ceres pushed an object's row (2: two or more).
    pub since_push: u8,
    /// Pixels the netlist has drawn past ceres's position: it stops for an
    /// object two dots after ceres does, and goes on two dots after it.
    pub extra: u8,
    /// The netlist's pixels stood still in the last dot.
    pub frozen: bool,
    /// Dots since the netlist's fetcher restarted for a tile (7: seven or
    /// more): it counts on while the pixels stand still.
    pub age: u8,
    /// Dots since ceres's window check fired on this line (0: it has not;
    /// `INSIDE`: ten or more).
    pub window: u8,
    /// The netlist's fine scroll's count in the first of them, which ceres's
    /// cleared FIFO no longer gives.
    pub window_fine: u8,
    /// At WX 0 with SCX's low bits at 7, ceres drew its blank pixel in the
    /// lead-in (`window_pixel_insertion`) and has not popped a pixel of the
    /// tile pushed after it: the netlist's fine scroll counts a pixel on
    /// from ceres's FIFO (`counted_len`).
    pub blank: bool,
    /// Dots to go whose first edge still finds the netlist's objects on, after
    /// a write that turned them off kept a fetch from ceres's loop: 3 as it
    /// lands early, 2 as it lands with the rest (`Ghost::landed`), 1 where the
    /// netlist's latch takes it past that edge.
    pub lag: u8,
    /// Where the netlist's sprite fetch is meanwhile, and on to its end, which
    /// it runs to by itself (`SpritePhase::code`, 0: none).
    pub runs_on: u8,
}

/// Ceres's loop before a dot, as `Ghost::after` takes it: its sleep, its
/// position, its FIFO's length, whether the window had started, and
/// whether the line has objects at X 0 to 7 that the window, at WX 1 to 6,
/// meets past the lead-in (`window::past_lead_in`).
#[derive(Clone, Copy)]
pub(crate) struct Before {
    state: State,
    wait: i32,
    position: u8,
    len: u8,
    window_started: bool,
    early_objects: bool,
    aborted: bool,
    just_decided: bool,
}

impl Before {
    pub(crate) const fn of(l: &Mode3Loop) -> Self {
        let pace = &l.sleep();
        let run = &l.mode3.run;
        Self {
            early_objects: window::early_objects(l),
            state: pace.state,
            wait: pace.wait,
            position: run.bg.position,
            len: run.bg.fifo.len(),
            window_started: run.window.wx_triggered,
            aborted: run.object_fetch_aborted,
            just_decided: run.object_just_decided,
        }
    }
}

impl Ghost {
    /// Nothing fetched on the line yet, with the netlist's fetcher as its
    /// fine scroll has it.
    pub(crate) const fn at_rest(bg: &Background) -> Self {
        Self {
            rerun: false,
            since_push: 2,
            extra: 0,
            frozen: false,
            age: fine_of(bg.fifo.len()),
            window: 0,
            window_fine: 0,
            blank: false,
            lag: 0,
            runs_on: 0,
        }
    }

    /// After a write that turned the objects off landed on ceres's loop
    /// (`land_clear`), which was `l` before it, and kept a fetch from it, `lag`
    /// dots from the netlist's latch.
    pub(crate) const fn landed(self, l: &Mode3Loop, lag: u8) -> Self {
        let pace = &l.sleep();
        Self {
            lag,
            runs_on: SpritePhase::code(SpritePhase::of(self.since_push, pace.state, pace.wait)),
            ..self
        }
    }

    /// After ceres's dot from `before`: the push of an object's row (the dot
    /// after its high byte), the netlist's pixels standing still for a fetch
    /// (from two dots after ceres's stop to two dots after its push), the
    /// lead-in back at its start, and the netlist's fetcher's restart, as
    /// its fine scroll begins a tile. Once ceres's window check has fired,
    /// the dots since, the last push's history through the start's first two
    /// dots, and the objects' history again from its seventh, ceres drawing.
    pub(crate) fn after(self, before: Before, pace: &Pace, run: &Mode3Run) -> Self {
        let (state, wait, position) = (before.state, before.wait, before.position);
        let fired = !before.window_started & run.window.wx_triggered;
        let window = if fired {
            1
        } else if (self.window >= 1) & (self.window < INSIDE) {
            self.window + 1
        } else {
            self.window
        };
        // From the start's seventh dot ceres draws again, and an object at its
        // position (0 or more) stops it: the objects' history as outside it.
        // With an object at X 0 to 7 (WX 1 to 6), from the start's position.
        let now = signed(run.bg.position);
        let drawing =
            (window >= DRAWS_AGAIN) & ((now >= 0) | (now >= START_FROM) & before.early_objects);
        // Ceres's blank pixel moves its position and leaves its FIFO as it
        // was, which no pixel of the FIFO does; it counts until a pixel of
        // the tile pushed after it is popped.
        let (now_len, popped) = (run.bg.fifo.len(), run.bg.position != position);
        let blank = popped & ((now_len == before.len) | self.blank & (now_len > before.len));
        if (window != 0) & ((window < INSIDE) | (signed(run.bg.position) < 0)) & !drawing {
            return self.after_window_starts(before, run, window, blank);
        }
        let pushed = matches!(state, State::Mode3ObjectHigh) & (wait == 1);
        let since_push = if pushed {
            0
        } else if self.since_push < 2 {
            self.since_push + 1
        } else {
            2
        };
        // An object holds the netlist's pixels as the dot starts: two past
        // ceres's as it stops for one, the first of them a dot on in an
        // aborted fetch's.
        let held = if self.lag == 0 {
            (self.extra == 2) & fetching(pace)
        } else if before.aborted {
            self.extra == 2
        } else {
            (self.lag == 2) & (self.extra == 1)
        };
        let frozen = (since_push <= 1) | held;
        // Ceres's loop counts twice in the dot of an abort that landed with
        // the rest, of a fetch decided in the dot before.
        let drew = if before.aborted & before.just_decided {
            2 - u8::from(run.bg.position == position.wrapping_add(1))
        } else {
            u8::from(popped)
        };
        let extra = (self.extra + u8::from(!frozen)).wrapping_sub(drew);
        let runs_on = if (self.lag == 0) & (self.runs_on == 0) {
            0
        } else {
            // The dot's first edge still finds the object's match as the
            // write reaches the latch.
            let requested = (held | (self.lag == 1)) & (self.age >= FETCH_DONE);
            SpritePhase::next(self.runs_on, requested)
        };
        let lag = if self.lag > 0 { self.lag - 1 } else { 0 };
        let rerun = self.rerun | ((position == pos(-9)) & (run.bg.position == pos(-16)));
        let (p, len) = shifted(&run.bg, extra);
        let fine = fine_of(len);
        // In the line's first round the netlist's first fetch is done (7) or
        // restarts (6) as its fine scroll goes; from there its fetcher
        // counts as in any tile, on while an object stops its pixels (an
        // object at X 0 stops them at the restart).
        let age = if (p + wide(len) <= 0) & !rerun & (window == 0) & (len >= FULL - 2) & !frozen {
            fine
        } else if !frozen & (fine == 0) {
            0
        } else if self.age < 7 {
            self.age + 1
        } else {
            7
        };
        Self {
            rerun,
            since_push,
            extra,
            frozen,
            age,
            window,
            window_fine: self.window_fine,
            blank: false,
            lag,
            runs_on,
        }
    }

    /// `after` in the window's start, `window` dots since ceres's check fired
    /// (1: in this one), until ceres draws again.
    const fn after_window_starts(
        self,
        before: Before,
        run: &Mode3Run,
        window: u8,
        blank: bool,
    ) -> Self {
        let (state, wait, position) = (before.state, before.wait, before.position);
        let fired = window == 1;
        let lag = if self.lag > 0 { self.lag - 1 } else { 0 };
        // At WX 0 the window can start before SCX's discard, and the
        // lead-in run on in it, back to its start too; no object is
        // fetched before the first pixel.
        let rerun = self.rerun | ((position == pos(-9)) & (run.bg.position == pos(-16)));
        let window_fine = if fired {
            (fine_of(before.len) + 1) & 7
        } else {
            self.window_fine
        };
        // The last object's push may still hold the netlist in the
        // start's first two dots: the dots since it, whether the
        // netlist's pixels stood still, and its fetcher's age in its tile
        // (in the first dot, as its fine scroll there has it at rest).
        let since_push = if matches!(state, State::Mode3ObjectHigh) & (wait == 1) {
            0
        } else if self.since_push < 2 {
            self.since_push + 1
        } else {
            2
        };
        let frozen = since_push <= 1;
        let age = if !fired {
            // The second dot: on from the first.
            if self.age < 7 { self.age + 1 } else { 7 }
        } else if (signed(position) + wide(before.len) <= 0)
            & !rerun
            & (self.age == fine_of(before.len))
        {
            window_fine
        } else if !frozen & (window_fine == 0) {
            0
        } else if self.age < 7 {
            self.age + 1
        } else {
            7
        };
        if window > 2 {
            return Self {
                rerun,
                window,
                window_fine,
                blank,
                lag,
                ..Self::at_rest(&run.bg)
            };
        }
        Self {
            rerun,
            since_push,
            extra: 0,
            frozen,
            age,
            window,
            window_fine,
            blank,
            lag,
            runs_on: 0,
        }
    }
}

/// The window's start position at WX 1, the first past the lead-in.
pub(super) const START_FROM: i16 = 1 - WX_AHEAD;

/// Ceres's loop is fetching an object: it waits for the tile, or reads.
pub(super) const fn fetching(pace: &Pace) -> bool {
    fetching_in(pace.state)
}

const fn fetching_in(state: State) -> bool {
    matches!(
        state,
        State::Mode3ObjectWait
            | State::Mode3ObjectFetch
            | State::Mode3ObjectAttributes
            | State::Mode3ObjectLow
            | State::Mode3ObjectHigh
    )
}

/// Dots until the netlist is done with the fetch ceres aborted, at most: its
/// latch takes the write, a fetch it still starts runs its phases.
const fn settles_in(l: &Mode3Loop, g: Ghost) -> i16 {
    if g.lag != 0 {
        // Ceres's loop counts twice as it takes an abort that landed with
        // the rest.
        let run = &l.mode3.run;
        let twice = run.object_fetch_aborted & run.object_just_decided;
        7 + g.lag as i16 + twice as i16
    } else if g.runs_on != 0 {
        8 - g.runs_on as i16
    } else {
        0
    }
}

/// The netlist has no fetch to run on with that ceres aborted, nor will.
pub(super) const fn settled(g: Ghost) -> bool {
    (g.lag == 0) & (g.runs_on == 0)
}

/// What an aborted fetch leaves: the objects off in ceres, and the netlist
/// done with it before ceres's loop, a pixel a dot, reaches the window's
/// start or the line's end.
pub(crate) const fn abort_ok(l: &Mode3Loop, g: Ghost) -> bool {
    let done_at = signed(l.mode3.run.bg.position) + settles_in(l, g);
    settled(g)
        | !l.objects_enabled
            & (done_at < wide(PX_WIDTH))
            & (!window_live(l)
                | !lead_in_objects(l)
                    & ((g.window == INSIDE) | (g.window == 0) & (done_at + WX_AHEAD < wide(l.wx))))
}

/// The loop's sleep as `reachable` reads it (`Mode3Loop::sleep`).
pub(super) const fn waits_for_discard(l: &Mode3Loop) -> bool {
    matches!(l.sleep().state, State::Mode3WindowDelay)
}

const fn object_waits(l: &Mode3Loop) -> bool {
    matches!(l.sleep().state, State::Mode3ObjectWait)
}

const fn fetching_now(l: &Mode3Loop) -> bool {
    fetching(&l.sleep())
}

const fn compares_now(l: &Mode3Loop, g: Ghost, latched: u8) -> bool {
    lead_in_compares(&l.sleep(), &l.mode3.run, g, latched, l.mixer_scx)
}

const fn history_now(l: &Mode3Loop, g: Ghost) -> bool {
    // A fetch at X 0 to 7 is aborted with the window off alone (`abort_ok`).
    let cut_short = !l.objects_enabled & !window_live(l);
    history_ok(&unaborted(l, g), &l.mode3.run, g, cut_short)
}

/// The loop's sleep, but for an abort, which cut it short: its state's dots as
/// the netlist's sprite fetch has them (`runs_on`).
pub(super) const fn unaborted(l: &Mode3Loop, g: Ghost) -> Pace {
    let mut pace = l.sleep();
    if l.mode3.run.object_fetch_aborted {
        let first = match pace.state {
            State::Mode3ObjectAttributes => g.runs_on != 1,
            State::Mode3ObjectLow => g.runs_on == 2,
            _ => false,
        };
        pace.wait = if first { 2 } else { 1 };
    }
    pace
}

/// The loop's flags of an object's fetch: under way until its last byte's
/// read, and decided in the last dot only as it starts, the netlist's pixels
/// not yet at the object (at it, if they stood there for the one before).
pub(super) const fn fetch_flags_ok(l: &Mode3Loop, g: Ghost) -> bool {
    let (state, run) = (l.sleep().state, &l.mode3.run);
    let p = signed(run.bg.position);
    // Its start keeps no history (`after_window_starts`), and `abort_ok`
    // leaves out a write there.
    let window_starts = (g.window != 0) & ((g.window < INSIDE) | (p < 0));
    (run.fetching_object == fetching_in(state) & !matches!(state, State::Mode3ObjectHigh))
        & (!run.object_just_decided
            | matches!(state, State::Mode3ObjectWait | State::Mode3ObjectFetch)
                & (window_starts
                    | (g.extra == if g.since_push == 0 { 2 } else { 1 })
                        // The line's first dot decides the fetch at X 0.
                        & ((p != LEAD_IN)
                            | (g.since_push < 2)
                            | (g.age == 7) & matches_step(run.bg.step, FetcherStep::GetTileT2))
                        & (g.frozen == (g.since_push < 2))))
}

/// The dots from a write that kept a fetch from ceres's loop until the netlist
/// is done with it, by the lag of the netlist's latch and the phase its sprite
/// fetch is in: what the ghost's history can be, and where the loop is.
pub(super) fn settling_ok(l: &Mode3Loop, scx: u8, g: Ghost) -> bool {
    let run = &l.mode3.run;
    if settled(g) {
        return !run.object_fetch_aborted;
    }
    // The fetcher never falls behind the fine scroll, in the first round
    // either.
    if g.age < fine_of(shifted(&run.bg, g.extra).1) {
        return false;
    }
    if (g.lag != 0) & (l.mixer_scx & 7 != scx & 7) {
        return false;
    }
    let p = signed(run.bg.position);
    let state = l.sleep().state;
    // Past the lead-in's first pixels, but for a fetch at X 0, held at the
    // lead-in's start.
    let past = p >= LEAD_IN + 9;
    if run.object_fetch_aborted {
        // The write just landed, and the netlist's sprite fetch is where it
        // was: early, or with the rest on a fetch the last dot decided.
        let sleep = unaborted(l, g);
        return (past | !g.rerun)
            & (g.runs_on
                == SpritePhase::code(SpritePhase::of(g.since_push, sleep.state, sleep.wait)))
            & fetching(&l.sleep())
            & !matches!(state, State::Mode3ObjectHigh)
            & (l.sleep().wait == 1)
            & (g.lag == if run.object_just_decided { 2 } else { 3 })
            & (past | (p == LEAD_IN));
    }
    // Ceres's loop goes on, a pixel a dot.
    let since_push = match (g.lag, g.runs_on) {
        (1 | 2, 6) => 1,
        _ => 2,
    };
    // The object holds the netlist's pixels to the latch's dot, which ceres's
    // catch up with.
    let extra = g.extra == u8::from(g.lag == 2);
    let frozen = if g.lag == 0 {
        !g.frozen
    } else if g.runs_on == 0 {
        !g.frozen | (g.age >= 1) & (g.age <= FETCH_DONE)
    } else {
        g.frozen
    };
    // Its fetcher finished the tile before the sprite fetch started, and goes
    // on as the object lets go.
    let age = match (g.lag, g.runs_on) {
        (0, on) => (g.age == 7) | (g.age < on) | (on == 1) & (g.age == 6),
        (_, 0) => true,
        (_, 1) => g.age > FETCH_DONE,
        _ => g.age == 7,
    };
    // The lead-in runs again, SCX written past a match in the fetch's last dot.
    let again =
        (g.lag == 0) & (g.runs_on == 6) & g.rerun & (p == LEAD_IN) & (run.bg.fifo.len() == FULL);
    matches!(state, State::Mode3Pixel)
        & (g.lag <= 2)
        & ((g.lag != 2) | (g.runs_on != 5))
        & (g.since_push == since_push)
        & extra
        & frozen
        & age
        & if g.lag == 0 {
            // So far back in the lead-in it was a fetch at X 0, three pixels
            // of mode 3's first row ago or more, a phase a pixel since.
            let len = run.bg.fifo.len();
            again
                | (p > LEAD_IN + 11)
                | (past | (p > LEAD_IN + 2) & (p <= LEAD_IN + 2 + wide(g.runs_on)))
                    & !g.rerun
                    & ((len <= 5) & (len + g.runs_on >= 6) | (len == FULL) & (g.runs_on == 6))
        } else if p + 5 + wide(g.lag) > 0 {
            true
        } else {
            // Of a fetch at X 0: the loop has drawn the first of the row
            // mode 3 started with, and gone past the lead-in's discard as
            // its position matched SCX.
            let discarded = wide(scx & 7);
            let dots = 3 - wide(g.lag);
            !g.rerun
                & (run.bg.fifo.len() == 5 + g.lag)
                & (g.frozen == ((g.runs_on != 0) | (g.age != 0)))
                & (p == if discarded < dots {
                    LEAD_IN + 8 + dots - discarded
                } else {
                    LEAD_IN + dots
                })
        }
}

/// The shapes a line with the window idle passes through, with the mixer's
/// SCX in the last dot (`mixer_scx`) and the dot before (`latched`, which
/// the netlist's latch holds), and the ghost.
pub(super) fn reachable(l: &Mode3Loop, latched: u8, g: Ghost) -> bool {
    // At WX 0 ceres's check fires in the line's first dot, before the
    // lead-in could run again, and the lead-in does not run again in the
    // window (`lead_in_matches`).
    if window_live(l) & (l.wx == 0) & g.rerun {
        return false;
    }
    // Ceres draws its blank pixel inside the window only.
    if g.blank & !matches!(window_phase(l, g), WindowPhase::Inside) {
        return false;
    }
    // Ceres waits for SCX's discard as its check fires at WX 0, the window
    // armed until it starts.
    if waits_for_discard(l) & !matches!(window_phase(l, g), WindowPhase::Armed) {
        return false;
    }
    match window_phase(l, g) {
        WindowPhase::Starting { dot, fine } => {
            return window_starting_ok(l, latched, g, dot, fine);
        }
        WindowPhase::Inside => return window_inside_ok(l, latched, g),
        WindowPhase::Armed => {
            if waits_for_discard(l) {
                return window_delay_ok(l, g);
            }
        }
        WindowPhase::Off | WindowPhase::Passed => {}
    }
    let bg = &l.mode3.run.bg;
    let p = signed(bg.position);
    let len = bg.fifo.len();
    let shapes =
        (len >= 1) & (len <= FULL) & !bg.insert_blank & (p >= LEAD_IN) & (p <= wide(PX_WIDTH));
    // The ghost rests in the lead-in, but for an object at X 0 to 7, fetched
    // there (with the window at WX 0, left out: `objects_ok`).
    // With the window on they are not turned off there (`abort_ok`,
    // `clear_of_objects`).
    let early_objects = lead_in_objects(l) & (!window_live(l) | l.objects_enabled & (l.wx != 0));
    let lead_in = (p >= 0)
        | early_objects
        | (g == Ghost {
            rerun: g.rerun,
            ..Ghost::at_rest(bg)
        });
    // An object at X 0 stops ceres at the lead-in's start, before the
    // lead-in could run again. The netlist draws a pixel in the stop's
    // first dot (ceres's fetcher at its tile's second step), and stands two
    // on, frozen but as its fetcher restarts for the tile (the low byte's
    // first step).
    // No branch after the call (`if first`): Aeneas does not join one
    // there.
    let wait = object_waits(l);
    let first = wait & matches_step(bg.step, FetcherStep::GetTileT2);
    let restart = wait & matches_step(bg.step, FetcherStep::DataLowT1);
    let pinned =
        (first & (g.extra == 1) | !first & (g.extra == 2)) & (g.frozen != (first | restart));
    let at_zero =
        early_objects & !g.rerun & (p == LEAD_IN) & (len == FULL) & fetching_now(l) & pinned;
    shapes
        & (compares_now(l, g, latched) | at_zero)
        & lead_in
        & history_now(l, g)
        & objects_ok(l, g)
        // Armed at WX 0, ceres's check fires in the line's first dot
        // (`window_delay_ok`), or matched SCX and reaches WX in its second,
        // its first pixel popped.
        & (!window_live(l)
            | (l.wx != 0)
            | (g.window == 0) & past_wx(l)
            | (p == LAST_DISCARDED - 1) & (len == FULL - 1))
}

/// The objects' history in the ghost against ceres's background: the
/// fetcher's step, the netlist's pixels ahead and its fetcher's age, as
/// ceres's object fetches and pushes leave them.
/// `cut_short`: a fetch in the lead-in may have been aborted.
pub(super) const fn history_ok(pace: &Pace, run: &Mode3Run, g: Ghost, cut_short: bool) -> bool {
    let bg = &run.bg;
    // The netlist's fetcher only runs ahead of its fine scroll's count.
    let (net_p, net_len) = shifted(bg, g.extra);
    let at_rest = (g.since_push == 2) & (g.extra == 0) & !g.frozen;
    let fetcher_ahead = ((net_p + net_len as i16 <= 0) & !g.rerun & (g.window == 0) & at_rest)
        | if g.frozen {
            // While the pixels stand still the fetcher counts on.
            (g.age > fine_of(net_len)) | (g.age == 7)
        } else if fine_of(net_len) == 0 {
            // The fine scroll began the tile in this dot: the fetcher
            // restarted.
            bit(g.age == 0)
        } else {
            bit(g.age >= fine_of(net_len))
        };
    // An object's fetch outlasts the fetcher's tile: by its push the
    // netlist's fetcher has counted to the end, and stands there with the
    // pixels.
    let pushed_late = (g.since_push == 2) | (g.age == 7);
    // In the line's first round, outside the window and an object's fetch,
    // the netlist's fetcher keeps to the fine scroll, or stands at the end
    // after the objects fetched at the lead-in's start.
    let first_quiet = first_round(bg) & !g.rerun & (g.window == 0) & !fetching(pace) & (g.lag == 0);
    let first_rests =
        (g.since_push == 2) & (g.extra == 0) & !g.frozen & (g.age == fine_of(bg.fifo.len()));
    fetcher_ok(pace, run, g)
        & pushed_late
        // Or a fetch there was aborted before the tile was done.
        & (!first_quiet
            | first_rests
            | (g.age == 7)
            | cut_short & (g.age > fine_of(net_len)))
        & (g.since_push <= 2)
        & (g.extra <= 2)
        & (g.age <= 7)
        & fetcher_ahead
        & ghost_ok(pace, g)
        & fetch_age_ok(pace, run, g)
}

/// `lead_in_ok` at ceres's position but where an object stopped ceres
/// after its match (-7 or past, fetching, or popped on from -7) with the
/// netlist's pixels `extra` on: the netlist ran on to them while ceres
/// stood, and the compares it still has to make are those at its own
/// pixels. A match in ceres's last pop (at -7, not fetching) came after the
/// netlist stopped, and is pending for it as for ceres.
const fn lead_in_compares(
    pace: &Pace,
    run: &Mode3Run,
    g: Ghost,
    latched: u8,
    mixer_scx: u8,
) -> bool {
    let bg = &run.bg;
    let (p, len) = (signed(bg.position), bg.fifo.len());
    let matched_now = (p == LAST_DISCARDED - 1) & !fetching(pace);
    if (g.extra != 0) & (p >= LAST_DISCARDED - 1) & !matched_now {
        let (net_p, net_len) = shifted(bg, g.extra);
        pending_compares(net_p, net_len, latched, mixer_scx, g.rerun)
    } else {
        lead_in_ok(p, len, latched, mixer_scx, g.rerun)
    }
}

/// The lead-in from its start (at -16, the FIFO full) at position `p` with
/// `len` pixels of the tile left: unmatched, the position has gained a pixel
/// for each one the FIFO lost since the round began (at its start again only
/// on a `rerun`); matched, the position jumped to -8 and gained a pixel. The
/// netlist's compares still to come go as ceres's went (`pending_compares`).
pub(super) const fn lead_in_ok(p: i16, len: u8, latched: u8, mixer_scx: u8, rerun: bool) -> bool {
    let first_round = p + len as i16 <= 0;
    let round = if p <= LAST_UNMATCHED {
        first_round & ((p > LEAD_IN) | rerun) & (p + len as i16 == LEAD_IN + FULL as i16)
    } else {
        !first_round | (p > -8)
    };
    round & pending_compares(p, len, latched, mixer_scx, rerun)
}

/// Ceres's line at WX 0 after its first dot, with SCX's low bits not 0: its
/// check fired at the lead-in's start, cleared the FIFO, and waits a dot to
/// start the window (`Mode3WindowDelay`). The netlist drew a pixel of its
/// first round (the ghost's `extra`), and its fetcher is the first fetch's.
pub(super) fn window_delay_ok(l: &Mode3Loop, g: Ghost) -> bool {
    let bg = &l.mode3.run.bg;
    (l.wx == 0)
        & (l.sleep().wait == 1)
        & (signed(bg.position) == LEAD_IN)
        & bg.fifo.is_empty()
        & matches_step(bg.step, FetcherStep::GetTileT1)
        & !bg.insert_blank
        & !l.mode3.run.window.being_fetched
        // The check reset the window's column before the loop slept.
        & (l.mode3.run.window.tile_x == 0)
        & (l.mixer_scx & 7 != 0)
        & (g == Ghost {
            since_push: 2,
            extra: 1,
            frozen: false,
            age: 7,
            ..Ghost::at_rest(bg)
        })
        // Nothing drawn: the objects as the line started.
        & objects_ok(l, Ghost::at_rest(bg))
}

/// The ghost with nothing fetched, as the window's phases keep it.
pub(super) fn ghost_rests(l: &Mode3Loop, g: Ghost) -> bool {
    g == Ghost {
        rerun: g.rerun,
        window: g.window,
        window_fine: g.window_fine,
        blank: g.blank,
        ..Ghost::at_rest(&l.mode3.run.bg)
    }
}

/// The ghost against ceres's phase: the netlist's pixels stand still from
/// the third dot of an object's fetch (two pixels past ceres's) to the dot
/// after ceres's push, and draw on, a pixel behind, as ceres's do.
pub(super) const fn ghost_ok(pace: &Pace, g: Ghost) -> bool {
    match g.since_push {
        // Ceres's push: it drew a pixel, or fetches the next object at the
        // same X.
        0 => {
            g.frozen
                & if fetching(pace) {
                    // The next object at the same X: its tile is there.
                    matches!(pace.state, State::Mode3ObjectFetch) & (g.extra == 2)
                } else {
                    bit(g.extra == 1)
                }
        }
        1 => {
            g.frozen
                & if fetching(pace) {
                    // Its attributes, or ceres drew a pixel and stopped at the
                    // next X.
                    (matches!(pace.state, State::Mode3ObjectAttributes)
                        & (pace.wait == 2)
                        & (g.extra == 2))
                        | (matches!(pace.state, State::Mode3ObjectWait | State::Mode3ObjectFetch)
                            & (g.extra == 1))
                } else {
                    // Or it goes on from the next object's abort.
                    (g.extra == 0) | (g.lag == 2) & (g.extra == 1)
                }
        }
        _ => {
            let reads = matches!(
                pace.state,
                State::Mode3ObjectAttributes | State::Mode3ObjectLow | State::Mode3ObjectHigh
            );
            let second = !matches!(pace.state, State::Mode3ObjectAttributes) | (pace.wait == 1);
            if reads {
                // The reads begin a dot after the stop at the earliest: the
                // netlist drew its two pixels, and stands still from the
                // attributes' second dot.
                (g.extra == 2) & (!second | g.frozen)
            } else if fetching(pace) {
                (g.extra >= 1) & (!g.frozen | (g.extra == 2))
            } else if g.lag == 2 {
                // Ceres's first pixel past the abort, or past an object it
                // did not stop for.
                g.extra <= 1
            } else {
                (g.extra == 0) & (!g.frozen | (g.lag == 1))
            }
        }
    }
}

/// While both stand still for an object, the netlist's fetcher counts a dot
/// a dot: two steps behind ceres's while ceres waits for the tile, then on
/// to done as ceres reads (4 as it starts, 7 by the low byte), or further
/// (its fine scroll's count, or an earlier object of the tile).
pub(super) const fn fetch_age_ok(pace: &Pace, run: &Mode3Run, g: Ghost) -> bool {
    let (_, net_len) = shifted(&run.bg, g.extra);
    let fine = fine_of(net_len);
    if matches!(
        pace.state,
        State::Mode3ObjectFetch
            | State::Mode3ObjectAttributes
            | State::Mode3ObjectLow
            | State::Mode3ObjectHigh
    ) & !matches_step(run.bg.step, FetcherStep::Push)
    {
        // The fetch began with the fetcher at its high byte's second dot or
        // further, a tile in the FIFO, and stepped it to its push.
        return false;
    }
    if matches!(pace.state, State::Mode3ObjectFetch)
        & (g.since_push == 2)
        & (g.extra == 2)
        & (net_len > run.bg.fifo.len())
    {
        // Two pixels or fewer left: ceres's fetcher waited at its push, and
        // the fetch began in the dot of the stop.
        return false;
    }
    if matches!(pace.state, State::Mode3ObjectWait | State::Mode3ObjectFetch)
        & (g.since_push == 2)
        & (g.extra == 2)
    {
        // The fetch waited for the tile, so ceres's fetcher was not at its
        // push when it stopped: the netlist's runs two steps behind it, and
        // the fetch began as ceres's reached its high byte's second dot.
        let step = if matches!(pace.state, State::Mode3ObjectFetch) {
            FetcherStep::DataHighT2 as u8 + 1
        } else {
            run.bg.step as u8
        };
        return g.age == step.wrapping_sub(2);
    }
    if fetching(pace) & (g.since_push <= 1) & (g.extra == 2) {
        // The next object at the same X: the netlist's fetcher was done
        // long before.
        return (g.age == 7) | ((net_len > run.bg.fifo.len()) & (g.age == fine));
    }
    if matches!(pace.state, State::Mode3ObjectAttributes)
        & (pace.wait == 2)
        & (g.since_push == 2)
        & !g.frozen
        & (net_len <= run.bg.fifo.len())
    {
        // The fetch began in the dot of the stop, ceres's fetcher at its high
        // byte's second dot or further (the netlist's at 3 or more), and the
        // netlist drew on for two dots.
        return g.age >= 5;
    }
    if !(fetching(pace) & g.frozen & (g.since_push == 2)) {
        return true;
    }
    if net_len > run.bg.fifo.len() {
        return (g.age == fine) | (g.age == 7);
    }
    let phase = match pace.state {
        State::Mode3ObjectWait => (run.bg.step as u8).wrapping_sub(2),
        State::Mode3ObjectFetch => 4,
        State::Mode3ObjectAttributes => {
            if pace.wait == 2 {
                5
            } else {
                6
            }
        }
        _ => 7,
    };
    // At least: an earlier object in the tile left the fetcher further on.
    g.age >= if fine > phase { fine } else { phase }
}

/// Ceres's fetcher: a tile's fetch takes six dots and waits to push its row
/// until the FIFO is empty (`step_for`), as the netlist's does a fine scroll
/// count behind; once the netlist's fetcher ran on while the pixels stood
/// still (its age past the fine scroll's count), ceres's ran on too, two
/// steps ahead of the netlist's count, to its push.
pub(super) const fn fetcher_ok(pace: &Pace, run: &Mode3Run, g: Ghost) -> bool {
    let bg = &run.bg;
    let len = bg.fifo.len();
    let step = bg.step;
    let (_, net_len) = shifted(bg, g.extra);
    // Ceres pushed its row a dot or two ago, before the netlist's pixels
    // reach the tile and its fetcher restarts for it (none in the first
    // round, whose row mode 3 started with).
    let fresh = matches_step(step, step_for(len))
        & (len >= FULL - 1)
        & (net_len >= FULL - 1)
        & !(first_round(bg) & !g.rerun & (g.window == 0));
    // Ceres's second count in the dot of an abort popped the first pixel of
    // the row its fetcher pushed there: the fetcher is a step behind to the
    // tile's end, which the netlist's sprite fetch runs to.
    let to_go = if (g.lag == 1) & ((g.runs_on == 0) | (g.runs_on == 6)) {
        7
    } else if g.lag == 1 {
        0
    } else {
        7_u8.wrapping_sub(g.runs_on)
    };
    if !settled(g) & (g.lag <= 1) & (len == to_go) & matches_step(step, step_for(len + 1)) {
        return true;
    }
    // In the first round at rest (no object at X 0 to 7 fetched in it) the
    // fetcher keeps to the FIFO.
    let rests = (g.since_push == 2) & (g.extra == 0) & !g.frozen & (g.age == fine_of(len));
    // An object's fetch waits for the fetcher's tile (`WaitForTile`), and
    // leaves it at its push: it fetches again only after a row was pushed
    // (none in the first round).
    let pushed_row = (len >= FULL - 1) & !(first_round(bg) & !g.rerun & (g.window == 0));
    let after_object = (g.since_push < 2) & !pushed_row;
    if after_object & !matches_step(step, FetcherStep::Push) {
        return false;
    }
    // In the first round the fetcher started with the lead-in and steps with
    // each pixel, and an object's fetch only takes it further.
    if first_round(bg) & !g.rerun & (g.window == 0) & ((step as u8) < (step_for(len) as u8)) {
        return false;
    }
    if first_round(bg) & !g.rerun & (g.window == 0) & !fetching(pace) & rests {
        matches_step(step, step_for(len))
    } else if !fetching(pace) & (len == FULL) {
        // A full FIFO after a pixel: its row was pushed in this dot.
        matches_step(step, FetcherStep::GetTileT1)
    } else if net_len > len {
        // The netlist's pixels went on into the next tile: ceres's fetcher
        // waits to push it.
        matches_step(step, FetcherStep::Push)
    } else if g.age == fine_of(net_len) {
        // While ceres stops for an object its fetcher runs on with the
        // netlist's pixels; otherwise it keeps to its own FIFO.
        let ran_on = fetching(pace) | (g.lag == 2);
        matches_step(step, step_for(if ran_on { net_len } else { len }))
    } else if g.age <= 3 {
        step as u8 == g.age + 2
    } else {
        matches_step(step, FetcherStep::Push) | fresh
    }
}

/// The netlist's fine scroll still has to compare the positions ceres's
/// last two dots compared, the one before with `latched` (its count is then
/// 6 minus the FIFO's length), the last with `mixer_scx`: each matches if
/// and only if ceres's did. Its first fetch not done (the FIFO's first pixel
/// popped, `first_round`), its next dot does not compare. Ceres at position
/// `p`, `len` pixels of its tile left.
pub(super) const fn pending_compares(
    p: i16,
    len: u8,
    latched: u8,
    mixer_scx: u8,
    rerun: bool,
) -> bool {
    let count = FINE_AHEAD.wrapping_sub(len) & 7;
    let compares = !((p + len as i16 <= 0) & !rerun & (len == FULL - 1));
    let next = compares & (count == latched & 7);
    let after = (count + 1) & 7 == mixer_scx & 7;
    if p > LAST_DISCARDED {
        // The netlist has matched too, or matches in its next dot.
        true
    } else if p == LAST_DISCARDED {
        // Ceres matched the dot before: the netlist matches in its next dot,
        // and stops comparing.
        next
    } else {
        // Ceres matched in its last dot (-7), or has not.
        !next & (after == (p == LAST_DISCARDED - 1))
    }
}
