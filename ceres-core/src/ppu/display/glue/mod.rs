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
//! - The WY unit's counters (`wy_units`, `wy_check_scheduled`), which it
//!   runs in every unit and the loop never reads: `loop_of` leaves them
//!   out.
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
//! accessed as the state machine's state has them (`oam_locks_at`, which
//! every glue claim so proves kept); its other registers and display state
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
    clippy::needless_bitwise_bool,
    reason = "written for Aeneas (Lean), as `background::relation` is: a lazy && is a branch"
)]
#![expect(
    clippy::option_if_let_else,
    clippy::redundant_pattern_matching,
    reason = "Aeneas takes no closures, nor Option's methods"
)]

use {
    super::{
        LINE_LENGTH, LINES, MODE2_LENGTH, Pace, State,
        background::relation::{
            LAST_WX, Mode3Loop, Reads, ceres_dot, ceres_first_dot, length, objects_fit,
        },
        fetcher::Fetcher,
        mode3::Mode3Ppu as _,
        objects::{ObjectSearch, relation::Line},
        window::Window,
    },
    crate::{
        CgbMode, Model,
        interrupts::Interrupts,
        memory::DmaPhase,
        ppu::{LCDC_ON_B, LCDC_WIN_EN_B, Oam, Ppu, oam_bug::NO_ROW},
    },
};

#[cfg(kani)]
mod hooks;
#[cfg(kani)]
mod proofs;

pub(crate) mod scan;

pub(crate) mod hblank;

pub(crate) mod lcd;

pub(crate) mod dma;

pub(crate) mod oam;

pub(crate) mod vblank;

use dma::{DmaSeen, from_vram, put_dma, same_dma, seen_dma};
use scan::{ended_ready, line_of, line_ready};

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
const fn same_cpu_registers(a: CpuRegisters, b: CpuRegisters) -> bool {
    (a.lcdc == b.lcdc)
        & (a.scy == b.scy)
        & (a.scx == b.scx)
        & (a.wy == b.wy)
        & (a.wx == b.wx)
        & (a.bgp == b.bgp)
        & (a.obp0 == b.obp0)
        & (a.obp1 == b.obp1)
}

/// What the PPU's dots keep of it: the line it draws (`on_line`), OAM, its
/// byte `k` (the claims take any `k`, so all of it), which only the CPU and
/// the OAM DMA write, and the registers the CPU writes.
#[derive(Clone, Copy)]
pub(crate) struct Kept {
    pub line: Line,
    pub byte: u8,
    pub registers: CpuRegisters,
}

/// What the PPU holds of `Kept` before a part of its dot.
pub(crate) fn kept_of(dmg: &Ppu, k: u8) -> Kept {
    Kept {
        line: line_of(dmg),
        byte: oam_byte(dmg, k),
        registers: cpu_registers_of(dmg),
    }
}

/// The PPU holds `kept`.
pub(crate) fn keeps(dmg: &Ppu, kept: Kept, k: u8) -> bool {
    on_line(dmg, kept.line)
        & (oam_byte(dmg, k) == kept.byte)
        & same_cpu_registers(cpu_registers_of(dmg), kept.registers)
}

/// OAM's latches, ceres's: the Y and X the scan compares.
pub(crate) fn latches_of(dmg: &Ppu) -> (u8, u8) {
    (dmg.d.oam_latches.y, dmg.d.oam_latches.x)
}

/// OAM's latches are `was`.
pub(crate) fn latches_are(dmg: &Ppu, was: (u8, u8)) -> bool {
    (dmg.d.oam_latches.y == was.0) & (dmg.d.oam_latches.x == was.1)
}

/// OAM's latches after the state machine's step, from `was`: once the loop
/// has read a sprite's attributes (it sleeps two dots), they hold its tile
/// and attributes; while it waits for the tile or starts the fetch, they
/// may already (`latch_object`); else they are as they were.
#[expect(clippy::manual_range_contains, reason = "Aeneas takes no ranges")]
fn latches_follow(dmg: &Ppu, was: (u8, u8)) -> bool {
    // The tile and attributes the sprite fetch reads of the sprite the loop
    // fetches, if it has one left.
    let count = dmg.pace.objs.count;
    let fetched = if (count >= 1) & (count <= 10) {
        let base = u16::from(dmg.pace.objs.entries[count - 1].index) * Oam::ENTRY_SIZE;
        latches_are(
            dmg,
            (
                dmg.oam_read_fetch(base + Oam::ENTRY_TILE),
                dmg.oam_read_fetch(base + Oam::ENTRY_ATTRIBUTES),
            ),
        )
    } else {
        false
    };
    match dmg.pace.state {
        State::Mode3ObjectAttributes => {
            if dmg.pace.wait == 2 {
                fetched
            } else {
                latches_are(dmg, was)
            }
        }
        State::Mode3ObjectWait | State::Mode3ObjectFetch => latches_are(dmg, was) | fetched,
        _ => latches_are(dmg, was),
    }
}

