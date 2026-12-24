//! The netlist's pipeline outside mode 3: from mode 3's end, through HBlank
//! (and VBlank), the next line's scan and mode 3's rise, to `before_start`
//! at `h = 162`.
//!
//! Outside mode 3 the pipeline does not follow ceres: it rests. Mode 3's
//! fall (XYMU, through VOGA a rising edge after the stop) clears the
//! fetcher's flip-flops, the fine scroll and the sprite fetch's mode 3
//! steps, and nothing sets them again before the scan's stop
//! (`hblank_rest`); the line's start (the scan's `line_start`) clears the
//! pixel counter, VOGA, the window and the sprites fetched, and restarts
//! the sprite fetch's steps, which count up to their last by `h = 5`; the
//! scan's stop at `h = 154` raises mode 3, and the first fetch's count
//! reaches 4 by `h = 162` (`pipe_at`, an exact shape at each edge of the
//! scan, measured on NetChip's runs of the test ROMs and proved here edge by
//! edge). What the pipeline takes from the scan is its `line_start`,
//! `stop_scan` and `ceno` (`scan_inputs`: their edges, which the scan's
//! claims show it gives, `objects::relation::outputs_at`), and the clock;
//! LCDC, LY, hclk, VBlank and the CPU's bus are free. SCX's, WY's and WX's
//! latches, the window's WY match and line counter, and the sprite store's
//! X are left as they are: `before_start` carries them over.
//!
//! The window's WY match (SARY, REJO) is followed apart, with WY and LCDC's
//! window bit held and LY and hclk on the line's timing: the frame's match
//! between lines (`frame_window`, from mode 3's end through HBlank), and
//! through the scan the line's added at hclk's first rise (`window_at`), as
//! ceres's `wy_triggered` at its loop's start.

#[cfg_attr(
    not(test),
    expect(clippy::wildcard_imports, reason = "the check's parts share its items")
)]
use super::*;

/// What the pipeline takes in an edge besides the scan and the clock: LCDC,
/// LY, hclk, VBlank and the CPU's bus.
#[derive(Clone, Copy)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
pub(crate) struct Free {
    pub lcdc: u8,
    pub ly: u8,
    pub hclk: bool,
    pub mode1: bool,
    pub cpu_wr_sync: bool,
    pub addr: u16,
    pub data: u8,
}

/// The fetcher's count is three flip-flops.
const COUNT_MAX: u8 = 7;

/// What mode 3's fall clears, and nothing outside mode 3 sets: XYMU low,
/// the fetcher's flip-flops (but its count), the fine scroll (its count at
/// 0, ROXY discarding) and the sprite fetch's mode 3 steps (its step
/// counter, three flip-flops, at most at its last).
const fn out_of_mode3(p: &NetPipeline) -> bool {
    let f = &p.fetcher;
    !p.mode3
        & (f.count <= COUNT_MAX)
        & !f.lyzu
        & !f.nyka
        & !f.pory
        & !f.pygo
        & !f.started
        & (p.fine == 0)
        & !p.puxa
        & !p.nyze
        & p.discard
        & !p.ryfa
        & !p.rene
        & (p.sprite.step <= SPRITE_DONE)
        & !p.sprite.tobu
        & !p.sprite.vonu
}

/// The inputs outside the scan's start and stop: no reset, no line start,
/// the scan not stopping.
const fn idle_inputs(i: &EdgeInputs) -> bool {
    !i.ppu_reset & !i.hard_reset & !i.line_start & !i.stop_scan
}

/// The window outside mode 3: no WX match (PYCO, NUNU), its first tile not
/// fetched (RYDY, SOVY), and NOPA following PYNU: nothing clocks it but the
/// clock, and PYNU only falls (at the line's start or with LCDC's bit 5).
const fn window_rests(p: &NetPipeline) -> bool {
    !p.pyco & !p.nunu & !p.rydy & !p.sovy & (!p.in_window | p.nopa)
}

