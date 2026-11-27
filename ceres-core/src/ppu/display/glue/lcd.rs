//! The LCD turned off, as the line's dot takes it: the CPU's LCDC write
//! clearing bit 7 (`Ppu::write_lcdc`) resets the PPU's state machine to
//! `LcdOn` (`lcd_off`), and from there the display does not run
//! (`tick_t_cycle` returns before `run_display`) until a write sets it
//! again. The line takes the LCD's switch as a bit of each dot's input, the
//! same on both sides (where the write lands in an M-cycle is the dots'
//! mapping, `mapping-lcd-switch-dot`).
//!
//! The claim (`lcd_off_agrees`): from any DMG-B's PPU in DMG mode at single
//! speed with the LCD on (`lcd_off_from`), the write leaves it off
//! (`off_at`), OAM as it was.
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the claims (Charon takes them)"
    )
)]
#![expect(
    clippy::needless_bitwise_bool,
    reason = "written for Aeneas (Lean), as the glue is: a lazy && is a branch"
)]

use {
    super::oam_byte,
    crate::{
        CgbMode, Model,
        interrupts::Interrupts,
        ppu::{LCDC_ON_B, Ppu, display::State},
    },
};

/// A DMG-B's PPU in DMG mode at single speed, as the glue takes it.
fn dmg_frame(dmg: &Ppu) -> bool {
    (dmg.model == Model::DmgB) & matches!(dmg.cgb_mode, CgbMode::Dmg) & !dmg.double_speed
}

/// The PPU with the LCD on, in the frame the glue takes, its LCD timing
/// sound: where the line's dot can turn it off.
pub(crate) fn lcd_off_from(dmg: &Ppu) -> bool {
    dmg_frame(dmg) & (dmg.lcdc & LCDC_ON_B != 0) & dmg.d.timing.sound()
}

/// The PPU with the LCD off, as turning it off leaves it: its state machine
/// at `LcdOn`, not sleeping, which turning the LCD on starts from.
pub(crate) fn off_at(dmg: &Ppu) -> bool {
    dmg_frame(dmg)
        & (dmg.lcdc & LCDC_ON_B == 0)
        & matches!(dmg.pace.state, State::LcdOn)
        & (dmg.pace.wait == 0)
}

/// The LCD turned off: the CPU's LCDC write clearing bit 7 alone leaves the
/// PPU off (`off_at`), OAM's byte `k` as it was.
pub(crate) fn lcd_off_agrees(mut dmg: Ppu, mut ints: Interrupts, k: u8) -> (bool, Ppu) {
    let byte = oam_byte(&dmg, k);
    dmg.write_lcdc(dmg.lcdc & !LCDC_ON_B, &mut ints);
    (off_at(&dmg) & (oam_byte(&dmg, k) == byte), dmg)
}
