//! The PPU's dot in mode 3 against the loop's (`background::relation`,
//! `Mode3Loop`): what joins the mode 3 proofs, which run the loop alone, to
//! the PPU, as claims on any DMG's PPU that Aeneas translates (lean/'s
//! `Ceres/Bisim/Glue.lean`) and Kani checks (`proofs`).
//!
//! The loop is the PPU's own (`mode3::mode3`), on its pace: what the PPU
//! holds of it (`loop_of`) is the pace, the fetcher and the registers the
//! loop's hooks give. A dot of the PPU is two units (`Ppu::run_display`,
//! half a dot each): each runs the LCD timing, the CGB-C's unit, the abort
//! and the countdowns (`unit_start`), the state machine in the dot's first
//! unit only, then the CGB-C's unit's end and the WY unit (`unit_end`).
//! From a DMG's PPU in the loop, between two of its dots (`in_line`), a
//! dot of the PPU leaves what `loop_of` takes as the loop's dot
//! (`ceres_dot`) does, its reads the PPU's: the fetcher after the dot for
//! its tile read, and for the object's push the fetcher before with the
//! push's `sel_glitch_data` (the push writes that alone, as the dot's first
//! step; a read after it ends the dot). The claims take the dot in three
//! parts, which `run_display` runs one after the other, each from what the
//! one before leaves (its `_from`), with the registers they read: the first
//! unit up to the state machine (`unit_start_agrees`), the state machine's
//! step against the loop's dot (`machine_agrees`), and the rest of the dot
//! (`unit_rest_agrees`). Each gives whether it holds and the PPU after; the
//! first two hold only where they leave what the next part starts from, so
//! the three put together are the dot (lean/'s `Ceres/Bisim/GlueDot.lean`).
//! The dot's rest holds only where it leaves the PPU as the next dot takes
//! it, but for the loop's place in the line (`dot_done`): mode 3's relation
//! holds that (`Ceres/Bisim/GlueNext.lean`). Once the loop has drawn the
//! line, the dot (`HBlankStart`'s) is claimed only to run (`drawn_*`):
//! HBlank's relation takes nothing more of ceres's dot. Each takes any
//! interrupts: the PPU only requests them. The dot differs from the loop's
//! in:
//!
//! - A WY match in the dot (the scheduled check after a write to WY or
//!   LCDC, or line 0's decided afresh), in either part around the state
//!   machine: the window armed in the line, which the mode 3 proofs leave
//!   out (`window-armed-in-mode3`). Those parts hold where WY matched
//!   (`wy_triggered` changed), whatever they leave.
//! - The line's last dot: once the loop has drawn the line, the PPU also
//!   ends it (`Ppu::mode3_done`): the background back at the lead-in, the
//!   window's line done (`line_done`), and the fetcher's last byte kept if
//!   its fetch was cut off in the high byte. The state machine's step
//!   takes that too, for HBlank's relation.
//!
//! The first dot (`Mode3Start`) is mode 3's start, then the loop
//! (`ceres_first_dot`), from states where the window flags `Ppu::mode3_start`
//! resets are reset already, as the line between lines has to hold them:
//! WX 166's carry to the next line (which `rest`'s window at rest holds),
//! the pixel insertion's suppression by a write to LCDC as the window's
//! tile is fetched, and the window started after the line. It also takes
//! what the start's relation holds of ceres (`relation::start_before`):
//! the position at the lead-in's start, no blank pixel inserted, and the
//! window off or armed, not started (`first_dot`).
//!
//! The PPU is any DMG's (`in_line`): a DMG-B in DMG mode at single speed,
//! the LCD on, on a visible line, the line short of the abort's length
//! (`dmg-lines-not-cut`), the objects and the FIFO in the shapes the loop
//! takes (`relation::shaped`), the flags the mode 3 relation holds clear,
//! WX not 166 (it would carry WY's match into the next line), OAM neither
//! the CPU's nor an OAM DMA's or an HDMA's (the scan's model takes none on
//! the line), and the LCD timing's clock where the line's length puts the
//! state machine's next run (`clock_at`, so that HBlank's glue takes the
//! dot that ends mode 3, `hblank`), and OAM's locks and the row the search
//! accessed, which are functions of the state (`locks.rs`): `oam_locks_at`
//! keeps the search's index in range and the speed the latch was set under
//! single, as every glue claim so proves kept; its other registers and display state
//! any. Its memories, VRAM, OAM and the palettes, are any too
//! (`glue-memories-through-hooks`); Kani's state machine's step has mode
//! 3's hooks stubbed, each stub checked against its hook (`hooks`,
//! `glue-stubs-cover-hooks`).
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the claims (Charon takes them)"
    )
)]
#![expect(
    clippy::option_if_let_else,
    clippy::redundant_pattern_matching,
    reason = "Aeneas takes no closures, nor Option's methods"
)]

use {
    super::{
        LINE_LENGTH, LINES, MODE2_LENGTH, Mode3, Mode3Run, Mode3Writes, Pace, State,
        background::relation::{
            LAST_WX, Mode3Loop, Reads, ceres_dot, ceres_first_dot, drawn, land_abort, length,
            loop_ready_to_start, objects_fit,
        },
        bus::ReadOutputs,
        fetcher::Fetcher,
        mode3::{Mode3Ppu as _, latches_aborted_object},
        objects::{ObjectSearch, relation::Line},
        window::Window,
    },
    crate::{
        CgbMode, Model,
        interrupts::Interrupts,
        memory::DmaPhase,
        ppu::{LCDC_OBJ_EN_B, LCDC_ON_B, LCDC_WIN_EN_B, Oam, Ppu, Vram},
    },
};

