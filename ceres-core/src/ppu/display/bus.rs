//! The PPU's own memory accesses, which fight the OAM DMA and the HDMA for
//! the bus, and the locks that keep the CPU out of the memory the PPU uses.

use {
    super::{VRAM_BANK1, VRAM_OFFSET_MASK},
    crate::{
        memory::{DmaPhase, VRAM_START},
        ppu::{Ppu, PpuCore},
    },
};

/// What the PPU sees of the DMA and HDMA, and of STOP mode.
#[expect(clippy::struct_excessive_bools, reason = "Independent bus states")]
#[derive(Clone)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(super) struct PpuBus {
    /// Where the OAM DMA is, and whether it runs (`Dma::runs`).
    pub dma_phase: DmaPhase,
    pub dma_runs: bool,
    /// The byte the OAM DMA copied last, which its data lines carry until
    /// the next (on the DMG, OAM's latches take it while the DMA runs).
    pub dma_byte: u8,
    /// Where it will be once the T-cycles the PPU is running are accounted
    /// for (the DMA catches up after the PPU).
    pub dma_phase_next: DmaPhase,
    /// Whether it runs then, and the byte it copies last in that chunk, if
    /// it copies one.
    pub dma_runs_next: bool,
    pub dma_byte_next: Option<u8>,
    /// T-cycles of that chunk still to run after the current one.
    pub chunk_left: i32,
    /// Address the OAM DMA reads next.
    pub dma_src: u16,
    /// The OAM DMA is part-way through a byte (`dma_cycles_modulo != 0`).
    pub dma_modulo: bool,
    /// An HDMA burst is running and the byte it reads next.
    pub hdma_in_progress: bool,
    pub hdma_src: u16,
    /// VRAM address the PPU read while an HDMA burst ran (0xFFFF: none).
    pub addr_for_hdma_conflict: u16,
    /// The PPU and an OAM DMA from VRAM fought over the bus in this byte.
    pub dma_ppu_vram_conflict: bool,
    pub dma_ppu_vram_conflict_addr: u16,
    /// In STOP mode the PPU's own accesses are blocked (SameBoy's `*_ppu_blocked`).
    pub oam_ppu_blocked: bool,
    pub vram_ppu_blocked: bool,
    pub cgb_palettes_ppu_blocked: bool,
    /// The CPU is halted or stopped.
    pub cpu_idle: bool,
}

impl Default for PpuBus {
    fn default() -> Self {
        Self {
            dma_phase: DmaPhase::Idle,
            dma_runs: false,
            dma_byte: 0xFF,
            dma_phase_next: DmaPhase::Idle,
            dma_runs_next: false,
            dma_byte_next: None,
            chunk_left: 0,
            dma_src: 0,
            dma_modulo: false,
            hdma_in_progress: false,
            hdma_src: 0,
            addr_for_hdma_conflict: 0xFFFF,
            dma_ppu_vram_conflict: false,
            dma_ppu_vram_conflict_addr: 0,
            oam_ppu_blocked: false,
            vram_ppu_blocked: false,
            cgb_palettes_ppu_blocked: false,
            cpu_idle: false,
        }
    }
}

/// What the PPU's VRAM reads in a dot write beyond the value they read: the
/// address the HDMA conflicts with, the CGB's fight with an OAM DMA from
/// VRAM, and the byte such a DMA leaves in OAM. The reads write nothing
/// (`PpuCore::vram_read` takes `&self`); the dot gathers these, a read later
/// in it sees them (`vram_read`, `oam_read_seeing`), and the PPU applies
/// them after it (`PpuCore::apply_reads`), before anything else reads them.
#[derive(Clone, Copy)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(super) struct ReadOutputs {
    /// The VRAM address read while an HDMA burst ran (the last of the dot).
    pub hdma_conflict: Option<u16>,
    /// On the CGB, the address and the flag of the PPU's fight with an OAM
    /// DMA from VRAM, as the dot's last read left them.
    pub dma_conflict: Option<(u16, bool)>,
    /// The OAM byte, at its index, a read beside a DMA from VRAM wrote.
    pub oam: Option<(usize, u8)>,
}

