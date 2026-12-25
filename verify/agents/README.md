# Checking an agent's work

*How-to guide: checking what an AI subagent did, by scripts rather than by
reading its work.*

An agent that a session delegates to (a Lean lemma, a run of Kani, an
experiment) reports what it did, and its report is not a witness. These
scripts check what can be checked without reading: each takes seconds,
less than reading the work would. What they cannot judge (whether a
result means what the agent says, a design choice) stays read by hand.

## What is worth delegating

What decides is how the result is checked, not the kind of task: a task
goes to a subagent (a small model, in the background) when it stands
alone, the session has other work meanwhile, and a script, Kani, Lean or
a planted fault can tell a wrong result from a right one. When the next
step waits on it, or briefing it or checking it would take about as long
as doing it, the session does it. One task at a time runs Kani, for the
memory; the others are as many as the session can check.

- **A Lean lemma**: a fixed statement, a proved analogue to copy, the
  definitions named, in a scratch file (`lean/Scratch/`) whose header
  names each piece and the plan; checked with `lake env lean`, no `lake
  build`, no edits elsewhere, no commits. A statement it finds false comes
  back with a witness, not bent until it proves. The brief points at
  [lean/how-to.md](../../lean/how-to.md) and its `unbind`, which an agent
  does not read unasked, and says whether a Kani run is going (then no
  Lean server). The session does not rebuild a module the scratch file
  imports while it runs.
- **A run or an experiment that needs watching**: one that must be
  retried, split or looked into as it fails, and its results recorded.
  The session designs it and writes and tests its scripts; the agent runs
  them, in a checkout of its own, and writes raw rows; the session
  computes what follows from the rows. A run a script takes to its end
  alone goes in the background without an agent.
- **A mechanical change**, in a checkout of its own: a trial of a harness
  from a pattern the session gives, a fault patch rebased, a rename. Kani
  and a planted fault judge it, or the A/V hash and `kani.sh programs`.
  The session reads the diff before it takes it: that a claim or an
  assumption was not weakened, no script sees.
- **Not delegated**: a design choice (a known difference, a claim's shape,
  an assumption), and a change of what ceres does. Nor reading that a
  design rests on, which the session would read again, or that a script
  answers exactly (the loops CBMC unrolls are in Kani's log).

## A script, an agent, or reading

- **A script** when the check comes back with each change, its input is
  long, or a miss would go unnoticed. That the fault patches still apply
  is all three: step 6 of the proof plan's part 10 left six that did not,
  which no check said.
- **Reading** when the question comes once and its answer is in a few
  hundred lines, or takes judgement.
- **An agent** between the two: work too varied for a script, whose result
  one can still check.

## What a subagent reports

A report gives facts and where they are, not conclusions: each number in
it comes from a file a tool wrote (Kani's `results.tsv` and logs, a
script's rows), which the report names, and the session computes what
follows from them (totals, comparisons) from those files itself. What an
agent decided on its own (a retry, a step skipped, a rule it could not
keep) is reported as such, since no check sees a decision. A brief asks
for its task's row:

| Task | The agent reports | From | Checked by | Read by hand |
|---|---|---|---|---|
| Any | the checkouts and commits it worked on; each step's command and exit status; what it retried or skipped, and why; what it could not do; the files it wrote | its own run | `bounds.sh`, `transcript.py` | the decisions it reports |
| A Lean lemma | for each: proved, false (a counterexample, or the negation proved) or stuck (the goal where it stopped, and what it tried); the helper theorems it added | the scratch file, Lean's messages | `lemma-check.sh` | a statement reported false (a bug of the stub, often), a stuck goal |
| A Kani run | for each harness: its verdict, Kani's seconds, the most memory, the solver; for a failure, the checks that failed with their descriptions and places; the covers not satisfied; the log's path | `results.tsv`, `covers.tsv` and the logs of the checkout's `kani.sh` | `kani.sh status` there, the rows against the logs | what a failure means, and the fix |
| An experiment (a screen, a timing) | the raw rows' files, each row with its variant and commit; the failures and retries | the experiment's scripts | a check script written with the experiment (the glue's screen of 2026-12-21 had one, kept out of the tree: every row there, on its commit, each log ending in success, the variants not alike) | what the numbers mean, recomputed by the session |
| A trial harness | the diff; the harness's verdict, seconds and memory beside the original's; the planted fault it failed on | Kani's logs, `git diff` | Kani, the planted fault | the diff: the claim, its assumptions and covers as strong as before |
| A fault patch rebased | for each: whether it applies, the harness that catches it and the verdict; the hunks that moved | `git apply --check`, `kani.sh faults` | the same; that the old and new patch change the same lines but for their paths is not checked yet | a patch whose change is not the old one |
| Documentation read (the web, or the repository's documents) | each answer with its quote and the page and version, or the file and line, it is from; what the pages do not say, as such, with the searches that found nothing | the pages | (none yet: the archive audit's script, which found every quote and cited line of 77 rows or flagged it, is to come into the tree) | the quotes the decision rests on, against the pages; each "nowhere", searched again |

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
The session's own edits and commits
in the main checkout fail it too: name their paths, or take the agent's
result before committing.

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
of its own. `--allow REGEX` allows the shell commands it matches. It
matches a command's whole text, quoted text included, so a `grep` for the
words `lake build` is flagged as if it built: it errs that way, since a
command can hide in quotes (`bash -c "lake build"`), and a flagged call is
read.

## What else checks an agent's work

- Kani's verdicts: `kani.sh` writes `results.tsv` from Kani's output, and
  refuses a solver it does not know, so a stand-in that only measures
  formulas cannot record a pass (`verify/kani/README.md`).
- A change that keeps what ceres does: the A/V hash (`CONTRIBUTING.md`).
- The documents, links, commit messages and the knowledge base's checks:
  `verify/checks/checks.sh`.
- The Lean translation: `lean/translate.sh check`.