#[cfg(kani)]
mod hooks;
#[cfg(kani)]
mod proofs;
#[cfg(test)]
pub(super) mod sampled;

pub(crate) mod scan;

pub(crate) mod hblank;

pub(crate) mod lcd;

pub(crate) mod dma;

pub(crate) mod vblank;

pub(crate) mod wy;

use dma::{DmaSeen, from_vram, put_dma, same_dma, seen_dma};
use scan::{ended_ready, line_of, line_ready};
use wy::{Began, dot_on, wy_follows};

/// The PPU draws `line` (its LY and LCDC's object size), as a dot of the
/// scan or of mode 3 leaves it, which the scan's model reads and the next
/// line's scan takes on from.
pub(crate) fn on_line(dmg: &Ppu, line: Line) -> bool {
    let now = line_of(dmg);
    (now.ly == line.ly) & (now.tall == line.tall)
}

/// OAM's byte `k` (of its 160), as the PPU holds it.
pub(crate) fn oam_byte(dmg: &Ppu, k: u8) -> u8 {
    dmg.oam().read(u16::from(k % Oam::SIZE))
}

/// The registers of the PPU the CPU writes and no dot does: LCDC but for
/// bit 7, which turns the LCD on and off, SCY, SCX, WY, WX and the palettes.
#[derive(Clone, Copy)]
pub(crate) struct CpuRegisters {
    pub lcdc: u8,
    pub scy: u8,
    pub scx: u8,
    pub wy: u8,
    pub wx: u8,
    pub bgp: u8,
    pub obp0: u8,
    pub obp1: u8,
}

/// The PPU's registers.
pub(crate) fn cpu_registers_of(dmg: &Ppu) -> CpuRegisters {
    CpuRegisters {
        lcdc: dmg.lcdc & !LCDC_ON_B,
        scy: dmg.scy,
        scx: dmg.scx,
        wy: dmg.wy,
        wx: dmg.wx,
        bgp: dmg.bgp,
        obp0: dmg.obp0,
        obp1: dmg.obp1,
    }
}

/// Two sets of registers alike.
pub(crate) const fn same_cpu_registers(a: CpuRegisters, b: CpuRegisters) -> bool {
    (a.lcdc == b.lcdc)
        & (a.scy == b.scy)
        & (a.scx == b.scx)
        & (a.wy == b.wy)
        & (a.wx == b.wx)
        & (a.bgp == b.bgp)
        & (a.obp0 == b.obp0)
        & (a.obp1 == b.obp1)
}

/// What a claim takes any of: OAM's byte, by its number (of its 160), and how
/// the M-cycle began for WY's match in the frame (`wy::Began`).
#[derive(Clone, Copy)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) struct Any {
    pub byte: u8,
    pub began: Began,
}

/// `k` a dot on: the claims of a whole dot, or of its last part, end there.
pub(crate) const fn after_dot(k: Any) -> Any {
    Any {
        byte: k.byte,
        began: dot_on(k.began),
    }
}

/// What the PPU's dots keep of it: the line it draws (`on_line`), OAM, its
/// byte `k` (the claims take any `k`, so all of it), which only the CPU and
/// the OAM DMA write, the registers the CPU writes, the mixer's SCX, which
/// only a write of SCX sets, and WY's match in the frame where it follows from
/// them (`wy_follows`).
#[derive(Clone, Copy)]
pub(crate) struct Kept {
    pub line: Line,
    pub byte: u8,
    pub registers: CpuRegisters,
    pub wy: bool,
    pub mixer_scx: u8,
}

/// What the PPU holds of `Kept` before a part of its dot.
pub(crate) fn kept_of(dmg: &Ppu, k: Any) -> Kept {
    Kept {
        line: line_of(dmg),
        byte: oam_byte(dmg, k.byte),
        registers: cpu_registers_of(dmg),
        wy: (k.began.run < 8) & wy_follows(dmg, k.began),
        mixer_scx: dmg.core.mixer_scx(),
    }
}

/// The PPU holds `kept`.
pub(crate) fn keeps(dmg: &Ppu, kept: Kept, k: Any) -> bool {
    on_line(dmg, kept.line)
        & (oam_byte(dmg, k.byte) == kept.byte)
        & same_cpu_registers(cpu_registers_of(dmg), kept.registers)
        & (!kept.wy | wy_follows(dmg, k.began))
        & (dmg.core.mixer_scx() == kept.mixer_scx)
}

/// OAM's latches, ceres's: the Y and X the scan compares.
pub(crate) fn latches_of(dmg: &Ppu) -> (u8, u8) {
    (dmg.d.oam_latches.y, dmg.d.oam_latches.x)
}

/// OAM's latches are `was`.
pub(crate) fn latches_are(dmg: &Ppu, was: (u8, u8)) -> bool {
    (dmg.d.oam_latches.y == was.0) & (dmg.d.oam_latches.x == was.1)
}

