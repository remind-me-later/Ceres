//! Kani proof that ceres's HRAM and boot ROM are the netlist's bus side,
//! and that the chip shows the board (the cartridge, work RAM) the CPU's
//! accesses as ceres routes them and the OAM DMA's reads, on the DMG
//! (`cargo kani -p ceres-core --harness netlist_bus_side`): it asserts
//! `memory::relation::step_agrees`, which `lean/` takes as the hypothesis
//! `KaniBusSide`.

use {
    super::{
        Hram,
        region::{Region, region},
        relation::{Access, CeresBus, Image, inputs, leaves, related, step_agrees, uniform_board},
    },
    ceres_netlist::{
        Phase,
        bus::{Before, BusPins, NetBus},
        chip::{Driver, NetChip},
        joypad::NetJoypad,
        serial::NetSerial,
    },
};

fn any_access() -> Access {
    match kani::any::<u8>() % 3 {
        0 => Access::None,
        1 => Access::Read(kani::any()),
        _ => Access::Write(kani::any(), kani::any()),
    }
}

/// The OAM DMA's address on the external bus in half an M-cycle, if it has
/// it: any outside VRAM, whose source the DMA reads on VRAM's bus.
fn any_dma() -> Option<u16> {
    let addr: u16 = kani::any();
    kani::assume(!(0x8000..0xA000).contains(&addr));
    if kani::any() { Some(addr) } else { None }
}

fn any_pins() -> BusPins {
    BusPins {
        a: kani::any(),
        d: kani::any(),
        rd_n: kani::any(),
        wr_n: kani::any(),
        cs_n: kani::any(),
    }
}

fn any_joy() -> NetJoypad {
    NetJoypad {
        p1: kani::any(),
        read: kani::any(),
        history: kani::any(),
        wakeup: kani::any(),
        writing: kani::any(),
    }
}

/// The netlist's bus side with every flip-flop free.
fn any_net() -> NetBus {
    NetBus {
        high_ram: kani::any(),
        unmapped: kani::any(),
        latched_addr: kani::any(),
        latched_data: kani::any(),
        latched_floating: kani::any(),
        joy: any_joy(),
        serial: NetSerial {
            sb: kani::any(),
            transfer: kani::any(),
            internal_clock: kani::any(),
            half: kani::any(),
            count: kani::any(),
            ser_out: kani::any(),
            writing_sc: kani::any(),
            div5: kani::any(),
            clock: kani::any(),
        },
        before: Before {
            write_ff50: kani::any(),
            non_vram_mreq: kani::any(),
            data: kani::any(),
            pins: any_pins(),
        },
    }
}

fn any_ceres() -> CeresBus {
    let mut hram = Hram::default();
    *hram.hram_mut() = kani::any();
    CeresBus::new(hram, kani::any())
}

/// From every related pair and any boot ROM, an M-cycle with any CPU access
/// and any OAM DMA on the external bus leaves the pair related, the same
/// HRAM and mapping, gives the same read if the access is the bus side's,
/// and gives the board the same operation, a read of it, the CPU's or the
/// DMA's, taking what the board drives (any byte); but for a CPU access of
/// the board beside the DMA's.
// @assumes transcription-bus
// @assumes dmg-undecoded-io
// @assumes mapping-m-cycle-at-e
// @assumes mapping-external-bus
// @assumes cpu-board-access-beside-dma
// @assumes mapping-dma-external-read
// @discharges bus-side-step-agrees
#[kani::proof]
// The comparisons of HRAM are loops of 127 bytes; the board's memories are
// filled by loops of 8 KiB.
#[kani::unwind(8193)]
fn netlist_bus_side() {
    assert!(step_agrees(
        any_net(),
        any_ceres(),
        kani::any(),
        any_access(),
        any_dma(),
        any_dma(),
        kani::any()
    ));
}

/// The related pairs and the accesses `netlist_bus_side` takes: a harness of
/// its own, without the M-cycle, as the covers took four fifths of its time.
// @assumes transcription-bus
#[kani::proof]
#[kani::unwind(128)]
fn netlist_bus_side_covers() {
    let net = any_net();
    let ceres = any_ceres();
    kani::assume(related(&net, &ceres));
    let mapped = ceres.mapped();
    let access = any_access();
    let unmaps = matches!(access, Access::Write(0xFF50, val) if val & 1 != 0);
    let reads_ff50 = matches!(access, Access::Read(0xFF50));
    kani::cover!(mapped & unmaps, "FF50 unmaps the boot ROM");
    kani::cover!(
        mapped & reads_ff50,
        "FF50 reads FE while the boot ROM is mapped"
    );
    let writes_rom = matches!(access, Access::Write(0x2000, _));
    let reads_vector = matches!(access, Access::Read(0x0040));
    kani::cover!(writes_rom, "a write leaves the chip for the cartridge");
    kani::cover!(
        !mapped & reads_vector,
        "a vector is the cartridge's once the boot ROM is unmapped"
    );
    let reads_wram = matches!(access, Access::Read(0xC000..=0xFDFF));
    let writes_wram = matches!(access, Access::Write(0xC000..=0xFDFF, _));
    let reads_ram = matches!(access, Access::Read(0xA000..=0xBFFF));
    kani::cover!(reads_wram, "a read of work RAM or its echo leaves the chip");
    kani::cover!(writes_wram, "a write of work RAM leaves the chip");
    kani::cover!(reads_ram, "a read of the cartridge's RAM leaves the chip");
    let dma_before = any_dma();
    kani::cover!(
        dma_before.is_some() & matches!(access, Access::Read(0xFF80..=0xFFFE)),
        "the DMA reads the board while the CPU reads HRAM"
    );
    kani::cover!(
        matches!(dma_before, Some(0xC000..=0xDFFF)) & matches!(access, Access::None),
        "the DMA reads work RAM"
    );
    kani::cover!(
        matches!(dma_before, Some(0xFE00..=0xFFFF)),
        "the DMA reads past work RAM's echo"
    );
}

