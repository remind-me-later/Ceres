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

## The plug into the top theorem

A design, not done. `dmg_agrees_blocks` has a CPU as two machines with
`outN`/`outC` (the access, from the state alone) and `nextN`/`nextC`, and the
hypotheses `hOut` and `hNext`. `netCpu`, `cerCpu` and `RCpu` are to be those.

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
3. IF is not an output. The IF block's step gives its flags after it as well,
   alike by `related`: no new claim.
4. IE is held twice, by the CPU and by the IF block, where nothing writes it.
   The choice of interrupt goes to the CPU alone: the block's `Access::Entry`
   becomes the acknowledge the CPU makes, a byte, and the block loses `ie`.
   The claims compare the acknowledges already (`core_follows`); `cpu_steps`
   has to give them out beside the access. The harnesses of `interrupts` and
   `timer_if` run again.
5. IF's address. The claims stop where an access reaches it (`reaches_if`),
   though they take any lines in each M-cycle, which is what a write to IF is
   to them. Without it, in a trial,
   the wake, `ldh_c`, `push` and `ld_a16_a` held, and the entry but for one
   case (below). The other harnesses have not been tried.
6. A source that rises again in the M-cycle of its acknowledge. `netCpu` drops
   the acknowledged bit from the lines, which would hide the new request.
   `KCpu` has the case of the entry's last M-cycle only; the plug has to have
   the acknowledge's own.

### What the trial found

The entry fails where the low byte's push lands on IF and IF's lines changed
in the M-cycle before it: `dispatch_interrupt` takes `old_flags` before that
M-cycle's time is flushed, where the core's request latch closes as the low
push's E starts. With that case alone left out, `netlist_sm83_interrupt_entry`
passes. It is a difference of ceres's from the netlist, as far as the
claim's memory is ceres's bus: to fix in ceres (a flush before the read, with
the A/V hashes and the test ROMs after it) or to keep as a known difference.

### The open question: the halted CPU

Halted, ceres samples IF two dots into the M-cycle (`Sm83::sample`), after the
rises of E to H and before those of A to D. The claims have one `lines` an
M-cycle, and the flags after the step have the rises of A to D too. Given
those, both machines would agree, and wake an M-cycle before the real one for
a rise in A to D. The core's clocks are stopped then, and its latch is open
all through, so `sm83-requests-at-e` does not say the same for it as for a
core that runs.

So the IF block has to give its flags at H's end beside those after the step,
and `lines` of a halted M-cycle is the first. A trial in Kani let IF rise
between the two, as the next M-cycle's A starts: on the core's lines in A to
D, and on both sides' lines from E. `netlist_sm83_halted`,
`netlist_sm83_halted_from_halt` and `netlist_sm83_wake` hold with it. A
halted M-cycle from HALT's, and the wake-up, hold as well with the rise on the
core's A to D alone. As a control, the rise on ceres's sample alone fails
`netlist_sm83_halted_from_halt`. The claims need that late rise as an
argument, since the relation has the core's lines before E as the last
M-cycle's (`core_ready`). Not tried: a rise that starts in B, C or D, and
HALT's own M-cycle.

### Order

1. The late rise in the halted claims, and `reaches_if` out of every harness.
2. The acknowledge as the IF block's access, its flags as outputs.
3. `KD` in `closeAhead`, the acknowledge and the request in `cpu_steps`.
4. The theorem, with `RC` as `RCpu`, and what `next-access-from-reads` is then.

## What is open in the design

- IF and IE. The core takes IF's lines at E, and A to D have the ones before
  (`sm83-requests-at-e`); ceres samples them between instructions. In the
  theorem they are the IF block's state, which its outputs do not give: they
  must be a Moore output of the block, as the PPU's locks are.
- STOP, and the opcodes that are no instruction, have no claim
  (`sm83-not-stopped`): a known difference.

If it holds, `next-access-from-reads` follows: ceres's next access is a
function of the bytes read.
