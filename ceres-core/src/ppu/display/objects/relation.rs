//! The OAM scan's bisimulation with the netlist, cut into one sprite's
//! window, as functions that Kani proves for every argument and Aeneas takes
//! to Lean (`lean/`), as `memory::dma::relation` does for the OAM DMA.
//!
//! `NetScan` (`ceres_netlist::oam_scan`) and OAM's latches
//! (`ceres_netlist::oam::NetOamLatches`) step edge by edge on the line
//! timing's clocks (`bisim.rs` relates them to ceres's half dot
//! `h`): `wuvu` rises at `h = 4j - 2`, and the scan's index goes to sprite
//! `j + 1`; OAM's second latches take the Y the first read in the window
//! before (sprite `j`'s), and the scan saves sprite `j` at `4j - 1` and `4j`
//! if it is on the line and the store has room; the count rises as the next
//! window starts. Ceres's search reads sprite `j + 1` at `4j + 1`
//! (`mapping-scan-reads`), the window's last half dot. So a step is the
//! netlist's window `j`, its edges `4j - 2` to `4j + 1`, then ceres's read of
//! sprite `j + 1`; and between steps ceres is a sprite ahead of the saves.
//!
//! Windows 0 and 1 carry the scan's start (`start_scan`, `anel`), and the
//! last its stop, so a scan is `lead_in` (from the line's end, `h = -8`, to
//! the boundary of window 2), `step` for windows 2 to 38, which leave the
//! pair `related` again, and `tail` (windows 39 and 40, to mode 3). Kani
//! proves the three; Lean carries `step` over the windows
//! (`lean/Ceres/Bisim/Scan.lean`), and cuts the scan into dots, the pairs
//! between them reached from those the three relate
//! (`lean/Ceres/Bisim/ScanDots.lean`).
//!
//! As in `bisim::netlist_scan_selection`: a visible line, LCDC bit
//! 2 the same throughout, no OAM DMA, the CPU not addressing OAM. Ceres's
//! side is its search's latches and the first ten sprites it finds on the
//! line, in index order, which `ObjectSearch::consider` keeps
//! (`search-keeps-first-ten`).
//!
//! The store's X, edge by edge (`store_at`, `store_agrees`): OAM's odd
//! latches take the X beside the Y under the same strobes, and a save latches
//! the second's X into the slot (`store_edge`), so each slot the scan fills
//! holds the X OAM gave for its sprite (`store-saves-x`).
//!
//! Written as Aeneas takes it, as ceres-netlist is (see its crate
//! documentation).
#![cfg_attr(
    not(any(kani, test)),
    expect(
        dead_code,
        reason = "outside Kani and the tests, only Charon reads the steps (`lean/translate.sh`)"
    )
)]
#![expect(
    clippy::needless_bitwise_bool,
    reason = "Aeneas (Lean) takes this module: a lazy && or || is a branch, and its symbolic execution forks on every one"
)]

use super::{
    super::background::relation::{
        before_start,
        rest::{Free, first_pipe_at, hblank_rest, pipe_at, reset_inputs, reset_rest, scan_inputs},
    },
    MAX_OBJECTS_PER_LINE, OamLatches, on_line,
};
use ceres_netlist::{
    oam::{NetOamLatches, OamInputs},
    oam_scan::{Clocks, NetScan, SLOTS},
    render_edge::{EdgeInputs, NetPipeline},
};

#[cfg(test)]
#[cfg(feature = "verify")]
#[path = "replay.rs"]
mod replay;

/// What the scan sees throughout: the line, LCDC bit 2.
#[derive(Clone, Copy)]
pub(crate) struct Line {
    pub ly: u8,
    pub tall: bool,
}

/// The netlist's side: the scan, OAM's latches, the index the sprite store
/// latches as `wuvu` rises, and the slots, as the save strobes fill them.
// Copied only by the tests: Aeneas would leave `Option`'s clone an axiom.
#[cfg_attr(test, derive(Clone, Copy))]
pub(crate) struct NetSide {
    pub scan: NetScan,
    pub latches: NetOamLatches,
    pub scanned: u8,
    pub slots: [Option<u8>; 10],
}

/// Ceres's side: its search's latches, the sprites it has read, and the
/// first ten on the line, in index order.
#[cfg_attr(test, derive(Clone, Copy))]
pub(crate) struct CeresSide {
    pub latches: OamLatches,
    pub read: u8,
    pub first: [Option<u8>; 10],
    pub found: usize,
}

/// The line timing's dividers after the edge at half dot `h` of the line
/// (`bisim.rs`: `wuvu` is `t & 2`, `wosu` `(t + 1) & 2`, `t`
/// counted from the line before's start, 912 half dots earlier).
const fn wuvu(h: i32) -> bool {
    (h + 912) & 2 != 0
}

const fn wosu(h: i32) -> bool {
    (h + 913) & 2 != 0
}

/// The netlist's edge at half dot `h`, with OAM giving `y` at the scan's
/// index after it.
const fn net_edge(net: &mut NetSide, h: i32, line: Line, y: u8) {
    let clocks = Clocks {
        rising: h & 1 != 0,
        wuvu_before: wuvu(h - 1),
        wuvu_after: wuvu(h),
        wosu_before: wosu(h - 1),
        // vclk is high over the 8 half dots before the line.
        vclk: (h >= -7) & (h <= 0),
        ly: line.ly,
    };
    let index = net.scan.index;
    net.scan.edge(clocks, net.latches.second, line.tall);
    if !clocks.wuvu_before & clocks.wuvu_after {
        net.scanned = index;
    }
    let inputs = OamInputs {
        scanning: net.scan.scanning,
        run: false,
        dma_phi: false,
        wuvu: wuvu(h),
        wosu: wosu(h),
        fetch_read: false,
        fetch_hold: false,
    };
    net.latches.settle(inputs, y);
    if let Some(slot) = net
        .scan
        .save(wosu(h), net.latches.second, line.ly, line.tall)
    {
        net.slots[slot as usize] = Some(net.scanned);
    }
}

/// Ceres's read of the next sprite, whose Y is `y`.
pub(crate) const fn ceres_read(ceres: &mut CeresSide, line: Line, y: u8) {
    let (seen, _) = ceres.latches.latch(Some((y, 0)));
    if on_line(seen, line.ly, line.tall) & (ceres.found < MAX_OBJECTS_PER_LINE) {
        ceres.first[ceres.found] = Some(ceres.read);
        ceres.found += 1;
    }
    ceres.read += 1;
}

/// The netlist's window `j`: its edges `4j - 2` to `4j + 1`, OAM giving
/// sprite `j + 1`'s Y.
pub(crate) const fn net_window(net: &mut NetSide, line: Line, j: u8, y: u8) {
    let h = 4 * j as i32 - 2;
    net_edge(net, h, line, y);
    net_edge(net, h + 1, line, y);
    net_edge(net, h + 2, line, y);
    net_edge(net, h + 3, line, y);
}

/// The netlist's window `j`, then ceres's read of sprite `j + 1`: the two
/// sides' steps, which Lean also takes apart (`Ceres/Bisim/Scan.lean`).
pub(crate) const fn step(net: &mut NetSide, ceres: &mut CeresSide, line: Line, j: u8, y: u8) {
    net_window(net, line, j, y);
    ceres_read(ceres, line, y);
}

/// Whether two slots hold the same sprite (Aeneas does not model
/// `Option`'s equality).
const fn same_slot(a: Option<u8>, b: Option<u8>) -> bool {
    match (a, b) {
        (Some(x), Some(y)) => x == y,
        (None, None) => true,
        _ => false,
    }
}

/// The slots below `n` hold ceres's first `n` sprites, and those from `n`
/// on are empty.
pub(crate) const fn slots_are(net: &NetSide, ceres: &CeresSide, n: usize) -> bool {
    let mut ok = true;
    let mut i = 0;
    while i < 10 {
        let want = if i < n { ceres.first[i] } else { None };
        ok &= same_slot(net.slots[i], want);
        i += 1;
    }
    ok
}

/// Ceres's first `found` sprites are in index order, below `read`, and the
/// rest of its list empty.
const fn list_is_sound(ceres: &CeresSide) -> bool {
    let mut ok = ceres.found <= MAX_OBJECTS_PER_LINE;
    let mut last: i32 = -1;
    let mut i = 0;
    while i < 10 {
        let (present, index) = unpack(ceres.first[i]);
        // One Boolean expression: an `if` between comparisons comes out of
        // Aeneas as a proposition, where Lean needs a Bool.
        let here = (present & (i < ceres.found) & ((index as i32) > last) & (index < ceres.read))
            | (!present & (i >= ceres.found));
        ok &= here;
        if present {
            last = index as i32;
        }
        i += 1;
    }
    ok
}

/// Whether a slot holds a sprite, and its index (Aeneas does not take a
/// match on an array's element).
const fn unpack(slot: Option<u8>) -> (bool, u8) {
    match slot {
        Some(index) => (true, index),
        None => (false, 0),
    }
}

/// The pair at the boundary of window `j` (2 to 39): ceres has read
/// sprites 0 to `j`; the netlist's scan runs at index `j`, its store has
/// latched `j - 1`, OAM's first latches hold sprite `j`'s Y (ceres's) and
/// the second sprite `j - 1`'s, and its slots hold ceres's sprites but `j`:
/// those up to the count, and sprite `j - 1` if its save is pending (the
/// save went through in window `j - 1`: `not_saving` low, the count rising
/// at the next edge).
pub(crate) const fn related(net: &NetSide, ceres: &CeresSide, line: Line, j: u8) -> bool {
    let scan = &net.scan;
    let state = scan.scanning
        & scan.ceno
        & !scan.start_scan
        & !scan.anel
        & !scan.byba
        & !scan.doba
        & (scan.index == j)
        & (net.scanned == j.wrapping_sub(1))
        & (ceres.read == j.wrapping_add(1))
        & (net.latches.first == ceres.latches.y)
        & (line.ly < 144);
    let pending = !scan.not_saving & (scan.count < SLOTS);
    let saved = scan.count as usize + pending as usize;
    // Ceres's list: the netlist's saves, and sprite j if it was on the line.
    let j_kept = (ceres.found == saved + 1) & same_slot(ceres.first[saved % 10], Some(j));
    let lists = ((ceres.found == saved) | j_kept)
        & (scan.count <= SLOTS)
        & slots_are(net, ceres, saved)
        & list_is_sound(ceres);
    // Sprite j - 1's Y is the second latches': the netlist saved it iff it
    // is on the line and there was room, which ceres decided alike.
    let y_before = net.latches.second;
    let saves_it =
        on_line(y_before, line.ly, line.tall) & ((scan.count as usize) < MAX_OBJECTS_PER_LINE);
    let save_agrees = pending == saves_it;
    // Sprite j's: on the line, ceres kept it iff there was room.
    let keeps_j = on_line(ceres.latches.y, line.ly, line.tall) & (saved < MAX_OBJECTS_PER_LINE);
    let j_agrees = keeps_j == j_kept;
    state & lists & save_agrees & j_agrees
}

