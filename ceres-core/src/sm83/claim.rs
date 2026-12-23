//! An instruction of ceres's CPU against the netlist's core, as one function
//! that Kani proves (`bisim`'s harnesses, a class of instructions each) and
//! Aeneas takes to Lean.
//!
//! The bus both run on records: a memory whose reads give the bytes it is
//! given, one an M-cycle, and which keeps each M-cycle's access. Ceres's CPU
//! runs on it whole; what it does in an M-cycle depends on the bytes of the
//! M-cycles before (`reads_ahead_free`), so a run on the bytes read so far
//! tells the next access: that is how Lean takes ceres's CPU an M-cycle at a
//! time.
//!
//! Written as Aeneas takes it, as ceres-netlist is (see its crate
//! documentation).
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, only Charon reads the claims (`lean/translate.sh`)"
    )
)]
#![expect(
    clippy::trivially_copy_pass_by_ref,
    clippy::option_if_let_else,
    clippy::cast_sign_loss,
    reason = "Aeneas (Lean) takes this module: a lazy && or || is a branch, and it models no Option combinators"
)]

use super::{
    Begin, Bus, Sm83,
    relation::{
        Access, Net, PHASES, boundary, core_locked, entry_from, illegal_op, in_halt, inputs, waking,
    },
};
use ceres_netlist::sm83::{NetCore, decode};

/// The most M-cycles an instruction takes with the fetch that ends it.
pub(super) const MCYCLES: usize = 7;
/// IE's address.
pub(super) const IE_ADDR: u16 = 0xFFFF;
/// IF's lines.
const LINES: u8 = 0x1F;

/// The array's byte at `m`, 0 past its end.
pub(super) const fn byte_at(bytes: &[u8; MCYCLES], m: usize) -> u8 {
    if m < MCYCLES { bytes[m] } else { 0 }
}

/// The access in M-cycle `m`, none past the last kept.
pub(super) const fn access_at(trace: &[Access; MCYCLES], m: usize) -> Access {
    if m < MCYCLES { trace[m] } else { Access::Idle }
}

/// Two accesses alike, the bytes read among them.
pub(super) const fn same_access(a: Access, b: Access) -> bool {
    match (a, b) {
        (Access::Idle, Access::Idle) => true,
        (Access::Read(a, x), Access::Read(b, y)) | (Access::Write(a, x), Access::Write(b, y)) => {
            (a == b) & (x == y)
        }
        _ => false,
    }
}

/// Two accesses alike but for the byte a read gives.
const fn same_request(a: Access, b: Access) -> bool {
    match (a, b) {
        (Access::Idle, Access::Idle) => true,
        (Access::Read(a, _), Access::Read(b, _)) => a == b,
        (Access::Write(a, x), Access::Write(b, y)) => (a == b) & (x == y),
        _ => false,
    }
}

/// A memory whose reads give `bytes`, one an M-cycle, and which remembers
/// each M-cycle's access; with IE, and IF's `lines` in each M-cycle from its
/// phase E on (and `before` the first). It keeps time as ceres's bus does
/// (`cpu_bus`), as the co-simulation's does: an access flushes the time
/// deferred, happens at its M-cycle's start and defers four dots; `tick`
/// defers four more, `defer` flushes all but some, `advance` moves time on,
/// `drop_deferred` forgets what is deferred, and a step's end flushes it.
/// Each access is in the M-cycle its time falls in, and two in one must be
/// the same (HALT's read, whose time ceres drops, and the fetch after it;
/// `clash` else). IF has two values an M-cycle: `mids`, from its E to its H,
/// and `lines`, as it ends (the core's latch holds that from the next E, and
/// takes the first only while the core is halted, its latch open). At an
/// M-cycle's start ceres finds IF as the M-cycle before ended, and once into
/// it, from its E to its H; it acknowledges in the M-cycle under way.
#[derive(Clone, Copy)]
pub(super) struct Recorder {
    pub bytes: [u8; MCYCLES],
    pub trace: [Access; MCYCLES],
    /// The M-cycles that had an access, or the last's index and one.
    pub count: usize,
    pub lines: [u8; MCYCLES],
    pub mids: [u8; MCYCLES],
    pub before: u8,
    pub ie: u8,
    pub acked: u8,
    pub acks: [u8; MCYCLES],
    /// The time, in dots, and the dots deferred.
    pub time: usize,
    pub deferred: usize,
    /// What a look at the memory out of time gives.
    pub peeked: u8,
    /// Two accesses in an M-cycle differed, or fell out of order.
    pub clash: bool,
}

