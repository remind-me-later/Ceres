//! The PPU's dots from mode 3's end to the scan's first read: HBlank, the
//! line's end and the next line's start, as the scan's glue (`scan`) and
//! the mode 3 glue take the PPU around them.
//!
//! After the dot that ends mode 3 (`HBlankStart`'s, `drawn_*`), the state
//! machine runs at a half dot its own state fixes (`run_at`): in HBlank's
//! states the line's length counts it, `2 cfl - 15`, as it does in mode 3
//! and the scan's tail; `HBlankPalettesUnlock` sleeps the rest of the line
//! so that `LineEnd` runs at 893 (the next line's -19), and the next line's
//! start follows, `NextLine` at -15, `LineOamWriteLock` at -11, `LineLy`
//! at -9, `OamScanStart` at -7, and the search's first wait at -5, before
//! its first read at -3. Between dots the LCD timing's clock is the next
//! run's, less the dots slept to it (`hblank_at`): the line's clock
//! (`line_clock`), which on line 0 after the LCD is turned on is the clock
//! less the two half dots it runs ahead up to `LineEnd`'s resync. A dot of
//! these (`hblank_agrees`, the PPU's two units) leaves the next dot's start,
//! and the last the scan's first read with the model at its start
//! (`model_start`). What the line holds ready for mode 3 (`line_ready`)
//! these dots keep, as the scan's frame has it (`scan_frame`); that the
//! dot ending mode 3 leaves it is mode 3's relation's to give.
//!
//! The lines are visible lines but the last (`LINES - 1`, whose end is
//! VBlank's, `vblank`), the next line's start line 0's too (after VBlank),
//! the line short of the abort's length (no `LongLineEnd`).
//!
//! A dot does so beside any OAM DMA the PPU sees, which it leaves as it
//! was, as VBlank's do (`dma`): none of these dots reads OAM, the search's
//! first read being the scan's.
#![cfg_attr(
    not(kani),
    expect(
        dead_code,
        reason = "outside Kani, nothing runs the claims (Charon takes them)"
    )
)]
use {
    super::dma::{DmaSeen, put_dma, same_dma, seen_dma},
    super::{
        Any, Kept, LONGEST_LINE, after_dot, keeps, kept_of, latches_are, latches_of, line_clock,
        mode3_of,
        scan::{scan_at, scan_frame},
        ticked,
    },
    crate::{
        interrupts::Interrupts,
        ppu::{
            Ppu, Vram,
            display::{
                LINE_LENGTH, LINES, State,
                objects::OamLatches,
                objects::relation::{CeresSide, Line},
            },
        },
    },
};

/// The half dots of a line.
pub(crate) const LINE_H: i32 = 2 * LINE_LENGTH;

/// The half dot (of the line, 0 to 911) at which the state machine next
/// runs, from HBlank's states to the search's first wait; another state's
/// is none (-1).
pub(crate) const fn run_at(dmg: &Ppu) -> i32 {
    if (dmg.pace.cfl < 0) | (dmg.pace.cfl > LINE_LENGTH) {
        return -1;
    }
    match dmg.pace.state {
        State::HBlankHdma | State::HBlankPalettesUnlock => 2 * dmg.pace.cfl - 16,
        State::LineEnd => LINE_H - 20,
        State::NextLine => LINE_H - 16,
        State::LineOamWriteLock => LINE_H - 12,
        State::LineLy => LINE_H - 10,
        State::OamScanStart => LINE_H - 8,
        State::OamScanObject => LINE_H - 4,
        _ => -1,
    }
}

/// A dot's start from mode 3's end to the scan's first read: the state
/// machine in one of those states, at the clock its next run and sleep
/// put it, the line and its length as each takes them.
pub(crate) fn hblank_at(dmg: &Ppu) -> bool {
    hblank_line_at(dmg, dmg.d.current_line)
}

