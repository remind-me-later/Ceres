//! The line's length through mode 3 (`dmg-lines-not-cut`): ceres's loop
//! counts each dot it sleeps into the line's length (`cycles_for_line`,
//! `Pace::sleep_in_line`), from 89 where it starts (`proofs::between_lines`
//! at `Mode3Start`). Each dot of a related pair (the relation is what says
//! which states the loop reaches) keeps the length, with the dots the loop
//! has yet to sleep without a pixel (`pending`: the FIFO's refill, the rest
//! of an object's fetch), within a budget (`within_budget`): a dot per
//! pixel position from the lead-in's start, and a few for what holds the
//! pixels back, the first tile, the window's start, each object fetched,
//! and each restart of the lead-in. The lead-in restarts at -9 when no
//! position matched SCX's low bits, which a write to SCX in it can bring
//! about (`Popped::Restarted`): each restart costs `RESTART` dots, and
//! nothing bounds how many a program brings about. Without restarts the
//! loop ends mode 3 within `LONGEST` dots, 387, short of 450, where the
//! state machine between lines takes it; a line is not cut while the
//! lead-in restarts at most seven times. The test ROMs restart it at most
//! once on a DMG line.

#[cfg_attr(
    not(test),
    expect(clippy::wildcard_imports, reason = "the check's parts share its items")
)]
use super::*;
use crate::ppu::display::MODE2_LENGTH;

/// The line's length as mode 3's loop starts.
pub(crate) const START: i32 = MODE2_LENGTH + 4 + 5;

/// The dots the first tile's fetch holds the pixels back, the window's
/// start, and an object's fetch.
const FIRST_TILE: i32 = 6;
const WINDOW_START: i32 = 6;
const OBJECT: i32 = 11;

/// The dots an object waits for the fetcher's next tile once it pushed one.
const TILE_WAIT: i32 = 5;

/// The dots a restart of the lead-in costs: the dot, and the seven
/// positions it goes back (-9 to -16).
pub(crate) const RESTART: i32 = 8;

/// The most dots a DMG line counts by the end of mode 3, but for the
/// lead-in's restarts: from the start, the 176 positions from the
/// lead-in's, the first tile, the window's start and ten objects.
pub(crate) const LONGEST: i32 = START + 176 + FIRST_TILE + WINDOW_START + OBJECT * 10;

/// An object's fetch is under way.
const fn fetching(state: State) -> bool {
    matches!(
        state,
        State::Mode3ObjectWait
            | State::Mode3ObjectFetch
            | State::Mode3ObjectAttributes
            | State::Mode3ObjectLow
            | State::Mode3ObjectHigh
    )
}

/// The dots before the fetcher pushes a row into the empty FIFO: to its
/// tile's high byte, and the push's; none with pixels in it.
const fn to_push(bg: &Background) -> i32 {
    if !bg.fifo.is_empty() {
        0
    } else if matches!(bg.step, FetcherStep::Push) {
        1
    } else {
        FetcherStep::DataHighT2 as i32 - bg.step as i32 + 1
    }
}

/// The dots ceres's loop has yet to sleep without a pixel, past the sleep
/// it is in (which the length counts already): the FIFO's refill, and an
/// object's fetch, which waits for the refill and for the fetcher's next
/// tile up to its high byte, then sleeps 1, 2, 2 and 1 dots.
const fn pending(pace: &Pace, run: &Mode3Run) -> i32 {
    let bg = &run.bg;
    let tile = if (bg.step as u8) < (FetcherStep::DataHighT2 as u8) {
        FetcherStep::DataHighT2 as i32 - bg.step as i32
    } else {
        0
    };
    if run.bg.position == PX_WIDTH {
        // Drawn: the loop sleeps no more.
        return 0;
    }
    match pace.state {
        State::Mode3ObjectWait if bg.fifo.is_empty() => to_push(bg) + TILE_WAIT + 6,
        State::Mode3ObjectWait => tile + 6,
        State::Mode3ObjectFetch => 5,
        State::Mode3ObjectAttributes => 3,
        State::Mode3ObjectLow => 1,
        _ => to_push(bg),
    }
}