impl Recorder {
    pub(super) const fn new(
        bytes: [u8; MCYCLES],
        lines: [u8; MCYCLES],
        mids: [u8; MCYCLES],
        before: u8,
        ie: u8,
        peeked: u8,
    ) -> Self {
        Self {
            bytes,
            trace: [Access::Idle; MCYCLES],
            count: 0,
            lines,
            mids,
            before,
            ie,
            acked: 0,
            acks: [0; MCYCLES],
            time: 0,
            deferred: 0,
            peeked,
            clash: false,
        }
    }

    /// IF's lines as M-cycle `m` ends, at the next E.
    pub(super) const fn line(&self, m: usize) -> u8 {
        byte_at(&self.lines, m) & LINES
    }

    /// IF's lines in M-cycle `m`, from its E to its H.
    pub(super) const fn mid(&self, m: usize) -> u8 {
        byte_at(&self.mids, m) & LINES
    }

    /// The lines before the first M-cycle's E.
    pub(super) const fn line_before(&self) -> u8 {
        self.before & LINES
    }

    /// IF where the time is (see the struct).
    const fn flags(&self) -> u8 {
        let now = self.time >> 2;
        if self.time & 3 != 0 {
            self.mid(now)
        } else if now == 0 {
            self.line_before()
        } else {
            self.line(now - 1)
        }
    }

    /// `access` in M-cycle `m`.
    const fn record(&mut self, m: usize, access: Access) {
        if m < self.count {
            self.clash |= !same_access(access_at(&self.trace, m), access);
        } else {
            if m < MCYCLES {
                self.trace[m] = access;
            }
            self.count = m + 1;
        }
    }

    /// An access starts: the time deferred flushed, four dots deferred; its
    /// M-cycle.
    const fn start(&mut self) -> usize {
        self.time += self.deferred;
        self.deferred = 4;
        self.time >> 2
    }

    /// A step's end: the time deferred flushed.
    pub(super) const fn end_step(&mut self) {
        self.time += self.deferred;
        self.deferred = 0;
    }
}

/// Dots, as `Bus` counts them (none is negative here).
const fn dots(t_cycles: i32) -> usize {
    if t_cycles < 0 { 0 } else { t_cycles as usize }
}

impl Bus for Recorder {
    fn tick(&mut self) {
        let m = (self.time + self.deferred) >> 2;
        self.deferred += 4;
        self.record(m, Access::Idle);
    }

    fn read(&mut self, addr: u16) -> u8 {
        let m = self.start();
        // IE answers at its address, as the core's own register does.
        let value = if addr == IE_ADDR {
            self.ie
        } else {
            byte_at(&self.bytes, m)
        };
        self.record(m, Access::Read(addr, value));
        value
    }

    fn write(&mut self, addr: u16, val: u8) {
        if addr == IE_ADDR {
            self.ie = val;
        }
        let m = self.start();
        self.record(m, Access::Write(addr, val));
    }

    fn tick_oam_bug(&mut self, _: u16) {
        let m = self.start();
        self.record(m, Access::Idle);
    }

    fn peek(&self, _: u16) -> u8 {
        self.peeked
    }

    fn flush(&mut self) {}

    fn defer(&mut self, t_cycles: i32) {
        let keep = dots(t_cycles);
        if self.deferred > keep {
            self.time += self.deferred - keep;
        }
        self.deferred = keep;
    }

    fn drop_deferred(&mut self) {
        self.deferred = 0;
    }

    fn advance(&mut self, t_cycles: i32) {
        self.time += dots(t_cycles);
    }

    fn is_cgb_hardware(&self) -> bool {
        false
    }

    fn interrupts_pending(&self) -> bool {
        self.flags() & self.ie & LINES != 0
    }

    fn read_if(&self) -> u8 {
        0xE0 | self.flags()
    }

    fn read_ie(&self) -> u8 {
        self.ie
    }

    fn ack_interrupt(&mut self, bit: u8) {
        self.acked |= bit;
        let m = self.time >> 2;
        if m < MCYCLES {
            self.acks[m] |= bit;
        }
    }

    fn clear_ie(&mut self) {
        self.ie = 0;
    }
    fn trigger_oam_bug(&mut self, _: u16) {}
    fn dma_run(&mut self, _: bool) {}
    fn dma_finish_before_halt(&mut self) {}
    fn tick_hdma(&mut self) {}
    fn hdma_request_pending(&self) -> bool {
        false
    }
    fn note_halt_prefetch(&mut self) {}
    fn set_halted(&mut self, _: bool) {}
    fn is_stopped(&self) -> bool {
        false
    }
    fn enter_stop(&mut self, _: bool) {}
    fn wake_from_stop(&mut self) {}
    fn leave_stop(&mut self) {}
    fn speed_switch_requested(&self) -> bool {
        false
    }
    fn begin_speed_switch(&mut self, _: bool) {}
    fn clear_speed_switch_halt(&mut self) {}
    fn take_unhalt(&mut self) -> bool {
        false
    }
}

