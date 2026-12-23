import Sketch.DmgLineInst
import Ceres.Bisim.CerLatches
import Ceres.Bisim.NetLatches
import Ceres.Bisim.IndexLines

/-!
# OAM's latches through mode 3

The latches' invariant over a mode 3 dot of the line that does not end it:
the netlist's latches, index lines and store beside ceres's latches, with the
line relation's ghost.
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line

open ceres_core.mode3 (slept)
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline)
open ceres_core.ppu.display.objects.relation (Line NetSide)
open ceres_core.ppu.display.glue (loop_of oam_byte dot_done)
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.background.relation.latches
open ceres_core.mode3 (Held)

/-- Sprite `k`'s byte in `b`, or, past the last, `e`: what the scan left. -/
def spriteByte (b : Std.Array U8 40#usize) (e : U8) (k : U8) : U8 :=
  if h : k.val < 40 then b.val[k.val]'(by simp; omega) else e

/-- Ceres's loop waits for a sprite's tile or starts its fetch. -/
def Fetching (s : ppu.display.state.State) : Prop :=
  s = .Mode3ObjectWait ∨ s = .Mode3ObjectFetch

/-- Ceres's latches hold the tile and attributes of the sprite its side of
the relation took last, or, early, of the one it is fetching. -/
def CerHeld (n : NetLine) (c : CerFull) (s : Latching) (e0 o0 : U8) : Prop :=
  ∃ y x, ppu.display.glue.latches_of c.ppu = ok (y, x) ∧
    ((y = spriteByte n.oamT e0 s.read ∧ x = spriteByte n.oamA o0 s.read) ∨
      (Fetching (slept c.loop).state ∧ ∃ f, fetched_index c.loop = ok (some f) ∧
        y = spriteByte n.oamT e0 f ∧ x = spriteByte n.oamA o0 f))

/-- The latches' invariant between two dots of mode 3. -/
def Latched3 (n : NetLine) (c : CerFull) : Prop :=
  ∃ s g e0 o0 hold,
    ppu.display.background.relation.related c.loop n.pipe g = ok true ∧
    latch_related c.loop n.pipe s g = ok true ∧
    n.side.slots = s.ids ∧ n.index = s.lines ∧
    ppu.display.objects.relation.fetch_hold n.pipe = ok hold ∧
    Held n.side.latches n.odd s.taken (ceres_core.linedot.arraysOf n) e0 o0 hold ∧
    CerHeld n c s e0 o0

/-- `latch_edge` reads neither side's sprite but the netlist's. -/
theorem latch_edge_read {s s' : Latching} {p : ceres_netlist.render_edge.NetPipeline} (r : U8)
    (h : latch_edge s p = ok s') : latch_edge { s with read := r } p = ok { s' with read := r } := by
  unfold latch_edge at h ⊢
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨s1, hs1, h⟩ := bind_eq_ok h
  obtain ⟨m, hm, h⟩ := bind_eq_ok h
  obtain ⟨l, hl, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  cases b <;> simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hs1 <;>
    subst hs1 <;> simp [hb, hm, hl]

/-- The index lines named a sprite after an edge that leaves them so. -/
theorem latch_edge_named {s s' : Latching} {p : ceres_netlist.render_edge.NetPipeline}
    (h : latch_edge s p = ok s') (hn : s'.named = true) :
    s.named = true ∧ s'.lines.val < 40 ∧ s'.read = s.read := by
  unfold latch_edge at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨s1, hs1, h⟩ := bind_eq_ok h
  obtain ⟨m, -, h⟩ := bind_eq_ok h
  obtain ⟨l, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hn ⊢
  have e : s1.named = s.named ∧ s1.read = s.read := by
    cases b <;> simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hs1 <;>
      subst hs1 <;> exact ⟨rfl, rfl⟩
  exact ⟨e.1 ▸ hn.1, by
    have := hn.2
    simpa [ppu.oam.Oam.OBJECTS] using this, e.2⟩

/-- The related pair a dot leaves, with the ghost it moves. -/
theorem step_related (kani : ceres_core.mode3.Mode3Dot) {l net g mixer reads rising falling}
    (hr : ppu.display.background.relation.related l net g = ok true)
    (hg : ceres_core.mode3.guard l net mixer rising falling = ok true)
    {l' net1 net2 before g'}
    (hc : ceres_core.mode3.cerDot l mixer reads = ok (false, l'))
    (h1 : ceres_netlist.render_edge.NetPipeline.edge net rising = ok net1)
    (h2 : ceres_netlist.render_edge.NetPipeline.edge net1 falling = ok net2)
    (hb : ppu.display.background.relation.ghost.Before.of l = ok before)
    (hgh : ppu.display.background.relation.ghost.Ghost.after g before (slept l')
      l'.mode3.run = ok g') :
    ppu.display.background.relation.related l' net2 g' = ok true := by
  obtain ⟨l2, n3, k⟩ := kani l net g mixer reads rising falling hr
  unfold ppu.display.background.relation.step_agrees
    ppu.display.background.relation.step_in at k
  unfold ceres_core.mode3.guard at hg
  obtain ⟨b0, hb0, hg⟩ := bind_eq_ok hg
  obtain ⟨b1, hb1, hg⟩ := bind_eq_ok hg
  obtain ⟨b2, hb2, hg⟩ := bind_eq_ok hg
  obtain ⟨b3, hb3, hg⟩ := bind_eq_ok hg
  obtain ⟨b4, hb4, hg⟩ := bind_eq_ok hg
  obtain ⟨b5, hb5, hg⟩ := bind_eq_ok hg
  rw [Result.ok.injEq] at hg
  simp only [hb0, hb1, hb2, hb3, hb4, hb5, bind_ok, hg, ↓reduceIte] at k
  unfold ceres_core.mode3.cerDot at hc
  obtain ⟨d, hd, hc⟩ := bind_eq_ok hc
  cases d with
  | true => simp at hc
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte] at hc
    obtain ⟨l3, hl3, hc⟩ := bind_eq_ok hc
    simp only [Result.ok.injEq, Prod.mk.injEq, true_and] at hc
    subst hc
    simp only [ceres_core.mode3.sleep_eq, hd, hb, hl3, h1, h2, bind_ok, Bool.false_eq_true,
      ↓reduceIte] at k
    obtain ⟨st1, -, k⟩ := bind_eq_ok k
    obtain ⟨st2, -, k⟩ := bind_eq_ok k
    simp only [hgh, bind_ok] at k
    obtain ⟨r, hr', k⟩ := bind_eq_ok k
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at k
    obtain ⟨⟨-, rfl⟩, rfl, rfl⟩ := k
    exact hr'

/-- Ceres's latch changes only the sprite it read. -/
theorem latch_ceres_read {s sc : Latching} {l : Mode3Loop} (h : latch_ceres s l = ok sc) :
    ∃ r, sc = { s with read := r } ∧
      (((slept l).state = .Mode3ObjectAttributes ∧ (slept l).wait = 2#i32 ∧
          (∀ f, fetched_index l = ok (some f) → r = f)) ∨
        (¬ ((slept l).state = .Mode3ObjectAttributes ∧ (slept l).wait = 2#i32) ∧ r = s.read)) := by
  unfold latch_ceres at h
  rw [ceres_core.mode3.sleep_eq, bind_ok] at h
  revert h
  generalize slept l = p
  intro h
  by_cases hst : p.state = .Mode3ObjectAttributes ∧ p.wait = 2#i32
  · rw [hst.1, hst.2] at h
    simp only [bind_ok, decide_true, Bool.and_self, ↓reduceIte] at h
    obtain ⟨o, ho, h⟩ := bind_eq_ok h
    cases o with
    | none =>
      exact ⟨s.read, (Result.ok_injective h).symm,
        Or.inl ⟨hst.1, hst.2, fun f hf => by rw [ho] at hf; simp at hf⟩⟩
    | some f =>
      exact ⟨f, (Result.ok_injective h).symm,
        Or.inl ⟨hst.1, hst.2, fun g hg => by rw [ho] at hg; simpa using hg⟩⟩
  · refine ⟨s.read, ?_, Or.inr ⟨hst, rfl⟩⟩
    obtain ⟨b, hb, h⟩ := bind_eq_ok h
    have hn : (b && decide (p.wait = 2#i32)) = false := by
      cases b with
      | false => rfl
      | true =>
        have hs : p.state = .Mode3ObjectAttributes := by
          clear * - hb
          revert hb
          generalize p.state = st
          cases st <;> simp
        simpa using fun hw => hst ⟨hs, hw⟩
    rw [hn] at h
    exact (Result.ok_injective h).symm

/-- What the latches' relation says of the netlist's index lines and of the
sprite ceres fetches. -/
theorem latch_related_parts {l net s g} (h : latch_related l net s g = ok true) :
    s.named = true ∧ s.lines.val < 40 ∧ (∀ f, fetched_index l = ok (some f) → f.val < 40) := by
  unfold latch_related at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨c, hc, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  refine ⟨h.1.2, by simpa [ppu.oam.Oam.OBJECTS] using h.1.1.2, fun f hf => ?_⟩
  unfold fetches_in_oam at hc
  rw [hf, bind_ok] at hc
  simp only [Result.ok.injEq] at hc
  rw [h.2] at hc
  simpa [ppu.oam.Oam.OBJECTS] using hc

theorem latch_edge_keeps_read {s s' : Latching} {p : ceres_netlist.render_edge.NetPipeline}
    (h : latch_edge s p = ok s') : s'.read = s.read := by
  unfold latch_edge at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨s1, hs1, h⟩ := bind_eq_ok h
  obtain ⟨m, -, h⟩ := bind_eq_ok h
  obtain ⟨l, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  cases b <;> simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hs1 <;>
    subst hs1 <;> rfl

theorem edge_inputs {p p' : ceres_netlist.render_edge.NetPipeline} {e}
    (h : ceres_netlist.render_edge.NetPipeline.edge p e = ok p') : p'.inputs = e := by
  unfold ceres_netlist.render_edge.NetPipeline.edge at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  rw [Result.ok.injEq] at h
  subst h
  rfl

theorem lineDotDL_oam {n n' : NetLine} {i : LineIn} {r o}
    (h : ceres_core.linedot.lineDotDL n i r = ok (o, n')) :
    ceres_core.linedot.arraysOf n' = ceres_core.linedot.arraysOf n := by
  unfold ceres_core.linedot.lineDotDL at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Prod.mk.injEq] at h
  obtain ⟨-, rfl⟩ := h
  unfold ceres_core.linedot.endLine
  split <;> rfl

/-- The line's end leaves the loop's sleep and its sprites. -/
theorem finish_keeps {l l' : Mode3Loop} {line} (h : ceres_core.glue.finish l line = ok l') :
    slept l' = slept l ∧ l'.mode3.run.objs = l.mode3.run.objs := by
  refine ⟨(ceres_core.glue.finish_slept h).2, ?_⟩
  unfold ceres_core.glue.finish at h
  obtain ⟨d, -, h⟩ := bind_eq_ok h
  cases d
  · simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h
    subst h
    rfl
  · simp only [↓reduceIte] at h
    unfold ppu.display.glue.line_done at h
    obtain ⟨⟨b, bg⟩, -, h⟩ := bind_eq_ok h
    repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    rw [Result.ok.injEq] at h
    subst h
    rfl

/-- What the PPU sees of the DMA is no part of the loop it holds. -/
theorem loop_of_putDma (p : ppu.Ppu) (d : ceres_core.ppu.display.glue.dma.DmaSeen) :
    ppu.display.glue.loop_of (putDma p d) = ppu.display.glue.loop_of p := by
  simp only [ppu.display.glue.loop_of, ppu.display.glue.mode3_of,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-- From a sprite's wait or fetch, the loop stays there with the sprite, or
comes to its attributes with their two dots to sleep. -/
theorem fetching_goes {b : ppu.display.state.State} {was : Option U8} {l : Mode3Loop}
    (h : fetch_goes_on b was l = ok true) (hb : Fetching b) {f : U8} (hw : was = some f) :
    (Fetching (slept l).state ∧ fetched_index l = ok (some f)) ∨
      ((slept l).state = .Mode3ObjectAttributes ∧ (slept l).wait = 2#i32) := by
  unfold fetch_goes_on at h
  obtain ⟨ft, hft, h⟩ := bind_eq_ok h
  obtain ⟨at', hat, h⟩ := bind_eq_ok h
  obtain ⟨same, hs, h⟩ := bind_eq_ok h
  rw [ceres_core.mode3.sleep_eq, bind_ok] at h
  have e : ft = true ∧ at' = false := by
    rcases hb with rfl | rfl <;> simp only [Result.ok.injEq] at hft hat <;>
      exact ⟨hft.symm, hat.symm⟩
  obtain ⟨rfl, rfl⟩ := e
  rw [hw] at hs
  have hsame : same = true → fetched_index l = ok (some f) := by
    intro e
    simp only at hs
    unfold is_fetched at hs
    obtain ⟨o, ho, hs⟩ := bind_eq_ok hs
    cases o with
    | none => simp [e] at hs
    | some g =>
      simp only [Result.ok.injEq, e, decide_eq_true_eq] at hs
      rw [ho, hs]
  cases hst : (slept l).state <;> simp [hst] at h
  all_goals first
    | exact Or.inl ⟨by simp [Fetching], hsame h⟩
    | exact Or.inr ⟨rfl, h.2⟩

/-- `latches_follow`, by where the loop is: the latches as they were, or the
bytes the fetched sprite's read took. -/
theorem follow_cases {q : ppu.Ppu} {lt} {m : Mode3Loop} (hm : ppu.display.glue.loop_of q = ok m)
    (h : ppu.display.glue.latches_follow q lt = ok true) :
    (¬ ((slept m).state = .Mode3ObjectAttributes ∧ (slept m).wait = 2#i32) ∧
        ppu.display.glue.latches_of q = ok lt) ∨
      ((Fetching (slept m).state ∨
          ((slept m).state = .Mode3ObjectAttributes ∧ (slept m).wait = 2#i32)) ∧
        ∀ (l : Mode3Loop), l.mode3.run.objs = m.mode3.run.objs →
          ∃ f a b y x pc, fetched_index l = ok (some f) ∧ a.val = 4 * f.val + 2 ∧
            b.val = 4 * f.val + 3 ∧ ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref q = ok pc ∧
            ppu.display.objects.PpuCore.oam_read_fetch pc a ppu.display.bus.ReadOutputs.NONE = ok y ∧
            ppu.display.objects.PpuCore.oam_read_fetch pc b ppu.display.bus.ReadOutputs.NONE = ok x ∧
            ppu.display.glue.latches_of q = ok (y, x)) := by
  have are : ∀ w, ppu.display.glue.latches_are q w = ok true →
      ppu.display.glue.latches_of q = ok w := by
    intro w k
    obtain ⟨w1, w2⟩ := w
    unfold ppu.display.glue.latches_are at k
    unfold ppu.display.glue.latches_of
    obtain ⟨pc, hpc, k⟩ := bind_eq_ok k
    simp at k
    rw [hpc]
    simp [k.1, k.2]
  unfold ppu.display.glue.latches_follow at h
  rw [hm, bind_ok, ceres_core.mode3.sleep_eq, bind_ok] at h
  obtain ⟨F, hF, h⟩ := bind_eq_ok h
  have bytes : F = true → ∀ (l : Mode3Loop), l.mode3.run.objs = m.mode3.run.objs →
      ∃ f a b y x pc, fetched_index l = ok (some f) ∧ a.val = 4 * f.val + 2 ∧
        b.val = 4 * f.val + 3 ∧ ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref q = ok pc ∧
        ppu.display.objects.PpuCore.oam_read_fetch pc a ppu.display.bus.ReadOutputs.NONE = ok y ∧
        ppu.display.objects.PpuCore.oam_read_fetch pc b ppu.display.bus.ReadOutputs.NONE = ok x ∧
        ppu.display.glue.latches_of q = ok (y, x) := by
    intro eF l hl
    subst eF
    split_ifs at hF with hc
    · obtain ⟨i, hi, hF⟩ := bind_eq_ok hF
      obtain ⟨e, he, hF⟩ := bind_eq_ok hF
      obtain ⟨i1, hi1, hF⟩ := bind_eq_ok hF
      obtain ⟨base, hbase, hF⟩ := bind_eq_ok hF
      obtain ⟨pc, hpc, hF⟩ := bind_eq_ok hF
      obtain ⟨i2, hi2, hF⟩ := bind_eq_ok hF
      obtain ⟨y, hy, hF⟩ := bind_eq_ok hF
      obtain ⟨i4, hi4, hF⟩ := bind_eq_ok hF
      obtain ⟨x, hx, hF⟩ := bind_eq_ok hF
      have v1 : i1.val = e.index.val := by
        simp only [lift, Result.ok.injEq] at hi1
        rw [← hi1]
        simp
      have vb : base.val = i1.val * 4 := by
        have := UScalar.mul_equiv i1 ppu.oam.Oam.ENTRY_SIZE
        rw [show UScalar.mul i1 ppu.oam.Oam.ENTRY_SIZE = ok base from hbase] at this
        simpa [ppu.oam.Oam.ENTRY_SIZE] using this.2.1
      have v2 : i2.val = base.val + 2 := by
        have := UScalar.add_equiv base ppu.oam.Oam.ENTRY_TILE
        rw [hi2] at this
        simpa [ppu.oam.Oam.ENTRY_TILE] using this.2.1
      have v3 : i4.val = base.val + 3 := by
        have := UScalar.add_equiv base ppu.oam.Oam.ENTRY_ATTRIBUTES
        rw [hi4] at this
        simpa [ppu.oam.Oam.ENTRY_ATTRIBUTES] using this.2.1
      refine ⟨e.index, i2, i4, y, x, pc, ?_, by omega, by omega, hpc, hy, hx, are _ hF⟩
      unfold fetched_index
      rw [hl]
      have hc' : (decide (m.mode3.run.objs.count >= 1#usize) &&
          decide (m.mode3.run.objs.count <= ppu.display.background.relation.MAX_OBJECTS)) = true := by
        simpa [ppu.display.background.relation.MAX_OBJECTS] using hc
      rw [ite_eq_left hc', hi, bind_ok, he, bind_ok]
    · simp at hF
  cases hst : (slept m).state <;> simp only [hst] at h
  all_goals try exact Or.inl ⟨by simp, are _ h⟩
  case Mode3ObjectAttributes =>
    by_cases hw : (slept m).wait = 2#i32
    · rw [ite_eq_left hw] at h
      exact Or.inr ⟨Or.inr ⟨rfl, hw⟩, bytes (Result.ok_injective h)⟩
    · rw [ite_eq_right hw] at h
      exact Or.inl ⟨fun k => hw k.2, are _ h⟩
  all_goals
    obtain ⟨b, hb, h⟩ := bind_eq_ok h
    cases b
    · simp only [Bool.false_or, Result.ok.injEq] at h
      exact Or.inr ⟨Or.inl (by simp [Fetching]), bytes h⟩
    · exact Or.inl ⟨by simp, are _ hb⟩

/-- With OAM open and no DMA, the fetch reads OAM's byte. -/
theorem fetch_byte {q : ppu.Ppu} {pc} {a : U16} {k v : U8}
    (hpc : ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref q = ok pc)
    (h : ppu.display.objects.PpuCore.oam_read_fetch pc a ppu.display.bus.ReadOutputs.NONE = ok v)
    (hb : q.core.d.bus.oam_ppu_blocked = false) (hr : q.core.d.bus.dma_runs_next = false)
    (hi : q.core.d.bus.dma_phase = .Idle) (hk : k.val < 160) (ha : a.val = k.val) :
    oam_byte q k = ok v := by
  have e : pc = q.core := by
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
    exact hpc.symm
  subst e
  have hrd : ppu.display.objects.PpuCore.oam_read_seeing q.core a ppu.display.bus.ReadOutputs.NONE =
      ok v := by
    unfold ppu.display.objects.PpuCore.oam_read_fetch at h
    obtain ⟨c, -, h⟩ := bind_eq_ok h
    cases c <;> simpa [hb, hr] using h
  unfold ppu.display.objects.PpuCore.oam_read_seeing at hrd
  simp [hb, hi, memory.dma.DmaPhase.written, ppu.display.objects.PpuCore.oam_byte_seeing,
    ppu.display.bus.ReadOutputs.NONE] at hrd
  have em : ∃ m, k % ppu.oam.Oam.SIZE = ok m ∧ m.val = k.val := by
    obtain ⟨m, hm, hmv⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.rem_spec k (y := ppu.oam.Oam.SIZE) (by simp [ppu.oam.Oam.SIZE]))
    refine ⟨m, hm, ?_⟩
    rw [hmv]
    simpa [ppu.oam.Oam.SIZE] using Nat.mod_eq_of_lt hk
  obtain ⟨m, hm, hmv⟩ := em
  have ea : core.convert.num.FromU16U8.from m = a := by
    apply UScalar.eq_of_val_eq
    simp [hmv, ha]
  unfold oam_byte
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.oam.PpuCore.oam, bind_ok, hm,
    lift, ea]
  exact hrd

/-- The PPU's place after the state machine's step is the loop's, and its
DMA the one it saw. -/
theorem cer_place {p : ppu.Ppu} {c1 : CerLine} {t : Mode3Loop} {q : ppu.Ppu}
    (hdd : dot_done p = ok true) (hinv1 : CerInv c1) (hl1 : c1.loop = t)
    (hloop : ppu.display.glue.loop_of c1.ppu = ppu.display.glue.loop_of (putDma q (seenDma p)))
    (hdm : seenDma q = seenDma p) (hdma : p.core.d.bus.dma_runs_next = false) :
    (∃ m, ppu.display.glue.loop_of q = ok m ∧ slept m = slept t ∧
      m.mode3.run.objs = t.mode3.run.objs) ∧
      (q.core.d.bus.dma_runs_next = false ∧ q.core.d.bus.dma_phase = .Idle) := by
  have hidle : p.core.d.bus.dma_phase = .Idle := in_frame_idle (dot_done_parts hdd).1
  refine ⟨?_, (congrArg ppu.display.glue.dma.DmaSeen.runs_next hdm).trans hdma,
    (congrArg ppu.display.glue.dma.DmaSeen.phase hdm).trans hidle⟩
  obtain ⟨hdd1, ⟨regs, -, hfin⟩, -⟩ := hinv1
  obtain ⟨L, hL⟩ := ceres_core.glue.dot_done_loop hdd1
  rw [hl1, hL] at hfin
  rw [hL] at hloop
  have a1 := finish_keeps hfin
  exact ⟨L, (loop_of_putDma q _).symm.trans hloop.symm, a1.1, a1.2⟩

/-- Ceres's latches after a dot, from the invariant's before it and what the
PPU's dot left of them. -/
theorem cerHeld_after {n n' : NetLine} {c c' : CerFull} {s sb : Latching} {e0 o0 r : U8}
    {t : Mode3Loop} {q : ppu.Ppu} {lt : U8 × U8}
    (hCer : CerHeld n c s e0 o0) (hT : n'.oamT = n.oamT) (hA : n'.oamA = n.oamA)
    (hcopy : OamCopy c.ppu n)
    (hgo : ∀ f, Fetching (slept c.loop).state → fetched_index c.loop = ok (some f) →
      (Fetching (slept t).state ∧ fetched_index t = ok (some f)) ∨
        ((slept t).state = .Mode3ObjectAttributes ∧ (slept t).wait = 2#i32))
    (hr : ((slept t).state = .Mode3ObjectAttributes ∧ (slept t).wait = 2#i32 ∧
        (∀ f, fetched_index t = ok (some f) → r = f)) ∨
      (¬ ((slept t).state = .Mode3ObjectAttributes ∧ (slept t).wait = 2#i32) ∧ r = s.read))
    (hfb : ∀ f, fetched_index t = ok (some f) → f.val < 40) (hsbr : sb.read = r)
    (hlt : ppu.display.glue.latches_of c.ppu = ok lt)
    (hfo : ppu.display.glue.latches_follow q lt = ok true)
    (hlt' : ppu.display.glue.latches_of c'.ppu = ppu.display.glue.latches_of q)
    (hq : ∃ m, ppu.display.glue.loop_of q = ok m ∧ slept m = slept t ∧
      m.mode3.run.objs = t.mode3.run.objs)
    (hopen : q.core.d.bus.oam_ppu_blocked = false)
    (hqdma : q.core.d.bus.dma_runs_next = false ∧ q.core.d.bus.dma_phase = .Idle)
    (hkept : OamKept c.ppu q) (hcl : c'.loop = t) :
    CerHeld n' c' sb e0 o0 := by
  obtain ⟨y0, x0, hlt0, hwas0⟩ := hCer
  obtain rfl : lt = (y0, x0) := Result.ok_injective (hlt.symm.trans hlt0)
  unfold CerHeld
  rw [hcl, hlt', hT, hA, hsbr]
  obtain ⟨m, hm, hq⟩ := hq
  rcases follow_cases hm hfo with ⟨hnot, hsame⟩ | ⟨hwhere, hbytes⟩
  · rw [hq.1] at hnot
    have hrs : r = s.read := by
      rcases hr with ⟨h1, h2, -⟩ | ⟨-, h⟩
      · exact absurd ⟨h1, h2⟩ hnot
      · exact h
    refine ⟨y0, x0, hsame, ?_⟩
    rcases hwas0 with ⟨h1, h2⟩ | ⟨hf0, f, hf, h1, h2⟩
    · exact Or.inl ⟨by rw [hrs]; exact h1, by rw [hrs]; exact h2⟩
    · rcases hgo f hf0 hf with ⟨a, b⟩ | a
      · exact Or.inr ⟨a, f, b, h1, h2⟩
      · exact absurd a hnot
  · obtain ⟨f, a, b, y, x, pc, hf, ha, hb, hpc, hy, hx, hyx⟩ := hbytes t hq.2.symm
    have hf4 := hfb f hf
    have byte : ∀ (a : U16) (v : U8) (off : Nat), off < 4 → a.val = 4 * f.val + off →
        ppu.display.objects.PpuCore.oam_read_fetch pc a ppu.display.bus.ReadOutputs.NONE = ok v →
        oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * f.val + off)⟩ = ok v := by
      intro a v off ho ha hv'
      have e : (⟨BitVec.ofNat 8 (4 * f.val + off)⟩ : U8).val = 4 * f.val + off := by
        change (BitVec.ofNat 8 (4 * f.val + off)).toNat = _
        rw [BitVec.toNat_ofNat]
        omega
      rw [← (hkept _).1]
      exact fetch_byte hpc hv' hopen hqdma.1 hqdma.2 (by rw [e]; omega) (by rw [e]; exact ha)
    have hy' := byte a y 2 (by omega) ha hy
    have hx' := byte b x 3 (by omega) hb hx
    obtain ⟨ht, hat⟩ := hcopy.2.1 f.val hf4
    rw [hy'] at ht
    rw [hx'] at hat
    have ey : y = spriteByte n.oamT e0 f := by
      rw [Result.ok_injective ht]
      unfold spriteByte
      rw [dite_eq_left hf4]
      exact getElem!_pos _ _ _
    have ex : x = spriteByte n.oamA o0 f := by
      rw [Result.ok_injective hat]
      unfold spriteByte
      rw [dite_eq_left hf4]
      exact getElem!_pos _ _ _
    refine ⟨y, x, hyx, ?_⟩
    rcases hwhere with hw | hw
    · rw [hq.1] at hw
      exact Or.inr ⟨hw, f, hf, ey, ex⟩
    · rw [hq.1] at hw
      have : r = f := by
        rcases hr with ⟨-, -, h⟩ | ⟨h, -⟩
        · exact h f hf
        · exact absurd hw h
      exact Or.inl ⟨by rw [this]; exact ey, by rw [this]; exact ex⟩

/-- The netlist's side of a dot: past the scan, the CPU off OAM and no DMA,
its latches go on beside the line's two edges. -/
-- @assumes scan-outputs
theorem net_after (kE : ceres_core.rest.KaniScanEnded) {n n' : NetLine} {i : LineIn} {o : Bool}
    {s sc sa sb : Latching} {e0 o0 : U8} {hold0 : Bool} {e s' net1 net2}
    (hscan : NotScanning n) (hlo : 163 ≤ n.h.val) (hn : n.h.val ≤ 873)
    (hd : lineDotDL n i false = ok (o, n'))
    (hfe : ceres_core.mode3.fedEdges (n.line, (n.side.scan, n.h)) (i.2.2, (i.2.1, ysOf n)) =
      ok (e, s'))
    (hnet1 : NetPipeline.edge n.pipe e.1 = ok net1) (h2 : NetPipeline.edge net1 e.2 = ok net2)
    (hm1 : net1.mode3 = true)
    (hids : n.side.slots = s.ids) (hix : n.index = s.lines) (hs40 : s.lines.val < 40)
    (hH : Held n.side.latches n.odd s.taken (arraysOf n) e0 o0 hold0)
    (hcpu1 : ceres_core.mode3.OffOam i.2.1.1.addr) (hcpu2 : ceres_core.mode3.OffOam i.2.1.2.addr)
    {r : U8} (hsc : sc = { s with read := r }) (hsa : latch_edge sc net1 = ok sa)
    (hsb : latch_edge sa net2 = ok sb) (hnamed : sb.named = true) :
    n'.pipe = net2 ∧ (net2.mode3 = true → n'.index = sb.lines) ∧ n'.side.slots = sb.ids ∧ sb.read = r ∧
      arraysOf n' = arraysOf n ∧
      ∃ hold, ppu.display.objects.relation.fetch_hold n'.pipe = ok hold ∧
        Held n'.side.latches n'.odd sb.taken (arraysOf n') e0 o0 hold := by
  subst hsc
  have hra : sa.read = r := latch_edge_keeps_read hsa
  have hrb : sb.read = r := (latch_edge_keeps_read hsb).trans hra
  have hsn1 : latch_edge s net1 = ok { sa with read := s.read } := by
    have := latch_edge_read s.read hsa
    exact this
  have hsn2 : latch_edge { sa with read := s.read } net2 = ok { sb with read := s.read } := by
    have := latch_edge_read s.read hsb
    exact this
  have hsa40 : sa.lines.val < 40 :=
    (latch_edge_named hsa (latch_edge_named hsb hnamed).1).2.1
  obtain ⟨m1, a, m2, hm1e, he1, ha, hm2e, he2, hceno⟩ :=
    ceres_core.mode3.fed_chain kE hscan hlo hn hfe
  have hin1 : net1.inputs = e.1 := edge_inputs hnet1
  have hin2 : net2.inputs = e.2 := edge_inputs h2
  obtain ⟨s1, s2, hold, k1, k2, kh, hpipe, hidx, -, hslots, hheld⟩ :=
    ceres_core.mode3.net_dot_latches (s := s) (e0 := e0) (o0 := o0) (hold0 := hold0) hn hscan hd
      hids hix hs40 hcpu1 hcpu2 hH (by
        intro n1 e1 p1 a' n2 e2' p2 q1 q2 q3 q4 q5 q6 q7
        rw [hm1e] at q1
        obtain rfl := Result.ok_injective q1
        rw [he1] at q2
        obtain rfl := Result.ok_injective q2
        rw [hnet1] at q3
        obtain rfl := Result.ok_injective q3
        rw [ha] at q4
        obtain rfl := Result.ok_injective q4
        rw [hm2e] at q5
        obtain rfl := Result.ok_injective q5
        rw [he2] at q6
        obtain rfl := Result.ok_injective q6
        rw [h2] at q7
        obtain rfl := Result.ok_injective q7
        refine ⟨⟨hm1, by rw [hin1]; exact hceno.1⟩, by rw [hin2]; exact hceno.2, ?_⟩
        intro x hx
        rw [hsn1] at hx
        obtain rfl := Result.ok_injective hx
        exact hsa40) m1 e.1 net1 a m2 e.2 net2 hm1e he1 hnet1 ha hm2e he2 h2
  rw [hsn1] at k1
  obtain rfl := Result.ok_injective k1
  rw [hsn2] at k2
  obtain rfl := Result.ok_injective k2
  have harr := lineDotDL_oam hd
  refine ⟨hpipe, hidx, ?_, hrb, harr, hold, by rw [hpipe]; exact kh, by rw [harr]; exact hheld⟩
  rw [hslots]
  exact ((ceres_core.mode3.latch_edge_ids hsn2).trans
    (ceres_core.mode3.latch_edge_ids hsn1)).symm

/-- A dot of mode 3 that does not end it keeps the latches' invariant: the
netlist's line with OAM's latches settled (`n'`), the CPU off OAM and no
DMA, and ceres's line (`c1`). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes mode3-hooks-keep-pace
-- @assumes scan-outputs
theorem latched3_step (kani : ceres_core.mode3.Mode3Dot)
    (kL3 : ceres_core.mode3.KaniMode3Latches) (kRuns : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) (kG : KaniGlue) (kLen : ceres_core.mode3.KaniLength)
    {n n' : NetLine} {c : CerFull} {i : LineIn} {j : U8} {o : Bool} {os sf t}
    {c1 : ceres_core.glue.CerLine} (hr : RL .mode3 n c) (hl : Latched3 n c) (hij : RDI i j)
    (hscan : ceres_core.linedot.NotScanning n) (hn : n.h.val ≤ 873)
    (hd : ceres_core.linedot.lineDotDL n i false = ok (o, n'))
    (hf : ceres_core.mode3.netFed (fedOf n) (fedIn n i) = ok (os, sf))
    (hc : ceres_core.mode3.cerStep c.loop (inC c j) = ok (false, t))
    (hk : ¬ ceres_core.mode3.FedK (fedOf n) c.loop (fedIn n i) (inC c j))
    (hc1 : ceres_core.glue.cerLineDot (toLine c) (dotIn j) = ok (false, c1))
    (hkc : ¬ ceres_core.glue.CerK (toLine c) (dotIn j))
    (hcpu1 : ceres_core.mode3.OffOam i.2.1.1.addr) (hcpu2 : ceres_core.mode3.OffOam i.2.1.2.addr)
    (hdma : c.ppu.core.d.bus.dma_runs_next = false)
    (hns : ¬ AtStart (slept c.loop).state) (hinv1 : CerInv c1) {c' : CerFull}
    (hc' : c'.ppu = c1.ppu ∧ c'.loop = t) : Latched3 n' c' := by
  obtain ⟨s, g, e0, o0, hold0, hrel, hlat, hids, hix, -, hH, hCer⟩ := hl
  obtain ⟨-, hsi, hm3⟩ := hr
  have hf3 := hm3
  unfold M3F at hf3
  obtain ⟨-, -, -, -, -, -, hinv, hcopy, -, hlo, -⟩ := hf3
  -- the fed dot's edges, and the guard letting them through
  have hf' := hf
  unfold ceres_core.mode3.netFed at hf'
  obtain ⟨⟨e, s'⟩, hfe, hf'⟩ := bind_eq_ok hf'
  obtain ⟨⟨os', p'⟩, hnst, hf'⟩ := bind_eq_ok hf'
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hf')
  have hmx : (inC c j).1.1 = j := rfl
  have hij' : i.2.2 = j := hij
  obtain ⟨l2, n2, kk⟩ := kani c.loop n.pipe g j (inC c j).2 e.1 e.2 hrel
  obtain ⟨b, hgd⟩ := ceres_core.mode3.guard_ok kk
  have hg : ceres_core.mode3.guard c.loop n.pipe j e.1 e.2 = ok true := by
    cases b
    · exact absurd ⟨e, s', hfe, by
        unfold ceres_core.mode3.DotK
        simp only [fedOf, fedIn, hij']
        exact hgd⟩ hk
    · exact hgd
  have hcd : ceres_core.mode3.cerDot c.loop j (inC c j).2 = ok (false, t) := by
    unfold ceres_core.mode3.cerStep at hc
    exact hc
  obtain ⟨s1', s2', net2, d, l', hnd, hcd', -, net1, hnet1, hm1⟩ :=
    ceres_core.mode3.mode3_dot kani (reads := (inC c j).2) hrel hg
  rw [hcd] at hcd'
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcd')
  have h2 : ceres_netlist.render_edge.NetPipeline.edge net1 e.2 = ok net2 := by
    have := hnd
    unfold ceres_core.mode3.netDot at this
    simp only [hnet1, bind_ok] at this
    obtain ⟨_, -, this⟩ := bind_eq_ok this
    obtain ⟨m2, hm2, this⟩ := bind_eq_ok this
    obtain ⟨_, -, this⟩ := bind_eq_ok this
    simp only [Result.ok.injEq, Prod.mk.injEq] at this
    rw [hm2, this.2]
  -- Kani's dot of the latches
  have hgp := hg
  unfold ceres_core.mode3.guard at hgp
  obtain ⟨q0, hq0, hgp⟩ := bind_eq_ok hgp
  obtain ⟨q1, hq1, hgp⟩ := bind_eq_ok hgp
  obtain ⟨_, -, hgp⟩ := bind_eq_ok hgp
  obtain ⟨_, -, hgp⟩ := bind_eq_ok hgp
  obtain ⟨_, -, hgp⟩ := bind_eq_ok hgp
  obtain ⟨_, -, hgp⟩ := bind_eq_ok hgp
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at hgp
  obtain ⟨⟨⟨⟨⟨⟨hclk1, hclk2⟩, hqa⟩, hqb⟩, -⟩, -⟩, -⟩ := hgp
  subst hqa hqb
  obtain ⟨l3, net3, s3, before, g', hld, hbef, haft, hlat', was, hwas, hfg⟩ :=
    kL3 c.loop n.pipe g s j (inC c j).2 e.1 e.2 hrel hlat hclk1 (by simpa using hclk2) hq0 hq1
  -- what `latch_dot` does
  unfold latch_dot at hld
  rw [ceres_core.mode3.sleep_eq, bind_ok] at hld
  obtain ⟨dr, hdr, hld⟩ := bind_eq_ok hld
  have hdr' : dr = false := by
    have := hcd
    unfold ceres_core.mode3.cerDot at this
    rw [hdr, bind_ok] at this
    cases dr
    · rfl
    · simp at this
  subst hdr'
  simp only [Bool.false_eq_true, ↓reduceIte] at hld
  obtain ⟨⟨l4, sc⟩, hlc, hld⟩ := bind_eq_ok hld
  obtain ⟨l5, hl5, hlc⟩ := bind_eq_ok hlc
  obtain ⟨sc', hsc, hlc⟩ := bind_eq_ok hlc
  obtain ⟨e4, esc⟩ := Prod.mk.inj (Result.ok_injective hlc)
  subst l4 sc
  rename' l5 => l4, sc' => sc
  have ht : l4 = t := by
    have := hcd
    unfold ceres_core.mode3.cerDot at this
    simp only [hdr, bind_ok, Bool.false_eq_true, ↓reduceIte, hl5] at this
    simpa using this
  subst l4
  rw [hnet1] at hld
  simp only [bind_ok] at hld
  obtain ⟨sa, hsa, hld⟩ := bind_eq_ok hld
  rw [h2] at hld
  simp only [bind_ok] at hld
  obtain ⟨sb, hsb, hld⟩ := bind_eq_ok hld
  simp only [Result.ok.injEq, Prod.mk.injEq] at hld
  obtain ⟨rfl, rfl, rfl⟩ := hld
  have hrel' := step_related kani hrel hg hcd hnet1 h2 hbef haft
  -- ceres's latch only changes the sprite read
  obtain ⟨r, hsceq, hr⟩ := latch_ceres_read hsc
  obtain ⟨hnamed, -, hfb⟩ := latch_related_parts hlat'
  obtain ⟨-, hs40, -⟩ := latch_related_parts hlat
  have hm2 : net2.mode3 = true := ceres_core.mode3.related_mode3 kRuns hrel'
  obtain ⟨hpipe, hidx, hslots, hrb, harr, hold, kh, hheld⟩ :=
    net_after kE hscan hlo hn hd hfe hnet1 h2 hm1.1 hids hix hs40 hH hcpu1 hcpu2 hsceq hsa hsb
      hnamed
  -- ceres's latches
  have hcinv : CerInv (toLine c) := hinv hns
  have hv : ppu.display.glue.dma.from_vram (seenDma c.ppu) = ok false :=
    from_vram_idle (in_frame_idle (dot_done_parts hcinv.1).1)
  obtain ⟨q, lt, hlt, hfo, hlt', hloop, hdm, hopen, hkept⟩ :=
    ceres_core.glue.cer_dot_latches kG kLen (c := toLine c) hcinv hrel (seenDma c.ppu) hv
      (t := t) hc hc1 hkc
  have hstart : isStart c.loop = false := between_not_start (related_between hrel)
  have hl1 : c1.loop = t := by
    have := hc1
    unfold ceres_core.glue.cerLineDot ceres_core.glue.cerLineDotD ceres_core.glue.loopStep at this
    rw [show isStart (toLine c).loop = false from hstart] at this
    simp only [Bool.false_eq_true, ↓reduceIte] at this
    obtain ⟨⟨d', l'⟩, hd', this⟩ := bind_eq_ok this
    have e : ceres_core.mode3.cerStep c.loop (cerInD (toLine c) (dotIn j) (seenDma c.ppu)) =
        ok (false, t) := hc
    simp only [toLine] at hd' e
    rw [e] at hd'
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hd')
    obtain ⟨_, -, this⟩ := bind_eq_ok this
    obtain ⟨_, -, this⟩ := bind_eq_ok this
    simp only [Result.ok.injEq, Prod.mk.injEq] at this
    obtain ⟨-, rfl⟩ := this
    rfl
  obtain ⟨hq, hqdma⟩ := cer_place hcinv.1 hinv1 hl1 hloop hdm hdma
  have hT : n'.oamT = n.oamT := congrArg (·.tile) harr
  have hA : n'.oamA = n.oamA := congrArg (·.attr) harr
  have hCer' : CerHeld n' c' sb e0 o0 :=
    cerHeld_after (t := t) hCer hT hA hcopy
      (fun f hf0 hf => fetching_goes hfg hf0 (by
        rw [hf] at hwas
        exact (Result.ok_injective hwas).symm))
      hr hfb hrb hlt hfo (by rw [hc'.1]; exact hlt') hq hopen hqdma hkept hc'.2
  refine ⟨sb, g', e0, o0, hold, ?_, ?_, hslots, hidx hm2, kh, hheld, hCer'⟩
  · rw [hc'.2, hpipe]; exact hrel'
  · rw [hc'.2, hpipe]; exact hlat'

/-- The first dot's related pair, with the ghost the latches' claim has
(the dot's age rests at none, whichever background it starts from), mode 3
going on from its first edge. -/
theorem first_related (kani : ceres_core.mode3.KaniMode3Start) {l net mixer reads rising falling}
    (hg : ceres_core.mode3.startGuard l net rising falling = ok true)
    {l' net1 net2 before g0 g'}
    (hg0 : ppu.display.background.relation.ghost.Ghost.at_rest l.mode3.run.bg = ok g0)
    (hc : ceres_core.ppu.display.background.relation.ceres_first_dot { l with mixer_scx := mixer }
      reads = ok l')
    (h1 : NetPipeline.edge net rising = ok net1) (h2 : NetPipeline.edge net1 falling = ok net2)
    (hb : ppu.display.background.relation.ghost.Before.of l = ok before)
    (hgh : ppu.display.background.relation.ghost.Ghost.after { g0 with age := 0#u8 } before
      (slept l') l'.mode3.run = ok g') :
    ppu.display.background.relation.related l' net2 g' = ok true ∧ net1.mode3 = true := by
  obtain ⟨l2, n3, k⟩ := kani l net mixer reads rising falling
  unfold ceres_core.ppu.display.background.relation.start_agrees at k
  unfold ceres_core.mode3.startGuard at hg
  obtain ⟨b, hbb, hg⟩ := bind_eq_ok hg
  obtain ⟨b1, hb1, hg⟩ := bind_eq_ok hg
  obtain ⟨b2, hb2, hg⟩ := bind_eq_ok hg
  obtain ⟨b3, hb3, hg⟩ := bind_eq_ok hg
  obtain ⟨b4, hb4, hg⟩ := bind_eq_ok hg
  obtain ⟨b5, hb5, hg⟩ := bind_eq_ok hg
  rw [Result.ok.injEq] at hg
  simp only [hbb, hb1, hb2, hb3, hb4, hb5, bind_ok, Bool.and_assoc] at k hg
  simp only [hg, ↓reduceIte] at k
  have hsnap : ppu.display.background.relation.ghost.Before.of { l with mixer_scx := mixer } =
      ok before := hb
  rw [hsnap] at k
  simp only [bind_ok, hc, h1, h2] at k
  obtain ⟨s1, -, k⟩ := bind_eq_ok k
  obtain ⟨g1, hg1, k⟩ := bind_eq_ok k
  obtain ⟨s2, -, k⟩ := bind_eq_ok k
  have eg : ({ g1 with age := 0#u8 } : ppu.display.background.relation.ghost.Ghost) =
      { g0 with age := 0#u8 } := by
    unfold ppu.display.background.relation.ghost.Ghost.at_rest at hg0 hg1
    obtain ⟨_, -, hg0⟩ := bind_eq_ok hg0
    obtain ⟨_, -, hg0⟩ := bind_eq_ok hg0
    obtain ⟨_, -, hg1⟩ := bind_eq_ok hg1
    obtain ⟨_, -, hg1⟩ := bind_eq_ok hg1
    rw [Result.ok.injEq] at hg0 hg1
    subst hg0 hg1
    rfl
  rw [eg, ceres_core.mode3.sleep_eq, bind_ok, hgh] at k
  simp only [bind_ok] at k
  obtain ⟨r, hr, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at k
  obtain ⟨⟨hm, -, -, e7⟩, rfl, rfl⟩ := k
  subst e7
  exact ⟨hr, hm⟩

/-- Mode 3's first dot sets the latches' invariant up, from the scan's end:
the store holding ceres's objects, and each side's latches the same bytes
(`start_latches`), none fetched on the line yet. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes mode3-hooks-keep-pace
-- @assumes mapping-mode3-start
-- @assumes scan-outputs
theorem latched3_start (kani : ceres_core.mode3.KaniMode3Start)
    (kL3 : ceres_core.mode3.KaniMode3LatchesStart) (kRuns : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) (kG : KaniGlue)
    {n n' : NetLine} {c : CerFull} {i : LineIn} {j : U8} {o : Bool} {e s' t}
    {c1 : ceres_core.glue.CerLine} {y x : U8}
    (hstart : ceres_core.mode3.Starting n.pipe c.loop)
    (hids : ids_at_rest c.loop n.pipe n.side.slots = ok true)
    (hlt : ppu.display.glue.latches_of c.ppu = ok (y, x))
    (hev : n.side.latches.first = y ∧ n.side.latches.second = y)
    (hod : n.odd.first = x ∧ n.odd.second = x) (hix : n.index.val < 40)
    (hscan : NotScanning n) (hlo : 163 ≤ n.h.val) (hn : n.h.val ≤ 873)
    (hd : lineDotDL n i false = ok (o, n'))
    (hfe : ceres_core.mode3.fedEdges (n.line, (n.side.scan, n.h)) (i.2.2, (i.2.1, ysOf n)) =
      ok (e, s'))
    (hg : ceres_core.mode3.startGuard c.loop n.pipe e.1 e.2 = ok true)
    (hc : ceres_core.mode3.cerStart c.loop (inC c j) = ok (false, t))
    (hc1 : ceres_core.glue.cerLineDot (toLine c) (dotIn j) = ok (false, c1))
    (hkc : ¬ ceres_core.glue.CerK (toLine c) (dotIn j))
    (hcpu1 : ceres_core.mode3.OffOam i.2.1.1.addr) (hcpu2 : ceres_core.mode3.OffOam i.2.1.2.addr)
    (hdma : c.ppu.core.d.bus.dma_runs_next = false) (hcopy : OamCopy c.ppu n)
    (hcinv : CerStartInv (toLine c)) (hinv1 : CerInv c1) {c' : CerFull}
    (hc' : c'.ppu = c1.ppu ∧ c'.loop = t) : Latched3 n' c' := by
  have hat : AtStart (slept c.loop).state := start_before_at hstart
  have hnf : ¬ Fetching (slept c.loop).state := by
    rcases hat with h | h <;> rw [h] <;> simp [Fetching]
  -- the netlist's two edges and ceres's first dot
  have hg' := hg
  unfold ceres_core.mode3.startGuard at hg'
  obtain ⟨b, hb, hg'⟩ := bind_eq_ok hg'
  obtain ⟨b1, hb1, hg'⟩ := bind_eq_ok hg'
  obtain ⟨b2, hb2, hg'⟩ := bind_eq_ok hg'
  obtain ⟨b3, hb3, hg'⟩ := bind_eq_ok hg'
  obtain ⟨b4, hb4, hg'⟩ := bind_eq_ok hg'
  obtain ⟨b5, hb5, hg'⟩ := bind_eq_ok hg'
  rw [Result.ok.injEq] at hg'
  have hconj := hg'
  simp only [Bool.and_eq_true] at hconj
  obtain ⟨⟨⟨⟨⟨⟨-, hclk1⟩, hclk2⟩, hqa⟩, hqb⟩, hqw⟩, -⟩ := hconj
  subst hqa hqb hqw
  obtain ⟨g0, hg0⟩ : ∃ g0, ppu.display.background.relation.ghost.Ghost.at_rest c.loop.mode3.run.bg =
      ok g0 := by
    unfold ids_at_rest at hids
    obtain ⟨g0, hg0, -⟩ := bind_eq_ok hids
    exact ⟨g0, hg0⟩
  have hheld : ids_held c.loop n.pipe n.side.slots g0 = ok true := by
    unfold ids_at_rest at hids
    rwa [hg0, bind_ok] at hids
  set s : Latching := ⟨n.side.slots, n.index, 40#u8, 40#u8, true⟩ with hs
  obtain ⟨l2, net3, s3, before, g', hld, hbef, haft, hlat'⟩ :=
    kL3 c.loop n.pipe s j (inC c j).2 e.1 e.2 g0 hstart hg0 hheld rfl hix rfl hclk1
      (by simpa using hclk2) hb1 hb2 hb3
  have hcd : ceres_core.ppu.display.background.relation.ceres_first_dot
      { c.loop with mixer_scx := j } (inC c j).2 = ok t := by
    unfold ceres_core.mode3.cerStart at hc
    obtain ⟨l1, hl1, hc⟩ := bind_eq_ok hc
    simp only [Result.ok.injEq, Prod.mk.injEq, true_and] at hc
    rw [← hc]
    exact hl1
  unfold latch_first_dot at hld
  obtain ⟨l5, hl5, hld⟩ := bind_eq_ok hld
  rw [hcd] at hl5
  obtain rfl := Result.ok_injective hl5
  obtain ⟨sc, hsc, hld⟩ := bind_eq_ok hld
  obtain ⟨net1, hnet1, hld⟩ := bind_eq_ok hld
  obtain ⟨sa, hsa, hld⟩ := bind_eq_ok hld
  obtain ⟨net2, h2, hld⟩ := bind_eq_ok hld
  obtain ⟨sb, hsb, hld⟩ := bind_eq_ok hld
  simp only [Result.ok.injEq, Prod.mk.injEq] at hld
  obtain ⟨rfl, rfl, rfl⟩ := hld
  -- the related pair, with the latches' ghost
  obtain ⟨hrel', hm1⟩ := first_related kani hg hg0 hcd hnet1 h2 hbef haft
  obtain ⟨r, hsceq, hr⟩ := latch_ceres_read hsc
  obtain ⟨hnamed, -, hfb⟩ := latch_related_parts hlat'
  have hm2 : net2.mode3 = true := ceres_core.mode3.related_mode3 kRuns hrel'
  have hH : Held n.side.latches n.odd s.taken (arraysOf n) y x false := by
    have h40 : ¬ (40#u8 : U8).val < 40 := by decide
    refine ⟨?_, ?_⟩ <;> simp only [hs, dite_eq_right h40, ceres_core.mode3.Holds]
    · exact ⟨hev.1, fun _ => hev.2⟩
    · exact ⟨hod.1, fun _ => hod.2⟩
  obtain ⟨hpipe, hidx, hslots, hrb, harr, hold, kh, hheld'⟩ :=
    net_after kE hscan hlo hn hd hfe hnet1 h2 hm1 rfl rfl hix hH hcpu1 hcpu2 hsceq hsa hsb
      hnamed
  -- ceres's latches
  have hv : ppu.display.glue.dma.from_vram (seenDma c.ppu) = ok false :=
    from_vram_idle (in_frame_idle (dot_done_parts hcinv.1).1)
  obtain ⟨q, lt, hlt0, hfo, hlt', hloop, hdm, hopen, hkept⟩ :=
    ceres_core.glue.cer_start_latches kG (c := toLine c) hcinv (seenDma c.ppu) hv
      (p := false) (t := t) hc hc1 hkc
  have hl1 : c1.loop = t := by
    have := hc1
    unfold ceres_core.glue.cerLineDot ceres_core.glue.cerLineDotD ceres_core.glue.loopStep at this
    have his : isStart (toLine c).loop = true := by
      change isStart c.loop = true
      have hsp := start_slept (l := toLine c) hcinv
      simp only [toLine] at hsp
      rw [hsp] at hat
      rcases hat with h | h <;> simp [isStart, h]
    rw [his] at this
    simp only [↓reduceIte] at this
    obtain ⟨⟨d', l'⟩, hd', this⟩ := bind_eq_ok this
    have e : ceres_core.mode3.cerStart c.loop (cerInD (toLine c) (dotIn j) (seenDma c.ppu)) =
        ok (false, t) := hc
    simp only [toLine] at hd' e
    rw [e] at hd'
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hd')
    obtain ⟨_, -, this⟩ := bind_eq_ok this
    obtain ⟨_, -, this⟩ := bind_eq_ok this
    simp only [Result.ok.injEq, Prod.mk.injEq] at this
    obtain ⟨-, rfl⟩ := this
    rfl
  obtain ⟨hq, hqdma⟩ := cer_place hcinv.1 hinv1 hl1 hloop hdm hdma
  have hT : n'.oamT = n.oamT := congrArg (·.tile) harr
  have hA : n'.oamA = n.oamA := congrArg (·.attr) harr
  have hCer : CerHeld n c s y x := by
    have h40 : ¬ (40#u8 : U8).val < 40 := by decide
    refine ⟨y, x, hlt, Or.inl ?_⟩
    simp only [hs, spriteByte, dite_eq_right h40, and_self]
  have hCer' : CerHeld n' c' sb y x :=
    cerHeld_after (t := t) hCer hT hA hcopy (fun f hf => absurd hf hnf) hr hfb hrb hlt0 hfo
      (by rw [hc'.1]; exact hlt') hq hopen hqdma hkept hc'.2
  refine ⟨sb, g', y, x, hold, ?_, ?_, hslots, hidx hm2, kh, hheld', hCer'⟩
  · rw [hc'.2, hpipe]; exact hrel'
  · rw [hc'.2, hpipe]; exact hlat'

/-- Between two dots of the line past mode 3's: the netlist's latches hold
ceres's, the second stage but while a sprite fetch holds it. -/
def LatchedH (n : NetLine) (c : CerFull) : Prop :=
  ∃ y x hold, ppu.display.glue.latches_of c.ppu = ok (y, x) ∧
    ceres_core.mode3.Holds n.side.latches y hold ∧ ceres_core.mode3.Holds n.odd x hold

/-- Past the line, both sides' latches name one sprite. -/
theorem latch_related_drawn {l net s g} (h : latch_related l net s g = ok true)
    (hl : (slept l).state = .HBlankStart) : s.taken = s.read := by
  unfold latch_related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have eb : b = true := h.1.1.1.1.1
  unfold latches_agree at hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  rw [ceres_core.mode3.sleep_eq, bind_ok, hl, eb] at hb
  simpa using hb

/-- The dot that ends mode 3 leaves the netlist's latches holding ceres's. -/
-- @assumes glue-memories-through-hooks
-- @assumes mode3-hooks-keep-pace
-- @assumes scan-outputs
theorem latched3_end (kani : ceres_core.mode3.Mode3Dot)
    (kL3 : ceres_core.mode3.KaniMode3Latches) (kE : ceres_core.rest.KaniScanEnded)
    (kD : KaniDrawn) (kLen : ceres_core.mode3.KaniLength) (kR : KaniDrawnRests)
    {n n' : NetLine} {c : CerFull} {i : LineIn} {j : U8} {o : Bool} {e s' t}
    {c1 : ceres_core.glue.CerLine} (hl : Latched3 n c)
    (hscan : NotScanning n) (hlo : 163 ≤ n.h.val) (hn : n.h.val ≤ 873)
    (hd : lineDotDL n i false = ok (o, n'))
    (hfe : ceres_core.mode3.fedEdges (n.line, (n.side.scan, n.h)) (i.2.2, (i.2.1, ysOf n)) =
      ok (e, s'))
    (hg : ceres_core.mode3.guard c.loop n.pipe j e.1 e.2 = ok true)
    (hc : ceres_core.mode3.cerStep c.loop (inC c j) = ok (true, t))
    (hc1 : ceres_core.glue.cerLineDot (toLine c) (dotIn j) = ok (true, c1))
    (hcpu1 : ceres_core.mode3.OffOam i.2.1.1.addr) (hcpu2 : ceres_core.mode3.OffOam i.2.1.2.addr)
    (hcinv : CerInv (toLine c)) {c' : CerFull} (hc' : c'.ppu = c1.ppu) : LatchedH n' c' := by
  obtain ⟨s, g, e0, o0, hold0, hrel, hlat, hids, hix, -, hH, hCer⟩ := hl
  have hgp := hg
  unfold ceres_core.mode3.guard at hgp
  obtain ⟨q0, hq0, hgp⟩ := bind_eq_ok hgp
  obtain ⟨q1, hq1, hgp⟩ := bind_eq_ok hgp
  obtain ⟨_, -, hgp⟩ := bind_eq_ok hgp
  obtain ⟨_, -, hgp⟩ := bind_eq_ok hgp
  obtain ⟨_, -, hgp⟩ := bind_eq_ok hgp
  obtain ⟨_, -, hgp⟩ := bind_eq_ok hgp
  simp only [Result.ok.injEq, Bool.and_eq_true, Bool.not_eq_true] at hgp
  obtain ⟨⟨⟨⟨⟨⟨hclk1, hclk2⟩, hqa⟩, hqb⟩, -⟩, -⟩, -⟩ := hgp
  subst hqa hqb
  obtain ⟨l3, net3, s3, before, g', hld, -, -, hlat', -⟩ :=
    kL3 c.loop n.pipe g s j (inC c j).2 e.1 e.2 hrel hlat hclk1 (by simpa using hclk2) hq0 hq1
  -- the loop has drawn the line
  have hcd : ceres_core.mode3.cerDot c.loop j (inC c j).2 = ok (true, t) := hc
  have hdr : ppu.display.background.relation.drawn (slept c.loop) = ok true := by
    have := hcd
    unfold ceres_core.mode3.cerDot at this
    obtain ⟨dr, hdr, this⟩ := bind_eq_ok this
    cases dr
    · simp only [Bool.false_eq_true, ↓reduceIte] at this
      obtain ⟨_, -, this⟩ := bind_eq_ok this
      simp at this
    · exact hdr
  have hst : (slept c.loop).state = .HBlankStart := drawn_true hdr
  -- `latch_dot`: the netlist's two edges alone
  unfold latch_dot at hld
  rw [ceres_core.mode3.sleep_eq, bind_ok, hdr] at hld
  simp only [bind_ok, ↓reduceIte] at hld
  obtain ⟨net1, hnet1, hld⟩ := bind_eq_ok hld
  obtain ⟨sa, hsa, hld⟩ := bind_eq_ok hld
  obtain ⟨net2, h2, hld⟩ := bind_eq_ok hld
  obtain ⟨sb, hsb, hld⟩ := bind_eq_ok hld
  simp only [Result.ok.injEq, Prod.mk.injEq] at hld
  obtain ⟨rfl, rfl, rfl⟩ := hld
  obtain ⟨_, _, _, _, _, -, -, -, m1, hm1e, hm1⟩ :=
    ceres_core.mode3.mode3_dot kani (reads := (inC c j).2) hrel hg
  obtain rfl : m1 = net1 := Result.ok_injective (hm1e.symm.trans hnet1)
  obtain ⟨hnamed, -, -⟩ := latch_related_parts hlat'
  obtain ⟨-, hs40, -⟩ := latch_related_parts hlat
  have htk : sb.taken = sb.read := latch_related_drawn hlat' hst
  obtain ⟨-, -, -, hrb, harr, hold, -, hheld⟩ :=
    net_after kE hscan hlo hn hd hfe hnet1 h2 hm1.1 hids hix hs40 hH hcpu1 hcpu2
      (r := s.read) (sc := s) rfl hsa hsb hnamed
  have hlk : latch_related c.loop n.pipe s g = ok true := hlat
  have hts : s.taken = s.read := latch_related_drawn hlk hst
  obtain ⟨y, x, hlt, hwas⟩ := hCer
  have hyx : y = spriteByte n.oamT e0 s.read ∧ x = spriteByte n.oamA o0 s.read := by
    rcases hwas with h | ⟨hf, -⟩
    · exact h
    · rw [hst] at hf
      simp [Fetching] at hf
  have hkeep := ceres_core.glue.cer_drawn_latches kD kLen kR (c := toLine c) hcinv hrel
    (seenDma c.ppu) (t := t) hc hc1
  have htaken : sb.taken = s.read := htk.trans hrb
  refine ⟨y, x, hold, ?_, ?_, ?_⟩
  · rw [hc']
    exact hkeep.trans hlt
  · have h1 := hheld.1
    rw [htaken, harr] at h1
    rw [hyx.1]
    exact h1
  · have h1 := hheld.2
    rw [htaken, harr] at h1
    rw [hyx.2]
    exact h1

end ceres_core.sketch.dmg.line
