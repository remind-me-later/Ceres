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

# The shell's own, by what calls them: the scripts' glue (mkShell's
# coreutils and the rest, procps, util-linux), the builds (Cargo, Make,
# build.rs, the Gambatte oracle), hdl/, verify/, lean/, and the commands
# README.md and CONTRIBUTING.md give.
STORE="awk basename cat cmp column cp cut date diff dirname find grep head ln ls
mkdir mktemp mv nice pgrep rm sed sh sha256sum sort tail taskset tee
timeout touch tr uniq wc xargs
cargo rustup cc g++ make pkg-config curl unzip git rgbasm rgbfix rgblink
iverilog vvp nvc souffle kissat python3
elan lake lean charon aeneas
cargo-nextest cargo-llvm-cov cargo-deny rumdl tombi shellcheck typst"
# Installed in CARGO_HOME by `cargo install` (Kani).
HOME_BIN="cargo-kani kani"
# The host's, and allowed to be missing: kani.sh's memory cap, which stops
# a run without it (KANI_MEMORY=none runs uncapped).
HOST="systemd-run"

cd "$ROOT"
# bash --norc: a non-interactive bash whose stdin is a network connection
# takes itself for one sshd started and reads ~/.bashrc (bash(1),
# INVOCATION), and nixpkgs's bash /etc/bashrc too (SYS_BASHRC), which on
# NixOS sets the host's PATH over the shell's: the check failed whenever its
# caller's stdin was a socket (2026-12-17). --norc is bash's switch for it.
# Should PATH still hold nothing of the store, the shell did not load: that
# is said, not a list of every tool missing (exit 3).
# shellcheck disable=SC2016
nix develop -i --keep HOME --option warn-dirty false --command bash --norc -c '
    case :$PATH: in
    *:/nix/store/*) ;;
    *) echo "the dev shell did not load: PATH is the host'\''s ($PATH)"; exit 3 ;;
    esac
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