/// The CPU's OAM locks, read and write, as the DMG's state machine leaves
/// them in a state it sleeps in (`proofs`' table, by state).
const fn oam_locks_of(state: State, index: u8) -> (bool, bool) {
    match state {
        // The read lock from `LineLy`'s step, the write lock from
        // `OamScanStart`'s, up to sprite 37's step, and both from the scan's
        // end, through mode 3 (line 0 after the LCD is turned on: the write
        // lock from `FirstLineOamLock`'s step, both from `FirstLineMode3`'s),
        // to its end (`mode3_done`).
        State::OamScanStart => (true, false),
        State::OamScanNext | State::OamScanObject => (true, index <= 37),
        State::FirstLineMode3 => (false, true),
        State::FirstLinePalettesLock
        | State::FirstLineVramLock
        | State::Mode3PalettesLock
        | State::Mode3Start
        | State::Mode3
        | State::Mode3WindowDelay
        | State::Mode3ObjectWait
        | State::Mode3ObjectFetch
        | State::Mode3ObjectAttributes
        | State::Mode3ObjectLow
        | State::Mode3ObjectHigh
        | State::Mode3Pixel => (true, true),
        _ => (false, false),
    }
}

/// The CPU's VRAM locks, read and write, as the DMG's state machine leaves
/// them in a state it sleeps in: the read lock from sprite 37's step of the
/// scan (`OamScanObject`), both from the scan's end through mode 3 (line 0
/// after the LCD is turned on: both from `FirstLineMode3`'s step), off at
/// mode 3's end (`mode3_done`) and with the LCD off.
const fn vram_locks_of(state: State, index: u8) -> (bool, bool) {
    match state {
        State::OamScanNext | State::OamScanObject => (index >= 38, false),
        State::FirstLinePalettesLock
        | State::FirstLineVramLock
        | State::Mode3PalettesLock
        | State::Mode3Start
        | State::Mode3
        | State::Mode3WindowDelay
        | State::Mode3ObjectWait
        | State::Mode3ObjectFetch
        | State::Mode3ObjectAttributes
        | State::Mode3ObjectLow
        | State::Mode3ObjectHigh
        | State::Mode3Pixel => (true, true),
        _ => (false, false),
    }
}

/// The OAM row the DMG's search accessed last, as its state machine leaves
/// it in a state it sleeps in: from the line's start (`line_start`) row 0,
/// the step for each sprite the row of its pair, none after the scan's end
/// nor with the LCD turned off (`lcd_off`). Wide, for any index.
fn oam_row_of(state: State, index: u8) -> u16 {
    match state {
        State::LineOamWriteLock | State::LineLy | State::OamScanStart => 0,
        State::OamScanNext | State::OamScanObject => {
            if index == 0 {
                0
            } else {
                ((u16::from(index) - 1) & !1) * 4 + 8
            }
        }
        _ => u16::from(NO_ROW),
    }
}

/// The DMG's OAM and VRAM locks and the row its search accessed are as its state
/// machine's state and the search's index have them (`oam_locks_of`,
/// `oam_row_of`): where the CPU's OAM writes and reads get through, and the
/// OAM bug's row, which the line takes from the state.
pub(crate) fn oam_locks_at(dmg: &Ppu) -> bool {
    let cpu = &dmg.d.cpu;
    let objs = &dmg.pace.objs;
    let (read, write) = oam_locks_of(dmg.pace.state, objs.index);
    let (vram_read, vram_write) = vram_locks_of(dmg.pace.state, objs.index);
    (cpu.oam_read_blocked == read)
        & (cpu.oam_write_blocked == write)
        & (cpu.vram_read_blocked == vram_read)
        & (cpu.vram_write_blocked == vram_write)
        & (objs.index <= 40)
        & (u16::from(objs.accessed_oam_row) == oam_row_of(dmg.pace.state, objs.index))
}

