//! The OAM DMA as the PPU sees it: fields of the PPU's bus that the machine
//! sets (`set_dma_state`, `set_dma_lookahead`, `write_oam_by_dma`) and the
//! PPU reads in its memories' hooks and the object search alone. The line's
//! glue takes them as they are with no DMA; a claim on a dot beside one puts
//! them in, runs the dot, and puts back what was there (`vblank::
//! vblank_agrees`, `hblank::hblank_agrees`).

#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the claims (Charon takes them)"
    )
)]

use super::super::super::Ppu;
use crate::memory::{DmaPhase, VRAM_START};

/// What the PPU sees of the OAM DMA (`PpuBus`): where it is, and runs or
/// not; the byte it copied last; the same after the chunk the PPU is
/// running, and what is left of it; its source, and whether it is part-way
/// through a byte.
#[derive(Clone, Copy)]
pub(crate) struct DmaSeen {
    pub phase: DmaPhase,
    pub runs: bool,
    pub byte: u8,
    pub phase_next: DmaPhase,
    pub runs_next: bool,
    pub byte_next: Option<u8>,
    pub chunk_left: i32,
    pub src: u16,
    pub modulo: bool,
}

/// What the PPU sees of the DMA.
pub(crate) const fn seen_dma(dmg: &Ppu) -> DmaSeen {
    let bus = &dmg.core().d.bus;
    DmaSeen {
        phase: bus.dma_phase,
        runs: bus.dma_runs,
        byte: bus.dma_byte,
        phase_next: bus.dma_phase_next,
        runs_next: bus.dma_runs_next,
        byte_next: bus.dma_byte_next,
        chunk_left: bus.chunk_left,
        src: bus.dma_src,
        modulo: bus.dma_modulo,
    }
}

/// The PPU with another DMA.
pub(crate) const fn put_dma(dmg: &mut Ppu, dma: DmaSeen) {
    let bus = &mut dmg.core_mut().d.bus;
    bus.dma_phase = dma.phase;
    bus.dma_runs = dma.runs;
    bus.dma_byte = dma.byte;
    bus.dma_phase_next = dma.phase_next;
    bus.dma_runs_next = dma.runs_next;
    bus.dma_byte_next = dma.byte_next;
    bus.chunk_left = dma.chunk_left;
    bus.dma_src = dma.src;
    bus.dma_modulo = dma.modulo;
}

/// Two phases alike (Aeneas does not model a derived `PartialEq`).
const fn same_phase(a: DmaPhase, b: DmaPhase) -> bool {
    match (a, b) {
        (DmaPhase::Idle, DmaPhase::Idle)
        | (DmaPhase::StartUp, DmaPhase::StartUp)
        | (DmaPhase::Last, DmaPhase::Last) => true,
        (DmaPhase::Copy { next: a }, DmaPhase::Copy { next: b }) => a == b,
        _ => false,
    }
}

/// Two bytes alike, if there are any.
const fn same_byte(a: Option<u8>, b: Option<u8>) -> bool {
    match (a, b) {
        (Some(a), Some(b)) => a == b,
        (None, None) => true,
        _ => false,
    }
}

/// Two DMAs alike.
pub(crate) const fn same_dma(a: DmaSeen, b: DmaSeen) -> bool {
    same_phase(a.phase, b.phase)
        & (a.runs == b.runs)
        & (a.byte == b.byte)
        & same_phase(a.phase_next, b.phase_next)
        & (a.runs_next == b.runs_next)
        & same_byte(a.byte_next, b.byte_next)
        & (a.chunk_left == b.chunk_left)
        & (a.src == b.src)
        & (a.modulo == b.modulo)
}

/// A DMA from VRAM that has written a byte: the PPU's VRAM reads beside it
/// read the DMA's address and write OAM (`PpuCore::vram_read`,
/// `dma-from-vram-fetch-address`), which mode 3's hooks, and the stubs the
/// glue's harnesses put in their place, do not have.
pub(crate) const fn from_vram(dma: DmaSeen) -> bool {
    let copying = match dma.phase.written() {
        Some(_) => true,
        None => false,
    };
    copying & (dma.src & 0xE000 == VRAM_START)
}

/// A DMA's phase within OAM, as the DMA's relation holds it
/// (`memory::dma::relation`: a copy's next byte short of OAM's end): the
/// PPU's OAM reads beside it read the DMA's row (`PpuCore::oam_read`).
pub(crate) const fn in_oam(dma: DmaSeen) -> bool {
    match dma.phase {
        DmaPhase::Copy { next } => next < 160,
        _ => true,
    }
}
