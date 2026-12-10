import Ceres.Bisim.Mode3Latches
import Ceres.Bisim.ScanDots

/-!
# OAM's latches at mode 3's start

The netlist's side of the base case of the latches' proof: OAM's even
latches hold sprite 39's Y at the scan's end, as ceres's do
(`Sketch/DmgStartLatches.lean` gives the rest).
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.mode3

open ceres_core.ppu.display.background.relation
open ceres_core.ppu.display.background.relation.latches
open ceres_core.ppu.display.objects.relation
open ceres_core.ppu.display.glue
open ceres_core.ppu.display.glue.scan
open ceres_netlist.render_edge
open ceres_netlist.oam
open ceres_core.bisim

/-- The scan's end leaves OAM's even latches holding the Y ceres's do. -/
-- @assumes scan-tail-agrees
theorem scan_end_latches (kTail : ceres_core.scan.KaniScanTail) {line s t}
    (he : ceres_core.scan.ScanEnd line s t) :
    s.1.latches.first = t.1.latches.y ∧ s.1.latches.second = t.1.latches.y := by
  obtain ⟨-, -, m, hr, ht⟩ := he
  have k := kTail m t.1 line
  unfold ceres_core.ppu.display.objects.relation.tail_agrees at k
  simp only [hr, bind_ok, ↓reduceIte] at k
  obtain ⟨net', ht', k⟩ := bind_eq_ok k
  obtain ⟨b, -, k⟩ := bind_eq_ok k
  rw [ht] at ht'
  obtain rfl := Result.ok_injective ht'
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at k
  simp [k]

end ceres_core.mode3
