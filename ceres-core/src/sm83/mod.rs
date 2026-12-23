//! The SM83, the Game Boy's CPU: registers, the step loop with interrupt
//! dispatch and HALT, and operand decoding. The instructions are in
//! `instructions`, the arithmetic in `alu`, and the machine side of the bus
//! in `crate::cpu_bus`.

mod alu;
#[cfg(kani)]
mod bisim;
mod bus;
#[cfg(any(kani, feature = "verify"))]
mod claim;
pub(crate) mod conflict;
#[cfg(test)]
#[cfg(feature = "verify")]
pub(crate) mod cosim;
mod instructions;
#[cfg(kani)]
mod proofs;
#[cfg(any(kani, feature = "verify"))]
mod relation;

use crate::{
    interrupts::{INT_MASK, INT_VECTOR_BASE},
    memory::{IE, IF, P1, io_addr},
};

pub(crate) use bus::Bus;
#[cfg(feature = "debug")]
use core::mem;

const ZF: u16 = 0x80;
const NF: u16 = 0x40;
const HF: u16 = 0x20;
const CF: u16 = 0x10;

/// What a step does after `Sm83::begin`.
#[cfg_attr(any(kani, test), derive(Debug, PartialEq, Eq))]
enum Begin {
    /// Still halted: the step is over.
    Halted,
    /// An interrupt's dispatch.
    Dispatch,
    /// The opcode fetched, to execute.
    Fetched(u8),
}

/// A register pair, as an opcode names it.
#[derive(Clone, Copy)]
enum Pair {
    Af,
    Bc,
    De,
    Hl,
    Sp,
}

impl Pair {
    /// The pair in bits 4-5 of `op`: BC, DE, HL or SP.
    const fn from_op(op: u8) -> Self {
        match (op >> 4) & 3 {
            0 => Self::Bc,
            1 => Self::De,
            2 => Self::Hl,
            _ => Self::Sp,
        }
    }

    /// The pair in bits 4-5 of `op` with AF in place of SP (PUSH and POP).
    const fn from_push_pop(op: u8) -> Self {
        match Self::from_op(op) {
            Self::Sp => Self::Af,
            pair => pair,
        }
    }
}

/// An 8-bit operand, as bits 0-2 of an opcode name it (bits 3-5 for the
/// destination of LD r,r'): a register, or the byte at HL.
#[derive(Clone, Copy)]
enum Reg8 {
    B,
    C,
    D,
    E,
    H,
    L,
    HlIndirect,
    A,
}

impl Reg8 {
    const fn from_op(op: u8) -> Self {
        match op & 7 {
            0 => Self::B,
            1 => Self::C,
            2 => Self::D,
            3 => Self::E,
            4 => Self::H,
            5 => Self::L,
            6 => Self::HlIndirect,
            _ => Self::A,
        }
    }
}

const fn high(pair: u16) -> u8 {
    pair.to_le_bytes()[1]
}

const fn low(pair: u16) -> u8 {
    pair.to_le_bytes()[0]
}

const fn with_high(pair: u16, val: u8) -> u16 {
    u16::from_le_bytes([low(pair), val])
}

const fn with_low(pair: u16, val: u8) -> u16 {
    u16::from_le_bytes([val, high(pair)])
}

/// The lowest interrupt requested in `queue` (0 to 4), which the CPU takes
/// first: written out, as Aeneas (Lean) does not take `trailing_zeros`.
const fn lowest_bit(queue: u8) -> u8 {
    if queue & 1 != 0 {
        0
    } else if queue & 2 != 0 {
        1
    } else if queue & 4 != 0 {
        2
    } else if queue & 8 != 0 {
        3
    } else {
        4
    }
}

/// Whether the CPU is halted.
#[derive(Clone, Copy, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
enum Halted {
    #[default]
    No,
    /// Halted, its first halted step still to come: that step samples the
    /// interrupt lines at its start on every model.
    Begins,
    /// Halted, past that step.
    Yes,
}

#[derive(Default)]
pub(crate) struct Sm83 {
    af: u16,
    bc: u16,
    de: u16,
    ime_toggle: bool,
    hl: u16,
    ime: bool,
    halt_bug: bool,
    /// An opcode HALT or STOP read ahead for a pending transfer: it runs
    /// as read then, whatever the memory holds by the time it runs. An
    /// interrupt's dispatch drops it.
    prefetched: Option<u8>,
    halted: Halted,
    #[cfg(feature = "debug")]
    has_executed_illegal_opcode: bool,
    #[cfg(feature = "debug")]
    ld_b_b_breakpoint: bool,
    pc: u16,
    sp: u16,
}

impl Sm83 {
    #[cfg(feature = "debug")]
    pub(crate) const fn take_illegal_opcode(&mut self) -> bool {
        mem::replace(&mut self.has_executed_illegal_opcode, false)
    }

