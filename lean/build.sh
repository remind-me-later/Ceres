#!/bin/sh
# `lake build` with the machine's turn (target/turn), which a Lean build and a
# Kani run (verify/kani/kani.sh) do not share: both fill its memory. Waits for
# the holder, and says who it is.
#
#   lean/build.sh [lake build's arguments]
set -eu

cd -- "$(dirname -- "$0")"
mkdir -p ../target
exec 9>>../target/turn
if ! flock -n 9; then
	echo "waiting for the machine's turn, held by: $(cat ../target/turn)" >&2
	flock 9
fi
echo "lean/build.sh $*" >../target/turn
# Not lake's to hold: the turn ends with this script.
lake build "$@" 9>&-
