//! Ceres's mode 3 loop and the netlist's pipeline side by side on whole
//! lines, concretely
//! (`cargo test -p ceres-core --features verify cosim`).
//!
//! `relation::related` on the lines these walk, in seconds, before Kani takes
//! every state: each line starts as `relation::start_agrees` has it, and steps
//! dot by dot as `relation::step_agrees` does. A failure prints both sides dot
//! by dot.

use crate::ppu::display::{Mode3, Mode3Writes, Pace, fetcher::FetcherStep, state::State};
use core::fmt::Write as _;
use {
    super::relation::{
        Before, Ghost, INSIDE, Latching, Mode3Loop, Reads, WX, WindowPhase, abort_ok, before_start,
        ceres_dot, ceres_first_dot, clear_of_objects, clear_of_wx, expected, land_clear, latch_dot,
        latch_first_dot, latch_related, moving_wx_agrees, related, signed, start_agrees,
        start_before, step_agrees, window_phase,
    },
    ceres_netlist::render_edge::{
        EdgeInputs, NO_X, NetFetcher, NetPipeline, NetSpriteFetch, SLOTS,
    },
};

/// LCDC with the LCD and the background on, and its object and window
/// enables.
const LCDC_ON: u8 = 0x91;
const LCDC_OBJ_EN: u8 = 2;
const LCDC_WIN_EN: u8 = 0x20;
/// SCX's address.
const SCX: u16 = 0xFF43;

/// A line: SCX, the armed window's WX if it is on, and the objects' X from
/// the nearest.
struct Line<'a> {
    scx: u8,
    wx: Option<u8>,
    objects: &'a [u8],
}

/// Both sides, the ghost, and the dots walked (the table's rows).
#[derive(Clone)]
struct Walk {
    l: Mode3Loop,
    net: NetPipeline,
    g: Ghost,
    dot: u32,
    table: String,
}

/// The PPU's reads in a dot, as the cosim takes them: the fetcher keeps
/// its tile (its pixels are not compared).
fn keeping(l: &Mode3Loop) -> Reads {
    Reads::keeping(&l.mode3.fetcher)
}

/// The netlist's inputs in mode 3 with nothing written (`relation::quiet`).
const fn inputs(l: &Mode3Loop, clk: bool) -> EdgeInputs {
    let mut lcdc = LCDC_ON;
    if l.objects_enabled {
        lcdc |= LCDC_OBJ_EN;
    }
    if l.window_enabled {
        lcdc |= LCDC_WIN_EN;
    }
    EdgeInputs {
        clk,
        ppu_reset: false,
        hard_reset: false,
        lcdc,
        ly: 0,
        hclk: false,
        mode1: false,
        line_start: false,
        stop_scan: false,
        ceno: false,
        cpu_wr_sync: false,
        addr: 0,
        data: 0,
    }
}

/// What the netlist's fields are named by, where they differ.
macro_rules! differing {
    ($a:expr, $b:expr; $($field:ident $(. $sub:ident)?)*) => {{
        let mut out = String::new();
        $(
            if $a.$field$(.$sub)? != $b.$field$(.$sub)? {
                _ = write!(
                    out,
                    " {}={:?}/{:?}",
                    stringify!($field$(.$sub)?),
                    $a.$field$(.$sub)?,
                    $b.$field$(.$sub)?
                );
            }
        )*
        out
    }};
}

const fn step_name(step: FetcherStep) -> &'static str {
    match step {
        FetcherStep::GetTileT1 => "T1",
        FetcherStep::GetTileT2 => "T2",
        FetcherStep::DataLowT1 => "L1",
        FetcherStep::DataLowT2 => "L2",
        FetcherStep::DataHighT1 => "H1",
        FetcherStep::DataHighT2 => "H2",
        FetcherStep::Push => "Pu",
    }
}

impl Walk {
    /// The line before ceres's first dot of the loop (`h = 162`): the
    /// netlist as `relation::before_start` has it, ceres's position at the
    /// lead-in's start, the window armed if it is on.
    fn start(line: &Line<'_>) -> Self {
        // The scan's end sleeps two dots into the loop's first.
        let pace = Pace {
            state: State::Mode3Start,
            wait: 1,
            ..Pace::default()
        };
        let armed = line.wx.is_some();
        let mut xs = [NO_X; SLOTS];
        let mut mode3 = Mode3::default();
        mode3.run.objs.count = line.objects.len();
        mode3.run.objs.found = line.objects.len();
        for (i, &x) in line.objects.iter().enumerate() {
            // Ceres's are sorted descending, the next one last.
            mode3.run.objs.entries[line.objects.len() - 1 - i].x = x;
            mode3.run.objs.entries[line.objects.len() - 1 - i].index = i as u8;
            xs[i] = x;
        }
        let l = Mode3Loop {
            pace,
            mode3,
            mixer_scx: line.scx,
            objects_enabled: !line.objects.is_empty(),
            window_enabled: armed,
            // At WX 0 the loop checks the window again after each object,
            // though it is off: any other X shows what most lines do.
            wx: line.wx.unwrap_or(7),
            wy_triggered: armed,
            writes: Mode3Writes::default(),
        };
        let carried = NetPipeline {
            mode3: false,
            voga: false,
            px: 0,
            fetcher: NetFetcher {
                count: 0,
                lyzu: false,
                nyka: false,
                pory: false,
                pygo: false,
                started: false,
            },
            fine: 0,
            puxa: false,
            nyze: false,
            discard: false,
            ryfa: false,
            rene: false,
            scx: line.scx,
            wy: 0,
            wx: l.wx,
            sary: false,
            wy_latch: armed,
            pyco: false,
            nunu: false,
            nopa: false,
            in_window: false,
            win_x: 0,
            win_y: 0,
            rydy: false,
            sovy: false,
            xs,
            fetched: 0,
            sprite: NetSpriteFetch {
                sobu: false,
                suda: false,
                step: 0,
                busy: false,
                tobu: false,
                vonu: false,
                seba: false,
                tyfo: false,
            },
            inputs: inputs(&l, false),
        };
        let g = Ghost::at_rest(&l.mode3.run.bg);
        Self {
            net: before_start(&carried),
            l,
            g,
            dot: 0,
            table: String::from(
                "dot | state                 w   pos len st | wxT bf tx | px fc fine lyzu nyka pory pygo st ryfa rene | pyco nunu nopa inw rydy sovy wx | ghost: push extra frozen age win fine | differs from expected\n",
            ),
        }
    }

    /// Ceres's first dot of the loop and its two edges, as
    /// `relation::start_agrees` runs them.
    fn first_dot(&mut self) {
        let snapshot = Before::of(&self.l);
        let reads = keeping(&self.l);
        ceres_first_dot(&mut self.l, reads);
        self.net.edge(inputs(&self.l, true));
        self.net.edge(inputs(&self.l, false));
        let rest = Ghost {
            age: 0,
            ..Ghost::at_rest(&self.l.mode3.run.bg)
        };
        self.g = rest.after(snapshot, &self.l.sleep(), &self.l.mode3.run);
        self.row();
    }

    /// A dot, as `relation::step_agrees` runs it: `Some` once ceres has drawn
    /// the line, with whether the netlist's mode 3 stopped at the dot's
    /// second edge and not before. While the line goes on, the netlist's
    /// mode 3 must not stop.
    fn dot(&mut self) -> Option<bool> {
        let drawn = matches!(self.l.sleep().state, State::HBlankStart);
        let before = Before::of(&self.l);
        if !drawn {
            let reads = keeping(&self.l);
            ceres_dot(&mut self.l, reads);
        }
        self.net.edge(inputs(&self.l, true));
        let stopped_early = self.net.stop_mode3();
        self.net.edge(inputs(&self.l, false));
        if drawn {
            return Some(!stopped_early && self.net.stop_mode3());
        }
        self.g = self.g.after(before, &self.l.sleep(), &self.l.mode3.run);
        self.row();
        assert!(
            !stopped_early && !self.net.stop_mode3(),
            "the netlist's mode 3 stopped before ceres drew the line\n{}",
            self.table
        );
        None
    }

    fn related(&self) -> bool {
        related(&self.l, &self.net, self.g)
    }

