//! What the CPU saw of the PPU (the `debug` feature): its LCD interrupt
//! requests, its STAT and LYC writes and the values STAT and LY reads
//! returned, each with where the display and the timing unit were; and what
//! the pixel pipeline did: the pixels it pushed and the tile fetches it
//! began; and the CPU's accesses to VRAM and OAM, with where the locks on
//! them changed.

use crate::interrupts::Interrupts;
use alloc::vec::Vec;
use {
    super::{LCDC_ON_B, Ppu, PpuCore},
    core::mem,
};

/// What happened.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub enum PpuEventKind {
    /// The PPU requested the LCD (STAT) interrupt.
    LcdInterrupt,
    /// The CPU read STAT and got this value.
    StatRead(u8),
    /// The CPU read LY and got this value.
    LyRead(u8),
    /// The CPU wrote this value to LCDC (`0xFF40`), STAT (`0xFF41`), LYC
    /// (`0xFF45`), SCY (`0xFF42`), SCX (`0xFF43`), BGP (`0xFF47`) or
    /// WX (`0xFF4B`).
    Write { addr: u16, value: u8 },
    /// The pipeline pushed the pixel of column `x` to the LCD.
    Pixel { x: u8 },
    /// The background fetcher began a tile: the window's or the background's.
    TileFetch { window: bool },
    /// The CPU read VRAM at `addr` and got `value`; the read lock was on.
    VramRead { addr: u16, value: u8, locked: bool },
    /// The CPU wrote `value` to VRAM at `addr`; the write lock was on.
    VramWrite { addr: u16, value: u8, locked: bool },
    /// The locks on the CPU's VRAM reads and writes became these (as the
    /// half dot ran).
    VramLocks { read: bool, write: bool },
    /// The CPU read OAM at `addr` (below FEA0) and got `value`; ceres's
    /// locks held it off, an OAM DMA did.
    OamRead {
        addr: u16,
        value: u8,
        locked: bool,
        dma: bool,
    },
    /// The CPU wrote `value` to OAM at `addr` (below FEA0); ceres's lock
    /// held it off, an OAM DMA did.
    OamWrite {
        addr: u16,
        value: u8,
        locked: bool,
        dma: bool,
    },
    /// The locks on the CPU's OAM reads and writes became these (as the half
    /// dot ran).
    OamLocks { read: bool, write: bool },
    /// Mode 3 ended for the timing unit: its HBlank gate rises in the next
    /// half dot.
    Mode3End,
}

/// An event and where the display was.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub struct PpuEvent {
    /// Half dots the display has run since power on.
    pub unit: u64,
    /// The line the display was on.
    pub line: u8,
    /// Dots since the line began.
    pub line_clock: i32,
    /// The event came in the second half of the dot.
    pub second_half: bool,
    /// The line and half dot on the timing unit's clock (`timing.rs`).
    pub timing_line: u8,
    pub timing_h: i32,
    /// The CPU ran at double speed.
    pub double_speed: bool,
    pub kind: PpuEventKind,
}

#[derive(Default)]
#[cfg_attr(any(kani, test), derive(Clone))]
pub(super) struct Trace {
    enabled: bool,
    events: Vec<PpuEvent>,
    unit: u64,
    /// `Interrupts::lcd_requests` when last looked at.
    lcd_requests: u32,
    /// The VRAM and OAM locks when last looked at.
    vram_locks: (bool, bool),
    oam_locks: (bool, bool),
}

impl PpuCore {
    /// Where the display is, for a debugger.
    pub(crate) const fn debug_state(&self) -> crate::PpuState {
        let clock = self.timing_position();
        crate::PpuState {
            lcd_on: self.lcdc & LCDC_ON_B != 0,
            mode: self.mode() as u8,
            line: clock.line,
            half_dot: clock.half_dot,
            pipeline_line: self.d.current_line(),
            double_speed: self.double_speed(),
        }
    }

    /// The events recorded since the last call.
    pub(crate) fn take_trace(&mut self) -> Vec<PpuEvent> {
        mem::take(&mut self.trace.events)
    }

    fn record(&mut self, kind: PpuEventKind) {
        if !self.trace.enabled {
            return;
        }
        let clock = self.timing_position();
        self.trace.events.push(PpuEvent {
            unit: self.trace.unit,
            line: self.d.current_line(),
            line_clock: self.d.line_clock(),
            second_half: !self.d.half_dot(),
            timing_line: clock.line,
            timing_h: clock.half_dot,
            double_speed: self.double_speed(),
            kind,
        });
    }