/// The pipeline in HBlank and VBlank: out of mode 3, the window resting,
/// the inputs idle.
pub(crate) const fn hblank_rest(p: &NetPipeline) -> bool {
    out_of_mode3(p) & window_rests(p) & idle_inputs(&p.inputs)
}

/// What the line's start clears: the pixel counter, VOGA, the window's
/// flip-flops (but NOPA, which follows PYNU at the next rise) and column
/// counter, the sprites fetched.
const fn line_cleared(p: &NetPipeline) -> bool {
    !p.voga
        & (p.px == 0)
        & !p.pyco
        & !p.nunu
        & !p.in_window
        & (p.win_x == 0)
        & !p.rydy
        & !p.sovy
        & (p.fetched == 0)
}

/// The sprite fetch's steps from the line's start (`h = -6`, where the
/// scan's `line_start` resets them) to their last at `h = 5`: they count at
/// each rise of the clock once the line's start has fallen.
#[expect(
    clippy::cast_possible_truncation,
    clippy::cast_sign_loss,
    reason = "between -3 and 4, `h + 5` halved is 1 to 4"
)]
const fn lead_step(h: i32) -> u8 {
    if h <= -4 {
        0
    } else if h >= 5 {
        5
    } else {
        ((h + 5) >> 1) as u8
    }
}

/// The scan's outputs and the clock at the edge `h` of the scan: the
/// line's start over `-6` and `-5` (CATU before ANEL), the stop at `154`
/// (BYBA before DOBA), CENO from `-2` to `157`; the clock high at odd `h`.
pub(crate) const fn scan_inputs(h: i32, free: Free) -> EdgeInputs {
    EdgeInputs {
        clk: h % 2 != 0,
        ppu_reset: false,
        hard_reset: false,
        lcdc: free.lcdc,
        ly: free.ly,
        hclk: free.hclk,
        mode1: free.mode1,
        line_start: (h == -6) | (h == -5),
        stop_scan: h == 154,
        ceno: (h >= -2) & (h <= 157),
        cpu_wr_sync: free.cpu_wr_sync,
        addr: free.addr,
        data: free.data,
    }
}

/// `i` is as `scan_inputs` has it at `h`, whatever is free.
const fn inputs_at(i: &EdgeInputs, h: i32) -> bool {
    let free = Free {
        lcdc: i.lcdc,
        ly: i.ly,
        hclk: i.hclk,
        mode1: i.mode1,
        cpu_wr_sync: i.cpu_wr_sync,
        addr: i.addr,
        data: i.data,
    };
    let want = scan_inputs(h, free);
    (i.clk == want.clk)
        & (i.ppu_reset == want.ppu_reset)
        & (i.hard_reset == want.hard_reset)
        & (i.line_start == want.line_start)
        & (i.stop_scan == want.stop_scan)
        & (i.ceno == want.ceno)
}

/// The first fetch's count and LYZU from mode 3's rise (`h = 154`) to
/// `before_start` (`h = 162`): the stop clears the count, which then counts
/// at each fall of the clock, LYZU taking the count's low bit at each rise.
#[expect(
    clippy::cast_possible_truncation,
    clippy::cast_sign_loss,
    reason = "from 154 to 162, the count is 0 to 4"
)]
const fn rise_count(h: i32) -> u8 {
    ((h - 154) / 2) as u8
}

const fn rise_lyzu(h: i32) -> bool {
    (h == 157) | (h == 158) | (h == 161) | (h == 162)
}

