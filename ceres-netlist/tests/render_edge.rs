//! `NetPipeline` (`ceres_netlist::render_edge`) against `NetRender`, edge
//! by edge, on `NetChip`'s runs of the test ROMs: at each edge the pipeline
//! steps from render's state before it, then takes the OAM scan's save
//! (`NetPipeline::save`, the X of OAM's second odd latches), and must reach
//! render's after it. In the scan, outside OAM DMA and the CPU's accesses
//! to OAM, OAM's two stages of latches, even and odd, step from render's
//! as the scan's proofs step them (`NetOamLatches`, the data lines carrying
//! the Y and X of the sprite at the scan's index) and must reach render's.
//!
//! It also measures where mode 3 starts (ceres-core's
//! `background::relation::before_start`): on a visible line with the window
//! idle, render's mode 3 rises at `h = 154` (the line timing's half dot,
//! `h = 904` where vclk rises), and at `h = 162`, the end of the dot before
//! ceres's mode 3 loop starts, the pipeline is `BEFORE_START`, whatever SCX
//! is and whatever sprites the scan found (the store's X), with the starts
//! after an OAM DMA in the scan counted apart. And where the
//! CPU's writes to SCX reach the latch (ceres-core's
//! `background::relation::writes`): the write strobe on SCX's address rises
//! with the clock at `h = 1 (mod 8)`, after an edge that carries SCX's
//! address and 0xFF, and stays up three edges. And the line timing's LY
//! and hclk (ceres-core's `background::relation::rest::hclk_at`, the
//! window's WY match between lines): LY steps at `h = 904` (in line 153 to
//! 0 at `h = 4`), hclk is high at `h = 4` to `7` (mod 8). And the rest of
//! what render takes from the CPU's bus and the line timing, as the line's
//! M-cycle gives it (`lean/Sketch/DmgFree.lean`): VBlank's mode 1 changes at
//! `h = 908` only, to LY being 144 or more; a write strobe, whatever its
//! address, rises at `h = 1 (mod 8)` on the address of the edge before and
//! holds it three edges; and LCDC changes only in the edge its strobe rises.
//!
//! `TEST_ROOT=<a checkout with external/> cargo test -p ceres-netlist
//! --release --test render_edge -- --ignored --nocapture`, with the ROMs of
//! `hdl/tests.txt`, or `ROMS=a.gb,b.gb` (paths under `TEST_ROOT`), each run
//! for `SECS` (0.3 by default) after the power-on.

use {
    ceres_netlist::{
        oam::{NetOamLatches, OamInputs},
        render::NetRender,
        render_edge::{EdgeInputs, NetFetcher, NetPipeline, NetSpriteFetch},
        run::{HALF_PERIOD_PS, Run},
    },
    std::{
        env, fs,
        path::{Path, PathBuf},
        sync::{
            Mutex,
            atomic::{AtomicUsize, Ordering},
        },
        thread,
    },
};

/// The ROMs run at once.
const THREADS: usize = 4;

/// The window is idle: LCDC's bit 5 clear, WY not matched in the frame.
const fn window_idle(r: &NetRender) -> bool {
    (r.inputs.lcdc & 0x20 == 0)
        && !r.wy_latch
        && !r.sary
        && !r.in_window
        && !r.pyco
        && !r.nunu
        && !r.rydy
        && !r.sovy
}

/// The window is armed and not started on the line: LCDC's bit 5 set, WY
/// matched in the frame (REJO), no WX match, not in it.
const fn window_armed(r: &NetRender) -> bool {
    (r.inputs.lcdc & 0x20 != 0)
        && r.wy_latch
        && !r.in_window
        && !r.pyco
        && !r.nunu
        && !r.rydy
        && !r.sovy
}

/// The line timing's half dot at which vclk rises (after its edge).
const LINE_END_H: u32 = 904;
const LINE_H: u32 = 912;
/// hclk at the line timing's half dot `h`: high in an M-cycle's second
/// half (`h = 4` to `7`, mod 8), so rising at H (ceres-core's
/// `background::relation::rest::hclk_at`).
const fn hclk_at(h: u32) -> bool {
    h % 8 >= 4
}

