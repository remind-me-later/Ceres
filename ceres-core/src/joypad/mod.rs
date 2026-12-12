#[cfg(kani)]
mod bisim;
#[cfg(any(kani, feature = "verify"))]
pub(crate) mod relation;
mod sgb;

use crate::interrupts::Interrupts;
use sgb::Sgb;

#[expect(
    clippy::arbitrary_source_item_ordering,
    reason = "Order follows the button bit representation"
)]
#[expect(clippy::exhaustive_enums, reason = "Exhaustive by design")]
#[derive(Clone, Copy)]
pub enum Button {
    Right = 0x01,
    Left = 0x02,
    Up = 0x04,
    Down = 0x08,
    A = 0x10,
    B = 0x20,
    Select = 0x40,
    Start = 0x80,
}

// P1 bits
/// Low selects the action buttons (A, B, Select, Start).
const P1_ACTIONS_B: u8 = 0x20;
/// Low selects the direction keys.
const P1_DIRECTIONS_B: u8 = 0x10;
const P1_SELECT: u8 = P1_ACTIONS_B | P1_DIRECTIONS_B;
/// The input lines, low while a selected button is pressed.
const P1_INPUTS: u8 = 0x0F;

/// The part of the joypad the proofs cover: P1's two select lines, the
/// buttons held, and what the four input pins give the CPU and the
/// interrupt. Like the netlist's, it works to the M-cycle: at the A edge (the
/// third T-cycle) the pins are latched for the next reads (a read of P1
/// sees the pins as the last M-cycle left them) and shifted into a history
/// of the last four, and the interrupt is requested when a button is
/// pressed at that edge and was three M-cycles before (`relation`).
pub(crate) struct Matrix {
    /// Low in P1's bit 5: the action buttons are selected.
    actions_flag: bool,
    button_mask: u8,
    /// Low in P1's bit 4: the direction keys are selected.
    directions_flag: bool,
    /// Whether a button was pressed at the last four A edges, newest in
    /// bit 0.
    history: u8,
    /// The pins at the last A edge.
    latch: u8,
    /// The T-cycle of the M-cycle that runs next.
    phase: u8,
}

/// The interrupt's level: a button pressed at the last A edge and three
/// before.
#[expect(
    clippy::needless_bitwise_bool,
    reason = "Aeneas (Lean) takes this: a lazy && is a branch (`joypad::relation`)"
)]
const fn interrupt_level(history: u8) -> bool {
    (history & 0x01 != 0) & (history & 0x08 != 0)
}

impl Matrix {
    pub(crate) const fn new() -> Self {
        Self {
            actions_flag: true,
            button_mask: 0,
            directions_flag: true,
            history: 0,
            latch: P1_INPUTS,
            phase: 0,
        }
    }

    /// The four input pins, low while a button on a selected line is
    /// pressed.
    pub(crate) const fn pins(&self) -> u8 {
        let mut pins = P1_INPUTS;
        if self.actions_flag {
            pins &= !(self.button_mask >> 4);
        }
        if self.directions_flag {
            pins &= !self.button_mask;
        }
        pins
    }

    /// What P1 reads: the select lines and the pins as the last M-cycle's A
    /// edge left them.
    pub(crate) fn read(&self) -> u8 {
        0xC0 | (u8::from(!self.actions_flag) << 5)
            | (u8::from(!self.directions_flag) << 4)
            | (self.latch & P1_INPUTS)
    }

    /// P1's write: the select lines.
    pub(crate) const fn select(&mut self, val: u8) {
        self.actions_flag = val & P1_ACTIONS_B == 0;
        self.directions_flag = val & P1_DIRECTIONS_B == 0;
    }

    pub(crate) const fn press(&mut self, button: Button) {
        self.button_mask |= button as u8;
    }

    pub(crate) const fn release(&mut self, button: Button) {
        self.button_mask &= !(button as u8);
    }

