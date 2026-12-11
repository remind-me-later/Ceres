//! The state both machines start in. `NetChip` runs from the power-on to the
//! CPU's first access; each block's relation holds of it, as D ends in the
//! M-cycle before, and of a new ceres DMG, whose first T-cycle is that
//! M-cycle's E.
//!
//! The netlist's start differs from the chip's power-on in two ways:
//! `NetTimer`'s `enable_race_counts` is clear, as on the DMG ceres follows
//! (fact `timer-enable-race`), and FF46 holds FF, ceres's, where the
//! netlist's latch is 00.

#[cfg(test)]
mod tests {
    use crate::{
        AudioCallback, GbBuilder, Model, Sample,
        interrupts::relation as interrupts,
        memory::{
            dma_starts_related,
            relation::{CeresBus, related as bus_related},
        },
        timing::relation as timing,
    };
    use ceres_netlist::{Phase, run::Run};
    use core::mem;

    struct Silent;

    impl AudioCallback for Silent {
        fn audio_sample(&self, _l: Sample, _r: Sample) {}
    }

    #[test]
    fn the_two_machines_start_related() {
        let mut run = Run::new(vec![0; 0x8000], vec![0; 0x100]);
        let mut at_d = run.chip;
        while run.mcycle.is_none() {
            run.step();
            if matches!(run.chip.clocks.phase(), Phase::D) {
                at_d = run.chip;
            }
        }
        let mut gb = GbBuilder::new(48000, Silent)
            .with_model(Model::DmgB)
            .build();
        let mut timer = at_d.timer;
        timer.enable_race_counts = false;
        assert!(timing::related(&timer, &gb.clock), "timer");
        assert!(interrupts::related(at_d.interrupts, &gb.ints), "IF");
        let mut dma = at_d.dma;
        dma.source = 0xFF;
        assert!(dma_starts_related(dma, gb.dma), "OAM DMA");
        assert!(
            gb.ppu.lcd_off_related(at_d.lcd, at_d.control),
            "line timing"
        );
        assert!(gb.ppu.off_at_start(), "PPU");
        assert!(
            bus_related(&at_d.bus, &CeresBus::new(mem::take(&mut gb.hram), true),),
            "bus side"
        );
    }
}
