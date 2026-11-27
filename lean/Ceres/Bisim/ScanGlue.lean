import Ceres.Bisim.GlueLine
import Ceres.Bisim.ScanDots
import Ceres.Bisim.Length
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
`ScanDots.lean`'s `cerScan`, on that Y (`model_dot_scan`).
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue.scan
open ceres_core.ppu.display.glue (loop_of oam_byte)
open ceres_core.bisim (bind_eq_ok)
open ceres_core.ppu.display.objects.relation (CeresSide)

/-- What Kani's scan glue harnesses prove, part by part. -/
def KaniScanGlue : Prop :=
  (∀ ppu c h ints n, scan_start_from ppu c h = ok true →
    ∃ p, scan_start_agrees ppu c h ints n = ok (true, p)) ∧
  (∀ ppu c h ints n, scan_machine_from ppu c h = ok true →
    ∃ p c', scan_machine_agrees ppu c h ints n = ok (true, p, c')) ∧
  (∀ ppu c h ints n, scan_rest_from ppu c h = ok true →
    ∃ p, scan_rest_agrees ppu c h ints n = ok (true, p))

/-- The PPU's dot in the scan, from a dot's start: the model's dot, on the Y
the PPU's search reads after the dot's first unit (`model_dot`), leaves
the PPU at the next dot's start, two half dots on, the line drawn and OAM's
byte `n` as they were. -/
-- @assumes glue-memories-through-hooks
theorem scan_dot_at (k : KaniScanGlue) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : scan_start_from p c h = ok true) (ints n) :
    ∃ p1 i1 c' h2 p' ints', ppu.display.Ppu.unit_start p ints = ok (true, p1, i1) ∧
      model_dot p1 c h = ok c' ∧ h + 2#i32 = ok h2 ∧
      ppuDot p ints = ok (p', ints') ∧ scan_at p' c' h2 = ok true ∧
      line_of p1 = line_of p ∧ line_of p' = line_of p ∧
      oam_byte p1 n = oam_byte p n ∧ oam_byte p' n = oam_byte p n := by
  obtain ⟨_, h1⟩ := k.1 p c h ints n hs
  unfold scan_start_agrees at h1
  obtain ⟨was, hwas, h1⟩ := bind_eq_ok h1
  obtain ⟨⟨runs, d1, i1⟩, hu1, h1⟩ := bind_eq_ok h1
  obtain ⟨b1, hb1, h1⟩ := bind_eq_ok h1
  obtain ⟨n1, hn1, h1⟩ := bind_eq_ok h1
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h1
  obtain ⟨⟨⟨rfl, rfl⟩, rfl⟩, -⟩ := h1
  obtain ⟨_, _, h2'⟩ := k.2.1 d1 c h i1 n hb1
  unfold scan_machine_agrees at h2'
  obtain ⟨was2, hwas2, h2'⟩ := bind_eq_ok h2'
  obtain ⟨c1, hc1, h2'⟩ := bind_eq_ok h2'
  obtain ⟨⟨d2, i2⟩, hst, h2'⟩ := bind_eq_ok h2'
  obtain ⟨hh, hhh, h2'⟩ := bind_eq_ok h2'
  obtain ⟨b2, hb2, h2'⟩ := bind_eq_ok h2'
  obtain ⟨n2, hn2, h2'⟩ := bind_eq_ok h2'
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h2'
  obtain ⟨⟨rfl, rfl⟩, -, -⟩ := h2'
  obtain ⟨_, h3⟩ := k.2.2 d2 c1 hh i2 n hb2
  unfold scan_rest_agrees at h3
  obtain ⟨was3, hwas3, h3⟩ := bind_eq_ok h3
  obtain ⟨d3, he1, h3⟩ := bind_eq_ok h3
  obtain ⟨⟨runs2, d4, i4⟩, hu2, h3⟩ := bind_eq_ok h3
  obtain ⟨d5, he2, h3⟩ := bind_eq_ok h3
  obtain ⟨b3, hb3, h3⟩ := bind_eq_ok h3
  obtain ⟨n3, hn3, h3⟩ := bind_eq_ok h3
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, decide_eq_true_eq] at h3
  obtain ⟨⟨⟨hr2, rfl⟩, rfl⟩, -⟩ := h3
  have e1 := keeps_of hwas hn1
  have e2 := keeps_of hwas2 hn2
  have e3 := keeps_of hwas3 hn3
  refine ⟨d1, i1, c1, hh, d5, i4, hu1, hc1, hhh, ?_, hb3, e1.1, e3.1.trans (e2.1.trans e1.1), e1.2,
    e3.2.trans (e2.2.trans e1.2)⟩
  unfold ppuDot ppu.display.Ppu.run_display
  simp [hu1, hst, he1, hu2, hr2, he2]

