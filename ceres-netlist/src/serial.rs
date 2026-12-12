//! The netlist's serial port, phase by phase.
//!
//! Transcribed from `hdl/rtl/serial.vhd` for ceres-core's proofs against
//! ceres (its `serial/bisim.rs`) and for the replay of the model's traces
//! (`tests/replay.rs`), which checks the transcription. `NetBus` holds it
//! beside the joypad and HRAM.
//!
//! SC's transfer and internal-clock flip-flops take the data bus as the CPU's
//! write ends, and SB as it starts. A half clock toggles at each falling
//! edge of the divider's bit 5 (a write of SC clears it), and the serial clock
//! is its inverse while a transfer runs on the internal clock: SB shifts, and
//! the bit counter counts, at each rise of it. The eighth ends the transfer
//! and requests the interrupt.

use crate::{Phase, interrupts::PHASES};

/// The CPU's access to the serial port in an M-cycle.
#[derive(Clone, Copy)]
pub enum Access {
    None,
    ReadSb,
    ReadSc,
    WriteSb(u8),
    WriteSc(u8),
}

/// What the serial port takes in, in a phase.
#[derive(Clone, Copy)]
#[expect(clippy::struct_excessive_bools, reason = "the strobes' levels")]
pub struct SerialInputs {
    pub reset2: bool,
    /// The CPU writes SB or SC in this phase.
    pub write_sb: bool,
    pub write_sc: bool,
    /// The chip's data bus, now and as the previous phase left it (SC takes
    /// it as the write ends).
    pub data: u8,
    pub data_before: u8,
    /// The divider's bit 5.
    pub div5: bool,
    /// The pins: SIN and SCK as the other end drives it.
    pub sin: bool,
    pub sck: bool,
}

/// The serial port's flip-flops.
#[derive(Clone, Copy)]
#[expect(clippy::struct_excessive_bools, reason = "the netlist's flip-flops")]
pub struct NetSerial {
    pub sb: u8,
    pub transfer: bool,
    pub internal_clock: bool,
    /// The half clock: unknown at power-on, until a write of SC clears it.
    pub half: Option<bool>,
    pub count: u8,
    pub ser_out: bool,
    /// The last phase's SC write strobe, divider bit 5 and serial clock,
    /// for their edges.
    pub writing_sc: bool,
    pub div5: bool,
    pub clock: bool,
}

impl NetSerial {
    pub const POWER_ON: Self = Self {
        sb: 0,
        transfer: false,
        internal_clock: false,
        half: None,
        count: 0,
        ser_out: false,
        writing_sc: false,
        div5: false,
        clock: true,
    };

    /// One phase.
    // @hw die: the serial port's SB, SC, its clock and counter
    pub fn phase(&mut self, i: SerialInputs) {
        if i.reset2 {
            self.internal_clock = false;
            self.transfer = false;
        } else {
            if self.writing_sc & !i.write_sc {
                self.transfer = i.data_before & 0x80 != 0;
            }
            if self.writing_sc & !i.write_sc {
                self.internal_clock = i.data_before & 1 != 0;
            }
        }
        if i.write_sc {
            self.half = Some(false);
        } else if self.div5 & !i.div5 {
            self.half = match self.half {
                Some(half) => Some(!half),
                None => None,
            };
        } else {
            // The flip-flop holds.
        }
        let serial_clock = if !self.transfer {
            true
        } else if self.internal_clock {
            // An unknown half clock: as the model's 'U', no edge.
            match self.half {
                Some(half) => !half,
                None => true,
            }
        } else {
            i.sck
        };
        if i.reset2 {
            self.sb = 0;
        } else if i.write_sb {
            self.sb = i.data;
        } else if serial_clock & !self.clock {
            self.sb = self.sb << 1 | u8::from(i.sin);
        } else {
            // The shift register holds.
        }
        if i.reset2 {
            self.ser_out = false;
        } else if !serial_clock & self.clock {
            self.ser_out = self.sb & 0x80 != 0;
        } else {
            // The flip-flop holds.
        }
        if i.write_sc | i.reset2 {
            self.count = 0;
        } else if serial_clock & !self.clock {
            self.count = (self.count + 1) & 0x0F;
        } else {
            // The counter holds.
        }
        // The eighth bit's interrupt clears the transfer at once.
        if self.count & 8 != 0 {
            self.transfer = false;
        }
        self.writing_sc = i.write_sc;
        self.div5 = i.div5;
        self.clock = serial_clock;
    }

    /// What SC drives on the data bus in a read.
    #[must_use]
    pub fn sc_out(&self) -> u8 {
        u8::from(self.transfer) << 7 | 0x7E | u8::from(self.internal_clock)
    }

    /// The interrupt's level: IF sees it rise.
    #[must_use]
    pub const fn int_serial(&self) -> bool {
        self.count & 8 != 0
    }

    /// SCK as the chip drives it.
    #[must_use]
    pub const fn sck_out(&self, sck: bool) -> bool {
        if self.internal_clock { self.clock } else { sck }
    }

    /// An M-cycle from E to D, with the CPU's access and the divider's bit 5
    /// in each phase (ceres's link has nothing at the other end: SIN and SCK
    /// stay high). Returns what a read reads, and the phases in which the
    /// interrupt rises.
    #[expect(clippy::similar_names, reason = "SB's and SC's write strobes")]
    pub fn m_cycle(&mut self, access: Access, div5: [bool; 8]) -> (Option<u8>, [bool; 8]) {
        let read = match access {
            Access::ReadSb => Some(self.sb),
            Access::ReadSc => Some(self.sc_out()),
            _ => None,
        };
        let mut rises = [false; 8];
        let mut data_before = 0;
        for i in 0..PHASES.len() {
            let phase = PHASES[i];
            let writes = matches!(phase, Phase::E | Phase::F | Phase::G);
            let (data, write_sb, write_sc) = match access {
                Access::WriteSb(val) => (val, writes, false),
                Access::WriteSc(val) => (val, false, writes),
                _ => (0, false, false),
            };
            let before = self.int_serial();
            self.phase(SerialInputs {
                reset2: false,
                write_sb,
                write_sc,
                data,
                data_before,
                div5: div5[i],
                sin: true,
                sck: true,
            });
            data_before = data;
            rises[i] = self.int_serial() & !before;
        }
        (read, rises)
    }
}
