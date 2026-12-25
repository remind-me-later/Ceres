//! The state both machines start in. `NetChip` runs from the power-on and a
//! new ceres DMG from its own, both through the boot ROM's first
//! instructions, to where both have fetched the same opcode. There every
//! relation of the blocks the top theorem starts from holds
//! (`dmg_agrees_cpu_map` in `lean/Sketch/DmgTop.lean`), the APU's aside, and
//! what the line holds beside them (`LineHeld`): the CPU's, of the core as
//! the fetch's H ends, beside the blocks', as D ends after it. That is the
//! composition's instant, where an M-cycle's CPU and blocks meet. OAM's and
//! VRAM's bytes are compared whole.
//!
//! The netlist's start is the chip's power-on with six things as ceres has
//! them, where the model's are a choice of dmg-sim's or unknown:
//! `NetTimer`'s `enable_race_counts` clear, as on the DMG ceres follows
//! (fact `timer-enable-race`); FF46, OBP0 and OBP1 FF and OAM's bytes 00,
//! where dmg-sim's cells start at 0 (fact `power-on-state`); the serial
//! port's half clock 0, unknown until SC is written; and VRAM's bytes 00,
//! which the boot ROM clears.
//!
//! Two things stand apart between the machines and the claims, which the
//! test maps: the chip's core holds its ready latches set, the claims' clear
//! (`sm83-ready-latches-inert`), and ceres's idle DMA keeps a dead count of
//! T-cycles (`memory::dma::relation::machine_related`).

#[cfg(test)]
mod tests {
    use crate::{
        AudioCallback, Gb, GbBuilder, Model, Sample,
        interrupts::relation as interrupts,
        joypad::relation::related_joypad,
        memory::{
            dma_starts_related,
            relation::{CeresBus, related as bus_related},
        },
        ppu::Ppu,
        serial::relation::related_port,
        sm83::cosim::{begins_on_chip, fetch},
        timing::relation as timing,
    };
    use ceres_netlist::{Phase, chip::NetChip, render_edge::NetPipeline, run::Run};
    use core::mem;
    use std::{boxed::Box, vec::Vec};

    struct Silent;

    impl AudioCallback for Silent {
        fn audio_sample(&self, _l: Sample, _r: Sample) {}
    }

    /// What the line holds between M-cycles, the LCD off (`LineHeld.lcd_off` in
    /// `lean/Sketch/DmgHeld.lean`): the netlist's latches of SCX, WY and WX at
    /// ceres's registers, the bus on none of them, no line's WY matched, and WX
    /// where the LCD off takes it.
    fn registers_held(chip: &NetChip, ppu: &Ppu) -> bool {
        let pipe = NetPipeline::of(&chip.render);
        !pipe.inputs.hard_reset
            && !pipe.inputs.cpu_wr_sync
            && ![0xFF43, 0xFF4A, 0xFF4B].contains(&pipe.inputs.addr)
            && pipe.scx == ppu.read_scx()
            && pipe.wy == ppu.read_wy()
            && pipe.wx == ppu.read_wx()
            && !pipe.sary
            && !pipe.wy_latch
            && pipe.wx <= 165
    }

