//! CPU access to OAM and the unusable area behind it, including the DMG
//! OAM corruption bug.
//!
//! Port of SameBoy's `GB_trigger_oam_bug*` and the OAM paths of its
//! `read_high_memory`/`write_high_memory`. The PPU walks OAM two bytes at a
//! time during mode 2; a CPU access (or an address placed on the bus by
//! `inc rr`, `push`, ...) to the OAM address range while that happens
//! corrupts the row being read. The CGB is not affected.

#![expect(
    clippy::many_single_char_names,
    reason = "The glitch functions name the bus values a, b, c, ... like SameBoy's"
)]

use super::{Ppu, PpuCore};
use crate::{
    Model,
    memory::{IO_START, OAM_START, UNUSABLE_START},
};

/// `accessed_oam_row` value used when the PPU is not walking OAM.
pub(super) const NO_ROW: u8 = 0xFF;

/// An address in OAM's range, 0xFE00 to 0xFEFF (Aeneas, lean/, takes no
/// ranges).
const fn in_oam_range(addr: u16) -> bool {
    OAM_START <= addr && addr < IO_START
}

const fn glitch(a: u16, b: u16, c: u16) -> u16 {
    ((a ^ c) & (b ^ c)) ^ c
}

const fn glitch_read(a: u16, b: u16, c: u16) -> u16 {
    b | (a & c)
}

const fn glitch_read_secondary(a: u16, b: u16, c: u16, d: u16) -> u16 {
    (b & (a | c | d)) | (a & c & d)
}

const fn glitch_tertiary_read_1(a: u16, b: u16, c: u16, d: u16, e: u16) -> u16 {
    c | (a & b & d & e)
}

const fn glitch_tertiary_read_2(a: u16, b: u16, c: u16, d: u16, e: u16) -> u16 {
    (c & (a | b | d | e)) | (a & b & d & e)
}

const fn glitch_tertiary_read_3(a: u16, b: u16, c: u16, d: u16, e: u16) -> u16 {
    (c & (a | b | d | e)) | (b & d & e)
}

/// Which of the tertiary read glitches a row takes (Aeneas, lean/, takes
/// no function pointers).
#[derive(Clone, Copy)]
enum Tertiary {
    One,
    Two,
    Three,
}

const fn glitch_tertiary_read(op: Tertiary, a: u16, b: u16, c: u16, d: u16, e: u16) -> u16 {
    match op {
        Tertiary::One => glitch_tertiary_read_1(a, b, c, d, e),
        Tertiary::Two => glitch_tertiary_read_2(a, b, c, d, e),
        Tertiary::Three => glitch_tertiary_read_3(a, b, c, d, e),
    }
}

/// On some DMGs some of these cases are non-deterministic; like SameBoy this
/// models the ones that read back constant zeros.
#[expect(
    clippy::too_many_arguments,
    reason = "One argument per OAM word involved"
)]
const fn glitch_quaternary_read_dmg(
    _a: u16,
    b: u16,
    c: u16,
    d: u16,
    e: u16,
    f: u16,
    g: u16,
    h: u16,
) -> u16 {
    (e & (h | g | (!d & f) | c | b)) | (c & g & h)
}

#[expect(
    clippy::too_many_arguments,
    reason = "One argument per OAM word involved"
)]
const fn glitch_quaternary_read_sgb2(
    a: u16,
    b: u16,
    c: u16,
    _d: u16,
    e: u16,
    f: u16,
    g: u16,
    h: u16,
) -> u16 {
    (e & (h | g | c | (a & b))) | ((c & g & h) & (b | a | !f))
}

/// The quaternary read glitch, the SGB2's or the DMG's.
#[expect(
    clippy::too_many_arguments,
    reason = "One argument per OAM word involved"
)]
const fn glitch_quaternary_read(
    sgb2: bool,
    a: u16,
    b: u16,
    c: u16,
    d: u16,
    e: u16,
    f: u16,
    g: u16,
    h: u16,
) -> u16 {
    if sgb2 {
        glitch_quaternary_read_sgb2(a, b, c, d, e, f, g, h)
    } else {
        glitch_quaternary_read_dmg(a, b, c, d, e, f, g, h)
    }
}

