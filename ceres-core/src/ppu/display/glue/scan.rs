//! The PPU's dot in the OAM scan against the scan's model
//! (`objects::relation`'s `CeresSide`, a dot of which is lean/'s
//! `Ceres/Bisim/ScanDots.lean`'s `cerScan`): what joins the scan's proofs,
//! which run the model alone, to the PPU, as `glue`'s claims join mode 3's.
//!
//! The model counts the line's half dots (`h`, 912 a line, negative before
//! the line's start) and reads sprite `i` at the dot from `4i - 3`
//! (`mapping-scan-reads`). The PPU's search (`OamScanObject`) reads it
//! there and sleeps two dots (`OamScanNext`): at a dot from `h`, `h` odd,
//! the PPU is at `OamScanObject`, its sleep ending in this dot if the model
//! reads in it (`h` 1 mod 4, sprite `(h + 3) / 4`) or in the next
//! (sprite `(h + 5) / 4`), the LCD timing's clock a half dot behind `h`
//! (`timing_at`: the model's half dot is the clock's in the dot's first
//! unit, where the search reads). The PPU holds of the model its latches'
//! Y, the sprites read, and the first ten on the line: the model in OAM's
//! order, the PPU sorted as mode 3 takes them, which is the model's
//! inserted in order (`ObjectSearch::consider`) (`scan_pace`). Their X is
//! the one each read latched, a ghost the claims keep beside the PPU
//! (`ghost_at`, `ghost_dot`): OAM's, but where an OAM DMA hides OAM from
//! the search and its latches keep the last read's, as the netlist's store
//! has it (`objects::relation::store_at_dma`).
//!
//! The dot is three parts, as `run_display` runs them and as the mode 3
//! glue's: the first unit up to the state machine (`scan_start_agrees`),
//! the state machine's step, which is the model's read with the Y the PPU
//! reads (`scan_machine_agrees`), and the rest (`scan_rest_agrees`). Each
//! holds only where it leaves what the next part starts from, and the dot
//! leaves the PPU where the next dot starts from, the model's dot taken
//! (`scan_at`), from the first read to the last but one. The scan's end,
//! its last read and the tail's dots (`tail_agrees`, a dot each: the
//! state machine there sleeps or ends the scan), leads to mode 3's start as
//! mode 3's glue takes it (`mode3_start_at`), what the line holds ready
//! for it kept through the scan (`line_ready`). The scan's start is not
//! taken yet.
//!
//! The PPU is a DMG's in the scan (`scan_frame`): a DMG-B in DMG mode at
//! single speed, the LCD on, on a visible line (its clock in the frame,
//! line 153's compare not pending), OAM neither the CPU's nor an HDMA's, the
//! line's length short of the abort's. Each dot runs beside any OAM DMA the
//! PPU sees (`dma`), its read hidden where the search's is
//! (`Ppu::dma_hides_object_search`); the DMA's writes keep the glue, which
//! reads no byte of OAM.
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the claims (Charon takes them)"
    )
)]
#![expect(
    clippy::manual_range_contains,
    clippy::modulo_arithmetic,
    clippy::cast_lossless,
    reason = "Aeneas takes no ranges' `contains`, `rem_euclid` nor `i32::from(u8)`; the half dot's sum is positive"
)]

use {
    super::super::{
        LINE_LENGTH, LINES, MODE2_LENGTH, State,
        background::relation::{
            LAST_WX, Mode3Loop, before_start, ids_at_rest, length, loop_ready_to_start,
            rest::pipe_at, start_before_at, start_fits,
        },
        glue::dma::{DmaSeen, in_oam, put_dma, same_dma, seen_dma},
        glue::hblank::model_start,
        glue::{
            Any, after_dot, dot_done, first_dot, keeps, kept_of, mode3_of, oam_byte, oam_locks_at,
        },
        objects::ObjectSearch,
        objects::relation::{
            CeresSide, Line, NetSide, ceres_read_dma, slots_are, store_at, store_at_dma, x_of,
        },
        pos,
    },
    crate::{
        CgbMode, Model,
        interrupts::Interrupts,
        memory::DmaPhase,
        ppu::{LCDC_OBJ_SIZE_B, LCDC_WIN_EN_B, Oam, Ppu, Vram},
    },
    ceres_netlist::{oam::NetOamLatches, render_edge::NetPipeline},
};