    /// A row of the table: both sides after the dot, and where the netlist
    /// is not what `relation::expected` gives.
    fn row(&mut self) {
        self.dot += 1;
        let (pace, run, net, g) = (&self.l.sleep(), &self.l.mode3.run, &self.net, self.g);
        let e = expected(&self.l, net, g);
        let differs = differing!(net, e;
            mode3 voga px fetcher.count fetcher.lyzu fetcher.nyka fetcher.pory fetcher.pygo
            fetcher.started fine puxa nyze discard ryfa rene sary wy_latch pyco nunu nopa
            in_window win_x win_y rydy sovy fetched sprite.sobu sprite.suda sprite.step
            sprite.busy sprite.tobu sprite.vonu sprite.seba sprite.tyfo
        );
        _ = writeln!(
            self.table,
            "{:3} | {:21} {} {:5} {:3} {} | {:3} {:2} {:2} | {:3} {:1} {:4} {:4} {:4} {:4} {:4} {:2} {:4} {:4} | {:4} {:4} {:4} {:3} {:4} {:4} {:2} | {:11} {:5} {:6} {:3} {:3} {:4} |{}",
            self.dot,
            format!("{:?}", pace.state),
            pace.wait,
            signed(run.bg.position),
            run.bg.fifo.len(),
            step_name(run.bg.step),
            u8::from(run.window.wx_triggered),
            u8::from(run.window.being_fetched),
            run.window.tile_x,
            net.px,
            net.fetcher.count,
            net.fine,
            u8::from(net.fetcher.lyzu),
            u8::from(net.fetcher.nyka),
            u8::from(net.fetcher.pory),
            u8::from(net.fetcher.pygo),
            u8::from(net.fetcher.started),
            u8::from(net.ryfa),
            u8::from(net.rene),
            u8::from(net.pyco),
            u8::from(net.nunu),
            u8::from(net.nopa),
            u8::from(net.in_window),
            u8::from(net.rydy),
            u8::from(net.sovy),
            net.win_x,
            g.since_push,
            g.extra,
            u8::from(g.frozen),
            g.age,
            g.window,
            g.window_fine,
            differs,
        );
    }
}

/// The lines the proofs cover from their start: the window off, any SCX,
/// objects at X 8 or more (`lead_in_objects_stay_related` has the others).
#[test]
fn idle_lines_stay_related() {
    let objects: [&[u8]; 7] = [
        &[],
        &[8],
        &[9],
        &[80],
        &[160],
        &[20, 20],
        &[8, 16, 17, 100, 166],
    ];
    for scx in 0..8 {
        for xs in objects {
            let mut w = Walk::start(&Line {
                scx,
                wx: None,
                objects: xs,
            });
            w.first_dot();
            loop {
                assert!(w.related(), "SCX {scx}, objects {xs:?}\n{}", w.table);
                if let Some(stopped) = w.dot() {
                    assert!(stopped, "SCX {scx}, objects {xs:?}\n{}", w.table);
                    break;
                }
            }
        }
    }
}

/// The armed window's lines, up to the dot whose check reaches WX.
#[test]
fn armed_lines_stay_related_up_to_wx() {
    for scx in 0..8 {
        for wx in [
            0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 14, 15, 16, 17, 50, 100, 159, 165,
        ] {
            let mut w = Walk::start(&Line {
                scx,
                wx: Some(wx),
                objects: &[],
            });
            w.first_dot();
            while w.g.window == 0 {
                assert!(w.related(), "SCX {scx}, WX {wx}\n{}", w.table);
                assert!(w.dot().is_none(), "SCX {scx}, WX {wx}\n{}", w.table);
            }
        }
    }
}

/// The window's lines from start to end, with the objects off: related at
/// every dot, through the window's start and inside it, and the netlist's
/// mode 3 stops a dot after ceres has drawn the line.
#[test]
fn window_lines_stay_related() {
    for scx in 0..8 {
        for wx in 0..=165 {
            let mut w = Walk::start(&Line {
                scx,
                wx: Some(wx),
                objects: &[],
            });
            w.first_dot();
            loop {
                assert!(w.related(), "SCX {scx}, WX {wx}\n{}", w.table);
                if let Some(stopped) = w.dot() {
                    assert!(stopped, "SCX {scx}, WX {wx}\n{}", w.table);
                    break;
                }
            }
            assert!(
                w.g.window != 0,
                "SCX {scx}, WX {wx}: the window did not start"
            );
        }
    }
}

/// The window's lines with the objects on, from start to end: related at
/// every dot, through the window's start and inside it, and the netlist's
/// mode 3 stops a dot after ceres has drawn the line. Objects anywhere on
/// the line, and each X from WX - 8 to WX + 6 (fetched just before the
/// start, in it, or as it ends), alone and in pairs.
#[test]
fn window_lines_with_objects_stay_related() {
    let anywhere: [&[u8]; 9] = [
        &[8],
        &[9],
        &[16],
        &[20],
        &[40],
        &[80],
        &[160],
        &[20, 21],
        &[8, 16, 17, 100, 166],
    ];
    for scx in 0..8 {
        for wx in 0..=165_u8 {
            let mut sets: Vec<Vec<u8>> = anywhere.iter().map(|xs| xs.to_vec()).collect();
            for d in -8..=6 {
                let x = i16::from(wx) + d;
                if !(8..=167).contains(&x) {
                    continue;
                }
                #[expect(
                    clippy::cast_sign_loss,
                    clippy::cast_possible_truncation,
                    reason = "8 to 167"
                )]
                let x = x as u8;
                sets.push(vec![x]);
                for e in [0, 1, 2, 5, 8] {
                    if x + e <= 167 {
                        sets.push(vec![x, x + e]);
                    }
                }
            }
            for xs in &sets {
                let mut w = Walk::start(&Line {
                    scx,
                    wx: Some(wx),
                    objects: xs,
                });
                w.first_dot();
                loop {
                    assert!(
                        w.related(),
                        "SCX {scx}, WX {wx}, objects {xs:?}\n{}",
                        w.table
                    );
                    if let Some(stopped) = w.dot() {
                        assert!(stopped, "SCX {scx}, WX {wx}, objects {xs:?}\n{}", w.table);
                        break;
                    }
                }
            }
        }
    }
}

/// Lines with objects at X 0 to 7, fetched in the lead-in, alone or with
/// another, the window off or starting past the lead-in (WX 7 or more):
/// related at every dot, and the netlist's mode 3 stops a dot after ceres
/// has drawn the line.
#[test]
fn lead_in_objects_stay_related() {
    for scx in 0..8 {
        for wx in [
            None,
            Some(7),
            Some(8),
            Some(9),
            Some(15),
            Some(16),
            Some(80),
            Some(165),
        ] {
            for x in 0..8_u8 {
                for other in [
                    None,
                    Some(x),
                    Some(x + 1),
                    Some(x + 2),
                    Some(8),
                    Some(9),
                    Some(12),
                ] {
                    let mut xs = vec![x];
                    xs.extend(other);
                    xs.sort_unstable();
                    let mut w = Walk::start(&Line {
                        scx,
                        wx,
                        objects: &xs,
                    });
                    w.first_dot();
                    loop {
                        assert!(
                            w.related(),
                            "SCX {scx}, WX {wx:?}, objects {xs:?}\n{}",
                            w.table
                        );
                        if let Some(stopped) = w.dot() {
                            assert!(stopped, "SCX {scx}, WX {wx:?}, objects {xs:?}\n{}", w.table);
                            break;
                        }
                    }
                }
            }
        }
    }
}

/// Lines with objects at X 0 to 7, alone or with others, the window off or
/// starting past WX 0 (in the lead-in at WX 1 to 6), SCX written at random
/// dots: related at every dot, the lead-in run again (an object still to
/// fetch) on some.
#[test]
fn lead_in_objects_with_scx_written() {
    let mut free = Free(0x9E37_79B9_7F4A_7C15);
    let mut reruns = 0;
    for trial in 0..40_000 {
        let scx = free.byte() & 7;
        let wx = [
            None,
            Some(1),
            Some(2),
            Some(3),
            Some(4),
            Some(5),
            Some(6),
            Some(7),
            Some(8),
            Some(15),
            Some(80),
        ][usize::from(free.byte() % 11)];
        let mut xs = vec![free.byte() & 7];
        for _ in 0..free.byte() % 3 {
            xs.push(free.byte() % 13);
        }
        xs.sort_unstable();
        let mut w = Walk::start(&Line {
            scx,
            wx,
            objects: &xs,
        });
        w.first_dot();
        let mut strobe = None;
        let mut rerun = false;
        loop {
            assert!(
                w.related(),
                "trial {trial}, SCX {scx}, WX {wx:?}, objects {xs:?}\n{}",
                w.table
            );
            if matches!(w.l.sleep().state, State::HBlankStart) {
                break;
            }
            rerun |=
                w.g.rerun && w.l.mode3.run.objs.count > 0 && signed(w.l.mode3.run.bg.position) < 0;
            let mixer = free.byte().is_multiple_of(4).then(|| free.byte());
            w.dot_writing(mixer, strobe);
            strobe = mixer;
        }
        reruns += usize::from(rerun);
    }
    assert!(reruns > 0);
}

