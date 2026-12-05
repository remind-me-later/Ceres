//! The proofs' line (`NetLine`, `lean/Ceres/Bisim/LineDot.lean`: the scan's
//! side, OAM's latches, the store and the pipeline, composed) replayed
//! against `NetChip` on the test ROMs' runs, edge by edge
//! (`transcription-net-line`).
//!
//! `NetLine` here is the Lean's, written out by hand: `lineDot`'s edges
//! (`net_edge` on the Y of `spriteOf`'s sprite, the pipeline's edge on the
//! scan's outputs and the inputs the scan does not drive, `store_edge`) and
//! `endLine`. It takes of the chip only what the Lean's takes as given: the
//! free inputs (`Free`) at each edge, OAM's X and Y at each dot's start (the
//! CPU's writes) and, as a scan starts, LCDC's object size. It starts from
//! the LCD's reset falling, at `h = 1`, and runs on by itself, line after
//! line and frame after frame. What the proofs leave out stops it, to start
//! again at a later line's `h = -7` from the chip's state: the OAM DMA
//! running, and the CPU's address on OAM or LCDC's object size changed while
//! the scan scans.
//!
//! `TEST_ROOT=<a checkout with external/> cargo test -p ceres-core
//! --release --features verify net_line_is_the_chips -- --ignored
//! --nocapture`, with the ROMs of `hdl/tests.txt`, or `ROMS=a.gb,b.gb`, each
//! run for `SECS` (0.3).

use {
    super::{
        Free, Line, NO_SPRITES, NetOamLatches, NetPipeline, NetSide, first_side_at, net_edge,
        reset_rest, scan_inputs, store_edge, x_of,
    },
    crate::{
        CgbMode, Model,
        interrupts::Interrupts,
        ppu::{Ppu, display::glue::lcd::off_at},
    },
    ceres_netlist::{
        oam::NetOamInputs,
        run::{HALF_PERIOD_PS, Run},
    },
    std::{
        collections::BTreeMap,
        env, fs,
        path::{Path, PathBuf},
        string::String,
        sync::{
            Mutex,
            atomic::{AtomicUsize, Ordering},
        },
        thread,
        vec::Vec,
    },
};

const THREADS: usize = 4;
/// The line's half dots' end, and its first.
const LINE_END: i32 = 905;
const LINE_START: i32 = -7;
/// The scan's edges, where OAM's latches are compared: its first read to its
/// last.
const SCAN_FIRST: i32 = -2;
const SCAN_LAST: i32 = 153;
/// Where LY steps on the chip (vclk), and where line 153's goes to 0.
const VCLK_H: i32 = 904;
const LY_ZERO_H: i32 = 4;
/// The line VBlank starts with, and the edges in a line.
const VBLANK_LY: u8 = 144;
const EDGES_PER_LINE: u64 = 912;

/// The Lean's `NetLine`.
struct NetLine {
    side: NetSide,
    h: i32,
    pipe: NetPipeline,
    odd: NetOamLatches,
    line: Line,
    oam_x: [u8; 40],
    oam_y: [u8; 40],
    /// The store's index lines: the sprite the fetch reads.
    index: u8,
    /// The CPU was on `FExx` with `rd` high after the edge before.
    cpu_on_oam: bool,
    /// The latches were last opened by the CPU's read (or its glitch), not
    /// the scan's or the fetch's.
    from_cpu: bool,
    /// The line ended so, and whether a DMA ran in its next lead-in.
    ended_from_cpu: bool,
}

/// The sprite fetch reads OAM, and holds the second latches
/// (`NetRender::fetch_read`, `fetch_hold`), as the pipeline's edge leaves
/// it.
const fn fetch_flags(p: &NetPipeline) -> (bool, bool) {
    let s = &p.sprite;
    let early = p.mode3 & (s.step & 6 == 0);
    (early & !s.tyfo, early & !((s.step & 1 == 0) & s.tyfo))
}

/// `spriteOf`: the sprite whose Y OAM gives the edge `h`.
fn sprite_of(h: i32) -> usize {
    if h + 6 < 0 {
        39
    } else {
        usize::try_from((h + 6) / 4).map_or(39, |k| k.min(39))
    }
}

