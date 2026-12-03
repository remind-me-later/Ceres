//! The bus side's bisimulation with the netlist (HRAM, the boot ROM's
//! mapping, FF50 and the undecoded I/O), as one function that Kani proves
//! for every argument and Aeneas takes to Lean (`lean/`), as
//! `memory::dma::relation` does for the OAM DMA.
//!
//! `NetBus` (`ceres_netlist::bus`) transcribes `hdl/rtl/external_bus.vhd`,
//! `high_ram.vhd` and `boot_rom.vhd` (with the joypad and the serial port)
//! phase by phase. Ceres's M-cycle boundary is the start of the netlist's E,
//! as for the timer and IF: the CPU's access is ceres's at that boundary,
//! and on the netlist it writes in E to G and reads what the bus holds in H
//! (the core's read, `sm83::relation`).
//!
//! The reads compared are those the chip decodes itself, whose request does not
//! leave it (`NetChip::internal_access`): HRAM (FF80 to FFFE), FF50, the
//! boot ROM's 0000 to 00FF while it is mapped, and the addresses of FF00 to
//! FF7F that no block of the chip decodes (`memory::undecoded`). The
//! cartridge bus's pins, and so the board, play no part in them: the
//! netlist's M-cycle runs on a board with nothing on it. Where nothing
//! drives the data bus, it keeps the precharge of phase A, FF.
//!
//! Which of ceres's blocks an address reaches (`Gb::read_mem`, `write_mem`)
//! is checked against the same map, for every address, by
//! `memory::tests::dmg_map_is_the_netlists`.
//!
//! Written as Aeneas takes it, as ceres-netlist is (see its crate
//! documentation).
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, only Charon reads the steps (`lean/translate.sh`)"
    )
)]
#![expect(
    clippy::needless_bitwise_bool,
    reason = "Aeneas (Lean) takes this module: a lazy && or || is a branch, and its symbolic execution forks on every one"
)]

use alloc::vec::Vec;
use {
    super::{Hram, undecoded},
    crate::bootrom,
    ceres_netlist::{
        Phase,
        bus::{BusInputs, BusPins, Cartridge, Mbc, NetBoard, NetBus},
    },
};

/// The boot ROM's image: the DMG's is 256 bytes.
pub(crate) type Image = [u8; 0x100];

/// A CPU access in the M-cycle.
#[derive(Clone, Copy)]
pub(crate) enum Access {
    None,
    Read(u16),
    Write(u16, u8),
}

/// Ceres's bus side: HRAM, and whether the boot ROM is mapped.
pub(crate) struct CeresBus {
    hram: Hram,
    mapped: bool,
}

impl CeresBus {
    pub(crate) const fn new(hram: Hram, mapped: bool) -> Self {
        Self { hram, mapped }
    }

    pub(crate) const fn mapped(&self) -> bool {
        self.mapped
    }
}

/// The addresses of the proof: what the chip decodes itself, but for the
/// joypad and the serial port.
pub(crate) const fn bus_side(addr: u16, mapped: bool) -> bool {
    let hram = (addr >> 7 == 0x1FF) & (addr != 0xFFFF);
    hram | (addr == 0xFF50) | undecoded(addr) | (mapped & (addr >> 8 == 0))
}

/// The access is one of the proof's.
pub(crate) const fn in_scope(access: Access, mapped: bool) -> bool {
    match access {
        Access::None => true,
        Access::Read(addr) | Access::Write(addr, _) => bus_side(addr, mapped),
    }
}

/// The core's request for the access leaves the chip: its address is not
/// FE00 to FFFF, nor the mapped boot ROM's (`NetChip::internal_access`).
pub(crate) const fn leaves(access: Access, mapped: bool) -> bool {
    match access {
        Access::None => false,
        Access::Read(addr) | Access::Write(addr, _) => {
            (addr >> 9 != 0x7F) & !(mapped & (addr >> 8 == 0))
        }
    }
}

/// The bus side's inputs in `phase` of an M-cycle with `access`, whose
/// request leaves the chip or not (`mreq`): no DMA on the cartridge bus, no
/// reset.
pub(crate) const fn inputs(phase: Phase, access: Access, mreq: bool) -> BusInputs {
    let (addr, read, write, data) = match access {
        Access::None => (0, false, false, 0xFF),
        Access::Read(addr) => (addr, true, false, 0xFF),
        Access::Write(addr, val) => (addr, false, true, val),
    };
    // Only E to H are the access's: from A, the next M-cycle's.
    let ours = matches!(phase, Phase::E | Phase::F | Phase::G | Phase::H);
    let (read, write) = (read & ours, write & ours);
    BusInputs {
        addr: if ours { addr } else { 0 },
        read,
        write,
        mreq: mreq & ours,
        data,
        clk_t4: matches!(phase, Phase::G | Phase::H),
        exec_phase: !matches!(phase, Phase::A),
        cpu_wr_sync: write & matches!(phase, Phase::E | Phase::F | Phase::G),
        cpu_ext_cs_en: false,
        clk_1mhz: matches!(phase, Phase::A),
        starts_a: matches!(phase, Phase::A),
        reset2: false,
        reset: false,
        dma_addr_ext: false,
        dma_addr: 0,
        div: 0,
        p10_13: 0x0F,
        sin: true,
        sck: true,
        latch_glitch: None,
    }
}

