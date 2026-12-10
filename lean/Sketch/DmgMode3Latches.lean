import Sketch.DmgLineInst
import Ceres.Bisim.CerLatches
import Ceres.Bisim.NetLatches

/-!
# OAM's latches through mode 3

The latches' invariant over a mode 3 dot of the line that does not end it:
the netlist's latches, index lines and store beside ceres's latches, with the
line relation's ghost.
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline)
open ceres_core.ppu.display.objects.relation (Line NetSide)
open ceres_core.ppu.display.glue (loop_of oam_byte)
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
      (Fetching c.loop.pace.state ∧ ∃ f, fetched_index c.loop = ok (some f) ∧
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
theorem step_related (kani : ceres_core.mode3.KaniMode3Dot) {l net g mixer reads rising falling}
    (hr : ppu.display.background.relation.related l net g = ok true)
    (hg : ceres_core.mode3.guard l net mixer rising falling = ok true)
    {l' net1 net2 before g'}
    (hc : ceres_core.mode3.cerDot l mixer reads = ok (false, l'))
    (h1 : ceres_netlist.render_edge.NetPipeline.edge net rising = ok net1)
    (h2 : ceres_netlist.render_edge.NetPipeline.edge net1 falling = ok net2)
    (hb : ppu.display.background.relation.ghost.Before.of l = ok before)
    (hgh : ppu.display.background.relation.ghost.Ghost.after g before l'.pace = ok g') :
    ppu.display.background.relation.related l' net2 g' = ok true := by
  obtain ⟨l2, n3, k⟩ := kani l net g mixer reads rising falling hr
  unfold ppu.display.background.relation.step_agrees at k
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
    simp only [hd, hb, hl3, h1, h2, bind_ok, Bool.false_eq_true, ↓reduceIte] at k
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
      ((l.pace.state = .Mode3ObjectAttributes ∧ l.pace.wait = 2#i32 ∧
          (∀ f, fetched_index l = ok (some f) → r = f)) ∨
        (¬ (l.pace.state = .Mode3ObjectAttributes ∧ l.pace.wait = 2#i32) ∧ r = s.read)) := by
  unfold latch_ceres at h
  cases hst : l.pace.state <;>
    simp only [hst, bind_ok] at h
  all_goals try exact ⟨s.read, (Result.ok_injective h).symm, Or.inr ⟨by simp, rfl⟩⟩
  by_cases hw : l.pace.wait = 2#i32
  · obtain ⟨⟨st, wt, cfl, bg, objs, fo, fa, w⟩, fe, m, oe, we, wx⟩ := l
    simp only at hst hw ⊢
    subst hst hw
    simp only [decide_true] at h
    obtain ⟨o, ho, h⟩ := bind_eq_ok h
    cases o with
    | none =>
      exact ⟨s.read, (Result.ok_injective h).symm,
        Or.inl ⟨by simp, by simp, fun f hf => by rw [ho] at hf; simp at hf⟩⟩
    | some f =>
      exact ⟨f, (Result.ok_injective h).symm,
        Or.inl ⟨by simp, by simp, fun g hg => by rw [ho] at hg; simpa using hg⟩⟩
  · simp only [hw] at h
    exact ⟨s.read, (Result.ok_injective h).symm, Or.inr ⟨fun k => hw k.2, rfl⟩⟩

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

/-- The loop's place is the PPU's. -/
theorem loop_of_fetch {c : ppu.Ppu} {l} (h : ppu.display.glue.loop_of c = ok l) :
    l.pace.state = c.pace.state ∧ l.pace.wait = c.pace.wait ∧ l.pace.objs = c.pace.objs := by
  unfold ppu.display.glue.loop_of at h
  obtain ⟨pace, hp, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  rw [Result.ok.injEq] at h
  subst h
  unfold ppu.display.glue.copy_pace at hp
  obtain ⟨_, -, hp⟩ := bind_eq_ok hp
  obtain ⟨_, -, hp⟩ := bind_eq_ok hp
  rw [Result.ok.injEq] at hp
  subst hp
  exact ⟨rfl, rfl, rfl⟩

/-- The line's end leaves the loop's place. -/
theorem finish_keeps {l l' : Mode3Loop} {line} (h : ceres_core.glue.finish l line = ok l') :
    l'.pace.state = l.pace.state ∧ l'.pace.wait = l.pace.wait ∧ l'.pace.objs = l.pace.objs := by
  unfold ceres_core.glue.finish at h
  obtain ⟨d, -, h⟩ := bind_eq_ok h
  cases d
  · simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h
    subst h
    exact ⟨rfl, rfl, rfl⟩
  · simp only [↓reduceIte] at h
    obtain ⟨h1, h2, -⟩ := ceres_core.glue.line_done_sleep h
    refine ⟨h1, h2, ?_⟩
    unfold ppu.display.glue.line_done at h
    obtain ⟨⟨b, bg⟩, -, h⟩ := bind_eq_ok h
    repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    rw [Result.ok.injEq] at h
    subst h
    rfl

/-- From a sprite's wait or fetch, the loop stays there with the sprite, or
comes to its attributes with their two dots to sleep. -/
theorem fetching_goes {b : ppu.display.state.State} {was : Option U8} {l : Mode3Loop}
    (h : fetch_goes_on b was l = ok true) (hb : Fetching b) {f : U8} (hw : was = some f) :
    (Fetching l.pace.state ∧ fetched_index l = ok (some f)) ∨
      (l.pace.state = .Mode3ObjectAttributes ∧ l.pace.wait = 2#i32) := by
  unfold fetch_goes_on at h
  obtain ⟨ft, hft, h⟩ := bind_eq_ok h
  obtain ⟨at', hat, h⟩ := bind_eq_ok h
  obtain ⟨same, hs, h⟩ := bind_eq_ok h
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
  cases hst : l.pace.state <;> simp [hst] at h
  all_goals first
    | exact Or.inl ⟨by simp [Fetching], hsame h⟩
    | exact Or.inr ⟨rfl, h.2⟩

/-- `latches_follow`, by where the loop is: the latches as they were, or the
bytes the fetched sprite's read took. -/
theorem follow_cases {q : ppu.Ppu} {lt} (h : ppu.display.glue.latches_follow q lt = ok true) :
    (¬ (q.pace.state = .Mode3ObjectAttributes ∧ q.pace.wait = 2#i32) ∧
        ppu.display.glue.latches_of q = ok lt) ∨
      ((Fetching q.pace.state ∨
          (q.pace.state = .Mode3ObjectAttributes ∧ q.pace.wait = 2#i32)) ∧
        ∀ (l : Mode3Loop), l.pace.objs = q.pace.objs →
          ∃ f a b y x pc, fetched_index l = ok (some f) ∧ a.val = 4 * f.val + 2 ∧
            b.val = 4 * f.val + 3 ∧ ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref q = ok pc ∧
            ppu.display.objects.PpuCore.oam_read_fetch pc a = ok y ∧
            ppu.display.objects.PpuCore.oam_read_fetch pc b = ok x ∧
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
  obtain ⟨F, hF, h⟩ := bind_eq_ok h
  have bytes : F = true → ∀ (l : Mode3Loop), l.pace.objs = q.pace.objs →
      ∃ f a b y x pc, fetched_index l = ok (some f) ∧ a.val = 4 * f.val + 2 ∧
        b.val = 4 * f.val + 3 ∧ ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref q = ok pc ∧
        ppu.display.objects.PpuCore.oam_read_fetch pc a = ok y ∧
        ppu.display.objects.PpuCore.oam_read_fetch pc b = ok x ∧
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
      have hc' : (decide (q.pace.objs.count >= 1#usize) &&
          decide (q.pace.objs.count <= ppu.display.background.relation.MAX_OBJECTS)) = true := by
        simpa [ppu.display.background.relation.MAX_OBJECTS] using hc
      rw [ite_eq_left hc', hi, bind_ok, he, bind_ok]
    · simp at hF
  cases hst : q.pace.state <;> simp only [hst] at h
  all_goals try exact Or.inl ⟨by simp, are _ h⟩
  case Mode3ObjectAttributes =>
    by_cases hw : q.pace.wait = 2#i32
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
    (h : ppu.display.objects.PpuCore.oam_read_fetch pc a = ok v)
    (hb : q.core.d.bus.oam_ppu_blocked = false) (hr : q.core.d.bus.dma_runs_next = false)
    (hi : q.core.d.bus.dma_phase = .Idle) (hk : k.val < 160) (ha : a.val = k.val) :
    oam_byte q k = ok v := by
  have e : pc = q.core := by
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
    exact hpc.symm
  subst e
  have hrd : ppu.display.objects.PpuCore.oam_read q.core a = ok v := by
    unfold ppu.display.objects.PpuCore.oam_read_fetch at h
    obtain ⟨c, -, h⟩ := bind_eq_ok h
    cases c <;> simpa [hb, hr] using h
  unfold ppu.display.objects.PpuCore.oam_read at hrd
  simp [hb, hi, memory.dma.DmaPhase.written] at hrd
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

/-- A dot of mode 3 that does not end it keeps the latches' invariant: the
netlist's line with OAM's latches settled (`n'`), the CPU off OAM and no
DMA, and ceres's line (`c1`). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes mode3-hooks-keep-pace
-- @assumes scan-outputs
theorem latched3_step (kani : ceres_core.mode3.KaniMode3Dot)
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
    (hns : ¬ AtStart c.loop.pace.state) (hinv1 : CerInv c1) {c' : CerFull}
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
  subst ht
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
  have hsc' : ∃ r, sc = { s with read := r } ∧
      ((l4.pace.state = .Mode3ObjectAttributes ∧ l4.pace.wait = 2#i32 ∧
          (∀ f, fetched_index l4 = ok (some f) → r = f)) ∨
        (¬ (l4.pace.state = .Mode3ObjectAttributes ∧ l4.pace.wait = 2#i32) ∧ r = s.read)) :=
    latch_ceres_read hsc
  obtain ⟨r, rfl, hr⟩ := hsc'
  obtain ⟨hnamed, hlines, hfb⟩ := latch_related_parts hlat'
  obtain ⟨-, hs40, hf40⟩ := latch_related_parts hlat
  have hra : sa.read = r := latch_edge_keeps_read hsa
  have hrb : sb.read = r := (latch_edge_keeps_read hsb).trans hra
  have hsn1 : latch_edge s net1 = ok { sa with read := s.read } := by
    have := latch_edge_read s.read hsa
    exact this
  have hsn2 : latch_edge { sa with read := s.read } net2 = ok { sb with read := s.read } :=
    by
    have := latch_edge_read s.read hsb
    exact this
  have hsa40 : sa.lines.val < 40 := (latch_edge_named hsb hnamed).1 |> fun h => (latch_edge_named hsa h).2.1
  -- the netlist's latches, over the same edges
  obtain ⟨m1, a, m2, hm1e, he1, ha, hm2e, he2, hceno⟩ :=
    ceres_core.mode3.fed_chain kE hscan (by omega : 163 ≤ n.h.val) hn hfe
  have hin1 : net1.inputs = e.1 := edge_inputs hnet1
  have hin2 : net2.inputs = e.2 := edge_inputs h2
  have hm2 : net2.mode3 = true := ceres_core.mode3.related_mode3 kRuns hrel'
  obtain ⟨s1, s2, hold, k1, k2, kh, hpipe, hidx, hslots, hheld⟩ :=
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
        refine ⟨⟨hm1, by rw [hin1]; exact hceno.1⟩, ⟨hm2, by rw [hin2]; exact hceno.2⟩, ?_⟩
        intro x hx
        rw [hsn1] at hx
        obtain rfl := Result.ok_injective hx
        exact hsa40) m1 e.1 net1 a m2 e.2 net2 hm1e he1 hnet1 ha hm2e he2 h2
  rw [hsn1] at k1
  obtain rfl := Result.ok_injective k1
  rw [hsn2] at k2
  obtain rfl := Result.ok_injective k2
  have harr := lineDotDL_oam hd
  -- ceres's latches
  have hcinv : CerInv (toLine c) := hinv hns
  have hv : ppu.display.glue.dma.from_vram (seenDma c.ppu) = ok false :=
    from_vram_idle (in_frame_idle (dot_done_parts hcinv.1).1)
  obtain ⟨q, lt, hlt, hfo, hlt', hloop, hdm, hopen, hkept⟩ :=
    ceres_core.glue.cer_dot_latches kG kLen (c := toLine c) hcinv hrel (seenDma c.ppu) hv
      (t := l4) hc hc1 hkc
  have hstart : ceres_core.glue.isStart c.loop = false := by
    revert hns
    unfold AtStart ceres_core.glue.isStart
    cases c.loop.pace.state <;> simp
  have hl1 : c1.loop = l4 := by
    have := hc1
    unfold ceres_core.glue.cerLineDot ceres_core.glue.cerLineDotD ceres_core.glue.loopStep at this
    rw [show isStart (toLine c).loop = false from hstart] at this
    simp only [Bool.false_eq_true, ↓reduceIte] at this
    obtain ⟨⟨d', l'⟩, hd', this⟩ := bind_eq_ok this
    have e : ceres_core.mode3.cerStep c.loop (ceres_core.glue.cerInD (toLine c) (dotIn j)
        (seenDma c.ppu)) = ok (false, l4) := hc
    simp only [toLine] at hd' e
    rw [e] at hd'
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hd')
    obtain ⟨_, -, this⟩ := bind_eq_ok this
    obtain ⟨_, -, this⟩ := bind_eq_ok this
    simp only [Result.ok.injEq, Prod.mk.injEq] at this
    obtain ⟨-, rfl⟩ := this
    rfl
  have hq : q.pace.state = l4.pace.state ∧ q.pace.wait = l4.pace.wait ∧
      q.pace.objs = l4.pace.objs := by
    obtain ⟨hdd, ⟨regs, -, hfin⟩, -⟩ := hinv1
    obtain ⟨L, hL⟩ := ceres_core.glue.dot_done_loop hdd
    rw [hl1, hL] at hfin
    rw [hL] at hloop
    have a1 := finish_keeps hfin
    have a2 := loop_of_fetch hloop.symm
    exact ⟨a2.1.symm.trans a1.1, a2.2.1.symm.trans a1.2.1, a2.2.2.symm.trans a1.2.2⟩
  -- the fetched sprite's bytes in OAM
  have hidle : c.ppu.core.d.bus.dma_phase = .Idle := in_frame_idle (dot_done_parts hcinv.1).1
  have hqdma : q.core.d.bus.dma_runs_next = false ∧ q.core.d.bus.dma_phase = .Idle :=
    ⟨(congrArg ppu.display.glue.dma.DmaSeen.runs_next hdm).trans hdma,
      (congrArg ppu.display.glue.dma.DmaSeen.phase hdm).trans hidle⟩
  have hCer' : CerHeld n' c' sb e0 o0 := by
    obtain ⟨y0, x0, hlt0, hwas0⟩ := hCer
    obtain rfl : lt = (y0, x0) := Result.ok_injective (hlt.symm.trans hlt0)
    have harr' := harr
    simp only [ceres_core.linedot.arraysOf] at harr'
    injection harr' with _ _ hT hA
    unfold CerHeld
    rw [hc'.1, hc'.2, hlt', hT, hA, hrb]
    rcases follow_cases hfo with ⟨hnot, hsame⟩ | ⟨hwhere, hbytes⟩
    · rw [hq.1, hq.2.1] at hnot
      have hrs : r = s.read := by
        rcases hr with ⟨h1, h2, -⟩ | ⟨-, h⟩
        · exact absurd ⟨h1, h2⟩ hnot
        · exact h
      refine ⟨y0, x0, hsame, ?_⟩
      rcases hwas0 with ⟨h1, h2⟩ | ⟨hf0, f, hf, h1, h2⟩
      · exact Or.inl ⟨by rw [hrs]; exact h1, by rw [hrs]; exact h2⟩
      · have ew : was = some f := by
          rw [hf] at hwas
          exact (Result.ok_injective hwas).symm
        rcases fetching_goes hfg hf0 ew with ⟨a, b⟩ | a
        · exact Or.inr ⟨a, f, b, h1, h2⟩
        · exact absurd a hnot
    · obtain ⟨f, a, b, y, x, pc, hf, ha, hb, hpc, hy, hx, hyx⟩ := hbytes l4 hq.2.2.symm
      have hf4 := hfb f hf
      have byte : ∀ (a : U16) (v : U8) (off : Nat), off < 4 → a.val = 4 * f.val + off →
          ppu.display.objects.PpuCore.oam_read_fetch pc a = ok v →
          oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * f.val + off)⟩ = ok v := by
        intro a v off ho ha hv'
        have e : (⟨BitVec.ofNat 8 (4 * f.val + off)⟩ : U8).val = 4 * f.val + off := by
          change (BitVec.ofNat 8 (4 * f.val + off)).toNat = _
          rw [BitVec.toNat_ofNat]
          omega
        change oam_byte (toLine c).ppu _ = _
        rw [← hkept]
        exact fetch_byte hpc hv' hopen hqdma.1 hqdma.2 (by rw [e]; omega) (by rw [e]; exact ha)
      have hy' := byte a y 2 (by omega) ha hy
      have hx' := byte b x 3 (by omega) hb hx
      obtain ⟨ht, hat⟩ := hcopy.2 f.val hf4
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
      · rw [hq.1, hq.2.1] at hw
        have : r = f := by
          rcases hr with ⟨-, -, h⟩ | ⟨h, -⟩
          · exact h f hf
          · exact absurd hw h
        exact Or.inl ⟨by rw [this]; exact ey, by rw [this]; exact ex⟩
  refine ⟨sb, g', e0, o0, hold, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · rw [hc'.2, hpipe]; exact hrel'
  · rw [hc'.2, hpipe]; exact hlat'
  · rw [hslots]
    exact ((ceres_core.mode3.latch_edge_ids hsn2).trans
      (ceres_core.mode3.latch_edge_ids hsn1)).symm
  · exact hidx
  · rw [hpipe]; exact kh
  · rw [harr]; exact hheld
  · exact hCer'

end ceres_core.sketch.dmg.line
