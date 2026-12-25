#!/bin/sh
# Translates what ceres-core's Kani proofs prove for every argument,
# timing::relation::step_agrees, interrupts::relation::step_agrees,
# memory::dma::relation::step_agrees, memory::relation::step_agrees (the bus
# side), memory::region::region (the address map),
# ppu::display::timing::relation::step_agrees,
# ppu::display::objects::relation's step_agrees, lead_in_agrees, tail_agrees
# and scan, ppu::display::background::relation::step_agrees and
# start_agrees (mode 3), its line's length (relation::length) and that a
# related pair runs (related_runs) and stays related as the CPU turns the
# objects on or off (turning_objects_agrees), off in an object's fetch
# (clearing_agrees, latches::clearing_keeps_latches) or moves WX
# (moving_wx_agrees), and
# timer_if::relation::in_sequence, joypad::relation::step_agrees,
# serial::relation::step_agrees, with what they call (ceres-netlist's
# transcriptions included), and ceres's PPU unit (ppu::Ppu::run_display),
# to Lean: Ceres/Gen.
#
#   translate.sh             write Ceres/Gen
#   translate.sh check       translate into a temporary folder and compare it
#                            with Ceres/Gen (exits 1 if they differ)
#   translate.sh translates  translate into a temporary folder, and compare
#                            nothing: the sources translate, no function an
#                            axiom (what a commit's checks ran while the
#                            translation waited, doc/cheaper-proofs.md, section 3)
#
# CHARON and AENEAS name the two programs (default: charon and aeneas on
# PATH): Charon at commit 5376a9cf and Aeneas at nightly-2026.11.26-69280e0,
# the Aeneas whose Lean library lakefile.toml requires (README.md). Charon
# builds ceres-core with its own nightly toolchain, through rustup, in
# target/charon. The translation must leave no function as an axiom.
set -eu

LEAN=$(cd "$(dirname "$0")" && pwd)
ROOT=$(dirname "$LEAN")
CHARON=${CHARON:-charon}
AENEAS=${AENEAS:-aeneas}
case ${1:-write} in
write | check | translates) mode=${1:-write} ;;
*)
	echo "usage: translate.sh [check | translates]" >&2
	exit 2
	;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$ROOT"
