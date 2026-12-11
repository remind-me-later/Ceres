import Sketch.DmgOamRead
open Aeneas Aeneas.Std Result

/-!
# The CPU's VRAM accesses in the line

VRAM joins the line as OAM did (`doc/memory-block.md`, step 3). Ceres's locks
for the CPU's VRAM come first: where its state machine has them
(`glue::vram_locks_of`, which the glue's frame holds).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-! ### Ceres's VRAM locks -/

/-- The states where both of ceres's VRAM locks are off, whatever the
search's index (`glue::vram_locks_of`). -/
def vramFree : ppu.display.state.State → Bool
  | .OamScanNext | .OamScanObject | .FirstLinePalettesLock | .FirstLineVramLock
  | .Mode3PalettesLock | .Mode3Start | .Mode3 | .Mode3WindowDelay | .Mode3ObjectWait
  | .Mode3ObjectFetch | .Mode3ObjectAttributes | .Mode3ObjectLow | .Mode3ObjectHigh
  | .Mode3Pixel => false
  | _ => true

/-- The states where both are on: mode 3's, and line 0's from `FirstLineMode3`'s
step (its palettes' lock). -/
def vramHeld : ppu.display.state.State → Bool
  | .FirstLinePalettesLock | .FirstLineVramLock
  | .Mode3PalettesLock | .Mode3Start | .Mode3 | .Mode3WindowDelay | .Mode3ObjectWait
  | .Mode3ObjectFetch | .Mode3ObjectAttributes | .Mode3ObjectLow | .Mode3ObjectHigh
  | .Mode3Pixel => true
  | _ => false

/-- Ceres's VRAM locks, where its locks are as its state has them. -/
theorem vram_lock {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true) :
    (vramFree p.pace.state = true →
      p.core.d.cpu.vram_read_blocked = false ∧ p.core.d.cpu.vram_write_blocked = false) ∧
    (vramHeld p.pace.state = true →
      p.core.d.cpu.vram_read_blocked = true ∧ p.core.d.cpu.vram_write_blocked = true) := by
  unfold ppu.display.glue.oam_locks_at at hl
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hl
  obtain ⟨⟨r, w⟩, -, hl⟩ := bind_eq_ok hl
  obtain ⟨⟨vr, vw⟩, hv, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hl
  have hr : p.core.d.cpu.vram_read_blocked = vr := hl.1.1.1.2
  have hw : p.core.d.cpu.vram_write_blocked = vw := hl.1.1.2
  unfold ppu.display.glue.vram_locks_of at hv
  rw [hr, hw]
  clear hl hr hw
  cases hs : p.pace.state <;> rw [hs] at hv <;> simp only [Result.ok.injEq, Prod.mk.injEq] at hv <;>
    simp [vramFree, vramHeld, ← hv.1, ← hv.2]

end ceres_core.sketch.dmg.line