/// The core is settled in `phase` with `d` on the chip's data bus, its
/// keeper holding `kept`, `int` on IF's lines and its clocks running if
/// `clk_ena`: a pass changes nothing.
pub(super) fn settled_in(
    core: &NetCore,
    phase: u8,
    d: u8,
    kept: u8,
    int: u8,
    clk_ena: bool,
) -> bool {
    let i = inputs(phase, d, int, clk_ena);
    let mut again = *core;
    again.settle_once(&i, kept);
    (core.clk == i.clk) & (core.exec_phase == i.exec_phase) & again.settled(core)
}

/// The core's first `mcycles` M-cycles against ceres's accesses in `memory`,
/// with IF's lines as `memory` has them, less what the core acknowledged:
/// each the same, and the same acknowledge. IE's register drives the bus at
/// its address, not the memory.
pub(super) fn core_follows(net: &mut Net, memory: &Recorder, mcycles: usize) -> bool {
    core_follows_from(net, memory, 0, mcycles)
}

/// The same from M-cycle `first` to before `last`.
pub(super) fn core_follows_from(
    net: &mut Net,
    memory: &Recorder,
    first: usize,
    last: usize,
) -> bool {
    let mut acked = 0;
    let mut same = true;
    let mut m = first;
    while m < last {
        let byte = byte_at(&memory.bytes, m);
        net.int = memory.mid(m) & !acked;
        let access = net.mcycle(|addr| if addr == IE_ADDR { 0xFF } else { byte });
        same &= match access {
            // The bus repeats where the clocks do.
            None => false,
            Some(access) => same_access(access, access_at(&memory.trace, m)),
        };
        same &= net.acks == byte_at(&memory.acks, m);
        acked |= net.acks;
        net.int_before = memory.line(m);
        m += 1;
    }
    same
}

/// Ceres from where an instruction begins: not halted, nothing left from a
/// HALT or an opcode read ahead, F's low nibble clear.
pub(super) const fn running(cpu: &Sm83) -> bool {
    (cpu.af << 12 == 0)
        & !cpu.is_halted
        & !cpu.just_halted
        & !cpu.halt_bug
        & cpu.prefetched.is_none()
}

/// The core's decoded steps are those of the inputs they are kept for (the
/// core writes the two together).
pub(super) fn keyed(core: &NetCore) -> bool {
    let key = core.decoded_key;
    let op = (key & 0xFF) as u8;
    let m = ((key >> 8) & 7) as u8;
    let steps = decode(
        op,
        m,
        (key >> 11) & 1 != 0,
        (key >> 12) & 1 != 0,
        (key >> 13) & 1 != 0,
    );
    (key >> 14 == 0) & (core.decoded == steps)
}

/// The core where an M-cycle ends, beside its control state: settled in the
/// last phase with the bus as it was (`Net::d`, `Net::kept`) and IF's lines as
/// the M-cycle had them (`Net::int`), `line` the next, its steps its own, its clocks running but while it is halted,
/// and IE `ie`.
pub(super) fn core_ready(net: &Net, ie: u8, line: u8) -> bool {
    keyed(&net.core)
        & settled_in(&net.core, PHASES - 1, net.d, net.kept, net.int, net.halt_n)
        & (ie == net.core.ints.ie)
        & (net.int_before == line)
        & (net.halt_n != net.core.seq.halt)
        & net.may_halt
        & !net.confirm
}

/// The two where an instruction's M-cycles begin or end, beside `boundary`:
/// ceres runs, and the core is ready.
pub(super) fn ready(net: &Net, cpu: &Sm83, ie: u8, line: u8) -> bool {
    running(cpu) & core_ready(net, ie, line)
}

/// The two where an interrupt's entry begins: ceres is about to dispatch, EI's
/// toggle taken, maybe after the HALT bug.
pub(super) fn enters(net: &Net, cpu: &Sm83, ie: u8, line: u8) -> bool {
    entry_from(&net.core, cpu)
        & (cpu.af << 12 == 0)
        & !cpu.is_halted
        & !cpu.just_halted
        & !cpu.ime_toggle
        & cpu.prefetched.is_none()
        & core_ready(net, ie, line)
}

