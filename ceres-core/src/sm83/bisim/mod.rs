//! Kani proofs that ceres's instructions are the netlist's core's
//! (`cargo kani -p ceres-core`), an instruction class at a time.
//!
//! From every pair of states `relation::boundary` relates, with the core
//! having just fetched an opcode of the class: ceres executes it and reads
//! the next opcode, the core runs as many M-cycles, each M-cycle's access
//! is the same (the memory gives any bytes, the same to both), and
//! `boundary` holds again with the opcode read. IF's lines are anything in
//! each M-cycle (from E to H, and as it ends): where ceres's next step
//! (`Sm83::begin`) dispatches an interrupt, the core's fetch has begun its
//! entry instead (`relation::entry_from`), and `netlist_sm83_interrupt_entry`
//! takes the entry from there to the vector's opcode. `netlist_sm83_halt`
//! takes HALT and the HALT bug, `netlist_sm83_halted` and
//! `netlist_sm83_halted_from_halt` a halted M-cycle, and `netlist_sm83_wake`
//! the wake-up. The memory keeps ceres's time, as its bus does.
//!
//! The core settles each phase in one pass there (`NetCore::settle_once`).
//! The `netlist_sm83_settles_*` harnesses show that one is enough: from any
//! core settled in the phase before, with the NMI's latches at rest, the
//! edges of a phase and one pass leave a core that a second pass changes
//! in nothing, nor what it gives out, and the latches still at rest; and
//! so from a core settled in a phase once the memory drives the bus. The
//! core between instructions is settled in phase H (an instruction's last
//! phase, by those harnesses), so by induction every phase's one pass is
//! the settle. (A second pass to check each would cost Kani as much again:
//! with it, one M-cycle took 6.7 GB, which left no room for two.) And as
//! the clocks change only as A, B, E and G start, the phases C, D, F and H,
//! with the bus the phase before left, are passed over: from a core settled
//! in the phase before, a pass with the same clocks and bus changes
//! nothing and gives out the same (`netlist_sm83_settles_repeating_*`).

use {
    super::{
        Begin, Bus, Halted, Sm83,
        claim::{self, MCYCLES, Recorder, settled_in},
        relation::{Net, PHASES, boundary, entry_from, in_halt, inputs, waking},
    },
    ceres_netlist::sm83::{
        CoreInputs, Flags, NetAlu, NetCore, NetCoreInterrupts, NetRegisters, NetSequencer,
        Register, Sampled, decode,
    },
};

mod instructions;
mod interrupts;
mod ready;
mod settles;
/// Phase B, where the core's clocks take a `halt_n` changed in A, and
/// phase E, where IF's lines change.
const PHASE_B: u8 = 1;
const PHASE_E: u8 = 4;
/// HALT.
const HALT: u8 = 0x76;

/// A memory whose reads give any bytes, with IF's lines any in each M-cycle
/// (from E to H, and as it ends) and before the first; IE is the caller's to set.
fn any_memory() -> Recorder {
    Recorder::new(
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
    )
}

/// Any CPU state with the low nibble of F zero, not halted.
fn any_cpu() -> Sm83 {
    Sm83 {
        af: kani::any::<u16>() & 0xFFF0,
        bc: kani::any(),
        de: kani::any(),
        hl: kani::any(),
        sp: kani::any(),
        pc: kani::any(),
        ime: kani::any(),
        ime_toggle: kani::any(),
        ..Sm83::default()
    }
}

fn any_register() -> Register {
    Register {
        q: kani::any(),
        master: kani::any(),
    }
}

fn any_flags() -> Flags {
    Flags::from_bits(kani::any())
}

