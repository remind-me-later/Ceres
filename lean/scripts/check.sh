#!/bin/sh
# Elaborates Lean files as `lake build` would, with errors kept short: terms
# deeper than DEPTH (default 2) printed as ⋯, proofs elided, and the
# messages cut after the ERRORS-th error (default 5). A failed proof on the
# translation prints whole structures otherwise: one of `settle` printed
# 107 KB, 7.3 KB this way. Raise DEPTH when the hidden part is the point.
#
#   lean/scripts/check.sh FILE...    (paths from the current directory)
#
# Exits as Lean does.
set -eu

[ $# -gt 0 ] || { echo "usage: check.sh FILE..." >&2; exit 2; }
files=""
for f in "$@"; do
	files="$files $(cd -- "$(dirname -- "$f")" && pwd)/$(basename -- "$f")"
done
cd -- "$(dirname -- "$0")/.."
status=0
# shellcheck disable=SC2086 # one file a word
out=$(lake env lean -Dpp.deepTerms=false -Dpp.deepTerms.threshold="${DEPTH:-2}" \
	-Dpp.proofs=false $files 2>&1) || status=$?
[ -z "$out" ] || printf '%s\n' "$out" | awk -v max="${ERRORS:-5}" '
	/^[^ ]*:[0-9]+:[0-9]+: error/ { if (++errors > max) { print "(" max " errors shown; ERRORS=n for more)"; exit } }
	{ print }'
exit $status
