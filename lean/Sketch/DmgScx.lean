import Sketch.DmgNotK
import Sketch.DmgCpu
open Aeneas Aeneas.Std Result ControlFlow

/-!
# Mode 3's guards let a dot through

What mode 3's guards (`writes`, `quiet`) ask of a dot is that the pipeline's
latch of SCX and the mixer's are alike in their low bits, that LCDC's object
and window bits are the loop's, and that a write's strobe is not on WX. Here:
the latches of SCX, WY and WX change by the CPU's strobe alone (`edge_latch`), and
over M-cycles hold the registers' bytes (`netSVF_ready`); and a dot of mode 3
for which those hold is a known difference only where the lead-in does not
match SCX or the line restarted it too often, or matches WY (`mode3_not_kdot`,
`start_not_kdot`).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline EdgeInputs)
open ceres_core.ppu.display.background.relation
open ceres_core.ppu.display.background.relation.rest (Free scan_inputs)
open ceres_netlist.oam_scan (NetScan)
open ceres_core.ppu.display.objects.relation (Line scan_ended ended_agrees scan_edge_at)
open ceres_core.rest (outInputs KaniScanEnded ScanIdle)

/-! ### The latches of SCX, WY and WX -/

/-- The registers whose latches the pipeline has: SCX, WY and WX. -/
inductive RegLatch where
  | scx
  | wy
  | wx

/-- The register's address. -/
abbrev RegLatch.addr : RegLatch → U16
  | .scx => 65347#u16
  | .wy => 65354#u16
  | .wx => 65355#u16

/-- Its latch. -/
abbrev RegLatch.get : RegLatch → NetPipeline → U8
  | .scx => (·.scx)
  | .wy => (·.wy)
  | .wx => (·.wx)

