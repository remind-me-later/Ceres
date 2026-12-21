#!/usr/bin/env bash
# Checks a Lean file an agent proved against its stub, by what Lean
# elaborates rather than by its text.
#
#   verify/agents/lemma-check.sh pin FILE     before: the stub's statements
#   verify/agents/lemma-check.sh check FILE   after: the same, proved
#
# `pin` elaborates FILE (its proofs may be `sorry`) and keeps, for each
# declaration the file makes, its kind and a hash of its statement (and of
# a definition's value too), in target/agents/pins/. `check` elaborates the
# file again and fails if a pinned declaration is gone or its statement or
# value changed, if the file makes a new declaration but a theorem (a
# definition, instance, axiom or opaque could change what a statement
# means or assume what it should prove), or if a theorem rests
# on an axiom beyond propext, Classical.choice and Quot.sound (sorryAx
# among them). Lean's kernel has judged the proofs; what is left to read
# is what the agent reports.
#
# Lean runs as `lake env lean` from lean/, on a copy of FILE with `import
# Lean` before it and the check after it; not while a Kani run is going,
# for the memory. The statements are compared as Lean elaborates them, so
# notation or options that change what a statement says change its hash.
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/../.." && pwd)
usage() { echo "usage: lemma-check.sh pin|check FILE" >&2; exit 2; }
[ $# -eq 2 ] || usage
mode=$1
file=$(cd -- "$(dirname -- "$2")" && pwd)/$(basename -- "$2")
[ -f "$file" ] || { echo "lemma-check.sh: no file $2" >&2; exit 2; }
pins=$root/target/agents/pins
mkdir -p "$pins"
pin=$pins/$(printf '%s' "$file" | sha256sum | cut -c1-16).pin

# Each declaration the file makes: name, kind, statement hash, and the
# axioms a theorem rests on beyond the three standard ones.
# shellcheck disable=SC2016 # Lean's code, not the shell's
footer='
open Lean Elab Command in
#eval show CommandElabM Unit from do
  let env ← getEnv
  let standard := #[``propext, ``Classical.choice, ``Quot.sound]
  for (n, ci) in env.constants.map₂.toList do
    if n.isInternalDetail then continue
    let kind := match ci with
      | .thmInfo _ => "theorem" | .defnInfo _ => "def" | .axiomInfo _ => "axiom"
      | .opaqueInfo _ => "opaque" | .inductInfo _ => "inductive"
      | .ctorInfo _ => "constructor" | .recInfo _ => "recursor" | .quotInfo _ => "quot"
    let h := match ci with
      | .defnInfo d => mixHash (hash d.type) (hash d.value)
      | _ => hash ci.type
    let extra ← match ci with
      | .thmInfo _ => do
        let axs ← collectAxioms n
        pure (axs.filter (!standard.contains ·)).toList
      | _ => pure []
    IO.println s!"@@\t{n}\t{kind}\t{h}\t{extra}"
'

copy=$(mktemp "$root/target/agents/lemma-check-XXXXXX.lean")
trap 'rm -f -- "$copy"' EXIT
# Lean's elaborator for the check, imported first (pin and check alike).
{ echo 'import Lean'; cat -- "$file"; printf '%s\n' "$footer"; } >"$copy"
status=0
out=$(cd -- "$root/lean" && lake env lean "$copy" 2>&1) || status=$?
decls=$(printf '%s\n' "$out" | awk -F'\t' '$1 == "@@" { print $2 "\t" $3 "\t" $4 "\t" $5 }' | sort)
if [ "$status" -ne 0 ] || [ -z "$decls" ]; then
	printf '%s\n' "$out" | grep -v '^@@' | grep -m 20 'error' >&2 || true
	echo "lemma-check.sh: $2 does not elaborate (exit $status)" >&2
	exit 1
fi

case $mode in
pin)
	printf '%s\n' "$decls" | cut -f1-3 >"$pin"
	echo "pinned $(wc -l <"$pin") declarations of $2"
	;;
check)
	[ -f "$pin" ] || { echo "lemma-check.sh: $2 was never pinned" >&2; exit 2; }
	problems=$(
		printf '%s\n' "$decls" | awk -F'\t' -v pinfile="$pin" '
			BEGIN { while ((getline line < pinfile) > 0) { split(line, f, "\t"); kind[f[1]] = f[2]; hash[f[1]] = f[3] } }
			{
				seen[$1] = 1
				if ($1 in hash) {
					if ($2 != kind[$1] || $3 != hash[$1]) print $1 ": its statement changed"
				} else if ($2 != "theorem") {
					print $1 ": a new " $2
				}
				if ($2 == "theorem" && $4 != "[]") print $1 ": rests on " $4
			}
			END { for (n in hash) if (!(n in seen)) print n ": gone" }'
	)
	if [ -n "$problems" ]; then
		printf '%s\n' "$problems"
		exit 1
	fi
	echo "ok: $(wc -l <"$pin") pinned declarations of $2 kept, proved on the standard axioms"
	;;
*) usage ;;
esac