    pub(crate) const fn a(&self) -> u8 {
        high(self.af)
    }

    pub(crate) const fn af(&self) -> u16 {
        self.af
    }

    pub(crate) const fn bc(&self) -> u16 {
        self.bc
    }

    pub(crate) const fn de(&self) -> u16 {
        self.de
    }

    pub(crate) const fn hl(&self) -> u16 {
        self.hl
    }

    pub(crate) const fn is_halted(&self) -> bool {
        !matches!(self.halted, Halted::No)
    }

    pub(crate) const fn ime(&self) -> bool {
        self.ime
    }

    #[cfg(feature = "debug")]
    pub(crate) fn take_ld_b_b_breakpoint(&mut self) -> bool {
        mem::take(&mut self.ld_b_b_breakpoint)
    }

    pub(crate) const fn pc(&self) -> u16 {
        self.pc
    }

    pub(crate) const fn sp(&self) -> u16 {
        self.sp
    }
}

impl Sm83 {
    /// Sets IME (a state load).
    pub(crate) const fn set_ime(&mut self, ime: bool) {
        self.ime = ime;
        self.ime_toggle = false;
    }

    /// Applies the EI before, which counts from this instruction on, and
    /// gives IME as the instruction boundary found it (what decides an
    /// interrupt here).
    const fn take_ime_toggle(&mut self) -> bool {
        let before = self.ime;
        if self.ime_toggle {
            self.ime = !self.ime;
            self.ime_toggle = false;
        }
        before
    }

    /// Halts or wakes the CPU (a state load).
    pub(crate) const fn set_halted(&mut self, halted: bool) {
        self.halted = if halted { Halted::Yes } else { Halted::No };
    }

    /// Set the program counter.
    pub(crate) const fn set_pc(&mut self, pc: u16) {
        self.pc = pc;
    }

    pub(crate) const fn set_af(&mut self, af: u16) {
        // The low nibble of F is always zero.
        self.af = af & 0xFFF0;
    }

    pub(crate) const fn set_bc(&mut self, bc: u16) {
        self.bc = bc;
    }

    pub(crate) const fn set_de(&mut self, de: u16) {
        self.de = de;
    }

    pub(crate) const fn set_hl(&mut self, hl: u16) {
        self.hl = hl;
    }

    pub(crate) const fn set_sp(&mut self, sp: u16) {
        self.sp = sp;
    }
}

impl Sm83 {
    /// Executes exactly one instruction (or one interrupt dispatch / HALT
    /// M-cycle). All system interaction goes through `bus`; nothing else is
    /// observable from the outside.
    ///
    /// EI semantics: hardware EI schedules IME to flip after the next
    /// instruction completes. SameBoy (sm83_cpu.c:1636-1640) toggles IME
    /// at the start of each instruction fetch using `ime_toggle`, and the
    /// pre-toggle IME is used for interrupt dispatch decisions. We mirror
    /// that: capture the IME value seen by this instruction (`effective_ime`),
    /// then if EI was pending, flip IME in place. If the instruction is DI
    /// it will clear IME again; if it's anything else, IME will stay true
    /// through subsequent step calls.
    pub(crate) fn step<B: Bus>(&mut self, bus: &mut B) {
        // Port of SameBoy's `GB_cpu_run` control flow. All time of the
        // previous instruction has been flushed, so interrupt lines are
        // sampled with the hardware at instruction end.
        if bus.is_stopped() {
            bus.advance(4);
            if bus.peek(io_addr(P1)) & 0xF != 0xF {
                bus.leave_stop();
                bus.dma_run(true);
                bus.advance(8);
            }
            return;
        }

        match self.begin(bus) {
            Begin::Halted => {}
            Begin::Dispatch => self.dispatch_interrupt(bus),
            Begin::Fetched(op) => self.exec(bus, op),
        }
    }

    /// A step up to its instruction: HALT's time and its wake-up, EI's
    /// toggle, and then an interrupt's dispatch to make, or the opcode
    /// fetched (PC moved past it, but by the HALT bug).
    fn begin<B: Bus>(&mut self, bus: &mut B) -> Begin {
        let interrupt_pending = self.sample(bus);
        self.choose(bus, interrupt_pending)
    }

    /// The interrupt lines, sampled: while halted, the halted step's time
    /// passes around the sample.
    fn sample<B: Bus>(&mut self, bus: &mut B) -> bool {
        if !self.is_halted() {
            return bus.interrupts_pending();
        }

        // While halted, DMG samples the interrupt lines two dots into each
        // 4-dot step; CGB (and the first step after HALT) samples at the start.
        let late = matches!(self.halted, Halted::Yes) && !bus.is_cgb_hardware();
        if late {
            bus.advance(2);
        }
        let interrupt_pending = bus.interrupts_pending();
        bus.advance(if late { 2 } else { 4 });
        self.halted = Halted::Yes;
        if bus.take_unhalt() {
            self.halted = Halted::No;
            bus.set_halted(false);
        }
        interrupt_pending
    }