/// LY steps at `h` from `before` to `now`: at the line's end, where vclk
/// rises, to the next line; in line 153 to 0, at `h = 4` (ceres-core's
/// `background::relation::rest` takes LY as the line's from `h = 904` to
/// the next line's end).
const fn ly_steps_at(h: u32, before: u8, now: u8) -> bool {
    (h == LINE_END_H) && now == before.wrapping_add(1) || h == 4 && before == 153 && now == 0
}

/// Mode 1 changes at `h` to `now`, with LY `ly`: at hclk's first rise past
/// the line's end, to LY being VBlank's.
const fn mode1_steps_at(h: u32, ly: u8, now: bool) -> bool {
    h == MODE1_H && now == (ly >= 144)
}

/// The half dot mode 1 takes LY at.
const MODE1_H: u32 = 908;
/// LCDC's address.
const LCDC: u16 = 0xFF40;

/// Where render's mode 3 rises, and the end of the dot before ceres's loop.
const MODE3_RISE_H: u32 = 154;
const BEFORE_START_H: u32 = 162;

/// A write strobe on SCX's address: the half dot (mod 8) it rises at, and the
/// edges it lasts.
const STROBE_PHASE: u32 = 1;
const STROBE_EDGES: u32 = 3;
/// SCX's address.
const SCX: u16 = 0xFF43;

/// The pipeline at `BEFORE_START_H` (its SCX and inputs aside): ceres-core's
/// `background::relation::before_start`.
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