/// The longest a DMG line gets by mode 3's end (`dmg-lines-not-cut`): the
/// longest loop restarted seven times, and the two dots more line 0 after the
/// LCD is turned on counts as its loop starts (`lcd::first_cfl`).
pub(crate) const LONGEST_LINE: i32 = length::LONGEST + 7 * length::RESTART + 2;

/// The longest sleep of the loop: an object's fetch as the window starts.
pub(crate) const MOST_SLEPT: i32 = 12;

/// The pace's copy and comparison, field by field: the derived ones go
/// through `Option`'s (the window's saved fetch, the objects' size
/// change), which Aeneas does not translate.
fn copy_pace(p: &Pace) -> Pace {
    let w = &p.window;
    let saved = match w.saved {
        Some((fifo, step, ref fetcher)) => Some((fifo, step, fetcher.clone())),
        None => None,
    };
    Pace {
        bg: p.bg.clone(),
        objs: ObjectSearch {
            count: p.objs.count,
            found: p.objs.found,
            entries: p.objs.entries,
            index: p.objs.index,
            accessed_oam_row: p.objs.accessed_oam_row,
            size_change: p.objs.size_change,
        },
        window: Window { saved, ..*w },
        ..*p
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
        & (a.wy_triggered == b.wy_triggered)
        & (a.being_fetched == b.being_fetched)
        & (a.wy_check_scheduled == b.wy_check_scheduled)
        & (a.line0_wy_countdown == b.line0_wy_countdown)
        & (a.wy_units == b.wy_units)
        & (a.wy_just_checked == b.wy_just_checked)
        & (a.cgb_wx_glitch == b.cgb_wx_glitch)
        & (a.no_pixel_insertion_glitch == b.no_pixel_insertion_glitch)
        & (a.wx_166_interrupt_glitch == b.wx_166_interrupt_glitch)
        & (a.started_after_line == b.started_after_line)
        & (a.wx_166_carry == b.wx_166_carry)
        & (a.wx_just_changed == b.wx_just_changed)
        & (a.enable_pending == b.enable_pending)
        & saved
}

fn same_search(a: &ObjectSearch, b: &ObjectSearch) -> bool {
    let size_change = match a.size_change {
        Some(change) => match b.size_change {
            Some(change_b) => change == change_b,
            None => false,
        },
        None => matches!(b.size_change, None),
    };
    (a.count == b.count)
        & (a.found == b.found)
        & (a.entries == b.entries)
        & (a.index == b.index)
        & (a.accessed_oam_row == b.accessed_oam_row)
        & size_change
}

fn same_pace(a: &Pace, b: &Pace) -> bool {
    (a.state == b.state)
        & (a.wait == b.wait)
        & (a.cfl == b.cfl)
        & (a.bg == b.bg)
        & same_search(&a.objs, &b.objs)
        & (a.fetching_object == b.fetching_object)
        & (a.object_fetch_aborted == b.object_fetch_aborted)
        & (a.object_just_decided == b.object_just_decided)
        & same_window(&a.window, &b.window)
}

/// The loop the PPU holds: its pace without the WY unit's counters, the
/// fetcher, and the registers the loop's hooks give.
pub(crate) fn loop_of(dmg: &Ppu) -> Mode3Loop {
    let mut pace = copy_pace(&dmg.pace);
    pace.window.wy_units = 0;
    pace.window.wy_check_scheduled = false;
    pace.window.line0_wy_countdown = 0;
    Mode3Loop {
        pace,
        fetcher: dmg.d.fetcher.clone(),
        mixer_scx: dmg.core.mixer_scx(),
        objects_enabled: dmg.core.objects_enabled(),
        window_enabled: dmg.core.window_enabled(),
        wx: dmg.core.wx(),
    }
}

fn same(a: &Mode3Loop, b: &Mode3Loop) -> bool {
    same_pace(&a.pace, &b.pace)
        & (a.fetcher == b.fetcher)
        & (a.mixer_scx == b.mixer_scx)
        & (a.objects_enabled == b.objects_enabled)
        & (a.window_enabled == b.window_enabled)
        & (a.wx == b.wx)
}

/// What the WY unit and `mode3_done` read of the PPU outside `loop_of`.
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
pub(crate) const fn first_dot(dmg: &Ppu) -> bool {
    let w = &dmg.pace.window;
    starts_loop(dmg.pace.state)
        & (dmg.pace.wait == 1)
        & (dmg.pace.bg.position == super::pos(-16))
        & !dmg.pace.bg.insert_blank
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
    let w = &pace.window;
    (dmg.model == Model::DmgB)
        & matches!(dmg.cgb_mode, CgbMode::Dmg)
        & !dmg.double_speed
        & (dmg.lcdc & 0x80 != 0)
        & (dmg.d.current_line < LINES)
        & dmg.d.timing.sound()
        // Set on line 153 alone, and cleared in the unit after.
        & !dmg.d.line153_compare_pending
        & !pace.object_fetch_aborted
        & !w.started_after_line
        & !w.wx_166_interrupt_glitch
        & !w.enable_pending
        & !w.wy_just_checked
        & !w.wx_just_changed
        & !w.cgb_wx_glitch
        & (pace.cfl >= MODE2_LENGTH)
        & (w.wy_units <= 7)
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
        & pace.bg.fifo.sound()
        & objects_fit(&loop_of(dmg))
        & oam_locks_at(dmg)
}

/// An object's fetch is of an object left (`relation::objects_ok` has it
/// the nearest).
pub(crate) const fn object_ready(pace: &Pace) -> bool {
    let fetching = matches!(
        pace.state,
        State::Mode3ObjectWait
            | State::Mode3ObjectFetch
            | State::Mode3ObjectAttributes
            | State::Mode3ObjectLow
            | State::Mode3ObjectHigh
    );
    !fetching | (pace.objs.count >= 1)
}

/// A dot's start: the loop between two of its dots, an object's fetch of
/// one left, or at its first.
fn at_dot(dmg: &Ppu) -> bool {
    let in_loop = in_loop(&dmg.pace) & object_ready(&dmg.pace);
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
    k: u8,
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
    let matched = dmg.pace.window.wy_triggered != before.pace.window.wy_triggered;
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
    if l.pace.bg.end_line() {
        l.fetcher.data[1] = l.fetcher.data[0];
    }
    if line == LINES - 1 {
        l.pace.window.line = Window::NO_LINE;
    }
    l.pace.window.line_done(false, l.wx);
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
    mut ints: Interrupts,
    k: u8,
    dma: DmaSeen,
) -> (bool, Ppu) {
    if from_vram(dma) {
        return (true, dmg);
    }
    let was = kept_of(&dmg, k);
    let latched = latches_of(&dmg);
    let l = loop_of(&dmg);
    let before = dmg.d.fetcher.clone();
    let regs = registers(&dmg);
    let cfl = dmg.pace.cfl;
    let first = starts_loop(dmg.pace.state);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    dmg.step_state_machine(&mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    let follow = latches_follow(&dmg, latched);
    put_dma(&mut dmg, held);
    let l = loop_dot(l, first, reads_of(&before, &dmg.d.fetcher), regs.line);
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
        & after_step(&dmg.pace)
        & object_ready(&dmg.pace)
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
    k: u8,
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
    let matched = dmg.pace.window.wy_triggered != before.pace.window.wy_triggered;
    let kept =
        same(&before, &loop_of(&dmg)) & same_registers(&registers(&dmg), &regs) & dot_done(&dmg);
    (
        !runs
            & !dmg.d.half_dot
            & (matched | kept)
            & keeps(&dmg, was, k)
            & latches_are(&dmg, latched)
            & left,
        dmg,
    )
}

/// What a dot leaves for the next, but the loop's place in the line (its
/// sleep, which mode 3's relation keeps between two dots, and the line's
/// length, which the netlist's counter bounds): the PPU in the line
/// (`in_frame`), an object's fetch of one left, the dot done.
pub(crate) fn dot_done(dmg: &Ppu) -> bool {
    let drawn = matches!(dmg.pace.state, State::HBlankStart);
    in_frame(dmg)
        & object_ready(&dmg.pace)
        & !dmg.d.half_dot
        & clock_at(dmg, false)
        & (!drawn | ended_ready(dmg))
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
    k: u8,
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
    mut ints: Interrupts,
    k: u8,
    dma: DmaSeen,
) -> (bool, Ppu) {
    let was = kept_of(&dmg, k);
    let latched = latches_of(&dmg);
    let clock = line_clock(&dmg);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    dmg.step_state_machine(&mut ints);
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
    k: u8,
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
            & keeps(&dmg, was, k)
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
