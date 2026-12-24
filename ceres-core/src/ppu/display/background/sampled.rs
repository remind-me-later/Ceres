//! The netlist's one-edge claims on random pipelines, before Kani proves them on
//! every one (`glue::sampled` does ceres's). It is no proof.

use {
    super::{
        super::glue::sampled::Random,
        relation::rest::{wy_edge_agrees, wy_reset_agrees},
    },
    ceres_netlist::render_edge::{EdgeInputs, NetFetcher, NetPipeline, NetSpriteFetch},
    core::array,
    std::panic,
};

/// Any inputs, LY among few so that it matches WY often.
fn inputs(r: &mut Random) -> EdgeInputs {
    EdgeInputs {
        clk: r.bit(),
        ppu_reset: r.below(8) == 0,
        hard_reset: r.below(16) == 0,
        lcdc: r.byte(),
        ly: r.byte() & 3,
        hclk: r.bit(),
        mode1: r.bit(),
        line_start: r.bit(),
        stop_scan: r.bit(),
        ceno: r.bit(),
        cpu_wr_sync: r.bit(),
        addr: [0xFF40, 0xFF43, 0xFF4A, 0xFF4B][r.below(4) as usize],
        data: r.byte(),
    }
}

/// Any pipeline.
fn pipeline(r: &mut Random) -> NetPipeline {
    NetPipeline {
        mode3: r.bit(),
        voga: r.bit(),
        px: r.byte(),
        fetcher: NetFetcher {
            count: r.byte(),
            lyzu: r.bit(),
            nyka: r.bit(),
            pory: r.bit(),
            pygo: r.bit(),
            started: r.bit(),
        },
        fine: r.byte(),
        puxa: r.bit(),
        nyze: r.bit(),
        discard: r.bit(),
        ryfa: r.bit(),
        rene: r.bit(),
        scx: r.byte(),
        wy: r.byte() & 3,
        wx: r.byte(),
        sary: r.bit(),
        wy_latch: r.bit(),
        pyco: r.bit(),
        nunu: r.bit(),
        nopa: r.bit(),
        in_window: r.bit(),
        win_x: r.byte(),
        win_y: r.byte(),
        rydy: r.bit(),
        sovy: r.bit(),
        xs: array::from_fn(|_| r.byte()),
        fetched: u16::from_le_bytes([r.byte(), r.byte()]),
        sprite: NetSpriteFetch {
            sobu: r.bit(),
            suda: r.bit(),
            step: r.byte(),
            busy: r.bit(),
            tobu: r.bit(),
            vonu: r.bit(),
            seba: r.bit(),
            tyfo: r.bit(),
        },
        inputs: inputs(r),
    }
}

#[test]
fn the_netlist_s_edges_hold_on_random_pipelines() {
    let mut r = Random(0x5EED_4321);
    for _ in 0..200_000 {
        let (p, i) = (pipeline(&mut r), inputs(&mut r));
        for (name, claim) in [
            (
                "wy_edge",
                wy_edge_agrees as fn(NetPipeline, EdgeInputs) -> bool,
            ),
            ("wy_reset", wy_reset_agrees),
        ] {
            let held = panic::catch_unwind(|| claim(p, i));
            assert!(
                matches!(held, Ok(true)),
                "{name} {}: SARY {}, REJO {}, WY {}, step {}; hclk {} to {}, LY {} to {}, \
                 LCDC {:02X}, mode 1 {} to {}, reset {} to {}, strobe {} on {:04X}",
                if held.is_ok() {
                    "does not hold"
                } else {
                    "panics"
                },
                p.sary,
                p.wy_latch,
                p.wy,
                p.sprite.step,
                p.inputs.hclk,
                i.hclk,
                p.inputs.ly,
                i.ly,
                p.inputs.lcdc,
                p.inputs.mode1,
                i.mode1,
                p.inputs.ppu_reset,
                i.ppu_reset,
                i.cpu_wr_sync,
                i.addr,
            );
        }
    }
}
