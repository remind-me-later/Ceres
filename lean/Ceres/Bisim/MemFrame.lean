import Ceres.Bisim.Scan
open Aeneas Aeneas.Std Result

/-!
# The glue's checks read none of the PPU's memories

The states and the checks of `ppu::display::glue` are the same of a PPU with
another VRAM, another OAM and other OAM latches (`mem`); the scan's
(`scan_at`, `tail_at`), which compare the latches, with those kept. So what
changes these alone keeps them: the CPU's write to OAM (`OamWrite.lean`), its
read (`OamRead.lean`), a write to VRAM (`Sketch/DmgVramSet.lean`) and an OAM
DMA's byte (`Sketch/DmgDma.lean`).
-/

namespace ceres_core.mem_frame
open ceres_core

/-- The PPU with its VRAM, its OAM and OAM's latches replaced. -/
def mem (p : ppu.Ppu) (v : ppu.vram.Vram) (o : ppu.oam.Oam)
    (l : ppu.display.objects.OamLatches) : ppu.Ppu :=
  { p with core := { p.core with vram := v, oam := o, d := { p.core.d with oam_latches := l } } }

theorem mem_pace (p : ppu.Ppu) (v o l) : (mem p v o l).pace = p.pace := rfl

theorem mem_mode3_of (p : ppu.Ppu) (v o l) :
    ppu.display.glue.mode3_of (mem p v o l) = ppu.display.glue.mode3_of p := by
  simp only [ppu.display.glue.mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok]

theorem mem_frame_ok (p : ppu.Ppu) (v o l) :
    ppu.display.glue.scan.frame_ok (mem p v o l) = ppu.display.glue.scan.frame_ok p := by
  simp only [ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of, ppu.display.glue.oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok]
  rfl

theorem mem_hblank_line_at (p : ppu.Ppu) (v o l) (n : U8) :
    ppu.display.glue.hblank.hblank_line_at (mem p v o l) n =
      ppu.display.glue.hblank.hblank_line_at p n := by
  simp only [ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok]
  rfl

theorem mem_hblank_at (p : ppu.Ppu) (v o l) :
    ppu.display.glue.hblank.hblank_at (mem p v o l) = ppu.display.glue.hblank.hblank_at p := by
  simp only [ppu.display.glue.hblank.hblank_at, ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok]
  rfl

theorem mem_vblank_at (p : ppu.Ppu) (v o l) :
    ppu.display.glue.vblank.vblank_at (mem p v o l) = ppu.display.glue.vblank.vblank_at p := by
  unfold ppu.display.glue.vblank.vblank_at
  simp only [mem_frame_ok, mem_hblank_line_at, mem_pace, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    bind_ok]
  rfl

theorem mem_first_at (p : ppu.Ppu) (v o l) :
    ppu.display.glue.lcd.first_at (mem p v o l) = ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.lcd.first_at
  simp only [mem_frame_ok, mem_mode3_of, mem_pace,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem mem_dmg_frame (p : ppu.Ppu) (v o l) :
    ppu.display.glue.lcd.dmg_frame (mem p v o l) = ppu.display.glue.lcd.dmg_frame p := by
  simp only [ppu.display.glue.lcd.dmg_frame, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    mem, bind_ok]

theorem mem_line_ready (p : ppu.Ppu) (v o l) :
    ppu.display.glue.scan.line_ready (mem p v o l) = ppu.display.glue.scan.line_ready p := by
  simp only [ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready,
    ppu.display.glue.mode3_of,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok]

theorem mem_oam_locks_at (p : ppu.Ppu) (v o l) :
    ppu.display.glue.oam_locks_at (mem p v o l) = ppu.display.glue.oam_locks_at p := by
  simp only [ppu.display.glue.oam_locks_at, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    mem, bind_ok]
  rfl

theorem mem_with_pace (p : ppu.Ppu) (v o l) (q : ppu.display.Pace) :
    { mem p v o l with pace := q } = mem { p with pace := q } v o l := rfl

theorem mem_off_at (p : ppu.Ppu) (v o l) :
    ppu.display.glue.lcd.off_at (mem p v o l) = ppu.display.glue.lcd.off_at p := by
  unfold ppu.display.glue.lcd.off_at
  simp only [mem_dmg_frame, mem_mode3_of, mem_pace, mem_with_pace, mem_line_ready, mem_oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem mem_line_of (p : ppu.Ppu) (v o l) :
    ppu.display.glue.scan.line_of (mem p v o l) = ppu.display.glue.scan.line_of p := by
  unfold ppu.display.glue.scan.line_of
  simp [mem, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]

theorem mem_first_dot_of (p : ppu.Ppu) (v o l) :
    ppu.display.glue.lcd.first_dot_of (mem p v o l) = ppu.display.glue.lcd.first_dot_of p := rfl

theorem mem_loop_of (p : ppu.Ppu) (v o l) :
    ppu.display.glue.loop_of (mem p v o l) = ppu.display.glue.loop_of p := by
  simp only [ppu.display.glue.loop_of, ppu.display.glue.mode3_of, ppu.display.glue.copy_pace,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled]
  rfl

theorem mem_registers (p : ppu.Ppu) (v o l) :
    ppu.display.glue.registers (mem p v o l) = ppu.display.glue.registers p := by
  simp only [ppu.display.glue.registers, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    mem, bind_ok]

theorem mem_first_dot (p : ppu.Ppu) (v o l) :
    ppu.display.glue.first_dot (mem p v o l) = ppu.display.glue.first_dot p := by
  simp only [ppu.display.glue.first_dot, ppu.display.glue.mode3_of,
    ppu.display.glue.starts_loop, ppu.display.pos,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, mem]
  rfl

theorem mem_dot_done (p : ppu.Ppu) (v o l) :
    ppu.display.glue.dot_done (mem p v o l) = ppu.display.glue.dot_done p := by
  simp only [ppu.display.glue.dot_done, ppu.display.glue.in_frame, ppu.display.glue.clock_at,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of, ppu.display.glue.oam_locks_at,
    ppu.display.glue.clock_lead,
    ppu.display.glue.lead_fits, ppu.display.glue.object_ready, ppu.display.glue.loop_ready,
    ppu.display.glue.rests_in_loop, ppu.display.glue.first_dot,
    ppu.display.glue.loop_of,
    ppu.display.glue.copy_pace,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok]
  rfl

theorem mem_scan_at (p : ppu.Ppu) (v o)
    (c : ppu.display.objects.relation.CeresSide) (h : I32) :
    ppu.display.glue.scan.scan_at (mem p v o p.core.d.oam_latches) c h = ppu.display.glue.scan.scan_at p c h := by
  simp only [ppu.display.glue.scan.scan_at, ppu.display.glue.scan.scan_frame,
    ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.scan_pace,
    ppu.display.glue.scan.timing_at, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of, ppu.display.glue.oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok]
  rfl

theorem mem_tail_at (p : ppu.Ppu) (v o)
    (c : ppu.display.objects.relation.CeresSide) (h : I32) :
    ppu.display.glue.scan.tail_at (mem p v o p.core.d.oam_latches) c h = ppu.display.glue.scan.tail_at p c h := by
  simp only [ppu.display.glue.scan.tail_at, ppu.display.glue.scan.scan_frame,
    ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.tail_pace,
    ppu.display.glue.scan.timing_at, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of, ppu.display.glue.oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, mem, bind_ok]
  rfl

end ceres_core.mem_frame
