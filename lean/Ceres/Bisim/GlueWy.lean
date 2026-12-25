import Ceres.Bisim.LcdGlue
open Aeneas Aeneas.Std Result

/-!
# WY's match from one M-cycle to the next

Ceres's match follows the netlist's over an M-cycle's dots (`wy_follows`, kept by
each glue's dot). Kani proves that where the four have run, the PPU in one of the
glue's places as the M-cycle ends (`placed`), the next begins with the match the
netlist's latch then holds (`latched`): `glue_wy_next_begins`
(`ceres-core/src/ppu/display/glue/wy.rs`). `KaniWyNext` is that claim, `wy_next`
takes it to the next M-cycle's start.
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue
open ceres_core.bisim (bind_eq_ok)

/-- What Kani's `glue_wy_next_begins` proves. -/
-- @kani ppu::display::glue::proofs::glue_wy_next_begins
def KaniWyNext : Prop := ∀ ppu h place before, wy.next_begins ppu h place before = ok true

/-- The PPU is a DMG-B's in DMG mode at single speed, the LCD on: what the glue's
frames hold (`frame_ok`, `in_frame`), and `next_begins` takes. -/
def Taken (p : ppu.Ppu) : Prop :=
  p.core.model = .DmgB ∧ p.core.cgb_mode = .Dmg ∧ p.core.double_speed = false ∧
    p.core.lcdc &&& 128#u8 ≠ 0#u8

theorem frame_taken {p : ppu.Ppu} (h : scan.frame_ok p = ok true) : Taken p := by
  unfold scan.frame_ok at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true, bne_iff_ne,
    decide_eq_true_eq] at h
  have e0 : b = true := by tauto
  have e1 : b1 = true := by tauto
  subst e0 e1
  refine ⟨?_, ?_, Bool.eq_false_iff.mpr (by tauto), by tauto⟩
  · revert hb
    cases p.core.model <;>
      simp [Model.Insts.CoreCmpPartialEqModel.eq, Model.read_discriminant]
  · revert hb1
    cases p.core.cgb_mode <;> simp

theorem in_frame_taken {p : ppu.Ppu} (h : in_frame p = ok true) : Taken p := by
  unfold in_frame at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true, bne_iff_ne,
    decide_eq_true_eq] at h
  have e0 : b = true := by tauto
  have e1 : b1 = true := by tauto
  subst e0 e1
  refine ⟨?_, ?_, Bool.eq_false_iff.mpr (by tauto), by tauto⟩
  · revert hb
    cases p.core.model <;>
      simp [Model.Insts.CoreCmpPartialEqModel.eq, Model.read_discriminant]
  · revert hb1
    cases p.core.cgb_mode <;> simp

