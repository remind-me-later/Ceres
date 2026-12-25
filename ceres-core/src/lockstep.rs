//! Ceres's DMG and `NetChip` in lockstep on whole ROMs: what the CPU sees.
//!
//! Both run from the power-on, the netlist's with the five things
//! `power_on.rs` takes from ceres, through the boot ROM and the cartridge,
//! for a number of frames counted from the cartridge's entry (the netlist's
//! first read of 0100), as the reach probe counts them.
//! Every M-cycle in which the CPU reads or writes is compared, in order (but
//! a ceres access in the M-cycle of the one before, which must be that one:
//! HALT's read of the next opcode, whose time ceres drops): its
//! direction, its address, its byte, and its time, which must keep the gap
//! the first access has (the netlist's as its testbench traces them,
//! `Run::step`; ceres's through a bus that records them, `Logged`, timed by
//! the `debug` feature's clock).
//! The first M-cycle where the two part is reported, with the accesses before
//! it on each side. That is the top theorem's claim, measured: on a ROM that
//! meets no known difference the two machines agree on what the CPU sees.
//!
//! Beside them, each line's end of mode 3, which the CPU sees only where a
//! read falls on the dot: ceres's `Mode3End` (its PPU trace, half dots its
//! display has run) paired in order with the netlist's mode 0 rising (its
//! edges, half dots too), a half dot after (`mapping-mode3-end`); the pairs
//! must keep the gap the first has, which line 1 fixes again each time the
//! LCD comes on (ceres's clock stops with it). The lines whose end is apart
//! are counted, with the offsets they were apart by, and the first placed,
//! and the run goes on. A sprite at X 167
//! ends mode 3 early on both sides, before its fetch holds it again (ceres
//! ends it for the interrupt, the netlist's mode 0 pulses,
//! `sprite-at-167-mode-0-pulse`): a line's first end is compared there, and
//! counted apart, as its last. Each pair's lines must be the same: a line
//! that is not is a slip, counted and placed apart from the gaps (a pairing
//! that slipped once makes every pair after it apart).
//!
//! ```sh
//! LOCKSTEP_ROMS=list.txt LOCKSTEP_OUT=out.tsv [LOCKSTEP_FRAMES=300] \
//!   [LOCKSTEP_JOBS=8] cargo test --release -p ceres-core --features verify,debug \
//!   lockstep -- --ignored
//! ```
//!
//! `list.txt` holds a ROM's path a line (from the repository's root, or
//! absolute); `out.tsv` gets a row per ROM as it ends: its path, `agree`,
//! `parted`, `stopped` or `error`, the M-cycles run after the boot ROM (`-`
//! if it never left it), the ends of mode 3 paired and apart, and where they
//! parted (each access with its M-cycle on the netlist's clock, ceres's moved
//! by the gap the first access fixed) or what went wrong. A path that is not
//! a `.gb` or `.gbc` file, a ROM that cannot be read or loaded, and a run
//! that panics are `error` rows; the others run on. A ROM already in
//! `out.tsv` is skipped, so a run stopped part way goes on where it was:
//! remove the file to start over.
//!
//! With `LOCKSTEP_TRACE=dir`, each ROM also writes `dir/<path, its slashes
//! as underscores>.txt`: every line whose ends are apart, early or slipped,
//! with both sides' times, and the parting's report, for looking into a row
//! without editing the run.
//!
//! `verify/lockstep/calibrate.sh` runs the ROMs of
//! `verify/lockstep/calibration.tsv`, on which the two machines are known to
//! agree in spite of what a comparer can trip on (HALT's dropped read, the
//! sprite at X 167, line 0 after the LCD comes on, an object fetch cut
//! short), and checks each row against what the list expects: run it after
//! changing this file.
//!
//! # What it costs
//!
//! Measured on the i5-1240P (4 performance cores with 2 threads each, 8
//! efficiency cores: 16 threads), 2026-12-17:
//!
//! - The netlist sets the pace, about 0.52 s a frame on one thread alone;
//!   ceres's share is small.
//! - Every ROM runs the boot ROM first, about 334 frames (5.86 million
//!   M-cycles) before the cartridge's entry: some 175 s alone, more than
//!   300 frames of the cartridge (about 160 s).
//! - So a ROM at 300 frames is about 330 s on one thread alone. With 16 at a
//!   time each is two to four times slower (the efficiency cores, and two
//!   threads sharing a core), so 16 jobs do about 4 to 8 times one thread's
//!   work, not 16.
//! - 65 ROMs at 300 frames, 16 jobs: 86 minutes (5,185 s), each ROM some 20
//!   to 30 minutes, so 16 jobs did about 4 times one thread's work. The
//!   probe's ~940 free ROMs would take about 15 times as long, some 21 hours:
//!   run it in parts, resuming.
//! - Memory is small (the two machines, some megabytes a job).
//!
//! It needs the `debug` feature for ceres's clock: `checks.sh` (verify/checks/)
//! lints it with `cargo clippy -p ceres-core --features verify,debug --all-targets`,
//! counting only its own findings (the other tests' there are older).

