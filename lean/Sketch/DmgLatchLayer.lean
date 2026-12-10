import Sketch.DmgMode3Latches
import Sketch.DmgStartLatches
import Sketch.DmgLatched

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
open ceres_core.ppu.display.glue.scan (mode3_start_at)
open ceres_core.mode3

/-- A dot OAM's latches are claimed through: both edges' CPU addresses off
OAM's page, and no DMA ceres's PPU sees. -/
def Quiet (c : CerFull) (i : LineIn) : Prop :=
  OffOam i.2.1.1.addr ∧ OffOam i.2.1.2.addr ∧ c.ppu.core.d.bus.dma_runs_next = false

theorem offOam_div {a : U16} (h : OffOam a) : a.val / 256 ≠ 254 := by
  obtain ⟨i, hi, hne⟩ := h
  obtain ⟨j, hj, hjv, -⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.ShiftRight_IScalar_spec a (8#i32) (by scalar_tac)
      (by first | scalar_tac | simp [UScalarTy.numBits] | decide))
  obtain rfl : j = i := Result.ok_injective (hj.symm.trans hi)
  intro e
  have h8 : (8#i32).toNat = 8 := by first | rfl | decide | simp
  rw [h8, Nat.shiftRight_eq_div_pow] at hjv
  exact hne (UScalar.eq_of_val_eq (by rw [hjv]; exact e))

/-- Before mode 3's first dot: the store holding ceres's objects, both sides'
latches the same Y and X (`start_latches`). -/
def StartLatched (n : NetLine) (c : CerFull) : Prop :=
  (∃ y x, ppu.display.glue.latches_of c.ppu = ok (y, x) ∧
    (n.side.latches.first = y ∧ n.side.latches.second = y) ∧
    (n.odd.first = x ∧ n.odd.second = x)) ∧
  ids_at_rest c.loop n.pipe n.side.slots = ok true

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
    (hr : RL .start n c) (hl : StartLatched n c) (hix : IndexOk n) (hij : RDI i j) (hk : ¬ KDot n c i j)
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
  obtain ⟨⟨y, x, hlt, hev, hod⟩, hids⟩ := hl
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
  exact latched3_start kani kL3 kRuns kE kG hst hids hlt hev hod hix.1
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

/-! ### The scan

Its dots claim nothing of the latches until its last, which reaches mode 3's
start with both sides' alike (`start_latches`). The scan's blocks hold them
there as they hold the line's relation (`scanLatched`). -/

/-- The line's relation, mode 3's start with the latches alike. -/
def RLStart (k : Phase) (n : NetLine) (c : CerFull) : Prop :=
  RL k n c ∧ (k = .start → StartLatched n c)

/-- The scan's end leaves the latches alike: `scan_hEnd`'s facts give
`start_latches` its own. -/
-- @assumes mapping-mode3-start
theorem scan_hEnd_latched (hStart : StartMap) (kS : KaniStartHoldsIds)
    (kTail : ceres_core.scan.KaniScanTail) {n : NetLine} {c : CerFull} {s t p o c'}
    (hf : ScanF n c) (ha : afterS c t c') (he : ceres_core.scan.ScanEnd n.line s t)
    (hbs : ∃ q, ppu.display.background.relation.pipeline.before_start p = ok q ∧
      ceres_netlist.render_edge.NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq p q = ok true)
    (hst : ceres_core.rest.StoreAt n.oamX s p o) :
    StartLatched (setOdd (setPipe (setScanSide n s) p) o) c' := by
  obtain ⟨-, -, -, hox⟩ := hf
  obtain ⟨hmod, hmh, -, hok, hp', hg'⟩ := ha
  have h163 : s.2.val = 163 := he.2.1
  have hc163 : c'.mh.val = 163 := by rw [hmh, ← he.1]; exact h163
  have hp5 : mode3_start_at c'.ppu c'.model = ok true ∧ loop_of c'.ppu = ok c'.loop := by
    rcases hp' with ⟨h, -⟩ | ⟨h, -⟩ | ⟨-, h, -⟩ | ⟨-, h, -⟩ | ⟨-, h⟩
    · omega
    · omega
    · omega
    · omega
    · exact ⟨h.1, h.2.1⟩
  obtain ⟨hm3, hlp⟩ := hp5
  have hox' := hox.kept hok
  have hst' := hst
  obtain ⟨hp, hpv, -⟩ := hst'
  have hs : Starting p c'.loop := hStart n.line s t p o n.oamX c'.ppu c'.loop he hbs hst
    (hmod ▸ hm3) hlp hox'.1.1 (hmod ▸ hg' (by omega))
  obtain ⟨hids, hy, hx, hf1, hf2, ho1, ho2⟩ :=
    start_latches kS kTail he hs hst (hmod ▸ hm3) hlp hox'.1.1 (hmod ▸ hg' (by omega))
  refine ⟨⟨t.1.latches.y, n.oamX.val[39]'(by simp), ?_, ⟨hf1, hf2⟩, ho1, ho2⟩, hids⟩
  unfold ppu.display.glue.latches_of
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rw [hy, hx]

/-- The scan's blocks, mode 3's start with the latches alike. -/
-- @assumes glue-memories-through-hooks
-- @assumes mapping-mode3-start
noncomputable def scanLatched (kH : KaniHBlank) (kSG : KaniScanGlue) (kMR : KaniModelReads)
    (kST : ceres_core.glue.KaniScanTail) (hStart : StartMap) (kS : KaniStartHoldsIds)
    (kTail : ceres_core.scan.KaniScanTail) :
    ScanInLine lineDot cerFullDot RDI KDot RLStart :=
  let m := scanInLine kH kSG kMR kST hStart
  { m with
    hRS := fun n c => ⟨fun h => (m.hRS n c).1 h.1, fun h => ⟨(m.hRS n c).2 h, nofun⟩⟩
    hN := fun n c i r hr => m.hN n c i r hr.1
    hC := fun n c i j t hr => m.hC n c i j t hr.1
    hEnd := fun n c s t p o c' hf ha he hse hbs hst =>
      ⟨m.hEnd n c s t p o c' hf ha he hse hbs hst,
        fun _ => scan_hEnd_latched hStart kS kTail hf ha he hbs hst⟩ }

/-- A quiet dot of the scan, with OAM's latches settled: the line stays
related, and at mode 3's start the latches are alike. -/
-- @assumes scan-first-dot-latches-only
-- @assumes mapping-mode3-start
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem latch_scan (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kSt : ceres_core.rest.KaniStoreEdge)
    (kFD : ceres_core.scan.KaniFirstDot) (kH : KaniHBlank) (kSG : KaniScanGlue)
    (kMR : KaniModelReads) (kST : ceres_core.glue.KaniScanTail) (hStart : StartMap)
    (kS : KaniStartHoldsIds) {n : NetLine} {c : CerFull} {i : LineIn} {j : U8}
    (hr : RL .scan n c) (hij : RDI i j) (hk : ¬ KDot n c i j) (hq : Quiet c i) :
    ∃ o n' c' k', lineDotDL n i false = ok (o, n') ∧ cerFullDot c j = ok (o, c') ∧
      RL k' n' c' ∧ (k' = .start → StartLatched n' c') := by
  rcases ceres_core.sketch.dmg.scan_phase kStep kLead kTail kRest kF kX kSt
      (scanLatched kH kSG kMR kST hStart kS kTail) n c ⟨hr, nofun⟩ i j hij with
    h | ⟨o, n1, p, c', hn, hcc, hop, k', hk1, hk2⟩
  · exact absurd h hk
  subst hop
  obtain ⟨hlo, hhi, -⟩ := rl_scan_h hr
  have hT : ¬ ScanTailCpu n i := by
    rintro ⟨-, -, h | h⟩
    · exact offOam_div hq.1 h
    · exact offOam_div hq.2.1 h
  obtain ⟨n'', hd, hLI, hr'⟩ := latched_scan kFD kF kRest kX kSt hr hT hn hk1
  refine ⟨o, n'', c', k', hd, hcc, hr', fun hs => ?_⟩
  subst hs
  have h163 : 163 ≤ n1.h.val := by
    have h := hk1.2.2
    unfold M3F at h
    exact h.2.2.2.2.2.2.2.2.2.1
  have hh : n1.h.val = n.h.val + 2 := by
    obtain ⟨m, rfl, hl, -, -⟩ := lineDot_store hn
    have hm : m.h.val = n.h.val + 2 := lineStore_h hl
    rw [endLine_of_ne (by omega)]
    exact hm
  have h161 : n.h.val = 161 := by omega
  obtain ⟨m, hdm, -, -, e1, e2, e3⟩ := latched_tail kF kRest kX kSt (by omega) hhi hr
    (offOam_div hq.1) (offOam_div hq.2.1) hn hk1
  obtain rfl : m = n'' := (Prod.mk.inj (Result.ok_injective (hdm.symm.trans hd))).2
  have hs := hk2 rfl
  unfold StartLatched at hs ⊢
  rw [e1, e2, e3]
  exact hs

end ceres_core.sketch.dmg.line
