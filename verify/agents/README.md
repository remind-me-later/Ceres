# Checking an agent's work

*How-to guide: checking what an AI subagent did, by scripts rather than by
reading its work.*

An agent that a session delegates to (a Lean lemma, a run of Kani, an
experiment) reports what it did, and its report is not a witness. These
scripts check what can be checked without reading: each takes seconds,
less than reading the work would. What they cannot judge (whether a
result means what the agent says, a design choice) stays read by hand.

## A Lean lemma

Write the stub with its statements and `sorry` for the proofs, pin it,
give it to the agent, and check it when the agent is done:

```sh
verify/agents/lemma-check.sh pin lean/Scratch/T.lean    # before
verify/agents/lemma-check.sh check lean/Scratch/T.lean  # after
```

The check fails if a pinned declaration is gone or its statement changed
(compared as Lean elaborates it, so a definition's value too), if the
file makes a new declaration but a theorem, or if a theorem rests on an
axiom beyond `propext`, `Classical.choice` and `Quot.sound` (`sorryAx`
among them). It runs Lean (`lake env lean`), so not while a Kani run is
going.

## The repository's bounds

Snapshot the repository before the agent starts, and check it after,
naming the paths of the main checkout the task may change:

```sh
verify/agents/bounds.sh snapshot NAME
verify/agents/bounds.sh check NAME lean/Scratch/
```

The check fails on a moved ref (a commit on a branch, a stash, a push, a
new tag) or a moved `HEAD`, and on a file of the main checkout changed
outside those paths, an edit to a file already changed included. Other
checkouts are the agent's to use.

## The agent's tool calls

Its transcript, the JSON lines Claude Code writes for a subagent (the
`output_file` the Agent tool names), read for the calls its task does not
allow:

```sh
verify/agents/transcript.py FILE --no-lean-server --allow 'kani\.sh rerun'
```

It prints only the calls that break a rule, never the transcript: shell
commands that commit, push, stash, reset or clean, remove by a variable or
a glob, record Kani's verdicts, build Lean, reach the network or run as
root; edits to the main checkout (`--may-edit PATH` allows a prefix); the
Lean server's tools beside a Kani run (`--no-lean-server`); and subagents
of its own. `--allow REGEX` allows the shell commands it matches.

## What else checks an agent's work

- Kani's verdicts: `kani.sh` writes `results.tsv` from Kani's output, and
  refuses a solver it does not know, so a stand-in that only measures
  formulas cannot record a pass (`verify/kani/README.md`).
- A change that keeps what ceres does: the A/V hash (`CONTRIBUTING.md`).
- The documents, links, commit messages and the knowledge base's checks:
  `verify/changed.sh`.
- The Lean translation: `lean/translate.sh check`.