    /// Each relation, by name, where both machines have run `steps` of the
    /// boot ROM's instructions and fetched the next opcode.
    #[expect(clippy::expect_used, reason = "a test")]
    fn relations_after(steps: usize) -> Vec<(&'static str, bool)> {
        let mut gb: Gb<Silent> = GbBuilder::new(48000, Silent)
            .with_model(Model::DmgB)
            .build();
        let boot = (0..0x100)
            .map(|addr| gb.bootrom.read(addr).expect("the boot ROM is mapped"))
            .collect();

        // Ceres: its steps, then the next up to its fetch, and the fetch's
        // time.
        for _ in 0..steps {
            gb.run_cpu();
        }
        let mut cpu = mem::take(&mut gb.cpu);
        let (pc, op) = fetch(&mut cpu, &mut gb).expect("ceres fetches");
        gb.cpu = cpu;
        let deferred = mem::take(&mut gb.time_deferred);
        gb.advance_t_cycles(deferred);

        // The netlist, to the edge that starts the same fetch's H (the boot
        // ROM's first instructions run straight on), and on to D.
        let mut run = Run::with_vram(vec![0; 0x8000], boot, Box::new([0; 0x2000]));
        run.chip.render.oam.ram_even = [0; 80];
        run.chip.render.oam.ram_odd = [0; 80];
        run.chip.timer.enable_race_counts = false;
        run.chip.dma.source = 0xFF;
        run.chip.render.obp0 = 0xFF;
        run.chip.render.obp1 = 0xFF;
        run.chip.bus.serial.half = Some(false);
        let (before_h, access) = loop {
            let before = run.chip;
            if let Some(access) = run.step()
                && !access.write
                && access.addr == pc
            {
                break (before, access);
            }
        };
        let at_h = run.chip;
        for _ in 0..4 {
            run.step();
        }
        assert!(matches!(run.chip.clocks.phase(), Phase::D));
        let at_d = run.chip;
        let oam_alike = (0..160_u16).all(|i| {
            let ram = &at_d.render.oam;
            let word = usize::from(i / 2);
            let net = if i % 2 == 0 {
                ram.ram_even[word]
            } else {
                ram.ram_odd[word]
            };
            net == gb.ppu.oam_mut().read(0xFE00 + i)
        });
        let vram_alike = (0..0x2000_u16)
            .all(|i| run.memories.vram[usize::from(i)] == gb.vram.vram_at_bank(i, 0));

        let [unready, boundary, ready] = begins_on_chip(
            at_h.core,
            at_h.core_low_before,
            access.value,
            before_h.core.db,
            at_h.interrupts.flags,
            at_d.interrupts.flags,
            at_h.core_out.halt_n,
            &gb.cpu,
            op,
            gb.ints.read_ie(),
            gb.ints.read_if() & 0x1F,
        );
        let mut relations = vec![
            ("the opcode", op == access.value),
            ("the core's ready latches", unready),
            ("the CPU: boundary", boundary),
            ("the CPU: ready", ready),
            ("timer", timing::related(&at_d.timer, &gb.clock)),
            ("serial port", related_port(at_d.bus.serial, &gb.serial)),
            (
                "the serial port's divider bit",
                at_d.timer.serial_bit() == at_d.bus.serial.div5,
            ),
            ("joypad", related_joypad(at_d.bus.joy, &gb.joy)),
            ("IF", interrupts::related(at_d.interrupts, &gb.ints)),
            ("OAM DMA", dma_starts_related(at_d.dma, gb.dma)),
            (
                "line timing",
                gb.ppu.lcd_off_related(at_d.lcd, at_d.control),
            ),
            ("the line's registers", registers_held(&at_d, &gb.ppu)),
            ("OAM's bytes", oam_alike),
            ("VRAM's bytes", vram_alike),
            (
                "bus side",
                bus_related(&at_d.bus, &CeresBus::new(mem::take(&mut gb.hram), true)),
            ),
        ];
        relations.extend(gb.ppu.off_at_start(&at_d));
        relations
    }

    /// The boot ROM's first two instructions, `LD SP,FFFE` and `XOR A`,
    /// set SP, A and F, which the two machines power on with apart (the
    /// netlist's core FFFF and F0, ceres's 0); at the first's fetch the core
    /// is also still leaving its power-on halt, its ready latches turning.
    /// At the third's fetch every relation holds.
    const STEPS: usize = 2;

    #[test]
    fn the_two_machines_start_related() {
        let failed: Vec<_> = relations_after(STEPS)
            .into_iter()
            .filter(|&(_, holds)| !holds)
            .map(|(name, _)| name)
            .collect();
        assert!(failed.is_empty(), "not related: {failed:?}");
    }
}
