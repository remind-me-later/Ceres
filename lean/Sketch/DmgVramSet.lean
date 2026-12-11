import Sketch.DmgVram
import Sketch.DmgScanDma

open Aeneas Aeneas.Std Result
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue.hblank (hblank_at)
open ceres_core.ppu.display.glue.vblank (vblank_at)
open ceres_core.ppu.display.glue.scan (line_of)

/-!
# What a VRAM write leaves of ceres's PPU

A write of VRAM sets bytes of `core.vram` and nothing else; the glue's checks
read none of them. Each lemma is `setOam`'s, for a PPU with another `Vram`.
-/

namespace ceres_core.sketch.dmg.line

/-- The PPU with its VRAM replaced. -/
def sv (p : ppu.Ppu) (v : ppu.vram.Vram) : ppu.Ppu := { p with core := { p.core with vram := v } }

theorem sv_pace (p : ppu.Ppu) (v) : (sv p v).pace = p.pace := rfl

theorem sv_line_of (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.line_of (sv p v) = ppu.display.glue.scan.line_of p := by
  unfold ppu.display.glue.scan.line_of
  simp [sv, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]

theorem sv_lineClock (p : ppu.Ppu) (v) :
    ceres_core.glue.lineClock (sv p v) = ceres_core.glue.lineClock p := rfl

theorem sv_first_dot_of (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.first_dot_of (sv p v) = ppu.display.glue.lcd.first_dot_of p := rfl

theorem sv_hblank_at (p : ppu.Ppu) (v) : hblank_at (sv p v) = hblank_at p := by
  simp only [hblank_at, ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl
theorem sv_loop_of (p : ppu.Ppu) (v) :
    ppu.display.glue.loop_of (sv p v) = ppu.display.glue.loop_of p := by
  simp only [ppu.display.glue.loop_of, ppu.display.glue.copy_pace,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled]
  rfl

theorem sv_registers (p : ppu.Ppu) (v) :
    ppu.display.glue.registers (sv p v) = ppu.display.glue.registers p := by
  simp only [ppu.display.glue.registers, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    sv, bind_ok]

theorem sv_first_dot (p : ppu.Ppu) (v) :
    ppu.display.glue.first_dot (sv p v) = ppu.display.glue.first_dot p := by
  simp only [ppu.display.glue.first_dot, ppu.display.glue.starts_loop, ppu.display.pos, sv]
  rfl

theorem sv_dot_done (p : ppu.Ppu) (v) :
    ppu.display.glue.dot_done (sv p v) = ppu.display.glue.dot_done p := by
  simp only [ppu.display.glue.dot_done, ppu.display.glue.in_frame, ppu.display.glue.clock_at,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.oam_locks_at,
    ppu.display.glue.oam_locks_of, ppu.display.glue.oam_row_of, ppu.display.glue.clock_lead,
    ppu.display.glue.lead_fits, ppu.display.glue.object_ready, ppu.display.glue.loop_of,
    ppu.display.glue.copy_pace,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_scan_at (p : ppu.Ppu) (v)
    (c : ppu.display.objects.relation.CeresSide) (h : I32) :
    ppu.display.glue.scan.scan_at (sv p v) c h = ppu.display.glue.scan.scan_at p c h := by
  simp only [ppu.display.glue.scan.scan_at, ppu.display.glue.scan.scan_frame,
    ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.scan_pace,
    ppu.display.glue.scan.timing_at, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_tail_at (p : ppu.Ppu) (v)
    (c : ppu.display.objects.relation.CeresSide) (h : I32) :
    ppu.display.glue.scan.tail_at (sv p v) c h = ppu.display.glue.scan.tail_at p c h := by
  simp only [ppu.display.glue.scan.tail_at, ppu.display.glue.scan.scan_frame,
    ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.tail_pace,
    ppu.display.glue.scan.timing_at, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_frame_ok (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.frame_ok (sv p v) = ppu.display.glue.scan.frame_ok p := by
  simp only [ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.oam_locks_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_hblank_line_at (p : ppu.Ppu) (v) (n : U8) :
    ppu.display.glue.hblank.hblank_line_at (sv p v) n =
      ppu.display.glue.hblank.hblank_line_at p n := by
  simp only [ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_vblank_at (p : ppu.Ppu) (v) : vblank_at (sv p v) = vblank_at p := by
  unfold vblank_at
  simp only [sv_frame_ok, sv_hblank_line_at, sv_pace, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    bind_ok]
  rfl

/-- Ceres's state with its PPU's VRAM replaced. -/
def svC (c : CerFull) (v : ppu.vram.Vram) : CerFull := { c with ppu := sv c.ppu v }

theorem sv_cpu_registers_of (p : ppu.Ppu) (v) :
    ppu.display.glue.cpu_registers_of (sv p v) = ppu.display.glue.cpu_registers_of p := by
  simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    sv, bind_ok]

theorem sv_oam_byte (p : ppu.Ppu) (v) (a : U8) :
    ppu.display.glue.oam_byte (sv p v) a = ppu.display.glue.oam_byte p a := by
  simp only [ppu.display.glue.oam_byte, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok,
    ppu.oam.PpuCore.oam]

theorem oamCopy_sv (p : ppu.Ppu) (v) (n : NetLine) : OamCopy (sv p v) n ↔ OamCopy p n := by
  unfold OamCopy OamXY OamXs OamYs OamTA
  simp only [sv_oam_byte, sv_cpu_registers_of]

theorem sv_ghost_at (p : ppu.Ppu) (v) (c : ppu.display.objects.relation.CeresSide)
    (gx : Std.Array U8 40#usize) :
    ppu.display.glue.scan.ghost_at (sv p v) c gx = ppu.display.glue.scan.ghost_at p c gx := by
  simp only [ppu.display.glue.scan.ghost_at, ppu.display.glue.scan.scan_frame,
    ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.oam_locks_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem ghostS_sv (c : CerFull) (v) : GhostS (svC c v) ↔ GhostS c := by
  unfold GhostS GhostOam svC
  simp only [sv_ghost_at, sv_oam_byte]

theorem sv_first_at (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.first_at (sv p v) = ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.lcd.first_at
  simp only [sv_frame_ok, sv_pace, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem sv_dmg_frame (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.dmg_frame (sv p v) = ppu.display.glue.lcd.dmg_frame p := by
  simp only [ppu.display.glue.lcd.dmg_frame, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    sv, bind_ok]

theorem sv_line_ready (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.line_ready (sv p v) = ppu.display.glue.scan.line_ready p := by
  simp only [ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready,
    ppu.display.glue.oam_locks_at, ppu.display.glue.line_clock, ppu.display.glue.clock_lead,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_oam_locks_at (p : ppu.Ppu) (v) :
    ppu.display.glue.oam_locks_at (sv p v) = ppu.display.glue.oam_locks_at p := by
  simp only [ppu.display.glue.oam_locks_at, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    sv, bind_ok]
  rfl

theorem sv_with_pace (p : ppu.Ppu) (v) (q : ppu.display.Pace) :
    ({ sv p v with pace := q } : ppu.Ppu) = sv { p with pace := q } v := rfl

theorem sv_off_at (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.off_at (sv p v) = ppu.display.glue.lcd.off_at p := by
  unfold ppu.display.glue.lcd.off_at
  simp only [sv_dmg_frame, sv_pace, sv_with_pace, sv_line_ready, sv_oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem sv_model_start (p : ppu.Ppu) (v) : modelStart (sv p v) = modelStart p := rfl

theorem scanPpu_sv {c : CerFull} {v} (h : ScanPpu c) : ScanPpu (svC c v) := by
  have h1 : ppu.display.glue.scan.tail_from (sv c.ppu v) c.model c.mh =
      ppu.display.glue.scan.tail_from c.ppu c.model c.mh := by
    simp only [ppu.display.glue.scan.tail_from, sv_scan_at, sv_tail_at]
  have h2 : ppu.display.glue.scan.mode3_start_at (sv c.ppu v) c.model =
      ppu.display.glue.scan.mode3_start_at c.ppu c.model := by
    simp only [ppu.display.glue.scan.mode3_start_at, sv_tail_at, sv_dot_done,
      sv_first_dot, sv_pace]
    rfl
  unfold ScanPpu svC
  dsimp only
  rw [sv_hblank_at, sv_lineClock, h1, h2, sv_scan_at, sv_loop_of, sv_model_start]
  exact h

theorem cerInv_sv (c : CerFull) (v) : CerInv (toLine (svC c v)) ↔ CerInv (toLine c) := by
  simp only [CerInv, toLine, svC, sv_dot_done, sv_registers, sv_loop_of]

theorem cerStartInv_sv (c : CerFull) (v) :
    CerStartInv (toLine (svC c v)) ↔ CerStartInv (toLine c) := by
  simp only [CerStartInv, toLine, svC, sv_dot_done, sv_loop_of, sv_first_dot, sv_pace]

theorem m3f_sv {n : NetLine} {c : CerFull} {v} (h : M3F n c) : M3F n (svC c v) := by
  obtain ⟨m1, m2, m3, m4, m5, m6, m7, m8, m9, m10, m11, m12⟩ := h
  unfold M3F svC
  dsimp only
  exact ⟨m1, m2, by rw [sv_line_of]; exact m3, m4, m5,
    fun h => (cerStartInv_sv c v).2 (m6 h), fun h => (cerInv_sv c v).2 (m7 h),
    (oamCopy_sv _ _ _).2 m8, m9, m10, m11, m12⟩

theorem scanF_sv {n : NetLine} {c : CerFull} {v} (h : ScanF n c) : ScanF n (svC c v) := by
  obtain ⟨h1, h2, ⟨h3, h4⟩, h5⟩ := h
  exact ⟨by simp only [svC, sv_line_of]; exact h1, h2, ⟨scanPpu_sv h3, (ghostS_sv c v).2 h4⟩,
    (oamCopy_sv _ _ _).2 h5⟩

theorem hblankG_sv {n : NetLine} {c : CerFull} {v} (h : HBlankG n c) : HBlankG n (svC c v) := by
  obtain ⟨h1, h2, h3, h4, ⟨L, hL, h5, h6⟩, h7, h8⟩ := h
  refine ⟨h1, ?_, ?_, h4, ⟨L, ?_, h5, ?_⟩, (oamCopy_sv _ _ _).2 h7, h8⟩
  · simp only [svC, sv_hblank_at]; exact h2
  · simp only [svC, sv_lineClock]; exact h3
  · simp only [svC, sv_line_of]; exact hL
  · simp only [svC, sv_lineClock]; exact h6

theorem vblankG_sv {n : NetLine} {c : CerFull} {v} (h : VBlankG n c) : VBlankG n (svC c v) := by
  obtain ⟨h1, h2, h3, ⟨L, hL, h5, h6⟩, h7, h8⟩ := h
  refine ⟨h1, ?_, ?_, ⟨L, ?_, h5, h6⟩, (oamCopy_sv _ _ _).2 h7, h8⟩
  · simp only [svC, sv_vblank_at, sv_hblank_at]; exact h2
  · simp only [svC, sv_lineClock]; exact h3
  · simp only [svC, sv_line_of]; exact hL

theorem firstC_sv {n : NetLine} {c : CerFull} {v} (h : FirstC n c) : FirstC n (svC c v) := by
  obtain ⟨h1, h2, h3, h4, h5⟩ := h
  refine ⟨h1, ?_, ?_, ?_, (oamCopy_sv _ _ _).2 h5⟩
  · simp only [svC, sv_first_at]; exact h2
  · simp only [svC, sv_first_dot_of]; exact h3
  · simp only [svC, sv_line_of]; exact h4

/-- A write of VRAM on ceres's side and any other VRAM page on the netlist's
keeps the line's relation: none of it reads a byte of VRAM. -/
theorem rlcd_sv {k : Phase} {l : NetLcdLine} {c : CerFull} (v : ppu.vram.Vram) (f : Nat → U8)
    (h : RLcd k l c) : RLcd k (withVram l f) (svC c v) := by
  cases k
  case off =>
    obtain ⟨h1, h2, h3, h4, h5⟩ := h
    exact ⟨h1, h2, by simp only [svC, sv_off_at]; exact h3,
      by simp only [svC, sv_line_of]; exact h4, (oamCopy_sv _ _ _).2 h5⟩
  case first =>
    obtain ⟨h1, h2, h3⟩ := h
    exact ⟨h1, h2, firstC_sv h3⟩
  case scan =>
    obtain ⟨h1, h2⟩ := h
    obtain ⟨h2, h3, h4, h5, h6⟩ := h2
    exact ⟨h1, h2, h3, h4, h5, scanF_sv h6⟩
  case start =>
    obtain ⟨h1, h2, h3, h4⟩ := h
    exact ⟨h1, h2, h3, m3f_sv h4⟩
  case mode3 =>
    obtain ⟨h1, h2, h3, h4⟩ := h
    exact ⟨h1, h2, h3, m3f_sv h4⟩
  case hblank =>
    obtain ⟨h1, h2, h3, h4⟩ := h
    exact ⟨h1, h2, h3, hblankG_sv h4⟩
  case vblank =>
    obtain ⟨h1, h2, h3, h4⟩ := h
    exact ⟨h1, h2, h3, vblankG_sv h4⟩

theorem ghostD_sv {c : CerFull} {gc : Std.Array U8 40#usize} {v} (h : GhostD c gc) :
    GhostD (svC c v) gc :=
  ⟨h.1, fun h3 => by simp only [svC, sv_ghost_at]; exact h.2 h3⟩

theorem gscan_sv {n : NetLine} {c : CerFull} {v} (h : GScan n c) : GScan n (svC c v) := by
  obtain ⟨⟨gx, gc, h1, h2⟩, h3, h4, h5, h6, h7, h8, h9⟩ := h
  refine ⟨⟨gx, gc, h1, ghostD_sv h2⟩, scanPpu_sv h3, h4, h5, h6, h7, ?_, (oamCopy_sv _ _ _).2 h9⟩
  simp only [svC, sv_line_of]; exact h8

/-- The same for the scan beside a DMA. -/
theorem dscanL_sv {l : NetLcdLine} {c : CerFull} (v : ppu.vram.Vram) (f : Nat → U8)
    (h : DScanL l c) : DScanL (withVram l f) (svC c v) :=
  ⟨h.1, gscan_sv h.2.1, h.2.2⟩

/-- A write of VRAM on ceres's side and any other VRAM page on the netlist's
keeps the line's relation at the M-cycle's start. -/
theorem rm_sv {l : NetLcdLine} {c : CerFull} (v : ppu.vram.Vram) (f : Nat → U8)
    (h : RM l c) : RM (withVram l f) (svC c v) := by
  obtain ⟨⟨⟨k, hk⟩ | hd, ha⟩⟩ := (⟨h⟩ : Nonempty (RM l c))
  · exact ⟨Or.inl ⟨k, rlcd_sv v f hk⟩, ha⟩
  · exact ⟨Or.inr (dscanL_sv v f hd), ha⟩

end ceres_core.sketch.dmg.line
