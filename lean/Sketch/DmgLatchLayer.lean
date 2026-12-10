import Sketch.DmgMode3Latches

/-!
# OAM's latches over the line's relation

The latches' invariant (`DmgMode3Latches.lean`) stated beside the line's
relation `RL`, a phase at a time: what the dots of each phase keep of it,
where neither side's CPU is on OAM and no OAM DMA runs (`Quiet`).
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline)
open ceres_core.ppu.display.objects.relation (Line NetSide)
open ceres_core.ppu.display.glue (loop_of oam_byte dot_done)
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.background.relation.latches
open ceres_core.mode3

/-- A dot OAM's latches are claimed through: both edges' CPU addresses off
OAM's page, and no DMA ceres's PPU sees. -/
def Quiet (c : CerFull) (i : LineIn) : Prop :=
  OffOam i.2.1.1.addr ∧ OffOam i.2.1.2.addr ∧ c.ppu.core.d.bus.dma_runs_next = false

/-- Before mode 3's first dot: the store holding ceres's objects, both sides'
latches the same Y and X (`start_latches`), the index lines on a sprite. -/
def StartLatched (n : NetLine) (c : CerFull) : Prop :=
  (∃ y x, ppu.display.glue.latches_of c.ppu = ok (y, x) ∧
    (n.side.latches.first = y ∧ n.side.latches.second = y) ∧
    (n.odd.first = x ∧ n.odd.second = x)) ∧
  ids_at_rest c.loop n.pipe n.side.slots = ok true ∧ n.index.val < 40

/-- The first dot's guard is total. -/
theorem startGuard_total (kani : KaniMode3Start) (l : Mode3Loop)
    (net : ceres_netlist.render_edge.NetPipeline) (reads : ppu.display.background.relation.Reads)
    (rising falling : ceres_netlist.render_edge.EdgeInputs) :
    ∃ b, startGuard l net rising falling = ok b := by
  obtain ⟨l', net', k⟩ := kani l net 0#u8 reads rising falling
  unfold ceres_core.ppu.display.background.relation.start_agrees at k
  obtain ⟨b, hb, k⟩ := bind_eq_ok k
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  obtain ⟨b2, hb2, k⟩ := bind_eq_ok k
  obtain ⟨b3, hb3, k⟩ := bind_eq_ok k
  obtain ⟨b4, hb4, k⟩ := bind_eq_ok k
  obtain ⟨b5, hb5, k⟩ := bind_eq_ok k
  exact ⟨_, by simp only [startGuard, hb, hb1, hb2, hb3, hb4, hb5, bind_ok]; rfl⟩

