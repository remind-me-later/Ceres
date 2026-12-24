import Ceres.Bisim.Store
import Ceres.Bisim.OamYs
import Ceres.Bisim.Mode3Fed
import Ceres.Bisim.Length
import Ceres.Bisim.Rest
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

The dot also says whether mode 3 ended in it, from the pipeline's stop
check, which always decides (`stop_mode3_ok`: its match loop runs over the
store's ten slots), so the line's dot goes through wherever `lineStore`
does (`lineDot_of_store`). It ends nothing in HBlank, where the mode 3 latch
is low past the dot's first edge (`lineDot_hblank`: at rest, or fallen at
HBlank's first edge after the stop), nor in the scan, where the pixel
counter is cleared and the stop cannot rise (`lineDot_scan`). Past the
line's last edge (`904`) the line is the next, at its first edge (`-7`),
LY one more (`endLine`).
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
      ok { side with scan := s1, latches := nol, scanned := i2 } ∧
      (i2 = side.scanned ∨ i2 = side.scan.index) := by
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
    exact ⟨nol, side.scan.index, by simp [hnol, save_off hc1], Or.inr rfl⟩
  · obtain ⟨nol, hnol⟩ := settle_ok side.latches
      { scanning := s1.scanning, run := false, dma_phi := false, wuvu := b1, wosu := w,
        fetch_read := false, fetch_hold := false } y
    exact ⟨nol, side.scanned, by simp [hnol, save_off hc1], Or.inl rfl⟩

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

/-- An ended scan's index is its last sprite's. -/
theorem ended_index {s : NetScan} (h : ppu.display.objects.relation.scan_ended s = ok true) :
    s.index = 39#u8 := by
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
    (hlo : ceres_core.rest.EndedAt line h) (hhi : h.val ≤ 903)
    (hid : lineIdle line ((side.scan, h), pipe) (ys', frees) = ok ((), ((s2, b), p2))) :
    ∃ side' odd', ceres_core.rest.lineStore line oamX (((side, h), pipe), odd) (ys, frees) =
      ok ((), (((side', b), p2), odd')) ∧ side'.scan = s2 ∧ side'.slots = side.slots ∧
      (side.scanned = 39#u8 → side'.scanned = 39#u8) := by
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
  have hlo8 : -8 ≤ h.val := by rcases hlo with h1 | h1 <;> omega
  obtain ⟨s1', -, hs1', hend1, -⟩ := ended_edge (line := line) kE ys'.1 he hlo (by omega) frees.1
  rw [hs1] at hs1'
  obtain rfl := Result.ok_injective hs1'
  obtain ⟨t2', -, ht2', hend2, -⟩ := ended_edge (line := line) (h := a) kE ys'.2 hend1
    (hlo.succ (by simpa using hav)) (by simp at hav; omega) frees.2
  rw [ht2] at ht2'
  obtain rfl := Result.ok_injective ht2'
  have hr1 : -8 ≤ h.val ∧ h.val ≤ 1000 := ⟨by omega, by omega⟩
  have hr2 : -8 ≤ a.val ∧ a.val ≤ 1000 := by simp at hav; constructor <;> omega
  obtain ⟨nol1, i1, hn1, hsc1⟩ :=
    net_edge_idle (y := ys.1) (ended_ceno he) hr1 hs1 (ended_ceno hend1)
  obtain ⟨x1, hx1⟩ := x_of_ok oamX s1.index
  obtain ⟨odd1, hodd1⟩ := store_edge_idle (xs := q1.xs) (odd := odd)
    (net := { side with scan := s1, latches := nol1, scanned := i1 }) (line := line) x1
    (ended_ceno hend1) hr1
  obtain ⟨nol2, i2, hn2, hsc2⟩ :=
    net_edge_idle (side := { side with scan := s1, latches := nol1, scanned := i1 })
      (y := ys.2) (ended_ceno hend1) hr2 ht2 (ended_ceno hend2)
  obtain ⟨x2, hx2⟩ := x_of_ok oamX t2.index
  obtain ⟨odd2, hodd2⟩ := store_edge_idle (xs := q2.xs) (odd := odd1)
    (net := { side with scan := t2, latches := nol2, scanned := i2 }) (line := line) x2
    (ended_ceno hend2) hr2
  refine ⟨{ side with scan := t2, latches := nol2, scanned := i2 }, odd2, ?_, rfl, rfl, ?_⟩
  · simp [ceres_core.rest.lineStore, hn1, he1, hq1, hx1, hodd1, ha, hn2, he2, hq2, hx2,
      hodd2, hb', ceres_core.rest.with_xs_self]
  · intro h39
    have e0 := ended_index he
    have e1 := ended_index hend1
    simp only at hsc1 hsc2 ⊢
    rcases hsc2 with rfl | rfl
    · rcases hsc1 with rfl | rfl <;> assumption
    · exact e1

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

open ceres_netlist.render_edge (NetPipeline)
open ceres_core.ppu.display.background.relation.rest (Free)

/-- One turn of the match loop, by `loop`'s equation. -/
theorem matches_loop_step (i : U8) (a : Std.Array U8 10#usize) (enabled : Bool) (m : U16)
    (slot : Usize) :
    NetPipeline.matches_loop i a enabled m slot =
      Std.bind (NetPipeline.matches_loop.body i a enabled m slot) fun r =>
        match r with
        | .cont (m, s) => NetPipeline.matches_loop i a enabled m s
        | .done y => ok y := by
  unfold NetPipeline.matches_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨m, s⟩ | y <;> rfl

/-- The match loop, from any slot up to the last, goes through the slots. -/
theorem matches_loop_spec (i : U8) (a : Std.Array U8 10#usize) (enabled : Bool) (m : U16)
    (slot : Usize) (hs : slot.val ≤ 10) :
    NetPipeline.matches_loop i a enabled m slot ⦃ _ => True ⦄ := by
  rw [matches_loop_step]
  unfold NetPipeline.matches_loop.body
  by_cases hj : slot < ceres_netlist.render_edge.SLOTS
  · simp only [hj, ↓reduceIte]
    have hj' : slot.val < 10 := by simpa [ceres_netlist.render_edge.SLOTS] using hj
    step as ⟨x, hx⟩
    split
    · step as ⟨y, hy⟩
      step as ⟨s', hs'⟩
      exact matches_loop_spec i a enabled _ s' (by scalar_tac)
    · step as ⟨s', hs'⟩
      exact matches_loop_spec i a enabled _ s' (by scalar_tac)
  · simp [hj]
termination_by 10 - slot.val
decreasing_by all_goals scalar_tac

/-- The pipeline's stop check always decides: its match loop goes
through the store's ten slots. -/
theorem stop_mode3_ok (p : NetPipeline) : ∃ b, NetPipeline.stop_mode3 p = ok b := by
  obtain ⟨m, hm, -⟩ := ceres_core.scan.spec_ok_exists
    (matches_loop_spec p.px p.xs
      ((p.mode3 && !p.inputs.ceno) && (p.inputs.lcdc &&& ceres_netlist.render_edge.LCDC_OBJ_EN != 0#u8))
      0#u16 0#usize (by simp))
  exact ⟨(p.px = ceres_netlist.render_edge.STOP_PX) && (m = 0#u16),
    by simp [NetPipeline.stop_mode3, NetPipeline.matches, lift, hm]⟩

/-- The netlist's line, between two dots: the scan's side (the scan, OAM's
even latches as the scan's comparator takes them, the index the store
latches, the slots) at the line's half dot, the pixel pipeline, OAM's odd
latches (the store's X), the line being drawn (LY and LCDC's object size)
and a copy of OAM: each sprite's X and Y, which the scan and the store read,
and its tile and attributes, which the line's dots leave (the CPU reads
them). -/
structure NetLine where
  side : ppu.display.objects.relation.NetSide
  h : I32
  pipe : NetPipeline
  odd : ceres_netlist.oam.NetOamLatches
  line : ppu.display.objects.relation.Line
  oamX : Std.Array U8 40#usize
  oamY : Std.Array U8 40#usize
  oamT : Std.Array U8 40#usize
  oamA : Std.Array U8 40#usize
  /-- VRAM's bytes (the page 8000 to 9FFF, `a - 8000`): render's pipeline reads
  them and the CPU reads and writes them under mode 3's lock; no edge of the line
  changes them. -/
  vram : Nat → U8
  /-- The store's index lines (`index_lines`), and whether the CPU was on
  FExx with its read strobe high after the edge before (`line_latches`). -/
  index : U8
  reading : Bool
  /-- The registers the CPU writes and no edge does, which render holds. -/
  regs : ppu.display.glue.CpuRegisters

/-- The Ys OAM gives the line's dot from `n.h`: its two edges', the line's
own. -/
def ysOf (n : NetLine) : U8 × U8 := 
  (ceres_core.oam_ys.yAt n.oamY n.h.val, ceres_core.oam_ys.yAt n.oamY (n.h.val + 1))

/-- The line's dot's input: what OAM's latches take in from the CPU and the
DMA at its two edges besides the CPU's address and the DMA's run
(`OamBus`, read by `line_latches` only: the Ys OAM gives the scan are the
line's own, `ysOf`; the CPU's OAM write is an input beside it,
`Sketch/DmgOam.lean`'s `WIn`), the inputs render takes that the scan does
not drive, and the mixer's SCX (ceres's, which the netlist's dot does not
read). -/
abbrev LineIn := (ppu.display.objects.relation.OamBus × ppu.display.objects.relation.OamBus) ×
  ((Free × Free) × U8)

/-- OAM's bus with neither the CPU's read nor the DMA's source on it (what
the line took before `line_latches`; `Sketch/DmgOamRead.lean`'s `mcN` gives
it until the M-cycle's read and DMA reach the line's edges). -/
def quietBus : ppu.display.objects.relation.OamBus :=
  { rd := false, clk_t4 := false, dma_index := 0#u8, source := none }

/-- The next line's LY: one more, back to 0 after line 153. -/
def nextLy (ly : U8) : U8 := if ly.val < 153 then ⟨BitVec.ofNat _ (ly.val + 1)⟩ else 0#u8

theorem nextLy_val {ly : U8} (h : ly.val < 153) : (nextLy ly).val = ly.val + 1 := by
  simp only [nextLy, h, ↓reduceIte]
  show (BitVec.ofNat 8 (ly.val + 1)).toNat = ly.val + 1
  simp only [BitVec.toNat_ofNat]
  omega

/-- The line at its end: past the line's last edge (`904`), the next line
at its first (`-7`), LY one more (render's steps at `904`,
`mapping-line-inputs`), LCDC's object size held, and the slots' record of
the scan's saves cleared for the next scan (the store's X are the
pipeline's, which its edge empties at the line's start). -/
def endLine (n : NetLine) : NetLine :=
  if n.h = 905#i32 then
    { n with
      h := (-7)#i32
      line := { n.line with ly := nextLy n.line.ly }
      side := { n.side with slots := ppu.display.objects.relation.NO_SPRITES } }
  else n

/-- Short of the line's end, the line is as it was. -/
theorem endLine_of_ne {n : NetLine} (h : n.h.val ≠ 905) : endLine n = n := by
  have : n.h ≠ 905#i32 := fun e => h (by rw [e]; rfl)
  simp [endLine, this]

/-- The netlist's dot over the whole line: `lineStore`'s two edges, with
whether mode 3 stopped in it: its stop risen at the second edge, the mode 3
latch (XYMU) set past the first (in HBlank the stop pulses for a sprite at
X 167, the latch fallen by then: at HBlank's first edge, `end_agrees`). -/
def lineDot (n : NetLine) (i : LineIn) : Result (Bool × NetLine) := do
  let n1 ← ppu.display.objects.relation.net_edge n.side n.h n.line (ysOf n).1
  let e1 ← ceres_core.rest.outInputs n1.scan n.h i.2.1.1
  let p1 ← NetPipeline.edge n.pipe e1
  let s1 ← NetPipeline.stop_mode3 p1
  let x1 ← ppu.display.objects.relation.x_of n.oamX n1.scan.index
  let r1 ← ppu.display.objects.relation.store_edge p1.xs n.odd n1 n.h n.line x1
  let a ← n.h + 1#i32
  let n2 ← ppu.display.objects.relation.net_edge n1 a n.line (ysOf n).2
  let e2 ← ceres_core.rest.outInputs n2.scan a i.2.1.2
  let p2 ← NetPipeline.edge { p1 with xs := r1.1 } e2
  let s2 ← NetPipeline.stop_mode3 p2
  let x2 ← ppu.display.objects.relation.x_of n.oamX n2.scan.index
  let r2 ← ppu.display.objects.relation.store_edge p2.xs r1.2 n2 a n.line x2
  let b ← n.h + 2#i32
  ok (p1.mode3 && !s1 && s2,
    endLine { n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2 })

/-- The line's dot's state is `lineStore`'s, the line and OAM's Xs kept, at
the line's end the next line's (`endLine`). -/
theorem lineDot_store {n : NetLine} {i : LineIn} {o n'} (h : lineDot n i = ok (o, n')) :
    ∃ m, n' = endLine m ∧
    ceres_core.rest.lineStore n.line n.oamX (((n.side, n.h), n.pipe), n.odd) (ysOf n, i.2.1) =
      ok ((), (((m.side, m.h), m.pipe), m.odd)) ∧ m.line = n.line ∧ m.oamX = n.oamX := by
  unfold lineDot at h
  obtain ⟨n1, hn1, h⟩ := bind_eq_ok h
  obtain ⟨e1, he1, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨s1, -, h⟩ := bind_eq_ok h
  obtain ⟨x1, hx1, h⟩ := bind_eq_ok h
  obtain ⟨r1, hr1, h⟩ := bind_eq_ok h
  obtain ⟨a, ha, h⟩ := bind_eq_ok h
  obtain ⟨n2, hn2, h⟩ := bind_eq_ok h
  obtain ⟨e2, he2, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  obtain ⟨s2, -, h⟩ := bind_eq_ok h
  obtain ⟨x2, hx2, h⟩ := bind_eq_ok h
  obtain ⟨r2, hr2, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  refine ⟨_, rfl, ?_, rfl, rfl⟩
  simp [ceres_core.rest.lineStore, hn1, he1, hp1, hx1, hr1, ha, hn2, he2, hp2, hx2, hr2, hb]

/-- The line's dot goes through where `lineStore` does, to its state, the
line and OAM's Xs kept; where it ends mode 3, the pipeline's first edge
left the latch (XYMU) set and the pixel counter is at the stop's. -/
-- @assumes transcription-net-line
theorem lineDot_of_store {n : NetLine} {i : LineIn} {s}
    (h : ceres_core.rest.lineStore n.line n.oamX (((n.side, n.h), n.pipe), n.odd) (ysOf n, i.2.1) =
      ok ((), s)) :
    ∃ o, lineDot n i =
        ok (o, endLine { n with side := s.1.1.1, h := s.1.1.2, pipe := s.1.2, odd := s.2 }) ∧
      (o = true → ∃ n1 e1 p1, ppu.display.objects.relation.net_edge n.side n.h n.line (ysOf n).1 =
          ok n1 ∧ ceres_core.rest.outInputs n1.scan n.h i.2.1.1 = ok e1 ∧
        NetPipeline.edge n.pipe e1 = ok p1 ∧ p1.mode3 = true ∧
        s.1.2.px = ceres_netlist.render_edge.STOP_PX) := by
  unfold ceres_core.rest.lineStore at h
  obtain ⟨n1, hn1, h⟩ := bind_eq_ok h
  obtain ⟨e1, he1, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨x1, hx1, h⟩ := bind_eq_ok h
  obtain ⟨r1, hr1, h⟩ := bind_eq_ok h
  obtain ⟨a, ha, h⟩ := bind_eq_ok h
  obtain ⟨n2, hn2, h⟩ := bind_eq_ok h
  obtain ⟨e2, he2, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  obtain ⟨x2, hx2, h⟩ := bind_eq_ok h
  obtain ⟨r2, hr2, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  obtain ⟨s1, hs1⟩ := stop_mode3_ok p1
  obtain ⟨s2, hs2⟩ := stop_mode3_ok p2
  refine ⟨p1.mode3 && !s1 && s2, ?_, fun ho => ⟨n1, e1, p1, hn1, he1, hp1, ?_⟩⟩
  · simp [lineDot, hn1, he1, hp1, hs1, hx1, hr1, ha, hn2, he2, hp2, hs2, hx2, hr2, hb]
  · simp only [Bool.and_eq_true, Bool.not_eq_true'] at ho
    refine ⟨ho.1.1, ?_⟩
    have := ho.2
    simp only [NetPipeline.stop_mode3] at hs2
    obtain ⟨m, -, hs2⟩ := bind_eq_ok hs2
    rw [← Result.ok_injective hs2] at this
    simp only [Bool.and_eq_true, decide_eq_true_eq] at this
    exact this.1

/-- The line's dot in mode 3, from an ended scan: where mode 3's fed dot
goes through (`netFed`, on the line's pipeline, scan and half dot), the
line's dot gives whether the stop rose at the second edge, the latch set, and leaves the
fed dot's pipeline, scan and half dot, the rest of the line (OAM's
latches, the store's index and its X) as the dot leaves it, the slots
kept. -/
-- @assumes scan-outputs
-- @assumes transcription-net-line
theorem lineDot_fed (kE : KaniScanEnded) {n : NetLine} {i : LineIn} {o s}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hlo : 163 ≤ n.h.val) (hhi : n.h.val ≤ 902)
    (hf : ceres_core.mode3.netFed (n.pipe, (n.line, (n.side.scan, n.h))) (i.2.2, (i.2.1, ysOf n)) =
      ok (o, s)) :
    ∃ e q1 side' odd', ceres_core.mode3.fedEdges (n.line, (n.side.scan, n.h))
        (i.2.2, (i.2.1, ysOf n)) = ok (e, (s.2.2.1, s.2.2.2)) ∧ NetPipeline.edge n.pipe e.1 = ok q1 ∧
      lineDot n i = ok (q1.mode3 && !o.1 && o.2,
        { n with side := side', h := s.2.2.2, pipe := s.1, odd := odd' }) ∧
      side'.scan = s.2.2.1 ∧ side'.slots = n.side.slots ∧ s.2.1 = n.line ∧
      (n.side.scanned = 39#u8 → side'.scanned = 39#u8) := by
  unfold ceres_core.mode3.netFed at hf
  obtain ⟨⟨e, s'⟩, hfe, hf⟩ := bind_eq_ok hf
  have hfe0 := hfe
  obtain ⟨⟨o', p'⟩, hn, hf⟩ := bind_eq_ok hf
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hf)
  unfold ceres_core.mode3.fedEdges at hfe
  obtain ⟨s1, hs1, hfe⟩ := bind_eq_ok hfe
  obtain ⟨e1, he1, hfe⟩ := bind_eq_ok hfe
  obtain ⟨a, ha, hfe⟩ := bind_eq_ok hfe
  obtain ⟨t2, ht2, hfe⟩ := bind_eq_ok hfe
  obtain ⟨e2, he2, hfe⟩ := bind_eq_ok hfe
  obtain ⟨b, hb, hfe⟩ := bind_eq_ok hfe
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hfe)
  unfold ceres_core.mode3.netStep ceres_core.mode3.netDot at hn
  obtain ⟨q1, hq1, hn⟩ := bind_eq_ok hn
  obtain ⟨u1, hu1, hn⟩ := bind_eq_ok hn
  obtain ⟨q2, hq2, hn⟩ := bind_eq_ok hn
  obtain ⟨u2, hu2, hn⟩ := bind_eq_ok hn
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  have hav := ceres_core.mode3.i32_add_val ha
  obtain ⟨s1', -, hs1', hend1, -⟩ :=
    ended_edge (line := n.line) kE (ysOf n).1 he (Or.inl hlo) (by omega) i.2.1.1
  rw [hs1] at hs1'
  obtain rfl := Result.ok_injective hs1'
  obtain ⟨t2', -, ht2', hend2, -⟩ := ended_edge (line := n.line) (h := a) kE (ysOf n).2 hend1
    (Or.inl (by simp at hav; omega)) (by simp at hav; omega) i.2.1.2
  rw [ht2] at ht2'
  obtain rfl := Result.ok_injective ht2'
  have hr1 : -8 ≤ n.h.val ∧ n.h.val ≤ 1000 := ⟨by omega, by omega⟩
  have hr2 : -8 ≤ a.val ∧ a.val ≤ 1000 := by simp at hav; constructor <;> omega
  obtain ⟨nol1, i1, hn1, hsc1⟩ :=
    net_edge_idle (y := (ysOf n).1) (ended_ceno he) hr1 hs1 (ended_ceno hend1)
  obtain ⟨x1, hx1⟩ := x_of_ok n.oamX s1.index
  obtain ⟨odd1, hodd1⟩ := store_edge_idle (xs := q1.xs) (odd := n.odd)
    (net := { n.side with scan := s1, latches := nol1, scanned := i1 }) (line := n.line) x1
    (ended_ceno hend1) hr1
  obtain ⟨nol2, i2, hn2, hsc2⟩ :=
    net_edge_idle (side := { n.side with scan := s1, latches := nol1, scanned := i1 })
      (y := (ysOf n).2) (ended_ceno hend1) hr2 ht2 (ended_ceno hend2)
  obtain ⟨x2, hx2⟩ := x_of_ok n.oamX t2.index
  obtain ⟨odd2, hodd2⟩ := store_edge_idle (xs := q2.xs) (odd := odd1)
    (net := { n.side with scan := t2, latches := nol2, scanned := i2 }) (line := n.line) x2
    (ended_ceno hend2) hr2
  refine ⟨(e1, e2), q1, { n.side with scan := t2, latches := nol2, scanned := i2 }, odd2, hfe0,
    hq1, ?_, rfl, rfl, rfl, ?_⟩
  · have hbv := ceres_core.mode3.i32_add_val hb
    have hbn : b ≠ 905#i32 := fun e => by rw [e] at hbv; simp at hbv; omega
    simp [lineDot, hn1, he1, hq1, hu1, hx1, hodd1, ha, hn2, he2, hq2, hu2, hx2, hodd2, hb,
      ceres_core.rest.with_xs_self, endLine, hbn]
  · intro h39
    have e0 := ended_index he
    have e1 := ended_index hend1
    simp only at hsc1 hsc2 ⊢
    rcases hsc2 with rfl | rfl
    · rcases hsc1 with rfl | rfl <;> assumption
    · exact e1

/-- A rise of the clock with nothing else: no reset, no line start, no stop. -/
def idleRise : ceres_netlist.render_edge.EdgeInputs :=
  ⟨true, false, false, 0#u8, 0#u8, false, false, false, false, false, false, 0#u16, 0#u8⟩

/-- In mode 3, where its dot goes through and the guard lets the edges the
scan feeds through, the line's dot ends mode 3 as the fed dot's stop says:
where it rose, ceres had drawn the line (`DotOut`), and the latch is still
set past the dot's first edge (`end_edges`). -/
-- @assumes pipeline-rests
theorem fed_latch (kEnd : ceres_core.rest.KaniRestEnd) (kani : ceres_core.mode3.Mode3Dot)
    {x : NetPipeline × (ppu.display.objects.relation.Line × (NetScan × I32))}
    {l : ppu.display.background.relation.Mode3Loop} {g} {i : ceres_core.mode3.FedIn}
    {j : ceres_core.mode3.CerIn} {o p t e s' q1} {k : ℕ}
    (hr : ppu.display.background.relation.related l x.1 g = ok true)
    (hl : ceres_core.mode3.LagAt k g) (hk : ¬ ceres_core.mode3.FedK k x l i j)
    (hc : ceres_core.mode3.cerStep l j = ok (p, t)) (ho : ceres_core.mode3.DotOut o p)
    (he : ceres_core.mode3.fedEdges x.2 i = ok (e, s'))
    (hq : NetPipeline.edge x.1 e.1 = ok q1) :
    (q1.mode3 && !o.1 && o.2) = (!o.1 && o.2) := by
  rcases ho with ⟨rfl, h1, h2⟩ | ⟨rfl, h1, h2⟩
  · rw [h1, h2]
    unfold ceres_core.mode3.cerStep ceres_core.mode3.cerDot at hc
    obtain ⟨d, hd, hc⟩ := bind_eq_ok hc
    have hd' : d = true := by
      cases d
      · simp only [Bool.false_eq_true, ↓reduceIte] at hc
        obtain ⟨_, -, hc⟩ := bind_eq_ok hc
        exact absurd (Prod.mk.inj (Result.ok_injective hc)).1 (by decide)
      · rfl
    subst hd'
    have hb := ceres_core.mode3.guard_of_not_dotK kani (j := j) (i := (i.1, e.1, e.2))
      (fun h => hk ⟨e, s', he, h⟩) hr hl
    obtain ⟨n1, -, -, h1', -, -, -, hm⟩ := ceres_core.rest.end_edges (next := idleRise) kEnd hr hd hb
      rfl (by simp [idleRise, ppu.display.background.relation.rest.idle_inputs])
    rw [hq] at h1'
    obtain rfl := Result.ok_injective h1'
    simp [hm]
  · rw [h2]
    simp


open ceres_core.ppu.display.background.relation.rest (hblank_rest idle_inputs)

/-- At rest, the pipeline's mode 3 latch (XYMU) is low. -/
theorem rest_latch_low {p : NetPipeline} (h : hblank_rest p = ok true) : p.mode3 = false := by
  unfold hblank_rest ceres_core.ppu.display.background.relation.rest.out_of_mode3 at h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  obtain ⟨b2, -, h⟩ := bind_eq_ok h
  obtain ⟨b3, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  rw [h.1.1] at hb1
  simp only [Result.ok.injEq] at hb1
  revert hb1
  cases p.mode3 <;> simp

/-- HBlank's first edge, a rise with no line start and no stop, from the
pipeline at rest or just stopped: past it the pipeline rests, its mode 3
latch low. -/
-- @assumes pipeline-rests
theorem hrest_first_edge (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) {p : NetPipeline} (hp : ceres_core.rest.HRest p)
    {e : ceres_netlist.render_edge.EdgeInputs} (hc : e.clk = true)
    (hi : idle_inputs e = ok true) : ∃ p1, NetPipeline.edge p e = ok p1 ∧ p1.mode3 = false := by
  rcases hp with hp | ⟨l, net0, g, mixer, rising, falling, n1, hr, hd, hg, h1, h2⟩
  · obtain ⟨p1, hp1, hr1⟩ := ceres_core.rest.hblank_edge kH hp hi
    exact ⟨p1, hp1, rest_latch_low hr1⟩
  · obtain ⟨m1, m2, m3, hm1, hm2, hm3, hr3, -⟩ := ceres_core.rest.end_edges kEnd hr hd hg hc hi
    rw [h1] at hm1
    obtain rfl := Result.ok_injective hm1
    rw [h2] at hm2
    obtain rfl := Result.ok_injective hm2
    exact ⟨m3, hm3, rest_latch_low hr3⟩

/-- The line's dot in HBlank, from an ended scan at an odd edge and the
pipeline at rest or just stopped: where HBlank's dot goes through
(`lineIdle`, on any Ys), the line's dot ends nothing, its scan, half dot
and pipeline HBlank's, the slots kept. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes transcription-net-line
theorem lineDot_hblank (kE : KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) {n : NetLine} {i : LineIn} {ys' : U8 × U8} {r}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hodd : n.h.val % 2 = 1) (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 903)
    (hp : ceres_core.rest.HRest n.pipe)
    (hid : lineIdle n.line ((n.side.scan, n.h), n.pipe) (ys', i.2.1) = ok ((), r)) :
    ∃ side' odd', lineDot n i =
        ok (false, endLine { n with side := side', h := r.1.2, pipe := r.2, odd := odd' }) ∧
      side'.scan = r.1.1 ∧ side'.slots = n.side.slots ∧
      (n.side.scanned = 39#u8 → side'.scanned = 39#u8) := by
  obtain ⟨⟨s2, b⟩, p2⟩ := r
  obtain ⟨side', odd', hst, hsc, hsl, hscn⟩ :=
    lineStore_idle (oamX := n.oamX) (odd := n.odd) (ys := ysOf n) kE he hlo hhi hid
  obtain ⟨o, hd, ho⟩ := lineDot_of_store (n := n) (i := i) hst
  refine ⟨side', odd', ?_, hsc, hsl, hscn⟩
  suffices o = false by subst this; exact hd
  cases o
  · rfl
  obtain ⟨n1, e1, p1, hn1, he1, hp1, hm, -⟩ := ho rfl
  have hlo8 : -8 ≤ n.h.val := by rcases hlo with h1 | h1 <;> omega
  obtain ⟨s1, e, hs1, hend1, hoi, hie, hce⟩ := ended_edge (line := n.line) kE (ysOf n).1 he hlo
    (by omega) i.2.1.1
  obtain ⟨nol, i2, hn1', -⟩ := net_edge_idle (y := (ysOf n).1) (ended_ceno he) ⟨by omega, by omega⟩ hs1
    (ended_ceno hend1)
  rw [hn1] at hn1'
  obtain rfl := Result.ok_injective hn1'
  rw [he1] at hoi
  obtain rfl := Result.ok_injective hoi
  obtain ⟨q1, hq1, hq⟩ := hrest_first_edge kEnd kH hp (hce hodd) hie
  rw [hp1] at hq1
  obtain rfl := Result.ok_injective hq1
  rw [hm] at hq
  exact absurd hq (by decide)


/-- Past the line's end, the pipeline as `pipe_at` has it through the scan
has its pixel counter cleared. -/
theorem pipe_at_px {p : NetPipeline} {h : I32} (hlo : -7 < h.val)
    (hp : ceres_core.ppu.display.background.relation.rest.pipe_at p h = ok true) :
    p.px = 0#u8 := by
  have hc : ¬ (h <= (-7)#i32) := by scalar_tac
  unfold ceres_core.ppu.display.background.relation.rest.pipe_at at hp
  simp only [hc, ↓reduceIte] at hp
  have hl : ceres_core.ppu.display.background.relation.rest.line_cleared p = ok true := by
    split at hp
    · obtain ⟨b, -, hp⟩ := bind_eq_ok hp
      obtain ⟨b1, hb1, hp⟩ := bind_eq_ok hp
      obtain ⟨b2, -, hp⟩ := bind_eq_ok hp
      obtain ⟨i, -, hp⟩ := bind_eq_ok hp
      simp only [Result.ok.injEq, Bool.and_eq_true] at hp
      rw [hb1, hp.1.1.1.1.1.1.2]
    · obtain ⟨b, hb, hp⟩ := bind_eq_ok hp
      obtain ⟨b1, -, hp⟩ := bind_eq_ok hp
      obtain ⟨i, -, hp⟩ := bind_eq_ok hp
      obtain ⟨b2, -, hp⟩ := bind_eq_ok hp
      simp only [Result.ok.injEq, Bool.and_eq_true] at hp
      rw [hb, hp.1.1.1.1.1.1.1.1.1.1.1.1.1.1.1.1.1.1.1.1.1.1.2]
  unfold ceres_core.ppu.display.background.relation.rest.line_cleared at hl
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hl
  exact hl.1.1.1.1.1.1.1.2

/-- The line's dot in the scan: where `lineStore` goes through and leaves
the pipeline as `pipe_at` has it at an edge from `-6` to `162`, the line's
dot ends nothing (the pixel counter cleared, the stop does not rise), its
state `lineStore`'s. -/
-- @assumes transcription-net-line
theorem lineDot_scan {n : NetLine} {i : LineIn} {s}
    (h : ceres_core.rest.lineStore n.line n.oamX (((n.side, n.h), n.pipe), n.odd) (ysOf n, i.2.1) =
      ok ((), s))
    (hp : ceres_core.rest.PipeAt (s.1.2, s.1.1.2)) (hlo : -5 ≤ s.1.1.2.val)
    (hhi : s.1.1.2.val ≤ 163) :
    lineDot n i = ok (false, { n with side := s.1.1.1, h := s.1.1.2, pipe := s.1.2, odd := s.2 }) := by
  obtain ⟨o, hd, ho⟩ := lineDot_of_store h
  rw [endLine_of_ne (by simp only; omega)] at hd
  suffices o = false by subst this; exact hd
  cases o
  · rfl
  obtain ⟨-, -, -, -, -, -, -, hpx⟩ := ho rfl
  obtain ⟨e, hev, hpe⟩ := hp
  have := pipe_at_px (by simp at hev; omega) hpe
  rw [this] at hpx
  exact absurd hpx (by simp [ceres_netlist.render_edge.STOP_PX])


end ceres_core.linedot
