import Ceres.Bisim.Glue
import Ceres.Bisim.GlueEq
open Aeneas Aeneas.Std Result

/-!
# The PPU's dot in mode 3 is the loop's

`KaniGlue`'s three parts, each from what the one before leaves (each
part's `_agrees` holds only where it leaves the next part's `_from`), put
together into the PPU's dot as ceres runs it: `run_display` twice, a unit
each (`ppuDot`). From a dot's start (`unit_start_from`), the PPU's dot
leaves the loop it holds (`loop_of`) as the loop's dot (`loop_dot`) leaves
it, on the reads the PPU made, with the registers the loop reads as they
were; or WY matched in the dot (`WyMatched`), the window armed in mode 3,
which the mode 3 proofs leave out (`window-armed-in-mode3`). `GlueEq`
turns the glue's comparisons into equality.
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue
open ceres_core.bisim (bind_eq_ok)

/-- The PPU's dot: two units of the display, as `tick_t_cycle` runs them. -/
def ppuDot (p : ppu.Ppu) (ints : interrupts.Interrupts) :
    Result (ppu.Ppu × interrupts.Interrupts) := do
  let (p1, i1) ← ppu.display.Ppu.run_display p ints
  ppu.display.Ppu.run_display p1 i1

/-- Where `on_line` holds, the PPU draws that line. -/
theorem on_line_eq {c : ppu.Ppu} {L : ppu.display.objects.relation.Line}
    (h : on_line c L = ok true) : scan.line_of c = ok L := by
  unfold on_line at h
  obtain ⟨now, hn, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  rw [hn]
  obtain ⟨n1, n2⟩ := now
  obtain ⟨l1, l2⟩ := L
  simp only at h
  rw [h.1, h.2]

/-- What the first unit gives where it holds: the state machine runs, and,
unless WY matched, the loop and the registers are as they were and the
state machine's step can start; the line drawn as it was. -/
theorem unit_start_parts {c c1 : ppu.Ppu} {ints}
    (h : unit_start_agrees c ints = ok (true, c1)) :
    ∃ i1, ppu.display.Ppu.unit_start c ints = ok (true, c1, i1) ∧
      ((∃ l, loop_of c = ok l ∧ c1.pace.window.wy_triggered ≠ l.pace.window.wy_triggered) ∨
        loop_of c1 = loop_of c ∧ registers c1 = registers c ∧ machine_from c1 = ok true) ∧
      scan.line_of c1 = scan.line_of c := by
  unfold unit_start_agrees at h
  obtain ⟨line, hline, h⟩ := bind_eq_ok h
  obtain ⟨before, hb, h⟩ := bind_eq_ok h
  obtain ⟨regs, hr, h⟩ := bind_eq_ok h
  obtain ⟨⟨runs, d1, i1⟩, hu, h⟩ := bind_eq_ok h
  obtain ⟨ml, hml, h⟩ := bind_eq_ok h
  obtain ⟨b, hs, h⟩ := bind_eq_ok h
  obtain ⟨r, hr1, h⟩ := bind_eq_ok h
  obtain ⟨b1, hsr, h⟩ := bind_eq_ok h
  obtain ⟨mf, hmf, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, Bool.or_eq_true, bne_iff_ne,
    ne_eq] at h
  obtain ⟨⟨⟨⟨rfl, -⟩, hk⟩, rfl⟩, rfl⟩ := h
  refine ⟨i1, hu, ?_, by rw [on_line_eq hb3, hline]⟩
  rcases hk with hw | ⟨⟨rfl, rfl⟩, rfl⟩
  · exact Or.inl ⟨before, hb, hw⟩
  · right
    rw [same_eq hs] at hb
    rw [same_registers_eq hsr] at hr1
    exact ⟨hml.trans hb.symm, hr1.trans hr.symm, hmf⟩

/-- The reads the state machine's step made, from `c1` to `c2`: the
fetcher before, and after (`reads_of`). -/
def MachineReads (c1 c2 : ppu.Ppu) (reads : ppu.display.background.relation.Reads) : Prop :=
  ∃ before, ppu.display.fetcher.Fetcher.Insts.CoreCloneClone.clone c1.core.d.fetcher = ok before ∧
    reads_of before c2.core.d.fetcher = ok reads

