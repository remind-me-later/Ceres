//! Kani proofs that ceres's object search finds the sprites the netlist's
//! OAM scan saves, on the DMG (`cargo kani -p ceres-core --harness
//! netlist_scan`).
//!
//! `NetScan` (`ceres_netlist::oam_scan`) transcribes `hdl/rtl/oam_scan.vhd`
//! edge by edge. `netlist_scan_y_match` proves its comparator, the sum of Y and
//! LY's complement, the same as ceres's `on_line` for every Y, line and height.
//! `netlist_scan_selection` runs a whole scan on the netlist's clocks (as the
//! line timing's proof relates them to ceres's half dot: `wuvu` is `h & 2`,
//! `wosu` `(h + 1) & 2`, vclk from `h = 904`) with any Ys, from the line's end
//! to mode 3, and with a write of LCDC bit 2 in any M-cycle around it: it saves
//! the first ten sprites on the line, in index order, one slot each, with the
//! height ceres's search reads for each. The comparator sees each sprite's Y a
//! window late, from OAM's second latches, and the sprite store takes the index
//! from a latch of its own: sprite i is saved at half dots `4 * i - 1` and `4 *
//! i`, ceres reads it at `4 * i - 3`, and a write for the access at `8 * m`
//! lands in the netlist at `8 * m + 1`, in ceres at `8 * m - 2`, so both give
//! sprite i the new height from `i = 2 * m + 1` on. A save never sees half a
//! write. `netlist_scan_dma` runs a whole scan while an OAM DMA runs from any
//! M-cycle to any later one, with the CPU halted in any of them, with OAM's two
//! stages of latches (`NetOamLatches`): the DMA closes the first, which keep
//! the last Y the scan read, and the scan goes on comparing it; ceres's search
//! keeps its latches' Y (`OamLatches::latch`) for the reads its DMA hides
//! (`Dma::runs`, which the DMA's proof shows is the netlist's run, a restart
//! included). Both see the same Y for every sprite, from any Y the latches hold
//! as the scan starts, and the netlist saves the sprites ceres finds. The DMA's
//! run changes at the A edge, `8 * m + 5`, where ceres steps its DMA (the DMA
//! proof's mapping); ceres's read of sprite `2 * m + 2`, at that half dot,
//! comes before the step. `netlist_scan_consider` proves a step of ceres's
//! search, which keeps a sprite when it is on the line and the list has room:
//! sprite after sprite, it keeps the same ten.
//!
//! What it does not cover yet: the half dot of each of ceres's reads, and
//! of its DMA's steps against them, which are measured (its state machine
//! is outside the proof); the CPU addressing OAM during the scan; what the
//! latches hold as the scan starts, which the sprite fetch of the line
//! before sets (during a DMA, the DMA's byte: measured with
//! `hdl/probes/dma_fetch.asm`); the scan of line 0 after the LCD turns on;
//! and the order of the sprites for the fetch (the sprite store's and
//! render's).

use super::{Entry, MAX_OBJECTS_PER_LINE, OamLatches, ObjectSearch, on_line};
use ceres_netlist::{
    oam::{NetOamLatches, OamInputs},
    oam_scan::{Clocks, NetScan, SLOTS},
};

/// The visible lines, which a scan precedes.
const LINES: u8 = 144;

/// A Y that the netlist's comparator puts on `line` is one ceres puts there,
/// for both heights.
// @assumes transcription-scan
#[kani::proof]
fn netlist_scan_y_match() {
    let y: u8 = kani::any();
    let line: u8 = kani::any();
    let tall: bool = kani::any();
    kani::assume(line < LINES);
    assert!(NetScan::y_match(y, line, tall) == on_line(y, line, tall));
}

/// The line timing's dividers after the edge at half dot `t`, counted from
/// the start of the line before the scanned one.
const fn wuvu(t: i32) -> bool {
    t & 2 != 0
}

const fn wosu(t: i32) -> bool {
    (t + 1) & 2 != 0
}

/// Half dots per line.
const LINE_H: i32 = 912;
/// The line's end (vclk) rises 8 half dots before the line.
const LINE_END_H: i32 = LINE_H - 8;

