//! The chip's core and the claims' differ in one input
//! (`sm83-ready-latches-inert`). The chip holds `clk_ready` low once its
//! power-on wait is over: it is the clocks' `osc_stable`, high only while
//! the chip waits, after the power-on or STOP's oscillator stop. So its
//! ready latches (ZIKS's sample, ZORP, ZAZA) stay set, where the claims
//! (`relation::inputs`) hold `clk_ready` high and the latches clear. Their
//! one reader is HALT's reset on ready's rise (`!not_ready_1 &
//! not_ready_2`), which neither has: a phase steps the two alike.

use super::*;

/// The core as the chip holds it: its ready latches set.
const fn unready(mut core: NetCore) -> NetCore {
    core.seq.not_ready_1 = true;
    core.seq.not_ready_2 = true;
    core.sampled.not_ready = true;
    core
}

/// From any core with its ready latches clear, any phase's edges and one
/// pass with the claims' inputs (any bus, keeper, lines from IF, clocks
/// running or not); and from the same core with them set, with
/// `clk_ready` low: both give out the same and leave the same core, but
/// for the latches, which stay set.
// @assumes transcription-sm83
// @discharges sm83-ready-latches-inert
#[kani::proof]
fn netlist_sm83_ready_latches_inert() {
    let core = any_core();
    kani::assume(!core.seq.not_ready_1 & !core.seq.not_ready_2 & !core.sampled.not_ready);
    let (phase, d, int, clk_ena, kept): (u8, u8, u8, bool, u8) = kani::any();
    kani::assume(phase < PHASES);
    let i = inputs(phase, d, int, clk_ena);
    let chip = CoreInputs {
        clk_ready: false,
        ..i
    };
    let mut claims = core;
    claims.edges(&i);
    let out = claims.settle_once(&i, kept);
    let mut held = unready(core);
    held.edges(&chip);
    let out_held = held.settle_once(&chip, kept);
    assert!(
        out_held == out,
        "the latches change what the core gives out"
    );
    assert!(
        held.settled(&unready(claims))
            & (held.decoded_key == claims.decoded_key)
            & (held.decoded == claims.decoded)
            & (held.clk == claims.clk)
            & (held.exec_phase == claims.exec_phase),
        "the latches change the core"
    );
}
