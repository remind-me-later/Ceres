import Ceres.Bisim.ScanDots
import Ceres.Bisim.Unbind
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# The OAM scan a dot at a time, beside an OAM DMA

`ScanDots.lean`'s scan with the OAM DMA's run at each edge, from Kani's
claims of the scan beside a DMA (`objects::relation`: `step_dma_agrees`,
`lead_in_dma_agrees`, `tail_dma_agrees`). The DMA's run changes at A edges
only (`h = 5` mod 8, `mapping-dma-step-at-a`), each a dot's first edge, so
a dot's input carries one run for both its edges (`ScanInD`), and the
read ceres's model takes in it, hidden or not (as the PPU's search sees
the DMA): the run of the dot before (`mapping-scan-dma-order`).

The pairs between dots are `ScanDots.lean`'s, the boundary's relation
`related_dma`, which holds the run into the window (`AnchorD`, `Mid1D`,
`Mid3D`), and the lead-in's prefixes with the three runs it takes
(`LeadWD`, from the line's end with both sides' latches the same,
`scan-latches-equal-at-start`). An input that does not fit is the known
difference (`ScanDotKD`): a run changing off an A edge, a read hidden
other than by the run before it, or Ys other than the window's; from
window 38's read on, the tail's Y is the one ceres's model latched, as
Kani's tail takes it, which a hidden read leaves at the read before's.
-/

namespace ceres_core.scan
open ceres_core.ppu.display.objects.relation

/-- What Kani proves of a window beside the DMA (`netlist_scan_step_dma`). -/
-- @kani ppu::display::objects::bisim::netlist_scan_step_dma
def KaniScanStepDma : Prop :=
  ∀ net ceres line j y lo hi, step_dma_agrees net ceres line j y lo hi = ok true

/-- What Kani proves of the lead-in beside the DMA
(`netlist_scan_lead_in_dma`). -/
-- @kani ppu::display::objects::bisim::netlist_scan_lead_in_dma
def KaniScanLeadInDma : Prop :=
  ∀ count ns held line ys runs, lead_in_dma_agrees count ns held line ys runs = ok true

/-- What Kani proves of the tail beside the DMA (`netlist_scan_tail_dma`). -/
-- @kani ppu::display::objects::bisim::netlist_scan_tail_dma
def KaniScanTailDma : Prop :=
  ∀ net ceres line lo hi, tail_dma_agrees net ceres line lo hi = ok true

/-- The netlist's two edges of a dot from `h` beside the DMA, its run `r`
over both, OAM giving `y1` then `y2`. -/
def edge2D (line : Line) (n : NetSide) (h : I32) (y1 y2 : U8) (r : Bool) : Result NetSide := do
  let n1 ← net_edge_dma n h line y1 r
  let h1 ← h + 1#i32
  net_edge_dma n1 h1 line y2 r