/// The step, for every argument: from a related pair at window `j` (2 to
/// 38) and any Y for sprite `j + 1`, the pair is related at `j + 1`.
pub(crate) const fn step_agrees(net: NetSide, ceres: CeresSide, line: Line, j: u8, y: u8) -> bool {
    if !((j >= 2) & (j <= 38) & related(&net, &ceres, line, j)) {
        return true;
    }
    let (mut net, mut ceres) = (net, ceres);
    step(&mut net, &mut ceres, line, j, y);
    related(&net, &ceres, line, j + 1)
}

/// The OAM DMA's clock after the edge at half dot `h`: high in the
/// M-cycle's A to D, from the A edge at `h = 5` (mod 8). (`h + 3` is `h -
/// 5` mod 8; Aeneas takes no `rem_euclid`.)
const fn dma_phi(h: i32) -> bool {
    (h + 3) & 7 < 4
}

/// The netlist's edge at half dot `h` beside the OAM DMA, which runs after
/// it or not (`run`): `net_edge` with the DMA's run and clock.
const fn net_edge_dma(net: &mut NetSide, h: i32, line: Line, y: u8, run: bool) {
    let clocks = Clocks {
        rising: h & 1 != 0,
        wuvu_before: wuvu(h - 1),
        wuvu_after: wuvu(h),
        wosu_before: wosu(h - 1),
        vclk: (h >= -7) & (h <= 0),
        ly: line.ly,
    };
    let index = net.scan.index;
    net.scan.edge(clocks, net.latches.second, line.tall);
    if !clocks.wuvu_before & clocks.wuvu_after {
        net.scanned = index;
    }
    let inputs = OamInputs {
        scanning: net.scan.scanning,
        run,
        dma_phi: dma_phi(h),
        wuvu: wuvu(h),
        wosu: wosu(h),
        fetch_read: false,
        fetch_hold: false,
    };
    net.latches.settle(inputs, y);
    if let Some(slot) = net
        .scan
        .save(wosu(h), net.latches.second, line.ly, line.tall)
    {
        net.slots[slot as usize] = Some(net.scanned);
    }
}

/// Ceres's read of the next sprite, whose Y is `y`, beside an OAM DMA that
/// hides it or not (`hidden`, as `Ppu::dma_hides_object_search` has it):
/// hidden, the latches keep their Y.
pub(crate) const fn ceres_read_dma(ceres: &mut CeresSide, line: Line, y: u8, hidden: bool) {
    let read = if hidden { None } else { Some((y, 0)) };
    let (seen, _) = ceres.latches.latch(read);
    if on_line(seen, line.ly, line.tall) & (ceres.found < MAX_OBJECTS_PER_LINE) {
        ceres.first[ceres.found] = Some(ceres.read);
        ceres.found += 1;
    }
    ceres.read += 1;
}

/// The netlist's window `j` beside an OAM DMA: its run over the window's
/// first three edges (`run_lo`) and at its last (`run_hi`).
pub(crate) const fn net_window_dma(
    net: &mut NetSide,
    line: Line,
    j: u8,
    y: u8,
    run_lo: bool,
    run_hi: bool,
) {
    let h = 4 * j as i32 - 2;
    net_edge_dma(net, h, line, y, run_lo);
    net_edge_dma(net, h + 1, line, y, run_lo);
    net_edge_dma(net, h + 2, line, y, run_lo);
    net_edge_dma(net, h + 3, line, y, run_hi);
}

/// The netlist's window `j` and ceres's read of sprite `j + 1` beside an
/// OAM DMA: its run over the window's first three edges (`run_lo`) and at
/// its last (`run_hi`, an A edge in odd windows); ceres's read, at the
/// window's last half dot before the DMA's step there, hidden by the run
/// before it (`mapping-scan-dma-order`).
pub(crate) const fn step_dma(
    net: &mut NetSide,
    ceres: &mut CeresSide,
    line: Line,
    j: u8,
    y: u8,
    run_lo: bool,
    run_hi: bool,
) {
    net_window_dma(net, line, j, y, run_lo, run_hi);
    ceres_read_dma(ceres, line, y, run_lo);
}

/// `related` but for the netlist's pending save against OAM's second
/// latches (`related`'s `save_agrees`).
const fn related_but_save(net: &NetSide, ceres: &CeresSide, line: Line, j: u8) -> bool {
    let scan = &net.scan;
    let state = scan.scanning
        & scan.ceno
        & !scan.start_scan
        & !scan.anel
        & !scan.byba
        & !scan.doba
        & (scan.index == j)
        & (net.scanned == j.wrapping_sub(1))
        & (ceres.read == j.wrapping_add(1))
        & (net.latches.first == ceres.latches.y)
        & (line.ly < 144);
    let pending = !scan.not_saving & (scan.count < SLOTS);
    let saved = scan.count as usize + pending as usize;
    let j_kept = (ceres.found == saved + 1) & same_slot(ceres.first[saved % 10], Some(j));
    let lists = ((ceres.found == saved) | j_kept)
        & (scan.count <= SLOTS)
        & slots_are(net, ceres, saved)
        & list_is_sound(ceres);
    let keeps_j = on_line(ceres.latches.y, line.ly, line.tall) & (saved < MAX_OBJECTS_PER_LINE);
    state & lists & (keeps_j == j_kept)
}

/// The pair at the boundary of window `j` beside an OAM DMA: `related`; or,
/// the DMA running into the window (`running`: at the window before's last
/// edge), whose clock precharges OAM's second latches from the first,
/// which it closes, `related` but for the pending save, the second latches
/// the first's.
pub(crate) const fn related_dma(
    net: &NetSide,
    ceres: &CeresSide,
    line: Line,
    j: u8,
    running: bool,
) -> bool {
    if running {
        related_but_save(net, ceres, line, j) & (net.latches.second == net.latches.first)
    } else {
        related(net, ceres, line, j)
    }
}

/// The step beside an OAM DMA, for every argument: from a pair related at
/// window `j` (2 to 38) as `related_dma` has it, the DMA running into the
/// window or not (`run_lo`, its run over the window's first three edges),
/// its run changing at the window's last edge only where that is an A edge
/// (odd `j`), and any Y for sprite `j + 1`, the pair is related at `j + 1`
/// with the run at that last edge (`run_hi`).
pub(crate) const fn step_dma_agrees(
    net: NetSide,
    ceres: CeresSide,
    line: Line,
    j: u8,
    y: u8,
    run_lo: bool,
    run_hi: bool,
) -> bool {
    if !((j >= 2) & (j <= 38) & ((run_lo == run_hi) | (j & 1 == 1))) {
        return true;
    }
    if !related_dma(&net, &ceres, line, j, run_lo) {
        return true;
    }
    let (mut net, mut ceres) = (net, ceres);
    step_dma(&mut net, &mut ceres, line, j, y, run_lo, run_hi);
    related_dma(&net, &ceres, line, j + 1, run_hi)
}

/// Ten empty slots, written out (Aeneas takes `[None; 10]` through
/// `Option`'s clone, which it leaves an axiom).
const NO_SPRITES: [Option<u8>; 10] = [None, None, None, None, None, None, None, None, None, None];

/// The netlist at the end of the line before (`h = -8`): the scan of that
/// line ended (the index at the last sprite, the stop's flip-flops set),
/// with any count and any `not_saving`, and OAM's latches holding whatever
/// the line's sprite fetches or its scan left in them (`latches`).
pub(crate) const fn net_at_line_end(
    count: u8,
    not_saving: bool,
    latches: NetOamLatches,
) -> NetSide {
    NetSide {
        scan: NetScan {
            start_scan: false,
            anel: false,
            scanning: false,
            ceno: false,
            index: 39,
            byba: true,
            doba: true,
            not_saving,
            count,
        },
        latches,
        scanned: 39,
        slots: NO_SPRITES,
    }
}

/// Ceres before its search: the latches holding `held`, nothing read.
pub(crate) const fn ceres_at_line_end(held: u8) -> CeresSide {
    CeresSide {
        latches: OamLatches { y: held, x: 0 },
        read: 0,
        first: NO_SPRITES,
        found: 0,
    }
}

/// The Ys OAM gives over the lead-in: sprite 39's (from the line before),
/// then 0's, 1's and 2's.
#[derive(Clone, Copy)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) struct LeadYs {
    pub y39: u8,
    pub y0: u8,
    pub y1: u8,
    pub y2: u8,
}

/// The lead-in's Ys, of the line's 40.
#[cfg_attr(
    kani,
    expect(
        dead_code,
        reason = "the scan's whole, for the tests and Lean (Charon): no harness runs it"
    )
)]
const fn lead_ys(ys: &[u8; 40]) -> LeadYs {
    LeadYs {
        y39: ys[39],
        y0: ys[0],
        y1: ys[1],
        y2: ys[2],
    }
}

/// From the line's end to window 2: the netlist's edges `-7` to `5`, OAM
/// giving sprite 39's Y (from the line before), then 0's, 1's and 2's as
/// the index moves; ceres's reads of sprites 0, 1 and 2 (at `-3`, `1`,
/// `5`).
pub(crate) const fn lead_in(net: &mut NetSide, ceres: &mut CeresSide, line: Line, ys: LeadYs) {
    net_edge(net, -7, line, ys.y39);
    lead_in_rest(net, ceres, line, ys);
}

/// The lead-in past its first edge (`-7`, before the scan starts): the
/// netlist's edges `-6` to `5` and ceres's three reads.
pub(crate) const fn lead_in_rest(net: &mut NetSide, ceres: &mut CeresSide, line: Line, ys: LeadYs) {
    let LeadYs { y0, y1, y2, .. } = ys;
    net_edge(net, -6, line, y0);
    net_edge(net, -5, line, y0);
    net_edge(net, -4, line, y0);
    net_edge(net, -3, line, y0);
    net_edge(net, -2, line, y1);
    net_edge(net, -1, line, y1);
    net_edge(net, 0, line, y1);
    net_edge(net, 1, line, y1);
    net_edge(net, 2, line, y2);
    net_edge(net, 3, line, y2);
    net_edge(net, 4, line, y2);
    net_edge(net, 5, line, y2);
    // Ceres's reads, at `-3`, `1` and `5`: the two sides do not meet.
    ceres_read(ceres, line, y0);
    ceres_read(ceres, line, y1);
    ceres_read(ceres, line, y2);
}