/// What a ROM's run found: the edges compared, those in mode 3, and the
/// first difference; the background-only lines whose mode 3 started as
/// `BEFORE_START` has it, and the first that did not; the SCX write strobes,
/// and the first that did not rise or last as `STROBE_PHASE` and
/// `STROBE_EDGES` have it.
struct Found {
    rom: String,
    compared: u64,
    in_mode3: u64,
    first: Option<String>,
    starts: u64,
    /// Of them, with the window armed.
    armed_starts: u64,
    /// Of them, after an OAM DMA ran during the line's scan.
    dma_starts: u64,
    first_start: Option<String>,
    strobes: u64,
    first_strobe: Option<String>,
    sprites: u64,
    windows: u64,
    /// The edges after which the scan saves a sprite.
    saves: u64,
    /// The scan's edges where OAM's latches were stepped.
    latch_edges: u64,
    /// The edges on the line timing (once vclk rose), and the first whose LY
    /// or hclk is not as `ly_steps_at` and `hclk_at` have it.
    timed: u64,
    first_timing: Option<String>,
    /// The write strobes of any address, mode 1's and LCDC's changes, all on
    /// the line timing, and the first that is not as the line's M-cycle has it.
    writes: u64,
    mode1_steps: u64,
    lcdc_steps: u64,
    first_input: Option<String>,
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

#[expect(clippy::too_many_lines, reason = "one run, its checks edge by edge")]
fn check(rom: Vec<u8>, boot: Vec<u8>, edges: u64, name: &str) -> Found {
    let mut run = Run::new(rom, boot);
    let mut found = Found {
        rom: name.to_owned(),
        compared: 0,
        in_mode3: 0,
        first: None,
        starts: 0,
        armed_starts: 0,
        dma_starts: 0,
        first_start: None,
        strobes: 0,
        first_strobe: None,
        sprites: 0,
        windows: 0,
        saves: 0,
        latch_edges: 0,
        timed: 0,
        first_timing: None,
        writes: 0,
        mode1_steps: 0,
        lcdc_steps: 0,
        first_input: None,
    };
    // The line timing's half dot (once vclk has risen), and where mode 3
    // rose in this line, if the window was idle.
    let mut h: Option<u32> = None;
    let mut rose_at: Option<u32> = None;
    // An OAM DMA ran during this line's scan.
    let mut dma_in_scan = false;
    // The edges the SCX write strobe has been up, and whether it rose as it
    // should.
    let mut strobe: Option<(u32, bool)> = None;
    // The same for a strobe of any address.
    let mut write: Option<(u32, bool)> = None;
    while run.edge < edges {
        let before = run.chip.render;
        let vclk = run.chip.lcd.vclk;
        let scanning_before = run.chip.scan.scanning;
        let dma_before = run.chip.dma.run;
        run.step();
        let after = &run.chip.render;
        h = if !vclk & run.chip.lcd.vclk {
            Some(LINE_END_H)
        } else {
            h.map(|h| (h + 1) % LINE_H)
        };
        if after.inputs.ppu_reset {
            h = None;
        }
        let (b, i) = (&before.inputs, &after.inputs);
        if let Some(h) = h {
            found.timed += 1;
            if (i.hclk != hclk_at(h) || (i.ly != b.ly) != ly_steps_at(h, b.ly, i.ly))
                && found.first_timing.is_none()
            {
                found.first_timing = Some(format!(
                    "edge {} h {h}: LY {} to {}, hclk {}",
                    run.edge, b.ly, i.ly, i.hclk
                ));
            }
        }
        if let Some(h) = h {
            let mut ok = true;
            if i.mode1 != b.mode1 {
                found.mode1_steps += 1;
                ok &= mode1_steps_at(h, i.ly, i.mode1);
            }
            let rises = i.cpu_wr_sync && !b.cpu_wr_sync;
            if i.lcdc != b.lcdc {
                found.lcdc_steps += 1;
                ok &= rises && i.addr == LCDC;
            }
            write = match (write, i.cpu_wr_sync) {
                (None, true) => {
                    found.writes += 1;
                    Some((1, h % 8 == STROBE_PHASE && rises && b.addr == i.addr))
                }
                (Some((n, held)), true) => Some((n + 1, held && b.addr == i.addr)),
                (Some((n, held)), false) => {
                    ok &= held && n == STROBE_EDGES;
                    None
                }
                (None, false) => None,
            };
            if !ok && found.first_input.is_none() {
                found.first_input = Some(format!(
                    "edge {} h {h} ly {}: mode 1 {} to {}, LCDC {:02x} to {:02x}, strobe {} to {} on {:04x} to {:04x}",
                    run.edge,
                    i.ly,
                    b.mode1,
                    i.mode1,
                    b.lcdc,
                    i.lcdc,
                    b.cpu_wr_sync,
                    i.cpu_wr_sync,
                    b.addr,
                    i.addr
                ));
            }
        } else {
            write = None;
        }
        if h == Some(LINE_END_H) {
            dma_in_scan = false;
        }
        dma_in_scan |= run.chip.dma.run && run.chip.scan.scanning;
        let strobed = i.cpu_wr_sync && i.addr == SCX;
        strobe = match (strobe, strobed, h) {
            (None, true, Some(h)) => {
                found.strobes += 1;
                let bus = b.addr == SCX && b.data == 0xFF && !b.cpu_wr_sync;
                Some((1, h % 8 == STROBE_PHASE && i.clk && bus))
            }
            (Some((n, ok)), true, _) => Some((n + 1, ok)),
            (Some((n, ok)), false, _) => {
                if (!ok || n != STROBE_EDGES) && found.first_strobe.is_none() {
                    found.first_strobe = Some(format!(
                        "edge {} ly {}: SCX strobe of {n} edges ending at h = {h:?}, rose as it should: {ok}",
                        run.edge, run.chip.lcd.ly
                    ));
                }
                None
            }
            (None, _, _) => None,
        };
        if !before.mode3 && after.mode3 && (window_idle(after) || window_armed(after)) {
            rose_at = h;
        }
        if let (Some(BEFORE_START_H), Some(rose)) = (h, rose_at) {
            rose_at = None;
            let mut pipeline = NetPipeline::of(after);
            pipeline.scx = 0;
            pipeline.wy = 0;
            pipeline.wx = 0;
            pipeline.win_y = 0;
            pipeline.xs = BEFORE_START.xs;
            pipeline.inputs = BEFORE_START.inputs;
            let quiet = !after.inputs.ppu_reset && !after.inputs.stop_scan && !after.inputs.clk;
            // Armed, the window's latches are the frame's (WY's match):
            // `before_start` takes them from the line before, as here.
            let armed = window_armed(after);
            let expected = NetPipeline {
                sary: pipeline.sary,
                wy_latch: pipeline.wy_latch,
                ..BEFORE_START
            };
            if quiet && (window_idle(after) || armed) && run.chip.lcd.ly < 144 {
                found.starts += 1;
                found.armed_starts += u64::from(armed);
                found.dma_starts += u64::from(dma_in_scan);
                if (rose != MODE3_RISE_H || pipeline != expected) && found.first_start.is_none() {
                    found.first_start = Some(format!(
                        "edge {} ly {}: mode 3 rose at h = {rose}\n  pipeline {:?}",
                        run.edge,
                        run.chip.lcd.ly,
                        Fields(&NetPipeline::of(after)),
                    ));
                }
            }
        }
        found.windows += u64::from(!window_idle(&before));
        found.sprites +=
            u64::from(after.store.fetched != before.store.fetched && after.store.fetched != 0);
        let mut pipeline = NetPipeline::of(&before);
        pipeline.edge(EdgeInputs::of(&after.inputs));
        // OAM's latches in the scan, as the scan's proofs take them
        // (ceres-core's `objects::relation::net_edge` and `store_edge`):
        // from render's before the edge, with what OAM takes in after it,
        // the data lines carrying the Y and X of the sprite at the scan's
        // index; no DMA, the CPU not on OAM.
        let cpu_on_oam =
            |inputs: &ceres_netlist::render::RenderInputs| (0xFE00..=0xFEFF).contains(&inputs.addr);
        if (run.chip.scan.scanning || scanning_before)
            && !run.chip.dma.run
            && !dma_before
            && !cpu_on_oam(b)
            && !cpu_on_oam(i)
        {
            let oam_in = OamInputs {
                scanning: run.chip.scan.scanning,
                run: false,
                dma_phi: false,
                wuvu: run.chip.lcd.wuvu,
                wosu: run.chip.lcd.wosu,
                fetch_read: after.fetch_read(),
                fetch_hold: after.fetch_hold(),
            };
            let word = 2 * usize::from(run.chip.scan.index);
            let was = &before.oam;
            let mut even = NetOamLatches {
                first: was.first_even,
                second: was.second_even,
            };
            let mut odd = NetOamLatches {
                first: was.first_odd,
                second: was.second_odd,
            };
            even.settle(oam_in, after.oam.ram_even[word]);
            odd.settle(oam_in, after.oam.ram_odd[word]);
            found.latch_edges += 1;
            let now = &after.oam;
            if (even.first, even.second, odd.first, odd.second)
                != (
                    now.first_even,
                    now.second_even,
                    now.first_odd,
                    now.second_odd,
                )
                && found.first.is_none()
            {
                found.first = Some(format!(
                    "edge {} ly {}: OAM's latches {even:?} {odd:?}, render's {:02x} {:02x} {:02x} {:02x}",
                    run.edge,
                    run.chip.lcd.ly,
                    now.first_even,
                    now.second_even,
                    now.first_odd,
                    now.second_odd
                ));
            }
        }
        // The scan's save after the edge, from OAM's second odd latches.
        let save = after.inputs.save;
        found.saves += u64::from(save != 0);
        let slot = (save != 0).then(|| u8::try_from(save.trailing_zeros()).unwrap_or(u8::MAX));
        if save.count_ones() > 1 && found.first.is_none() {
            found.first = Some(format!("edge {}: saves {save:03x}", run.edge));
        }
        pipeline.save(slot, after.oam.second_odd);
        found.compared += 1;
        found.in_mode3 += u64::from(before.mode3 | after.mode3);
        if !pipeline.same_as(after) && found.first.is_none() {
            found.first = Some(format!(
                "edge {} ly {} clk {}\n  before {:?}\n  render {:?}\n  model  {:?}",
                run.edge,
                run.chip.lcd.ly,
                after.inputs.clk,
                Fields(&NetPipeline::of(&before)),
                Fields(&NetPipeline::of(after)),
                Fields(&pipeline),
            ));
        }
    }
    found
}

/// The pipeline's fields, for a report.
struct Fields<'a>(&'a NetPipeline);

