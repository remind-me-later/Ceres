//! Ceres's DMG and `NetChip` in lockstep on whole ROMs: what the CPU sees.
//!
//! Both run from the power-on, the netlist's with the five things
//! `power_on.rs` takes from ceres, through the boot ROM and the cartridge,
//! for a number of frames counted from the cartridge's entry (the netlist's
//! first read of 0100), as the reach probe counts them.
//! Every M-cycle in which the CPU reads or writes is compared, in order: its
//! direction, its address, its byte, and its time, which must keep the gap
//! the first access has (the netlist's as its testbench traces them,
//! `Run::step`; ceres's through a bus that records them, `Logged`, timed by
//! the `debug` feature's clock).
//! The first M-cycle where the two part is reported, with the accesses before
//! it on each side. That is the top theorem's claim, measured: on a ROM that
//! meets no known difference the two machines agree on what the CPU sees.
//!
//! ```sh
//! LOCKSTEP_ROMS=list.txt LOCKSTEP_OUT=out.tsv [LOCKSTEP_FRAMES=300] \
//!   [LOCKSTEP_JOBS=8] cargo test --release -p ceres-core --features verify,debug \
//!   lockstep -- --ignored
//! ```
//!
//! `list.txt` holds a ROM's path a line (from the repository's root, or
//! absolute); `out.tsv` gets a row per ROM as it ends: its path, `agree`,
//! `parted` or `stopped`, the M-cycles run after the boot ROM (`-` if it
//! never left it), and where they parted. A ROM already in `out.tsv` is
//! skipped, so a run stopped part way goes on where it was: remove the file
//! to start over.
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
//! It needs the `debug` feature for ceres's clock, which `verify/changed.sh`
//! does not build: lint it with `cargo clippy -p ceres-core --features
//! verify,debug --all-targets` (the other tests' findings there are older).

#[cfg(test)]
mod tests {
    use crate::{
        AudioCallback, Gb, GbBuilder, Model, Sample,
        sm83::{Bus, Sm83},
    };
    use ceres_netlist::run::Run;
    use core::{fmt::Write as _, iter, mem};
    use std::{
        boxed::Box,
        collections::VecDeque,
        env, format, fs,
        io::Write as _,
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

    /// How a ROM's run ended.
    enum Ended {
        /// Every access alike for the M-cycles given.
        Agree,
        /// The two parted: at which access, both sides' accesses there and
        /// before.
        Parted(String),
        /// Ceres stopped (STOP), which the proofs leave out.
        Stopped,
    }

    /// Runs `rom` on both machines for `mcycles` of the netlist's M-cycles
    /// after the boot ROM (and the boot ROM's own, at most `boot_mcycles`):
    /// how it ended, and the M-cycles after the boot ROM.
    #[expect(clippy::expect_used, reason = "a test")]
    fn lockstep(rom: &[u8], mcycles: u64, boot_mcycles: u64) -> (Ended, Option<u64>) {
        let mut gb: Gb<Silent> = GbBuilder::new(48000, Silent)
            .with_model(Model::DmgB)
            .with_rom(rom.into())
            .expect("a cartridge")
            .build();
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

        let mut seen = Seen::default();
        let mut gap0: Option<i128> = None;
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

            for ceres in log {
                let net = match next_net(&mut run, &mut entry, &ends, None) {
                    Net::Access(net) => net,
                    Net::End | Net::Caught => return (Ended::Agree, after(&run, entry)),
                };
                // How far the netlist's clock is past ceres's, which the
                // first access fixes.
                let gap = i128::from(net.at) - i128::from(ceres.at);
                let first_gap = *gap0.get_or_insert(gap);
                if !ceres.same(net) || gap != first_gap {
                    let at = format!(
                        "ceres {}, netlist {}, ceres {} T-cycles late",
                        ceres.show(),
                        net.show(),
                        (first_gap - gap) / 2
                    );
                    return (Ended::Parted(seen.report(&run, &at)), after(&run, entry));
                }
                seen.push(ceres, net);
            }
            // Ceres's time has run on to its next access, with none between
            // (HALT, a long instruction): the netlist must make none in that
            // time either, to an M-cycle before it.
            if let Some(gap) = gap0 {
                let now = i128::from(gb.clock_units) + gap - 8;
                let until = u64::try_from(now.max(0)).unwrap_or_default();
                match next_net(&mut run, &mut entry, &ends, Some(until)) {
                    Net::Caught => {}
                    Net::End => return (Ended::Agree, after(&run, entry)),
                    Net::Access(net) => {
                        let at = format!("netlist {}, ceres none", net.show());
                        return (Ended::Parted(seen.report(&run, &at)), after(&run, entry));
                    }
                }
            }
        }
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
    /// `until`, to that time (8 an M-cycle).
    fn next_net(
        run: &mut Run,
        entry: &mut Option<u64>,
        ends: &impl Fn(u64, Option<u64>) -> bool,
        until: Option<u64>,
    ) -> Net {
        loop {
            if until.is_some_and(|u| 8 * run.mcycle.unwrap_or(0) >= u) {
                return Net::Caught;
            }
            if let Some(a) = run.step() {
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

        /// Where the two parted (`at`), with the accesses before.
        fn report(&self, run: &Run, at: &str) -> String {
            let mut report = format!(
                "after access {}, M-cycle {}: {at}; before, ceres",
                self.count,
                run.mcycle.unwrap_or(0)
            );
            for a in &self.ceres {
                _ = write!(report, " {}", a.show());
            }
            report.push_str("; netlist");
            for a in &self.net {
                _ = write!(report, " {}", a.show());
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
            thread::spawn(move || {
                loop {
                    let Some(name) = todo.lock().expect("the list").pop() else {
                        break;
                    };
                    let path = root().join(&name);
                    let rom = fs::read(&path).expect("the ROM");
                    let (ended, mcycles) =
                        lockstep(&rom, frames * FRAME_MCYCLES, BOOT_FRAMES * FRAME_MCYCLES);
                    let (word, at) = match ended {
                        Ended::Agree => ("agree", String::new()),
                        Ended::Stopped => ("stopped", String::new()),
                        Ended::Parted(at) => ("parted", at),
                    };
                    let row = format!(
                        "{name}\t{word}\t{}\t{at}\n",
                        mcycles.map_or_else(|| String::from("-"), |m| format!("{m}"))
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
