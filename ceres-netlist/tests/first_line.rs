//! Line 0 after the LCD is turned on, on `NetChip`'s runs of the test ROMs:
//! where the line timing, the OAM scan and render's mode 3 are, edge by
//! edge, from the edge after the LCD's reset falls (`k = 0`), as the line's
//! half dot `h` that the proofs' line takes (ceres-core's
//! `objects::relation`: the dividers after the edge at `h` are `wuvu`
//! `(h + 912) & 2`, `wosu` `(h + 913) & 2`, vclk rising at `h = 904`).
//!
//! It measures, at each reset's fall: the `h` of the line's first edge
//! (`h0`, from vclk's first rise, and whether the dividers agree with it
//! over the line), whether the scan scans (its CENO or BESU) in the line,
//! where its stop and render's mode 3 rise, and whether the pipeline eight
//! edges after mode 3 rose is as on a visible line (`BEFORE_START`, as
//! `render_edge.rs` has it at `h = 162`).
//!
//! `TEST_ROOT=<a checkout with external/> cargo test -p ceres-netlist
//! --release --test first_line -- --ignored --nocapture`, with the ROMs of
//! `hdl/tests.txt`, or `ROMS=a.gb,b.gb`, each run for `SECS` (0.3).

use {
    ceres_netlist::{
        oam_scan::{Clocks, NetScan},
        render_edge::{EdgeInputs, NetFetcher, NetPipeline, NetSpriteFetch},
        run::{HALF_PERIOD_PS, Run},
    },
    std::{
        collections::BTreeMap,
        env, fs,
        path::{Path, PathBuf},
        sync::{
            Mutex,
            atomic::{AtomicUsize, Ordering},
        },
        thread,
    },
};

const THREADS: usize = 4;

/// The line's half dots, and where vclk rises.
const LINE_H: i64 = 912;
const VCLK_H: i64 = 904;

const fn wuvu(h: i64) -> bool {
    (h + LINE_H) & 2 != 0
}

const fn wosu(h: i64) -> bool {
    (h + LINE_H + 1) & 2 != 0
}

/// The pipeline at `h = 162` of a visible line with the window idle (as
/// `render_edge.rs` has it), its free parts (SCX, WY, WX, the window's
/// line, the store's X, the inputs) set apart.
const BEFORE_START: NetPipeline = NetPipeline {
    mode3: true,
    voga: false,
    px: 0,
    fetcher: NetFetcher {
        count: 4,
        lyzu: true,
        nyka: false,
        pory: false,
        pygo: false,
        started: false,
    },
    fine: 0,
    puxa: false,
    nyze: false,
    discard: true,
    ryfa: false,
    rene: false,
    scx: 0,
    wy: 0,
    wx: 0,
    sary: false,
    wy_latch: false,
    pyco: false,
    nunu: false,
    nopa: false,
    in_window: false,
    win_x: 0,
    win_y: 0,
    rydy: false,
    sovy: false,
    xs: [0; 10],
    fetched: 0,
    sprite: NetSpriteFetch {
        sobu: false,
        suda: false,
        step: 5,
        busy: true,
        tobu: false,
        vonu: false,
        seba: false,
        tyfo: true,
    },
    inputs: EdgeInputs {
        clk: false,
        ppu_reset: false,
        hard_reset: false,
        lcdc: 0,
        ly: 0,
        hclk: false,
        mode1: false,
        line_start: false,
        stop_scan: false,
        ceno: false,
        cpu_wr_sync: false,
        addr: 0,
        data: 0,
    },
};

/// One line 0 after a reset's fall, as the edges from it found it.
#[derive(Debug, Default, Clone, PartialEq, Eq, PartialOrd, Ord)]
struct Line0 {
    /// The edges from the fall to vclk's first rise (it rises at `k`).
    vclk_at: Option<i64>,
    /// The `k` of the scan's stop and of mode 3's rise.
    stop_at: Option<i64>,
    mode3_at: Option<i64>,
    /// The scan scanned (CENO or BESU) in the line.
    scanned: bool,
    /// The edges whose dividers are not `h0 + k`'s, `h0` from vclk.
    divider_misses: Vec<i64>,
    /// The chip's clock at the line's first edge, and the M-cycle's phase
    /// that edge starts (0 to 7, A to H).
    clk0: bool,
    phase0: u8,
    /// The edges where the scan is not the proofs' line's, stepped from
    /// the reset's on the dividers of `h = 1 + k` (to vclk).
    scan_misses: usize,
    /// The pipeline eight edges after mode 3 rose is `BEFORE_START`'s.
    before_start: Option<bool>,
}