/// Ceres halted, past its first halted step (which shares HALT's M-cycle),
/// EI's toggle taken, no HALT bug, no opcode read ahead.
pub(super) const fn halted_after(cpu: &Sm83) -> bool {
    (cpu.af << 12 == 0)
        & cpu.is_halted
        & !cpu.just_halted
        & !cpu.ime_toggle
        & !cpu.halt_bug
        & cpu.prefetched.is_none()
}

/// The two where a halted M-cycle begins or ends, both still halted.
pub(super) fn halts(net: &Net, cpu: &Sm83, ie: u8, line: u8) -> bool {
    in_halt(&net.core, cpu) & halted_after(cpu) & core_ready(net, ie, line)
}

/// The two where a halted M-cycle ended with a request: ceres's halted step
/// sampled it, and the core's latch, open the whole M-cycle, took the lines as
/// they were from its E to its H; they are there still as it ends.
pub(super) fn wakes(net: &Net, cpu: &Sm83, ie: u8, line: u8) -> bool {
    waking(&net.core, cpu)
        & halted_after(cpu)
        & (net.core.ints.pending == net.int & ie)
        & (net.int & !line == 0)
        & core_ready(net, ie, line)
}

/// Where ceres's run leaves the two, by what its next step's `begin` chose: the
/// next instruction begins, an interrupt's entry does, or both halt.
fn left(net: &Net, cpu: &Sm83, begun: &Begin, ie: u8, line: u8) -> bool {
    match *begun {
        Begin::Fetched(opcode) => boundary(&net.core, cpu, opcode) & ready(net, cpu, ie, line),
        Begin::Dispatch => enters(net, cpu, ie, line),
        Begin::Halted => halts(net, cpu, ie, line),
    }
}

/// Ceres's instruction `op` on `memory`, to where the next begins: its own
/// M-cycles, then the next step's up to its instruction (the fetch, or an
/// interrupt's dispatch's first read, at PC).
pub(super) fn ceres_runs(cpu: &mut Sm83, op: u8, memory: &mut Recorder) -> Begin {
    // As `run` does: an EI just before counts from here on (no interrupt is
    // taken here: the core's fetch did not take one).
    cpu.take_ime_toggle();
    cpu.exec(memory, op);
    memory.end_step();
    let begun = cpu.begin(memory);
    if matches!(begun, Begin::Dispatch) {
        memory.read(cpu.pc);
    }
    begun
}

/// The M-cycles `op` takes with the fetch that ends it, its condition false
/// and true (the same twice if it has none), the CB prefix's instructions and
/// those that are none apart.
const fn counts(op: u8) -> (usize, usize) {
    let (low, pair, cc) = (op & 0xC7, op & 0xCF, op & 0xE7);
    if op == 0x76 {
        // HALT, whose fetch is the next step's.
        (1, 1)
    } else if (op == 0x18) | (cc == 0x20) {
        (2, 3)
    } else if cc == 0xC0 {
        (2, 5)
    } else if (op == 0xC3) | (cc == 0xC2) {
        (3, 4)
    } else if (op == 0xCD) | (cc == 0xC4) {
        (3, 6)
    } else if op == 0x08 {
        (5, 5)
    } else if (pair == 0xC5)
        | (low == 0xC7)
        | (op & 0xEF == 0xC9)
        | (op & 0xEF == 0xEA)
        | (op == 0xE8)
    {
        (4, 4)
    } else if (pair == 0x01)
        | ((op >= 0x34) & (op <= 0x36))
        | (pair == 0xC1)
        | (op & 0xEF == 0xE0)
        | (op == 0xF8)
    {
        (3, 3)
    } else if (low == 0x06)
        | (low == 0xC6)
        | (low == 0x46)
        | (op & 0xF8 == 0x70)
        | (low == 0x86)
        | (low == 0x03)
        | (pair == 0x09)
        | (low == 0x02)
        | (op & 0xEF == 0xE2)
        | (op == 0xF9)
    {
        (2, 2)
    } else {
        (1, 1)
    }
}

/// The M-cycles instruction `op` may take with the fetch that ends it, the
/// byte after it `cb` (which the CB prefix looks at); STOP and the
/// eleven that are not instructions take none of these.
pub(super) const fn may_take(op: u8, cb: u8, count: usize) -> bool {
    if op == 0xCB {
        // A register's; BIT b,(HL); the others on (HL).
        let of_cb = if cb & 7 != 6 {
            2
        } else if cb & 0xC0 == 0x40 {
            3
        } else {
            4
        };
        count == of_cb
    } else {
        let (a, b) = counts(op);
        legal(op) & ((count == a) | (count == b))
    }
}

