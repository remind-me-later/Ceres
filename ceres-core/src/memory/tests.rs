use crate::{
    AudioCallback, CgbMode, GbBuilder, Model, Sample,
    cartridge::{HEADER_LOGO, NINTENDO_LOGO},
    memory::{
        BANK, Wram,
        region::{Region, region},
        undecoded,
    },
};
use alloc::{vec, vec::Vec};

struct Silent;

impl AudioCallback for Silent {
    fn audio_sample(&self, _: Sample, _: Sample) {}
}

/// A DMG game booted by the CGB boot ROM ends up in DMG mode with WRAM
/// bank 1 mapped: the boot ROM selects it (it used bank 2) after the switch
/// to DMG mode, and still can.
#[test]
#[expect(clippy::expect_used, reason = "the test ROM is valid")]
fn cgb_boot_rom_leaves_dmg_games_on_wram_bank_1() {
    let mut rom = vec![0; 0x8000];
    rom[HEADER_LOGO..HEADER_LOGO + NINTENDO_LOGO.len()].copy_from_slice(&NINTENDO_LOGO);
    // `jr @` at the entry point.
    rom[0x100..0x102].copy_from_slice(&[0x18, 0xFE]);
    rom[0x14D] = rom[0x134..0x14D]
        .iter()
        .fold(0_u8, |sum, &byte| sum.wrapping_sub(byte).wrapping_sub(1));

    let mut gb = GbBuilder::new(48000, Silent)
        .with_model(Model::CgbE)
        .with_rom(rom.into_boxed_slice())
        .expect("a valid ROM")
        .build();
    for _ in 0..600 {
        if !gb.bootrom.is_enabled() {
            break;
        }
        gb.run_frame();
    }

    assert!(!gb.bootrom.is_enabled(), "the boot ROM finished");
    assert!(matches!(gb.cgb_mode, CgbMode::Dmg | CgbMode::Compat));
    assert_eq!(gb.wram.svbk().bank_offset(), Wram::BANK_SIZE);
}

/// An MBC1 cartridge with RAM, booting.
#[expect(clippy::expect_used, reason = "the test ROM is valid")]
fn dmg_with_mbc1_ram(model: Model) -> crate::Gb<Silent> {
    let mut rom = vec![0; 0x8000];
    rom[HEADER_LOGO..HEADER_LOGO + NINTENDO_LOGO.len()].copy_from_slice(&NINTENDO_LOGO);
    // MBC1 with RAM and a battery, 32 KiB of ROM, 8 KiB of RAM.
    rom[0x147] = 0x03;
    rom[0x149] = 0x02;
    rom[0x14D] = rom[0x134..0x14D]
        .iter()
        .fold(0_u8, |sum, &byte| sum.wrapping_sub(byte).wrapping_sub(1));
    GbBuilder::new(48000, Silent)
        .with_model(model)
        .with_rom(rom.into_boxed_slice())
        .expect("a valid ROM")
        .build()
}

fn state(gb: &crate::Gb<Silent>) -> Vec<u8> {
    let mut buf = Vec::new();
    gb.save_state(&mut buf, 0);
    buf
}

const DMG_MODELS: [Model; 5] = [
    Model::Dmg0,
    Model::DmgB,
    Model::Mgb,
    Model::Sgb,
    Model::Sgb2,
];