/// A small generator of the values a harness leaves free (xorshift).
struct Free(u64);

impl Free {
    fn next(&mut self) -> u64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        self.0
    }

    fn byte(&mut self) -> u8 {
        self.next().to_le_bytes()[3]
    }

    fn flag(&mut self) -> bool {
        self.byte() & 1 != 0
    }

    /// An address the CPU's bus carries: SCX's, WY's, LCDC's or any other
    /// but WX's (the window's lines hold WX).
    fn address(&mut self) -> u16 {
        match self.byte() % 4 {
            0 => SCX,
            1 => 0xFF4A,
            2 => 0xFF40,
            _ => 0xFF00 | u16::from(self.byte() & 0x3F),
        }
    }

    /// Inputs as `relation::quiet` takes them, with the bus anywhere: a strobe
    /// on SCX's address carries `scx`'s low bits.
    fn inputs(&mut self, l: &Mode3Loop, clk: bool, scx: u8) -> EdgeInputs {
        let quiet = inputs(l, clk);
        let addr = self.address();
        let data = if addr == SCX {
            (self.byte() & !7) | (scx & 7)
        } else {
            self.byte()
        };
        EdgeInputs {
            lcdc: (quiet.lcdc & (LCDC_OBJ_EN | LCDC_WIN_EN))
                | (self.byte() & !(LCDC_OBJ_EN | LCDC_WIN_EN)),
            ly: self.byte(),
            hclk: self.flag(),
            cpu_wr_sync: self.flag() && self.flag(),
            addr,
            data,
            ..quiet
        }
    }
}

/// The bus and the line's inputs of an edge, for a failure's message.
fn shown(i: &EdgeInputs) -> String {
    format!(
        "strobe {} addr {:04X} data {:02X} lcdc {:02X} ly {} hclk {}",
        i.cpu_wr_sync, i.addr, i.data, i.lcdc, i.ly, i.hclk
    )
}

impl Walk {
    /// The line after `dots` dots, unless it ended before.
    fn after(line: &Line<'_>, dots: u32) -> Option<Self> {
        let mut w = Self::start(line);
        w.first_dot();
        for _ in 1..dots {
            if w.dot().is_some() {
                return None;
            }
        }
        Some(w)
    }

    /// What the relation leaves free of the pair, taken from `free`: the
    /// netlist's WY latch and line counter, the bus and the line's inputs
    /// before the dot (a strobe perhaps high already), the sprite store and
    /// ceres's list (the objects are off), and past the window's start the
    /// lead-in's rerun.
    fn free_pair(&mut self, free: &mut Free) {
        self.net.wy = free.byte();
        self.net.sary = free.flag();
        self.net.win_y = free.byte();
        self.l.mode3.run.bg.fractional = free.flag();
        // The window's first dot takes the rerun (its pixel in the first
        // round or not); from the second on, nothing does but WX 0's
        // lead-in.
        if self.g.window > 1 && self.l.wx != 0 {
            self.g.rerun = free.flag();
        }
        let quiet = inputs(&self.l, false);
        self.net.inputs = EdgeInputs {
            lcdc: quiet.lcdc ^ (free.byte() & !(LCDC_OBJ_EN | LCDC_WIN_EN)),
            ly: free.byte(),
            hclk: free.flag(),
            addr: free.address(),
            data: free.byte(),
            cpu_wr_sync: free.flag() && free.flag(),
            ..quiet
        };
        if self.net.inputs.cpu_wr_sync && self.net.inputs.addr == SCX {
            self.net.inputs.data = self.net.scx;
        }
        self.l.mode3.run.objs.count = usize::from(free.byte() % 11);
        self.l.mode3.run.objs.found = self.l.mode3.run.objs.count;
        let mut x = 8 + free.byte() % 160;
        for i in (0..self.l.mode3.run.objs.count).rev() {
            self.l.mode3.run.objs.entries[i].x = x;
            x = x.saturating_add(free.byte() % 4);
        }
        // The store holds the same, in slots of its own order, whether the
        // objects are on or off.
        let turn = usize::from(free.byte()) % SLOTS;
        for slot in 0..SLOTS {
            let objs = &self.l.mode3.run.objs;
            self.net.xs[(slot + turn) % SLOTS] = if slot < objs.count {
                objs.entries[slot].x
            } else {
                NO_X
            };
        }
    }

    /// A dot from the pair with free inputs: any bus (an SCX strobe carries
    /// the mixer's low bits), LCDC's other bits, LY and hclk, and any SCX in
    /// the mixer after it; past the window's start, the mixer may have
    /// taken a write of SCX's low bits in the last dot, whose strobe rises
    /// in this one. What went wrong, if the pair does not stay related.
    fn free_dot(&mut self, free: &mut Free) -> Result<(), String> {
        let scx = self.l.mixer_scx;
        let mut rising = free.inputs(&self.l, true, scx);
        let mut falling = free.inputs(&self.l, false, scx);
        if self.g.window != 0 && free.flag() {
            // At WX 0 the lead-in may run in the window, and compares with
            // the mixer's SCX: one the pair is related with.
            let last = self.l.mixer_scx;
            self.l.mixer_scx = free.byte();
            if self.l.wx == 0 && !self.related() {
                self.l.mixer_scx = last;
            } else {
                rising.cpu_wr_sync = true;
                rising.addr = SCX;
                rising.data = self.l.mixer_scx;
            }
        }
        if rising.cpu_wr_sync && rising.addr == SCX {
            // The bus holds what the strobe carries.
            falling.addr = rising.addr;
            falling.data = rising.data;
        }
        if !self.related() {
            return Err(String::from("not related before the dot"));
        }
        let mixer = free.byte();
        let before = format!(
            "window {}, {:?}; net wy {} sary {} win_y {} scx {:02X}; mixer {:02X} then {mixer:02X}; \
             before: {}; rising: {}; falling: {}",
            self.g.window,
            self.l.sleep().state,
            self.net.wy,
            self.net.sary,
            self.net.win_y,
            self.net.scx,
            self.l.mixer_scx,
            shown(&self.net.inputs),
            shown(&rising),
            shown(&falling),
        );
        let reads = keeping(&self.l);
        if step_agrees(
            &mut self.l,
            &mut self.net,
            self.g,
            mixer,
            reads,
            rising,
            falling,
        ) {
            Ok(())
        } else {
            Err(before)
        }
    }
}

/// A dot from the pairs the window's lines pass through, with what a Kani
/// harness leaves free taken at random (`Walk::free_pair`,
/// `Walk::free_dot`). What Kani refutes on a pair the lines reach shows
/// here in seconds, with the values that refute it.
#[test]
fn window_dots_with_free_inputs() {
    let mut free = Free(0x9E37_79B9_7F4A_7C15);
    for wx in [
        0, 1, 2, 3, 4, 5, 6, 7, 20, 21, 22, 23, 24, 25, 26, 27, 164, 165,
    ] {
        // At WX 0 SCX decides where the window starts: every one.
        let scxs: &[u8] = if wx == 0 {
            &[0, 1, 2, 3, 4, 5, 6, 7]
        } else {
            &[0, 3, 5]
        };
        for &scx in scxs {
            let line = Line {
                scx,
                wx: Some(wx),
                objects: &[],
            };
            let mut dots = 1;
            while Walk::after(&line, dots).is_some() {
                for trial in 0..24 {
                    let Some(mut w) = Walk::after(&line, dots) else {
                        break;
                    };
                    w.free_pair(&mut free);
                    let went = w.free_dot(&mut free);
                    assert!(
                        went.is_ok(),
                        "WX {wx}, SCX {scx}, after dot {dots}, trial {trial}: {}\n{}",
                        went.err().unwrap_or_default(),
                        w.table
                    );
                }
                dots += 1;
            }
        }
    }
}

/// The window's start dot by dot, for one line of each phase of the
/// background's fetch (`-- --ignored --nocapture`).
#[test]
#[ignore = "prints the window's start"]
#[expect(clippy::print_stdout, reason = "the table is what this is for")]
fn window_start_table() {
    for wx in 20..28 {
        let mut w = Walk::start(&Line {
            scx: 0,
            wx: Some(wx),
            objects: &[],
        });
        w.first_dot();
        while w.g.window < INSIDE && w.dot().is_none() {}
        let rows: Vec<&str> = w.table.lines().collect();
        let from = rows.len().saturating_sub(11).max(1);
        println!("WX {wx}\n{}", rows[0]);
        for row in &rows[from..] {
            println!("{row}");
        }
        println!();
    }
}

