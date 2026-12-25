import Sketch.DmgRegsRest
open Aeneas Aeneas.Std Result
open ceres_core
open ceres_core.linedot (NetLine)
open ceres_core.glue (withMixer loop_of_mixer dot_done_mixer)
open ceres_core.sketch.dmg ceres_core.sketch.dmg.line

/-!
# The mixer's SCX outside mode 3

Ceres's `PpuCore::write_scx` sets the pixel mixer's SCX whenever the CPU
writes it. The line's dots take it from their input in mode 3 only
(`cerLineDot`), so a write in the scan, in HBlank, in VBlank or with the LCD
off has to reach the PPU beside them: else the loop of the next mode 3 starts
with the last one's SCX, the netlist's latch holds the new one, and the start's
guard (`writes`) makes that dot a known difference. `cerMixer` takes it after
the M-cycle's dots; nothing the line's relation states outside mode 3 reads it
but the loop the PPU holds as the scan ends (`rm_mixer`).
-/

namespace ceres_core.sketch.dmg.line

/-- Ceres's line with the mixer's SCX `m`, and the loop's beside it; in mode 3,
where the dots take it themselves, as it is. -/
def cerMixer (c : CerFull) (m : U8) : CerFull :=
  if !inScan c.mh && m3State c.ppu.pace.state then c
  else { c with ppu := withMixer c.ppu m, loop := { c.loop with mixer_scx := m } }

section

variable (p : ppu.Ppu) (m : U8)

theorem mx_line_of : ppu.display.glue.scan.line_of (withMixer p m) =
    ppu.display.glue.scan.line_of p := ceres_core.glue.line_of_mixer p m

theorem mx_off_at : ppu.display.glue.lcd.off_at (withMixer p m) =
    ppu.display.glue.lcd.off_at p := by
  unfold ppu.display.glue.lcd.off_at withMixer
  blind

theorem mx_first_at : ppu.display.glue.lcd.first_at (withMixer p m) =
    ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.lcd.first_at withMixer
  blind

theorem mx_first_dot_of : ppu.display.glue.lcd.first_dot_of (withMixer p m) =
    ppu.display.glue.lcd.first_dot_of p := rfl

theorem mx_hblank_at : ppu.display.glue.hblank.hblank_at (withMixer p m) =
    ppu.display.glue.hblank.hblank_at p := by
  unfold ppu.display.glue.hblank.hblank_at withMixer
  blind

theorem mx_vblank_at : ppu.display.glue.vblank.vblank_at (withMixer p m) =
    ppu.display.glue.vblank.vblank_at p := by
  unfold ppu.display.glue.vblank.vblank_at withMixer
  blind

theorem mx_scan_at (s h) : ppu.display.glue.scan.scan_at (withMixer p m) s h =
    ppu.display.glue.scan.scan_at p s h := by
  unfold ppu.display.glue.scan.scan_at withMixer
  blind

theorem mx_tail_from (s h) : ppu.display.glue.scan.tail_from (withMixer p m) s h =
    ppu.display.glue.scan.tail_from p s h := by
  unfold ppu.display.glue.scan.tail_from withMixer
  blind

theorem mx_ghost_at (s g) : ppu.display.glue.scan.ghost_at (withMixer p m) s g =
    ppu.display.glue.scan.ghost_at p s g := by
  unfold ppu.display.glue.scan.ghost_at withMixer
  blind

theorem mx_lineClock : ceres_core.glue.lineClock (withMixer p m) = ceres_core.glue.lineClock p := rfl

theorem mx_modelStart : modelStart (withMixer p m) = modelStart p := rfl

theorem mx_oamCopy {n : NetLine} (h : OamCopy p n) : OamCopy (withMixer p m) n :=
  h.held (ceres_core.glue.oam_mixer p m).same

end