/// A board with nothing on it: no access selects it.
pub(crate) const fn empty_board() -> NetBoard {
    NetBoard {
        work_ram: Vec::new(),
        cartridge: Cartridge {
            rom: Vec::new(),
            ram: Vec::new(),
            mbc: Mbc::None,
            has_ram: false,
            enabled: false,
            rom_bank: 1,
            ram_bank: 0,
            mode: false,
        },
    }
}

/// One phase of the netlist's M-cycle: what the bus side drives on the
/// chip's data bus, or the precharge.
fn net_phase(
    net: &mut NetBus,
    board: &mut NetBoard,
    phase: Phase,
    access: Access,
    mreq: bool,
    image: &Image,
) -> u8 {
    net.phase(&inputs(phase, access, mreq), board, image)
        .data_out
        .unwrap_or(0xFF)
}

/// The netlist's M-cycle, from E to D, and the read as H has it.
pub(crate) fn net_m_cycle(net: &mut NetBus, access: Access, image: &Image) -> Option<u8> {
    let mut board = empty_board();
    let mreq = leaves(access, !net.unmapped);
    net_phase(net, &mut board, Phase::E, access, mreq, image);
    net_phase(net, &mut board, Phase::F, access, mreq, image);
    net_phase(net, &mut board, Phase::G, access, mreq, image);
    let held = net_phase(net, &mut board, Phase::H, access, mreq, image);
    net_phase(net, &mut board, Phase::A, access, mreq, image);
    net_phase(net, &mut board, Phase::B, access, mreq, image);
    net_phase(net, &mut board, Phase::C, access, mreq, image);
    net_phase(net, &mut board, Phase::D, access, mreq, image);
    match access {
        Access::Read(_) => Some(held),
        Access::None | Access::Write(..) => None,
    }
}

/// Ceres's M-cycle: the access, as `Gb::read_mem` and `write_mem` route
/// these addresses on the DMG (`Bootrom::read`, `read_bank`, `write_bank`,
/// `Hram`).
pub(crate) fn ceres_m_cycle(ceres: &mut CeresBus, access: Access, image: &Image) -> Option<u8> {
    match access {
        Access::None => None,
        Access::Read(addr) => Some(match addr {
            0x0000..=0x00FF => bootrom::read_image(image, ceres.mapped, addr).unwrap_or(0xFF),
            0xFF50 => bootrom::bank(ceres.mapped),
            0xFF80..=0xFFFE => ceres.hram.read((addr & 0xFF) as u8),
            _ => 0xFF,
        }),
        Access::Write(addr, val) => {
            match addr {
                0xFF50 => {
                    if bootrom::unmaps(val) {
                        ceres.mapped = false;
                    }
                }
                0xFF80..=0xFFFE => ceres.hram.write((addr & 0xFF) as u8, val),
                _ => {}
            }
            None
        }
    }
}

/// Two reads alike (Aeneas does not model `Option`'s equality).
const fn same_read(a: Option<u8>, b: Option<u8>) -> bool {
    match (a, b) {
        (Some(x), Some(y)) => x == y,
        (None, None) => true,
        _ => false,
    }
}

/// HRAM alike, byte by byte.
const fn same_hram(net: &[u8; 127], ceres: &Hram) -> bool {
    let ceres = ceres.hram();
    let mut same = true;
    let mut i = 0;
    while i < 127 {
        same &= net[i] == ceres[i];
        i += 1;
    }
    same
}

/// The states match, at the start of the netlist's E: the same HRAM and
/// mapping, and the last phase (D) neither writing FF50 nor the pins
/// (`Before`), with the serial port's bit counter in its four bits. The
/// rest (the joypad, the serial port, the external bus's latches) is free.
pub(crate) const fn related(net: &NetBus, ceres: &CeresBus) -> bool {
    let b = &net.before;
    let pins: &BusPins = &b.pins;
    same_hram(&net.high_ram, &ceres.hram)
        & (net.unmapped != ceres.mapped)
        & !b.write_ff50
        & pins.wr_n
        & (net.count < 0x10)
}

/// From every related pair, an M-cycle with any access leaves the pair
/// related, and gives the same read if it is the bus side's. Kani proves it true
/// for every argument (`memory::bisim::netlist_bus_side`).
pub(crate) fn step_agrees(net: NetBus, ceres: CeresBus, image: Image, access: Access) -> bool {
    if related(&net, &ceres) {
        let ours = in_scope(access, ceres.mapped);
        let mut net = net;
        let mut ceres = ceres;
        let net_read = net_m_cycle(&mut net, access, &image);
        let ceres_read = ceres_m_cycle(&mut ceres, access, &image);
        (!ours | same_read(net_read, ceres_read)) & related(&net, &ceres)
    } else {
        true
    }
}