/// The M-cycles `op` may take, whatever the byte after it.
const fn could_take(op: u8, count: usize) -> bool {
    if op == 0xCB {
        (count >= 2) & (count <= 4)
    } else {
        may_take(op, 0, count)
    }
}

/// The byte the first M-cycle read (IE's, where PC is there), 0 if it read
/// none.
const fn first_read(memory: &Recorder) -> u8 {
    match access_at(&memory.trace, 0) {
        Access::Read(_, value) => value,
        Access::Idle | Access::Write(..) => 0,
    }
}

/// An instruction `op`, from every related pair whose run takes `mcycles`
/// M-cycles: the accesses agree, and the pair is related again, at the next
/// instruction (`boundary` and `ready`) or where an interrupt's entry begins
/// (`entry_from`); and ceres takes one of the instruction's counts. `halts`:
/// the instruction may halt the core (HALT alone); of any other the core must
/// keep its clocks running (`Net::may_halt`), which the proofs then fold.
/// True for every argument where no access reaches IF (the IF block's) and
/// `halts` is the instruction's.
pub(super) fn instruction_agrees(
    net: Net,
    cpu: Sm83,
    op: u8,
    memory: Recorder,
    mcycles: usize,
    halts: bool,
) -> bool {
    let mut net = net;
    let mut cpu = cpu;
    let mut memory = memory;
    if !could_take(op, mcycles)
        | !boundary(&net.core, &cpu, op)
        | !ready(&net, &cpu, memory.ie, memory.line_before())
    {
        return true;
    }
    let (bytes, lines, mids) = (memory.bytes, memory.lines, memory.mids);
    let begun = ceres_runs(&mut cpu, op, &mut memory);
    // The run leaves them, and acknowledges nothing: Lean is told so here,
    // rather than by `exec`.
    (memory.bytes, memory.lines, memory.mids) = (bytes, lines, mids);
    let acked = memory.acked != 0;
    memory.acks = [0; MCYCLES];
    if memory.clash | acked | !may_take(op, first_read(&memory), memory.count) {
        return false;
    }
    if memory.count != mcycles {
        return true;
    }
    net.may_halt = halts;
    let same = core_follows(&mut net, &memory, mcycles);
    net.may_halt = true;
    let line = memory.line(mcycles - 1);
    same & left(&net, &cpu, &begun, memory.ie, line)
}

/// An interrupt's entry on ceres: the dispatch, whose first read was the
/// fetch's M-cycle (the memory's first), and the next step up to its
/// instruction, the fetch at the vector.
pub(super) fn ceres_enters(cpu: &mut Sm83, memory: &mut Recorder) -> Begin {
    cpu.dispatch_interrupt(memory);
    memory.end_step();
    cpu.begin(memory)
}

/// The M-cycles of an interrupt's entry, with the fetch it takes, which is
/// the instruction before's last.
pub(super) const ENTRY: usize = 6;

/// An interrupt's entry, from where it begins (`enters`, after the fetch it
/// takes, the memory's first M-cycle): the core's next five M-cycles make the
/// same accesses and acknowledges, and the vector's instruction begins. The
/// pushes may write IE, which can take the request away (neither acknowledges,
/// both jump to 0). True for every argument.
pub(super) fn entry_agrees(net: Net, cpu: Sm83, memory: Recorder) -> bool {
    let mut net = net;
    let mut cpu = cpu;
    let mut memory = memory;
    if !enters(&net, &cpu, memory.ie, memory.line(0)) {
        return true;
    }
    let (bytes, lines, mids) = (memory.bytes, memory.lines, memory.mids);
    let begun = ceres_enters(&mut cpu, &mut memory);
    (memory.bytes, memory.lines, memory.mids) = (bytes, lines, mids);
    if memory.clash | (memory.count != ENTRY) {
        return false;
    }
    // An M-cycle at a time: the acknowledge comes in the fifth, and takes its
    // request off the lines from the next. The core keeps its clocks running.
    net.may_halt = false;
    let first = core_follows_from(&mut net, &memory, 1, 2);
    let second = core_follows_from(&mut net, &memory, 2, 3);
    let third = core_follows_from(&mut net, &memory, 3, 4);
    let fourth = core_follows_from(&mut net, &memory, 4, 5);
    let last = core_follows_from(&mut net, &memory, 5, ENTRY);
    net.may_halt = true;
    let line = memory.line(ENTRY - 1);
    let vector = match begun {
        Begin::Fetched(opcode) => {
            boundary(&net.core, &cpu, opcode) & ready(&net, &cpu, memory.ie, line)
        }
        Begin::Dispatch | Begin::Halted => false,
    };
    first & second & third & fourth & last & vector
}

