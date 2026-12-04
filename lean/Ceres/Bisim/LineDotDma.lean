import Ceres.Bisim.LineDot
import Ceres.Bisim.Length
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

end ceres_core.rest
