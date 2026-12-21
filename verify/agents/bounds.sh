#!/usr/bin/env bash
# What an agent changed in the repository, against a snapshot taken before
# it started.
#
#   verify/agents/bounds.sh snapshot NAME         before the agent starts
#   verify/agents/bounds.sh check NAME [PATH...]  after it ends
#
# The snapshot is of the repository's refs (its branches, tags, stash and
# remote-tracking branches: a commit, a stash or a push moves one), the
# main checkout's HEAD, and the main checkout's changed and untracked files
# with a hash of each (so an edit to a file already changed shows too).
# `check` fails on a moved ref or HEAD, and on a file changed since the
# snapshot outside the PATHs given (prefixes, from the repository's root).
# Other checkouts (worktrees) are the agent's to use: their HEADs and
# files are not looked at, but a commit made in one moves no ref unless it
# is on a branch, and branches are refs.
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/../.." && pwd)
usage() { echo "usage: bounds.sh snapshot NAME | check NAME [PATH...]" >&2; exit 2; }
[ $# -ge 2 ] || usage
mode=$1 name=$2
shift 2
dir=$root/target/agents/bounds
mkdir -p "$dir"

# The refs and HEAD, one per line.
refs() {
	git -C "$root" for-each-ref --format='%(refname) %(objectname)'
	git -C "$root" stash list --format='stash %H'
	echo "HEAD $(git -C "$root" rev-parse HEAD)"
}

# The main checkout's changed and untracked files, each with its content's
# hash ("-" where it is gone). None is no failure: grep exits 1 then.
files() {
	git -C "$root" status --porcelain=v1 -z --untracked-files=all |
		tr '\0' '\n' | { grep -v '^$' || true; } | cut -c4- | sort -u |
		while IFS= read -r path; do
			if [ -f "$root/$path" ]; then
				echo "$path $(git -C "$root" hash-object -- "$path")"
			else
				echo "$path -"
			fi
		done
}

case $mode in
snapshot)
	[ $# -eq 0 ] || usage
	refs >"$dir/$name.refs"
	files >"$dir/$name.files"
	echo "snapshot $name: $(wc -l <"$dir/$name.refs") refs, $(wc -l <"$dir/$name.files") changed files"
	;;
check)
	[ -f "$dir/$name.refs" ] || { echo "bounds.sh: no snapshot $name" >&2; exit 2; }
	problems=0
	if ! moved=$(diff <(cat "$dir/$name.refs") <(refs)); then
		echo "refs moved:"
		printf '%s\n' "$moved" | grep '^[<>]'
		problems=1
	fi
	# A file whose line differs from the snapshot's, either way.
	changed=$({ diff <(cat "$dir/$name.files") <(files) || true; } |
		sed -n 's/^[<>] \(.*\) [^ ]*$/\1/p' | sort -u)
	while IFS= read -r path; do
		[ -n "$path" ] || continue
		allowed=0
		for prefix in "$@"; do
			case $path in "$prefix"*) allowed=1 ;; esac
		done
		if [ "$allowed" -eq 1 ]; then
			echo "changed, allowed: $path"
		else
			echo "changed outside the bounds: $path"
			problems=1
		fi
	done <<<"$changed"
	if [ "$problems" -eq 0 ]; then
		echo "ok: no ref moved, nothing changed outside the bounds"
	fi
	exit "$problems"
	;;
*) usage ;;
esac