/// The objects a line holds.
const MAX_OBJECTS: usize = 10;

/// The line the model scans: LY and LCDC's object size.
pub(crate) fn line_of(dmg: &Ppu) -> Line {
    Line {
        ly: dmg.d.current_line,
        tall: dmg.lcdc & LCDC_OBJ_SIZE_B != 0,
    }
}

/// The LCD timing's clock at a dot's start from the model's half dot `h`
/// (from the line before's last dots): a half dot behind it, for the model's
/// half dot is the clock's in the dot's first unit, after the LCD timing's
/// own, where the search reads (and where `LineEnd`'s step resyncs it).
pub(crate) fn timing_at(dmg: &Ppu, h: i32) -> bool {
    if (h < -8) | (h > 163) {
        return false;
    }
    // A scanned line's clock is its length's (`clock_lead`).
    dmg.d.line_clock_valid
        & (dmg.d.timing.position().half_dot == (h - 1 + 2 * LINE_LENGTH) % (2 * LINE_LENGTH))
}

/// What the line holds ready for mode 3 through the scan, which leaves it
/// alone (`first_dot`, `in_frame`): what `mode3_done` leaves (`ended_ready`),
/// no blank pixel inserted and the window's tile not being fetched (which
/// mode 3's relation holds of a drawn line, `rest::drawn_agrees`).
pub(crate) fn line_ready(dmg: &Ppu) -> bool {
    let run = &mode3_of(dmg).run;
    ended_ready(dmg) & !run.bg.insert_blank & !run.window.being_fetched
}

/// What `mode3_done` leaves of it as it ends the line: the background at
/// the lead-in's start, the window not started and its flags clear, its
/// column within its bits, no object being fetched, the FIFO's shape,
/// and the window enabled only up to WX 165.
pub(crate) fn ended_ready(dmg: &Ppu) -> bool {
    let run = &mode3_of(dmg).run;
    let w = &run.window;
    (run.bg.position == pos(-16))
        // WX 166 would carry WY's match into the next line (`in_frame`).
        & (dmg.wx != 166)
        & !w.wx_triggered
        & !w.wx_166_carry
        & !w.no_pixel_insertion_glitch
        & !w.started_after_line
        & !w.wx_166_interrupt_glitch
        & !dmg.d.mode3_writes.window_enable_pending
        & !w.wy_just_checked
        & !dmg.d.mode3_writes.wx_just_changed
        & !w.cgb_wx_glitch
        & !run.object_fetch_aborted
        & !run.fetching_object
        & !run.object_just_decided
        & !run.objects_turned_on
        & (w.tile_x <= 0x1F)
        & ((dmg.lcdc & LCDC_WIN_EN_B == 0) | (dmg.wx <= LAST_WX))
        & run.bg.fifo.sound()
}

/// A DMG's PPU in the scan, but for the scan's own state: a visible line's,
/// in the frame the glue takes (`frame_ok`).
pub(crate) fn scan_frame(dmg: &Ppu) -> bool {
    frame_ok(dmg) & (dmg.d.current_line < LINES)
}

/// A DMG's PPU, the LCD on, at single speed, its LCD timing sound, no DMA
/// nor HDMA, the line held ready for mode 3 (`line_ready`), OAM's locks as
/// the state has them (`oam_locks_at`): the frame the glue takes, on any
/// line (VBlank's too, `vblank`).
pub(crate) fn frame_ok(dmg: &Ppu) -> bool {
    (dmg.model == Model::DmgB)
        & matches!(dmg.cgb_mode, CgbMode::Dmg)
        & !dmg.double_speed
        & (dmg.lcdc & 0x80 != 0)
        & dmg.d.timing.sound()
        & !dmg.d.line153_compare_pending
        & !dmg.d.object_mode3_end
        & (dmg.d.wy_match.phase <= 7)
        & !dmg.d.bus.oam_ppu_blocked
        & matches!(dmg.d.bus.dma_phase, DmaPhase::Idle)
        & !dmg.d.bus.dma_runs
        & !dmg.d.bus.hdma_in_progress
        & line_ready(dmg)
        & oam_locks_at(dmg)
}

