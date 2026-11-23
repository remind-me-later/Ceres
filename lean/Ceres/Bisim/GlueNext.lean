import Ceres.Bisim.GlueDot
import Ceres.Bisim.Length
open Aeneas Aeneas.Std Result

/-!
# One dot of the PPU after another

`ppu_dot` takes the PPU's dot from a dot's start (`unit_start_from`); the
dot it leaves (unless WY matched in it) is the next dot's start where the
loop it holds is between two of its dots and the line is short of mode 3's
longest (`LONGEST_LINE`). The rest the next dot takes, Kani's harness of the
dot's rest checks the PPU keeps (`dot_done`): the PPU in the line
(`in_frame`), an object's fetch of one left, the dot done. Mode 3's
relation holds the loop between two of its dots (`between_dots`, the line
drawn aside), so that, from a dot after which the loop is related to the
netlist's pipeline, the next dot is the loop's again (`dot_chains`). The
line is short of mode 3's longest where it is within its budget, the
lead-in restarted at most seven times (`next_within`, on `Length.lean`'s
`budget_cfl`). Once the loop has drawn
the line, the PPU's dot runs (`drawn_dot`), from what a dot leaves where
the loop related to the pipeline has drawn the line (`next_drawn`).
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue
open ceres_core.bisim (bind_eq_ok)
open ceres_core.mode3 (Related)

/-- Mode 3's relation holds the loop between two of its dots. -/
theorem related_between {l net g}
    (h : ppu.display.background.relation.related l net g = ok true) :
    ppu.display.background.relation.between_dots l.pace = ok true := by
  unfold ppu.display.background.relation.related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · exact absurd (Result.ok_injective (h : ok false = ok true)) (by decide)
  unfold ppu.display.background.relation.related_but_pipeline at hb
  obtain ⟨s, -, hb⟩ := bind_eq_ok hb
  cases s
  · exact absurd (Result.ok_injective (hb : ok false = ok true)) (by decide)
  simp only [↓reduceIte] at hb
  obtain ⟨b1, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b2, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b3, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b4, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b5, h5, hb⟩ := bind_eq_ok hb
  obtain ⟨b6, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b7, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b8, -, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq, Bool.and_eq_true] at hb
  rw [h5]
  simp [hb]

/-- Between two of its dots, the line not drawn, the loop is between two
dots of its own (`in_loop`). -/
theorem between_in_loop {p : ppu.display.Pace}
    (h : ppu.display.background.relation.between_dots p = ok true)
    (hd : p.state ≠ .HBlankStart) : in_loop p = ok true := by
  unfold ppu.display.background.relation.between_dots at h
  unfold in_loop
  revert h hd
  generalize p.state = st
  cases st <;> simp

/-- The loop the PPU holds sleeps as the PPU does, in a line as long. -/
theorem loop_of_sleep {c : ppu.Ppu} {l} (h : loop_of c = ok l) :
    l.pace.state = c.pace.state ∧ l.pace.wait = c.pace.wait ∧ l.pace.cfl = c.pace.cfl := by
  unfold loop_of at h
  obtain ⟨pace, hp, h⟩ := bind_eq_ok h
  obtain ⟨pc, -, h⟩ := bind_eq_ok h
  obtain ⟨f, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨b1, -, h⟩ := bind_eq_ok h
  obtain ⟨i1, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  unfold copy_pace at hp
  obtain ⟨saved, -, hp'⟩ := bind_eq_ok hp
  obtain ⟨bg, -, hp''⟩ := bind_eq_ok hp'
  simp only [Result.ok.injEq] at hp''
  subst hp''
  exact ⟨rfl, rfl, rfl⟩

/-- Whether the PPU is at the loop's first dot is decided. -/
theorem first_dot_ok (c : ppu.Ppu) : ∃ b, first_dot c = ok b := by
  unfold first_dot
  split <;> simp [ppu.display.pos, core.num.I8.cast_unsigned]