/// What one ROM's run found: each kind of line 0, how many times.
struct Found {
    rom: String,
    lines: BTreeMap<Line0, usize>,
}

fn roms(root: &Path) -> Vec<String> {
    if let Ok(list) = env::var("ROMS") {
        return list.split(',').map(str::to_owned).collect();
    }
    let list = fs::read_to_string(root.join("hdl/tests.txt")).unwrap_or_default();
    list.lines()
        .filter_map(|line| {
            let mut fields = line.split_whitespace();
            matches!(fields.next()?, "mooneye" | "gbmicrotest" | "blargg")
                .then(|| fields.next().map(str::to_owned))?
        })
        .collect()
}

/// The pipeline with its free parts as `BEFORE_START` has them.
const fn masked(mut p: NetPipeline) -> NetPipeline {
    p.scx = 0;
    p.wy = 0;
    p.wx = 0;
    p.win_y = 0;
    p.xs = BEFORE_START.xs;
    p.inputs = BEFORE_START.inputs;
    p
}

/// The line being followed: its edges since the reset fell, what it found
/// so far, its edges' dividers (to check against `h0` once vclk gives it),
/// and the proofs' scan stepped beside it.
type Following = (i64, Line0, Vec<(bool, bool)>, NetScan);

fn check(rom: Vec<u8>, boot: Vec<u8>, edges: u64, name: &str) -> Found {
    let mut run = Run::new(rom, boot);
    let mut found = Found {
        rom: name.to_owned(),
        lines: BTreeMap::new(),
    };
    let mut line: Option<Following> = None;
    while run.edge < edges {
        let reset_before = run.chip.render.inputs.ppu_reset;
        let mode3_before = run.chip.render.mode3;
        let vclk_before = run.chip.lcd.vclk;
        let oam_y = run.chip.render.oam.second_even;
        let tall = run.chip.control.tall();
        run.step();
        let chip = &run.chip;
        let reset = chip.render.inputs.ppu_reset;
        if reset {
            line = None;
            continue;
        }
        if reset_before {
            let first = Line0 {
                clk0: chip.render.inputs.clk,
                phase0: chip.clocks.phase() as u8,
                ..Line0::default()
            };
            line = Some((0, first, Vec::new(), NetScan::POWER_ON));
        }
        let Some((k, seen, dividers, model)) = line.as_mut() else {
            continue;
        };
        // The proofs' line's scan edge (objects::relation::net_edge).
        let h = 1 + *k;
        let clocks = Clocks {
            rising: h & 1 != 0,
            wuvu_before: wuvu(h - 1),
            wuvu_after: wuvu(h),
            wosu_before: wosu(h - 1),
            vclk: (-7..=0).contains(&h),
            ly: 0,
        };
        model.edge(clocks, oam_y, tall);
        if *model != chip.scan {
            seen.scan_misses += 1;
        }
        dividers.push((chip.lcd.wuvu, chip.lcd.wosu));
        seen.scanned |= chip.scan.ceno | chip.scan.scanning;
        if seen.stop_at.is_none() && chip.scan.stop_scan() {
            seen.stop_at = Some(*k);
        }
        if seen.mode3_at.is_none() && !mode3_before && chip.render.mode3 {
            seen.mode3_at = Some(*k);
        }
        if let Some(m) = seen.mode3_at
            && *k == m + 8
        {
            seen.before_start = Some(masked(NetPipeline::of(&chip.render)) == BEFORE_START);
        }
        if !vclk_before && chip.lcd.vclk {
            seen.vclk_at = Some(*k);
            let h0 = VCLK_H - *k;
            seen.divider_misses = dividers
                .iter()
                .enumerate()
                .filter(|&(i, &(u, s))| {
                    #[expect(clippy::cast_possible_wrap, reason = "a line's edges")]
                    let at = h0 + i as i64;
                    u != wuvu(at) || s != wosu(at)
                })
                .map(|(i, _)| {
                    #[expect(clippy::cast_possible_wrap, reason = "a line's edges")]
                    let i = i as i64;
                    i
                })
                .collect();
            *found.lines.entry(seen.clone()).or_default() += 1;
            line = None;
            continue;
        }
        *k += 1;
    }
    found
}