/// The lines the walks start are lines `relation::start_agrees` takes: its
/// preconditions hold (so its claim is not vacuous there), and the first
/// dot leaves the two sides related, idle with objects or armed at any WX
/// in the relation's bounds (task 1.3: a line starts armed when WY matched
/// in the frame on both sides).
#[test]
fn lines_start_as_start_agrees_takes_them() {
    let mut lines = Vec::new();
    for scx in 0..8 {
        for objects in [&[][..], &[8][..], &[20, 20][..], &[8, 16, 17, 100, 166][..]] {
            lines.push(Line {
                scx,
                wx: None,
                objects,
            });
        }
        for wx in 0..=165 {
            lines.push(Line {
                scx,
                wx: Some(wx),
                objects: &[],
            });
        }
    }
    for line in &lines {
        let mut w = Walk::start(line);
        let what = format!(
            "SCX {}, WX {:?}, objects {:?}",
            line.scx, line.wx, line.objects
        );
        assert!(
            start_before(&w.l, &w.net),
            "{what}: the start is not as start_agrees takes it"
        );
        let (rising, falling) = (inputs(&w.l, true), inputs(&w.l, false));
        let reads = keeping(&w.l);
        assert!(
            start_agrees(&mut w.l, &mut w.net, line.scx, reads, rising, falling),
            "{what}"
        );
    }
}

/// WX 0's lines with SCX written at random dots (its low bits a dot later on
/// the netlist's latch, as `mapping-scx-write` has it): the lead-in may run
/// in the window, match late or go back to its start, and the two sides
/// stay related at every dot.
#[test]
fn wx0_lines_with_scx_written() {
    let mut free = Free(0x2545_F491_4F6C_DD1D);
    for trial in 0..4000 {
        let scx = free.byte() & 7;
        let mut w = Walk::start(&Line {
            scx,
            wx: Some(0),
            objects: &[],
        });
        w.first_dot();
        let mut strobe = None;
        loop {
            assert!(w.related(), "trial {trial}, SCX {scx}\n{}", w.table);
            let mut mixer = free.byte().is_multiple_of(4).then(|| free.byte());
            if matches!(w.l.sleep().state, State::HBlankStart) {
                break;
            }
            // The lead-in in the window matches at -9 at the latest
            // (`relation::lead_in_matches`).
            if w.l.mode3.run.window.wx_triggered && signed(w.l.mode3.run.bg.position) == -9 {
                mixer = Some(mixer.unwrap_or(w.l.mixer_scx) | 7);
            }
            w.dot_writing(mixer, strobe);
            strobe = mixer;
        }
    }
}

impl Walk {
    /// A dot in which the mixer takes `mixer`, if given, and the bus's
    /// strobe writes `strobe`, if given.
    fn dot_writing(&mut self, mixer: Option<u8>, strobe: Option<u8>) {
        let before = Before::of(&self.l);
        if let Some(m) = mixer {
            self.l.mixer_scx = m;
        }
        let reads = keeping(&self.l);
        ceres_dot(&mut self.l, reads);
        let mut rising = inputs(&self.l, true);
        let mut falling = inputs(&self.l, false);
        if let Some(s) = strobe {
            rising.cpu_wr_sync = true;
            rising.addr = SCX;
            rising.data = s;
            falling.addr = SCX;
            falling.data = s;
        }
        self.net.edge(rising);
        self.net.edge(falling);
        self.g = self.g.after(before, &self.l.sleep(), &self.l.mode3.run);
        self.row();
    }
}

/// Lines with objects at X 0 to 7 and the window in the lead-in (WX 0 to 6;
/// at WX 0 the relation does not follow them, `lead-in-objects`): the netlist's
/// mode 3 stops a dot after ceres has drawn the line, whatever SCX's low
/// bits (at WX 0, `window-wx-0-blank-before-push` and
/// `window-wx-0-object-first`).
#[test]
fn lead_in_window_objects_end_with_the_netlist() {
    for wx in 0..7 {
        for scx in 0..8 {
            for x in 0..8_u8 {
                for other in [
                    None,
                    Some(x),
                    Some(x + 1),
                    Some(x + 2),
                    Some(8),
                    Some(9),
                    Some(12),
                ] {
                    let mut xs = vec![x];
                    xs.extend(other);
                    xs.sort_unstable();
                    let mut w = Walk::start(&Line {
                        scx,
                        wx: Some(wx),
                        objects: &xs,
                    });
                    w.first_dot();
                    let (mut drawn, mut stopped) = (None, None);
                    for dot in 2..400_u32 {
                        if drawn.is_none() {
                            let reads = keeping(&w.l);
                            ceres_dot(&mut w.l, reads);
                            if matches!(w.l.sleep().state, State::HBlankStart) {
                                drawn = Some(dot);
                            }
                        }
                        for clk in [true, false] {
                            w.net.edge(inputs(&w.l, clk));
                            if stopped.is_none() && w.net.stop_mode3() {
                                stopped = Some((dot, clk));
                            }
                        }
                        if drawn.is_some() && stopped.is_some() {
                            break;
                        }
                    }
                    assert!(
                        drawn.is_some(),
                        "SCX {scx}, WX {wx}, objects {xs:?}: ceres draws the line"
                    );
                    assert_eq!(
                        stopped,
                        drawn.map(|d| (d + 1, false)),
                        "SCX {scx}, WX {wx}, objects {xs:?}: ceres drew the line at dot {drawn:?}"
                    );
                }
            }
        }
    }
}

/// Lines with objects at X 0 to 7, alone or with another, and the window
/// starting in the lead-in at WX 1 to 6: related at every dot, and the
/// netlist's mode 3 stops a dot after ceres has drawn the line (at WX 0,
/// `lead-in-objects` leaves them out: `lead_in_window_objects_end_with_the_netlist`).
#[test]
fn lead_in_window_objects_stay_related() {
    for wx in 1..7 {
        for scx in 0..8 {
            for x in 0..8_u8 {
                for other in [
                    None,
                    Some(x),
                    Some(x + 1),
                    Some(x + 2),
                    Some(8),
                    Some(9),
                    Some(12),
                ] {
                    let mut xs = vec![x];
                    xs.extend(other);
                    xs.sort_unstable();
                    let mut w = Walk::start(&Line {
                        scx,
                        wx: Some(wx),
                        objects: &xs,
                    });
                    w.first_dot();
                    loop {
                        assert!(
                            w.related(),
                            "SCX {scx}, WX {wx}, objects {xs:?}\n{}",
                            w.table
                        );
                        if let Some(stopped) = w.dot() {
                            assert!(stopped, "SCX {scx}, WX {wx}, objects {xs:?}\n{}", w.table);
                            break;
                        }
                    }
                }
            }
        }
    }
}

/// The sprite each side's OAM latches took last stays related at every dot
/// (`relation::latch_related`), and is the same at the line's end: lines
/// with objects alone and in pairs, anywhere, the window off or armed.
#[test]
fn latches_stay_related() {
    let mut sets: Vec<Vec<u8>> = vec![vec![], vec![8, 8, 8, 16, 17, 17, 100, 100, 166, 167]];
    for x in 0..=167_u8 {
        sets.push(vec![x]);
        for e in [0, 1, 2, 5, 8] {
            if x <= 167 - e {
                sets.push(vec![x, x + e]);
            }
        }
    }
    let wxs = [
        None,
        Some(0),
        Some(1),
        Some(7),
        Some(8),
        Some(15),
        Some(80),
        Some(165),
    ];
    for scx in 0..8 {
        for wx in wxs {
            for xs in &sets {
                // The window at WX 0 leaves out the objects at X 0 to 7.
                if wx == Some(0) && xs.iter().any(|&x| x < 8) {
                    continue;
                }
                let line = Line {
                    scx,
                    wx,
                    objects: xs,
                };
                let mut w = Walk::start(&line);
                let mut ids = [None; SLOTS];
                for (id, slot) in (0..).zip(ids.iter_mut().take(xs.len())) {
                    *slot = Some(id);
                }
                let mut s = Latching {
                    ids,
                    lines: 39,
                    taken: 0xEE,
                    read: 0xEE,
                    named: true,
                };
                let reads = keeping(&w.l);
                let (rising, falling) = (inputs(&w.l, true), inputs(&w.l, false));
                let before = Before::of(&w.l);
                latch_first_dot(&mut w.l, &mut w.net, &mut s, scx, reads, rising, falling);
                w.g = Ghost {
                    age: 0,
                    ..Ghost::at_rest(&w.l.mode3.run.bg)
                }
                .after(before, &w.l.sleep(), &w.l.mode3.run);
                loop {
                    assert!(
                        latch_related(&w.l, &w.net, &s, w.g),
                        "SCX {scx}, WX {wx:?}, objects {xs:?}: {:?} at {}",
                        w.l.mode3.run.objs.count,
                        w.l.mode3.run.bg.position
                    );
                    let drawn = matches!(w.l.sleep().state, State::HBlankStart);
                    let reads = keeping(&w.l);
                    let (rising, falling) = (inputs(&w.l, true), inputs(&w.l, false));
                    let before = Before::of(&w.l);
                    latch_dot(&mut w.l, &mut w.net, &mut s, scx, reads, rising, falling);
                    w.g = w.g.after(before, &w.l.sleep(), &w.l.mode3.run);
                    if drawn {
                        break;
                    }
                }
                assert_eq!(s.taken, s.read, "SCX {scx}, WX {wx:?}, objects {xs:?}");
            }
        }
    }
}