#[cfg(test)]
mod tests {
    use crate::{
        AudioCallback, Gb, GbBuilder, Model, PpuEventKind, Sample,
        sm83::{Bus, Sm83},
    };
    use ceres_netlist::run::Run;
    use core::{fmt::Write as _, iter, mem};
    use std::{
        boxed::Box,
        collections::{BTreeSet, VecDeque},
        env, format, fs,
        io::Write as _,
        panic::{self, AssertUnwindSafe},
        path::{Path, PathBuf},
        string::String,
        sync::{Arc, Mutex},
        thread,
        vec::Vec,
    };

    struct Silent;

    impl AudioCallback for Silent {
        fn audio_sample(&self, _l: Sample, _r: Sample) {}
    }

    /// The M-cycles of a frame.
    const FRAME_MCYCLES: u64 = 17_556;
    /// The most frames the boot ROM may take before the cartridge's entry.
    const BOOT_FRAMES: u64 = 600;
    /// The accesses kept before a parting, for the report.
    const CONTEXT: usize = 6;

    /// A CPU access: written or read, the address, the byte, and when, in
    /// the 8 MHz units of ceres's `clock_units` (8 an M-cycle) from the side's
    /// own origin.
    #[derive(Clone, Copy)]
    struct Access {
        write: bool,
        addr: u16,
        value: u8,
        at: u64,
    }

    impl Access {
        /// The same access, but for when.
        const fn same(self, other: Self) -> bool {
            self.write == other.write && self.addr == other.addr && self.value == other.value
        }

        fn show(self) -> String {
            format!(
                "{} {:04X} {:02X}",
                if self.write { "W" } else { "R" },
                self.addr,
                self.value
            )
        }

        /// The access and its M-cycle on the netlist's clock: `gap` is how
        /// far that clock is past this side's (0 for the netlist's own).
        fn show_at(self, gap: i128) -> String {
            format!("{} @{}", self.show(), (i128::from(self.at) + gap) / 8)
        }
    }