/// The pipeline at the edge `h` of the scan, from the line's end (`-8`) to
/// `before_start` (`162`).
pub(crate) const fn pipe_at(p: &NetPipeline, h: i32) -> bool {
    let s = &p.sprite;
    if h <= -7 {
        hblank_rest(p)
    } else if h <= 153 {
        // NOPA follows PYNU at the first rise, `-5`, where SOBU falls (no X
        // matches outside mode 3) and the steps' reset with it. The steps
        // count; from `h = 6` at rest, TYFO taking the last step's low bit.
        let rest = (h < 6) | s.tyfo & !s.sobu & !s.suda & !s.seba;
        out_of_mode3(p)
            & line_cleared(p)
            & ((h == -6) | !p.nopa)
            & ((h == -6) | !s.sobu)
            & inputs_at(&p.inputs, h)
            & s.busy
            & (s.step == lead_step(h))
            & rest
    } else {
        let f = &p.fetcher;
        p.mode3
            & line_cleared(p)
            & !p.nopa
            & inputs_at(&p.inputs, h)
            & (f.count == rise_count(h))
            & (f.lyzu == rise_lyzu(h))
            & !f.nyka
            & !f.pory
            & !f.pygo
            & !f.started
            & (p.fine == 0)
            & !p.puxa
            & !p.nyze
            & p.discard
            & !p.ryfa
            & !p.rene
            & !s.sobu
            & !s.suda
            & (s.step == SPRITE_DONE)
            & s.busy
            & !s.tobu
            & !s.vonu
            & !s.seba
            & s.tyfo
    }
}

/// An edge of HBlank or VBlank: from `hblank_rest`, with no line start and
/// no stop, the pipeline rests.
pub(crate) const fn hblank_agrees(p: NetPipeline, i: EdgeInputs) -> bool {
    if !(hblank_rest(&p) & idle_inputs(&i)) {
        return true;
    }
    let mut p = p;
    p.edge(i);
    hblank_rest(&p)
}

/// The pipeline's inputs under the LCD's reset (LCDC's bit 7 clear), the
/// clock at `clk`: the reset, and the line's start, which the chip gives
/// render as the scan's or the reset's (`NetChip::step_render`); the scan,
/// reset, not stopping and out of CENO.
pub(crate) const fn reset_inputs(clk: bool, free: Free) -> EdgeInputs {
    EdgeInputs {
        clk,
        ppu_reset: true,
        hard_reset: false,
        lcdc: free.lcdc,
        ly: free.ly,
        hclk: free.hclk,
        mode1: free.mode1,
        line_start: true,
        stop_scan: false,
        ceno: false,
        cpu_wr_sync: free.cpu_wr_sync,
        addr: free.addr,
        data: free.data,
    }
}

/// The store's X latches all empty.
const fn xs_empty(xs: &[u8; SLOTS]) -> bool {
    let mut empty = true;
    let mut slot = 0;
    while slot < SLOTS {
        empty &= xs[slot] == NO_X;
        slot += 1;
    }
    empty
}

/// The pipeline as the LCD's reset holds it, from the line's shapes: out of
/// mode 3, what the line's start clears clear, the window's latches and
/// counters reset (SARY, REJO and its line, NOPA), the store's X empty, the
/// last edge the reset's and a fall; the sprite fetch's steps reset, TAKA
/// set, SEBA and TYFO clear. SOBU, clocked at a rise from the edge before,
/// clears at the next rise (TAKA set), and SUDA at the fall after it; SCX,
/// WY and WX and the fetcher's count are left as they are.
pub(crate) const fn reset_rest(p: &NetPipeline) -> bool {
    out_of_mode3(p)
        & line_cleared(p)
        & !p.sary
        & !p.wy_latch
        & (p.win_y == 0)
        & !p.nopa
        & xs_empty(&p.xs)
        & p.inputs.ppu_reset
        & p.inputs.line_start
        & !p.inputs.hard_reset
        & !p.inputs.stop_scan
        & !p.inputs.clk
        & (p.sprite.step == 0)
        & p.sprite.busy
        & !p.sprite.seba
        & !p.sprite.tyfo
}