/-- What a dot left (`dot_done`) is the next dot's start where the loop it
holds is between two of its dots and the line short of mode 3's longest. -/
theorem next_dot {c : ppu.Ppu} {l} {L : Std.I32} (hd : dot_done c = ok true)
    (hl : loop_of c = ok l) (hloop : in_loop l.pace = ok true) (hL : LONGEST_LINE = ok L)
    (hcut : l.pace.cfl ≤ L) : unit_start_from c = ok true := by
  obtain ⟨hs, hw, hc⟩ := loop_of_sleep hl
  unfold dot_done at hd
  obtain ⟨b, hf, hd⟩ := bind_eq_ok hd
  obtain ⟨b1, ho, hd⟩ := bind_eq_ok hd
  obtain ⟨pc, hpc, hd⟩ := bind_eq_ok hd
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hd
  obtain ⟨⟨rfl, rfl⟩, hh⟩ := hd
  have hloop' : in_loop c.pace = ok true := by
    unfold in_loop at hloop ⊢
    rw [hs, hw] at hloop
    exact hloop
  obtain ⟨b3, h3⟩ := first_dot_ok c
  rw [hc] at hcut
  unfold unit_start_from at_dot in_line
  simp [hloop', ho, hL, hf, h3, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hh]
  exact hcut

/-- What a dot left is the next dot's start where the loop it holds is
related to the netlist's pipeline (mode 3's relation), the line not drawn
and short of mode 3's longest. -/
theorem next_related {c : ppu.Ppu} {l net} {L : Std.I32} (hd : dot_done c = ok true)
    (hl : loop_of c = ok l) (hr : Related net l) (hn : l.pace.state ≠ .HBlankStart)
    (hL : LONGEST_LINE = ok L) (hcut : l.pace.cfl ≤ L) : unit_start_from c = ok true :=
  have ⟨_, hg⟩ := hr
  next_dot hd hl (between_in_loop (related_between hg) hn) hL hcut

/-- The PPU's dot in mode 3, from a dot's start, chained: WY matched in it,
or it leaves the loop the PPU holds as the loop's dot leaves it
(`ppu_dot`), and the PPU at the next dot's start wherever mode 3's
relation holds that loop, the line not drawn and short of mode 3's
longest. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem dot_chains (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints) :
    WyMatched c ints ∨
    ∃ c' ints' l regs first reads l', ppuDot c ints = ok (c', ints') ∧ loop_of c = ok l ∧
      registers c = ok regs ∧ (first = true ↔ c.pace.state = .Mode3Start) ∧
      DotReads c ints reads ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c' = ok l' ∧ registers c' = ok regs ∧
      ∀ net L, Related net l' → l'.pace.state ≠ .HBlankStart → LONGEST_LINE = ok L →
        l'.pace.cfl ≤ L → unit_start_from c' = ok true := by
  rcases ppu_dot kani h ints with hw | ⟨c', ints', l, regs, first, reads, l', hd, hl, hr, hf, hrd,
    hld, hl', hr', hdd⟩
  · exact Or.inl hw
  · exact Or.inr ⟨c', ints', l, regs, first, reads, l', hd, hl, hr, hf, hrd, hld, hl', hr',
      fun _ _ hrel hn hL hcut => next_related hdd hl' hrel hn hL hcut⟩

/-- What a dot left is the next dot's start where the loop it holds is
related to the netlist's pipeline, the line not drawn and within its
budget (`within_budget`), the lead-in restarted at most seven times
(`lead-in-restarts-few`): the line is then short of mode 3's longest
(`budget_cfl`). -/
-- @assumes lead-in-restarts-few
theorem next_within (kL : ceres_core.mode3.KaniLength) {c : ppu.Ppu} {l net g r}
    (hd : dot_done c = ok true) (hl : loop_of c = ok l)
    (hr : ppu.display.background.relation.related l net g = ok true)
    (hn : l.pace.state ≠ .HBlankStart)
    (hw : ppu.display.background.relation.length.within_budget l r = ok true)
    (h7 : r.val ≤ 7) : unit_start_from c = ok true :=
  next_related hd hl ⟨g, hr⟩ hn ceres_core.mode3.longest_line
    (ceres_core.mode3.budget_cfl kL hr hw h7)