/// From the line's end, with any Ys for the first sprites and the line
/// before's scan ended with any count, whatever Y either side's latches
/// hold (`latches`, ceres's `held`), and whatever the latches hold after
/// the line's first edge (`mid`: the CPU's access to OAM there, before
/// the scan starts, opens them or holds off their precharge): the pair is
/// related at window 2.
pub(crate) const fn lead_in_agrees(
    count: u8,
    not_saving: bool,
    latches: NetOamLatches,
    mid: NetOamLatches,
    held: u8,
    line: Line,
    ys: LeadYs,
) -> bool {
    if !((count <= SLOTS) & (line.ly < 144)) {
        return true;
    }
    let mut net = net_at_line_end(count, not_saving, latches);
    net_edge(&mut net, -7, line, ys.y39);
    net.latches = mid;
    let mut ceres = ceres_at_line_end(held);
    lead_in_rest(&mut net, &mut ceres, line, ys);
    related(&net, &ceres, line, 2)
}

/// The scan's flip-flops alike, field by field.
const fn same_scan(a: &NetScan, b: &NetScan) -> bool {
    (a.start_scan == b.start_scan)
        & (a.anel == b.anel)
        & (a.scanning == b.scanning)
        & (a.ceno == b.ceno)
        & (a.index == b.index)
        & (a.byba == b.byba)
        & (a.doba == b.doba)
        & (a.not_saving == b.not_saving)
        & (a.count == b.count)
}

/// From the line's end, the line's first edge (`-7`), then whatever the
/// latches hold after it (`mid`, the CPU's access to OAM there) or what
/// the edge left: the edge `-6`, the scan's first, leaves the scan, its
/// index and the slots alike (it saves no sprite), the latches apart, and
/// the store's edge `-6` after it, from any odd latches on either side
/// (`odd`, `odd_mid`), the pipeline's X alike (`xs`).
#[expect(clippy::too_many_arguments, reason = "the claim's inputs")]
pub(crate) const fn first_dot_latches_only(
    count: u8,
    not_saving: bool,
    latches: NetOamLatches,
    mid: NetOamLatches,
    line: Line,
    y39: u8,
    y0: u8,
    xs: [u8; 10],
    odd: NetOamLatches,
    odd_mid: NetOamLatches,
    x: u8,
) -> bool {
    if !((count <= SLOTS) & (line.ly < 144)) {
        return true;
    }
    let mut a = net_at_line_end(count, not_saving, latches);
    net_edge(&mut a, -7, line, y39);
    let mut b = net_at_line_end(count, not_saving, latches);
    net_edge(&mut b, -7, line, y39);
    b.latches = mid;
    net_edge(&mut a, -6, line, y0);
    net_edge(&mut b, -6, line, y0);
    let (mut xs_a, mut odd_a) = (xs, odd);
    let (mut xs_b, mut odd_b) = (xs, odd_mid);
    store_edge(&mut xs_a, &mut odd_a, &a, -6, line, x);
    store_edge(&mut xs_b, &mut odd_b, &b, -6, line, x);
    let mut alike = same_scan(&a.scan, &b.scan) & (a.scanned == b.scanned);
    let mut i = 0;
    while i < 10 {
        alike &= same_slot(a.slots[i], b.slots[i]) & (xs_a[i] == xs_b[i]);
        i += 1;
    }
    alike
}

/// From window 39 to mode 3: the netlist's edges `154` to `162`, windows
/// 39 and 40 and the falling edge that ends the scan's last dot (mode 3's
/// first dot is `163` and `164`), OAM still giving sprite 39's Y; ceres
/// has read all 40.
pub(crate) const fn tail(net: &mut NetSide, line: Line, y39: u8) {
    net_window(net, line, 39, y39);
    net_window(net, line, 40, y39);
    net_edge(net, 162, line, y39);
}

/// From a related pair at window 39: the netlist's scan stops, at the
/// last sprite with the stop's flip-flops set, and its slots hold ceres's
/// first ten sprites.
pub(crate) const fn tail_agrees(net: NetSide, ceres: &CeresSide, line: Line) -> bool {
    if !related(&net, ceres, line, 39) {
        return true;
    }
    let y39 = ceres.latches.y;
    let mut net = net;
    tail(&mut net, line, y39);
    let scan = &net.scan;
    !scan.scanning
        & (scan.index == 39)
        & (net.scanned == 39)
        & scan.byba
        & scan.doba
        & !scan.start_scan
        & !scan.anel
        & !scan.ceno
        & (scan.count <= SLOTS)
        // OAM's even latches hold sprite 39's Y, as ceres's do.
        & (net.latches.first == y39)
        & (net.latches.second == y39)
        & slots_are(&net, ceres, ceres.found)
}

/// The lead-in beside an OAM DMA: its run up to `-4` (`r0`), from the A
/// edge `-3` to `4` (`r1`) and at the A edge `5` (`r2`); ceres's reads at
/// `-3`, `1` and `5` hidden by the run before each.
pub(crate) const fn lead_in_dma(
    net: &mut NetSide,
    ceres: &mut CeresSide,
    line: Line,
    ys: LeadYs,
    runs: (bool, bool, bool),
) {
    let LeadYs { y39, y0, y1, y2 } = ys;
    let (r0, r1, r2) = runs;
    net_edge_dma(net, -7, line, y39, r0);
    net_edge_dma(net, -6, line, y0, r0);
    net_edge_dma(net, -5, line, y0, r0);
    net_edge_dma(net, -4, line, y0, r0);
    net_edge_dma(net, -3, line, y0, r1);
    net_edge_dma(net, -2, line, y1, r1);
    net_edge_dma(net, -1, line, y1, r1);
    net_edge_dma(net, 0, line, y1, r1);
    net_edge_dma(net, 1, line, y1, r1);
    net_edge_dma(net, 2, line, y2, r1);
    net_edge_dma(net, 3, line, y2, r1);
    net_edge_dma(net, 4, line, y2, r1);
    net_edge_dma(net, 5, line, y2, r2);
    ceres_read_dma(ceres, line, y0, r0);
    ceres_read_dma(ceres, line, y1, r1);
    ceres_read_dma(ceres, line, y2, r1);
}

/// `lead_in_agrees` beside an OAM DMA: from the line's end, the Y either
/// side's latches hold the same (`scan-latches-equal-at-start`: a DMA can
/// hide the first reads), the pair is related at window 2 as
/// `related_dma` has it, with the run at `5`.
pub(crate) const fn lead_in_dma_agrees(
    count: u8,
    not_saving: bool,
    held: u8,
    line: Line,
    ys: LeadYs,
    runs: (bool, bool, bool),
) -> bool {
    if !((count <= SLOTS) & (line.ly < 144)) {
        return true;
    }
    let latches = NetOamLatches {
        first: held,
        second: held,
    };
    let mut net = net_at_line_end(count, not_saving, latches);
    let mut ceres = ceres_at_line_end(held);
    lead_in_dma(&mut net, &mut ceres, line, ys, runs);
    related_dma(&net, &ceres, line, 2, runs.2)
}

/// The tail beside an OAM DMA: its run up to `156` (`run_lo`) and from the
/// A edge `157` on (`run_hi`): windows 39 and 40, then the edge `162`.
pub(crate) const fn tail_dma(net: &mut NetSide, line: Line, y39: u8, run_lo: bool, run_hi: bool) {
    net_window_dma(net, line, 39, y39, run_lo, run_hi);
    net_window_dma(net, line, 40, y39, run_hi, run_hi);
    net_edge_dma(net, 162, line, y39, run_hi);
}

/// `tail_agrees` beside an OAM DMA: from a pair related at window 39 as
/// `related_dma` has it, the DMA running into the window or not
/// (`run_lo`), the netlist's scan stops, at the last sprite with the
/// stop's flip-flops set, and its slots hold ceres's first ten sprites.
pub(crate) const fn tail_dma_agrees(
    net: NetSide,
    ceres: &CeresSide,
    line: Line,
    run_lo: bool,
    run_hi: bool,
) -> bool {
    if !related_dma(&net, ceres, line, 39, run_lo) {
        return true;
    }
    let y39 = ceres.latches.y;
    let mut net = net;
    tail_dma(&mut net, line, y39, run_lo, run_hi);
    let scan = &net.scan;
    !scan.scanning
        & (scan.index == 39)
        & (net.scanned == 39)
        & scan.byba
        & scan.doba
        & !scan.start_scan
        & !scan.anel
        & !scan.ceno
        & (scan.count <= SLOTS)
        & slots_are(&net, ceres, ceres.found)
}

/// A whole scan of `line`, sprite `i`'s Y `ys[i]`: the lead-in, windows 2
/// to 38, the tail. What Lean proves of it (`scan_agrees`): with Kani's
/// three claims, the netlist's slots hold ceres's first ten sprites.
#[cfg_attr(
    kani,
    expect(
        dead_code,
        reason = "for the tests and Lean (Charon): no harness runs the whole scan"
    )
)]
pub(crate) const fn scan(
    count: u8,
    not_saving: bool,
    latches: NetOamLatches,
    held: u8,
    line: Line,
    ys: [u8; 40],
) -> (NetSide, CeresSide) {
    let mut net = net_at_line_end(count, not_saving, latches);
    let mut ceres = ceres_at_line_end(held);
    lead_in(&mut net, &mut ceres, line, lead_ys(&ys));
    let mut j: u8 = 2;
    while j <= 38 {
        step(&mut net, &mut ceres, line, j, ys[j as usize + 1]);
        j += 1;
    }
    // Sprite 39's Y, as ceres latched it in its last read (`tail_agrees`'s).
    let y39 = ceres.latches.y;
    tail(&mut net, line, y39);
    (net, ceres)
}

/// What the scan gives render after its edge `h` (`NetChip::step_render`,
/// with the LCD on): the line's start over `-6` and `-5`, the stop at
/// `154`, CENO from `-2` to `157` (`background::relation::rest::
/// scan_inputs`, which the pipeline's claims take).
pub(crate) const fn outputs_at(scan: &NetScan, h: i32) -> bool {
    let line_start = scan.line_start();
    (line_start == ((h == -6) | (h == -5)))
        & ((scan.stop_scan() & !line_start) == (h == 154))
        & (scan.ceno == ((h >= -2) & (h <= 157)))
}

/// The netlist's edge `h`, then whether the scan's outputs are as
/// `outputs_at` has them.
const fn edge_out(net: &mut NetSide, h: i32, line: Line, y: u8) -> bool {
    net_edge(net, h, line, y);
    outputs_at(&net.scan, h)
}

/// The lead-in's outputs: from the line's end (`lead_in_agrees`'s), at
/// each of its edges.
pub(crate) const fn lead_in_outputs(
    count: u8,
    not_saving: bool,
    latches: NetOamLatches,
    line: Line,
    ys: LeadYs,
) -> bool {
    if !((count <= SLOTS) & (line.ly < 144)) {
        return true;
    }
    let LeadYs { y39, y0, y1, y2 } = ys;
    let mut net = net_at_line_end(count, not_saving, latches);
    let n = &mut net;
    outputs_at(&n.scan, -8)
        & edge_out(n, -7, line, y39)
        & edge_out(n, -6, line, y0)
        & edge_out(n, -5, line, y0)
        & edge_out(n, -4, line, y0)
        & edge_out(n, -3, line, y0)
        & edge_out(n, -2, line, y1)
        & edge_out(n, -1, line, y1)
        & edge_out(n, 0, line, y1)
        & edge_out(n, 1, line, y1)
        & edge_out(n, 2, line, y2)
        & edge_out(n, 3, line, y2)
        & edge_out(n, 4, line, y2)
        & edge_out(n, 5, line, y2)
}

