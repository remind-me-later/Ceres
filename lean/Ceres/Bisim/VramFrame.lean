import Ceres.Bisim.Scan
open Aeneas Aeneas.Std Result

/-!
# The glue's states read none of VRAM

The glue's states are the same of a PPU with another `Vram` (`sv`): a CPU's
write to VRAM keeps them (`Sketch/DmgVramSet.lean`).
-/

namespace ceres_core.vram_frame
open ceres_core

/-- The PPU with its VRAM replaced. -/
def sv (p : ppu.Ppu) (v : ppu.vram.Vram) : ppu.Ppu := { p with core := { p.core with vram := v } }

/-- The PPU's core with its VRAM replaced. -/
def svc (c : ppu.PpuCore) (v : ppu.vram.Vram) : ppu.PpuCore := { c with vram := v }

theorem sv_pace (p : ppu.Ppu) (v) : (sv p v).pace = p.pace := rfl

theorem sv_mode3_of (p : ppu.Ppu) (v) :
    ppu.display.glue.mode3_of (sv p v) = ppu.display.glue.mode3_of p := by
  simp only [ppu.display.glue.mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]

theorem sv_frame_ok (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.frame_ok (sv p v) = ppu.display.glue.scan.frame_ok p := by
  simp only [ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of, ppu.display.glue.oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_hblank_line_at (p : ppu.Ppu) (v) (n : U8) :
    ppu.display.glue.hblank.hblank_line_at (sv p v) n =
      ppu.display.glue.hblank.hblank_line_at p n := by
  simp only [ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_hblank_at (p : ppu.Ppu) (v) :
    ppu.display.glue.hblank.hblank_at (sv p v) = ppu.display.glue.hblank.hblank_at p := by
  simp only [ppu.display.glue.hblank.hblank_at, ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_vblank_at (p : ppu.Ppu) (v) :
    ppu.display.glue.vblank.vblank_at (sv p v) = ppu.display.glue.vblank.vblank_at p := by
  unfold ppu.display.glue.vblank.vblank_at
  simp only [sv_frame_ok, sv_hblank_line_at, sv_pace, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    bind_ok]
  rfl

theorem sv_first_at (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.first_at (sv p v) = ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.lcd.first_at
  simp only [sv_frame_ok, sv_mode3_of, sv_pace,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem sv_dmg_frame (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.dmg_frame (sv p v) = ppu.display.glue.lcd.dmg_frame p := by
  simp only [ppu.display.glue.lcd.dmg_frame, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    sv, bind_ok]

theorem sv_line_ready (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.line_ready (sv p v) = ppu.display.glue.scan.line_ready p := by
  simp only [ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready,
    ppu.display.glue.mode3_of,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]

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
  simp only [sv_dmg_frame, sv_mode3_of, sv_pace, sv_with_pace, sv_line_ready, sv_oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

end ceres_core.vram_frame