/-- The PPU's dot once the loop has drawn the line runs. -/
-- @assumes glue-memories-through-hooks
theorem drawn_dot (kD : KaniDrawn) {c : ppu.Ppu} (h : drawn_from c = ok true) (ints) :
    ∃ c' ints', ppuDot c ints = ok (c', ints') := by
  obtain ⟨c1, h1⟩ := kD.1 c ints h
  unfold drawn_start_agrees at h1
  obtain ⟨⟨runs, d1, i1⟩, hu1, h1⟩ := bind_eq_ok h1
  obtain ⟨b1, hb1, h1⟩ := bind_eq_ok h1
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h1
  obtain ⟨⟨rfl, rfl⟩, rfl⟩ := h1
  obtain ⟨c2, h2⟩ := kD.2.1 d1 i1 hb1
  unfold drawn_machine_agrees at h2
  obtain ⟨⟨d2, i2⟩, hst, h2⟩ := bind_eq_ok h2
  obtain ⟨b2, hb2, h2⟩ := bind_eq_ok h2
  simp only [Result.ok.injEq, Prod.mk.injEq] at h2
  obtain ⟨rfl, rfl⟩ := h2
  obtain ⟨c3, h3⟩ := kD.2.2 d2 i2 hb2
  unfold drawn_rest_agrees at h3
  obtain ⟨d3, he1, h3⟩ := bind_eq_ok h3
  obtain ⟨⟨runs2, d4, i4⟩, hu2, h3⟩ := bind_eq_ok h3
  obtain ⟨d5, he2, h3⟩ := bind_eq_ok h3
  simp only [Result.ok.injEq, Prod.mk.injEq, decide_eq_true_eq, Bool.not_eq_true'] at h3
  obtain ⟨hr2, rfl⟩ := h3
  refine ⟨d5, i4, ?_⟩
  unfold ppuDot ppu.display.Ppu.run_display
  simp [hu1, hst, he1, hu2, hr2, he2]

/-- What a dot left is the drawn line's dot's start where the loop it
holds has drawn the line, related to the netlist's pipeline and within its
budget, the lead-in restarted at most seven times. -/
-- @assumes lead-in-restarts-few
theorem next_drawn (kL : ceres_core.mode3.KaniLength) {c : ppu.Ppu} {l net g r}
    (hd : dot_done c = ok true) (hl : loop_of c = ok l)
    (hr : ppu.display.background.relation.related l net g = ok true)
    (hn : l.pace.state = .HBlankStart)
    (hw : ppu.display.background.relation.length.within_budget l r = ok true)
    (h7 : r.val ≤ 7) : drawn_from c = ok true := by
  obtain ⟨hs, hwt, hc⟩ := loop_of_sleep hl
  have hb := related_between hr
  have hcut := ceres_core.mode3.budget_cfl kL hr hw h7
  unfold ppu.display.background.relation.between_dots at hb
  rw [hn] at hb
  simp only [Result.ok.injEq, decide_eq_true_eq] at hb
  unfold dot_done at hd
  obtain ⟨b, hf, hd⟩ := bind_eq_ok hd
  obtain ⟨b1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨pc, hpc, hd⟩ := bind_eq_ok hd
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hd
  obtain ⟨⟨rfl, -⟩, hh⟩ := hd
  rw [hc] at hcut
  rw [hwt] at hb
  rw [hs] at hn
  unfold drawn_from in_line
  simp [hf, ceres_core.mode3.longest_line, hn, hb, hh,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]
  exact hcut

end ceres_core.glue