impl NetLine {
    /// The line at `h`, its state the chip's.
    const fn of(run: &Run, h: i32) -> Self {
        let chip = &run.chip;
        let oam = &chip.render.oam;
        Self {
            side: NetSide {
                scan: chip.scan,
                latches: NetOamLatches {
                    first: oam.first_even,
                    second: oam.second_even,
                },
                scanned: chip.scan.index,
                slots: NO_SPRITES,
            },
            h,
            pipe: NetPipeline::of(&chip.render),
            odd: NetOamLatches {
                first: oam.first_odd,
                second: oam.second_odd,
            },
            line: Line {
                ly: chip.lcd.ly,
                tall: chip.control.tall(),
            },
            oam_x: [0; 40],
            oam_y: [0; 40],
            index: chip.render.store.index,
            cpu_on_oam: false,
            from_cpu: false,
            ended_from_cpu: false,
        }
    }

    /// OAM's X and Y, as the CPU's writes leave them.
    fn load_oam(&mut self, run: &Run) {
        let oam = &run.chip.render.oam;
        for k in 0..40 {
            self.oam_y[k] = oam.ram_even[2 * k];
            self.oam_x[k] = oam.ram_odd[2 * k];
        }
    }

    /// OAM's latches (the even, the odd) after an edge outside the scan,
    /// from `latches` before it. They open on the sprite fetch's read or
    /// the CPU's (on `FExx`, `rd` high, `clk_t4` low), or as the CPU's read
    /// ends while the DMA's source drives the data lines (the strobe's
    /// glitch as `clk_t4` falls); they are precharged unless the CPU is on
    /// `FExx` or the DMA runs between its clock's pulses, or the fetch holds
    /// them. The data lines carry the DMA's byte while it copies from the
    /// bus or VRAM, else OAM's word at the address the mux selects: the
    /// CPU's, the DMA's, or the fetched sprite's tile and attributes.
    fn settle_out(
        &mut self,
        latches: (NetOamLatches, NetOamLatches),
        c: &NetOamInputs,
        ram: &([u8; 80], [u8; 80]),
    ) -> (NetOamLatches, NetOamLatches) {
        let (read, hold) = fetch_flags(&self.pipe);
        let fexx = c.addr >> 8 == 0xFE;
        let cpu_read = fexx & c.rd & !c.clk_t4;
        let glitch =
            self.cpu_on_oam & !(fexx & c.rd) & c.dma_run & (c.dma_addr_ext | c.vram_to_oam);
        self.cpu_on_oam = fexx & c.rd;
        if cpu_read | glitch {
            self.from_cpu = true;
        } else if read {
            self.from_cpu = false;
        } else {
            // The latches keep what opened them last.
        }
        let (mut even, mut odd) = latches;
        if read | cpu_read | glitch {
            let word = if c.dma_run {
                c.dma_index >> 1
            } else if self.pipe.mode3 {
                self.index * 2 + 1
            } else {
                c.addr.to_le_bytes()[0] >> 1
            };
            let data = if c.dma_addr_ext {
                Some((c.d, c.d))
            } else if c.vram_to_oam {
                Some((c.md, c.md))
            } else {
                let word = usize::from(word);
                ram.0.get(word).zip(ram.1.get(word)).map(|(e, o)| (*e, *o))
            };
            if let Some((e, o)) = data {
                even.first = e;
                odd.first = o;
            }
        }
        if (!(fexx | c.dma_run) | c.dma_phi) & !hold {
            even.second = even.first;
            odd.second = odd.first;
        }
        (even, odd)
    }

