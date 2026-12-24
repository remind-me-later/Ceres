//! The objects: ceres's against the netlist's sprite store.

#[cfg_attr(
    not(test),
    expect(clippy::wildcard_imports, reason = "the check's parts share its items")
)]
use super::*;

/// As the line's loop starts, ceres's objects and the netlist's store hold
/// the same sprites (the OAM scan's proofs), none fetched.
pub(super) fn starting_objects(l: &Mode3Loop, net: &NetPipeline) -> bool {
    let rest = Ghost::at_rest(&l.mode3.run.bg);
    (net.fetched == 0)
        & !l.mode3.run.object_fetch_aborted
        & !l.mode3.run.objects_turned_on
        & objects_ok(l, rest)
        & objects_agree(l, net, rest)
}

/// Ceres's objects: left to draw from the nearest, of those the search
/// found, at X 8 or more if the window starts at WX 0 (those at X 0 to 7,
/// fetched in the lead-in, which runs in the window there, are left out,
/// `lead-in-objects`), none left behind the position (one at X 0 only at
/// the lead-in's start, before it ran again); while it fetches one, it is
/// the nearest, at the position's X (X 0 from the lead-in's start to its
/// discard's end).
pub(super) fn objects_ok(l: &Mode3Loop, g: Ghost) -> bool {
    let objs = &l.mode3.run.objs;
    let at = l.mode3.run.bg.object_match_x();
    let mut ok = (objs.count <= objs.found) & (objs.found <= MAX_OBJECTS);
    let mut i = 0;
    while i < MAX_OBJECTS {
        if i < objs.count {
            // Objects at X 0 to 7 are fetched in the lead-in: with the window
            // off or starting past WX 0 (`lead-in-objects`).
            ok &= (objs.entries[i].x >= FIRST_OBJECT_X) | !l.window_enabled | (l.wx != 0);
            if i + 1 < objs.count {
                ok &= objs.entries[i].x >= objs.entries[i + 1].x;
            }
        }
        i += 1;
    }
    let next = objs.next();
    // With the objects off, the loop drops those it passed a dot later.
    let ahead = match next {
        Some(e) => {
            !l.objects_enabled
                | (e.x > at)
                | (e.x == at)
                    & ((at != 0) | (signed(l.mode3.run.bg.position) == LEAD_IN) & !g.rerun)
        }
        None => true,
    };
    let fetched = match next {
        // Or was, as the write that turns them off lands early (`land_clear`).
        Some(e) => (l.objects_enabled | (g.lag >= 2)) & (e.x == at),
        None => false,
    };
    // With the objects off nothing stops the pixels, but as the netlist ends
    // a fetch ceres aborted; its fetcher may have run ahead in a fetch before
    // they were turned off.
    let quiet_line = l.objects_enabled | at_ease(g) | !settled(g);
    // The fetch waits for the tile while the fetcher has not reached its
    // high byte's second dot, a step a dot (or the FIFO ran out and got its
    // row).
    let step = l.mode3.run.bg.step as u8;
    let waits = !matches!(l.sleep().state, State::Mode3ObjectWait)
        | (step <= FetcherStep::DataHighT2 as u8)
        | ((l.mode3.run.bg.fifo.len() == FULL)
            & matches_step(l.mode3.run.bg.step, FetcherStep::GetTileT1));
    ok & ahead & (!fetching(&l.sleep()) | fetched) & quiet_line & waits
}

/// No object's fetch holds the netlist's pixels, nor did in the last dots:
/// they stand where ceres's do.
const fn at_ease(g: Ghost) -> bool {
    (g.since_push == 2) & (g.extra == 0) & !g.frozen
}

/// The first X at which the two sides' objects are compared: with the
/// objects off, the one ceres's position is at. It drops an object it passed
/// a dot later, and the netlist's pixel counter, two dots behind, passes it
/// two dots later.
const fn compared_from(l: &Mode3Loop) -> u8 {
    if l.objects_enabled {
        0
    } else {
        l.mode3.run.bg.object_match_x()
    }
}

/// The netlist's sprite store against ceres's objects: at each X up to 167
/// (with the objects off, from ceres's position on, `compared_from`),
/// as many slots not fetched yet whose X its pixel counter has not passed as
/// ceres has objects left (and the one ceres pushed in this dot, which the
/// netlist fetches a dot later).
pub(super) fn objects_agree(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    // The object ceres pushed in this dot, still in the netlist's store.
    let from = compared_from(l);
    let mut ok = (g.since_push != 0) | (net.px < from) | same_at(l, net, g, net.px);
    let mut slot = 0;
    while slot < SLOTS {
        ok &= (net.xs[slot] < from) | slot_agrees(l, net, g, slot);
        slot += 1;
    }
    let mut i = 0;
    while i < MAX_OBJECTS {
        ok &= (l.mode3.run.objs.entries[i].x < from) | object_agrees(l, net, g, i);
        i += 1;
    }
    ok
}

/// `objects_agree` at the X of the store's `slot`, if it holds an object.
fn slot_agrees(l: &Mode3Loop, net: &NetPipeline, g: Ghost, slot: usize) -> bool {
    !net_object(net, slot) || same_at(l, net, g, net.xs[slot])
}

/// `objects_agree` at the X of ceres's object `i`, if it is left.
fn object_agrees(l: &Mode3Loop, net: &NetPipeline, g: Ghost, i: usize) -> bool {
    let objs = &l.mode3.run.objs;
    !(i < objs.count && objs.entries[i].x <= LAST_OBJECT_X) || same_at(l, net, g, objs.entries[i].x)
}