/// Ceres's halted step: whether it sampled a request, and, if not, its choice,
/// to halt on.
pub(super) fn ceres_halted(cpu: &mut Sm83, memory: &mut Recorder) -> (bool, bool) {
    let requested = cpu.sample(memory);
    if requested {
        (true, true)
    } else {
        let begun = cpu.choose(memory, false);
        (false, matches!(begun, Begin::Halted))
    }
}

/// The requests of the first M-cycle's E to H are there as it ends: nothing
/// takes one away while the CPU is halted.
const fn stays(memory: &Recorder) -> bool {
    memory.mid(0) & !memory.line(0) == 0
}

/// A halted M-cycle, from both halted (`halts`): the core makes no access, and
/// both are halted after it, or, where ceres sampled a request, about to wake
/// (`wakes`). True for every argument.
pub(super) fn halted_agrees(net: Net, cpu: Sm83, memory: Recorder) -> bool {
    let mut net = net;
    let mut cpu = cpu;
    let mut memory = memory;
    if !halts(&net, &cpu, memory.ie, memory.line_before()) | !stays(&memory) {
        return true;
    }
    let (bytes, lines, mids) = (memory.bytes, memory.lines, memory.mids);
    let (requested, halted) = ceres_halted(&mut cpu, &mut memory);
    (memory.bytes, memory.lines, memory.mids) = (bytes, lines, mids);
    let quiet = !memory.clash & (memory.count == 0) & (memory.acked == 0);
    memory.acks = [0; MCYCLES];
    let same = core_follows(&mut net, &memory, 1);
    let line = memory.line(0);
    let after = if requested {
        wakes(&net, &cpu, memory.ie, line)
    } else {
        halts(&net, &cpu, memory.ie, line)
    };
    quiet & halted & same & after
}

/// Ceres's wake-up: its step goes on from the request it sampled, to the next
/// instruction's fetch or a dispatch's first read.
pub(super) fn ceres_wakes(cpu: &mut Sm83, memory: &mut Recorder) -> Begin {
    let begun = cpu.choose(memory, true);
    if matches!(begun, Begin::Dispatch) {
        memory.read(cpu.pc);
    }
    begun
}

/// The wake-up's M-cycle, from where a halted M-cycle ended with a request
/// (`wakes`): the same access, and the next instruction begins, or an
/// interrupt's entry. True for every argument.
pub(super) fn wake_agrees(net: Net, cpu: Sm83, memory: Recorder) -> bool {
    let mut net = net;
    let mut cpu = cpu;
    let mut memory = memory;
    if !wakes(&net, &cpu, memory.ie, memory.line_before()) {
        return true;
    }
    let (bytes, lines, mids) = (memory.bytes, memory.lines, memory.mids);
    let begun = ceres_wakes(&mut cpu, &mut memory);
    (memory.bytes, memory.lines, memory.mids) = (bytes, lines, mids);
    if memory.clash | (memory.count != 1) | (memory.acked != 0) {
        return false;
    }
    memory.acks = [0; MCYCLES];
    let same = core_follows(&mut net, &memory, 1);
    let woken = !matches!(begun, Begin::Halted);
    woken & same & left(&net, &cpu, &begun, memory.ie, memory.line(0))
}

/// The two where an illegal opcode has locked the core and ceres: the core
/// is locked, ceres halted with IE cleared (its bus's), as a halted CPU is.
pub(super) fn locks(net: &Net, cpu: &Sm83, ie: u8, line: u8) -> bool {
    core_locked(&net.core) & halted_after(cpu) & (ie == 0) & core_ready(net, net.core.ints.ie, line)
}

/// The step that executes an illegal opcode, from where it begins (`ready`):
/// ceres clears IE and halts, and its next step sampled nothing; the core
/// makes no access and acknowledges none, and is locked. True for every
/// argument.
pub(super) fn lock_begins_agrees(net: Net, cpu: Sm83, op: u8, memory: Recorder) -> bool {
    let mut net = net;
    let mut cpu = cpu;
    let mut memory = memory;
    if !illegal_op(op)
        | !boundary(&net.core, &cpu, op)
        | !ready(&net, &cpu, memory.ie, memory.line_before())
    {
        return true;
    }
    let (bytes, lines, mids) = (memory.bytes, memory.lines, memory.mids);
    let begun = ceres_runs(&mut cpu, op, &mut memory);
    (memory.bytes, memory.lines, memory.mids) = (bytes, lines, mids);
    let quiet = !memory.clash & (memory.count == 0) & (memory.acked == 0);
    memory.acks = [0; MCYCLES];
    let same = core_follows(&mut net, &memory, 1);
    let line = memory.line(0);
    quiet & matches!(begun, Begin::Halted) & same & locks(&net, &cpu, memory.ie, line)
}