    /// Ceres's machine as the CPU's bus, recording each read and write, and
    /// when: its M-cycle starts after the M-cycles before it, the time run
    /// (`clock_units`) and the time still deferred (a write lands after it).
    struct Logged<'a> {
        gb: &'a mut Gb<Silent>,
        log: Vec<Access>,
    }

    impl Logged<'_> {
        /// The time, with what is deferred: the DMG's 2 units a T-cycle.
        fn now(&self) -> u64 {
            self.gb.clock_units + 2 * u64::try_from(self.gb.time_deferred).unwrap_or_default()
        }
    }

    impl Bus for Logged<'_> {
        fn tick(&mut self) {
            self.gb.tick();
        }
        fn read(&mut self, addr: u16) -> u8 {
            let at = self.now();
            let value = self.gb.read(addr);
            self.log.push(Access {
                write: false,
                addr,
                value,
                at,
            });
            value
        }
        fn write(&mut self, addr: u16, val: u8) {
            let at = self.now();
            self.gb.write(addr, val);
            self.log.push(Access {
                write: true,
                addr,
                value: val,
                at,
            });
        }
        fn peek(&self, addr: u16) -> u8 {
            self.gb.peek(addr)
        }
        fn flush(&mut self) {
            self.gb.flush();
        }
        fn defer(&mut self, t_cycles: i32) {
            self.gb.defer(t_cycles);
        }
        fn drop_deferred(&mut self) {
            self.gb.drop_deferred();
        }
        fn advance(&mut self, t_cycles: i32) {
            self.gb.advance(t_cycles);
        }
        fn is_cgb_hardware(&self) -> bool {
            self.gb.is_cgb_hardware()
        }
        fn interrupts_pending(&self) -> bool {
            self.gb.interrupts_pending()
        }
        fn read_if(&self) -> u8 {
            self.gb.read_if()
        }
        fn read_ie(&self) -> u8 {
            self.gb.read_ie()
        }
        fn ack_interrupt(&mut self, bit: u8) {
            self.gb.ack_interrupt(bit);
        }
        fn clear_ie(&mut self) {
            self.gb.clear_ie();
        }
        fn tick_oam_bug(&mut self, addr: u16) {
            self.gb.tick_oam_bug(addr);
        }
        fn trigger_oam_bug(&mut self, addr: u16) {
            self.gb.trigger_oam_bug(addr);
        }
        fn dma_run(&mut self, wake: bool) {
            self.gb.dma_run(wake);
        }
        fn dma_finish_before_halt(&mut self) {
            self.gb.dma_finish_before_halt();
        }
        fn tick_hdma(&mut self) {
            self.gb.tick_hdma();
        }
        fn hdma_request_pending(&self) -> bool {
            self.gb.hdma_request_pending()
        }
        fn note_halt_prefetch(&mut self) {
            self.gb.note_halt_prefetch();
        }
        fn set_halted(&mut self, halted: bool) {
            self.gb.set_halted(halted);
        }
        fn is_stopped(&self) -> bool {
            self.gb.is_stopped()
        }
        fn enter_stop(&mut self, ime: bool) {
            self.gb.enter_stop(ime);
        }
        fn wake_from_stop(&mut self) {
            self.gb.wake_from_stop();
        }
        fn leave_stop(&mut self) {
            self.gb.leave_stop();
        }
        fn speed_switch_requested(&self) -> bool {
            self.gb.speed_switch_requested()
        }
        fn begin_speed_switch(&mut self, interrupt_pending: bool) {
            self.gb.begin_speed_switch(interrupt_pending);
        }
        fn clear_speed_switch_halt(&mut self) {
            self.gb.clear_speed_switch_halt();
        }
        fn take_unhalt(&mut self) -> bool {
            self.gb.take_unhalt()
        }
    }

    /// A line's ends of mode 3 on one side: the first, which a sprite at
    /// X 167 brings early (ceres ends mode 3 for the interrupt, and the
    /// netlist's mode 0 pulses: `sprite-at-167-mode-0-pulse`), and the last,
    /// where mode 0 stays (ceres's `HBlankStart`); the same on other lines.
    #[derive(Clone, Copy)]
    struct LineEnds {
        line: u8,
        h: i32,
        first: u64,
        last: u64,
        /// On the netlist: the first line since its LCD came on.
        after_on: bool,
    }

    impl LineEnds {
        const fn early(&self) -> bool {
            self.first != self.last
        }
    }

    /// Adds an end at `at` on `line` to the line's ends in `open`, or, on
    /// another line (or half a line on), closes those into `done` and
    /// opens the line's.
    fn add_end(
        open: &mut Option<LineEnds>,
        done: &mut VecDeque<LineEnds>,
        line: u8,
        h: i32,
        at: u64,
        after_on: bool,
    ) {
        match *open {
            Some(ref mut ends) if ends.line == line && at - ends.first < 456 => ends.last = at,
            _ => {
                let ends = LineEnds {
                    line,
                    h,
                    first: at,
                    last: at,
                    after_on,
                };
                if let Some(closed) = open.replace(ends) {
                    done.push_back(closed);
                }
            }
        }
    }

    /// The ends of mode 3 on each side, a line's at a time, paired as they
    /// come.
    #[derive(Default)]
    struct Ends {
        ceres: VecDeque<LineEnds>,
        ceres_open: Option<LineEnds>,
        net: VecDeque<LineEnds>,
        net_open: Option<LineEnds>,
        mode0: bool,
        lcd_on: bool,
        turned_on: bool,
        gap: Option<i128>,
        paired: u64,
        apart: u64,
        /// How far apart, in half dots past the gap.
        apart_by: BTreeSet<i128>,
        first: Option<String>,
        /// Lines with an early end on either side.
        early: u64,
        early_apart: u64,
        /// How the early ends were apart: the half dots past the gap, or
        /// which side alone had one.
        early_by: BTreeSet<String>,
        early_first: Option<String>,
        /// Pairs whose lines differ.
        slipped: u64,
        slip_first: Option<String>,
        /// The lines worth a look, for `LOCKSTEP_TRACE`.
        trace: Option<Vec<String>>,
    }

    impl Ends {
        /// Ceres's ends since the last call (its trace's other events
        /// dropped).
        fn take_ceres(&mut self, gb: &mut Gb<Silent>) {
            for e in gb.ppu.take_trace() {
                if matches!(e.kind, PpuEventKind::Mode3End) {
                    add_end(
                        &mut self.ceres_open,
                        &mut self.ceres,
                        e.timing_line,
                        e.timing_h,
                        e.unit,
                        false,
                    );
                }
            }
            self.pair();
        }

        /// The netlist's edge just run: mode 0 rising, with the LCD on and
        /// on a visible line (it rises too as the LCD goes off, and is high
        /// as it comes on), or pulsing within the edge (the flag also marks
        /// mode 0's fall, which it held before).
        fn net_edge(&mut self, run: &Run) {
            let mode0 = run.chip.render.mode0();
            let pulse = run.chip.render.mode0_pulse && !self.mode0;
            let lcd_on = run.chip.control.lcdc & 0x80 != 0;
            self.turned_on |= lcd_on && !self.lcd_on;
            let ly = run.chip.lcd.ly;
            if (pulse || mode0 && !self.mode0) && lcd_on && ly < 144 {
                let after_on = self.turned_on;
                add_end(&mut self.net_open, &mut self.net, ly, 0, run.edge, after_on);
                self.turned_on = false;
            }
            self.mode0 = mode0;
            self.lcd_on = lcd_on;
        }

        fn pair(&mut self) {
            while let (Some(&c), Some(&n)) = (self.ceres.front(), self.net.front()) {
                self.ceres.pop_front();
                self.net.pop_front();
                // Ceres's clock stops with its LCD and the netlist's does
                // not: the line after line 0 fixes the gap again, and line 0
                // after the LCD comes on is left out (`mapping-mode3-end`
                // measures ceres two half dots ahead there).
                if n.after_on {
                    self.gap = None;
                    continue;
                }
                self.paired += 1;
                let gap = i128::from(n.last) - i128::from(c.last);
                let fixed = *self.gap.get_or_insert(gap);
                let slip = c.line != n.line;
                let early_gap = i128::from(n.first) - i128::from(c.first);
                if let Some(trace) = self.trace.as_mut()
                    && (slip || gap != fixed || c.early() || n.early())
                {
                    trace.push(format!(
                        "ends: ceres line {} h {} first {} last {}; netlist line {} first {} \
                         last {}; last {:+}, first {:+} half dots past the gap",
                        c.line,
                        c.h,
                        c.first,
                        c.last,
                        n.line,
                        n.first,
                        n.last,
                        gap - fixed,
                        early_gap - fixed
                    ));
                }
                if slip {
                    self.slipped += 1;
                    self.slip_first.get_or_insert_with(|| {
                        format!(
                            "ceres's line {} h {}, the netlist's {}",
                            c.line, c.h, n.line
                        )
                    });
                }
                if gap != fixed {
                    self.apart += 1;
                    self.apart_by.insert(gap - fixed);
                    self.first.get_or_insert_with(|| {
                        format!(
                            "line {} h {}: the netlist's {} half dots late",
                            c.line,
                            c.h,
                            gap - fixed
                        )
                    });
                }
                if c.early() || n.early() {
                    self.early += 1;
                    if !(c.early() && n.early()) || early_gap != fixed {
                        self.early_apart += 1;
                        self.early_by.insert(if c.early() && n.early() {
                            format!("{:+}", early_gap - fixed)
                        } else if c.early() {
                            String::from("ceres-only")
                        } else {
                            String::from("netlist-only")
                        });
                        self.early_first.get_or_insert_with(|| {
                            let late = if c.early() && n.early() {
                                format!("the netlist's {} half dots late", early_gap - fixed)
                            } else if c.early() {
                                String::from("ceres's alone")
                            } else {
                                String::from("the netlist's alone")
                            };
                            format!("line {} h {}: {late}", c.line, c.h)
                        });
                    }
                }
            }
        }

        /// The column: lines paired, apart, and the first apart; then the
        /// lines with an early end, and the slips, if any.
        fn show(&self) -> String {
            let at = |first: &Option<String>| {
                first
                    .as_ref()
                    .map_or_else(String::new, |f| format!(", first at {f}"))
            };
            // The first four offsets, and "..." for more (a pairing
            // that slipped is apart by a line more each line).
            let by = |set: Vec<String>| {
                if set.is_empty() {
                    String::new()
                } else {
                    let more = if set.len() > 4 { ",..." } else { "" };
                    format!(" by {}{more}", set[..set.len().min(4)].join(","))
                }
            };
            let apart_by = by(self.apart_by.iter().map(|d| format!("{d:+}")).collect());
            let early_by = by(self.early_by.iter().cloned().collect());
            let early = if self.early == 0 {
                String::new()
            } else {
                format!(
                    "; {} early, {} apart{early_by}{}",
                    self.early,
                    self.early_apart,
                    at(&self.early_first)
                )
            };
            let slipped = if self.slipped == 0 {
                String::new()
            } else {
                format!("; {} slipped{}", self.slipped, at(&self.slip_first))
            };
            format!(
                "{} ends, {} apart{apart_by}{}{early}{slipped}",
                self.paired,
                self.apart,
                at(&self.first)
            )
        }
    }

    /// How a ROM's run ended.
    enum Ended {
        /// Every access alike for the M-cycles given.
        Agree,
        /// The two parted: at which access, both sides' accesses there and
        /// before.
        Parted(String),
        /// Ceres stopped (STOP), which the proofs leave out.
        Stopped,
        /// The ROM could not be run.
        Error(String),
    }

    /// Runs `rom` on both machines for `mcycles` of the netlist's M-cycles
    /// after the boot ROM (and the boot ROM's own, at most `boot_mcycles`):
    /// how it ended, and the M-cycles after the boot ROM; the ends of mode 3
    /// in `m3`.
    #[expect(clippy::expect_used, reason = "a test")]
    fn lockstep(
        rom: &[u8],
        mcycles: u64,
        boot_mcycles: u64,
        m3: &mut Ends,
    ) -> (Ended, Option<u64>) {
        let mut gb: Gb<Silent> = match GbBuilder::new(48000, Silent)
            .with_model(Model::DmgB)
            .with_rom(rom.into())
        {
            Ok(builder) => builder.build(),
            Err(e) => {
                return (
                    Ended::Error(format!("not a cartridge ceres takes: {e:?}")),
                    None,
                );
            }
        };
        let boot = (0..0x100)
            .map(|addr| gb.bootrom.read(addr).expect("the boot ROM is mapped"))
            .collect();
        // The netlist's start as power_on.rs has it.
        let mut run = Run::with_vram(rom.to_vec(), boot, Box::new([0; 0x2000]));
        run.chip.render.oam.ram_even = [0; 80];
        run.chip.render.oam.ram_odd = [0; 80];
        run.chip.timer.enable_race_counts = false;
        run.chip.dma.source = 0xFF;
        run.chip.bus.serial.half = Some(false);
        gb.ppu.set_trace(true, &gb.ints);

        let mut seen = Seen::default();
        let mut gap0: Option<i128> = None;
        // Ceres's last access: HALT reads the next opcode and drops the
        // read's time, and the fetch that follows is in the same M-cycle
        // (as `sm83::cosim`'s bus records it).
        let mut last: Option<Access> = None;
        let mut entry: Option<u64> = None;
        let after = |chip: &Run, at: Option<u64>| at.map(|e| chip.mcycle.unwrap_or(0) - e);
        let ends = |m: u64, at: Option<u64>| at.map_or(m >= boot_mcycles, |e| m - e >= mcycles);
        loop {
            if gb.is_stopped() {
                return (Ended::Stopped, after(&run, entry));
            }
            let mut cpu: Sm83 = mem::take(&mut gb.cpu);
            let mut bus = Logged {
                gb: &mut gb,
                log: Vec::new(),
            };
            cpu.step(&mut bus);
            let log = bus.log;
            gb.cpu = cpu;
            let deferred = mem::take(&mut gb.time_deferred);
            gb.advance_t_cycles(deferred);
            m3.take_ceres(&mut gb);

            for ceres in log {
                if let Some(before) = last.filter(|b| b.at == ceres.at) {
                    if !before.same(ceres) {
                        let at = format!(
                            "ceres {} in the M-cycle of its {} ({})",
                            ceres.show(),
                            before.show(),
                            where_ppus(&gb, &run)
                        );
                        return seen.parted(&run, gap0.unwrap_or(0), &at, entry);
                    }
                    continue;
                }
                last = Some(ceres);
                let net = match next_net(&mut run, m3, &mut entry, &ends, None) {
                    Net::Access(net) => net,
                    Net::End | Net::Caught => return (Ended::Agree, after(&run, entry)),
                };
                // How far the netlist's clock is past ceres's, which the
                // first access fixes.
                let gap = i128::from(net.at) - i128::from(ceres.at);
                let first_gap = *gap0.get_or_insert(gap);
                if !ceres.same(net) || gap != first_gap {
                    let at = format!(
                        "ceres {}, netlist {}, ceres {} T-cycles late ({})",
                        ceres.show_at(first_gap),
                        net.show_at(0),
                        (first_gap - gap) / 2,
                        where_ppus(&gb, &run)
                    );
                    return seen.parted(&run, first_gap, &at, entry);
                }
                seen.push(ceres, net);
            }
            // Ceres's time has run on to its next access, with none between
            // (HALT, a long instruction): the netlist must make none in that
            // time either, to an M-cycle before it.
            if let Some(gap) = gap0 {
                let now = i128::from(gb.clock_units) + gap - 8;
                let until = u64::try_from(now.max(0)).unwrap_or_default();
                match next_net(&mut run, m3, &mut entry, &ends, Some(until)) {
                    Net::Caught => {}
                    Net::End => return (Ended::Agree, after(&run, entry)),
                    Net::Access(net) => {
                        let at = format!(
                            "netlist {}, ceres none ({})",
                            net.show_at(0),
                            where_ppus(&gb, &run)
                        );
                        return seen.parted(&run, gap, &at, entry);
                    }
                }
            }
        }
    }

    /// Where the two PPUs are: ceres's line and half dot on its timing
    /// unit's clock, the netlist's LY and LX, and whether each LCD is on.
    fn where_ppus(gb: &Gb<Silent>, run: &Run) -> String {
        let c = gb.ppu.debug_state();
        format!(
            "ceres's PPU: LCD {}, line {} h {}; the netlist's: LCD {}, LY {} LX {}",
            if c.lcd_on { "on" } else { "off" },
            c.line,
            c.half_dot,
            if run.chip.control.lcdc & 0x80 != 0 {
                "on"
            } else {
                "off"
            },
            run.chip.lcd.ly,
            run.chip.lcd.lx
        )
    }

    /// What the netlist did next.
    enum Net {
        /// An access.
        Access(Access),
        /// The run's time is up.
        End,
        /// Its clock reached the time asked, with no access.
        Caught,
    }

    /// Steps the netlist to its next access, or to the run's end (`ends`, of
    /// the M-cycle and the cartridge's entry, which it notes), or, given
    /// `until`, to that time (8 an M-cycle); its mode 0's rises to `m3`.
    fn next_net(
        run: &mut Run,
        m3: &mut Ends,
        entry: &mut Option<u64>,
        ends: &impl Fn(u64, Option<u64>) -> bool,
        until: Option<u64>,
    ) -> Net {
        loop {
            if until.is_some_and(|u| 8 * run.mcycle.unwrap_or(0) >= u) {
                return Net::Caught;
            }
            let access = run.step();
            m3.net_edge(run);
            if let Some(a) = access {
                return Net::Access(Access {
                    write: a.write,
                    addr: a.addr,
                    value: a.value,
                    at: 8 * a.mcycle,
                });
            }
            let now = run.mcycle.unwrap_or(0);
            if run.booted && entry.is_none() {
                *entry = Some(now);
            }
            if ends(now, *entry) {
                return Net::End;
            }
        }
    }

    /// The accesses alike so far: the last few of each side, and how many.
    #[derive(Default)]
    struct Seen {
        count: u64,
        ceres: VecDeque<Access>,
        net: VecDeque<Access>,
    }

    impl Seen {
        fn push(&mut self, ceres: Access, net: Access) {
            self.count += 1;
            for (seen, a) in [(&mut self.ceres, ceres), (&mut self.net, net)] {
                seen.push_back(a);
                if seen.len() > CONTEXT {
                    seen.pop_front();
                }
            }
        }

        /// The run's end where the two parted: `report`, and the M-cycles
        /// after the cartridge's entry (`entry`).
        fn parted(
            &self,
            run: &Run,
            gap: i128,
            at: &str,
            entry: Option<u64>,
        ) -> (Ended, Option<u64>) {
            let after = entry.map(|e| run.mcycle.unwrap_or(0) - e);
            (Ended::Parted(self.report(run, gap, at)), after)
        }

        /// Where the two parted (`at`), with the accesses before, each at
        /// its M-cycle on the netlist's clock (ceres's moved by `gap`).
        fn report(&self, run: &Run, gap: i128, at: &str) -> String {
            let mut report = format!(
                "after access {}, M-cycle {}: {at}; before, ceres",
                self.count,
                run.mcycle.unwrap_or(0)
            );
            for a in &self.ceres {
                _ = write!(report, " {}", a.show_at(gap));
            }
            report.push_str("; netlist");
            for a in &self.net {
                _ = write!(report, " {}", a.show_at(0));
            }
            report
        }
    }

    /// The repository's root.
    fn root() -> PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR"))
            .parent()
            .map_or_else(PathBuf::new, Path::to_path_buf)
    }

    /// Runs the ROM at `name` (from the repository's root, or absolute) for
    /// `frames` after the boot ROM: an `Error` for a path that is not a ROM,
    /// a ROM that cannot be read, and a run that panics.
    fn run_one(name: &str, frames: u64, m3: &mut Ends) -> (Ended, Option<u64>) {
        let path = root().join(name);
        let is_rom = path
            .extension()
            .and_then(|e| e.to_str())
            .is_some_and(|e| e.eq_ignore_ascii_case("gb") || e.eq_ignore_ascii_case("gbc"));
        if !is_rom {
            return (Ended::Error(String::from("not a .gb or .gbc file")), None);
        }
        let rom = match fs::read(&path) {
            Ok(rom) => rom,
            Err(e) => return (Ended::Error(format!("cannot read it: {e}")), None),
        };
        panic::catch_unwind(AssertUnwindSafe(|| {
            lockstep(
                &rom,
                frames * FRAME_MCYCLES,
                BOOT_FRAMES * FRAME_MCYCLES,
                m3,
            )
        }))
        .unwrap_or_else(|p| {
            let why = p
                .downcast_ref::<&str>()
                .map(|s| String::from(*s))
                .or_else(|| p.downcast_ref::<String>().cloned())
                .unwrap_or_default();
            (Ended::Error(format!("panicked: {why}")), None)
        })
    }

    #[test]
    #[ignore = "long: runs the netlist; LOCKSTEP_ROMS names the ROMs"]
    #[expect(clippy::expect_used, reason = "a test")]
    fn lockstep_roms() {
        let list = env::var("LOCKSTEP_ROMS").expect("LOCKSTEP_ROMS: a file of ROM paths");
        let out = env::var("LOCKSTEP_OUT").expect("LOCKSTEP_OUT: the report's file");
        let frames: u64 = env::var("LOCKSTEP_FRAMES")
            .ok()
            .and_then(|f| f.parse().ok())
            .unwrap_or(300);
        let trace_dir = env::var("LOCKSTEP_TRACE").ok().map(PathBuf::from);
        if let Some(dir) = trace_dir.as_ref() {
            fs::create_dir_all(dir).expect("LOCKSTEP_TRACE: a directory");
        }
        let jobs: usize = env::var("LOCKSTEP_JOBS")
            .ok()
            .and_then(|j| j.parse().ok())
            .or_else(|| thread::available_parallelism().ok().map(usize::from))
            .unwrap_or(1);
        // The ROMs a run before already did, and the file to go on.
        let done: Vec<String> = fs::read_to_string(&out)
            .unwrap_or_default()
            .lines()
            .filter_map(|l| l.split('\t').next().map(String::from))
            .collect();
        let paths: Vec<String> = fs::read_to_string(&list)
            .expect("the list")
            .lines()
            .map(str::trim)
            .filter(|l| !l.is_empty() && !l.starts_with('#'))
            .map(String::from)
            .filter(|p| !done.contains(p))
            .collect();
        let file = fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(&out)
            .expect("the report");
        let todo = Arc::new(Mutex::new(paths));
        let report = Arc::new(Mutex::new(file));
        let workers: Vec<_> = iter::repeat_with(|| {
            let (todo, report) = (Arc::clone(&todo), Arc::clone(&report));
            let trace_dir = trace_dir.clone();
            thread::spawn(move || {
                loop {
                    let Some(name) = todo.lock().expect("the list").pop() else {
                        break;
                    };
                    let mut m3 = Ends {
                        trace: trace_dir.as_ref().map(|_| Vec::new()),
                        ..Ends::default()
                    };
                    let (ended, mcycles) = run_one(&name, frames, &mut m3);
                    let (word, at) = match ended {
                        Ended::Agree => ("agree", String::new()),
                        Ended::Stopped => ("stopped", String::new()),
                        Ended::Parted(at) => ("parted", at),
                        Ended::Error(why) => ("error", why),
                    };
                    if let (Some(dir), Some(trace)) = (trace_dir.as_ref(), m3.trace.as_mut()) {
                        trace.push(format!("{word}: {at}"));
                        let mut text = trace.join("\n");
                        text.push('\n');
                        let to = dir.join(format!("{}.txt", name.replace('/', "_")));
                        fs::write(to, text).expect("LOCKSTEP_TRACE");
                    }
                    let row = format!(
                        "{name}\t{word}\t{}\t{}\t{at}\n",
                        mcycles.map_or_else(|| String::from("-"), |m| format!("{m}")),
                        m3.show()
                    );
                    report
                        .lock()
                        .expect("the report")
                        .write_all(row.as_bytes())
                        .expect("the report");
                }
            })
        })
        .take(jobs)
        .collect();
        for w in workers {
            w.join().expect("a worker");
        }
    }
}
