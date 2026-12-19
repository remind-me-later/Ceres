//! The CPU's locks on OAM, VRAM and the CGB palettes, and the OAM row the
//! object search accessed last, as functions of the state the state machine
//! sleeps in (`Pace::state`), the search's index, the model and the speed the
//! locks were set under: what `state.rs` sets at its transitions.

use super::{NO_ROW, bus::CpuAccess, state::State};

/// The CPU's locks while the state machine sleeps in `state`.
///
/// `index` is the object search's index (only the OAM scan states read it),
/// `cgb` the CGB model, `cgb_d` the CGB-D-or-later model and `double_speed`
/// the speed the locks were set under.
#[cfg_attr(
    not(test),
    expect(
        dead_code,
        reason = "Read once the locks become functions of the state (proof plan 10.3, step 2)"
    )
)]
#[expect(
    clippy::needless_bitwise_bool,
    reason = "Bitwise operators on bools, as the Aeneas translation expects"
)]
pub(crate) const fn locks(
    state: State,
    index: u8,
    cgb: bool,
    cgb_d: bool,
    double_speed: bool,
) -> CpuAccess {
    let s = double_speed;
    let d = cgb_d;
    // (oam_read, oam_write, vram_read, vram_write, palettes)
    let (oam_read, oam_write, vram_read, vram_write, palettes) = match state {
        // Nothing is locked: the LCD was just turned on, the first line
        // begins (`FirstLine`, `FirstLineOamLock`), the line ends (`LineEnd`,
        // `NextLine`, `LongLineEnd`), or the state is in VBlank, on line 153
        // or at the frame's end.
        State::LcdOn
        | State::FirstLine
        | State::FirstLineOamLock
        | State::LineEnd
        | State::NextLine
        | State::LongLineEnd
        | State::VBlankLine
        | State::VBlankLy
        | State::VBlankLyCompare
        | State::VBlankLineRest
        | State::VBlankLineEnd
        | State::Line153
        | State::Line153Ly
        | State::Line153LyZero
        | State::Line153Compare
        | State::Line153CompareZero
        | State::Line153LycGlitch
        | State::FrameEnd => (false, false, false, false, false),
        // `FirstLineMode3` (set by the first line's lock): only OAM writes.
        State::FirstLineMode3 => (false, true, false, false, false),
        // `FirstLinePalettesLock`: OAM and VRAM locked on the first line.
        State::FirstLinePalettesLock => {
            let v = s | !cgb;
            (true, true, v, v, false)
        }
        // `FirstLineVramLock`: VRAM and palettes locked on the first line.
        State::FirstLineVramLock => {
            let v = s | !cgb;
            (true, true, v, v, true)
        }
        // `LineOamWriteLock` (line start): OAM writes locked outside CGB double speed.
        State::LineOamWriteLock => (false, cgb & !s, false, false, false),
        // `LineLy`: the OAM write lock stays on the CGB only.
        State::LineLy => (false, cgb, false, false, false),
        // `OamScanStart` (set at the start of the object search).
        State::OamScanStart => (!s | d, cgb, false, false, false),
        // `OamScanNext` / `OamScanObject` (each object of the search).
        State::OamScanNext | State::OamScanObject => {
            if index <= 37 {
                (true, true, false, false, false)
            } else {
                (true, cgb, !cgb, false, false)
            }
        }
        // `Mode3PalettesLock`: OAM and VRAM locked, palettes free.
        State::Mode3PalettesLock => (true, true, true, true, false),
        // Mode 3 and its sub-states, and the aborted line's start: everything locked.
        State::Mode3Start
        | State::Mode3
        | State::Mode3WindowDelay
        | State::Mode3ObjectWait
        | State::Mode3ObjectFetch
        | State::Mode3ObjectAttributes
        | State::Mode3ObjectLow
        | State::Mode3ObjectHigh
        | State::Mode3Pixel
        | State::Mode3Abort
        | State::AbortedLineStart => (true, true, true, true, true),
        // `HBlankStart`: in double speed everything stays locked; otherwise
        // the OAM and VRAM locks are released and only palettes stay locked.
        State::HBlankStart => {
            if s {
                (true, true, true, true, true)
            } else {
                (d, false, false, false, true)
            }
        }
        // `HBlankHdma` (set for the HBlank HDMA): only palettes locked.
        State::HBlankHdma => (false, false, false, false, true),
        // `HBlankPalettesUnlock`: palettes unlock outside double speed.
        State::HBlankPalettesUnlock => (false, false, false, false, !s),
    };
    CpuAccess {
        oam_read_blocked: oam_read,
        oam_write_blocked: oam_write,
        vram_read_blocked: vram_read,
        vram_write_blocked: vram_write,
        cgb_palettes_blocked: palettes,
    }
}

