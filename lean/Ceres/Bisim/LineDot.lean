import Ceres.Bisim.Store
import Ceres.Bisim.Mode3Fed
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

end ceres_core.linedot
