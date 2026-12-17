#!/bin/sh
# The lockstep run's own check: runs the ROMs of calibration.tsv on ceres
# and the netlist in lockstep (ceres-core/src/lockstep.rs) for 30 frames,
# JOBS at a time (16), and holds each row to what the list expects: how the
# run ended, and the lines of mode 3 apart, early apart and slipped. Exits 1
# if a row differs, 2 if the run itself failed. Run it after changing
# lockstep.rs; about 13 minutes on 16 threads (736 s on the i5-1240P).
#
#   verify/lockstep/calibrate.sh [PATTERN]   only the ROMs PATTERN matches
#                                            (grep -E)
#
# The rows go to target/lockstep/calibration.out.tsv, with a trace per ROM
# in target/lockstep/trace/ (LOCKSTEP_TRACE).
set -eu

HERE=$(cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(cd -- "$HERE/../.." && pwd)
LIST=$HERE/calibration.tsv
DIR=$ROOT/target/lockstep
ROMS=$DIR/calibration.txt
OUT=$DIR/calibration.out.tsv
PATTERN=${1:-.}

mkdir -p "$DIR"
make -s -C "$ROOT/hdl" build/sprite_x167_wake.gb
grep -v '^#' "$LIST" | cut -f1 | grep -E -- "$PATTERN" >"$ROMS" || {
	echo "no ROM of $LIST matches $PATTERN" >&2
	exit 2
}
rm -f "$OUT"
rm -rf "$DIR/trace"
if ! (cd "$ROOT" && LOCKSTEP_ROMS=$ROMS LOCKSTEP_OUT=$OUT LOCKSTEP_FRAMES=30 \
	LOCKSTEP_JOBS=${JOBS:-16} LOCKSTEP_TRACE=$DIR/trace \
	cargo test -q --release -p ceres-core --features verify,debug lockstep -- --ignored) \
	>"$DIR/calibration.log" 2>&1; then
	echo "the run failed: $DIR/calibration.log" >&2
	exit 2
fi

# The ends column: "N ends, A apart[ by D,...][, first at ...][; E early, B
# apart[ by D,...][, ...]][; S slipped[, ...]]", its parts split at "; ";
# each count is taken with its offsets ("A by D,..."). Every ROM asked for
# must have its row.
awk -F'\t' -v roms="$ROMS" -v list="$LIST" '
	FILENAME == roms {
		asked[$0] = 1
		next
	}
	FILENAME == list {
		if ($0 !~ /^#/ && NF) want[$1] = $2 "\t" $3 "\t" $4 "\t" $5
		next
	}
	function with_by(count) {
		if (w[4] ~ /^apart/ && w[5] == "by") {
			sub(/,$/, "", w[6])
			return count " by " w[6]
		}
		return count
	}
	{
		n = split($4, part, "; ")
		split(part[1], w, " ")
		apart = with_by(w[3])
		early = "-"
		slipped = 0
		for (i = 2; i <= n; i++) {
			split(part[i], w, " ")
			if (w[2] == "early,") early = with_by(w[3])
			else if (w[2] == "slipped" || w[2] == "slipped,") slipped = w[1]
		}
		got[$1] = $2 "\t" apart "\t" early "\t" slipped
	}
	END {
		bad = 0
		for (rom in asked) {
			if (!(rom in got)) {
				print "FAIL  " rom ": no row"
				bad = 1
			} else if (got[rom] == want[rom]) {
				print "ok    " rom
			} else {
				print "FAIL  " rom ": expected " want[rom] ", got " got[rom]
				bad = 1
			}
		}
		exit bad
	}
' "$ROMS" "$LIST" "$OUT" || {
	echo "rows differ: $OUT, traces in $DIR/trace" >&2
	exit 1
}