theorem edge2D_eq (line : Line) (n : NetSide) (h a : I32) (y1 y2 : U8) (r : Bool)
    (ha : a.val = h.val + 1) (_hb : -1000 ≤ h.val ∧ h.val ≤ 1000) :
    edge2D line n h y1 y2 r =
      (do let n1 ← net_edge_dma n h line y1 r; net_edge_dma n1 a line y2 r) := by
  unfold edge2D
  rw [i32_add_eq h 1#i32 a (by scalar_tac) (by scalar_tac) (by scalar_tac)]
  simp

/-- A window beside the DMA as its first edge, a dot's two and its last. -/
theorem net_window_dma_split (n : NetSide) (line : Line) (j : U8) (y : U8) (lo hi : Bool)
    (hj : j.val ≤ 100) (h h1 h3 : I32) (hh : h.val = 4 * j.val - 2) (hh1 : h1.val = h.val + 1)
    (hh3 : h3.val = h.val + 3) :
    net_window_dma n line j y lo hi = (do
      let n1 ← net_edge_dma n h line y lo
      let n2 ← edge2D line n1 h1 y y lo
      net_edge_dma n2 h3 line y hi) := by
  unfold net_window_dma edge2D
  obtain ⟨i, hi, hiv⟩ := spec_ok_exists
    (UScalar.hcast_inBounds_spec (tgt_ty := .I32) j (by scalar_tac))
  obtain ⟨i1, hi1, hi1v⟩ := spec_ok_exists
    (IScalar.mul_spec (x := 4#i32) (y := i) (by scalar_tac) (by scalar_tac))
  obtain ⟨h', hh', hh'v⟩ := spec_ok_exists
    (IScalar.sub_spec (x := i1) (y := 2#i32) (by scalar_tac) (by scalar_tac))
  have e0 : h' = h := IScalar.eq_of_val_eq (by scalar_tac)
  subst e0
  obtain ⟨a, ha, hav⟩ := i32_add (x := h') (y := 1#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨b, hb, hbv⟩ := i32_add (x := h') (y := 2#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨c, hc, hcv⟩ := i32_add (x := h') (y := 3#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨d, hd, hdv⟩ := i32_add (x := h1) (y := 1#i32) (by scalar_tac) (by scalar_tac)
  have e1 : a = h1 := IScalar.eq_of_val_eq (by scalar_tac)
  have e2 : d = b := IScalar.eq_of_val_eq (by scalar_tac)
  have e3 : c = h3 := IScalar.eq_of_val_eq (by scalar_tac)
  subst e1 e2 e3
  simp only [hi, hi1, hh', ha, hb, hc, hd, bind_ok]
  simp

/-- Ceres's latches after a read beside the DMA: the Y read, or, hidden,
the Y they held. -/
theorem read_dma_latches {c line y hid c'} (h : ceres_read_dma c line y hid = ok c') :
    c'.latches.y = if hid then c.latches.y else y := by
  unfold ceres_read_dma at h
  cases hid
  · simp only [Bool.false_eq_true, ↓reduceIte, bind_ok, ppu.display.objects.OamLatches.latch] at h
    obtain ⟨b, hb, h⟩ := bind_eq_ok h
    obtain ⟨p, -, h⟩ := bind_eq_ok h
    obtain ⟨i, -, h⟩ := bind_eq_ok h
    obtain ⟨i2, -, h⟩ := bind_eq_ok h
    simp at hb
    subst hb
    simp only [Result.ok.injEq] at h
    simp [← h]
  · simp only [↓reduceIte, bind_ok, ppu.display.objects.OamLatches.latch] at h
    obtain ⟨b, -, h⟩ := bind_eq_ok h
    obtain ⟨p, -, h⟩ := bind_eq_ok h
    obtain ⟨i, -, h⟩ := bind_eq_ok h
    simp only [Result.ok.injEq] at h
    simp [← h]

/-! ### What runs, from Kani's claims -/

/-- The lead-in's runs, `(r0, r1, r2)`: to `-4`, from `-3` to `4`, at `5`. -/
abbrev LeadRuns := Bool × Bool × Bool

/-- The run over the lead-in's dot `k`. -/
def leadRun (rs : LeadRuns) : Nat → Bool
  | 0 | 1 => rs.1
  | 2 | 3 | 4 | 5 => rs.2.1
  | _ => rs.2.2

/-- The netlist over the lead-in's first `k` dots beside the DMA. -/
def leadNetD (line : Line) (n0 : NetSide) (ys : LeadYs) (rs : LeadRuns) : Nat → Result NetSide
  | 0 => ok n0
  | k + 1 => do
    let n ← leadNetD line n0 ys rs k
    edge2D line n (leadH k) (leadYs ys k).1 (leadYs ys k).2 (leadRun rs k)

/-- Ceres over the lead-in's first `k` dots beside the DMA: its reads of
sprites 0 and 1, in dots 2 and 4, hidden by the run of the dot before. -/
def leadCerD (line : Line) (c0 : CeresSide) (ys : LeadYs) (rs : LeadRuns) :
    Nat → Result CeresSide
  | 0 | 1 | 2 => ok c0
  | 3 | 4 => ceres_read_dma c0 line ys.y0 rs.1
  | _ => do let c ← ceres_read_dma c0 line ys.y0 rs.1; ceres_read_dma c line ys.y1 rs.2.1

/-- The lead-in beside the DMA, as its six dots, the edge `5` and ceres's
three reads. -/
theorem lead_in_dma_dots (n0 : NetSide) (c0 : CeresSide) (line : Line) (ys : LeadYs)
    (rs : LeadRuns) :
    lead_in_dma n0 c0 line ys rs = (do
      let n ← leadNetD line n0 ys rs 6
      let n' ← net_edge_dma n 5#i32 line ys.y2 rs.2.2
      let c ← leadCerD line c0 ys rs 6
      let c' ← ceres_read_dma c line ys.y2 rs.2.1
      ok (n', c')) := by
  obtain ⟨r0, r1, r2⟩ := rs
  have a0 := i32_add_eq (-7)#i32 1#i32 (-6)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a1 := i32_add_eq (-5)#i32 1#i32 (-4)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a2 := i32_add_eq (-3)#i32 1#i32 (-2)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a3 := i32_add_eq (-1)#i32 1#i32 0#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a4 := i32_add_eq 1#i32 1#i32 2#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a5 := i32_add_eq 3#i32 1#i32 4#i32 (by simp) (by scalar_tac) (by scalar_tac)
  simp [lead_in_dma, leadNetD, leadCerD, leadH, leadYs, leadRun, edge2D, a0, a1, a2, a3, a4, a5]

/-- From the line's end, both sides' latches the same, the lead-in runs
beside the DMA, and leaves the pair related at window 2 as `related_dma`
has it (`netlist_scan_lead_in_dma`). -/
-- @assumes scan-lead-in-dma-agrees
theorem lead_ok_dma (kLead : KaniScanLeadInDma) {count ns held line n0 c0} (ys : LeadYs)
    (rs : LeadRuns) (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns ⟨held, held⟩ = ok n0) (hce : ceres_at_line_end held = ok c0) :
    ∃ N N' C C', leadNetD line n0 ys rs 6 = ok N ∧ net_edge_dma N 5#i32 line ys.y2 rs.2.2 = ok N' ∧
      leadCerD line c0 ys rs 6 = ok C ∧ ceres_read_dma C line ys.y2 rs.2.1 = ok C' ∧
      related_dma N' C' line 2#u8 rs.2.2 = ok true := by
  have k := kLead count ns held line ys rs
  unfold lead_in_dma_agrees at k
  have hcond : (decide (count ≤ ceres_netlist.oam_scan.SLOTS) && decide (line.ly < 144#u8)) =
      true := by
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨hc, hl⟩
  simp only [hcond, ↓reduceIte, hn, bind_ok, hce] at k
  obtain ⟨⟨N', C'⟩, hp, k⟩ := bind_eq_ok k
  rw [lead_in_dma_dots] at hp
  obtain ⟨N, hN, hp⟩ := bind_eq_ok hp
  obtain ⟨N1, hN1, hp⟩ := bind_eq_ok hp
  obtain ⟨C, hC, hp⟩ := bind_eq_ok hp
  obtain ⟨C1, hC1, hp⟩ := bind_eq_ok hp
  simp only [Result.ok.injEq, Prod.mk.injEq] at hp
  obtain ⟨rfl, rfl⟩ := hp
  obtain ⟨r0, r1, r2⟩ := rs
  exact ⟨N, N1, C, C1, hN, hN1, hC, hC1, k⟩

/-- A window `j` from 2 to 38 beside the DMA, from a pair related as
`related_dma` has it, the run into it `lo`, at its last edge `hi` (which
differs only at an A edge, odd `j`): it runs, and ceres's read with it,
hidden by `lo`, into the pair related at `j + 1` with `hi`
(`netlist_scan_step_dma`). -/
-- @assumes scan-step-dma-agrees
theorem window_ok_dma (kStep : KaniScanStepDma) {line j n0 c lo} (y : U8) (hi : Bool)
    (hr : related_dma n0 c line j lo = ok true) (h2 : 2 ≤ j.val) (h38 : j.val ≤ 38)
    (hrun : lo = hi ∨ j.val % 2 = 1) :
    ∃ n4 c', net_window_dma n0 line j y lo hi = ok n4 ∧ ceres_read_dma c line y lo = ok c' ∧
      ∀ j' : U8, j'.val = j.val + 1 → related_dma n4 c' line j' hi = ok true := by
  have k := kStep n0 c line j y lo hi
  unfold step_dma_agrees at k
  have hodd : (decide (lo = hi) || decide (j &&& 1#u8 = 1#u8)) = true := by
    rcases hrun with e | e
    · simp [e]
    · have : j &&& 1#u8 = 1#u8 := by
        apply UScalar.eq_of_val_eq
        rw [UScalar.val_and]
        simp only [show (1#u8 : U8).val = 1 from rfl]
        rw [Nat.and_one_is_mod]
        exact e
      simp [this]
  have hc : (decide (j ≥ 2#u8) && decide (j ≤ 38#u8) &&
      (decide (lo = hi) || decide (j &&& 1#u8 = 1#u8))) = true := by
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨⟨by scalar_tac, by scalar_tac⟩, hodd⟩
  simp only [lift, bind_ok, hc, ↓reduceIte, hr] at k
  obtain ⟨⟨n4, c'⟩, hs, k⟩ := bind_eq_ok k
  obtain ⟨j0, hj, k⟩ := bind_eq_ok k
  unfold step_dma at hs
  obtain ⟨n1, hn1, hs⟩ := bind_eq_ok hs
  obtain ⟨c1, hc1, hs⟩ := bind_eq_ok hs
  simp only [Result.ok.injEq, Prod.mk.injEq] at hs
  obtain ⟨rfl, rfl⟩ := hs
  refine ⟨n1, c1, hn1, hc1, fun j' hj' => ?_⟩
  have h0 : j0.val = j.val + 1 := by
    have := U8.add_spec (x := j) (y := 1#u8) (by scalar_tac)
    rw [hj] at this
    simpa using this
  have : j' = j0 := UScalar.eq_of_val_eq (by omega)
  subst this
  exact k

/-- From a pair related at window 39 as `related_dma` has it, the tail runs
beside the DMA (`netlist_scan_tail_dma`): windows 39 and 40, the edge
`162`; and the netlist's slots hold ceres's first ten sprites, its scan
stopped. -/
-- @assumes scan-tail-dma-agrees
theorem tail_ok_dma (kTail : KaniScanTailDma) {line m c lo} (hi : Bool)
    (hr : related_dma m c line 39#u8 lo = ok true) :
    ∃ w39 w40 n, net_window_dma m line 39#u8 c.latches.y lo hi = ok w39 ∧
      net_window_dma w39 line 40#u8 c.latches.y hi hi = ok w40 ∧
      net_edge_dma w40 162#i32 line c.latches.y hi = ok n ∧
      slots_are n c c.found = ok true ∧ ¬ n.scan.scanning := by
  have k := kTail m c line lo hi
  unfold tail_dma_agrees at k
  simp only [hr, bind_ok, ↓reduceIte] at k
  obtain ⟨n, ht, k⟩ := bind_eq_ok k
  obtain ⟨b, hb, k⟩ := bind_eq_ok k
  unfold tail_dma at ht
  obtain ⟨w39, h39, ht⟩ := bind_eq_ok ht
  obtain ⟨w40, h40, ht⟩ := bind_eq_ok ht
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at k
  refine ⟨w39, w40, n, h39, h40, ht, ?_, by simp [k]⟩
  rw [hb]
  simp only [k]

/-! ### The scan's dot beside the DMA as a block -/

/-- A dot's input beside the DMA: the Ys OAM gives at its two edges, the
DMA's run over them, and whether the PPU's search sees its read hidden. -/
abbrev ScanInD := U8 × U8 × Bool × Bool

/-- The netlist's dot beside the DMA. -/
def netScanD (line : Line) (s : NetSide × I32) (i : ScanInD) :
    Result (Unit × (NetSide × I32)) := do
  let n ← edge2D line s.1 s.2 i.1 i.2.1 i.2.2.1
  let h ← s.2 + 2#i32
  ok ((), (n, h))

/-- Ceres's dot beside the DMA: its read, hidden or not. -/
def cerScanD (line : Line) (s : CeresSide × I32) (i : ScanInD) :
    Result (Unit × (CeresSide × I32)) := do
  let c ← if reads s.2 then ceres_read_dma s.1 line i.1 i.2.2.2 else ok s.1
  let h ← s.2 + 2#i32
  ok ((), (c, h))

theorem netScanD_eq (line : Line) (n : NetSide) (h a b : I32) (i : ScanInD)
    (ha : a.val = h.val + 1) (hb : b.val = h.val + 2) (hr : -1000 ≤ h.val ∧ h.val ≤ 1000) :
    netScanD line (n, h) i = (do
      let n1 ← net_edge_dma n h line i.1 i.2.2.1
      let n2 ← net_edge_dma n1 a line i.2.1 i.2.2.1
      ok ((), (n2, b))) := by
  unfold netScanD
  rw [edge2D_eq line n h a i.1 i.2.1 i.2.2.1 ha hr,
    i32_add_eq h 2#i32 b (by scalar_tac) (by scalar_tac) (by scalar_tac)]
  simp

theorem cerScanD_eq (line : Line) (c : CeresSide) (h b : I32) (i : ScanInD)
    (hb : b.val = h.val + 2) (_hr : -1000 ≤ h.val ∧ h.val ≤ 1000) :
    cerScanD line (c, h) i =
      (do let c' ← (if reads h then ceres_read_dma c line i.1 i.2.2.2 else ok c); ok ((), (c', b))) := by
  unfold cerScanD
  rw [i32_add_eq h 2#i32 b (by scalar_tac) (by scalar_tac) (by scalar_tac)]
  simp

/-- Where window `j`'s pair comes from beside the DMA, the run into the
window `lo`: Kani's relation at `j` (2 to 38); at 39 too, OAM giving the
Y ceres latched; at 40, window 39 run from there, its run into window 40
`lo`. -/
def AnchorD (line : Line) (j : U8) (n0 : NetSide) (c : CeresSide) (y : U8) (lo : Bool) : Prop :=
  (2 ≤ j.val ∧ j.val ≤ 38 ∧ related_dma n0 c line j lo = ok true) ∨
  (j = 39#u8 ∧ related_dma n0 c line j lo = ok true ∧ y = c.latches.y) ∨
  (j = 40#u8 ∧ y = c.latches.y ∧
    ∃ m l39, related_dma m c line 39#u8 l39 = ok true ∧ net_window_dma m line 39#u8 y l39 lo = ok n0)

theorem anchorD_range {line j n0 c y lo} (ha : AnchorD line j n0 c y lo) :
    2 ≤ j.val ∧ j.val ≤ 40 := by
  rcases ha with ⟨h2, h38, -⟩ | ⟨rfl, -⟩ | ⟨rfl, -⟩
  · omega
  · simp
  · simp

/-- From its anchor, window `j` runs, its run `lo` throughout (`j`'s
last edge is no A edge but in odd windows, so a dot that changes the run
there is the next one's). -/
theorem anchorD_window (kStep : KaniScanStepDma) (kTail : KaniScanTailDma) {line j n0 c y lo}
    (ha : AnchorD line j n0 c y lo) (hi : Bool) (hrun : lo = hi ∨ j.val % 2 = 1) :
    ∃ n4, net_window_dma n0 line j y lo hi = ok n4 := by
  rcases ha with ⟨h2, h38, hr⟩ | ⟨rfl, hr, rfl⟩ | ⟨rfl, rfl, m, l39, hr, hw⟩
  · obtain ⟨n4, -, hn, -⟩ := window_ok_dma kStep y hi hr h2 h38 hrun
    exact ⟨n4, hn⟩
  · obtain ⟨w39, -, -, h39, -⟩ := tail_ok_dma kTail hi hr
    exact ⟨w39, h39⟩
  · rcases hrun with rfl | h
    · obtain ⟨w39, w40, -, h39, h40, -⟩ := tail_ok_dma kTail lo hr
      rw [hw, Result.ok.injEq] at h39
      subst h39
      exact ⟨w40, h40⟩
    · simp at h

/-- Window `j`'s first edge run beside the DMA, its run `lo`. -/
def Mid1D (line : Line) (j : U8) (n : NetSide) (c : CeresSide) (y : U8) (lo : Bool) : Prop :=
  ∃ n0 h0, AnchorD line j n0 c y lo ∧ h0.val = 4 * (j.val : Int) - 2 ∧
    net_edge_dma n0 h0 line y lo = ok n

/-- Window `j`'s first three edges run beside the DMA, its run `lo`. -/
def Mid3D (line : Line) (j : U8) (n : NetSide) (c : CeresSide) (y : U8) (lo : Bool) : Prop :=
  ∃ n0 h0 h1, AnchorD line j n0 c y lo ∧ h0.val = 4 * (j.val : Int) - 2 ∧
    h1.val = 4 * (j.val : Int) - 1 ∧
    (do let n1 ← net_edge_dma n0 h0 line y lo; edge2D line n1 h1 y y lo) = ok n

/-- A window that runs, its first edge does. -/
theorem window_first_dma {line n0 j y lo hi n4} {h0 : I32}
    (hw : net_window_dma n0 line j y lo hi = ok n4) (hj : j.val ≤ 100)
    (hh0 : h0.val = 4 * (j.val : Int) - 2) : ∃ n1, net_edge_dma n0 h0 line y lo = ok n1 := by
  obtain ⟨h1, hh1⟩ := i32_next h0 1 (by constructor <;> omega) (by omega)
  obtain ⟨h3, hh3⟩ := i32_next h0 2 (by constructor <;> omega) (by omega)
  obtain ⟨h3', hh3'⟩ := i32_next h3 1 (by constructor <;> omega) (by omega)
  rw [net_window_dma_split n0 line j y lo hi hj h0 h1 h3' hh0 hh1 (by omega)] at hw
  obtain ⟨n1, hn1, -⟩ := bind_eq_ok hw
  exact ⟨n1, hn1⟩

/-- A window that runs, from its first three edges: its last. -/
theorem window_last_dma {line n0 j y lo hi n4 n} {h0 h1 h : I32}
    (hw : net_window_dma n0 line j y lo hi = ok n4) (hj : j.val ≤ 100)
    (hh0 : h0.val = 4 * (j.val : Int) - 2) (hh1 : h1.val = 4 * (j.val : Int) - 1)
    (hh : h.val = 4 * (j.val : Int) + 1)
    (hn : (do let n1 ← net_edge_dma n0 h0 line y lo; edge2D line n1 h1 y y lo) = ok n) :
    net_edge_dma n h line y hi = ok n4 := by
  rw [net_window_dma_split n0 line j y lo hi hj h0 h1 h (by omega) (by omega) (by omega)] at hw
  obtain ⟨n1, hn1, hn⟩ := bind_eq_ok hn
  simp only [hn1, bind_ok, hn] at hw
  exact hw

/-- From a window's first edge, a dot with the window's Y and run: its
next two edges, ceres reading nothing. -/
theorem mid1_dot_dma (kStep : KaniScanStepDma) (kTail : KaniScanTailDma) {line j n c y lo}
    {h : I32} (hm : Mid1D line j n c y lo) (hh : h.val = 4 * (j.val : Int) - 1) (hid : Bool) :
    ∃ n' b, netScanD line (n, h) (y, y, lo, hid) = ok ((), (n', b)) ∧
      cerScanD line (c, h) (y, y, lo, hid) = ok ((), (c, b)) ∧
      b.val = 4 * (j.val : Int) + 1 ∧ Mid3D line j n' c y lo := by
  obtain ⟨n0, h0, ha, hh0, hn⟩ := hm
  have hj := anchorD_range ha
  obtain ⟨n4, hw⟩ := anchorD_window kStep kTail ha lo (Or.inl rfl)
  obtain ⟨a, hav⟩ := i32_next h 1 (by constructor <;> omega) (by omega)
  obtain ⟨b, hbv⟩ := i32_next h 2 (by constructor <;> omega) (by omega)
  rw [net_window_dma_split n0 line j y lo lo (by omega) h0 h b hh0 (by scalar_tac)
    (by scalar_tac)] at hw
  rw [hn, bind_ok] at hw
  obtain ⟨n', hn', -⟩ := bind_eq_ok hw
  have hr : reads h = false := by simp [reads, hh]
  refine ⟨n', b, ?_, ?_, by scalar_tac, n0, h0, h, ha, hh0, hh, by simp [hn, hn']⟩
  · rw [netScanD_eq line n h a b _ hav hbv (by scalar_tac)]
    rw [edge2D_eq line n h a y y lo hav (by scalar_tac)] at hn'
    simp only at hn' ⊢
    obtain ⟨n1, hn1, hn'⟩ := bind_eq_ok hn'
    simp [hn1, hn']
  · rw [cerScanD_eq line c h b _ hbv (by scalar_tac), hr]
    simp

/-- The scan's end beside the DMA: windows 39 and 40 and the edge `162`
run, from a pair related at 39. -/
def EndedD (line : Line) (n : NetSide) (c : CeresSide) : Prop :=
  ∃ m lo hi, related_dma m c line 39#u8 lo = ok true ∧ tail_dma m line c.latches.y lo hi = ok n

/-- The Y the tail is given after window `j`'s read, hidden by `lo` or
not: the one ceres's latches hold. -/
def tailY (c : CeresSide) (y : U8) (lo : Bool) : U8 := if lo then c.latches.y else y

/-- From a window's third edge, a dot with the window's Y, a run `r` (the
window's, or any at an A edge), the read hidden by the window's run `lo`,
and the next window's Y (from window 38 on, the Y ceres's latches hold
after the read): the window's last edge, ceres's read of its sprite (up to
38), and the next window's first edge, the run into it `r`; or, after
window 40, the scan's last edge. -/
theorem mid3_dot_dma (kStep : KaniScanStepDma) (kTail : KaniScanTailDma) {line j n c y lo}
    {h : I32} (hm : Mid3D line j n c y lo) (hh : h.val = 4 * (j.val : Int) + 1) (y2 : U8)
    (r : Bool) (hrun : lo = r ∨ j.val % 2 = 1) (hf : 38 ≤ j.val → y2 = tailY c y lo) :
    ∃ n' c' b, netScanD line (n, h) (y, y2, r, lo) = ok ((), (n', b)) ∧
      cerScanD line (c, h) (y, y2, r, lo) = ok ((), (c', b)) ∧ b.val = 4 * (j.val : Int) + 3 ∧
      ((∃ j' : U8, j'.val = j.val + 1 ∧ Mid1D line j' n' c' y2 r) ∨
        (j.val = 40 ∧ EndedD line n' c')) := by
  obtain ⟨n0, h0, h1, ha, hh0, hh1, hn⟩ := hm
  have hj := anchorD_range ha
  obtain ⟨a, hav⟩ := i32_next h 1 (by constructor <;> omega) (by omega)
  obtain ⟨b, hbv⟩ := i32_next h 2 (by constructor <;> omega) (by omega)
  have hnet : ∀ n4 n5, net_edge_dma n h line y r = ok n4 → net_edge_dma n4 a line y2 r = ok n5 →
      netScanD line (n, h) (y, y2, r, lo) = ok ((), (n5, b)) := by
    intro n4 n5 h4 h5
    rw [netScanD_eq line n h a b _ hav hbv (by constructor <;> omega)]
    simp [h4, h5]
  have hab : a.val = 4 * ((j.val + 1 : Nat) : Int) - 2 := by push_cast; omega
  rcases ha with ⟨h2, h38, hr⟩ | ⟨rfl, hr, hy⟩ | ⟨rfl, hy, m, l39, hr, hw0⟩
  · -- Kani's window: ceres reads its sprite, the pair is related at `j + 1`.
    obtain ⟨n4, c', hw, hc, hr'⟩ := window_ok_dma kStep y r hr h2 h38 hrun
    have h4 := window_last_dma hw (by omega) hh0 hh1 hh hn
    have hrd : reads h = true := by simp [reads, hh]; omega
    have hcer : cerScanD line (c, h) (y, y2, r, lo) = ok ((), (c', b)) := by
      rw [cerScanD_eq line c h b _ hbv (by constructor <;> omega), hrd]
      simp [hc]
    obtain ⟨j', hj', hj'v⟩ := spec_ok_exists (U8.add_spec (x := j) (y := 1#u8) (by scalar_tac))
    have hj'1 : j'.val = j.val + 1 := by simpa using hj'v
    have hr1 := hr' j' hj'1
    by_cases h37 : j.val ≤ 37
    · obtain ⟨n7, -, h7, -⟩ := window_ok_dma kStep y2 r hr1 (by omega) (by omega) (Or.inl rfl)
      obtain ⟨n6, h6⟩ := window_first_dma (h0 := a) h7 (by omega) (by rw [hj'1]; exact hab)
      refine ⟨n6, c', b, hnet n4 n6 h4 h6, hcer, by omega, Or.inl ⟨j', hj'1, n4, a, ?_, ?_, h6⟩⟩
      · exact Or.inl ⟨by omega, by omega, hr1⟩
      · rw [hj'1]; exact hab
    · have h39 : j' = 39#u8 := UScalar.eq_of_val_eq (by simp; omega)
      subst h39
      have hy2 := hf (by omega)
      have hlat := read_dma_latches hc
      have hy2' : y2 = c'.latches.y := by rw [hy2, hlat]; rfl
      subst hy2'
      obtain ⟨w39, w40, nf, hw39, -, -⟩ := tail_ok_dma kTail r hr1
      obtain ⟨n6, h6⟩ := window_first_dma (h0 := a) hw39 (by simp) (by simp; omega)
      refine ⟨n6, c', b, hnet n4 n6 h4 h6, hcer, by omega,
        Or.inl ⟨39#u8, hj'1, n4, a, Or.inr (Or.inl ⟨rfl, hr1, rfl⟩), by simp; omega, h6⟩⟩
  · -- Window 39, the tail's: no read; window 40 starts, its run `r`.
    subst hy
    have hy2 := hf (by simp)
    have hy2' : y2 = c.latches.y := by rw [hy2]; unfold tailY; split <;> rfl
    subst hy2'
    obtain ⟨w39, w40, nf, hw39, hw40, -⟩ := tail_ok_dma kTail r hr
    have h4 := window_last_dma hw39 (by simp) hh0 hh1 hh hn
    obtain ⟨n6, h6⟩ := window_first_dma (h0 := a) hw40 (by simp) (by simp at hh ⊢; omega)
    have hrd : reads h = false := by simp [reads, hh]
    refine ⟨n6, c, b, hnet w39 n6 h4 h6, ?_, by omega,
      Or.inl ⟨40#u8, by simp, w39, a, Or.inr (Or.inr ⟨rfl, rfl, n0, lo, hr, hw39⟩),
        by simp at hh ⊢; omega, h6⟩⟩
    rw [cerScanD_eq line c h b _ hbv (by constructor <;> omega), hrd]
    simp
  · -- Window 40: no read; the scan's last edge, `162`, its run the window's.
    subst hy
    have hy2 := hf (by simp)
    have hy2' : y2 = c.latches.y := by rw [hy2]; unfold tailY; split <;> rfl
    subst hy2'
    have hlr : lo = r := by
      rcases hrun with e | e
      · exact e
      · simp at e
    subst hlr
    obtain ⟨w39, w40, nf, hw39, hw40, hf162, -⟩ := tail_ok_dma kTail lo hr
    rw [hw0, Result.ok.injEq] at hw39
    subst hw39
    have h4 := window_last_dma hw40 (by simp) hh0 hh1 hh hn
    have ha162 : a = 162#i32 := IScalar.eq_of_val_eq (by simp at hh ⊢; omega)
    subst ha162
    have hrd : reads h = false := by simp [reads, hh]
    refine ⟨nf, c, b, hnet w40 nf h4 hf162, ?_, by omega, Or.inr ⟨by simp, m, l39, lo, hr, ?_⟩⟩
    · rw [cerScanD_eq line c h b _ hbv (by constructor <;> omega), hrd]
      simp
    · simp [tail_dma, hw0, hw40, hf162]

/-! ### The lead-in beside the DMA, a dot at a time -/

/-- The lead-in after `k` dots beside the DMA, from the line's end, both
sides' latches the same (`scan-latches-equal-at-start`), OAM giving `ys`,
the DMA's runs `rs`. -/
def LeadWD (line : Line) (k : Nat) (n : NetSide) (c : CeresSide) (ys : LeadYs) (rs : LeadRuns) :
    Prop :=
  ∃ count ns held n0 c0, count ≤ ceres_netlist.oam_scan.SLOTS ∧ line.ly < 144#u8 ∧
    net_at_line_end count ns ⟨held, held⟩ = ok n0 ∧ ceres_at_line_end held = ok c0 ∧
    leadNetD line n0 ys rs k = ok n ∧ leadCerD line c0 ys rs k = ok c

/-- The inputs the lead-in's dot `k` must be given: the Ys of
`leadFits`, the run of the dot before but at the A edges `-3` (dot 2) and
`5` (dot 6), and at a read the run of the dot before hiding it. -/
def leadFitsD (k : Nat) (ys : LeadYs) (rs : LeadRuns) (i : ScanInD) : Prop :=
  leadFits k ys (i.1, i.2.1) ∧
    match k with
    | 0 => True
    | 1 => i.2.2.1 = rs.1
    | 2 => i.2.2.2 = rs.1
    | 3 | 5 => i.2.2.1 = rs.2.1
    | 4 => i.2.2.1 = rs.2.1 ∧ i.2.2.2 = rs.2.1
    | _ => i.2.2.2 = rs.2.1

/-- The lead-in's runs with dot `k`'s new one. -/
def runsNext (k : Nat) (rs : LeadRuns) (i : ScanInD) : LeadRuns :=
  match k with
  | 0 => (i.2.2.1, rs.2)
  | 2 => (rs.1, i.2.2.1, rs.2.2)
  | 6 => (rs.1, rs.2.1, i.2.2.1)
  | _ => rs

theorem runsNext_fits {k ys rs i} (hk : k < 6) (hf : leadFitsD k ys rs i) :
    leadRun (runsNext k rs i) k = i.2.2.1 := by
  obtain ⟨-, hf⟩ := hf
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp_all [leadRun, runsNext]

theorem leadH_valD (k : Nat) (hk : k < 6) : (leadH k).val = 2 * (k : Int) - 7 :=
  leadH_val k hk

/-- Ceres over a lead-in dot beside the DMA: its read, in dots 2 and 4,
hidden by the run of the dot before. -/
theorem leadCerD_succ (line : Line) (c0 : CeresSide) (ys : LeadYs) (rs : LeadRuns) (k : Nat)
    (hk : k < 6) :
    leadCerD line c0 ys rs (k + 1) = (do
      let c ← leadCerD line c0 ys rs k
      if reads (leadH k) then ceres_read_dma c line (leadYs ys k).1 (leadRun rs (k - 1))
        else ok c) := by
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [leadCerD, reads, leadH, leadYs, leadRun]

theorem leadNetD_prefix {line n0 ys rs v} : ∀ {m k : Nat}, leadNetD line n0 ys rs m = ok v →
    k ≤ m → ∃ u, leadNetD line n0 ys rs k = ok u := by
  intro m
  induction m generalizing v with
  | zero => intro k h hk; exact ⟨v, by rw [Nat.le_zero.1 hk]; exact h⟩
  | succ m ih =>
    intro k h hk
    rcases Nat.lt_or_eq_of_le hk with hk | rfl
    · simp only [leadNetD] at h
      obtain ⟨u, hu, -⟩ := bind_eq_ok h
      exact ih hu (by omega)
    · exact ⟨v, h⟩

theorem leadCerD_prefix {line c0 ys rs C} (h6 : leadCerD line c0 ys rs 6 = ok C) (k : Nat)
    (hk : k ≤ 6) : ∃ c, leadCerD line c0 ys rs k = ok c := by
  simp only [leadCerD] at h6
  obtain ⟨c1, hc1, -⟩ := bind_eq_ok h6
  match k, hk with
  | 0, _ | 1, _ | 2, _ => exact ⟨c0, rfl⟩
  | 3, _ | 4, _ => exact ⟨c1, hc1⟩
  | 5, _ | 6, _ => exact ⟨C, by simp only [leadCerD]; exact h6⟩

/-- The lead-in, the same Ys and runs up to dot `k`, holds for the Ys and
runs dot `k` brings. -/
theorem leadWD_next {line k n c ys rs} (i : ScanInD) (hk : k < 6)
    (hw : LeadWD line k n c ys rs) :
    LeadWD line k n c (ysNext k ys (i.1, i.2.1)) (runsNext k rs i) := by
  obtain ⟨count, ns, held, n0, c0, hc, hl, hn, hce, hN, hC⟩ := hw
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ =>
    exact ⟨count, ns, held, n0, c0, hc, hl, hn, hce,
      by simpa [ysNext, runsNext, leadNetD, leadYs, leadRun, edge2D] using hN,
      by simpa [ysNext, runsNext, leadCerD] using hC⟩

/-- The hidden read a fitting lead-in dot is given, with the runs it
brings: the run of the dot before. -/
theorem leadFitsD_hidden {k ys rs i} (hk : k < 6) (hf : leadFitsD k ys rs i)
    (hr : reads (leadH k) = true) : i.2.2.2 = leadRun (runsNext k rs i) (k - 1) := by
  obtain ⟨-, hf⟩ := hf
  match k, hk with
  | 0, _ | 1, _ | 3, _ | 5, _ => simp [reads, leadH] at hr
  | 2, _ | 4, _ => simp_all [leadRun, runsNext]

/-- A lead-in dot but the last, its inputs fitting: both sides step, into
the lead-in a dot on. -/
-- @assumes scan-lead-in-dma-agrees
theorem lead_dot_dma (kLead : KaniScanLeadInDma) {line k n c ys rs} {h : I32} (i : ScanInD)
    (hk : k < 6) (hw : LeadWD line k n c ys rs) (hh : h.val = 2 * (k : Int) - 7)
    (hf : leadFitsD k ys rs i) :
    ∃ n' c' b ys' rs', netScanD line (n, h) i = ok ((), (n', b)) ∧
      cerScanD line (c, h) i = ok ((), (c', b)) ∧ b.val = 2 * ((k + 1 : Nat) : Int) - 7 ∧
      LeadWD line (k + 1) n' c' ys' rs' ∧ ys' = ysNext k ys (i.1, i.2.1) ∧
      rs' = runsNext k rs i := by
  have hw' := leadWD_next i hk hw
  have hy := ysNext_fits hk hf.1
  have hru := runsNext_fits hk hf
  have hhid := leadFitsD_hidden hk hf
  generalize ysNext k ys (i.1, i.2.1) = ys' at hw' hy
  generalize runsNext k rs i = rs' at hw' hru hhid
  obtain ⟨count, ns, held, n0, c0, hc, hl, hn, hce, hN, hC⟩ := hw'
  obtain ⟨N, -, C, -, hN6, -, hC6, -, -⟩ := lead_ok_dma kLead ys' rs' hc hl hn hce
  obtain ⟨n', hn'⟩ := leadNetD_prefix hN6 (k := k + 1) (by omega)
  obtain ⟨c', hc'⟩ := leadCerD_prefix hC6 (k + 1) (by omega)
  have hH : h = leadH k := IScalar.eq_of_val_eq (by rw [leadH_val k hk]; exact hh)
  subst hH
  obtain ⟨b, hbv⟩ := i32_next (leadH k) 2 (by rw [leadH_val k hk]; constructor <;> omega)
    (by omega)
  rw [leadNetD, hN, bind_ok, hy, hru] at hn'
  rw [leadCerD_succ line c0 ys' rs' k hk, hC, bind_ok, hy] at hc'
  refine ⟨n', c', b, ys', rs', ?_, ?_, by rw [hbv, leadH_val k hk]; push_cast; omega,
    ⟨count, ns, held, n0, c0, hc, hl, hn, hce, ?_, ?_⟩, rfl, rfl⟩
  · unfold netScanD
    rw [hn', bind_ok, i32_add_eq _ 2#i32 b hbv (by scalar_tac) (by scalar_tac)]
    simp
  · unfold cerScanD
    by_cases hr : reads (leadH k) = true
    · simp only [hr, ↓reduceIte] at hc' ⊢
      rw [hhid hr, hc', bind_ok, i32_add_eq _ 2#i32 b hbv (by scalar_tac) (by scalar_tac)]
      simp
    · simp only [Bool.not_eq_true] at hr
      rw [hr] at hc' ⊢
      simp only [Bool.false_eq_true, ↓reduceIte] at hc' ⊢
      rw [hc', bind_ok, i32_add_eq _ 2#i32 b hbv (by scalar_tac) (by scalar_tac)]
      simp
  · rw [leadNetD, hN, bind_ok, hy, hru]; exact hn'
  · rw [leadCerD_succ line c0 ys' rs' k hk, hC, bind_ok, hy]; exact hc'

/-- The lead-in's last dot, with sprite 2's Y, any run (`5` is an A edge),
the read hidden by the run before: its edge `5` and ceres's read of sprite
2 end the lead-in, related at window 2; then window 2's first edge, the
run into it the dot's. -/
-- @assumes scan-lead-in-dma-agrees
-- @assumes scan-step-dma-agrees
theorem lead_last_dma (kLead : KaniScanLeadInDma) (kStep : KaniScanStepDma) {line n c ys rs}
    {h : I32} (i : ScanInD) (hw : LeadWD line 6 n c ys rs) (hh : h.val = 5) (hf : i.1 = ys.y2)
    (hhid : i.2.2.2 = rs.2.1) :
    ∃ n' c' b, netScanD line (n, h) i = ok ((), (n', b)) ∧
      cerScanD line (c, h) i = ok ((), (c', b)) ∧ b.val = 7 ∧
      Mid1D line 2#u8 n' c' i.2.1 i.2.2.1 := by
  have hw' : LeadWD line 6 n c ys (rs.1, rs.2.1, i.2.2.1) := by
    obtain ⟨count, ns, held, n0, c0, hc, hl, hn, hce, hN, hC⟩ := hw
    exact ⟨count, ns, held, n0, c0, hc, hl, hn, hce,
      by simpa [leadNetD, leadRun, edge2D] using hN, by simpa [leadCerD] using hC⟩
  obtain ⟨count, ns, held, n0, c0, hc, hl, hn, hce, hN, hC⟩ := hw'
  obtain ⟨N, N', C, C', hN6, hN', hC6, hC', hr⟩ :=
    lead_ok_dma kLead ys (rs.1, rs.2.1, i.2.2.1) hc hl hn hce
  rw [hN, Result.ok.injEq] at hN6
  rw [hC, Result.ok.injEq] at hC6
  subst hN6 hC6
  obtain ⟨n7, -, h7, -⟩ := window_ok_dma kStep i.2.1 i.2.2.1 hr (by simp) (by simp) (Or.inl rfl)
  obtain ⟨a, hav⟩ := i32_next h 1 (by constructor <;> omega) (by omega)
  obtain ⟨b, hbv⟩ := i32_next h 2 (by constructor <;> omega) (by omega)
  obtain ⟨n6, h6⟩ := window_first_dma (h0 := a) h7 (by simp) (by simp; omega)
  have h5 : h = 5#i32 := IScalar.eq_of_val_eq (by simp [hh])
  subst h5
  have hrd : reads 5#i32 = true := by simp [reads]
  refine ⟨n6, C', b, ?_, ?_, by omega, N', a, Or.inl ⟨by simp, by simp, hr⟩, by simp; omega, h6⟩
  · rw [netScanD_eq line n 5#i32 a b i hav hbv (by simp)]
    simp only at hN'
    simp [hf, hN', h6]
  · rw [cerScanD_eq line c 5#i32 b i hbv (by simp), hrd]
    simp only at hC'
    simp [hf, hhid, hC']

/-! ### The scan beside the DMA, a dot at a time -/

/-- The scan's pairs between its dots beside the DMA. -/
def ScanRelD (line : Line) (s : NetSide × I32) (t : CeresSide × I32) : Prop :=
  s.2 = t.2 ∧
    ((∃ (k : Nat) (ys : LeadYs) (rs : LeadRuns), k ≤ 6 ∧ s.2.val = 2 * (k : Int) - 7 ∧
        LeadWD line k s.1 t.1 ys rs) ∨
      (∃ j y lo, s.2.val = 4 * (j.val : Int) - 1 ∧ Mid1D line j s.1 t.1 y lo) ∨
      (∃ j y lo, s.2.val = 4 * (j.val : Int) + 1 ∧ Mid3D line j s.1 t.1 y lo))

/-- The scan ended beside the DMA. -/
def ScanEndD (line : Line) (s : NetSide × I32) (t : CeresSide × I32) : Prop :=
  s.2 = t.2 ∧ s.2.val = 163 ∧ EndedD line s.1 t.1

/-- The inputs the scan beside the DMA leaves out (the module's doc). -/
-- @difference-unshown
def ScanDotKD (line : Line) (s : NetSide × I32) (t : CeresSide × I32) (i _ : ScanInD) : Prop :=
  let c := t.1
  (∃ (k : Nat) (ys : LeadYs) (rs : LeadRuns), k ≤ 6 ∧ s.2.val = 2 * (k : Int) - 7 ∧
      LeadWD line k s.1 c ys rs ∧
      ¬ (if k < 6 then leadFitsD k ys rs i else i.1 = ys.y2 ∧ i.2.2.2 = rs.2.1)) ∨
    (∃ j y lo, s.2.val = 4 * (j.val : Int) - 1 ∧ Mid1D line j s.1 c y lo ∧
      ¬ (i.1 = y ∧ i.2.1 = y ∧ i.2.2.1 = lo)) ∨
    (∃ j y lo, s.2.val = 4 * (j.val : Int) + 1 ∧ Mid3D line j s.1 c y lo ∧
      ¬ (i.1 = y ∧ (38 ≤ j.val → i.2.1 = tailY c y lo) ∧ (lo = i.2.2.1 ∨ j.val % 2 = 1) ∧
        i.2.2.2 = lo))

/-- The scan's dot beside the DMA as a block: from the pairs `ScanRelD`
relates, a dot leaves them related, or, at the scan's end, ended. -/
-- @assumes scan-lead-in-dma-agrees
-- @assumes scan-step-dma-agrees
-- @assumes scan-tail-dma-agrees
theorem scan_dot_steps_dma (kStep : KaniScanStepDma) (kLead : KaniScanLeadInDma)
    (kTail : KaniScanTailDma) (line : Line) :
    StepsInto (netScanD line) (cerScanD line) (fun i j => i = j) (fun _ _ => True)
      (ScanDotKD line) (ScanRelD line) (fun s t => ScanRelD line s t ∨ ScanEndD line s t) := by
  rintro ⟨n, h⟩ ⟨c, h'⟩ ⟨hh', hr⟩ i _ rfl
  simp only at hh' hr
  subst hh'
  rcases hr with ⟨k, ys, rs, hk, hh, hw⟩ | ⟨j, y, lo, hh, hm⟩ | ⟨j, y, lo, hh, hm⟩
  · rcases Nat.lt_or_eq_of_le hk with hk6 | rfl
    · by_cases hf : leadFitsD k ys rs i
      · obtain ⟨n', c', b, ys', rs', hn, hc, hb, hw', -⟩ := lead_dot_dma kLead i hk6 hw hh hf
        exact Or.inr ⟨(), (n', b), (), (c', b), hn, hc, trivial,
          Or.inl ⟨rfl, Or.inl ⟨k + 1, ys', rs', hk6, hb, hw'⟩⟩⟩
      · exact Or.inl (Or.inl ⟨k, ys, rs, hk, hh, hw, by simpa [hk6] using hf⟩)
    · by_cases hf : i.1 = ys.y2 ∧ i.2.2.2 = rs.2.1
      · obtain ⟨n', c', b, hn, hc, hb, hm'⟩ :=
          lead_last_dma kLead kStep i hw (by simpa using hh) hf.1 hf.2
        exact Or.inr ⟨(), (n', b), (), (c', b), hn, hc, trivial,
          Or.inl ⟨rfl, Or.inr (Or.inl ⟨2#u8, i.2.1, i.2.2.1, by simp [hb], hm'⟩)⟩⟩
      · exact Or.inl (Or.inl ⟨6, ys, rs, hk, hh, hw, by simpa using hf⟩)
  · by_cases hf : i.1 = y ∧ i.2.1 = y ∧ i.2.2.1 = lo
    · obtain ⟨i1, i2, i3, i4⟩ := i
      simp only at hf
      obtain ⟨rfl, rfl, rfl⟩ := hf
      obtain ⟨n', b, hn, hc, hb, hm'⟩ := mid1_dot_dma kStep kTail hm hh i4
      exact Or.inr ⟨(), (n', b), (), (c, b), hn, hc, trivial,
        Or.inl ⟨rfl, Or.inr (Or.inr ⟨j, _, _, hb, hm'⟩)⟩⟩
    · exact Or.inl (Or.inr (Or.inl ⟨j, y, lo, hh, hm, hf⟩))
  · by_cases hf : i.1 = y ∧ (38 ≤ j.val → i.2.1 = tailY c y lo) ∧
        (lo = i.2.2.1 ∨ j.val % 2 = 1) ∧ i.2.2.2 = lo
    · obtain ⟨i1, i2, i3, i4⟩ := i
      simp only at hf
      obtain ⟨rfl, hf2, hrun, rfl⟩ := hf
      obtain ⟨n', c', b, hn, hc, hb, hnext⟩ := mid3_dot_dma kStep kTail hm hh i2 i3 hrun hf2
      refine Or.inr ⟨(), (n', b), (), (c', b), hn, hc, trivial, ?_⟩
      rcases hnext with ⟨j', hj', hm'⟩ | ⟨h40, he⟩
      · exact Or.inl ⟨rfl, Or.inr (Or.inl ⟨j', i2, i3, by rw [hb, hj']; push_cast; ring, hm'⟩)⟩
      · exact Or.inr ⟨rfl, by rw [hb, h40]; rfl, he⟩
    · exact Or.inl (Or.inr (Or.inr ⟨j, y, lo, hh, hm, hf⟩))

/-- The scan's start beside the DMA: from the line's end, both sides'
latches the same, at half dot `-7`. -/
theorem scan_starts_dma {count ns held line n0 c0} {h : I32} (ys : LeadYs) (rs : LeadRuns)
    (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns ⟨held, held⟩ = ok n0) (hce : ceres_at_line_end held = ok c0)
    (hh : h.val = -7) : ScanRelD line (n0, h) (c0, h) :=
  ⟨rfl, Or.inl ⟨0, ys, rs, by omega, by simp [hh], count, ns, held, n0, c0, hc, hl, hn, hce, rfl,
    rfl⟩⟩

/-- The scan's end beside the DMA: the netlist's slots hold ceres's first
ten sprites on the line, and its scan has stopped
(`netlist_scan_tail_dma`). -/
-- @assumes scan-tail-dma-agrees
theorem scan_end_saves_dma (kTail : KaniScanTailDma) {line s t} (he : ScanEndD line s t) :
    slots_are s.1 t.1 t.1.found = ok true ∧ ¬ s.1.scan.scanning := by
  obtain ⟨-, -, m, lo, hi, hr, ht⟩ := he
  obtain ⟨w39, w40, n, h39, h40, h162, hs, hns⟩ := tail_ok_dma kTail hi hr
  unfold tail_dma at ht
  simp only [h39, h40, h162, bind_ok, Result.ok.injEq] at ht
  subst ht
  exact ⟨hs, hns⟩

end ceres_core.scan
