//! The CPU's locks on OAM, VRAM and the CGB palettes, and the OAM row the
//! object search accessed last, as functions of the state the state machine
//! sleeps in (`Pace::state`), the search's index, the model and the speed the
//! locks were set under: what `state.rs` sets at its transitions.

use {
    super::super::Ppu,
    super::{NO_ROW, bus::CpuAccess, state::State},
};

/// The OAM scan index whose step changes the CPU's VRAM and palette access
/// (SameBoy's 37).
const OAM_SCAN_UNLOCK_INDEX: u8 = 37;

/// The CPU's locks while the state machine sleeps in `state`.
///
/// `index` is the object search's index (only the OAM scan states read it),
/// `cgb` the CGB model, `cgb_d` the CGB-D-or-later model and `double_speed`
/// the speed the locks were set under.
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
            if index <= OAM_SCAN_UNLOCK_INDEX {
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

impl Ppu {
    /// The CPU's locks now: as the state machine's state has them (`locks`).
    pub(in crate::ppu) const fn cpu_locks(&self) -> CpuAccess {
        locks(
            self.pace.state(),
            self.pace.scan_index,
            self.core.is_cgb_hardware(),
            super::model_ge_cgb_d(self.core.model),
            self.core.d.locks_double_speed,
        )
    }

    /// The OAM row the search accessed last (`oam_row`).
    pub(in crate::ppu) const fn accessed_oam_row(&self) -> u8 {
        oam_row(
            self.pace.state(),
            self.pace.scan_index,
            self.core.is_cgb_hardware(),
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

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
}