/-- The PPU's dot in the scan, from a dot's start (`scan_dot_at`), the line
drawn and OAM as they were. -/
-- @assumes glue-memories-through-hooks
theorem scan_dot (k : KaniScanGlue) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : scan_start_from p c h = ok true) (ints) :
    ∃ p1 i1 c' h2 p' ints', ppu.display.Ppu.unit_start p ints = ok (true, p1, i1) ∧
      model_dot p1 c h = ok c' ∧ h + 2#i32 = ok h2 ∧
      ppuDot p ints = ok (p', ints') ∧ scan_at p' c' h2 = ok true ∧
      line_of p1 = line_of p ∧ line_of p' = line_of p ∧ OamKept p p1 ∧ OamKept p p' := by
  obtain ⟨p1, i1, c', h2, p', ints', hu, hm, hh, hd, hs', hl1, hl', -, -⟩ :=
    scan_dot_at k hs ints 0#u8
  refine ⟨p1, i1, c', h2, p', ints', hu, hm, hh, hd, hs', hl1, hl',
    oam_kept_each (fun x => x.2.1) hu fun n => ?_, oam_kept_each Prod.fst hd fun n => ?_⟩
  · obtain ⟨q1, j1, _, _, _, _, hu', -, -, -, -, -, -, hn, -⟩ := scan_dot_at k hs ints n
    exact ⟨(true, q1, j1), hu', hn⟩
  · obtain ⟨_, _, _, _, q', j', -, -, -, hd', -, -, -, -, hn⟩ := scan_dot_at k hs ints n
    exact ⟨(q', j'), hd', hn⟩

/-- The scan's frame is on a visible line. -/
theorem scan_frame_line {p : ppu.Ppu} (h : scan_frame p = ok true) :
    p.core.d.current_line.val < 144 := by
  unfold scan_frame at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, Result.ok.injEq,
    Bool.and_eq_true, decide_eq_true_eq, ppu.display.LINES, ppu.PX_HEIGHT] at h
  scalar_tac

/-- So are the scan's reads. -/
theorem scan_at_line {p : ppu.Ppu} {c : CeresSide} {h : I32} (hs : scan_at p c h = ok true) :
    p.core.d.current_line.val < 144 := by
  unfold scan_at at hs
  obtain ⟨b, hb, hs'⟩ := bind_eq_ok hs
  cases b
  · simp at hs'
  · exact scan_frame_line hb

/-- And its tail. -/
theorem tail_at_line {p : ppu.Ppu} {c : CeresSide} {h : I32} (ht : tail_at p c h = ok true) :
    p.core.d.current_line.val < 144 := by
  unfold tail_at at ht
  split at ht
  · simp at ht
  obtain ⟨b, hb, ht'⟩ := bind_eq_ok ht
  cases b
  · simp at ht'
  · exact scan_frame_line hb

theorem tail_from_line {p : ppu.Ppu} {c : CeresSide} {h : I32} (ht : tail_from p c h = ok true) :
    p.core.d.current_line.val < 144 := by
  unfold tail_from at ht
  split at ht
  · exact scan_at_line ht
  · split at ht
    · exact tail_at_line ht
    · simp at ht

/-- The next dot's start, from what a dot leaves, the model short of its
last read. -/
theorem scan_next {p : ppu.Ppu} {c : CeresSide} {h : I32} (hs : scan_at p c h = ok true)
    (hh : h.val ≤ 151) : scan_start_from p c h = ok true := by
  unfold scan_start_from
  rw [hs]
  simp only [bind_ok, Result.ok.injEq, Bool.true_and, decide_eq_true_eq]
  scalar_tac

open ceres_core.scan (cerScan reads spec_ok_exists)

/-- The Y the PPU's search reads, its index's sprite's. -/
def scanY (p : ppu.Ppu) : Result U8 := do
  let i1 ← lift (core.convert.num.FromU16U8.from p.pace.objs.index)
  let i2 ← i1 * ppu.oam.Oam.ENTRY_SIZE
  let i3 ← i2 + ppu.oam.Oam.ENTRY_Y
  ppu.display.objects.PpuCore.oam_read p.core i3

