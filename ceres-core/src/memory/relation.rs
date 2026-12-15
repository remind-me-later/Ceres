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
//! FF7F that no block of the chip decodes (`memory::undecoded`). Where
//! nothing drives the data bus, it keeps the precharge of phase A, FF.
//!
//! The accesses that leave the chip for the board (the cartridge, work RAM
//! and its echo) are compared as the board sees them (`BoardOp`): the
//! netlist's pins show a read's address as F ends and a write's address and
//! byte as /WR rises, and ceres's access is the CPU's where the address map
//! names the board (`board_op`). The board itself is the same on both sides
//! (Lean's `bus_side.Board`); here it answers every read with one byte, any
//! (`uniform_board`), which the netlist's read takes.
//!
//! The OAM DMA from the cartridge or work RAM has the external bus while it
//! runs (`dma_addr_ext`): its address on the pins, the read strobe low, and
//! the data pins on OAM's data lines. The board takes it as a read of the
//! address the pins show as G ends, where the DMA's write to OAM ends
//! (`mapping-dma-external-read`), and the DMA copies the byte the pins hold
//! then; ceres's DMA reads the same address of the board (`Gb::dma_read`).
//! A CPU access of the board in the same M-cycle is left out
//! (`dma_conflict`): the netlist's read takes 00 and its write's byte is the
//! DMA's, where ceres's read takes the DMA's byte and its write's byte is
//! the DMA's, `AND`ed with it from work RAM.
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

