#!/bin/sh
# Which of the repository's checks are stale, cheapest first, by the crate
# beside this script (ceres-checks, src/main.rs) from checks.toml:
# `checks.sh help` lists its commands.
set -eu

cd -- "$(dirname -- "$0")/../.."
exec cargo run -q -p ceres-checks -- "$@"
