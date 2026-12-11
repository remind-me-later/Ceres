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
open ceres_core.ppu.display.glue.scan (mode3_start_at line_of)
open ceres_core.ppu.display.glue.hblank (hblank_at)
open ceres_core.ppu.display.objects.relation (scan_ended fetch_read line_latches settle_out
  word_byte data_byte latch_word dma_phi OamArrays)
open ceres_core.mode3

/-- A dot OAM's latches are claimed through: both edges' CPU addresses off
OAM's page, and no DMA ceres's PPU sees. -/
def Quiet (c : CerFull) (i : LineIn) : Prop :=
  OffOam i.2.1.1.addr ∧ OffOam i.2.1.2.addr ∧ c.ppu.core.d.bus.dma_runs_next = false

/-- The CPU's side of an edge leaves OAM's latches closed: its address off
OAM's page, `rd` low (a write), or `clk_t4` high (a read's second dot). -/
def Closed (addr : U16) (bus : ppu.display.objects.relation.OamBus) : Prop :=
  OffOam addr ∨ bus.rd = false ∨ bus.clk_t4 = true

/-- Quiet but for CPU accesses that leave OAM's latches closed, and ceres's
PPU sees no DMA. HBlank's and VBlank's dots need no more. -/
def NoRead (c : CerFull) (i : LineIn) : Prop :=
  Closed i.2.1.1.addr i.1.1 ∧ Closed i.2.1.2.addr i.1.2 ∧ c.ppu.core.d.bus.dma_runs_next = false

theorem Quiet.noRead {c i} (h : Quiet c i) : NoRead c i :=
  ⟨Or.inl h.1, Or.inl h.2.1, h.2.2⟩

theorem offOam_div {a : U16} (h : OffOam a) : a.val / 256 ≠ 254 := by
  obtain ⟨i, hi, hne⟩ := h
  obtain ⟨j, hj, hjv, -⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.ShiftRight_IScalar_spec a (8#i32) (by scalar_tac)
      (by scalar_tac))
  obtain rfl : j = i := Result.ok_injective (hj.symm.trans hi)
  intro e
  have h8 : (8#i32).toNat = 8 := by rfl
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
  RL k n c ∧ (k = .start → StartLatched n c) ∧ (k = .scan ∨ k = .start)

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
    hRS := fun n c =>
      ⟨fun h => (m.hRS n c).1 h.1, fun h => ⟨(m.hRS n c).2 h, nofun, Or.inl rfl⟩⟩
    hN := fun n c i r hr => m.hN n c i r hr.1
    hC := fun n c i j t hr => m.hC n c i j t hr.1
    hEnd := fun n c s t p o c' hf ha he hse hbs hst =>
      ⟨m.hEnd n c s t p o c' hf ha he hse hbs hst,
        fun _ => scan_hEnd_latched hStart kS kTail hf ha he hbs hst, Or.inr rfl⟩ }

/-- A dot of the scan, with OAM's latches settled, but for the CPU on OAM at
its last dots (`ScanTailCpu`): the line stays related, and at mode 3's start
the latches are alike, whatever they held before. -/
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
    (hr : RL .scan n c) (hij : RDI i j) (hk : ¬ KDot n c i j) (hT : ¬ ScanTailCpu n i) :
    ∃ o n' c' k', lineDotDL n i false = ok (o, n') ∧ cerFullDot c j = ok (o, c') ∧
      RL k' n' c' ∧ (k' = .start → StartLatched n' c') ∧ (k' = .scan ∨ k' = .start) := by
  rcases ceres_core.sketch.dmg.scan_phase kStep kLead kTail kRest kF kX kSt
      (scanLatched kH kSG kMR kST hStart kS kTail) n c ⟨hr, nofun, Or.inl rfl⟩ i j hij with
    h | ⟨o, n1, p, c', hn, hcc, hop, k', hk1, hk2, hk3⟩
  · exact absurd h hk
  subst hop
  obtain ⟨hlo, hhi, -⟩ := rl_scan_h hr
  obtain ⟨n'', hd, hLI, hr'⟩ := latched_scan kFD kF kRest kX kSt hr hT hn hk1
  refine ⟨o, n'', c', k', hd, hcc, hr', fun hs => ?_, hk3⟩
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
    (fun e => hT ⟨by omega, by omega, Or.inl e⟩) (fun e => hT ⟨by omega, by omega, Or.inr e⟩)
    hn hk1
  obtain rfl : m = n'' := (Prod.mk.inj (Result.ok_injective (hdm.symm.trans hd))).2
  have hs := hk2 rfl
  unfold StartLatched at hs ⊢
  rw [e1, e2, e3]
  exact hs

/-! ### HBlank and VBlank

The scan ended and the pipeline at rest, a quiet dot reads OAM on neither
side: the latches stay. -/

