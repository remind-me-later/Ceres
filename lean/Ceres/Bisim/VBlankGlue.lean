import Ceres.Bisim.HBlankGlue
open Aeneas Aeneas.Std Result

/-!
# The PPU from the last visible line's end to line 0's start

Kani proves that the PPU's dots from line 143's mode 3 end to line 0's
start go as VBlank's glue takes them (`ceres-core/src/ppu/display/glue/
vblank.rs`; the harnesses `glue_vblank_*`, `glue_line153_*`,
`glue_frame_end`): from a dot's start there (`vblank_at`: line 143's end as
HBlank's glue has it, VBlank's states on lines 144 to 152, line 153's, the
LCD timing's clock where the next run and its sleep put it around the
line's end), the dot leaves the next such start, or, from `FrameEnd`'s
run, line 0's start as HBlank's glue has it (`hblank_at`); the clock two
half dots on, the line drawn as it was but the next where the dot from
`896` ran a line's step, and OAM as it was; and it does so beside any OAM
DMA the PPU sees, which it leaves as it was (`DmaSeen.lean`). `KaniVBlank`
is that claim; `vblank_dot` puts it in the PPU's dot, `vblank_beside` in
its dot beside a DMA, and `vblank_facts` takes `vblank_at` apart.
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue.vblank
open ceres_core.ppu.display.glue.hblank (hblank_at hblank_line_at ends_line)
open ceres_core.ppu.display.glue.scan (line_of)
open ceres_core.ppu.display.glue (oam_byte)
open ceres_core.bisim (bind_eq_ok)
open ceres_core.ppu.display.glue.dma (seen_dma put_dma)

variable {vram : ppu.vram.Vram}

/-- What Kani's harnesses of the dots from the last visible line's end to
line 0's start prove. -/
-- @kani ppu::display::glue::proofs::glue_vblank_*
-- @kani ppu::display::glue::proofs::glue_line153_*
-- @kani ppu::display::glue::proofs::glue_frame_end
def KaniVBlank : Prop :=
  ∀ ppu vram ints n dma, vblank_from ppu = ok true →
    ∃ p, vblank_agrees ppu vram ints n dma = ok (true, p)

/-- An `I32` difference with its value known. -/
theorem i32_sub_eq {x y z : I32} (hz : z.val = x.val - y.val) : x - y = ok z := by
  obtain ⟨w, hw, hv⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.sub_spec (x := x) (y := y) (by have := z.hmin; scalar_tac)
      (by have := z.hmax; scalar_tac))
  rw [hw, IScalar.eq_of_val_eq (hv.trans hz.symm)]

/-- A `U8` difference with its value known. -/
theorem u8_sub_eq {x y z : U8} (hz : z.val = x.val - y.val) (hle : y.val ≤ x.val) :
    x - y = ok z := by
  obtain ⟨w, hw, hv⟩ := ceres_core.scan.spec_ok_exists (UScalar.sub_spec (x := x) (y := y) hle)
  rw [hw, UScalar.eq_of_val_eq (hv.1.trans hz.symm)]

theorem vblank_line_h : ppu.display.glue.vblank.LINE_H = ok 912#i32 := by
  simp only [ppu.display.glue.vblank.LINE_H, ppu.display.LINE_LENGTH,
    ceres_core.mode3.i32_mul_eq (x := 2#i32) (y := 456#i32) (z := 912#i32) (by simp)]

/-- When the state machine next runs from VBlank's states (counted past the
line's end), and the most dots its sleep takes: within two lines, the
sleep's start within the line; and which states have one. -/
theorem run_of_cases {s : ppu.display.state.State} {run most : I32}
    (h : run_of s = ok (run, most)) (h0 : 0 ≤ run.val) :
    0 ≤ run.val - 2 * (most.val - 1) ∧ run.val ≤ 1808 ∧ 1 ≤ most.val ∧
      (s = .VBlankLy ∨ s = .VBlankLyCompare ∨ s = .VBlankLineRest ∨ s = .VBlankLineEnd ∨
        s = .Line153Ly ∨ s = .Line153LyZero ∨ s = .Line153Compare ∨ s = .Line153CompareZero ∨
        s = .Line153LycGlitch ∨ s = .FrameEnd) ∧
      (s = .FrameEnd → run.val = 1808) := by
  have e1 : (912#i32 : I32) - 12#i32 = ok 900#i32 := i32_sub_eq (by simp)
  have e2 : (912#i32 : I32) - 8#i32 = ok 904#i32 := i32_sub_eq (by simp)
  have e3 : (912#i32 : I32) - 6#i32 = ok 906#i32 := i32_sub_eq (by simp)
  have e4 : (2#i32 : I32) * 912#i32 = ok 1824#i32 := ceres_core.mode3.i32_mul_eq (by simp)
  have e5 : (1824#i32 : I32) - 16#i32 = ok 1808#i32 := i32_sub_eq (by simp)
  have e6 : (456#i32 : I32) - 5#i32 = ok 451#i32 := i32_sub_eq (by simp)
  have e7 : (912#i32 : I32) - 4#i32 = ok 908#i32 := i32_sub_eq (by simp)
  have e8 : (912#i32 : I32) + 10#i32 = ok 922#i32 := ceres_core.mode3.i32_add_eq (by simp)
  have e9 : (912#i32 : I32) + 32#i32 = ok 944#i32 := ceres_core.mode3.i32_add_eq (by simp)
  have e10 : (456#i32 : I32) - 24#i32 = ok 432#i32 := i32_sub_eq (by simp)
  cases s <;> simp only [run_of, vblank_line_h, bind_ok, ppu.display.LINE_LENGTH, e1, e2, e3, e4,
    e5, e6, e7, e8, e9, e10, Result.ok.injEq, Prod.mk.injEq] at h
  all_goals obtain ⟨rfl, rfl⟩ := h
  all_goals simp at h0 ⊢

/-- The lines VBlank's states are on: VBlank's or line 153. -/
theorem lines_of_bounds {s : ppu.display.state.State} {first last : U8}
    (h : lines_of s = ok (first, last)) :
    144 ≤ first.val ∧ last.val ≤ 153 ∧ (s = .FrameEnd → first.val = 153) := by
  have e : ppu.display.LAST_LINE - 1#u8 = ok 152#u8 :=
    u8_sub_eq (by simp [ppu.display.LAST_LINE]) (by simp [ppu.display.LAST_LINE])
  cases s <;> simp only [lines_of, e, bind_ok, Result.ok.injEq, Prod.mk.injEq] at h
  all_goals obtain ⟨rfl, rfl⟩ := h
  all_goals simp [ppu.display.LAST_LINE, ppu.display.LINES, ppu.PX_HEIGHT]

/-- Where `ticked` holds of a half dot short of two lines, the line's clock
(`lineClock`) is at it, around the line's end. -/
theorem ticked_mod {d : ppu.Ppu} {x : I32} (h : ppu.display.glue.ticked d x = ok true)
    (h0 : 0 ≤ x.val) : lineClock d = x.val % 912 := by
  unfold ppu.display.glue.ticked at h
  simp only [ppu.display.LINE_LENGTH,
    ceres_core.mode3.i32_mul_eq (x := 2#i32) (y := 456#i32) (z := 912#i32) (by simp)] at h
  obtain ⟨c, hc, h⟩ := bind_eq_ok h
  simp only [bind_ok] at h
  obtain ⟨r, hr, h⟩ := bind_eq_ok h
  obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec x (y := 912#i32) (by simp))
  rw [hr] at hz
  obtain rfl := Result.ok_injective hz
  simp only [Result.ok.injEq, decide_eq_true_eq] at h
  rw [← line_clock_val hc, h, hzv, Int.tmod_eq_emod_of_nonneg h0]
  simp

/-- A check that fails at once on `c`, passed: `c` did not hold, and the rest
passed. -/
theorem if_false_ok {c : Bool} {x : Result Bool}
    (h : (if c = true then ok false else x) = ok true) :
    c = false ∧ x = ok true := by
  cases c <;> simp_all

/-- What `vblank_at` holds: the line's clock (`lineClock`) within the line, the line one of
143 to 153, the state one of line 143's end's or VBlank's, and at
`FrameEnd`'s run, `896` on line 153. -/
theorem vblank_facts {p : ppu.Ppu} (h : vblank_at p = ok true) :
    0 ≤ lineClock p ∧ lineClock p ≤ 911 ∧
    143 ≤ p.core.d.current_line.val ∧ p.core.d.current_line.val ≤ 153 ∧
    (p.pace.state = .HBlankHdma ∨ p.pace.state = .HBlankPalettesUnlock ∨
      p.pace.state = .LineEnd ∨ p.pace.state = .NextLine ∨ p.pace.state = .VBlankLy ∨
      p.pace.state = .VBlankLyCompare ∨ p.pace.state = .VBlankLineRest ∨
      p.pace.state = .VBlankLineEnd ∨ p.pace.state = .Line153Ly ∨
      p.pace.state = .Line153LyZero ∨ p.pace.state = .Line153Compare ∨
      p.pace.state = .Line153CompareZero ∨ p.pace.state = .Line153LycGlitch ∨
      p.pace.state = .FrameEnd) ∧
    (p.pace.state = .FrameEnd → p.pace.wait = 1#i32 →
      lineClock p = 896 ∧ p.core.d.current_line.val = 153) := by
  unfold vblank_at at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  simp only [↓reduceIte] at h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨e, he, h⟩ := bind_eq_ok h
  cases e
  · simp only [Bool.false_eq_true, ↓reduceIte] at h
    obtain ⟨⟨run, most⟩, hrun, h⟩ := bind_eq_ok h
    obtain ⟨hc, h⟩ := if_false_ok h
    simp only [Bool.or_eq_false_iff, decide_eq_false_iff_not, not_lt] at hc
    obtain ⟨⟨hc1, hc2⟩, hc3⟩ := hc
    obtain ⟨⟨first, last⟩, hfl, h⟩ := bind_eq_ok h
    obtain ⟨i, hi, h⟩ := bind_eq_ok h
    obtain ⟨i1, hi1, h⟩ := bind_eq_ok h
    obtain ⟨at0, hat, h⟩ := bind_eq_ok h
    obtain ⟨lh, hlh, h⟩ := bind_eq_ok h
    rw [vblank_line_h] at hlh
    obtain rfl := Result.ok_injective hlh
    obtain ⟨at1, hat1, h⟩ := bind_eq_ok h
    obtain ⟨pc1, hpc1, h⟩ := bind_eq_ok h
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc1
    subst hpc1
    obtain ⟨cp, hcp, h⟩ := bind_eq_ok h
    simp only [ppu.display.timing.LcdTiming.position, Result.ok.injEq] at hcp
    subst hcp
    simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at h
    obtain ⟨⟨⟨⟨⟨-, hfirst⟩, hlast⟩, hval⟩, htime⟩, -⟩ := h
    have h0 : 0 ≤ run.val := by scalar_tac
    obtain ⟨hlo, hhi, -, hst, hfe⟩ := run_of_cases hrun h0
    obtain ⟨hf1, hl1, hfe'⟩ := lines_of_bounds hfl
    have vi := ceres_core.mode3.i32_sub_val hi
    have vi1 := ceres_core.mode3.i32_mul_val hi1
    have vat := ceres_core.mode3.i32_sub_val hat
    have hw : 1 ≤ p.pace.wait.val := by scalar_tac
    have hwm : p.pace.wait.val ≤ most.val := by scalar_tac
    simp only [show ((1#i32 : I32)).val = 1 from rfl, show ((2#i32 : I32)).val = 2 from rfl]
      at vi vi1
    have hat1v : at1.val = if 912 ≤ at0.val then at0.val - 912 else at0.val := by
      split at hat1
      · rename_i hge
        have hge' : 912 ≤ at0.val := by scalar_tac
        simp only [hge', ↓reduceIte]
        rw [ceres_core.mode3.i32_sub_val hat1]
        rfl
      · rename_i hge
        have hge' : ¬ (912 ≤ at0.val) := by scalar_tac
        simp only [hge', ↓reduceIte]
        rw [(Result.ok_injective hat1).symm]
    have ht : lineClock p = at1.val := by rw [lineClock_valid hval, htime]
    have hfv : first.val ≤ p.core.d.current_line.val := by scalar_tac
    have hlv : p.core.d.current_line.val ≤ last.val := by scalar_tac
    refine ⟨?_, ?_, by omega, by omega, ?_, fun hf hw1 => ?_⟩
    · rw [ht, hat1v]
      split_ifs <;> omega
    · rw [ht, hat1v]
      split_ifs <;> omega
    · rcases hst with h | h | h | h | h | h | h | h | h | h <;> simp [h]
    · have h1 := hfe hf
      have h2 := hfe' hf
      rw [hw1] at vi
      simp only [show ((1#i32 : I32)).val = 1 from rfl] at vi
      refine ⟨?_, by omega⟩
      rw [ht, hat1v]
      split_ifs <;> omega
  · simp only [↓reduceIte] at h
    obtain ⟨i, hi, h⟩ := bind_eq_ok h
    obtain ⟨i1, hi1, h⟩ := bind_eq_ok h
    obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
    simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
    obtain ⟨hcl, rfl⟩ := h
    have vi := (ceres_core.mode3.u8_sub_val hi).1
    simp only [ppu.display.LINES, ppu.PX_HEIGHT] at vi
    have hcl' : p.core.d.current_line.val = 143 := by rw [hcl, vi]; rfl
    obtain ⟨ht0, ht1, -, h896, -, -⟩ := hblank_line_facts hb2
    have hst : p.pace.state = .HBlankHdma ∨ p.pace.state = .HBlankPalettesUnlock ∨
        p.pace.state = .LineEnd ∨ p.pace.state = .NextLine := by
      clear * - he
      revert he
      generalize p.pace.state = st
      cases st <;> simp [ends_line, Result.ok.injEq]
    refine ⟨ht0, by omega, by omega, by omega, ?_, fun hf => ?_⟩
    · rcases hst with h | h | h | h <;> simp [h]
    · rcases hst with h | h | h | h <;> rw [h] at hf <;> cases hf

/-- A dot from the last visible line's end to line 0's start beside any OAM
DMA the PPU sees (`dma`): the dot runs, leaves the DMA as it was, and leaves,
what the PPU saw of it before put back, what a dot with no DMA does: the next
such dot's start, or, from `FrameEnd`'s run, line 0's start as
HBlank's glue has it; the line's clock (`lineClock`) two half dots on,
around the line's end; OAM's latches and byte `n` as they were; and the line drawn as it was, but
the next (0 after 153) where the dot from `896` ran its step. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vblank_beside_at (k : KaniVBlank) {p : ppu.Ppu} (h : vblank_at p = ok true) (ints n)
    (dma : ppu.display.glue.dma.DmaSeen) :
    ∃ q ints', ppuDot vram (putDma p dma) ints = ok (q, ints') ∧ seenDma q = dma ∧
    ∃ p', p' = putDma q (seenDma p) ∧
      ((p.pace.state = .FrameEnd ∧ p.pace.wait = 1#i32 ∧ hblank_at p' = ok true) ∨
        (¬ (p.pace.state = .FrameEnd ∧ p.pace.wait = 1#i32) ∧ vblank_at p' = ok true)) ∧
      (0 ≤ lineClock p → lineClock p' = (lineClock p + 2) % 912) ∧
      (p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = p.core.d.oam_latches.x) ∧
      DotKept p p' n ∧
      ∃ L L', line_of p = ok L ∧ line_of p' = ok L' ∧ L'.tall = L.tall ∧
        L'.ly.val = (if lineClock p = 896 then
          (if L.ly.val < 153 then L.ly.val + 1 else 0) else L.ly.val) := by
  obtain ⟨_, hk⟩ := k p vram ints n dma (by unfold vblank_from; exact h)
  unfold vblank_agrees at hk
  obtain ⟨⟨s, fe⟩, hm, hk⟩ := bind_eq_ok hk
  have hs : s = p.pace.state ∧ (fe = true ↔ p.pace.state = .FrameEnd) := by
    clear * - hm
    revert hm
    generalize p.pace.state = st
    cases st <;> simp [Result.ok.injEq] <;> intro h1 h2 <;> simp [← h1, ← h2]
  obtain ⟨rfl, hfe⟩ := hs
  obtain ⟨clk, hclk, hk⟩ := bind_eq_ok hk
  have hclk' : ppu.display.glue.line_clock p = ok clk := hclk
  have v0 := line_clock_val hclk'
  obtain ⟨was, hwas, hk⟩ := bind_eq_ok hk
  obtain ⟨lts, hlts, hk⟩ := bind_eq_ok hk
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
  obtain ⟨o1, ho1, hk⟩ := bind_eq_ok hk
  obtain ⟨lh, hlh, hk⟩ := bind_eq_ok hk
  rw [vblank_line_h] at hlh
  obtain rfl := Result.ok_injective hlh
  obtain ⟨i3, hi3, hk⟩ := bind_eq_ok hk
  obtain ⟨ly, hly, hk⟩ := bind_eq_ok hk
  obtain ⟨t2, ht2, hk⟩ := bind_eq_ok hk
  obtain ⟨b1, hb1, hk⟩ := bind_eq_ok hk
  obtain ⟨bl, hbl, hk⟩ := bind_eq_ok hk
  obtain ⟨n', hn', hk⟩ := bind_eq_ok hk
  obtain ⟨b2, hb2, hk⟩ := bind_eq_ok hk
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at hk
  obtain ⟨⟨⟨rfl, ⟨rfl, rfl⟩, rfl⟩, rfl⟩, -⟩ := hk
  have hlat := latches_are_eq hlts hbl
  have vi3 := ceres_core.mode3.i32_sub_val hi3
  simp only [show ((912#i32 : I32)).val = 912 from rfl, show ((16#i32 : I32)).val = 16 from rfl]
    at vi3
  refine ⟨q, i2, by simp [ppuDot, hd1, hd2], same_dma_eq hleft, d2, hput.symm, ?_, ?_, hlat, ?_, ?_⟩
  · split at ho1
    · rename_i hc
      simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
      exact Or.inl ⟨hfe.1 hc.1, hc.2, ho1⟩
    · rename_i hc
      refine Or.inr ⟨fun ⟨e1, e2⟩ => hc ?_, ho1⟩
      simp [hfe.2 e1, e2]
  · intro h0
    have v2 := ceres_core.mode3.i32_add_val ht2
    simp only [show ((2#i32 : I32)).val = 2 from rfl] at v2
    rw [ticked_mod hb1 (by omega), v2, v0]
  · exact ⟨n', hn', byteKept_of hn' hwas hb2,
      (keeps_eq hb2).2.2.1.trans (kept_of_eq hwas).2.2.1.symm, wyKept_of hwas hb2⟩
  · obtain ⟨hl0, -⟩ := kept_of_eq hwas
    obtain ⟨hl1, -⟩ := keeps_eq hb2
    refine ⟨was.line, { was.line with ly := ly }, hl0, hl1, rfl, ?_⟩
    simp only
    split at hly
    · rename_i hc
      have h896 : lineClock p = 896 := by rw [← v0, hc]; omega
      simp only [h896, ↓reduceIte]
      unfold next_ly at hly
      split at hly
      · rename_i hlt
        have hlt' : was.line.ly.val < 153 := by
          simp only [ppu.display.LAST_LINE] at hlt
          scalar_tac
        simp only [hlt', ↓reduceIte]
        rw [ceres_core.mode3.u8_add_val hly]
        rfl
      · rename_i hlt
        have hlt' : ¬ (was.line.ly.val < 153) := by
          simp only [ppu.display.LAST_LINE] at hlt
          scalar_tac
        simp only [hlt', ↓reduceIte]
        rw [← Result.ok_injective hly]
        rfl
    · rename_i hc
      have h896 : lineClock p ≠ 896 := fun e => hc (IScalar.eq_of_val_eq (by omega))
      simp only [h896, ↓reduceIte]
      rw [← Result.ok_injective hly]

/-- A dot from the last visible line's end to line 0's start: it leaves the
next such dot's start, or, from `FrameEnd`'s run, line 0's start as HBlank's
glue has it (`vblank_beside_at`, the DMA as it is). -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vblank_dot_at (k : KaniVBlank) {p : ppu.Ppu} (h : vblank_at p = ok true) (ints n) :
    ∃ p' ints', ppuDot vram p ints = ok (p', ints') ∧
      ((p.pace.state = .FrameEnd ∧ p.pace.wait = 1#i32 ∧ hblank_at p' = ok true) ∨
        (¬ (p.pace.state = .FrameEnd ∧ p.pace.wait = 1#i32) ∧ vblank_at p' = ok true)) ∧
      (0 ≤ lineClock p → lineClock p' = (lineClock p + 2) % 912) ∧
      (p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = p.core.d.oam_latches.x) ∧
      DotKept p p' n ∧
      ∃ L L', line_of p = ok L ∧ line_of p' = ok L' ∧ L'.tall = L.tall ∧
        L'.ly.val = (if lineClock p = 896 then
          (if L.ly.val < 153 then L.ly.val + 1 else 0) else L.ly.val) := by
  obtain ⟨q, i', hd, hs, p', hp', hrest⟩ := vblank_beside_at k h ints n (seenDma p)
  rw [putDma_seen] at hd
  have : p' = q := by rw [hp', ← hs, putDma_seen]
  subst this
  exact ⟨_, i', hd, hrest⟩

/-- A dot from the last visible line's end to line 0's start
(`vblank_dot_at`), OAM as it was. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vblank_dot (k : KaniVBlank) {p : ppu.Ppu} (h : vblank_at p = ok true) (ints) :
    ∃ p' ints', ppuDot vram p ints = ok (p', ints') ∧
      ((p.pace.state = .FrameEnd ∧ p.pace.wait = 1#i32 ∧ hblank_at p' = ok true) ∨
        (¬ (p.pace.state = .FrameEnd ∧ p.pace.wait = 1#i32) ∧ vblank_at p' = ok true)) ∧
      lineClock p' = (lineClock p + 2) % 912 ∧
      (p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = p.core.d.oam_latches.x) ∧
      OamKept p p' ∧
      ∃ L L', line_of p = ok L ∧ line_of p' = ok L' ∧ L'.tall = L.tall ∧
        L'.ly.val = (if lineClock p = 896 then
          (if L.ly.val < 153 then L.ly.val + 1 else 0) else L.ly.val) := by
  have hf := vblank_facts h
  obtain ⟨p', ints', hd, hcase, htk, hlat, -, hline⟩ := vblank_dot_at k h ints (anyOf 0#u8)
  refine ⟨p', ints', hd, hcase, htk hf.1, hlat, oam_kept_each Prod.fst hd fun n => ?_, hline⟩
  obtain ⟨q', j', hd', -, -, -, hn, -⟩ := vblank_dot_at k h ints n
  exact ⟨(q', j'), hd', hn⟩

/-- A dot of VBlank beside an OAM DMA (`vblank_beside_at`), OAM as it was:
the DMA left as it was, and, what the PPU saw before put back, all that
`vblank_dot` has of a dot without one. -/
-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vblank_beside (k : KaniVBlank) {p : ppu.Ppu} (h : vblank_at p = ok true) (ints)
    (dma : ppu.display.glue.dma.DmaSeen) :
    ∃ q ints', ppuDot vram (putDma p dma) ints = ok (q, ints') ∧ seenDma q = dma ∧
    ∃ p', p' = putDma q (seenDma p) ∧
      ((p.pace.state = .FrameEnd ∧ p.pace.wait = 1#i32 ∧ hblank_at p' = ok true) ∨
        (¬ (p.pace.state = .FrameEnd ∧ p.pace.wait = 1#i32) ∧ vblank_at p' = ok true)) ∧
      lineClock p' = (lineClock p + 2) % 912 ∧
      (p'.core.d.oam_latches.y = p.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = p.core.d.oam_latches.x) ∧
      OamKept p p' ∧
      ∃ L L', line_of p = ok L ∧ line_of p' = ok L' ∧ L'.tall = L.tall ∧
        L'.ly.val = (if lineClock p = 896 then
          (if L.ly.val < 153 then L.ly.val + 1 else 0) else L.ly.val) := by
  have hf := vblank_facts h
  obtain ⟨q, i', hd, hs, p', hp', hcase, htk, hlat, -, hline⟩ := vblank_beside_at k h ints (anyOf 0#u8) dma
  refine ⟨q, i', hd, hs, p', hp', hcase, htk hf.1, hlat, ?_, hline⟩
  rw [hp']
  refine oam_kept_each (fun x : ppu.Ppu × interrupts.Interrupts => putDma x.1 (seenDma p)) hd
    fun n => ?_
  obtain ⟨q2, j2, hd2, -, p2, hp2, -, -, -, hn, -⟩ := vblank_beside_at k h ints n dma
  exact ⟨(q2, j2), hd2, by simp only [← hp2]; exact hn⟩

end ceres_core.glue
