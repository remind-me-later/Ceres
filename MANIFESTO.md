# What we care about

*Explanation: why Ceres is built and checked the way it is. How we do it is in
[CONTRIBUTING.md](CONTRIBUTING.md#practices).*

Ceres aims to be an emulator whose every claim about the Game Boy can be
traced to its evidence. This page is held to its own first principle. Two
principles are judged; everything else here is derived from them, and each
derivation is given. The practices that meet the principles today are kept
apart, because they change as tools change.

## The principles

### 1. A small kernel, judged; everything else, computed

A proof assistant meets the *de Bruijn criterion* when a small kernel checks
every proof, small enough for a person to check by hand. Then, however large
or clever the tools that find a proof, trust rests only on the kernel. We
hold all our evidence to the same criterion.

The kernel is what only people can judge:

- what our words mean;
- what we claim: the statements of our theorems, and of our facts about the
  hardware;
- what we take from outside the computation: that the oracle behaves like
  the chip, that a transcription matches what it transcribes, that a tool is
  sound.

The kernel is:

- **small**, so that a person can check it;
- **exact**, so that each statement in it has one reading;
- **marked**, so that a judgment is never mistaken for a computation.

Everything that connects its parts is computed. The kernel grows only by a
decision. Moving something out of it, so that it is computed instead of
judged, is progress even when nothing else changes.

### 2. The kernel answers to evidence

The de Bruijn criterion checks derivations, not whether the kernel is true.
Ours holds claims about the world:

- that dmg-sim, the simulated netlist of the DMG-CPU B and the closest thing
  we have to a source of truth, behaves like the chip;
- what the hardware does.

Such claims can be wrong. When what we compute contradicts what we judged,
the judgment is reopened and its change recorded. The computation is never
bent to fit. Where sources disagree, none silently wins.

## What follows

**Parts compose.** *From 1: a whole this large cannot be judged, so its
claim must be computed from its parts' claims.*

- A part's claim is proved against its interface alone, not against its
  neighbours' insides.
- Putting parts together is checked too: each part's assumptions are met
  by the others' guarantees, or are named as open.
- A claim that holds only in some contexts says which.

**Interfaces carry little.** *From 1 and the above: an interface's
statement is judged, so it is part of the kernel, and everything it carries
makes the kernel larger.*

- An interface carries what the other side needs and nothing more.
- It states all it carries: what its part assumes and what it guarantees.
- Hidden is not the same as unstated. What one part needs from another but
  the interface leaves out does not go away: it leaks, as a premise no
  interface names.

**Terms are exact.** *From 1: a statement with two readings cannot be
checked, because whoever checks it checks only one of them.*

- One concept, one term; one term, one concept.
- A definition says what kind of thing something is, and what sets it
  apart from others of its kind.
- Every name stays in its own scheme: the netlist's, the hardware
  documentation's and ours.
- Quantities carry their unit.
- A claim is about one thing, has one reading, and says what would settle
  it.

**Everything is auditable.** *From 1: a computed link counts only if anyone
can compute it again.*

- A record names the inputs it was made from by their hashes, so whether it
  is current is itself computed. It is superseded, never edited.
- A document cites records. Its figures are computed from them, never
  typed.
- Every claim names its evidence, and each layer is checked against a more
  trusted one, up to the oracle.
- A decision that changes the kernel is recorded with the options weighed
  and the reasons.

**We are honest.** *From 1's marking and from 2.*

- Proved, measured, assumed and open are kept apart, and none is presented
  as another.
- A check is sound or it is not a check: an unsound check is a judgment
  presented as a computation. A check that passes at once is first shown to
  fail on a planted fault.
- A failure cannot be left out of a report, because its status is computed.
  A report also says what its result does not cover: the bounds of a proof,
  the cases it leaves out, the tools it trusts.
- A new tool is suspected before the thing it measures: until it is
  checked, it is an unchecked part of the kernel.

## Practices

The practices that meet these principles today are in
[CONTRIBUTING.md](CONTRIBUTING.md#practices): the glossary, the facts and
assumptions, the checks and their planted faults, the records and figures,
the decision records, the documents' types and plain language, and the
commits. Each says which principle it serves. Practices change by an
ordinary change; the principles change only by a decision.

## Sources

- H. Barendregt and F. Wiedijk, "The challenge of computer mathematics",
  *Philosophical Transactions of the Royal Society A* 363 (2005): the de
  Bruijn criterion.
- Karl Popper, *Conjectures and Refutations*, Routledge & Kegan Paul, 1963:
  claims about the world stand as long as the evidence does not refute
  them.
- David L. Parnas, "On the Criteria to Be Used in Decomposing Systems into
  Modules", *Communications of the ACM* 15(12), 1972: information hiding.
- Martín Abadi and Leslie Lamport, "Composing Specifications", *ACM
  Transactions on Programming Languages and Systems* 15(1), 1993: composing
  by assumption and guarantee.
- Robin Milner, *Communication and Concurrency*, Prentice Hall, 1989:
  bisimulation, under which agreeing parts make agreeing wholes.
