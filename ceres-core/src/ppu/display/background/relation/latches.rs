//! The sprite whose tile and attributes OAM's latches took last, on each
//! side, through mode 3's dots.
//!
//! The netlist opens its latches while its sprite fetch reads
//! (`fetch_read`), on the word of the sprite its store's index lines name:
//! the lowest slot whose X the pixel counter matches (`lowest_slot`). Ceres
//! latches the sprite it fetches, last as it reads its attributes
//! (`Mode3Ppu::read_object_attributes`, entering `Mode3ObjectAttributes`;
//! `latch_object` before it matters only to a fetch cut short, which a line
//! with LCDC held, as the relation has it, does not do). Here each side's
//! latch is the sprite's OAM index, which `latch_dot` follows through a dot,
//! and `latches_agree` relates them by where ceres's loop sleeps. At the
//! line's end both name the same sprite.
//!
//! It rests on the store holding ceres's objects (`ids_held`): each one
//! ceres has left is in a slot with its index and X, the slots in index
//! order. With the counts at each X (`objects_agree`), the slot the netlist
//! takes is ceres's next object's.

#[cfg_attr(
    not(test),
    expect(clippy::wildcard_imports, reason = "the check's parts share its items")
)]
use super::*;
use crate::ppu::{
    Oam,
    display::objects::relation::{fetch_read, lowest_slot},
};

/// What the latches need beside the loop and the pipeline: the sprite each
/// slot of the store holds, the store's index lines, and the sprite each
/// side's latches took last, the netlist's (`taken`) and ceres's (`read`).
#[derive(Clone, Copy)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) struct Latching {
    pub ids: [Option<u8>; MAX_OBJECTS],
    pub lines: u8,
    pub taken: u8,
    pub read: u8,
    /// The index lines have named one of OAM's sprites after every edge.
    pub named: bool,
}

/// An edge of the netlist's: its latches take the index lines' sprite while
/// the fetch reads, and the lines then follow the pixel counter's matches.
const fn latch_edge(s: &mut Latching, net: &NetPipeline) {
    if fetch_read(net) {
        s.taken = s.lines;
    }
    s.lines = lowest_slot(s.lines, net.matches(&net.inputs), &s.ids);
    s.named &= s.lines < Oam::OBJECTS;
}

/// The sprite ceres fetches next.
pub(crate) const fn fetched_index(l: &Mode3Loop) -> Option<u8> {
    let count = l.mode3.run.objs.count;
    if (count >= 1) & (count <= MAX_OBJECTS) {
        Some(l.mode3.run.objs.entries[count - 1].index)
    } else {
        None
    }
}

const fn is_fetched(l: &Mode3Loop, sprite: u8) -> bool {
    match fetched_index(l) {
        Some(f) => f == sprite,
        None => false,
    }
}

/// Ceres's latch after a dot: the fetched sprite's, if the loop has just
/// read its attributes.
const fn latch_ceres(s: &mut Latching, l: &Mode3Loop) {
    if matches!(l.sleep().state, State::Mode3ObjectAttributes) & (l.sleep().wait == 2)
        && let Some(f) = fetched_index(l)
    {
        s.read = f;
    }
}

/// The two latches by where ceres's loop sleeps. Outside a fetch they hold
/// the same sprite. In one the netlist latches the fetched sprite first (as
/// ceres waits), ceres as it reads the attributes, and the netlist has by
/// the attributes' second dot.
pub(crate) const fn latches_agree(l: &Mode3Loop, s: &Latching) -> bool {
    let same = s.taken == s.read;
    let ceres = is_fetched(l, s.read);
    let net = is_fetched(l, s.taken);
    match l.sleep().state {
        State::Mode3Pixel | State::Mode3WindowDelay | State::HBlankStart => same,
        State::Mode3ObjectWait | State::Mode3ObjectFetch => same | net,
        State::Mode3ObjectAttributes => ceres & ((l.sleep().wait == 2) | net),
        State::Mode3ObjectLow | State::Mode3ObjectHigh => ceres & net,
        _ => false,
    }
}

/// Each object ceres has left, and the one it pushed in this dot (`entries
/// [count]`, which the netlist marks fetched a dot later), is in a slot not
/// fetched yet, with its index and X; ceres's list is in its order (X, then
/// index, descending), the slots' sprites are in index order, and an empty
/// slot holds no X.
pub(crate) const fn ids_held(
    l: &Mode3Loop,
    net: &NetPipeline,
    ids: &[Option<u8>; MAX_OBJECTS],
    g: Ghost,
) -> bool {
    let count = l.mode3.run.objs.count;
    let held_count = if g.since_push == 0 {
        count.wrapping_add(1)
    } else {
        count
    };
    let mut ok = (count <= MAX_OBJECTS) & (held_count <= MAX_OBJECTS);
    // The pushed one is at the pixel counter, where the netlist fetches it.
    if (g.since_push == 0) & (count < MAX_OBJECTS) {
        ok &= l.mode3.run.objs.entries[count].x == net.px;
    }
    let mut i = 0;
    while i < MAX_OBJECTS {
        if i < held_count {
            let e = l.mode3.run.objs.entries[i];
            let mut held = false;
            let mut slot = 0;
            while slot < SLOTS {
                held |= holds(
                    ids[slot],
                    e.index,
                    (net.xs[slot] == e.x) & (net.fetched & (1 << slot) == 0),
                );
                slot += 1;
            }
            ok &= held;
            if i >= 1 {
                let before = l.mode3.run.objs.entries[i - 1];
                ok &= (before.x > e.x) | ((before.x == e.x) & (before.index > e.index));
            }
        }
        i += 1;
    }
    let mut last: i32 = -1;
    let mut slot = 0;
    while slot < SLOTS {
        let (sound, index) = in_order(ids[slot], last, net.xs[slot]);
        ok &= sound;
        last = index;
        slot += 1;
    }
    ok
}