/// A sprite of the model's list, if there is one, and its index: an
/// `Option` taken apart outside the loop that reads it (Aeneas does not
/// take it apart inside).
const fn unpack(sprite: Option<u8>) -> (bool, u8) {
    match sprite {
        Some(index) => (true, index),
        None => (false, 0),
    }
}

/// The PPU's list holds the model's sprites as the search inserts them:
/// the model's, in OAM's order and read already, each in the list, as many;
/// the list sorted as `ObjectSearch::insert` keeps it (X, then OAM index,
/// descending). With the indices distinct and the order total, that is the
/// list the model's sprites make, inserted in order. Each entry's X is the
/// one its read latched, OAM's but beside an OAM DMA (`ghost_at`).
const fn entries_match(objs: &ObjectSearch, model: &CeresSide) -> bool {
    let mut ok = (model.found <= MAX_OBJECTS) & (objs.count == model.found);
    let mut last: i32 = -1;
    let mut k = 0;
    while k < MAX_OBJECTS {
        if k < model.found {
            let (present, index) = unpack(model.first[k]);
            ok &= present & (index < Oam::OBJECTS) & (index as i32 > last);
            last = index as i32;
            let mut held = false;
            let mut j = 0;
            while j < MAX_OBJECTS {
                if j < objs.count {
                    held |= objs.entries[j].index == index;
                }
                j += 1;
            }
            ok &= held;
        }
        k += 1;
    }
    // Each read before the search's next.
    ok &= last < model.read as i32;
    let mut at = 0;
    while at < MAX_OBJECTS {
        if at < objs.count {
            let e = objs.entries[at];
            ok &= e.index < Oam::OBJECTS;
            if (at + 1 < MAX_OBJECTS) && (at + 1 < objs.count) {
                let next = objs.entries[at + 1];
                ok &= (e.x > next.x) | (e.x == next.x) & (e.index > next.index);
            }
        }
        at += 1;
    }
    ok
}

/// The sprite read before sprite `read` (`0` to `40`): the line before's
/// last, 39, before the first.
const fn read_before(read: u8) -> u8 {
    if read == 0 { 39 } else { read - 1 }
}

/// The ghost `gx` of the X each read of the search latched (as the
/// netlist's store has one, `objects::relation::store_at_dma`): each
/// entry's X its sprite's in it, and the latches' X the last read's (before
/// the line's first read, what they held from the line before).
pub(crate) fn ghost_at(dmg: &Ppu, c: &CeresSide, gx: &[u8; 40]) -> bool {
    let objs = &mode3_of(dmg).run.objs;
    if (c.read > Oam::OBJECTS) | (objs.count > MAX_OBJECTS) {
        return false;
    }
    (dmg.d.oam_latches.x == gx[read_before(c.read) as usize]) & entries_hold_x(objs, gx)
}

/// Each entry of the PPU's list has its sprite's X in `gx`.
const fn entries_hold_x(objs: &ObjectSearch, gx: &[u8; 40]) -> bool {
    let mut ok = objs.count <= MAX_OBJECTS;
    let mut at = 0;
    while at < MAX_OBJECTS {
        if at < objs.count {
            let e = objs.entries[at];
            ok &= (e.index < Oam::OBJECTS) & (e.x == x_of(gx, e.index));
        }
        at += 1;
    }
    ok
}

/// As mode 3 starts, the netlist's store holds each of ceres's sprites in a
/// slot with its index and X (`latches::ids_held`, which the claim on OAM's
/// latches through mode 3 takes): from the scan's end, where the slots are
/// the model's saves (`slots_are`) with OAM's Xs (`store_at`), and the PPU's
/// list the model's sprites, inserted, with the same Xs. None is fetched.
pub(crate) const fn start_holds_ids(
    l: &Mode3Loop,
    net: &NetPipeline,
    side: &NetSide,
    odd: NetOamLatches,
    model: &CeresSide,
    oam_x: &[u8; 40],
    h: i32,
) -> bool {
    !start_scanned(&l.mode3.run.objs, net, side, odd, model, oam_x, h)
        || ids_at_rest(l, net, &side.slots)
}