/// Mode 3's end: from a pair related where ceres has drawn the line (its
/// `HBlankStart` runs in this dot), on inputs `step_agrees` takes, the
/// netlist's mode 3 stops at the dot's second edge (`step_agrees`), its
/// latch (XYMU) still set past the first; the next edge, the clock's rise,
/// takes VOGA and drops mode 3, and the pipeline rests.
pub(crate) fn end_agrees(
    l: &Mode3Loop,
    net: NetPipeline,
    g: Ghost,
    mixer_scx: u8,
    rising: EdgeInputs,
    falling: EdgeInputs,
    after: EdgeInputs,
) -> bool {
    if !(related(l, &net, g)
        & drawn(&l.sleep())
        & rising.clk
        & !falling.clk
        & quiet_but_objects(&rising, l)
        & quiet_but_objects(&falling, l)
        & objects_lag(&rising, l, g)
        & objects_lag(&falling, l, g)
        & writes(&net, &rising, &falling, l.mixer_scx)
        & (!l.window_enabled
            | window::holds_wx(&net.inputs, &rising) & window::holds_wx(&rising, &falling))
        & window::lead_in_matches(l, mixer_scx)
        & scx_holds(l, g, mixer_scx, &rising)
        & after.clk
        & idle_inputs(&after))
    {
        return true;
    }
    let mut net = net;
    net.edge(rising);
    // The latch still set past the dot's first edge: the stop, at its
    // second, ends mode 3 with it set.
    let held = net.mode3;
    net.edge(falling);
    net.edge(after);
    held & hblank_rest(&net)
}

/// An edge of the scan, `h + 1`, from the pipeline at `h`, with the scan's
/// outputs at `h + 1` and anything free: the pipeline is at `h + 1`; at
/// `162`, as `before_start` has it.
pub(crate) fn scan_agrees(p: NetPipeline, h: i32, free: Free) -> bool {
    if !((h >= -8) & (h <= 161) & pipe_at(&p, h)) {
        return true;
    }
    let mut p = p;
    p.edge(scan_inputs(h + 1, free));
    pipe_at(&p, h + 1) & ((h + 1 != 162) | (p == before_start(&p)))
}

/// Ceres's background as mode 3 leaves it: from a pair related where ceres
/// has drawn the line, `mode3_done`'s part in it (`end_line`, which
/// `ceres_dot` leaves out: the relation follows the loop, not what runs
/// after it) puts it at the lead-in's start, with no blank pixel inserted,
/// the FIFO sound, no object fetch aborted and no window tile being fetched,
/// as the next line's first dot takes it (`start_before`).
pub(crate) fn drawn_agrees(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    if !(related(l, net, g) & drawn(&l.sleep())) {
        return true;
    }
    let mut bg = l.mode3.run.bg.clone();
    _ = bg.end_line();
    (bg.position == pos(-16))
        & !bg.insert_blank
        & bg.fifo.sound()
        & !l.mode3.run.object_fetch_aborted
        & !l.mode3.run.objects_turned_on
        & !l.mode3.run.window.being_fetched
}

/// The store's X through the scan: from the pipeline at `h` (`-8` to
/// `162`) with its slots' X any (`xs`, as the scan's saves leave them,
/// `objects::relation::store_edge`), the pipeline is still as `pipe_at` has
/// it, and as `before_start` has it iff it was before the X changed; its
/// edge `h + 1` (`-6` to `162`; before, HBlank's fetched slots empty) empties
/// the slots at the line's start (`-6` and `-5`, and `-4`, whose edge starts with
/// it high) and keeps them otherwise.
pub(crate) fn scan_keeps_xs(p: NetPipeline, h: i32, free: Free, xs: [u8; SLOTS]) -> bool {
    if !((h >= -8) & (h <= 162) & pipe_at(&p, h)) {
        return true;
    }
    let saved = NetPipeline { xs, ..p };
    let mut after = saved;
    after.edge(scan_inputs(h + 1, free));
    let kept = if (h >= -7) & (h <= -5) {
        [NO_X; SLOTS]
    } else {
        xs
    };
    pipe_at(&saved, h)
        & ((p == before_start(&p)) == (saved == before_start(&saved)))
        & ((h <= -8) | (h == 162) | (after.xs == kept))
}

