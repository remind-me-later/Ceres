//! Kani proof that ceres's joypad is the netlist's
//! (`cargo kani -p ceres-core --harness netlist_joypad`): it asserts
//! `relation::step_agrees` for every state the relation allows, every access
//! to P1 and every buttons held.

use super::{Matrix, relation::step_agrees};
use ceres_netlist::joypad::{Access, NetJoypad};

fn any_access() -> Access {
    match kani::any::<u8>() % 3 {
        0 => Access::None,
        1 => Access::ReadP1,
        _ => Access::WriteP1(kani::any()),
    }
}

/// From any related pair, an M-cycle with any access to P1 and any buttons
/// held gives the same read and the same interrupt, and leaves the pair
/// related.
// @assumes transcription-joypad
// @assumes joypad-phase-at-m-cycle-start
// @assumes mapping-m-cycle-at-e
// @discharges joypad-step-agrees
#[kani::proof]
#[kani::unwind(9)]
fn netlist_joypad() {
    let net = NetJoypad {
        p1: kani::any(),
        read: kani::any(),
        history: kani::any(),
        wakeup: kani::any(),
        writing: kani::any(),
    };
    let buttons: u8 = kani::any();
    let matrix = Matrix {
        actions_flag: kani::any(),
        button_mask: buttons,
        directions_flag: kani::any(),
        history: kani::any(),
        latch: kani::any(),
        phase: kani::any(),
    };
    assert!(step_agrees(net, matrix, any_access(), buttons));
}