/// A window's outputs, `2` to `38`: from a related pair, at each of its
/// edges.
pub(crate) const fn window_outputs(
    net: NetSide,
    ceres: &CeresSide,
    line: Line,
    j: u8,
    y: u8,
) -> bool {
    if !(related(&net, ceres, line, j) & (j >= 2) & (j <= 38)) {
        return true;
    }
    let h = 4 * j as i32 - 2;
    let mut net = net;
    let n = &mut net;
    edge_out(n, h, line, y)
        & edge_out(n, h + 1, line, y)
        & edge_out(n, h + 2, line, y)
        & edge_out(n, h + 3, line, y)
}

/// The tail's outputs: from a pair related at window 39, at each of its
/// edges.
pub(crate) const fn tail_outputs(net: NetSide, ceres: &CeresSide, line: Line) -> bool {
    if !related(&net, ceres, line, 39) {
        return true;
    }
    let y = ceres.latches.y;
    let mut net = net;
    let n = &mut net;
    edge_out(n, 154, line, y)
        & edge_out(n, 155, line, y)
        & edge_out(n, 156, line, y)
        & edge_out(n, 157, line, y)
        & edge_out(n, 158, line, y)
        & edge_out(n, 159, line, y)
        & edge_out(n, 160, line, y)
        & edge_out(n, 161, line, y)
        & edge_out(n, 162, line, y)
}

/// The scan after its stop (`tail_agrees`'s): at the last sprite, the
/// stop's flip-flops set, nothing scanning.
pub(crate) const fn scan_ended(scan: &NetScan) -> bool {
    !scan.scanning
        & (scan.index == 39)
        & scan.byba
        & scan.doba
        & !scan.start_scan
        & !scan.anel
        & !scan.ceno
        & (scan.count <= SLOTS)
}

/// The scan's edge at half dot `h` alone, OAM giving `y` (`net_edge`'s
/// first part): what it does in mode 3 and HBlank, where OAM's latches are
/// the sprite fetch's.
pub(crate) const fn scan_edge_at(scan: &mut NetScan, h: i32, line: Line, y: u8) {
    let clocks = Clocks {
        rising: h & 1 != 0,
        wuvu_before: wuvu(h - 1),
        wuvu_after: wuvu(h),
        wosu_before: wosu(h - 1),
        vclk: (h >= -7) & (h <= 0),
        ly: line.ly,
    };
    scan.edge(clocks, y, line.tall);
}

/// An edge of mode 3 or HBlank, `163` to `904` (the line's end, the next
/// line's `-8`), or any edge of a VBlank line, `-8` to `904` (LY 144 to
/// 159: its bits 7 and 4 set, which keep the scan from starting), from the
/// scan ended, OAM giving any Y: the scan stays ended, and gives render no
/// line start, no stop and CENO low.
pub(crate) const fn ended_agrees(scan: NetScan, h: i32, line: Line, y: u8) -> bool {
    let vblank = (line.ly >= 144) & (line.ly <= 159);
    if !(scan_ended(&scan) & ((h >= 163) | (vblank & (h >= -8))) & (h <= 904)) {
        return true;
    }
    let mut scan = scan;
    scan_edge_at(&mut scan, h, line, y);
    scan_ended(&scan) & !scan.line_start() & !scan.stop_scan() & !scan.ceno
}

/// The scan's flip-flops that make its outputs, after the edge `h` of a
/// visible line's scan (`-8` to `162`), as an exact shape: ended at the
/// line's end and from `158`; CATU over `-6` to `1` and ANEL over `-4` to
/// `3` (the line's start between them); scanning from `-6` to `153`, CENO
/// from `-2`; the index at sprite `(h + 6) / 4` (0 at the start, 39 from
/// `150`); BYBA from `154`, DOBA a half dot later; the count any of the
/// ten. Measured on `NetChip`'s runs, proved edge by edge (`flags_agrees`).
pub(crate) const fn flags_at(scan: &NetScan, h: i32) -> bool {
    if (h <= -7) | (h >= 158) {
        return scan_ended(scan);
    }
    let index = if h <= -3 {
        0
    } else if h >= 150 {
        39
    } else {
        index_at(h)
    };
    (scan.start_scan == (h <= 1))
        & (scan.anel == ((h >= -4) & (h <= 3)))
        & (scan.scanning == (h <= 153))
        & (scan.ceno == (h >= -2))
        & (scan.index == index)
        & (scan.byba == (h >= 154))
        & (scan.doba == (h >= 155))
        & (scan.count <= SLOTS)
}

/// The scan's index after the edge `h`, from `-2` to `149`.
#[expect(
    clippy::cast_possible_truncation,
    clippy::cast_sign_loss,
    reason = "from -2 to 149, `h + 6` over 4 is 1 to 38"
)]
const fn index_at(h: i32) -> u8 {
    ((h + 6) >> 2) as u8
}

/// An edge of the scan, `h + 1` (`-7` to `162`), from its flip-flops at
/// `h`, OAM giving any Y: they are at `h + 1`, and its outputs to render
/// are `outputs_at`'s.
pub(crate) const fn flags_agrees(net: NetSide, h: i32, line: Line, y: u8) -> bool {
    if !((h >= -8) & (h <= 161) & (line.ly < 144) & flags_at(&net.scan, h)) {
        return true;
    }
    let mut net = net;
    net_edge(&mut net, h + 1, line, y);
    outputs_at(&net.scan, h + 1) & flags_at(&net.scan, h + 1)
}

use ceres_netlist::render_edge::{NO_X, save_x};

/// What OAM's latches take in after the scan's edge `h` (`net_edge`'s).
const fn scan_oam_inputs(net: &NetSide, h: i32) -> OamInputs {
    OamInputs {
        scanning: net.scan.scanning,
        run: false,
        dma_phi: false,
        wuvu: wuvu(h),
        wosu: wosu(h),
        fetch_read: false,
        fetch_hold: false,
    }
}

/// The sprite store's edge `h`, after the scan's (`net` as `net_edge` left
/// it) and the pipeline's: OAM's odd latches, the X's path, settle as the
/// even ones do, OAM giving `x`; a save latches the second's X into the
/// slot (`save_x`, the pipeline's `xs`).
pub(crate) const fn store_edge(
    xs: &mut [u8; 10],
    odd: &mut NetOamLatches,
    net: &NetSide,
    h: i32,
    line: Line,
    x: u8,
) {
    odd.settle(scan_oam_inputs(net, h), x);
    save_x(
        xs,
        net.scan
            .save(wosu(h), net.latches.second, line.ly, line.tall),
        odd.second,
    );
}

/// What OAM's odd latches take in at the scan's edge `h` beside an OAM DMA
/// that runs or not: `scan_oam_inputs` with the DMA's run and clock.
const fn scan_oam_inputs_dma(net: &NetSide, h: i32, run: bool) -> OamInputs {
    OamInputs {
        scanning: net.scan.scanning,
        run,
        dma_phi: dma_phi(h),
        wuvu: wuvu(h),
        wosu: wosu(h),
        fetch_read: false,
        fetch_hold: false,
    }
}

/// The sprite store's edge `h` beside an OAM DMA (`store_edge`, the odd
/// latches as the DMA leaves them: closed while it runs).
pub(crate) const fn store_edge_dma(
    xs: &mut [u8; 10],
    odd: &mut NetOamLatches,
    net: &NetSide,
    h: i32,
    line: Line,
    x: u8,
    run: bool,
) {
    odd.settle(scan_oam_inputs_dma(net, h, run), x);
    save_x(
        xs,
        net.scan
            .save(wosu(h), net.latches.second, line.ly, line.tall),
        odd.second,
    );
}

/// What OAM's latches take in at an edge from the CPU and the OAM DMA
/// besides the CPU's address (the pipeline's `Free`) and the DMA's run and
/// clock (the line's): the CPU's read strobe and the clocks' `clk_t4`, the
/// DMA's address's low byte, and the byte its source drives onto OAM's data
/// lines while it copies from the bus or VRAM (`hdl/rtl/oam.vhd`).
#[derive(Clone, Copy)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) struct OamBus {
    pub rd: bool,
    pub clk_t4: bool,
    pub dma_index: u8,
    pub source: Option<u8>,
}

/// OAM as the line holds it: each sprite's Y, X, tile and attributes.
#[derive(Clone, Copy)]
pub(crate) struct OamArrays {
    pub y: [u8; 40],
    pub x: [u8; 40],
    pub tile: [u8; 40],
    pub attr: [u8; 40],
}

/// A byte of OAM's word `w`, the even (`odd` false) or the odd: sprite
/// `w / 2`'s Y or X, or its tile or attributes; none past the last.
const fn word_byte(oam: &OamArrays, w: u8, odd: bool) -> Option<u8> {
    if w >= 80 {
        return None;
    }
    let k = (w >> 1) as usize;
    let byte = if w & 1 == 0 {
        if odd { oam.x[k] } else { oam.y[k] }
    } else if odd {
        oam.attr[k]
    } else {
        oam.tile[k]
    };
    Some(byte)
}

/// The word OAM's mux selects outside the scan: the DMA's address's, the
/// fetched sprite's tile and attributes (`index`, the store's index lines)
/// in mode 3, else the CPU's address's.
#[expect(clippy::cast_possible_truncation, reason = "the address's low byte")]
const fn latch_word(run: bool, mode3: bool, index: u8, addr: u16, dma_index: u8) -> u8 {
    if run {
        dma_index >> 1
    } else if mode3 {
        index.wrapping_mul(2).wrapping_add(1)
    } else {
        (addr as u8) >> 1
    }
}

/// The byte OAM's data lines carry to the even latches (`odd` false) or
/// the odd ones: the DMA's source's while it runs, else OAM's word `w`'s.
const fn data_byte(oam: &OamArrays, w: u8, run: bool, source: Option<u8>, odd: bool) -> Option<u8> {
    match source {
        Some(b) => {
            if run {
                Some(b)
            } else {
                word_byte(oam, w, odd)
            }
        }
        None => word_byte(oam, w, odd),
    }
}

/// Two latches settled from `l`: the first take the data lines' byte while
/// they are open (`data`), the second the first while the RAM is
/// precharged.
const fn settle_out(l: NetOamLatches, data: Option<u8>, precharge: bool) -> NetOamLatches {
    let first = match data {
        Some(d) => d,
        None => l.first,
    };
    NetOamLatches {
        first,
        second: if precharge { first } else { l.second },
    }
}

