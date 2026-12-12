import Sketch.DmgVramSet
open Aeneas Aeneas.Std Result
namespace ceres_core.sketch.dmg.line
example (p : ppu.Ppu) (v) : ppu.display.glue.vblank.vblank_at (sv p v) = ppu.display.glue.vblank.vblank_at p := by
  rfl
example (p : ppu.Ppu) (v) : ppu.display.glue.vblank.vblank_at (sv p v) = ppu.display.glue.vblank.vblank_at p := by
  unfold ppu.display.glue.vblank.vblank_at
  simp only [sv_frame_ok]
end ceres_core.sketch.dmg.line