/-- What a nanosecond's changes leave of the latch: it as it was. -/
theorem apply_latch (r : RegLatch) {p q : NetPipeline} {c n m i}
    (h : NetPipeline.apply p c n i = ok (q, m)) : r.get q = r.get p := by
  unfold NetPipeline.apply at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  split_ifs at h
  · repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    simp only [Result.ok.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, -⟩ := h
    cases r <;> rfl
  · simp only [Result.ok.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, -⟩ := h
    cases r <;> rfl

/-- And what the latches' settling leaves, but for the hard reset. -/
theorem settle_latch (r : RegLatch) {p q : NetPipeline} {i} (hr : i.hard_reset = false)
    (h : NetPipeline.settle p i = ok q) : r.get q = r.get p := by
  unfold NetPipeline.settle at h
  obtain ⟨p1, h1, h⟩ := bind_eq_ok h
  have e : r.get p1 = r.get p := by
    split at h1 <;> rw [Result.ok.injEq] at h1 <;> subst h1 <;> cases r <;> rfl
  rw [← e]
  clear h1 e
  simp only [hr, Bool.false_eq_true, ↓reduceIte, bind_ok] at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  split_ifs at h
  · rw [Result.ok.injEq] at h; subst h; cases r <;> rfl
  · obtain ⟨_, -, h⟩ := bind_eq_ok h
    split_ifs at h <;> rw [Result.ok.injEq] at h <;> subst h <;> cases r <;> rfl

/-- The latch open on the register's strobe takes the data bus. -/
theorem latch_open (r : RegLatch) {p q : NetPipeline} {i : EdgeInputs} (hr : i.hard_reset = false)
    (h : NetPipeline.latch_scx p i = ok q) :
    r.get q = if i.cpu_wr_sync = true ∧ i.addr = r.addr then i.data else r.get p := by
  unfold NetPipeline.latch_scx at h
  simp only [hr, Bool.false_eq_true, ↓reduceIte] at h
  split_ifs at h with hs
  · split at h <;> rw [Result.ok.injEq] at h <;> subst h
    · rename_i hx
      cases r <;> first
        | exact (ite_eq_left ⟨hs, hx⟩).symm
        | exact (ite_eq_right fun k => absurd (hx.symm.trans k.2) (by decide)).symm
    · rename_i hx
      cases r <;> first
        | exact (ite_eq_left ⟨hs, hx⟩).symm
        | exact (ite_eq_right fun k => absurd (hx.symm.trans k.2) (by decide)).symm
    · rename_i hx
      cases r <;> first
        | exact (ite_eq_left ⟨hs, hx⟩).symm
        | exact (ite_eq_right fun k => absurd (hx.symm.trans k.2) (by decide)).symm
    · rename_i h1 h2 h3
      rw [ite_eq_right (fun k => ?_)]
      cases r
      · exact h1 (by rw [k.2]; rfl)
      · exact h2 (by rw [k.2]; rfl)
      · exact h3 (by rw [k.2]; rfl)
  · rw [Result.ok.injEq] at h; subst h; simp [hs]

/-- What a loop that ends leaves: an invariant of its body's steps, as they
count `measure` down. -/
theorem loop_leaves {α β : Type} (measure : α → Nat) (inv : α → Prop) (post : β → Prop)
    (body : α → Result (ControlFlow α β))
    (hd : ∀ x y, inv x → body x = ok (done y) → post y)
    (hc : ∀ x x', inv x → body x = ok (cont x') → inv x' ∧ measure x' < measure x) :
    ∀ x r, inv x → loop body x = ok r → post r := by
  intro x
  induction hm : measure x using Nat.strong_induction_on generalizing x with
  | _ n ih =>
    intro r hx h
    unfold loop at h
    obtain ⟨c, hb, h⟩ := bind_eq_ok h
    cases c with
    | done y => simp only [Result.ok.injEq] at h; subst h; exact hd x y hx hb
    | cont x' =>
      obtain ⟨h1, h2⟩ := hc x x' hx hb
      exact ih _ (hm ▸ h2) x' rfl r h1 h

set_option maxHeartbeats 1000000 in
/-- The latch after an edge: what the strobe writes into it, or as it was.
A strobe that rises on its address must stay on it (`keeps_address`). -/
theorem edge_latch (r : RegLatch) {p q : NetPipeline} {e : EdgeInputs}
    (h0 : p.inputs.hard_reset = false)
    (h1 : e.hard_reset = false)
    (hk : e.cpu_wr_sync = true → p.inputs.addr = r.addr → e.addr = r.addr)
    (h : NetPipeline.edge p e = ok q) :
    r.get q = if e.cpu_wr_sync = true ∧ e.addr = r.addr then e.data else r.get p := by
  unfold NetPipeline.edge at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  rw [Result.ok.injEq] at h
  subst h
  have hs1 := latch_open r (by exact h0) hp1
  simp only at hs1
  suffices hh : r.get p2 = if e.cpu_wr_sync = true ∧ e.addr = r.addr then e.data else r.get p by
    cases r <;> exact hh
  unfold NetPipeline.edge_loop at hp2
  refine loop_leaves
    (fun x => 7 - x.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.val)
    (fun x => x.2.2.1 = false ∧ 1 ≤ x.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.val ∧
      (x.2.2.2.2.2.2.2.2.2.2.1, x.2.2.2.2.2.2.2.2.2.2.2.1) =
        (if x.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.2.val ≤ 4 then (p.inputs.addr, p.inputs.data)
          else (e.addr, e.data)) ∧
      r.get x.1 = if e.cpu_wr_sync = true ∧ x.2.2.2.2.2.2.2.2.2.2.1 = r.addr then
        x.2.2.2.2.2.2.2.2.2.2.2.1 else r.get p)
    (fun q => r.get q = if e.cpu_wr_sync = true ∧ e.addr = r.addr then e.data else r.get p)
    _ ?_ ?_ _ p2 ?_ hp2
  · rintro ⟨x, b18, b19, i8, i9, b20, b21, b22, b23, b24, i10, i11, held, ha, bf, w, fa, c, ns⟩ y
      ⟨-, -, ha, hs⟩ hb
    simp only at ha hs hb
    unfold NetPipeline.edge_loop.body at hb
    by_cases hn : ns < ceres_netlist.render_edge.NS <;>
      simp only [hn, ↓reduceIte] at hb
    · exfalso
      repeat (obtain ⟨_, -, hb⟩ := bind_eq_ok hb)
      cases Result.ok_injective hb
    · cases Result.ok_injective hb
      rw [ite_eq_right (by simp only [ceres_netlist.render_edge.NS] at hn; scalar_tac)] at ha
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj ha
      exact hs
  · rintro ⟨x, b18, b19, i8, i9, b20, b21, b22, b23, b24, i10, i11, held, ha, bf, w, fa, c, ns⟩ x'
      ⟨hr, h1', ha, hs⟩ hb
    simp only at hr h1' ha hs hb
    unfold NetPipeline.edge_loop.body at hb
    by_cases hn : ns < ceres_netlist.render_edge.NS <;>
      simp only [hn, ↓reduceIte] at hb
    · obtain ⟨⟨c18, c19, c8, c20, c21⟩, hq1, hb⟩ := bind_eq_ok hb
      obtain ⟨⟨c22, c23, c24⟩, -, hb⟩ := bind_eq_ok hb
      obtain ⟨c25, -, hb⟩ := bind_eq_ok hb
      obtain ⟨c9, -, hb⟩ := bind_eq_ok hb
      obtain ⟨⟨c10, c11⟩, hq2, hb⟩ := bind_eq_ok hb
      obtain ⟨⟨s1, nx⟩, ha1, hb⟩ := bind_eq_ok hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨s2, hs2, hb⟩ := bind_eq_ok hb
      obtain ⟨s3, hs3, hb⟩ := bind_eq_ok hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨⟨_, _, _⟩, -, hb⟩ := bind_eq_ok hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨⟨_, _, _⟩, -, hb⟩ := bind_eq_ok hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨ns1, hns, hb⟩ := bind_eq_ok hb
      cases Result.ok_injective hb
      have hnv : ns1.val = ns.val + 1 := by
        have := UScalar.add_equiv ns 1#u8
        rw [hns] at this; simpa using this.2.1
      have hc19 : c19 = false := by
        split at hq1 <;> simp only [Result.ok.injEq, Prod.mk.injEq] at hq1
        · rw [← hq1.2.1]; exact h1
        · rw [← hq1.2.1]; exact hr
      subst hc19
      have e1 := apply_latch r ha1
      have e2 := settle_latch r (by rfl) hs2
      have e3 := latch_open r (by rfl) hs3
      simp only at e3 ⊢
      have hn7 : ns.val < 7 := by simpa [ceres_netlist.render_edge.NS] using hn
      refine ⟨⟨trivial, by omega, ?_, ?_⟩, by omega⟩
      · split at hq2 <;> rename_i hd <;> simp only [Result.ok.injEq] at hq2 <;> rw [← hq2]
        · have : ns.val = 4 := by rw [hd]; simp [ceres_netlist.render_edge.DATA_AT]
          rw [ite_eq_right (by omega)]
        · have : ns.val ≠ 4 := fun k =>
            hd (UScalar.eq_of_val_eq (by rw [k]; simp [ceres_netlist.render_edge.DATA_AT]))
          rw [ha]
          by_cases k : ns.val ≤ 4
          · rw [ite_eq_left k, ite_eq_left (by omega)]
          · rw [ite_eq_right k, ite_eq_right (by omega)]
      · rw [e3, e2, e1, hs]
        split at hq2 <;> rename_i hd <;> simp only [Result.ok.injEq, Prod.mk.injEq] at hq2 <;>
          obtain ⟨rfl, rfl⟩ := hq2
        · have : ns.val ≤ 4 := by rw [hd]; simp [ceres_netlist.render_edge.DATA_AT]
          rw [ite_eq_left this] at ha
          obtain ⟨rfl, rfl⟩ := Prod.mk.inj ha
          split_ifs with k1 k2 <;> first | rfl | exact absurd ⟨k2.1, hk k2.1 k2.2⟩ k1
        · split_ifs <;> rfl
    · cases Result.ok_injective hb
  · refine ⟨h0, le_refl 1, rfl, ?_⟩
    cases r <;> exact hs1

/-! ### The guards -/

/-- Render's inputs with the scan ended: the free ones, no other up. -/
def edgeOf (clk : Bool) (f : Free) : EdgeInputs :=
  ⟨clk, false, false, f.lcdc, f.ly, f.hclk, f.mode1, false, false, false, f.cpu_wr_sync,
    f.addr, f.data⟩

/-- An edge from the scan ended feeds render `edgeOf`. -/
-- @assumes scan-outputs
theorem ended_edge_of (k : KaniScanEnded) {scan : NetScan} {h : I32} {line : Line} (y : U8)
    (he : scan_ended scan = ok true) (hlo : 163 ≤ h.val) (hhi : h.val ≤ 904) (f : Free) :
    ∃ s1, scan_edge_at scan h line y = ok s1 ∧ scan_ended s1 = ok true ∧
      outInputs s1 h f = ok (edgeOf (decide (h.val % 2 = 1)) f) := by
  have hk := k scan h line y
  have c1 : ((h >= 163#i32) || (((line.ly >= 144#u8) && (line.ly <= 159#u8)) &&
      (h >= (-8)#i32))) = true := by
    simp only [Bool.or_eq_true, decide_eq_true_eq]
    exact Or.inl (by scalar_tac)
  have c2 : (h <= 904#i32) = true := by simp; scalar_tac
  simp only [ended_agrees, he, c1, c2, bind_ok, Bool.and_self, Bool.true_and] at hk
  obtain ⟨s1, hs1, k1⟩ := bind_eq_ok hk
  obtain ⟨b1, hb1, k2⟩ := bind_eq_ok k1
  obtain ⟨b2, hb2, k3⟩ := bind_eq_ok k2
  obtain ⟨b3, hb3, k4⟩ := bind_eq_ok k3
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at k4
  obtain ⟨⟨⟨rfl, rfl⟩, rfl⟩, hc⟩ := k4
  obtain ⟨r, hr, hrv⟩ := ceres_core.scan.spec_ok_exists (IScalar.rem_spec h (y := 2#i32) (by simp))
  refine ⟨s1, hs1, hb1, ?_⟩
  have e : (r != 0#i32) = decide (h.val % 2 = 1) := by
    have hrv' : r.val = h.val % 2 := by
      rw [hrv]; simp only [show ((2#i32 : I32).val) = 2 from rfl]
      exact Int.tmod_eq_emod_of_nonneg (by omega)
    rw [Bool.eq_iff_iff]
    simp only [bne_iff_ne, ne_eq, decide_eq_true_eq]
    constructor
    · intro hn
      have : r.val ≠ 0 := fun h0 => hn (IScalar.eq_of_val_eq h0)
      omega
    · rintro h1 rfl
      simp at hrv'
      omega
  simp [outInputs, hb2, hb3, scan_inputs, hr, hc, e, edgeOf]

/-- The edges a dot of mode 3 feeds render. -/
-- @assumes scan-outputs
theorem fed_edges_of (kE : KaniScanEnded) {x : Line × (NetScan × I32)} (hi : ScanIdle x)
    (h901 : x.2.2.val ≤ 901) (i : ceres_core.mode3.FedIn) {e s'}
    (h : ceres_core.mode3.fedEdges x i = ok (e, s')) :
    e = (edgeOf true i.2.1.1, edgeOf false i.2.1.2) := by
  obtain ⟨line, n, hh⟩ := x
  obtain ⟨he, hodd, hlo, hhi⟩ := hi
  simp only at he hodd hlo hhi h901
  obtain ⟨n1, hn1, he1, ho1⟩ := ended_edge_of (line := line) kE i.2.2.1 he hlo (by omega) i.2.1.1
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := hh) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  simp only [show ((1#i32 : I32).val) = 1 from rfl] at hav
  obtain ⟨n2, hn2, he2, ho2⟩ := ended_edge_of (line := line) (h := a) kE i.2.2.2 he1
    (by omega) (by omega) i.2.1.2
  obtain ⟨b, hb, -⟩ := ceres_core.scan.i32_add (x := hh) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  simp only [ceres_core.mode3.fedEdges, hn1, ho1, ha, hn2, ho2, hb, bind_ok, Result.ok.injEq,
    Prod.mk.injEq] at h
  rw [← h.1, hodd, show a.val % 2 = 0 by omega]
  rfl

/-- In mode 3 the line's loop has the PPU's LCDC bits and mixer's SCX. -/
theorem m3f_bits {n : NetLine} {c : CerFull} (h : M3F n c) :
    c.loop.objects_enabled = (c.ppu.core.lcdc &&& 2#u8 != 0#u8) ∧
      c.loop.window_enabled = (c.ppu.core.lcdc &&& 32#u8 != 0#u8) ∧
      c.loop.mixer_scx = c.ppu.core.mixer_scx := by
  obtain ⟨-, -, -, -, -, hs, hi, -⟩ := h
  by_cases ha : AtStart (ceres_core.mode3.slept c.loop).state
  · exact loop_of_bits (in_frame_model (dot_done_parts (hs ha).1).1) (hs ha).2.1
  · obtain ⟨-, ⟨r, -, hf⟩, -⟩ := hi ha
    simp only [toLine] at hf
    obtain ⟨l, hl⟩ := dot_done_loop (hi ha).1
    simp only [toLine] at hl
    rw [hl] at hf
    obtain ⟨a1, a2, a3⟩ := finish_bits hf
    obtain ⟨b1, b2, b3⟩ := loop_of_bits (in_frame_model (dot_done_parts (hi ha).1).1) hl
    exact ⟨a1.symm.trans b1, a2.symm.trans b2, a3.symm.trans b3⟩

/-- LCDC's byte as the netlist's latch has it in a dot, ceres's `c`: the same,
but for the objects' bit, which stays on while the latch lags a write that
cleared it (`lag`). -/
def LcdcAt (c : CerFull) (x : U8) : Prop :=
  x &&& 32#u8 = c.ppu.core.lcdc &&& 32#u8 ∧
    (x &&& 2#u8 != 0#u8) = ((c.ppu.core.lcdc &&& 2#u8 != 0#u8) || decide (1 ≤ c.lag))

theorem LcdcAt.same {c : CerFull} {x : U8} (h : x = c.ppu.core.lcdc) (h0 : c.lag = 0) :
    LcdcAt c x := by
  subst h; exact ⟨rfl, by simp [h0]⟩

/-- What the free inputs have to be while the window waits for WY to match in
the frame: LY not the netlist's WY, and the CPU not writing it. -/
def WaitFits (p : NetPipeline) (c : CerFull) (f : Free × Free) : Prop :=
  window.window_waiting c.loop = ok true →
    window.keeps_unmatched p p.inputs (edgeOf true f.1) = ok true ∧
      window.keeps_unmatched p (edgeOf true f.1) (edgeOf false f.2) = ok true

/-- What a dot's free inputs have to be for mode 3's guards: LCDC ceres's as
the latch has it, not VBlank, the CPU's strobe as `writes` and `writes_wx` take
it, WX's latch ceres's or about to be, the window waiting for WY's match left to
wait, and SCX held in the dot whose first edge latches a write that turned the
objects off (`scx_holds`): that access wrote LCDC. -/
structure DotFits (p : NetPipeline) (c : CerFull) (j : U8) (f : Free × Free) : Prop where
  lcdc1 : LcdcAt c f.1.lcdc
  lcdc2 : LcdcAt c f.2.lcdc
  held : c.loop.objects_enabled = false → p.inputs.lcdc &&& 2#u8 ≠ 0#u8 →
    j &&& 7#u8 = c.loop.mixer_scx &&& 7#u8 ∧
      ¬ (f.1.cpu_wr_sync = true ∧ f.1.addr = 65347#u16)
  mode1 : f.1.mode1 = false ∧ f.2.mode1 = false
  scx : writes.writes p (edgeOf true f.1) (edgeOf false f.2) c.loop.mixer_scx = ok true
  wx1 : window.writes_wx c.loop p.inputs (edgeOf true f.1) = ok true
  wx2 : window.writes_wx c.loop (edgeOf true f.1) (edgeOf false f.2) = ok true
  wx : p.wx = c.loop.wx ∨ writes.strobes_wx (edgeOf true f.1) = ok true
  waits : WaitFits p c f

theorem quiet_but_of {l : Mode3Loop} {clk : Bool} {f : Free} {c : CerFull}
    (hx : LcdcAt c f.lcdc) (hw : l.window_enabled = (c.ppu.core.lcdc &&& 32#u8 != 0#u8))
    (hm : f.mode1 = false) : writes.quiet_but_objects (edgeOf clk f) l = ok true := by
  simp only [writes.quiet_but_objects, window.window_live, edgeOf, lift, bind_ok, LCDC_WIN_EN,
    hw, hm, hx.1]
  simp

theorem quiet_of {l : Mode3Loop} {clk : Bool} {f : Free} {c : CerFull}
    (hx : LcdcAt c f.lcdc) (h0 : c.lag = 0)
    (ho : l.objects_enabled = (c.ppu.core.lcdc &&& 2#u8 != 0#u8))
    (hw : l.window_enabled = (c.ppu.core.lcdc &&& 32#u8 != 0#u8))
    (hm : f.mode1 = false) : writes.quiet (edgeOf clk f) l = ok true := by
  have h2 := hx.2
  simp only [h0, show ¬ 1 ≤ 0 by omega, decide_false, Bool.or_false] at h2
  unfold writes.quiet
  rw [quiet_but_of hx hw hm]
  simp only [writes.objects_as, edgeOf, lift, bind_ok, LCDC_OBJ_EN, ho, h2]
  simp

/-- The netlist's bit as `objects_lag` takes it. -/
theorem objects_lag_of {l : Mode3Loop} {clk : Bool} {f : Free} {c : CerFull} {g}
    (hx : LcdcAt c f.lcdc) (hg : ceres_core.mode3.LagAt c.lag g)
    (ho : l.objects_enabled = (c.ppu.core.lcdc &&& 2#u8 != 0#u8)) :
    writes.objects_lag (edgeOf clk f) l g = ok true := by
  have e : decide (g.lag ≥ 2#u8) = decide (1 ≤ c.lag) := by
    unfold ceres_core.mode3.LagAt at hg
    rw [decide_eq_decide]
    split at hg
    · rename_i h0; constructor <;> intro h <;> scalar_tac
    · rename_i h0; constructor <;> intro h <;> scalar_tac
  simp only [writes.objects_lag, edgeOf, lift, bind_ok, LCDC_OBJ_EN, ho, hx.2, e]
  simp

/-- A related pair whose ghost lags has the objects off in ceres, and still on
in the netlist's latch. -/
theorem related_lagging {l : Mode3Loop} {net : NetPipeline} {g}
    (h : related l net g = ok true) (hg : g.lag ≠ 0#u8) :
    l.objects_enabled = false ∧ net.inputs.lcdc &&& 2#u8 ≠ 0#u8 := by
  unfold related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  unfold related_but_pipeline at hb
  obtain ⟨b, hb', hb⟩ := bind_eq_ok hb
  cases b
  · simp at hb
  unfold related_but_objects at hb'
  obtain ⟨b, -, hb'⟩ := bind_eq_ok hb'
  cases b
  · simp at hb'
  simp only [↓reduceIte] at hb'
  obtain ⟨_, -, hb'⟩ := bind_eq_ok hb'
  obtain ⟨b2, h2, hb'⟩ := bind_eq_ok hb'
  obtain ⟨b3, h3, hb'⟩ := bind_eq_ok hb'
  repeat (obtain ⟨_, -, hb'⟩ := bind_eq_ok hb')
  simp only [Result.ok.injEq, Bool.and_eq_true] at hb'
  have e2 : b2 = true := by tauto
  have e3 : b3 = true := by tauto
  subst e2 e3
  constructor
  · unfold ghost.abort_ok at h3
    iterate 3 obtain ⟨_, -, h3⟩ := bind_eq_ok h3
    obtain ⟨b, hs, h3⟩ := bind_eq_ok h3
    repeat (obtain ⟨_, -, h3⟩ := bind_eq_ok h3)
    have es : b = false := by
      simp only [ghost.settled, Result.ok.injEq] at hs
      simp [← hs, hg]
    subst es
    simp only [Result.ok.injEq, Bool.false_or, Bool.and_eq_true, Bool.not_eq_true'] at h3
    simpa using h3.1.1
  · simpa [hg, lift, LCDC_OBJ_EN] using h2

/-- Inputs that fit hold the window as it is. -/
theorem DotFits.window {p : NetPipeline} {c : CerFull} {j : U8} {f : Free × Free}
    (h : DotFits p c j f) :
    window.window_holds c.loop p (edgeOf true f.1) (edgeOf false f.2) = ok true := by
  have hw := h.waits
  unfold WaitFits at hw
  unfold window.window_holds
  obtain ⟨bs, hbs⟩ : ∃ b, writes.strobes_wx (edgeOf true f.1) = ok b := ⟨_, rfl⟩
  have hwx : (decide (p.wx = c.loop.wx) || bs) = true := by
    rcases h.wx with h | h
    · simp [h]
    · rw [hbs] at h; simp [Result.ok_injective h]
  simp only [h.wx1, h.wx2, hbs, hwx, bind_ok]
  simp only [window.window_live, window.window_waiting, bind_ok] at hw ⊢
  cases hwa : (c.loop.window_enabled && !c.loop.wy_triggered)
  · obtain ⟨b1, h1⟩ : ∃ b, window.keeps_unmatched p p.inputs (edgeOf true f.1) = ok b := by
      simp [window.keeps_unmatched, lift]
    obtain ⟨b2, h2⟩ : ∃ b, window.keeps_unmatched p (edgeOf true f.1) (edgeOf false f.2) =
        ok b := by
      simp [window.keeps_unmatched, lift]
    simp [h1, h2, hwa]
  · obtain ⟨h1, h2⟩ := hw (by simpa using hwa)
    simp [h1, h2, hwa]

/-- A dot of mode 3 whose inputs fit is a known difference only by the lead-in
(`lead_in_matches`) or by what ceres's line leaves out (`CerK`). -/
-- @assumes scan-outputs
-- @not-here KDot
theorem mode3_not_kdot (kE : KaniScanEnded) {n : NetLine} {c : CerFull} {i : LineIn} {j : U8}
    (hr : RL .mode3 n c) (hf : DotFits n.pipe c i.2.2 i.2.1)
    (hl : window.lead_in_matches c.loop i.2.2 = ok true)
    (hl' : window.lead_in_matches c.loop j = ok true) (hk : ¬ CerK (toLine c) (dotIn j)) :
    ¬ KDot n c i j := by
  obtain ⟨hrel, hid, hm⟩ := hr
  obtain ⟨bo, bw, -⟩ := m3f_bits hm
  rintro (⟨hs, -⟩ | ⟨-, -, e, s', he, hg⟩ | ⟨-, h | h⟩)
  · exact related_not_start hrel hs.1.1
  · have h901 : (fedOf n).2.2.2.val ≤ 901 := by
      obtain ⟨-, -, -, -, -, -, -, -, -, -, hhi, -⟩ := hm
      simp only [fedOf]; omega
    obtain rfl := fed_edges_of kE hid h901 _ he
    obtain ⟨g, hg, hlg, hgd⟩ := hg
    have hsc : writes.scx_holds c.loop g i.2.2 (edgeOf true i.2.1.1) = ok true := by
      by_cases hz : g.lag = 0#u8
      · simp [writes.scx_holds, writes.strobes_scx, lift, hz]
      · obtain ⟨a1, a2⟩ := related_lagging hg hz
        obtain ⟨a3, a4⟩ := hf.held a1 a2
        simp only [writes.scx_holds, writes.strobes_scx, lift, bind_ok, edgeOf, SCX, a3]
        simp only [not_and] at a4
        cases hc : i.2.1.1.cpu_wr_sync
        · simp
        · simp [a4 hc]
    simp only [fedIn, ceres_core.mode3.guard, fedOf,
      quiet_but_of hf.lcdc1 bw hf.mode1.1,
      quiet_but_of hf.lcdc2 bw hf.mode1.2,
      objects_lag_of hf.lcdc1 hlg bo, objects_lag_of hf.lcdc2 hlg bo, hsc, hf.scx,
      hf.window, hl, bind_ok] at hgd
    simp [edgeOf] at hgd
  · rw [hl'] at h; simp at h
  · exact hk h

/-- Neither a dot's edges nor the one before strobe WX, the window on. -/
def NoWx (l : Mode3Loop) (p : NetPipeline) (f : Free × Free) : Prop :=
  window.window_live l = ok true → writes.strobes_wx p.inputs = ok false ∧
    writes.strobes_wx (edgeOf true f.1) = ok false ∧
    writes.strobes_wx (edgeOf false f.2) = ok false

/-- So the inputs that fit hold the window at the loop's first dot too. -/
theorem DotFits.start {p : NetPipeline} {c : CerFull} {j : U8} {f : Free × Free}
    (h : DotFits p c j f) (hn : NoWx c.loop p f) :
    window.start_holds c.loop p (edgeOf true f.1) (edgeOf false f.2) = ok true := by
  unfold window.start_holds
  rw [h.window, bind_ok]
  obtain ⟨b, hb⟩ : ∃ b, window.window_live c.loop = ok b := ⟨_, rfl⟩
  obtain ⟨b1, h1⟩ : ∃ b, writes.strobes_wx p.inputs = ok b := ⟨_, rfl⟩
  obtain ⟨b2, h2⟩ : ∃ b, writes.strobes_wx (edgeOf true f.1) = ok b := ⟨_, rfl⟩
  obtain ⟨b3, h3⟩ : ∃ b, writes.strobes_wx (edgeOf false f.2) = ok b := ⟨_, rfl⟩
  simp only [hb, h1, h2, h3, bind_ok]
  cases b
  · simp
  · obtain ⟨e1, e2, e3⟩ := hn hb
    rw [h1] at e1; rw [h2] at e2; rw [h3] at e3
    simp [Result.ok_injective e1, Result.ok_injective e2, Result.ok_injective e3]

/-- The same of mode 3's first dot, the registers and the netlist's latches of
them alike (`start_fits`), and WX not written there. -/
-- @assumes scan-outputs
-- @not-here KDot
theorem start_not_kdot (kE : KaniScanEnded) {n : NetLine} {c : CerFull} {i : LineIn} {j : U8}
    (hr : RL .start n c) (hst : start_fits c.loop n.pipe = ok true) (h0 : c.lag = 0)
    (hf : DotFits n.pipe c i.2.2 i.2.1) (hn : NoWx c.loop n.pipe i.2.1)
    (hl' : window.lead_in_matches c.loop j = ok true) (hk : ¬ CerK (toLine c) (dotIn j)) :
    ¬ KDot n c i j := by
  obtain ⟨hat, ⟨hid, h167⟩, hm⟩ := hr
  obtain ⟨bo, bw, -⟩ := m3f_bits hm
  rintro (⟨-, e, s', he, hg⟩ | ⟨-, ha, -⟩ | ⟨-, h | h⟩)
  · obtain rfl := fed_edges_of kE hid (by omega) _ he
    simp only [fedIn, ceres_core.mode3.StartK, ceres_core.mode3.startInputs, fedOf, hst,
      quiet_of hf.lcdc1 h0 bo bw hf.mode1.1,
      quiet_of hf.lcdc2 h0 bo bw hf.mode1.2, hf.scx,
      hf.start hn, bind_ok] at hg
    simp [edgeOf] at hg
  · exact ha hat.1
  · rw [hl'] at h; simp at h
  · exact hk h

/-! ### The latches over an M-cycle -/

/-- An edge's inputs with the free ones `f`, the PPU's reset at `rst`, the
chip's off. -/
structure Fed (rst : Bool) (f : Free) (e : EdgeInputs) : Prop where
  hard : e.hard_reset = false
  reset : e.ppu_reset = rst
  lcdc : e.lcdc = f.lcdc
  ly : e.ly = f.ly
  hclk : e.hclk = f.hclk
  mode1 : e.mode1 = f.mode1
  strobe : e.cpu_wr_sync = f.cpu_wr_sync
  addr : e.addr = f.addr
  data : e.data = f.data

/-- Two edges of the pipeline on the free inputs `f`, the PPU's reset at `rst`,
the store's X set between and after them: what any dot of the line does to
it. -/
def PipeStepR (rst : Bool) (p : NetPipeline) (f : Free × Free) (p' : NetPipeline) : Prop :=
  ∃ e1 e2 p1 p2 xs xs', NetPipeline.edge p e1 = ok p1 ∧
    NetPipeline.edge { p1 with xs := xs } e2 = ok p2 ∧ p' = { p2 with xs := xs' } ∧
    Fed rst f.1 e1 ∧ Fed rst f.2 e2

/-- The same but for the inputs the registers' latches do not read. -/
def PipeStep (p : NetPipeline) (f : Free × Free) (p' : NetPipeline) : Prop :=
  ∃ e1 e2 p1 p2 xs xs', NetPipeline.edge p e1 = ok p1 ∧
    NetPipeline.edge { p1 with xs := xs } e2 = ok p2 ∧ p' = { p2 with xs := xs' } ∧
    (e1.hard_reset = false ∧ e1.cpu_wr_sync = f.1.cpu_wr_sync ∧ e1.addr = f.1.addr ∧
      e1.data = f.1.data) ∧
    (e2.hard_reset = false ∧ e2.cpu_wr_sync = f.2.cpu_wr_sync ∧ e2.addr = f.2.addr ∧
      e2.data = f.2.data)

theorem PipeStepR.step {rst p f p'} (h : PipeStepR rst p f p') : PipeStep p f p' := by
  obtain ⟨e1, e2, p1, p2, xs, xs', h1, h2, h3, a, b⟩ := h
  exact ⟨e1, e2, p1, p2, xs, xs', h1, h2, h3, ⟨a.hard, a.strobe, a.addr, a.data⟩,
    ⟨b.hard, b.strobe, b.addr, b.data⟩⟩

theorem out_inputs_fed {scan : NetScan} {h : I32} {f : Free} {e : EdgeInputs}
    (he : outInputs scan h f = ok e) : Fed false f e := by
  unfold outInputs scan_inputs at he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨i, hi, he⟩ := bind_eq_ok he
  obtain ⟨_, -, hi⟩ := bind_eq_ok hi
  cases Result.ok_injective hi
  cases Result.ok_injective he
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem endLine_pipe (n : NetLine) : (endLine n).pipe = n.pipe := by
  unfold endLine; split_ifs <;> rfl

theorem lineDotDL_pipe {n n' : NetLine} {i : LineIn} {r o}
    (h : lineDotDL n i r = ok (o, n')) : PipeStepR false n.pipe i.2.1 n'.pipe := by
  unfold lineDotDL at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨e1, he1, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨r1, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨e2, he2, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨r2, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  exact ⟨e1, e2, p1, p2, r1.1, r2.1, hp1, hp2, by rw [endLine_pipe],
    out_inputs_fed he1, out_inputs_fed he2⟩

theorem offDot_pipe {n n' : NetLine} {i : LineIn} (h : offDot n i = ok n') :
    PipeStepR true n.pipe i.2.1 n'.pipe := by
  unfold offDot ppu.display.objects.relation.off_dot at h
  obtain ⟨⟨s, p⟩, h1, h⟩ := bind_eq_ok h
  cases Result.ok_injective h
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨e1, he1, h1⟩ := bind_eq_ok h1
  obtain ⟨p1, hp1, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨e2, he2, h1⟩ := bind_eq_ok h1
  obtain ⟨p2, hp2, h1⟩ := bind_eq_ok h1
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
  cases Result.ok_injective he1
  cases Result.ok_injective he2
  exact ⟨_, _, p1, _, p1.xs, p2.xs, hp1, hp2, rfl,
    ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩, ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩⟩

/-- The PPU's reset holds in the dot where the LCD is off as it starts, or LCDC's
bit 7 is clear in it. -/
theorem netLcdDotR_pipeR {l l' : NetLcdLine} {i : LcdIn} {r o}
    (h : netLcdDotR l i r = ok (o, l')) :
    PipeStepR (!(i.1 && l.on)) l.blocks.pipe i.2.2.1 l'.blocks.pipe := by
  unfold netLcdDotR at h
  split_ifs at h with hc
  · obtain ⟨⟨o1, n⟩, h1, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    rw [hc]; exact lineDotDL_pipe h1
  · obtain ⟨n, h1, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    rw [Bool.eq_false_iff.mpr hc]; exact offDot_pipe h1

theorem netLcdDotR_pipe {l l' : NetLcdLine} {i : LcdIn} {r o}
    (h : netLcdDotR l i r = ok (o, l')) : PipeStep l.blocks.pipe i.2.2.1 l'.blocks.pipe :=
  (netLcdDotR_pipeR h).step

theorem netPut_pipe (l : NetLcdLine) (w : Option OamWr) :
    (netPut l w).blocks.pipe = l.blocks.pipe := by
  cases w with
  | none => rfl
  | some w =>
    simp only [netPut, netWrite, netWriteB]
    split_ifs <;> rfl

theorem netDDotR_pipe {l l' : NetLcdLine} {x : DIn} {o} (h : netDDotR l x = ok (o, l')) :
    PipeStep l.blocks.pipe x.2.2.2.2.1 l'.blocks.pipe := by
  unfold netDDotR at h
  split at h
  · unfold netWDot at h
    obtain ⟨⟨o1, l1⟩, hr, h⟩ := bind_eq_ok h
    have hr' := netLcdDotR_pipe (r := false) hr
    split at h
    · obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      exact hr'
    · rename_i w _
      obtain ⟨f, -, h⟩ := bind_eq_ok h
      split_ifs at h
      · have h2 := netLcdDotR_pipe (r := false) h
        rwa [show (netWrite l w).blocks.pipe = l.blocks.pipe from netPut_pipe l (some w)] at h2
      · obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
        exact hr'
  · have h2 := netLcdDotR_pipe h
    rwa [netPut_pipe] at h2

/-- What a dot leaves in the latch, the strobe's address kept as it rises. -/
theorem PipeStep.latch (r : RegLatch) {p p' : NetPipeline} {f : Free × Free} (h : PipeStep p f p')
    (hr : p.inputs.hard_reset = false)
    (h1 : f.1.cpu_wr_sync = true → p.inputs.addr = r.addr → f.1.addr = r.addr)
    (h2 : f.2.cpu_wr_sync = true → f.1.addr = r.addr → f.2.addr = r.addr) :
    r.get p' = (if f.2.cpu_wr_sync = true ∧ f.2.addr = r.addr then f.2.data else
      if f.1.cpu_wr_sync = true ∧ f.1.addr = r.addr then f.1.data else r.get p) ∧
      p'.inputs.hard_reset = false ∧ p'.inputs.cpu_wr_sync = f.2.cpu_wr_sync ∧
      p'.inputs.addr = f.2.addr := by
  obtain ⟨e1, e2, p1, p2, xs, xs', hp1, hp2, rfl, ⟨a1, a2, a3, a4⟩, ⟨b1, b2, b3, b4⟩⟩ := h
  have i1 := edge_inputs hp1
  have i2 := edge_inputs hp2
  have s1 := edge_latch r hr a1 (by rw [a2, a3]; exact h1) hp1
  have s2 := edge_latch r (by simp only [i1]; exact a1) b1
    (by simp only [i1, b2, b3, a3]; exact h2) hp2
  have x1 : ∀ (m : NetPipeline) ys, r.get { m with xs := ys } = r.get m := fun m ys => by
    cases r <;> rfl
  rw [x1 p1 xs] at s2
  refine ⟨?_, by rw [i2]; exact b1, by rw [i2]; exact b2, by rw [i2]; exact b3⟩
  rw [x1 p2 xs', s2, s1, a2, a3, a4, b2, b3, b4]

/-- The pipeline as an M-cycle of the access `o` starts, the register `q`'s
byte `s` (SCX's the mixer's): the strobe low, SCX's, WY's or WX's address on the
bus only where `o` writes it, and the latch of `q` at `s`, or about to take it. -/
structure Ready (q : RegLatch) (o : Option sm83.relation.Access) (s : U8) (p : NetPipeline) :
    Prop where
  reset : p.inputs.hard_reset = false
  strobe : p.inputs.cpu_wr_sync = false
  addr : ∀ r : RegLatch, p.inputs.addr = r.addr → ∃ v, o = some (.Write r.addr v)
  latch : (∃ v, o = some (.Write q.addr v)) ∨ q.get p = s
  writes : ∀ v, o = some (.Write q.addr v) → v = s

/-- The same past its dots `1` to `3`: the latch at `s`, the bus the access's. -/
structure Going (q : RegLatch) (o : Option sm83.relation.Access) (nx : U16) (s : U8) (e : Nat)
    (p : NetPipeline) : Prop where
  reset : p.inputs.hard_reset = false
  strobe : p.inputs.cpu_wr_sync = (busAt o nx e).1
  addr : p.inputs.addr = (busAt o nx e).2.1
  latch : q.get p = s

/-- The free inputs of the dot `d` are on the bus as `busAt` has it. -/
def OnBus (o : Option sm83.relation.Access) (nx : U16) (d : Nat) (f : Free × Free) : Prop :=
  (f.1.cpu_wr_sync, f.1.addr, f.1.data) = busAt o nx (2 * d) ∧
    (f.2.cpu_wr_sync, f.2.addr, f.2.data) = busAt o nx (2 * d + 1)

theorem freeAt_bus (o l a) (d : Fin 4) : OnBus o (aheadAddr a) d.val (freeAt o l a d) :=
  ⟨rfl, rfl⟩

/-- The first dot takes the access's byte into the latch. -/
theorem Ready.step {q o nx s p f p'} (h : Ready q o s p) (hs : PipeStep p f p')
    (hf : OnBus o nx 0 f) : Going q o nx s 1 p' := by
  obtain ⟨f1, f2⟩ := hf
  simp only [busAt, Nat.mul_zero, Nat.zero_add, show (0:Nat) < 4 from by omega,
    show (1:Nat) < 4 from by omega, show (0:Nat) < 3 from by omega,
    show (1:Nat) < 3 from by omega, ↓reduceIte] at f1 f2
  rcases o with _ | (_ | ⟨r, w⟩ | ⟨r, v⟩) <;> simp only [Prod.mk.injEq] at f1 f2 <;>
    obtain ⟨g1, g2, g3⟩ := f1 <;> obtain ⟨k1, k2, k3⟩ := f2
  case some.Write =>
    have := hs.latch q h.reset (fun _ ha => by
        obtain ⟨v', hv⟩ := h.addr q ha
        simp only [Option.some.injEq, sm83.relation.Access.Write.injEq] at hv
        rw [g2, hv.1]) (fun _ ha => by rw [k2, ← g2]; exact ha)
    obtain ⟨t1, t2, t3, t4⟩ := this
    refine ⟨t2, by rw [t3, k1]; rfl, by rw [t4, k2]; rfl, ?_⟩
    rw [t1, k1, k2, k3, g1, g2, g3]
    by_cases hr : r = q.addr
    · subst hr
      simp [h.writes v rfl]
    · simp only [hr, and_false, ↓reduceIte]
      rcases h.latch with ⟨v', hv⟩ | hp
      · simp only [Option.some.injEq, sm83.relation.Access.Write.injEq] at hv
        exact absurd hv.1 hr
      · exact hp
  all_goals
    have := hs.latch q h.reset (fun hc => by rw [g1] at hc; cases hc)
      (fun hc => by rw [k1] at hc; cases hc)
    obtain ⟨t1, t2, t3, t4⟩ := this
    refine ⟨t2, by rw [t3, k1]; rfl, by rw [t4, k2]; rfl, ?_⟩
    rw [t1, k1, g1]
    simp only [Bool.false_eq_true, false_and, ↓reduceIte]
    rcases h.latch with ⟨v', hv⟩ | hp
    · simp at hv
    · exact hp

/-- The others leave it there. -/
theorem Going.step {q o nx s p f p'} {d : Nat} (hd : 1 ≤ d)
    (h : Going q o nx s (2 * d - 1) p) (hw : ∀ v, o = some (.Write q.addr v) → v = s)
    (hs : PipeStep p f p') (hf : OnBus o nx d f) : Going q o nx s (2 * d + 1) p' := by
  obtain ⟨f1, f2⟩ := hf
  have b2 : (busAt o nx (2 * d + 1)).1 = false := by
    rw [Bool.eq_false_iff]
    intro hc
    have := ((busAt_strobe o nx _).1 hc).1
    omega
  have g2 : f.2.cpu_wr_sync = false := (congrArg Prod.fst f2).trans b2
  have key : f.1.cpu_wr_sync = true → ∃ r v, o = some (.Write r v) ∧ f.1.addr = r ∧
      f.1.data = v ∧ p.inputs.addr = r := by
    intro hc
    have hc' : (busAt o nx (2 * d)).1 = true := (congrArg Prod.fst f1).symm.trans hc
    obtain ⟨he, r, v, ho, hb⟩ := (busAt_strobe o nx _).1 hc'
    have hd1 : d = 1 := by omega
    subst hd1
    rw [hb] at f1
    simp only [Prod.mk.injEq] at f1
    refine ⟨r, v, ho, f1.2.1, f1.2.2, ?_⟩
    rw [h.addr, ho]
    rfl
  obtain ⟨t1, t2, t3, t4⟩ := hs.latch q h.reset
    (fun hc ha => by obtain ⟨r, v, -, h1, -, h2⟩ := key hc; rw [h1, ← h2]; exact ha)
    (fun hc => by rw [g2] at hc; cases hc)
  refine ⟨t2, t3.trans (congrArg Prod.fst f2), t4.trans (congrArg (·.2.1) f2), ?_⟩
  rw [t1, g2]
  simp only [Bool.false_eq_true, false_and, ↓reduceIte]
  split_ifs with hc
  · obtain ⟨r, v, ho, h1, h2, -⟩ := key hc.1
    rw [h2]
    exact hw v (by rw [ho, ← h1, hc.2])
  · exact h.latch

/-- So the M-cycle leaves the latch at `s`, the next access's address on the
bus. -/
theorem netM_going {q o nx s} {l l' : NetLcdLine} {x : McIn} {os}
    (h : Ready q o s l.blocks.pipe) (hf : ∀ d : Fin 4, OnBus o nx d.val (x.dots d).2.1)
    (hn : netM l x = ok (os, l')) : Going q o nx s 7 l'.blocks.pipe := by
  unfold netM mDotsN at hn
  simp only [iterate] at hn
  obtain ⟨⟨o0, l0⟩, h0, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨os1, l1'⟩, hn1, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨o1, l1⟩, h1, hn1⟩ := bind_eq_ok hn1
  obtain ⟨⟨os2, l2'⟩, hn2, hn1⟩ := bind_eq_ok hn1
  obtain ⟨⟨o2, l2⟩, h2, hn2⟩ := bind_eq_ok hn2
  obtain ⟨⟨os3, l3'⟩, hn3, hn2⟩ := bind_eq_ok hn2
  obtain ⟨⟨o3, l3⟩, h3, hn3⟩ := bind_eq_ok hn3
  simp only [bind_ok] at hn3
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn3)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn2)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn1)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  have g0 := h.step (netDDotR_pipe h0) (hf 0)
  have g1 := Going.step (d := 1) (by omega) g0 h.writes (netDDotR_pipe h1) (hf 1)
  have g2 := Going.step (d := 2) (by omega) g1 h.writes (netDDotR_pipe h2) (hf 2)
  exact Going.step (d := 3) (by omega) g2 h.writes (netDDotR_pipe h3) (hf 3)

/-- The byte of the register, the netlist's. -/
def regN (l : NetLcdLine × U8) : RegLatch → U8
  | .scx => l.2
  | .wy => l.1.blocks.regs.wy
  | .wx => l.1.blocks.regs.wx

/-- A write of a register leaves the latch, or gives it the register's byte
(with the LCD off, `netRegs`). -/
theorem netRegW_pipe (q : RegLatch) (l : NetLcdLine) (w : Option (U16 × U8)) :
    (q.get (netRegW l w).blocks.pipe = q.get l.blocks.pipe ∨
      ∀ s, q.get (netRegW l w).blocks.pipe = regN (netRegW l w, s) q) ∧
      (netRegW l w).blocks.pipe.inputs = l.blocks.pipe.inputs := by
  cases w with
  | none => exact ⟨Or.inl rfl, rfl⟩
  | some w =>
    simp only [netRegW, netHeld, netRegs]
    split_ifs <;> refine ⟨?_, rfl⟩ <;> cases q <;>
      first | exact Or.inl rfl | exact Or.inr fun _ => rfl

/-- A write of another register leaves the register's byte. -/
theorem regN_regW (q : RegLatch) (l : NetLcdLine) (o : CpuOut) (s : U8)
    (hw : ¬ ∃ v, o.1 = some (.Write q.addr v)) :
    regN (netRegW l (aheadOf o).regWrite, s) q = regN (l, s) q := by
  obtain ⟨a, b⟩ := o
  rcases a with _ | (_ | ⟨_, _⟩ | ⟨r, v⟩) <;> try rfl
  have hr : r ≠ q.addr := fun e => hw ⟨v, by rw [e]⟩
  simp only [aheadOf]
  split_ifs
  · cases q <;> simp only [regN, netRegW, netHeld, netRegs, regsW] <;>
      split_ifs <;> first | rfl | (exfalso; simp_all [RegLatch.addr])
  · rfl

/-- The dots leave the registers. -/
theorem netM_regs {l l' : NetLcdLine} {x : McIn} {os} (hn : netM l x = ok (os, l')) :
    l'.blocks.regs = l.blocks.regs := by
  unfold netM mDotsN at hn
  simp only [iterate] at hn
  obtain ⟨⟨o0, l0⟩, h0, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨os1, l1'⟩, hn1, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨o1, l1⟩, h1, hn1⟩ := bind_eq_ok hn1
  obtain ⟨⟨os2, l2'⟩, hn2, hn1⟩ := bind_eq_ok hn1
  obtain ⟨⟨o2, l2⟩, h2, hn2⟩ := bind_eq_ok hn2
  obtain ⟨⟨os3, l3'⟩, hn3, hn2⟩ := bind_eq_ok hn2
  obtain ⟨⟨o3, l3⟩, h3, hn3⟩ := bind_eq_ok hn3
  simp only [bind_ok] at hn3
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn3)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn2)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn1)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  rw [netDDotR_regs h3, netDDotR_regs h2, netDDotR_regs h1, netDDotR_regs h0]

theorem netVW_pipe {l l' : NetLcdLine} {x : McIn} {w} (h : netVW l x w = ok l') :
    l'.blocks.pipe = l.blocks.pipe ∧ l'.blocks.regs = l.blocks.regs ∧ l'.on = l.on := by
  cases w with
  | none => cases Result.ok_injective h; exact ⟨rfl, rfl, rfl⟩
  | some w =>
    unfold netVW netVramWriteS at h
    obtain ⟨b, -, h⟩ := bind_eq_ok h
    cases Result.ok_injective h
    cases b <;> exact ⟨rfl, rfl, rfl⟩

/-- The address the next access puts on the bus is SCX's, WY's or WX's only where
it writes it. -/
theorem aheadAddr_of (o : CpuOut) (q : RegLatch)
    (h : aheadAddr (aheadOf o) = q.addr) : ∃ v, o.1 = some (.Write q.addr v) := by
  obtain ⟨a, b⟩ := o
  have h0 : q.addr ≠ 0#u16 := by cases q <;> decide
  generalize q.addr = r at h h0 ⊢
  rcases a with _ | (_ | ⟨x, y⟩ | ⟨x, v⟩)
  case some.Write =>
    refine ⟨v, ?_⟩
    have hx : x = r := by
      by_cases h2 : x = 65347#u16
      · subst h2
        simpa [aheadOf, aheadAddr, isReg] using h
      · by_cases h3 : (isReg x || decide (x = 65344#u16) || decide (x = 65354#u16) ||
            decide (x = 65355#u16)) = true
        · simpa only [aheadOf, aheadAddr, h3, ↓reduceIte] using h
        · simp only [aheadOf, aheadAddr, h3, h2, ↓reduceIte, Option.isSome_none,
            Bool.false_eq_true] at h
          exact absurd h.symm h0
    rw [hx]
  all_goals exact absurd h.symm h0

/-- The line's M-cycle on the access `o`'s bus, the next access `o'` ahead,
leaves the pipeline ready for `o'`, the latch of `q` its register's byte: in
mode 3 and out of it, the LCD on or off, beside a DMA or not. A write of the
register by `o'` is one it took (`hk`: not one of `KReg`'s). -/
theorem netSVF_ready (q : RegLatch) {l l' : NetLcdLine × U8} {x : AccF}
    {o : Option sm83.relation.Access} {o' : CpuOut} {p}
    (h : Ready q o (regN l q) l.1.blocks.pipe)
    (hx : (x l.1 (aheadOf o')).1.1.free = freeAt o l.1 (aheadOf o'))
    (hn : netSVF l (x, aheadOf o') = ok (p, l'))
    (hk : ∀ v, o'.1 = some (.Write q.addr v) → v = regN l' q) :
    Ready q o'.1 (regN l' q) l'.1.blocks.pipe := by
  have hx' : (dmaVramN l.1 (x l.1 (aheadOf o'))).1.free = freeAt o l.1 (aheadOf o') := by
    rw [← hx]; unfold dmaVramN; split <;> rfl
  unfold netSVF netSVD netSV at hn
  simp only at hn
  generalize dmaVramN l.1 (x l.1 (aheadOf o')) = y at hn hx'
  obtain ⟨l0, h0, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨o1, l1⟩, h1, hn⟩ := bind_eq_ok hn
  obtain ⟨_, -, hn⟩ := bind_eq_ok hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  unfold netS at h1
  obtain ⟨⟨o2, l2⟩, h2, h1⟩ := bind_eq_ok h1
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
  unfold netMR at h2
  obtain ⟨⟨os, l3⟩, h3, h2⟩ := bind_eq_ok h2
  have hl3 : l3 = l2 := by
    simp only at h2
    split at h2
    · exact (Prod.mk.inj (Result.ok_injective h2)).2
    · obtain ⟨_, -, h2⟩ := bind_eq_ok h2
      exact (Prod.mk.inj (Result.ok_injective h2)).2
  subst hl3
  obtain ⟨e0, r0, -⟩ := netVW_pipe h0
  -- The write to come, before the dots or after them (`netPre`, `netPost`):
  -- it leaves the latch or gives it the register's byte.
  have pre : (q.get (netPre l0 (aheadOf o').regWrite).blocks.pipe = q.get l0.blocks.pipe ∨
      ∀ s, q.get (netPre l0 (aheadOf o').regWrite).blocks.pipe =
        regN (netPre l0 (aheadOf o').regWrite, s) q) ∧
      (netPre l0 (aheadOf o').regWrite).blocks.pipe.inputs = l0.blocks.pipe.inputs := by
    unfold netPre
    split_ifs
    · exact ⟨Or.inl rfl, rfl⟩
    · exact netRegW_pipe q _ _
  have post : (q.get (netPost l0 l3 (aheadOf o').regWrite).blocks.pipe = q.get l3.blocks.pipe ∨
      ∀ s, q.get (netPost l0 l3 (aheadOf o').regWrite).blocks.pipe =
        regN (netPost l0 l3 (aheadOf o').regWrite, s) q) ∧
      (netPost l0 l3 (aheadOf o').regWrite).blocks.pipe.inputs = l3.blocks.pipe.inputs := by
    unfold netPost
    split_ifs
    · exact netRegW_pipe q _ _
    · exact ⟨Or.inl rfl, rfl⟩
  obtain ⟨q1, q2⟩ := pre
  obtain ⟨p1, p2⟩ := post
  have hreg0 : ∀ s, regN (l0, s) q = regN (l.1, s) q := fun s => by
    cases q <;> simp [regN, r0]
  have hreg3 : ∀ s, regN (l3, s) q = regN (netPre l0 (aheadOf o').regWrite, s) q := fun s => by
    cases q <;> simp [regN, netM_regs h3]
  have hpre : (¬ ∃ v, o'.1 = some (.Write q.addr v)) → ∀ s,
      regN (netPre l0 (aheadOf o').regWrite, s) q = regN (l0, s) q := fun hw s => by
    unfold netPre
    split_ifs
    · rfl
    · exact regN_regW q _ _ _ hw
  have hpost : (¬ ∃ v, o'.1 = some (.Write q.addr v)) → ∀ s,
      regN (netPost l0 l3 (aheadOf o').regWrite, s) q = regN (l3, s) q := fun hw s => by
    unfold netPost
    split_ifs
    · exact regN_regW q _ _ _ hw
    · rfl
  -- The byte the dots leave in the latch: the register's, but where the write
  -- to come is of it.
  obtain ⟨s', hr, hs'⟩ : ∃ s', Ready q o s' (netPre l0 (aheadOf o').regWrite).blocks.pipe ∧
      ((∃ v, o'.1 = some (.Write q.addr v)) ∨ s' = regN l q) := by
    have mk : ∀ s', ((∃ v, o = some (.Write q.addr v)) ∨
        q.get (netPre l0 (aheadOf o').regWrite).blocks.pipe = s') →
        (∀ v, o = some (.Write q.addr v) → v = s') →
        Ready q o s' (netPre l0 (aheadOf o').regWrite).blocks.pipe := fun s' h1 h2 =>
      ⟨by rw [q2, e0]; exact h.reset, by rw [q2, e0]; exact h.strobe,
        by rw [q2, e0]; exact h.addr, h1, h2⟩
    by_cases ho : ∃ v, o = some (.Write q.addr v)
    · obtain ⟨v, hv⟩ := ho
      exact ⟨_, mk _ (Or.inl ⟨v, hv⟩) h.writes, Or.inr rfl⟩
    · refine ⟨_, mk _ (Or.inr rfl) (fun v hv => absurd ⟨v, hv⟩ ho), ?_⟩
      by_cases hw : ∃ v, o'.1 = some (.Write q.addr v)
      · exact Or.inl hw
      · right
        rcases q1 with q1 | q1
        · rw [q1, e0]; exact h.latch.resolve_left ho
        · rw [q1 l.2, hpre hw, hreg0]
  have hg := netM_going (nx := aheadAddr (aheadOf o')) hr
    (fun d => by simp only [mcN, hx']; exact freeAt_bus _ _ _ d) h3
  refine ⟨by rw [p2]; exact hg.reset, by rw [p2, hg.strobe]; rfl, ?_, ?_, hk⟩
  · intro r ha
    rw [p2, hg.addr] at ha
    exact aheadAddr_of o' r ha
  · by_cases hw : ∃ v, o'.1 = some (.Write q.addr v)
    · exact Or.inl hw
    · right
      have hs := hs'.resolve_left hw
      have e : regN l q = regN (netPost l0 l3 (aheadOf o').regWrite,
          (aheadOf o').scx.getD l.2) q := by
        rw [hpost hw, hreg3, hpre hw, hreg0]
        obtain ⟨a, b⟩ := o'
        cases q <;> try rfl
        rcases a with _ | (_ | ⟨_, _⟩ | ⟨r, v⟩) <;> try rfl
        have : r ≠ 65347#u16 := fun e => hw ⟨v, by rw [e]⟩
        simp [aheadOf, regN, this]
      rcases p1 with p1 | p1
      · rw [p1, hg.latch, hs, e]
      · exact p1 _

/-- SCX's latch takes every write: the register's byte and the mixer's. -/
theorem netSVF_ready_scx {l l' : NetLcdLine × U8} {x : AccF} {o : Option sm83.relation.Access}
    {o' : CpuOut} {p} (h : Ready .scx o l.2 l.1.blocks.pipe)
    (hx : (x l.1 (aheadOf o')).1.1.free = freeAt o l.1 (aheadOf o'))
    (hn : netSVF l (x, aheadOf o') = ok (p, l')) : Ready .scx o'.1 l'.2 l'.1.blocks.pipe := by
  refine netSVF_ready .scx h hx hn fun v hv => ?_
  unfold netSVF netSVD netSV at hn
  obtain ⟨l0, -, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨o1, l1⟩, h1, hn⟩ := bind_eq_ok hn
  obtain ⟨_, -, hn⟩ := bind_eq_ok hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  unfold netS at h1
  obtain ⟨⟨o2, l2⟩, -, h1⟩ := bind_eq_ok h1
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
  obtain ⟨a, b⟩ := o'
  simp only at hv
  subst hv
  rfl

/-! ### The inputs fit -/

/-- The writes' check with no strobe: SCX's latch and the mixer's alike. -/
theorem writes_quiet {p : NetPipeline} {r f : EdgeInputs} {s : U8} (hr : r.cpu_wr_sync = false)
    (hf : f.cpu_wr_sync = false) (hs : p.scx = s) : writes.writes p r f s = ok true := by
  simp [writes.writes, writes.strobe_misses_start, writes.strobes_scx, writes.keeps_address,
    lift, hr, hf, hs]

/-- An edge whose strobe on WX brings ceres's, up already in the edge before, or on
WX's address there with 0xFF, writes WX as the guard takes it. -/
theorem writes_wx_of {l : Mode3Loop} {b n : EdgeInputs}
    (h : n.cpu_wr_sync = true → n.addr = 65355#u16 → n.data = l.wx)
    (hk : n.cpu_wr_sync = true → b.cpu_wr_sync = true ∨
      (b.addr = 65355#u16 → n.addr = 65355#u16 ∧ b.data = 255#u8)) :
    window.writes_wx l b n = ok true := by
  simp only [window.writes_wx, writes.strobes_wx, writes.keeps_address, lift, bind_ok, WX]
  cases hc : n.cpu_wr_sync
  · simp
  · have h' := h hc
    have hk' := hk hc
    have hd : (!(decide (n.addr = 65355#u16)) || decide (n.data = l.wx)) = true := by
      by_cases ha : n.addr = 65355#u16
      · simp [h' ha]
      · simp [ha]
    rcases hk' with hk' | hk'
    · simpa [hk'] using hd
    · by_cases hb : b.addr = 65355#u16
      · obtain ⟨e1, e2⟩ := hk' hb
        simp [e1, e2, h' e1]
      · simpa [hb] using hd

/-- The dots past an M-cycle's first fit mode 3's guards. -/
theorem going_fits {o : Option sm83.relation.Access} {l : NetLcdLine} {a : Ahead} {d : Fin 4}
    {p : NetPipeline} {c : CerFull} {s : U8} (hd : 1 ≤ d.val)
    (h : Going .scx o (aheadAddr a) s (2 * d.val - 1) p) (hm : c.loop.mixer_scx = s)
    (hs : ∀ v, o = some (.Write 65347#u16 v) → v = s)
    (hwl : Going .wx o (aheadAddr a) c.loop.wx (2 * d.val - 1) p)
    (hw : ∀ v, o = some (.Write 65355#u16 v) → v = c.loop.wx)
    (hl : ∀ e, 2 * d.val ≤ e → e ≤ 2 * d.val + 1 →
      LcdcAt c (freeEdge o l a e).lcdc ∧ (freeEdge o l a e).mode1 = false)
    (hy : WaitFits p c (freeAt o l a d))
    {j : U8} (hsx : c.loop.objects_enabled = false → p.inputs.lcdc &&& 2#u8 ≠ 0#u8 →
      j &&& 7#u8 = c.loop.mixer_scx &&& 7#u8 ∧ ∀ v, o ≠ some (.Write 65347#u16 v)) :
    DotFits p c j (freeAt o l a d) := by
  have b2 : (busAt o (aheadAddr a) (2 * d.val + 1)).1 = false := by
    rw [Bool.eq_false_iff]
    intro hc
    have := ((busAt_strobe o _ _).1 hc).1
    omega
  have key : (busAt o (aheadAddr a) (2 * d.val)).1 = true → d.val = 1 ∧ ∃ r v,
      o = some (.Write r v) ∧ busAt o (aheadAddr a) (2 * d.val) = (true, r, v) ∧
        p.inputs.addr = r ∧ p.inputs.cpu_wr_sync = true := by
    intro hc
    obtain ⟨he, r, v, ho, hb⟩ := (busAt_strobe o _ _).1 hc
    have hd1 : d.val = 1 := by omega
    refine ⟨hd1, r, v, ho, hb, ?_, ?_⟩
    · rw [h.addr, hd1, ho]; rfl
    · rw [h.strobe, hd1, ho]; rfl
  refine ⟨(hl _ (by omega) (by omega)).1, (hl _ (by omega) (by omega)).1,
    fun h1 h2 => ⟨(hsx h1 h2).1, fun ⟨hc, ha'⟩ => ?_⟩,
    ⟨(hl _ (by omega) (by omega)).2, (hl _ (by omega) (by omega)).2⟩, ?_, ?_, ?_,
    Or.inl hwl.latch, hy⟩
  · obtain ⟨-, r, v, ho, hb, -, -⟩ := key hc
    have f3 : (freeAt o l a d).1.addr = r := congrArg (·.2.1) hb
    exact (hsx h1 h2).2 v (by rw [ho, ← f3, ha'])
  · rw [hm]
    cases hc : (busAt o (aheadAddr a) (2 * d.val)).1
    · exact writes_quiet hc b2 h.latch
    · obtain ⟨-, r, v, ho, hb, ha, hst⟩ := key hc
      have f1 : (freeAt o l a d).1.cpu_wr_sync = true := hc
      have f2 : (freeAt o l a d).2.cpu_wr_sync = false := b2
      have f3 : (freeAt o l a d).1.addr = r := congrArg (·.2.1) hb
      have f4 : (freeAt o l a d).1.data = v := congrArg (·.2.2) hb
      simp only [writes.writes, writes.strobe_misses_start, writes.strobes_scx,
        writes.keeps_address, lift, edgeOf, SCX, f1, f2, f3, f4, hst, h.latch, bind_ok]
      by_cases hr : r = 65347#u16
      · subst hr
        simp [hs v ho]
      · simp [hr]
  · refine writes_wx_of (fun hc ha' => ?_) (fun hc => ?_)
    · obtain ⟨-, r, v, ho, hb, -, -⟩ := key hc
      have f3 : (freeAt o l a d).1.addr = r := congrArg (·.2.1) hb
      have f4 : (freeAt o l a d).1.data = v := congrArg (·.2.2) hb
      have hr : r = 65355#u16 := f3.symm.trans ha'
      exact f4.trans (hw v (by rw [ho, hr]))
    · obtain ⟨-, r, v, ho, hb, -, hst⟩ := key hc
      exact Or.inl hst
  · have f2 : (edgeOf false (freeAt o l a d).2).cpu_wr_sync = false := b2
    exact writes_wx_of (fun hc => by rw [f2] at hc; cases hc)
      (fun hc => by rw [f2] at hc; cases hc)

/-- So does its first, the dot clock not started under the strobe
(`strobe_misses_start`), and 0xFF on the bus as the M-cycle before leaves it
(`busAt`). -/
theorem ready_fits {o : Option sm83.relation.Access} {l : NetLcdLine} {a : Ahead}
    {p : NetPipeline} {c : CerFull} {s : U8} (h : Ready .scx o s p) (hm : c.loop.mixer_scx = s)
    (hwl : Ready .wx o c.loop.wx p) (hd : p.inputs.data = 255#u8)
    (hst : (∃ r v, o = some (.Write r v)) →
      (p.mode3 && p.fetcher.pory && !p.fetcher.started) = false)
    (hl : ∀ e, e ≤ 1 → LcdcAt c (freeEdge o l a e).lcdc ∧
      (freeEdge o l a e).mode1 = false)
    (hy : WaitFits p c (freeAt o l a 0))
    {j : U8} (hsx : c.loop.objects_enabled = false → p.inputs.lcdc &&& 2#u8 ≠ 0#u8 →
      j &&& 7#u8 = c.loop.mixer_scx &&& 7#u8 ∧ ∀ v, o ≠ some (.Write 65347#u16 v)) :
    DotFits p c j (freeAt o l a 0) := by
  refine ⟨(hl 0 (by omega)).1, (hl 1 (by omega)).1,
    fun h1 h2 => ⟨(hsx h1 h2).1, fun ⟨hc, ha'⟩ => ?_⟩, ⟨(hl 0 (by omega)).2, (hl 1 (by omega)).2⟩,
    ?_, ?_, ?_, ?_, hy⟩
  · obtain ⟨-, r, v, ho, hb⟩ := (busAt_strobe o (aheadAddr a) 0).1 hc
    have f3 : (freeAt o l a 0).1.addr = r := congrArg (·.2.1) hb
    exact (hsx h1 h2).2 v (by rw [ho, ← f3, ha'])
  · rw [hm]
    rcases o with _ | (_ | ⟨r, v⟩ | ⟨r, v⟩)
    case some.Write =>
      have hm3 := hst ⟨r, v, rfl⟩
      have hk : p.inputs.addr = 65347#u16 → r = 65347#u16 := fun ha => by
        obtain ⟨v', hv⟩ := h.addr .scx ha
        simp only [Option.some.injEq, sm83.relation.Access.Write.injEq] at hv
        exact hv.1
      simp only [writes.writes, writes.strobe_misses_start, writes.strobes_scx,
        writes.keeps_address, lift, edgeOf, SCX, freeAt, freeEdge, busAt, h.strobe, bind_ok]
      by_cases hr : r = 65347#u16
      · subst hr
        have := h.writes v rfl
        subst this
        revert hm3
        cases p.mode3 <;> cases p.fetcher.pory <;> cases p.fetcher.started <;> simp
      · have hsx : p.scx = s := by
          rcases h.latch with ⟨v', hv⟩ | hp
          · simp only [Option.some.injEq, sm83.relation.Access.Write.injEq] at hv
            exact absurd hv.1 hr
          · exact hp
        have ha : p.inputs.addr ≠ 65347#u16 := fun k => hr (hk k)
        revert hm3
        cases p.mode3 <;> cases p.fetcher.pory <;> cases p.fetcher.started <;> simp [hr, ha, hsx]
    all_goals
      refine writes_quiet rfl rfl ?_
      rcases h.latch with ⟨v', hv⟩ | hp
      · simp at hv
      · exact hp
  · refine writes_wx_of (fun hc ha' => ?_) (fun hc => Or.inr fun ha => ?_)
    · obtain ⟨-, r, v, ho, hb⟩ := (busAt_strobe o (aheadAddr a) 0).1 hc
      have f3 : (freeAt o l a 0).1.addr = r := congrArg (·.2.1) hb
      have f4 : (freeAt o l a 0).1.data = v := congrArg (·.2.2) hb
      have hr : r = 65355#u16 := f3.symm.trans ha'
      exact f4.trans (hwl.writes v (by rw [ho, hr]))
    · obtain ⟨v', hv⟩ := h.addr .wx ha
      subst hv; exact ⟨rfl, hd⟩
  · refine writes_wx_of (fun hc ha' => ?_) (fun hc => Or.inl ?_)
    · obtain ⟨-, r, v, ho, hb⟩ := (busAt_strobe o (aheadAddr a) 1).1 hc
      have f3 : (freeAt o l a 0).2.addr = r := congrArg (·.2.1) hb
      have f4 : (freeAt o l a 0).2.data = v := congrArg (·.2.2) hb
      have hr : r = 65355#u16 := f3.symm.trans ha'
      exact f4.trans (hwl.writes v (by rw [ho, hr]))
    · obtain ⟨-, r, v, ho, -⟩ := (busAt_strobe o (aheadAddr a) 1).1 hc
      subst ho; rfl
  · rcases hwl.latch with ⟨v', hv⟩ | hp
    · subst hv
      refine Or.inr ?_
      simp [writes.strobes_wx, freeAt, freeEdge, busAt, edgeOf, lift, WX, RegLatch.addr]
    · exact Or.inl hp

/-- Ceres's side: a dot of mode 3 leaves the loop the mixer's SCX it was
given. -/
theorem loopStep_mixer {l l' : Mode3Loop} {j : ceres_core.mode3.CerIn} {d}
    (h : loopStep l j = ok (d, l')) : l'.mixer_scx = j.1.1 := by
  have run : ∀ {m m' : Mode3Loop} {st r f}, Mode3Loop.run m st r = ok (f, m') →
      m'.mixer_scx = m.mixer_scx := by
    intro m m' st r f hr
    unfold Mode3Loop.run at hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨⟨_, _, _, _⟩, -, hr⟩ := bind_eq_ok hr
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hr)
    rfl
  have dot : ∀ {m m' : Mode3Loop} {r f}, Mode3Loop.dot m r = ok (f, m') →
      m'.mixer_scx = m.mixer_scx := by
    intro m m' r f hr
    unfold Mode3Loop.dot at hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨⟨_, _, _, _⟩, -, hr⟩ := bind_eq_ok hr
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hr)
    rfl
  unfold loopStep at h
  split_ifs at h
  · unfold ceres_core.mode3.cerStart ceres_first_dot at h
    obtain ⟨l1, h1, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    obtain ⟨_, -, h1⟩ := bind_eq_ok h1
    obtain ⟨⟨_, l2⟩, h2, h1⟩ := bind_eq_ok h1
    obtain ⟨b, -, h1⟩ := bind_eq_ok h1
    cases b
    · cases Result.ok_injective h1
      exact run h2
    · obtain ⟨_, -, h1⟩ := bind_eq_ok h1
      cases Result.ok_injective h1
      exact run h2
  · unfold ceres_core.mode3.cerStep ceres_core.mode3.cerDot at h
    obtain ⟨b, -, h⟩ := bind_eq_ok h
    cases b
    · simp only [Bool.false_eq_true, ↓reduceIte] at h
      obtain ⟨l1, h1, h⟩ := bind_eq_ok h
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      unfold ceres_dot at h1
      obtain ⟨⟨w, q⟩, -, h1⟩ := bind_eq_ok h1
      cases w
      · cases Result.ok_injective h1
        rfl
      · obtain ⟨⟨mf, l2⟩, h2, h1⟩ := bind_eq_ok h1
        cases mf <;>
        · obtain ⟨_, -, h1⟩ := bind_eq_ok h1
          cases Result.ok_injective h1
          exact dot h2
    · simp only [↓reduceIte] at h
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      rfl

end ceres_core.sketch.dmg.line
