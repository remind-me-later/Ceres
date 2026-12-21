#!/bin/sh
# The reach probe: how far real programs get before they meet a case the
# top theorem leaves out (a known difference), measured on ceres.
#
#   probe.sh run       apply reach.patch to ceres in a worktree at HEAD
#                      (target/probe), run every .gb ROM of external/test-roms
#                      for FRAMES frames (300) from the state after the boot
#                      ROM, JOBS at a time (the CPUs), and write the record,
#                      reach.tsv: per ROM, the first frame of each case
#   probe.sh status    whether reach.tsv is of these sources and this patch:
#                      fresh or stale (exits 1 if stale); whether it is of
#                      these known differences, knowledge.sh check says
#   probe.sh figures   the record's figures (figures.py), NAME<tab>VALUE
#
# The patch hooks ceres's bus and PPU (it changes nothing ceres computes),
# so it lives here and not in ceres-core, whose sources key Kani's
# verdicts. A record is of the sources kani.sh hashes (kani.sh canon) and
# of the patch: either changed, the record is stale, and so is every figure
# a doc takes from it (knowledge.sh check). The cases are ceres's side of
# the Lean proofs' known differences, written again in reach.rs and
# reach_m3.rs: a known difference changed in Lean is changed there by hand.
# So the record is also of those known differences (every one the top
# theorem uses), by each one's meaning in Lean as it is made (knowledge.sh
# measure-copies; header lines "# lean NAME HASH"): one changed, gone or new
# stales it (knowledge.sh check: measure-copies-changed).
#
# run probes HEAD, not the working tree: commit the change first, and the
# record after, in a commit of its own. The patch drifts as ceres moves:
# after a refactor `git apply --check` it, and when fields moved build it
# too, since it can apply and no longer compile. Mend it in the failed
# run's worktree (target/probe), `git add -N` the files it adds, and take
# `git diff --ignore-submodules=all -- ceres-core ceres-test-runner` as the
# new patch.
set -eu

PROBE=$(cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(cd -- "$PROBE/../.." && pwd)
RECORD=$PROBE/reach.tsv
FRAMES=${FRAMES:-300}
JOBS=${JOBS:-$(nproc)}

sources_hash() { "$ROOT/verify/kani/kani.sh" canon | sha256sum | cut -c1-16; }
patch_hash() { cat "$PROBE/reach.patch" | sha256sum | cut -c1-16; }

# A header field of the record.
field() { sed -n "s/^# $1\t//p" "$RECORD"; }

case ${1:-} in
run)
	tree=$ROOT/target/probe
	git -C "$ROOT" worktree remove --force "$tree" 2>/dev/null || true
	git -C "$ROOT" worktree add --quiet --detach "$tree" HEAD
	sources=$("$tree/verify/kani/kani.sh" canon | sha256sum | cut -c1-16)
	# The known differences it copies, as Lean has them now (their title and
	# header lines first, then NAME HASH per row).
	lean=$("$ROOT/verify/knowledge/knowledge.sh" measure-copies |
		awk 'NR > 2 && $1 == "reach" { printf "# lean\t%s\t%s\n", $2, $3 }')
	[ -n "$lean" ] || { echo "probe.sh: no known differences from knowledge.sh" >&2; exit 1; }
	git -C "$tree" apply "$PROBE/reach.patch"
	# The submodules, the repository's (as avhash.sh does).
	for dir in gb-bootroms test-roms; do
		rm -rf "${tree:?}/external/$dir"
		ln -s "$ROOT/external/$dir" "$tree/external/$dir"
	done
	export CARGO_TARGET_DIR="$ROOT/target/probe-build"
	(cd "$tree" && cargo build -q --release -p ceres-test-runner --example reach)
	out=$ROOT/target/probe-out
	rm -rf "$out"
	mkdir -p "$out"
	k=0
	while [ "$k" -lt "$JOBS" ]; do
		ROMS="$ROOT/external/test-roms/" FRAMES=$FRAMES \
			"$CARGO_TARGET_DIR/release/examples/reach" "$k" "$JOBS" >"$out/$k.tsv" &
		k=$((k + 1))
	done
	wait
	{
		printf '# The reach probe'"'"'s record (verify/probe/probe.sh run): per ROM, the\n'
		printf '# first frame each case is met in, "-" for none, then counts.\n'
		printf '# sources\t%s\n# patch\t%s\n# frames\t%s\n' "$sources" "$(patch_hash)" "$FRAMES"
		echo "$lean"
		head -n 1 "$out/0.tsv"
		# Shard 0 starts with the header; the others are rows only.
		{ tail -n +2 "$out/0.tsv"; cat "$out"/[1-9]*.tsv; } | sort
	} >"$RECORD"
	git -C "$ROOT" worktree remove --force "$tree"
	echo "$(($(grep -cv '^#' "$RECORD") - 1)) ROMs in $RECORD"
	;;
status)
	if [ "$(field sources)" = "$(sources_hash)" ] && [ "$(field patch)" = "$(patch_hash)" ]; then
		echo fresh
	else
		echo stale
		exit 1
	fi
	;;
figures)
	python3 "$PROBE/figures.py" "$RECORD"
	;;
*)
	sed -n '2,/^set -eu/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2
	exit 2
	;;
esac
