import Ceres.Bisim.LineRest
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# The sprite store's X in the scan

As the scan saves a sprite (`NetScan::save`, the slot it fills), the store
latches the X that OAM's second odd latches hold into the slot
(`ceres_netlist::render_edge::save_x`, the pipeline's `xs`); OAM's odd
latches, the X's path, take the data lines and pass them on as the even
ones do, the Y's. `lineStore` is the netlist's dot in the scan with the
store: each edge the scan's, the pipeline's on the scan's outputs, then
the store's (`store_edge`), OAM giving the X of the sprite at the scan's
index (`oamX`).

Kani proves the store edge by edge (`netlist_store_edge`,
`KaniStoreEdge`: from `store_at h`, the edge `h + 1` leaves it at
`store_at (h + 1)`, each slot holding the X OAM gave for its sprite; from
the line's end, `netlist_store_start`), and that the pipeline neither
looks at the X in the scan nor changes it but at the line's start
(`netlist_rest_scan_xs`, `KaniScanKeepsXs`), so that the pipeline's
claims (`pipe_at`, `before_start`) and the store's go on together
(`store_line_edge`, `line_store_dot`). At the scan's end the slots hold
the X of ceres's first ten sprites (`scan_end_saves`'s slots).
-/

namespace ceres_core.rest
open ceres_core.ppu.display.background.relation.rest
open ceres_core.ppu.display.background.relation.pipeline
open ceres_core.ppu.display.objects.relation
open ceres_netlist.render_edge ceres_netlist.oam_scan ceres_netlist.oam

/-- What `netlist_store_start` proves. -/
-- @kani ppu::display::objects::bisim::netlist_store_start
def KaniStoreStart : Prop :=
  ∀ count ns latches odd xs oamX, store_starts count ns latches odd xs oamX = ok true

/-- What `netlist_store_edge` proves. -/
-- @kani ppu::display::objects::bisim::netlist_store_edge
def KaniStoreEdge : Prop :=
  ∀ net odd xs exs oamX h line y, store_agrees net odd xs exs oamX h line y = ok true

/-- What `netlist_rest_scan_xs` proves. -/
-- @kani ppu::display::background::bisim::netlist_rest_scan_xs
def KaniScanKeepsXs : Prop := ∀ p h free xs, scan_keeps_xs p h free xs = ok true

/-- The netlist's dot in the scan with the store: the scan's edge, the
pipeline's on the scan's outputs, then the store's, OAM giving the X of
the sprite at the scan's index; twice. -/
def lineStore (line : Line) (oamX : Std.Array U8 40#usize)
    (s : ((NetSide × I32) × NetPipeline) × NetOamLatches)
    (i : ceres_core.scan.ScanIn × (Free × Free)) :
    Result (Unit × (((NetSide × I32) × NetPipeline) × NetOamLatches)) := do
  let n1 ← net_edge s.1.1.1 s.1.1.2 line i.1.1
  let e1 ← outInputs n1.scan s.1.1.2 i.2.1
  let p1 ← NetPipeline.edge s.1.2 e1
  let x1 ← x_of oamX n1.scan.index
  let r1 ← store_edge p1.xs s.2 n1 s.1.1.2 line x1
  let a ← s.1.1.2 + 1#i32
  let n2 ← net_edge n1 a line i.1.2
  let e2 ← outInputs n2.scan a i.2.2
  let p2 ← NetPipeline.edge { p1 with xs := r1.1 } e2
  let x2 ← x_of oamX n2.scan.index
  let r2 ← store_edge p2.xs r1.2 n2 a line x2
  let b ← s.1.1.2 + 2#i32
  ok ((), (((n2, b), { p2 with xs := r2.1 }), r2.2))

/-- The store as `store_at` has it after the edge before the scan's next. -/
def StoreAt (oamX : Std.Array U8 40#usize) (s : NetSide × I32) (p : NetPipeline)
    (o : NetOamLatches) : Prop :=
  ∃ hp : I32, hp.val = s.2.val - 1 ∧ store_at s.1 o p.xs oamX hp = ok true

/-- The pipeline with its own X, field by field: itself. -/
theorem with_xs_self (p : NetPipeline) :
    NetPipeline.mk p.mode3 p.voga p.px p.fetcher p.fine p.puxa p.nyze p.discard p.ryfa p.rene
      p.scx p.wy p.wx p.sary p.wy_latch p.pyco p.nunu p.nopa p.in_window p.win_x p.win_y p.rydy
      p.sovy p.xs p.fetched p.sprite p.inputs = p := rfl

/-- An edge of the scan with the pipeline and the store, `h + 1`, from them
at `h`: the scan's flip-flops, the pipeline and the store are at `h + 1`;
at `162`, the pipeline as `before_start` has it. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem store_line_edge (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs)
    (kS : KaniStoreEdge) {n : NetSide} {h : I32} {p : NetPipeline} {o : NetOamLatches}
    {line : Line} (oamX : Std.Array U8 40#usize) (y : U8) (f : Free)
    (hlo : -8 ≤ h.val) (hhi : h.val ≤ 161) (hly : line.ly < 144#u8)
    (hf : flags_at n.scan h = ok true) (hp : pipe_at p h = ok true)
    (hs : store_at n o p.xs oamX h = ok true) :
    ∃ h' n' e p1 x r, h + 1#i32 = ok h' ∧ net_edge n h' line y = ok n' ∧
      outInputs n'.scan h' f = ok e ∧ NetPipeline.edge p e = ok p1 ∧
      x_of oamX n'.scan.index = ok x ∧ store_edge p1.xs o n' h' line x = ok r ∧
      outputs_at n'.scan h' = ok true ∧ flags_at n'.scan h' = ok true ∧
      pipe_at { p1 with xs := r.1 } h' = ok true ∧ store_at n' r.2 r.1 oamX h' = ok true ∧
      (h'.val = 162 → ∃ q, before_start { p1 with xs := r.1 } = ok q ∧
        NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq { p1 with xs := r.1 } q = ok true) := by
  obtain ⟨h', n', hh, hn', ho, hf'⟩ := flags_edge k y hlo hhi hly hf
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
  -- The store's edge, from the pipeline's X after its edge.
  have ks := kS n o p.xs p1.xs oamX h line y
  have c4 : (line.ly < 144#u8) = true := by simpa using hly
  simp only [store_agrees, c1, c3, Bool.and_self, bind_ok, hh, hkept, hf, hs, c4] at ks
  obtain ⟨b5, hb5, ks⟩ := bind_eq_ok ks
  have hb45 : b5 = b4 := by rw [hb4] at hb5; simpa using hb5.symm
  subst hb45
  have hg : ((h <= (-8)#i32) || b5) = true := by
    rcases hkeep with h7 | hb
    · simp [h7]
    · simp [hb]
  simp only [decide_true, Bool.true_and, hg, ite_true, hn', bind_ok] at ks
  obtain ⟨x, hx, ks⟩ := bind_eq_ok ks
  obtain ⟨r, hr, ks⟩ := bind_eq_ok ks
  obtain ⟨xs', o'⟩ := r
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
  refine ⟨h', n', e, p1, x, (xs', o'), hh, hn', ?_, hp1, hx, hr, ho, hf', hc1', ks,
    fun h62 => ?_⟩
  · rw [out_inputs_eq f ho]; exact he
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

open ceres_core.scan in
/-- The netlist's dot in the scan with the store, from the scan's states
that carry `flags_at`, the pipeline at `pipe_at` and the store at
`store_at`: the scan's dot is `netScan`'s, and the three are carried on;
at the scan's end, the pipeline as `before_start` has it. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem line_store_dot (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs)
    (kS : KaniStoreEdge) {line : Line} {oamX : Std.Array U8 40#usize} {s s' : NetSide × I32}
    {p : NetPipeline} {o : NetOamLatches} {i : ScanIn} {f : Free × Free}
    (hfl : FlagsAt s) (hpa : PipeAt (p, s.2)) (hst : StoreAt oamX s p o)
    (hly : line.ly < 144#u8) (hlo : -7 ≤ s.2.val) (hhi : s.2.val ≤ 161)
    (hn : netScan line s i = ok ((), s')) :
    ∃ p' o', lineStore line oamX ((s, p), o) (i, f) = ok ((), ((s', p'), o')) ∧
      FlagsAt s' ∧ PipeAt (p', s'.2) ∧ StoreAt oamX s' p' o' ∧
      (s'.2.val = 163 → ∃ q, before_start p' = ok q ∧
        NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq p' q = ok true) := by
  obtain ⟨n, h0⟩ := s
  obtain ⟨hp, hpv, hpf⟩ := hfl
  obtain ⟨hq, hqv, hpp⟩ := hpa
  obtain ⟨hr, hrv, hps⟩ := hst
  simp only at hpv hpf hlo hhi hn hqv hpp hrv hps ⊢
  have e2 : hq = hp := IScalar.eq_of_val_eq (by omega)
  have e3 : hr = hp := IScalar.eq_of_val_eq (by omega)
  subst e2 e3
  obtain ⟨h1, n1, e1, p1, x1, r1, hh1, hn1, he1, hp1, hx1, hr1, -, hf1, hpa1, hs1, -⟩ :=
    store_line_edge k kRest kX kS oamX i.1 f.1 (by omega) (by omega) hly hpf hpp hps
  have hv1 : h1.val = h0.val := by
    have := add_val hh1 (by scalar_tac) (by scalar_tac); simp at this; omega
  have hs1' : h1 = h0 := IScalar.eq_of_val_eq hv1
  subst hs1'
  obtain ⟨a, n2, e2, p2, x2, r2, ha, hn2, he2, hp2, hx2, hr2, -, hf2, hpa2, hs2, h162⟩ :=
    store_line_edge (p := { p1 with xs := r1.1 }) k kRest kX kS oamX i.2 f.2 (by omega)
      (by omega) hly hf1 hpa1 hs1
  have hav : a.val = h1.val + 1 := by
    have := add_val ha (by scalar_tac) (by scalar_tac); simpa using this
  obtain ⟨b, hb, hbv⟩ := i32_add (x := h1) (y := 2#i32) (by scalar_tac) (by scalar_tac)
  rw [netScan_eq line n h1 a b i hav (by simpa using hbv) (by omega), hn1] at hn
  simp only [bind_ok] at hn
  rw [hn2] at hn
  simp only [bind_ok, Result.ok.injEq, Prod.mk.injEq, true_and] at hn
  subst hn
  have hab : a.val = b.val - 1 := by simp [hbv, hav]; omega
  refine ⟨{ p2 with xs := r2.1 }, r2.2, ?_, ⟨a, hab, hf2⟩, ⟨a, hab, hpa2⟩, ⟨a, hab, hs2⟩,
    fun h163 => h162 (by simp only at h163; omega)⟩
  simp only [lineStore, hn1, he1, hp1, hx1, hr1, ha, hn2, he2, hp2, hx2, hr2, hb, bind_ok]

end ceres_core.rest