CARGO_TARGET_DIR=$ROOT/target/charon "$CHARON" cargo --preset=aeneas \
	--start-from crate::timing::relation::step_agrees \
	--start-from crate::interrupts::relation::step_agrees \
	--start-from crate::timer_if::relation::in_sequence \
	--start-from crate::joypad::relation::step_agrees \
	--start-from crate::serial::relation::step_agrees \
	--start-from crate::memory::dma::relation::step_agrees \
	--start-from crate::memory::relation::step_agrees \
	--start-from crate::memory::relation::net_bus \
	--start-from crate::memory::region::region \
	--start-from crate::ppu::display::timing::relation::step_agrees \
	--start-from crate::ppu::display::objects::relation::step_agrees \
	--start-from crate::ppu::display::objects::relation::lead_in_agrees \
	--start-from crate::ppu::display::objects::relation::first_dot_latches_only \
	--start-from crate::ppu::display::objects::relation::tail_agrees \
	--start-from crate::ppu::display::objects::relation::step_dma_agrees \
	--start-from crate::ppu::display::objects::relation::lead_in_dma_agrees \
	--start-from crate::ppu::display::objects::relation::tail_dma_agrees \
	--start-from crate::ppu::display::objects::relation::scan \
	--start-from crate::ppu::display::background::relation::step_agrees \
	--start-from crate::ppu::display::background::relation::step_agrees_at \
	--start-from crate::ppu::display::background::relation::related_near \
	--start-from crate::ppu::display::background::relation::start_agrees \
	--start-from crate::ppu::display::background::relation::latches::latch_related \
	--start-from crate::ppu::display::background::relation::latches::latch_dot \
	--start-from crate::ppu::display::background::relation::latches::latch_first_dot \
	--start-from crate::ppu::display::glue::scan::start_holds_ids \
	--start-from crate::ppu::display::glue::scan::start_ready \
	--start-from crate::ppu::display::glue::start_loop_ready \
	--start-from crate::ppu::display::background::relation::rest::first_start_ready \
	--start-from crate::ppu::display::background::relation::rest::wy_edge_agrees \
	--start-from crate::ppu::display::background::relation::rest::wy_reset_agrees \
	--start-from crate::ppu::display::background::relation::rest::hblank_agrees \
	--start-from crate::ppu::display::background::relation::rest::end_agrees \
	--start-from crate::ppu::display::background::relation::rest::scan_agrees \
	--start-from crate::ppu::display::objects::relation::lead_in_outputs \
	--start-from crate::ppu::display::objects::relation::window_outputs \
	--start-from crate::ppu::display::objects::relation::tail_outputs \
	--start-from crate::ppu::display::objects::relation::ended_agrees \
	--start-from crate::ppu::display::objects::relation::flags_agrees \
	--start-from crate::ppu::display::objects::relation::store_starts \
	--start-from crate::ppu::display::objects::relation::store_agrees \
	--start-from crate::ppu::display::objects::relation::store_dma_agrees \
	--start-from crate::ppu::display::objects::relation::ghosts_window_agree \
	--start-from crate::ppu::display::objects::relation::ghosts_lead_in_agree \
	--start-from crate::ppu::display::objects::relation::ghosts_tail_agree \
	--start-from crate::ppu::display::objects::relation::first_agrees \
	--start-from crate::ppu::display::objects::relation::first_side_ends \
	--start-from crate::ppu::display::objects::relation::off_dot \
	--start-from crate::ppu::display::objects::relation::off_agrees \
	--start-from crate::ppu::display::objects::relation::line_latches \
	--start-from crate::ppu::display::objects::relation::index_lines \
	--start-from crate::ppu::display::background::relation::rest::scan_keeps_xs \
	--start-from crate::ppu::display::background::relation::related_runs \
	--start-from crate::ppu::display::background::relation::turning_objects_agrees \
	--start-from crate::ppu::display::background::relation::moving_wx_agrees \
	--start-from crate::ppu::display::background::relation::clearing_agrees \
	--start-from crate::ppu::display::background::relation::latches::clearing_keeps_latches \
	--start-from crate::ppu::display::background::relation::rest::drawn_agrees \
	--start-from crate::ppu::display::background::relation::length::budget_bounds \
	--start-from crate::ppu::display::background::relation::length::dot_keeps_budget \
	--start-from crate::ppu::display::background::relation::length::start_keeps_budget \
	--start-from crate::ppu::display::background::relation::length::first_start_keeps_budget \
	--start-from crate::ppu::display::glue::unit_start_from \
	--start-from crate::ppu::display::glue::unit_start_agrees \
	--start-from crate::ppu::display::glue::machine_from \
	--start-from crate::ppu::display::glue::machine_agrees \
	--start-from crate::ppu::display::glue::unit_rest_from \
	--start-from crate::ppu::display::glue::unit_rest_agrees \
	--start-from crate::ppu::display::glue::clear_lands \
	--start-from crate::ppu::display::glue::drawn_from \
	--start-from crate::ppu::display::glue::drawn_start_agrees \
	--start-from crate::ppu::display::glue::drawn_machine_from \
	--start-from crate::ppu::display::glue::drawn_machine_agrees \
	--start-from crate::ppu::display::glue::drawn_rest_from \
	--start-from crate::ppu::display::glue::drawn_rest_agrees \
	--start-from crate::ppu::display::glue::scan::scan_start_from \
	--start-from crate::ppu::display::glue::scan::scan_start_agrees \
	--start-from crate::ppu::display::glue::scan::model_reads_oam \
	--start-from crate::ppu::display::glue::scan::ghost_starts \
	--start-from crate::ppu::display::glue::scan::scan_machine_from \
	--start-from crate::ppu::display::glue::scan::scan_machine_agrees \
	--start-from crate::ppu::display::glue::scan::scan_rest_from \
	--start-from crate::ppu::display::glue::scan::scan_rest_agrees \
	--start-from crate::ppu::display::glue::scan::tail_from \
	--start-from crate::ppu::display::glue::scan::tail_agrees \
	--start-from crate::ppu::display::glue::hblank::hblank_from \
	--start-from crate::ppu::display::glue::hblank::hblank_agrees \
	--start-from crate::ppu::display::glue::vblank::vblank_from \
	--start-from crate::ppu::display::glue::vblank::vblank_agrees \
	--start-from crate::ppu::display::glue::lcd::lcd_off_from \
	--start-from crate::ppu::display::glue::lcd::lcd_off_agrees \
	--start-from crate::ppu::display::glue::lcd::lcd_on_from \
	--start-from crate::ppu::display::glue::lcd::lcd_on_agrees \
	--start-from crate::ppu::display::glue::lcd::first_from \
	--start-from crate::ppu::display::glue::lcd::first_agrees \
	--start-from crate::ppu::display::glue::lcd::first_excludes \
	--start-from crate::ppu::display::glue::lcd::first_enters \
	--start-from crate::ppu::display::glue::wy::next_begins \
	--start-from crate::ppu::Ppu::run_display \
	--start-from crate::ppu::Ppu::cpu_write_oam_area \
	--start-from crate::ppu::Ppu::cpu_read_oam_area \
	--start-from crate::ppu::Ppu::read_vram \
	--start-from crate::ppu::Ppu::write_vram \
	--start-from crate::ppu::PpuCore::write_scy \
	--start-from crate::ppu::PpuCore::write_bgp \
	--start-from crate::ppu::PpuCore::write_obp0 \
	--start-from crate::ppu::PpuCore::write_obp1 \
	--start-from crate::ppu::Ppu::write_wy \
	--start-from crate::ppu::PpuCore::write_wx \
	--start-from crate::ppu::PpuCore::write_oam_by_dma \
	--start-from crate::sm83::claim::instruction_agrees \
	--start-from crate::sm83::claim::reads_ahead_free \
	--start-from crate::sm83::claim::writes_lines_free \
	--start-from crate::sm83::claim::last_line_free \
	--start-from crate::sm83::claim::entry_agrees \
	--start-from crate::sm83::claim::halted_agrees \
	--start-from crate::sm83::claim::wake_agrees \
	--start-from crate::sm83::claim::lock_begins_agrees \
	--start-from crate::sm83::claim::locked_agrees \
	--start-from crate::sm83::claim::Recorder::new \
	--include ceres_netlist \
	--dest-file "$work/ceres.llbc" -- -p ceres-core --features verify >"$work/charon.log" 2>&1 || {
	tail -n 30 "$work/charon.log" >&2
	exit 1
}
"$AENEAS" -backend lean -split-files -subdir Ceres/Gen -dest "$work/out" \
	"$work/ceres.llbc" >"$work/aeneas.log" 2>&1 || {
	tail -n 30 "$work/aeneas.log" >&2
	exit 1
}
out=$work/out/Ceres/Gen
for external in "$out"/*External*; do
	[ -e "$external" ] || continue
	echo "translate.sh: Aeneas left these as axioms:" >&2
	grep '^axiom' "$external" >&2 || true
	exit 1
done

if [ "$mode" = translates ]; then
	echo "the sources translate (Ceres/Gen not compared)"
elif [ "$mode" = check ]; then
	diff -r "$out" "$LEAN/Ceres/Gen" >&2 || {
		echo "translate.sh: Ceres/Gen is not the translation of the sources: run translate.sh" >&2
		exit 1
	}
	echo "Ceres/Gen is up to date"
else
	rm -rf "$LEAN/Ceres/Gen"
	mkdir -p "$LEAN/Ceres"
	cp -r "$out" "$LEAN/Ceres/Gen"
	echo "wrote Ceres/Gen"
fi