/// The OAM row the object search accessed last while the state machine
/// sleeps in `state`, `NO_ROW` when the search does not access OAM.
///
/// `index` is the object search's index and `cgb` the CGB model.
#[cfg_attr(
    not(test),
    expect(
        dead_code,
        reason = "Read once the locks become functions of the state (proof plan 10.3, step 2)"
    )
)]
pub(crate) const fn oam_row(state: State, index: u8, cgb: bool) -> u8 {
    match state {
        // The line start, the LY step and the search's start read row 0.
        State::LineOamWriteLock | State::LineLy | State::OamScanStart => 0,
        // `OamScanNext` / `OamScanObject`: row 0 on the CGB and for the first
        // object, else the row of the object (two rows per object pair, the
        // wrapping arithmetic keeps out-of-range indices from panicking).
        State::OamScanNext | State::OamScanObject => {
            if cgb || index == 0 {
                0
            } else {
                ((index - 1) & !1).wrapping_mul(4).wrapping_add(8)
            }
        }
        // Every other state does not access OAM through the object search.
        _ => NO_ROW,
    }
}

#[cfg(test)]
mod tests {
    use {
        super::{super::model_ge_cgb_d, *},
        crate::{CgbMode, Model, interrupts::Interrupts, ppu::Ppu},
    };

    /// The five locks in the order of the table: `(oam_read, oam_write,
    /// vram_read, vram_write, palettes)`.
    const fn tuple(access: &CpuAccess) -> (bool, bool, bool, bool, bool) {
        (
            access.oam_read_blocked,
            access.oam_write_blocked,
            access.vram_read_blocked,
            access.vram_write_blocked,
            access.cgb_palettes_blocked,
        )
    }

    #[test]
    fn dmg_object_search_locks() {
        assert_eq!(
            tuple(&locks(State::OamScanObject, 37, false, false, false)),
            (true, true, false, false, false)
        );
        assert_eq!(
            tuple(&locks(State::OamScanObject, 38, false, false, false)),
            (true, false, true, false, false)
        );
    }

    #[test]
    fn dmg_hblank_start_locks() {
        assert_eq!(
            tuple(&locks(State::HBlankStart, 0, false, false, false)),
            (false, false, false, false, true)
        );
    }

    #[test]
    fn oam_row_values() {
        assert_eq!(oam_row(State::OamScanObject, 38, false), 152);
        assert_eq!(oam_row(State::Mode3, 5, false), NO_ROW);
    }

    #[test]
    fn cgb_double_speed_locks() {
        assert_eq!(
            tuple(&locks(State::HBlankStart, 0, true, true, true)),
            (true, true, true, true, true)
        );
        assert_eq!(
            tuple(&locks(State::LineOamWriteLock, 0, true, true, true)),
            (false, false, false, false, false)
        );
    }

    /// A xorshift step, as `proofs::tests::bytes` steps its seed.
    fn xorshift(x: &mut u32) -> u32 {
        *x ^= *x << 13;
        *x ^= *x >> 17;
        *x ^= *x << 5;
        *x
    }

