#!/usr/bin/env bash
# The formula screen: the glue's harnesses at a revision, run to their
# formulas and no further, with a stand-in solver that measures them
# (cnf-size). For an experiment that weighs a change before it is made: a
# formula's size is a proxy for its solving time, not a measure of it.
#
#   screen.sh CHECKOUT OUT LABEL REV [FILTER]
#
# CHECKOUT is a throwaway checkout of this repository (git worktree add),
# never the main one: REV is checked out there, detached. OUT gets
# runs.tsv (label, harness, exit, wall s, peak MiB, commit) and
# LABEL/cnf.tsv (harness, DIMACS header, bytes, time), and each harness's
# log in LABEL/. FILTER picks the harnesses kani.sh lists (::glue::).
# One harness compiles first; the rest run two at a time (MEM each, 5500M).
# Check the outputs with check.py before reading them.
set -u
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 4 ] || { echo "usage: screen.sh CHECKOUT OUT LABEL REV [FILTER]" >&2; exit 2; }
exp=$1 out=$2 label=$3 rev=$4 filter=${5:-::glue::}
main=$(git -C "$here" rev-parse --show-toplevel)
[ "$(cd "$exp" && pwd)" != "$main" ] || { echo "screen.sh: not the main checkout" >&2; exit 2; }
git -C "$exp" checkout -q -- verify/kani
git -C "$exp" checkout -q --detach "$rev" || exit 1
mkdir -p "$out/$label"
export CNF_LOG=$out/$label/cnf.tsv
cd "$exp" || exit 1
names=$(verify/kani/kani.sh list 2>/dev/null | grep -- "$filter")
echo "$label $rev: $(echo "$names" | wc -l) harnesses, $(date +%H:%M)"
first=$(echo "$names" | head -1)
python3 "$here/one.py" "$label" "$first" "$out/$label" >>"$out/runs.tsv"
echo "$names" | tail -n +2 |
	xargs -P 2 -I{} python3 "$here/one.py" "$label" {} "$out/$label" >>"$out/runs.tsv"
echo "$label done $(date +%H:%M)"