/// The sprite fetch reads OAM, and holds the second latches, as the
/// pipeline's edge leaves it (`NetRender::fetch_read`, `fetch_hold`).
// @hw die: TUVO WEFY TACU VAPE, SAKY TYSO
pub(crate) const fn fetch_read(pipe: &NetPipeline) -> bool {
    pipe.mode3 & (pipe.sprite.step & 6 == 0) & !pipe.sprite.tyfo
}

pub(crate) const fn fetch_hold(pipe: &NetPipeline) -> bool {
    pipe.mode3 & (pipe.sprite.step & 6 == 0) & !((pipe.sprite.step & 1 == 0) & pipe.sprite.tyfo)
}

/// OAM's latches after the line's edge `h`, outside the scan: settled
/// again from where they were before it (`even_before`, `odd_before`), which the scan's
/// and the store's edges took as closed. They open on the sprite fetch's
/// read or the CPU's (on `FExx`, `rd` high, `clk_t4` low), or as the CPU's
/// read ends while the DMA's source drives the data lines (`reading`: the
/// CPU was on `FExx` with `rd` high after the edge before; the read strobe
/// glitches as `clk_t4` falls); they are precharged unless the CPU is on
/// `FExx` or the DMA runs between its clock's pulses, or the fetch holds
/// them. The data lines carry the DMA's source's byte, else OAM's word at
/// the address OAM's mux selects: the DMA's, the fetched sprite's tile and
/// attributes (`index`, the store's index lines), or the CPU's. Returns
/// whether the CPU is on `FExx` with `rd` high, for the next edge. In the
/// scan the latches are the scan's and the store's (`net`, `odd_after`).
// @hw die: BOTA, AJEP XUJA ASYT BODE; CUFE XUJY AVER BYCU COTA
#[expect(
    clippy::too_many_arguments,
    reason = "OAM's inputs, from the line's parts"
)]
pub(crate) const fn line_latches(
    net: &mut NetSide,
    odd: &mut NetOamLatches,
    even_before: NetOamLatches,
    odd_before: NetOamLatches,
    reading: bool,
    pipe: &NetPipeline,
    index: u8,
    h: i32,
    addr: u16,
    run: bool,
    bus: OamBus,
    oam: &OamArrays,
) -> bool {
    let fexx = addr >> 8 == 0xFE;
    let on_oam = fexx & bus.rd;
    if net.scan.scanning {
        return on_oam;
    }
    let open = fetch_read(pipe)
        | (on_oam & !bus.clk_t4)
        | (reading & !on_oam & run & bus.source.is_some());
    let w = latch_word(run, pipe.mode3, index, addr, bus.dma_index);
    let even_data = if open {
        data_byte(oam, w, run, bus.source, false)
    } else {
        None
    };
    let odd_data = if open {
        data_byte(oam, w, run, bus.source, true)
    } else {
        None
    };
    let precharge = (!(fexx | run) | dma_phi(h)) & !fetch_hold(pipe);
    net.latches = settle_out(even_before, even_data, precharge);
    *odd = settle_out(odd_before, odd_data, precharge);
    on_oam
}

/// A slot's sprite, or `index` for an empty slot.
const fn slot_or(slot: Option<u8>, index: u8) -> u8 {
    match slot {
        Some(k) => k,
        None => index,
    }
}

/// The store's index lines after the line's edge: outside rendering (mode
/// 3, the sprites enabled) the sprite the scan read last, in it the lowest
/// slot whose X matches the pixel counter's, else as they were.
// @hw die: the store's index lines (settle.rs's `store.index`)
pub(crate) const fn index_lines(index: u8, pipe: &NetPipeline, net: &NetSide) -> u8 {
    if !(pipe.mode3 & !pipe.inputs.ceno) {
        return net.scanned;
    }
    lowest_slot(index, pipe.matches(&pipe.inputs), &net.slots)
}

/// The sprite of the lowest slot among `matches`, or `index` (none matches,
/// or that slot is empty).
pub(crate) const fn lowest_slot(index: u8, matches: u16, slots: &[Option<u8>; 10]) -> u8 {
    let mut lines = index;
    let mut found = false;
    let mut slot = 0;
    while slot < SLOTS {
        if !found & (matches & (1 << slot) != 0) {
            found = true;
            lines = slot_or(slots[slot as usize], lines);
        }
        slot += 1;
    }
    lines
}

/// The X OAM gives for sprite `k`: `oam_x`'s (0 past the last).
pub(crate) const fn x_of(oam_x: &[u8; 40], k: u8) -> u8 {
    if k < 40 { oam_x[k as usize] } else { 0 }
}

/// A slot of the store, and its X: a sprite's, the X OAM gave for it; an
/// empty one, `NO_X`.
const fn slot_holds(slot: Option<u8>, x: u8, oam_x: &[u8; 40]) -> bool {
    match slot {
        Some(k) => (k < 40) & (x == x_of(oam_x, k)),
        None => x == NO_X,
    }
}

/// The store after the edge `h` of a visible line's scan (`-8` to `162`),
/// OAM giving sprite `k`'s X as `oam_x[k]`: no sprite saved before `-1`,
/// where the saves start (the X the line before's until the line's start
/// empties them, at `-6`); from the line's start, each slot's X its
/// sprite's (`slot_holds`). The store has latched sprite 39 (the line
/// before's last) up to `-3` and from `154`, and in between the one before
/// the scan's index. OAM's first odd latches hold the X of the sprite at
/// the index from `-5` (of the one latched at a window's first edge), the
/// second that of the sprite latched from `-2`: the even latches' Y, the X
/// beside it.
pub(crate) const fn store_at(
    net: &NetSide,
    odd: NetOamLatches,
    xs: &[u8; 10],
    oam_x: &[u8; 40],
    h: i32,
) -> bool {
    let mut ok = true;
    let mut i = 0;
    while i < 10 {
        ok &= ((h > -2) | same_slot(net.slots[i], None))
            & ((h <= -7) | slot_holds(net.slots[i], xs[i], oam_x));
        i += 1;
    }
    // (In range first: `h + 2` must not overflow.)
    let in_range = (h >= -8) & (h <= 162);
    let first = if !in_range {
        net.scan.index
    } else if (h + 2) % 4 == 0 {
        net.scanned
    } else {
        net.scan.index
    };
    let scanned = if !in_range | (h <= -3) | (h >= 154) {
        39
    } else {
        index_at(h) - 1
    };
    ok & (net.scanned == scanned)
        & ((h <= -6) | (odd.first == x_of(oam_x, first)))
        & ((h <= -3) | (odd.second == x_of(oam_x, net.scanned)))
}

/// A slot's sprite, while the scan runs, one it has passed (the ghost moves
/// at the index alone).
const fn slot_passed(slot: Option<u8>, index: u8, scanning: bool) -> bool {
    match slot {
        Some(k) => !scanning | (k < index),
        None => true,
    }
}

/// `store_at` beside an OAM DMA that ran at the edge `h` or not (`run`),
/// `gx` the X each read latched: at the A edge it starts at, its clock
/// precharges OAM's second odd latches from the first an edge early, so
/// they hold the X of the sprite at the index, not the one scanned (saved
/// already); from the next edge on both are the ghost's.
pub(crate) const fn store_at_dma(
    net: &NetSide,
    odd: NetOamLatches,
    xs: &[u8; 10],
    gx: &[u8; 40],
    h: i32,
    run: bool,
) -> bool {
    let mut ok = true;
    let mut i = 0;
    while i < 10 {
        ok &= ((h > -2) | same_slot(net.slots[i], None))
            & ((h <= -7) | slot_holds(net.slots[i], xs[i], gx))
            & slot_passed(net.slots[i], net.scan.index, net.scan.scanning);
        i += 1;
    }
    let in_range = (h >= -8) & (h <= 162);
    let first = if !in_range {
        net.scan.index
    } else if (h + 2) % 4 == 0 {
        net.scanned
    } else {
        net.scan.index
    };
    let scanned = if !in_range | (h <= -3) | (h >= 154) {
        39
    } else {
        index_at(h) - 1
    };
    // (In range first: `h + 8` must not overflow.)
    #[expect(
        clippy::verbose_bit_mask,
        reason = "kept until step 8 runs every harness again: the fix changes the programs Kani proves (doc/decisions.md, lints_expected_in_place)"
    )]
    let a_edge = if in_range { (h + 11) & 7 == 0 } else { false };
    let second = (odd.second == x_of(gx, net.scanned)) | (run & a_edge & (odd.second == odd.first));
    // While it runs on, the first latches have held the scanned sprite's X.
    let held = !run | a_edge | (odd.first == x_of(gx, net.scanned));
    ok & (net.scanned == scanned)
        & ((h <= -6) | (odd.first == x_of(gx, first)))
        & ((h <= -3) | second)
        & ((h <= -3) | held)
}

/// The scan's start (`net_at_line_end`), whatever the store and OAM's odd
/// latches hold: as `store_at` has it at `-8`.
pub(crate) const fn store_starts(
    count: u8,
    not_saving: bool,
    latches: NetOamLatches,
    odd: NetOamLatches,
    xs: [u8; 10],
    oam_x: [u8; 40],
) -> bool {
    store_at(
        &net_at_line_end(count, not_saving, latches),
        odd,
        &xs,
        &oam_x,
        -8,
    )
}

/// An edge of the scan with the store, `h + 1` (`-7` to `162`): from the
/// store as `store_at` has it at `h`, the scan's flip-flops as `flags_at`
/// has them, OAM giving any Y and the X of the sprite at the scan's index
/// after the edge, and the slots' X as the pipeline's edge leaves them
/// (`edge_xs`: empty at the line's start, `-6` to `-4`, the same after,
/// `background::relation::rest::scan_keeps_xs`; any before), the store's
/// edge (`store_edge`) leaves it as `store_at` has it at `h + 1`.
#[expect(clippy::too_many_arguments, reason = "the edge's blocks and inputs")]
#[expect(clippy::manual_range_contains, reason = "Aeneas takes no ranges")]
pub(crate) fn store_agrees(
    net: NetSide,
    odd: NetOamLatches,
    xs: [u8; 10],
    edge_xs: [u8; 10],
    oam_x: [u8; 40],
    h: i32,
    line: Line,
    y: u8,
) -> bool {
    if !((h >= -8) & (h <= 161)) {
        return true;
    }
    let kept = if (h >= -7) & (h <= -5) {
        [NO_X; 10]
    } else {
        xs
    };
    if !((line.ly < 144)
        & flags_at(&net.scan, h)
        & store_at(&net, odd, &xs, &oam_x, h)
        & ((h <= -8) | (edge_xs == kept)))
    {
        return true;
    }
    let (mut net, mut odd, mut saved) = (net, odd, edge_xs);
    net_edge(&mut net, h + 1, line, y);
    let x = x_of(&oam_x, net.scan.index);
    store_edge(&mut saved, &mut odd, &net, h + 1, line, x);
    store_at(&net, odd, &saved, &oam_x, h + 1)
}