/// A locked M-cycle, from both locked (`locks`): ceres's halted step samples
/// no request (its IE is clear), the core makes no access and acknowledges
/// none, and both are locked after it, whatever IF's lines. True for every
/// argument.
pub(super) fn locked_agrees(net: Net, cpu: Sm83, memory: Recorder) -> bool {
    let mut net = net;
    let mut cpu = cpu;
    let mut memory = memory;
    if !locks(&net, &cpu, memory.ie, memory.line_before()) {
        return true;
    }
    let (bytes, lines, mids) = (memory.bytes, memory.lines, memory.mids);
    let (requested, halted) = ceres_halted(&mut cpu, &mut memory);
    (memory.bytes, memory.lines, memory.mids) = (bytes, lines, mids);
    let quiet = !memory.clash & (memory.count == 0) & (memory.acked == 0);
    memory.acks = [0; MCYCLES];
    let same = core_follows(&mut net, &memory, 1);
    let line = memory.line(0);
    quiet & !requested & halted & same & locks(&net, &cpu, memory.ie, line)
}

/// `op` is an instruction the claim takes (`may_take`).
const fn legal(op: u8) -> bool {
    !matches!(
        op,
        0x10 | 0xD3 | 0xDB | 0xDD | 0xE3 | 0xE4 | 0xEB | 0xEC | 0xED | 0xF4 | 0xFC | 0xFD
    )
}

/// The same CPU again, where it runs (`running`).
const fn twin(cpu: &Sm83) -> Sm83 {
    Sm83 {
        af: cpu.af,
        bc: cpu.bc,
        de: cpu.de,
        hl: cpu.hl,
        sp: cpu.sp,
        pc: cpu.pc,
        ime: cpu.ime,
        ime_toggle: cpu.ime_toggle,
        just_halted: false,
        halt_bug: false,
        prefetched: None,
        is_halted: false,
        #[cfg(feature = "debug")]
        has_executed_illegal_opcode: false,
        #[cfg(feature = "debug")]
        ld_b_b_breakpoint: false,
    }
}

/// The same CPU again, whatever its state.
const fn copy(cpu: &Sm83) -> Sm83 {
    Sm83 {
        af: cpu.af,
        bc: cpu.bc,
        de: cpu.de,
        hl: cpu.hl,
        sp: cpu.sp,
        pc: cpu.pc,
        ime: cpu.ime,
        ime_toggle: cpu.ime_toggle,
        just_halted: cpu.just_halted,
        halt_bug: cpu.halt_bug,
        prefetched: cpu.prefetched,
        is_halted: cpu.is_halted,
        #[cfg(feature = "debug")]
        has_executed_illegal_opcode: cpu.has_executed_illegal_opcode,
        #[cfg(feature = "debug")]
        ld_b_b_breakpoint: cpu.ld_b_b_breakpoint,
    }
}

/// Two CPUs alike in every register and flag.
const fn same_cpu(a: &Sm83, b: &Sm83) -> bool {
    let prefetched = match (a.prefetched, b.prefetched) {
        (None, None) => true,
        (Some(x), Some(y)) => x == y,
        _ => false,
    };
    (a.af == b.af)
        & (a.bc == b.bc)
        & (a.de == b.de)
        & (a.hl == b.hl)
        & (a.sp == b.sp)
        & (a.pc == b.pc)
        & (a.ime == b.ime)
        & (a.ime_toggle == b.ime_toggle)
        & (a.just_halted == b.just_halted)
        & (a.halt_bug == b.halt_bug)
        & prefetched
        & (a.is_halted == b.is_halted)
}

/// Two choices of `Sm83::begin` alike.
const fn same_begin(a: &Begin, b: &Begin) -> bool {
    match (a, b) {
        (&Begin::Halted, &Begin::Halted) | (&Begin::Dispatch, &Begin::Dispatch) => true,
        (&Begin::Fetched(x), &Begin::Fetched(y)) => x == y,
        _ => false,
    }
}

/// Two accesses that write the same, or neither of which writes.
const fn same_write(a: Access, b: Access) -> bool {
    match (a, b) {
        (Access::Write(a, x), Access::Write(b, y)) => (a == b) & (x == y),
        (Access::Write(..), _) | (_, Access::Write(..)) => false,
        _ => true,
    }
}

