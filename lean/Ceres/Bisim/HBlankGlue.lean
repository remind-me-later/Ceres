import Ceres.Bisim.ScanGlue
import Ceres.Bisim.DmaSeen
open Aeneas Aeneas.Std Result

/-!
# The PPU from mode 3's end to the scan

Kani proves that the PPU's dots from mode 3's end to the scan's first read
go as the scan's glue takes them (`ceres-core/src/ppu/display/glue/
hblank.rs`; the harnesses `glue_hblank_*`): from a dot's start there
(`hblank_at`: HBlank's states, the line's end and the next line's start,
the LCD timing's clock where the next run and its sleep put it), the dot
leaves the next such start, or, from the search's first wait, the scan's
first read with the model at its start (`scan_at` at `-3`, `model_start`);
and it does so beside any OAM DMA the PPU sees, which it leaves as it was
(`DmaSeen.lean`). `KaniHBlank` is that claim; `hblank_dot` puts it in the
PPU's dot, `hblank_beside` in its dot beside a DMA.
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue.hblank
open ceres_core.ppu.display.glue.scan (scan_at line_of)
open ceres_core.ppu.display.glue (oam_byte)
open ceres_core.bisim (bind_eq_ok)
open ceres_core.ppu.display.glue.dma (seen_dma put_dma)

variable {vram : ppu.vram.Vram}

/-- What Kani's harnesses of the dots between mode 3 and the scan prove. -/
-- @kani ppu::display::glue::proofs::glue_hblank_*
def KaniHBlank : Prop :=
  ∀ ppu vram ints n dma, hblank_from ppu = ok true →
    ∃ p, hblank_agrees ppu vram ints n dma = ok (true, p)

/-- `latches_are`'s: both latches as `latches_of` had them. -/
theorem latches_are_eq {p q : ppu.Ppu} {l} (h : ppu.display.glue.latches_of p = ok l)
    (h' : ppu.display.glue.latches_are q l = ok true) :
    q.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
      q.core.d.oam_latches.x = p.core.d.oam_latches.x := by
  simp only [ppu.display.glue.latches_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok,
    Result.ok.injEq] at h
  subst h
  simpa [ppu.display.glue.latches_are, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    Result.ok.injEq] using h'

/-- A dot from mode 3's end to the scan's first read, the PPU seeing the DMA
`dma`, which it leaves; what it saw before put back, the dot leaves the next
such dot's start, or, from the search's first wait, the scan's first read,
the model at its start; the line's clock (`lineClock`) two half dots on,
OAM's latches held, OAM's byte `n` as it was, and the line drawn as it was,
but LY one more where the dot leaves the line's end (`ends_line`:
`NextLine`'s run). -/
-- @assumes glue-memories-through-hooks
theorem hblank_beside_at (k : KaniHBlank) {p : ppu.Ppu} (h : hblank_at p = ok true) (ints n)
    (dma : ppu.display.glue.dma.DmaSeen) :
    ∃ q ints', ppuDot vram (putDma p dma) ints = ok (q, ints') ∧ seenDma q = dma ∧
    ∃ p', p' = putDma q (seenDma p) ∧
      ((p.pace.state = .OamScanObject ∧
          ∃ c, model_start p' = ok c ∧ scan_at p' c (-3)#i32 = ok true) ∨
        (p.pace.state ≠ .OamScanObject ∧ hblank_at p' = ok true)) ∧
      (0 ≤ lineClock p → lineClock p ≤ 909 → lineClock p' = lineClock p + 2) ∧
      (p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = p.core.d.oam_latches.x) ∧
      DotKept p p' n ∧
      ∃ L L' e e', line_of p = ok L ∧ line_of p' = ok L' ∧ ends_line p.pace.state = ok e ∧
        ends_line p'.pace.state = ok e' ∧ L'.tall = L.tall ∧
        L'.ly.val = L.ly.val + (if e && !e' then 1 else 0) := by
  obtain ⟨_, hk⟩ := k p vram ints n dma (by unfold hblank_from; exact h)
  unfold hblank_agrees at hk
  obtain ⟨⟨s, lead⟩, hm, hk⟩ := bind_eq_ok hk
  have hs : s = p.pace.state ∧ (lead = true ↔ p.pace.state = .OamScanObject) := by
    clear * - hm
    revert hm
    generalize p.pace.state = st
    cases st <;> simp [Result.ok.injEq] <;> intro h1 h2 <;> simp [← h1, ← h2]
  obtain ⟨rfl, hl⟩ := hs
  have hp : ({ p with pace := { p.pace with state := p.pace.state } } : ppu.Ppu) = p := rfl
  simp only at hk
  obtain ⟨clk, hclk, hk⟩ := bind_eq_ok hk
  obtain ⟨lts, hlts, hk⟩ := bind_eq_ok hk
  obtain ⟨was, hwas, hk⟩ := bind_eq_ok hk
  obtain ⟨e, he, hk⟩ := bind_eq_ok hk
  obtain ⟨held, hheld, hk⟩ := bind_eq_ok hk
  have hheld' : seen_dma p = ok held := hheld
  rw [seen_dma_eq] at hheld'
  obtain rfl := Result.ok_injective hheld'
  obtain ⟨d0, hd0, hk⟩ := bind_eq_ok hk
  have hd0' : put_dma p dma = ok d0 := hd0
  rw [put_dma_eq] at hd0'
  obtain rfl := Result.ok_injective hd0'
  obtain ⟨⟨d1, i1⟩, hd1, hk⟩ := bind_eq_ok hk
  obtain ⟨⟨q, i2⟩, hd2, hk⟩ := bind_eq_ok hk
  obtain ⟨ds, hds, hk⟩ := bind_eq_ok hk
  rw [seen_dma_eq] at hds
  obtain rfl := Result.ok_injective hds
  obtain ⟨left, hleft, hk⟩ := bind_eq_ok hk
  obtain ⟨d2, hput, hk⟩ := bind_eq_ok hk
  rw [put_dma_eq] at hput
  obtain hput := Result.ok_injective hput
  subst hput
  obtain ⟨o1, ho1, hk⟩ := bind_eq_ok hk
  obtain ⟨e', he', hk⟩ := bind_eq_ok hk
  obtain ⟨i, hi, hk⟩ := bind_eq_ok hk
  obtain ⟨ly1, hly1, hk⟩ := bind_eq_ok hk
  obtain ⟨t2, ht2, hk⟩ := bind_eq_ok hk
  obtain ⟨b1, hb1, hk⟩ := bind_eq_ok hk
  obtain ⟨bl, hbl, hk⟩ := bind_eq_ok hk
  obtain ⟨n', hn', hk⟩ := bind_eq_ok hk
  obtain ⟨b2, hb2, hk⟩ := bind_eq_ok hk
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, decide_eq_true_eq] at hk
  obtain ⟨⟨⟨rfl, ⟨rfl, rfl⟩, rfl⟩, rfl⟩, -⟩ := hk
  have hlat := latches_are_eq hlts hbl
  refine ⟨q, i2, by simp [ppuDot, hd1, hd2], same_dma_eq hleft, _, rfl, ?_, ?_, hlat,
    ⟨n', hn', byteKept_of hn' hwas hb2,
      (keeps_eq hb2).2.2.1.trans (kept_of_eq hwas).2.2.1.symm, wyKept_of hwas hb2⟩, ?_⟩
  · cases lead
    · simp only [Bool.false_eq_true, ↓reduceIte] at ho1
      exact Or.inr ⟨fun he => by simpa using hl.2 he, ho1⟩
    · simp only [↓reduceIte] at ho1
      obtain ⟨c, hc, ho1⟩ := bind_eq_ok ho1
      exact Or.inl ⟨hl.1 rfl, c, hc, ho1⟩
  · intro h0 h909
    have v0 : clk.val = lineClock p :=
      line_clock_val (hclk : ppu.display.glue.line_clock p = ok clk)
    have v2 : t2.val = clk.val + 2 := by
      have := ceres_core.mode3.i32_add_val ht2
      simpa using this
    rw [ticked_eq hb1 (by omega) (by omega)]
    omega
  · refine ⟨was.line, { was.line with ly := ly1 }, e, e', (kept_of_eq hwas).1, (keeps_eq hb2).1,
      he, he', rfl, ?_⟩
    have := ceres_core.mode3.u8_add_val hly1
    simp only [lift, Result.ok.injEq] at hi
    rw [this, ← hi]
    unfold core.convert.num.FromU8Bool.from
    split <;> simp_all

/-- A dot from mode 3's end to the scan's first read (`hblank_beside_at`,
the DMA as it is). -/
-- @assumes glue-memories-through-hooks
theorem hblank_dot_at (k : KaniHBlank) {p : ppu.Ppu} (h : hblank_at p = ok true) (ints n) :
    ∃ p' ints', ppuDot vram p ints = ok (p', ints') ∧
      ((p.pace.state = .OamScanObject ∧
          ∃ c, model_start p' = ok c ∧ scan_at p' c (-3)#i32 = ok true) ∨
        (p.pace.state ≠ .OamScanObject ∧ hblank_at p' = ok true)) ∧
      (0 ≤ lineClock p → lineClock p ≤ 909 → lineClock p' = lineClock p + 2) ∧
      (p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = p.core.d.oam_latches.x) ∧
      DotKept p p' n ∧
      ∃ L L' e e', line_of p = ok L ∧ line_of p' = ok L' ∧ ends_line p.pace.state = ok e ∧
        ends_line p'.pace.state = ok e' ∧ L'.tall = L.tall ∧
        L'.ly.val = L.ly.val + (if e && !e' then 1 else 0) := by
  obtain ⟨q, i', hd, hs, p', hp', hrest⟩ := hblank_beside_at k h ints n (seenDma p)
  rw [putDma_seen] at hd
  have : p' = q := by rw [hp', ← hs, putDma_seen]
  subst this
  exact ⟨_, i', hd, hrest⟩
/-- A dot from mode 3's end to the scan's first read (`hblank_dot_at`), OAM
as it was. -/
-- @assumes glue-memories-through-hooks
theorem hblank_dot (k : KaniHBlank) {p : ppu.Ppu} (h : hblank_at p = ok true) (ints) :
    ∃ p' ints', ppuDot vram p ints = ok (p', ints') ∧
      ((p.pace.state = .OamScanObject ∧
          ∃ c, model_start p' = ok c ∧ scan_at p' c (-3)#i32 = ok true) ∨
        (p.pace.state ≠ .OamScanObject ∧ hblank_at p' = ok true)) ∧
      (0 ≤ lineClock p → lineClock p ≤ 909 → lineClock p' = lineClock p + 2) ∧
      (p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = p.core.d.oam_latches.x) ∧
      OamKept p p' ∧
      ∃ L L' e e', line_of p = ok L ∧ line_of p' = ok L' ∧ ends_line p.pace.state = ok e ∧
        ends_line p'.pace.state = ok e' ∧ L'.tall = L.tall ∧
        L'.ly.val = L.ly.val + (if e && !e' then 1 else 0) := by
  obtain ⟨p', ints', hd, hcase, htk, hlat, -, hline⟩ := hblank_dot_at k h ints (anyOf 0#u8)
  refine ⟨p', ints', hd, hcase, htk, hlat, oam_kept_each Prod.fst hd fun n => ?_, hline⟩
  obtain ⟨q', j', hd', -, -, -, hn, -⟩ := hblank_dot_at k h ints n
  exact ⟨(q', j'), hd', hn⟩

/-- A dot from mode 3's end to the scan's first read beside an OAM DMA
(`hblank_beside_at`), OAM as it was: the DMA left as it was, and, what the
PPU saw before put back, all that `hblank_dot` has of a dot without one. -/
-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
-- @assumes glue-memories-through-hooks
theorem hblank_beside (k : KaniHBlank) {p : ppu.Ppu} (h : hblank_at p = ok true) (ints)
    (dma : ppu.display.glue.dma.DmaSeen) :
    ∃ q ints', ppuDot vram (putDma p dma) ints = ok (q, ints') ∧ seenDma q = dma ∧
    ∃ p', p' = putDma q (seenDma p) ∧
      ((p.pace.state = .OamScanObject ∧
          ∃ c, model_start p' = ok c ∧ scan_at p' c (-3)#i32 = ok true) ∨
        (p.pace.state ≠ .OamScanObject ∧ hblank_at p' = ok true)) ∧
      (0 ≤ lineClock p → lineClock p ≤ 909 → lineClock p' = lineClock p + 2) ∧
      (p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = p.core.d.oam_latches.x) ∧
      OamKept p p' ∧
      ∃ L L' e e', line_of p = ok L ∧ line_of p' = ok L' ∧ ends_line p.pace.state = ok e ∧
        ends_line p'.pace.state = ok e' ∧ L'.tall = L.tall ∧
        L'.ly.val = L.ly.val + (if e && !e' then 1 else 0) := by
  obtain ⟨q, i', hd, hs, p', hp', hcase, htk, hlat, -, hline⟩ := hblank_beside_at k h ints (anyOf 0#u8) dma
  refine ⟨q, i', hd, hs, p', hp', hcase, htk, hlat, ?_, hline⟩
  rw [hp']
  refine oam_kept_each (fun x : ppu.Ppu × interrupts.Interrupts => putDma x.1 (seenDma p)) hd
    fun n => ?_
  obtain ⟨q2, j2, hd2, -, p2, hp2, -, -, -, hn, -⟩ := hblank_beside_at k h ints n dma
  exact ⟨(q2, j2), hd2, by simp only [← hp2]; exact hn⟩

theorem line_h : ppu.display.glue.hblank.LINE_H = ok 912#i32 := by
  simp only [ppu.display.glue.hblank.LINE_H, ppu.display.LINE_LENGTH,
    ceres_core.mode3.i32_mul_eq (x := 2#i32) (y := 456#i32) (z := 912#i32) (by simp)]

/-- Where the clock may lead: the PPU's line clock valid, or HBlank's states
before the line end's resync on line 0 (`clock_lead`). -/
def LeadAt (p : ppu.Ppu) : Prop :=
  p.core.d.line_clock_valid = true ∨
    ((p.pace.state = .HBlankHdma ∨ p.pace.state = .HBlankPalettesUnlock ∨
      p.pace.state = .LineEnd) ∧ p.core.d.current_line = 0#u8)

/-- What `hblank_at` holds of the clock: the line's (`lineClock`) at the
next run (`run_at`), less the dots slept to it, the search's first wait two;
past the line's end states (`ends_line`), from `NextLine`'s run on; the
clock leads only before line 0's resync (`LeadAt`). -/
theorem hblank_line_clock {p : ppu.Ppu} {line : U8} (h : hblank_line_at p line = ok true) :
    ∃ run : I32, run_at p = ok run ∧ 0 ≤ run.val ∧ 1 ≤ p.pace.wait.val ∧
      0 ≤ lineClock p ∧
      lineClock p = run.val - 2 * (p.pace.wait.val - 1) ∧
      (p.pace.state = .OamScanObject → p.pace.wait = 2#i32) ∧
      (ends_line p.pace.state = ok false → 898 ≤ lineClock p) ∧
      line.val < 144 ∧ (ends_line p.pace.state = ok true → line.val < 143) ∧ LeadAt p := by
  unfold hblank_line_at at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  split at h
  swap
  · simp at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  split at h
  · simp at h
  rename_i hw
  obtain ⟨run, hrun, h⟩ := bind_eq_ok h
  obtain ⟨⟨s, s1, hb⟩, hm, h⟩ := bind_eq_ok h
  have hs : s = p.pace.state ∧ s1 = p.pace.state := by
    clear * - hm
    revert hm
    generalize p.pace.state = st
    cases st <;> simp [Result.ok.injEq] <;> intro h1 h2 _ <;> simp [← h1, ← h2]
  obtain ⟨rfl, rfl⟩ := hs
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨ending, hend, h⟩ := bind_eq_ok h
  obtain ⟨i3, hi3, h⟩ := bind_eq_ok h
  obtain ⟨lead, hlead, h⟩ := bind_eq_ok h
  obtain ⟨rs, hrs, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨i4, hi4, h⟩ := bind_eq_ok h
  obtain ⟨i5, hi5, h⟩ := bind_eq_ok h
  obtain ⟨at', hat, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨i6, hi6, h⟩ := bind_eq_ok h
  obtain ⟨i7, hi7, h⟩ := bind_eq_ok h
  rw [line_h] at hi7
  obtain rfl := Result.ok_injective hi7
  obtain ⟨i8, hi8, h⟩ := bind_eq_ok h
  have hi6' : ppu.display.glue.line_clock p = ok i6 := hi6
  have v6 := line_clock_val hi6'
  simp only [Result.ok.injEq, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq,
    Bool.not_eq_true] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨hA, hB⟩, hC⟩, hD⟩, -⟩, hF⟩, hG⟩, -⟩, hI⟩, -⟩ := h
  have hl : lead = true ↔ p.pace.state = .OamScanObject := by
    clear * - hlead
    revert hlead
    generalize p.pace.state = st
    cases st <;> simp [Result.ok.injEq]
  have hr : rs = true → (p.pace.state = .HBlankHdma ∨ p.pace.state = .HBlankPalettesUnlock ∨
      p.pace.state = .LineEnd) := by
    clear * - hrs
    revert hrs
    generalize p.pace.state = st
    cases st <;> simp [Result.ok.injEq]
  simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, not_lt] at hw
  have v4 := ceres_core.mode3.i32_sub_val hi4
  have v5 := ceres_core.mode3.i32_mul_val hi5
  have vat := ceres_core.mode3.i32_sub_val hat
  have ht : lineClock p = run.val - 2 * (p.pace.wait.val - 1) := by
    rw [← v6, hC, vat, v5, v4]
    simp only [show ((2#i32 : I32)).val = 2 from rfl, show ((1#i32 : I32)).val = 1 from rfl]
  have h0 : (0 : Int) ≤ run.val := hA
  have hw1 : (1 : Int) ≤ p.pace.wait.val := hw.1
  have v3 := (ceres_core.mode3.u8_sub_val hi3).1
  simp only [ppu.display.LINES, ppu.PX_HEIGHT] at v3 hF
  refine ⟨run, hrun, h0, hw1, ?_, ht, fun hst => ?_, fun hel => ?_,
    by have := hF.1; clear * - this; scalar_tac, fun hel => ?_, ?_⟩
  · have hB' : (0 : Int) ≤ at'.val := hB
    rw [← v6, hC]
    exact hB'
  · rcases hG with hn | hw2
    · exact absurd (hl.2 hst) (by simp [hn])
    · exact hw2.1.1
  · have he : ending = false := by
      clear * - hend hel
      revert hend hel
      generalize p.pace.state = st
      cases st <;> simp [ends_line, Result.ok.injEq]
    rcases hI with hn | h898
    · rw [he] at hn
      exact absurd hn (by decide)
    · have v8 := ceres_core.mode3.i32_sub_val hi8
      simp only [show ((912#i32 : I32)).val = 912 from rfl,
        show ((14#i32 : I32)).val = 14 from rfl] at v8
      have hle : i8.val ≤ i6.val := h898
      omega
  · have he : ending = true := by
      clear * - hend hel
      revert hend hel
      generalize p.pace.state = st
      cases st <;> simp [ends_line, Result.ok.injEq]
    rcases hF.2 with hn | hl
    · rw [he] at hn
      exact absurd hn (by decide)
    · clear * - hl v3
      scalar_tac
  · rcases hD with hv | ⟨hrs1, hl0⟩
    · exact Or.inl hv
    · exact Or.inr ⟨hr (by simpa using hrs1), hl0⟩

/-- What `hblank_at` holds of the clock (`hblank_line_clock`, the line's
end the PPU's line's). -/
theorem hblank_clock {p : ppu.Ppu} (h : hblank_at p = ok true) :
    ∃ run : I32, run_at p = ok run ∧ 0 ≤ run.val ∧ 1 ≤ p.pace.wait.val ∧
      0 ≤ lineClock p ∧
      lineClock p = run.val - 2 * (p.pace.wait.val - 1) ∧
      (p.pace.state = .OamScanObject → p.pace.wait = 2#i32) ∧
      (ends_line p.pace.state = ok false → 898 ≤ lineClock p) ∧ LeadAt p := by
  unfold hblank_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at h
  obtain ⟨run, a, b, c, d, e, f, g, -, -, l⟩ := hblank_line_clock h
  exact ⟨run, a, b, c, d, e, f, g, l⟩

/-- The line `hblank_at` draws: a visible one, short of the last at its end. -/
theorem hblank_line {p : ppu.Ppu} (h : hblank_at p = ok true) :
    p.core.d.current_line.val < 144 ∧
      (ends_line p.pace.state = ok true → p.core.d.current_line.val < 143) := by
  unfold hblank_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at h
  obtain ⟨-, -, -, -, -, -, -, -, a, b, -⟩ := hblank_line_clock h
  exact ⟨a, b⟩

/-- Where the next run is at a half dot of the line: HBlank's states, the
line's end and the next one's start, at most at the search's first wait
(`908`), past `905` only there. -/
theorem run_at_le {p : ppu.Ppu} {run : I32} (h : run_at p = ok run) (h0 : 0 ≤ run.val) :
    run.val ≤ 908 ∧ (906 ≤ run.val → p.pace.state = .OamScanObject) ∧
    (p.pace.state = .OamScanObject → run.val = 908) ∧
    (ends_line p.pace.state = ok true → run.val ≤ 896) ∧
    (p.pace.state = .HBlankHdma ∨ p.pace.state = .HBlankPalettesUnlock ∨ p.pace.state = .LineEnd ∨
      p.pace.state = .NextLine ∨ p.pace.state = .LineOamWriteLock ∨ p.pace.state = .LineLy ∨
      p.pace.state = .OamScanStart ∨ p.pace.state = .OamScanObject) := by
  unfold run_at at h
  split at h
  · simp only [Result.ok.injEq] at h
    subst h
    simp at h0
  rename_i hc
  simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, not_lt, ppu.display.LINE_LENGTH] at hc
  generalize hs : p.pace.state = st at h
  cases st <;> simp only [Result.ok.injEq, bind_ok, line_h] at h
  all_goals first
    | (subst h; simp at h0)
    | (have v := ceres_core.mode3.i32_sub_val h
       simp at v
       refine ⟨by scalar_tac, fun h9 => ?_, fun h9 => ?_, fun h9 => ?_, by simp⟩
       · first | omega | simp
       · first | omega | simp at h9
       · first | omega | simp [ends_line] at h9)
    | (obtain ⟨i, hi, h⟩ := bind_eq_ok h
       have vi := ceres_core.mode3.i32_mul_val hi
       have v := ceres_core.mode3.i32_sub_val h
       refine ⟨by scalar_tac, fun h9 => by exfalso; scalar_tac, fun h9 => by simp at h9,
         fun _ => by scalar_tac, by simp⟩)


/-- Where `hblank_at` holds, the line's clock (`lineClock`) is within the
line, at `906` exactly at the search's first wait, and the PPU in HBlank's
states, the line's end or the next one's start, the line's end states up to
`896` and the next line's from `898`; the clock leads only before line 0's
resync (`LeadAt`). -/
theorem hblank_line_facts {p : ppu.Ppu} {line : U8} (h : hblank_line_at p line = ok true) :
    0 ≤ lineClock p ∧ lineClock p ≤ 906 ∧
    (lineClock p = 906 ↔ p.pace.state = .OamScanObject) ∧
    (ends_line p.pace.state = ok true → lineClock p ≤ 896) ∧
    (ends_line p.pace.state = ok false → 898 ≤ lineClock p) ∧
    (p.pace.state = .HBlankHdma ∨ p.pace.state = .HBlankPalettesUnlock ∨ p.pace.state = .LineEnd ∨
      p.pace.state = .NextLine ∨ p.pace.state = .LineOamWriteLock ∨ p.pace.state = .LineLy ∨
      p.pace.state = .OamScanStart ∨ p.pace.state = .OamScanObject) ∧ LeadAt p := by
  obtain ⟨run, hrun, h0, hw, ht0, ht, hlead, h898, -, -, hla⟩ := hblank_line_clock h
  obtain ⟨h908, h906, h908', h896, hst⟩ := run_at_le hrun h0
  refine ⟨ht0, ?_, ⟨fun e => ?_, fun e => ?_⟩, fun e => by have := h896 e; omega, h898, hst,
    hla⟩
  · by_cases hs : p.pace.state = .OamScanObject
    · have := hlead hs
      rw [this] at ht
      simp at ht
      omega
    · have : run.val ≤ 905 := by
        by_contra hc
        exact hs (h906 (by omega))
      omega
  · by_contra hs
    have : run.val ≤ 905 := by
      by_contra hc
      exact hs (h906 (by omega))
    omega
  · have hw2 := hlead e
    rw [hw2] at ht
    simp at ht
    have := h908' e
    omega

/-- What `hblank_at` holds (`hblank_line_facts`, the line's end the PPU's line's). -/
theorem hblank_facts {p : ppu.Ppu} (h : hblank_at p = ok true) :
    0 ≤ lineClock p ∧ lineClock p ≤ 906 ∧
    (lineClock p = 906 ↔ p.pace.state = .OamScanObject) ∧
    (ends_line p.pace.state = ok true → lineClock p ≤ 896) ∧
    (ends_line p.pace.state = ok false → 898 ≤ lineClock p) ∧
    (p.pace.state = .HBlankHdma ∨ p.pace.state = .HBlankPalettesUnlock ∨ p.pace.state = .LineEnd ∨
      p.pace.state = .NextLine ∨ p.pace.state = .LineOamWriteLock ∨ p.pace.state = .LineLy ∨
      p.pace.state = .OamScanStart ∨ p.pace.state = .OamScanObject) ∧ LeadAt p := by
  unfold hblank_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at h
  exact hblank_line_facts h

/-- Past HBlank's states and the line's end (from `NextLine`), the clock is
the line's: the PPU's line clock valid. -/
theorem lead_valid {p : ppu.Ppu} (h : LeadAt p) (hs : p.pace.state ≠ .HBlankHdma)
    (hs1 : p.pace.state ≠ .HBlankPalettesUnlock) (hs2 : p.pace.state ≠ .LineEnd) :
    p.core.d.line_clock_valid = true := by
  rcases h with h | ⟨h | h | h, -⟩
  · exact h
  · exact absurd h hs
  · exact absurd h hs1
  · exact absurd h hs2

/-- Off line 0, the clock is the line's. -/
theorem lead_valid_line {p : ppu.Ppu} (h : LeadAt p) (hl : p.core.d.current_line ≠ 0#u8) :
    p.core.d.line_clock_valid = true := by
  rcases h with h | ⟨-, h⟩
  · exact h
  · exact absurd h hl

end ceres_core.glue
