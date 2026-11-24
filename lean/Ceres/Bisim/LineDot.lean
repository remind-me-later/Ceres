import Ceres.Bisim.Store
import Ceres.Bisim.Mode3Fed
import Ceres.Bisim.Length
open Aeneas Aeneas.Std Result

/-!
# The netlist's dot over the whole line

One netlist dot for the line, whatever its phase: the scan's dot with the
store (`Store.lean`'s `lineStore`: the scan's edge, OAM's even latches as
its comparator takes them, the pipeline's edge on the scan's outputs, the
store's edge; twice). In the scan it is the scan phase's dot; in mode 3
and HBlank, the scan ended, it is the pipeline fed by the idle scan
(`lineIdle`, `Mode3Fed.lean`'s `netFed`), the latches and the store aside:
an ended scan's edge takes no Y (its CENO is low, so its comparator saves
nothing), so the Y the line's latches give it is any Y.

The latches here are the scan's: outside the scan, the netlist's OAM
latches are the sprite fetch's, which no proof reads, and the scan's start
takes them as any.
-/

namespace ceres_core.linedot
open ceres_core.bisim (bind_eq_ok)
open ceres_netlist.oam_scan

/-- The scan's comparator matches a Y or not: it always decides. -/
theorem y_match_ok (y ly : U8) (tall : Bool) : ∃ b, NetScan.y_match y ly tall = ok b := by
  unfold NetScan.y_match
  obtain ⟨d, hd, -⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.add_spec (x := UScalar.cast .U16 y) (y := UScalar.cast .U16 (~~~ ly))
      (by
        have h1 := UScalar.cast_val_mod_pow_greater_numBits_eq .U16 y (by decide)
        have h2 := UScalar.cast_val_mod_pow_greater_numBits_eq .U16 (~~~ ly) (by decide)
        have := y.hBounds
        have := (~~~ ly).hBounds
        simp only [UScalarTy.numBits] at *
        scalar_tac))
  simp [lift, hd]

/-- With CENO low the comparator saves nothing, whatever the Y. -/
theorem save_enable_off {s : NetScan} (hc : s.ceno = false) (w : Bool) (y ly : U8) (tall : Bool) :
    NetScan.save_enable s w y ly tall = ok false := by
  obtain ⟨b, hb⟩ := y_match_ok y ly tall
  simp [NetScan.save_enable, hb, hc]