impl PpuCore {
    /// OAM byte; the corruption can touch the row right after OAM (row
    /// 0xA0), which is memory outside OAM (unobservable on the DMG): reads
    /// there yield 0 and writes are dropped.
    const fn oam_byte(&self, index: usize) -> u8 {
        // Bounds checked by hand: Aeneas (lean/) takes no Option methods.
        let bytes = self.oam.bytes();
        if index < bytes.len() { bytes[index] } else { 0 }
    }

    fn set_oam_byte(&mut self, index: usize, value: u8) {
        if let Some(byte) = self.oam.bytes_mut().get_mut(index) {
            *byte = value;
        }
    }

    const fn oam_word(&self, index: usize) -> u16 {
        u16::from_le_bytes([self.oam_byte(index * 2), self.oam_byte(index * 2 + 1)])
    }

    fn set_oam_word(&mut self, index: usize, value: u16) {
        let [lo, hi] = value.to_le_bytes();
        self.set_oam_byte(index * 2, lo);
        self.set_oam_byte(index * 2 + 1, hi);
    }

    /// Copies `len` bytes inside OAM from `src` down to `dst` (`dst <= src`,
    /// so a forward copy is `copy_within`'s; Aeneas, lean/, takes no
    /// `copy_within`).
    fn copy_oam_bytes(&mut self, dst: usize, src: usize, len: usize) {
        for i in 0..len {
            let byte = self.oam.bytes()[src + i];
            self.oam.bytes_mut()[dst + i] = byte;
        }
    }

    /// Copies `len` bytes inside OAM.
    fn copy_oam_row(&mut self, dst: usize, src: usize) {
        for i in 0..8 {
            let byte = self.oam_byte(src + i);
            self.set_oam_byte(dst + i, byte);
        }
    }

    fn oam_bug_secondary_read(&mut self, row: usize) {
        if row < 0x98 {
            let base = row / 2;
            let value = glitch_read_secondary(
                self.oam_word(base - 8),
                self.oam_word(base - 4),
                self.oam_word(base),
                self.oam_word(base - 2),
            );
            self.set_oam_word(base - 4, value);
            self.copy_oam_row(row - 0x10, row - 0x08);
        }
    }

    fn oam_bug_quaternary_read(&mut self, row: usize, sgb2: bool) {
        if row < 0x98 {
            let base = row / 2;
            let value = glitch_quaternary_read(
                sgb2,
                self.oam_word(0),
                self.oam_word(base),
                self.oam_word(base - 2),
                self.oam_word(base - 3),
                self.oam_word(base - 4),
                self.oam_word(base - 7),
                self.oam_word(base - 8),
                self.oam_word(base - 16),
            );
            self.set_oam_word(base - 4, value);
            self.copy_oam_row(row - 0x10, row - 0x08);
            self.copy_oam_row(row - 0x20, row - 0x08);
        }
    }

    fn oam_bug_tertiary_read(&mut self, row: usize, op: Tertiary) {
        if row < 0x98 {
            let base = row / 2;
            let value = glitch_tertiary_read(
                op,
                self.oam_word(base),
                self.oam_word(base - 2),
                self.oam_word(base - 4),
                self.oam_word(base - 8),
                self.oam_word(base - 16),
            );
            self.set_oam_word(base - 4, value);
            self.copy_oam_row(row - 0x10, row - 0x08);
            self.copy_oam_row(row - 0x20, row - 0x08);
        }
    }

    /// `oam[a] = oam[b] = value` on 16-bit words, in C's right-to-left order.
    fn oam_word_pair(&mut self, first: usize, second: usize, value: u16) {
        self.set_oam_word(first, value);
        self.set_oam_word(second, value);
    }

    /// The model-specific contents of the unusable area behind OAM.
    pub(super) const fn read_unusable(&self, addr: u16) -> u8 {
        let low = (addr & 0xFF) as u8;
        match self.model {
            Model::CgbE | Model::Agb => (low & 0xF0) | (low >> 4),
            model => match unusable_index(model, low) {
                Some(i) => self.oam.extra()[i],
                None => 0,
            },
        }
    }

    const fn write_unusable(&mut self, addr: u16, val: u8) {
        if let Some(i) = unusable_index(self.model, (addr & 0xFF) as u8) {
            self.oam.extra_mut()[i] = val;
        }
    }
}

