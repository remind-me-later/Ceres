//! The netlist's joypad, phase by phase.
//!
//! Transcribed from `hdl/rtl/joypad.vhd` (the register P1 and the pins P10 to
//! P13) for ceres-core's proofs against ceres (its `joypad/bisim.rs`) and for
//! the replay of the model's traces (`tests/replay.rs`), which checks the
//! transcription. `NetBus` holds it beside the serial port and HRAM.
//!
//! Bits 4 and 5 of P1 select the buttons; a read sees the four pins as they
//! were when it started. The interrupt is requested when a pin is low at the
//! start of an M-cycle (the A edge) and was three M-cycles earlier.

use crate::{Phase, interrupts::PHASES};

/// The CPU's access to the joypad in an M-cycle.
#[derive(Clone, Copy)]
pub enum Access {
    None,
    ReadP1,
    WriteP1(u8),
}

/// What the joypad takes in, in a phase.
#[derive(Clone, Copy)]
#[expect(clippy::struct_excessive_bools, reason = "the strobes' levels")]
pub struct JoyInputs {
    /// /RESET2: P1 and the history clear.
    pub reset2: bool,
    /// The CPU writes or reads P1 (FF00) in this phase.
    pub write_p1: bool,
    pub read_p1: bool,
    /// The chip's data bus, as the previous phase left it: P1 takes it as
    /// the write ends.
    pub data_before: u8,
    /// The pins P10 to P13.
    pub pins: u8,
    /// The A edge, and the 1 MHz clock's high level (phase A, and while the
    /// oscillator is stopped).
    pub starts_a: bool,
    pub clk_1mhz: bool,
}

/// The joypad's flip-flops and latches.
#[derive(Clone, Copy)]
pub struct NetJoypad {
    /// P1's flip-flops.
    pub p1: u8,
    /// The read latch.
    pub read: u8,
    /// The debounce history: the pressed pins at the last four A edges.
    pub history: u8,
    /// The wake-up latch.
    pub wakeup: bool,
    /// P1 was being written in the last phase.
    pub writing: bool,
}

impl NetJoypad {
    pub const POWER_ON: Self = Self {
        p1: 0,
        read: 0,
        history: 0,
        wakeup: false,
        writing: false,
    };

    /// One phase.
    // @hw die: the joypad's P1 flip-flops, read latch, KEVU..; the debounce,
    // the wake-up latch
    pub fn phase(&mut self, i: JoyInputs) {
        if i.reset2 {
            self.p1 = 0;
        } else if self.writing & !i.write_p1 {
            self.p1 = i.data_before;
        } else {
            // The flip-flops hold.
        }
        let inputs = i.pins & 0x0F;
        if !i.read_p1 {
            self.read = inputs;
        }
        let pressed = inputs != 0x0F;
        if i.reset2 {
            self.history = 0;
        } else if i.starts_a {
            self.history = (self.history << 1 | u8::from(pressed)) & 0x0F;
        } else {
            // The shift register holds.
        }
        if i.clk_1mhz {
            self.wakeup = pressed;
        }
        self.writing = i.write_p1;
    }

    /// What P1 drives on the data bus in a read.
    #[must_use]
    pub const fn data_out(&self) -> u8 {
        0xC0 | self.p1 & 0x30 | self.read
    }

    /// The interrupt's level: IF sees it rise.
    #[must_use]
    pub const fn int_jp(&self) -> bool {
        (self.history & 1 != 0) & (self.history & 8 != 0)
    }

    /// The pins the board gives: high (pulled up) unless a button held
    /// (`buttons`, ceres's mask: the directions in bits 0 to 3, the actions
    /// in bits 4 to 7) connects the pin to P14 or P15 while that is driven
    /// low, which is while its bit of P1 is.
    #[must_use]
    pub const fn board_pins(&self, buttons: u8) -> u8 {
        let mut pins = 0x0F;
        if self.p1 & 0x20 == 0 {
            pins &= !(buttons >> 4);
        }
        if self.p1 & 0x10 == 0 {
            pins &= !buttons;
        }
        pins
    }

    /// An M-cycle from E to D, with the CPU's access and the buttons held
    /// through it. Returns what a read reads, and whether the interrupt
    /// rises (at the A edge).
    pub fn m_cycle(&mut self, access: Access, buttons: u8) -> (Option<u8>, bool) {
        // The read latch closes at the start of E: P1 is not written in
        // the same M-cycle.
        let read = match access {
            Access::ReadP1 => Some(self.data_out()),
            _ => None,
        };
        let before = self.int_jp();
        for i in 0..PHASES.len() {
            let phase = PHASES[i];
            let ours = matches!(phase, Phase::E | Phase::F | Phase::G | Phase::H);
            let (write, data) = match access {
                Access::WriteP1(val) => (matches!(phase, Phase::E | Phase::F | Phase::G), val),
                _ => (false, 0),
            };
            let inputs = JoyInputs {
                reset2: false,
                write_p1: write,
                read_p1: ours & matches!(access, Access::ReadP1),
                data_before: data,
                pins: self.board_pins(buttons),
                starts_a: matches!(phase, Phase::A),
                clk_1mhz: matches!(phase, Phase::A),
            };
            self.phase(inputs);
        }
        (read, self.int_jp() & !before)
    }
}