#[test]
#[ignore = "needs the test ROMs (TEST_ROOT) and hdl/build/fastboot.bin"]
#[expect(
    clippy::expect_used,
    clippy::print_stderr,
    clippy::use_debug,
    reason = "a test, which reports what it finds"
)]
fn first_line_after_reset() {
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
                loop {
                    let n = next.fetch_add(1, Ordering::Relaxed);
                    let Some(name) = roms.get(n) else {
                        break;
                    };
                    let Ok(rom) = fs::read(root.join(name)) else {
                        eprintln!("{name}: not found");
                        continue;
                    };
                    let found = check(rom, boot.clone(), edges, name);
                    results.lock().expect("the results").push((n, found));
                }
            });
        }
    });
    let mut results = results.into_inner().expect("the results");
    results.sort_by_key(|(n, _)| *n);
    let mut all: BTreeMap<Line0, usize> = BTreeMap::new();
    for (_, found) in &results {
        for (l, n) in &found.lines {
            eprintln!("{}: {n}x {l:?}", found.rom);
            *all.entry(l.clone()).or_default() += n;
        }
    }
    eprintln!("all ROMs:");
    for (l, n) in &all {
        eprintln!("  {n}x {l:?}");
    }
}

/// The distinct pipelines (but their free parts) and scans at each `h` of
/// line 0, over the runs: what a proof's shape of the line must take.
#[test]
#[ignore = "needs the test ROMs (TEST_ROOT) and hdl/build/fastboot.bin"]
#[expect(
    clippy::expect_used,
    clippy::print_stderr,
    reason = "a test, which reports what it finds"
)]
fn first_line_shapes() {
    use std::collections::BTreeSet;
    let here = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
    let root = env::var("TEST_ROOT").map_or_else(|_| here.clone(), PathBuf::from);
    let boot = fs::read(here.join("hdl/build/fastboot.bin")).expect("hdl/build/fastboot.bin");
    let edges = 300_000_000_000 / HALF_PERIOD_PS;
    let mut shapes: BTreeMap<i64, BTreeSet<String>> = BTreeMap::new();
    for name in roms(&root) {
        let Ok(rom) = fs::read(root.join(&name)) else {
            continue;
        };
        let mut run = Run::new(rom, boot.clone());
        let mut k: Option<i64> = None;
        while run.edge < edges {
            let reset_before = run.chip.render.inputs.ppu_reset;
            run.step();
            if run.chip.render.inputs.ppu_reset {
                k = None;
                continue;
            }
            if reset_before {
                k = Some(0);
            }
            let Some(at) = k else {
                continue;
            };
            let h = 1 + at;
            if h > 168 {
                k = None;
                continue;
            }
            let p = NetPipeline::of(&run.chip.render);
            let s = run.chip.scan;
            shapes.entry(h).or_default().insert(shape(&p, &s));
            k = Some(at + 1);
        }
    }
    for (h, set) in &shapes {
        eprintln!("h {h}: {} shapes", set.len());
        for s in set {
            eprintln!("    {s}");
        }
    }
}

/// A pipeline's and a scan's fields, but SCX, WY, WX and the window's line.
fn shape(p: &NetPipeline, scan: &NetScan) -> String {
    let fetch = &p.fetcher;
    let sp = &p.sprite;
    let inputs = &p.inputs;
    let b = |x: bool| u8::from(x);
    format!(
        "m3 {} voga {} px {} | count {} lyzu {} nyka {} pory {} pygo {} started {} | fine {} puxa {} nyze {} discard {} ryfa {} rene {} | sary {} wyl {} pyco {} nunu {} nopa {} inw {} winx {} rydy {} sovy {} fetched {} xs {:?} | sobu {} suda {} step {} busy {} tobu {} vonu {} seba {} tyfo {} | in clk {} rst {} ls {} stop {} ceno {} || scan {:?}",
        b(p.mode3),
        b(p.voga),
        p.px,
        fetch.count,
        b(fetch.lyzu),
        b(fetch.nyka),
        b(fetch.pory),
        b(fetch.pygo),
        b(fetch.started),
        p.fine,
        b(p.puxa),
        b(p.nyze),
        b(p.discard),
        b(p.ryfa),
        b(p.rene),
        b(p.sary),
        b(p.wy_latch),
        b(p.pyco),
        b(p.nunu),
        b(p.nopa),
        b(p.in_window),
        p.win_x,
        b(p.rydy),
        b(p.sovy),
        p.fetched,
        p.xs,
        b(sp.sobu),
        b(sp.suda),
        sp.step,
        b(sp.busy),
        b(sp.tobu),
        b(sp.vonu),
        b(sp.seba),
        b(sp.tyfo),
        b(inputs.clk),
        b(inputs.ppu_reset),
        b(inputs.line_start),
        b(inputs.stop_scan),
        b(inputs.ceno),
        scan
    )
}