/// The tile and attributes the sprite fetch reads of the object the loop is
/// at, if it has one left.
#[expect(
    clippy::if_then_some_else_none,
    clippy::manual_range_contains,
    reason = "Aeneas takes no closures nor ranges"
)]
fn object_latches(dmg: &Ppu) -> Option<(u8, u8)> {
    let objs = &loop_of(dmg).mode3.run.objs;
    let count = objs.count;
    if (count >= 1) & (count <= 10) {
        let base = u16::from(objs.entries[count - 1].index) * Oam::ENTRY_SIZE;
        Some((
            dmg.oam_read_fetch(base + Oam::ENTRY_TILE, &ReadOutputs::NONE),
            dmg.oam_read_fetch(base + Oam::ENTRY_ATTRIBUTES, &ReadOutputs::NONE),
        ))
    } else {
        None
    }
}

/// OAM's latches as the state machine's step takes them: ceres's, but in the
/// dot of an abort whose sprite they take first (`latches_aborted_object`).
fn latches_before_step(dmg: &Ppu) -> (u8, u8) {
    let l = loop_of(dmg);
    if latches_aborted_object(&l.mode3.run, l.sleep().state) {
        match object_latches(dmg) {
            Some(object) => object,
            None => latches_of(dmg),
        }
    } else {
        latches_of(dmg)
    }
}

/// OAM's latches after the state machine's step, from `was`: once the loop
/// has read a sprite's attributes (it sleeps two dots), they hold its tile
/// and attributes; else they are as they were.
fn latches_follow(dmg: &Ppu, was: (u8, u8)) -> bool {
    let sleep = loop_of(dmg).sleep();
    let read = matches!(sleep.state, State::Mode3ObjectAttributes);
    if read & (sleep.wait == 2) {
        match object_latches(dmg) {
            Some(object) => latches_are(dmg, object),
            None => false,
        }
    } else {
        latches_are(dmg, was)
    }
}

/// What the glue's frames take of the CPU's locks and the search's OAM
/// row, which are functions of the state (`locks.rs`): a DMG's, the
/// search's index in range, and the speed they were set under single.
pub(crate) fn oam_locks_at(dmg: &Ppu) -> bool {
    (dmg.model == Model::DmgB) & (dmg.pace.scan_index <= 40) & !dmg.d.locks_double_speed
}

/// The longest a DMG line gets by mode 3's end (`dmg-lines-not-cut`): the
/// longest loop restarted seven times, and the two dots more line 0 after the
/// LCD is turned on counts as its loop starts (`lcd::first_cfl`).
pub(crate) const LONGEST_LINE: i32 = length::LONGEST + 7 * length::RESTART + 2;

/// The longest sleep of the loop: an object's fetch as the window starts.
pub(crate) const MOST_SLEPT: i32 = 12;

/// The pace's and mode 3's copy and comparison, field by field: the
/// derived ones go through `Option`'s (the window's saved fetch, the
/// objects' size change), which Aeneas does not translate.
const fn copy_pace(p: &Pace) -> Pace {
    Pace {
        size_change: p.size_change,
        ..*p
    }
}

fn copy_mode3(m: &Mode3) -> Mode3 {
    let r = &m.run;
    let w = &r.window;
    let saved = match w.saved {
        Some((fifo, step, ref fetcher)) => Some((fifo, step, fetcher.clone())),
        None => None,
    };
    Mode3 {
        run: Mode3Run {
            bg: r.bg.clone(),
            objs: ObjectSearch {
                count: r.objs.count,
                found: r.objs.found,
                entries: r.objs.entries,
            },
            window: Window { saved, ..*w },
            ..*r
        },
        fetcher: m.fetcher.clone(),
        resume: m.resume,
        wait: m.wait,
    }
}

fn same_window(a: &Window, b: &Window) -> bool {
    let saved = match a.saved {
        Some((fifo, step, ref fetcher)) => match b.saved {
            Some((fifo_b, step_b, ref fetcher_b)) => {
                (fifo == fifo_b) & (step == step_b) & (*fetcher == *fetcher_b)
            }
            None => false,
        },
        None => matches!(b.saved, None),
    };
    (a.line == b.line)
        & (a.tile_x == b.tile_x)
        & (a.wx_triggered == b.wx_triggered)
        & (a.being_fetched == b.being_fetched)
        & (a.wy_just_checked == b.wy_just_checked)
        & (a.cgb_wx_glitch == b.cgb_wx_glitch)
        & (a.no_pixel_insertion_glitch == b.no_pixel_insertion_glitch)
        & (a.wx_166_interrupt_glitch == b.wx_166_interrupt_glitch)
        & (a.started_after_line == b.started_after_line)
        & (a.wx_166_carry == b.wx_166_carry)
        & saved
}

fn same_search(a: &ObjectSearch, b: &ObjectSearch) -> bool {
    (a.count == b.count) & (a.found == b.found) & (a.entries == b.entries)
}

fn same_pace(a: &Pace, b: &Pace) -> bool {
    let size_change = match a.size_change {
        Some(change) => match b.size_change {
            Some(change_b) => change == change_b,
            None => false,
        },
        None => matches!(b.size_change, None),
    };
    (a.state == b.state)
        & (a.wait == b.wait)
        & (a.cfl == b.cfl)
        & (a.scan_index == b.scan_index)
        & size_change
}

fn same_mode3(a: &Mode3, b: &Mode3) -> bool {
    let fetcher = (a.fetcher == b.fetcher) & (a.resume == b.resume) & (a.wait == b.wait);
    let (a, b) = (&a.run, &b.run);
    (a.bg == b.bg)
        & same_search(&a.objs, &b.objs)
        & (a.fetching_object == b.fetching_object)
        & (a.object_fetch_aborted == b.object_fetch_aborted)
        & (a.object_just_decided == b.object_just_decided)
        & (a.objects_turned_on == b.objects_turned_on)
        & same_window(&a.window, &b.window)
        & fetcher
}

