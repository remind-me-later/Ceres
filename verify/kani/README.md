# Running the Kani proofs

*How-to guide: running the Kani proofs, and writing a claim for them.*

`kani.sh` runs ceres-core's Kani harnesses and records what they found,
through the crate here, `ceres-kani` (`src/main.rs` says how it goes).

```sh
./kani.sh status    # each harness: verified on these sources, stale or new
./kani.sh run       # run what is not verified, and record it
./kani.sh faults    # the planted faults: each must make its harness fail
./kani.sh rekey     # after a change to src/program.rs: the verdicts on
                    # these sources take their programs' new hashes
./kani.sh programs  # each harness's program hash, compiled, nothing run
./kani.sh budget    # what a run would take of this machine now
./kani.sh times     # where the time goes: the last runs, added up by module
./kani.sh log FILE  # a harness's log summed up, with the loops that cost most
./kani.sh help      # the commands and their settings
```

The runs go in a second worktree, a snapshot of this one with its
uncommitted changes, which `kani.sh` makes and keeps (`KANI_WORKTREE`), so
the sources here can change during a run. A run is `KANI_JOBS` harnesses at
a time at most, the longest first, under a memory cap where systemd-run is there
(`KANI_MEMORY`), without Kani's reachability checks of each assertion
(`KANI_REACH_CHECKS=1` for them: CBMC writes a trace for each one reached,
which took most of a short harness's time and memory) and with no concrete
playback: playback multiplies a harness's memory, and only a failing
harness needs it, for its counterexample (tried on one that failed, it had
none after six minutes and 5 GB, 2026-12-25). CBMC's SAT solver is Kissat tuned
for unsatisfiable formulas (`kissat-unsat`, `KANI_SOLVER` for another): the
mode 3 proofs end in one hard one, which took CBMC's own CaDiCaL up to five
times as long. `run`, `rerun` and `faults` take Kani's solvers and
`kissat-unsat` alone: another external one could answer anything, as a
stand-in that only measures the formulas does, and runs outside kani.sh.
The CPU's harnesses against the netlist's core run last, `KANI_SOLO_JOBS`
at a time. Most of a full run's solver time goes to the
PPU's glue and to mode 3's and the pixel pipeline's harnesses;
`results.tsv` keeps each harness's seconds. The run keeps every verdict
whose program is unchanged, so a change runs only the harnesses it
reaches.

To stop a run, stop `cargo-kani`, `kani-compiler`, `kani-driver`, `cbmc`
and the solver, and the systemd-run scopes they run in, and check that
none is left: `kani.sh` does not sync its worktree while a `cbmc` or a
`kani-driver` runs. A `cargo kani` run by hand compares with `kani.sh`'s
only with its solver (`--solver bin=kissat-unsat`): CaDiCaL's time and
memory differ.

The tools' versions stay where they are until a full run is due anyway
(the maintainer, 2026-12-20): the solver's version is in every program's
hash, so a new one runs all the harnesses again. Kissat is 4.0.5 since
2026-12-22: it fixes a bug that could answer satisfiable to an
unsatisfiable formula (a harness failing for no reason, not a proof
passing), and on the hard formulas of four of mode 3's harnesses it took
2,212 s where 4.0.4 took 2,301, side by side. Kani's pull request #5268
(CBMC's results streamed, much less of the driver's memory) is worth taking
in the first release that has it; 0.68.0 is the last, and has not.

## Writing a claim

A claim is a Rust function that Kani proves and Aeneas translates (the
Lean proofs take it as a hypothesis, `lean/README.md`): a predicate over
the states (a relation's `related`, the glue's `X_from`) and a function
that runs the step and returns whether it holds (`step_agrees`,
`X_agrees`), `true` where the predicate does not hold. A harness takes
every state the predicate lets through, so:

- Guard before computing. The claims combine with `&`, which Aeneas takes
  as a plain boolean and Kani evaluates whole: an operand that indexes by a
  field, or adds to one, panics or overflows on states the other operands
  would have excluded. Return early instead (`if !(…) { return true; }`),
  bound a value before its arithmetic, and compute a value only under the
  predicate that bounds it (`glue::oam::write_keeps` reads the line's
  clock only in HBlank's and VBlank's states).
- State an exclusion on what Lean can take apart (the state machine's
  `pace.state` rather than a predicate that indexes the objects), so that
  the proofs can recover it (`scan_glue_state`).
- Give a harness covers (`kani::cover!`): a relation that holds of no
  state passes every harness, and `run` records a harness that satisfies
  none of its covers as vacuous. A relation proved only against itself can
  be vacuous too: join it to a neighbour's.
- Try a claim before Kani does. `cargo test -p ceres-core --features verify
  sampled` runs the glue's claims on the states of random frames, and on those
  states with a few fields changed (`glue::sampled`), and the netlist's
  one-edge claims on random pipelines (`background::sampled`), in seconds: a
  claim that is false, or that overflows, mostly fails there, and prints its
  state. A claim added to one of them must accept some states, or the test
  fails. It proves nothing.
- Write each harness out, its tags in the comment before its `fn`
  (`@assumes`, `@discharges`): the knowledge base reads them there, not
  through a macro's expansion.
- A new top-level claim needs a `--start-from` line in `lean/translate.sh`.
  Items only the harnesses use need `#[cfg_attr(test, expect(dead_code))]`
  where the module's tests run the rest (`objects::relation`), and the
  glue's code is linted with `cargo clippy -p ceres-core --features
  verify`, which compiles it.

What the runs keep, how the sources are hashed, the memory budget, the
covers, the planted faults and the co-simulations before Kani are in
[reference.md](reference.md).

## Memory and the worktree

How many harnesses run at a time, and under what cap, is the budget's
([Memory](reference.md#memory)). A harness that reaches the cap is better split (by a
symbolic input's range, as mode 3's dot harnesses are) than given more
memory. `lean/translate.sh` fits beside a run. A Lean build does not: a run and
[lean/build.sh](../../lean/build.sh) take turns (a lock on `target/turn`), and
the one that waits says for whom. The Lean language server takes no turn: do
not start it beside a run.

The worktree takes the tracked files and their changes, and new files among
the sources hashed, staged or not. A crate added to the workspace leaves the
verdicts as they are, but its files must be staged before a run: the worktree
would lack them.

`sync` also writes the worktree's `.cargo/config.toml`, which builds
ceres-core and ceres-netlist at the dev profile's opt-level, incremental,
undoing the workspace's overrides for the tests' speed: the opt-level
shapes the MIR Kani reads, and opt-level 3 changes 276 of the 277
programs. A config file's profile overrides the manifest's; one the
overrides do not set, such as the codegen units, the pin cannot set back
to its default without changing the programs, so it stays out of both.
Cargo keeps a build per set of settings, and one it finds fresh (the
settings changed and back) it does not compile again, so Kani writes no
metadata of it and the newest is another build's. `programs` takes the
metadata its compile wrote; with none, the one it named last for the same
sources, settings and flags (`target/kani-logs/codegen.metadata`), and
without that it touches ceres-core and compiles again.

The faults run at milestones of the work, not after each change (the end
of `doc/proof-plan.md`'s steps 5 to 7, and step 8): between them, a
refactor checks only that each patch still applies (`git apply
--check`), in seconds. A fault patch drifts when the code it patches
changes: `faults` reports it `stale` and goes on. Regenerate it by
making the fault by hand, `git diff` into the patch (its two header
lines kept), and restoring the code; check that its harness still
reaches the patched function. The second header line, `# harness: NAME`,
names the harness by its function's bare name, as `cargo kani --harness
NAME --exact` takes it, not by its module path.

`faults` runs those whose patch or harness's program has changed since
they were caught, side by side. Nearly all a fault's time is the solver's:
Kani checks every property and every cover of the harness, though one
failed assertion settles the fault. The faults take CaDiCaL, which is
incremental, where the proofs take Kissat, which solves each call anew:
on `ff50-reads-ff`, 235 s against 627 s, with 1.4 times the memory. A
fault whose harness would pass the cap at 1.5 times its estimate keeps
Kissat, as do every fault under `KANI_SOLVER` and one whose harness has
no measured peak (CaDiCaL took one such past the cap in 49 s); a fault
left without a verdict with CaDiCaL runs again with Kissat. A fault's
record has Kani's seconds and the most memory, as a harness's has; the
output adds the wall time, the compile's included. CBMC's
`--stop-on-fail` would stop at the first failure, but Kani 0.68 cannot
read its output.

## Weighing a change before it is made

`screen/screen.sh` runs harnesses at a revision, in a throwaway checkout,
to their formulas and no further: its stand-in solver (`screen/cnf-size`)
writes each formula's size and answers at once, so a screen of the glue's
66 harnesses takes about an hour and a half, where solving them takes
six. Size is a proxy for solving time, not a measure of it, so a screen
says where a change can gain, not what it gains. `screen/check.py` checks
a screen's rows before they are read (every harness run, exited 0, with a
formula; each row on its variant's commit; no two variants alike; the
main tree's records untouched) and recomputes its totals from them.
`kani.sh` refuses the stand-in, so a screen cannot record a verdict.

```sh
git worktree add --detach ../Ceres-exp            # once
verify/kani/screen/screen.sh ../Ceres-exp target/screen base REV
verify/kani/screen/check.py target/screen base=REV frame=REV2
```

`screen/2026-12-21/` keeps the screen of the glue's frame claims
(`doc/cheaper-proofs.md` section 3), without its logs and without a commit per
row, which its rows came before. Base is 0c9e89bf. Frame is base with
`if true { return true; }` at the top of the glue's `keeps`,
`latches_are`, `latches_follow`, `same_registers` and `same_dma`; loop is
frame with the same in `same`, the loop's comparison (the throwaway
checkout's be265ca4 and 908c4a3d, which no branch keeps).