/// `hblank_at`, the line's end taken as `line`'s: VBlank's glue (`vblank`)
/// takes the last visible line's end, which runs as the others' do up to
/// `NextLine`, as the line before's.
pub(crate) fn hblank_line_at(dmg: &Ppu, line: u8) -> bool {
    if !scan_frame(dmg) {
        return false;
    }
    let pace = &dmg.pace;
    let m3 = &mode3_of(dmg).run;
    if (pace.wait < 1) | (pace.wait > LINE_LENGTH) {
        return false;
    }
    let run = run_at(dmg);
    // In HBlank the line's length is mode 3's, at most its longest and the
    // sleeps after it; from its end the line starts again.
    let hblank = matches!(pace.state, State::HBlankHdma | State::HBlankPalettesUnlock);
    // Each of HBlank's sleeps counts two dots. One Boolean expression: an
    // `if` whose arm is a comparison comes out of Aeneas as a proposition.
    let hdma = matches!(pace.state, State::HBlankHdma);
    let cfl_ok = (pace.cfl >= 0)
        & (pace.cfl <= LONGEST_LINE + 4)
        & (!hdma | (pace.cfl <= LONGEST_LINE + 2))
        & (hblank | (pace.cfl == 0));
    // The line is the one ending to `NextLine`'s run, and the next one's
    // from there (line 0's too, after VBlank).
    let ending = matches!(
        pace.state,
        State::HBlankHdma | State::HBlankPalettesUnlock | State::LineEnd | State::NextLine
    );
    let line_ok = (line < LINES) & (!ending | (line < LINES - 1));
    // The search's first wait: its index and list at their start.
    let lead = matches!(pace.state, State::OamScanObject);
    let lead_ok = !lead | ((pace.wait == 2) & (pace.scan_index == 0) & (m3.objs.count == 0));
    // On line 0 after the LCD is turned on, the clock runs ahead up to
    // `LineEnd`'s resync (`clock_lead`); from there it is the line's.
    let resynced = !matches!(
        pace.state,
        State::HBlankHdma | State::HBlankPalettesUnlock | State::LineEnd
    );
    let ahead_ok = dmg.d.line_clock_valid | (!resynced & (dmg.d.current_line == 0));
    let at = run - 2 * (pace.wait - 1);
    // `line_start` (`NextLine`'s) leaves no size change for the scan.
    let no_size_change = match pace.size_change {
        Some(_) => false,
        None => true,
    };
    (run >= 0)
        & (at >= 0)
        & (line_clock(dmg) == at)
        & ahead_ok
        & cfl_ok
        & line_ok
        & lead_ok
        & (ending | no_size_change)
        // The next line's from `NextLine`'s run on, which runs at `LINE_H - 16`.
        & (ending | (line_clock(dmg) >= LINE_H - 14))
        & !dmg.d.half_dot
}

/// The scan's model at its start: nothing read nor found, OAM's latches
/// the search's.
pub(crate) fn model_start(dmg: &Ppu) -> CeresSide {
    CeresSide {
        latches: OamLatches {
            y: dmg.d.oam_latches.y,
            x: 0,
        },
        read: 0,
        // Written out: Aeneas takes `[None; 10]` as a clone of `None`.
        first: [None, None, None, None, None, None, None, None, None, None],
        found: 0,
    }
}

/// What a dot from mode 3's end to the scan's first read starts from.
pub(crate) fn hblank_from(dmg: &Ppu) -> bool {
    hblank_at(dmg)
}

/// The states of the line's end before `NextLine`'s run, which goes on to
/// the next line.
pub(crate) const fn ends_line(state: State) -> bool {
    matches!(
        state,
        State::HBlankHdma | State::HBlankPalettesUnlock | State::LineEnd | State::NextLine
    )
}

/// A dot from mode 3's end to the scan's first read, the PPU's two units
/// (`run_display`): it leaves the next dot's start, or, from the search's
/// first wait, the scan's first read, the model at its start; the LCD
/// timing's clock two half dots on (the line's, `line_clock`: on line 0
/// after the LCD is turned on, `LineEnd`'s resync drops its lead), OAM's
/// latches, whose Y the scan's model starts from (`model_start`), held, the line
/// the next one once `NextLine` has run, and OAM as it was (`Kept`).
///
/// It does so beside any OAM DMA the PPU sees (`dma`), which it leaves as it
/// was: put in for the dot, what the PPU saw put back after it.
pub(crate) fn hblank_agrees(
    mut dmg: Ppu,
    vram: &Vram,
    mut ints: Interrupts,
    k: Any,
    dma: DmaSeen,
) -> (bool, Ppu) {
    let lead = matches!(dmg.pace.state, State::OamScanObject);
    let clock = line_clock(&dmg);
    let latches = latches_of(&dmg);
    let was = kept_of(&dmg, k);
    let ending = ends_line(dmg.pace.state);
    let held = seen_dma(&dmg);
    put_dma(&mut dmg, dma);
    dmg.run_display(vram, &mut ints);
    dmg.run_display(vram, &mut ints);
    let left = same_dma(seen_dma(&dmg), dma);
    put_dma(&mut dmg, held);
    let ok = if lead {
        scan_at(&dmg, &model_start(&dmg), -3)
    } else {
        hblank_at(&dmg)
    };
    let next = Kept {
        line: Line {
            ly: was.line.ly + u8::from(ending & !ends_line(dmg.pace.state)),
            tall: was.line.tall,
        },
        byte: was.byte,
        registers: was.registers,
        wy: was.wy,
        mixer_scx: was.mixer_scx,
    };
    let kept =
        ticked(&dmg, clock + 2) & latches_are(&dmg, latches) & keeps(&dmg, next, after_dot(k));
    (ok & kept & left, dmg)
}
