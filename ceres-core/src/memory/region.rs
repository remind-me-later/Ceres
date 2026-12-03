//! The DMG's address map: the block that answers each address the CPU
//! reads or writes, on both sides (`doc/address-map.md`).
//!
//! Ceres dispatches an address in `Gb::read_mem` and `Gb::write_mem`; the
//! netlist's chip has no decoder of its own, each block driving the data
//! bus at the addresses it decodes (`NetChip::drives`). `region` is the map
//! both are held to: ceres's by `memory::tests::dmg_regions_are_ceres_s`,
//! over every address, and the chip's by Kani (`netlist_drives_by_region`),
//! for every address and state of what decodes it. Lean takes it from the
//! translation, to split the CPU's accesses among the blocks.
//!
//! Written as Aeneas takes it, as ceres-netlist is (see its crate
//! documentation).
#![cfg_attr(
    not(any(kani, test)),
    expect(
        dead_code,
        reason = "outside Kani and the tests, only Charon reads the map (`lean/translate.sh`)"
    )
)]
#![expect(
    clippy::needless_bitwise_bool,
    reason = "Aeneas (Lean) takes this module: a lazy && or || is a branch, and its symbolic execution forks on every one"
)]

use super::undecoded;

/// A block of the address map.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum Region {
    /// The boot ROM, while FF50 has it mapped (0000 to 00FF).
    BootRom,
    /// The cartridge: its ROM (0000 to 7FFF) and its RAM (A000 to BFFF).
    Cartridge,
    /// 8000 to 9FFF.
    Vram,
    /// Work RAM (C000 to DFFF) and its echo (E000 to FDFF).
    WorkRam,
    /// OAM and the unusable area after it (FE00 to FEFF): the chip decodes
    /// them as one.
    Oam,
    /// P1 (FF00).
    Joypad,
    /// SB and SC (FF01, FF02).
    Serial,
    /// DIV, TIMA, TMA, TAC (FF04 to FF07).
    Timer,
    /// FF0F.
    If,
    /// The sound registers and wave RAM that the chip decodes (FF10 to
    /// FF3F, but its gaps).
    Apu,
    /// FF40.
    Lcdc,
    /// The line timing's: STAT, LY, LYC (FF41, FF44, FF45).
    Lcd,
    /// Render's: SCY, SCX, BGP, OBP0, OBP1, WY, WX.
    Render,
    /// The OAM DMA's source (FF46).
    Dma,
    /// The boot ROM's mapping (FF50).
    BootBank,
    /// FF80 to FFFE.
    Hram,
    /// What nothing decodes: it reads FF and a write changes nothing.
    Undecoded,
    /// The CPU core's own register (FFFF).
    Ie,
}

/// The block that answers `addr`, with the boot ROM mapped or not
/// (`mapped`).
pub(crate) const fn region(addr: u16, mapped: bool) -> Region {
    if mapped & (addr >> 8 == 0) {
        return Region::BootRom;
    }
    match addr {
        0x0000..=0x7FFF | 0xA000..=0xBFFF => Region::Cartridge,
        0x8000..=0x9FFF => Region::Vram,
        0xC000..=0xFDFF => Region::WorkRam,
        0xFE00..=0xFEFF => Region::Oam,
        0xFF00 => Region::Joypad,
        0xFF01 | 0xFF02 => Region::Serial,
        0xFF04..=0xFF07 => Region::Timer,
        0xFF0F => Region::If,
        0xFF10..=0xFF3F => {
            if undecoded(addr) {
                Region::Undecoded
            } else {
                Region::Apu
            }
        }
        0xFF40 => Region::Lcdc,
        0xFF41 | 0xFF44 | 0xFF45 => Region::Lcd,
        0xFF42 | 0xFF43 | 0xFF47..=0xFF4B => Region::Render,
        0xFF46 => Region::Dma,
        0xFF50 => Region::BootBank,
        0xFF80..=0xFFFE => Region::Hram,
        0xFFFF => Region::Ie,
        _ => Region::Undecoded,
    }
}

#[cfg(test)]
mod tests {
    use super::{Region, region, undecoded};

    /// The undecoded I/O addresses are those the map gives no block.
    #[test]
    fn undecoded_is_the_maps() {
        for mapped in [false, true] {
            for addr in 0xFF00..=0xFFFF {
                assert_eq!(
                    region(addr, mapped) == Region::Undecoded,
                    undecoded(addr),
                    "{addr:04X}"
                );
            }
        }
    }
}
