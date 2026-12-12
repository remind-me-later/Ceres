import Ceres.Bisim.ScanGhostsDma
open Aeneas Aeneas.Std Result ceres_core.bisim

/-! Freezing OAM's X per chunk of the scan beside an OAM DMA.

The DMA writes OAM during the scan, so OAM's X (`cur`) may differ from the
copy (`ox`) the scan's relation `GRel line ox` was built with. Where they
differ only far from the sprite the scan is at (`AgreeAt`), or where the
dot's edges run with the DMA (`gEdge_run_free`, `gChain_run_free`,
`store_edge_dma_run_free` at the end of Ceres/Bisim/ScanGhostsDma.lean:
the odd latches are closed then), the dot is the same on either copy, and
a window's chunk can take the new copy.

Definitions: `GRel`, `GWin`, `GLead`, `AnchorG`, `winEdges`, `tailEdges`,
`cerGD`, `NetG`, `CerG` (Ceres/Bisim/ScanGhostsDma.lean); `lineStoreD`,
`gEdge`, `gChain` (Ceres/Bisim/LineDotDma.lean); `ceres_ghost_read`,
`x_of`, `net_edge_dma` (Ceres/Gen/Funs.lean). A state's half dot is
`s.1.1.1.2`; a dot's input `i : ScanInD` is (Y, Y, run, hidden). -/

namespace ceres_core.rest
open ppu.display.objects.relation
open ceres_netlist.render_edge ceres_netlist.oam_scan ceres_netlist.oam
open ceres_core.ppu.display.background.relation.rest
open ceres_core.ppu.display.background.relation.pipeline
open ceres_core.scan

/-- Sprite `k` is far from the one the scan reads at the half dot `h`
(`(h + 3) / 4`): more than two sprites away, and not sprite 39 in the
lead-in (the netlist's index is 39 as the line starts). -/
def FarFrom (h : Int) (k : Nat) : Prop :=
  ¬ (h ≤ 5 ∧ k = 39) ∧ ((k : Int) > (h + 3) / 4 + 2 ∨ (k : Int) < (h + 3) / 4 - 2)

/-- The two copies of OAM's X agree near the sprite the scan reads at `h`. -/
def AgreeAt (ox cur : Std.Array U8 40#usize) (h : Int) : Prop :=
  ∀ k, k < 40 → ox.val[k]! ≠ cur.val[k]! → FarFrom h k

/-- P3a: a window's first state whose chunk ran with the DMA takes any copy. -/
theorem gWin_refreeze_run {line : Line} {ox cur : Std.Array U8 40#usize} {j : U8} {q c gc y}
    (hj : j.val ≤ 39) (hw : GWin line ox j 1 q c gc y true) : GWin line cur j 1 q c gc y true := by
  rcases hw with ⟨-, n0, o0, g0, h0, h1, h2, ha, hv0, hv1, hv2, hq⟩ | ⟨rfl, -⟩
  · refine Or.inl ⟨hj, n0, o0, g0, h0, h1, h2, ha, hv0, hv1, hv2, ?_⟩
    have hr : ∀ e ∈ winEdges h0 h1 h2 y true 1, e.2.2 = true := by
      intro e he
      simp [winEdges] at he
      rw [he]
    exact (gChain_run_free line cur ox (n0, o0, g0) _ hr).trans hq
  · exact absurd hj (by simp)

/-- P3b: a window's first state takes a copy that agrees near the scan. -/
theorem gWin_refreeze_agree {line : Line} {ox cur : Std.Array U8 40#usize} {j : U8} {q c gc y}
    {lo : Bool} (hj : j.val ≤ 39) (hw : GWin line ox j 1 q c gc y lo)
    (ha : AgreeAt ox cur (4 * (j.val : Int) - 1)) : GWin line cur j 1 q c gc y lo := by
  sorry


end ceres_core.rest