    /// One T-cycle; whether the joypad's interrupt rises in it.
    pub(crate) fn tick(&mut self) -> bool {
        let t = self.phase;
        self.phase = (t + 1) & 3;
        if t != 2 {
            return false;
        }
        let pins = self.pins();
        let before = self.history;
        self.latch = pins;
        self.history = ((before << 1) | u8::from(pins != P1_INPUTS)) & 0x0F;
        interrupt_level(self.history) & !interrupt_level(before)
    }
}

pub(crate) struct Joypad {
    matrix: Matrix,
    sgb: Option<Sgb>,
}

impl Default for Joypad {
    fn default() -> Self {
        Self::new(false)
    }
}

impl Joypad {
    #[must_use]
    pub(crate) fn new(is_sgb: bool) -> Self {
        Self {
            matrix: Matrix::new(),
            sgb: is_sgb.then(Sgb::new),
        }
    }

    pub(crate) const fn press(&mut self, button: Button) {
        self.matrix.press(button);
    }

    #[must_use]
    pub(crate) fn read_p1(&self) -> u8 {
        let mut res = self.matrix.read();

        // With no line selected a multiplayer SGB reports the player ID.
        if !self.matrix.actions_flag
            && !self.matrix.directions_flag
            && let Some(ref sgb) = self.sgb
            && let Some(id) = sgb.multiplayer_id()
        {
            res = (res & !P1_INPUTS) | (P1_INPUTS - id);
        }

        res
    }

    pub(crate) const fn release(&mut self, button: Button) {
        self.matrix.release(button);
    }

    /// Runs `cycles` T-cycles; the interrupt is requested at each A edge
    /// that makes it.
    pub(crate) fn run(&mut self, cycles: i32, ints: &mut Interrupts) {
        for _ in 0..cycles {
            if self.matrix.tick() {
                ints.request_p1();
            }
        }
    }

    pub(crate) fn write_joy(&mut self, val: u8) {
        let old = (u8::from(!self.matrix.actions_flag) << 5)
            | (u8::from(!self.matrix.directions_flag) << 4);
        if let Some(ref mut sgb) = self.sgb {
            // The packet receiver only sees changes of the selected lines.
            if old != val & P1_SELECT {
                sgb.write(old, val);
            }
        }
        self.matrix.select(val);
    }
}

#[cfg(test)]
mod tests {
    use super::{Button, Joypad, P1_ACTIONS_B};
    use crate::interrupts::{INT_MASK, Interrupts};

    /// Runs `m_cycles` M-cycles.
    fn run(joy: &mut Joypad, ints: &mut Interrupts, m_cycles: i32) {
        joy.run(4 * m_cycles, ints);
    }

    #[test]
    fn interrupt_when_a_selected_button_is_held_four_m_cycles() {
        let mut joy = Joypad::new(false);
        let mut ints = Interrupts::default();
        // Only the directions are selected.
        joy.write_joy(P1_ACTIONS_B);

        joy.press(Button::A);
        run(&mut joy, &mut ints, 8);
        assert_eq!(ints.read_if() & INT_MASK, 0, "actions not selected");

        joy.press(Button::Right);
        run(&mut joy, &mut ints, 3);
        assert_eq!(ints.read_if() & INT_MASK, 0, "not yet");
        run(&mut joy, &mut ints, 1);
        assert_ne!(ints.read_if() & INT_MASK, 0, "right held");

        ints.write_if(0);
        run(&mut joy, &mut ints, 8);
        assert_eq!(ints.read_if() & INT_MASK, 0, "right already held");
    }

    #[test]
    fn a_press_shorter_than_three_m_cycles_is_not_seen() {
        let mut joy = Joypad::new(false);
        let mut ints = Interrupts::default();
        joy.press(Button::Start);
        run(&mut joy, &mut ints, 2);
        joy.release(Button::Start);
        run(&mut joy, &mut ints, 8);
        assert_eq!(ints.read_if() & INT_MASK, 0);
    }
}