    /// After the sample: EI's toggle, the wake-up, and then an interrupt's
    /// dispatch to make, or the opcode fetched, or still halted.
    fn choose<B: Bus>(&mut self, bus: &mut B, interrupt_pending: bool) -> Begin {
        let effective_ime = self.take_ime_toggle();

        if self.is_halted() && interrupt_pending && (!effective_ime || self.halt_bug) {
            // Wake up from HALT without calling the interrupt code. With the
            // IME set, the opcode HALT prefetched for a transfer runs before
            // the interrupt is dispatched (gambatte's `setMinIntTime`).
            self.halted = Halted::No;
            bus.wake_from_stop();
            bus.dma_run(true);
        } else if effective_ime && interrupt_pending {
            // Only a wake-up from HALT gives the OAM DMA its extra step.
            let woke = self.is_halted();
            self.halted = Halted::No;
            bus.wake_from_stop();
            bus.dma_run(woke);
            // The opcode STOP read ahead at a speed switch does not run: PC is
            // still on it, so it runs on return (gambatte's `interrupt`).
            // @fact cgb-interrupt-after-stop-prefetch
            self.prefetched = None;
            return Begin::Dispatch;
        } else {
            // Nothing to wake up for or to dispatch.
        }

        if self.is_halted() {
            return Begin::Halted;
        }
        let fetched = bus.read(self.pc);
        let op = self.prefetched.take().unwrap_or(fetched);
        self.pc = self.pc.wrapping_add(1);

        // A pending HDMA burst steals the bus right after the opcode
        // fetch, while the fetch's M-cycle is still pending.
        bus.tick_hdma();

        if self.halt_bug {
            self.pc = self.pc.wrapping_sub(1);
            self.halt_bug = false;
        }
        Begin::Fetched(op)
    }

    /// The five-M-cycle interrupt dispatch (SameBoy: fetch, OAM-bug cycle,
    /// internal cycle, push high, push low).
    fn dispatch_interrupt<B: Bus>(&mut self, bus: &mut B) {
        // M1: dummy fetch. M2: PC (and SP) on the address bus.
        bus.read(self.pc);
        // After a HALT the interrupt cut short, the fetch did not advance PC
        // and the dispatch takes it back: the HALT runs again on return.
        if self.halt_bug {
            self.pc = self.pc.wrapping_sub(1);
            self.halt_bug = false;
        }
        // A pending HDMA burst goes first, like after any opcode fetch.
        bus.tick_hdma();
        bus.tick_oam_bug(self.pc.wrapping_add(1));
        bus.trigger_oam_bug(self.sp);
        bus.tick();

        let [lo, hi] = self.pc.to_le_bytes();

        // Push Hi. The write lands after all preceding M-cycles flush.
        self.sp = self.sp.wrapping_sub(1);
        bus.write(self.sp, hi);

        // Push Lo. IF/IE are re-evaluated after the Lo push finishes, using
        // the value from BEFORE the write if it targets IF or IE.
        self.sp = self.sp.wrapping_sub(1);

        let (over_flags, over_enable) = (self.sp == io_addr(IF), self.sp == io_addr(IE));
        // IF as this push starts, where the core's request latch closes: with
        // the requests of the M-cycle before, whose time is still deferred.
        if over_flags {
            bus.defer(0);
        }
        let old_flags = bus.read_if() & INT_MASK;
        let old_enable = bus.read_ie() & INT_MASK;

        bus.write(self.sp, lo);

        let flags = if over_flags {
            old_flags
        } else {
            bus.read_if() & INT_MASK
        };
        let enable = if over_enable {
            old_enable
        } else {
            bus.read_ie() & INT_MASK
        };

        let queue = enable & flags;

        // The vector comes from IF and IE as the last M-cycle starts, where
        // the core's request latch closes; two of its four dots elapse
        // before the interrupt is acknowledged.
        bus.defer(2);

        if queue != 0 {
            let bit = lowest_bit(queue);
            bus.ack_interrupt(1 << bit);
            self.pc = INT_VECTOR_BASE | (u16::from(bit) << 3);
        } else {
            // The request went away during the dispatch (IE overwritten by
            // the push): the CPU jumps to 0.
            self.pc = 0x0000;
        }

        self.ime = false;
    }
}

// Internal
impl Sm83 {
    fn do_call(&mut self, bus: &mut impl Bus) {
        let addr = self.imm16(bus);
        self.push(bus, self.pc);
        self.pc = addr;
    }