/-- An edge of a scan with CENO low takes no Y. -/
theorem edge_y_free {s : NetScan} (hc : s.ceno = false) (clocks : Clocks) (y y' : U8)
    (tall : Bool) : NetScan.edge s clocks y tall = NetScan.edge s clocks y' tall := by
  unfold NetScan.edge
  simp only [save_enable_off hc]

/-- So does the scan's edge at a half dot. -/
theorem scan_edge_y_free {s : NetScan} (hc : s.ceno = false) (h : I32)
    (line : ppu.display.objects.relation.Line) (y y' : U8) :
    ppu.display.objects.relation.scan_edge_at s h line y =
      ppu.display.objects.relation.scan_edge_at s h line y' := by
  unfold ppu.display.objects.relation.scan_edge_at
  simp only [edge_y_free hc _ y y']

/-- OAM's latches settle, whatever their inputs. -/
theorem settle_ok (l : ceres_netlist.oam.NetOamLatches) (inp : ceres_netlist.oam.OamInputs)
    (d : U8) : ∃ l', ceres_netlist.oam.NetOamLatches.settle l inp d = ok l' := by
  unfold ceres_netlist.oam.NetOamLatches.settle ceres_netlist.oam.OamInputs.latch_open
    ceres_netlist.oam.OamInputs.precharge ceres_netlist.oam.OamInputs.mode2
  simp only [bind_ok]
  split_ifs <;> simp

/-- With CENO low the scan saves no sprite. -/
theorem save_off {s : NetScan} (hc : s.ceno = false) (w : Bool) (y ly : U8) (tall : Bool) :
    NetScan.save s w y ly tall = ok none := by
  simp [NetScan.save, save_enable_off hc]

/-- The scan's side's edge from a scan with CENO low that its edge leaves
low: the scan's edge alone (`scan_edge_at`, any Y), the latches and the
index the store latches as they go, and no slot filled. -/
theorem net_edge_idle {side : ppu.display.objects.relation.NetSide} {h : I32}
    {line : ppu.display.objects.relation.Line} {y y' : U8} {s1 : NetScan}
    (hc : side.scan.ceno = false) (hr : -8 ≤ h.val ∧ h.val ≤ 1000)
    (hs1 : ppu.display.objects.relation.scan_edge_at side.scan h line y' = ok s1)
    (hc1 : s1.ceno = false) :
    ∃ nol i2, ppu.display.objects.relation.net_edge side h line y =
      ok { side with scan := s1, latches := nol, scanned := i2 } := by
  rw [scan_edge_y_free hc h line y' side.latches.second] at hs1
  unfold ppu.display.objects.relation.scan_edge_at at hs1
  unfold ppu.display.objects.relation.net_edge
  obtain ⟨i, hi, hs1⟩ := bind_eq_ok hs1
  obtain ⟨i1, hi1, hs1⟩ := bind_eq_ok hs1
  obtain ⟨b, hb, hs1⟩ := bind_eq_ok hs1
  obtain ⟨b1, hb1, hs1⟩ := bind_eq_ok hs1
  obtain ⟨b2, hb2, hs1⟩ := bind_eq_ok hs1
  obtain ⟨b3, hb3, -⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.add_spec (x := h) (y := 913#i32) (by scalar_tac) (by scalar_tac))
  have hw : ∃ w, ppu.display.objects.relation.wosu h = ok w := by
    unfold ppu.display.objects.relation.wosu
    simp [hb3, lift]
  obtain ⟨w, hw⟩ := hw
  simp only [hi, hi1, hb, hb1, hb2, hs1, hw, bind_ok]
  split
  · obtain ⟨nol, hnol⟩ := settle_ok side.latches
      { scanning := s1.scanning, run := false, dma_phi := false, wuvu := b1, wosu := w,
        fetch_read := false, fetch_hold := false } y
    exact ⟨nol, side.scan.index, by simp [hnol, save_off hc1]⟩
  · obtain ⟨nol, hnol⟩ := settle_ok side.latches
      { scanning := s1.scanning, run := false, dma_phi := false, wuvu := b1, wosu := w,
        fetch_read := false, fetch_hold := false } y
    exact ⟨nol, side.scanned, by simp [hnol, save_off hc1]⟩

/-- The line's clock dividers decide in range. -/
theorem wuvu_ok {h : I32} (hr : -8 ≤ h.val ∧ h.val ≤ 1000) :
    ∃ b, ppu.display.objects.relation.wuvu h = ok b := by
  obtain ⟨i, hi, -⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.add_spec (x := h) (y := 912#i32) (by scalar_tac) (by scalar_tac))
  unfold ppu.display.objects.relation.wuvu
  simp [hi, lift]

theorem wosu_ok {h : I32} (hr : -8 ≤ h.val ∧ h.val ≤ 1000) :
    ∃ b, ppu.display.objects.relation.wosu h = ok b := by
  obtain ⟨i, hi, -⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.add_spec (x := h) (y := 913#i32) (by scalar_tac) (by scalar_tac))
  unfold ppu.display.objects.relation.wosu
  simp [hi, lift]

/-- The store's edge after a scan with CENO low: its X kept, OAM's odd
latches as they go. -/
theorem store_edge_idle {xs odd} {net : ppu.display.objects.relation.NetSide} {h : I32}
    {line : ppu.display.objects.relation.Line} (x : U8) (hc : net.scan.ceno = false)
    (hr : -8 ≤ h.val ∧ h.val ≤ 1000) :
    ∃ odd', ppu.display.objects.relation.store_edge xs odd net h line x = ok (xs, odd') := by
  obtain ⟨b, hb⟩ := wuvu_ok hr
  obtain ⟨w, hw⟩ := wosu_ok hr
  have hoi : ppu.display.objects.relation.scan_oam_inputs net h = ok
      { scanning := net.scan.scanning, run := false, dma_phi := false, wuvu := b, wosu := w,
        fetch_read := false, fetch_hold := false } := by
    simp [ppu.display.objects.relation.scan_oam_inputs, hb, hw]
  obtain ⟨odd1, hodd⟩ := settle_ok odd
    { scanning := net.scan.scanning, run := false, dma_phi := false, wuvu := b, wosu := w,
      fetch_read := false, fetch_hold := false } x
  exact ⟨odd1, by simp [ppu.display.objects.relation.store_edge, hoi, hodd, hw, save_off hc,
    ceres_netlist.render_edge.save_x]⟩

/-- An ended scan's CENO is low. -/
theorem ended_ceno {s : NetScan} (h : ppu.display.objects.relation.scan_ended s = ok true) :
    s.ceno = false := by
  unfold ppu.display.objects.relation.scan_ended at h
  simp_all

/-- The X OAM gives for a sprite is decided. -/
theorem x_of_ok (oamX : Std.Array U8 40#usize) (k : U8) :
    ∃ x, ppu.display.objects.relation.x_of oamX k = ok x := by
  unfold ppu.display.objects.relation.x_of
  split
  · rename_i hk
    obtain ⟨x, hx, -⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec oamX (UScalar.cast .Usize k) (by
        have := UScalar.cast_val_mod_pow_greater_numBits_eq .Usize k (by
          simp [UScalarTy.numBits])
        simp only [Std.Array.length] at *
        scalar_tac))
    exact ⟨x, by simp [lift, hx]⟩
  · exact ⟨0#u8, rfl⟩

open ceres_core.rest (lineIdle KaniScanEnded ended_edge)

/-- The line's dot from an ended scan, in mode 3 and HBlank: its scan, its
half dot and its pipeline are the idle scan's with the pipeline fed by it
(`lineIdle`), whatever Ys either takes; the scan's side keeps its slots,
the latches and the store's X going as they do. -/
-- @assumes scan-outputs
theorem lineStore_idle (kE : KaniScanEnded) {line : ppu.display.objects.relation.Line}
    {oamX : Std.Array U8 40#usize} {side : ppu.display.objects.relation.NetSide} {h : I32}
    {pipe : ceres_netlist.render_edge.NetPipeline} {odd : ceres_netlist.oam.NetOamLatches}
    {ys ys' : U8 × U8} {frees} {s2 : NetScan} {b : I32}
    {p2 : ceres_netlist.render_edge.NetPipeline}
    (he : ppu.display.objects.relation.scan_ended side.scan = ok true)
    (hlo : 163 ≤ h.val) (hhi : h.val ≤ 902)
    (hid : lineIdle line ((side.scan, h), pipe) (ys', frees) = ok ((), ((s2, b), p2))) :
    ∃ side' odd', ceres_core.rest.lineStore line oamX (((side, h), pipe), odd) (ys, frees) =
      ok ((), (((side', b), p2), odd')) ∧ side'.scan = s2 ∧ side'.slots = side.slots := by
  unfold lineIdle at hid
  obtain ⟨s1, hs1, hid⟩ := bind_eq_ok hid
  obtain ⟨e1, he1, hid⟩ := bind_eq_ok hid
  obtain ⟨q1, hq1, hid⟩ := bind_eq_ok hid
  obtain ⟨a, ha, hid⟩ := bind_eq_ok hid
  obtain ⟨t2, ht2, hid⟩ := bind_eq_ok hid
  obtain ⟨e2, he2, hid⟩ := bind_eq_ok hid
  obtain ⟨q2, hq2, hid⟩ := bind_eq_ok hid
  obtain ⟨b', hb', hid⟩ := bind_eq_ok hid
  simp only [Result.ok.injEq, Prod.mk.injEq] at hid
  obtain ⟨-, ⟨rfl, rfl⟩, rfl⟩ := hid
  have hav := ceres_core.mode3.i32_add_val ha
  -- The first edge: the scan stays ended.
  obtain ⟨s1', -, hs1', hend1, -⟩ := ended_edge (line := line) kE ys'.1 he hlo (by omega) frees.1
  rw [hs1] at hs1'
  obtain rfl := Result.ok_injective hs1'
  obtain ⟨t2', -, ht2', hend2, -⟩ := ended_edge (line := line) (h := a) kE ys'.2 hend1
    (by simp at hav; omega) (by simp at hav; omega) frees.2
  rw [ht2] at ht2'
  obtain rfl := Result.ok_injective ht2'
  have hr1 : -8 ≤ h.val ∧ h.val ≤ 1000 := ⟨by omega, by omega⟩
  have hr2 : -8 ≤ a.val ∧ a.val ≤ 1000 := by simp at hav; constructor <;> omega
  obtain ⟨nol1, i1, hn1⟩ := net_edge_idle (y := ys.1) (ended_ceno he) hr1 hs1 (ended_ceno hend1)
  obtain ⟨x1, hx1⟩ := x_of_ok oamX s1.index
  obtain ⟨odd1, hodd1⟩ := store_edge_idle (xs := q1.xs) (odd := odd)
    (net := { side with scan := s1, latches := nol1, scanned := i1 }) (line := line) x1
    (ended_ceno hend1) hr1
  obtain ⟨nol2, i2, hn2⟩ :=
    net_edge_idle (side := { side with scan := s1, latches := nol1, scanned := i1 })
      (y := ys.2) (ended_ceno hend1) hr2 ht2 (ended_ceno hend2)
  obtain ⟨x2, hx2⟩ := x_of_ok oamX t2.index
  obtain ⟨odd2, hodd2⟩ := store_edge_idle (xs := q2.xs) (odd := odd1)
    (net := { side with scan := t2, latches := nol2, scanned := i2 }) (line := line) x2
    (ended_ceno hend2) hr2
  refine ⟨{ side with scan := t2, latches := nol2, scanned := i2 }, odd2, ?_, rfl, rfl⟩
  simp [ceres_core.rest.lineStore, hn1, he1, hq1, hx1, hodd1, ha, hn2, he2, hq2, hx2,
    hodd2, hb', ceres_core.rest.with_xs_self]

/-- Mode 3's fed dot is the pipeline fed by the idle scan, as HBlank's:
where `netFed` goes through, `lineIdle` leaves the same scan, half dot and
pipeline. -/
theorem fed_idle {x : ceres_netlist.render_edge.NetPipeline ×
      (ppu.display.objects.relation.Line × (NetScan × I32))} {i : ceres_core.mode3.FedIn} {o s}
    (h : ceres_core.mode3.netFed x i = ok (o, s)) :
    lineIdle x.2.1 ((x.2.2.1, x.2.2.2), x.1) (i.2.2, i.2.1) = ok ((), ((s.2.2.1, s.2.2.2), s.1)) := by
  unfold ceres_core.mode3.netFed at h
  obtain ⟨⟨e, s'⟩, hfe, h⟩ := bind_eq_ok h
  obtain ⟨⟨o', p'⟩, hn, h⟩ := bind_eq_ok h
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  unfold ceres_core.mode3.fedEdges at hfe
  obtain ⟨n1, hn1, hfe⟩ := bind_eq_ok hfe
  obtain ⟨e1, he1, hfe⟩ := bind_eq_ok hfe
  obtain ⟨a, ha, hfe⟩ := bind_eq_ok hfe
  obtain ⟨n2, hn2, hfe⟩ := bind_eq_ok hfe
  obtain ⟨e2, he2, hfe⟩ := bind_eq_ok hfe
  obtain ⟨b, hb, hfe⟩ := bind_eq_ok hfe
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hfe)
  unfold ceres_core.mode3.netStep ceres_core.mode3.netDot at hn
  obtain ⟨p1, hp1, hn⟩ := bind_eq_ok hn
  obtain ⟨t1, -, hn⟩ := bind_eq_ok hn
  obtain ⟨p2, hp2, hn⟩ := bind_eq_ok hn
  obtain ⟨t2, -, hn⟩ := bind_eq_ok hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  simp [lineIdle, hn1, he1, hp1, ha, hn2, he2, hp2, hb]

end ceres_core.linedot
