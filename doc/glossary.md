# Glossary

*Reference: the terms Ceres's documents and code use, each with one meaning,
and the words not to use for them.*

Written from `verify/knowledge/terms.toml` by `cargo run -p ceres-knowledge --
glossary`: edit that file, not this one.

Each entry says what kind of thing the term names, and what sets it apart from
others of its kind. **Not:** lists words that must not be used for the term's
concept: synonyms, or words that already name something else. **In code:**
gives names the code uses for the concept today. Where those differ from the
term, the code is to follow the term ([Names still to
change](#names-still-to-change)).

An everyday word used here with a narrower meaning keeps that meaning
everywhere in the documents. Use another word for the everyday sense.

## Time

- **dot**: the DMG's period of the PPU's clock, 1/4,194,304 s. On the DMG a
  dot is a T-cycle.
- **half dot**: half a dot, the smallest step ceres takes (SameBoy's 8 MHz
  tick). **Not:** unit. **In code:** `unit` (`run_display`, `unit_start`), `h`
  (a count of half dots).
- **phase**: one of the netlist's eight half dots of an M-cycle, A to H. It is
  the netlist's name for a half dot at a known place in the M-cycle.
- **T-cycle**: the period of the CPU's clock in single speed. On the DMG it is
  a dot.
- **M-cycle**: the time the CPU takes for one memory access, four T-cycles
  (eight half dots).
- **line**: the time the PPU takes for one row of the LCD, 456 dots.
- **frame**: the time the PPU takes for one picture, 154 lines.
- **ns**: dmg-sim's simulated nanosecond, the unit of the readable model's
  delays. It is not a measured time of a real chip.

## The PPU

- **mode**: one of the four states of a line that STAT reports: 0 (HBlank), 1
  (VBlank), 2 (the scan) and 3 (drawing).
- **scan**: mode 2, in which the PPU reads OAM and picks the objects the line
  will draw. **Not:** OAM search.
- **object**: one of OAM's 40 entries, drawn over the background and the
  window at a position of its own. **Not:** sprite. **In code:** `object`,
  `obj`, and also `sprite` (`is_fetching_sprite`, `sprite_store`).
- **window**: the second background layer, drawn from WX and WY over the
  background.
- **fetcher**: the part of the PPU that reads tile numbers and tile data from
  VRAM in mode 3, for the background, the window and the objects.
- **FIFO**: the queue of pixels that the fetcher fills, and that mode 3 shifts
  out to the LCD.
- **mode 3's end**: the half dot at which mode 3 ends and HBlank begins.
  **Not:** close, finish.
- **rest**: the state of the netlist's pixel pipeline outside mode 3, in which
  it does not follow ceres: from mode 3's end until mode 3 starts again. Use
  *the remainder* for the everyday sense of "the rest".

## The machines and their evidence

- **netlist**: the DMG-CPU B's logic cells and the wires between them, traced
  from photographs of the die (dmg-schematics).
- **dmg-sim**: the gate-level simulation of the netlist. It is the **oracle**:
  the source of truth every other layer is checked against, except where a
  fact records better evidence.
- **gate name**: the netlist's four-letter name of a cell, such as SACU. The
  readable model names a signal for what it does (`clkpipe`) and gives the
  gate name in a comment.
- **readable model**: the VHDL in `hdl/rtl`, written block by block to be
  read, and checked against dmg-sim's recordings.
- **transcription**: the Rust of one block of the readable model in
  ceres-netlist, checked by replaying the model's traces through it.
- **NetChip**: ceres-netlist's whole chip, the transcriptions wired together
  (`ceres-netlist`'s `chip`).
- **block**: a part of the chip with an interface of its own, held to the
  netlist by a relation and its proofs: the timer, IF, the OAM DMA, the PPU's
  line, and others. **Not:** unit.
- **unit**: one physical Game Boy, as a test is run on it. **Not** for a half
  dot or for a block.

## Comparing ceres with the netlist

- **relation**: a block's predicate on a pair of states, one of ceres and one
  of the transcription, that says the two are in step.
- **step**: one turn of a block, from a pair of states and an input to the
  next pair and the outputs: an M-cycle, a dot or a half dot, depending on the
  block.
- **bisimulation**: a relation that every step keeps, with equal outputs on
  both sides. Ceres's blocks are bisimilar to the netlist's when such a
  relation holds from their starting states.
- **agree**, **disagree**: of two machines or two runs, whether they give the
  same value at the same point. **Not:** part, parted, apart, diverge.
- **co-simulation**: a check that runs ceres and a transcription on the same
  inputs and checks a block's relation after every step, on concrete runs.
  **In code:** `cosim`.
- **lockstep run**: a check that runs ceres and NetChip on the same test ROMs
  and compares the CPU's accesses.

## Proofs and checks

- **check**: a program that says whether a property holds. A check is
  **sound** if it never says that a property holds when it does not.
- **harness**: one Kani proof: a Rust function that Kani checks for every
  input within its bounds.
- **claim**: what a harness proves, as the Lean proofs take it as a
  hypothesis.
- **cover**: a state that a harness must be shown to reach (`kani::cover!`),
  so that the harness is not vacuous.
- **planted fault**: a patch that breaks ceres in a way a check must catch,
  kept to show that the check can fail.
- **verdict**: the outcome of a check on named inputs: a harness's pass or
  fail, a planted fault's caught or missed, a race's order or width.
- **stale**: of a verdict or a record, made on inputs that have changed since.
- **assumption**: a statement a proof takes as given, with its evidence:
  proved, typed, replayed, measured, fact or open
  (`verify/knowledge/assumptions.toml`).
- **discharge**: to prove an assumption, so that the proofs no longer take it
  as given.

## Facts and differences

- **fact**: an entry of `verify/knowledge/facts.toml`: a behaviour whose
  evidence is missing or contradictory, where ceres departs from the netlist,
  or whose outcome hangs on a race.
- **departure**: a fact where ceres does not do what the netlist does, resting
  on a hardware-verified test or an open question.
- **known difference**: a case in which a Lean theorem says nothing about the
  two machines, written as a `K` in Lean. A known difference is either a
  departure or a case not proved yet. **Not:** exception, excuse.
- **race**: a place where the outcome hangs on which of two signals comes
  first. In an **order** race the signals are far enough apart that any delays
  that keep their order give the same outcome. In a **width** race the physics
  of the die decides, and the outcome can vary from unit to unit.
- **open question**: a question about the hardware in `doc/hardware-tests.md`
  whose answer would settle a fact.

## Records and documents

- **record**: fixed evidence of what happened, made from inputs it names by
  their hashes: a verdict, a measurement, a run's figures. A record is
  superseded, never edited.
- **document**: living prose that cites records. Each is one of the Diátaxis
  types: tutorial, how-to guide, reference or explanation.
- **figure**: a number in a document computed from a record, and tagged where
  it stands (`@figure`).
- **kernel**: what only people can judge, and every other claim rests on: what
  the terms mean, what is claimed, and what is taken from outside the
  computation ([MANIFESTO.md](../MANIFESTO.md)).
- **decision**: a choice that changes what the project takes as given,
  recorded with its context, the options weighed and its consequences
  (`verify/knowledge/decisions.toml`, [decisions.md](decisions.md)).

## Names still to change

The code and the documents still use words this glossary retires. Each count
is of their uses in ceres-core's sources and in the documents, as a word of
prose or a part of an identifier; some of the documents' may name a block of
the readable model, which keeps its own names.

- `unit`, `units` in ceres-core for *half dot*:
  335<!-- @figure kb.retire.half_dot -->;
- `OAM search` for *scan*: 0<!-- @figure kb.retire.scan -->;
- `sprite`, `sprites` for *object*: 568<!-- @figure kb.retire.object -->;
- `CGB-C's unit`, `WY unit` for *block*: 6<!-- @figure kb.retire.block -->;
- `parted`, `parting`, `diverge`, `diverges`, `diverged` for *agree,
  disagree*: 28<!-- @figure kb.retire.agree -->.

A change that touches one of these names may rename it in the code it touches.
A change made only to rename, across the whole repository, needs the A/V hash
and, for ceres-core, the proofs.
