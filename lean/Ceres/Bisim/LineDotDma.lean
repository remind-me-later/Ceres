import Ceres.Bisim.LineDot
import Ceres.Bisim.Length
import Ceres.Bisim.ScanDotsDma
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# The line's dot beside the OAM DMA's run

The netlist's scan edge and the store's beside an OAM DMA (`net_edge_dma`,
`store_edge_dma`) take its run and clock. With the DMA off they are the
plain edges (`net_edge_dma_off`, `store_edge_dma_off`): OAM's latches
precharge whatever the DMA's clock is.
-/

namespace ceres_core.linedot
open ppu.display.objects.relation

/-- OAM's latches with the DMA off: its clock does not matter. -/
theorem settle_off (l : ceres_netlist.oam.NetOamLatches) (s w o p : Bool) (y : U8) :
    ceres_netlist.oam.NetOamLatches.settle l
        { scanning := s, run := false, dma_phi := p, wuvu := w, wosu := o, fetch_read := false,
          fetch_hold := false } y =
      ceres_netlist.oam.NetOamLatches.settle l
        { scanning := s, run := false, dma_phi := false, wuvu := w, wosu := o,
          fetch_read := false, fetch_hold := false } y := by
  simp [ceres_netlist.oam.NetOamLatches.settle, ceres_netlist.oam.OamInputs.latch_open,
    ceres_netlist.oam.OamInputs.precharge, ceres_netlist.oam.OamInputs.mode2]