/-- The glue's model dot is the scan model's dot (`ScanDots.lean`'s
`cerScan`), on the Y the PPU's search reads, any second. -/
theorem model_dot_scan {p : ppu.Ppu} {c c' : CeresSide} {h : I32} {L y}
    (hm : model_dot p c h = ok c') (hl : line_of p = ok L) (hy : scanY p = ok y)
    (hr : -3 ≤ h.val ∧ h.val ≤ 161) (y2 : U8) :
    ∃ h2, cerScan L (c, h) (y, y2) = ok ((), (c', h2)) ∧ h + 2#i32 = ok h2 := by
  obtain ⟨h2, hh2, hh2v⟩ := spec_ok_exists
    (IScalar.add_spec (x := h) (y := 2#i32) (by scalar_tac) (by scalar_tac))
  refine ⟨h2, ?_, hh2⟩
  unfold model_dot at hm
  obtain ⟨i, hi, hm⟩ := bind_eq_ok hm
  obtain ⟨i1, hi1, hm⟩ := bind_eq_ok hm
  have vi := ceres_core.mode3.i32_add_val hi
  obtain ⟨z, hz, hzv⟩ := spec_ok_exists (IScalar.rem_spec i (y := 4#i32) (by simp))
  rw [hi1] at hz
  obtain rfl := Result.ok_injective hz
  have ht : Int.tmod (i.val) 4 = (h.val + 4) % 4 := by
    rw [vi]
    exact Int.tmod_eq_emod_of_nonneg (by simp; omega)
  simp only [show ((4#i32 : I32).val) = 4 from rfl] at hzv
  rw [ht] at hzv
  have hrd : reads h = decide (i1 = 1#i32 ∧ h ≤ 153#i32) := by
    simp only [reads, decide_eq_decide]
    constructor
    · rintro ⟨h1, -, h3⟩
      refine ⟨IScalar.eq_of_val_eq ?_, by scalar_tac⟩
      simp only [hzv]
      simp
      omega
    · rintro ⟨h1, h3⟩
      have := congrArg IScalar.val h1
      simp only [hzv] at this
      simp at this
      refine ⟨by omega, hr.1, by scalar_tac⟩
  unfold cerScan
  by_cases hb : i1 = 1#i32 ∧ h ≤ 153#i32
  · simp only [hb.1, hb.2, decide_true, Bool.and_self, ↓reduceIte] at hm
    obtain ⟨pc, hpc, hm⟩ := bind_eq_ok hm
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
    subst hpc
    obtain ⟨a1, ha1, hm⟩ := bind_eq_ok hm
    obtain ⟨a2, ha2, hm⟩ := bind_eq_ok hm
    obtain ⟨a3, ha3, hm⟩ := bind_eq_ok hm
    obtain ⟨y', hy', hm⟩ := bind_eq_ok hm
    obtain ⟨L', hl', hm⟩ := bind_eq_ok hm
    have hyy : y' = y := by
      unfold scanY at hy
      simp only [ha1, ha2, ha3, bind_ok] at hy
      exact Result.ok_injective (hy'.symm.trans hy)
    rw [hl] at hl'
    obtain rfl := Result.ok_injective hl'
    subst hyy
    have hrt : reads h = true := by rw [hrd]; exact decide_eq_true hb
    simp [hrt, hm, hh2]
  · have hdf : (decide (i1 = 1#i32) && decide (h ≤ 153#i32)) = false := by
      simpa [Bool.and_eq_true] using hb
    simp only [hdf, Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hm
    subst hm
    have hrf : reads h = false := by rw [hrd]; exact decide_eq_false hb
    simp [hrf, hh2]

/-- What Kani's harnesses of the scan's end prove (`glue_scan_tail_*`):
from its last read and each dot of its tail, the PPU's dot, the model's
beside it, leaves the tail's next dot, or mode 3's start. -/
def KaniScanTail : Prop :=
  ∀ ppu c h ints n, tail_from ppu c h = ok true →
    ∃ p c', tail_agrees ppu c h ints n = ok (true, p, c')

/-- A dot of the scan's end: the PPU's dot, the model's (`model_dot`)
beside it, leaves the tail's next dot or, from `161`, mode 3's start, the
line drawn and OAM's byte `n` as they were. -/
-- @assumes glue-memories-through-hooks
theorem tail_dot_at (k : KaniScanTail) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : tail_from p c h = ok true) (ints n) :
    ∃ c' p' ints', model_dot p c h = ok c' ∧ ppuDot p ints = ok (p', ints') ∧
      ((h = 161#i32 ∧ mode3_start_at p' c' = ok true) ∨
        (h ≠ 161#i32 ∧ ∃ h2, h + 2#i32 = ok h2 ∧ tail_at p' c' h2 = ok true)) ∧
      line_of p' = line_of p ∧ oam_byte p' n = oam_byte p n := by
  obtain ⟨_, _, ht⟩ := k p c h ints n hs
  unfold tail_agrees at ht
  obtain ⟨was, hwas, ht⟩ := bind_eq_ok ht
  obtain ⟨c1, hc1, ht⟩ := bind_eq_ok ht
  obtain ⟨⟨p1, i1⟩, hd1, ht⟩ := bind_eq_ok ht
  obtain ⟨⟨p2, i2⟩, hd2, ht⟩ := bind_eq_ok ht
  obtain ⟨o1, ho1, ht⟩ := bind_eq_ok ht
  obtain ⟨b, hb, ht⟩ := bind_eq_ok ht
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at ht
  obtain ⟨⟨rfl, rfl⟩, -, -⟩ := ht
  refine ⟨c1, p2, i2, hc1, by simp [ppuDot, hd1, hd2], ?_, keeps_of hwas hb⟩
  by_cases h161 : h = 161#i32
  · simp only [h161, ↓reduceIte] at ho1
    exact Or.inl ⟨h161, ho1⟩
  · simp only [h161, ↓reduceIte] at ho1
    obtain ⟨h2, hh2, ho1⟩ := bind_eq_ok ho1
    exact Or.inr ⟨h161, h2, hh2, ho1⟩

/-- A dot of the scan's end (`tail_dot_at`), the line drawn and OAM as they
were. -/
-- @assumes glue-memories-through-hooks
theorem tail_dot (k : KaniScanTail) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : tail_from p c h = ok true) (ints) :
    ∃ c' p' ints', model_dot p c h = ok c' ∧ ppuDot p ints = ok (p', ints') ∧
      ((h = 161#i32 ∧ mode3_start_at p' c' = ok true) ∨
        (h ≠ 161#i32 ∧ ∃ h2, h + 2#i32 = ok h2 ∧ tail_at p' c' h2 = ok true)) ∧
      line_of p' = line_of p ∧ OamKept p p' := by
  obtain ⟨c', p', ints', hm, hd, hcase, hl, -⟩ := tail_dot_at k hs ints 0#u8
  refine ⟨c', p', ints', hm, hd, hcase, hl, oam_kept_each Prod.fst hd fun n => ?_⟩
  obtain ⟨_, q', j', -, hd', -, -, hn⟩ := tail_dot_at k hs ints n
  exact ⟨(q', j'), hd', hn⟩

/-- The scan's tail's glue holds the PPU in `Mode3Start` or
`Mode3PalettesLock`. -/
theorem tail_pace_state {p : ppu.Ppu} {c h} (hs : tail_pace p c h = ok true) :
    p.pace.state = .Mode3Start ∨ p.pace.state = .Mode3PalettesLock := by
  unfold tail_pace at hs
  obtain ⟨st, hst, hs⟩ := bind_eq_ok hs
  obtain ⟨⟨_, _⟩, -, hs⟩ := bind_eq_ok hs
  repeat (obtain ⟨_, -, hs⟩ := bind_eq_ok hs)
  simp only [Result.ok.injEq, Bool.and_eq_true] at hs
  have hb : st = true := by tauto
  subst hb
  split at hst <;> (cases hs' : p.pace.state <;> simp [hs'] at hst ⊢)

theorem tail_at_state {p : ppu.Ppu} {c h} (ht : tail_at p c h = ok true) :
    p.pace.state = .Mode3Start ∨ p.pace.state = .Mode3PalettesLock := by
  unfold tail_at at ht
  split at ht
  · simp at ht
  obtain ⟨b, -, ht'⟩ := bind_eq_ok ht
  cases b
  · simp at ht'
  · simp only [↓reduceIte] at ht'
    obtain ⟨b1, hb1, ht'⟩ := bind_eq_ok ht'
    repeat (obtain ⟨_, -, ht'⟩ := bind_eq_ok ht')
    simp only [Result.ok.injEq, Bool.and_eq_true] at ht'
    have : b1 = true := by tauto
    subst this
    exact tail_pace_state hb1

/-- Mode 3's start, the scan done: ceres's line there, the loop the PPU
holds, as mode 3's first dot takes it (`CerStartInv`). -/
theorem mode3_start_inv {p : ppu.Ppu} {c : CeresSide} (h : mode3_start_at p c = ok true) :
    ∃ l, loop_of p = ok l ∧ CerStartInv ⟨p, l, 0#u8⟩ := by
  unfold mode3_start_at at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  simp only [↓reduceIte] at h
  obtain ⟨d, hd, h⟩ := bind_eq_ok h
  obtain ⟨f, hf, h⟩ := bind_eq_ok h
  obtain ⟨s, hs, h⟩ := bind_eq_ok h
  rw [ceres_core.mode3.start_val] at hs
  obtain rfl := Result.ok_injective hs
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨rfl, rfl⟩, hc⟩ := h
  obtain ⟨l, hl⟩ := dot_done_loop hd
  have hst : p.pace.state = .Mode3Start := by
    rcases tail_at_state hb with h1 | h1
    · exact h1
    · rcases first_dot_start hf with h2 | h2 <;> rw [h1] at h2 <;> cases h2
  refine ⟨l, hl, hd, hl, hf, Or.inl ⟨?_, rfl, hst⟩⟩
  rw [(loop_of_sleep hl).2.2]
  exact hc

end ceres_core.glue
