# The knowledge base

*Reference: the knowledge base's tables, checks and queries.*

`knowledge.sh` gathers what the repository knows into tables,
`hdl/build/knowledge/*.tsv`, generated from the sources each time: the model's
instances, its signals and the ones that control its storage, its delays
and its `@hw` tags; the short pulses of the reports of `hdl/find-runts.sh`; the
facts of `facts.toml` and their `@fact` tags across the repository
(through ceres-knowledge); the verdicts of `races.toml`;
the rules of `rules.toml` with their `@rule` tags in `hdl/rtl/`; and what the
proofs assume (below). The checks and the queries on them are in Datalog,
`knowledge.dl`, which also says what each table holds;
[Soufflé](https://souffle-lang.github.io) (2.5 is tested) runs it.

```sh
./knowledge.sh list            # the queries and the checks
./knowledge.sh width-facts     # print a query
./knowledge.sh check           # run the checks
./knowledge.sh run mine.dl     # your own rules, with the program's
```

A check is a relation that must be empty: a delay or a short pulse at a
control without a verdict, a verdict naming what `hdl/rtl/` does not have, a
fact on a width race that no race names, a fact that needs a rule and has
none, an applied rule without its tag, two rules explaining the same facts,
and the proofs' assumptions below. A query is a relation printed as a
table: a first column named `rank` orders its rows, and is not printed. A
file for `run` adds rules to the program's relations and outputs what it
wants to see, as in

```prolog
// The facts that no test shows and no open question asks about.
.decl unasked(fact: symbol)
unasked(f) :- fact_id(f), !fact_test(f, _), !fact_open(f, _).
.output unasked(IO=stdout)
```

The knowledge base was an SQLite database until 2026-10-29. On the same
tables, and on a dozen copies broken so that each check finds something,
the Datalog checks found the same rows as the SQL ones; the queries give
the same rows too (with lists in their cells sorted by name).

Each check has a test of its own (`tests/checks.rs`, `cargo test -p
ceres-knowledge`): a small world where it finds nothing, and the same with
one row planted, where it finds it. A check added to `knowledge.dl` without
such a world fails the test.

## Races and facts, through the signals

`hdl/oracle/rtl.awk` also reads `hdl/rtl/` as a graph of signals: an edge from
each signal an assignment reads (in its expression, or in the conditions
of the ifs and cases around it) to the one it assigns, and through the
port maps, into an instance's inputs and out of its outputs. The CPU's bus
in the chips' tops and the CPU core are left out, since through them (and
through software) every signal reaches every other. A race sits at its
signals and delays, a fact at the signals the statements after its `@fact`
tags assign, and after the `@rule` tags of the rules that explain it. The
knowledge base follows the graph recursively, and `knowledge.sh check`
finds a race and a fact that rest on each other, as `races.toml` says, that
no path connects either way.

That is coarse inside the PPU, a tight cluster where most of a race's signals
reach most facts, and sharp across blocks: a link from the timer's race to a
STAT fact is caught. `./knowledge.sh race-links` gives each
link and its shortest path (the links are 0 to 2 edges long, most other pairs 3
to 40), and `./knowledge.sh race-fact-neighbours` the width
races and facts within an edge of each other that no link joins, to look at.

## What the proofs assume

ceres-core's proofs against the netlist each take some things as given: a
transcription of a block of `hdl/rtl/` (checked by `netlist_replay`), a
mapping of ceres's time onto the netlist's (measured on traces), a
difference the facts record, or a case left out. Each is an entry of
[assumptions.toml](assumptions.toml), with its evidence:
proved, replayed, measured, fact or open. A harness names what it rests on
with `@assumes` tags before its `fn`, and what it proves for the others
with `@discharges` tags; a Lean declaration in `lean/Ceres` or `lean/Sketch`
names what it rests on the same way, before it (`lean/Sketch` was not read
until 2026-12-17, and 403 of its tags went unchecked). The
knowledge base follows them recursively: `netlist_scan_dma` assumes
`dma-runs-is-netlist-run`, which `netlist_dma_bisimulation` discharges, so
the scan's proof also rests on what the DMA's assumes, such as the open
`dma-one-run-per-m-cycle`.

```sh
./knowledge.sh assumptions        # what each proof rests on, and the evidence
./knowledge.sh open-assumptions   # the open ones, and the proofs resting on each
```

