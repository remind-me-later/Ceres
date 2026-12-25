#!/bin/sh
# The knowledge base: what the repository knows about the hardware, the
# readable model and ceres, as tables built from the sources, and the
# checks and queries on them, in Datalog (knowledge.dl, run by
# Soufflé; it says what each table holds).
#
#   knowledge.sh                build the tables, hdl/build/knowledge/*.tsv
#   knowledge.sh check          build them, and run the checks: relations of
#                               knowledge.dl, each of which must
#                               be empty (exits 1 if one is not); with
#                               --probe-later, but for what the reach probe's
#                               record has stale, where it follows the commit
#   knowledge.sh NAME           build them, and print the query NAME
#   knowledge.sh list           the queries and the checks, with what each
#                               finds
#   knowledge.sh figures        write each figure the docs take
#                               (NUMBER<!-- @figure NAME.KEY -->) as it is
#                               now, and list those that changed
#   knowledge.sh run FILE       build them, and run the rules of FILE (.dl)
#                               with knowledge.dl's: what FILE
#                               outputs to stdout (`.output r(IO=stdout)`)
#
# The sources: hdl/rtl/ and hdl/board/ (hdl/oracle/rtl.awk and
# controls.awk), facts.toml, races.toml, rules.toml and assumptions.toml
# here, with the `@fact`, `@rule`, `@assumes` and `@discharges` tags and
# the Lean proofs' difference, `@not-here` and `@kani` tags (read by
# ceres-knowledge, src/), what Lean says the top theorem uses
# (lean/scripts/Uses.lean), Kani's states (verify/kani/kani.sh status), and the reports of find-runts.sh in
# hdl/build/runts/reports. MODELS are the chips to look at, as facts.toml
# names them: by default all that hdl/rtl/ has (dmg cgb cgb-c cgb-e), which
# the checks need; MODELS="cgb cgb-c cgb-e" ./knowledge.sh borrowed-rules lists
# what the CGB's model takes from the DMG's.

set -eu

