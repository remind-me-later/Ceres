import Ceres.Bisim.Mode3Latches
import Ceres.Bisim.LineLatches
import Ceres.Bisim.Mode3Fed

/-!
# OAM's latches over the netlist's line in mode 3

The netlist's side of the latches' proof: a dot of the line in mode 3, the
latches settled after each edge (`lineDotDL`), the CPU off OAM and no OAM
DMA, leaves them holding the sprite `latch_edge` takes at the dot's two
edges (`held_edge`), the index lines going on as `latch_edge`'s.
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.mode3

open ceres_core.bisim ceres_core.linedot
open ceres_core.mode3 (Held)
open ceres_core.ppu.display.background.relation.latches
open ceres_core.ppu.display.objects.relation
open ceres_netlist.render_edge
open ceres_netlist.oam

/-- An edge whose scan ends without `ceno` saves nothing: the slots stay. -/
theorem net_edge_dma_slots {net n1 : NetSide} {h : I32} {line : Line} {y : U8} {r : Bool}
    (h1 : net_edge_dma net h line y r = ok n1) (hc : n1.scan.ceno = false) :
    n1.slots = net.slots := by
  unfold ppu.display.objects.relation.net_edge_dma at h1
  iterate 9 obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨o, ho, hF⟩ := bind_eq_ok h1
  have hDs := save_tail hF
  rw [save_off (by rw [← hDs.1]; exact hc)] at ho
  obtain rfl := Result.ok_injective ho
  simp only [Result.ok.injEq] at hF
  subst hF
  rfl

theorem ended_scanning {s : ceres_netlist.oam_scan.NetScan} (h : scan_ended s = ok true) :
    s.scanning = false := by
  unfold ppu.display.objects.relation.scan_ended at h
  simp_all

/-- An edge leaves the store's slots' sprites as they were. -/
theorem latch_edge_ids {s s' : Latching} {p : NetPipeline} (h : latch_edge s p = ok s') :
    s'.ids = s.ids := by
  unfold latch_edge at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨s1, hs1, h⟩ := bind_eq_ok h
  obtain ⟨m, -, h⟩ := bind_eq_ok h
  obtain ⟨l, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  cases b <;> simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hs1 <;>
    subst hs1 <;> rfl

/-- What a dot of mode 3 needs of the pipeline after one of its edges: mode
3 on, the scan's address not driven. -/
def Rendering (p : NetPipeline) : Prop := p.mode3 = true ∧ p.inputs.ceno = false

/-- The address is not OAM's page. -/
def OffOam (addr : U16) : Prop := ∃ i, addr >>> 8#i32 = ok i ∧ i ≠ 254#u16

