# Which checks are stale

*Reference: `checks.sh`, its table, and what a recorded run says.*

The repository has a dozen checks, from a second's to half an hour's, and some
mean nothing before another has passed. `verify/checks/checks.sh` lists those
that the files as they are have not passed, cheapest first:

```sh
verify/checks/checks.sh          # the stale checks; exits 1 if there is one
verify/checks/checks.sh all      # every check
verify/checks/checks.sh run ID   # run one, and record how it went
verify/checks/checks.sh go       # run the stale ones, until one fails
verify/checks/checks.sh commit FILE   # go, then commit with FILE's message
```

`verify/changed.sh` stays for a small change: it picks its checks from the
files touched, runs them all and does not read these records.

## Running what is stale

`go` runs the cheapest check that none before it holds back, and stops at the
first failure. Where checks fail on their own and any failure stops the work,
the order that costs least takes them by their time over their chance of
failing. The chances are not measured, so the table has the times, and `after`
where one check mostly finds what a dearer one would. The names and links of
the documents fail often and take seconds, so they are a check of their own
(`prose`), before Kani: on 2026-12-25 they failed a commit after eight minutes
of planted faults and A/V hash.

What it leaves out it says:

- a check of a milestone (`milestone`: the planted faults, whose patches it
  only applies, `fault-patches`), but with `--with ID`;
- one that measures HEAD (`on_head`: the reach probe) while the files it reads
  are uncommitted;
- `--but ID` and `--later ID`. A change meant to change what ceres does takes
  `--but av-hash`; one of a known difference in Lean alone, which the probe's
  own record does not see, `--later probe`.

`commit` first wants a message that `ceres-knowledge commits` takes and that
names each check left out by its id, and no untracked file. After `go` it
commits the tracked files, runs what waited for HEAD, writes the documents'
figures, checks them, and commits the record by itself. It never pushes.

## The table

`checks.toml` says of each check what it runs, the files it reads, and two
kinds of order:

- `needs`: the check's result means nothing unless these have passed on the
  files as they are (Lean's build, on the translation). `run` refuses it then.
- `after`: the check is worth running after these, which are cheaper and
  mostly find the same faults (Kani, after the random states of `sampled`), or
  write what it reads (`figures`, before `documents`).

A file missing from a check's list is the danger: the check would look fresh.
So every file of the repository is read by a check or is listed in `unread`,
and `checks.sh` names one that is neither. A file in the wrong check's list it
does not see.

## What a record says

A run is recorded with the hash of the files it read, of its command, and of
the commit where it compares with one (`with`). It counts only if they were the
same as it ended, but for a check that writes what it reads (`writes`), whose
pass is of what it leaves. A pass with a check before it left out is not
recorded. A failure is recorded too, and shown as `FAILED`: on the same
files it would only fail again.

Lean's build reads the translation and not the Rust, so a change to the Rust
that leaves the translation as it was does not stale the proofs. Kani and the
reach probe keep records of their own, which are finer (a harness's program,
not its files), and are asked (`fresh`).

The records are in `target/checks/`, this machine's own.