KNOWLEDGE=$(cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(cd -- "$KNOWLEDGE/../.." && pwd)
HDL=$ROOT/hdl
MODELS=${MODELS:-dmg cgb cgb-c cgb-e}
# The Lean theorems whose uses the knowledge base follows: the top theorem.
LEAN_ROOTS=${LEAN_ROOTS:-ceres_core.sketch.dmg.line.dmg_agrees_cpu_map}
TABLES=$HDL/build/knowledge
PROGRAM=$KNOWLEDGE/knowledge.dl
TAB=$(printf '\t')

build() {
	mkdir -p "$TABLES"
	cd "$HDL"
	awk -v TABLE=instance -f oracle/rtl.awk rtl/*.vhd board/*.vhd >"$TABLES/instance.tsv"
	awk -f oracle/controls.awk rtl/*.vhd | sort -u |
		awk '{ print $1 "\t" $2 "\t" $3 }' >"$TABLES/control.tsv"
	awk -v TABLE=delay -f oracle/rtl.awk rtl/*.vhd >"$TABLES/delay.tsv"
	awk -v TABLE=signal -f oracle/rtl.awk rtl/*.vhd | sort -u >"$TABLES/signal.tsv"
	awk -v TABLE=hw -f oracle/rtl.awk rtl/*.vhd >"$TABLES/hw_tag.tsv"
	awk -v TABLE=rule -f oracle/rtl.awk rtl/*.vhd >"$TABLES/rule_tag.tsv"
	for table in port portmap flow anchor; do
		awk -v TABLE=$table -f oracle/rtl.awk rtl/*.vhd >"$TABLES/$table.tsv"
	done
	mkdir -p build/runts/reports
	find build/runts/reports -name '*.txt' -exec awk -f oracle/runts.awk "$TABLES/instance.tsv" {} + |
		awk -F '\t' -v OFS='\t' '{ $6 = $6 / 1e6; $7 = $7 / 1e12; print }' >"$TABLES/runt.tsv"
	cargo run -q --manifest-path "$ROOT/Cargo.toml" -p ceres-knowledge -- tsv "$TABLES"
	# What Lean knows of the proofs and what the roots use
	# (lean/scripts/Uses.lean), on the proofs as they are: built first (a
	# second when they are).
	# shellcheck disable=SC2086 # one root a word
	(cd "$ROOT/lean" && ./build.sh -q Ceres Sketch >/dev/null &&
		lake env lean --run scripts/Uses.lean "$TABLES" $LEAN_ROOTS)
	# The measurements, each record's state (fresh or stale: of other
	# sources) and figures (verify/probe), and the figures the docs take
	# from them: NUMBER<!-- @figure MEASURE.KEY --> in a tracked .md, or in
	# the source a document is written from (remains.toml, plan.toml), as
	# file, line, measure, key, value.
	state=fresh
	"$ROOT/verify/probe/probe.sh" status >/dev/null || state=stale
	printf 'reach\t%s\n' "$state" >"$TABLES/measure.tsv"
	# The Lean declarations the record copies, by their meaning when it was
	# made (header lines "# lean NAME HASH").
	awk -F '\t' -v OFS='\t' '$1 == "# lean" { print "reach", $2, $3 }' \
		"$ROOT/verify/probe/reach.tsv" >"$TABLES/measure_lean.tsv"
	"$ROOT/verify/probe/probe.sh" figures |
		awk -v OFS='\t' '{ print "reach", $1, $2 }' >"$TABLES/measure_figure.tsv"
	(cd "$ROOT" && git ls-files -z '*.md' verify/knowledge/remains.toml verify/knowledge/plan.toml |
		xargs -0 grep -no '[0-9][0-9,]*<!-- @figure [a-z0-9_.]* -->' || true) |
		awk -v OFS='\t' '{
			split($0, at, ":"); text = substr($0, length(at[1]) + length(at[2]) + 3)
			value = substr(text, 1, index(text, "<") - 1); gsub(",", "", value)
			name = text; sub(/.*@figure /, "", name); sub(/ -->$/, "", name)
			dot = index(name, ".")
			print at[1], at[2], substr(name, 1, dot - 1), substr(name, dot + 1), value
		}' >"$TABLES/doc_figure.tsv"
	# Each Kani harness's state on these sources: the state, its path, its
	# name.
	"$ROOT/verify/kani/kani.sh" status |
		awk -v OFS='\t' '$1 ~ /^(verified|stale|new)$/ { n = $2; sub(/.*::/, "", n); print $1, $2, n }' \
			>"$TABLES/kani_status.tsv"
	# Each planted fault, with its recorded verdict (none if it has not run).
	for patch in "$ROOT"/verify/kani/faults/*.patch; do basename "$patch" .patch; done |
		awk -F '\t' -v OFS='\t' '
			NR == FNR { if (sub(/^fault\//, "", $1)) verdict[$1] = $3; next }
			{ print $1, ($1 in verdict) ? verdict[$1] : "none" }' \
			"$ROOT/verify/kani/results.tsv" - >"$TABLES/kani_fault.tsv"
	# shellcheck disable=SC2086 # one model a line
	printf '%s\n' $MODELS >"$TABLES/tree_model.tsv"
}

# Runs the program on the tables, its relations into build/knowledge-dl.
datalog() {
	command -v souffle >/dev/null || { echo "knowledge.sh needs Soufflé (souffle)" >&2; exit 2; }
	out=$HDL/build/knowledge-dl
	rm -rf "$out"
	mkdir -p "$out"
	souffle -F "$TABLES" -D "$out" "$1"
}

# The checks' or the queries' facts of the program:
# RELATION("NAME",\n "TITLE"), as NAME<tab>TITLE.
dl_list() {
	sed -n "/^$1(\"/{N;s/^$1(\"\([^\"]*\)\",\n *\"\(.*\)\")\.\$/\1\t\2/p}" "$PROGRAM"
}

# Prints a relation's file: its header, then its rows in order. A first
# column named rank orders them first (numerically), and is not printed.
show() {
	if [ "$(head -n 1 "$1" | cut -f 1)" = rank ]; then
		{ head -n 1 "$1"; tail -n +2 "$1" | LC_ALL=C sort -t "$TAB" -k1,1n -k2; } | cut -f 2-
	else
		{ head -n 1 "$1"; tail -n +2 "$1" | LC_ALL=C sort; }
	fi | column -t -s "$TAB"
}

case ${1:-} in
"")
	build
	;;
list)
	dl_list query | while IFS="$TAB" read -r name title; do
		printf '%-40s %s\n' "queries/$name" "$title"
	done
	dl_list check | while IFS="$TAB" read -r name title; do
		printf '%-40s %s\n' "checks/$name" "$title"
	done
	;;
check)
	build
	datalog "$PROGRAM"
	failed=0
	if [ "${2:-}" = --probe-later ]; then
		for later in "doc-figures-off:${TAB}reach\." "measure-copies-changed:^reach$TAB"; do
			rows=$out/${later%%:*}.tsv
			{ head -n 1 "$rows"; tail -n +2 "$rows" | grep -v "${later#*:}" || true; } >"$out/kept.tmp"
			mv "$out/kept.tmp" "$rows"
		done
	fi
	while IFS="$TAB" read -r name title; do
		# A header, then a row for each thing the check finds.
		if [ "$(wc -l <"$out/$name.tsv")" -gt 1 ]; then
			echo "check $name: $title"
			show "$out/$name.tsv"
			echo
			failed=1
		fi
	done <"$out/checks.tsv"
	exit $failed
	;;
figures)
	build
	datalog "$PROGRAM"
	# file<TAB>line<TAB>name<TAB>value: on that line, the digits and commas
	# before <!-- @figure name --> become value (with commas from 1,000).
	cut -f 1 "$out/doc_figure_now.tsv" | LC_ALL=C sort -u | while IFS= read -r file; do
		awk -F "$TAB" -v file="$file" -v doc="$ROOT/$file" '
			FILENAME != doc { if ($1 == file) now[$2, $3] = $4; next }
			{
				for (key in now) {
					split(key, k, SUBSEP)
					if (k[1] != FNR) continue
					tag = "<!-- @figure " k[2] " -->"; at = index($0, tag)
					if (!at) continue
					from = at
					while (from > 1 && substr($0, from - 1, 1) ~ /[0-9,]/) from--
					v = now[key]; w = ""
					while (length(v) > 3) { w = "," substr(v, length(v) - 2) w; v = substr(v, 1, length(v) - 3) }
					w = v w
					old = substr($0, from, at - from)
					if (old != w) print file ":" FNR ": " k[2] " " old " -> " w > "/dev/stderr"
					$0 = substr($0, 1, from - 1) w substr($0, at)
				}
				print
			}' "$out/doc_figure_now.tsv" "$ROOT/$file" >"$out/figure.tmp"
		cat "$out/figure.tmp" >"$ROOT/$file"
	done
	rm -f "$out/figure.tmp"
	;;
run)
	[ $# -eq 2 ] || { echo "usage: $0 run FILE.dl" >&2; exit 2; }
	file=$(cd -- "$(dirname -- "$2")" && pwd)/$(basename -- "$2")
	build
	cat "$PROGRAM" "$file" >"$HDL/build/knowledge-run.dl"
	datalog "$HDL/build/knowledge-run.dl"
	;;
*)
	title=$(dl_list query | awk -F "$TAB" -v n="$1" '$1 == n { print $2; found = 1 } END { exit !found }') ||
		{ echo "no query $1 (knowledge.sh list)" >&2; exit 2; }
	build
	datalog "$PROGRAM"
	echo "$title"
	show "$out/$1.tsv"
	;;
esac