/// How a line with the objects' enable written in mode 3 ended: the dot in
/// which ceres drew the line (its `HBlankStart` set), and the half dot at
/// which the netlist's mode 3 stopped (twice the dot, and 1 at its second
/// edge). Together, the netlist stops at the second edge of the dot after
/// ceres's.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct LineEnd {
    drawn: u32,
    stopped: u32,
}

impl LineEnd {
    /// Half dots the netlist's stop is past where it should be.
    fn late(self) -> i64 {
        i64::from(self.stopped) - i64::from(2 * (self.drawn + 1) + 1)
    }
}

impl Walk {
    /// Ceres's write of the objects' enable, landed between two of its dots
    /// (at `h = 8m + 6`, `mapping-lcdc-write`) as `Ppu::write_lcdc` lands it:
    /// clearing it in an object's fetch aborts the fetch
    /// (`abort_object_fetch_on_obj_disable`'s test); the early landing, a
    /// dot before the full one, as `lcdc_landed_early` marks it.
    fn write_objects(&mut self, on: bool, early: bool) {
        let l = &mut self.l;
        if l.objects_enabled
            && !on
            && l.mode3.run.fetching_object
            && matches!(l.pace.state, State::Mode3)
        {
            l.mode3.abort_object_fetch();
        }
        if early {
            l.mode3.run.lcdc_landed_early();
        }
        if on && !self.l.objects_enabled {
            self.l.mode3.run.turn_objects_on();
        }
        self.l.objects_enabled = on;
    }

    /// A dot with the netlist's objects' enable `net_on` in both its edges,
    /// ceres's loop run if it has not drawn the line; the netlist's stop, if
    /// it stops in this dot, as `LineEnd::stopped` counts it.
    fn dot_objects(&mut self, net_on: bool) -> Option<u32> {
        let drawn = matches!(self.l.sleep().state, State::HBlankStart);
        let before = Before::of(&self.l);
        if !drawn {
            let reads = keeping(&self.l);
            ceres_dot(&mut self.l, reads);
        }
        let with = |mut i: EdgeInputs| {
            i.lcdc = if net_on {
                i.lcdc | LCDC_OBJ_EN
            } else {
                i.lcdc & !LCDC_OBJ_EN
            };
            i
        };
        let dot = self.dot + 1;
        self.net.edge(with(inputs(&self.l, true)));
        let rising = self.net.stop_mode3();
        self.net.edge(with(inputs(&self.l, false)));
        let falling = self.net.stop_mode3();
        self.g = self.g.after(before, &self.l.sleep(), &self.l.mode3.run);
        self.row();
        if rising {
            Some(2 * dot)
        } else if falling {
            Some(2 * dot + 1)
        } else {
            None
        }
    }
}

/// A line whose objects' enable starts `from` and is written `!from` in
/// mode 3, as the CPU's write lands on each side
/// (`cpu_bus::write`'s `DmgLcdc`): ceres's second landing, with every bit,
/// comes before its dot `at` (counted from the loop's first, 1, which
/// `first_dot` runs: `at` is 3 or more), two half dots before the access;
/// its first, a dot before, carries a clear of the enable if an object's
/// fetch is under way or the position is 0 (it aborts the fetch); the
/// netlist's latch takes the write from the dot after `at`'s first edge (as
/// E starts, `mapping-render-registers`). How the line ends, the dots at
/// which ceres's loop decided to fetch an object, and the table.
fn objects_written(line: &Line<'_>, from: bool, at: u32) -> (LineEnd, Vec<u32>, String) {
    let mut w = Walk::start(line);
    w.l.objects_enabled = from;
    w.net.inputs.lcdc = inputs(&w.l, false).lcdc;
    w.first_dot();
    let mut drawn = None;
    let mut stopped = None;
    let mut decided = Vec::new();
    while drawn.is_none() || stopped.is_none() {
        assert!(w.dot < 1000, "the line does not end\n{}", w.table);
        let next = w.dot + 1;
        if next + 1 == at {
            let clears = w.l.mode3.run.fetching_object || signed(w.l.mode3.run.bg.position) == 0;
            w.write_objects(from && !clears, true);
        }
        if next == at {
            w.write_objects(!from, false);
        }
        let net_on = if next > at { !from } else { from };
        let fetching = w.l.mode3.run.fetching_object;
        let stop = w.dot_objects(net_on);
        if !fetching && w.l.mode3.run.fetching_object {
            decided.push(w.dot);
        }
        if stopped.is_none() {
            stopped = stop;
        }
        if drawn.is_none() && matches!(w.l.sleep().state, State::HBlankStart) {
            drawn = Some(w.dot);
        }
    }
    let end = LineEnd {
        drawn: drawn.unwrap_or(0),
        stopped: stopped.unwrap_or(0),
    };
    (end, decided, w.table)
}

/// What ceres's loop goes on from, and the netlist's pipeline, are the same
/// in the two walks.
fn same_line(a: &Walk, b: &Walk) -> bool {
    let (pace, other) = (a.l.sleep(), b.l.sleep());
    let (mode3, theirs) = (&a.l.mode3, &b.l.mode3);
    std::mem::discriminant(&pace.state) == std::mem::discriminant(&other.state)
        && (pace.wait, pace.cfl) == (other.wait, other.cfl)
        && mode3.fetcher == theirs.fetcher
        && mode3.run.bg == theirs.run.bg
        && mode3.run.objs.count == theirs.run.objs.count
        && mode3.run.fetching_object == theirs.run.fetching_object
        && mode3.run.object_fetch_aborted == theirs.run.object_fetch_aborted
        && mode3.run.object_just_decided == theirs.run.object_just_decided
        && mode3.run.objects_turned_on == theirs.run.objects_turned_on
        && a.l.objects_enabled == b.l.objects_enabled
        && a.net == b.net
}

/// The objects' enable written with no object at hand (`clear_of_objects`),
/// at each dot of a line with the objects `from` at first, landed as the
/// CPU's write lands on each side (`objects_written`): ceres's loop is as if
/// the write landed at its M-cycle's end, where Lean's line takes it, and the
/// two stay related, the line's end with them. The writes it takes, and
/// those with an object at hand.
fn objects_turned(line: &Line<'_>, from: bool) -> (u32, u32) {
    let (mut taken, mut left) = (0, 0);
    let start = || {
        let mut w = Walk::start(line);
        w.l.objects_enabled = from;
        w.net.inputs.lcdc = inputs(&w.l, false).lcdc;
        w.first_dot();
        w
    };
    let drawn = |w: &Walk| matches!(w.l.sleep().state, State::HBlankStart);
    for at in 3.. {
        // The write's M-cycle as Lean's line has it, unwritten to its end.
        let mut unwritten = start();
        while unwritten.dot < at && !drawn(&unwritten) {
            unwritten.dot_objects(from);
        }
        if drawn(&unwritten) {
            return (taken, left);
        }
        if !clear_of_objects(&unwritten.l, &unwritten.net, unwritten.g) {
            left += 1;
            continue;
        }
        taken += 1;
        let mut w = start();
        while w.dot + 2 < at {
            w.dot_objects(from);
        }
        if w.dot + 1 < at {
            let clears = w.l.mode3.run.fetching_object || signed(w.l.mode3.run.bg.position) == 0;
            w.write_objects(from && !clears, true);
            w.dot_objects(from);
        }
        w.write_objects(!from, false);
        w.dot_objects(from);
        unwritten.write_objects(!from, false);
        let mut stopped = None;
        while stopped.is_none() {
            assert!(
                same_line(&w, &unwritten),
                "SCX {}, WX {:?}, objects {:?}, written at {at}\n{}\nat the end:\n{}",
                line.scx,
                line.wx,
                line.objects,
                w.table,
                unwritten.table
            );
            for w in [&w, &unwritten] {
                assert!(
                    related(&w.l, &w.net, w.g),
                    "SCX {}, WX {:?}, objects {:?}, written at {at}\n{}",
                    line.scx,
                    line.wx,
                    line.objects,
                    w.table
                );
            }
            if drawn(&w) {
                stopped = w.dot_objects(!from);
                assert_eq!(stopped, Some(2 * w.dot + 1), "{}", w.table);
                assert_eq!(unwritten.dot_objects(!from), stopped);
            } else {
                assert_eq!(w.dot_objects(!from), None, "{}", w.table);
                assert_eq!(unwritten.dot_objects(!from), None, "{}", unwritten.table);
            }
        }
    }
    (taken, left)
}

