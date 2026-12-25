# Instructions for AI Agents

*How-to guide: what an AI agent working on Ceres reads first, and where its
rules are.*

[CONTRIBUTING.md](CONTRIBUTING.md) is the development guide, and its rules
bind agents as they bind people. Read the parts your change touches: "Commit
Message Convention" before you commit, "Code Style" for the formatters and
linters a change must pass, and "Testing" for the checks that show a change
is done ("The proofs" when it touches ceres-core or ceres-netlist).
[README.md](README.md) says what Ceres is and how to build and run it.

In particular, every commit you create must follow the Conventional Commits
format described in `CONTRIBUTING.md` and must carry an `Assisted-by:` footer
naming the tool and, where known, the model (see "AI-Assisted Contributions"
there).

An agent that delegates work to subagents checks it with the scripts of
[verify/agents/](verify/agents/README.md), which also says what a
subagent's report must give and what is worth delegating.

## What an agent asks first, and what it decides

The maintainer decides, and an agent asks before it:

- changes what ceres does (the A/V hash changes, or ceres departs from
  SameBoy or the netlist): what ceres follows is the maintainer's call;
- adds a known difference (`K`) or an open assumption to the proofs: both
  weaken what the top theorem says;
- goes past the memory budget `verify/kani/kani.sh budget` gives;
- pushes, or merges a branch.

An agent decides, and records why where the work's plan is (for the
proofs, `doc/proof-plan.md`):

- a design choice inside a plan the maintainer approved;
- a change that keeps what ceres does, which an unchanged A/V hash and the
  test runner show, a restructuring that makes the proofs cheaper among
  them, as long as ceres stays about as fast (the decision
  `code_shaped_for_proofs`, in `verify/knowledge/decisions.toml`);
- the language or tool, any the flake provides (`verify/pure-shell.sh`
  checks the scripts' calls). A tool that outlives its task goes in the
  repository, not in a scratch directory; Python passes ruff and ty.

And in its own work:

- A commit waits for `verify/changed.sh`'s exit status, not for a reading
  of its output: `if verify/changed.sh | grep -q FAIL; then ...; else git
  commit ...; fi`. A `changed.sh | grep -v '^ok' && git commit` let a
  failing check through (2026-12-21).
- A change to ceres-core, ceres-netlist or the proofs is committed by
  `verify/checks/checks.sh commit FILE`, which runs what is stale from the
  cheapest check up, commits, and has the reach probe follow
  ([verify/checks/README.md](verify/checks/README.md)). No script of one's own
  stands in for it.
- Lean is built by `lean/errors.sh`, which shows the errors alone, or
  `lean/build.sh`, never by `lake build`: the two take turns with Kani for the
  memory, and lake does not.
- An error is looked for in the repository's guides before it is worked out:
  what Aeneas makes of a comparison in an `if`'s arm was in
  [lean/how-to.md](lean/how-to.md) as an agent found it again (2026-12-25).
- No source is edited while a cargo build or test compiles: cargo reads
  each file as it compiles it, and the binary under test would mix the
  two versions.
- A Kani run stopped for low memory is started again once, with lower
  counts, if `kani.sh budget` shows they fit; stopped again, the agent
  asks.

The reasons for these rules, each with its date and the maintainer's words,
are the decisions in [doc/decisions.md](doc/decisions.md); a rule an agent
follows and finds in neither place is written down (`no_unwritten_rules`).

Pitfalls met, each once at least:

- The reach probe runs on HEAD (`verify/probe/probe.sh run`), so a change
  to ceres is committed before its record can be fresh: that commit's
  `verify/changed.sh` fails on the probe's figures alone, and its message
  says so; the probe's record follows in a `chore(verify)` commit
  (`checks.sh commit` does both). Kani's verdicts and the A/V hash run on the
  working tree, before the commit.
- A tool's output past some 8 KB may reach an agent as its first 2 KB alone: a
  long file or log is read in parts, and a count is printed by itself.
- A waiter that `pgrep -f`s a pattern its own command line holds matches
  itself and never ends (2026-12-15, twice): wait on the task itself.