impl std::fmt::Debug for Fields<'_> {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        let p = self.0;
        let i = &p.inputs;
        write!(
            f,
            "m3 {} voga {} px {} count {} lyzu {} nyka {} pory {} pygo {} started {} fine {} puxa {} nyze {} discard {} ryfa {} rene {} scx {} | wy {} wx {} sary {} rejo {} pyco {} nunu {} nopa {} inwin {} winx {} winy {} rydy {} sovy {} | xs {:?} fetched {:03x} sobu {} suda {} step {} busy {} tobu {} vonu {} seba {} tyfo {} | ls {} stop {} ceno {} lcdc {:02x} wr {} {:04x}={:02x} reset {}",
            u8::from(p.mode3),
            u8::from(p.voga),
            p.px,
            p.fetcher.count,
            u8::from(p.fetcher.lyzu),
            u8::from(p.fetcher.nyka),
            u8::from(p.fetcher.pory),
            u8::from(p.fetcher.pygo),
            u8::from(p.fetcher.started),
            p.fine,
            u8::from(p.puxa),
            u8::from(p.nyze),
            u8::from(p.discard),
            u8::from(p.ryfa),
            u8::from(p.rene),
            p.scx,
            p.wy,
            p.wx,
            u8::from(p.sary),
            u8::from(p.wy_latch),
            u8::from(p.pyco),
            u8::from(p.nunu),
            u8::from(p.nopa),
            u8::from(p.in_window),
            p.win_x,
            p.win_y,
            u8::from(p.rydy),
            u8::from(p.sovy),
            p.xs,
            p.fetched,
            u8::from(p.sprite.sobu),
            u8::from(p.sprite.suda),
            p.sprite.step,
            u8::from(p.sprite.busy),
            u8::from(p.sprite.tobu),
            u8::from(p.sprite.vonu),
            u8::from(p.sprite.seba),
            u8::from(p.sprite.tyfo),
            u8::from(i.line_start),
            u8::from(i.stop_scan),
            u8::from(i.ceno),
            i.lcdc,
            u8::from(i.cpu_wr_sync),
            i.addr,
            i.data,
            u8::from(i.ppu_reset),
        )
    }
}

