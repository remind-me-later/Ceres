#!/usr/bin/env python3
"""Check an experiment's outputs before reading what they mean.

check.py [--no-logs] DIR LABEL=REV... : the screen's files in DIR (see
screen.sh), one label per variant and the commit it should have run on,
the first label the base the others are weighed against. Exits 1 on any
problem; prints the totals it recomputes from the raw rows. --no-logs for
rows kept without their logs (a recorded screen): the success lines are
then not checked, and it says so.

- every glue harness kani.sh lists has a run per label, its last with
  exit 0, a formula in the label's cnf.tsv and a log ending in Kani's
  success line;
- each row that names its commit names the label's (rows without one
  are counted, not refused);
- no two labels have the same formula in every harness;
- the main tree's Kani records are untouched.
"""

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def main() -> int:
    args = sys.argv[1:]
    logs = "--no-logs" not in args
    args = [a for a in args if a != "--no-logs"]
    d = Path(args[0])
    labels = dict(a.split("=", 1) for a in args[1:])
    problems = []
    names = [
        n
        for n in subprocess.run(
            [ROOT / "verify/kani/kani.sh", "list"], capture_output=True, text=True, check=True
        ).stdout.split()
        if "::glue::" in n
    ]
    runs = {}
    for line in (d / "runs.tsv").read_text().splitlines():
        f = line.split("\t")
        runs[(f[0], f[1])] = f  # the last row of a harness wins (a retry)
    clauses = {}
    unnamed = 0
    for label, rev in labels.items():
        cnf = {}
        path = d / label / "cnf.tsv"
        if not path.exists():
            problems.append(f"{label}: no cnf.tsv")
        for line in path.read_text().splitlines() if path.exists() else []:
            f = line.split("\t")
            cnf.setdefault(f[0], f)
        for n in names:
            short = n.rsplit("::", 1)[-1]
            row = runs.get((label, n))
            if row is None:
                problems.append(f"{label} {short}: no run")
                continue
            if row[2] != "0":
                problems.append(f"{label} {short}: exit {row[2]}")
            if len(row) > 5:
                if not rev.startswith(row[5]) and not row[5].startswith(rev):
                    problems.append(f"{label} {short}: ran on {row[5]}, not {rev}")
            else:
                unnamed += 1
            if n not in cnf:
                problems.append(f"{label} {short}: no formula")
            else:
                clauses[(label, n)] = int(cnf[n][1].split()[3])
            log = d / label / f"{short}.log"
            if logs and (not log.exists() or "VERIFICATION:- SUCCESSFUL" not in log.read_text()):
                problems.append(f"{label} {short}: no success line")
    ls = list(labels)
    for i, a in enumerate(ls):
        for b in ls[i + 1 :]:
            both = [n for n in names if (a, n) in clauses and (b, n) in clauses]
            same = sum(clauses[(a, n)] == clauses[(b, n)] for n in both)
            if both and same == len(both):
                problems.append(f"{a} and {b}: the same formula in every harness")
            print(f"{a} vs {b}: {same} of {len(both)} formulas the same size")
    dirty = subprocess.run(
        [
            "git",
            "-C",
            ROOT,
            "status",
            "--porcelain",
            "--",
            "verify/kani/results.tsv",
            "verify/kani/covers.tsv",
        ],
        capture_output=True,
        text=True,
        check=True,
    ).stdout.strip()
    if dirty:
        problems.append(f"the main tree's Kani records changed: {dirty}")
    # The totals, from the raw rows: clauses, and recorded seconds weighted
    # by each harness's clauses against the first label's.
    seconds = {}
    for line in (ROOT / "verify/kani/results.tsv").read_text().splitlines():
        f = line.split("\t")
        if "::glue::" in f[0] and not f[0].startswith("fault/") and f[3].isdigit():
            seconds[f[0]] = int(f[3])
    base = ls[0]
    for label in ls:
        total = sum(clauses.get((label, n), 0) for n in names)
        weighted = sum(
            seconds.get(n, 0) * clauses[(label, n)] / clauses[(base, n)]
            for n in names
            if (label, n) in clauses and (base, n) in clauses
        )
        print(f"{label}: {total:,} clauses, {weighted:,.0f} s weighted")
    if unnamed:
        print(f"{unnamed} rows name no commit")
    if not logs:
        print("the logs' success lines not checked (--no-logs)")
    for p in problems:
        print("PROBLEM", p)
    print("ok" if not problems else f"{len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