/// The slot holds the sprite `index`, at an X that is `at`.
const fn holds(slot: Option<u8>, index: u8, at: bool) -> bool {
    match slot {
        Some(k) => (k == index) & at,
        None => false,
    }
}

/// A slot after one that held `last`: its sprite, one of OAM's, comes later
/// in it, or the slot is empty and holds no X. And the last sprite held so far.
const fn in_order(slot: Option<u8>, last: i32, x: u8) -> (bool, i32) {
    match slot {
        Some(k) => ((k as i32 > last) & (k < Oam::OBJECTS), k as i32),
        None => (x == NO_X, last),
    }
}

/// `ids_held` with nothing fetched yet: what the latches' relation takes as
/// the line's loop starts (`glue::scan::start_holds_ids`, from the scan's).
pub(crate) const fn ids_at_rest(
    l: &Mode3Loop,
    net: &NetPipeline,
    ids: &[Option<u8>; MAX_OBJECTS],
) -> bool {
    ids_held(l, net, ids, Ghost::at_rest(&l.mode3.run.bg))
}

/// The latches' part of a related pair: `latches_agree`, `ids_held`, and the
/// index lines at the slot the pixel counter matches, if it matches one,
/// naming one of OAM's sprites, as they have after every edge; the sprite
/// ceres fetches next one of OAM's too.
pub(crate) const fn latch_related(
    l: &Mode3Loop,
    net: &NetPipeline,
    s: &Latching,
    g: Ghost,
) -> bool {
    latches_agree(l, s)
        & ids_held(l, net, &s.ids, g)
        & (lowest_slot(s.lines, net.matches(&net.inputs), &s.ids) == s.lines)
        & (s.lines < Oam::OBJECTS)
        & s.named
        & fetches_in_oam(l)
}

/// The sprite ceres fetches next is one of OAM's.
const fn fetches_in_oam(l: &Mode3Loop) -> bool {
    match fetched_index(l) {
        Some(f) => f < Oam::OBJECTS,
        None => true,
    }
}

/// Ceres's loop leaves a sprite's fetch only past its attributes, from a
/// dot's start in `before`, fetching `was`: from the sprite's wait or its
/// fetch it stays in them or reads the attributes, the sprite the same, and
/// it comes to the attributes from those alone, with the two dots of their
/// read to sleep. (Ceres may latch the sprite early, as it waits: its latch
/// is `read`'s again once the attributes are read.)
pub(crate) const fn fetch_goes_on(before: State, was: Option<u8>, l: &Mode3Loop) -> bool {
    let fetching = matches!(before, State::Mode3ObjectWait | State::Mode3ObjectFetch);
    let attributes = matches!(before, State::Mode3ObjectAttributes);
    let same = match was {
        Some(k) => is_fetched(l, k),
        None => false,
    };
    match l.sleep().state {
        State::Mode3ObjectWait | State::Mode3ObjectFetch => !fetching | same,
        State::Mode3ObjectAttributes => {
            (fetching & same & (l.sleep().wait == 2)) | (attributes & same)
        }
        _ => !fetching,
    }
}

/// `step_agrees`'s dot with the latches followed.
pub(crate) fn latch_dot(
    l: &mut Mode3Loop,
    net: &mut NetPipeline,
    s: &mut Latching,
    mixer_scx: u8,
    reads: Reads,
    rising: EdgeInputs,
    falling: EdgeInputs,
) {
    let drawn = drawn(&l.sleep());
    l.mixer_scx = mixer_scx;
    if !drawn {
        ceres_dot(l, reads);
        latch_ceres(s, l);
    }
    net.edge(rising);
    latch_edge(s, net);
    net.edge(falling);
    latch_edge(s, net);
}

/// `start_agrees`'s first dot with the latches followed.
pub(crate) fn latch_first_dot(
    l: &mut Mode3Loop,
    net: &mut NetPipeline,
    s: &mut Latching,
    mixer_scx: u8,
    reads: Reads,
    rising: EdgeInputs,
    falling: EdgeInputs,
) {
    l.mixer_scx = mixer_scx;
    ceres_first_dot(l, reads);
    latch_ceres(s, l);
    net.edge(rising);
    latch_edge(s, net);
    net.edge(falling);
    latch_edge(s, net);
}