/// `store_agrees` beside an OAM DMA that runs at the edge `h + 1` or not
/// (`run`; `run_before` at `h`), OAM giving `ox` at the index the edge
/// leaves: from the store as `store_at_dma` has it at `h` with the ghost
/// `gx` of the X the scan's reads latched, the edge leaves it so at `h + 1`
/// with the ghost a step on (`ghost_step`).
#[expect(clippy::too_many_arguments, reason = "the edge's blocks and inputs")]
#[expect(clippy::manual_range_contains, reason = "Aeneas takes no ranges")]
pub(crate) fn store_dma_agrees(
    net: NetSide,
    odd: NetOamLatches,
    xs: [u8; 10],
    edge_xs: [u8; 10],
    gx: [u8; 40],
    h: i32,
    line: Line,
    y: u8,
    ox: u8,
    run_before: bool,
    run: bool,
) -> bool {
    if !((h >= -8) & (h <= 161)) {
        return true;
    }
    // The DMA's run changes at A edges alone (`h + 1` 5 mod 8).
    if !((run_before == run) | ((h + 4) % 8 == 0)) {
        return true;
    }
    let kept = if (h >= -7) & (h <= -5) {
        [NO_X; 10]
    } else {
        xs
    };
    if !((line.ly < 144)
        & flags_at(&net.scan, h)
        & store_at_dma(&net, odd, &xs, &gx, h, run_before)
        & ((h <= -8) | (edge_xs == kept)))
    {
        return true;
    }
    let (mut net, mut odd, mut saved) = (net, odd, edge_xs);
    net_edge_dma(&mut net, h + 1, line, y, run);
    let open = scan_oam_inputs_dma(&net, h + 1, run).latch_open();
    let gx = ghost_step(gx, net.scan.index, open, run, odd.first, ox);
    store_edge_dma(&mut saved, &mut odd, &net, h + 1, line, ox, run);
    store_at_dma(&net, odd, &saved, &gx, h + 1, run)
}

/// The two ghosts alike on sprites 0 to `last`.
const fn ghosts_alike(a: &[u8; 40], b: &[u8; 40], last: u8) -> bool {
    let mut ok = true;
    let mut k = 0;
    while k < 40 {
        ok &= (k > last as usize) | (a[k] == b[k]);
        k += 1;
    }
    ok
}

/// The ghosts of the X the scan's reads latched beside an OAM DMA, the
/// netlist's (`store_at_dma`'s) and ceres's (`glue::scan::ghost_dot`'s),
/// over window `j` (2 to 38), OAM holding the X `oam_x`: from a pair
/// related at `j` as `related_dma` has it, the store as `store_at_dma` has
/// it at the window's edge before, the run then the window's first three
/// edges' (`run_lo`), and the ghosts alike on sprites 0 to `j`, the
/// window's edges (the netlist's ghost a step on at each, OAM giving the X
/// of the sprite at the scan's index) and ceres's read of sprite `j + 1`
/// (hidden by `run_lo`, the X it holds, the read before's; else OAM's)
/// leave them alike on sprites 0 to `j + 1`.
#[expect(clippy::too_many_arguments, reason = "the window's blocks and inputs")]
pub(crate) const fn ghosts_window_agree(
    net: NetSide,
    ceres: &CeresSide,
    odd: NetOamLatches,
    xs: [u8; 10],
    gx_net: [u8; 40],
    gx_ceres: [u8; 40],
    oam_x: [u8; 40],
    line: Line,
    j: u8,
    y: u8,
    run_lo: bool,
    run_hi: bool,
) -> bool {
    if !((j >= 2) & (j <= 38) & ((run_lo == run_hi) | (j & 1 == 1))) {
        return true;
    }
    let h = 4 * j as i32 - 3;
    if !(related_dma(&net, ceres, line, j, run_lo)
        & store_at_dma(&net, odd, &xs, &gx_net, h, run_lo)
        & ghosts_alike(&gx_net, &gx_ceres, j))
    {
        return true;
    }
    #[cfg(kani)]
    {
        kani::cover!(run_lo & run_hi, "related, the DMA running");
        kani::cover!(
            !run_lo & run_hi,
            "related, the DMA starting at the last edge"
        );
        kani::cover!(run_lo & !run_hi, "related, the DMA ending at the last edge");
        kani::cover!(!run_lo & !run_hi, "related, no DMA");
    }
    let (mut net, mut odd, mut xs) = (net, odd, xs);
    let mut gx = gx_net;
    gx = ghost_edge(
        &mut net,
        &mut odd,
        &mut xs,
        gx,
        &oam_x,
        h + 1,
        line,
        y,
        run_lo,
    );
    gx = ghost_edge(
        &mut net,
        &mut odd,
        &mut xs,
        gx,
        &oam_x,
        h + 2,
        line,
        y,
        run_lo,
    );
    gx = ghost_edge(
        &mut net,
        &mut odd,
        &mut xs,
        gx,
        &oam_x,
        h + 3,
        line,
        y,
        run_lo,
    );
    gx = ghost_edge(
        &mut net,
        &mut odd,
        &mut xs,
        gx,
        &oam_x,
        h + 4,
        line,
        y,
        run_hi,
    );
    let gc = ceres_ghost_read(gx_ceres, j + 1, run_lo, &oam_x);
    ghosts_alike(&gx, &gc, j + 1)
}

/// The netlist's edge `h` with the store beside an OAM DMA, its ghost a
/// step on (`store_dma_agrees`'s), OAM giving the X `oam_x` of the sprite
/// at the scan's index.
#[expect(clippy::too_many_arguments, reason = "the edge's blocks and inputs")]
const fn ghost_edge(
    net: &mut NetSide,
    odd: &mut NetOamLatches,
    xs: &mut [u8; 10],
    gx: [u8; 40],
    oam_x: &[u8; 40],
    h: i32,
    line: Line,
    y: u8,
    run: bool,
) -> [u8; 40] {
    net_edge_dma(net, h, line, y, run);
    let open = scan_oam_inputs_dma(net, h, run).latch_open();
    let ox = x_of(oam_x, net.scan.index);
    let gx = ghost_step(gx, net.scan.index, open, run, odd.first, ox);
    store_edge_dma(xs, odd, net, h, line, ox, run);
    gx
}

/// Ceres's ghost after its read of sprite `k`, hidden or not: the X its
/// latches hold, the read before's, or OAM's (`glue::scan::ghost_dot`).
const fn ceres_ghost_read(gx: [u8; 40], k: u8, hidden: bool, oam_x: &[u8; 40]) -> [u8; 40] {
    let mut gx = gx;
    let before = if k == 0 { 39 } else { k - 1 };
    gx[k as usize] = if hidden {
        gx[before as usize]
    } else {
        oam_x[k as usize]
    };
    gx
}

/// The ghosts over the lead-in beside an OAM DMA (`lead_in_dma`'s edges and
/// reads): from the line's end, the store as `store_at_dma` has it at `-8`
/// and both ghosts all the X the two sides' latches hold, the same
/// (`held_x`), they are alike on sprites 0 to 2 at `5`, the store as
/// `store_at_dma` has it there (the pipeline empties the slots' X at the
/// line's start, `-6` to `-4`, as `store_dma_agrees` takes it).
#[expect(clippy::too_many_arguments, reason = "the lead-in's blocks and inputs")]
pub(crate) const fn ghosts_lead_in_agree(
    count: u8,
    not_saving: bool,
    held: u8,
    odd: NetOamLatches,
    xs: [u8; 10],
    oam_x: [u8; 40],
    line: Line,
    ys: LeadYs,
    runs: (bool, bool, bool),
) -> bool {
    let latches = NetOamLatches {
        first: held,
        second: held,
    };
    let mut net = net_at_line_end(count, not_saving, latches);
    let gx0 = [odd.first; 40];
    if !((count <= SLOTS) & (line.ly < 144) & store_at_dma(&net, odd, &xs, &gx0, -8, runs.0)) {
        return true;
    }
    let LeadYs { y39, y0, y1, y2 } = ys;
    let (r0, r1, r2) = runs;
    let (mut odd, mut xs) = (odd, xs);
    let mut gx = gx0;
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, -7, line, y39, r0);
    xs = [NO_X; 10];
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, -6, line, y0, r0);
    xs = [NO_X; 10];
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, -5, line, y0, r0);
    xs = [NO_X; 10];
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, -4, line, y0, r0);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, -3, line, y0, r1);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, -2, line, y1, r1);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, -1, line, y1, r1);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, 0, line, y1, r1);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, 1, line, y1, r1);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, 2, line, y2, r1);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, 3, line, y2, r1);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, 4, line, y2, r1);
    gx = ghost_edge(&mut net, &mut odd, &mut xs, gx, &oam_x, 5, line, y2, r2);
    #[cfg(kani)]
    {
        kani::cover!(r0 & r1 & r2, "the lead-in beside a DMA");
        kani::cover!(!r0 & r1, "a DMA from the lead-in's first A edge");
        kani::cover!(r0 & !r1, "a DMA ending at the lead-in's first A edge");
    }
    let mut gc = gx0;
    gc = ceres_ghost_read(gc, 0, r0, &oam_x);
    gc = ceres_ghost_read(gc, 1, r1, &oam_x);
    gc = ceres_ghost_read(gc, 2, r1, &oam_x);
    ghosts_alike(&gx, &gc, 2) & store_at_dma(&net, odd, &xs, &gx, 5, r2)
}

/// The ghosts over the tail beside an OAM DMA (`tail_dma`'s edges): from a
/// pair related at window 39 as `related_dma` has it, the store as
/// `store_at_dma` has it at the window's edge before, and the ghosts alike
/// on all 40 sprites (ceres has read them), the netlist's tail leaves them
/// so, the store as `store_at_dma` has it at `162`, where the scan ends.
#[expect(clippy::too_many_arguments, reason = "the tail's blocks and inputs")]
pub(crate) const fn ghosts_tail_agree(
    net: NetSide,
    ceres: &CeresSide,
    odd: NetOamLatches,
    xs: [u8; 10],
    gx_net: [u8; 40],
    gx_ceres: [u8; 40],
    oam_x: [u8; 40],
    line: Line,
    run_lo: bool,
    run_hi: bool,
) -> bool {
    if !(related_dma(&net, ceres, line, 39, run_lo)
        & store_at_dma(&net, odd, &xs, &gx_net, 153, run_lo)
        & ghosts_alike(&gx_net, &gx_ceres, 39))
    {
        return true;
    }
    #[cfg(kani)]
    {
        kani::cover!(run_lo & run_hi, "the tail beside a DMA");
        kani::cover!(!run_lo & run_hi, "a DMA from the tail's A edge");
        kani::cover!(run_lo & !run_hi, "a DMA ending at the tail's A edge");
    }
    let y39 = ceres.latches.y;
    let (mut net, mut odd, mut xs) = (net, odd, xs);
    let mut gx = gx_net;
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 154, line, y39, run_lo,
    );
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 155, line, y39, run_lo,
    );
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 156, line, y39, run_lo,
    );
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 157, line, y39, run_hi,
    );
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 158, line, y39, run_hi,
    );
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 159, line, y39, run_hi,
    );
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 160, line, y39, run_hi,
    );
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 161, line, y39, run_hi,
    );
    gx = ghost_edge(
        &mut net, &mut odd, &mut xs, gx, &oam_x, 162, line, y39, run_hi,
    );
    ghosts_alike(&gx, &gx_ceres, 39) & store_at_dma(&net, odd, &xs, &gx, 162, run_hi)
}