    /// One of the line's dot's edges, and past the second (an even `h`), the
    /// line's end (`endLine`). Outside the scan OAM's latches settle again
    /// from where they were, as `oam.vhd` has them (`settle_out`): the CPU's
    /// and the DMA's inputs from the chip (`c`, OAM's RAM `ram`), the
    /// sprite fetch's from the line's pipeline.
    fn edge(&mut self, free: Free, c: &NetOamInputs, ram: &([u8; 80], [u8; 80])) {
        let h = self.h;
        let latches = (self.side.latches, self.odd);
        net_edge(&mut self.side, h, self.line, self.oam_y[sprite_of(h)]);
        let mut inputs = scan_inputs(h, free);
        inputs.line_start = self.side.scan.line_start();
        inputs.stop_scan = self.side.scan.stop_scan() & !inputs.line_start;
        inputs.ceno = self.side.scan.ceno;
        self.pipe.edge(inputs);
        let x = x_of(&self.oam_x, self.side.scan.index);
        store_edge(
            &mut self.pipe.xs,
            &mut self.odd,
            &self.side,
            h,
            self.line,
            x,
        );
        if self.side.scan.scanning {
            self.from_cpu = false;
        } else {
            (self.side.latches, self.odd) = self.settle_out(latches, c, ram);
        }
        // The store's index lines: the scanned sprite outside rendering,
        // the selected slot's in it.
        let pipe = &self.pipe;
        if pipe.mode3 & !pipe.inputs.ceno {
            let matches = pipe.matches(&pipe.inputs);
            if matches != 0
                && let Some(k) = self.side.slots[matches.trailing_zeros() as usize]
            {
                self.index = k;
            }
        } else {
            self.index = self.side.scanned;
        }
        self.h += 1;
        if self.h == LINE_END {
            self.h = LINE_START;
            self.line.ly = if self.line.ly < 153 {
                self.line.ly + 1
            } else {
                0
            };
            self.side.slots = NO_SPRITES;
            self.ended_from_cpu = self.from_cpu;
        }
    }
}

/// The pipeline's fields, for a report.
fn fields(p: &NetPipeline) -> String {
    let i = &p.inputs;
    std::format!(
        "mode3 {} voga {} px {} count {} lyzu {} fine {} discard {} fetched {} xs {:?} sary {} wy_latch {} in_window {} win {} {} | start {} stop {} ceno {} ly {} clk {}",
        p.mode3,
        p.voga,
        p.px,
        p.fetcher.count,
        p.fetcher.lyzu,
        p.fine,
        p.discard,
        p.fetched,
        p.xs,
        p.sary,
        p.wy_latch,
        p.in_window,
        p.win_x,
        p.win_y,
        i.line_start,
        i.stop_scan,
        i.ceno,
        i.ly,
        i.clk,
    )
}