/// Ceres's DMG routes the addresses as the netlist's chip decodes them
/// (`memory::bisim` proves what HRAM and the boot ROM then do):
/// FF00 to FF7F's undecoded addresses read FF and ignore writes, FF50 reads
/// the mapping in bit 0, and while the boot ROM is mapped a write to its
/// addresses does not reach the cartridge.
#[test]
fn dmg_map_is_the_netlists() {
    for (i, model) in DMG_MODELS.into_iter().enumerate() {
        let mut gb = dmg_with_mbc1_ram(model);
        assert!(gb.bootrom.is_enabled());

        for mapped in [true, false] {
            for addr in 0xFF00..=0xFF7F_u16 {
                if !undecoded(addr) {
                    continue;
                }
                assert_eq!(gb.read_mem(addr), 0xFF, "model {i} reads {addr:04X}");
                let before = state(&gb);
                for val in [0x00, 0xFF, 0x5A] {
                    gb.write_mem(addr, val);
                }
                assert!(before == state(&gb), "model {i} writes {addr:04X}");
            }
            let bank = super::io_addr(BANK);
            assert_eq!(
                gb.read_mem(bank),
                if mapped { 0xFE } else { 0xFF },
                "model {i} reads FF50"
            );

            // The boot ROM's addresses: RAM stays disabled while it is mapped.
            for addr in 0x0000..=0x00FF {
                gb.write_mem(addr, 0x0A);
            }
            gb.write_mem(0xA000, 0x00);
            assert_eq!(
                gb.read_mem(0xA000) == 0xFF,
                mapped,
                "model {i}: the cartridge saw the write (mapped: {mapped})"
            );
            gb.write_mem(0x0000, 0x00);

            // Bit 0 clear keeps the mapping; set, unmaps it.
            gb.write_mem(bank, 0xFE);
            assert_eq!(gb.bootrom.is_enabled(), mapped);
            gb.write_mem(bank, 0x01);
            assert!(!gb.bootrom.is_enabled());
        }
    }
}

/// What the block `region` names reads at `addr`, through its own read.
fn read_of(gb: &crate::Gb<Silent>, region: Region, addr: u16) -> Option<u8> {
    let io = (addr & 0xFF) as u8;
    Some(match region {
        Region::BootRom => return gb.bootrom.read(addr),
        Region::Cartridge => match addr {
            0x0000..=0x7FFF => gb.read_cart_rom(addr),
            0xA000..=0xBFFF => gb.cart.read_ram(addr),
            _ => return None,
        },
        Region::Vram if addr >> 13 == 4 => gb.ppu.read_vram(&gb.vram, addr),
        Region::WorkRam => match addr {
            0xC000..=0xCFFF | 0xE000..=0xEFFF => gb.wram.read_wram_lo(addr),
            0xD000..=0xDFFF | 0xF000..=0xFDFF => gb.wram.read_wram_hi(addr),
            _ => return None,
        },
        Region::Oam => match addr {
            0xFE00..=0xFE9F if gb.dma.blocks_oam() => 0xFF,
            0xFE00..=0xFE9F => gb.ppu.read_oam(addr),
            0xFEA0..=0xFEFF => gb.ppu.peek_unusable(addr),
            _ => return None,
        },
        Region::Joypad if addr == 0xFF00 => gb.joy.read_p1(),
        Region::Serial if addr == 0xFF01 => gb.serial.read_sb(),
        Region::Serial if addr == 0xFF02 => gb.serial.read_sc(),
        Region::Timer => match addr {
            0xFF04 => gb.read_div(),
            0xFF05 => gb.clock.tima(),
            0xFF06 => gb.clock.tma(),
            0xFF07 => gb.read_tac(),
            _ => return None,
        },
        Region::If if addr == 0xFF0F => gb.ints.read_if(),
        Region::Apu if addr >> 6 == 0x3FC => gb.apu.read(usize::from(io)),
        Region::Lcdc if addr == 0xFF40 => gb.ppu.read_lcdc(),
        Region::Lcd => match addr {
            0xFF41 => gb.ppu.cpu_read_stat(),
            0xFF44 => gb.ppu.cpu_read_ly(),
            0xFF45 => gb.ppu.read_lyc(),
            _ => return None,
        },
        Region::Render => match addr {
            0xFF42 => gb.ppu.read_scy(),
            0xFF43 => gb.ppu.read_scx(),
            0xFF47 => gb.ppu.read_bgp(),
            0xFF48 => gb.ppu.read_obp0(),
            0xFF49 => gb.ppu.read_obp1(),
            0xFF4A => gb.ppu.read_wy(),
            0xFF4B => gb.ppu.read_wx(),
            _ => return None,
        },
        Region::Dma if addr == 0xFF46 => gb.dma.read(),
        Region::BootBank if addr == 0xFF50 => gb.bootrom.read_bank(),
        Region::Hram if (0xFF80..=0xFFFE).contains(&addr) => gb.hram.read(io),
        Region::Undecoded if undecoded(addr) => 0xFF,
        Region::Ie if addr == 0xFFFF => gb.ints.read_ie(),
        _ => return None,
    })
}