use alloc::vec;
use {
    super::{
        Hram,
        region::{Region, region},
        undecoded,
    },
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
        // The chip select's enable follows the core's request from C
        // (`NetClocks::outputs`), which it raised in the B before.
        cpu_ext_cs_en: mreq & ours,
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

/// The bus side's inputs with the OAM DMA's address on the external bus, if
/// it has it in the phase (`dma`).
pub(crate) const fn with_dma(i: BusInputs, dma: Option<u16>) -> BusInputs {
    let mut i = i;
    if let Some(addr) = dma {
        i.dma_addr_ext = true;
        i.dma_addr = addr;
    }
    i
}

/// What the board's devices (the cartridge, work RAM and its echo) take of
/// an M-cycle: a read of an address, a write of a byte to one, nothing, or
/// more than one of those.
#[derive(Clone, Copy)]
pub(crate) enum BoardOp {
    None,
    Read(u16),
    Write(u16, u8),
    Many,
}

/// Two board operations alike (Aeneas does not model a derived equality).
const fn same_op(net: BoardOp, ceres: BoardOp) -> bool {
    match (net, ceres) {
        (BoardOp::None, BoardOp::None) | (BoardOp::Many, BoardOp::Many) => true,
        (BoardOp::Read(at), BoardOp::Read(addr)) => at == addr,
        (BoardOp::Write(at, byte), BoardOp::Write(addr, val)) => (at == addr) & (byte == val),
        _ => false,
    }
}

/// `op`, then `next`: more than one if both are some.
const fn then_op(op: BoardOp, next: BoardOp) -> BoardOp {
    match op {
        BoardOp::None => next,
        BoardOp::Read(_) | BoardOp::Write(..) | BoardOp::Many => BoardOp::Many,
    }
}

/// The CPU's access as the board takes it: where the address map names the
/// cartridge or work RAM (`memory::region`), by the boot ROM's mapping.
pub(crate) const fn board_op(access: Access, mapped: bool) -> BoardOp {
    match access {
        Access::None => BoardOp::None,
        Access::Read(addr) => match region(addr, mapped) {
            Region::Cartridge | Region::WorkRam => BoardOp::Read(addr),
            _ => BoardOp::None,
        },
        Access::Write(addr, val) => match region(addr, mapped) {
            Region::Cartridge | Region::WorkRam => BoardOp::Write(addr, val),
            _ => BoardOp::None,
        },
    }
}

/// The pins address the board's devices: the cartridge's ROM (A15 low), or
/// what the chip select enables (the cartridge's RAM, work RAM).
const fn addressed(pins: BusPins) -> bool {
    (pins.a & 0x8000 == 0) | !pins.cs_n
}

/// A board whose devices answer every read with `byte`: what the chip takes
/// of a read is what the board drives (`step_agrees`), whatever it is.
pub(crate) fn uniform_board(byte: u8) -> NetBoard {
    NetBoard {
        work_ram: vec![byte; 0x2000],
        cartridge: Cartridge {
            // A ROM of one byte: its reads wrap.
            rom: vec![byte; 1],
            ram: vec![byte; 0x2000],
            mbc: Mbc::None,
            has_ram: true,
            enabled: false,
            rom_bank: 1,
            ram_bank: 0,
            mode: false,
        },
    }
}

/// One phase of the netlist's M-cycle, the DMA's address on the pins if
/// `dma`: what the bus side drives on the chip's data bus, or the precharge;
/// what the board took so far (`op`): a write as /WR rises, with the pins as
/// they were, a CPU read as F ends, the last phase whose data pins the read
/// latches take, where no DMA has the pins, and the DMA's read as G ends; and
/// the data pins then, the DMA's byte.
#[expect(
    clippy::too_many_arguments,
    reason = "the phase's inputs, as Aeneas takes them"
)]
fn net_phase(
    net: &mut NetBus,
    board: &mut NetBoard,
    phase: Phase,
    access: Access,
    mreq: bool,
    dma: Option<u16>,
    image: &Image,
    op: BoardOp,
) -> (u8, BoardOp, u8) {
    let before = net.before.pins;
    let out = net.phase(&with_dma(inputs(phase, access, mreq), dma), board, image);
    let mut op = op;
    if !before.wr_n & out.pins.wr_n & addressed(before) {
        op = then_op(op, BoardOp::Write(before.a, before.d));
    }
    let reads = match access {
        Access::Read(_) => true,
        Access::None | Access::Write(..) => false,
    };
    // With the DMA on the pins, they show its address, not the CPU's.
    if matches!(phase, Phase::F) & reads & dma.is_none() & addressed(out.pins) & !out.pins.rd_n {
        op = then_op(op, BoardOp::Read(out.pins.a));
    }
    if matches!(phase, Phase::G) & dma.is_some() & addressed(out.pins) & !out.pins.rd_n {
        op = then_op(op, BoardOp::Read(out.pins.a));
    }
    (out.data_out.unwrap_or(0xFF), op, out.pins.d)
}

/// The netlist's M-cycle, from E to D, on `board`, the OAM DMA on the
/// external bus before the A edge at `dma_before` and after it at
/// `dma_after`: the read as H has it, what the board took of it, and the
/// data pins as G ends, the byte the DMA copies if it runs before A.
pub(crate) fn net_m_cycle(
    net: &mut NetBus,
    board: &mut NetBoard,
    access: Access,
    dma_before: Option<u16>,
    dma_after: Option<u16>,
    image: &Image,
) -> (Option<u8>, BoardOp, u8) {
    let mreq = leaves(access, !net.unmapped);
    let (_, op, _) = net_phase(
        net,
        board,
        Phase::E,
        access,
        mreq,
        dma_before,
        image,
        BoardOp::None,
    );
    let (_, op, _) = net_phase(net, board, Phase::F, access, mreq, dma_before, image, op);
    let (_, op, pins) = net_phase(net, board, Phase::G, access, mreq, dma_before, image, op);
    let (held, op, _) = net_phase(net, board, Phase::H, access, mreq, dma_before, image, op);
    let (_, op, _) = net_phase(net, board, Phase::A, access, mreq, dma_after, image, op);
    let (_, op, _) = net_phase(net, board, Phase::B, access, mreq, dma_after, image, op);
    let (_, op, _) = net_phase(net, board, Phase::C, access, mreq, dma_after, image, op);
    let (_, op, _) = net_phase(net, board, Phase::D, access, mreq, dma_after, image, op);
    let read = match access {
        Access::Read(_) => Some(held),
        Access::None | Access::Write(..) => None,
    };
    (read, op, pins)
}

