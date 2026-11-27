#!/bin/sh
# Kani's proofs of ceres-core, run and recorded, by the crate beside this
# script (ceres-kani, src/main.rs): `kani.sh help` lists its commands.
set -eu

cd -- "$(dirname -- "$0")/../.."
exec cargo run -q -p ceres-kani -- "$@"
