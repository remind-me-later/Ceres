# The SM83 in the whole-DMG theorem

*Explanation: a design note on the SM83 in the top theorem.*

A design note, written before the work: what `lean/`'s top theorem needs of
the CPU, what Kani proves of it today, and how the two are to meet. The
first step is one class of instructions end to end; the rest follows only if
that holds.

## What is missing

`Steps.closeAheadD` (`lean/Ceres/Bisim/Close.lean`) closes any CPU around
the bus: it takes a machine that gives its access each M-cycle (`outN`,
`outC`), takes back what the bus gave (`nextN`, `nextC`), and whose related
states stay related (`hOut`, `hNext`). Nothing says that ceres's CPU is such
a machine, nor the netlist's core.

Kani proves more than that and less. `netlist_sm83_*` takes each class of
instructions from every related pair (`boundary`), runs ceres's `exec` and
the core's M-cycles on a memory that answers anything, and finds the same
access in each M-cycle and a related pair after. But:

- the claim is a harness's body, which Lean cannot take;
- it is over a whole instruction, where the theorem steps an M-cycle;
- the memory is given whole before the instruction runs, where the bus
  answers an access after it is made.

## The two machines

The netlist's core is an M-cycle machine already (`relation::Net::mcycle`).
Ceres's is not: `exec` calls the bus several times, and what it asks next
depends on the byte before. It becomes one by replay. Between M-cycles its
state is

- the CPU as the instruction began, and the opcode,
- the bytes the instruction has read so far.

Its next access is what `exec` asks for in that M-cycle when it runs on a
memory that answers with those bytes and then with zeros
(`sm83::claim::Recorder`). When the instruction's M-cycles are done, the CPU
the run leaves is the next instruction's. No code of ceres's is rewritten for
it: the function replayed is `Sm83::exec`, as Aeneas translates it.

That the zeros do not matter is a claim of its own, `reads_ahead_free`: an
access depends on the bytes before it alone.

## What is proved where

1. `sm83::claim::instruction_agrees` is the harnesses' body as one function:
   Kani asserts it, a class and an M-cycle count each, and Aeneas translates
   it. `reads_ahead_free` is another, ceres's side alone.
2. In Lean, related states an M-cycle apart: the core's is some number of
   M-cycles from a `boundary`, on the bytes ceres's state holds. Then `hOut`
   is that M-cycle's access in the claim, and `hNext` one byte more, or the
   next `boundary`.
3. HALT, the wake-up and an interrupt's entry have harnesses of the same
   shape, and join it in the same way (done).

The translation is not the risk: the core, ceres's `exec`, `begin` and
`dispatch_interrupt`, and the M-cycle on a closure all go through Aeneas, the
bus trait becoming a Lean structure. Four library calls were in the way
(`trailing_zeros`, `then`, `then_some`, `unwrap_or_else`).

## What is done