/-- The DMA's clock at an edge of the line. -/
theorem dma_phi_ok (h : I32) (hb : h.val ≤ 10000) : ∃ b, dma_phi h = ok b := by
  obtain ⟨i, hi, -⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.add_spec (x := h) (y := 3#i32) (by scalar_tac) (by scalar_tac))
  unfold dma_phi
  simp only [hi, bind_ok, lift]
  exact ⟨_, rfl⟩

/-- The scan's edge with the DMA off is the plain one. -/
theorem net_edge_dma_off (n : NetSide) (h : I32) (line : Line) (y : U8) (hb : h.val ≤ 10000) :
    net_edge_dma n h line y false = net_edge n h line y := by
  obtain ⟨b, hp⟩ := dma_phi_ok h hb
  unfold net_edge_dma net_edge
  simp only [hp, bind_ok, settle_off]

/-- The store's edge with the DMA off is the plain one. -/
theorem store_edge_dma_off (xs : Array U8 10#usize) (odd : ceres_netlist.oam.NetOamLatches)
    (n : NetSide) (h : I32) (line : Line) (x : U8) (hb : h.val ≤ 10000) :
    store_edge_dma xs odd n h line x false = store_edge xs odd n h line x := by
  obtain ⟨b, hp⟩ := dma_phi_ok h hb
  unfold store_edge_dma store_edge scan_oam_inputs_dma scan_oam_inputs
  cases hw : wuvu h <;> cases ho : wosu h <;> simp [hp, settle_off]

/-- The edge's last step, a save or none, leaves the scan and the sprite
scanned as they were. -/
theorem save_tail {ns : ceres_netlist.oam_scan.NetScan} {nol : ceres_netlist.oam.NetOamLatches}
    {i2 : U8} {slots : Array (Option U8) 10#usize} {o : Option U8} {n' : NetSide}
    (h : (match o with
      | none => ok { scan := ns, latches := nol, scanned := i2, slots := slots }
      | some slot => do
        let i3 ← lift (UScalar.cast UScalarTy.Usize slot)
        let a ← slots.update i3 (some i2)
        ok ({ scan := ns, latches := nol, scanned := i2, slots := a } : NetSide)) = ok n') :
    n'.scan = ns ∧ n'.scanned = i2 := by
  cases o with
  | none =>
    simp only [Result.ok.injEq] at h
    subst h; exact ⟨rfl, rfl⟩
  | some _ =>
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    simp only [Result.ok.injEq] at h
    subst h; exact ⟨rfl, rfl⟩

/-- The scan's edge beside the DMA leaves the scan's flip-flops as the plain
edge does: only OAM's latches and the slots they save into see the DMA. -/
theorem net_edge_dma_scan {n n1 n2 : NetSide} {h : I32} {line : Line} {y y' : U8} {r : Bool}
    (h1 : net_edge n h line y = ok n1) (h2 : net_edge_dma n h line y' r = ok n2) :
    n2.scan = n1.scan ∧ n2.scanned = n1.scanned := by
  unfold net_edge at h1
  unfold net_edge_dma at h2
  obtain ⟨i, hi, h1⟩ := bind_eq_ok h1
  obtain ⟨i1, hi1, h1⟩ := bind_eq_ok h1
  obtain ⟨b, hb, h1⟩ := bind_eq_ok h1
  obtain ⟨b1, hb1, h1⟩ := bind_eq_ok h1
  obtain ⟨b2, hb2, h1⟩ := bind_eq_ok h1
  obtain ⟨ns, hns, h1⟩ := bind_eq_ok h1
  obtain ⟨i2, hi2, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, hT1⟩ := bind_eq_ok h1
  obtain ⟨j, hj, h2⟩ := bind_eq_ok h2
  obtain ⟨j1, hj1, h2⟩ := bind_eq_ok h2
  obtain ⟨c, hc, h2⟩ := bind_eq_ok h2
  obtain ⟨c1, hc1, h2⟩ := bind_eq_ok h2
  obtain ⟨c2, hc2, h2⟩ := bind_eq_ok h2
  obtain ⟨ms, hms, h2⟩ := bind_eq_ok h2
  obtain ⟨j2, hj2, h2⟩ := bind_eq_ok h2
  obtain ⟨_, -, h2⟩ := bind_eq_ok h2
  obtain ⟨_, -, h2⟩ := bind_eq_ok h2
  obtain ⟨_, -, h2⟩ := bind_eq_ok h2
  obtain ⟨_, -, hT2⟩ := bind_eq_ok h2
  rw [hi, Result.ok.injEq] at hj; subst hj
  rw [hi1, Result.ok.injEq] at hj1; subst hj1
  rw [hb, Result.ok.injEq] at hc; subst hc
  rw [hb1, Result.ok.injEq] at hc1; subst hc1
  rw [hb2, Result.ok.injEq] at hc2; subst hc2
  rw [hns, Result.ok.injEq] at hms; subst hms
  rw [hi2, Result.ok.injEq] at hj2; subst hj2
  have e1 := save_tail hT1
  have e2 := save_tail hT2
  exact ⟨e2.1.trans e1.1.symm, e2.2.trans e1.2.symm⟩

end ceres_core.linedot

namespace ceres_core.rest
open ceres_core.ppu.display.background.relation.rest
open ceres_core.ppu.display.background.relation.pipeline
open ceres_core.ppu.display.objects.relation
open ceres_netlist.render_edge ceres_netlist.oam_scan ceres_netlist.oam

/-- What `netlist_store_edge_dma` proves. -/
def KaniStoreEdgeDma : Prop :=
  ∀ net odd xs exs gx h line y ox rb r,
    store_dma_agrees net odd xs exs gx h line y ox rb r = ok true

/-- What `netlist_scan_ghosts_dma` proves: the netlist's ghost of the X
the scan's reads latched and ceres's, alike over a window beside the DMA. -/
def KaniGhostsWindow : Prop :=
  ∀ net ceres odd xs gn gc oamX line j y lo hi,
    ghosts_window_agree net ceres odd xs gn gc oamX line j y lo hi = ok true

/-- What `netlist_scan_ghosts_lead_in_dma` proves: the same over the
lead-in, from the line's end. -/
def KaniGhostsLeadIn : Prop :=
  ∀ count ns held odd xs oamX line ys runs,
    ghosts_lead_in_agree count ns held odd xs oamX line ys runs = ok true

/-- What `netlist_scan_ghosts_tail_dma` proves: the same over the tail. -/
def KaniGhostsTail : Prop :=
  ∀ net ceres odd xs gn gc oamX line lo hi,
    ghosts_tail_agree net ceres odd xs gn gc oamX line lo hi = ok true

/-- `store_line_edge` beside the OAM DMA: the edge `h + 1` with the DMA's
run `r` after it (`rb` at `h`, changing at an A edge alone), the store as
`store_at_dma` has it with the ghost `gx` of the X the scan's reads
latched, a step on (`ghost_step`). The scan's flip-flops are the plain
edge's, so are the pipeline's inputs. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem store_line_edge_dma (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs)
    (kS : KaniStoreEdgeDma) {n : NetSide} {h : I32} {p : NetPipeline} {o : NetOamLatches}
    {line : Line} (oamX gx : Std.Array U8 40#usize) (y : U8) (f : Free) (rb r : Bool)
    (hlo : -8 ≤ h.val) (hhi : h.val ≤ 161) (hly : line.ly < 144#u8)
    (hrun : rb = r ∨ (h.val + 4) % 8 = 0)
    (hf : flags_at n.scan h = ok true) (hp : pipe_at p h = ok true)
    (hs : store_at_dma n o p.xs gx h rb = ok true) :
    ∃ h' n' e p1 x res op gx', h + 1#i32 = ok h' ∧ net_edge_dma n h' line y r = ok n' ∧
      outInputs n'.scan h' f = ok e ∧ NetPipeline.edge p e = ok p1 ∧
      x_of oamX n'.scan.index = ok x ∧ store_edge_dma p1.xs o n' h' line x r = ok res ∧
      (do let oi ← scan_oam_inputs_dma n' h' r; OamInputs.latch_open oi) = ok op ∧
      ghost_step gx n'.scan.index op r o.first x = ok gx' ∧
      outputs_at n'.scan h' = ok true ∧ flags_at n'.scan h' = ok true ∧
      pipe_at { p1 with xs := res.1 } h' = ok true ∧
      store_at_dma n' res.2 res.1 gx' h' r = ok true ∧
      (h'.val = 162 → ∃ q, before_start { p1 with xs := res.1 } = ok q ∧
        NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq { p1 with xs := res.1 } q = ok true) := by
  obtain ⟨h', nP, hh, hnP, ho, hf'⟩ := flags_edge k y hlo hhi hly hf
  obtain ⟨h'', e, p1, hh'', he, hp1, hpa1, h162⟩ := scan_edge kRest f hlo hhi hp
  rw [hh] at hh''
  simp only [Result.ok.injEq] at hh''
  subst hh''
  have hhv : h'.val = h.val + 1 := by
    have := add_val hh (by scalar_tac) (by scalar_tac); simpa using this
  -- The pipeline's edge keeps the X (or empties them at the line's start).
  have kx := kX p h f p.xs
  have c1 : (h >= (-8)#i32) = true := by simp; scalar_tac
  have c2 : (h <= 162#i32) = true := by simp; scalar_tac
  have c3 : (h <= 161#i32) = true := by simp; scalar_tac
  simp only [scan_keeps_xs, hp, c1, c2, bind_ok, Bool.and_self, hh, he, with_xs_self, hp1,
    decide_true, Bool.true_and, ite_true] at kx
  obtain ⟨kept, hkept, kx⟩ := bind_eq_ok kx
  obtain ⟨np, -, kx⟩ := bind_eq_ok kx
  obtain ⟨b2, -, kx⟩ := bind_eq_ok kx
  obtain ⟨np1, -, kx⟩ := bind_eq_ok kx
  obtain ⟨b3, -, kx⟩ := bind_eq_ok kx
  obtain ⟨b4, hb4, kx⟩ := bind_eq_ok kx
  simp only [Result.ok.injEq, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at kx
  have hkeep : (h <= (-8)#i32) = true ∨ b4 = true := by
    rcases kx.2 with (h7 | h62) | hb
    · exact Or.inl (by simpa using h7)
    · exact absurd h62 (by scalar_tac)
    · exact Or.inr hb
  -- The X OAM gives at the index the edge leaves.
  obtain ⟨x, hx⟩ := ceres_core.linedot.x_of_ok oamX nP.scan.index
  -- The store's edge beside the DMA, from the pipeline's X after its edge.
  have ks := kS n o p.xs p1.xs gx h line y x rb r
  have c4 : (line.ly < 144#u8) = true := by simpa using hly
  simp only [store_dma_agrees, c1, c3, Bool.and_self] at ks
  obtain ⟨i, hi, ks⟩ := bind_eq_ok ks
  obtain ⟨i1, hi1, ks⟩ := bind_eq_ok ks
  have hi0 : (h.val + 4) % 8 = 0 → i1 = 0#i32 := by
    intro h0
    have vi : i.val = h.val + 4 := by
      have := add_val hi (by scalar_tac) (by scalar_tac); simpa using this
    obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists (IScalar.rem_spec i (y := 8#i32) (by simp))
    rw [hi1] at hz
    obtain rfl := Result.ok_injective hz
    have ht : Int.tmod (i.val) 8 = (h.val + 4) % 8 := by
      rw [vi]
      exact Int.tmod_eq_emod_of_nonneg (by omega)
    simp only [show ((8#i32 : I32).val) = 8 from rfl] at hzv
    rw [ht, h0] at hzv
    exact IScalar.eq_of_val_eq (by simpa using hzv)
  split at ks
  case isFalse hne =>
    exfalso
    apply hne
    rcases hrun with e | e
    · simp [e]
    · simp [hi0 e]
  simp only [hkept, hf, hs, bind_ok] at ks
  obtain ⟨b5, hb5, ks⟩ := bind_eq_ok ks
  have hb45 : b5 = b4 := by rw [hb4] at hb5; simpa using hb5.symm
  subst hb45
  have hg : ((h <= (-8)#i32) || b5) = true := by
    rcases hkeep with h7 | hb
    · simp [h7]
    · simp [hb]
  simp only [c4, hg, ↓reduceIte, hh, bind_ok] at ks
  obtain ⟨n', hn', ks⟩ := bind_eq_ok ks
  obtain ⟨oi, hoi, ks⟩ := bind_eq_ok ks
  obtain ⟨op, hop, ks⟩ := bind_eq_ok ks
  obtain ⟨gx', hgx, ks⟩ := bind_eq_ok ks
  obtain ⟨res, hres, ks⟩ := bind_eq_ok ks
  obtain ⟨xs', o'⟩ := res
  obtain ⟨hsc, -⟩ := ceres_core.linedot.net_edge_dma_scan hnP hn'
  -- The pipeline with the saved X.
  have kx' := kX p1 h' f xs'
  have d1 : (h' >= (-8)#i32) = true := by simp; scalar_tac
  have d2 : (h' <= 162#i32) = true := by simp; scalar_tac
  simp only [scan_keeps_xs, hpa1, d1, d2, bind_ok, Bool.and_self] at kx'
  obtain ⟨i', -, kx'⟩ := bind_eq_ok kx'
  obtain ⟨ei, -, kx'⟩ := bind_eq_ok kx'
  obtain ⟨af, -, kx'⟩ := bind_eq_ok kx'
  obtain ⟨kp, -, kx'⟩ := bind_eq_ok kx'
  obtain ⟨c1', hc1', kx'⟩ := bind_eq_ok kx'
  obtain ⟨q0, hq0, kx'⟩ := bind_eq_ok kx'
  obtain ⟨c2', hc2', kx'⟩ := bind_eq_ok kx'
  obtain ⟨q1, hq1, kx'⟩ := bind_eq_ok kx'
  obtain ⟨c3', hc3', kx'⟩ := bind_eq_ok kx'
  obtain ⟨c4', -, kx'⟩ := bind_eq_ok kx'
  simp only [Result.ok.injEq, Bool.and_eq_true] at kx'
  obtain ⟨⟨hc1t, hc23⟩, -⟩ := kx'
  subst hc1t
  refine ⟨h', n', e, p1, x, (xs', o'), op, gx', hh, hn', ?_, hp1, by rw [hsc]; exact hx, hres,
    by simp [hoi, hop], hgx, by rw [hsc]; exact ho, by rw [hsc]; exact hf',
    hc1', ks, fun h62 => ?_⟩
  · rw [hsc, out_inputs_eq f ho]; exact he
  · obtain ⟨q, hq, hqe⟩ := h162 h62
    rw [hq0] at hq
    simp only [Result.ok.injEq] at hq
    subst hq
    rw [hc2'] at hqe
    simp only [Result.ok.injEq] at hqe
    subst hqe
    refine ⟨q1, hq1, ?_⟩
    rw [hc3']
    simp only [decide_eq_true_eq] at hc23
    rw [← hc23]

/-- The ghost's track over the netlist's edge `h` beside the DMA, its run
`r`: the scan's flip-flops, OAM's odd latches and the ghost, as both
`lineStoreD`'s edges and the claims' (`ghost_edge`) move them. -/
def gEdge (line : Line) (oamX : Std.Array U8 40#usize)
    (q : NetSide × NetOamLatches × Std.Array U8 40#usize) (h : I32) (y : U8) (r : Bool) :
    Result (NetSide × NetOamLatches × Std.Array U8 40#usize) := do
  let n1 ← net_edge_dma q.1 h line y r
  let op ← (do let oi ← scan_oam_inputs_dma n1 h r; OamInputs.latch_open oi)
  let x ← x_of oamX n1.scan.index
  let g ← ghost_step q.2.2 n1.scan.index op r q.2.1.first x
  let o ← (do let oi ← scan_oam_inputs_dma n1 h r; NetOamLatches.settle q.2.1 oi x)
  ok (n1, o, g)

/-- `gEdge` over a list of edges, each its `h`, Y and run. -/
def gChain (line : Line) (oamX : Std.Array U8 40#usize) :
    (NetSide × NetOamLatches × Std.Array U8 40#usize) → List (I32 × U8 × Bool) →
      Result (NetSide × NetOamLatches × Std.Array U8 40#usize)
  | q, [] => ok q
  | q, e :: es => do let q' ← gEdge line oamX q e.1 e.2.1 e.2.2; gChain line oamX q' es

theorem gChain_append (line : Line) (oamX : Std.Array U8 40#usize) (q) (es fs) :
    gChain line oamX q (es ++ fs) = (do let q' ← gChain line oamX q es; gChain line oamX q' fs) := by
  induction es generalizing q with
  | nil => simp [gChain]
  | cons e es ih =>
    simp only [List.cons_append, gChain]
    cases gEdge line oamX q e.1 e.2.1 e.2.2 <;> simp [ih]

/-- The store's edge leaves OAM's odd latches as they settle, whatever
slots' X it is given. -/
theorem store_edge_dma_odd {xs o n h line x r res}
    (hs : store_edge_dma xs o n h line x r = ok res) :
    (do let oi ← scan_oam_inputs_dma n h r; NetOamLatches.settle o oi x) = ok res.2 := by
  unfold store_edge_dma at hs
  unbind hs
  obtain ⟨oi, hoi, o1, ho1, -, -, -, -, xs1, -, rfl⟩ := hs
  simp [hoi, ho1]

/-- The netlist's dot in the scan with the store beside the DMA, its run
over both edges the input's (`ScanInD`): `lineStore`'s, the edges
`net_edge_dma` and `store_edge_dma`, carrying the ghost of the X the scan's
reads latched (`ghost_step`, a proof's variable: nothing reads it). -/
def lineStoreD (line : Line) (oamX : Std.Array U8 40#usize)
    (s : (((NetSide × I32) × NetPipeline) × NetOamLatches) × Std.Array U8 40#usize)
    (i : ceres_core.scan.ScanInD × (Free × Free)) :
    Result (Unit × ((((NetSide × I32) × NetPipeline) × NetOamLatches) × Std.Array U8 40#usize)) :=
  do
  let r := i.1.2.2.1
  let n1 ← net_edge_dma s.1.1.1.1 s.1.1.1.2 line i.1.1 r
  let e1 ← outInputs n1.scan s.1.1.1.2 i.2.1
  let p1 ← NetPipeline.edge s.1.1.2 e1
  let x1 ← x_of oamX n1.scan.index
  let op1 ← (do let oi ← scan_oam_inputs_dma n1 s.1.1.1.2 r; OamInputs.latch_open oi)
  let g1 ← ghost_step s.2 n1.scan.index op1 r s.1.2.first x1
  let r1 ← store_edge_dma p1.xs s.1.2 n1 s.1.1.1.2 line x1 r
  let a ← s.1.1.1.2 + 1#i32
  let n2 ← net_edge_dma n1 a line i.1.2.1 r
  let e2 ← outInputs n2.scan a i.2.2
  let p2 ← NetPipeline.edge { p1 with xs := r1.1 } e2
  let x2 ← x_of oamX n2.scan.index
  let op2 ← (do let oi ← scan_oam_inputs_dma n2 a r; OamInputs.latch_open oi)
  let g2 ← ghost_step g1 n2.scan.index op2 r r1.2.first x2
  let r2 ← store_edge_dma p2.xs r1.2 n2 a line x2 r
  let b ← s.1.1.1.2 + 2#i32
  ok ((), ((((n2, b), { p2 with xs := r2.1 }), r2.2), g2))

/-- The store as `store_at_dma` has it after the edge before the scan's
next, with the ghost `gx` and the DMA's run `rb` there. -/
def StoreAtD (gx : Std.Array U8 40#usize) (rb : Bool) (s : NetSide × I32) (p : NetPipeline)
    (o : NetOamLatches) : Prop :=
  ∃ hp : I32, hp.val = s.2.val - 1 ∧ store_at_dma s.1 o p.xs gx hp rb = ok true

open ceres_core.scan in
/-- `line_store_dot` beside the DMA: from the scan's states that carry
`flags_at`, the pipeline at `pipe_at` and the store at `store_at_dma` with
the run `rb` of the dot before, the dot with the run `r` (`rb` but at an A
edge, the dot's first) is `netScanD`'s, and the three are carried on. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem line_store_dot_dma (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs)
    (kS : KaniStoreEdgeDma) {line : Line} {oamX gx : Std.Array U8 40#usize}
    {s s' : NetSide × I32} {p : NetPipeline} {o : NetOamLatches} {i : ScanInD}
    {f : Free × Free} {rb : Bool}
    (hfl : FlagsAt s) (hpa : PipeAt (p, s.2)) (hst : StoreAtD gx rb s p o)
    (hrun : rb = i.2.2.1 ∨ (s.2.val + 3) % 8 = 0)
    (hly : line.ly < 144#u8) (hlo : -7 ≤ s.2.val) (hhi : s.2.val ≤ 161)
    (hn : netScanD line s i = ok ((), s')) :
    ∃ p' o' gx', lineStoreD line oamX (((s, p), o), gx) (i, f) = ok ((), (((s', p'), o'), gx')) ∧
      FlagsAt s' ∧ PipeAt (p', s'.2) ∧ StoreAtD gx' i.2.2.1 s' p' o' ∧
      (s'.2.val = 163 → ∃ q, before_start p' = ok q ∧
        NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq p' q = ok true) ∧
      ∃ q1, gEdge line oamX (s.1, o, gx) s.2 i.1 i.2.2.1 = ok q1 ∧
        (∃ xs1, store_at_dma q1.1 q1.2.1 xs1 q1.2.2 s.2 i.2.2.1 = ok true) ∧
        ∃ a : I32, a.val = s.2.val + 1 ∧ gEdge line oamX q1 a i.2.1 i.2.2.1 = ok (s'.1, o', gx') := by
  obtain ⟨n, h0⟩ := s
  obtain ⟨hp, hpv, hpf⟩ := hfl
  obtain ⟨hq, hqv, hpp⟩ := hpa
  obtain ⟨hr, hrv, hps⟩ := hst
  simp only at hpv hpf hlo hhi hn hqv hpp hrv hps hrun ⊢
  have e2 : hq = hp := IScalar.eq_of_val_eq (by omega)
  have e3 : hr = hp := IScalar.eq_of_val_eq (by omega)
  subst e2 e3
  obtain ⟨h1, n1, e1, p1, x1, r1, op1, g1, hh1, hn1, he1, hp1, hx1, hr1, hop1, hg1, -, hf1, hpa1,
      hs1, -⟩ :=
    store_line_edge_dma k kRest kX kS oamX gx i.1 f.1 rb i.2.2.1 (by omega) (by omega) hly
      (by rcases hrun with e | e; exact Or.inl e; exact Or.inr (by omega)) hpf hpp hps
  have hv1 : h1.val = h0.val := by
    have := add_val hh1 (by scalar_tac) (by scalar_tac); simp at this; omega
  have hs1' : h1 = h0 := IScalar.eq_of_val_eq hv1
  subst hs1'
  obtain ⟨a, n2, e2, p2, x2, r2, op2, g2, ha, hn2, he2, hp2, hx2, hr2, hop2, hg2, -, hf2, hpa2,
      hs2, h162⟩ :=
    store_line_edge_dma (p := { p1 with xs := r1.1 }) k kRest kX kS oamX g1 i.2.1 f.2 i.2.2.1
      i.2.2.1 (by omega) (by omega) hly (Or.inl rfl) hf1 hpa1 hs1
  have hav : a.val = h1.val + 1 := by
    have := add_val ha (by scalar_tac) (by scalar_tac); simpa using this
  obtain ⟨b, hb, hbv⟩ := i32_add (x := h1) (y := 2#i32) (by scalar_tac) (by scalar_tac)
  rw [netScanD_eq line n h1 a b i hav (by simpa using hbv) (by omega), hn1] at hn
  simp only [bind_ok] at hn
  rw [hn2] at hn
  simp only [bind_ok, Result.ok.injEq, Prod.mk.injEq, true_and] at hn
  subst hn
  have hab : a.val = b.val - 1 := by simp [hbv, hav]; omega
  have ho1 := store_edge_dma_odd hr1
  have ho2 := store_edge_dma_odd hr2
  refine ⟨{ p2 with xs := r2.1 }, r2.2, g2, ?_, ⟨a, hab, hf2⟩, ⟨a, hab, hpa2⟩, ⟨a, hab, hs2⟩,
    fun h163 => h162 (by simp only at h163; omega), (n1, r1.2, g1), ?_, ⟨r1.1, hs1⟩, a, hav, ?_⟩
  · simp only [lineStoreD, hn1, he1, hp1, hx1, hop1, hg1, hr1, ha, hn2, he2, hp2, hx2, hop2, hg2,
      hr2, hb, bind_ok]
  · simp only [gEdge, hn1, hop1, hx1, hg1, ho1, bind_ok]
  · simp only [gEdge, hn2, hop2, hx2, hg2, ho2, bind_ok]

end ceres_core.rest

namespace ceres_core.linedot
open ceres_core.rest
open ppu.display.objects.relation
open ceres_netlist.render_edge

/-- The netlist's dot over the whole line beside the OAM DMA, its run `r`
over both edges: `lineDot` with the scan's and the store's edges beside it
(`net_edge_dma`, `store_edge_dma`). -/
def lineDotD (n : NetLine) (i : LineIn) (r : Bool) : Result (Bool × NetLine) := do
  let n1 ← net_edge_dma n.side n.h n.line (ysOf n).1 r
  let e1 ← ceres_core.rest.outInputs n1.scan n.h i.2.1.1
  let p1 ← NetPipeline.edge n.pipe e1
  let s1 ← NetPipeline.stop_mode3 p1
  let x1 ← x_of n.oamX n1.scan.index
  let r1 ← store_edge_dma p1.xs n.odd n1 n.h n.line x1 r
  let a ← n.h + 1#i32
  let n2 ← net_edge_dma n1 a n.line (ysOf n).2 r
  let e2 ← ceres_core.rest.outInputs n2.scan a i.2.1.2
  let p2 ← NetPipeline.edge { p1 with xs := r1.1 } e2
  let s2 ← NetPipeline.stop_mode3 p2
  let x2 ← x_of n.oamX n2.scan.index
  let r2 ← store_edge_dma p2.xs r1.2 n2 a n.line x2 r
  let b ← n.h + 2#i32
  ok (p1.mode3 && !s1 && s2,
    endLine { n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2 })

/-- With the DMA off, the line's dot beside it is the plain one. -/
theorem lineDotD_off (n : NetLine) (i : LineIn) (hb : n.h.val ≤ 9000) :
    lineDotD n i false = lineDot n i := by
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := n.h) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  have e1 := fun m y => net_edge_dma_off m n.h n.line y (by omega)
  have e2 := fun m y => net_edge_dma_off m a n.line y (by simp at hav; omega)
  have e3 := fun xs o m x => store_edge_dma_off xs o m n.h n.line x (by omega)
  have e4 := fun xs o m x => store_edge_dma_off xs o m a n.line x (by simp at hav; omega)
  simp only [lineDotD, lineDot, ha, bind_ok, e1, e2, e3, e4]

/-- The line's dot beside the DMA goes through where `lineStoreD` does, on
OAM's Ys, to its state but the ghost, the line and OAM's Xs kept. -/
-- @assumes transcription-net-line
theorem lineDotD_of_store {n : NetLine} {i : LineIn} {r hid : Bool} {gx s}
    (h : lineStoreD n.line n.oamX ((((n.side, n.h), n.pipe), n.odd), gx)
      (((ysOf n).1, (ysOf n).2, r, hid), i.2.1) = ok ((), s)) :
    ∃ o, lineDotD n i r =
      ok (o, endLine { n with side := s.1.1.1.1, h := s.1.1.1.2, pipe := s.1.1.2, odd := s.1.2 }) := by
  unfold lineStoreD at h
  obtain ⟨n1, hn1, h⟩ := bind_eq_ok h
  obtain ⟨e1, he1, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨x1, hx1, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨r1, hr1, h⟩ := bind_eq_ok h
  obtain ⟨a, ha, h⟩ := bind_eq_ok h
  obtain ⟨n2, hn2, h⟩ := bind_eq_ok h
  obtain ⟨e2, he2, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  obtain ⟨x2, hx2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨r2, hr2, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, hT⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hT)
  simp only at hn1 he1 hp1 hr1 ha hn2 he2 hp2 hr2 hb
  obtain ⟨s1, hs1⟩ := stop_mode3_ok p1
  obtain ⟨s2, hs2⟩ := stop_mode3_ok p2
  exact ⟨p1.mode3 && !s1 && s2,
    by simp [lineDotD, hn1, he1, hp1, hs1, hx1, hr1, ha, hn2, he2, hp2, hs2, hx2, hr2, hb]⟩

end ceres_core.linedot
