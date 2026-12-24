# Which checks are stale

*Reference: `checks.sh`, its table, and what a recorded run says.*

The repository has a dozen checks, from a second's to half an hour's, and some
mean nothing before another has passed. `verify/checks/checks.sh` lists those
that the files as they are have not passed, cheapest first:

```sh
verify/checks/checks.sh          # the stale checks; exits 1 if there is one
verify/checks/checks.sh all      # every check
verify/checks/checks.sh run ID   # run one, and record how it went
```

It runs nothing by itself. `verify/changed.sh` is still what a commit waits
on, and it does not read these records.

## The table

`checks.toml` says of each check what it runs, the files it reads, and two
kinds of order:

- `needs`: the check's result means nothing unless these have passed on the
  files as they are (Lean's build, on the translation). `run` refuses it then.
- `after`: the check is worth running after these, which are cheaper and
  mostly find the same faults (Kani, after the random states of `sampled`).

A file missing from a check's list is the danger: the check would look fresh.
So every file of the repository is read by a check or is listed in `unread`,
and `checks.sh` names one that is neither. A file in the wrong check's list it
does not see.

## What a record says

A run is recorded with the hash of the files it read, of its command, and of
the commit where it compares with one (`with`). It counts only if they were the
same as it ended. A failure is recorded too, and shown as `FAILED`: on the same
files it would only fail again.

Lean's build reads the translation and not the Rust, so a change to the Rust
that leaves the translation as it was does not stale the proofs. Kani and the
reach probe keep records of their own, which are finer (a harness's program,
not its files), and are asked (`fresh`).

The records are in `target/checks/`, this machine's own.