/// From the scan's end, the netlist's pipeline as `before_start` has it at
/// `162` and ceres's loop ready to start, the two are where mode 3's first dot
/// takes them (`start_before`) wherever the registers and their latches are
/// alike (`start_fits`): the store holds ceres's objects, as many at each X,
/// the scan alone (`store_at`) or beside an OAM DMA (`store_at_dma`, `run`).
/// It says so at any one X (`start_before_at`): at them all, the solver takes
/// a quarter of an hour.
#[expect(
    clippy::too_many_arguments,
    reason = "a proof's step takes every input of what it checks"
)]
pub(crate) fn start_ready(
    l: &Mode3Loop,
    net: &NetPipeline,
    side: &NetSide,
    odd: NetOamLatches,
    model: &CeresSide,
    oam_x: &[u8; 40],
    run: bool,
    x: u8,
) -> bool {
    !(found_scanned(&l.mode3.run.objs, side, model, oam_x)
        && (store_at(side, odd, &net.xs, oam_x, START_EDGE)
            || store_at_dma(side, odd, &net.xs, oam_x, START_EDGE, run))
        && loop_ready_to_start(l)
        && pipe_at(net, START_EDGE)
        && *net == before_start(net)
        && start_fits(l, net))
        || start_before_at(l, net, x)
}

/// The scan's last edge, a half dot before mode 3's loop starts.
const START_EDGE: i32 = 162;

/// `start_holds_ids`' premise, the scan's end's.
pub(crate) const fn start_scanned(
    objs: &ObjectSearch,
    net: &NetPipeline,
    side: &NetSide,
    odd: NetOamLatches,
    model: &CeresSide,
    oam_x: &[u8; 40],
    h: i32,
) -> bool {
    found_scanned(objs, side, model, oam_x)
        && ((h > -7) && store_at(side, odd, &net.xs, oam_x, h))
        && (net.fetched == 0)
}

/// The objects the scan found: the netlist's slots the model's saves, ceres's
/// list the model's, their Xs `oam_x`'s.
const fn found_scanned(
    objs: &ObjectSearch,
    side: &NetSide,
    model: &CeresSide,
    oam_x: &[u8; 40],
) -> bool {
    slots_are(side, model, model.found) && entries_match(objs, model) && entries_hold_x(objs, oam_x)
}

/// The ghost after the model's dot from `h` (`model_dot`, on the PPU as it
/// reads): where it reads, the sprite's X is what the search's latches
/// take, OAM's as the PPU reads it or, where an OAM DMA hides OAM from the
/// search, the X they hold, the last read's.
pub(crate) fn ghost_dot(dmg: &Ppu, c: &CeresSide, gx: [u8; 40], h: i32) -> [u8; 40] {
    let mut gx = gx;
    if ((h + 4) % 4 == 1) & (h <= 153) & (c.read < Oam::OBJECTS) {
        let x = if dmg.dma_hides_object_search() {
            gx[read_before(c.read) as usize]
        } else {
            search_x(dmg)
        };
        gx[c.read as usize] = x;
    }
    gx
}

/// The X the search reads at its index, as `add_object_from_index` reads
/// it (`model_dot`'s Y's twin).
fn search_x(dmg: &Ppu) -> u8 {
    dmg.oam_read(u16::from(dmg.pace.scan_index) * Oam::ENTRY_SIZE + Oam::ENTRY_X)
}