/// Ceres's window as mode 3 leaves it: from a pair related where ceres has
/// drawn the line, `mode3_done`'s part in it (`Window::line_done`, which
/// `ceres_dot` leaves out) leaves the line's flags at rest and the frame's
/// WY match as the phase has it (none with the window off, matched with it
/// on), as the state machine between lines takes them
/// (`proofs::window_rests` at `HBlankStart`).
pub(crate) fn drawn_window_agrees(l: &Mode3Loop, net: &NetPipeline, g: Ghost) -> bool {
    if !(related(l, net, g) & drawn(&l.sleep())) {
        return true;
    }
    let mut w = l.mode3.run.window.clone();
    w.line_done(false, l.wx, l.wy_triggered);
    !w.wx_triggered
        & !w.being_fetched
        & !w.started_after_line
        & !w.wx_166_interrupt_glitch
        & !l.writes.window_enable_pending
        & !w.wy_just_checked
        & !l.writes.wx_just_changed
        & !w.cgb_wx_glitch
        & !w.wx_166_carry
        & (l.wy_triggered == l.window_enabled)
}

/// WY's address.
const WY: u16 = 0xFF4A;

/// The line timing's hclk at the edge `h`: high in an M-cycle's second
/// half (`h = 4` to `7`, mod 8), so rising at H (`mapping-line-inputs`,
/// measured: ceres-netlist's `tests/render_edge.rs`).
pub(crate) const fn hclk_at(h: i32) -> bool {
    h.rem_euclid(8) >= 4
}

/// WY's latch matches `ly`, with LCDC's window bit as `i` has it: what SARY
/// takes at hclk's rise.
const fn wy_matches(p: &NetPipeline, i: &EdgeInputs, ly: u8) -> bool {
    (i.lcdc & LCDC_WIN_EN != 0) & (p.wy == ly)
}

/// An edge `now` after `before` holds what the window's WY match takes:
/// LY, LCDC's window bit and WY's latch (no write strobe on WY's address,
/// which changes a few nanoseconds after the strobe, `window::holds_wx`),
/// and no VBlank, which clears REJO.
const fn holds_wy(before: &EdgeInputs, now: &EdgeInputs) -> bool {
    (before.ly == now.ly)
        & ((before.lcdc ^ now.lcdc) & LCDC_WIN_EN == 0)
        & (!now.cpu_wr_sync | (before.addr != WY) & (now.addr != WY))
        & !before.mode1
        & !now.mode1
}

/// The window's WY match between lines, `f` the frame's (ceres's
/// `wy_triggered` as `proofs::window_rests` has it in HBlank): REJO is `f`,
/// SARY at most `f`, and so is the match on the line's LY, which SARY takes
/// at each rise of hclk.
pub(crate) const fn frame_window(p: &NetPipeline, f: bool) -> bool {
    (p.wy_latch == f) & (!p.sary | f) & (!wy_matches(p, &p.inputs, p.inputs.ly) | f)
}

/// An edge of HBlank holding LY, LCDC's window bit and WY: from
/// `hblank_rest` and `frame_window`, the window's WY match is still the
/// frame's.
pub(crate) const fn hblank_window_agrees(p: NetPipeline, i: EdgeInputs, f: bool) -> bool {
    if !(hblank_rest(&p) & idle_inputs(&i) & frame_window(&p, f) & holds_wy(&p.inputs, &i)) {
        return true;
    }
    let mut p = p;
    p.edge(i);
    frame_window(&p, f)
}

/// Mode 3's end, as `end_agrees` takes it, with the rise after it on a
/// visible line and LCDC's window bit as mode 3 had it: the window's WY
/// match is the frame's, matched with the window on, not with it off
/// (`window_agrees`'s phases).
pub(crate) fn end_window_agrees(
    l: &Mode3Loop,
    net: NetPipeline,
    g: Ghost,
    mixer_scx: u8,
    rising: EdgeInputs,
    falling: EdgeInputs,
    after: EdgeInputs,
) -> bool {
    if !(related(l, &net, g)
        & drawn(&l.sleep())
        & rising.clk
        & !falling.clk
        & quiet_but_objects(&rising, l)
        & quiet_but_objects(&falling, l)
        & objects_lag(&rising, l, g)
        & objects_lag(&falling, l, g)
        & writes(&net, &rising, &falling, l.mixer_scx)
        & (!l.window_enabled
            | window::holds_wx(&net.inputs, &rising) & window::holds_wx(&rising, &falling))
        & window::lead_in_matches(l, mixer_scx)
        & scx_holds(l, g, mixer_scx, &rising)
        & after.clk
        & idle_inputs(&after)
        & !after.mode1
        & ((after.lcdc & LCDC_WIN_EN != 0) == l.window_enabled))
    {
        return true;
    }
    let mut net = net;
    net.edge(rising);
    net.edge(falling);
    net.edge(after);
    frame_window(&net, l.window_enabled)
}

