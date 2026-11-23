import Ceres.Bisim.GlueDot
open Aeneas Aeneas.Std Result

/-!
# The PPU's dot in the OAM scan is the model's

Kani proves that a dot of ceres's PPU in the OAM scan is the scan's model's
(`ceres-core/src/ppu/display/glue/scan.rs`; the harnesses `glue_scan_*`),
as `Glue.lean` has it for mode 3: from a dot's start in the scan, the model
at `c` and the line's half dot `h` (`scan_at`, here the windows from the
first read to the last but one, `scan_start_from`), the dot's three parts
hold, each from what the one before leaves. `KaniScanGlue` is that claim.

Put together (`scan_dot`), the PPU's dot leaves the PPU at the next dot's
start, the model's dot taken: its read, where it reads, of the Y the PPU's
search reads (`model_dot`), two half dots on. That is the model's dot,
`ScanDots.lean`'s `cerScan`, on that Y.
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue.scan
open ceres_core.bisim (bind_eq_ok)
open ceres_core.ppu.display.objects.relation (CeresSide)

/-- What Kani's scan glue harnesses prove, part by part. -/
def KaniScanGlue : Prop :=
  (∀ ppu c h ints, scan_start_from ppu c h = ok true →
    ∃ p, scan_start_agrees ppu c h ints = ok (true, p)) ∧
  (∀ ppu c h ints, scan_machine_from ppu c h = ok true →
    ∃ p c', scan_machine_agrees ppu c h ints = ok (true, p, c')) ∧
  (∀ ppu c h ints, scan_rest_from ppu c h = ok true →
    ∃ p, scan_rest_agrees ppu c h ints = ok (true, p))

/-- The PPU's dot in the scan, from a dot's start: the model's dot, on the Y
the PPU's search reads after the dot's first unit (`model_dot`), leaves
the PPU at the next dot's start, two half dots on. -/
-- @assumes glue-memories-through-hooks
theorem scan_dot (k : KaniScanGlue) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : scan_start_from p c h = ok true) (ints) :
    ∃ p1 i1 c' h2 p' ints', ppu.display.Ppu.unit_start p ints = ok (true, p1, i1) ∧
      model_dot p1 c h = ok c' ∧ h + 2#i32 = ok h2 ∧
      ppuDot p ints = ok (p', ints') ∧ scan_at p' c' h2 = ok true := by
  obtain ⟨_, h1⟩ := k.1 p c h ints hs
  unfold scan_start_agrees at h1
  obtain ⟨⟨runs, d1, i1⟩, hu1, h1⟩ := bind_eq_ok h1
  obtain ⟨b1, hb1, h1⟩ := bind_eq_ok h1
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h1
  obtain ⟨⟨rfl, rfl⟩, -⟩ := h1
  obtain ⟨_, _, h2'⟩ := k.2.1 d1 c h i1 hb1
  unfold scan_machine_agrees at h2'
  obtain ⟨c1, hc1, h2'⟩ := bind_eq_ok h2'
  obtain ⟨⟨d2, i2⟩, hst, h2'⟩ := bind_eq_ok h2'
  obtain ⟨hh, hhh, h2'⟩ := bind_eq_ok h2'
  obtain ⟨b2, hb2, h2'⟩ := bind_eq_ok h2'
  simp only [Result.ok.injEq, Prod.mk.injEq] at h2'
  obtain ⟨rfl, -, -⟩ := h2'
  obtain ⟨_, h3⟩ := k.2.2 d2 c1 hh i2 hb2
  unfold scan_rest_agrees at h3
  obtain ⟨d3, he1, h3⟩ := bind_eq_ok h3
  obtain ⟨⟨runs2, d4, i4⟩, hu2, h3⟩ := bind_eq_ok h3
  obtain ⟨d5, he2, h3⟩ := bind_eq_ok h3
  obtain ⟨b3, hb3, h3⟩ := bind_eq_ok h3
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, decide_eq_true_eq,
    Bool.not_eq_true'] at h3
  obtain ⟨⟨hr2, rfl⟩, -⟩ := h3
  refine ⟨d1, i1, c1, hh, d5, i4, hu1, hc1, hhh, ?_, hb3⟩
  unfold ppuDot ppu.display.Ppu.run_display
  simp [hu1, hst, he1, hu2, hr2, he2]

/-- The next dot's start, from what a dot leaves, the model short of its
last read. -/
theorem scan_next {p : ppu.Ppu} {c : CeresSide} {h : I32} (hs : scan_at p c h = ok true)
    (hh : h.val ≤ 151) : scan_start_from p c h = ok true := by
  unfold scan_start_from
  rw [hs]
  simp only [bind_ok, Result.ok.injEq, Bool.true_and, decide_eq_true_eq]
  scalar_tac

end ceres_core.glue