/// What one ROM's run found.
#[derive(Default)]
struct Found {
    /// The edges compared, the lines, the frames' ends, the starts (from the
    /// reset, and again at a line's start), and what stopped it.
    edges: u64,
    lines: u64,
    frames: u64,
    starts: u64,
    restarts: u64,
    stops: BTreeMap<&'static str, u64>,
    /// The edges followed while the OAM DMA runs, in mode 3, in VBlank and
    /// elsewhere, and the scans that start within a line of one.
    in_dma: [u64; 3],
    scans_after_dma: u64,
    last_dma: u64,
    /// The object size changed between the scans.
    tall_changes: u64,
    /// What differed, at which `h`, how often, and where first.
    misses: BTreeMap<(&'static str, i32), (u64, String)>,
    /// At the lines' ends (after the edge `904`, as the next scan starts):
    /// the ends seen, and how often, and where first, the line's OAM
    /// latches are not the chip's, or either's Y latches not alike. Reported,
    /// not checked: the line's pipeline reads no OAM (`fetch_read`), where
    /// mode 3's object fetches latch on the chip.
    ends: u64,
    ends_unlike: BTreeMap<[&'static str; 2], (u64, String)>,
    /// The ends without a DMA within the line, and with one.
    ends_by: [u64; 2],
    poisoned: u64,
    ends_from_cpu: u64,
    lead_ins_from_cpu_dma: u64,
}

impl Found {
    /// Compares the line after its edge `h` with the chip: whether they
    /// differ.
    #[expect(
        clippy::print_stderr,
        clippy::too_many_lines,
        reason = "a test, which reports what it finds"
    )]
    fn compare(&mut self, l: &NetLine, run: &Run, h: i32) -> bool {
        self.edges += 1;
        self.lines += u64::from(h == LINE_START);
        self.frames += u64::from(h == LINE_START && l.line.ly == 0);
        let chip = &run.chip;
        let oam = &chip.render.oam;
        let scanning = (SCAN_FIRST..=SCAN_LAST).contains(&h) && chip.scan.scanning;
        let ly_held = h < VCLK_H && (chip.lcd.ly != 0 || l.line.ly != 153 || h < LY_ZERO_H);
        let compared = [
            ("the scan", l.side.scan == chip.scan),
            ("the pipeline", l.pipe.same_as(&chip.render)),
            (
                "OAM's latches",
                (
                    l.side.latches.first,
                    l.side.latches.second,
                    l.odd.first,
                    l.odd.second,
                ) == (
                    oam.first_even,
                    oam.second_even,
                    oam.first_odd,
                    oam.second_odd,
                ),
            ),
            (
                "OAM's latches in the scan",
                !scanning
                    || (l.side.latches.second, l.odd.second) == (oam.second_even, oam.second_odd),
            ),
            (
                "LY",
                !ly_held || l.line.ly == chip.lcd.ly || h == LINE_START,
            ),
        ];
        if h == LINE_END - 1 {
            self.ends_from_cpu += u64::from(l.from_cpu);
        }
        if (-7..=5).contains(&h) && l.ended_from_cpu && chip.dma.run {
            self.lead_ins_from_cpu_dma += 1;
            std::eprintln!(
                "a DMA in a lead-in after a CPU's read: edge {} h {h} ly {}",
                run.edge,
                l.line.ly
            );
        }
        if h == LINE_END - 1 {
            self.ends += 1;
            let ends = [
                (
                    "the Y latches, the line's and the chip's",
                    (l.side.latches.first, l.side.latches.second)
                        == (oam.first_even, oam.second_even),
                ),
                (
                    "the odd latches, the line's and the chip's",
                    (l.odd.first, l.odd.second) == (oam.first_odd, oam.second_odd),
                ),
                (
                    "the chip's Y latches alike",
                    oam.first_even == oam.second_even,
                ),
                (
                    "the line's Y latches alike",
                    l.side.latches.first == l.side.latches.second,
                ),
            ];
            let dma = self.last_dma != 0 && run.edge - self.last_dma < EDGES_PER_LINE;
            self.ends_by[usize::from(dma)] += 1;
            for (what, _) in ends.into_iter().filter(|c| !c.1) {
                let what = [
                    what,
                    if dma {
                        "a DMA within the line"
                    } else {
                        "no DMA within the line"
                    },
                ];
                let seen = self.ends_unlike.entry(what).or_insert_with(|| {
                    let first = std::format!(
                        "edge {} ly {}: line ({}, {}) odd ({}, {}), chip ({}, {}) odd ({}, {})",
                        run.edge,
                        l.line.ly,
                        l.side.latches.first,
                        l.side.latches.second,
                        l.odd.first,
                        l.odd.second,
                        oam.first_even,
                        oam.second_even,
                        oam.first_odd,
                        oam.second_odd,
                    );
                    (0, first)
                });
                seen.0 += 1;
            }
        }
        let window = env::var("DEBUG_EDGES").ok().and_then(|v| {
            let (a, b) = v.split_once('-')?;
            Some((a.parse::<u64>().ok()?, b.parse::<u64>().ok()?))
        });
        if window.is_some_and(|(a, b)| (a..=b).contains(&run.edge))
            || (window.is_none() && !compared[2].1 && env::var("DEBUG_LATCH").is_ok())
        {
            let i = &chip.render.inputs;
            std::eprintln!(
                "latch miss edge {} h {h} ly {}: line ({},{}) odd ({},{}), chip ({},{}) odd ({},{}); addr {:04x} rd {} wr {} t4 {} dma run {} phi {} ext {} vram {} index {} d {:02x} scanning {} mode3 {}",
                run.edge,
                l.line.ly,
                l.side.latches.first,
                l.side.latches.second,
                l.odd.first,
                l.odd.second,
                oam.first_even,
                oam.second_even,
                oam.first_odd,
                oam.second_odd,
                i.addr,
                i.rd,
                i.wr,
                i.clk_t4,
                i.dma_run,
                i.dma_phi,
                i.dma_addr_ext,
                i.vram_to_oam,
                i.dma_index,
                i.d,
                chip.scan.scanning,
                chip.render.mode3,
            );
        }
        for (what, _) in compared.into_iter().filter(|c| !c.1) {
            let seen = self.misses.entry((what, h)).or_insert_with(|| {
                let first = std::format!(
                    "edge {} ly {} (chip's {})\n line {}\n chip {}",
                    run.edge,
                    l.line.ly,
                    chip.lcd.ly,
                    fields(&l.pipe),
                    fields(&NetPipeline::of(&chip.render)),
                );
                (0, first)
            });
            seen.0 += 1;
        }
        compared
            .into_iter()
            .any(|(what, same)| !same & (what != "OAM's latches"))
    }
}