#[test]
#[ignore = "needs the test ROMs (TEST_ROOT) and hdl/build/fastboot.bin"]
#[expect(
    clippy::expect_used,
    clippy::print_stderr,
    reason = "a test, which reports what it finds"
)]
fn pipeline_follows_render() {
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
    let mut differ = 0;
    for (_, found) in &results {
        eprintln!(
            "{}: {} edges compared ({} timed), {} in mode 3, {} with the window, {} sprites fetched, {} saves, {} latch edges, {} starts ({} armed, {} after a DMA in the scan), {} SCX writes, {} writes, {} mode 1 steps, {} LCDC steps{}{}{}{}{}",
            found.rom,
            found.compared,
            found.timed,
            found.in_mode3,
            found.windows,
            found.sprites,
            found.saves,
            found.latch_edges,
            found.starts,
            found.armed_starts,
            found.dma_starts,
            found.strobes,
            found.writes,
            found.mode1_steps,
            found.lcdc_steps,
            if found.first.is_some() {
                ", DIFFERS"
            } else {
                ""
            },
            if found.first_start.is_some() {
                ", START DIFFERS"
            } else {
                ""
            },
            if found.first_strobe.is_some() {
                ", WRITE DIFFERS"
            } else {
                ""
            },
            if found.first_timing.is_some() {
                ", TIMING DIFFERS"
            } else {
                ""
            },
            if found.first_input.is_some() {
                ", INPUT DIFFERS"
            } else {
                ""
            }
        );
        let firsts = [
            &found.first,
            &found.first_start,
            &found.first_strobe,
            &found.first_timing,
            &found.first_input,
        ];
        for first in firsts.into_iter().flatten() {
            differ += 1;
            eprintln!("  {first}");
        }
    }
    assert!(differ == 0, "{differ} ROMs differ");
}