/-- The match an M-cycle ends with is the next's. -/
theorem wy_next (k : KaniWyNext) {p : ppu.Ppu} (ht : Taken p) {h : I32} {place : wy.Place}
    {before b : Bool} (hf : wy.wy_follows p ⟨before, 8#u8⟩ = ok true)
    (hp : ∀ x, wy.placed p h place = ok x → x = true)
    (hb : ∀ x, wy.latched p (decide (h = (-7)#i32)) before = ok x → x = b) :
    wy.wy_follows p ⟨b, 0#u8⟩ = ok true := by
  obtain ⟨h1, h2, h3, h4⟩ := ht
  have := k p h place before
  unfold wy.next_begins at this
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, h1, h2, h3, lift, ppu.LCDC_ON_B,
    Model.Insts.CoreCmpPartialEqModel.eq, Model.read_discriminant, hf, bind_ok] at this
  have h4' : (p.core.lcdc &&& 128#u8 != 0#u8) = true := by simpa using h4
  simp only [decide_true, Bool.and_self, h4', Bool.false_eq_true, not_false_eq_true, ↓reduceIte]
    at this
  obtain ⟨x, hx, this⟩ := bind_eq_ok this
  rw [hp x hx] at this
  simp only [↓reduceIte] at this
  obtain ⟨y, hy, this⟩ := bind_eq_ok this
  rwa [hb y hy] at this

/-! ### Where the PPU is as an M-cycle ends -/

theorem line_h_val {x : I32} (h : hblank.LINE_H = ok x) : x.val = 912 := by
  simp only [hblank.LINE_H, ppu.display.LINE_LENGTH] at h
  simpa using ceres_core.mode3.i32_mul_val h

/-- The scan's half dot is the PPU's timing's. -/
theorem scan_at_timing {p : ppu.Ppu} {c h} (hs : scan.scan_at p c h = ok true) :
    scan.timing_at p h = ok true := by
  unfold scan.scan_at at hs
  obtain ⟨b, -, hs⟩ := bind_eq_ok hs
  cases b
  · simp at hs
  simp only [↓reduceIte] at hs
  obtain ⟨b1, -, hs⟩ := bind_eq_ok hs
  obtain ⟨b2, h2, hs⟩ := bind_eq_ok hs
  obtain ⟨_, -, hs⟩ := bind_eq_ok hs
  simp only [Result.ok.injEq, Bool.and_eq_true] at hs
  rw [h2, hs.1.2]

theorem tail_at_timing {p : ppu.Ppu} {c h} (hs : scan.tail_at p c h = ok true) :
    scan.timing_at p h = ok true := by
  unfold scan.tail_at at hs
  split at hs
  · simp at hs
  obtain ⟨b, -, hs⟩ := bind_eq_ok hs
  cases b
  · simp at hs
  simp only [↓reduceIte] at hs
  obtain ⟨b1, -, hs⟩ := bind_eq_ok hs
  obtain ⟨b2, h2, hs⟩ := bind_eq_ok hs
  obtain ⟨_, -, hs⟩ := bind_eq_ok hs
  simp only [Result.ok.injEq, Bool.and_eq_true] at hs
  rw [h2, hs.1.2]

/-- The scan's tail sleeps in `Mode3Start` from `161` on. -/
theorem tail_at_start {p : ppu.Ppu} {c h} (ht : scan.tail_at p c h = ok true) :
    p.pace.state = .Mode3Start ↔ 161 ≤ h.val := by
  unfold scan.tail_at at ht
  split at ht
  · simp at ht
  obtain ⟨b, -, ht⟩ := bind_eq_ok ht
  cases b
  · simp at ht
  simp only [↓reduceIte] at ht
  obtain ⟨b1, hs, ht⟩ := bind_eq_ok ht
  repeat (obtain ⟨_, -, ht⟩ := bind_eq_ok ht)
  simp only [Result.ok.injEq, Bool.and_eq_true] at ht
  have : b1 = true := by tauto
  subst this
  unfold scan.tail_pace at hs
  obtain ⟨_, -, hs⟩ := bind_eq_ok hs
  obtain ⟨st, hst, hs⟩ := bind_eq_ok hs
  obtain ⟨⟨_, _⟩, -, hs⟩ := bind_eq_ok hs
  repeat (obtain ⟨_, -, hs⟩ := bind_eq_ok hs)
  simp only [Result.ok.injEq, Bool.and_eq_true] at hs
  have hb : st = true := by tauto
  subst hb
  split at hst
  · rename_i hc
    have hc : 161 ≤ h.val := by scalar_tac
    simp only [hc, iff_true]
    cases hs' : p.pace.state <;> simp [hs'] at hst ⊢
  · rename_i hc
    have hc : ¬ 161 ≤ h.val := by scalar_tac
    simp only [hc, iff_false]
    cases hs' : p.pace.state <;> simp [hs'] at hst ⊢

/-- The scan's PPU at an edge of its own is in the claim's scan. -/
theorem placed_scan {p : ppu.Ppu} {h : I32} (hs : wy.in_scan p.pace.state = ok true)
    (ht : scan.timing_at p h = ok true) (h1 : 1 ≤ h.val) (h2 : h.val ≤ 903) :
    ∀ x, wy.placed p h .Scan = ok x → x = true := by
  intro x hx
  unfold wy.placed at hx
  have hne : h ≠ (-7)#i32 := by rintro rfl; simp at h1
  rw [if_neg hne] at hx
  obtain ⟨i, hi, hx⟩ := bind_eq_ok hx
  obtain ⟨i1, hi1, hx⟩ := bind_eq_ok hx
  have v := line_h_val hi
  have v1 := ceres_core.mode3.i32_sub_val hi1
  split at hx
  · rename_i hc
    simp only [Bool.or_eq_true, decide_eq_true_eq] at hc
    exfalso; scalar_tac
  obtain ⟨_, -, hx⟩ := bind_eq_ok hx
  simpa [hs, ht, hne] using hx.symm

/-- Mode 3's states are in the claim's mode 3. -/
theorem placed_mode3 {p : ppu.Ppu} {h : I32} (hs : wy.in_mode3 p.pace.state = ok true)
    (h1 : 1 ≤ h.val) (h2 : h.val ≤ 903) : ∀ x, wy.placed p h .Mode3 = ok x → x = true := by
  intro x hx
  unfold wy.placed at hx
  have hne : h ≠ (-7)#i32 := by rintro rfl; simp at h1
  rw [if_neg hne] at hx
  obtain ⟨i, hi, hx⟩ := bind_eq_ok hx
  obtain ⟨i1, hi1, hx⟩ := bind_eq_ok hx
  have v := line_h_val hi
  have v1 := ceres_core.mode3.i32_sub_val hi1
  split at hx
  · rename_i hc
    simp only [Bool.or_eq_true, decide_eq_true_eq] at hc
    exfalso; scalar_tac
  obtain ⟨_, -, hx⟩ := bind_eq_ok hx
  simpa [hs, hne] using hx.symm

/-- HBlank's and VBlank's PPU, its line's clock a half dot behind. -/
theorem placed_rest {p : ppu.Ppu} {h : I32} {place : wy.Place}
    (hp : place = .HBlank ∧ hblank.hblank_at p = ok true ∨
      place = .VBlank ∧ vblank.vblank_at p = ok true)
    (hh : h.val = -7 ∧ lineClock p = 904 ∨
      1 ≤ h.val ∧ h.val ≤ 903 ∧ lineClock p = h.val - 1) :
    ∀ x, wy.placed p h place = ok x → x = true := by
  intro x hx
  unfold wy.placed at hx
  have key : ∀ clock : I32, clock.val = lineClock p →
      (∀ x, (do let i1 ← line_clock p; ok (decide (i1 = clock))) = ok x → x = true) := by
    intro clock hc x hx
    obtain ⟨i1, hi1, hx⟩ := bind_eq_ok hx
    obtain rfl := Result.ok_injective hx
    simp only [decide_eq_true_eq]
    exact IScalar.eq_of_val_eq ((line_clock_val hi1).trans hc.symm)
  split at hx
  · rename_i hc
    subst hc
    have hk : lineClock p = 904 := by
      rcases hh with h | h
      · exact h.2
      · simp at h
    obtain ⟨i, hi, hx⟩ := bind_eq_ok hx
    obtain ⟨clock, hcl, hx⟩ := bind_eq_ok hx
    have v := line_h_val hi
    have v1 := ceres_core.mode3.i32_sub_val hcl
    have hv : clock.val = lineClock p := by rw [hk, v1, v]; rfl
    rcases hp with ⟨rfl, ha⟩ | ⟨rfl, ha⟩
    all_goals
      simp only [ha, bind_ok, ↓reduceIte] at hx
      exact key clock hv x hx
  · rename_i hc
    have hk : 1 ≤ h.val ∧ h.val ≤ 903 ∧ lineClock p = h.val - 1 := by
      rcases hh with h' | h'
      · exact absurd (IScalar.eq_of_val_eq (h'.1.trans rfl)) hc
      · exact h'
    obtain ⟨i, hi, hx⟩ := bind_eq_ok hx
    obtain ⟨i1, hi1, hx⟩ := bind_eq_ok hx
    have v := line_h_val hi
    have v1 := ceres_core.mode3.i32_sub_val hi1
    split at hx
    · rename_i hc
      simp only [Bool.or_eq_true, decide_eq_true_eq] at hc
      exfalso; scalar_tac
    obtain ⟨clock, hcl, hx⟩ := bind_eq_ok hx
    have v2 := ceres_core.mode3.i32_sub_val hcl
    have hv : clock.val = lineClock p := by rw [hk.2.2, v2]; rfl
    rcases hp with ⟨rfl, ha⟩ | ⟨rfl, ha⟩
    all_goals
      simp only [ha, bind_ok, ↓reduceIte] at hx
      exact key clock hv x hx

/-- Line 0's PPU after the LCD is turned on, at its dot. -/
theorem placed_first {p : ppu.Ppu} {h d : I32} (hf : lcd.first_at p = ok true)
    (hd : lcd.first_dot_of p = ok d) (hh : h.val = 2 * d.val - 1) (h1 : 1 ≤ h.val)
    (h2 : h.val ≤ 903) : ∀ x, wy.placed p h .First = ok x → x = true := by
  intro x hx
  unfold wy.placed at hx
  have hne : h ≠ (-7)#i32 := by rintro rfl; simp at h1
  rw [if_neg hne] at hx
  obtain ⟨i, hi, hx⟩ := bind_eq_ok hx
  obtain ⟨i1, hi1, hx⟩ := bind_eq_ok hx
  have v := line_h_val hi
  have v1 := ceres_core.mode3.i32_sub_val hi1
  split at hx
  · rename_i hc
    simp only [Bool.or_eq_true, decide_eq_true_eq] at hc
    exfalso; scalar_tac
  obtain ⟨_, -, hx⟩ := bind_eq_ok hx
  simp only [hf, hd, bind_ok, ↓reduceIte] at hx
  obtain ⟨i2, hi2, hx⟩ := bind_eq_ok hx
  obtain ⟨i3, hi3, hx⟩ := bind_eq_ok hx
  obtain rfl := Result.ok_injective hx
  have w2 := ceres_core.mode3.i32_mul_val hi2
  have w3 := ceres_core.mode3.i32_sub_val hi3
  simp only [decide_eq_true_eq]
  refine IScalar.eq_of_val_eq ?_
  rw [w3, w2, hh]; rfl

/-- `FirstLineVramLock` sleeps from line 0's dot 82 on. -/
theorem first_vram_lock {p : ppu.Ppu} {d : I32} (hs : p.pace.state = .FirstLineVramLock)
    (hd : lcd.first_dot_of p = ok d) (h0 : 0 ≤ d.val) : 82 ≤ d.val := by
  unfold lcd.first_dot_of at hd
  rw [hs] at hd
  obtain ⟨⟨run, most⟩, hr, hd⟩ := bind_eq_ok hd
  have hrm : run.val = 84 ∧ most = 3#i32 := by
    simp only [lcd.first_run, ppu.display.MODE2_LENGTH] at hr
    obtain ⟨i, hi, hr⟩ := bind_eq_ok hr
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hr)
    exact ⟨by simpa using ceres_core.mode3.i32_add_val hi, rfl⟩
  change (if _ then _ else _) = _ at hd
  split at hd
  · obtain rfl := Result.ok_injective hd
    simp at h0
  · rename_i hc
    simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, not_lt] at hc
    obtain ⟨i, hi, hd⟩ := bind_eq_ok hd
    have v := ceres_core.mode3.i32_sub_val hi
    have v1 := ceres_core.mode3.i32_sub_val hd
    have h3 : most.val = 3 := by rw [hrm.2]; rfl
    have h1 : (1#i32 : I32).val = 1 := rfl
    have hc2 : p.pace.wait.val ≤ most.val := by scalar_tac
    omega

end ceres_core.glue