/// Any state of the core, its decoded steps those of the inputs they are
/// kept for (the core writes the two together).
fn any_core() -> NetCore {
    let (op, m, cb, int, exec): (u8, u8, bool, bool, bool) = kani::any();
    kani::assume(m <= 7);
    NetCore {
        seq: NetSequencer {
            opcode: kani::any(),
            ir_next: kani::any(),
            mcyc: kani::any(),
            sel_reg_w: kani::any(),
            cb_next: kani::any(),
            cb_flag: kani::any(),
            halt: kani::any(),
            stop: kani::any(),
            halt_delayed: kani::any(),
            stop_delayed: kani::any(),
            pending_delayed: kani::any(),
            not_ready_1: kani::any(),
            not_ready_2: kani::any(),
            ime_state: kani::any(),
            ime: kani::any(),
            no_nmi: kani::any(),
            no_nmi_1: kani::any(),
            entering: kani::any(),
            int_entry: kani::any(),
            nmi_low_1: kani::any(),
            nmi_low_2: kani::any(),
            nmi_req: kani::any(),
            nmi_entering: kani::any(),
            nmi_entry: kani::any(),
        },
        regs: NetRegisters {
            a: any_register(),
            b: any_register(),
            c: any_register(),
            d: any_register(),
            e: any_register(),
            h: any_register(),
            l: any_register(),
            w: any_register(),
            z: any_register(),
            sph: any_register(),
            spl: any_register(),
            pch: any_register(),
            pcl: any_register(),
        },
        alu: NetAlu {
            flags: any_flags(),
            masters: any_flags(),
            cond_fail: kani::any(),
            z7_master: kani::any(),
            z7_delayed: kani::any(),
        },
        ints: NetCoreInterrupts {
            ie_next: kani::any(),
            ie: kani::any(),
            pending: kani::any(),
        },
        db: kani::any(),
        clk: kani::any(),
        exec_phase: kani::any(),
        fetch: kani::any(),
        sampled: Sampled {
            next_mcyc: kani::any(),
            mread: kani::any(),
            halt_step: kani::any(),
            stop: kani::any(),
            int_pending: kani::any(),
            not_ready: kani::any(),
            nmi: kani::any(),
        },
        decoded_key: u16::from(op)
            | u16::from(m) << 8
            | u16::from(cb) << 11
            | u16::from(int) << 12
            | u16::from(exec) << 13,
        decoded: decode(op, m, cb, int, exec),
    }
}

/// Any core where a fetch's M-cycle ends, with ceres's `cpu`: `any_core`
/// with what `relation::boundary` and `relation::entry_begins` both pin set
/// rather than assumed (Kani folds what is set, not what is assumed), the
/// rest anything. The interrupts' request latches are free.
fn core_after_fetch_any(cpu: &Sm83) -> NetCore {
    let mut core = any_core();
    let high = |pair: u16| pair.to_le_bytes()[1];
    let low = |pair: u16| pair.to_le_bytes()[0];
    let s = &mut core.seq;
    s.cb_next = false;
    (s.halt, s.stop, s.stop_delayed) = (false, false, false);
    (s.not_ready_1, s.not_ready_2) = (false, false);
    s.ime_state = cpu.ime ^ cpu.ime_toggle;
    (s.no_nmi, s.no_nmi_1, s.nmi_low_1, s.nmi_low_2) = (true, true, true, true);
    (s.nmi_req, s.nmi_entering, s.nmi_entry) = (false, false, false);
    s.int_entry = false;
    let r = &mut core.regs;
    (r.a.master, r.b.master, r.c.master) = (high(cpu.af), high(cpu.bc), low(cpu.bc));
    (r.d.master, r.e.master) = (high(cpu.de), low(cpu.de));
    (r.h.master, r.l.master) = (high(cpu.hl), low(cpu.hl));
    (r.sph.master, r.spl.master) = (high(cpu.sp), low(cpu.sp));
    (r.pch.master, r.pcl.master) = (high(cpu.pc), low(cpu.pc));
    core.alu.masters = Flags::from_bits(low(cpu.af));
    core.alu.cond_fail = false;
    core.ints.ie_next = core.ints.ie;
    (core.clk, core.exec_phase, core.fetch) = (false, true, true);
    core.sampled = Sampled {
        next_mcyc: 0,
        mread: false,
        halt_step: false,
        stop: false,
        int_pending: core.ints.pending != 0,
        not_ready: false,
        nmi: false,
    };
    core
}

/// Any core between instructions, ceres's `cpu` about to execute `op`.
fn core_between_any(cpu: &Sm83, op: u8) -> NetCore {
    let mut core = core_after_fetch_any(cpu);
    core.seq.ir_next = op;
    core.seq.entering = false;
    core
}