/// A stage of ceres's CPU, as Lean's `cerCpu` runs it: an instruction's, an
/// interrupt's entry, a halted step (a locked one too), the wake-up.
#[derive(Clone, Copy)]
pub(super) enum Run {
    Instr,
    Entry,
    Halted,
    Wakes,
}

/// The stage's run on `memory`: what it chose, and whether a halted step
/// sampled a request.
fn run_stage(run: Run, cpu: &mut Sm83, op: u8, memory: &mut Recorder) -> (Begin, bool) {
    match run {
        Run::Instr => (ceres_runs(cpu, op, memory), false),
        Run::Entry => (ceres_enters(cpu, memory), false),
        Run::Halted => {
            let (requested, _) = ceres_halted(cpu, memory);
            (Begin::Halted, requested)
        }
        Run::Wakes => (ceres_wakes(cpu, memory), false),
    }
}

/// Ceres's writes do not depend on IF's lines: with other lines as each
/// M-cycle ends (`lines`) and before the first (`before`), a stage's run
/// writes the same in M-cycle `m`, or neither run writes there. True for
/// every argument.
pub(super) fn writes_lines_free(
    run: Run,
    cpu: Sm83,
    op: u8,
    memory: Recorder,
    lines: [u8; MCYCLES],
    before: u8,
    m: usize,
) -> bool {
    let mut a = memory;
    let mut b = memory;
    b.lines = lines;
    b.before = before;
    let mut cpu_b = copy(&cpu);
    let mut cpu_a = cpu;
    run_stage(run, &mut cpu_a, op, &mut a);
    run_stage(run, &mut cpu_b, op, &mut b);
    same_write(access_at(&a.trace, m), access_at(&b.trace, m))
}

/// A stage's run does not look at IF's lines as its last M-cycle `m` ends:
/// with other lines there it makes as many M-cycles and chooses the same,
/// leaving the same CPU and IE. Its last M-cycle is the fetch of an
/// instruction's (none for one that locks the CPU), the vector's fetch of an
/// entry's, and any of a halted step's or a wake-up's, which look at none of
/// IF's lines as an M-cycle ends. An instruction's from where it begins, the
/// CPU running (`running`), and STOP apart: left by the joypad, it halts
/// after its operand's read, and samples IF as that M-cycle ends. True for
/// every argument.
pub(super) fn last_line_free(
    run: Run,
    cpu: Sm83,
    op: u8,
    memory: Recorder,
    line: u8,
    m: usize,
) -> bool {
    let instr = matches!(run, Run::Instr);
    let left_out = instr & (!running(&cpu) | (op == 0x10));
    if left_out | (m >= MCYCLES) {
        return true;
    }
    let mut a = memory;
    let mut b = memory;
    b.lines[m] = line;
    let mut cpu_b = copy(&cpu);
    let mut cpu_a = cpu;
    let (begun_a, requested_a) = run_stage(run, &mut cpu_a, op, &mut a);
    let (begun_b, requested_b) = run_stage(run, &mut cpu_b, op, &mut b);
    let last = match run {
        Run::Instr => (m + 1 >= a.count) | illegal_op(op),
        Run::Entry => m + 1 >= ENTRY,
        Run::Halted | Run::Wakes => true,
    };
    if !last {
        return true;
    }
    (a.count == b.count)
        & same_begin(&begun_a, &begun_b)
        & (requested_a == requested_b)
        & same_cpu(&cpu_a, &cpu_b)
        & (a.ie == b.ie)
}

/// Ceres's access in M-cycle `m` does not depend on the byte the memory
/// gives in it, nor on IF's lines in it: with another byte and other lines
/// there it makes the same request, and either both runs have ended
/// before it or neither has. (So an access depends on the bytes before it
/// alone: those after it are changed one at a time.)
pub(super) fn reads_ahead_free(
    cpu: Sm83,
    op: u8,
    memory: Recorder,
    byte: u8,
    line: u8,
    mid: u8,
    m: usize,
) -> bool {
    let takes = running(&cpu) & legal(op);
    if !takes | (m >= MCYCLES) {
        return true;
    }
    let mut a = memory;
    let mut b = memory;
    b.bytes[m] = byte;
    b.lines[m] = line;
    b.mids[m] = mid;
    let mut cpu_b = twin(&cpu);
    let mut cpu_a = cpu;
    ceres_runs(&mut cpu_a, op, &mut a);
    ceres_runs(&mut cpu_b, op, &mut b);
    ((m < a.count) == (m < b.count)) & same_request(access_at(&a.trace, m), access_at(&b.trace, m))
}
