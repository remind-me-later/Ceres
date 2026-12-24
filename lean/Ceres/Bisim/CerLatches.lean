import Ceres.Bisim.GlueLine

/-!
# OAM's latches over ceres's line in mode 3

Ceres's side of the latches' proof, on the real PPU: how its OAM latches
move in a dot of the line that does not end mode 3 (`ppu_dot_latches`).
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.glue

open ceres_core.bisim
open ceres_core.ppu.display.glue
open ceres_core.ppu.display.glue.dma
open ceres_core.mode3 (DotIn cerStep KaniLength)

/-- A dot of ceres's line that does not end mode 3 moves the PPU's latches
as its state machine's step has them follow (`latches_follow`), on the PPU
`q` that step leaves, whose loop is the line's after the dot. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem cer_dot_latches (kani : KaniGlue) (kL : KaniLength) {c c' : CerLine} {net g}
    (hinv : CerInv c) (hr : ppu.display.background.relation.related c.loop net g = ok true)
    {i : DotIn} (dm : DmaSeen) (hv : dma.from_vram dm = ok false) {t}
    (hs : cerStep c.loop (cerInD c i dm) = ok (false, t))
    (hc : cerLineDotD c i dm = ok (false, c')) (hk : ¬ CerKD c i dm) :
    ∃ p q lt, (latches_of p = latches_of c.ppu ∧
        loop_of p = ok { c.loop with mixer_scx := i.1 } ∧ seenDma p = dm ∧
        p.core.d.bus.oam_ppu_blocked = false ∧ OamKept c.ppu p) ∧
      latches_before_step p = ok lt ∧ latches_follow q lt = ok true ∧
      latches_of c'.ppu = latches_of q ∧
      loop_of c'.ppu = loop_of (putDma q (seenDma c.ppu)) ∧
      seenDma q = dm ∧ q.core.d.bus.oam_ppu_blocked = false ∧ OamKept c.ppu q := by
  obtain ⟨hdd, ⟨regs, hregs, hfin⟩, hw, h7⟩ := hinv
  have hcut := ceres_core.mode3.budget_cfl kL hr hw h7
  have hbd := related_between hr
  have hs0 := hs
  unfold cerStep ceres_core.mode3.cerDot at hs
  obtain ⟨d, hd, hs⟩ := bind_eq_ok hs
  obtain ⟨L0, hL0⟩ := dot_done_loop hdd
  have hde : ppu.display.background.relation.drawn c.loop.pace = ok d := by
    rw [done_drawn_eq hdd hL0 (hfin.trans hL0)]; exact hd
  have hdP : dot_done (withMixer c.ppu i.1) = ok true := dot_done_mixer hL0 i.1 hdd
  cases d with
  | true => simp at hs
  | false =>
    unfold finish at hfin
    rw [hde, bind_ok] at hfin
    simp only [Bool.false_eq_true, ↓reduceIte] at hfin
    have hL : loop_of c.ppu = ok c.loop := hfin.symm
    have hLP := loop_of_mixer hL i.1
    have hloop : in_loop (ceres_core.mode3.slept { c.loop with mixer_scx := i.1 }) = ok true :=
      between_in_loop hbd (drawn_false hd)
    have hstart := next_dot hdP hLP hloop ceres_core.mode3.longest_line
      (ceres_core.mode3.budget_nonneg hw)
      (ceres_core.mode3.le_longest hcut)
    rcases ppu_dot_latches kani hstart noInts dm hv with hwy | ⟨qd, ints', p0, q, lt, hdot,
      ⟨hp1, hp2, hp3, hp4, hp5⟩, hlt, hfo,
      hl2, hl3, hdm, hopen, hkept⟩
    · exact absurd (Or.inl hwy) hk
    refine ⟨p0, q, lt, ⟨hp1.trans (by
        simp [latches_of, withMixer, ceres_core.ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]),
      hp2.trans hLP, hp3, hp4, fun k => (oam_mixer c.ppu i.1 k).trans (hp5 k)⟩,
      hlt, hfo, ?_, ?_, hdm, hopen, fun k => (oam_mixer c.ppu i.1 k).trans (hkept k)⟩
    all_goals
      unfold cerLineDotD at hc
      obtain ⟨⟨d', l'⟩, -, hc⟩ := bind_eq_ok hc
      rw [hdot] at hc
      simp only [bind_ok] at hc
      obtain ⟨r', -, hc⟩ := bind_eq_ok hc
      simp only [Result.ok.injEq, Prod.mk.injEq] at hc
      obtain ⟨-, rfl⟩ := hc
    · exact hl2
    · exact hl3

/-- The same over the loop's first dot (`cer_line_start_beside`'s). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem cer_start_latches (kani : KaniGlue) {c c' : CerLine} (hinv : CerStartInv c) {i : DotIn}
    (dm : DmaSeen) (hv : dma.from_vram dm = ok false) {p t}
    (hs : ceres_core.mode3.cerStart c.loop (cerInD c i dm) = ok (p, t))
    (hc : cerLineDotD c i dm = ok (p, c')) (hk : ¬ CerKD c i dm) :
    ∃ p q lt, (latches_of p = latches_of c.ppu ∧
        loop_of p = ok { c.loop with mixer_scx := i.1 } ∧ seenDma p = dm ∧
        p.core.d.bus.oam_ppu_blocked = false ∧ OamKept c.ppu p) ∧
      latches_before_step p = ok lt ∧ latches_follow q lt = ok true ∧
      latches_of c'.ppu = latches_of q ∧
      loop_of c'.ppu = loop_of (putDma q (seenDma c.ppu)) ∧
      seenDma q = dm ∧ q.core.d.bus.oam_ppu_blocked = false ∧ OamKept c.ppu q := by
  obtain ⟨hdd, hL, hfd, hcase⟩ := hinv
  have hst : c.ppu.pace.state = .Mode3Start ∨ c.ppu.pace.state = .FirstLineVramLock := by
    rcases hcase with ⟨-, -, h⟩ | ⟨-, -, h⟩
    · exact Or.inl h
    · exact Or.inr h
  have hc443 : c.loop.pace.cfl ≤ 443#i32 := by
    rcases hcase with ⟨h, -, -⟩ | ⟨h, -, -⟩ <;> rw [h] <;> decide
  have hLP := loop_of_mixer hL i.1
  have hdP : dot_done (withMixer c.ppu i.1) = ok true := dot_done_mixer hL i.1 hdd
  have hfP : first_dot (withMixer c.ppu i.1) = ok true := (first_dot_mixer _ _).trans hfd
  obtain ⟨hs1, -, hc1⟩ := loop_of_sleep hL
  have hstart := next_first hdP hfP (by simp only [withMixer]; rw [← hc1]; exact hc443)
  have hns : isStart c.loop = true := by
    rcases hst with h | h <;> simp [isStart, hs1, h]
  rcases ppu_dot_latches kani hstart noInts dm hv with hwy | ⟨qd, ints', p0, q, lt, hdot,
      ⟨hp1, hp2, hp3, hp4, hp5⟩, hlt, hfo,
    hl2, hl3, hdm, hopen, hkept⟩
  · exact absurd (Or.inl hwy) hk
  refine ⟨p0, q, lt, ⟨hp1.trans (by
      simp [latches_of, withMixer, ceres_core.ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]),
    hp2.trans hLP, hp3, hp4, fun k => (oam_mixer c.ppu i.1 k).trans (hp5 k)⟩,
    hlt, hfo, ?_, ?_, hdm, hopen, fun k => (oam_mixer c.ppu i.1 k).trans (hkept k)⟩
  all_goals
    unfold cerLineDotD at hc
    obtain ⟨⟨d', l'⟩, -, hc⟩ := bind_eq_ok hc
    rw [hdot] at hc
    simp only [bind_ok] at hc
    obtain ⟨r', -, hc⟩ := bind_eq_ok hc
    simp only [Result.ok.injEq, Prod.mk.injEq] at hc
    obtain ⟨-, rfl⟩ := hc
  · exact hl2
  · exact hl3

/-- Once the loop has drawn the line, the PPU's dot keeps OAM's latches
(`drawn_dot_beside`'s). -/
-- @assumes glue-memories-through-hooks
theorem cer_drawn_latches (kD : KaniDrawn) (kL : KaniLength) (kR : KaniDrawnRests)
    {c c' : CerLine} {net g} (hinv : CerInv c)
    (hr : ppu.display.background.relation.related c.loop net g = ok true)
    {i : DotIn} (dm : DmaSeen) {t}
    (hs : cerStep c.loop (cerInD c i dm) = ok (true, t))
    (hc : cerLineDotD c i dm = ok (true, c')) :
    latches_of c'.ppu = latches_of c.ppu := by
  obtain ⟨hdd, ⟨regs, -, hfin⟩, hw, h7⟩ := hinv
  have hcut := ceres_core.mode3.budget_cfl kL hr hw h7
  have hbd := related_between hr
  have hns : isStart c.loop = false := between_not_start hbd
  have hs0 := hs
  unfold cerStep ceres_core.mode3.cerDot at hs
  obtain ⟨d, hd, hs⟩ := bind_eq_ok hs
  obtain ⟨L0, hL0⟩ := dot_done_loop hdd
  have hde : ppu.display.background.relation.drawn c.loop.pace = ok d := by
    rw [done_drawn_eq hdd hL0 (hfin.trans hL0)]; exact hd
  have hdP : dot_done (withMixer c.ppu i.1) = ok true := dot_done_mixer hL0 i.1 hdd
  obtain ⟨hs1, hw1, hc1⟩ := loop_of_sleep hL0
  cases d with
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte] at hs
    obtain ⟨_, -, hs⟩ := bind_eq_ok hs
    simp at hs
  | true =>
    have hst := drawn_true hde
    have hsp := ceres_core.mode3.slept_pace (l := c.loop) (by rw [hst]; simp)
    rw [hsp] at hbd hcut
    unfold finish at hfin
    rw [hde, bind_ok, hL0] at hfin
    simp only [↓reduceIte] at hfin
    obtain ⟨hs2, hw2, hc2⟩ := line_done_sleep hfin
    have hwait : c.loop.pace.wait = 1#i32 := by
      unfold ppu.display.background.relation.between_dots at hbd
      rw [hst] at hbd
      simpa using hbd
    obtain ⟨hib0, hbf0⟩ := drawn_flags kR hr hd
    obtain ⟨hib1, hbf1⟩ := line_done_flags hfin
    obtain ⟨hib2, hbf2⟩ := loop_of_flags hL0
    have hdf : drawn_from (withMixer c.ppu i.1) = ok true :=
      drawn_from_of hdP (by simp only [withMixer]; rw [← hs1, hs2, hst])
        (by simp only [withMixer]; rw [← hw1, hw2, hwait])
        (by simp only [withMixer]; rw [← hc1, hc2]; exact hcut)
        (by simp only [withMixer]; rw [← hib2, hib1, hib0])
        (by simp only [withMixer]; rw [← hbf2, hbf1, hbf0])
    obtain ⟨q, p', ints', hdot, -, hp', -, -, -, hlat, -⟩ := drawn_dot_beside kD hdf noInts dm
    unfold cerLineDotD at hc
    have hstep : loopStep c.loop (cerInD c i dm) = cerStep c.loop (cerInD c i dm) := by
      simp [loopStep, hns]
    rw [hstep, hs0] at hc
    simp only [bind_ok] at hc
    obtain ⟨⟨q2, i2⟩, hdot2, hc⟩ := bind_eq_ok hc
    rw [hdot] at hdot2
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hdot2)
    obtain ⟨_, -, hc⟩ := bind_eq_ok hc
    simp only [Result.ok.injEq, Prod.mk.injEq, true_and] at hc
    subst hc
    have e : (putDma q (seenDma c.ppu)) = p' := by
      rw [hp']
      rfl
    simp only
    rw [e, hlat]
    simp [latches_of, withMixer, ceres_core.ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]

end ceres_core.glue