impl ReadOutputs {
    /// No read wrote anything (`Default`'s, written out for Aeneas).
    pub(super) const NONE: Self = Self {
        hdma_conflict: None,
        dma_conflict: None,
        oam: None,
    };
}

/// CPU-visible access blocking, as the state machine has it (`locks.rs`).
#[expect(
    clippy::struct_excessive_bools,
    reason = "One lock per memory and direction"
)]
#[derive(Clone, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary, PartialEq))]
pub(crate) struct CpuAccess {
    pub oam_read_blocked: bool,
    pub oam_write_blocked: bool,
    pub vram_read_blocked: bool,
    pub vram_write_blocked: bool,
    pub cgb_palettes_blocked: bool,
}

impl PpuCore {
    /// VRAM at `address` (0x2000.. is bank 1), no bus conflicts.
    pub(super) const fn vram_raw(&self, address: u16) -> u8 {
        if address >= VRAM_BANK1 {
            self.vram.vram_at_bank(address - VRAM_BANK1, 1)
        } else {
            self.vram.vram_at_bank(address, 0)
        }
    }

    /// The PPU's VRAM read (SameBoy's `vram_read`): blocked in STOP mode, and
    /// it fights the HDMA and an OAM DMA that reads VRAM for the bus. What
    /// the fights write goes to `out` (`ReadOutputs`), which it reads too.
    pub(super) fn vram_read(&self, address: u16, out: &mut ReadOutputs) -> u8 {
        if self.d.bus.vram_ppu_blocked {
            return 0xFF;
        }
        let mut address = address;
        if self.d.bus.hdma_in_progress {
            out.hdma_conflict = Some(address);
            return 0;
        }
        if let Some(written) = self.d.bus.dma_phase.written()
            && self.d.bus.dma_src & 0xE000 == VRAM_START
        {
            // DMAing from VRAM!
            // @fact dma-from-vram-fetch-address
            let offset = 1 - u16::from(self.d.bus.cpu_idle);
            let (conflict, conflict_addr) = match out.dma_conflict {
                Some((left, conflict)) => (conflict, left),
                None => (
                    self.d.bus.dma_ppu_vram_conflict,
                    self.d.bus.dma_ppu_vram_conflict_addr,
                ),
            };
            if self.is_cgb_hardware() {
                if conflict {
                    address = (conflict_addr & VRAM_OFFSET_MASK) | (address & VRAM_BANK1);
                } else if self.d.bus.dma_modulo && !self.d.bus.cpu_idle {
                    address &= VRAM_BANK1;
                    address |= self.d.bus.dma_src.wrapping_sub(offset) & VRAM_OFFSET_MASK;
                } else {
                    address &=
                        VRAM_BANK1 | (self.d.bus.dma_src.wrapping_sub(offset) & VRAM_OFFSET_MASK);
                    out.dma_conflict = Some((address, !self.d.bus.cpu_idle));
                }
            } else {
                address |= self.d.bus.dma_src.wrapping_sub(offset) & VRAM_OFFSET_MASK;
            }
            let bank = u16::from(self.vram.read_vbk() & 1) * VRAM_BANK1;
            let value = self.vram_raw((address & VRAM_OFFSET_MASK) | bank);
            let index = usize::from(written - u8::from(!self.d.bus.cpu_idle));
            out.oam = Some((index, value));
        }
        self.vram_raw(address)
    }

    /// What the dot's reads wrote (`ReadOutputs`), after it.
    pub(super) fn apply_reads(&mut self, out: ReadOutputs) {
        if let Some(address) = out.hdma_conflict {
            self.d.bus.addr_for_hdma_conflict = address;
        }
        if let Some((address, conflict)) = out.dma_conflict {
            self.d.bus.dma_ppu_vram_conflict_addr = address;
            self.d.bus.dma_ppu_vram_conflict = conflict;
        }
        if let Some((index, value)) = out.oam
            && let Some(byte) = self.oam.bytes_mut().get_mut(index)
        {
            *byte = value;
        }
    }

