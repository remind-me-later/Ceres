import Ceres.Bisim.LineLatches

/-!
# The bus's address with the strobe low

Render's pipeline takes the CPU's address in one place, the latches of SCX, WY
and WX, behind the write strobe. So with the strobe low an edge does not depend
on the address or the byte on the bus, before it or after (`edge_quiet`), and a
dot of the line ends mode 3 or not whatever they are (`lineDotDL_quiet_end`).

The line's M-cycle has the next access's address on the bus from its third dot
on (`Sketch/DmgFree.lean`), and what the CPU reads must not depend on it
(`next-access-from-reads`).
-/

open Aeneas Aeneas.Std Result
namespace ceres_core.bisim
open ceres_core.ceres_netlist.render_edge

/-- The state of the edge's loop, a nanosecond at a time. -/
abbrev EdgeSt := NetPipeline × Bool × Bool × U8 × U8 × Bool × Bool × Bool × Bool × Bool × U16 × U8 ×
  Bool × U8 × Wires × Wires × U8 × Changes × U8

/-- Alike but for the address and the byte on the bus. -/
def EdgeSt.Alike (s t : EdgeSt) : Prop :=
  ∃ p j b1 b2 l y b3 b4 b5 b6 b7 a d a' d' h ha w w' f c n,
    s = (p, b1, b2, l, y, b3, b4, b5, b6, b7, a, d, h, ha, w, w', f, c, n) ∧
    t = ({ p with inputs := j }, b1, b2, l, y, b3, b4, b5, b6, b7, a', d', h, ha, w, w', f, c, n)

/-- What the one gives the other does: a step on, to states alike a
nanosecond later, or the end, at the same pipeline. -/
def EdgeSim (n : ℕ) (r r' : Result (ControlFlow EdgeSt NetPipeline)) : Prop :=
  (∀ s, r = ok (.cont s) → ∃ t, r' = ok (.cont t) ∧ s.Alike t ∧
    s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.val = n + 1) ∧
  ∀ q, r = ok (.done q) → ∃ j, r' = ok (.done { q with inputs := j })

theorem EdgeSim.bind {α : Type} {n} (m : Result α)
    {f g : α → Result (ControlFlow EdgeSt NetPipeline)}
    (h : ∀ x, m = ok x → EdgeSim n (f x) (g x)) : EdgeSim n (m >>= f) (m >>= g) := by
  constructor
  · intro s hs
    obtain ⟨x, hx, hf⟩ := bind_eq_ok hs
    obtain ⟨t, ht⟩ := (h x hx).1 s hf
    exact ⟨t, by simpa [hx] using ht⟩
  · intro q hq
    obtain ⟨x, hx, hf⟩ := bind_eq_ok hq
    exact ((h x hx).2 q hf).imp fun j hj => by simpa [hx] using hj

theorem bind_of_ok {α β : Type} {m : Result α} {f : α → Result β} {x : α} {y : β} (h : m = ok x)
    (hf : f x = ok y) : (m >>= f) = ok y := by simpa [h] using hf

/-- What `r` gives, `r'` gives but for a change `φ`. -/
def Upto {α : Type} (φ : α → α) (r r' : Result α) : Prop := ∀ x, r = ok x → r' = ok (φ x)

theorem Upto.bind {α β : Type} {φ : β → β} {m : Result α} {f g : α → Result β}
    (h : ∀ x, Upto φ (f x) (g x)) : Upto φ (m >>= f) (m >>= g) := by
  intro y hy
  obtain ⟨x, hx, hf⟩ := bind_eq_ok hy
  exact bind_of_ok hx (h x y hf)

theorem Upto.upto {α β : Type} {φ : β → β} {ψ : α → α} {m m' : Result α} {f g : α → Result β}
    (hm : Upto ψ m m') (h : ∀ x, Upto φ (f x) (g (ψ x))) : Upto φ (m >>= f) (m' >>= g) := by
  intro y hy
  obtain ⟨x, hx, hf⟩ := bind_eq_ok hy
  exact bind_of_ok (hm x hx) (h x y hf)

theorem Upto.ok {α : Type} {φ : α → α} (x : α) : Upto φ (.ok x) (.ok (φ x)) := by
  intro y hy; cases Result.ok_injective hy; rfl

theorem EdgeSim.upto {α : Type} {n} {φ : α → α} {m m' : Result α} (hm : Upto φ m m')
    {f g : α → Result (ControlFlow EdgeSt NetPipeline)}
    (h : ∀ x, EdgeSim n (f x) (g (φ x))) : EdgeSim n (m >>= f) (m' >>= g) := by
  constructor
  · intro s hs
    obtain ⟨x, hx, hf⟩ := bind_eq_ok hs
    obtain ⟨t, ht⟩ := (h x).1 s hf
    exact ⟨t, by simpa [hm x hx] using ht⟩
  · intro q hq
    obtain ⟨x, hx, hf⟩ := bind_eq_ok hq
    exact ((h x).2 q hf).imp fun j hj => by simpa [hm x hx] using hj

theorem latch_quiet (p : NetPipeline) (i : EdgeInputs) (a a' : U16) (d d' : U8) (j : EdgeInputs)
    (h : i.cpu_wr_sync = false) :
    Upto (fun q => { q with inputs := j }) (NetPipeline.latch_scx p { i with addr := a, data := d })
      (NetPipeline.latch_scx { p with inputs := j } { i with addr := a', data := d' }) := by
  unfold NetPipeline.latch_scx
  simp only [h]
  split <;> exact Upto.ok _

theorem apply_quiet (p : NetPipeline) (c n : Changes) (i j : EdgeInputs) :
    Upto (fun q => ({ q.1 with inputs := j }, q.2)) (NetPipeline.apply p c n i)
      (NetPipeline.apply { p with inputs := j } c n i) := by
  unfold NetPipeline.apply
  repeat refine Upto.bind fun _ => ?_
  split
  · repeat refine Upto.bind fun _ => ?_
    exact Upto.ok _
  · exact Upto.ok _

theorem settle_quiet (p : NetPipeline) (i j : EdgeInputs) :
    Upto (fun q => { q with inputs := j }) (NetPipeline.settle p i)
      (NetPipeline.settle { p with inputs := j } i) := by
  unfold NetPipeline.settle
  cases i.line_start <;> simp only [Bool.false_eq_true, ↓reduceIte, bind_ok]
  all_goals
    repeat refine Upto.bind fun _ => ?_
    split
    · exact Upto.ok _
    · repeat refine Upto.bind fun _ => ?_
      split <;> exact Upto.ok _

theorem wires_quiet (p : NetPipeline) (i j : EdgeInputs) (a : U16) (d : U8) (b : Bool) :
    NetPipeline.wires { p with inputs := j } { i with addr := a, data := d } b =
      NetPipeline.wires p i b := rfl

theorem matches_quiet (p : NetPipeline) (i j : EdgeInputs) (a : U16) (d : U8) :
    NetPipeline.matches { p with inputs := j } { i with addr := a, data := d } =
      NetPipeline.matches p i := rfl

theorem clocked_window_quiet (p : NetPipeline) (c : Changes) (i j : EdgeInputs) (a : U16) (d : U8)
    (x y : Wires) (e : Bool × Bool × Bool) :
    Upto id (NetPipeline.clocked_window p c i x y e)
      (NetPipeline.clocked_window { p with inputs := j } c { i with addr := a, data := d }
        x y e) := by
  obtain ⟨e1, e2, e3⟩ := e
  unfold NetPipeline.clocked_window
  simp only [uncurry_apply_pair]
  refine Upto.upto (ψ := fun r => ({ r.1 with inputs := j }, r.2)) ?_ fun r => ?_
  · split
    · exact Upto.ok _
    · repeat refine Upto.bind fun _ => ?_
      refine Upto.upto (ψ := fun r => ({ r.1 with inputs := j }, r.2)) ?_ fun r => ?_
      · split <;> exact Upto.ok _
      refine Upto.upto (ψ := fun r => ({ r.1 with inputs := j }, r.2)) ?_ fun r => ?_
      · split <;> exact Upto.ok _
      exact Upto.ok _
  · obtain ⟨q, c, x, y⟩ := r
    exact fun z hz => hz

theorem clocked_quiet (p : NetPipeline) (i j : EdgeInputs) (a : U16) (d : U8) (x y : Wires)
    (u v : Bool) :
    Upto id (NetPipeline.clocked p i x y u v)
      (NetPipeline.clocked { p with inputs := j } { i with addr := a, data := d } x y u v) := by
  unfold NetPipeline.clocked
  repeat refine Upto.bind fun _ => ?_
  exact clocked_window_quiet _ _ _ _ _ _ _ _ _

/-- A nanosecond of the edge, the strobe low. -/
theorem edge_body_alike (b b1 i i1 b2 b3 b4 b5 b6 a d a' d' b7 b8 b9) {s t : EdgeSt}
    (h : s.Alike t) :
    let F := fun (a : U16) (d : U8) (s : EdgeSt) =>
      NetPipeline.edge_loop.body b b1 i i1 b2 b3 b4 b5 b6 a d
      b7 b8 b9 false s.1 s.2.1 s.2.2.1 s.2.2.2.1 s.2.2.2.2.1 s.2.2.2.2.2.1 s.2.2.2.2.2.2.1
      s.2.2.2.2.2.2.2.1 s.2.2.2.2.2.2.2.2.1 s.2.2.2.2.2.2.2.2.2.1 s.2.2.2.2.2.2.2.2.2.2.1
      s.2.2.2.2.2.2.2.2.2.2.2.1 s.2.2.2.2.2.2.2.2.2.2.2.2.1 s.2.2.2.2.2.2.2.2.2.2.2.2.2.1
      s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.1 s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.1
      s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.1 s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.1
      s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2
    EdgeSim s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.val (F a d s) (F a' d' t) := by
  obtain ⟨p, j, c1, c2, l, y, c3, c4, c5, c6, c7, x, z, x', z', hd, ha, w, w', fa, c, n, rfl,
    rfl⟩ := h
  dsimp only
  unfold NetPipeline.edge_loop.body
  by_cases hn : n < NS
  swap
  · simp only [hn, ite_false]
    exact ⟨by intro s; simp, fun q h => by cases Result.ok_injective h; exact ⟨j, rfl⟩⟩
  simp only [hn, ite_true]
  refine EdgeSim.bind _ ?_; rintro ⟨e1, e2, e3, e4, e5⟩ -
  refine EdgeSim.bind _ ?_; rintro ⟨e6, e7, e8⟩ -
  refine EdgeSim.bind _ ?_; rintro e9 -
  refine EdgeSim.bind _ ?_; rintro e10 -
  have pick : ∀ (u v : U16 × U8), (if n = DATA_AT then (ok u : Result _) else ok v) =
      ok (if n = DATA_AT then u else v) := by intro u v; split <;> rfl
  rw [pick, pick]
  generalize (if n = DATA_AT then (a, d) else (x, z)) = q
  generalize (if n = DATA_AT then (a', d') else (x', z')) = q'
  obtain ⟨q1, q2⟩ := q
  obtain ⟨r1, r2⟩ := q'
  simp only [bind_ok]
  refine EdgeSim.upto (apply_quiet p c _ _ j) ?_; rintro ⟨s1, nx⟩
  refine EdgeSim.bind _ ?_; rintro hh -
  refine EdgeSim.upto (settle_quiet s1 _ j) ?_; rintro s2
  refine EdgeSim.upto (latch_quiet s2 ⟨b9, e1, e2, e10, e3, e4, e9, e6, e7, e8, false, 0#u16, 0#u8⟩
    q1 r1 q2 r2 j rfl) ?_; rintro s3
  refine EdgeSim.bind _ ?_; rintro nx1 -
  refine EdgeSim.bind _ ?_; rintro m -
  refine EdgeSim.bind _ ?_; rintro ⟨h2, h3, w1⟩ -
  refine EdgeSim.bind _ ?_; rintro w2 -
  refine EdgeSim.bind _ ?_; rintro ⟨w3, w4, f1⟩ -
  refine EdgeSim.upto (clocked_quiet s3 _ j _ _ _ _ _ _) ?_; rintro ck
  refine EdgeSim.bind _ ?_; rintro ch -
  refine EdgeSim.bind _ ?_; rintro n1 hn1
  refine ⟨fun s hs => ?_, fun q h => by simp at h⟩
  cases Result.ok_injective hs
  refine ⟨_, rfl, ⟨_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, rfl, rfl⟩, ?_⟩
  have := UScalar.add_equiv n 1#u8
  rw [hn1] at this
  simpa using this.2.1

theorem edge_loop_alike (b b1 i i1 b2 b3 b4 b5 b6 a d a' d' b7 b8 b9) (k : ℕ) :
    ∀ {s t : EdgeSt} {q}, s.Alike t → 7 - s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.val = k →
      loop (fun (self1, b18, b19, i8, i9, b20, b21, b22, b23, b24, i10, i11, held1,
        held_at1, before1, wires1, fall_at1, changes1, ns1) =>
        NetPipeline.edge_loop.body b b1 i i1 b2 b3 b4 b5 b6 a d b7 b8 b9 false self1 b18 b19 i8 i9
          b20 b21 b22 b23 b24 i10 i11 held1 held_at1 before1 wires1 fall_at1 changes1 ns1) s
        = ok q →
      ∃ j, loop (fun (self1, b18, b19, i8, i9, b20, b21, b22, b23, b24, i10, i11, held1,
        held_at1, before1, wires1, fall_at1, changes1, ns1) =>
        NetPipeline.edge_loop.body b b1 i i1 b2 b3 b4 b5 b6 a' d' b7 b8 b9 false self1 b18 b19 i8 i9
          b20 b21 b22 b23 b24 i10 i11 held1 held_at1 before1 wires1 fall_at1 changes1 ns1) t
        = ok { q with inputs := j } := by
  induction k using Nat.strong_induction_on with
  | _ k ih =>
    intro s t q hst hk h
    have hb := edge_body_alike b b1 i i1 b2 b3 b4 b5 b6 a d a' d' b7 b8 b9 hst
    rw [loop] at h ⊢
    obtain ⟨r, hr, h⟩ := bind_eq_ok h
    cases r with
    | cont s' =>
      obtain ⟨t', ht', hst', hn⟩ := hb.1 s' hr
      refine (ih _ ?_ hst' rfl h).imp fun j hj => bind_of_ok ht' hj
      have : s.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.val < 7 := by
        by_contra hge
        obtain ⟨p, j, c1, c2, l, y, c3, c4, c5, c6, c7, x, z, x', z', hd, ha, w,
          w', fa, c, n, rfl, rfl⟩ := hst
        simp only [NetPipeline.edge_loop.body] at hr
        rw [ite_eq_right (by simp only [NS]; scalar_tac)] at hr
        simp at hr
      omega
    | done q' =>
      cases Result.ok_injective h
      exact (hb.2 q hr).imp fun j hj => bind_of_ok hj rfl

/-- With the strobe low, an edge does not depend on the address or the byte
on the bus, before it or after. -/
theorem edge_quiet {p p' : NetPipeline} {i : EdgeInputs} (hw : i.cpu_wr_sync = false)
    (a a' : U16) (d d' : U8) (h : NetPipeline.edge p i = ok p') :
    NetPipeline.edge { p with inputs := { p.inputs with addr := a, data := d } }
      { i with addr := a', data := d' } =
      ok { p' with inputs := { i with addr := a', data := d' } } := by
  unfold NetPipeline.edge at h ⊢
  obtain ⟨x1, e, h⟩ := bind_eq_ok h
  refine bind_of_ok ((matches_quiet p p.inputs _ a d).trans e) ?_
  obtain ⟨x2, e, h⟩ := bind_eq_ok h
  refine bind_of_ok ((wires_quiet p p.inputs _ a d _).trans e) ?_
  obtain ⟨x3, e, h⟩ := bind_eq_ok h
  refine bind_of_ok ((wires_quiet p { p.inputs with clk := i.clk, cpu_wr_sync := i.cpu_wr_sync }
    _ a d _).trans e) ?_
  obtain ⟨⟨x4, x5, x6⟩, e, h⟩ := bind_eq_ok h
  refine bind_of_ok e ?_
  obtain ⟨x7, e, h⟩ := bind_eq_ok h
  refine bind_of_ok (clocked_quiet p { p.inputs with clk := i.clk, cpu_wr_sync := i.cpu_wr_sync }
    _ a d _ _ _ _ _ e) ?_
  obtain ⟨x8, e, h⟩ := bind_eq_ok h
  refine bind_of_ok (latch_quiet p { p.inputs with clk := i.clk, cpu_wr_sync := i.cpu_wr_sync }
    _ a _ d _ hw x8 e) ?_
  obtain ⟨x9, e, h⟩ := bind_eq_ok h
  cases Result.ok_injective h
  unfold NetPipeline.edge_loop at e ⊢
  rw [hw] at e
  simp only [hw]
  obtain ⟨j, hj⟩ := edge_loop_alike _ _ _ _ _ _ _ _ _ _ _ a' d' _ _ _ _
    ⟨_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, rfl, rfl⟩ rfl e
  exact bind_of_ok hj rfl
/-! ### The line's dot -/

open ceres_core.linedot
open ceres_core.ppu.display.objects.relation (NetSide)
open ceres_core.ceres_netlist.oam_scan (NetScan Clocks)
open ceres_core.ppu.display.background.relation.rest (Free)
open ceres_core.ppu.display.objects.relation (net_edge_dma)

/-- Alike in what the scan's outputs are made of. -/
def SameOuts (s t : NetScan) : Prop :=
  s.start_scan = t.start_scan ∧ s.anel = t.anel ∧ s.ceno = t.ceno ∧ s.byba = t.byba ∧
    s.doba = t.doba

/-- The scan's outputs to render do not depend on the Y OAM's latches hold. -/
theorem scan_edge_outs {s a b : NetScan} {c : Clocks} {y y' : U8} {t : Bool}
    (ha : NetScan.edge s c y t = ok a) (hb : NetScan.edge s c y' t = ok b) : SameOuts a b := by
  unfold NetScan.edge at ha hb
  obtain ⟨⟨p1, p2, p3, p4, p5, p6, p7, p8⟩, e1, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨q1, q2, q3, q4, q5, q6, q7, q8⟩, f1, hb⟩ := bind_eq_ok hb
  have key : p1 = q1 ∧ p2 = q2 ∧ p3 = q3 ∧ p5 = q5 ∧ p6 = q6 := by
    split at e1
    · rw [ite_eq_left (by assumption)] at f1
      cases Result.ok_injective e1; cases Result.ok_injective f1; simp
    · rw [ite_eq_right (by assumption)] at f1
      iterate 4
        obtain ⟨_, -, e1⟩ := bind_eq_ok e1
        obtain ⟨_, -, f1⟩ := bind_eq_ok f1
      obtain ⟨⟨u1, u2, u3, u4⟩, e, e1⟩ := bind_eq_ok e1
      obtain ⟨⟨v1, v2, v3, v4⟩, f, f1⟩ := bind_eq_ok f1
      obtain ⟨u5, g, e1⟩ := bind_eq_ok e1
      obtain ⟨v5, g', f1⟩ := bind_eq_ok f1
      cases (Result.ok_injective (e.symm.trans f))
      cases (Result.ok_injective (g.symm.trans g'))
      cases Result.ok_injective e1; cases Result.ok_injective f1; simp
  obtain ⟨rfl, rfl, rfl, rfl, rfl⟩ := key
  simp only [NetScan.line_start, NetScan.stop_scan, bind_ok, uncurry_apply_pair] at ha hb
  obtain ⟨⟨r1, r2, r3, r4⟩, e, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨s1, s2, s3, s4⟩, f, hb⟩ := bind_eq_ok hb
  have : r2 = s2 ∧ r3 = s3 := by
    split at e
    · rw [ite_eq_left (by assumption)] at f
      cases Result.ok_injective e; cases Result.ok_injective f; simp
    · rw [ite_eq_right (by assumption)] at f
      cases Result.ok_injective e; cases Result.ok_injective f; simp
  obtain ⟨rfl, rfl⟩ := this
  simp only [uncurry_apply_pair] at ha hb
  repeat' split at ha
  all_goals repeat' split at hb
  all_goals
    cases Result.ok_injective ha; cases Result.ok_injective hb; exact ⟨rfl, rfl, rfl, rfl, rfl⟩

/-- Free inputs alike but for the address and the byte on the bus. -/
def FreeQuiet (f g : Free) : Prop :=
  g = { f with addr := g.addr, data := g.data } ∧ f.cpu_wr_sync = false

theorem outInputs_quiet {s t : NetScan} {h : I32} {f g : Free} {e e' : EdgeInputs}
    (hs : SameOuts s t) (hf : FreeQuiet f g) (he : ceres_core.rest.outInputs s h f = ok e)
    (he' : ceres_core.rest.outInputs t h g = ok e') :
    e' = { e with addr := g.addr, data := g.data } ∧ e.cpu_wr_sync = false := by
  obtain ⟨h1, h2, h3, h4, h5⟩ := hs
  obtain ⟨hg, hw⟩ := hf
  unfold ceres_core.rest.outInputs at he he'
  simp only [NetScan.line_start, NetScan.stop_scan, bind_ok, h1, h2, h3, h4, h5] at he he'
  obtain ⟨i, hi, he⟩ := bind_eq_ok he
  obtain ⟨i', hi', he'⟩ := bind_eq_ok he'
  unfold ppu.display.background.relation.rest.scan_inputs at hi hi'
  obtain ⟨m, hm, hi⟩ := bind_eq_ok hi
  obtain ⟨m', hm', hi'⟩ := bind_eq_ok hi'
  cases Result.ok_injective (hm.symm.trans hm')
  cases Result.ok_injective hi; cases Result.ok_injective hi'
  cases Result.ok_injective he; cases Result.ok_injective he'
  rw [hg]
  exact ⟨rfl, hw⟩

theorem line_latches_scan {net net' : NetSide} {odd odd' eb ob rd pipe ix h ad r bus oam b}
    (hq : ppu.display.objects.relation.line_latches net odd eb ob rd pipe ix h ad r bus oam =
      ok (b, net', odd')) : net'.scan = net.scan := by
  unfold ppu.display.objects.relation.line_latches at hq
  obtain ⟨_, -, hq⟩ := bind_eq_ok hq
  split at hq
  · cases Result.ok_injective hq; rfl
  · iterate 8 obtain ⟨_, -, hq⟩ := bind_eq_ok hq
    cases Result.ok_injective hq; rfl

theorem net_edge_dma_outs {s t a b : NetSide} {h : I32} {line y r}
    (hs : t.scan = s.scan) (ha : net_edge_dma s h line y r = ok a)
    (hb : net_edge_dma t h line y r = ok b) : SameOuts a.scan b.scan := by
  unfold ppu.display.objects.relation.net_edge_dma at ha hb
  rw [hs] at hb
  obtain ⟨_, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨_, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨_, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨_, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨_, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨n, hn, ha⟩ := bind_eq_ok ha; obtain ⟨m, hm, hb⟩ := bind_eq_ok hb
  have key := scan_edge_outs hn hm
  iterate 4
    obtain ⟨_, -, ha⟩ := bind_eq_ok ha; obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨o, -, ha⟩ := bind_eq_ok ha; obtain ⟨o', -, hb⟩ := bind_eq_ok hb
  have h1 : a.scan = n := by
    cases o with
    | none => cases Result.ok_injective ha; rfl
    | some _ =>
      obtain ⟨_, -, ha⟩ := bind_eq_ok ha
      obtain ⟨_, -, ha⟩ := bind_eq_ok ha
      cases Result.ok_injective ha; rfl
  have h2 : b.scan = m := by
    cases o' with
    | none => cases Result.ok_injective hb; rfl
    | some _ =>
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      cases Result.ok_injective hb; rfl
  rw [h1, h2]; exact key

theorem edge_sets {p p' : NetPipeline} {e : EdgeInputs} (h : NetPipeline.edge p e = ok p') :
    p'.inputs = e := by
  unfold NetPipeline.edge at h
  iterate 7 obtain ⟨_, -, h⟩ := bind_eq_ok h
  cases Result.ok_injective h; rfl

theorem stop_quiet {p : NetPipeline} {e : EdgeInputs} (h : p.inputs = e) (a : U16) (d : U8) :
    NetPipeline.stop_mode3 { p with inputs := { e with addr := a, data := d } } =
      NetPipeline.stop_mode3 p := by subst h; rfl

/-- From one state, on inputs alike but for the address and the byte on the
bus with the strobe low, mode 3 ends in both dots or in neither, whatever
OAM's bus. -/
theorem lineDotDL_quiet_end {n a b : NetLine} {i j : LineIn} {r o o' : Bool}
    (h1 : FreeQuiet i.2.1.1 j.2.1.1) (h2 : FreeQuiet i.2.1.2 j.2.1.2)
    (ha : lineDotDL n i r = ok (o, a)) (hb : lineDotDL n j r = ok (o', b)) : o = o' := by
  unfold lineDotDL at ha hb
  obtain ⟨n1, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨e1, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  obtain ⟨rfl, w1⟩ := outInputs_quiet ⟨rfl, rfl, rfl, rfl, rfl⟩ h1 e f
  obtain ⟨p1, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective
    ((edge_quiet w1 n.pipe.inputs.addr _ n.pipe.inputs.data _ e).symm.trans f)
  have hp1 := edge_sets e
  obtain ⟨s1, e, ha⟩ := bind_eq_ok ha; obtain ⟨t1, f, hb⟩ := bind_eq_ok hb
  rw [stop_quiet hp1] at f
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨_, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨r1, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨⟨_, q1, _⟩, e, ha⟩ := bind_eq_ok ha; obtain ⟨⟨_, q1', _⟩, f, hb⟩ := bind_eq_ok hb
  have hs : q1'.scan = q1.scan := (line_latches_scan f).trans (line_latches_scan e).symm
  obtain ⟨_, -, ha⟩ := bind_eq_ok ha; obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨_, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (e.symm.trans f)
  obtain ⟨n2, e, ha⟩ := bind_eq_ok ha; obtain ⟨n2', f, hb⟩ := bind_eq_ok hb
  have hs2 := net_edge_dma_outs hs e f
  obtain ⟨e2, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  obtain ⟨rfl, w2⟩ := outInputs_quiet hs2 h2 e f
  obtain ⟨p2, e, ha⟩ := bind_eq_ok ha; obtain ⟨_, f, hb⟩ := bind_eq_ok hb
  have hp2 := edge_sets e
  have g := edge_quiet w2 j.2.1.1.addr j.2.1.2.addr j.2.1.1.data j.2.1.2.data e
  simp only [hp1] at g
  cases Result.ok_injective (g.symm.trans f)
  obtain ⟨s2, e, ha⟩ := bind_eq_ok ha; obtain ⟨t2, f, hb⟩ := bind_eq_ok hb
  rw [stop_quiet hp2] at f
  cases Result.ok_injective (e.symm.trans f)
  iterate 5
    obtain ⟨_, -, ha⟩ := bind_eq_ok ha
    obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective ha)
  obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective hb)
  rfl
end ceres_core.bisim