/// The ghost of the X the scan's reads latched (`store_at_dma`'s `gx`),
/// after an edge that leaves the scan at `index`: where the DMA runs, the
/// odd latches, closed, keep the X they hold (`held`); where they are
/// open, they take OAM's (`ox`); otherwise it is as it was.
pub(crate) const fn ghost_step(
    gx: [u8; 40],
    index: u8,
    open: bool,
    run: bool,
    held: u8,
    ox: u8,
) -> [u8; 40] {
    let mut gx = gx;
    let x = if run { held } else { ox };
    if (index < 40) & (run | open) {
        gx[index as usize] = x;
    }
    gx
}

/// The scan on line 0 after the LCD is turned on, after its edge `h`, from
/// the reset's (`0`) on: no line start came, so it does not scan; its index
/// counts at each rise of `wuvu` from the reset's 0 to the last sprite
/// (`154`), and stops it from `158` (BYBA, DOBA a half dot later); DEZY and
/// the count take the first fall, `2`, which saves nothing. Measured on
/// `NetChip`'s runs (ceres-netlist's `tests/first_line.rs`, as the proofs'
/// line's edges step it from the reset at `h = 1`).
#[expect(
    clippy::cast_possible_truncation,
    clippy::cast_sign_loss,
    reason = "between 0 and 153, `(h + 2) / 4` is 0 to 38"
)]
pub(crate) const fn first_scan(h: i32) -> NetScan {
    NetScan {
        start_scan: false,
        anel: false,
        scanning: false,
        ceno: false,
        index: if h >= 154 { 39 } else { ((h + 2) / 4) as u8 },
        byba: h >= 158,
        doba: h >= 159,
        not_saving: h >= 2,
        count: if h >= 2 { 1 } else { 0 },
    }
}

/// The slots, empty.
const fn no_slots(slots: &[Option<u8>; 10]) -> bool {
    let mut empty = true;
    let mut slot = 0;
    while slot < 10 {
        empty &= slots[slot].is_none();
        slot += 1;
    }
    empty
}

/// The scan's side on line 0 after its edge `h` (`0` to `166`): the scan
/// `first_scan`'s, the slots empty (the reset clears them, and the scan
/// saves nothing), the last sprite scanned the last from its stop.
pub(crate) fn first_side_at(net: &NetSide, h: i32) -> bool {
    (net.scan == first_scan(h)) & no_slots(&net.slots) & ((h < 158) | (net.scanned == 39))
}

/// Line 0's scan's side after its edge `166`, mode 3's start, is the ended
/// scan's, its last sprite scanned the last (as mode 3's relation takes it).
#[cfg_attr(
    test,
    expect(dead_code, reason = "only Kani runs line 0 and the LCD off")
)]
pub(crate) fn first_side_ends(net: &NetSide) -> bool {
    !first_side_at(net, 166) | (scan_ended(&net.scan) & (net.scanned == 39))
}

/// Render's inputs at the edge `h`: the scan's outputs after it (its line
/// start, its stop but at a line start, CENO), the clock and the rest
/// (lean/Ceres/Bisim/LineRest.lean's `outInputs`).
#[cfg_attr(
    test,
    expect(dead_code, reason = "only Kani runs line 0 and the LCD off")
)]
const fn out_inputs(scan: &NetScan, h: i32, free: Free) -> EdgeInputs {
    let line_start = scan.line_start();
    let stop_scan = scan.stop_scan();
    let mut inputs = scan_inputs(h, free);
    inputs.line_start = line_start;
    inputs.stop_scan = stop_scan & !line_start;
    inputs.ceno = scan.ceno;
    inputs
}

/// An edge of line 0 after the LCD is turned on, `h + 1` (`1` to `166`),
/// from the scan's side, the pipeline and OAM's odd latches after `h`, as
/// the proofs' line steps them (lean/Ceres/Bisim/Store.lean's `lineStore`):
/// the scan's edge, the pipeline's on its outputs, the store's. The scan's
/// side and the pipeline are line 0's at `h + 1`; at `166`, the pipeline
/// as `before_start` has it (mode 3's start, four half dots after a
/// visible line's). Mode 3 does not stop after the pipeline's edge (the
/// line's dot ends nothing).
#[cfg_attr(
    test,
    expect(dead_code, reason = "only Kani runs line 0 and the LCD off")
)]
#[expect(clippy::manual_range_contains, reason = "Aeneas takes no ranges")]
#[expect(clippy::too_many_arguments, reason = "the edge's blocks and inputs")]
pub(crate) fn first_agrees(
    net: NetSide,
    odd: NetOamLatches,
    pipe: NetPipeline,
    oam_x: [u8; 40],
    h: i32,
    line: Line,
    y: u8,
    free: Free,
) -> bool {
    if !((h >= 0) & (h <= 165) & first_side_at(&net, h) & first_pipe_at(&pipe, h)) {
        return true;
    }
    let mut net = net;
    let mut odd = odd;
    let mut pipe = pipe;
    let at = h + 1;
    net_edge(&mut net, at, line, y);
    pipe.edge(out_inputs(&net.scan, at, free));
    let stops = pipe.stop_mode3();
    let x = x_of(&oam_x, net.scan.index);
    store_edge(&mut pipe.xs, &mut odd, &net, at, line, x);
    !stops
        & first_side_at(&net, at)
        & first_pipe_at(&pipe, at)
        & ((at != 166) | (pipe == before_start(&pipe)))
}

/// The line's dot under the LCD's reset, from the line's half dot `h`: at
/// each of its two edges, the scan reset (`NetChip::step_scan`) and the
/// pipeline's edge on the reset's inputs (`NetChip::step_render`), the
/// clock high at odd `h` and low after; the slots' record emptied, as the
/// reset empties the store (render's line start).
#[cfg_attr(
    test,
    expect(dead_code, reason = "only Kani runs line 0 and the LCD off")
)]
pub(crate) const fn off_dot(
    net: NetSide,
    pipe: NetPipeline,
    h: i32,
    first: Free,
    second: Free,
) -> (NetSide, NetPipeline) {
    let clk = h % 2 != 0;
    let mut net = net;
    let mut pipe = pipe;
    net.scan.reset();
    pipe.edge(reset_inputs(clk, first));
    net.scan.reset();
    pipe.edge(reset_inputs(!clk, second));
    net.slots = NO_SPRITES;
    (net, pipe)
}

