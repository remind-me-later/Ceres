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
open ceres_core.ppu.display.glue.scan (scan_at line_of)
open ceres_core.bisim (bind_eq_ok)

/-- What Kani's harnesses of the dots between mode 3 and the scan prove. -/
def KaniHBlank : Prop :=
  ∀ ppu ints, hblank_from ppu = ok true → ∃ p, hblank_agrees ppu ints = ok (true, p)

/-- A dot from mode 3's end to the scan's first read: it leaves the next
such dot's start, or, from the search's first wait, the scan's first read,
the model at its start; the LCD timing's clock two half dots on, OAM's Y
latch held, and the line drawn as it was, but LY one more where the dot
leaves the line's end (`ends_line`: `NextLine`'s run). -/
-- @assumes glue-memories-through-hooks
theorem hblank_dot (k : KaniHBlank) {p : ppu.Ppu} (h : hblank_at p = ok true) (ints) :
    ∃ p' ints', ppuDot p ints = ok (p', ints') ∧
      ((p.pace.state = .OamScanObject ∧
          ∃ c, model_start p' = ok c ∧ scan_at p' c (-3)#i32 = ok true) ∨
        (p.pace.state ≠ .OamScanObject ∧ hblank_at p' = ok true)) ∧
      (0 ≤ p.core.d.timing.h.val → p.core.d.timing.h.val ≤ 909 →
        p'.core.d.timing.h.val = p.core.d.timing.h.val + 2) ∧
      p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
      ∃ L L' e e', line_of p = ok L ∧ line_of p' = ok L' ∧ ends_line p.pace.state = ok e ∧
        ends_line p'.pace.state = ok e' ∧ L'.tall = L.tall ∧
        L'.ly.val = L.ly.val + (if e && !e' then 1 else 0) := by
  obtain ⟨_, hk⟩ := k p ints (by unfold hblank_from; exact h)
  unfold hblank_agrees at hk
  obtain ⟨⟨s, lead⟩, hm, hk⟩ := bind_eq_ok hk
  have hs : s = p.pace.state ∧ (lead = true ↔ p.pace.state = .OamScanObject) := by
    clear * - hm
    revert hm
    generalize p.pace.state = st
    cases st <;> simp [Result.ok.injEq] <;> intro h1 h2 <;> simp [← h1, ← h2]
  obtain ⟨rfl, hl⟩ := hs
  have hp : ({ p with pace := { p.pace with state := p.pace.state } } : ppu.Ppu) = p := rfl
  simp only [hp] at hk
  obtain ⟨pc, hpc, hk⟩ := bind_eq_ok hk
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨cp, hcp, hk⟩ := bind_eq_ok hk
  simp only [ppu.display.timing.LcdTiming.position, Result.ok.injEq] at hcp
  subst hcp
  obtain ⟨line, hline, hk⟩ := bind_eq_ok hk
  obtain ⟨e, he, hk⟩ := bind_eq_ok hk
  obtain ⟨⟨d1, i1⟩, hd1, hk⟩ := bind_eq_ok hk
  obtain ⟨⟨d2, i2⟩, hd2, hk⟩ := bind_eq_ok hk
  obtain ⟨o1, ho1, hk⟩ := bind_eq_ok hk
  obtain ⟨e', he', hk⟩ := bind_eq_ok hk
  obtain ⟨i, hi, hk⟩ := bind_eq_ok hk
  obtain ⟨ly1, hly1, hk⟩ := bind_eq_ok hk
  obtain ⟨t2, ht2, hk⟩ := bind_eq_ok hk
  obtain ⟨b1, hb1, hk⟩ := bind_eq_ok hk
  obtain ⟨pc1, hpc1, hk⟩ := bind_eq_ok hk
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc1
  subst hpc1
  obtain ⟨b2, hb2, hk⟩ := bind_eq_ok hk
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, decide_eq_true_eq] at hk
  obtain ⟨⟨rfl, ⟨rfl, hlat⟩, rfl⟩, -⟩ := hk
  refine ⟨d2, i2, by simp [ppuDot, hd1, hd2], ?_, ?_, hlat, ?_⟩
  · cases lead
    · simp only [Bool.false_eq_true, ↓reduceIte] at ho1
      exact Or.inr ⟨fun he => by simpa using hl.2 he, ho1⟩
    · simp only [↓reduceIte] at ho1
      obtain ⟨c, hc, ho1⟩ := bind_eq_ok ho1
      exact Or.inl ⟨hl.1 rfl, c, hc, ho1⟩
  · intro h0 h909
    dsimp only at ht2
    have v2 : t2.val = p.core.d.timing.h.val + 2 := by
      have := ceres_core.mode3.i32_add_val ht2
      simpa using this
    rw [ticked_eq hb1 (by omega) (by omega)]
    exact v2
  · refine ⟨line, { line with ly := ly1 }, e, e', hline, on_line_eq hb2, he, he', rfl, ?_⟩
    have := ceres_core.mode3.u8_add_val hly1
    simp only [lift, Result.ok.injEq] at hi
    rw [this, ← hi]
    unfold core.convert.num.FromU8Bool.from
    split <;> simp_all

end ceres_core.glue