/// As many objects at `x` on both sides.
fn same_at(l: &Mode3Loop, net: &NetPipeline, g: Ghost, x: u8) -> bool {
    net_objects_at(net, x) == objects_at(l, net, g, x)
}

/// `objects_agree` at `x` alone. It holds at every `x` if and only if
/// `objects_agree` does (lean/'s `objects_agree_iff`): the dot's harnesses
/// take one, any, for the 21 that `objects_agree` looks at.
pub(super) fn objects_agree_at(l: &Mode3Loop, net: &NetPipeline, g: Ghost, x: u8) -> bool {
    let looked_at = (x <= LAST_OBJECT_X) | (g.since_push == 0) & (x == net.px);
    !(looked_at & (x >= compared_from(l))) || same_at(l, net, g, x)
}

/// No object is at hand on either side: ceres fetches none and the netlist's
/// pixels stand where its own do, and neither side holds one from the
/// netlist's pixel counter to ceres's position; on a line with objects at X 0
/// to 7 the position is past the lead-in, too. There LCDC's object bit is read
/// by neither pipeline, so the CPU can turn the objects on or off
/// (`turning_objects_agrees`), and the netlist's latch of the bit can lag
/// ceres's (`related`). Such a line with the window armed is left out, and the
/// window until it has drawn past WX: their shapes read the bit.
pub(crate) fn clear_of_objects(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    let run = &l.mode3.run;
    let p = signed(run.bg.position);
    // What ceres's write asks of the loop: no fetch to abort, no object just
    // passed (`Ppu::write_lcdc`).
    !run.fetching_object
        & !run.passed_object()
        & !fetching(&l.sleep())
        & at_ease(g)
        & settled(g)
        & ((p >= 0) | !lead_in_objects(l))
        & (!l.window_enabled
            | !lead_in_objects(l)
                & ((g.window == 0) | (g.window == INSIDE) & (p + 3 >= wide(l.wx))))
        & none_up_to(l, net, run.bg.object_match_x())
}

/// Neither side holds an object at X `at` or before that it has not passed.
const fn none_up_to(l: &Mode3Loop, net: &NetPipeline, at: u8) -> bool {
    let objs = &l.mode3.run.objs;
    let mut none = true;
    let mut i = 0;
    while i < MAX_OBJECTS {
        none &= !(i < objs.count && objs.entries[i].x <= at);
        i += 1;
    }
    let mut slot = 0;
    while slot < SLOTS {
        none &= !(net_object(net, slot) & (net.xs[slot] <= at));
        slot += 1;
    }
    none
}

/// The object whose fetch the write aborted in ceres's loop is in the
/// netlist's store until its latch takes the write, the next its pixel
/// counter meets (but for one it is about to be done with).
pub(super) fn aborted_object_held(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    if g.lag == 0 {
        return true;
    }
    // Ceres's position was at its X as the write landed, and is a pixel past
    // it each dot since (at X 0, from the lead-in's start).
    let position = l.mode3.run.bg.position;
    let passed = if l.mode3.run.object_fetch_aborted {
        0
    } else {
        3_u8.wrapping_sub(g.lag)
    };
    let at = if signed(position) + 8 > wide(passed) {
        position.wrapping_add(8).wrapping_sub(passed)
    } else {
        0
    };
    let x = wide(at);
    let pushed = u8::from(g.since_push == 0);
    let px = wide(net.px);
    (px <= x)
        & if px == x {
            net_objects_at(net, net.px) > pushed
        } else {
            (net_objects_at(net, net.px) == pushed)
                & ((px + 1 == x) | (net_objects_at(net, net.px.wrapping_add(1)) == 0))
                & (px + 2 >= x)
                & (net_objects_at(net, at) > 0)
        }
}

/// A slot of the store holds an object the netlist will still fetch.
pub(super) const fn net_object(net: &NetPipeline, slot: usize) -> bool {
    (net.fetched & (1 << slot) == 0)
        & (net.xs[slot] != NO_X)
        & (net.xs[slot] >= net.px)
        & (net.xs[slot] <= LAST_OBJECT_X)
}

pub(super) const fn net_objects_at(net: &NetPipeline, x: u8) -> u8 {
    let mut n = 0;
    let mut slot = 0;
    while slot < SLOTS {
        if net_object(net, slot) & (net.xs[slot] == x) {
            n += 1;
        }
        slot += 1;
    }
    n
}

pub(super) fn objects_at(l: &Mode3Loop, net: &NetPipeline, g: Ghost, at: u8) -> u8 {
    let objs = &l.mode3.run.objs;
    let mut found = u8::from((g.since_push == 0) & (at == net.px));
    let mut i = 0;
    while i < MAX_OBJECTS {
        if (i < objs.count) && (objs.entries[i].x == at) {
            found += 1;
        }
        i += 1;
    }
    found
}

/// The sprite store's fetched slots hold no X.
pub(super) const fn store_holds(net: &NetPipeline) -> bool {
    let mut holds = true;
    let mut slot = 0;
    while slot < SLOTS {
        holds &= (net.fetched & (1 << slot) == 0) | (net.xs[slot] == NO_X);
        slot += 1;
    }
    holds
}

/// The line has an object at X 0 to 7 (left or dropped): fetched in the
/// lead-in, where the netlist's history is not the resting one.
pub(super) const fn lead_in_objects(l: &Mode3Loop) -> bool {
    let objs = &l.mode3.run.objs;
    let mut any = false;
    let mut i = 0;
    while i < MAX_OBJECTS {
        any |= (i < objs.found) & (objs.entries[i].x < FIRST_OBJECT_X);
        i += 1;
    }
    any
}