/-- What the state machine's step gives where it holds: the PPU's step
leaves the loop the loop's dot leaves, the registers as they were, and
what the dot's rest takes, the line drawn as it was. -/
theorem machine_parts {c1 c2 : ppu.Ppu} {ints}
    (h : machine_agrees c1 ints = ok (true, c2)) :
    ∃ i2 l regs first reads l', ppu.display.state.Ppu.step_state_machine c1 ints = ok (c2, i2) ∧
      loop_of c1 = ok l ∧ registers c1 = ok regs ∧ MachineReads c1 c2 reads ∧
      (first = true ↔ c1.pace.state = .Mode3Start) ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c2 = ok l' ∧ registers c2 = ok regs ∧ unit_rest_from c2 = ok true ∧
      scan.line_of c2 = scan.line_of c1 := by
  unfold machine_agrees at h
  obtain ⟨line, hline, h⟩ := bind_eq_ok h
  obtain ⟨l, hl, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  obtain ⟨before, hbf, h⟩ := bind_eq_ok h
  obtain ⟨regs, hr, h⟩ := bind_eq_ok h
  obtain ⟨⟨s, first⟩, hm, h⟩ := bind_eq_ok h
  obtain ⟨⟨d2, i2⟩, hst, h⟩ := bind_eq_ok h
  obtain ⟨pc1, hpc1, h⟩ := bind_eq_ok h
  obtain ⟨reads, hrd, h⟩ := bind_eq_ok h
  obtain ⟨l1, hld, h⟩ := bind_eq_ok h
  obtain ⟨ml, hml, h⟩ := bind_eq_ok h
  obtain ⟨b, hs, h⟩ := bind_eq_ok h
  obtain ⟨r, hr1, h⟩ := bind_eq_ok h
  obtain ⟨b1, hsr, h⟩ := bind_eq_ok h
  obtain ⟨b2, hrf, h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  split at h
  · rename_i hb
    obtain ⟨i, -, h⟩ := bind_eq_ok h
    simp only [Result.ok.injEq, Prod.mk.injEq] at h
    obtain ⟨-, hc2⟩ := h
    rw [← hc2]
    simp only [Bool.and_eq_true] at hb
    obtain ⟨⟨⟨hb0, hb1'⟩, hb2'⟩, hb3'⟩ := hb
    rw [hb0] at hs; rw [hb1'] at hsr; rw [hb2'] at hrf; rw [hb3'] at hb3
    have hs' : s = c1.pace.state ∧ (first = true ↔ c1.pace.state = .Mode3Start) := by
      clear * - hm
      revert hm
      generalize c1.pace.state = st
      cases st <;> simp [Result.ok.injEq] <;> intro h1 h2 <;> simp [← h1, ← h2]
    obtain ⟨rfl, hf⟩ := hs'
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc hpc1
    subst hpc hpc1
    refine ⟨i2, l, regs, first, reads, l1, by simpa using hst, hl, hr, ⟨before, hbf, hrd⟩, hf, hld,
      ?_, ?_, hrf, by rw [on_line_eq hb3, hline]⟩
    · rw [same_eq hs]; exact hml
    · rw [← same_registers_eq hsr]; exact hr1
  · simp [Result.ok.injEq] at h

/-- What the dot's rest gives where it holds: the second unit runs no state
machine, and, unless WY matched, the loop and the registers are as they
were, and the PPU as the next dot takes it but for the loop's place in the
line (`dot_done`); the line drawn as it was. -/
theorem unit_rest_parts {c2 c3 : ppu.Ppu} {ints}
    (h : unit_rest_agrees c2 ints = ok (true, c3)) :
    ∃ c2a c2b i3, ppu.display.Ppu.unit_end c2 = ok c2a ∧
      ppu.display.Ppu.unit_start c2a ints = ok (false, c2b, i3) ∧
      ppu.display.Ppu.unit_end c2b = ok c3 ∧
      ((∃ l, loop_of c2 = ok l ∧ c3.pace.window.wy_triggered ≠ l.pace.window.wy_triggered) ∨
        loop_of c3 = loop_of c2 ∧ registers c3 = registers c2 ∧ dot_done c3 = ok true) ∧
      scan.line_of c3 = scan.line_of c2 := by
  unfold unit_rest_agrees at h
  obtain ⟨line, hline, h⟩ := bind_eq_ok h
  obtain ⟨before, hb, h⟩ := bind_eq_ok h
  obtain ⟨regs, hr, h⟩ := bind_eq_ok h
  obtain ⟨d1, he1, h⟩ := bind_eq_ok h
  obtain ⟨⟨runs, d2, i3⟩, hu, h⟩ := bind_eq_ok h
  obtain ⟨d3, he2, h⟩ := bind_eq_ok h
  obtain ⟨ml, hml, h⟩ := bind_eq_ok h
  obtain ⟨b, hs, h⟩ := bind_eq_ok h
  obtain ⟨r, hr1, h⟩ := bind_eq_ok h
  obtain ⟨b1, hsr, h⟩ := bind_eq_ok h
  obtain ⟨b2, hdd, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, Bool.or_eq_true, bne_iff_ne,
    ne_eq, decide_eq_true_eq, Bool.not_eq_true] at h
  obtain ⟨⟨⟨⟨rfl, -⟩, hk⟩, rfl⟩, rfl⟩ := h
  refine ⟨d1, d2, i3, he1, hu, he2, ?_, by rw [on_line_eq hb3, hline]⟩
  rcases hk with hw | ⟨⟨rfl, rfl⟩, rfl⟩
  · exact Or.inl ⟨before, hb, hw⟩
  · right
    rw [same_eq hs] at hb
    rw [same_registers_eq hsr] at hr1
    exact ⟨hml.trans hb.symm, hr1.trans hr.symm, hdd⟩