    /// The OAM DMA's state, as the PPU sees it.
    pub(crate) const fn set_dma_state(
        &mut self,
        phase: DmaPhase,
        runs: bool,
        src: u16,
        modulo: bool,
    ) {
        self.d.bus.dma_phase = phase;
        self.d.bus.dma_runs = runs;
        self.d.bus.dma_src = src;
        self.d.bus.dma_modulo = modulo;
    }

    /// The OAM DMA copied `val` (see `dma_byte`).
    pub(in crate::ppu) const fn set_dma_byte(&mut self, val: u8) {
        self.d.bus.dma_byte = val;
    }

    /// The PPU is about to run `cycles` T-cycles, after which the OAM DMA
    /// will have reached `phase_next`, running then or not (`runs_next`),
    /// having copied `byte_next` last if it copied a byte.
    pub(crate) const fn set_dma_lookahead(
        &mut self,
        phase_next: DmaPhase,
        runs_next: bool,
        byte_next: Option<u8>,
        cycles: i32,
    ) {
        self.d.bus.dma_phase_next = phase_next;
        self.d.bus.dma_runs_next = runs_next;
        self.d.bus.dma_byte_next = byte_next;
        self.d.bus.chunk_left = cycles;
    }

    /// One T-cycle of the chunk set by `set_dma_lookahead` is about to run.
    pub(in crate::ppu) const fn count_chunk_cycle(&mut self) {
        self.d.bus.chunk_left -= 1;
    }

    /// A new DMA byte starts: the bus fight of the last one is over.
    pub(crate) const fn clear_dma_vram_conflict(&mut self) {
        self.d.bus.dma_ppu_vram_conflict = false;
    }

    /// An HDMA burst starts (`true`) or ends; `src` is the byte it reads next.
    pub(crate) const fn set_hdma_state(&mut self, in_progress: bool, src: u16) {
        self.d.bus.hdma_in_progress = in_progress;
        self.d.bus.hdma_src = src;
        if in_progress {
            self.d.bus.addr_for_hdma_conflict = 0xFFFF;
        }
    }

    /// The VRAM address the PPU read during the last HDMA byte, if it did.
    pub(crate) const fn take_hdma_conflict_addr(&mut self) -> Option<u16> {
        let addr = self.d.bus.addr_for_hdma_conflict;
        self.d.bus.addr_for_hdma_conflict = 0xFFFF;
        if addr == 0xFFFF { None } else { Some(addr) }
    }

    pub(crate) const fn set_cpu_idle(&mut self, idle: bool) {
        self.d.bus.cpu_idle = idle;
    }
}

impl Ppu {
    /// STOP: the PPU's accesses are blocked (unless the CPU's already were).
    pub(crate) const fn block_ppu_accesses(&mut self, blocked: bool) {
        let locks = self.cpu_locks();
        self.core.d.bus.oam_ppu_blocked = blocked && !locks.oam_read_blocked;
        self.core.d.bus.vram_ppu_blocked = blocked && !locks.vram_read_blocked;
        self.core.d.bus.cgb_palettes_ppu_blocked = blocked && !locks.cgb_palettes_blocked;
    }

    // CPU-visible memory access, gated by the locks.

    #[must_use]
    pub(crate) const fn vram_read_blocked(&self) -> bool {
        self.core
            .cgb_c_vram_blocked(self.cpu_locks().vram_read_blocked)
    }

    #[must_use]
    pub(crate) const fn vram_write_blocked(&self) -> bool {
        self.core
            .cgb_c_vram_blocked(self.cpu_locks().vram_write_blocked)
    }

    #[must_use]
    pub(crate) const fn oam_read_blocked(&self) -> bool {
        self.cpu_locks().oam_read_blocked
    }
}