/-- The pipeline at rest, or just stopped, rests past a rest dot's first
edge. -/
-- @assumes pipeline-rests
theorem pipe_rest_edge (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    {p : NetPipeline} (hp : ceres_core.rest.HRest p) {i1 : ceres_netlist.render_edge.EdgeInputs}
    (hc : i1.clk = true)
    (h1 : ceres_core.ppu.display.background.relation.rest.idle_inputs i1 = ok true) :
    ∃ p1, NetPipeline.edge p i1 = ok p1 ∧
      ceres_core.ppu.display.background.relation.rest.hblank_rest p1 = ok true := by
  rcases hp with hp | hp
  · exact ceres_core.rest.hblank_edge kH hp h1
  · obtain ⟨l, net, g, mixer, rising, falling, n1, hr, hd, hg, e1, e2⟩ := hp
    obtain ⟨m1, m2, m3, f1, f2, f3, hm3, -⟩ := ceres_core.rest.end_edges kEnd hr hd hg hc h1
    rw [e1] at f1
    cases Result.ok_injective f1
    rw [e2] at f2
    cases Result.ok_injective f2
    exact ⟨m3, f3, hm3⟩

/-- At rest the sprite fetch reads nothing. -/
theorem rest_fetch_read {p : NetPipeline}
    (h : ceres_core.ppu.display.background.relation.rest.hblank_rest p = ok true) :
    p.mode3 = false ∧ fetch_read p = ok false := by
  unfold ceres_core.ppu.display.background.relation.rest.hblank_rest at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  have hbt : b = true := by
    cases b
    · simp only [Bool.false_and] at h
      obtain ⟨_, -, h⟩ := bind_eq_ok h
      obtain ⟨_, -, h⟩ := bind_eq_ok h
      simp at h
    · rfl
  subst hbt
  unfold ceres_core.ppu.display.background.relation.rest.out_of_mode3 at hb
  simp only [Result.ok.injEq, Bool.and_eq_true] at hb
  have hm : p.mode3 = false := by
    simp at hb
    exact hb.1
  exact ⟨hm, by simp [fetch_read, hm, lift]⟩

/-- A latches' step with nothing read: the first latches keep their byte, the
second take it or keep theirs. Beside a DMA's run, no CPU read of OAM just
before. -/
theorem line_latches_rest {net : NetSide} {odd eb ob rd p ix h addr run bus oam r}
    (he : line_latches net odd eb ob rd p ix h addr run bus oam = ok r)
    (hs : net.scan.scanning = false) (hf : fetch_read p = ok false)
    (hc : Closed addr bus) (hrd : run = false ∨ rd = false) :
    ∃ pc, settle_out eb none pc = ok r.2.1.latches ∧ settle_out ob none pc = ok r.2.2 ∧
      (run = false → OffOam addr → ppu.display.objects.relation.fetch_hold p = ok false →
        pc = true) ∧ (OffOam addr → r.1 = false) := by
  obtain ⟨i, hi, -⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.ShiftRight_IScalar_spec addr (8#i32) (by scalar_tac) (by scalar_tac))
  unfold line_latches at he
  rw [hi, bind_ok] at he
  have hon : (decide (i = 254#u16) && bus.rd && decide (¬ bus.clk_t4 = true)) = false := by
    rcases hc with ⟨k, hk, hne⟩ | h | h
    · obtain rfl : k = i := Result.ok_injective (hk.symm.trans hi)
      simp [hne]
    · simp [h]
    · simp [h]
  have hglitch : ∀ b b' : Bool, (rd && b && run && b') = false := by
    intro b b'
    rcases hrd with h | h <;> simp [h]
  have hoff : OffOam addr → decide (i = 254#u16) = false := by
    rintro ⟨k, hk, hne⟩
    obtain rfl : k = i := Result.ok_injective (hk.symm.trans hi)
    simp [hne]
  simp only [hs, Bool.false_eq_true, ↓reduceIte, hf, bind_ok, hon, hglitch,
    Bool.or_false] at he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨phi, -, he⟩ := bind_eq_ok he
  obtain ⟨hold, hhold, he⟩ := bind_eq_ok he
  obtain ⟨nol, h1, he⟩ := bind_eq_ok he
  obtain ⟨o1, h2, he⟩ := bind_eq_ok he
  cases Result.ok_injective he
  refine ⟨_, h1, h2, fun hrun ho hh => ?_, fun ho => by simp [hoff ho]⟩
  obtain rfl := Result.ok_injective (hhold.symm.trans hh)
  simp [hoff ho, hrun]

/-- The netlist's OAM word `w` is ceres's: its two bytes. -/
theorem word_byte_copy {p : ppu.Ppu} {n : NetLine} (hc : OamCopy p n) {w : U8} (hw : w.val < 80)
    {y x : U8} (hy : ppu.display.glue.oam_byte p ⟨BitVec.ofNat 8 (2 * w.val)⟩ = ok y)
    (hx : ppu.display.glue.oam_byte p ⟨BitVec.ofNat 8 (2 * w.val + 1)⟩ = ok x) :
    word_byte (arraysOf n) w false = ok (some y) ∧
      word_byte (arraysOf n) w true = ok (some x) := by
  obtain ⟨k, hk, hkv, -⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.ShiftRight_IScalar_spec w (1#i32) (by scalar_tac) (by scalar_tac))
  have h1 : (1#i32).toNat = 1 := by rfl
  rw [h1, Nat.shiftRight_eq_div_pow] at hkv
  have hk40 : k.val < 40 := by omega
  have hcast : (UScalar.cast .Usize k).val = k.val :=
    UScalar.cast_val_mod_pow_greater_numBits_eq .Usize k (by simp [UScalarTy.numBits])
  have get : ∀ a : Std.Array U8 40#usize,
      Array.index_usize a (UScalar.cast .Usize k) = ok a.val[k.val]! := by
    intro a
    obtain ⟨v, hv, e⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec a (UScalar.cast .Usize k)
        (by simp only [Std.Array.length_eq, hcast]; scalar_tac))
    rw [hv, e]
    simp only [hcast]
    rw [getElem!_pos a.val k.val (by simp only [Std.Array.length_eq]; exact hk40)]
  obtain ⟨m, hm, hmv⟩ : ∃ m, w &&& 1#u8 = m ∧ m.val = w.val % 2 :=
    ⟨_, rfl, by simp [Nat.and_one_is_mod]⟩
  have h80 : ¬ w ≥ 80#u8 := by scalar_tac
  unfold word_byte
  simp only [h80, ↓reduceIte, hk, bind_ok, lift, hm]
  by_cases he : w.val % 2 = 0
  · have m0 : m = 0#u8 := UScalar.eq_of_val_eq (by rw [hmv, he]; rfl)
    have e0 : 2 * w.val = 4 * k.val := by omega
    rw [e0] at hy hx
    obtain rfl := Result.ok_injective (hy.symm.trans (hc.1.2 k.val hk40))
    obtain rfl := Result.ok_injective (hx.symm.trans (hc.1.1 k.val hk40))
    simp only [m0, ↓reduceIte, Bool.false_eq_true, get, bind_ok, arraysOf, and_self]
  · have m1 : m ≠ 0#u8 := fun h => he (by rw [← hmv, h]; rfl)
    have e2 : 2 * w.val = 4 * k.val + 2 := by omega
    have e3 : 4 * k.val + 2 + 1 = 4 * k.val + 3 := by omega
    rw [e2] at hy hx
    rw [e3] at hx
    obtain rfl := Result.ok_injective (hy.symm.trans (hc.2.1 k.val hk40).1)
    obtain rfl := Result.ok_injective (hx.symm.trans (hc.2.1 k.val hk40).2)
    simp only [m1, ↓reduceIte, Bool.false_eq_true, get, bind_ok, arraysOf, and_self]

/-- A rest edge on which the CPU reads OAM's byte `addr - FE00`: both pairs
of latches hold its word, the first at least. -/
theorem line_latches_read {net : NetSide} {odd eb ob rd p ix h addr bus oam r y x}
    (he : line_latches net odd eb ob rd p ix h addr false bus oam = ok r)
    (hs : net.scan.scanning = false) (hf : fetch_read p = ok false) (hm : p.mode3 = false)
    (hlo : 65024 ≤ addr.val) (hhi : addr.val < 65184) (hr : bus.rd = true)
    (hc : bus.clk_t4 = false)
    (hw : ∀ w : U8, w.val = (addr.val - 65024) / 2 →
      word_byte oam w false = ok (some y) ∧ word_byte oam w true = ok (some x)) :
    ceres_core.mode3.Holds r.2.1.latches y true ∧ ceres_core.mode3.Holds r.2.2 x true := by
  obtain ⟨i, hi, hiv, -⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.ShiftRight_IScalar_spec addr (8#i32) (by scalar_tac) (by scalar_tac))
  have h8 : (8#i32).toNat = 8 := by rfl
  rw [h8, Nat.shiftRight_eq_div_pow] at hiv
  have hfe : i = 254#u16 := UScalar.eq_of_val_eq (by
    have : (254#u16).val = 254 := rfl
    omega)
  have hcast : (UScalar.cast .U8 addr).val = addr.val - 65024 := by
    rw [UScalar.cast_val_eq]
    simp only [UScalarTy.numBits]
    omega
  obtain ⟨w, hwi, hwv, -⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.ShiftRight_IScalar_spec (UScalar.cast .U8 addr) (1#i32) (by scalar_tac)
      (by scalar_tac))
  have h1 : (1#i32).toNat = 1 := by rfl
  rw [h1, Nat.shiftRight_eq_div_pow, hcast] at hwv
  obtain ⟨wy, wx⟩ := hw w hwv
  have hword : latch_word false p.mode3 ix addr bus.dma_index = ok w := by
    unfold latch_word
    simp only [hm, Bool.false_eq_true, ↓reduceIte, lift, bind_ok, hwi]
  have hdata : ∀ odd' b, word_byte oam w odd' = ok (some b) →
      data_byte oam w false bus.source odd' = ok (some b) := by
    intro odd' b h
    unfold data_byte
    cases bus.source <;> simpa using h
  unfold line_latches at he
  rw [hi, bind_ok] at he
  simp only [hs, Bool.false_eq_true, ↓reduceIte, hf, bind_ok, hfe, hr, hc] at he
  obtain ⟨w', hw', he⟩ := bind_eq_ok he
  obtain rfl := Result.ok_injective (hw'.symm.trans hword)
  obtain ⟨ed, hed, he⟩ := bind_eq_ok he
  obtain ⟨od, hod, he⟩ := bind_eq_ok he
  simp [hdata false y wy] at hed
  simp [hdata true x wx] at hod
  subst hed hod
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨nol, h1, he⟩ := bind_eq_ok he
  obtain ⟨o1, h2, he⟩ := bind_eq_ok he
  cases Result.ok_injective he
  have set : ∀ {l l' : ceres_netlist.oam.NetOamLatches} {b pc},
      settle_out l (some b) pc = ok l' → ceres_core.mode3.Holds l' b true := by
    intro l l' b pc h
    cases pc <;> simp [settle_out] at h <;> subst h <;> exact ⟨rfl, nofun⟩
  exact ⟨set h1, set h2⟩

theorem holds_settle {l l' : ceres_netlist.oam.NetOamLatches} {b pc hold}
    (h : settle_out l none pc = ok l') (hh : ceres_core.mode3.Holds l b hold) :
    ceres_core.mode3.Holds l' b hold := by
  cases pc <;> simp [settle_out] at h <;> subst h
  · exact hh
  · exact ⟨hh.1, fun _ => hh.1⟩

/-- A dot with the scan ended and the pipeline at rest: what each edge's
settle does to OAM's latches, with the sprite fetch off, the dot does, the
CPU's read of OAM carried from edge to edge. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem net_rest_dot (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    {n n' : NetLine} {i : LineIn} {o r : Bool}
    {P0 P1 P2 : ceres_netlist.oam.NetOamLatches → ceres_netlist.oam.NetOamLatches → Bool → Prop}
    (hse : scan_ended n.side.scan = ok true) (hodd : n.h.val % 2 = 1)
    (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 903)
    (hp : ceres_core.rest.HRest n.pipe)
    (hd : lineDotDL n i r = ok (o, n'))
    (h1e : ∀ {net odd eb ob p ix h res},
      line_latches net odd eb ob n.reading p ix h i.2.1.1.addr r i.1.1 (arraysOf n) = ok res →
      net.scan.scanning = false → p.mode3 = false → fetch_read p = ok false →
      P0 eb ob n.reading → P1 res.2.1.latches res.2.2 res.1)
    (h2e : ∀ {net odd eb ob rd p ix h res},
      line_latches net odd eb ob rd p ix h i.2.1.2.addr r i.1.2 (arraysOf n) = ok res →
      net.scan.scanning = false → p.mode3 = false → fetch_read p = ok false →
      P1 eb ob rd → P2 res.2.1.latches res.2.2 res.1)
    (h0 : P0 n.side.latches n.odd n.reading) :
    P2 n'.side.latches n'.odd n'.reading ∧ n'.pipe.mode3 = false := by
  unfold lineDotDL at hd
  obtain ⟨n1, h1, hd⟩ := bind_eq_ok hd
  obtain ⟨e1, hE1, hd⟩ := bind_eq_ok hd
  obtain ⟨p1, hP1, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨r1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨q1, hq1, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨a, ha, hd⟩ := bind_eq_ok hd
  obtain ⟨n2, h2, hd⟩ := bind_eq_ok hd
  obtain ⟨e2, hE2, hd⟩ := bind_eq_ok hd
  obtain ⟨p2, hP2, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨r2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨q2, hq2, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  simp only [Result.ok.injEq, Prod.mk.injEq] at hd
  obtain ⟨-, rfl⟩ := hd
  -- the netlist's scan and pipeline over the two edges
  obtain ⟨s1, f1, hf1, hs1, hi1, hid1, hk1⟩ := ceres_core.rest.ended_edge (line := n.line) kE
    n.side.latches.second hse hlo (by omega) i.2.1.1
  obtain rfl : s1 = n1.scan := Result.ok_injective (hf1.symm.trans (net_edge_dma_scan_at h1))
  obtain rfl : f1 = e1 := Result.ok_injective (hi1.symm.trans hE1)
  obtain ⟨m1, hm1, r1'⟩ := pipe_rest_edge kEnd kH hp (hk1 hodd) hid1
  obtain rfl : m1 = p1 := Result.ok_injective (hm1.symm.trans hP1)
  obtain ⟨c1, -, c3⟩ := line_latches_store hq1
  have hav : a.val = n.h.val + 1 := by
    have : -1000 ≤ n.h.val := by rcases hlo with h | ⟨h, -⟩ <;> omega
    have := ceres_core.rest.add_val ha (by scalar_tac) (by scalar_tac)
    simpa using this
  obtain ⟨s2, f2, hf2, hs2, hi2, hid2, -⟩ := ceres_core.rest.ended_edge (line := n.line) (h := a) kE
    q1.2.1.latches.second hs1 (hlo.succ hav) (by omega) i.2.1.2
  have es2 := net_edge_dma_scan_at h2
  rw [c1] at es2
  obtain rfl : s2 = n2.scan := Result.ok_injective (hf2.symm.trans es2)
  obtain rfl : f2 = e2 := Result.ok_injective (hi2.symm.trans hE2)
  have r1x : ceres_core.ppu.display.background.relation.rest.hblank_rest
      { m1 with xs := r1.1 } = ok true := by
    rw [← r1']
    rfl
  obtain ⟨m2, hm2, r2'⟩ := ceres_core.rest.hblank_edge kH r1x hid2
  obtain rfl : m2 = p2 := Result.ok_injective (hm2.symm.trans hP2)
  -- the latches
  have off : ∀ sc : ceres_netlist.oam_scan.NetScan, scan_ended sc = ok true →
      sc.scanning = false := by
    intro sc h
    unfold scan_ended at h
    simp only [Result.ok.injEq, Bool.and_eq_true] at h
    simp only [decide_eq_true_eq] at h
    simp at h
    tauto
  have res : P2 q2.2.1.latches q2.2.2 q2.1 :=
    h2e hq2 (off _ hs2) (rest_fetch_read r2').1 (rest_fetch_read r2').2
      (h1e hq1 (off _ hs1) (rest_fetch_read r1').1
        (by rw [fetch_read_xs]; exact (rest_fetch_read r1').2) h0)
  have off3 : ({ m2 with xs := r2.1 } : NetPipeline).mode3 = false := (rest_fetch_read r2').1
  unfold endLine
  split <;> exact ⟨res, off3⟩

/-- A dot with the latches closed keeps them. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem net_rest_latches (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    {n n' : NetLine} {i : LineIn} {o : Bool} {y x hold}
    (hse : scan_ended n.side.scan = ok true) (hodd : n.h.val % 2 = 1)
    (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 903)
    (hp : ceres_core.rest.HRest n.pipe)
    (hc1 : Closed i.2.1.1.addr i.1.1) (hc2 : Closed i.2.1.2.addr i.1.2)
    (hd : lineDotDL n i false = ok (o, n'))
    (he : ceres_core.mode3.Holds n.side.latches y hold)
    (ho : ceres_core.mode3.Holds n.odd x hold) :
    (ceres_core.mode3.Holds n'.side.latches y hold ∧ ceres_core.mode3.Holds n'.odd x hold) ∧
      n'.pipe.mode3 = false := by
  let P := fun e o (_ : Bool) =>
    ceres_core.mode3.Holds e y hold ∧ ceres_core.mode3.Holds o x hold
  refine net_rest_dot (P0 := P) (P1 := P) (P2 := P) kE kEnd kH hse hodd hlo hhi hp hd ?_ ?_
    ⟨he, ho⟩
  · intro net odd eb ob p ix h res hq hs _ hf hP
    obtain ⟨_, a, b, -⟩ := line_latches_rest hq hs hf hc1 (Or.inl rfl)
    exact ⟨holds_settle a hP.1, holds_settle b hP.2⟩
  · intro net odd eb ob rd p ix h res hq hs _ hf hP
    obtain ⟨_, a, b, -⟩ := line_latches_rest hq hs hf hc2 (Or.inl rfl)
    exact ⟨holds_settle a hP.1, holds_settle b hP.2⟩

/-- HBlank's and VBlank's dots: the netlist's pipeline rests, and ceres's
dot keeps its latches. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem rest_facts (kHB : KaniHBlank) (kV : KaniVBlank) {k : Phase}
    (hk : k = .hblank ∨ k = .vblank) {n : NetLine} {c c' : CerFull} {j : U8} {p : Bool}
    (hr : RL k n c) (hcf : cerFullDot c j = ok (p, c')) :
    n.h.val % 2 = 1 ∧ ceres_core.rest.HRest n.pipe ∧
      ∃ p' ints', ppuDot c.ppu noInts = ok (p', ints') ∧ c'.ppu = p' ∧
        p'.core.d.oam_latches.y = c.ppu.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = c.ppu.core.d.oam_latches.x := by
  have hblank : hblank_at c.ppu = ok true → inScan c.mh = false →
      ∃ p' ints', ppuDot c.ppu noInts = ok (p', ints') ∧ c'.ppu = p' ∧
        p'.core.d.oam_latches.y = c.ppu.core.d.oam_latches.y ∧
        p'.core.d.oam_latches.x = c.ppu.core.d.oam_latches.x := by
    intro hb hin
    obtain ⟨p', ints', hd1, hdot, -⟩ := cer_hblank kHB j hin hb
    obtain ⟨p2, i2, hd2, -, -, hlat, -⟩ := hblank_dot kHB hb noInts
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hd1.symm.trans hd2))
    rw [hdot] at hcf
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
    exact ⟨_, _, hd1, rfl, hlat⟩
  rcases hk with rfl | rfl
  · obtain ⟨hp, hs, hmh, hb, -⟩ := hr
    refine ⟨hs.2.1, hp, hblank hb ?_⟩
    have hlo' := hs.2.2.1
    simp only [idleOf] at hlo'
    simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
    intro _
    rw [hmh]
    omega
  · obtain ⟨hp, hs, hmh, hvi, -, ⟨L, hL, -, hLy⟩, -⟩ := hr
    refine ⟨hs.2.1, hp, ?_⟩
    rcases hvi with hv | ⟨h153, h899, hb⟩
    · obtain ⟨p', ints', hd1, hdot, -⟩ :=
        cer_vblank kV j (vb_guard hs hmh hL hLy) hv
      obtain ⟨p2, i2, hd2, -, -, hlat, -⟩ := vblank_dot kV hv noInts
      obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hd1.symm.trans hd2))
      rw [hdot] at hcf
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
      exact ⟨_, _, hd1, rfl, hlat⟩
    · refine hblank hb ?_
      simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
      intro _
      rw [hmh]
      omega

/-- A quiet dot of HBlank or VBlank keeps the latches alike. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem latch_rest (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kHB : KaniHBlank) (kV : KaniVBlank)
    {k : Phase} (hk : k = .hblank ∨ k = .vblank)
    {n n' : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {o p : Bool}
    (hr : RL k n c) (hl : LatchedH n c)
    (hd : lineDotDL n i false = ok (o, n')) (hcf : cerFullDot c j = ok (p, c'))
    (hq : NoRead c i) : LatchedH n' c' ∧ n'.pipe.mode3 = false := by
  obtain ⟨y, x, hold, hlt, he, ho⟩ := hl
  obtain ⟨hse, hlo, hhi⟩ := rl_ended (by rcases hk with h | h <;> simp [h]) hr
  obtain ⟨hodd, hp, p', ints', -, hc', hy, hx⟩ := rest_facts kHB kV hk hr hcf
  obtain ⟨⟨a, b⟩, m⟩ := net_rest_latches kE kEnd kH hse hodd hlo hhi hp hq.1 hq.2.1 hd he ho
  refine ⟨⟨y, x, hold, ?_, a, b⟩, m⟩
  unfold ppu.display.glue.latches_of at hlt ⊢
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hlt ⊢
  rw [hc', hy, hx]
  exact hlt

/-- A dot of HBlank or VBlank on whose second edge the CPU reads OAM, with
ceres's latches holding the word read: both sides' alike. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem latch_rest_read (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kHB : KaniHBlank) (kV : KaniVBlank)
    {k : Phase} (hk : k = .hblank ∨ k = .vblank)
    {n n' : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {o p : Bool} {y x : U8}
    (hr : RL k n c) (hcopy : OamCopy c.ppu n)
    (hlo : 65024 ≤ i.2.1.2.addr.val) (hhi : i.2.1.2.addr.val < 65184)
    (hrd : i.1.2.rd = true) (hclk : i.1.2.clk_t4 = false)
    (hlt : ppu.display.glue.latches_of c.ppu = ok (y, x))
    (hy : ppu.display.glue.oam_byte c.ppu
      ⟨BitVec.ofNat 8 (2 * ((i.2.1.2.addr.val - 65024) / 2))⟩ = ok y)
    (hx : ppu.display.glue.oam_byte c.ppu
      ⟨BitVec.ofNat 8 (2 * ((i.2.1.2.addr.val - 65024) / 2) + 1)⟩ = ok x)
    (hd : lineDotDL n i false = ok (o, n')) (hcf : cerFullDot c j = ok (p, c')) :
    LatchedH n' c' ∧ n'.pipe.mode3 = false := by
  obtain ⟨hse, hlo', hhi'⟩ := rl_ended (by rcases hk with h | h <;> simp [h]) hr
  obtain ⟨hodd, hp, p', ints', -, hc', ey, ex⟩ := rest_facts kHB kV hk hr hcf
  let P := fun e o (_ : Bool) =>
    ceres_core.mode3.Holds e y true ∧ ceres_core.mode3.Holds o x true
  have net := net_rest_dot (P0 := fun _ _ _ => True) (P1 := fun _ _ _ => True) (P2 := P) kE kEnd kH
    hse hodd hlo' hhi' hp hd (fun _ _ _ _ _ => trivial) (by
      intro net odd eb ob rd p ix h res hq hs hm hf _
      refine line_latches_read hq hs hf hm hlo hhi hrd hclk ?_
      intro w hw
      exact word_byte_copy hcopy (by omega) (by rw [hw]; exact hy) (by rw [hw]; exact hx))
    trivial
  obtain ⟨⟨a, b⟩, m⟩ := net
  refine ⟨⟨y, x, true, ?_, a, b⟩, m⟩
  unfold ppu.display.glue.latches_of at hlt ⊢
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hlt ⊢
  rw [hc', ey, ex]
  exact hlt

/-! ### Any dot

The latches' invariant beside the line's relation, whatever the phases a dot
goes from and to. -/

/-- The latches' invariant, by the line's phase. -/
def LatchOk : Phase → NetLine → CerFull → Prop
  | .scan, n, c => n.h.val = -7 → LatchedH n c
  | .start, n, c => StartLatched n c
  | .mode3, n, c => Latched3 n c
  | .hblank, n, c => LatchedH n c
  | .vblank, n, c => LatchedH n c
  | .off, _, _ => True
  | .first, _, _ => True

/-- The latched dot is two half dots on, or at the next line's start. -/
theorem latchedDot_h {n n' : NetLine} {i : LineIn} {r o : Bool}
    (hd : lineDotDL n i r = ok (o, n')) (h1 : -1000 ≤ n.h.val) (h2 : n.h.val ≤ 1000) :
    n'.h.val = if n.h.val = 903 then -7 else n.h.val + 2 := by
  unfold lineDotDL at hd
  iterate 8 obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  iterate 9 obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨b, hb, hd⟩ := bind_eq_ok hd
  simp only [Result.ok.injEq, Prod.mk.injEq] at hd
  obtain ⟨-, rfl⟩ := hd
  have hbv : b.val = n.h.val + 2 := by
    have := ceres_core.rest.add_val hb (by scalar_tac) (by scalar_tac)
    simpa using this
  unfold endLine
  split
  · rename_i h
    have : b.val = 905 := by
      simp only at h
      rw [h]
      rfl
    have e : n.h.val = 903 := by omega
    simp [e]
  · rename_i h
    have : b.val ≠ 905 := fun e => h (IScalar.eq_of_val_eq (by simpa using e))
    have e : n.h.val ≠ 903 := by omega
    simp only [e, ↓reduceIte]
    exact hbv

/-- Mode 3's first state and the rest: ceres's PPU in mode 3's states, past
the scan. -/
theorem rl_m3_phase {k : Phase} (hk : k = .start ∨ k = .mode3) {n : NetLine} {c : CerFull}
    (hr : RL k n c) : m3State c.ppu.pace.state = true ∧ 163 ≤ n.h.val ∧ n.h.val ≤ 873 := by
  have hf : M3F n c := by rcases hk with rfl | rfl <;> exact hr.2.2
  unfold M3F at hf
  exact ⟨hf.2.1, hf.2.2.2.2.2.2.2.2.2.1, hf.2.2.2.2.2.2.2.2.2.2.1⟩

/-- Mode 3's first dot starts from a netlist whose mode 3 latch is set. -/
theorem starting_mode3 {net : NetPipeline} {l : Mode3Loop} (h : Starting net l) :
    net.mode3 = true := by
  unfold Starting ppu.display.background.relation.start_before at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨b1, -, h⟩ := bind_eq_ok h
  split at h
  · obtain ⟨⟨s, b2⟩, -, h⟩ := bind_eq_ok h
    obtain ⟨b3, -, h⟩ := bind_eq_ok h
    obtain ⟨b4, -, h⟩ := bind_eq_ok h
    obtain ⟨np, hnp, h⟩ := bind_eq_ok h
    obtain ⟨b5, heq, h⟩ := bind_eq_ok h
    iterate 5 obtain ⟨_, -, h⟩ := bind_eq_ok h
    have h' := Result.ok_injective h
    rw [Bool.and_eq_true] at h'
    replace h' := h'.1
    rw [Bool.and_eq_true] at h'
    replace h' := h'.1
    rw [Bool.and_eq_true] at h'
    replace h' := h'.1
    rw [Bool.and_eq_true] at h'
    replace h' := h'.1
    rw [Bool.and_eq_true] at h'
    replace h' := h'.1
    rw [Bool.and_eq_true] at h'
    have hb5 : b5 = true := h'.2
    subst hb5
    unfold ceres_netlist.render_edge.NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq at heq
    by_cases hm : net.mode3 = np.mode3
    · unfold ppu.display.background.relation.pipeline.before_start at hnp
      obtain ⟨_, -, hnp⟩ := bind_eq_ok hnp
      cases Result.ok_injective hnp
      exact hm
    · rw [ite_eq_right hm] at heq
      cases Result.ok_injective heq
  · simp at h

/-- HBlank's and VBlank's: ceres's PPU out of mode 3's states. -/
theorem rl_rest_phase {k : Phase} (hk : k = .hblank ∨ k = .vblank) {n : NetLine} {c : CerFull}
    (hr : RL k n c) : m3State c.ppu.pace.state = false := by
  rcases hk with rfl | rfl
  · exact hblank_not_m3 hr.2.2.2.1
  · rcases hr.2.2.2.1 with h | ⟨-, -, h⟩
    · exact vblank_not_m3 h
    · exact hblank_not_m3 h

/-- Between two dots of mode 3, ceres's PPU is in mode 3's states. -/
theorem m3_of_inv {n : NetLine} {c : CerFull} {l : ceres_core.glue.CerLine}
    (hI : CerInv (cerMode3.cl (cerMode3.put c l))) (hl : Latched3 n (cerMode3.put c l))
    {t : Mode3Loop} (_ht : (cerMode3.cl (cerMode3.put c l)).loop = t) :
    m3State (cerMode3.put c l).ppu.pace.state = true := by
  obtain ⟨_, g, _, _, _, hg, -⟩ := hl
  rw [cerMode3.hGet] at hI
  have hsl := inv_sleep hI
  have hg' : ppu.display.background.relation.related l.loop n.pipe g = ok true := by
    simpa only [cerMode3] using hg
  show m3State l.ppu.pace.state = true
  rw [hsl.1]
  exact between_m3 (related_between hg')

/-- Past a mode 3 dot that goes on, whatever phase the state is read as. -/
theorem latchOk_of_latched3 {k : Phase} {n : NetLine} {c : CerFull} (hl : Latched3 n c)
    (hm : m3State c.ppu.pace.state = true) (hh : 163 ≤ n.h.val) (hr : RL k n c) :
    LatchOk k n c := by
  have hrel : ∃ g, ppu.display.background.relation.related c.loop n.pipe g = ok true := by
    obtain ⟨_, g, _, _, _, h, -⟩ := hl
    exact ⟨g, h⟩
  cases k with
  | scan => exact fun h => absurd h (by omega)
  | off => trivial
  | first => trivial
  | mode3 => exact hl
  | start =>
    obtain ⟨g, hg⟩ := hrel
    have hat := start_before_at hr.1
    have hb := between_not_start (related_between hg)
    rcases hat with h | h <;> rw [h] at hb <;> simp at hb
  | hblank =>
    rw [rl_rest_phase (Or.inl rfl) hr] at hm
    simp at hm
  | vblank =>
    rw [rl_rest_phase (Or.inr rfl) hr] at hm
    simp at hm

/-- Past a dot that leaves ceres's PPU out of mode 3, the latches alike. -/
theorem latchOk_of_latchedH {k : Phase} {n : NetLine} {c : CerFull} (hl : LatchedH n c)
    (hm : m3State c.ppu.pace.state = false) (hr : RL k n c) : LatchOk k n c := by
  cases k with
  | scan => exact fun _ => hl
  | off => trivial
  | first => trivial
  | hblank => exact hl
  | vblank => exact hl
  | start =>
    rw [(rl_m3_phase (Or.inl rfl) hr).1] at hm
    simp at hm
  | mode3 =>
    rw [(rl_m3_phase (Or.inr rfl) hr).1] at hm
    simp at hm

/-- The CPU and DMA a dot of the phase takes: in HBlank and VBlank no read of
OAM, elsewhere the CPU off OAM's page altogether. -/
def QuietIn : Phase → CerFull → LineIn → Prop
  | .hblank, c, i => NoRead c i
  | .vblank, c, i => NoRead c i
  | .scan, _, _ => True
  | _, c, i => Quiet c i

theorem Quiet.in {c i} (k : Phase) (h : Quiet c i) : QuietIn k c i := by
  cases k <;> first | exact h | exact h.noRead | trivial

/-- Any quiet dot of the line, with OAM's latches settled, keeps the latches'
invariant into whatever phase it reaches, and the sprite indices OAM's. -/
-- @assumes glue-memories-through-hooks
-- @assumes mode3-hooks-keep-pace
-- @assumes mapping-mode3-start
-- @assumes scan-first-dot-latches-only
-- @assumes vblank-present-frame
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem latch_step (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kSt : ceres_core.rest.KaniStoreEdge)
    (kFD : ceres_core.scan.KaniFirstDot) (kHB : KaniHBlank) (kSG : KaniScanGlue)
    (kMR : KaniModelReads) (kST : ceres_core.glue.KaniScanTail) (hStart : StartMap)
    (kS : KaniStartHoldsIds) (kStart : KaniMode3Start) (kL3S : KaniMode3LatchesStart)
    (kani : KaniMode3Dot) (kL3 : KaniMode3Latches) (kRuns : KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) (kG : KaniGlue) (kD : KaniDrawn) (kLen : KaniLength)
    (kR : KaniDrawnRests) (kEnd : ceres_core.rest.KaniRestEnd) (kFL : KaniFirstLength)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank)
    {k k' : Phase} {n n' : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {o : Bool}
    (hr : RL k n c) (hl : LatchOk k n c) (hix : IndexOk n) (hij : RDI i j)
    (hk : ¬ KDot n c i j) (hq : QuietIn k c i) (hT : k = .scan → ¬ ScanTailCpu n i)
    (hd : lineDotDL n i false = ok (o, n')) (hcf : cerFullDot c j = ok (o, c'))
    (hr' : RL k' n' c') : LatchOk k' n' c' ∧ IndexOk n' := by
  refine ⟨?_, lineDotDL_index hd hix⟩
  have hoff : k' = .off ∨ k' = .first → LatchOk k' n' c' := by
    rintro (rfl | rfl) <;> trivial
  cases k with
  | off => exact hr.elim
  | first => exact hr.elim
  | scan =>
    obtain ⟨o2, n2, c2, k2, hd2, hc2, hr2, hs2, hk2⟩ := latch_scan kStep kLead kTail kRest kF
      kX kSt kFD kHB kSG kMR kST hStart kS hr hij hk (hT rfl)
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (hd.symm.trans hd2))
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hcf.symm.trans hc2))
    obtain ⟨hlo, hhi, -⟩ := rl_scan_h hr
    have hh := latchedDot_h hd (by omega) (by omega)
    have h903 : n.h.val ≠ 903 := by omega
    simp only [h903, ↓reduceIte] at hh
    have h7 : n'.h.val ≠ -7 := by omega
    rcases hk2 with rfl | rfl
    · -- still in the scan
      have h161 := (rl_scan_h hr2).2.1
      cases k' with
      | scan => exact fun h => absurd h h7
      | off => trivial
      | first => trivial
      | start => exact absurd (rl_m3_phase (Or.inl rfl) hr').2.1 (by omega)
      | mode3 => exact absurd (rl_m3_phase (Or.inr rfl) hr').2.1 (by omega)
      | hblank =>
        have := hr'.2.1.2.2.1
        simp only [idleOf] at this
        omega
      | vblank =>
        have hly := hr2.2.1.2
        have hv := hr'.2.1.2.2.2
        simp only [idleOf] at hv
        rcases hv with ⟨-, h⟩ | ⟨h, -⟩
        · omega
        · scalar_tac
    · -- mode 3's start
      have hs := hs2 rfl
      have h163 := (rl_m3_phase (Or.inl rfl) hr2).2.1
      have hm := (rl_m3_phase (Or.inl rfl) hr2).1
      cases k' with
      | scan => exact fun h => absurd h h7
      | off => trivial
      | first => trivial
      | start => exact hs
      | mode3 =>
        obtain ⟨g, hg⟩ := hr'.1
        have hat := start_before_at hr2.1
        have hb := between_not_start (related_between hg)
        rcases hat with h | h <;> rw [h] at hb <;> simp at hb
      | hblank =>
        rw [rl_rest_phase (Or.inl rfl) hr'] at hm
        simp at hm
      | vblank =>
        rw [rl_rest_phase (Or.inr rfl) hr'] at hm
        simp at hm
  | hblank =>
    obtain ⟨a, m⟩ := latch_rest kE kEnd kH kHB kV (Or.inl rfl) hr hl hd hcf hq
    cases k' with
    | scan => exact fun _ => a
    | hblank => exact a
    | vblank => exact a
    | off => trivial
    | first => trivial
    | start =>
      have h1 : n'.pipe.mode3 = true := starting_mode3 hr'.1
      rw [m] at h1
      simp at h1
    | mode3 =>
      obtain ⟨g, hg⟩ := hr'.1
      have h1 : n'.pipe.mode3 = true := related_mode3 kRuns hg
      rw [m] at h1
      simp at h1
  | vblank =>
    obtain ⟨a, m⟩ := latch_rest kE kEnd kH kHB kV (Or.inr rfl) hr hl hd hcf hq
    cases k' with
    | scan => exact fun _ => a
    | hblank => exact a
    | vblank => exact a
    | off => trivial
    | first => trivial
    | start =>
      have h1 : n'.pipe.mode3 = true := starting_mode3 hr'.1
      rw [m] at h1
      simp at h1
    | mode3 =>
      obtain ⟨g, hg⟩ := hr'.1
      have h1 : n'.pipe.mode3 = true := related_mode3 kRuns hg
      rw [m] at h1
      simp at h1
  | start =>
    have hr0 := hr
    obtain ⟨hst, hsi, hf⟩ := hr
    have h1 := (rl_m3_phase (Or.inl rfl) hr0)
    have hh := latchedDot_h hd (by omega) (by omega)
    have h903 : n.h.val ≠ 903 := by omega
    simp only [h903, ↓reduceIte] at hh
    rcases mode3_start_fed_steps kStart kE (fedOf n) c.loop ⟨hst, hsi.1, hsi.2⟩ (fedIn n i)
        (inC c j) hij with h | ⟨os, sf, p, t, hfed, hc, -⟩
    · exact absurd (Or.inl h) hk
    rcases m3_hCs kG kLen kFL j hr0 hc with h | ⟨c2, hc2, haft⟩
    · exact absurd (h i) hk
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (hc2.symm.trans hcf))
    have hp : p = false := by
      unfold cerStart at hc
      obtain ⟨_, -, hc⟩ := bind_eq_ok hc
      exact (Prod.mk.inj (Result.ok_injective hc)).1.symm
    have hl3 := latch_start kStart kL3S kRuns kE kG hr0 hl hix hij hk hd hfed hc hc2 haft hq
    obtain ⟨l, rfl, ⟨hlt, hinv, -⟩⟩ := haft
    have hI := hinv hp
    exact latchOk_of_latched3 hl3 (m3_of_inv hI hl3 hlt) (by omega) hr'
  | mode3 =>
    have hr0 := hr
    obtain ⟨hrel, hsi, hf⟩ := hr
    have h1 := (rl_m3_phase (Or.inr rfl) hr0)
    have hh := latchedDot_h hd (by omega) (by omega)
    have h903 : n.h.val ≠ 903 := by omega
    simp only [h903, ↓reduceIte] at hh
    obtain ⟨g, hg⟩ := hrel
    rcases mode3_fed_steps kani kE (fedOf n) c.loop
        ⟨⟨g, hg⟩, hsi, by simp only [fedOf]; omega⟩ (fedIn n i) (inC c j) hij with
      h | ⟨os, sf, p, t, hfed, hc, -⟩
    · exact absurd (Or.inr (Or.inl h)) hk
    rcases m3_hC kani kG kD kLen kR j hr0 hc with h | ⟨c2, hc2, haft⟩
    · exact absurd (h i) hk
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (hc2.symm.trans hcf))
    have hl3 := latch_mode3 kani kL3 kRuns kE kG kD kLen kR hr0 hl hij hk hd hfed hc hc2 haft hq
    obtain ⟨l, rfl, ⟨hlt, hinv, -, -, -, hend⟩⟩ := haft
    cases p with
    | false =>
      simp only [Bool.false_eq_true, ↓reduceIte] at hl3
      exact latchOk_of_latched3 hl3 (m3_of_inv (hinv rfl) hl3 hlt) (by omega) hr'
    | true =>
      simp only [↓reduceIte] at hl3
      refine latchOk_of_latchedH hl3 ?_ hr'
      rcases (hend rfl).1 with ⟨-, h⟩ | ⟨-, h⟩
      · exact vblank_not_m3 (by rwa [cerMode3.hGet] at h)
      · exact hblank_not_m3 (by rwa [cerMode3.hGet] at h)

end ceres_core.sketch.dmg.line