/// Mode 3's state, the CPU's writes since its last run taken (`Mode3Events`):
/// as its next run has it, which takes them first. The claims read mode 3
/// through this, so that they hold with a write pending as without.
pub(crate) fn mode3_of(dmg: &Ppu) -> Mode3 {
    let mut mode3 = copy_mode3(&dmg.mode3);
    mode3.take(dmg.d.mode3_events);
    mode3
}

/// The loop the PPU holds: its pace, mode 3's state, and the registers and
/// WY's match the loop's hooks give.
pub(crate) fn loop_of(dmg: &Ppu) -> Mode3Loop {
    Mode3Loop {
        pace: copy_pace(&dmg.pace),
        mode3: mode3_of(dmg),
        mixer_scx: dmg.core.mixer_scx(),
        objects_enabled: dmg.core.objects_enabled(),
        window_enabled: dmg.core.window_enabled(),
        wx: dmg.core.wx(),
        wy_triggered: dmg.core.wy_triggered(),
        writes: dmg.d.mode3_writes,
    }
}

/// The CPU's writes landing, which no dot changes (`Mode3Writes`).
const fn same_writes(a: Mode3Writes, b: Mode3Writes) -> bool {
    (a.wx_just_changed == b.wx_just_changed)
        & (a.window_enable_pending == b.window_enable_pending)
        & (a.tile_sel_glitch == b.tile_sel_glitch)
}

fn same(a: &Mode3Loop, b: &Mode3Loop) -> bool {
    same_pace(&a.pace, &b.pace)
        & same_mode3(&a.mode3, &b.mode3)
        & (a.mixer_scx == b.mixer_scx)
        & (a.objects_enabled == b.objects_enabled)
        & (a.window_enabled == b.window_enabled)
        & (a.wx == b.wx)
        & (a.wy_triggered == b.wy_triggered)
        & same_writes(a.writes, b.writes)
}

/// What WY's match and `mode3_done` read of the PPU outside `loop_of`.
struct Registers {
    lcdc: u8,
    wy: u8,
    line: u8,
    ly_for_comparison: i32,
}

fn registers(dmg: &Ppu) -> Registers {
    Registers {
        lcdc: dmg.lcdc,
        wy: dmg.wy,
        line: dmg.d.current_line,
        ly_for_comparison: dmg.d.ly_for_comparison,
    }
}

const fn same_registers(a: &Registers, b: &Registers) -> bool {
    (a.lcdc == b.lcdc)
        & (a.wy == b.wy)
        & (a.line == b.line)
        & (a.ly_for_comparison == b.ly_for_comparison)
}