/// A DMG write of LCDC in the M-cycle whose access is at half dot `8 * m`
/// reaches ceres's object search at `8 * m - 2` (`cpu_bus/write.rs`,
/// `DmgLcdc`: OBJ_SIZE lands with the second write).
const CERES_LCDC_H: i32 = -2;
/// It reaches the netlist's LCDC in that M-cycle's phase E (traced:
/// gambatte's `late_sizechange` ROMs).
const NET_LCDC_H: i32 = 1;

/// The M-cycle's phase A, whose edge `dma_phi` rises at: OAM DMA's run
/// changes there, and ceres steps its DMA there (the DMA proof's mapping).
/// A read of ceres's search at that half dot comes before the step (traced:
/// gambatte's `late_sp` ROMs).
const A_H: i32 = 5;

/// `dma_phi` after the edge at half dot `h` of a line: high in A to D.
const fn dma_phi(h: i32) -> bool {
    (h - A_H).rem_euclid(8) < 4
}

/// The half dot at which ceres's search reads sprite `index`
/// (`add_object_from_index`, in `OamScanObject`: two dots a sprite from
/// `OamScanStart`). Measured, as the line timing's position of each read;
/// the state machine is not part of the proof.
const fn ceres_read_h(index: u8) -> i32 {
    4 * index as i32 - 3
}

/// The netlist's scan of a visible `line`, from the line's end to mode 3,
/// with LCDC bit 2 (`tall`), OAM DMA's run (`run`) and its clock
/// (`dma_phi`) after the edge at each half dot of the line, OAM's Ys, and
/// the Y OAM's latches hold as it starts: the sprite each slot saves.
///
/// The CPU does not address OAM, and no sprite is fetched, while it runs.
fn net_scan(
    line: u8,
    ys: &[u8; 40],
    tall: impl Fn(i32) -> bool,
    run: impl Fn(i32) -> bool,
    dma_phi: impl Fn(i32) -> bool,
    held: u8,
) -> [Option<u8>; 10] {
    // The scan of the line before has ended (or, for line 0, the one of
    // line 143): the index stays at the last sprite, and the stop's
    // flip-flops are set. The scan ends so again (asserted below): the
    // proof holds line after line.
    let count: u8 = kani::any();
    kani::assume(count <= SLOTS);
    let mut net = NetScan {
        start_scan: false,
        anel: false,
        scanning: false,
        ceno: false,
        index: 39,
        byba: true,
        doba: true,
        not_saving: kani::any(),
        count,
    };

    // OAM's two stages of latches (`oam.vhd`): the first take the Y the
    // scan reads while `wosu` is low, the second the first while the RAM is
    // precharged, as `wuvu` rises; the comparator sees the second. OAM DMA
    // hides OAM from the scan (mode 2 is off): the first latches close, and
    // the second follow them while `dma_phi` is high. The sprite store
    // latches the index as `wuvu` rises (`sprite_store.vhd`, `scanned`).
    // Without DMA, sprite i is compared in index i + 1's window, sprite 39
    // in the one after it.
    let mut latches = NetOamLatches {
        first: held,
        second: held,
    };
    let mut scanned: u8 = 39;
    // The slots, as the save strobes fill them: the sprite's index.
    let mut slots: [Option<u8>; 10] = [None; 10];
    let mut t = LINE_END_H;
    while t < LINE_H + 170 {
        t += 1;
        let h = t - LINE_H;
        let clocks = Clocks {
            rising: t & 1 != 0,
            wuvu_before: wuvu(t - 1),
            wuvu_after: wuvu(t),
            wosu_before: wosu(t - 1),
            vclk: (LINE_END_H..LINE_H).contains(&(t - 1)),
            ly: line,
        };
        let index = net.index;
        net.edge(clocks, latches.second, tall(h - 1));
        if !clocks.wuvu_before && clocks.wuvu_after {
            scanned = index;
        }
        let inputs = OamInputs {
            scanning: net.scanning,
            run: run(h),
            dma_phi: dma_phi(h),
            wuvu: wuvu(t),
            wosu: wosu(t),
            fetch_read: false,
            fetch_hold: false,
        };
        latches.settle(inputs, ys[usize::from(net.index)]);
        if let Some(slot) = net.save(wosu(t), latches.second, line, tall(h)) {
            let entry = &mut slots[usize::from(slot)];
            assert!(
                entry.is_none_or(|i| i == scanned),
                "a slot saves two sprites"
            );
            *entry = Some(scanned);
        }
    }
    assert!(
        !net.scanning && net.index == 39 && scanned == 39 && net.byba && net.doba,
        "the scan does not end"
    );
    assert!(
        net.count <= SLOTS && !net.start_scan && !net.anel && !net.ceno,
        "the scan ends elsewhere"
    );
    slots
}

