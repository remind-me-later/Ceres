# The SM83 in the whole-DMG theorem

A design note, written before the work: what `lean/`'s top theorem needs of
the CPU, what Kani proves of it today, and how the two are to meet. The
first step is one class of instructions end to end; the rest follows only if
that holds.

## What is missing

`dmg_agrees_blocks` (`lean/Sketch/DmgDmaWired.lean`) closes any CPU around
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
(`cpu_steps`): through every instruction but STOP and the opcodes that are
none, HALT and its halted M-cycles, the wake from it, and interrupts'
entries. It began as a pilot of the instructions of one M-cycle; what that
taught:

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

What it leaves out (`KCpu`): an instruction or entry that, as far as its bytes
are read, accesses IF; an interrupt acknowledged whose request is up again at
the next E; STOP and the opcodes that are none.

## What is open in the design

- IF and IE. The core takes IF's lines at E, and A to D have the ones before
  (`sm83-requests-at-e`); ceres samples them between instructions. In the
  theorem they are the IF block's state, which its outputs do not give: they
  must be a Moore output of the block, as the PPU's locks are.
- STOP, and the opcodes that are no instruction, have no claim
  (`sm83-not-stopped`): a known difference.

If it holds, `next-access-from-reads` follows: ceres's next access is a
function of the bytes read.
