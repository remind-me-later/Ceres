# shellcheck shell=sh
# The readable model's runs, for the scripts that make them (sourced, after
# they set HDL): the testbench board/gameboy_tb.vhd, elaborated and run by
# nvc from the library `make model` analyses, or from WORK, a copy of it.

WORK=${WORK:-$HDL/build/model/work}

# The time a run of SECS simulated seconds is given, in seconds of ours:
# ten minutes, and twenty more for each simulated second.
model_limit() {
	awk -v s="$1" 'BEGIN { print int(600 + 1200 * s) }'
}

# model LIMIT ARG...: runs the testbench with ARG... (its generics, -r and
# the run's options), stopped after LIMIT seconds (model_limit), or never
# with 0. The exit status is nvc's, or timeout's 124.
model() {
	model_timeout=$1
	shift
	set -- nvc --std=2008 -H 64m --work="$WORK" -e --jit gameboy_tb "$@"
	if [ "$model_timeout" = 0 ]; then
		"$@"
	else
		timeout "$model_timeout" "$@"
	fi
}
