import Ceres.Bisim.LineDot
open Aeneas Aeneas.Std Result

/-!
# VRAM, ceres's side and the line's

The line holds VRAM (`NetLine.vram`); ceres's PPU holds it in `Vram`. They are
related by `VramCopy`: a DMG's bank (the first) and the 8192 bytes the CPU
addresses at 8000 to 9FFF alike. What keeps the relation through a step that
writes no VRAM is that ceres's PPU writes none of its own (`ppu-keeps-vram`).
-/

namespace ceres_core.bisim

/-- The line holds ceres's VRAM. -/
def VramCopy (p : ppu.Ppu) (n : ceres_core.linedot.NetLine) : Prop :=
  p.core.vram.vbk = false ∧ ∀ a : Nat, a < 8192 → p.core.vram.bytes.val[a]! = n.vram a

/-- A step of ceres's state `S`, whose PPU is `ppuOf s`, leaves the PPU's VRAM
as it was. -/
def KeepsVramBy {S I O : Type} (step : S → I → Result (O × S)) (ppuOf : S → ppu.Ppu) : Prop :=
  ∀ s i o s', step s i = ok (o, s') → (ppuOf s').core.vram = (ppuOf s).core.vram

/-- Where ceres's PPU writes no VRAM and the line's step leaves its own, the
relation holds after the step. -/
-- @assumes ppu-keeps-vram
theorem vramCopy_step {S I O : Type} {step : S → I → Result (O × S)} {ppuOf : S → ppu.Ppu}
    (K : KeepsVramBy step ppuOf) {s s' : S} {i : I} {o : O}
    {n n' : ceres_core.linedot.NetLine} (h : VramCopy (ppuOf s) n)
    (hs : step s i = ok (o, s')) (hn : n'.vram = n.vram) : VramCopy (ppuOf s') n' := by
  unfold VramCopy at *
  rw [K s i o s' hs, hn]
  exact h

end ceres_core.bisim
