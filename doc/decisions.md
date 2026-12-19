# Decisions

*Reference: the decisions that changed what the project takes as given, newest
first.*

Written from `verify/knowledge/decisions.toml` by `cargo run -p
ceres-knowledge -- decisions`: edit that file, not this one.

## 2026-12-19: A line aborted in mode 3 locks as any mode 3 does, and VBlank unlocks

**By:** the maintainer.

**Context:** The CPU's locks on OAM, VRAM and the CGB palettes are to become a
function of the state machine's state (doc/proof-plan.md, 10.3 step 2). One
path breaks that: a line cut off at 456 dots, or one that ends long, starts
the next line straight in mode 3, without the scan that sets the locks, so
that mode 3 runs with whatever locks the line before left, all off after a
long line's HBlank; cut on line 143, mode 3's locks stay on through VBlank.
Ceres follows SameBoy there, whose code says the timing of that path is almost
completely untested; there is no CGB netlist, and on the DMG the lines the
proofs cover are never cut (dmg-lines-not-cut).

**Options:**

- Keep ceres as it is: an aborted line carries its locks, flag by flag, until
  each is set again.
- An aborted line's mode 3 locks as any mode 3 does, and VBlank unlocks: the
  locks become a function of the state on every model.

**Decision:** The second: the aborted line locks as mode 3 does, and VBlank
unlocks.

**Consequences:** Ceres departs from SameBoy on ROMs that hold a line past 456
dots, which SameBoy warns could damage a real LCD. The locks need no state of
their own but a latch of the speed they were set under.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-19: Ceres's code may change to make the proofs cheaper

**By:** the maintainer.

**Context:** Kani spends most of its solver time on the PPU's glue and on mode
3's relation to the netlist. Much of the glue's is the frame problem: mode 3's
state is split between `Pace` and `Display`, and code outside the loop writes
it, so each claim shows field by field what a dot leaves alone. A change of
ceres's structure would remove it; the code had been taken as given, and the
proofs built around it.

**Options:**

- Keep ceres's structure, and pay the proofs' cost.
- Change ceres's code where that makes a proof cheaper, keeping its speed.

**Decision:** Change the code where it makes a proof cheaper, as long as
ceres's speed is not degraded much: the proofs' cost is paid on every change,
and speed is to be worked on once the proof is whole.

**Consequences:** Part 10 of doc/proof-plan.md plans the first such change,
mode 3 owning its state. What ceres does is not part of this decision: a
change of behaviour still goes to the maintainer. Ceres has no benchmark yet,
so how much speed is too much is judged when a change is timed.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-18: What a check reads is data; what people read whole is prose

**By:** the maintainer.

**Context:** The glossary, the documents' types and the state of the practices
were prose, so no check could count a retired word or notice a status gone
stale.

**Options:**

- Keep them as Markdown, checked by reading its structure.
- Keep them as data, and write the Markdown from it.

**Decision:** Data where a computation reads it and its shape is settled: the
terms, the documents, the decisions. Arguments, explanations, investigations
and the judgment in how-to guides stay prose.

**Consequences:** terms.toml, documents.toml and decisions.toml are sources;
doc/glossary.md and doc/decisions.md are written from them and checked against
them.