/// Ceres's search of `line`, with the height it reads for each sprite
/// (`tall`), whether an OAM DMA hides OAM as it reads it (`hidden`), OAM's
/// Ys and what the OAM's latches hold as it starts: the first ten sprites
/// it finds on the line, in index order, and how many it finds.
/// (`netlist_scan_consider` shows its list keeps those.)
fn ceres_search(
    line: u8,
    ys: &[u8; 40],
    tall: impl Fn(u8) -> bool,
    hidden: impl Fn(u8) -> bool,
    held: u8,
) -> ([Option<u8>; 10], usize) {
    let mut latches = OamLatches { y: held, x: 0 };
    let mut first: [Option<u8>; 10] = [None; 10];
    let mut found = 0;
    for index in 0..40u8 {
        let read = (!hidden(index)).then_some((ys[usize::from(index)], 0));
        let (y, _) = latches.latch(read);
        if on_line(y, line, tall(index)) && found < MAX_OBJECTS_PER_LINE {
            first[found] = Some(index);
            found += 1;
        }
    }
    (first, found)
}

/// A whole scan of a visible line with any Ys, and a write of LCDC bit 2 in
/// any M-cycle around it: the netlist saves the first ten sprites on the
/// line, in index order, with the heights ceres's search reads.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-scan-reads
// @assumes mapping-lcdc-write
// @assumes search-keeps-first-ten
// @assumes cpu-does-not-address-oam
// @assumes scan-latches-equal-at-start
#[kani::proof]
#[kani::unwind(200)]
fn netlist_scan_selection() {
    let line: u8 = kani::any();
    kani::assume(line < LINES);
    let ys: [u8; 40] = kani::any();
    // LCDC bit 2 before and after the write, in the M-cycle whose access
    // is at half dot `8 * m` of the scanned line.
    let (tall_before, tall_after): (bool, bool) = (kani::any(), kani::any());
    let m: i32 = kani::any();
    kani::assume((-2..=21).contains(&m));
    let held: u8 = kani::any();

    let net_tall = |h: i32| {
        if h >= 8 * m + NET_LCDC_H {
            tall_after
        } else {
            tall_before
        }
    };
    let slots = net_scan(line, &ys, net_tall, |_| false, dma_phi, held);
    let ceres_tall = |index: u8| {
        if ceres_read_h(index) > 8 * m + CERES_LCDC_H {
            tall_after
        } else {
            tall_before
        }
    };
    let (first, found) = ceres_search(line, &ys, ceres_tall, |_| false, held);
    assert!(slots == first, "the netlist saves other sprites");
    kani::cover!(found == MAX_OBJECTS_PER_LINE, "ten sprites on the line");
    kani::cover!(found == 3, "three sprites on the line");
    kani::cover!(
        tall_before != tall_after && (1..19).contains(&m) && found == MAX_OBJECTS_PER_LINE,
        "the height changes during the scan"
    );
}

