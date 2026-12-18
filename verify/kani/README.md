# Running the Kani proofs

*How-to guide: running the Kani proofs and keeping their records. It also
holds reference (the records' formats), to be split out.*

`kani.sh` runs ceres-core's Kani harnesses and records what they found,
through the crate here, `ceres-kani` (`src/main.rs` says how it goes). A
verdict holds for the sources it was run on, so `results.tsv` keeps,
per harness, the hash of those sources (ceres-core, ceres-netlist and the
workspace's manifests) with the verdict, the seconds, the solver and the
most memory the harness took. The
hash is of what the compiler reads of them, as `src/canon.rs` puts them
(`kani.sh canon` prints it): the Rust files' tokens without comments or
docs, the manifests' values without their formatting, and of `Cargo.lock`
only the two crates' packages. Editing a comment or a doc, reformatting, or
updating another crate's dependency leaves every verdict verified. Docs are
left out only outside a macro's input, since a macro can read them; and the
two crates depend on nothing, so no derive sees an item but the compiler's
own. A dependency of theirs makes `canon` fail until it is known not to
read docs.

```sh
./kani.sh status    # each harness: verified on these sources, stale or new
./kani.sh run       # run what is not verified, and record it
./kani.sh faults    # the planted faults: each must make its harness fail
./kani.sh rekey     # after a change to src/program.rs: the verdicts on
                    # these sources take their programs' new hashes
./kani.sh programs  # each harness's program hash, compiled, nothing run
./kani.sh budget    # what a run would take of this machine now
./kani.sh help      # the commands and their settings
```

The crate's tests (`cargo test -p ceres-kani`) check how it reads Kani's
output and goto-instrument's, the programs' and the sources' canonical
forms, how the verdicts' states, covers and rows are kept, and how a
batch schedules its harnesses and measures them.

The runs go in a second worktree, a snapshot of this one with its
uncommitted changes, which `kani.sh` makes and keeps (`KANI_WORKTREE`), so
the sources here can change during a run. A run is `KANI_JOBS` harnesses at
a time at most, the longest first, under a memory cap where systemd-run is there
(`KANI_MEMORY`), without Kani's reachability checks of each assertion
(`KANI_REACH_CHECKS=1` for them: CBMC writes a trace for each one reached,
which took most of a short harness's time and memory) and with no concrete
playback: playback multiplies a harness's memory, and only a failing
harness needs it, for its counterexample. CBMC's SAT solver is Kissat tuned
for unsatisfiable formulas (`kissat-unsat`, `KANI_SOLVER` for another): the
mode 3 proofs end in one hard one, which took CBMC's own CaDiCaL up to five
times as long. The CPU's harnesses against the netlist's core run last,
`KANI_SOLO_JOBS` at a time. The 276 harnesses take about nine hours one
after another: the PPU's glue (60) about four and a third, mode 3's hooks
against their stubs (6) under ten minutes, mode 3's and the pixel
pipeline's (86) under three, the CPU's against the netlist's core (64)
about one, the longest under ten minutes each but the memory bus's
`netlist_bus_side`, a quarter of an hour; the run keeps every verdict whose
program is unchanged, so a change runs only the harnesses it reaches.

## Memory

Unset, the cap and the two counts come from the machine as the run starts
(`src/budget.rs`), and the run prints what it took; `kani.sh budget`
prints it without running anything. The cap is the memory Linux can give
without swapping (`MemAvailable`) less a reserve for the rest of the
machine, a fifth of its memory and at least 2 GiB. The counts are the most
at a time: half the cores, at least one, each harness taking one (CBMC,
then its solver), the rest left to the machine. On a 15 GiB machine with
12 free and 16 cores that is a 9 GiB cap, eight at most.

Within the counts, the memory decides: a harness starts only when what it
is likely to take fits the cap beside the harnesses running
(`budget::estimate`), the most it took when last run, a quarter more and
256 MiB, or, never measured, the most its kind has taken: 4.5 GiB (the
glue's mode 3 harnesses beside an OAM DMA took 8.5 GB two at a time, and
three of HBlank's were killed under an 8.6 GB cap), 3.5 GiB for the CPU's
against the netlist's core. A harness runs alone however large. Two of the
glue's, unmeasured and counted two at a time, were once started together
under a 9.1 GiB cap and killed.

Each harness is measured as it runs, its `cargo kani` and every process
under it (Kani's driver, CBMC, the solver), sampled twice a second: the
most anonymous memory they took at once, summed, recorded as
`results.tsv`'s last field in MiB and printed with the verdict; their CPU
time and the wall time; and the most harnesses running at once while it
ran. The worktree's `target/kani-logs/history.tsv` keeps every run's, so
that a harness's time alone and beside others can be compared: harnesses
run side by side share the memory's bandwidth, which a SAT solver leans
on, and each may take longer, its CPU time with its wall time.

Each harness is pinned to a CPU as it starts (`taskset`), the first free
of the batch's (`KANI_CORES`'s, or all) in this order: each core's first
thread before any core's second, which shares the core, and the fastest
cores first. On a hybrid CPU that puts the first harnesses, the longest,
on the performance cores: on this machine's i5-1240P a glue harness took
248 s on one and 452 s on the efficient ones. The CPU each ran on is the
history's last field. Its processes load `KANI_PRELOAD` first, the dev
shell's jemalloc, with which CBMC took a sixth less time and a tenth less
memory than with glibc's allocator; `kissat-unsat` drops it, for Kissat
took as long with it and more memory.

The budget is taken once, as the run starts: whatever starts beside it,
a Lean build among them, takes from the reserve, so start such work before
the run, or set the counts lower (`KANI_JOBS`, `KANI_SOLO_JOBS`,
`KANI_MEMORY`, which override each). A harness that reaches the cap is
killed inside the scope and the machine stays responsive, but the scope is
the whole batch's, and the kill stops it (systemd's default `OOMPolicy`):
every harness still queued ends with no verdict too. `run` again keeps the
verdicts recorded and runs the rest; the harness that reached the cap can
be run again alone, or split into smaller harnesses. Without
`/proc/meminfo` (not Linux) the three must be set.

A harness passes as well when its relation holds of no state, so the
covers (`kani::cover!`) say which states it has. `covers.tsv` keeps each
harness's covers with their status, for the program it ran. A cover has to be
satisfied by a harness that has it, and a harness with covers has to
satisfy one of them, else `run` records it as vacuous. The covers sit in the
helpers the harnesses share, and each harness reaches some of them. A
cover CBMC cannot satisfy in a harness is a proof of its own there: in
mode 3's dot harnesses the covers took about a third of the time, so they
keep only "a related pair", and the cases their
pairs reach are in harnesses of their own that build the pairs without the
dot (`netlist_mode3_dot_covers`, `netlist_mode3_window_covers`). Both
`run` and `status` list any cover no harness satisfies as `uncovered`. Each
harness's full results, the covers among them, are in the worktree's
`result_output_dir/`.

`faults/` holds the planted faults: patches of ceres or of a
transcription, each naming the harness that must fail with it. They show
that a harness would notice the kind of bug it is there for; `faults`
records each as caught or missed. It brings the worktree to this tree
before each patch, so a change made here while it runs reaches the
patches after it: leave the sources until it ends. It exits 1 on a missed
or stale patch, so read its exit code rather than piping it into another
command that hides it.

Before Kani, `cargo test -p ceres-core --features verify cosim` runs the two
sides concretely and checks the proofs' relations, in seconds: ceres's
mode 3 loop and `NetPipeline` on whole lines, at every dot, and ceres's CPU
and the core (`NetCore`) on every opcode from random states, where each
instruction ends. A new rule is fitted there, and Kani then takes every
related state.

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
- Write each harness out, its tags in the comment before its `fn`
  (`@assumes`, `@discharges`): the knowledge base reads them there, not
  through a macro's expansion.
- A new top-level claim needs a `--start-from` line in `lean/translate.sh`.
  Items only the harnesses use need `#[cfg_attr(test, expect(dead_code))]`
  where the module's tests run the rest (`objects::relation`), and the
  glue's code is linted with `cargo clippy -p ceres-core --features
  verify`, which compiles it.

## Memory and the worktree

How many harnesses run at a time, and under what cap, is the budget's
([Memory](#memory)). A harness that reaches the cap is better split (by a
symbolic input's range, as mode 3's dot harnesses are) than given more
memory. `lean/translate.sh` fits beside a run; a Lean build is better
started before it.

The worktree takes the tracked files and their changes: stage a new file
(`git add`) before a run. The workspace's `Cargo.toml` is hashed whole, so
adding a crate to the workspace makes every verdict stale.

A fault patch drifts when the code it patches changes: `faults` reports it
`stale` and goes on. Regenerate it by making the fault by hand, `git diff`
into the patch (its two header lines kept), and restoring the code; check
that its harness still reaches the patched function. The second header
line, `# harness: NAME`, names the harness by its function's bare name, as
`cargo kani --harness NAME --exact` takes it, not by its module path.