    /// Fills `out` with pseudo-random bytes, as `proofs::tests::bytes` does.
    fn bytes(seed: u32, out: &mut [u8]) {
        let mut x = seed | 1;
        for chunk in out.chunks_mut(4) {
            let word = xorshift(&mut x).to_le_bytes();
            chunk.copy_from_slice(&word[..chunk.len()]);
        }
    }

    /// The CPU's locks and the OAM row the state machine set agree with
    /// `locks` and `oam_row` after every T-cycle, from the LCD turned on, on
    /// a DMG and on each CGB, with LCDCs of every kind: the CGBs' speed
    /// flips at random T-cycles, and their lines are cut off (in mode 3, on
    /// about every frame, and on line 143 so the cut runs into VBlank).
    #[test]
    #[expect(clippy::print_stderr, reason = "the test reports what it found")]
    fn locks_follow_the_state() {
        const FRAME: u32 = 70_224;
        const MODELS: [(&str, Model); 4] = [
            ("DmgB", Model::DmgB),
            ("CgbC", Model::CgbC),
            ("CgbD", Model::CgbD),
            ("CgbE", Model::CgbE),
        ];
        for (m, (name, model)) in (0_u32..).zip(MODELS) {
            let cgb = model.is_cgb_hardware();
            let cgb_d = model_ge_cgb_d(model);
            let cgb_mode = CgbMode::from(model);
            let mut aborted = 0_u32;
            for lcdc in (0x80..=0xFF_u8).step_by(7) {
                let seed = u32::from(lcdc) * 6151 + m * 104_729;
                let mut ppu = Ppu::new(model);
                bytes(seed, ppu.oam_mut().bytes_mut());
                ppu.scx = lcdc;
                ppu.wy = lcdc / 3;
                ppu.wx = lcdc.wrapping_mul(7) % 160;
                let mut ints = Interrupts::default();
                ppu.write_lcdc(lcdc, &mut ints);
                let mut rng = seed | 1;
                let mut double_speed = false;
                let mut cut_at = 0;
                let mut cut_frame = false;
                let mut cut_143 = false;
                for t in 0..3 * FRAME {
                    if t % FRAME == 0 {
                        cut_at = xorshift(&mut rng) % FRAME;
                        cut_frame = false;
                    }
                    let mode3 = matches!(ppu.pace.state(), State::Mode3 | State::Mode3Pixel);
                    let line_143 = ppu.core.d.current_line == 143;
                    let due = (!cut_frame && t % FRAME >= cut_at) || (!cut_143 && line_143);
                    if cgb && mode3 && due {
                        ppu.pace.cfl = 452;
                        cut_frame = true;
                        cut_143 |= line_143;
                    }
                    if cgb && xorshift(&mut rng).is_multiple_of(3000) {
                        double_speed = !double_speed;
                    }
                    ppu.tick_t_cycle(&mut ints, cgb_mode, double_speed);
                    let state = ppu.pace.state();
                    if state == State::AbortedLineStart {
                        aborted += 1;
                    }
                    let index = ppu.pace.objs.index;
                    let latch = ppu.core.d.locks_double_speed;
                    let got = tuple(&ppu.core.d.cpu);
                    let want = tuple(&locks(state, index, cgb, cgb_d, latch));
                    let row = ppu.pace.objs.accessed_oam_row;
                    let want_row = oam_row(state, index, cgb);
                    assert!(
                        got == want && row == want_row,
                        "{name} LCDC {lcdc:02X}, T-cycle {t}: state {state:?}, index {index}, \
                         latch {latch}, double speed {double_speed}: locks {got:?}, expected \
                         {want:?}; OAM row {row}, expected {want_row}"
                    );
                }
            }
            eprintln!("{name}: {aborted} sightings in AbortedLineStart");
            if cgb {
                assert!(aborted > 0, "{name}: the forced cuts never ran");
            }
        }
    }
}