/// A whole scan of a visible line with any Ys, while an OAM DMA runs from
/// any M-cycle to any later one, with the CPU halted in any of them: the
/// netlist's comparator and ceres's search see the same Ys, the last read
/// before the DMA for the sprites it hides, and the netlist saves the first
/// ten sprites on the line that ceres's search finds. The Y OAM's latches
/// hold as the scan starts is any, the same on both.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-scan-reads
// @assumes mapping-scan-dma-order
// @assumes mapping-dma-step-at-a
// @assumes dma-runs-is-netlist-run
// @assumes search-keeps-first-ten
// @assumes cpu-does-not-address-oam
// @assumes scan-latches-equal-at-start
#[kani::proof]
#[kani::unwind(200)]
fn netlist_scan_dma() {
    let line: u8 = kani::any();
    kani::assume(line < LINES);
    let ys: [u8; 40] = kani::any();
    let tall: bool = kani::any();
    let held: u8 = kani::any();
    // The DMA runs from the A edge of M-cycle `start` to that of `end`
    // (the M-cycle whose access is at half dot `8 * m` has its A edge at
    // `8 * m + A_H`), as one transfer: not restarted.
    let (start, end): (i32, i32) = (kani::any(), kani::any());
    kani::assume(-3 <= start && start < end && end <= 22);

    // The CPU halts in any of those M-cycles, and wakes in any later one:
    // `dma_phi` stays high, and the transfer pauses with its run on (a run
    // of any length covers it).
    // @fact oam-scan-during-halted-dma
    let (halt, wake): (i32, i32) = (kani::any(), kani::any());
    kani::assume(start <= halt && halt <= wake && wake <= end);
    let run = |h: i32| (8 * start + A_H..8 * end + A_H).contains(&h);
    let phi = |h: i32| dma_phi(h) || (8 * halt + A_H..8 * wake + A_H).contains(&h);
    let slots = net_scan(line, &ys, |_| tall, run, phi, held);
    // Ceres's search sees the DMA's phase after its last step before the
    // read; a step at M-cycle `m` leaves the transfer running
    // (`Dma::runs`, proved against the netlist's run in the DMA's
    // proof, a restart included) when the netlist runs after that A edge.
    // On the DMG, a halt does not change it.
    let hidden = |index: u8| {
        let step = (ceres_read_h(index) - A_H - 1).div_euclid(8);
        (start..end).contains(&step)
    };
    let (first, found) = ceres_search(line, &ys, |_| tall, hidden, held);
    assert!(slots == first, "the netlist saves other sprites");
    kani::cover!(
        (1..18).contains(&start) && found == MAX_OBJECTS_PER_LINE,
        "a DMA that starts in the scan, ten sprites"
    );
    kani::cover!(
        start < 0 && (1..18).contains(&end) && found > 0,
        "a DMA that ends in the scan"
    );
    kani::cover!(
        halt < wake && (1..18).contains(&halt) && found > 0,
        "the CPU halts during the scan"
    );
}

/// Ceres's search keeps the first ten sprites on the line too: from any list
/// of up to ten sprites, `consider` adds the sprite when it is on the line and
/// the list has room, and keeps the rest. Sprite after sprite, from the empty
/// list at the start of the scan, it keeps the ten the netlist saves.
// @discharges search-keeps-first-ten
#[kani::proof]
#[kani::unwind(12)]
fn netlist_scan_consider() {
    let mut search = ObjectSearch::default();
    search.count = kani::any();
    kani::assume(search.count <= MAX_OBJECTS_PER_LINE);
    for entry in &mut search.entries {
        *entry = Entry {
            index: kani::any(),
            x: kani::any(),
            y: kani::any(),
        };
    }
    let before = search.clone();
    let (index, x, y, on): (u8, u8, u8, bool) =
        (kani::any(), kani::any(), kani::any(), kani::any());
    // The sprites before were considered before it.
    kani::assume(
        before.entries[..before.count]
            .iter()
            .all(|e| e.index < index),
    );
    search.consider(index, x, y, on);

    let taken = on && before.count < MAX_OBJECTS_PER_LINE;
    assert!(
        search.count == before.count + usize::from(taken),
        "ceres keeps another number"
    );
    let kept = &search.entries[..search.count];
    for entry in &before.entries[..before.count] {
        assert!(
            kept.iter().any(|e| e.index == entry.index),
            "ceres drops a sprite"
        );
    }
    assert!(
        kept.iter().any(|e| e.index == index) == taken,
        "ceres keeps another sprite"
    );
}

/// Any netlist side of a scan.
fn any_net_side() -> super::relation::NetSide {
    let mut slots = [None; 10];
    for slot in &mut slots {
        *slot = kani::any::<bool>().then(kani::any);
    }
    super::relation::NetSide {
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
    }
}

/// Any ceres side of a scan.
fn any_ceres_side() -> super::relation::CeresSide {
    let mut first = [None; 10];
    for entry in &mut first {
        *entry = kani::any::<bool>().then(kani::any);
    }
    super::relation::CeresSide {
        latches: OamLatches {
            y: kani::any(),
            x: kani::any(),
        },
        read: kani::any(),
        first,
        found: kani::any(),
    }
}

fn any_line() -> super::relation::Line {
    super::relation::Line {
        ly: kani::any(),
        tall: kani::any(),
    }
}

