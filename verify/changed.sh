#!/bin/sh
# The checks a change needs, picked from the files it touches, run, and
# reported: what passed, what failed (with the end of its log), and what is
# left to do by hand because it is long or takes the machine (Kani, the
# reach probe, the A/V hash). Only issues the change adds count: a Markdown
# file's lint is compared with the file at BASE, so old issues do not fail
# it.
#
#   verify/changed.sh [BASE]   the change from BASE (where it forks from
#                              HEAD) to the working tree: HEAD by default,
#                              the uncommitted work, untracked files
#                              included; main, the branch's too. Exits 1
#                              if a check fails.
#
# What each kind of file asks (CONTRIBUTING.md, "Code Style" and "Testing"):
#   *.rs, Cargo.*      cargo fmt, clippy (-D warnings) on each package
#                      touched (ceres-core's with --features verify too),
#                      and its tests (ceres-core's: the test runner's
#                      and its own with --features verify, a minute);
#                      any file of verify/knowledge/ touches
#                      ceres-knowledge, whose tests read its data
#   ceres-core, ceres-netlist
#                      lean/translate.sh check (two minutes); ceres-core's
#                      tests build with --features verify,debug (the
#                      lockstep run's); Kani's and the probe's records,
#                      reported if stale
#   ceres-core/src/lockstep.rs, verify/lockstep/, hdl/probes/sprite_x167_wake.asm
#                      clippy on lockstep.rs with --features verify,debug
#                      (its findings only: the other tests' there are
#                      older); verify/lockstep/calibrate.sh, reported to do
#   *.toml             tombi lint and tombi format --check
#   *.md               rumdl check: the issues BASE's file has not
#   *.sh, flake.*      shellcheck -x, verify/pure-shell.sh
#   *.py               ruff check, ruff format --check, ty check
#   always             the documents' links (ceres-knowledge's test links:
#                      a renamed file or heading breaks links elsewhere);
#                      the documents' types, and the glossary and the
#                      decisions against their sources (its test
#                      documents: a retired word's count can change with
#                      any file); the names in the documents' code spans
#                      (its test names: a rename anywhere can strand
#                      one); every Lean file of the proofs imported (its
#                      test lean_roots: lake build skips one that is
#                      not); the commit messages from BASE to HEAD
#                      (ceres-knowledge commits); verify/knowledge/
#                      knowledge.sh check (builds Lean); the paper
#                      compiles (doc/paper/: it takes names, figures and
#                      code from the sources)
# Logs are in target/changed/.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=$ROOT/target/changed
cd "$ROOT"
BASE=$(git merge-base "${1:-HEAD}" HEAD)
rm -rf "$OUT"
mkdir -p "$OUT"

# The files touched: changed since BASE (the working tree's), and new.
{
	git diff --name-only "$BASE" --
	git ls-files --others --exclude-standard
} | sort -u >"$OUT/files"
present() { while IFS= read -r f; do [ -f "$f" ] && echo "$f"; done; }
touched() { grep -E "$1" "$OUT/files" | present || true; }

if [ ! -s "$OUT/files" ]; then
	echo "no change since ${1:-HEAD}"
	exit 0
fi
echo "$(wc -l <"$OUT/files") files changed since ${1:-HEAD}"

failed=0
# run NAME COMMAND...: runs it, logs it in $OUT/NAME.log, says how it went.
# A check reads nothing: its stdin is /dev/null (a socket there once took
# nix develop's shell to the host's PATH: verify/pure-shell.sh says how).
run() {
	check=$1
	shift
	start=$(date +%s)
	status=0
	"$@" </dev/null >"$OUT/$check.log" 2>&1 || status=$?
	report "$check" "$status" "$(($(date +%s) - start))"
}
# spawn NAME COMMAND...: starts it beside the checks that follow; await NAME
# waits for it and says how it went. For a long check that shares no build
# directory with them.
spawn() {
	check=$1
	shift
	(
		start=$(date +%s)
		status=0
		"$@" </dev/null >"$OUT/$check.log" 2>&1 || status=$?
		echo "$status $(($(date +%s) - start))" >"$OUT/$check.status"
	) &
	echo $! >"$OUT/$check.pid"
}
await() {
	wait "$(cat "$OUT/$1.pid")" || true
	read -r status secs <"$OUT/$1.status"
	report "$1" "$status" "$secs"
}
# report NAME STATUS SECONDS: the check's line, and its log's end if it
# failed.
report() {
	check=$1
	if [ "$2" -eq 0 ]; then
		echo "ok    $check ($3 s)"
	else
		echo "FAIL  $check ($3 s): $OUT/$check.log"
		# The last lines, and what they leave out: each check of the knowledge
		# base's that failed, and how many lines are only in the log.
		cut=$(($(wc -l <"$OUT/$check.log") - 15))
		if [ "$cut" -gt 0 ]; then
			head -n "$cut" "$OUT/$check.log" | sed -n 's/^\(check [a-z-]*\):.*/      \1/p'
			echo "      ($cut lines more in the log)"
		fi
		tail -n 15 "$OUT/$check.log" | sed 's/^/      /'
		failed=1
	fi
}
todo() { echo "$1" >>"$OUT/todo"; }

# The package a file is in: the nearest Cargo.toml with a [package].
package_of() {
	d=$(dirname "$1")
	while [ "$d" != . ] && [ "$d" != / ]; do
		if [ -f "$d/Cargo.toml" ] && grep -q '^\[package\]' "$d/Cargo.toml"; then
			sed -n 's/^name *= *"\(.*\)"/\1/p' "$d/Cargo.toml" | head -n 1
			return
		fi
		d=$(dirname "$d")
	done
}