impl Ppu {
    /// Side-effect free view of the unusable area (for non-CPU readers).
    #[must_use]
    pub(crate) const fn peek_unusable(&self, addr: u16) -> u8 {
        let locks = self.cpu_locks();
        if locks.oam_read_blocked || locks.oam_write_blocked && !self.core.is_cgb_hardware() {
            0xFF
        } else {
            self.core.read_unusable(addr)
        }
    }

    /// The row the PPU is accessing, if the bug applies to it.
    #[expect(clippy::if_then_some_else_none, reason = "Aeneas takes no closures")]
    fn bug_row(&self) -> Option<usize> {
        let row = self.accessed_oam_row();
        if row != NO_ROW && row >= 8 {
            Some(usize::from(row))
        } else {
            None
        }
    }

    /// The "write" corruption: an address in OAM range was put on the bus
    /// (writes, `inc rr`, `push`, ...).
    pub(crate) fn trigger_oam_bug(&mut self, addr: u16) {
        if self.is_cgb_hardware() || !in_oam_range(addr) {
            return;
        }
        let Some(row) = self.bug_row() else {
            return;
        };
        let base = row / 2;
        let value = glitch(
            self.oam_word(base),
            self.oam_word(base - 4),
            self.oam_word(base - 2),
        );
        self.set_oam_word(base, value);
        for i in 2..8 {
            let byte = self.oam_byte(row - 8 + i);
            self.set_oam_byte(row + i, byte);
        }
    }

    /// The "read" corruption: a CPU read of OAM while the PPU owns it.
    pub(crate) fn trigger_oam_bug_read(&mut self, addr: u16) {
        if self.is_cgb_hardware() || !in_oam_range(addr) {
            return;
        }
        let Some(row) = self.bug_row() else {
            return;
        };

        if row & 0x18 == 0x10 {
            self.oam_bug_secondary_read(row);
        } else if row & 0x18 == 0x00 {
            // Everything in this case is extremely revision and instance
            // specific.
            if self.model == Model::Mgb {
                self.oam_bug_tertiary_read(row, Tertiary::Three);
            } else if row == 0x40 {
                let sgb2 = self.model == Model::Sgb2;
                self.oam_bug_quaternary_read(row, sgb2);
            } else if self.model != Model::Sgb2 {
                let op = match row {
                    0x20 => Tertiary::Two,
                    0x60 => Tertiary::Three,
                    _ => Tertiary::One,
                };
                self.oam_bug_tertiary_read(row, op);
            } else {
                self.oam_bug_tertiary_read(row, Tertiary::Two);
            }
        } else {
            let base = row / 2;
            let value = glitch_read(
                self.oam_word(base),
                self.oam_word(base - 4),
                self.oam_word(base - 2),
            );
            self.set_oam_word(base - 4, value);
            self.set_oam_word(base, value);
        }

        self.copy_oam_row(row, row - 8);
        if row == 0x80 || (self.model == Model::Mgb && row == 0x40) {
            self.copy_oam_row(0, row);
        }
    }

    /// Corruption caused by reading OAM during the dots where only reads are
    /// blocked (the PPU is on the first or the last row).
    fn oam_read_row_corruption(&mut self, addr: u16) {
        if addr >= UNUSABLE_START {
            return;
        }
        let low = usize::from(addr & 0xFF);
        match self.accessed_oam_row() {
            0 => {
                let value = glitch_read(
                    self.oam_word(0),
                    self.oam_word((low & 0xF8) >> 1),
                    self.oam_word(low >> 1),
                );
                self.oam_word_pair(0, (low & 0xF8) >> 1, value);
                let base = low & 0xF8;
                self.copy_oam_bytes(2, base + 2, 6);
            }
            0xA0 => {
                let target = (low & 7) | 0x98;
                let a = self.oam_word(0x9C >> 1);
                let b = self.oam_word(target >> 1);
                let mut c = self.oam_word((low & 0xF8) >> 1);
                match low & 7 {
                    0 | 1 => {
                        // Probably instance specific.
                        let value = if matches!(self.model, Model::DmgB | Model::Dmg0 | Model::Sgb)
                        {
                            (a & b) | (a & c) | (b & c)
                        } else {
                            glitch_read(a, b, c)
                        };
                        self.set_oam_word(target >> 1, value);
                    }
                    2 | 3 => {
                        c = self.oam_word((low & 0xFE) >> 1);
                        self.set_oam_word(target >> 1, (a & b) | (a & c) | (b & c));
                    }
                    4 | 5 => {}
                    _ => self.set_oam_word(target >> 1, glitch_read(a, b, c)),
                }
                self.copy_oam_bytes(low & 0xF8, 0x98, 8);
            }
            _ => {}
        }
    }