/-- The loop the PPU holds is in the PPU's state, WY matched in the frame or
not as the PPU has it. -/
theorem loop_of_pace {c : ppu.Ppu} {l} (h : loop_of c = ok l) :
    l.pace.state = c.pace.state ∧
      l.pace.window.wy_triggered = c.pace.window.wy_triggered := by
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
  exact ⟨rfl, rfl⟩

/-- WY matched in the PPU's dot from `c`: in its first unit, or in its
rest (the window armed in mode 3, `window-armed-in-mode3`). -/
def WyMatched (c : ppu.Ppu) (ints : interrupts.Interrupts) : Prop :=
  (∃ c1 i1, ppu.display.Ppu.unit_start c ints = ok (true, c1, i1) ∧
    c1.pace.window.wy_triggered ≠ c.pace.window.wy_triggered) ∨
  (∃ c1 i1 c2 i2 c2a c2b i3 c3, ppu.display.Ppu.unit_start c ints = ok (true, c1, i1) ∧
    ppu.display.state.Ppu.step_state_machine c1 i1 = ok (c2, i2) ∧
    ppu.display.Ppu.unit_end c2 = ok c2a ∧
    ppu.display.Ppu.unit_start c2a i2 = ok (false, c2b, i3) ∧
    ppu.display.Ppu.unit_end c2b = ok c3 ∧
    c3.pace.window.wy_triggered ≠ c2.pace.window.wy_triggered)

/-- The reads the PPU's state machine makes in its dot from `c`. -/
def DotReads (c : ppu.Ppu) (ints : interrupts.Interrupts)
    (reads : ppu.display.background.relation.Reads) : Prop :=
  ∃ c1 i1 c2 i2, ppu.display.Ppu.unit_start c ints = ok (true, c1, i1) ∧
    ppu.display.state.Ppu.step_state_machine c1 i1 = ok (c2, i2) ∧ MachineReads c1 c2 reads

/-- The PPU's dot in mode 3, from a dot's start: WY matched in it, or it
leaves the loop the PPU holds as the loop's dot (its first, at
`Mode3Start`) leaves it, on the reads the PPU made, the line drawn ended
as `mode3_done` ends it (`loop_dot`), the registers the loop reads as
they were, and the rest of the PPU as the next dot takes it (`dot_done`),
the line drawn as it was. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem ppu_dot (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints) :
    WyMatched c ints ∨
    ∃ c' ints' l regs first reads l', ppuDot c ints = ok (c', ints') ∧ loop_of c = ok l ∧
      registers c = ok regs ∧ (first = true ↔ c.pace.state = .Mode3Start) ∧
      DotReads c ints reads ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c' = ok l' ∧ registers c' = ok regs ∧ dot_done c' = ok true ∧
      scan.line_of c' = scan.line_of c := by
  obtain ⟨c1, h1⟩ := unit_start_holds kani h ints
  obtain ⟨i1, hu1, hk1, hn1⟩ := unit_start_parts h1
  rcases hk1 with ⟨l0, hl0, hw⟩ | ⟨hl1, hr1, hm1⟩
  · exact Or.inl (Or.inl ⟨c1, i1, hu1, (loop_of_pace hl0).2 ▸ hw⟩)
  obtain ⟨c2, h2⟩ := machine_holds kani hm1 i1
  obtain ⟨i2, l, regs, first, reads, l', hst, hl, hr, hrd, hf, hld, hl2, hr2, hrf, hn2⟩ :=
    machine_parts h2
  obtain ⟨c3, h3⟩ := unit_rest_holds kani hrf i2
  obtain ⟨c2a, c2b, i3, he1, hu2, he2, hk3, hn3⟩ := unit_rest_parts h3
  rcases hk3 with ⟨l2, hl2', hw⟩ | ⟨hl3, hr3, hd3⟩
  · exact Or.inl (Or.inr ⟨c1, i1, c2, i2, c2a, c2b, i3, c3, hu1, hst, he1, hu2, he2,
      (loop_of_pace hl2').2 ▸ hw⟩)
  right
  have hst1 : c1.pace.state = c.pace.state := by
    have hl0 : loop_of c = ok l := hl1 ▸ hl
    exact (loop_of_pace hl).1.symm.trans (loop_of_pace hl0).1
  refine ⟨c3, i3, l, regs, first, reads, l', ?_, hl1 ▸ hl, hr1 ▸ hr, hst1 ▸ hf,
    ⟨c1, i1, c2, i2, hu1, hst, hrd⟩, hld, hl3.trans hl2, hr3.trans hr2, hd3,
    hn3.trans (hn2.trans hn1)⟩
  unfold ppuDot ppu.display.Ppu.run_display
  simp [hu1, hst, he1, hu2, he2]

end ceres_core.glue