/// A window of the scan, from every related pair (`relation::step_agrees`):
/// the netlist's four edges and ceres's read of the next sprite leave the
/// pair related. Lean (`lean/`) carries it over the windows.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-scan-reads
// @assumes cpu-does-not-address-oam
// @discharges scan-step-agrees
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_step() {
    assert!(super::relation::step_agrees(
        any_net_side(),
        any_ceres_side(),
        any_line(),
        kani::any(),
        kani::any()
    ));
}

/// A window of the scan beside an OAM DMA (`relation::step_dma_agrees`),
/// from every pair related as `relation::related_dma` has it: the DMA's run
/// over the window's edges, changing at its last only where that is an A
/// edge, and ceres's read hidden by the run before it leave the pair
/// related at the next window.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-scan-reads
// @assumes mapping-scan-dma-order
// @assumes mapping-dma-step-at-a
// @assumes dma-runs-is-netlist-run
// @assumes cpu-does-not-address-oam
// @discharges scan-step-dma-agrees
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_step_dma() {
    let (net, ceres, line) = (any_net_side(), any_ceres_side(), any_line());
    let j: u8 = kani::any();
    let (lo, hi): (bool, bool) = (kani::any(), kani::any());
    let related = super::relation::related_dma(&net, &ceres, line, j, lo);
    kani::cover!(related & lo & hi, "a related pair, the DMA running");
    kani::cover!(
        related & !lo & hi & (j & 1 == 1),
        "the DMA starts at the window's last edge"
    );
    kani::cover!(
        related & lo & !hi & (j & 1 == 1),
        "the DMA ends at the window's last edge"
    );
    assert!(super::relation::step_dma_agrees(
        net,
        ceres,
        line,
        j,
        kani::any(),
        lo,
        hi
    ));
}