/// The LCD off: from any scan's side, and the pipeline out of mode 3 in a
/// shape the line has (the scan's, `pipe_at` at the pipeline's last edge
/// `at`; HBlank's and VBlank's, `hblank_rest`; line 0's after the LCD is
/// turned on, `first_pipe_at`; the reset's), the line's dot from `h`, odd
/// (its first edge a rise), under the reset leaves the scan's side as line
/// 0's starts (`first_side_at` at `0`) and the pipeline as the reset holds
/// it.
#[cfg_attr(
    test,
    expect(dead_code, reason = "only Kani runs line 0 and the LCD off")
)]
pub(crate) fn off_agrees(
    net: NetSide,
    pipe: NetPipeline,
    h: i32,
    at: i32,
    first: Free,
    second: Free,
) -> bool {
    let shaped =
        hblank_rest(&pipe) | pipe_at(&pipe, at) | first_pipe_at(&pipe, at) | reset_rest(&pipe);
    if !((h % 2 != 0) & !pipe.mode3 & shaped) {
        return true;
    }
    let (net, pipe) = off_dot(net, pipe, h, first, second);
    first_side_at(&net, 0) & reset_rest(&pipe)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A small xorshift.
    #[expect(clippy::cast_possible_truncation, reason = "the low byte")]
    fn next(x: &mut u32) -> u8 {
        *x ^= *x << 13;
        *x ^= *x >> 17;
        *x ^= *x << 5;
        *x as u8
    }

    /// Whole scans with random Ys, many on the line: the pair is related
    /// after the lead-in and after every step, and the tail ends it.
    /// The scan's flip-flops follow `flags_at` edge by edge, whatever OAM
    /// gives, from the line's end to its last edge.
    #[test]
    fn flags_follow_the_scan() {
        let mut x = 11_u32;
        for _ in 0..2_000_u32 {
            let line = Line {
                ly: next(&mut x) % 144,
                tall: next(&mut x) & 1 != 0,
            };
            let latches = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            let mut net = net_at_line_end(next(&mut x) % 11, next(&mut x) & 1 != 0, latches);
            for h in -8..162 {
                let y = next(&mut x);
                assert!(flags_agrees(net, h, line, y), "h {h}");
                net_edge(&mut net, h + 1, line, y);
            }
            assert!(flags_at(&net.scan, 162));
        }
    }

    #[test]
    fn first_dot_saves_nothing() {
        let mut x = 11_u32;
        for _ in 0..20_000_u32 {
            let line = Line {
                ly: next(&mut x) % 144,
                tall: next(&mut x) & 1 != 0,
            };
            let count = next(&mut x) % 11;
            let not_saving = next(&mut x) & 1 != 0;
            let latches = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            let mid = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            let (y39, y0) = (next(&mut x), next(&mut x));
            let xs = [next(&mut x); 10];
            let odd = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            let odd_mid = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            assert!(first_dot_latches_only(
                count,
                not_saving,
                latches,
                mid,
                line,
                y39,
                y0,
                xs,
                odd,
                odd_mid,
                next(&mut x)
            ));
        }
    }

    #[test]
    fn scans_stay_related() {
        let mut x = 7_u32;
        for run in 0..20_000_u32 {
            let ly = next(&mut x) % 144;
            let tall = next(&mut x) & 1 != 0;
            let line = Line { ly, tall };
            let mut ys = [0_u8; 40];
            for y in &mut ys {
                // On the line about half the time.
                *y = if next(&mut x) & 1 != 0 {
                    ly.wrapping_add(16).wrapping_sub(next(&mut x) % 16)
                } else {
                    next(&mut x)
                };
            }
            let count = next(&mut x) % 11;
            let not_saving = next(&mut x) & 1 != 0;
            let held = next(&mut x);
            // The netlist's latches hold what the line before left in them,
            // ceres's what its own fetches did: the scan takes either.
            let latches = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            let mid = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            assert!(lead_in_agrees(
                count,
                not_saving,
                latches,
                mid,
                held,
                line,
                lead_ys(&ys)
            ));
            assert!(lead_in_outputs(
                count,
                not_saving,
                latches,
                line,
                lead_ys(&ys)
            ));
            let mut net = net_at_line_end(count, not_saving, latches);
            let mut ceres = ceres_at_line_end(held);
            lead_in(&mut net, &mut ceres, line, lead_ys(&ys));
            assert!(
                related(&net, &ceres, line, 2),
                "run {run}: after the lead-in"
            );
            for j in 2..39_u8 {
                assert!(step_agrees(net, ceres, line, j, ys[usize::from(j) + 1]));
                assert!(window_outputs(net, &ceres, line, j, ys[usize::from(j) + 1]));
                step(&mut net, &mut ceres, line, j, ys[usize::from(j) + 1]);
                assert!(
                    related(&net, &ceres, line, j + 1),
                    "run {run}: at window {}",
                    j + 1
                );
            }
            assert!(tail_agrees(net, &ceres, line), "run {run}: the tail");
            assert!(
                tail_outputs(net, &ceres, line),
                "run {run}: the tail's outputs"
            );
            // The whole scan is these steps.
            let (whole_net, whole_ceres) = scan(count, not_saving, latches, held, line, ys);
            tail(&mut net, line, ys[39]);
            assert!(whole_net.slots == net.slots && whole_ceres.first == ceres.first);
            // Ended, the scan gives render nothing through mode 3 and HBlank.
            assert!(scan_ended(&net.scan));
            for h in 163..904 {
                assert!(ended_agrees(net.scan, h, line, ys[39]));
            }
            // And ceres's list is the whole-scan model's.
            let mut first = [None; 10];
            let mut found = 0;
            for (index, &y) in ys.iter().enumerate() {
                if on_line(y, ly, tall) && found < 10 {
                    #[expect(clippy::cast_possible_truncation, reason = "40 sprites")]
                    let index = index as u8;
                    first[found] = Some(index);
                    found += 1;
                }
            }
            assert_eq!((ceres.first, ceres.found), (first, found), "run {run}");
        }
    }

    /// Whole scans with random Ys and Xs, OAM giving at each edge the Y and
    /// X of the sprite at the scan's index after it, as `scan` gives the Ys:
    /// the store follows `store_at` edge by edge, and ends with each of
    /// ceres's first ten sprites' X in its slot.
    #[test]
    fn store_follows_the_scan() {
        let mut x = 13_u32;
        for run in 0..5_000_u32 {
            let ly = next(&mut x) % 144;
            let line = Line {
                ly,
                tall: next(&mut x) & 1 != 0,
            };
            let mut ys = [0_u8; 40];
            let mut oam_x = [0_u8; 40];
            for (y, ox) in ys.iter_mut().zip(&mut oam_x) {
                *y = if next(&mut x) & 1 != 0 {
                    ly.wrapping_add(16).wrapping_sub(next(&mut x) % 16)
                } else {
                    next(&mut x)
                };
                *ox = next(&mut x);
            }
            let (count, not_saving, held) =
                (next(&mut x) % 11, next(&mut x) & 1 != 0, next(&mut x));
            let latches = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            let mut net = net_at_line_end(count, not_saving, latches);
            let mut odd = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            // The pipeline's X, as the line before left them.
            let mut xs = [0_u8; 10];
            for slot in &mut xs {
                *slot = next(&mut x);
            }
            assert!(store_starts(count, not_saving, latches, odd, xs, oam_x));
            for h in -8..162 {
                // The Y as `scan` gives it: sprite 39's at the line's end and in
                // the tail, the index's after the edge in between.
                let mut after = net;
                net_edge(&mut after, h + 1, line, 0);
                let k = if (h <= -8) | (h >= 153) {
                    39
                } else {
                    after.scan.index
                };
                let y = ys[usize::from(k)];
                // The pipeline's edge empties the slots at the line's start.
                let edge_xs = if (-7..=-5).contains(&h) {
                    [NO_X; 10]
                } else {
                    xs
                };
                assert!(
                    store_agrees(net, odd, xs, edge_xs, oam_x, h, line, y),
                    "run {run}: h {h}"
                );
                net_edge(&mut net, h + 1, line, y);
                xs = edge_xs;
                store_edge(
                    &mut xs,
                    &mut odd,
                    &net,
                    h + 1,
                    line,
                    x_of(&oam_x, net.scan.index),
                );
            }
            assert!(store_at(&net, odd, &xs, &oam_x, 162));
            let (whole_net, ceres) = scan(count, not_saving, latches, held, line, ys);
            assert!(whole_net.slots == net.slots, "run {run}: the scan");
            for (i, slot) in ceres.first.iter().enumerate() {
                let want = slot.map_or(NO_X, |k| oam_x[usize::from(k)]);
                assert_eq!(xs[i], want, "run {run}: slot {i}");
            }
        }
    }

    /// Whole scans with random Ys beside an OAM DMA from any A edge to any
    /// later one within the windows: each window is a step beside it
    /// (`step_dma_agrees`), and the pair is related after it as
    /// `related_dma` has it.
    #[test]
    fn scans_stay_related_beside_a_dma() {
        let mut x = 5_u32;
        let mut started_seen = 0;
        for run in 0..20_000_u32 {
            let ly = next(&mut x) % 144;
            let tall = next(&mut x) & 1 != 0;
            let line = Line { ly, tall };
            let mut ys = [0_u8; 40];
            for y in &mut ys {
                *y = if next(&mut x) & 1 != 0 {
                    ly.wrapping_add(16).wrapping_sub(next(&mut x) % 16)
                } else {
                    next(&mut x)
                };
            }
            let held = next(&mut x);
            // The DMA runs from the A edge `8 s + 5` to `8 e + 5`, from the
            // lead-in to past the tail.
            let s = i32::from(next(&mut x) % 21) - 1;
            let e = s + 1 + i32::from(next(&mut x) % 21);
            let runs = |h: i32| (8 * s + 5..8 * e + 5).contains(&h);
            let (count, not_saving) = (next(&mut x) % 11, next(&mut x) & 1 != 0);
            let lead = (runs(-4), runs(-3), runs(5));
            assert!(lead_in_dma_agrees(
                count,
                not_saving,
                held,
                line,
                lead_ys(&ys),
                lead
            ));
            let same = NetOamLatches {
                first: held,
                second: held,
            };
            let mut net = net_at_line_end(count, not_saving, same);
            let mut ceres = ceres_at_line_end(held);
            lead_in_dma(&mut net, &mut ceres, line, lead_ys(&ys), lead);
            assert!(
                related_dma(&net, &ceres, line, 2, lead.2),
                "run {run}: the lead-in"
            );
            for j in 2..39_u8 {
                let y = ys[usize::from(j) + 1];
                let h0 = 4 * i32::from(j) - 2;
                let (lo, hi) = (runs(h0), runs(h0 + 3));
                assert!(
                    step_dma_agrees(net, ceres, line, j, y, lo, hi),
                    "run {run}: window {j}"
                );
                step_dma(&mut net, &mut ceres, line, j, y, lo, hi);

                started_seen += u32::from(!lo & hi);
                assert!(
                    related_dma(&net, &ceres, line, j + 1, hi),
                    "run {run}: at window {}",
                    j + 1
                );
            }
            assert!(
                tail_dma_agrees(net, &ceres, line, runs(154), runs(157)),
                "run {run}: the tail"
            );
        }
        assert!(started_seen > 1_000, "the DMA starts in too few windows");
    }

    /// Whole scans with the store beside an OAM DMA from any A edge to any
    /// later one: each edge is the store's beside it (`store_dma_agrees`),
    /// the ghost `gx` OAM's X but where the DMA closed the odd latches as
    /// the index moved, there the X they hold; and each slot ends with the
    /// ghost's X of its sprite.
    #[test]
    fn store_follows_the_scan_beside_a_dma() {
        let mut x = 17_u32;
        let mut held_seen = 0;
        for run in 0..5_000_u32 {
            let ly = next(&mut x) % 144;
            let line = Line {
                ly,
                tall: next(&mut x) & 1 != 0,
            };
            let mut ys = [0_u8; 40];
            let mut oam_x = [0_u8; 40];
            for (y, ox) in ys.iter_mut().zip(&mut oam_x) {
                *y = if next(&mut x) & 1 != 0 {
                    ly.wrapping_add(16).wrapping_sub(next(&mut x) % 16)
                } else {
                    next(&mut x)
                };
                *ox = next(&mut x);
            }
            let (count, not_saving) = (next(&mut x) % 11, next(&mut x) & 1 != 0);
            let latches = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            let mut net = net_at_line_end(count, not_saving, latches);
            let mut odd = NetOamLatches {
                first: next(&mut x),
                second: next(&mut x),
            };
            let mut xs = [0_u8; 10];
            for slot in &mut xs {
                *slot = next(&mut x);
            }
            let s = i32::from(next(&mut x) % 21) - 1;
            let e = s + 1 + i32::from(next(&mut x) % 21);
            let runs = |h: i32| (8 * s + 5..8 * e + 5).contains(&h);
            let mut gx = oam_x;
            assert!(store_starts(count, not_saving, latches, odd, xs, gx));
            for h in -8..162 {
                let r = runs(h + 1);
                let mut after = net;
                net_edge_dma(&mut after, h + 1, line, 0, r);
                let k = if (h <= -8) | (h >= 153) {
                    39
                } else {
                    after.scan.index
                };
                let y = ys[usize::from(k)];
                let ox = if after.scan.index < 40 {
                    oam_x[usize::from(after.scan.index)]
                } else {
                    0
                };
                let edge_xs = if (-7..=-5).contains(&h) {
                    [NO_X; 10]
                } else {
                    xs
                };
                assert!(
                    store_dma_agrees(net, odd, xs, edge_xs, gx, h, line, y, ox, runs(h), r),
                    "run {run}: h {h}"
                );
                net_edge_dma(&mut net, h + 1, line, y, r);
                let open = scan_oam_inputs_dma(&net, h + 1, r).latch_open();
                held_seen += u32::from(r && !open);
                gx = ghost_step(gx, net.scan.index, open, r, odd.first, ox);
                xs = edge_xs;
                store_edge_dma(&mut xs, &mut odd, &net, h + 1, line, ox, r);
            }
            assert!(
                store_at_dma(&net, odd, &xs, &gx, 162, runs(162)),
                "run {run}: the end"
            );
        }
        assert!(held_seen > 10_000, "the DMA closes the latches too rarely");
    }
}
