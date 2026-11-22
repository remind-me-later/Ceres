#!/bin/sh
# Whether flake.nix has every program the repository's scripts call: each
# is looked up in `nix develop -i`, the dev shell without the caller's
# environment (but HOME), and must be one of the shell's, from the Nix
# store. The few that are not the flake's, by design (flake.nix says why),
# must be where they are said to be. Exits 1 if one is missing or comes
# from elsewhere.
#
#   verify/pure-shell.sh
#
# A program a script starts calling goes in STORE (or HOME, or HOST) here,
# and, if it is not in the shell, in flake.nix.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)

# The shell's own: coreutils and the other tools mkShell brings, and the
# flake's packages.
STORE="awk basename bash bc cat cc cargo charon aeneas cmp cp curl cut date
diff dirname elan env find g++ gcc git grep gzip head iverilog kissat lake lean
ln ls magick make mkdir mktemp mv nice nproc nvc parallel perl pgrep pkg-config
printf realpath rgbasm rgbfix rgblink rm rumdl rustc rustup sed sh sha256sum
sort souffle tail taskset tee timeout tombi touch tr uniq unzip vvp wc xargs"
# Installed in CARGO_HOME by `cargo install` (Kani).
HOME_BIN="cargo-kani kani"
# The host's, and allowed to be missing: kani.sh's memory cap, which stops
# a run without it (KANI_MEMORY=none runs uncapped).
HOST="systemd-run"

cd "$ROOT"
# shellcheck disable=SC2016
nix develop -i --keep HOME --option warn-dirty false --command bash -c '
    status=0
    for c in $1; do
        p=$(type -P "$c" || true)
        case $p in
        /nix/store/*) ;;
        "") echo "missing: $c"; status=1 ;;
        *) echo "not the shell'\''s: $c ($p)"; status=1 ;;
        esac
    done
    for c in $2; do
        p=$(type -P "$c" || true)
        case $p in
        "${CARGO_HOME:-$HOME/.cargo}"/bin/*) ;;
        "") echo "missing (cargo install): $c" ;;
        *) echo "not CARGO_HOME'\''s: $c ($p)"; status=1 ;;
        esac
    done
    for c in $3; do
        type -P "$c" >/dev/null || echo "not in the pure shell (the host'\''s): $c"
    done
    [ "$status" = 0 ] && echo "every program the scripts call is the shell'\''s"
    exit "$status"
' bash "$STORE" "$HOME_BIN" "$HOST"