/// The ghosts of the X the scan's reads latched over a window beside an
/// OAM DMA (`relation::ghosts_window_agree`): the netlist's and ceres's,
/// alike on the sprites read before it, are alike on the window's too.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-scan-reads
// @assumes mapping-scan-dma-order
// @assumes mapping-dma-step-at-a
// @assumes dma-runs-is-netlist-run
// @discharges scan-ghosts-dma-agree
#[kani::proof]
#[kani::unwind(41)]
fn netlist_scan_ghosts_dma() {
    let (net, ceres, line) = (any_net_side(), any_ceres_side(), any_line());
    let j: u8 = kani::any();
    let (lo, hi): (bool, bool) = (kani::any(), kani::any());
    kani::cover!(lo & hi & (j == 3), "the DMA running");
    kani::cover!(
        !lo & hi & (j == 3),
        "the DMA starts at the window's last edge"
    );
    kani::cover!(
        lo & !hi & (j == 3),
        "the DMA ends at the window's last edge"
    );
    assert!(super::relation::ghosts_window_agree(
        net,
        &ceres,
        any_odd(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        line,
        j,
        kani::any(),
        lo,
        hi
    ));
}

/// The scan's start (`relation::lead_in_agrees`): from the line's end, the
/// line before's scan ended with any count, any Ys for the first sprites
/// and any Y in either side's latches, and any in the netlist's after the
/// line's first edge, the pair is related at window 2.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-scan-reads
// @assumes cpu-does-not-address-oam
// @discharges scan-lead-in-agrees
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_lead_in() {
    assert!(super::relation::lead_in_agrees(
        kani::any(),
        kani::any(),
        any_odd(),
        any_odd(),
        kani::any(),
        any_line(),
        kani::any()
    ));
}

/// The scan's first edge (`relation::first_dot_latches_only`): from the
/// line's end, whatever the latches hold after the line's first edge, the
/// edge `-6` leaves the scan, its index and the slots as it would from the
/// latches the first edge left, and the store's edge after it the
/// pipeline's X, from any odd latches.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @discharges scan-first-dot-latches-only
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_first_dot_latches() {
    assert!(super::relation::first_dot_latches_only(
        kani::any(),
        kani::any(),
        any_odd(),
        any_odd(),
        any_line(),
        kani::any(),
        kani::any(),
        kani::any(),
        any_odd(),
        any_odd(),
        kani::any()
    ));
}

/// The scan's end (`relation::tail_agrees`): from a pair related at window 39,
/// the netlist's scan stops, and its slots hold ceres's first ten sprites.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @discharges scan-tail-agrees
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_tail() {
    assert!(super::relation::tail_agrees(
        any_net_side(),
        &any_ceres_side(),
        any_line()
    ));
}

/// The scan's start beside an OAM DMA (`relation::lead_in_dma_agrees`): from
/// the line's end, the DMA's run changing at the lead-in's A edges only, the
/// two sides' latches the same, the pair is related at window 2 as
/// `relation::related_dma` has it.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-scan-reads
// @assumes mapping-scan-dma-order
// @assumes mapping-dma-step-at-a
// @assumes dma-runs-is-netlist-run
// @assumes cpu-does-not-address-oam
// @assumes scan-latches-equal-at-start
// @discharges scan-lead-in-dma-agrees
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_lead_in_dma() {
    let runs: (bool, bool, bool) = kani::any();
    kani::cover!(runs.0 & runs.2, "a DMA through the lead-in");
    kani::cover!(!runs.0 & runs.1, "a DMA from the lead-in's first A edge");
    assert!(super::relation::lead_in_dma_agrees(
        kani::any(),
        kani::any(),
        kani::any(),
        any_line(),
        kani::any(),
        runs
    ));
}

/// The ghosts of the X the scan's reads latched over the lead-in beside an
/// OAM DMA (`relation::ghosts_lead_in_agree`): from the line's end, both
/// sides' latches holding the same X, the netlist's ghost and ceres's are
/// alike on sprites 0 to 2 at window 2's start.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-scan-reads
// @assumes mapping-scan-dma-order
// @assumes mapping-dma-step-at-a
// @assumes dma-runs-is-netlist-run
// @assumes scan-x-latches-equal-at-start
// @discharges scan-ghosts-lead-in-dma-agree
#[kani::proof]
#[kani::unwind(41)]
fn netlist_scan_ghosts_lead_in_dma() {
    assert!(super::relation::ghosts_lead_in_agree(
        kani::any(),
        kani::any(),
        kani::any(),
        any_odd(),
        kani::any(),
        kani::any(),
        any_line(),
        kani::any(),
        kani::any()
    ));
}

/// The ghosts of the X the scan's reads latched over the tail beside an
/// OAM DMA (`relation::ghosts_tail_agree`): alike on all 40 sprites from
/// window 39, they stay so to the scan's end.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes mapping-dma-step-at-a
// @assumes dma-runs-is-netlist-run
// @discharges scan-ghosts-tail-dma-agree
#[kani::proof]
#[kani::unwind(41)]
fn netlist_scan_ghosts_tail_dma() {
    let (net, ceres, line) = (any_net_side(), any_ceres_side(), any_line());
    assert!(super::relation::ghosts_tail_agree(
        net,
        &ceres,
        any_odd(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        line,
        kani::any(),
        kani::any()
    ));
}

/// The scan's end beside an OAM DMA (`relation::tail_dma_agrees`): from a
/// pair related at window 39 as `relation::related_dma` has it, the DMA's
/// run changing at the tail's A edge only, the netlist's scan stops, and its
/// slots hold ceres's first ten sprites.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @assumes dma-runs-is-netlist-run
// @discharges scan-tail-dma-agrees
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_tail_dma() {
    let (net, ceres, line) = (any_net_side(), any_ceres_side(), any_line());
    let (lo, hi): (bool, bool) = (kani::any(), kani::any());
    let related = super::relation::related_dma(&net, &ceres, line, 39, lo);
    kani::cover!(related & lo, "a related pair, the DMA running");
    kani::cover!(related & !lo & hi, "the DMA starts in the tail");
    assert!(super::relation::tail_dma_agrees(net, &ceres, line, lo, hi));
}

use super::relation::{ended_agrees, lead_in_outputs, scan_ended, tail_outputs, window_outputs};

/// The lead-in's outputs to render (`relation::lead_in_outputs`).
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @discharges scan-outputs
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_lead_in_outputs() {
    assert!(lead_in_outputs(
        kani::any(),
        kani::any(),
        any_odd(),
        any_line(),
        kani::any()
    ));
}

/// A window's outputs to render (`relation::window_outputs`).
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @discharges scan-outputs
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_window_outputs() {
    assert!(window_outputs(
        any_net_side(),
        &any_ceres_side(),
        any_line(),
        kani::any(),
        kani::any()
    ));
}

/// The tail's outputs to render (`relation::tail_outputs`).
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @discharges scan-outputs
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_tail_outputs() {
    assert!(tail_outputs(any_net_side(), &any_ceres_side(), any_line()));
}

/// The scan through mode 3, HBlank and VBlank (`relation::ended_agrees`):
/// ended, it stays ended, and gives render nothing.
// @assumes transcription-scan
// @assumes mapping-half-dot
// @discharges scan-outputs
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_ended() {
    let scan = any_net_side().scan;
    let h: i32 = kani::any();
    let line = any_line();
    kani::cover!(scan_ended(&scan) & (h == 903), "the line's last edge");
    kani::cover!(
        scan_ended(&scan) & (h == -7) & (line.ly == 144),
        "VBlank's first line's first edge"
    );
    assert!(ended_agrees(scan, h, line, kani::any()));
}

/// The scan's flip-flops edge by edge (`relation::flags_agrees`): from
/// `relation::flags_at` at `h`, at `h + 1`, with the outputs to render
/// `relation::outputs_at` has.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes mapping-half-dot
// @discharges scan-outputs
#[kani::proof]
#[kani::unwind(11)]
fn netlist_scan_flags() {
    let net = any_net_side();
    let h: i32 = kani::any();
    kani::cover!(
        super::relation::flags_at(&net.scan, h) & (h == -6),
        "the line starts"
    );
    kani::cover!(
        super::relation::flags_at(&net.scan, h) & (h == 153),
        "the stop next"
    );
    assert!(super::relation::flags_agrees(
        net,
        h,
        any_line(),
        kani::any()
    ));
}

use super::relation::{store_agrees, store_starts};

/// OAM's latches, any (the even's at the line's end, or the odd's).
fn any_odd() -> NetOamLatches {
    NetOamLatches {
        first: kani::any(),
        second: kani::any(),
    }
}

/// The store at the scan's start (`relation::store_starts`): from the line's
/// end, its slots empty, whatever X they and OAM's odd latches hold.
// @assumes transcription-scan
// @discharges store-saves-x
#[kani::proof]
#[kani::unwind(11)]
fn netlist_store_start() {
    assert!(store_starts(
        kani::any(),
        kani::any(),
        any_odd(),
        any_odd(),
        kani::any(),
        kani::any()
    ));
}

/// The store edge by edge beside an OAM DMA (`relation::store_dma_agrees`):
/// from `relation::store_at_dma` at `h` with any ghost of the X the scan's
/// reads latched, the scan's edge and the store's, the DMA running or not,
/// leave it at `h + 1` with the ghost a step on (`relation::ghost_step`).
// @discharges store-dma-agrees
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes transcription-render-edge
// @assumes mapping-half-dot
// @assumes dma-runs-is-netlist-run
#[kani::proof]
#[kani::unwind(11)]
fn netlist_store_edge_dma() {
    let net = any_net_side();
    let h: i32 = kani::any();
    let (before, run): (bool, bool) = (kani::any(), kani::any());
    let flags = super::relation::flags_at(&net.scan, h);
    kani::cover!(flags & before & run & (h == 100), "the scan beside a DMA");
    kani::cover!(flags & !before & run & (h == 100), "the DMA's start");
    assert!(super::relation::store_dma_agrees(
        net,
        any_odd(),
        kani::any(),
        kani::any(),
        kani::any(),
        h,
        any_line(),
        kani::any(),
        kani::any(),
        before,
        run
    ));
}

/// The store edge by edge (`relation::store_agrees`): from `relation::
/// store_at` at `h`, the scan's edge and the store's leave it at `h + 1`,
/// each slot holding the X OAM gave for its sprite.
// @assumes transcription-scan
// @assumes transcription-oam-latches
// @assumes transcription-render-edge
// @assumes mapping-half-dot
// @discharges store-saves-x
#[kani::proof]
#[kani::unwind(11)]
fn netlist_store_edge() {
    let net = any_net_side();
    let h: i32 = kani::any();
    kani::cover!(
        super::relation::flags_at(&net.scan, h) & (h == -1),
        "the first save"
    );
    kani::cover!(
        super::relation::flags_at(&net.scan, h) & (h == 100),
        "the scan"
    );
    assert!(store_agrees(
        net,
        any_odd(),
        kani::any(),
        kani::any(),
        kani::any(),
        h,
        any_line(),
        kani::any()
    ));
}