/// The line's length so far is within what the loop's progress allows.
#[expect(
    clippy::cast_possible_truncation,
    clippy::cast_possible_wrap,
    reason = "objects_fit: at most ten objects"
)]
pub(crate) const fn within_budget(l: &Mode3Loop, restarts: u8) -> bool {
    let pace = &l.sleep();
    let run = &l.mode3.run;
    // Checked first: the length minus its start must not overflow.
    if pace.cfl < START {
        return false;
    }
    let window = run.window.wx_triggered | matches!(pace.state, State::Mode3WindowDelay);
    let objects = (run.objs.found - run.objs.count) as i32 + fetching(pace.state) as i32;
    let pixels = signed(run.bg.position) as i32 - LEAD_IN as i32;
    objects_fit(l)
        & (pace.cfl - START + pending(pace, run)
            <= pixels
                + FIRST_TILE
                + WINDOW_START * window as i32
                + OBJECT * objects
                + RESTART * restarts as i32)
}

/// A dot of ceres's loop from a related pair (but the pipeline's own
/// flip-flops), as `step_agrees` takes it, `restarts` restarts of the
/// lead-in into the line: the length stays within the budget, a restart
/// more if the dot restarted the lead-in, and the dots it has run (its
/// length less what it has yet to sleep, for a sleep counts its dots into
/// the length as it starts) one more; drawn, the line is at most `LONGEST`
/// dots long and `RESTART` a restart.
#[expect(
    clippy::cast_lossless,
    reason = "Aeneas (lean/) does not model i32::from(u8)"
)]
pub(crate) fn dot_keeps_budget(
    l: Mode3Loop,
    net: &NetPipeline,
    g: Ghost,
    mixer_scx: u8,
    reads: Reads,
    restarts: u8,
) -> bool {
    if !(related_but_pipeline(&l, net, g)
        & lead_in_matches(&l, mixer_scx)
        & within_budget(&l, restarts)
        & (restarts < u8::MAX))
    {
        return true;
    }
    if drawn(&l.sleep()) {
        return l.sleep().cfl <= LONGEST + RESTART * restarts as i32;
    }
    let before = l.mode3.run.bg.position;
    let clock = l.sleep().cfl - l.sleep().wait;
    let mut l = l;
    l.mixer_scx = mixer_scx;
    ceres_dot(&mut l, reads);
    let restarted = (before == pos(-9)) & (l.mode3.run.bg.position == pos(-16));
    within_budget(&l, restarts + u8::from(restarted))
        & (l.sleep().cfl - l.sleep().wait == clock + 1)
}

/// Within the budget, a related pair's line (but the pipeline's own
/// flip-flops) is at most `LONGEST` dots long and `RESTART` a restart: what
/// it has yet to sleep is never less than nothing, nor its position past
/// the line's width.
#[expect(
    clippy::cast_lossless,
    reason = "Aeneas (lean/) does not model i32::from(u8)"
)]
pub(crate) fn budget_bounds(l: &Mode3Loop, net: &NetPipeline, g: Ghost, restarts: u8) -> bool {
    !(related_but_pipeline(l, net, g) & within_budget(l, restarts))
        | (l.sleep().cfl <= LONGEST + RESTART * restarts as i32)
}

/// The loop's first dot, from the pairs `start_agrees` takes with the line
/// `START` dots long: the length is within the budget, the lead-in not
/// restarted, and the dots it has run `START`.
pub(crate) fn start_keeps_budget(
    l: Mode3Loop,
    net: &NetPipeline,
    mixer_scx: u8,
    reads: Reads,
) -> bool {
    if !(start_before(&l, net) & (l.sleep().cfl == START)) {
        return true;
    }
    let mut l = l;
    l.mixer_scx = mixer_scx;
    ceres_first_dot(&mut l, reads);
    within_budget(&l, 0) & (l.sleep().cfl - l.sleep().wait == START)
}

/// Line 0's first dot after the LCD is turned on, which starts the loop two
/// dots further into the line (`FirstLineMode3`'s shorter mode 0): from the
/// pairs `start_agrees` takes with the line `START + 2` dots long, the length
/// is within the budget of one restart of the lead-in (eight dots, the two
/// with room to spare), and the dots it has run `START + 2`.
pub(crate) fn first_start_keeps_budget(
    l: Mode3Loop,
    net: &NetPipeline,
    mixer_scx: u8,
    reads: Reads,
) -> bool {
    if !(start_before(&l, net) & (l.sleep().cfl == START + 2)) {
        return true;
    }
    let mut l = l;
    l.mixer_scx = mixer_scx;
    ceres_first_dot(&mut l, reads);
    within_budget(&l, 1) & (l.sleep().cfl - l.sleep().wait == START + 2)
}
