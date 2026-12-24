# The Kani runs, in detail

*Reference: what kani.sh keeps of each run, how it hashes the sources, how it
budgets memory, and the covers, planted faults and co-simulations around the
harnesses.*

How to run the proofs is in [README.md](README.md).

## The sources' hash

A verdict holds for the sources it was run on, so `results.tsv` keeps,
per harness, the hash of those sources (ceres-core, ceres-netlist and the
workspace's manifests) with the verdict, the seconds, the solver and the
most memory the harness took. The
hash is of what the compiler reads of them, as `src/canon.rs` puts them
(`kani.sh canon` prints it): the Rust files' tokens without comments or
docs, the manifests' values without their formatting nor the workspace's list
of its crates, and of `Cargo.lock` only the two crates' packages. Editing a
comment or a doc, reformatting, adding a crate, or updating another crate's
dependency leaves every verdict verified. Docs are
left out only outside a macro's input, since a macro can read them; and the
two crates depend on nothing, so no derive sees an item but the compiler's
own. A dependency of theirs makes `canon` fail until it is known not to
read docs.

## The crate's tests

The crate's tests (`cargo test -p ceres-kani`) check how it reads Kani's
output and goto-instrument's, the programs' and the sources' canonical
forms, how the verdicts' states, covers and rows are kept, and how a
batch schedules its harnesses and measures them.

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
three of HBlank's were killed under an 8.6 GB cap), 7 GiB for the CPU's
against the netlist's core (counted as 3.5, three at a time filled an 11 GiB
cap and were killed, 2026-12-22). A harness runs alone however large. Two of the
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
on, and each may take longer, its CPU time with its wall time. A harness's
time also moves with its formula's layout: a change that leaves its logic
alone (a struct's fields) can make it much slower or faster
([cheaper-proofs.md](../../doc/cheaper-proofs.md), section 6), so compare a change's
cost over many harnesses, or on one run alone before and after.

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

## Covers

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
dot (`netlist_mode3_dot_covers`, `netlist_mode3_window_covers`). The glue's and
the bus side's do the same (`glue_*_covers`, `netlist_bus_side_covers`): one
function builds a family's start, for its harnesses and for its covers. A
cover of what a step leaves stays beside the step, in as few harnesses as
show it. Both
`run` and `status` list any cover no harness satisfies as `uncovered`. Each
harness's full results, the covers among them, are in the worktree's
`result_output_dir/`.

## Planted faults

`faults/` holds the planted faults: patches of ceres or of a
transcription, each naming the harness that must fail with it. They show
that a harness would notice the kind of bug it is there for; `faults`
records each as caught or missed. A fault caught stays caught while its
patch and its harness's program (without the fault) are unchanged:
`results.tsv` has both hashes, and `faults` runs only the others, which
`faults --due` lists. It exits 1 on a missed or stale patch, so read its
exit code rather than piping it into another command that hides it.

The faults run side by side, under the budget the harnesses have, each in a
worktree of its own (`../Ceres-kani-faults/N`, made on first use), as a
patch changes the sources its harness is compiled from. They are recorded
when all have ended. The trees take this tree's sources as the run starts.

## Before Kani: the co-simulations

Before Kani, `cargo test -p ceres-core --features verify cosim` runs the two
sides concretely and checks the proofs' relations, in seconds: ceres's
mode 3 loop and `NetPipeline` on whole lines, at every dot, and ceres's CPU
and the core (`NetCore`) on every opcode from random states, where each
instruction ends. A new rule is fitted there, and Kani then takes every
related state.