/// The window's WY match at the edge `h` of the scan (`-9`, the line before
/// LY steps, to `162`) on the line `line`, `f` the frame's before it: LY the
/// line's and hclk as `hclk_at` has it from `-8`; until hclk's first rise,
/// at `-4`, as between lines; from it, SARY the line's match and REJO the
/// frame's with it.
pub(crate) const fn window_at(p: &NetPipeline, h: i32, f: bool, line: u8) -> bool {
    let inputs = &p.inputs;
    let matched = wy_matches(p, inputs, line);
    let timed = (h == -9) | (inputs.ly == line) & (inputs.hclk == hclk_at(h));
    let latches = if h <= -5 {
        (p.wy_latch == f) & (!p.sary | f)
    } else {
        (p.sary == matched) & (p.wy_latch == f | matched)
    };
    timed & !inputs.mode1 & latches
}

/// An edge of the scan, `h + 1`, holding LCDC's window bit and WY, with LY
/// the line's and hclk as `hclk_at` has it: from the pipeline at `h`
/// (`pipe_at`) and the window's WY match at `h` (`window_at`), it is at
/// `h + 1`. At `162` REJO is the frame's match or the line's, as ceres's
/// `wy_triggered` (`proofs::window_rests` from the scan's start).
pub(crate) const fn scan_window_agrees(
    p: NetPipeline,
    h: i32,
    free: Free,
    f: bool,
    line: u8,
) -> bool {
    if !((h >= -9) & (h <= 161)) {
        return true;
    }
    let held = ((p.inputs.lcdc ^ free.lcdc) & LCDC_WIN_EN == 0)
        & (!free.cpu_wr_sync | (p.inputs.addr != WY) & (free.addr != WY))
        & !free.mode1
        & (free.ly == line)
        & (free.hclk == hclk_at(h + 1));
    if !(pipe_at(&p, h) & window_at(&p, h, f, line) & held) {
        return true;
    }
    let mut p = p;
    p.edge(scan_inputs(h + 1, free));
    window_at(&p, h + 1, f, line)
}

/// LCDC's window bit cleared in `i`.
pub(crate) const fn window_bit_cleared(i: EdgeInputs) -> EdgeInputs {
    EdgeInputs {
        lcdc: i.lcdc & !LCDC_WIN_EN,
        ..i
    }
}

/// The netlist's window on a line that does not match WY: no WY match in
/// the frame (SARY, REJO), not started, LY not WY.
pub(crate) const fn net_window_unmatched(net: &NetPipeline) -> bool {
    !net.sary & !net.wy_latch & window::net_window_waits(net) & (net.inputs.ly != net.wy)
}

/// An edge holding WY, with LY not WY: from the netlist's window unmatched
/// (`net_window_unmatched`), the pipeline steps as it does with LCDC's
/// window bit clear, in this edge's inputs and the last's, and stays
/// unmatched: in mode 3, a line with the window on and WY not matched yet
/// runs as with the window off (`window::window_agrees`'s off phase).
pub(crate) fn unmatched_edge_agrees(net: NetPipeline, i: EdgeInputs) -> bool {
    if !(net_window_unmatched(&net)
        & (net.sprite.step <= SPRITE_DONE)
        & (i.ly != net.wy)
        & !net.inputs.hard_reset
        & !i.hard_reset
        & (!i.cpu_wr_sync | (net.inputs.addr != WY) & (i.addr != WY)))
    {
        return true;
    }
    let mut on = net;
    on.edge(i);
    let mut off = NetPipeline {
        inputs: window_bit_cleared(net.inputs),
        ..net
    };
    off.edge(window_bit_cleared(i));
    let on_cleared = NetPipeline {
        inputs: window_bit_cleared(on.inputs),
        ..on
    };
    (on_cleared == off) & net_window_unmatched(&on)
}