# The translation builds in its own directory (target/charon), so it runs
# beside cargo's checks: two minutes less.
proved=$(touched '^ceres-(core|netlist)/.*\.rs$')
if [ -n "$proved" ]; then
	spawn translation lean/translate.sh check
fi

rust=$(touched '\.rs$|(^|/)Cargo\.(toml|lock)$|^verify/knowledge/')
if [ -n "$rust" ]; then
	run rustfmt cargo fmt --all -- --check
	packages=$(echo "$rust" | while IFS= read -r f; do package_of "$f"; done | sort -u)
	for p in $packages; do
		run "clippy-$p" cargo clippy -q -p "$p" --all-targets -- -D warnings
		case $p in
		ceres-core)
			run clippy-ceres-core-verify cargo clippy -q -p ceres-core --features verify -- -D warnings
			run tests-ceres-test-runner cargo test -q -p ceres-test-runner
			run tests-ceres-core cargo test -q -p ceres-core --features verify
			;;
		*) run "tests-$p" cargo test -q -p "$p" ;;
		esac
	done
fi

if [ -n "$proved" ]; then
	await translation
	# The lockstep run's build, which no other check here turns on: a derive
	# broke it unseen (2026-12-24).
	run tests-build-debug cargo check -q -p ceres-core --features verify,debug --tests
	stale=$(verify/kani/kani.sh status | awk '$1 != "verified"' | wc -l)
	[ "$stale" -eq 0 ] ||
		todo "Kani: $stale harnesses not verified on these sources (kani.sh status; kani.sh run)"
	verify/probe/probe.sh status >/dev/null ||
		todo "the reach probe's record is stale: verify/probe/probe.sh run (six minutes)"
	todo "if the change should not change what ceres does: ceres-test-runner/avhash.sh ${1:-HEAD}"
fi

# The lockstep run builds only with the debug feature, which no lint above
# turns on; its own counts only what lands in it.
# shellcheck disable=SC2329 # run calls it
lockstep_lint() {
	cargo clippy -q -p ceres-core --features verify,debug --all-targets -- -D warnings \
		>"$OUT/lockstep-clippy.txt" 2>&1 || true
	! grep -B 3 -A 12 -e '--> ceres-core/src/lockstep\.rs' "$OUT/lockstep-clippy.txt"
}
lockstep=$(touched '^(ceres-core/src/lockstep\.rs|verify/lockstep/|hdl/probes/sprite_x167_wake\.asm)')
if [ -n "$lockstep" ]; then
	run clippy-lockstep lockstep_lint
	todo "the lockstep run or its calibration changed: verify/lockstep/calibrate.sh (13 minutes)"
fi

toml=$(touched '\.toml$')
if [ -n "$toml" ]; then
	# shellcheck disable=SC2086 # one word per path: the repo's have no space
	run tombi-lint tombi lint $toml
	# shellcheck disable=SC2086
	run tombi-format tombi format --check $toml
fi

# Markdown: each issue rumdl finds that BASE's file has not (as rule and
# message, the line aside; BASE's copy is linted under target/, hence
# --no-exclude, with the repository's settings).
# shellcheck disable=SC2329 # run calls it
markdown_new() {
	# An issue, PATH:LINE:COLUMN: MESSAGE, as its message (paths have no space).
	issue='s|^[^ ]*:[0-9][0-9]*:[0-9][0-9]*: ||p'
	status=0
	for f in $1; do
		rumdl check "$f" 2>/dev/null | sed -n "$issue" >"$OUT/md.now" || true
		: >"$OUT/md.base"
		if git cat-file -e "$BASE:$f" 2>/dev/null; then
			mkdir -p "$OUT/base/$(dirname "$f")"
			git show "$BASE:$f" >"$OUT/base/$f"
			rumdl check --no-exclude "$OUT/base/$f" 2>/dev/null | sed -n "$issue" >"$OUT/md.base" || true
		fi
		new=$(awk 'FILENAME == ARGV[1] { had[$0]++; next } had[$0]-- <= 0' "$OUT/md.base" "$OUT/md.now")
		if [ -n "$new" ]; then
			echo "$f:"
			echo "$new" | sed 's/^/  /'
			status=1
		fi
	done
	return "$status"
}
markdown=$(touched '\.md$')
[ -z "$markdown" ] || run markdown markdown_new "$markdown"

python=$(touched '\.py$')
if [ -n "$python" ]; then
	# shellcheck disable=SC2086 # one word per path
	run ruff ruff check $python
	# shellcheck disable=SC2086
	run ruff-format ruff format --check $python
	# shellcheck disable=SC2086
	run ty ty check $python
fi

scripts=$(touched '\.sh$')
# shellcheck disable=SC2086
[ -z "$scripts" ] || run shellcheck shellcheck -x $scripts
[ -z "$scripts$(touched '^flake\.(nix|lock)$')" ] || run pure-shell verify/pure-shell.sh

run links cargo test -q --package ceres-knowledge --test links
run documents cargo test -q --package ceres-knowledge --test documents
run names cargo test -q --package ceres-knowledge --test names
run lean-roots cargo test -q --package ceres-knowledge --test lean_roots
run commits cargo run -q --package ceres-knowledge -- commits "$BASE"
run knowledge verify/knowledge/knowledge.sh check
run paper typst compile --root . --ignore-system-fonts doc/paper/ceres.typ "$OUT/paper.pdf"

if [ -s "$OUT/todo" ]; then
	echo "left to do:"
	sed 's/^/  /' "$OUT/todo"
fi
exit $failed