/// The two stay related through the objects' enable written in mode 3 with
/// no object at hand, most of a line's dots, on lines with the window off,
/// armed and started.
#[test]
fn objects_turned_with_none_at_hand() {
    let (mut taken, mut left) = (0, 0);
    for scx in [0, 3, 5, 7] {
        for wx in [None, Some(0), Some(4), Some(7), Some(40), Some(165)] {
            for xs in [
                &[][..],
                &[3],
                &[8],
                &[12, 13],
                &[24, 24],
                &[41, 47, 60],
                &[80, 90],
                &[160, 166],
                &[167],
            ] {
                for from in [true, false] {
                    let line = Line {
                        scx,
                        wx,
                        objects: xs,
                    };
                    let (t, l) = objects_turned(&line, from);
                    taken += t;
                    left += l;
                }
            }
        }
    }
    assert!(taken > 3 * left, "{taken} writes taken, {left} left");
}

/// The objects' enable cleared at each dot of a line with two or three objects
/// at the same X: a clear in the fetch of any of them aborts it, and the line
/// ends with the netlist's (`object-fetch-aborted-at-same-x`).
#[test]
fn objects_at_the_same_x_aborted() {
    for scx in 0..8 {
        for xs in [&[24, 24][..], &[24, 24, 24], &[81, 81], &[47, 100, 100]] {
            let line = Line {
                scx,
                wx: None,
                objects: xs,
            };
            let (unwritten, _, _) = objects_written(&line, true, u32::MAX);
            for at in 3..=unwritten.drawn {
                let (end, _, table) = objects_written(&line, true, at);
                assert_eq!(
                    end.late(),
                    0,
                    "SCX {scx}, objects {xs:?}, cleared at {at}\n{table}"
                );
            }
        }
    }
}

/// The objects' enable written at each dot of mode 3, each way, against
/// objects at each X near the lead-in and some past it, for each SCX: where
/// the netlist's mode 3 does not stop a dot after ceres draws the line, by
/// how much, against where the write fell from ceres's decision to fetch
/// the nearest object (`mode3-writes.md`, step 2).
#[test]
#[ignore = "a measurement for mode3-writes.md: prints where the two part"]
#[expect(
    clippy::print_stdout,
    reason = "a measurement: its table is its output"
)]
fn objects_enable_written_in_mode3() {
    use std::collections::BTreeMap;
    let mut kinds: BTreeMap<(&str, bool, i64, i64), u32> = BTreeMap::new();
    let mut examples: BTreeMap<(&str, bool, i64, i64), String> = BTreeMap::new();
    let (mut lines, mut parted) = (0_u32, 0_u32);
    for scx in 0..8 {
        for x in (0..=24_u8).chain([40, 80, 159, 160, 166, 167]) {
            for xs in [vec![x], vec![x, x], vec![x, x.saturating_add(1)]] {
                let line = Line {
                    scx,
                    wx: None,
                    objects: &xs,
                };
                // The line with the objects on, unwritten: its length bounds
                // the dots to try, and its decisions place the writes.
                let (on, decided, on_table) = objects_written(&line, true, u32::MAX);
                assert_eq!(on.late(), 0, "SCX {scx}, objects {xs:?}\n{on_table}");
                let (off, _, off_table) = objects_written(&line, false, u32::MAX);
                assert_eq!(off.late(), 0, "SCX {scx}, objects {xs:?} off\n{off_table}");
                for from in [true, false] {
                    for at in 3..=off.drawn.max(decided.last().copied().unwrap_or(0) + 20) {
                        lines += 1;
                        let (written, _, _) = objects_written(&line, from, at);
                        if written.late() != 0 {
                            parted += 1;
                            // From the nearest decision at or before the write
                            // (or the first, if none is).
                            let near = decided
                                .iter()
                                .rev()
                                .find(|&&d| d <= at)
                                .or_else(|| decided.first())
                                .copied()
                                .unwrap_or(0);
                            let place = match x {
                                0..8 => "lead-in",
                                8..160 => "line",
                                _ => "end",
                            };
                            let key =
                                (place, from, i64::from(at) - i64::from(near), written.late());
                            *kinds.entry(key).or_default() += 1;
                            examples
                                .entry(key)
                                .or_insert_with(|| format!("SCX {scx} objects {xs:?} at dot {at}"));
                        }
                    }
                }
            }
        }
    }
    std::println!("{lines} lines written, {parted} parted");
    std::println!("object  write  from-decision  netlist-late(half dots)  lines  example");
    for (key, n) in &kinds {
        let (place, from, off, late) = *key;
        std::println!(
            "{place:7} {:6} {off:13} {late:24} {n:6}  {}",
            if from { "clear" } else { "set" },
            examples[key]
        );
    }
}

/// A line's walk with OAM's latches followed.
#[derive(Clone)]
struct Latched {
    w: Walk,
    s: Latching,
}

impl Latched {
    /// The line after its loop's first dot, its objects on.
    fn start(line: &Line<'_>) -> Self {
        let mut w = Walk::start(line);
        let mut ids = [None; SLOTS];
        for (id, slot) in (0..).zip(ids.iter_mut().take(line.objects.len())) {
            *slot = Some(id);
        }
        let mut s = Latching {
            ids,
            lines: 39,
            taken: 0xEE,
            read: 0xEE,
            named: true,
        };
        let reads = keeping(&w.l);
        let (rising, falling) = (inputs(&w.l, true), inputs(&w.l, false));
        let before = Before::of(&w.l);
        latch_first_dot(
            &mut w.l, &mut w.net, &mut s, line.scx, reads, rising, falling,
        );
        w.g = Ghost {
            age: 0,
            ..Ghost::at_rest(&w.l.mode3.run.bg)
        }
        .after(before, &w.l.sleep(), &w.l.mode3.run);
        Self { w, s }
    }

    fn drawn(&self) -> bool {
        matches!(self.w.l.sleep().state, State::HBlankStart)
    }

    /// A dot, the netlist's objects' enable `on` in both its edges.
    fn dot(&mut self, on: bool) {
        let (w, s) = (&mut self.w, &mut self.s);
        let with = |mut i: EdgeInputs| {
            i.lcdc = if on {
                i.lcdc | LCDC_OBJ_EN
            } else {
                i.lcdc & !LCDC_OBJ_EN
            };
            i
        };
        let reads = keeping(&w.l);
        let (rising, falling) = (with(inputs(&w.l, true)), with(inputs(&w.l, false)));
        let (before, scx) = (Before::of(&w.l), w.l.mixer_scx);
        latch_dot(&mut w.l, &mut w.net, s, scx, reads, rising, falling);
        w.g = w.g.after(before, &w.l.sleep(), &w.l.mode3.run);
    }

    /// The write that aborts ceres's fetch lands, `early` or with the rest,
    /// and the netlist's latch takes it two dots later, or one: the two stay
    /// related to the line's end, their latches too. False if the relation
    /// leaves the write out (`abort_ok`: near the window's start, or the
    /// line's end).
    fn aborted(mut self, early: bool, line: &Line<'_>) -> bool {
        let at = signed(self.w.l.mode3.run.bg.position);
        self.w.g = land_clear(&mut self.w.l, self.w.g, early);
        if !abort_ok(&self.w.l, self.w.g) {
            return false;
        }
        let mut on = if early { 2 } else { 1 };
        loop {
            let drawn = self.drawn();
            assert!(
                (drawn || self.w.related())
                    && abort_ok(&self.w.l, self.w.g)
                    && latch_related(&self.w.l, &self.w.net, &self.s, self.w.g),
                "SCX {}, WX {:?}, objects {:?}, aborted at {at} (early: {early}): apart at {}",
                line.scx,
                line.wx,
                line.objects,
                signed(self.w.l.mode3.run.bg.position)
            );
            self.dot(on > 0);
            on = if on > 0 { on - 1 } else { 0 };
            if drawn {
                assert_eq!(self.s.taken, self.s.read);
                return true;
            }
        }
    }
}