/// Any core where an interrupt's entry begins, ceres about to dispatch
/// (PC one on but after the HALT bug).
fn core_entering_any(cpu: &Sm83) -> NetCore {
    let mut core = core_after_fetch_any(cpu);
    let pc = cpu.pc.wrapping_add(u16::from(!cpu.halt_bug));
    let [pcl, pch] = pc.to_le_bytes();
    (core.regs.pch.master, core.regs.pcl.master) = (pch, pcl);
    core.seq.entering = true;
    core.seq.ime = true;
    core
}

/// Any core halting (`core_after_fetch_any`, HALT's step sampled) or
/// halted (its halt set and its clocks stopped), as `relation::in_halt` pins
/// them; the rest anything.
fn core_in_halt_any(cpu: &Sm83, halted: bool) -> NetCore {
    let mut core = core_after_fetch_any(cpu);
    core.seq.entering = false;
    core.seq.halt = halted;
    core.sampled.halt_step = !halted;
    core.sampled.int_pending = false;
    core.ints.pending = 0;
    core.seq.ime = core.seq.ime_state;
    (core.exec_phase, core.fetch) = (!halted, !halted);
    core.sampled.next_mcyc = if halted { 7 } else { 0 };
    core
}

/// Any core locked by an illegal opcode (`relation::core_locked`); the rest
/// anything.
fn core_locked_any(cpu: &Sm83) -> NetCore {
    let mut core = core_after_fetch_any(cpu);
    kani::assume(crate::sm83::relation::illegal_op(core.seq.opcode));
    core.seq.mcyc = 0;
    (core.seq.sel_reg_w, core.seq.cb_flag, core.seq.halt_delayed) = (false, false, false);
    core.seq.entering = false;
    core.seq.ime = core.seq.ime_state;
    (core.exec_phase, core.fetch) = (true, false);
    core.sampled.next_mcyc = 0;
    core
}

/// An instruction of the class `in_class` (its opcode, and the byte after
/// it, which only the CB prefix's classes look at), which ceres runs in one
/// of `counts` M-cycles with the fetch that ends it: from every related
/// pair whose run takes `mcycles`, `claim::instruction_agrees`. A class with
/// one count takes one harness; a conditional one, a harness per count,
/// which together take every run. (The count is given, not taken from
/// ceres's run: the solver would run the core for every count it cannot
/// rule out.)
fn instruction_agrees(in_class: impl Fn(u8, u8) -> bool, counts: &[usize], mcycles: usize) {
    instruction_agrees_halting(in_class, counts, mcycles, false);
}

/// The same, of a class whose instructions halt the core (`halts`), or do
/// not. (The class says which, as it says its counts: the solver would run
/// the phases of a core that may halt for every opcode it cannot rule out.)
fn instruction_agrees_halting(
    in_class: impl Fn(u8, u8) -> bool,
    counts: &[usize],
    mcycles: usize,
    halts: bool,
) {
    let op: u8 = kani::any();
    let bytes: [u8; MCYCLES] = kani::any();
    kani::assume(in_class(op, bytes[0]));
    let cpu = any_cpu();
    let core = core_between_any(&cpu, op);
    let memory = Recorder::new(
        bytes,
        kani::any(),
        kani::any(),
        kani::any(),
        core.ints.ie,
        kani::any(),
    );
    let net = Net {
        core,
        low_before: kani::any(),
        confirm: false,
        int: kani::any(),
        int_before: memory.line_before(),
        acks: 0,
        halt_n: true,
        may_halt: true,
        d: kani::any(),
        kept: kani::any(),
    };
    let related = boundary(&net.core, &cpu, op);
    let line = memory.line_before();
    kani::cover!(
        related && claim::ready(&net, &cpu, memory.ie, line),
        "an instruction of the class begins"
    );
    assert!(
        (0..=MCYCLES).all(|m| claim::may_take(op, bytes[0], m) == counts.contains(&m)),
        "the claim has the class's counts"
    );
    assert!(halts == (op == HALT), "the class halts as it says");
    assert!(
        claim::instruction_agrees(net, cpu, op, memory, mcycles, halts),
        "the instruction agrees"
    );
}
