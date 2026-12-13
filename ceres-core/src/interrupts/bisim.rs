//! Kani proofs that ceres's IF is the netlist's
//! (`cargo kani -p ceres-core --harness netlist_if`).
//!
//! `NetIf` (`ceres_netlist::interrupts`) transcribes `hdl/rtl/interrupts.vhd`,
//! and the latch of the requests and the acknowledge of
//! `hdl/rtl/sm83_interrupts.vhd`, phase by phase.
//!
//! Ceres's M-cycle boundary is the start of the netlist's E: a read there
//! sees the four T-cycles before it, an IF write lands after the first
//! T-cycle (`ConflictType::WriteCpu`), and the CPU acknowledges after the
//! second (`bus.defer(2)` in `dispatch_interrupt`). So the T-cycle in which
//! a source rises in ceres stands for these phases of the netlist:
//!
//! | T-cycle | phases            |
//! | ------- | ----------------- |
//! | 1       | E, F, G           |
//! | 2       | H                 |
//! | 3, 4    | A to D (the next) |
//!
//! and the proof is a bisimulation under that mapping: from equal IF, an
//! M-cycle with any access, any acknowledge (the CPU chose it) and any
//! rises of the sources gives the same read, the same IF as H ends, and equal
//! IF after (`relation::step_agrees`,
//! which also takes the timer's interrupt and the STAT line's rises, by
//! T-cycle on ceres's side, `relation::same_stat`).

use super::{
    Interrupts,
    relation::{ceres_step, net_step, step_agrees},
};
pub(crate) use ceres_netlist::interrupts::{A, Access, NetIf, TIMER};

/// Any IF and IE, every bit free.
pub(crate) fn any_ints() -> Interrupts {
    Interrupts {
        ie: kani::any(),
        ifr: kani::any(),
        ..Interrupts::default()
    }
}

pub(crate) fn any_access() -> Access {
    match kani::any::<u8>() & 3 {
        0 => Access::None,
        1 => Access::ReadIf,
        _ => Access::WriteIf(kani::any()),
    }
}

/// The step, for every argument: from equal IF, an M-cycle with any access,
/// any rises of the sources and the timer's interrupt gives the same read,
/// the same IF as H ends, and equal IF. Lean (`lean/`) takes
/// it as given.
// @assumes transcription-if
// @assumes mapping-m-cycle-at-e
// @discharges if-sees-rises-by-t-cycle
// @discharges if-step-agrees
#[kani::proof]
#[kani::unwind(9)]
fn netlist_if_bisimulation() {
    let net = NetIf {
        flags: kani::any(),
        ie: kani::any(),
    };
    assert!(step_agrees(
        net,
        any_ints(),
        any_access(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any(),
        kani::any()
    ));
}

/// What a read of IF gives and IF as H ends do not depend on the STAT line
/// rising at the M-cycle's last edge (D; ceres's last
/// T-cycle): on both sides, from any states.
// @discharges reads-before-the-last-dot
#[kani::proof]
#[kani::unwind(9)]
fn if_reads_before_the_last_dot() {
    // D, the last of `PHASES`.
    const LAST_PHASE: usize = 7;
    let net = NetIf {
        flags: kani::any(),
        ie: kani::any(),
    };
    let access = any_access();
    let ack: u8 = kani::any();
    let rises: [u8; 8] = kani::any();
    let timer: bool = kani::any();
    let stat: [bool; 8] = kani::any();
    let mut later = stat;
    later[LAST_PHASE] = !stat[LAST_PHASE];
    let (mut a, mut b) = (net, net);
    let serial: [bool; 8] = kani::any();
    let out = net_step(&mut a, access, ack, rises, timer, stat, serial);
    let out_later = net_step(&mut b, access, ack, rises, timer, later, serial);
    // IF as the M-cycle ends takes the rise: the CPU takes it from the next E.
    assert!((out.0, out.1) == (out_later.0, out_later.1));
    kani::cover!(
        ack != 0 && a.flags != b.flags,
        "an acknowledge beside a rise at the last edge"
    );
    let (ie, ifr): (u8, u8) = (kani::any(), kani::any());
    let ints = || Interrupts {
        ie,
        ifr,
        ..Interrupts::default()
    };
    let ceres_timer = kani::any();
    let stat: [bool; 4] = kani::any();
    let mut later = stat;
    later[3] = !stat[3];
    let (mut a, mut b) = (ints(), ints());
    let serial: [bool; 4] = kani::any();
    let out = ceres_step(&mut a, access, ack, rises, ceres_timer, stat, serial);
    let out_later = ceres_step(&mut b, access, ack, rises, ceres_timer, later, serial);
    assert!((out.0, out.1) == (out_later.0, out_later.1));
}