/// The objects turned off at each dot of each object's fetch in which the
/// write aborts it (`relation::clearing_taken`): the netlist's own fetch runs
/// on, and the two pipelines and OAM's latches stay related while it does, and
/// to the line's end. As many writes as here are followed, and left out: near
/// the line's end, and, the window on, near its start or with an object at X 0
/// to 7 (`relation::abort_ok`).
#[test]
fn aborted_fetches_stay_related() {
    let sets: [&[u8]; 24] = [
        &[0],
        &[3],
        &[7],
        &[0, 0],
        &[0, 8],
        &[1, 2, 3],
        &[5, 5, 9],
        &[8],
        &[8, 8, 8],
        &[8, 9],
        &[12, 13],
        &[14],
        &[15],
        &[16],
        &[17, 18, 19, 20],
        &[24, 24],
        &[31, 32, 33],
        &[41, 47, 60],
        &[50, 50, 50, 51],
        &[80, 90],
        &[100, 101, 102],
        &[140, 150, 158],
        &[160, 166],
        &[167],
    ];
    let wxs = [
        None,
        Some(0),
        Some(3),
        Some(7),
        Some(45),
        Some(100),
        Some(165),
    ];
    // The writes followed and left out, by the window's X.
    let count = |scx| {
        wxs.map(|wx| {
            let (mut followed, mut left_out) = (0, 0);
            for objects in sets {
                // The window at WX 0 leaves out the objects at X 0 to 7.
                if wx == Some(0) && objects[0] < 8 {
                    continue;
                }
                let line = Line { scx, wx, objects };
                let mut all = Latched::start(&line);
                // Whether the write's early landing, a dot before, took the
                // clear: then its landing with the rest aborts nothing.
                let mut taken = true;
                while !all.drawn() {
                    let run = &all.w.l.mode3.run;
                    let fetching = run.fetching_object;
                    let late = fetching && run.object_just_decided && !taken;
                    taken = fetching || run.bg.position == 0;
                    for (early, aborts) in [(true, fetching), (false, late)] {
                        if aborts && all.clone().aborted(early, &line) {
                            followed += 1;
                        } else if aborts {
                            left_out += 1;
                        }
                    }
                    all.dot(true);
                }
            }
            (followed, left_out)
        })
    };
    let mut counts = [(0, 0); 7];
    std::thread::scope(|t| {
        for run in [0, 1, 2, 3, 4, 5, 6, 7].map(|scx| t.spawn(move || count(scx))) {
            for (all, (followed, left_out)) in counts.iter_mut().zip(run.join().unwrap()) {
                all.0 += followed;
                all.1 += left_out;
            }
        }
    });
    let expected = [
        (2738, 252),
        (1903, 249),
        (1936, 1072),
        (1944, 1350),
        (1857, 1226),
        (1864, 1250),
        (1927, 1153),
    ];
    assert_eq!(counts, expected);
}

/// A write of one of the window's registers in mode 3.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
enum WindowWrite {
    /// LCDC's window bit cleared, or set where WY matched already.
    Off,
    On,
    /// The window bit set where WY is the line's: the match follows.
    OnMatches,
    /// WY written the line's, the window on.
    WyMatches,
    /// WX written, the window on.
    Wx(u8),
}

/// How a line with the window written ended.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct WindowEnd {
    end: LineEnd,
    /// The window's starts on each side.
    starts: (u32, u32),
    /// Ceres's position (WX's scale) less WX, as the access lands.
    from_wx: i16,
    /// The window had started in ceres then.
    started: bool,
}

/// The line with `write`, whose access is before ceres's dot `at` (3 or more):
/// LCDC lands a dot before it, with a landing of its early bits before that,
/// and WX at it, landing for a dot (`cpu_bus::write`); the netlist's latches
/// take all three as that dot's first edge comes (`mapping-render-registers`).
/// WY's match, on both, is made in the M-cycle's middle: seen two dots on.
/// `each` sees the two after each dot up to ceres's last.
fn window_written(
    line: &Line<'_>,
    write: WindowWrite,
    at: u32,
    mut each: impl FnMut(&Walk),
) -> WindowEnd {
    use WindowWrite::{Off, On, OnMatches, Wx, WyMatches};
    let mut w = Walk::start(line);
    w.l.window_enabled = !matches!(write, On | OnMatches);
    w.l.wy_triggered = !matches!(write, OnMatches | WyMatches);
    w.net.wy_latch = w.l.wy_triggered;
    w.net.inputs.lcdc = inputs(&w.l, false).lcdc;
    let unstarted = w.l.mode3.run.window.line;
    w.first_dot();
    let (mut drawn, mut stopped) = (None, None);
    // At WX 0 ceres's window starts in the first dot.
    let mut starts = (u32::from(w.l.mode3.run.window.line != unstarted), 0);
    let (mut from_wx, mut started) = (0, false);
    let mut net_on = w.l.window_enabled;
    while drawn.is_none() || stopped.is_none() {
        assert!(w.dot < 1000, "the line does not end");
        let next = w.dot + 1;
        let lcdc = matches!(write, Off | On | OnMatches);
        if lcdc && next + 2 == at {
            w.l.mode3.run.lcdc_landed_early();
        }
        if lcdc && next + 1 == at {
            w.l.window_enabled = write != Off;
            if write == Off {
                w.l.mode3.run.note_window_disable();
            }
        }
        if next == at {
            from_wx = signed(w.l.mode3.run.bg.position) + 7 - i16::from(w.l.wx);
            started = w.l.mode3.run.window.wx_triggered;
            net_on = w.l.window_enabled;
            if let Wx(wx) = write {
                w.l.wx = wx;
            }
        }
        w.l.writes.wx_just_changed = next == at && matches!(write, Wx(_));
        if next == at + 2 && matches!(write, OnMatches | WyMatches) {
            w.l.wy_triggered = true;
            w.net.sary = true;
            w.net.wy_latch = true;
        }
        let before = Before::of(&w.l);
        let window = w.l.mode3.run.window.line;
        if drawn.is_none() {
            let reads = keeping(&w.l);
            ceres_dot(&mut w.l, reads);
        }
        starts.0 += u32::from(w.l.mode3.run.window.line != window);
        for clk in [true, false] {
            let mut i = inputs(&w.l, clk);
            i.lcdc = if net_on {
                i.lcdc | LCDC_WIN_EN
            } else {
                i.lcdc & !LCDC_WIN_EN
            };
            if next == at
                && let Wx(wx) = write
            {
                (i.addr, i.data, i.cpu_wr_sync) = (0xFF4B, wx, clk);
            }
            let inside = w.net.in_window;
            w.net.edge(i);
            starts.1 += u32::from(!inside && w.net.in_window);
            if stopped.is_none() && w.net.stop_mode3() {
                stopped = Some(2 * next + u32::from(!clk));
            }
        }
        w.g = w.g.after(before, &w.l.sleep(), &w.l.mode3.run);
        w.dot += 1;
        if drawn.is_none() {
            each(&w);
        }
        if drawn.is_none() && matches!(w.l.sleep().state, State::HBlankStart) {
            drawn = Some(w.dot);
        }
    }
    let end = LineEnd {
        drawn: drawn.unwrap_or(0),
        stopped: stopped.unwrap_or(0),
    };
    WindowEnd {
        end,
        starts,
        from_wx,
        started,
    }
}

