#!/bin/sh
# Builds with build.sh and prints what failed, cut to what is read: each
# error with its first lines and its goal, without the hypotheses Lean
# cannot name and the state machine's 41 cases, and how the build ended.
# The whole output is in target/lean-errors.log.
#
#   lean/errors.sh [MODULE...]   by default Ceres and Sketch; exits as the
#                                build does. LINES_EACH is an error's lines
#                                (30), CHARS all of them's characters (5500)
set -eu

cd -- "$(dirname -- "$0")"
[ $# -gt 0 ] || set -- Ceres Sketch
log=../target/lean-errors.log
mkdir -p ../target
start=$(date +%s)
status=0
./build.sh "$@" >"$log" 2>&1 || status=$?
echo "exit $status, $(($(date +%s) - start)) s"
python3 -I scripts/errors.py "${LINES_EACH:-30}" "${CHARS:-5500}" <"$log"
exit "$status"