/// The memories a write can reach, each with the region it belongs to.
fn memories(gb: &crate::Gb<Silent>) -> [(Region, Vec<u8>); 6] {
    [
        (Region::WorkRam, gb.wram.wram().to_vec()),
        (Region::Vram, gb.vram.bytes().to_vec()),
        (Region::Cartridge, gb.cart.ram().to_vec()),
        (Region::Oam, gb.ppu.oam().bytes().to_vec()),
        (Region::Hram, gb.hram.hram().to_vec()),
        (Region::Ie, vec![gb.ints.read_ie()]),
    ]
}

/// Ceres's DMG routes every address as the map has it
/// (`memory::region`), with the boot ROM mapped and not, and as the PPU
/// and the timer run: a read gives what the region's block reads, and a
/// write reaches no memory but the region's own.
#[test]
fn dmg_regions_are_ceres_s() {
    for (i, model) in [Model::Dmg0, Model::DmgB].into_iter().enumerate() {
        for unmap in [false, true] {
            for frames in [0, 1, 40] {
                let mut gb = dmg_with_mbc1_ram(model);
                if unmap {
                    gb.write_mem(0xFF50, 0x01);
                }
                // The cartridge's RAM, enabled, so that its writes show.
                gb.write_mem(0x0000, 0x0A);
                for _ in 0..frames {
                    gb.run_frame();
                }
                let mapped = gb.bootrom.is_enabled();
                assert_eq!(mapped, !unmap);
                for addr in 0..=0xFFFF {
                    let region = region(addr, mapped);
                    assert_eq!(
                        Some(gb.read_mem(addr)),
                        read_of(&gb, region, addr),
                        "model {i}, frame {frames}: {addr:04X} ({region:?})"
                    );
                }
                for addr in 0..=0xFFFF {
                    let region = region(addr, gb.bootrom.is_enabled());
                    let before = memories(&gb);
                    for val in [0x00, 0x5A] {
                        gb.write_mem(addr, val);
                    }
                    for ((owner, was), (_, now)) in before.into_iter().zip(memories(&gb)) {
                        assert!(
                            owner == region || was == now,
                            "model {i}, frame {frames}: a write of {addr:04X} ({region:?}) reached {owner:?}"
                        );
                    }
                }
            }
        }
    }
}

/// An OAM DMA from the boot ROM's addresses while it is mapped: the DMG's
/// copies the cartridge's bytes, as the netlist's does, whose boot ROM
/// answers the CPU's requests only (`@fact dma-reads-boot-rom`).
#[test]
fn dmg_dma_reads_the_cartridge_under_the_boot_rom() {
    for (i, model) in DMG_MODELS.into_iter().enumerate() {
        let gb = dmg_with_mbc1_ram(model);
        assert!(gb.bootrom.is_enabled());
        let mut hidden = false;
        for addr in 0x0000..=0x00FF {
            let cart = gb.cart.read_rom(addr);
            hidden |= gb.read_mem(addr) != cart;
            assert_eq!(gb.dma_source_byte(addr), cart, "model {i} at {addr:04X}");
        }
        assert!(hidden, "model {i}: the CPU reads the boot ROM there");
    }
}

/// A CPU write to FEA0 to FEFF leaves the DMG's OAM as it was, wherever in
/// a frame it comes, a visible line's first row among them
/// (`@fact unusable-area-writes`).
#[test]
fn dmg_drops_writes_to_the_unusable_area() {
    const M_CYCLES_A_FRAME: u32 = 17_556;
    for (i, model) in DMG_MODELS.into_iter().enumerate() {
        let mut gb = dmg_with_mbc1_ram(model);
        gb.write_mem(0xFF40, 0x80);
        for m_cycle in 0..2 * M_CYCLES_A_FRAME {
            gb.advance_t_cycles(4);
            let before = gb.ppu.oam_mut().bytes_mut().to_vec();
            gb.ppu.cpu_write_oam_area(0xFEA3, 0x5A, false);
            assert!(
                before == gb.ppu.oam_mut().bytes_mut(),
                "model {i}, M-cycle {m_cycle}"
            );
        }
    }
}
