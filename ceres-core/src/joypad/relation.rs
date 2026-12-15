//! The joypad's bisimulation with the netlist, as one function that Kani
//! proves for every argument (`bisim.rs`) and Aeneas takes to Lean
//! (`lean/`), as `interrupts::relation` does for IF.
//!
//! `NetJoypad` (`ceres_netlist::joypad`) transcribes `hdl/rtl/joypad.vhd`
//! phase by phase; ceres's `Matrix` is the same flip-flops cut at the
//! M-cycle: P1's write at the boundary, a read of the pins' latch there, and
//! the A edge (the third T-cycle) latching the pins, shifting the history
//! and, when it rises, requesting the interrupt. The buttons are an input
//! of the M-cycle on both sides, held through it, and the pins are the
//! board's: a button connects its pin to the select line it is on while
//! that is low.
//!
//! Written as Aeneas takes it, as ceres-netlist is (see its crate
//! documentation).
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, only Charon reads the steps (`lean/translate.sh`)"
    )
)]
#![expect(
    clippy::needless_bitwise_bool,
    reason = "Aeneas (Lean) takes this module: a lazy && or || is a branch, and its symbolic execution forks on every one"
)]

use super::{Matrix, P1_ACTIONS_B, P1_DIRECTIONS_B};
use crate::timing::relation::same_read;
use ceres_netlist::joypad::{Access, NetJoypad};

/// The states match: the select lines, the latch and the history. P1's
/// other bits only matter in test mode, which the transcription leaves out,
/// and the netlist is between phases (no write under way).
pub(crate) const fn related(net: NetJoypad, matrix: &Matrix) -> bool {
    (matrix.actions_flag == (net.p1 & P1_ACTIONS_B == 0))
        & (matrix.directions_flag == (net.p1 & P1_DIRECTIONS_B == 0))
        & (matrix.latch == net.read)
        & (matrix.history == net.history)
        & (net.read < 0x10)
        & (net.history < 0x10)
        & !net.writing
        & (matrix.phase == 0)
}

/// Ceres's M-cycle: P1's write or read at the boundary, then four T-cycles.
/// Returns what a read reads and whether the interrupt rises, and in which
/// T-cycle.
pub(crate) fn ceres_step(matrix: &mut Matrix, access: Access) -> (Option<u8>, [bool; 4]) {
    let read = match access {
        Access::ReadP1 => Some(matrix.read()),
        Access::None | Access::WriteP1(_) => None,
    };
    if let Access::WriteP1(val) = access {
        matrix.select(val);
    }
    let mut rises = [false; 4];
    let mut t = 0;
    while t < 4 {
        rises[t] = matrix.tick();
        t += 1;
    }
    (read, rises)
}

/// The step: from a related pair, an M-cycle with any access and any
/// buttons held gives the same read, the interrupt rising in the A edge's
/// T-cycle (the third) or in none on both, and a related pair. True for
/// every argument (Kani's `netlist_joypad`).
pub(crate) fn step_agrees(
    mut net: NetJoypad,
    mut matrix: Matrix,
    access: Access,
    buttons: u8,
) -> bool {
    if !related(net, &matrix) | (matrix.button_mask != buttons) {
        return true;
    }
    let (net_read, net_rise) = net.m_cycle(access, buttons);
    let (ceres_read, ceres_rises) = ceres_step(&mut matrix, access);
    #[cfg(kani)]
    {
        kani::cover!(net_rise, "the interrupt rises");
        kani::cover!(
            matches!(access, Access::ReadP1) && matrix.latch != 0x0F,
            "a read sees a button pressed"
        );
        kani::cover!(
            matches!(access, Access::WriteP1(_)) && net.history & 1 != 0,
            "a write of P1 beside a button pressed"
        );
        kani::cover!(
            matches!(access, Access::WriteP1(_)) && net_rise,
            "the interrupt rises in the M-cycle of a write that selects the button"
        );
    }
    same_read(net_read, ceres_read)
        & !ceres_rises[0]
        & !ceres_rises[1]
        & (ceres_rises[2] == net_rise)
        & !ceres_rises[3]
        & related(net, &matrix)
}

/// `related` of the machine's joypad (`crate::power_on`).
#[cfg(test)]
pub(crate) const fn related_joypad(net: NetJoypad, joypad: &super::Joypad) -> bool {
    related(net, &joypad.matrix)
}
