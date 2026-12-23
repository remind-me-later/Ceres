//! The interrupt entry, HALT and the wake from it, against the netlist's
//! core.

use super::*;

/// The netlist's side around `core`, on `memory`, with `line` on IF's lines
/// before the first M-cycle.
fn net_of(core: NetCore, line: u8) -> Net {
    Net {
        core,
        low_before: kani::any(),
        confirm: false,
        int: kani::any(),
        int_before: line,
        acks: kani::any(),
        halt_n: !core.seq.halt,
        may_halt: true,
        d: kani::any(),
        kept: kani::any(),
    }
}

/// An interrupt's entry, from where it begins (`claim::entry_agrees`): ceres's
/// dispatch after its first read, and the fetch of the vector's opcode,
/// against the core's next five M-cycles, with any lines from IF and the pushes
/// anywhere.
// @assumes transcription-sm83
// @assumes sm83-memory-as-the-chip-drives-it
// @assumes sm83-requests-at-e
// @assumes sm83-not-stopped
// @assumes sm83-settles-in-one-pass
// @discharges sm83-stages-agree
#[kani::proof]
#[kani::unwind(9)]
fn netlist_sm83_interrupt_entry() {
    let mut memory = any_memory();
    let mut cpu = any_cpu();
    // Where ceres's step chose to dispatch: EI's toggle taken, IME set, PC
    // where the dispatch reads, maybe after the HALT bug.
    cpu.halt_bug = kani::any();
    cpu.ime_toggle = false;
    let net = net_of(core_entering_any(&cpu), memory.line(0));
    memory.ie = net.core.ints.ie;
    kani::cover!(
        claim::enters(&net, &cpu, memory.ie, memory.line(0)),
        "an interrupt's entry begins"
    );
    assert!(
        claim::entry_agrees(net, cpu, memory),
        "the entry agrees, to the vector's opcode"
    );
}

/// HALT, from where it was fetched (`claim::instruction_agrees`): ceres
/// executes it (its read of the next opcode, whose time it drops) and the next
/// step up to its instruction, in the same M-cycle; the core one M-cycle. Both
/// halt, or, with a request pending (the HALT bug), the next step's fetch or
/// dispatch shares HALT's M-cycle, PC not moved past it.
// @assumes transcription-sm83
// @assumes sm83-memory-as-the-chip-drives-it
// @assumes sm83-requests-at-e
// @assumes sm83-not-stopped
// @assumes sm83-settles-in-one-pass
// @discharges sm83-instruction-agrees
#[kani::proof]
#[kani::unwind(9)]
fn netlist_sm83_halt() {
    instruction_agrees_halting(|op, _| op == HALT, &[1], 1, true);
}

/// A halted M-cycle (`claim::halted_agrees`), the core halting (`halted`
/// clear: HALT's M-cycle just ended) or halted.
fn halted_mcycle(halted: bool) {
    let mut memory = any_memory();
    let mut cpu = any_cpu();
    // Halted: EI's toggle was taken by the step that fetched HALT.
    cpu.halted = Halted::Yes;
    cpu.ime_toggle = false;
    let net = net_of(core_in_halt_any(&cpu, halted), memory.line_before());
    memory.ie = net.core.ints.ie;
    kani::cover!(
        claim::halts(&net, &cpu, memory.ie, memory.line_before()),
        "both are halted"
    );
    kani::cover!(
        memory.mid(0) & memory.ie != 0,
        "a request in the halted M-cycle"
    );
    assert!(
        claim::halted_agrees(net, cpu, memory),
        "the halted M-cycle agrees"
    );
}

/// The halted M-cycle after HALT's, the core halting.
// @assumes transcription-sm83
// @assumes sm83-memory-as-the-chip-drives-it
// @assumes sm83-requests-at-e
// @assumes sm83-not-stopped
// @assumes sm83-settles-in-one-pass
// @discharges sm83-stages-agree
#[kani::proof]
#[kani::unwind(9)]
fn netlist_sm83_halted_from_halt() {
    halted_mcycle(false);
}