/-- Mode 3's first dot, on the line's relation: it sets the latches'
invariant up. -/
-- @assumes glue-memories-through-hooks
-- @assumes mode3-hooks-keep-pace
-- @assumes scan-outputs
theorem latch_start (kani : KaniMode3Start) (kL3 : KaniMode3LatchesStart) (kRuns : KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) (kG : KaniGlue)
    {n n' : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {o p : Bool} {os sf t}
    (hr : RL .start n c) (hl : StartLatched n c) (hij : RDI i j) (hk : ¬ KDot n c i j)
    (hd : lineDotDL n i false = ok (o, n'))
    (hf : netFed (fedOf n) (fedIn n i) = ok (os, sf))
    (hc : cerStart c.loop (inC c j) = ok (p, t))
    (hcf : cerFullDot c j = ok (p, c')) (haft : afterM c p t c')
    (hq : Quiet c i) : Latched3 n' c' := by
  obtain ⟨hst, -, hm⟩ := hr
  have hm3 := m3_of hm
  have hf3 := hm
  unfold M3F at hf3
  obtain ⟨-, -, -, -, -, hstart, -, hcopy, hse, hlo, hhi, -⟩ := hf3
  have hcinv := hstart (start_before_at hst)
  obtain ⟨⟨y, x, hlt, hev, hod⟩, hids, hix⟩ := hl
  obtain ⟨hcpu1, hcpu2, hdma⟩ := hq
  have hp : p = false := by
    unfold cerStart at hc
    obtain ⟨_, -, hc⟩ := bind_eq_ok hc
    exact (Prod.mk.inj (Result.ok_injective hc)).1.symm
  subst hp
  have hf' := hf
  unfold netFed at hf'
  obtain ⟨⟨e, s'⟩, hfe, -⟩ := bind_eq_ok hf'
  have hij' : i.2.2 = j := hij
  obtain ⟨b, hgd⟩ := startGuard_total kani c.loop n.pipe (inC c j).2 e.1 e.2
  have hg : startGuard c.loop n.pipe e.1 e.2 = ok true := by
    cases b
    · exact absurd (Or.inl ⟨e, s', hfe, by
        unfold StartK
        simp only [fedOf]
        exact hgd⟩) hk
    · exact hgd
  have hck : ¬ CerK (toLine c) (dotIn j) := fun h =>
    hk (Or.inr (Or.inr ⟨hm3, Or.inr h⟩))
  have hdot := cerMode3.hDot c j hm3 (Or.inr hcinv)
  rw [hcf] at hdot
  obtain ⟨⟨d, c1⟩, hc1, hdot⟩ := bind_eq_ok hdot.symm
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hdot)
  obtain ⟨l, hl', hlp, hinv, -⟩ := haft
  have hput : l = c1 := by
    have h := congrArg cerMode3.cl hl'
    rw [cerMode3.hGet] at h
    change toLine (cerMode3.put c c1) = l at h
    rw [show toLine (cerMode3.put c c1) = cerMode3.cl (cerMode3.put c c1) from rfl,
      cerMode3.hGet] at h
    exact h.symm
  subst hput
  have hinv1 := hinv rfl
  rw [cerMode3.hGet] at hlp hinv1
  exact latched3_start kani kL3 kRuns kE kG hst hids hlt hev hod hix
    (notScanning_ended kE hse (Or.inl hlo) (by omega)) hlo hhi hd
    (by simpa only [fedOf, fedIn, hij'] using hfe) hg hc hc1 hck hcpu1 hcpu2 hdma hcopy
    hcinv hinv1 ⟨rfl, hlp⟩

/-- A later dot of mode 3, on the line's relation: it keeps the latches'
invariant, or, ending mode 3, leaves both sides' latches alike. -/
-- @assumes glue-memories-through-hooks
-- @assumes mode3-hooks-keep-pace
-- @assumes scan-outputs
theorem latch_mode3 (kani : KaniMode3Dot) (kL3 : KaniMode3Latches) (kRuns : KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) (kG : KaniGlue) (kD : KaniDrawn) (kLen : KaniLength)
    (kR : KaniDrawnRests)
    {n n' : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {o p : Bool} {os sf t}
    (hr : RL .mode3 n c) (hl : Latched3 n c) (hij : RDI i j) (hk : ¬ KDot n c i j)
    (hd : lineDotDL n i false = ok (o, n'))
    (hf : netFed (fedOf n) (fedIn n i) = ok (os, sf))
    (hc : cerStep c.loop (inC c j) = ok (p, t))
    (hcf : cerFullDot c j = ok (p, c')) (haft : afterM c p t c')
    (hq : Quiet c i) : if p then LatchedH n' c' else Latched3 n' c' := by
  have hr' := hr
  obtain ⟨hrel, -, hm⟩ := hr'
  have hm3 := m3_of hm
  have hcinv := m3_inv hrel hm
  have hf3 := hm
  unfold M3F at hf3
  obtain ⟨-, -, -, -, -, -, -, -, hse, hlo, hhi, -⟩ := hf3
  obtain ⟨hcpu1, hcpu2, hdma⟩ := hq
  have hscan := notScanning_ended kE hse (Or.inl hlo) (by omega)
  have hck : ¬ CerK (toLine c) (dotIn j) := fun h =>
    hk (Or.inr (Or.inr ⟨hm3, Or.inr h⟩))
  have hfk : ¬ FedK (fedOf n) c.loop (fedIn n i) (inC c j) := fun h => hk (Or.inr (Or.inl h))
  have hns : ¬ AtStart c.loop.pace.state := by
    obtain ⟨g, hg⟩ := hrel
    have hb := between_not_start (related_between hg)
    rintro (h | h) <;> rw [h] at hb <;> simp at hb
  have hdot := cerMode3.hDot c j hm3 (Or.inl hcinv)
  rw [hcf] at hdot
  obtain ⟨⟨d, c1⟩, hc1, hdot⟩ := bind_eq_ok hdot.symm
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hdot)
  obtain ⟨l, hl', hlp, hinv, -⟩ := haft
  have hput : l = c1 := by
    have h := congrArg cerMode3.cl hl'
    rw [cerMode3.hGet, cerMode3.hGet] at h
    exact h.symm
  subst hput
  rw [cerMode3.hGet] at hlp hinv
  cases d with
  | false =>
    exact latched3_step kani kL3 kRuns kE kG kLen hr hl hij hscan hhi hd hf hc hfk hc1 hck
      hcpu1 hcpu2 hdma hns (hinv rfl) ⟨rfl, hlp⟩
  | true =>
    have hf' := hf
    unfold netFed at hf'
    obtain ⟨⟨e, s'⟩, hfe, -⟩ := bind_eq_ok hf'
    have hij' : i.2.2 = j := hij
    obtain ⟨g, hg⟩ := hrel
    obtain ⟨l2, n2, kk⟩ := kani c.loop n.pipe g j (inC c j).2 e.1 e.2 hg
    obtain ⟨b, hgd⟩ := guard_ok kk
    have hgt : guard c.loop n.pipe j e.1 e.2 = ok true := by
      cases b
      · exact absurd ⟨e, s', hfe, by
          unfold DotK
          simp only [fedOf, fedIn, hij']
          exact hgd⟩ hfk
      · exact hgd
    exact latched3_end kani kL3 kE kD kLen kR hl hscan hlo hhi hd
      (by simpa only [fedOf, fedIn, hij'] using hfe) hgt hc hc1 hcpu1 hcpu2 hcinv rfl

end ceres_core.sketch.dmg.line