    /// CPU read of `0xFE00..=0xFEFF`. `dma_blocked`: an OAM DMA owns the bus.
    pub(crate) fn cpu_read_oam_area(&mut self, addr: u16, dma_blocked: bool) -> u8 {
        let locks = self.cpu_locks();
        if locks.oam_write_blocked && !self.is_cgb_hardware() {
            self.trigger_oam_bug_read(addr);
            return 0xFF;
        }
        if dma_blocked {
            return 0xFF;
        }
        if locks.oam_read_blocked {
            if !self.is_cgb_hardware() {
                self.oam_read_row_corruption(addr);
            }
            return 0xFF;
        }
        // @fact oam-read-as-mode-3-ends: OAM's byte, also where the
        // netlist's read takes the byte render latched.
        if addr < UNUSABLE_START {
            if !self.is_cgb_hardware() {
                self.latch_cpu_read(addr);
            }
            self.oam.read(addr)
        } else {
            // @fact unusable-area-reads: 00 on the DMG, the netlist's FF.
            self.read_unusable(addr)
        }
    }

    /// CPU write to `0xFE00..=0xFEFF`.
    pub(crate) fn cpu_write_oam_area(&mut self, addr: u16, val: u8, dma_blocked: bool) {
        if self.cgb_c_oam_write_blocked(self.cpu_locks().oam_write_blocked) {
            self.trigger_oam_bug(addr);
            return;
        }
        if dma_blocked {
            return;
        }
        if self.is_cgb_hardware() {
            if addr < UNUSABLE_START {
                self.oam.write(addr, val);
            } else {
                self.write_unusable(addr, val);
            }
            return;
        }

        let low = usize::from(addr & 0xFF);
        if addr < UNUSABLE_START {
            if self.accessed_oam_row() == 0xA0 {
                for i in 0..8 {
                    let dst = (low & 0xF8) + i;
                    let value = if (i & 6) == (low & 6) {
                        let a = u16::from(self.oam.bytes()[dst]);
                        let b = u16::from(self.oam.bytes()[0x9C]);
                        let c = u16::from(self.oam.bytes()[0x98 + i]);
                        glitch(a, b, c).to_le_bytes()[0]
                    } else {
                        self.oam.bytes()[0x98 + i]
                    };
                    self.oam.bytes_mut()[dst] = value;
                }
            }

            self.oam.bytes_mut()[low] = val;

            if self.accessed_oam_row() == 0 {
                for i in 0..2 {
                    let a = u16::from(self.oam.bytes()[i]);
                    let b = u16::from(self.oam.bytes()[(low & 0xF8) + i]);
                    let c = u16::from(self.oam.bytes()[(low & 0xFE) | i]);
                    self.oam.bytes_mut()[i] = glitch(a, b, c).to_le_bytes()[0];
                }
                let base = low & 0xF8;
                self.copy_oam_bytes(2, base + 2, 6);
            }
        } else if self.accessed_oam_row() == 0 {
            self.oam.bytes_mut()[low & 7] = val; // @fact unusable-area-writes
        } else {
            // The unusable area: the write is dropped.
        }
    }
}

/// Where a byte of the unusable area (`low` is 0xA0..=0xFF) is kept, on the
/// revisions that keep it in memory.
pub(crate) const fn unusable_index(model: Model, low: u8) -> Option<usize> {
    let low = match model {
        Model::CgbD if low >= 0xC0 => low | 0xF0,
        Model::CgbD => low,
        Model::Cgb0 | Model::CgbA | Model::CgbB | Model::CgbC => low & !0x18,
        _ => return None,
    };
    Some(low as usize - 0xA0)
}
