#!/usr/bin/env bash
# The A/V hash's run time at each REV: builds examples/avhash.rs on each
# (release, with this tree's examples/avhash.rs and ROMs, as avhash.sh
# does), runs each RUNS times, interleaved so that the machine's drift falls
# on all alike, and prints each one's median, least and most, in seconds.
#
#   ceres-test-runner/bench.sh [-n RUNS] [-j JOBS] [--perf] REV...
#
# A REV of `.` is the working tree. RUNS is 5, JOBS (avhash's --jobs) 8.
# The binaries stay in target/bench/avhash-REV, the times in
# target/bench/times.tsv. Run it on an idle machine: a build or a Kani run
# beside it moves the times by tens of percent.
#
# --perf builds with symbols and line tables (not stripped, as release is)
# and records each REV's run once with perf, sampling user space, into
# target/bench/avhash-REV.perf; it prints the functions that took the most
# of each (`perf report -i FILE` shows the rest). Fat LTO inlines much, so a
# cost shows in the function it was inlined into.
set -euo pipefail

root=$(git rev-parse --show-toplevel)
cd "$root"

runs=5
jobs=8
perf=false
while [ $# -gt 0 ]; do
	case $1 in
	-n)
		runs=$2
		shift 2
		;;
	-j)
		jobs=$2
		shift 2
		;;
	--perf)
		perf=true
		shift
		;;
	-*)
		echo "bench: unknown option $1" >&2
		exit 2
		;;
	*) break ;;
	esac
done
if [ $# -eq 0 ]; then
	echo "usage: ceres-test-runner/bench.sh [-n RUNS] [-j JOBS] [--perf] REV..." >&2
	exit 2
fi

out=target/bench
base=target/avhash/base
mkdir -p "$out"
if $perf; then
	export CARGO_PROFILE_RELEASE_STRIP=none CARGO_PROFILE_RELEASE_DEBUG=line-tables-only
fi

# REV's tree in target/avhash/base (avhash.sh's), with this tree's harness
# and ROMs.
checkout() {
	if [ -d "$base" ]; then
		git -C "$base" checkout -q -f --detach "$1"
	else
		git worktree add -q --detach "$base" "$1"
	fi
	cp ceres-test-runner/examples/avhash.rs "$base/ceres-test-runner/examples/avhash.rs"
	for dir in gb-bootroms test-roms; do
		if [ ! -L "$base/external/$dir" ]; then
			rm -rf "$base/external/$dir"
			ln -s "$root/external/$dir" "$base/external/$dir"
		fi
	done
}

build() {
	cargo build -q -p ceres-test-runner --release --example avhash \
		--manifest-path "$1/Cargo.toml" --target-dir "$2"
}

bins=()
for rev in "$@"; do
	if [ "$rev" = . ]; then
		name=avhash-tree
		build . target
		cp target/release/examples/avhash "$out/$name"
	else
		sha=$(git rev-parse --verify "$rev^{commit}")
		name=avhash-$(git rev-parse --short "$sha")
		checkout "$sha"
		build "$base" target/avhash/target-base
		cp target/avhash/target-base/release/examples/avhash "$out/$name"
	fi
	bins+=("$out/$name")
	echo "bench: built $name" >&2
done

roms=$root/external/test-roms

if $perf; then
	for bin in "${bins[@]}"; do
		data=$bin.perf
		echo "bench: recording $(basename "$bin") ..." >&2
		# cpu-clock is one event on a CPU of two kinds of cores, where
		# cycles is one per kind.
		perf record -q -F 499 -e cpu-clock:u -o "$data" -- \
			"$bin" --roms "$roms" --jobs "$jobs" >/dev/null
		echo "== $(basename "$bin")"
		perf report -i "$data" --no-children --stdio --sort symbol \
			--percent-limit 2 2>/dev/null | grep '%' | sed 's/[ -]*$//' | sort -rn || true
	done
	exit 0
fi

times=$out/times.tsv
: >"$times"
for i in $(seq "$runs"); do
	for bin in "${bins[@]}"; do
		start=$(date +%s%N)
		"$bin" --roms "$roms" --jobs "$jobs" >/dev/null
		end=$(date +%s%N)
		printf '%s\t%s\t%s\n' "$(basename "$bin")" "$i" "$(((end - start) / 1000000))" |
			tee -a "$times" >&2
	done
done

printf '%-20s %8s %8s %8s\n' binary median least most
for bin in "${bins[@]}"; do
	name=$(basename "$bin")
	awk -F'\t' -v n="$name" '$1 == n { print $3 }' "$times" | sort -n |
		awk -v n="$name" '{ v[NR] = $1 }
			END {
				m = NR % 2 ? v[(NR + 1) / 2] : (v[NR / 2] + v[NR / 2 + 1]) / 2
				printf "%-20s %8.1f %8.1f %8.1f\n", n, m / 1000, v[1] / 1000, v[NR] / 1000
			}'
done
