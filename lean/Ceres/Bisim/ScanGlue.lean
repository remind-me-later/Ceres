import Ceres.Bisim.GlueLine
import Ceres.Bisim.ScanDots
import Ceres.Bisim.Length
import Ceres.Bisim.DmaSeen
import Ceres.Bisim.Unbind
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

variable {vram : ppu.vram.Vram}

/-- What Kani's scan glue harnesses prove, part by part: each beside any
OAM DMA the PPU sees (`dma`), the ghost `gx` of the X the reads latched
kept (`ghost_at`), the state machine's step a read on (`ghost_dot`). -/
-- @kani ppu::display::glue::proofs::glue_scan_start
-- @kani ppu::display::glue::proofs::glue_scan_machine
-- @kani ppu::display::glue::proofs::glue_scan_rest
def KaniScanGlue : Prop :=
  (∀ ppu c h ints n dma gx, scan_start_from ppu c h = ok true →
    ∃ p, scan_start_agrees ppu c h ints n dma gx = ok (true, p)) ∧
  (∀ ppu vram c h ints n dma gx, scan_machine_from ppu c h = ok true →
    ∃ p c' gx', scan_machine_agrees ppu vram c h ints n dma gx = ok (true, p, c', gx')) ∧
  (∀ ppu c h ints n dma gx, scan_rest_from ppu c h = ok true →
    ∃ p, scan_rest_agrees ppu c h ints n dma gx = ok (true, p))

open ceres_core.ppu.display.glue.dma (seen_dma put_dma same_dma in_oam)

/-- In the scan's frame, the PPU's DMA is idle and does not run, on a
DMG-B. -/
theorem frame_ok_dma {p : ppu.Ppu} (h : ppu.display.glue.scan.frame_ok p = ok true) :
    p.core.model = .DmgB ∧ p.core.d.bus.dma_phase = .Idle ∧ p.core.d.bus.dma_runs = false := by
  unfold ppu.display.glue.scan.frame_ok at h
  unbind h [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift]
  obtain ⟨y, hy, _, -, _, -, y3, h3, _, -, _, -, rfl, -, -, -, -, -, -, -, -, rfl, hr, -, -, -⟩ := h
  refine ⟨?_, ?_, by simpa using hr⟩
  · cases hm : p.core.model <;>
      simp_all [Model.Insts.CoreCmpPartialEqModel.eq, Model.read_discriminant]
  · cases hd : p.core.d.bus.dma_phase <;> simp_all

/-- There, the DMA the PPU holds is within OAM. -/
theorem frame_in_oam {p : ppu.Ppu} (h : ppu.display.glue.scan.frame_ok p = ok true) :
    in_oam (seenDma p) = ok true := by
  unfold in_oam
  simp [seenDma, (frame_ok_dma h).2.1]

/-- There, the DMA hides nothing from the search. -/
theorem frame_hides_not {p : ppu.Ppu} (h : ppu.display.glue.scan.frame_ok p = ok true) :
    ppu.display.objects.PpuCore.dma_hides_object_search p.core = ok false := by
  obtain ⟨hm, -, hr⟩ := frame_ok_dma h
  unfold ppu.display.objects.PpuCore.dma_hides_object_search
    ppu.display.objects.PpuCore.search_dma_runs ppu.display.objects.PpuCore.search_sees_dma_ahead
    ppu.display.PpuCore.is_cgb_hardware
  simp [hm, hr, Model.is_cgb_hardware]
  split <;> simp

/-- The state machine's step starts in the scan's frame. -/
theorem machine_from_frame {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : scan_machine_from p c h = ok true) : ppu.display.glue.scan.frame_ok p = ok true := by
  unfold scan_machine_from at hs
  split at hs
  · simp at hs
  unbind hs [ppu.display.glue.scan.scan_frame]
  obtain ⟨y, ⟨y1, hf, y2, -, rfl⟩, hs⟩ := hs
  cases y1
  · simp at hs
  · exact hf

/-- A dot's part that saw the DMA it was given put back what the PPU held:
the PPU it left. -/
theorem put_held {q p : ppu.Ppu} (h : same_dma (seenDma q) (seenDma p) = ok true) :
    putDma q (seenDma p) = q := by
  rw [← same_dma_eq h, putDma_seen]