/// The PPU's search at a dot from the model's half dot `h` (odd), the
/// model at `c`.
pub(crate) fn scan_pace(dmg: &Ppu, c: &CeresSide, h: i32) -> bool {
    if (h < -3) | (h > 153) {
        return false;
    }
    let objs = &mode3_of(dmg).run.objs;
    let reading = h & 3 == 1;
    let (index, wait) = if reading {
        ((h + 3) / 4, 1)
    } else {
        ((h + 5) / 4, 2)
    };
    let no_size_change = match dmg.pace.size_change {
        Some(_) => false,
        None => true,
    };
    matches!(dmg.pace.state, State::OamScanObject)
        & (dmg.pace.cfl >= 0)
        & (dmg.pace.cfl <= MODE2_LENGTH)
        & (dmg.pace.wait == wait)
        & (h & 1 == 1)
        & (dmg.pace.scan_index as i32 == index)
        & (dmg.pace.scan_index == c.read)
        & (objs.count == c.found)
        & (dmg.d.oam_latches.y == c.latches.y)
        & no_size_change
        & entries_match(&mode3_of(dmg).run.objs, c)
}

/// A dot's start in the scan, from the model's half dot `h`.
pub(crate) fn scan_at(dmg: &Ppu, c: &CeresSide, h: i32) -> bool {
    if !scan_frame(dmg) {
        return false;
    }
    scan_pace(dmg, c, h) & timing_at(dmg, h) & !dmg.d.half_dot
}

/// At a read dot of the scan (`h` 1 mod 4), ceres's model reads OAM's Y of
/// sprite `(h + 3) / 4`, the search's index, as OAM held it at the dot's
/// start, and its X with it: where `model_dot` reads the PPU, after the
/// dot's first unit (at `153`, the scan's last read, before it, as Lean's
/// `cerModel` takes it), those are the bytes its read takes, on the line it
/// drew, the model's next read that sprite. Beside an OAM DMA (`dma`)
/// that hides OAM from the search, it takes none; one that has written a
/// byte but does not hide it is left out (the search reads the DMA's row
/// then, `PpuCore::oam_read`).
#[expect(
    clippy::cast_possible_truncation,
    clippy::cast_sign_loss,
    reason = "from -3 to 153 (`scan_at`), `(h + 3) / 4` is 0 to 39"
)]
pub(crate) fn model_reads_oam(
    dmg: Ppu,
    c: &CeresSide,
    h: i32,
    mut ints: Interrupts,
    dma: DmaSeen,
) -> bool {
    if !scan_at(&dmg, c, h) | !in_oam(dma) {
        return true;
    }
    // A read dot, as `model_dot` tells it.
    if (h + 4) % 4 != 1 {
        return true;
    }
    let base = ((h + 3) / 4) as u8 * 4;
    let oam_y = oam_byte(&dmg, base);
    let oam_x = oam_byte(&dmg, base + 1);
    let line = line_of(&dmg);
    let mut p = dmg;
    put_dma(&mut p, dma);
    if h <= 151 {
        _ = p.unit_start(&mut ints);
    }
    let hidden = p.dma_hides_object_search();
    let written = match dma.phase.written() {
        Some(_) => true,
        None => false,
    };
    let entry = u16::from(p.pace.scan_index) * Oam::ENTRY_SIZE;
    let read_y = p.oam_read(entry + Oam::ENTRY_Y);
    let read_x = p.oam_read(entry + Oam::ENTRY_X);
    let after = line_of(&p);
    (hidden | written | (read_y == oam_y) & (read_x == oam_x))
        & (after.ly == line.ly)
        & (after.tall == line.tall)
        & (c.read as i32 == (h + 3) / 4)
}

/// What a dot's first unit starts from: a dot's start, the model reading
/// at most its last sprite but one in it.
pub(crate) fn scan_start_from(dmg: &Ppu, c: &CeresSide, h: i32) -> bool {
    scan_at(dmg, c, h) & (h <= 151)
}