/// Runs the ROM on the chip and the line beside it.
#[expect(clippy::too_many_lines, reason = "the replay's loop, in one place")]
fn check(rom: Vec<u8>, boot: Vec<u8>, edges: u64) -> Found {
    let mut run = Run::new(rom, boot);
    let mut found = Found::default();
    let mut line: Option<NetLine> = None;
    // The line's half dot, kept while the line is not followed.
    let mut clock: Option<i32> = None;
    while run.edge < edges {
        let reset_before = run.chip.render.inputs.ppu_reset;
        // At a dot's start, what the line takes of the chip.
        if clock == Some(LINE_START) && line.is_none() && !run.chip.dma.run && !reset_before {
            line = Some(NetLine::of(&run, LINE_START));
            found.restarts += 1;
        }
        let before = reset_before.then(|| NetLine::of(&run, 1));
        if let Some(l) = line.as_mut()
            && l.h & 1 != 0
        {
            l.load_oam(&run);
            let tall = run.chip.control.tall();
            if tall != l.line.tall && !run.chip.scan.scanning {
                l.line.tall = tall;
                found.tall_changes += 1;
            }
        }
        run.step();
        let chip = &run.chip;
        let i = &chip.render.inputs;
        if i.ppu_reset {
            line = None;
            clock = None;
            continue;
        }
        if reset_before {
            line = before;
            if let Some(l) = line.as_mut() {
                l.line.ly = 0;
                l.load_oam(&run);
            }
            clock = Some(1);
            found.starts += 1;
        }
        let Some(h) = clock else {
            continue;
        };
        clock = Some(if h + 1 == LINE_END { LINE_START } else { h + 1 });
        let Some(l) = line.as_mut() else {
            continue;
        };
        let on_oam = (0xFE00..=0xFEFF).contains(&i.addr);
        if chip.dma.run {
            let place = if chip.render.mode3 {
                0
            } else if chip.lcd.ly >= VBLANK_LY {
                1
            } else {
                2
            };
            found.in_dma[place] += 1;
            found.last_dma = run.edge;
        }
        if h == LINE_START && !chip.dma.run && found.last_dma != 0 {
            found.scans_after_dma += u64::from(run.edge - found.last_dma < EDGES_PER_LINE);
        }
        let stop = if chip.dma.run && chip.scan.scanning {
            Some("the OAM DMA runs in the scan")
        } else if chip.scan.scanning && on_oam {
            Some("the CPU is on OAM in the scan")
        } else if chip.scan.scanning && chip.control.tall() != l.line.tall {
            Some("the object size changes in the scan")
        } else {
            None
        };
        if let Some(stop) = stop {
            *found.stops.entry(stop).or_default() += 1;
            line = None;
            continue;
        }
        let ram = (run.chip.render.oam.ram_even, run.chip.render.oam.ram_odd);
        l.edge(
            Free {
                lcdc: i.lcdc,
                ly: i.ly,
                hclk: i.hclk,
                mode1: i.mode1,
                cpu_wr_sync: i.cpu_wr_sync,
                addr: i.addr,
                data: i.data,
            },
            &run.chip.render.oam_inputs(),
            &ram,
        );
        // One difference is enough: start again at a later line. OAM's
        // latches, reported, are taken from the chip.
        if found.compare(l, &run, h) {
            line = None;
        } else {
            let oam = &run.chip.render.oam;
            l.side.latches = NetOamLatches {
                first: oam.first_even,
                second: oam.second_even,
            };
            l.odd = NetOamLatches {
                first: oam.first_odd,
                second: oam.second_odd,
            };
            // The held latches poisoned at the line's end with a Y the next
            // line matches: whether the next scan ever reads them.
            if h == LINE_END - 1 && env::var("POISON").is_ok() {
                let y = l.line.ly.wrapping_add(16);
                l.side.latches = NetOamLatches {
                    first: y,
                    second: y,
                };
                l.odd = NetOamLatches {
                    first: 0,
                    second: 0,
                };
                found.poisoned += 1;
            }
        }
    }
    found
}