`lean/Ceres/Bisim/Sm83.lean` steps the two CPUs together an M-cycle at a time
(`cpu_steps`): through every instruction but STOP, HALT and its halted M-cycles,
the wake from it, interrupts' entries, and the lock of an illegal opcode
(`lock_begins_agrees`, `locked_agrees`: the netlist's core makes no access
for ever, whatever IF's lines; ceres clears IE and halts for good). It
began as a pilot of the instructions of one M-cycle; what that taught:

- `sm83/claim.rs` had to say more than the harnesses did: that the pair is
  `ready` again where the next instruction begins (the core settled, its
  decoded steps its inputs', IE alike, ceres running), or instructions could
  not follow one another; an instruction's M-cycles exactly, by its opcode
  and the byte after the CB prefix; and that it acknowledges nothing and
  leaves the memory's bytes, which Lean would else learn from `exec`.
- The relation between M-cycles: the core is as many M-cycles from where the
  instruction began (`netPath`), on what ceres's state holds; and ceres's
  run on that, zeros after, has M-cycles to come (`Going`). The claim holds of
  the memory with the zeros as of any. `reads_ahead_free` is needed once: the
  instruction does not end for a byte not read yet.

Ceres's state has a stage (`Stage`): in an instruction, in an entry, halted,
about to wake. The claims of the last three (`entry_agrees`, `halted_agrees`,
`wake_agrees`) start and end on the conditions the instructions' does
(`enters`, `halts`, `wakes`), so that they follow one another (`left_rel`).

What it leaves out (`KCpu`): a halted M-cycle whose requests from E to H are
not all there as it ends; STOP. A request raised again as an interrupt is
acknowledged is not left out: the core takes the lines as they are, as ceres's
IF does, and `entry_agrees` has no mask for it.

## The plug into the top theorem

Done (2026-12-03, 15e6d0c8; now `cpu_driver` in `lean/Sketch/DmgCpu.lean` and
`dmg_agrees_cpu_map` in `lean/Sketch/DmgTop.lean`);
below is the design it followed, its order and what it found. What is open is
under [What is open in the design](#what-is-open-in-the-design).
The closed theorem had a CPU as two machines with `outN`/`outC` (the access,
from the state alone) and `nextN`/`nextC`, and the hypotheses `hOut` and
`hNext`. `netCpu`, `cerCpu` and `RCpu` are those.

### Time

The core's M-cycle `k` runs from A to H, the blocks' step `k` from E to the
next D. The access of M-cycle `k` is the one step `k` takes. The core's
request latch is open from A to D, so what it holds from E of `k + 1` is IF as
step `k` left it: while the CPU runs, `lines` of M-cycle `k` is IF after
step `k`.

### What is in the way

1. `closeAhead` has no known differences of the driver's, and `cpu_steps` has
   `KCpu`. `Steps.closeAhead` takes a `KD` beside `K`.
2. `out` must give the access before its byte. It is the M-cycle run on zeros,
   its byte dropped: `cpu_steps` on zeros says the two sides' are the same.
   That it is the access made on any byte is `reads_ahead_free` for ceres's
   instructions; the agreement does not need it, that the machine is the one
   meant does.
3. IF is not an output. The IF block's step now gives IF as H ends beside
   its read (done); IF as the step ends is its state, alike by `related`.
4. IE is held twice, by the CPU and by the IF block, where nothing writes it.
   The choice of interrupt goes to the CPU alone (done): the block takes
   the acknowledge the CPU makes, beside its access (an entry's last push
   may write IF in the same M-cycle), in place of `Access::Entry`,
   and `related` no longer compares IE, which only the CPU reads and writes
   on both sides. The claims compare the acknowledges already
   (`core_follows`); `cpu_steps` has to give them out beside the access.
5. IF's address. The claims no longer stop where an access reaches it
   (below).
6. A source that rises again in the M-cycle of its acknowledge. `netCpu` takes
   the lines as they are, so the new request stays up, as it does in IF.

### What the trial found

The entry failed where the low byte's push lands on IF and IF's lines changed
in the M-cycle before it: `dispatch_interrupt` took `old_flags` before that
M-cycle's time had passed, where the core's request latch closes as the low
push's E starts. Ceres now lets that time pass first, for that push alone, and
`entry_agrees` holds for pushes anywhere, with no exception for IF. The fault
`sm83-if-push-early` takes it back out. The change follows the netlist, and
the test runner's ROMs and the A/V hashes are the same with it; what SameBoy
and Gambatte do in that M-cycle was not compared, and no hardware test is
known to look at it.

### Two values of IF an M-cycle

Halted, ceres samples IF two dots into the M-cycle (`Sm83::sample`), after the
rises of E to H and before those of A to D; the core's clocks are stopped then,
and its request latch is open all through. Running, the latch holds from E what
IF was as the M-cycle before ended. One value an M-cycle cannot be both, so the
claims take two, free (`Recorder::mids` and `lines`): IF from E to H, which
ceres's sample into an M-cycle and the core's lines in it see, and IF as it
ends, which the core's lines from the next A take and ceres's next M-cycle
finds as it starts. A trial with a single late rise had held the halted
M-cycle and the wake-up, and a control on ceres's sample alone had failed.

The wake-up then needs the request it sampled to be there as the M-cycle ends
(`wakes`), and the halted M-cycle has that of its input (`stays`): nothing
takes a request away while the CPU is halted. `KCpu` has the rest. With the
two values the claims no longer stop at IF's address (`reaches_if` is gone):
a write to IF is a change of the lines to them, like any other.

### Order

1. The two values of IF, and `reaches_if` out of every claim (done).
2. The acknowledge as the IF block's access, its flags as outputs (done).
3. `KD` in `closeAhead` (`Steps.closeAheadD`, done), the acknowledge in
   `cpu_steps` (`netCpuA`, `cerCpuA`, done), and the request before the byte
   (the M-cycle on zeros, done).
4. The theorem, with `RC` as `RCpu` (done; the read
   multiplexer is a hypothesis, `cpu-reads-the-bus`), and what
   `next-access-from-reads` is then.

The address map, which splits the CPU's access among the blocks and reads
the byte back, has a plan of its own: [address-map.md](address-map.md).

## What is open in the design

- IF and IE. The core takes IF's lines at E, and A to D have the ones before
  (`sm83-requests-at-e`); ceres samples them between instructions. In the
  theorem they are the IF block's state, which its outputs do not give: they
  must be a Moore output of the block, as the PPU's locks are.
- STOP has no claim (`sm83-not-stopped`): a known difference.

## The next write, from what was read

`closeAhead`'s probe gives the CPU an M-cycle stepped with nothing to come,
whose IF as it ends may differ from the real step's. The CPU's next access
writes the same either way (`next_write_from_reads`,
`Ceres/Bisim/Sm83Ahead.lean`; both CPUs, `probe_ahead_cpu`): no stage's
write depends on IF's lines (`claim::writes_lines_free`), and no stage's
choice looks at them as its last M-cycle ends (`claim::last_line_free`), so
they reach the next stage only as its lines before, where they decide at
most a read (HALT's sample, the vector's fetch). STOP is the exception, and
a known difference. The blocks' half of `next-access-from-reads`, that the
probe gives the CPU the real step's byte and IF from E to H, is proved too
(`bus_ahead`, `probe_is_next`, `Sketch/DmgProbe.lean`; `proof-plan.md`, 6).