`knowledge.sh check` finds the tags and fields that name nothing, a
harness against the netlist with no tag, a proved assumption no harness
proves (or one that is not proved and is discharged), an entry nothing
uses, and a proof that rests, through the others, on what it proves. So
what is not proved is written down: open, measured or a fact.

## What the top theorem rests on

The tags say what each proof assumes; Lean says which proofs the top
theorem uses. `knowledge.sh` builds the Lean proofs (a second when they are
built) and runs `lean/scripts/Uses.lean`, which writes every declaration
Lean knows of `lean/Ceres` (not `Gen`) and `lean/Sketch`, and those the top
theorem (`LEAN_ROOTS`) uses through types, values and proofs, transitively:
2,725<!-- @figure kb.lean.top_uses --> of 3,404<!-- @figure kb.lean.decls -->,
itself among them. The top theorem rests on what the
declarations it uses assume, and on what the Kani harnesses of the claims
it uses rest on.

A `Kani...` claim names its harnesses, as `kani.sh status` prints them, in a
`@kani` tag before it (a path ending in `*` stands for every harness it
starts, and must stand for one). `knowledge.sh` takes each harness's state
from `kani.sh status`, and `knowledge.sh check` refuses a claim the top
theorem uses with no tag, with a harness kani.sh does not list, or with one
not verified on these sources: a change to ceres that stales a harness the
theorem rests on fails the check until Kani runs again. It also refuses a
tag the reader of the Lean sources put on a name Lean does not have.

```sh
./knowledge.sh top-assumptions    # what the top theorem rests on, open first
./knowledge.sh differences        # the known differences, and which it uses
```

## The docs' figures

A figure a doc takes from a measurement's record is tagged where it stands,
`NUMBER<!-- @figure reach.free -->` (the tag does not render), and
`knowledge.sh check` refuses one that differs from the record, names a
figure it has not, or comes from a stale record: a record is of the
sources Kani hashes and of how it was made, and a change to either stales
it. The records are the reach probe's (`reach`: `verify/probe`), so a
change to ceres wants `probe.sh run` (six minutes) before the check passes
again. The probe writes ceres's side of every known difference the top
theorem uses again, by hand, so its record is also of those as Lean has
them: `lean/scripts/Uses.lean` gives each `def` a meaning, a hash of it and
of every declaration of the proofs it rests on (a theorem by its statement,
so a proof's change leaves it), the record keeps the meanings it was made
with, and `measure-copies-changed` names one that changed, went or came
since (`knowledge.sh measure-copies` lists them now). The figures also
come from the knowledge base's own counts (`kb`: the known differences by
kind, the assumptions by evidence, all and the top theorem's, Kani's
harnesses and planted faults with their verdicts, the declarations it
uses, the uses left of each word the glossary retires, the decisions, the
documents that still hold records typed in), never stale. `knowledge.sh
known-figures` lists them all, and `knowledge.sh figures` writes each
tagged figure as it is now: no count in the docs is kept by hand.

## The documents' sources

Five files are the sources of what the documents say of themselves, and
ceres-knowledge holds the documents to them (its test `documents`):

- `terms.toml`, the glossary's terms: `cargo run -p ceres-knowledge --
  glossary > doc/glossary.md` writes the glossary from it, with the uses
  left of each word it retires (`kb.retire.TERM`, counted in ceres-core's
  sources and the documents as words of prose and parts of identifiers);
- `documents.toml`, every Markdown document with its Diátaxis type, the
  records it still holds typed in, and the source a generated one is
  written from; each document's first line must say its type;
- `decisions.toml`, the decisions that change what the project takes as
  given: `cargo run -p ceres-knowledge -- decisions > doc/decisions.md`
  writes them, and each reference must name a term, fact, assumption,
  document or earlier decision that exists;
- `remains.toml`, what remains of the whole-DMG proof: `cargo run -p
  ceres-knowledge -- remains > doc/what-remains.md` writes it. Its items
  carry an id and a status (open, under way, done), and its text names what
  it cites as `{kind:name}` (or `{kind:name|shown}`): an assumption, fact,
  decision or term, a Lean or Rust declaration, a file or folder, or a
  document's numbered section (`{section:doc/proof-plan.md#2.5}`), each of
  which must exist, and the items of its section `open-assumptions` name
  exactly the open assumptions (the decision `records_from_toml`). Its
  figures are tagged as a document's, and `knowledge.sh figures` writes
  them there too;
- `plan.toml`, the plan's records: each part's state (its status table)
  and part 10's steps, which `cargo run -p ceres-knowledge -- plan` writes
  into their regions of doc/proof-plan.md and doc/cheaper-proofs.md, in
  place (between
  `<!-- @generated plan.NAME: ... -->` and `<!-- @end plan.NAME -->`; the
  rest of the plan is prose). A part's row names a numbered heading of the
  plan and links to it, and its text and the steps name what they cite as
  `remains.toml`'s do.

The names the documents cite in code spans are checked too (the test
`names`, `ceres_knowledge::spans`): one shaped like an identifier must be
a word of a file git knows of, or part of the name of such a file or of a
submodule's file or folder (so the test runs where the submodules are
checked out, through `verify/checks/checks.sh`, not in CI). A name nothing has,
another project's, gone, or planned, is listed in `names.toml` with why,
and a listed name that exists after all, or that no document cites, is
refused too.

