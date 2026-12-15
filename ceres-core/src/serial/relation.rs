//! The serial port's bisimulation with the netlist, as one function that Kani
//! proves for every argument (`bisim.rs`) and Aeneas takes to Lean
//! (`lean/`), as `joypad::relation` does for the joypad.
//!
//! `NetSerial` (`ceres_netlist::serial`) transcribes `hdl/rtl/serial.vhd`
//! phase by phase; ceres's `Port` is the same flip-flops cut at the
//! M-cycle: SB's and SC's writes at the boundary, then, in the T-cycle of
//! each falling edge of the divider's bit, the master clock toggling and
//! shifting at every second. The divider is the timer's, and the edge is an
//! input on both sides: the netlist's by phase (its bit 5, which falls in the
//! A edge's phase, or while the CPU writes DIV), ceres's by T-cycle
//! (`same_edges`). So Lean can wire the timer's step in front.
//!
//! Nothing is at the other end of the link: SIN and SCK stay high.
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

use super::{Port, SC_FAST_CLOCK_B};
use crate::timing::relation::same_read;
use ceres_netlist::{
    interrupts::{A, PHASES, t_cycle},
    serial::{Access, NetSerial},
};

/// The serial clock the netlist's flip-flops give, with nothing on SCK.
const fn clock_of(net: NetSerial, half: bool) -> bool {
    !(net.transfer & net.internal_clock & half)
}

/// The states match: SB, SC, the master clock for the half clock, the bit
/// counter (the netlist's eighth bit stays counted, with the transfer
/// ended; the counter is in its four bits and ends at the eighth), and the serial clock the flip-flops give; the netlist is between
/// phases.
#[expect(
    clippy::option_if_let_else,
    reason = "Aeneas (Lean) models match, not Option's helpers"
)]
pub(crate) fn related(net: NetSerial, port: &Port) -> bool {
    let half = match net.half {
        Some(half) => half == port.master_clock,
        None => false,
    };
    let sc = 0x7E | (u8::from(net.transfer) << 7) | u8::from(net.internal_clock);
    let counted = if net.count & 8 != 0 {
        (net.count == 8) & (port.count == 0) & !net.transfer
    } else {
        (net.count < 8) & (net.count == port.count)
    };
    half & (port.sb == net.sb)
        & (port.sc == sc)
        & counted
        & !net.writing_sc
        & (net.clock == clock_of(net, port.master_clock))
}

/// The ceres T-cycle that the netlist's phase `i` stands for, for the serial
/// port: ceres's divider counts T-cycles, so its bit falls as the M-cycle's
/// last T-cycle (3) ends, where the netlist's falls at the A edge (the
/// third T-cycle, for the other sources). The port's interrupt rises with
/// the edge (`interrupts::relation::requests`).
pub(crate) const fn serial_t_cycle(i: usize) -> usize {
    if i == A { 3 } else { t_cycle(PHASES[i]) }
}

/// Falling edges of the divider's bit by phase (the previous phase's value
/// first), and whether at most one falls in each T-cycle's phases and ceres
/// has its edge there: the netlist's divider and ceres's timer give the same
/// edges.
pub(crate) const fn same_edges(before: bool, div5: [bool; 8], edges: [bool; 4]) -> bool {
    let mut count = [0_u8; 4];
    let mut previous = before;
    let mut i = 0;
    while i < 8 {
        if previous & !div5[i] {
            count[serial_t_cycle(i)] += 1;
        }
        previous = div5[i];
        i += 1;
    }
    let mut same = true;
    let mut t = 0;
    while t < 4 {
        same &= (count[t] <= 1) & ((count[t] == 1) == edges[t]);
        t += 1;
    }
    same
}

/// Ceres's M-cycle: the boundary's access, then four T-cycles, an edge of
/// the divider in each that has one. Returns what a read reads and the
/// T-cycles in which the interrupt is requested.
pub(crate) const fn ceres_step(
    port: &mut Port,
    access: Access,
    edges: [bool; 4],
) -> (Option<u8>, [bool; 4]) {
    let read = match access {
        Access::ReadSb => Some(port.sb),
        Access::ReadSc => Some(port.sc),
        Access::None | Access::WriteSb(_) | Access::WriteSc(_) => None,
    };
    match access {
        Access::WriteSb(val) => port.sb = val,
        // On the DMG SC's fast clock bit reads 1 whatever is written.
        Access::WriteSc(val) => port.write_sc(val | SC_FAST_CLOCK_B),
        Access::None | Access::ReadSb | Access::ReadSc => {}
    }
    let mut rises = [false; 4];
    let mut t = 0;
    while t < 4 {
        if edges[t] {
            rises[t] = port.edge();
        }
        t += 1;
    }
    (read, rises)
}

/// The interrupt's rises alike, by phase on the netlist and by T-cycle on
/// ceres.
pub(crate) const fn same_rises(net: [bool; 8], ceres: [bool; 4]) -> bool {
    // `serial_t_cycle`: E to G are the first T-cycle, H the second, B the
    // third, and A, C and D the last.
    ((net[0] | net[1] | net[2]) == ceres[0])
        & (net[3] == ceres[1])
        & (net[5] == ceres[2])
        & ((net[4] | net[6] | net[7]) == ceres[3])
}

/// What the claim covers: a related pair, the divider's edges alike on both
/// sides, and none in the phases of a write of SB or SC, where the
/// netlist's write wins: a fall there is a write of DIV, the CPU's one
/// access. Lean takes the rest as a known difference (`lean/`), which the
/// timer's step, wired in front, rules out.
pub(crate) fn in_scope(
    net: NetSerial,
    port: &Port,
    access: Access,
    div5: [bool; 8],
    edges: [bool; 4],
) -> bool {
    let writes = matches!(access, Access::WriteSb(_) | Access::WriteSc(_));
    related(net, port) & same_edges(net.div5, div5, edges) & !(writes & edges[0])
}

/// The step: from a related pair, an M-cycle with any access to SB or SC
/// and the divider's edges alike on both sides (`in_scope`) gives the same
/// read and the interrupt requested in the same T-cycle, a related
/// pair, and the flip-flop that holds the divider's bit at the last phase's.
/// True for every argument (Kani's `netlist_serial`).
pub(crate) fn step_agrees(
    mut net: NetSerial,
    mut port: Port,
    access: Access,
    div5: [bool; 8],
    edges: [bool; 4],
) -> bool {
    if !in_scope(net, &port, access, div5, edges) {
        return true;
    }
    let (net_read, net_rises) = net.m_cycle(access, div5);
    let (ceres_read, ceres_rises) = ceres_step(&mut port, access, edges);
    #[cfg(kani)]
    {
        kani::cover!(net_rises[4] && net.count == 8, "the eighth bit's interrupt");
        kani::cover!(
            matches!(access, Access::WriteSc(_)) && port.sb != 0xFF && net.transfer,
            "SC written, a transfer on"
        );
        kani::cover!(
            matches!(access, Access::WriteSc(_)) && net.count == 0 && net.half == Some(false),
            "SC written, the half clock cleared"
        );
        kani::cover!(
            matches!(access, Access::ReadSc) && net_read.is_some(),
            "a read of SC"
        );
    }
    same_read(net_read, ceres_read)
        & same_rises(net_rises, ceres_rises)
        & related(net, &port)
        & (net.div5 == div5[7])
}

/// `related` of the machine's serial port (`crate::power_on`).
#[cfg(test)]
pub(crate) fn related_port(net: NetSerial, serial: &super::Serial) -> bool {
    related(net, &serial.port)
}
