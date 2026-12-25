//! The CPU's writes and the quiet inputs the relation takes.

#[cfg_attr(
    not(test),
    expect(clippy::wildcard_imports, reason = "the check's parts share its items")
)]
use super::*;

/// The netlist's inputs in mode 3: no reset, no line start, the scan
/// stopped (CENO low), the objects and the window on or off as ceres has
/// them; with the window on, not in VBlank.
pub(crate) const fn quiet(i: &EdgeInputs, l: &Mode3Loop) -> bool {
    quiet_but_objects(i, l) & objects_as(i, l)
}

/// The netlist has the objects on or off as ceres does.
pub(super) const fn objects_as(i: &EdgeInputs, l: &Mode3Loop) -> bool {
    (i.lcdc & LCDC_OBJ_EN != 0) == l.objects_enabled
}

/// The netlist has the objects on or off as ceres does, or still on in the
/// dots before its latch takes the write that turned them off.
pub(super) const fn objects_lag(i: &EdgeInputs, l: &Mode3Loop, g: Ghost) -> bool {
    (i.lcdc & LCDC_OBJ_EN != 0) == l.objects_enabled | (g.lag >= 2)
}

/// SCX holds while the netlist's latch lags a write of LCDC: the CPU writes
/// one register in an M-cycle, and the lag ends in the next one's first dot.
pub(super) const fn scx_holds(l: &Mode3Loop, g: Ghost, mixer_scx: u8, rising: &EdgeInputs) -> bool {
    (g.lag == 0) | (mixer_scx & 7 == l.mixer_scx & 7) & !strobes_scx(rising)
}

/// `quiet` but for the objects' bit.
pub(super) const fn quiet_but_objects(i: &EdgeInputs, l: &Mode3Loop) -> bool {
    !i.ppu_reset
        & !i.hard_reset
        & !i.line_start
        & !i.stop_scan
        & !i.ceno
        & ((i.lcdc & LCDC_WIN_EN != 0) == l.window_enabled)
        & (!window_live(l) | !i.mode1)
}

/// The CPU strobes SCX's address in this edge.
pub(super) const fn strobes_scx(i: &EdgeInputs) -> bool {
    i.cpu_wr_sync & (i.addr == SCX)
}

/// The CPU strobes WX's address in this edge.
pub(super) const fn strobes_wx(i: &EdgeInputs) -> bool {
    i.cpu_wr_sync & (i.addr == WX)
}

/// A write strobe that rises while the bus is on `register`'s address keeps it
/// there (the edge before the strobe carries SCX's address, and 0xFF).
pub(super) const fn keeps_address(before: &EdgeInputs, now: &EdgeInputs, register: u16) -> bool {
    !(now.cpu_wr_sync & !before.cpu_wr_sync & (before.addr == register)) | (now.addr == register)
}

/// The write strobe does not rise with the dot's first edge where the
/// netlist's dot clock starts (POKY rises with PYGO, in ceres's third dot of
/// the line, at h = 167): the strobes rise at h = 1 (mod 8).
pub(super) const fn strobe_misses_start(net: &NetPipeline, rising: &EdgeInputs) -> bool {
    !(net.mode3
        & net.fetcher.pory
        & !net.fetcher.started
        & rising.cpu_wr_sync
        & !net.inputs.cpu_wr_sync)
}

/// The CPU writes SCX's low bits with `scx`'s in a dot's edges, if at all:
/// while it strobes SCX's address the data bus carries them, and if they are
/// not the latch's, the strobe comes with the dot's first edge.
pub(crate) const fn writes(
    net: &NetPipeline,
    rising: &EdgeInputs,
    falling: &EdgeInputs,
    scx: u8,
) -> bool {
    strobe_misses_start(net, rising)
        & (!strobes_scx(rising) | (rising.data & 7 == scx & 7))
        & (!strobes_scx(falling) | (falling.data & 7 == scx & 7))
        & keeps_address(&net.inputs, rising, SCX)
        & keeps_address(rising, falling, SCX)
        & ((net.scx & 7 == scx & 7) | strobes_scx(rising))
}

/// SCX's latch holds what the last edge strobed into it.
pub(super) const fn latch_holds(net: &NetPipeline) -> bool {
    !strobes_scx(&net.inputs) | (net.inputs.data == net.scx)
}

/// WX's latch holds what the last edge strobed into it.
pub(super) const fn wx_latch_holds(net: &NetPipeline) -> bool {
    !strobes_wx(&net.inputs) | (net.inputs.data == net.wx)
}
