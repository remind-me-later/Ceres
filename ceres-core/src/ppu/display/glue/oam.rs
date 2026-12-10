//! The CPU's OAM reads and writes against the line's glue (lean/'s
//! `Ceres/Bisim/OamRead.lean` and `OamWrite.lean`): a write is ceres's own
//! (`Ppu::cpu_write_oam_area`), which Lean takes apart where it gets through
//! (its lock off, `oam_locks_at`) or does nothing; what the glue takes of the
//! PPU where writes get through, it keeps.

#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the claims (Charon takes them)"
    )
)]
#![expect(
    clippy::manual_range_contains,
    reason = "Aeneas takes no ranges' `contains`"
)]

use {
    super::super::super::Ppu,
    super::{
        hblank::hblank_at,
        lcd::{first_at, first_dot_of, off_at},
        line_clock,
        scan::line_of,
        vblank::vblank_at,
    },
};

/// A CPU write to OAM (FE00 to FE9F, no OAM DMA), through or blocked, keeps
/// what the line's glue takes of the PPU where writes get through: HBlank's,
/// VBlank's, the LCD off's and line 0's states (`hblank_at`, `vblank_at`,
/// `off_at`, `first_at`), line 0's dot, the line drawn and the line's clock.
pub(crate) fn write_keeps(dmg: Ppu, addr: u16, val: u8) -> bool {
    if !((addr >= 0xFE00) & (addr < 0xFEA0)) {
        return true;
    }
    let hblank = hblank_at(&dmg);
    let vblank = vblank_at(&dmg);
    let off = off_at(&dmg);
    let first = first_at(&dmg);
    if !(hblank | vblank | off | first) {
        return true;
    }
    let dot = first_dot_of(&dmg);
    let line = line_of(&dmg);
    // The line's clock, which HBlank's and VBlank's states bound (a
    // clock less its lead, of any PPU, could overflow).
    let timed = hblank | vblank;
    let clock = if timed { line_clock(&dmg) } else { 0 };
    let mut p = dmg;
    p.cpu_write_oam_area(addr, val, false);
    let now = line_of(&p);
    let clock_kept = if timed { line_clock(&p) == clock } else { true };
    (hblank_at(&p) == hblank)
        & (vblank_at(&p) == vblank)
        & (off_at(&p) == off)
        & (first_at(&p) == first)
        & (first_dot_of(&p) == dot)
        & (now.ly == line.ly)
        & (now.tall == line.tall)
        & clock_kept
}

/// A CPU read of OAM that gets through latches the word it addresses
/// (`latch_cpu_read`), and keeps what the line's glue takes of the PPU where
/// reads get through, as `write_keeps` has it of writes.
pub(crate) fn read_keeps(dmg: Ppu, addr: u16) -> bool {
    if !((addr >= 0xFE00) & (addr < 0xFEA0)) {
        return true;
    }
    let hblank = hblank_at(&dmg);
    let vblank = vblank_at(&dmg);
    let off = off_at(&dmg);
    let first = first_at(&dmg);
    if !(hblank | vblank | off | first) {
        return true;
    }
    let dot = first_dot_of(&dmg);
    let line = line_of(&dmg);
    let timed = hblank | vblank;
    let clock = if timed { line_clock(&dmg) } else { 0 };
    let mut p = dmg;
    p.latch_cpu_read(addr);
    let now = line_of(&p);
    let clock_kept = if timed { line_clock(&p) == clock } else { true };
    (hblank_at(&p) == hblank)
        & (vblank_at(&p) == vblank)
        & (off_at(&p) == off)
        & (first_at(&p) == first)
        & (first_dot_of(&p) == dot)
        & (now.ly == line.ly)
        & (now.tall == line.tall)
        & clock_kept
}