/// The netlist's M-cycle as the Lean proofs take it: on a board that answers
/// FF, which only the external bus's latches keep (`related` leaves them
/// free); the board's own answer is the board's block's.
pub(crate) fn net_bus(
    net: &mut NetBus,
    access: Access,
    dma_before: Option<u16>,
    dma_after: Option<u16>,
    image: &Image,
) -> (Option<u8>, BoardOp) {
    let mut board = uniform_board(0xFF);
    let (read, op, _) = net_m_cycle(net, &mut board, access, dma_before, dma_after, image);
    (read, op)
}

/// What the board takes of ceres's M-cycle: the CPU's access where the
/// address map names the board, and its OAM DMA's read of `dma`, the
/// address the netlist's pins show (`Gb::dma_read`; its echo of work RAM
/// past E000 is the board's, and its read of the boot ROM while mapped is
/// left out, fact `dma-reads-boot-rom`).
pub(crate) const fn ceres_op(access: Access, mapped: bool, dma: Option<u16>) -> BoardOp {
    let cpu = board_op(access, mapped);
    match dma {
        Some(addr) => then_op(cpu, BoardOp::Read(addr)),
        None => cpu,
    }
}

/// A CPU access of the board while the OAM DMA has the external bus: left
/// out (the netlist's read takes 00, fact `dma-reads-external-bus-held`, and
/// both sides' write is the DMA's byte, which ceres ANDs from work RAM).
pub(crate) const fn dma_conflict(access: Access, mapped: bool, dma: Option<u16>) -> bool {
    let cpu = match board_op(access, mapped) {
        BoardOp::None => false,
        BoardOp::Read(_) | BoardOp::Write(..) | BoardOp::Many => true,
    };
    cpu & dma.is_some()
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
        & (net.serial.count < 0x10)
}

/// From every related pair, an M-cycle with any access and any OAM DMA on
/// the external bus (`dma_before`, `dma_after`: its address before the A
/// edge and after, outside VRAM) leaves the pair related, gives the same
/// read if it is the bus side's, and, but where the CPU's access of the
/// board meets the DMA's (`dma_conflict`), gives the board the same
/// operation: the CPU's access where it leaves the chip for the cartridge or
/// work RAM, and the DMA's read; and a read of the board, the CPU's or the
/// DMA's, takes what the board drives, any `byte`. Kani proves it true for
/// every argument (`memory::bisim::netlist_bus_side`).
pub(crate) fn step_agrees(
    net: NetBus,
    ceres: CeresBus,
    image: Image,
    access: Access,
    dma_before: Option<u16>,
    dma_after: Option<u16>,
    byte: u8,
) -> bool {
    if related(&net, &ceres) {
        let ours = in_scope(access, ceres.mapped);
        let conflict = dma_conflict(access, ceres.mapped, dma_before);
        let op = ceres_op(access, ceres.mapped, dma_before);
        let cpu_board_read = match board_op(access, ceres.mapped) {
            BoardOp::Read(_) => true,
            BoardOp::None | BoardOp::Write(..) | BoardOp::Many => false,
        };
        let mut net = net;
        let mut ceres = ceres;
        let mut board = uniform_board(byte);
        let (net_read, net_op, copied) =
            net_m_cycle(&mut net, &mut board, access, dma_before, dma_after, &image);
        let ceres_read = ceres_m_cycle(&mut ceres, access, &image);
        let dma_read = dma_before.is_some();
        (!ours | same_read(net_read, ceres_read))
            & (conflict | same_op(net_op, op))
            & (conflict | !cpu_board_read | same_read(net_read, Some(byte)))
            & (conflict | !dma_read | (copied == byte))
            & related(&net, &ceres)
    } else {
        true
    }
}