/// The ROMs of `hdl/tests.txt` with a suite's folder, or `ROMS`'s.
fn roms(root: &Path) -> Vec<String> {
    if let Ok(list) = env::var("ROMS") {
        return list.split(',').map(String::from).collect();
    }
    let list = fs::read_to_string(root.join("hdl/tests.txt")).unwrap_or_default();
    list.lines()
        .filter_map(|line| {
            let mut fields = line.split_whitespace();
            matches!(fields.next()?, "mooneye" | "gbmicrotest" | "blargg")
                .then(|| fields.next().map(String::from))?
        })
        .collect()
}

#[test]
#[ignore = "needs the test ROMs (TEST_ROOT) and hdl/build/fastboot.bin"]
#[expect(
    clippy::expect_used,
    clippy::print_stderr,
    clippy::use_debug,
    reason = "a test, which reports what it finds"
)]
fn net_line_is_the_chips() {
    let here = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let root = env::var("TEST_ROOT").map_or_else(|_| here.clone(), PathBuf::from);
    let boot = fs::read(here.join("hdl/build/fastboot.bin")).expect("hdl/build/fastboot.bin");
    let secs: f64 = env::var("SECS").map_or(0.3, |s| s.parse().expect("SECS"));
    #[expect(
        clippy::cast_possible_truncation,
        clippy::cast_sign_loss,
        reason = "a positive time"
    )]
    let edges = (secs * 1e12) as u64 / HALF_PERIOD_PS;
    let roms = roms(&root);
    assert!(!roms.is_empty(), "no ROMs");
    let results = Mutex::new(Vec::new());
    let next = AtomicUsize::new(0);
    thread::scope(|scope| {
        for _ in 0..THREADS {
            scope.spawn(|| {
                while let Some(name) = roms.get(next.fetch_add(1, Ordering::Relaxed)) {
                    let Ok(rom) = fs::read(root.join(name)) else {
                        std::eprintln!("{name}: not found");
                        continue;
                    };
                    let found = check(rom, boot.clone(), edges);
                    results.lock().expect("the results").push((name, found));
                }
            });
        }
    });
    let mut all = Found::default();
    let results = results.into_inner().expect("the results");
    let count = results.len();
    for (name, found) in results {
        all.edges += found.edges;
        all.lines += found.lines;
        all.frames += found.frames;
        all.starts += found.starts;
        all.restarts += found.restarts;
        all.tall_changes += found.tall_changes;
        for (sum, n) in all.in_dma.iter_mut().zip(found.in_dma) {
            *sum += n;
        }
        all.scans_after_dma += found.scans_after_dma;
        for (what, n) in found.stops {
            *all.stops.entry(what).or_default() += n;
        }
        for (key, (n, first)) in found.misses {
            let seen = all
                .misses
                .entry(key)
                .or_insert_with(|| (0, std::format!("{name}: {first}")));
            seen.0 += n;
        }
        all.ends += found.ends;
        all.poisoned += found.poisoned;
        all.ends_from_cpu += found.ends_from_cpu;
        all.lead_ins_from_cpu_dma += found.lead_ins_from_cpu_dma;
        for (sum, n) in all.ends_by.iter_mut().zip(found.ends_by) {
            *sum += n;
        }
        for (key, (n, first)) in found.ends_unlike {
            let seen = all
                .ends_unlike
                .entry(key)
                .or_insert_with(|| (0, std::format!("{name}: {first}")));
            seen.0 += n;
        }
    }
    std::eprintln!("{} lines' ends poisoned", all.poisoned);
    std::eprintln!(
        "{} lines' ends with the latches from a CPU's read, {} lead-in edges after one with a DMA",
        all.ends_from_cpu,
        all.lead_ins_from_cpu_dma
    );
    std::eprintln!(
        "{} lines' ends followed, without a DMA within the line and with one {:?}",
        all.ends,
        all.ends_by
    );
    for (&[what, when], &(n, ref first)) in &all.ends_unlike {
        std::eprintln!("at a line's end, not {what} ({when}): {n} times, first {first}");
    }
    std::eprintln!(
        "{count} ROMs: {} edges, {} lines, {} frames' starts, {} starts from the reset, {} at a line, {} object sizes between scans, edges beside the DMA (mode 3, VBlank, else) {:?}, {} scans within a line of one, stops {:?}",
        all.edges,
        all.lines,
        all.frames,
        all.starts,
        all.restarts,
        all.tall_changes,
        all.in_dma,
        all.scans_after_dma,
        all.stops
    );
    for (&(what, h), &(n, ref first)) in &all.misses {
        std::eprintln!("{what} at h = {h}: {n} times, first {first}");
    }
    assert!(all.misses.is_empty(), "the line is not the chip's");
}