The same crate checks commit messages (`cargo run -p ceres-knowledge --
commits BASE [TIP]`): a Conventional Commits subject, and the
`Assisted-by:` footer on a commit an AI agent helped with, from the time
in `commits::CHECKED_FROM` on.

## The known differences

A Lean proof's known difference (a `K`) is where its theorem says nothing.
The proofs only use that one does not hold, so a `K` that holds everywhere
makes the theorem empty and no proof notices: `KDot` did from 2026-11-26 to
2026-12-16. So each `def` of one says what it is in a tag before it:
`@difference` (cases of its own, and a theorem shows it false somewhere),
`@difference-unshown` (no such theorem yet) or `@composes` (it only joins
others: true only where one of them is). A theorem that shows some false
names them after `@not-here`, as short as is unique, and its statement
must name each (as Lean says: `lean/scripts/Uses.lean` writes the
constants each theorem's statement names). `knowledge.sh check` refuses
a `def` named like one (a K
last or before a capital, digit or `_`, or a block's `Differs`) with no
tag, a `@difference` no theorem shows false, a `@difference-unshown` one
does, and a `@not-here` name that stands for none, for several, or that
the statement leaves out (src/lean.rs).

The check sees that a theorem exists, not where it holds: `not_kdot` shows
`KDot` false outside mode 3, where it is trivially so, and only
`mode3_not_kdot` speaks of where it lives. Which theorem is the meaningful
one is for review.

## The rules beyond the die

[rules.toml](rules.toml) lists what the model needs beyond the die's cells
and wires to do what the hardware does, aiming at the fewest rules that
explain every behaviour a hardware test shows. The die's connectivity is
trusted and its delays are not, so an order race needs no rule; the
outcome of a width race does, and so does what the netlist cannot tell (a
RAM's cells, the power-on state, the electrical side) or gets wrong. A rule
is applied (`hdl/rtl/` has it, tagged `@rule <id>`), proposed (ceres does it
and passes the tests, `hdl/rtl/` not yet) or missing (nothing known passes).
A rule is shown needed the way a race's verdict is: the model without it
fails a hardware test. `./knowledge.sh rules` lists them.

A rule names the models it is stated for, as the facts do (the CGB's cover its
revisions). The CGB follows the DMG where nothing else is known, and the
knowledge base derives it, recursively: a rule holds on the models it names, on
their revisions, and on a model that follows one it holds on, unless its
`not_on` names that model; the evidence then says which CGB test or which rule
of the CGB's says otherwise. `./knowledge.sh followed-rules` lists the rules
that hold on a chip only so. `hdl/rtl/` must agree: a check finds an applied
rule that holds on a chip whose code does not apply it (the chips that reach the
entity of its tag through instances, outside the other chip's `REVISION`
generate), or that the code applies where `not_on` says it does not hold. A race
names the chips whose model has it: the CGB's keeps most of the DMG's code, and
with it its races. `MODELS` says which chips `knowledge.sh` looks at, by default
all of them, as the checks need: `MODELS="cgb cgb-c cgb-e" ./knowledge.sh
borrowed-rules` lists the CGB's rules that no fact about the CGB shows, the ones
it takes from the DMG, and `untested-rules` those that no hardware test shows,
which rest on documents, emulators or a guess.
