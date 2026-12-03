//! Kani proof that ceres's HRAM and boot ROM are the netlist's bus side, on
//! the DMG (`cargo kani -p ceres-core --harness netlist_bus_side`): it
//! asserts `memory::relation::step_agrees`, which `lean/` takes as the
//! hypothesis `KaniBusSide`.

use {
    super::{
        Hram,
        relation::{Access, CeresBus, step_agrees},
    },
    ceres_netlist::bus::{Before, BusPins, NetBus},
};

fn any_access() -> Access {
    match kani::any::<u8>() % 3 {
        0 => Access::None,
        1 => Access::Read(kani::any()),
        _ => Access::Write(kani::any(), kani::any()),
    }
}

fn any_pins() -> BusPins {
    BusPins {
        a: kani::any(),
        d: kani::any(),
        rd_n: kani::any(),
        wr_n: kani::any(),
        cs_n: kani::any(),
    }
}

/// The netlist's bus side with every flip-flop free.
fn any_net() -> NetBus {
    NetBus {
        high_ram: kani::any(),
        unmapped: kani::any(),
        latched_addr: kani::any(),
        latched_data: kani::any(),
        latched_floating: kani::any(),
        p1: kani::any(),
        jp_read: kani::any(),
        jp_history: kani::any(),
        jp_wakeup: kani::any(),
        sb: kani::any(),
        transfer: kani::any(),
        internal_clock: kani::any(),
        half: kani::any(),
        count: kani::any(),
        ser_out: kani::any(),
        before: Before {
            write_ff50: kani::any(),
            write_p1: kani::any(),
            write_sc: kani::any(),
            div5: kani::any(),
            serial_clock: kani::any(),
            non_vram_mreq: kani::any(),
            data: kani::any(),
            pins: any_pins(),
        },
    }
}

fn any_ceres() -> CeresBus {
    let mut hram = Hram::default();
    *hram.hram_mut() = kani::any();
    CeresBus::new(hram, kani::any())
}

/// From every related pair and any boot ROM, an M-cycle with any CPU access
/// leaves the pair related, the same HRAM and mapping, and gives the same
/// read if the access is the bus side's.
// @assumes transcription-bus
// @assumes dmg-undecoded-io
// @assumes mapping-m-cycle-at-e
// @discharges bus-side-step-agrees
#[kani::proof]
// The comparisons of HRAM are loops of 127 bytes.
#[kani::unwind(129)]
fn netlist_bus_side() {
    let net = any_net();
    let ceres = any_ceres();
    let mapped = ceres.mapped();
    let access = any_access();
    let unmaps = matches!(access, Access::Write(0xFF50, val) if val & 1 != 0);
    let reads_ff50 = matches!(access, Access::Read(0xFF50));
    kani::cover!(mapped & unmaps, "FF50 unmaps the boot ROM");
    kani::cover!(
        mapped & reads_ff50,
        "FF50 reads FE while the boot ROM is mapped"
    );
    let writes_rom = matches!(access, Access::Write(0x2000, _));
    let reads_vector = matches!(access, Access::Read(0x0040));
    kani::cover!(writes_rom, "a write leaves the chip for the cartridge");
    kani::cover!(
        !mapped & reads_vector,
        "a vector is the cartridge's once the boot ROM is unmapped"
    );
    assert!(step_agrees(net, ceres, kani::any(), access));
}