/// The netlist's line as the LCD's reset holds it (`OffN`, `rm_off` in
/// `lean/Sketch/DmgMcycle.lean`) is the chip's each time the reset falls,
/// the first after the power-on among them.
#[test]
#[ignore = "needs the test ROMs (TEST_ROOT) and hdl/build/fastboot.bin"]
#[expect(
    clippy::expect_used,
    clippy::print_stderr,
    reason = "a test, which reports what it finds"
)]
fn off_is_the_chips() {
    let here = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let root = env::var("TEST_ROOT").map_or_else(|_| here.clone(), PathBuf::from);
    let boot = fs::read(here.join("hdl/build/fastboot.bin")).expect("hdl/build/fastboot.bin");
    let edges = 200_000_000_000 / HALF_PERIOD_PS;
    let (mut falls, mut firsts) = (0, 0);
    for name in roms(&root) {
        let Ok(rom) = fs::read(root.join(&name)) else {
            continue;
        };
        let mut run = Run::new(rom, boot.clone());
        let mut seen = false;
        while run.edge < edges {
            let before = run
                .chip
                .render
                .inputs
                .ppu_reset
                .then(|| NetLine::of(&run, 1));
            run.step();
            if run.chip.render.inputs.ppu_reset {
                continue;
            }
            if let Some(l) = before {
                falls += 1;
                firsts += u32::from(!seen);
                seen = true;
                assert!(
                    first_side_at(&l.side, 0) && reset_rest(&l.pipe) && l.line.ly == 0,
                    "{name}: the reset fell at edge {} on {:?} {} ly {}",
                    run.edge,
                    l.side.scan,
                    fields(&l.pipe),
                    l.line.ly
                );
            }
        }
    }
    assert!(falls > 0, "no reset fell");
    std::eprintln!("{falls} resets' falls, {firsts} the first after the power-on");
}

/// Ceres's PPU powers on as turning its LCD off leaves it, from its first
/// T-cycle (which gives it the machine's mode).
#[test]
fn ceres_powers_on_off() {
    let mut ppu = Ppu::new(Model::DmgB);
    ppu.tick_t_cycle(&mut Interrupts::default(), CgbMode::Dmg, false);
    assert!(
        off_at(&ppu),
        "the PPU at power-on is not as the LCD off has it"
    );
}