/-- The dot's first unit runs and leaves the PPU in the scan's frame. -/
-- @assumes glue-memories-through-hooks
theorem start_frame (k : KaniScanGlue) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : scan_start_from p c h = ok true) (ints) :
    ∃ p1 i1, ppu.display.Ppu.unit_start p ints = ok (true, p1, i1) ∧
      ppu.display.glue.scan.frame_ok p1 = ok true := by
  obtain ⟨_, h1⟩ := k.1 p c h ints 0#u8 (seenDma p) (Std.Array.repeat 40#usize 0#u8) hs
  unbind h1 [scan_start_agrees, seen_dma_eq, put_dma_eq, putDma_seen]
  obtain ⟨was, hwas, g0, hg0, r1, p1, ⟨i1, hu1⟩, l1, hl1, b1, hb1, k1, hk1, g1, hg1,
    rfl, rfl, rfl, rfl, hgg, -⟩ := h1
  rw [put_held hl1] at hb1
  exact ⟨p1, i1, hu1, machine_from_frame hb1⟩

/-- The PPU's dot in the scan, from a dot's start: the model's dot, on the Y
the PPU's search reads after the dot's first unit (`model_dot`), leaves
the PPU at the next dot's start, two half dots on, the line drawn and OAM's
byte `n` as they were; the ghost `gx`, where it held, holds a read on
(`ghost_dot`). -/
-- @assumes glue-memories-through-hooks
theorem scan_dot_at (k : KaniScanGlue) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : scan_start_from p c h = ok true) (ints n) (gx : Std.Array U8 40#usize) :
    ∃ p1 i1 c' h2 p' ints' gx', ppu.display.Ppu.unit_start p ints = ok (true, p1, i1) ∧
      model_dot p1 c h = ok c' ∧ ghost_dot p1 c gx h = ok gx' ∧ h + 2#i32 = ok h2 ∧
      ppuDot vram p ints = ok (p', ints') ∧ scan_at p' c' h2 = ok true ∧
      line_of p1 = line_of p ∧ line_of p' = line_of p ∧
      ByteKept p p1 n ∧ ByteKept p p' n ∧
      (ghost_at p c gx = ok true → ghost_at p' c' gx' = ok true) := by
  obtain ⟨_, h1⟩ := k.1 p c h ints n (seenDma p) gx hs
  unbind h1 [scan_start_agrees, seen_dma_eq, put_dma_eq, putDma_seen]
  obtain ⟨was, hwas, g0, hg0, r1, p1, ⟨i1, hu1⟩, l1, hl1, b1, hb1, k1, hk1, g1, hg1,
    rfl, rfl, rfl, rfl, hgg, -⟩ := h1
  have hsd := same_dma_eq hl1
  rw [put_held hl1] at hb1 hk1 hg1
  obtain ⟨_, _, _, h2⟩ := k.2.1 p1 vram c h i1 n (seenDma p1) gx hb1
  have hio : in_oam (seenDma p1) = ok true := frame_in_oam (machine_from_frame hb1)
  unbind h2 [scan_machine_agrees, seen_dma_eq, put_dma_eq, putDma_seen, hio, ite_true]
  obtain ⟨was2, hwas2, g1', hg1', gx1, hgx1, c1, hc1, p2, ⟨i2, hst⟩, l2, hl2, hh, hhh, b2, hb2,
    k2, hk2, g2, hg2, rfl, rfl, rfl, hgg2, -, -, -⟩ := h2
  rw [put_held hl2] at hb2 hk2 hg2
  obtain ⟨_, h3⟩ := k.2.2 p2 c1 hh i2 n (seenDma p2) gx1 hb2
  unbind h3 [scan_rest_agrees, seen_dma_eq, put_dma_eq, putDma_seen]
  obtain ⟨was3, hwas3, g2', hg2', p3, hue1, r2, p4, ⟨i4, hu2⟩, p5, hue2, l3, hl3, b3, hb3,
    k3, hk3, g3, hg3, hr2, rfl, rfl, rfl, hgg3, -⟩ := h3
  rw [put_held hl3] at hb3 hk3 hg3
  have e1 := keeps_of hwas hk1
  have e2 := keeps_of hwas2 hk2
  have e3 := keeps_of hwas3 hk3
  refine ⟨p1, i1, c1, hh, p5, i4, gx1, hu1, hc1, hgx1, hhh, ?_, hb3, e1.1,
    e3.1.trans (e2.1.trans e1.1), e1.2, (e1.2.trans e2.2).trans e3.2, ?_⟩
  · have hr2' : r2 = false := by simpa using hr2
    unfold ppuDot ppu.display.Ppu.run_display
    simp [hu1, hst, hue1, hu2, hr2', hue2]
  · intro hg
    rw [hg0] at hg
    obtain rfl := Result.ok_injective hg
    simp only [decide_true, Bool.not_true, Bool.false_or] at hgg hgg2 hgg3
    subst hgg
    rw [hg1] at hg1'
    obtain rfl := Result.ok_injective hg1'
    subst hgg2
    rw [hg2] at hg2'
    obtain rfl := Result.ok_injective hg2'
    subst hgg3
    exact hg3

/-- The PPU's dot in the scan, from a dot's start (`scan_dot_at`), the line
drawn and OAM as they were, the ghost `gx` a read on. -/
-- @assumes glue-memories-through-hooks
theorem scan_dot (k : KaniScanGlue) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : scan_start_from p c h = ok true) (ints) (gx : Std.Array U8 40#usize) :
    ∃ p1 i1 c' h2 p' ints' gx', ppu.display.Ppu.unit_start p ints = ok (true, p1, i1) ∧
      model_dot p1 c h = ok c' ∧ ghost_dot p1 c gx h = ok gx' ∧ h + 2#i32 = ok h2 ∧
      ppuDot vram p ints = ok (p', ints') ∧ scan_at p' c' h2 = ok true ∧
      line_of p1 = line_of p ∧ line_of p' = line_of p ∧ OamKept p p1 ∧ OamKept p p' ∧
      (ghost_at p c gx = ok true → ghost_at p' c' gx' = ok true) := by
  obtain ⟨p1, i1, c', h2, p', ints', gx', hu, hm, hg, hh, hd, hs', hl1, hl', -, -, hgh⟩ :=
    scan_dot_at (vram := vram) k hs ints 0#u8 gx
  refine ⟨p1, i1, c', h2, p', ints', gx', hu, hm, hg, hh, hd, hs', hl1, hl',
    oam_kept_each (fun x => x.2.1) hu fun n => ?_, oam_kept_each Prod.fst hd fun n => ?_, hgh⟩
  · obtain ⟨q1, j1, _, _, _, _, _, hu', -, -, -, -, -, -, -, hn, -, -⟩ := scan_dot_at
      (vram := vram) k hs ints n gx
    exact ⟨(true, q1, j1), hu', hn⟩
  · obtain ⟨_, _, _, _, q', j', _, -, -, -, -, hd', -, -, -, -, hn, -⟩ := scan_dot_at
      (vram := vram) k hs ints n gx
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
  let i1 ← lift (core.convert.num.FromU16U8.from p.pace.scan_index)
  let i2 ← i1 * ppu.oam.Oam.ENTRY_SIZE
  let i3 ← i2 + ppu.oam.Oam.ENTRY_Y
  ppu.display.objects.PpuCore.oam_read p.core i3

/-- A read no OAM DMA hides is the model's plain read. -/
theorem ceres_read_dma_false (c : CeresSide) (L) (y : U8) :
    ppu.display.objects.relation.ceres_read_dma c L y false =
      ppu.display.objects.relation.ceres_read c L y := by
  unfold ppu.display.objects.relation.ceres_read_dma ppu.display.objects.relation.ceres_read
  simp

/-- The glue's model dot is the scan model's dot (`ScanDots.lean`'s
`cerScan`), on the Y the PPU's search reads, any second. -/
theorem model_dot_scan {p : ppu.Ppu} {c c' : CeresSide} {h : I32} {L y}
    (hm : model_dot p c h = ok c') (hl : line_of p = ok L) (hy : scanY p = ok y)
    (hr : -3 ≤ h.val ∧ h.val ≤ 161) (y2 : U8)
    (hd : ppu.display.objects.PpuCore.dma_hides_object_search p.core = ok false) :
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
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hd, bind_ok,
      ceres_read_dma_false] at hm
    simp [hrt, hm, hh2]
  · have hdf : (decide (i1 = 1#i32) && decide (h ≤ 153#i32)) = false := by
      simpa [Bool.and_eq_true] using hb
    simp only [hdf, Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hm
    subst hm
    have hrf : reads h = false := by rw [hrd]; exact decide_eq_false hb
    simp [hrf, hh2]

/-- What Kani's harnesses of the scan's end prove (`glue_scan_tail_*`):
from its last read and each dot of its tail, the PPU's dot, the model's
beside it, leaves the tail's next dot, or mode 3's start; beside any OAM
DMA, the ghost of the latched X kept, its last read on. -/
-- @kani ppu::display::glue::proofs::glue_scan_tail_*
def KaniScanTail : Prop :=
  ∀ ppu vram c h ints n dma gx, tail_from ppu c h = ok true →
    ∃ p c' gx', tail_agrees ppu vram c h ints n dma gx = ok (true, p, c', gx')

/-- A dot's start in the scan is in the scan's frame. -/
theorem scan_at_frame {p : ppu.Ppu} {c : CeresSide} {h : I32} (hs : scan_at p c h = ok true) :
    ppu.display.glue.scan.frame_ok p = ok true := by
  unfold scan_at at hs
  unbind hs [ppu.display.glue.scan.scan_frame]
  obtain ⟨y, ⟨y1, hf, y2, -, rfl⟩, hs⟩ := hs
  cases y1
  · simp at hs
  · exact hf

/-- So is one in the tail. -/
theorem tail_at_frame {p : ppu.Ppu} {c : CeresSide} {h : I32} (ht : tail_at p c h = ok true) :
    ppu.display.glue.scan.frame_ok p = ok true := by
  unfold tail_at at ht
  split at ht
  · simp at ht
  unbind ht [ppu.display.glue.scan.scan_frame]
  obtain ⟨y, ⟨y1, hf, y2, -, rfl⟩, ht⟩ := ht
  cases y1
  · simp at ht
  · exact hf

theorem tail_from_frame {p : ppu.Ppu} {c : CeresSide} {h : I32} (ht : tail_from p c h = ok true) :
    ppu.display.glue.scan.frame_ok p = ok true := by
  unfold tail_from at ht
  split at ht
  · exact scan_at_frame ht
  · split at ht
    · exact tail_at_frame ht
    · simp at ht

/-- A dot of the scan's end: the PPU's dot, the model's (`model_dot`)
beside it, leaves the tail's next dot or, from `161`, mode 3's start, the
line drawn and OAM's byte `n` as they were; the ghost `gx`, where it held,
holds a read on (`ghost_dot`). -/
-- @assumes glue-memories-through-hooks
theorem tail_dot_at (k : KaniScanTail) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : tail_from p c h = ok true) (ints n) (gx : Std.Array U8 40#usize) :
    ∃ c' p' ints' gx', model_dot p c h = ok c' ∧ ghost_dot p c gx h = ok gx' ∧
      ppuDot vram p ints = ok (p', ints') ∧
      ((h = 161#i32 ∧ mode3_start_at p' c' = ok true) ∨
        (h ≠ 161#i32 ∧ ∃ h2, h + 2#i32 = ok h2 ∧ tail_at p' c' h2 = ok true)) ∧
      line_of p' = line_of p ∧ ByteKept p p' n ∧
      (ghost_at p c gx = ok true → ghost_at p' c' gx' = ok true) := by
  obtain ⟨_, _, _, ht⟩ := k p vram c h ints n (seenDma p) gx hs
  have hio : in_oam (seenDma p) = ok true := frame_in_oam (tail_from_frame hs)
  unbind ht [tail_agrees, seen_dma_eq, put_dma_eq, putDma_seen, hio, ite_true]
  obtain ⟨was, hwas, g0, hg0, gx1, hgx1, c1, hc1, p1, i1, hd1, p2, ⟨i2, hd2⟩, l, hl, o1, ho1,
    b, hb, g1, hg1, rfl, rfl, rfl, hgg, -, -, -⟩ := ht
  rw [put_held hl] at ho1 hb hg1
  refine ⟨c1, p2, i2, gx1, hc1, hgx1, by simp [ppuDot, hd1, hd2], ?_, (keeps_of hwas hb).1,
    (keeps_of hwas hb).2, ?_⟩
  · by_cases h161 : h = 161#i32
    · simp only [h161, ↓reduceIte] at ho1
      exact Or.inl ⟨h161, ho1⟩
    · simp only [h161, ↓reduceIte] at ho1
      obtain ⟨h2, hh2, ho1⟩ := bind_eq_ok ho1
      exact Or.inr ⟨h161, h2, hh2, ho1⟩
  · intro hg
    rw [hg0] at hg
    obtain rfl := Result.ok_injective hg
    have : g1 = true := by simpa using hgg
    rw [hg1, this]

/-- A dot of the scan's end (`tail_dot_at`), the line drawn and OAM as they
were. -/
-- @assumes glue-memories-through-hooks
theorem tail_dot (k : KaniScanTail) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : tail_from p c h = ok true) (ints) (gx : Std.Array U8 40#usize) :
    ∃ c' p' ints' gx', model_dot p c h = ok c' ∧ ghost_dot p c gx h = ok gx' ∧
      ppuDot vram p ints = ok (p', ints') ∧
      ((h = 161#i32 ∧ mode3_start_at p' c' = ok true) ∨
        (h ≠ 161#i32 ∧ ∃ h2, h + 2#i32 = ok h2 ∧ tail_at p' c' h2 = ok true)) ∧
      line_of p' = line_of p ∧ OamKept p p' ∧
      (ghost_at p c gx = ok true → ghost_at p' c' gx' = ok true) := by
  obtain ⟨c', p', ints', gx', hm, hg, hd, hcase, hl, -, hgh⟩ := tail_dot_at k hs ints 0#u8 gx
  refine ⟨c', p', ints', gx', hm, hg, hd, hcase, hl, oam_kept_each Prod.fst hd fun n => ?_, hgh⟩
  obtain ⟨_, q', j', _, -, -, hd', -, -, hn, -⟩ := tail_dot_at k hs ints n gx
  exact ⟨(q', j'), hd', hn⟩

/-- The scan's tail's glue holds the PPU in `Mode3Start` or
`Mode3PalettesLock`. -/
theorem tail_pace_state {p : ppu.Ppu} {c h} (hs : tail_pace p c h = ok true) :
    p.pace.state = .Mode3Start ∨ p.pace.state = .Mode3PalettesLock := by
  unfold tail_pace at hs
  obtain ⟨_, -, hs⟩ := bind_eq_ok hs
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
    ∃ l, loop_of p = ok l ∧ CerStartInv ⟨p, l, 0#u8, vram⟩ := by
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

/-- Putting back the DMA the PPU holds leaves the PPU as it was. -/
theorem put_seen_of {q : ppu.Ppu} {d : ppu.display.glue.dma.DmaSeen} (h : seenDma q = d) :
    putDma q d = q := by
  subst h
  exact putDma_seen q

/-- `scan_dot_at` beside an OAM DMA `d` the PPU sees (the machine puts it
in before the dot): each part sees `d` and puts back what the PPU held, so
the dot runs on `putDma p d` and leaves the PPU, what it held put back, at
the next dot's start. -/
-- @assumes glue-memories-through-hooks
theorem scan_dot_at_dma (k : KaniScanGlue) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : scan_start_from p c h = ok true) (ints n) (gx : Std.Array U8 40#usize)
    (d : ppu.display.glue.dma.DmaSeen) (hio : in_oam d = ok true) :
    ∃ p1 i1 c' h2 p' ints' gx', ppu.display.Ppu.unit_start (putDma p d) ints = ok (true, p1, i1) ∧
      model_dot p1 c h = ok c' ∧ ghost_dot p1 c gx h = ok gx' ∧ h + 2#i32 = ok h2 ∧
      ppuDot vram (putDma p d) ints = ok (p', ints') ∧ seenDma p1 = d ∧ seenDma p' = d ∧
      scan_at (putDma p' (seenDma p)) c' h2 = ok true ∧
      line_of (putDma p' (seenDma p)) = line_of p ∧
      ByteKept p (putDma p' (seenDma p)) n ∧
      (ghost_at p c gx = ok true → ghost_at (putDma p' (seenDma p)) c' gx' = ok true) := by
  obtain ⟨_, h1⟩ := k.1 p c h ints n d gx hs
  unbind h1 [scan_start_agrees, seen_dma_eq, put_dma_eq, putDma_seen]
  obtain ⟨was, hwas, g0, hg0, r1, p1, ⟨i1, hu1⟩, l1, hl1, b1, hb1, k1, hk1, g1, hg1,
    rfl, rfl, rfl, rfl, hgg, -⟩ := h1
  have hsd := same_dma_eq hl1
  have hp1 := put_seen_of hsd
  obtain ⟨_, _, _, h2⟩ := k.2.1 _ vram c h i1 n d gx hb1
  unbind h2 [scan_machine_agrees, seen_dma_eq, put_dma_eq, putDma_put, seenDma_put, hp1,
    hio, ite_true]
  obtain ⟨was2, hwas2, g1', hg1', gx1, hgx1, c1, hc1, p2, ⟨i2, hst⟩, l2, hl2, hh, hhh, b2, hb2,
    k2, hk2, g2, hg2, rfl, rfl, rfl, hgg2, -, -, -⟩ := h2
  have hsd2 := same_dma_eq hl2
  have hp2 := put_seen_of hsd2
  obtain ⟨_, h3⟩ := k.2.2 _ c1 hh i2 n d gx1 hb2
  unbind h3 [scan_rest_agrees, seen_dma_eq, put_dma_eq, putDma_put, seenDma_put, hp2]
  obtain ⟨was3, hwas3, g2', hg2', p3, hue1, r2, p4, ⟨i4, hu2⟩, p5, hue2, l3, hl3, b3, hb3,
    k3, hk3, g3, hg3, hr2, rfl, rfl, rfl, hgg3, -⟩ := h3
  have e1 := keeps_of hwas hk1
  have e2 := keeps_of hwas2 hk2
  have e3 := keeps_of hwas3 hk3
  have hd' := same_dma_eq hl3
  refine ⟨p1, i1, c1, hh, p5, i4, gx1, hu1, hc1, hgx1, hhh, ?_, hsd, hd', hb3,
    e3.1.trans (e2.1.trans e1.1), (e1.2.trans e2.2).trans e3.2, ?_⟩
  · have hr2' : r2 = false := by simpa using hr2
    unfold ppuDot ppu.display.Ppu.run_display
    simp [hu1, hst, hue1, hu2, hr2', hue2]
  · intro hg
    rw [hg0] at hg
    obtain rfl := Result.ok_injective hg
    subst hgg
    rw [hg1] at hg1'
    obtain rfl := Result.ok_injective hg1'
    subst hgg2
    rw [hg2] at hg2'
    obtain rfl := Result.ok_injective hg2'
    subst hgg3
    exact hg3

/-- `tail_dot_at` beside an OAM DMA `d` the PPU sees. -/
-- @assumes glue-memories-through-hooks
theorem tail_dot_at_dma (k : KaniScanTail) {p : ppu.Ppu} {c : CeresSide} {h : I32}
    (hs : tail_from p c h = ok true) (ints n) (gx : Std.Array U8 40#usize)
    (d : ppu.display.glue.dma.DmaSeen) (hio : in_oam d = ok true) :
    ∃ c' p' ints' gx', model_dot (putDma p d) c h = ok c' ∧
      ghost_dot (putDma p d) c gx h = ok gx' ∧
      ppuDot vram (putDma p d) ints = ok (p', ints') ∧ seenDma p' = d ∧
      ((h = 161#i32 ∧ mode3_start_at (putDma p' (seenDma p)) c' = ok true) ∨
        (h ≠ 161#i32 ∧ ∃ h2, h + 2#i32 = ok h2 ∧
          tail_at (putDma p' (seenDma p)) c' h2 = ok true)) ∧
      line_of (putDma p' (seenDma p)) = line_of p ∧
      ByteKept p (putDma p' (seenDma p)) n ∧
      (ghost_at p c gx = ok true → ghost_at (putDma p' (seenDma p)) c' gx' = ok true) := by
  obtain ⟨_, _, _, ht⟩ := k p vram c h ints n d gx hs
  unbind ht [tail_agrees, seen_dma_eq, put_dma_eq, putDma_seen, hio, ite_true]
  obtain ⟨was, hwas, g0, hg0, gx1, hgx1, c1, hc1, p1, i1, hd1, p2, ⟨i2, hd2⟩, l, hl, o1, ho1,
    b, hb, g1, hg1, rfl, rfl, rfl, hgg, -, -, -⟩ := ht
  refine ⟨c1, p2, i2, gx1, hc1, hgx1, by simp [ppuDot, hd1, hd2], same_dma_eq hl, ?_,
    (keeps_of hwas hb).1, (keeps_of hwas hb).2, ?_⟩
  · by_cases h161 : h = 161#i32
    · simp only [h161, ↓reduceIte] at ho1
      exact Or.inl ⟨h161, ho1⟩
    · simp only [h161, ↓reduceIte] at ho1
      obtain ⟨h2, hh2, ho1⟩ := bind_eq_ok ho1
      exact Or.inr ⟨h161, h2, hh2, ho1⟩
  · intro hg
    rw [hg0] at hg
    obtain rfl := Result.ok_injective hg
    have : g1 = true := by simpa using hgg
    rw [hg1, this]

end ceres_core.glue