/// The loop's sleeps between two of its dots, but the line's end
/// (`relation::between_dots` without `HBlankStart`).
pub(crate) const fn in_loop(pace: &Pace) -> bool {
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

/// The states whose step starts mode 3's loop (`Ppu::mode3_start`): the
/// scan's last sleep, or, on line 0 after the LCD is turned on, its last
/// lock's, whose resets of the window's WX flags `first_dot` has done.
pub(crate) const fn starts_loop(state: State) -> bool {
    matches!(state, State::Mode3Start | State::FirstLineVramLock)
}

/// The loop's first dot, from the scan's last sleep (or line 0's last
/// lock, `starts_loop`), the window flags `mode3_start` resets reset, and
/// ceres as the start's relation holds it.
pub(crate) fn first_dot(dmg: &Ppu) -> bool {
    let m3 = mode3_of(dmg);
    let w = &m3.run.window;
    starts_loop(dmg.pace.state)
        & (dmg.pace.wait == 1)
        & (m3.run.bg.position == super::pos(-16))
        & !m3.run.bg.insert_blank
        & !w.wx_triggered
        & !w.being_fetched
        & !w.wx_166_carry
        & !w.no_pixel_insertion_glitch
        & !w.started_after_line
}

/// The states the state machine's step from the loop leaves: one of the
/// loop's sleeps, or the line's end, of a dot to `MOST_SLEPT`.
pub(crate) const fn after_step(pace: &Pace) -> bool {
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

/// A DMG's PPU on a line of mode 3, the line no longer than `longest`
/// (`in_frame`, with the line's length).
pub(crate) fn in_line(dmg: &Ppu, longest: i32) -> bool {
    in_frame(dmg) & (dmg.pace.cfl <= longest)
}

/// The loop's flags of an object's fetch: under way up to its last byte's
/// read, just decided as it waits for the tile or starts, and aborted, by a
/// write since the last dot, while it is under way and the loop runs in the
/// next dot, which takes the abort.
const fn fetch_flags_at(l: &Mode3Loop) -> bool {
    let sleep = l.sleep();
    let run = &l.mode3.run;
    let starts = matches!(
        sleep.state,
        State::Mode3ObjectWait | State::Mode3ObjectFetch
    );
    let reads = matches!(
        sleep.state,
        State::Mode3ObjectAttributes | State::Mode3ObjectLow
    );
    (run.fetching_object == (starts | reads))
        & (!run.object_just_decided | starts)
        & (!run.object_fetch_aborted | (starts | reads) & (sleep.wait == 1))
}

/// A DMG's PPU on a line of mode 3, whatever the line's length: a DMG-B
/// in DMG mode at single speed (as `tick_t_cycle` gives the display), the
/// LCD on, on a visible line (its clock in the frame, line 153's compare
/// not pending), the window enabled only up to WX 165 (`LAST_WX`), the
/// flags the mode 3 relation holds clear (`window_agrees`,
/// `related_but_pipeline`, as `background::bisim::any_loop` takes them), and
/// the objects and the FIFO in the shapes the loop takes
/// (`relation::shaped`), and OAM's locks as the state has them
/// (`oam_locks_at`).
pub(crate) fn in_frame(dmg: &Ppu) -> bool {
    let pace = &dmg.pace;
    let run = &mode3_of(dmg).run;
    let w = &run.window;
    (dmg.model == Model::DmgB)
        & matches!(dmg.cgb_mode, CgbMode::Dmg)
        & !dmg.double_speed
        & (dmg.lcdc & 0x80 != 0)
        & (dmg.d.current_line < LINES)
        & dmg.d.timing.sound()
        // Set on line 153 alone, and cleared in the unit after.
        & !dmg.d.line153_compare_pending
        & fetch_flags_at(&loop_of(dmg))
        & !run.objects_turned_on
        & !w.started_after_line
        & !w.wx_166_interrupt_glitch
        & !dmg.d.mode3_writes.window_enable_pending
        & !w.wy_just_checked
        & !dmg.d.mode3_writes.wx_just_changed
        & !w.cgb_wx_glitch
        & (pace.cfl >= MODE2_LENGTH)
        & (dmg.d.wy_match.phase <= 7)
        & (w.tile_x <= 0x1F)
        // The window on only where mode 3's relation takes it: at WX 166
        // its glitch ends mode 3 early (`locks-with-wx-166-glitch`).
        & ((dmg.lcdc & LCDC_WIN_EN_B == 0) | (dmg.wx <= LAST_WX))
        // WX 166 carries WY's match into the next line, which mode 3's
        // start takes reset (`first_dot`): left out, the window on or off
        // (a WY match can come in the scan, `wy_check`).
        & (dmg.wx != 166)
        // Set by a CPU write alone (the window disabled as its tile is
        // fetched), and reset at mode 3's start.
        & !w.no_pixel_insertion_glitch
        // No OAM DMA nor HDMA: the scan's model takes none on the line.
        & !dmg.d.bus.oam_ppu_blocked
        & matches!(dmg.d.bus.dma_phase, DmaPhase::Idle)
        & !dmg.d.bus.dma_runs
        & !dmg.d.bus.hdma_in_progress
        & run.bg.fifo.sound()
        & objects_fit(&loop_of(dmg))
        & oam_locks_at(dmg)
}

/// An object's fetch is of an object left (`relation::objects_ok` has it
/// the nearest).
pub(crate) const fn object_ready(pace: &Pace, run: &Mode3Run) -> bool {
    let fetching = matches!(
        pace.state,
        State::Mode3ObjectWait
            | State::Mode3ObjectFetch
            | State::Mode3ObjectAttributes
            | State::Mode3ObjectLow
            | State::Mode3ObjectHigh
    );
    !fetching | (run.objs.count >= 1)
}

/// The state machine's sleep in mode 3: a dot at a time, the loop counting
/// its own (`Mode3::wait`).
const fn paced(pace: &Pace) -> bool {
    matches!(pace.state, State::Mode3) & (pace.wait == 1)
}

/// `object_ready`, of the loop as its next dot has it.
fn loop_ready(dmg: &Ppu) -> bool {
    let l = loop_of(dmg);
    object_ready(&l.sleep(), &l.mode3.run)
}

/// The loop at rest between two of its dots: the PPU in its `Mode3` for the
/// one dot, the line not drawn (a drawn line rests in the PPU's own
/// `HBlankStart`, `Ppu::mode3_done`, not in mode 3's).
fn rests_in_loop(dmg: &Ppu) -> bool {
    paced(&dmg.pace) & !drawn(&loop_of(dmg).sleep())
}

/// A dot's start: the loop between two of its dots, an object's fetch of
/// one left, or at its first.
fn at_dot(dmg: &Ppu) -> bool {
    let l = loop_of(dmg);
    let sleep = l.sleep();
    let in_loop = paced(&dmg.pace) & in_loop(&sleep) & object_ready(&sleep, &l.mode3.run);
    in_line(dmg, LONGEST_LINE) & (in_loop | first_dot(dmg))
}

/// What a dot's first unit starts from: a dot's start, the dot not begun.
pub(crate) fn unit_start_from(dmg: &Ppu) -> bool {
    at_dot(dmg) & !dmg.d.half_dot & clock_at(dmg, false)
}

/// The dot's first unit up to the state machine (`Ppu::unit_start`): the
/// state machine runs, from what it takes (`machine_from`), and what the
/// loop has of the PPU and the registers are as they were, unless WY
/// matched (line 0's match decided afresh).
///
/// Each of mode 3's claims does so beside any OAM DMA the PPU sees (`dma`),
/// which it leaves as it was: put in for the part, what the PPU saw put
/// back after it (`dma`).
pub(crate) fn unit_start_agrees(
    mut dmg: Ppu,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
) -> (bool, Ppu) {
    let was = kept_of(&dmg, k);
    let latched = latches_of(&dmg);
    let before = loop_of(&dmg);
    let regs = registers(&dmg);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    let runs = dmg.unit_start(&mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let matched = dmg.d.wy_match.triggered != before.wy_triggered;
    let kept = same(&before, &loop_of(&dmg))
        & same_registers(&registers(&dmg), &regs)
        & machine_from(&dmg);
    (
        runs & dmg.d.half_dot
            & (matched | kept)
            & keeps(&dmg, was, k)
            & latches_are(&dmg, latched)
            & left,
        dmg,
    )
}

/// What the state machine's step starts from: the dot's first unit (its
/// first half) run, from a dot's start. That unit takes a sprite's X 167
/// end from the dot before (`object_mode3_end`, set in the step, so free
/// in the loop's invariants between).
pub(crate) fn machine_from(dmg: &Ppu) -> bool {
    at_dot(dmg) & dmg.d.half_dot & clock_at(dmg, false) & !dmg.d.object_mode3_end
}

/// What `Ppu::mode3_done` does to the loop as it ends the line on `line`.
const fn line_done(l: &mut Mode3Loop, line: u8) {
    if l.mode3.run.bg.end_line() {
        l.mode3.fetcher.data[1] = l.mode3.fetcher.data[0];
    }
    if line == LINES - 1 {
        l.mode3.run.window.line = Window::NO_LINE;
    }
    l.mode3.run.window.line_done(false, l.wx, l.wy_triggered);
}

/// The reads the PPU's state machine made in a dot, from the fetcher
/// before and after it. The push is the dot's first step, and writes
/// `sel_glitch_data` alone; a read, which ends the dot, leaves the fetcher
/// the read's. So the fetcher after the push is the one before the dot
/// with the push's byte, which the dot keeps unless it reads (and then the
/// loop takes the read's fetcher whole).
pub(crate) fn reads_of(before: &Fetcher, after: &Fetcher) -> Reads {
    Reads {
        read: after.clone(),
        pushed: Fetcher {
            sel_glitch_data: after.sel_glitch_data,
            ..before.clone()
        },
    }
}

/// The loop's dot (its first, if `first`) on the PPU's reads, and, the
/// line drawn, the end of the line `line` (`line_done`).
pub(crate) fn loop_dot(mut l: Mode3Loop, first: bool, reads: Reads, line: u8) -> Mode3Loop {
    if first {
        ceres_first_dot(&mut l, reads);
    } else {
        ceres_dot(&mut l, reads);
    }
    if matches!(l.pace.state, State::HBlankStart) {
        line_done(&mut l, line);
    }
    l
}

/// The state machine's step (`Ppu::step_state_machine`) in the dot's first
/// unit, against the loop's dot (`loop_dot`): the same, leaving the
/// registers, and a state the dot's rest takes (`unit_rest_from`), the line
/// as many dots longer as it sleeps.
///
/// A DMA from VRAM it leaves out (`dma::from_vram`): the fetches beside it
/// write OAM.
pub(crate) fn machine_agrees(
    mut dmg: Ppu,
    vram: &Vram,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
) -> (bool, Ppu) {
    if from_vram(dma) {
        return (true, dmg);
    }
    let was = kept_of(&dmg, k);
    let l = loop_of(&dmg);
    let before = mode3_of(&dmg).fetcher;
    let regs = registers(&dmg);
    let cfl = dmg.pace.cfl;
    let first = starts_loop(dmg.pace.state);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    let latched = latches_before_step(&dmg);
    dmg.step_state_machine(vram, &mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    let follow = latches_follow(&dmg, latched);
    put_dma(&mut dmg, held);
    let l = loop_dot(l, first, reads_of(&before, &dmg.mode3.fetcher), regs.line);
    let agrees = same(&l, &loop_of(&dmg)) & same_registers(&registers(&dmg), &regs);
    let ok = agrees & unit_rest_from(&dmg) & keeps(&dmg, was, k) & follow & left
        && (dmg.pace.cfl - dmg.pace.wait <= cfl);
    (ok, dmg)
}

/// What the dot's rest starts from: the state machine's step run, the line
/// as many dots longer as it sleeps, an object's fetch of one left, and,
/// the line drawn, what `mode3_done` leaves ready for the next line's mode
/// 3 (`scan::ended_ready`).
pub(crate) fn unit_rest_from(dmg: &Ppu) -> bool {
    let drawn = matches!(dmg.pace.state, State::HBlankStart);
    in_line(dmg, LONGEST_LINE + MOST_SLEPT)
        & (!drawn | ended_ready(dmg))
        & dmg.d.half_dot
        & (drawn | rests_in_loop(dmg))
        & after_step(&loop_of(dmg).sleep())
        & loop_ready(dmg)
        & clock_at(dmg, true)
        && (dmg.pace.cfl - dmg.pace.wait <= LONGEST_LINE)
}

/// The dot's rest after the state machine's step (`Ppu::unit_end`, then
/// the second unit, which runs no state machine): what the loop has of the
/// PPU and the registers are as they were, unless WY matched. Where
/// they are, the PPU is as the next dot takes it but for the loop's place
/// in the line (`dot_done`).
pub(crate) fn unit_rest_agrees(
    mut dmg: Ppu,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
) -> (bool, Ppu) {
    let was = kept_of(&dmg, k);
    let latched = latches_of(&dmg);
    let before = loop_of(&dmg);
    let regs = registers(&dmg);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    dmg.unit_end();
    let runs = dmg.unit_start(&mut ints);
    dmg.unit_end();
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let matched = dmg.d.wy_match.triggered != before.wy_triggered;
    let kept =
        same(&before, &loop_of(&dmg)) & same_registers(&registers(&dmg), &regs) & dot_done(&dmg);
    (
        !runs
            & !dmg.d.half_dot
            & (matched | kept)
            & keeps(&dmg, was, after_dot(k))
            & latches_are(&dmg, latched)
            & left,
        dmg,
    )
}

/// What a dot leaves for the next, but the loop's place in the line (its
/// sleep, which mode 3's relation keeps between two dots, and the line's
/// length, which the netlist's counter bounds): the PPU in the line
/// (`in_frame`), the line drawn, the loop at rest between two dots or at
/// its first, an object's fetch of one left, the dot done.
pub(crate) fn dot_done(dmg: &Ppu) -> bool {
    let drawn = matches!(dmg.pace.state, State::HBlankStart);
    in_frame(dmg)
        & (drawn | rests_in_loop(dmg) | first_dot(dmg))
        & loop_ready(dmg)
        & !dmg.d.half_dot
        & clock_at(dmg, false)
        & (!drawn | ended_ready(dmg))
}

/// A dot that leaves the loop at its first dot, the scan's end's or line 0's,
/// leaves it ready to start (`relation::loop_ready_to_start`).
pub(crate) fn start_loop_ready(dmg: &Ppu) -> bool {
    !(dot_done(dmg) & first_dot(dmg)) | loop_ready_to_start(&loop_of(dmg))
}

/// Ceres's landing of a write that clears LCDC's object bit, as the CPU's bus
/// has it (`cpu_bus::write`'s `DmgLcdc`): `early`, a dot before the rest, or
/// with it. The write's other bits are left as they were, for the line's step
/// takes them once its dots are done.
pub(crate) fn clear_objects(dmg: &mut Ppu, early: bool, ints: &mut Interrupts) {
    dmg.write_lcdc(dmg.lcdc & !LCDC_OBJ_EN_B, ints);
    if early {
        dmg.lcdc_landed_early();
    }
}

/// Between two dots of the loop, an object's fetch under way and the line
/// within its budget, mode 3's start run and a sleep left, `clear_objects` aborts the fetch as the loop has it
/// (`relation::land_abort`), and leaves the PPU as a dot does, OAM (its byte
/// `k`, any) and all else of the line as they were.
pub(crate) fn clear_lands(
    mut dmg: Ppu,
    mut ints: Interrupts,
    restarts: u8,
    k: Any,
    early: bool,
) -> (bool, Ppu) {
    let mut l = loop_of(&dmg);
    if !(dot_done(&dmg) & rests_in_loop(&dmg) & l.mode3.run.fetching_object & l.objects_enabled)
        || !length::within_budget(&l, restarts)
    {
        return (true, dmg);
    }
    let slept = l.sleep();
    // The abort cuts the sleep to a dot, and the length with it.
    if (slept.wait < 1) | (slept.cfl - slept.wait < length::START - 1) {
        return (true, dmg);
    }
    let was = kept_of(&dmg, k);
    let registers = CpuRegisters {
        lcdc: was.registers.lcdc & !LCDC_OBJ_EN_B,
        ..was.registers
    };
    let latched = latches_of(&dmg);
    let dma = seen_dma(&dmg);
    clear_objects(&mut dmg, early, &mut ints);
    land_abort(&mut l, early);
    let sleep = l.sleep();
    let line = same(&l, &loop_of(&dmg))
        & length::within_budget(&l, restarts)
        & (sleep.cfl - sleep.wait == slept.cfl - slept.wait);
    let ok = line
        & dot_done(&dmg)
        & rests_in_loop(&dmg)
        & keeps(&dmg, Kept { registers, ..was }, k)
        & latches_are(&dmg, latched)
        & same_dma(seen_dma(&dmg), dma);
    (ok, dmg)
}

/// A dot's start once the loop has drawn the line: `HBlankStart` runs in
/// it (`Ppu::mode3_done` ended the line in the dot before), the line no
/// longer than mode 3's longest.
pub(crate) fn drawn_from(dmg: &Ppu) -> bool {
    in_line(dmg, LONGEST_LINE)
        & matches!(dmg.pace.state, State::HBlankStart)
        & (dmg.pace.wait == 1)
        & !dmg.d.half_dot
        & clock_at(dmg, false)
        & line_ready(dmg)
}

/// The PPU's dot from there runs, which is all HBlank's relation takes of
/// ceres's dot: in three parts, as `run_display` runs them, as the loop's
/// dot is. The dot's first unit up to the state machine: the state
/// machine runs, from what its step takes (`drawn_machine_from`), the LCD
/// timing's clock a half dot on.
pub(crate) fn drawn_start_agrees(
    mut dmg: Ppu,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
) -> (bool, Ppu) {
    let was = kept_of(&dmg, k);
    let latched = latches_of(&dmg);
    let clock = line_clock(&dmg);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    let runs = dmg.unit_start(&mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let kept = ticked(&dmg, clock + 1) & keeps(&dmg, was, k) & latches_are(&dmg, latched);
    (runs & drawn_machine_from(&dmg) & kept & left, dmg)
}

/// The line's clock (`line_clock`) at `half_dot`, past the line's end the
/// next line's.
#[expect(
    clippy::modulo_arithmetic,
    reason = "Aeneas takes no `rem_euclid`; the clock is 0 to 913"
)]
pub(crate) fn ticked(dmg: &Ppu, half_dot: i32) -> bool {
    line_clock(dmg) == half_dot % (2 * LINE_LENGTH)
}

/// What `HBlankStart`'s step starts from: the dot's first unit run, a
/// sprite's X 167 end taken (`machine_from`).
pub(crate) fn drawn_machine_from(dmg: &Ppu) -> bool {
    in_line(dmg, LONGEST_LINE)
        & matches!(dmg.pace.state, State::HBlankStart)
        & (dmg.pace.wait == 1)
        & dmg.d.half_dot
        & clock_at(dmg, false)
        & !dmg.d.object_mode3_end
        & line_ready(dmg)
}

/// `HBlankStart`'s step: it leaves what the dot's rest starts from, the LCD
/// timing's clock where it was.
pub(crate) fn drawn_machine_agrees(
    mut dmg: Ppu,
    vram: &Vram,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
) -> (bool, Ppu) {
    let was = kept_of(&dmg, k);
    let latched = latches_of(&dmg);
    let clock = line_clock(&dmg);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    dmg.step_state_machine(vram, &mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    (
        drawn_rest_from(&dmg)
            & ticked(&dmg, clock)
            & keeps(&dmg, was, k)
            & latches_are(&dmg, latched)
            & left,
        dmg,
    )
}

/// What the drawn line's dot's rest starts from: `HBlankStart`'s step run,
/// HBlank's next state two dots away, a sprite's X 167 end taken.
pub(crate) fn drawn_rest_from(dmg: &Ppu) -> bool {
    in_line(dmg, LONGEST_LINE + 2)
        & matches!(dmg.pace.state, State::HBlankHdma)
        & (dmg.pace.wait == 2)
        & dmg.d.half_dot
        & clock_at(dmg, true)
        & !dmg.d.object_mode3_end
        & line_ready(dmg)
}

/// The drawn line's dot's rest (`Ppu::unit_end`, then the second unit): no
/// state machine runs in it, and it leaves HBlank's next dot as the HBlank
/// glue takes it (`hblank::hblank_at`), or, on the last visible line, whose
/// HBlank leads into VBlank, as VBlank's does (`vblank::vblank_at`); the LCD
/// timing's clock a half dot on.
pub(crate) fn drawn_rest_agrees(
    mut dmg: Ppu,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
) -> (bool, Ppu) {
    let was = kept_of(&dmg, k);
    let latched = latches_of(&dmg);
    let clock = line_clock(&dmg);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    dmg.unit_end();
    let runs = dmg.unit_start(&mut ints);
    dmg.unit_end();
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let next = if dmg.d.current_line == LINES - 1 {
        vblank::vblank_at(&dmg)
    } else {
        hblank::hblank_at(&dmg)
    };
    (
        !runs
            & next
            & ticked(&dmg, clock + 1)
            & keeps(&dmg, was, after_dot(k))
            & latches_are(&dmg, latched)
            & left,
        dmg,
    )
}

/// How far the LCD timing's clock runs ahead of the line's length: two
/// half dots on line 0 after the LCD is turned on, whose clock starts with
/// the write (`Ppu::timing_lcd_on`) a dot before the line's length counts
/// from, up to its line end's resync (`LineEnd`, `Ppu::timing_line_end`),
/// where the PPU's line clock becomes valid (`line_clock_valid`); none on
/// any other line.
pub(crate) fn clock_lead(dmg: &Ppu) -> i32 {
    if dmg.d.line_clock_valid { 0 } else { 2 }
}

/// The LCD timing's clock as the line's length has it: less its lead on
/// line 0 after the LCD is turned on (`clock_lead`), so that the resync at
/// that line's end (`LineEnd`) steps it as any other dot does.
pub(crate) fn line_clock(dmg: &Ppu) -> i32 {
    dmg.d.timing.position().half_dot - clock_lead(dmg)
}

/// The clock leads only on line 0 (`clock_lead`).
pub(crate) fn lead_fits(dmg: &Ppu) -> bool {
    dmg.d.line_clock_valid | (dmg.d.current_line == 0)
}

/// The LCD timing's clock where the line's length puts it: the state
/// machine runs next at the dot from `2 cfl - 16` (a half dot behind the
/// scan model's half dot, `scan::timing_at`), its sleep `wait` dots to
/// it, counted from this dot before its step and from the next after it
/// (`ran`), and in the dot's second half a half dot on: the line's clock
/// (`line_clock`), the clock but its lead on line 0 after the LCD is
/// turned on.
#[expect(
    clippy::cast_lossless,
    reason = "Aeneas (lean/) takes a bool's `as`, not `From`"
)]
pub(crate) fn clock_at(dmg: &Ppu, ran: bool) -> bool {
    let pace = &dmg.pace;
    if (pace.cfl < 0) | (pace.cfl > LINE_LENGTH) | (pace.wait < 0) | (pace.wait > LINE_LENGTH) {
        return false;
    }
    let slept = if ran { pace.wait } else { pace.wait - 1 };
    let half = dmg.d.half_dot as i32;
    // The lead on the line's side: the clock is any where the harnesses
    // assume this, and taking the lead from it could overflow.
    lead_fits(dmg)
        & (dmg.d.timing.position().half_dot
            == 2 * pace.cfl - 16 - 2 * slept + half + clock_lead(dmg))
}
