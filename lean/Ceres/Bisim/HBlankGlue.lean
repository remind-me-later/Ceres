import Ceres.Bisim.ScanGlue
open Aeneas Aeneas.Std Result

/-!
# The PPU from mode 3's end to the scan

Kani proves that the PPU's dots from mode 3's end to the scan's first read
go as the scan's glue takes them (`ceres-core/src/ppu/display/glue/
hblank.rs`; the harnesses `glue_hblank_*`): from a dot's start there
(`hblank_at`: HBlank's states, the line's end and the next line's start,
the LCD timing's clock where the next run and its sleep put it), the dot
leaves the next such start, or, from the search's first wait, the scan's
first read with the model at its start (`scan_at` at `-3`, `model_start`).
`KaniHBlank` is that claim; `hblank_dot` puts it in the PPU's dot.
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue.hblank
open ceres_core.ppu.display.glue.scan (scan_at)
open ceres_core.bisim (bind_eq_ok)

/-- What Kani's harnesses of the dots between mode 3 and the scan prove. -/
def KaniHBlank : Prop :=
  ∀ ppu ints, hblank_from ppu = ok true → ∃ p, hblank_agrees ppu ints = ok (true, p)

/-- A dot from mode 3's end to the scan's first read: it leaves the next
such dot's start, or, from the search's first wait, the scan's first read,
the model at its start. -/
-- @assumes glue-memories-through-hooks
theorem hblank_dot (k : KaniHBlank) {p : ppu.Ppu} (h : hblank_at p = ok true) (ints) :
    ∃ p' ints', ppuDot p ints = ok (p', ints') ∧
      ((p.pace.state = .OamScanObject ∧
          ∃ c, model_start p' = ok c ∧ scan_at p' c (-3)#i32 = ok true) ∨
        (p.pace.state ≠ .OamScanObject ∧ hblank_at p' = ok true)) := by
  obtain ⟨_, hk⟩ := k p ints (by unfold hblank_from; exact h)
  unfold hblank_agrees at hk
  obtain ⟨⟨s, lead⟩, hm, hk⟩ := bind_eq_ok hk
  have hs : s = p.pace.state ∧ (lead = true ↔ p.pace.state = .OamScanObject) := by
    clear * - hm
    revert hm
    generalize p.pace.state = st
    cases st <;> simp [Result.ok.injEq] <;> intro h1 h2 <;> simp [← h1, ← h2]
  obtain ⟨rfl, hl⟩ := hs
  obtain ⟨⟨d1, i1⟩, hd1, hk⟩ := bind_eq_ok hk
  obtain ⟨⟨d2, i2⟩, hd2, hk⟩ := bind_eq_ok hk
  have hp : ({ p with pace := { p.pace with state := p.pace.state } } : ppu.Ppu) = p := rfl
  rw [hp] at hd1
  refine ⟨d2, i2, by simp [ppuDot, hd1, hd2], ?_⟩
  cases lead
  · simp only [Bool.false_eq_true, ↓reduceIte] at hk
    obtain ⟨b, hb, hk⟩ := bind_eq_ok hk
    simp only [Result.ok.injEq, Prod.mk.injEq] at hk
    obtain ⟨rfl, -⟩ := hk
    exact Or.inr ⟨fun he => by simpa using hl.2 he, hb⟩
  · simp only [↓reduceIte] at hk
    obtain ⟨c, hc, hk⟩ := bind_eq_ok hk
    obtain ⟨b, hb, hk⟩ := bind_eq_ok hk
    simp only [Result.ok.injEq, Prod.mk.injEq] at hk
    obtain ⟨rfl, -⟩ := hk
    exact Or.inl ⟨hl.1 rfl, c, hc, hb⟩

end ceres_core.glue