/// Where the two sides part on a line with the window written: the write, the
/// window started, where from WX, the netlist's lateness, and the starts ceres
/// has more.
type Parting = (&'static str, bool, i16, i64, i64);

/// The lines written, those whose ends part, those whose starts alone do, and
/// the kinds of parting with an example of each.
#[derive(Default)]
struct Partings {
    lines: std::collections::BTreeMap<&'static str, (u32, u32, u32)>,
    kinds: std::collections::BTreeMap<Parting, (u32, String)>,
}

impl Partings {
    /// Each write of `line`, at each dot.
    fn of(&mut self, line: &Line<'_>, wxs: &[u8]) {
        let writes = [
            WindowWrite::Off,
            WindowWrite::On,
            WindowWrite::OnMatches,
            WindowWrite::WyMatches,
        ];
        let moved = wxs.iter().filter(|&&to| Some(to) != line.wx);
        for write in writes
            .into_iter()
            .chain(moved.map(|&to| WindowWrite::Wx(to)))
        {
            let name = match write {
                WindowWrite::Off => "off",
                WindowWrite::On => "on",
                WindowWrite::OnMatches => "on+match",
                WindowWrite::WyMatches => "wy",
                WindowWrite::Wx(_) => "wx",
            };
            // The CPU's accesses fall before one dot of four.
            for at in (4..).step_by(4) {
                let e = window_written(line, write, at, |_| {});
                if at > e.end.drawn {
                    break;
                }
                let late = e.end.late();
                let more = i64::from(e.starts.0) - i64::from(e.starts.1);
                let n = self.lines.entry(name).or_default();
                n.0 += 1;
                n.1 += u32::from(late != 0);
                n.2 += u32::from(late == 0 && more != 0);
                if late != 0 || more != 0 {
                    let key = (name, e.started, e.from_wx.clamp(-9, 12), late, more);
                    let kind = self.kinds.entry(key).or_insert_with(|| {
                        (
                            0,
                            format!(
                                "SCX {} WX {:?} {:?} {write:?} at {at}",
                                line.scx, line.wx, line.objects
                            ),
                        )
                    });
                    kind.0 += 1;
                }
            }
        }
    }

    fn add(&mut self, other: Self) {
        for (name, (all, ends, starts)) in other.lines {
            let n = self.lines.entry(name).or_default();
            *n = (n.0 + all, n.1 + ends, n.2 + starts);
        }
        for (key, (n, example)) in other.kinds {
            self.kinds.entry(key).or_insert((0, example)).0 += n;
        }
    }
}

/// The window's registers written at each dot of mode 3: where the line's end
/// or the window's starts part, by where the write fell from WX
/// (`mode3-writes.md`, the window's part). A thread for each SCX and objects.
#[test]
#[ignore = "a measurement for mode3-writes.md: prints where the two part"]
#[expect(
    clippy::print_stdout,
    reason = "a measurement: its table is its output"
)]
fn window_written_in_mode3() {
    let wxs = [0_u8, 1, 3, 6, 7, 8, 12, 15, 40, 100, 159, 164, 165, 166];
    let mut all = Partings::default();
    std::thread::scope(|threads| {
        let mut parts = Vec::new();
        for scx in 0..8 {
            for objects in [&[][..], &[20], &[60, 61]] {
                parts.push(threads.spawn(move || {
                    let mut part = Partings::default();
                    for wx in wxs.map(Some) {
                        part.of(&Line { scx, wx, objects }, &wxs);
                    }
                    part
                }));
            }
        }
        for part in parts {
            all.add(part.join().expect("a part"));
        }
    });
    std::println!(
        "write (lines, ends apart, starts alone apart): {:?}",
        all.lines
    );
    for ((name, started, far, late, more), (n, example)) in &all.kinds {
        std::println!(
            "{name:9} {started:5} from {far:3} late {late:4} starts {more:2} {n:6}  {example}"
        );
    }
}

/// The window's registers written so that it is on with WX behind the pixels
/// (`WindowPhase::Passed`), by the state before the write: neither side starts
/// it, the two are related from the first dot that has the write on both to the
/// line's end, and the ends are alike.
#[test]
fn window_past_wx_stays_related() {
    let mut taken = 0;
    std::thread::scope(|threads| {
        let walks: Vec<_> = (0..8)
            .map(|scx| threads.spawn(move || past_wx_written(scx)))
            .collect();
        for walk in walks {
            taken += walk.join().expect("the lines stay related");
        }
    });
    assert!(taken > 20_000, "{taken} writes taken");
}

/// `window_past_wx_stays_related` at an SCX: the writes taken.
fn past_wx_written(scx: u8) -> u32 {
    let wxs = [0_u8, 1, 7, 12, 40, 165];
    let mut taken = 0;
    for wx in wxs {
        for objects in [&[][..], &[20], &[60, 61], &[100, 100, 104]] {
            let line = Line {
                scx,
                wx: Some(wx),
                objects,
            };
            let writes = [
                WindowWrite::On,
                WindowWrite::OnMatches,
                WindowWrite::WyMatches,
            ];
            let moved = wxs.into_iter().filter(|&to| to != wx);
            for write in writes.into_iter().chain(moved.map(WindowWrite::Wx)) {
                // The last dot before ceres has the write, and the first after
                // both have.
                let (lands, seen) = match write {
                    WindowWrite::OnMatches | WindowWrite::WyMatches => (1, 2),
                    WindowWrite::Wx(_) => (-1, 1),
                    WindowWrite::On | WindowWrite::Off => (-2, 1),
                };
                for at in (4..180_u32).step_by(4) {
                    let before = at.saturating_add_signed(lands);
                    let to = if let WindowWrite::Wx(to) = write {
                        to
                    } else {
                        wx
                    };
                    let (mut behind, mut passed) = (false, false);
                    let mut apart = None;
                    let e = window_written(&line, write, at, |w| {
                        if w.dot == before {
                            behind = w.g.window == 0
                                && !w.l.mode3.run.window.wx_triggered
                                && signed(w.l.mode3.run.bg.position) + 6 > i16::from(to);
                        }
                        if w.dot == at + seen {
                            passed = matches!(window_phase(&w.l, w.g), WindowPhase::Passed);
                        }
                        if w.dot >= at + seen && apart.is_none() && !w.related() {
                            apart = Some(w.dot);
                        }
                    });
                    if !behind || at + seen > e.end.drawn {
                        continue;
                    }
                    taken += 1;
                    assert!(
                        passed && apart.is_none() && e.end.late() == 0,
                        "SCX {scx}, WX {wx}, {objects:?}, {write:?} at {at}: passed {passed}, \
                         apart at {apart:?}, late {}",
                        e.end.late()
                    );
                }
            }
        }
    }
    taken
}

/// WX moved at each dot of a line, with the window on, to each value the window
/// is clear of, and off, to any (`clear_of_wx`): the pair stays related
/// (`relation::moving_wx_agrees`), and through the dot that brings the write to
/// the netlist's latch.
#[test]
fn wx_moved_stays_related() {
    let mut taken = 0;
    std::thread::scope(|threads| {
        let walks: Vec<_> = (0..8)
            .map(|scx| threads.spawn(move || wx_moved(scx)))
            .collect();
        for walk in walks {
            taken += walk.join().expect("the pair stays related");
        }
    });
    assert!(taken > 100_000, "{taken} moves taken");
}

/// `wx_moved_stays_related` at an SCX: the moves taken.
fn wx_moved(scx: u8) -> u32 {
    let mut taken = 0;
    let on = [0_u8, 1, 6, 7, 8, 12, 20, 40, 165].map(Some);
    for wx in on.into_iter().chain([None]) {
        for objects in [&[][..], &[0], &[1, 5], &[8], &[12, 13], &[60, 61], &[160]] {
            // Left out: `objects_ok`.
            if wx == Some(0) && objects.first().is_some_and(|&x| x < 8) {
                continue;
            }
            let mut w = Walk::start(&Line { scx, wx, objects });
            w.first_dot();
            while !matches!(w.l.sleep().state, State::HBlankStart) {
                let related = w.related();
                for to in 0..=165 {
                    if !related || !clear_of_wx(&w.l, &w.net, w.g, to) {
                        continue;
                    }
                    taken += 1;
                    let (mut l, mut net) = (w.l.clone(), w.net.clone());
                    let moved = moving_wx_agrees(&mut l, &net, w.g, to);
                    // No strobe rises as the netlist's dot clock starts
                    // (`strobe_misses_start`).
                    let starts = net.fetcher.pory && !net.fetcher.started;
                    // The netlist's latch takes it with the next dot's edges.
                    let strobe = |clk| EdgeInputs {
                        cpu_wr_sync: true,
                        addr: WX,
                        data: to,
                        ..inputs(&l, clk)
                    };
                    let (rising, falling) = (strobe(true), strobe(false));
                    let (reads, scx_now) = (keeping(&l), l.mixer_scx);
                    let steps = step_agrees(&mut l, &mut net, w.g, scx_now, reads, rising, falling);
                    assert!(
                        moved && steps && (starts || net.wx == to),
                        "SCX {scx}, WX {wx:?} to {to}, {objects:?} at dot {}, position {}: \
                         moved {moved}, steps {steps}",
                        w.dot,
                        signed(w.l.mode3.run.bg.position)
                    );
                }
                w.dot();
            }
        }
    }
    taken
}
