#[cfg(kani)]
mod bisim;
#[cfg(any(kani, feature = "verify"))]
pub(crate) mod relation;

use crate::{CgbMode, interrupts::Interrupts};
#[cfg(feature = "debug")]
use alloc::string::String;

// SC bits
/// A transfer is running (or requested).
const SC_START_B: u8 = 0x80;
/// CGB: the fast clock.
const SC_FAST_CLOCK_B: u8 = 0x02;
/// This side drives the clock.
const SC_INTERNAL_CLOCK_B: u8 = 0x01;
/// A transfer this side clocks.
const SC_INTERNAL_TRANSFER: u8 = SC_START_B | SC_INTERNAL_CLOCK_B;

/// The system counter bit whose falling edges toggle the master clock: a bit
/// shifts every second edge, at 8192 Hz (262144 Hz with the fast clock).
pub(crate) const CLOCK_BIT: u16 = 0x80;
const FAST_CLOCK_BIT: u16 = 0x04;

/// The part of the serial port the proofs cover: SB, SC, the master clock
/// and the bit counter. Like the netlist's, it works to the M-cycle: a
/// falling edge of the divider's bit toggles the master clock, and a shift
/// comes at every second one, the eighth ending the transfer (`relation`).
pub(crate) struct Port {
    count: u8,
    master_clock: bool,
    sb: u8,
    sc: u8,
}

impl Port {
    pub(crate) const fn new() -> Self {
        Self {
            count: 0,
            master_clock: false,
            sb: 0,
            sc: 0x7E,
        }
    }

    /// Shifts SB: with no device connected, the input bit reads as 1.
    const fn shift_bit(&mut self) {
        self.sb <<= 1;
        self.sb |= 1;
    }

    /// Shifts one bit in (and out); whether the eighth one completed the
    /// transfer.
    const fn shift_in(&mut self) -> bool {
        self.count += 1;
        let done = self.count == 8;
        if done {
            self.count = 0;
            self.sc &= !SC_START_B;
        }
        self.shift_bit();
        done
    }

    /// A falling edge of the selected divider bit: toggles the master clock
    /// and shifts a bit on every second edge (port of SameBoy's
    /// `GB_serial_master_edge`). Whether a transfer completed.
    pub(crate) const fn edge(&mut self) -> bool {
        self.master_clock = !self.master_clock;
        if !self.master_clock && self.sc & SC_INTERNAL_TRANSFER == SC_INTERNAL_TRANSFER {
            self.shift_in()
        } else {
            false
        }
    }

    /// SC, as written (its fast clock bit already set where there is none).
    /// Writing it while the master clock is high clocks it once more, with
    /// the old SC: that shifts SB but does not count.
    pub(crate) const fn write_sc(&mut self, val: u8) {
        if self.master_clock {
            self.master_clock = false;
            if self.sc & SC_INTERNAL_TRANSFER == SC_INTERNAL_TRANSFER {
                self.shift_bit();
            }
        }
        self.count = 0;
        // Bits 6-2 and bit 1 (unless CGB) always read 1.
        self.sc = val | 0x7C;
    }
}

/// The serial port, without a link cable: a transfer on the internal clock
/// shifts in ones. With the `debug` feature the bytes sent are captured for
/// test ROMs.
pub(crate) struct Serial {
    div_mask: u16,
    port: Port,
    /// The printable bytes sent.
    #[cfg(feature = "debug")]
    output: String,
    /// The byte being sent, as written.
    #[cfg(feature = "debug")]
    sb_sent: u8,
}

impl Default for Serial {
    fn default() -> Self {
        Self {
            div_mask: CLOCK_BIT,
            port: Port::new(),
            #[cfg(feature = "debug")]
            output: String::new(),
            #[cfg(feature = "debug")]
            sb_sent: 0,
        }
    }
}

impl Serial {
    /// Sets the master clock flip-flop from the system counter (it toggles on
    /// every falling edge of bit 7, so it follows bit 8 until DIV is written).
    pub(crate) const fn set_master_clock(&mut self, val: bool) {
        self.port.master_clock = val;
    }

    /// The system counter bit whose falling edges clock the serial port.
    #[must_use]
    pub(crate) const fn div_mask(&self) -> u16 {
        self.div_mask
    }

    /// The printable bytes sent (test ROMs print their results).
    #[cfg(feature = "debug")]
    #[must_use]
    pub(crate) fn output(&self) -> &str {
        &self.output
    }

    #[must_use]
    pub(crate) const fn read_sb(&self) -> u8 {
        self.port.sb
    }

    #[must_use]
    pub(crate) const fn read_sc(&self) -> u8 {
        self.port.sc
    }

    /// A falling edge of the selected system counter bit.
    pub(crate) fn master_edge(&mut self, ints: &mut Interrupts) {
        if self.port.edge() {
            self.completed(ints);
        }
    }

    /// A transfer completed: the interrupt, and the byte for the test ROMs.
    #[cfg_attr(
        not(feature = "debug"),
        expect(
            clippy::missing_const_for_fn,
            clippy::unused_self,
            clippy::needless_pass_by_ref_mut,
            reason = "not const, and uses self, with the capture"
        )
    )]
    fn completed(&mut self, ints: &mut Interrupts) {
        ints.request_serial();

        #[cfg(feature = "debug")]
        {
            let byte = self.sb_sent;
            if (0x20..0x7F).contains(&byte) || matches!(byte, b'\n' | b'\r') {
                self.output.push(char::from(byte));
            }
        }
    }

    /// Completes the transfer now if its last bit is shifted within `cycles`
    /// system clock cycles (the interrupt acknowledge looks ahead that far).
    pub(crate) fn complete_if_due(&mut self, div: u16, cycles: u16, ints: &mut Interrupts) {
        let port = &mut self.port;
        if !port.master_clock
            || port.sc & SC_INTERNAL_TRANSFER != SC_INTERNAL_TRANSFER
            || port.count != 7
        {
            return;
        }
        // The edge is the system counter's selected bit falling: the
        // increment that wraps the bits below it.
        let period = self.div_mask << 1;
        let cycles_to_edge = period - (div & (period - 1));
        if cycles_to_edge <= cycles && port.shift_in() {
            self.completed(ints);
        }
    }

    pub(crate) const fn write_sb(&mut self, val: u8) {
        self.port.sb = val;
        #[cfg(feature = "debug")]
        {
            self.sb_sent = val;
        }
    }

    /// Sets SC without clocking the port (a state load): a transfer in
    /// progress restarts from its first bit.
    pub(crate) const fn set_sc(&mut self, val: u8, cgb_mode: CgbMode) {
        self.port.count = 0;
        let cgb = matches!(cgb_mode, CgbMode::Cgb);
        let val = if cgb { val } else { val | SC_FAST_CLOCK_B };
        self.port.sc = val | 0x7C;
        self.div_mask = if cgb && val & SC_FAST_CLOCK_B != 0 {
            FAST_CLOCK_BIT
        } else {
            CLOCK_BIT
        };
    }

    pub(crate) const fn write_sc(&mut self, mut val: u8, cgb_mode: CgbMode) {
        let cgb = matches!(cgb_mode, CgbMode::Cgb);
        if !cgb {
            val |= SC_FAST_CLOCK_B;
        }
        self.port.write_sc(val);
        self.div_mask = if cgb && val & SC_FAST_CLOCK_B != 0 {
            FAST_CLOCK_BIT
        } else {
            CLOCK_BIT
        };
    }
}