theorem ghostS_mx {c : CerFull} {m : U8} {l} (h : GhostS c) :
    GhostS { c with ppu := withMixer c.ppu m, loop := l } := by
  intro h3
  obtain ⟨gx, h1, h2⟩ := h h3
  exact ⟨gx, by rw [mx_ghost_at]; exact h1, fun k hk hk' =>
    ((ceres_core.glue.oam_mixer c.ppu m).same.1 _).trans (h2 k hk hk')⟩

/-- Short of mode 3's start the scan's part holds with any mixer's SCX. -/
theorem scanPpu_mx {c : CerFull} {m : U8} {l} (hs : c.mh.val ≤ 161) (h : ScanPpu c) :
    ScanPpu { c with ppu := withMixer c.ppu m, loop := l } := by
  unfold ScanPpu at h ⊢
  dsimp only
  rw [mx_hblank_at, mx_lineClock, mx_scan_at, mx_tail_from, mx_modelStart]
  rcases h with h | h | h | h | ⟨h, -⟩
  · exact Or.inl h
  · exact Or.inr (Or.inl h)
  · exact Or.inr (Or.inr (Or.inl h))
  · exact Or.inr (Or.inr (Or.inr (Or.inl h)))
  · omega

/-- The scan's phase is within the scan. -/
theorem scan_mh_le {n : NetLine} {c : CerFull} (hr : RL .scan n c) : c.mh.val ≤ 161 := by
  obtain ⟨hh, h⟩ := hr.1
  simp only at hh
  rw [← hh]
  rcases h with ⟨k, hk, hv, -⟩ | ⟨j, hv, n0, h0, ha, -⟩ |
    ⟨j, hv, n0, h0, h1, ha, -⟩
  · omega
  · have := ceres_core.scan.anchor_range ha; omega
  · have := ceres_core.scan.anchor_range ha; omega

/-- Mode 3's phases are in its states, past the scan. -/
theorem m3f_m3 {n : NetLine} {c : CerFull} (h : M3F n c) : cerMode3.M3 c := by
  obtain ⟨hmh, hst, -, -, -, -, -, -, -, hlo, -⟩ := h
  refine ⟨?_, hst⟩
  simp only [inScan, hmh, decide_eq_false_iff_not]
  omega

/-- The mixer's SCX taken after the dots keeps the line's relation. -/
-- @assumes mapping-scx-write
theorem rm_mixer {l : NetLcdLine} {c : CerFull} (h : RM l c) (m : U8) : RM l (cerMixer c m) := by
  unfold cerMixer
  split_ifs with hm
  · exact h
  have hM : ¬ cerMode3.M3 c := fun k => hm (by simp [k.1, k.2])
  obtain ⟨hl, ha⟩ := h
  refine ⟨?_, ha⟩
  rcases hl with ⟨k, hk⟩ | ⟨hon, ⟨hg, hrd⟩⟩
  · refine Or.inl ⟨k, ?_⟩
    cases k
    case off =>
      obtain ⟨h1, h2, h3, h4, h5⟩ := hk
      exact ⟨h1, h2, (mx_off_at _ _).trans h3, (mx_line_of _ _).trans h4, mx_oamCopy _ _ h5⟩
    case first =>
      obtain ⟨h1, h2, h3, h4, h5, h6, h7⟩ := hk
      exact ⟨h1, h2, h3, (mx_first_at _ _).trans h4, h5, (mx_line_of _ _).trans h6,
        mx_oamCopy _ _ h7⟩
    case scan =>
      have hs := scan_mh_le hk.2
      obtain ⟨h0, h1, h2, h3, h4, h5, h6, ⟨h7, h8⟩, h9⟩ := hk
      exact ⟨h0, h1, h2, h3, h4, (mx_line_of _ _).trans h5, h6,
        ⟨scanPpu_mx hs h7, ghostS_mx h8⟩, mx_oamCopy _ _ h9⟩
    case start => exact absurd (m3f_m3 hk.2.2.2) hM
    case mode3 => exact absurd (m3f_m3 hk.2.2.2) hM
    case hblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, g4, ⟨L, g5, g5'⟩, g6, g7⟩ := hk
      exact ⟨h0, h1, h2, g1, (mx_hblank_at _ _).trans g2, g3, g4,
        ⟨L, (mx_line_of _ _).trans g5, g5'⟩, mx_oamCopy _ _ g6, g7⟩
    case vblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, g4, g5, g6⟩ := hk
      exact ⟨h0, h1, h2, g1, by simpa only [mx_vblank_at, mx_hblank_at] using g2, g3,
        by simpa only [mx_line_of] using g4, mx_oamCopy _ _ g5, g6⟩
  · refine Or.inr ⟨hon, ?_, hrd⟩
    obtain ⟨⟨gx, gc, g0, gd⟩, g1, g2, g3, g4, g5, g6, g7⟩ := hg
    exact ⟨⟨gx, gc, g0, gd.1, fun h3 => (mx_ghost_at _ _ _ _).trans (gd.2 h3)⟩,
      scanPpu_mx (by omega) g1, g2, g3, g4, g5, (mx_line_of _ _).trans g6, mx_oamCopy _ _ g7⟩

end ceres_core.sketch.dmg.line