/-- A dot of the netlist's line in mode 3, OAM's latches settled
(`lineDotDL`), the CPU off OAM and no DMA: from latches holding the sprite
`taken`, they hold the one `latch_edge` takes at the dot's two edges
(`p1`, `p2`), and the index lines and slots go on as `latch_edge`'s. Mode 3
may end at the second edge: the index lines then take the scan's record. -/
-- @assumes scan-outputs
theorem net_dot_latches {n n' : NetLine} {i : LineIn} {o : Bool} {s : Latching} {e0 o0 : U8}
    {hold0 : Bool} (hb : n.h.val ≤ 873) (hs : NotScanning n)
    (hd : lineDotDL n i false = ok (o, n'))
    (hids : n.side.slots = s.ids) (hix : n.index = s.lines) (hl0 : s.lines.val < 40)
    (hcpu1 : OffOam i.2.1.1.addr) (hcpu2 : OffOam i.2.1.2.addr)
    (hH : Held n.side.latches n.odd s.taken (arraysOf n) e0 o0 hold0)
    (hp : ∀ n1 e1 p1 a n2 e2 p2,
      net_edge_dma n.side n.h n.line (ysOf n).1 false = ok n1 →
      ceres_core.rest.outInputs n1.scan n.h i.2.1.1 = ok e1 → NetPipeline.edge n.pipe e1 = ok p1 →
      n.h + 1#i32 = ok a → net_edge_dma n1 a n.line (ysOf n).2 false = ok n2 →
      ceres_core.rest.outInputs n2.scan a i.2.1.2 = ok e2 → NetPipeline.edge p1 e2 = ok p2 →
      Rendering p1 ∧ p2.inputs.ceno = false ∧
        (∀ s1, latch_edge s p1 = ok s1 → s1.lines.val < 40)) :
    ∀ n1 e1 p1 a n2 e2 p2,
      net_edge_dma n.side n.h n.line (ysOf n).1 false = ok n1 →
      ceres_core.rest.outInputs n1.scan n.h i.2.1.1 = ok e1 → NetPipeline.edge n.pipe e1 = ok p1 →
      n.h + 1#i32 = ok a → net_edge_dma n1 a n.line (ysOf n).2 false = ok n2 →
      ceres_core.rest.outInputs n2.scan a i.2.1.2 = ok e2 → NetPipeline.edge p1 e2 = ok p2 →
      ∃ s1 s2 hold, latch_edge s p1 = ok s1 ∧ latch_edge s1 p2 = ok s2 ∧
        fetch_hold p2 = ok hold ∧ n'.pipe = p2 ∧ (p2.mode3 = true → n'.index = s2.lines) ∧
        (p2.mode3 = false → n'.index = n'.side.scanned) ∧ n'.side.slots = s.ids ∧
        Held n'.side.latches n'.odd s2.taken (arraysOf n) e0 o0 hold := by
  intro n1' e1' p1' a' n2' e2' p2' g1 g2 g3 g4 g5 g6 g7
  obtain ⟨hs0, hs2⟩ := hs
  have hh10 : n.h.val ≤ 10000 := by omega
  unfold lineDotDL at hd
  obtain ⟨n1, hn1, hd⟩ := bind_eq_ok hd
  obtain ⟨e1, he1, hd⟩ := bind_eq_ok hd
  obtain ⟨p1, hp1, hd⟩ := bind_eq_ok hd
  obtain ⟨st1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨x1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨⟨xs1, od1⟩, hr1, hd⟩ := bind_eq_ok hd
  obtain ⟨q1, hq1, hd⟩ := bind_eq_ok hd
  obtain ⟨ix1, hix1, hd⟩ := bind_eq_ok hd
  obtain ⟨a, ha, hd⟩ := bind_eq_ok hd
  obtain ⟨n2D, hn2D, hd⟩ := bind_eq_ok hd
  obtain ⟨e2, he2, hd⟩ := bind_eq_ok hd
  obtain ⟨p2, hp2, hd⟩ := bind_eq_ok hd
  obtain ⟨st2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨x2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨⟨xs2, od2⟩, hr2, hd⟩ := bind_eq_ok hd
  obtain ⟨q2, hq2, hd⟩ := bind_eq_ok hd
  obtain ⟨ix2, hix2, hd⟩ := bind_eq_ok hd
  obtain ⟨bb, hbb, hd⟩ := bind_eq_ok hd
  simp only [Result.ok.injEq, Prod.mk.injEq] at hd
  obtain ⟨-, hn'⟩ := hd
  have hd1 := hs2 n.side.latches false n1 hn1
  have hn1c : n1.scan.ceno = false := ended_ceno hd1.1
  have hxs1 : xs1 = p1.xs := store_dma_xs hn1c hr1
  subst hxs1
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simpa using this
  have ha10 : a.val ≤ 10000 := by omega
  have hslots1 : n1.slots = s.ids := (net_edge_dma_slots hn1 hn1c).trans hids
  -- the second edge's scan, whatever the latches the first settled
  obtain ⟨q, hq, hqP⟩ := line_latches_ok n1 od1 n.side.latches n.odd n.reading
    { p1 with xs := p1.xs } n.index n.h hh10 i.2.1.1.addr false i.1.1 (arraysOf n)
  obtain rfl : q = q1 := Result.ok_injective (hq.symm.trans hq1)
  have hqscan : q.2.1.scan = n1.scan := by
    have := congrArg (fun s : NetSide => s.scan) hqP
    exact this
  have hqsc : q.2.1.scanned = n1.scanned := by
    have := congrArg (fun s : NetSide => s.scanned) hqP
    exact this
  have hqsl : q.2.1.slots = n1.slots := by
    have := congrArg (fun s : NetSide => s.slots) hqP
    exact this
  have hn2e : scan_ended n2D.scan = ok true :=
    hd1.2 a q.2.1.latches n2D ha (by rw [← hqP]; exact hn2D)
  have hn2c : n2D.scan.ceno = false := ended_ceno hn2e
  have hxs2 : xs2 = p2.xs := store_dma_xs hn2c hr2
  subst hxs2
  obtain ⟨m2, hm2, hm2s, hm2d, hm2l⟩ := net_edge_dma_latch (S := q.2.1) (S' := n1)
    (y := (ysOf n).2) (r := false) ha10 (by rw [hqscan]; exact hn1c) hqscan.symm hqsc.symm
    hqsl.symm hn2D hn2c
  -- the plain chain is the dot's
  obtain rfl : n1' = n1 := Result.ok_injective (g1.symm.trans hn1)
  obtain rfl : e1' = e1 := Result.ok_injective (g2.symm.trans he1)
  obtain rfl : p1' = p1 := Result.ok_injective (g3.symm.trans hp1)
  obtain rfl : a' = a := Result.ok_injective (g4.symm.trans ha)
  obtain rfl : n2' = m2 := Result.ok_injective (g5.symm.trans hm2)
  obtain rfl : e2' = e2 := Result.ok_injective (g6.symm.trans (by rw [hm2s]; exact he2))
  have hp2' : NetPipeline.edge p1' e2' = ok p2 := hp2
  obtain rfl : p2' = p2 := Result.ok_injective (g7.symm.trans hp2')
  obtain ⟨⟨hm1, hc1⟩, hc2, hl1⟩ := hp _ _ _ _ _ _ _ g1 g2 g3 g4 g5 g6 g7
  -- the first edge
  obtain ⟨i1, hi1, ho1⟩ := hcpu1
  obtain ⟨phi1, hphi1⟩ := dma_phi_ok n.h hh10
  have hs1scan : n1'.scan.scanning = false := ended_scanning hd1.1
  obtain ⟨s1, net1, odd1, hold1, he_1, -, hll1, hnet1, hH1⟩ :=
    held_edge (odd := od1) (reading := n.reading) (addr := i.2.1.1.addr) (bus := i.1.1)
      hs1scan hi1 ho1 hphi1 (fun _ => hl0) hH
  have hq1v : q = (false, net1, odd1) := by
    have : { p1' with xs := p1'.xs } = p1' := by cases p1'; rfl
    rw [this, hix] at hq
    exact Result.ok_injective (hq.symm.trans hll1)
  subst hq1v
  have hixv : ix1 = s1.lines := by
    have : { p1' with xs := p1'.xs } = p1' := by cases p1'; rfl
    rw [this] at hix1
    have hsl : net1.slots = s.ids := hqsl.trans hslots1
    exact Result.ok_injective (hix1.symm.trans (index_lines_latch hm1 hc1 he_1 hsl hix))
  subst hixv
  -- the second
  have hids1 := latch_edge_ids he_1
  obtain ⟨i2, hi2, ho2⟩ := hcpu2
  obtain ⟨phi2, hphi2⟩ := dma_phi_ok a' ha10
  have hs2scan : n2D.scan.scanning = false := ended_scanning hn2e
  obtain ⟨s2, net2, odd2, hold2, he_2, hh2, hll2, hnet2, hH2⟩ :=
    held_edge (odd := od2) (reading := false) (addr := i.2.1.2.addr) (bus := i.1.2)
      hs2scan hi2 ho2 hphi2 (fun _ => hl1 s1 he_1) hH1
  have hxs : { p2' with xs := p2'.xs } = p2' := by cases p2'; rfl
  rw [hxs] at hq2 hix2 hn'
  have hq2v : q2 = (false, net2, odd2) := Result.ok_injective (hq2.symm.trans hll2)
  subst hq2v
  have hsl2 : net2.slots = s1.ids := by
    have h2 : n2D.slots = s.ids :=
      (net_edge_dma_slots hn2D hn2c).trans (hqsl.trans hslots1)
    rw [hids1, ← h2]
    have := congrArg (fun s : NetSide => s.slots) hnet2
    exact this
  have hix2v : p2'.mode3 = true → ix2 = s2.lines := fun hm2' =>
    Result.ok_injective (hix2.symm.trans (index_lines_latch hm2' hc2 he_2 hsl2 rfl))
  have hix2e : p2'.mode3 = false → ix2 = net2.scanned := by
    intro hm2'
    unfold index_lines at hix2
    simp only [hm2', Bool.false_and, Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hix2
    exact hix2.symm
  have hbv : bb.val = n.h.val + 2 := by
    have := ceres_core.mode3.i32_add_val hbb
    simpa using this
  rw [endLine_of_ne (by simp only; omega)] at hn'
  subst hn'
  exact ⟨s1, s2, hold2, he_1, he_2, hh2, rfl, hix2v, hix2e, hsl2.trans hids1, hH2⟩

/-- The scan's outputs hold its `ceno`. -/
theorem out_ceno {scan : ceres_netlist.oam_scan.NetScan} {h : I32} {f e}
    (k : ceres_core.rest.outInputs scan h f = ok e) : e.ceno = scan.ceno := by
  unfold ceres_core.rest.outInputs at k
  obtain ⟨_, -, k⟩ := bind_eq_ok k
  obtain ⟨_, -, k⟩ := bind_eq_ok k
  obtain ⟨_, -, k⟩ := bind_eq_ok k
  rw [Result.ok.injEq] at k
  subst k
  rfl

/-- With the scan ended, the dot's two edges feed the pipeline what the fed
dot's do (`fedEdges`), whatever the latches. -/
-- @assumes scan-outputs
theorem fed_chain (kE : ceres_core.rest.KaniScanEnded) {n : NetLine} {i : LineIn} {e s'}
    (hs : NotScanning n) (hlo : 163 ≤ n.h.val) (hhi : n.h.val ≤ 873)
    (hf : fedEdges (n.line, (n.side.scan, n.h)) (i.2.2, (i.2.1, ysOf n)) = ok (e, s')) :
    ∃ n1 a n2, net_edge_dma n.side n.h n.line (ysOf n).1 false = ok n1 ∧
      ceres_core.rest.outInputs n1.scan n.h i.2.1.1 = ok e.1 ∧ n.h + 1#i32 = ok a ∧
      net_edge_dma n1 a n.line (ysOf n).2 false = ok n2 ∧
      ceres_core.rest.outInputs n2.scan a i.2.1.2 = ok e.2 ∧
      e.1.ceno = false ∧ e.2.ceno = false := by
  have he := hs.1
  unfold fedEdges at hf
  obtain ⟨s1, hs1, hf⟩ := bind_eq_ok hf
  obtain ⟨e1, he1, hf⟩ := bind_eq_ok hf
  obtain ⟨a, ha, hf⟩ := bind_eq_ok hf
  obtain ⟨s2, hs2, hf⟩ := bind_eq_ok hf
  obtain ⟨e2, he2, hf⟩ := bind_eq_ok hf
  obtain ⟨b, -, hf⟩ := bind_eq_ok hf
  obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective hf)
  simp only at hs1 he1 ha hs2 he2
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simpa using this
  obtain ⟨s1', -, hs1', hend1, -⟩ := ceres_core.rest.ended_edge (line := n.line) kE (ysOf n).1 he
    (Or.inl hlo) (by omega) i.2.1.1
  rw [hs1] at hs1'
  obtain rfl := Result.ok_injective hs1'
  obtain ⟨s2', -, hs2', hend2, -⟩ := ceres_core.rest.ended_edge (line := n.line) (h := a) kE
    (ysOf n).2 hend1 (Or.inl (by omega)) (by omega) i.2.1.2
  rw [hs2] at hs2'
  obtain rfl := Result.ok_injective hs2'
  obtain ⟨nol1, i1, hn1, -⟩ := net_edge_idle (y := (ysOf n).1) (ended_ceno he)
    (by omega) hs1 (ended_ceno hend1)
  obtain ⟨nol2, i2, hn2, -⟩ := net_edge_idle
    (side := { n.side with scan := s1, latches := nol1, scanned := i1 })
    (y := (ysOf n).2) (ended_ceno hend1) (by omega) hs2 (ended_ceno hend2)
  refine ⟨{ n.side with scan := s1, latches := nol1, scanned := i1 }, a,
    { n.side with scan := s2, latches := nol2, scanned := i2 }, ?_, he1, ha, ?_, he2, (out_ceno he1).trans (ended_ceno hend1),
    (out_ceno he2).trans (ended_ceno hend2)⟩
  · rw [net_edge_dma_off _ _ _ _ (by omega)]
    exact hn1
  · rw [net_edge_dma_off _ _ _ _ (by omega)]
    exact hn2

end ceres_core.mode3