/// The dot's first unit up to the state machine: the state machine runs,
/// from what it takes. Each part of the scan's dot runs beside any OAM DMA
/// the PPU sees (`dma`), which it leaves as it was, and what the PPU saw
/// before is put back, as HBlank's dots have it (`hblank::hblank_agrees`);
/// each keeps the ghost of the X the reads latched (`ghost_at`), the state
/// machine's step a step on (`ghost_dot`).
pub(crate) fn scan_start_agrees(
    mut dmg: Ppu,
    c: &CeresSide,
    h: i32,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
    gx: &[u8; 40],
) -> (bool, Ppu) {
    let was = kept_of(&dmg, k);
    let ghost = ghost_at(&dmg, c, gx);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    let runs = dmg.unit_start(&mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let ok = runs
        & scan_machine_from(&dmg, c, h)
        & keeps(&dmg, was, k)
        & left
        & (!ghost | ghost_at(&dmg, c, gx));
    (ok, dmg)
}

/// What the state machine's step starts from: the dot's first unit run.
pub(crate) fn scan_machine_from(dmg: &Ppu, c: &CeresSide, h: i32) -> bool {
    if (h < -3) | (h > 151) {
        return false;
    }
    if !scan_frame(dmg) {
        return false;
    }
    scan_pace(dmg, c, h) & timing_at(dmg, h + 1) & dmg.d.half_dot
}

/// The state machine's step: the model's read, where it reads, of the Y
/// the PPU reads, leaving the PPU at the model's next dot, but for the
/// rest of this one.
#[expect(
    clippy::too_many_arguments,
    reason = "a proof's step takes every input of what it checks"
)]
pub(crate) fn scan_machine_agrees(
    mut dmg: Ppu,
    vram: &Vram,
    c: CeresSide,
    h: i32,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
    gx: [u8; 40],
) -> (bool, Ppu, CeresSide, [u8; 40]) {
    // A DMA as the DMA's relation has it.
    if !in_oam(dma) {
        return (true, dmg, c, gx);
    }
    let was = kept_of(&dmg, k);
    let ghost = ghost_at(&dmg, &c, &gx);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    let gx = ghost_dot(&dmg, &c, gx, h);
    let c = model_dot(&dmg, c, h);
    dmg.step_state_machine(vram, &mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let ok = scan_rest_from(&dmg, &c, h + 2)
        & keeps(&dmg, was, k)
        & left
        & (!ghost | ghost_at(&dmg, &c, &gx));
    (ok, dmg, c, gx)
}

/// The model's dot from `h`: where it reads (`h` 1 mod 4), its read of
/// the Y the PPU's search reads, the sprite at the search's index, or,
/// where an OAM DMA hides OAM from the search, none.
pub(crate) fn model_dot(dmg: &Ppu, mut c: CeresSide, h: i32) -> CeresSide {
    // A remainder, as `ScanDots.lean`'s `reads` has it (`h` from -3 on).
    if ((h + 4) % 4 == 1) & (h <= 153) {
        let y = dmg.oam_read(u16::from(dmg.pace.scan_index) * Oam::ENTRY_SIZE + Oam::ENTRY_Y);
        ceres_read_dma(&mut c, line_of(dmg), y, dmg.dma_hides_object_search());
    }
    c
}

/// What the dot's rest starts from: the state machine's step run, the PPU
/// at the model's next dot (`h2`).
pub(crate) fn scan_rest_from(dmg: &Ppu, c: &CeresSide, h2: i32) -> bool {
    if (h2 < -3) | (h2 > 153) {
        return false;
    }
    if !scan_frame(dmg) {
        return false;
    }
    scan_pace(dmg, c, h2) & timing_at(dmg, h2 - 1) & dmg.d.half_dot
}

/// The dot's rest (`Ppu::unit_end`, then the second unit): no state
/// machine runs in it, and it leaves the next dot's start.
pub(crate) fn scan_rest_agrees(
    mut dmg: Ppu,
    c: &CeresSide,
    h2: i32,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
    gx: &[u8; 40],
) -> (bool, Ppu) {
    let was = kept_of(&dmg, k);
    let ghost = ghost_at(&dmg, c, gx);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    dmg.unit_end();
    let runs = dmg.unit_start(&mut ints);
    dmg.unit_end();
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let ok = !runs
        & scan_at(&dmg, c, h2)
        & keeps(&dmg, was, after_dot(k))
        & left
        & (!ghost | ghost_at(&dmg, c, gx));
    (ok, dmg)
}

/// The scan's tail, at a dot from `h` (155 to 163): the search ended at
/// sprite 40, its list the model's, the state machine sleeping into
/// `Mode3PalettesLock` (to 159) and `Mode3Start` (to 163), the line as
/// long as each sleep counts it, to mode 3's start (`length::START`).
fn tail_pace(dmg: &Ppu, c: &CeresSide, h: i32) -> bool {
    let pace = &dmg.pace;
    let run = &mode3_of(dmg).run;
    let objs = &run.objs;
    let start = h >= 161;
    let state = if start {
        matches!(pace.state, State::Mode3Start)
    } else {
        matches!(pace.state, State::Mode3PalettesLock)
    };
    let (wait, cfl) = if start {
        ((163 - h) / 2 + 1, length::START)
    } else {
        ((159 - h) / 2 + 1, length::START - 2)
    };
    let no_size_change = match pace.size_change {
        Some(_) => false,
        None => true,
    };
    state
        & (h & 1 == 1)
        & (pace.wait == wait)
        & (pace.cfl == cfl)
        & (pace.scan_index == Oam::OBJECTS)
        & (c.read == Oam::OBJECTS)
        & (objs.found == objs.count)
        & (dmg.d.oam_latches.y == c.latches.y)
        & no_size_change
        & entries_match(&mode3_of(dmg).run.objs, c)
}

/// A dot's start in the scan's tail, from `h` (155 to 163).
pub(crate) fn tail_at(dmg: &Ppu, c: &CeresSide, h: i32) -> bool {
    if (h < 155) | (h > 163) {
        return false;
    }
    if !scan_frame(dmg) {
        return false;
    }
    tail_pace(dmg, c, h) & timing_at(dmg, h) & !dmg.d.half_dot
}

/// Mode 3's start, the scan done (`h` 163): the tail's, and what the line
/// takes into mode 3 (`dot_done`, `first_dot`, the line's length at
/// mode 3's start).
pub(crate) fn mode3_start_at(dmg: &Ppu, c: &CeresSide) -> bool {
    if !tail_at(dmg, c, 163) {
        return false;
    }
    dot_done(dmg) & first_dot(dmg) & (dmg.pace.cfl == length::START)
}

/// What a dot of the scan's end starts from: its last read (`h` 153) or a
/// dot of the tail before mode 3's start.
pub(crate) fn tail_from(dmg: &Ppu, c: &CeresSide, h: i32) -> bool {
    if h == 153 {
        scan_at(dmg, c, h)
    } else {
        (h <= 161) && tail_at(dmg, c, h)
    }
}

/// A dot of the scan's end, the PPU's two units (`run_display`), the
/// model's dot beside it (its last read, at 153): it leaves the tail's
/// next dot, or, from 161, mode 3's start. It runs beside any OAM DMA, the
/// ghost of the X the reads latched kept, as the scan's dots have them
/// (`scan_start_agrees`).
#[expect(
    clippy::too_many_arguments,
    reason = "a proof's step takes every input of what it checks"
)]
pub(crate) fn tail_agrees(
    mut dmg: Ppu,
    vram: &Vram,
    c: CeresSide,
    h: i32,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
    gx: [u8; 40],
) -> (bool, Ppu, CeresSide, [u8; 40]) {
    // A DMA as the DMA's relation has it.
    if !in_oam(dma) {
        return (true, dmg, c, gx);
    }
    let was = kept_of(&dmg, k);
    let ghost = ghost_at(&dmg, &c, &gx);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    let gx = ghost_dot(&dmg, &c, gx, h);
    let c = model_dot(&dmg, c, h);
    dmg.run_display(vram, &mut ints);
    dmg.run_display(vram, &mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let ok = if h == 161 {
        mode3_start_at(&dmg, &c)
    } else {
        tail_at(&dmg, &c, h + 2)
    };
    let kept = keeps(&dmg, was, after_dot(k)) & left & (!ghost | ghost_at(&dmg, &c, &gx));
    (ok & kept, dmg, c, gx)
}

/// The ghost at the scan's first dot (`-3`, from HBlank's glue with the
/// model at its start, `hblank::model_start`): no sprite read and none on
/// the list, the latches' X is the ghost's, all of it theirs.
pub(crate) fn ghost_starts(dmg: &Ppu) -> bool {
    let c = model_start(dmg);
    !scan_at(dmg, &c, -3) | ghost_at(dmg, &c, &[dmg.d.oam_latches.x; 40])
}