/// The netlist's block that drives the data bus in a read of `region`
/// (`NetChip::drives`), if any: none for VRAM and OAM, whose reads are the
/// memory's, nor where nothing decodes the address.
const fn driver(region: Region) -> Option<Driver> {
    match region {
        Region::BootRom
        | Region::Cartridge
        | Region::WorkRam
        | Region::Joypad
        | Region::Serial
        | Region::BootBank
        | Region::Hram => Some(Driver::Bus),
        Region::Timer | Region::If | Region::Ie => Some(Driver::TimerIf),
        Region::Apu => Some(Driver::Apu),
        Region::Lcdc => Some(Driver::Control),
        Region::Lcd => Some(Driver::Lcd),
        Region::Render => Some(Driver::Render),
        Region::Dma => Some(Driver::Dma),
        Region::Vram | Region::Oam | Region::Undecoded => None,
    }
}

/// The chip decodes the CPU's reads as `memory::region` maps them: for every
/// address, in each phase of the read (E to H), only the region's block
/// drives the data bus, so the first that drives (`NetChip::drivers`) is the
/// AND the bus takes; and in H, as the core takes the byte, it does drive,
/// but for the APU's registers that read nothing (the precharge's FF).
///
/// The bus side is free but for what a read's M-cycle starts from (no write
/// of FF50 or of the pins in the phase before) and the serial port's bit
/// counter in its four bits, with any boot ROM and a board that answers any
/// byte. The other
/// blocks drive by the address alone (a match on it) and are at power-on,
/// but the APU, whose read takes its inputs, which have the read's address
/// and strobe, and its wave channel's wire that decodes wave RAM from them.
/// VRAM's and OAM's reads are the memory's claims (`doc/address-map.md`).
// @assumes transcription-bus
// @assumes transcription-lcd
// @assumes transcription-lcd-control
// @assumes transcription-timer
// @assumes transcription-if
// @assumes transcription-dma
// @discharges netlist-drives-by-region
#[kani::proof]
// The board's memories are filled by loops of 8 KiB.
#[kani::unwind(8193)]
fn netlist_drives_by_region() {
    let addr: u16 = kani::any();
    let mut bus = any_net();
    kani::assume(!bus.before.write_ff50 & bus.before.pins.wr_n & (bus.serial.count < 0x10));
    let mapped = !bus.unmapped;
    let access = Access::Read(addr);
    let mreq = leaves(access, mapped);
    let image: Image = kani::any();
    let mut board = uniform_board(kani::any());
    let mut chip = NetChip::unsettled();
    chip.apu.inputs.addr = addr;
    chip.apu.inputs.cpu_rd = true;
    chip.apu.ch3.wires = chip
        .apu
        .ch3
        .next_wires(&chip.apu.inputs, &chip.apu.control.wires);
    let region = region(addr, mapped);
    let owner = match driver(region) {
        Some(d) => Some(d as usize),
        None => None,
    };
    let (mode2, mode3) = (kani::any(), kani::any());
    for phase in [Phase::E, Phase::F, Phase::G, Phase::H] {
        let out = bus.phase(&inputs(phase, access, mreq), &mut board, &image);
        let drives = chip.drives(mode2, mode3, addr, out);
        for (k, driven) in drives.iter().enumerate() {
            assert!(driven.is_none() | (owner == Some(k)));
        }
        if matches!(phase, Phase::H) {
            if let Some(k) = owner {
                assert!(drives[k].is_some() | matches!(region, Region::Apu));
            }
            kani::cover!(
                matches!(region, Region::Cartridge) & drives[Driver::Bus as usize].is_some(),
                "the cartridge's byte on the pins"
            );
            kani::cover!(matches!(region, Region::BootRom), "the boot ROM, mapped");
            kani::cover!(
                matches!(region, Region::Apu) & drives[Driver::Apu as usize].is_some(),
                "wave RAM or an APU register"
            );
            kani::cover!(
                matches!(region, Region::Ie) & drives[Driver::TimerIf as usize].is_some(),
                "IE, the core's"
            );
        }
    }
}