/// A halted M-cycle, the core halted.
// @assumes transcription-sm83
// @assumes sm83-memory-as-the-chip-drives-it
// @assumes sm83-requests-at-e
// @assumes sm83-not-stopped
// @assumes sm83-settles-in-one-pass
// @discharges sm83-stages-agree
#[kani::proof]
#[kani::unwind(9)]
fn netlist_sm83_halted() {
    halted_mcycle(true);
}

/// The wake-up, from where a halted M-cycle ended with a request
/// (`claim::wake_agrees`): ceres's step goes on from its sample (EI's toggle,
/// the wake-up, the dispatch or the fetch), the core runs an M-cycle, its halt
/// reset. The next instruction begins, or an interrupt's entry.
// @assumes transcription-sm83
// @assumes sm83-memory-as-the-chip-drives-it
// @assumes sm83-requests-at-e
// @assumes sm83-not-stopped
// @assumes sm83-settles-in-one-pass
// @discharges sm83-stages-agree
#[kani::proof]
#[kani::unwind(9)]
fn netlist_sm83_wake() {
    let mut memory = any_memory();
    let mut cpu = any_cpu();
    // Halted: EI's toggle was taken by the step that fetched HALT.
    cpu.halted = Halted::Yes;
    cpu.ime_toggle = false;
    let mut core = core_in_halt_any(&cpu, true);
    core.ints.pending = kani::any();
    core.sampled.int_pending = true;
    let net = net_of(core, memory.line_before());
    memory.ie = net.core.ints.ie;
    kani::cover!(
        claim::wakes(&net, &cpu, memory.ie, memory.line_before()),
        "a request wakes both"
    );
    assert!(claim::wake_agrees(net, cpu, memory), "the wake-up agrees");
}

/// The step that executes an illegal opcode (`claim::lock_begins_agrees`): the
/// core locks, ceres halts with IE cleared.
// @assumes transcription-sm83
// @assumes sm83-memory-as-the-chip-drives-it
// @assumes sm83-requests-at-e
// @assumes sm83-not-stopped
// @assumes sm83-settles-in-one-pass
// @discharges sm83-stages-agree
#[kani::proof]
#[kani::unwind(9)]
fn netlist_sm83_lock_begins() {
    let op: u8 = kani::any();
    kani::assume(crate::sm83::relation::illegal_op(op));
    let cpu = any_cpu();
    let core = core_between_any(&cpu, op);
    let memory = Recorder::new(
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        core.ints.ie,
        kani::any(),
    );
    let net = net_of(core, memory.line_before());
    kani::cover!(
        boundary(&net.core, &cpu, op) && claim::ready(&net, &cpu, memory.ie, memory.line_before()),
        "an illegal opcode begins"
    );
    assert!(
        claim::lock_begins_agrees(net, cpu, op, memory),
        "the illegal opcode's step agrees"
    );
}

/// A locked M-cycle (`claim::locked_agrees`): the core makes no access
/// whatever IF's lines, ceres is halted for good.
// @assumes transcription-sm83
// @assumes sm83-memory-as-the-chip-drives-it
// @assumes sm83-requests-at-e
// @assumes sm83-not-stopped
// @assumes sm83-settles-in-one-pass
// @discharges sm83-stages-agree
#[kani::proof]
#[kani::unwind(9)]
fn netlist_sm83_locked() {
    let mut memory = any_memory();
    let mut cpu = any_cpu();
    cpu.halted = Halted::Yes;
    cpu.ime_toggle = false;
    let net = net_of(core_locked_any(&cpu), memory.line_before());
    memory.ie = 0;
    kani::cover!(
        claim::locks(&net, &cpu, memory.ie, memory.line_before()),
        "both are locked"
    );
    kani::cover!(
        memory.mid(0) & net.core.ints.ie != 0,
        "a request in the locked M-cycle"
    );
    assert!(
        claim::locked_agrees(net, cpu, memory),
        "the locked M-cycle agrees"
    );
}
