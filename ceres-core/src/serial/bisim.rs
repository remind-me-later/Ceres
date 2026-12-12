//! Kani proof that ceres's serial port is the netlist's
//! (`cargo kani -p ceres-core --harness netlist_serial`): it asserts
//! `relation::step_agrees` for every state the relation allows, every access
//! to SB or SC, and every edges of the divider's bit.

use super::{Port, relation::step_agrees};
use ceres_netlist::serial::{Access, NetSerial};

fn any_access() -> Access {
    match kani::any::<u8>() % 5 {
        0 => Access::None,
        1 => Access::ReadSb,
        2 => Access::ReadSc,
        3 => Access::WriteSb(kani::any()),
        _ => Access::WriteSc(kani::any()),
    }
}

/// From any related pair, an M-cycle with any access to SB or SC and any
/// edges of the divider's bit (alike on both sides) gives the same read and
/// the same interrupt, and leaves the pair related.
// @assumes transcription-serial
// @assumes mapping-m-cycle-at-e
// @assumes serial-edges-from-the-timer
// @discharges serial-step-agrees
#[kani::proof]
#[kani::unwind(9)]
fn netlist_serial() {
    let net = NetSerial {
        sb: kani::any(),
        transfer: kani::any(),
        internal_clock: kani::any(),
        half: kani::any(),
        count: kani::any(),
        ser_out: kani::any(),
        writing_sc: kani::any(),
        div5: kani::any(),
        clock: kani::any(),
    };
    let port = Port {
        count: kani::any(),
        master_clock: kani::any(),
        sb: kani::any(),
        sc: kani::any(),
    };
    assert!(step_agrees(
        net,
        port,
        any_access(),
        kani::any(),
        kani::any()
    ));
}