/// The sprite fetch's steps on line 0 after the LCD is turned on, after its
/// edge `h`: they count at each rise once the reset has fallen (its first
/// rise, `1`, still takes the reset), up to their last at `11`.
#[expect(
    clippy::cast_possible_truncation,
    clippy::cast_sign_loss,
    reason = "between 3 and 10, `(h - 1) / 2` is 1 to 4"
)]
const fn first_step(h: i32) -> u8 {
    if h <= 2 {
        0
    } else if h >= 11 {
        SPRITE_DONE
    } else {
        ((h - 1) / 2) as u8
    }
}

/// TYFO on line 0 after its edge `h`: the steps' low bit at the last fall.
const fn first_tyfo(h: i32) -> bool {
    (h >= 4) & (first_step(h - (h & 1)) & 1 != 0)
}

/// The scan's outputs and the clock at the edge `h` of line 0 after the
/// LCD is turned on (`objects::relation::first_scan`'s): no line start, no
/// CENO, the stop at `158`; the clock high at odd `h`.
pub(crate) const fn first_inputs(h: i32, free: Free) -> EdgeInputs {
    EdgeInputs {
        clk: h % 2 != 0,
        ppu_reset: false,
        hard_reset: false,
        lcdc: free.lcdc,
        ly: free.ly,
        hclk: free.hclk,
        mode1: free.mode1,
        line_start: false,
        stop_scan: h == 158,
        ceno: false,
        cpu_wr_sync: free.cpu_wr_sync,
        addr: free.addr,
        data: free.data,
    }
}

/// `i` is as `first_inputs` has it at `h`, whatever is free.
const fn first_inputs_at(i: &EdgeInputs, h: i32) -> bool {
    (i.clk == (h % 2 != 0))
        & !i.ppu_reset
        & !i.hard_reset
        & !i.line_start
        & (i.stop_scan == (h == 158))
        & !i.ceno
}

/// The pipeline on line 0 after the LCD is turned on, after its edge `h`,
/// from the reset's (`0`, `reset_rest`) to `before_start` (`166`): as on a
/// visible line's scan (`pipe_at`), but from the reset rather than the
/// line's start, which clears the same, and with no line start, the steps
/// counting from the reset's fall and mode 3 rising at the scan's stop four
/// half dots later (`158`); the store's X empty (the scan saves nothing).
/// Measured on `NetChip`'s runs (ceres-netlist's `tests/first_line.rs`) and
/// proved edge by edge (`objects::relation::first_agrees`).
pub(crate) const fn first_pipe_at(p: &NetPipeline, h: i32) -> bool {
    let s = &p.sprite;
    if h <= 0 {
        reset_rest(p)
    } else if h <= 157 {
        out_of_mode3(p)
            & line_cleared(p)
            & !p.nopa
            & xs_empty(&p.xs)
            & first_inputs_at(&p.inputs, h)
            & !s.sobu
            & ((h == 1) | !s.suda)
            & s.busy
            & (s.step == first_step(h))
            & !s.seba
            & (s.tyfo == first_tyfo(h))
    } else {
        let f = &p.fetcher;
        p.mode3
            & line_cleared(p)
            & !p.nopa
            & xs_empty(&p.xs)
            & first_inputs_at(&p.inputs, h)
            & (f.count == rise_count(h - 4))
            & (f.lyzu == rise_lyzu(h - 4))
            & !f.nyka
            & !f.pory
            & !f.pygo
            & !f.started
            & (p.fine == 0)
            & !p.puxa
            & !p.nyze
            & p.discard
            & !p.ryfa
            & !p.rene
            & !s.sobu
            & !s.suda
            & (s.step == SPRITE_DONE)
            & s.busy
            & !s.tobu
            & !s.vonu
            & !s.seba
            & s.tyfo
    }
}