**It changes or rests on:** [The project holds itself to two
principles](#2026-12-18-the-project-holds-itself-to-two-principles),
[doc/glossary.md](../doc/glossary.md),
[doc/decisions.md](../doc/decisions.md).

## 2026-12-18: CI checks the documents' links on merges to main only

**By:** the maintainer.

**Context:** A renamed file or heading breaks links in documents a change does
not touch; ceres-knowledge's test `links` finds them.

**Options:**

- Run it on every push and pull request.
- Run it on merges to main, and locally through verify/changed.sh.

**Decision:** On merges to main, and in verify/changed.sh on every change.

**Consequences:** A broken link can reach a pull request, not main.

**It changes or rests on:** [doc/practices.md](../doc/practices.md).

## 2026-12-18: The Assisted-by footer names the model as people call it

**By:** the maintainer.

**Context:** The footer had four spellings over the commits of two months.

**Options:**

- The model's identifier (claude-opus-5-5).
- The model's name, as CONTRIBUTING.md's example has it (Claude Opus 5.5).

**Decision:** The model's name: `Assisted-by: Claude Code (Claude Opus 5.5)`.

**Consequences:** `ceres-knowledge commits` checks the commits of a change for
it, and verify/changed.sh runs it.

**It changes or rests on:** [CONTRIBUTING.md](../CONTRIBUTING.md).

## 2026-12-18: One term for each concept the project's words had split

**By:** Claude, as the maintainer asked.

**Context:** A count of the documents and code found one concept under several
words (sprite and object; half dot and unit), and one word under several
concepts (unit for a half dot, a block and a Game Boy).

**Options:**

- Keep the words in use, and define each.
- Choose one term for each concept, and retire the others.

**Decision:** Object, not sprite (Pan Docs's word, and most of ceres-core's);
half dot, not unit; unit only for a physical Game Boy; agree and disagree for
two machines or runs; a departure as one kind of known difference.

**Consequences:** The retired words are counted (the glossary's "Names still
to change"); a change that touches one may rename it.

**It changes or rests on:** the term `object` ([glossary](glossary.md)), the
term `half_dot` ([glossary](glossary.md)), the term `unit`
([glossary](glossary.md)), the term `agree` ([glossary](glossary.md)), the
term `departure` ([glossary](glossary.md)), the term `known_difference`
([glossary](glossary.md)).

## 2026-12-18: Each document is one Diátaxis type

**By:** the maintainer.

**Context:** The documents mixed instructions, descriptions and explanations.

**Options:**

- ISO/IEC/IEEE 15289's information items.
- Diátaxis: tutorial, how-to guide, reference, explanation.

**Decision:** Diátaxis, as a practice rather than a principle. A document says
its type in its first line, and a document that mixed types was split.

**Consequences:** documents.toml lists every document with its type; three
still hold records typed in, to move into kept records.

**It changes or rests on:** [Take principles from standards, and claim
conformance to
none](#2026-12-18-take-principles-from-standards-and-claim-conformance-to-none),
the term `document` ([glossary](glossary.md)).

## 2026-12-18: Take principles from standards, and claim conformance to none

**By:** the maintainer.

**Context:** Standards on terminology, records, assurance cases and plain
language say much that the project wants, but assume an organisation with
roles and controlled documents.

**Options:**

- Conform to them.
- Draw on their principles, cite them, and claim no conformance.

**Decision:** Draw on them. Several are sold, so the practices cite a
principle and not its clauses.

**Consequences:** doc/practices.md names, for each practice, the principle it
serves and the texts it draws from, and what is not taken.

**It changes or rests on:** [The project holds itself to two
principles](#2026-12-18-the-project-holds-itself-to-two-principles),
[doc/practices.md](../doc/practices.md).

## 2026-12-18: The project holds itself to two principles

**By:** the maintainer.

**Context:** The project cares about exact terms, auditability and honesty,
and needed them stated as principles its practices can be derived from.

**Options:**

- Adopt standards (ISO 704, ISO/IEC/IEEE 15289, ISO 15489-1) whole.
- State a few values, each with its practices.
- State the fewest principles, and derive the rest from them.

**Decision:** Two principles: a small kernel that people judge, everything
else computed from it (the de Bruijn criterion); and a kernel that answers to
evidence. Composability, small interfaces, exact terms, auditability and
honesty follow from them.

**Consequences:** MANIFESTO.md states them; practices change by an ordinary
change, the principles only by a decision here.

**It changes or rests on:** [MANIFESTO.md](../MANIFESTO.md), the term `kernel`
([glossary](glossary.md)).

## 2026-12-18: In mode 3, the model, NetChip and ceres follow dmg-sim

**By:** the maintainer.

**Context:** Writing the objects' enable in mode 3, the readable model,
NetChip and ceres disagreed with dmg-sim, and with each other, on how the
pixel counter moves in the dot of the write.

**Options:**

- Keep ceres's rule and record the difference as a departure.
- Fix the model and NetChip to dmg-sim, and make ceres follow them.

**Decision:** Follow dmg-sim: it is the closest thing the project has to a
source of truth. The model and NetChip take three of its gates, and ceres
counts twice in a dot where the netlist does.

**Consequences:** The objects' enable written at an object at X 166 or 167
still ends mode 3 half a dot from ceres's end: following it needs mode 3 to
end on a dot's second half dot, not done yet.

**It changes or rests on:** the term `dmg_sim` ([glossary](glossary.md)),
[doc/mode3-writes.md](../doc/mode3-writes.md).