    fn do_jump_relative(&mut self, bus: &mut impl Bus) {
        let offset = self.imm8_offset(bus);
        bus.tick_oam_bug(self.pc);
        self.pc = self.pc.wrapping_add(offset);
    }

    fn do_jump_to_immediate(&mut self, bus: &mut impl Bus) {
        let addr = self.imm16(bus);
        self.pc = addr;
        bus.tick();
    }

    #[must_use]
    fn get_r(&self, bus: &mut impl Bus, op: u8) -> u8 {
        match Reg8::from_op(op) {
            Reg8::B => high(self.bc),
            Reg8::C => low(self.bc),
            Reg8::D => high(self.de),
            Reg8::E => low(self.de),
            Reg8::H => high(self.hl),
            Reg8::L => low(self.hl),
            Reg8::HlIndirect => bus.read(self.hl),
            Reg8::A => self.a(),
        }
    }

    #[must_use]
    const fn get_rr(&self, pair: Pair) -> u16 {
        match pair {
            Pair::Af => self.af,
            Pair::Bc => self.bc,
            Pair::De => self.de,
            Pair::Hl => self.hl,
            Pair::Sp => self.sp,
        }
    }

    #[must_use]
    fn imm16(&mut self, bus: &mut impl Bus) -> u16 {
        let lo = self.imm8(bus);
        let hi = self.imm8(bus);
        u16::from_le_bytes([lo, hi])
    }

    #[must_use]
    fn imm8(&mut self, bus: &mut impl Bus) -> u8 {
        let val = bus.read(self.pc);
        self.pc = self.pc.wrapping_add(1);
        val
    }

    /// The signed immediate byte, sign extended.
    #[must_use]
    fn imm8_offset(&mut self, bus: &mut impl Bus) -> u16 {
        i16::from(self.imm8(bus).cast_signed()).cast_unsigned()
    }

    /// SP plus the signed immediate, with the flags of ADD SP,r8 and
    /// LD HL,SP+r8.
    fn sp_plus_imm8(&mut self, bus: &mut impl Bus) -> u16 {
        let sp = self.sp;
        let offset = self.imm8_offset(bus);
        self.af &= 0xFF00;
        if (sp & 0xF) + (offset & 0xF) > 0xF {
            self.af |= HF;
        }
        if (sp & 0xFF) + (offset & 0xFF) > 0xFF {
            self.af |= CF;
        }
        sp.wrapping_add(offset)
    }

    #[must_use]
    fn pop(&mut self, bus: &mut impl Bus) -> u16 {
        let lo = bus.read(self.sp);
        self.sp = self.sp.wrapping_add(1);
        let hi = bus.read(self.sp);
        self.sp = self.sp.wrapping_add(1);
        u16::from_le_bytes([lo, hi])
    }

    /// PUSH rr instruction timing (verified by Mooneye `push_timing` test):
    /// M=0: Instruction decode (implicit)
    /// M=1: Internal delay
    /// M=2: Memory write for high byte
    /// M=3: Memory write for low byte
    fn push(&mut self, bus: &mut impl Bus, val: u16) {
        let [lo, hi] = val.to_le_bytes();

        // M=1: Internal delay with SP on the address bus (DMG OAM bug).
        bus.tick_oam_bug(self.sp);

        // M=2: Write high byte
        self.sp = self.sp.wrapping_sub(1);
        bus.write(self.sp, hi);

        // M=3: Write low byte
        self.sp = self.sp.wrapping_sub(1);
        bus.write(self.sp, lo);
    }

    #[must_use]
    const fn satisfies_branch_condition(&self, op: u8) -> bool {
        match (op >> 3) & 3 {
            0 => self.af & ZF == 0,
            1 => self.af & ZF != 0,
            2 => self.af & CF == 0,
            _ => self.af & CF != 0,
        }
    }

    const fn set_a(&mut self, val: u8) {
        self.af = with_high(self.af, val);
    }

    fn set_r(&mut self, bus: &mut impl Bus, op: u8, val: u8) {
        match Reg8::from_op(op) {
            Reg8::B => self.bc = with_high(self.bc, val),
            Reg8::C => self.bc = with_low(self.bc, val),
            Reg8::D => self.de = with_high(self.de, val),
            Reg8::E => self.de = with_low(self.de, val),
            Reg8::H => self.hl = with_high(self.hl, val),
            Reg8::L => self.hl = with_low(self.hl, val),
            Reg8::HlIndirect => bus.write(self.hl, val),
            Reg8::A => self.set_a(val),
        }
    }

    const fn set_rr(&mut self, pair: Pair, val: u16) {
        match pair {
            Pair::Af => self.af = val,
            Pair::Bc => self.bc = val,
            Pair::De => self.de = val,
            Pair::Hl => self.hl = val,
            Pair::Sp => self.sp = val,
        }
    }
}