    /// Records the LCD interrupt requests made since the last look.
    pub(super) fn trace_requests(&mut self, ints: &Interrupts) {
        let requests = ints.lcd_requests();
        for _ in 0..requests.wrapping_sub(self.trace.lcd_requests) {
            self.record(PpuEventKind::LcdInterrupt);
        }
        self.trace.lcd_requests = requests;
    }

    /// The pipeline pushed the pixel of column `x`.
    pub(super) fn trace_pixel(&mut self, x: u8) {
        self.record(PpuEventKind::Pixel { x });
    }

    /// The background fetcher began a tile.
    pub(super) fn trace_tile_fetch(&mut self, window: bool) {
        self.record(PpuEventKind::TileFetch { window });
    }

    /// The CPU wrote `value` to LCDC, SCY, SCX, STAT, BGP, LYC or WX.
    pub(super) fn trace_write(&mut self, addr: u16, value: u8) {
        self.record(PpuEventKind::Write { addr, value });
    }
}

impl Ppu {
    /// Starts recording events, or stops and forgets them. The requests and
    /// locks seen until now are those an event is a change from.
    pub(crate) fn set_trace(&mut self, enabled: bool, ints: &Interrupts) {
        self.trace.enabled = enabled;
        self.trace.events.clear();
        self.trace.lcd_requests = ints.lcd_requests();
        self.trace.vram_locks = (self.vram_read_blocked(), self.vram_write_blocked());
        let locks = self.cpu_locks();
        self.trace.oam_locks = (locks.oam_read_blocked, locks.oam_write_blocked);
    }

    /// A display unit ran. While the trace is off it only counts: what it
    /// would look at costs a lock lookup a unit (`cpu_locks`).
    pub(super) fn trace_unit(&mut self, ints: &Interrupts) {
        self.trace.unit += 1;
        if !self.trace.enabled {
            return;
        }
        self.trace_requests(ints);
        if self.timing_mode3_ending() {
            self.record(PpuEventKind::Mode3End);
        }
        let vram = (self.vram_read_blocked(), self.vram_write_blocked());
        if vram != self.trace.vram_locks {
            self.trace.vram_locks = vram;
            self.record(PpuEventKind::VramLocks {
                read: vram.0,
                write: vram.1,
            });
        }
        let locks = self.cpu_locks();
        let oam = (locks.oam_read_blocked, locks.oam_write_blocked);
        if oam != self.trace.oam_locks {
            self.trace.oam_locks = oam;
            self.record(PpuEventKind::OamLocks {
                read: oam.0,
                write: oam.1,
            });
        }
    }

    /// The CPU read `value` from STAT, LY or VRAM.
    pub(crate) fn trace_read(&mut self, addr: u16, value: u8) {
        match addr {
            0x8000..=0x9FFF => {
                let locked = self.vram_read_blocked();
                self.record(PpuEventKind::VramRead {
                    addr,
                    value,
                    locked,
                });
            }
            0xFF41 => self.record(PpuEventKind::StatRead(value)),
            0xFF44 => self.record(PpuEventKind::LyRead(value)),
            _ => {}
        }
    }

    /// The CPU is writing `value` to VRAM at `addr`.
    pub(crate) fn trace_vram_write(&mut self, addr: u16, value: u8) {
        let locked = self.vram_write_blocked();
        self.record(PpuEventKind::VramWrite {
            addr,
            value,
            locked,
        });
    }

    /// The CPU read `value` from OAM at `addr`, below FEA0; an OAM DMA held
    /// OAM (`dma`). Ceres's locks did as `cpu_read_oam_area` has them.
    pub(crate) fn trace_oam_read(&mut self, addr: u16, value: u8, dma: bool) {
        let locks = self.cpu_locks();
        let locked = locks.oam_read_blocked || locks.oam_write_blocked && !self.is_cgb_hardware();
        self.record(PpuEventKind::OamRead {
            addr,
            value,
            locked,
            dma,
        });
    }

    /// The CPU is writing `value` to OAM at `addr`, below FEA0; an OAM DMA
    /// holds OAM (`dma`). Ceres's lock is as `cpu_write_oam_area` has it.
    pub(crate) fn trace_oam_write(&mut self, addr: u16, value: u8, dma: bool) {
        let locked = self.cgb_c_oam_write_blocked(self.cpu_locks().oam_write_blocked);
        self.record(PpuEventKind::OamWrite {
            addr,
            value,
            locked,
            dma,
        });
    }
}
