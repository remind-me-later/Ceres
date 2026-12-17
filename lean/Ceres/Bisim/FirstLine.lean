import Ceres.Bisim.Store
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# The netlist's line 0 after the LCD is turned on

When the LCD's reset falls, the netlist's line starts at its half dot `1`
(the line timing's dividers held at the reset; measured, ceres-netlist's
`tests/first_line.rs`), and runs as on any line, but that no line start
came: its scan does not scan, its index counting from the reset's 0, so
its stop raises mode 3 at `158` and the pipeline is as `before_start` has it
at `166`, four half dots after a visible line's. Kani proves it edge by
edge (`netlist_first_line_edge`, `objects::relation::first_agrees`): from
the scan's side and the pipeline in line 0's shapes after an edge
(`first_side_at`, `first_pipe_at`; the reset's at `0`), the line's edge
(`lineStore`'s: the scan's, the pipeline's on its outputs, the store's)
leaves them in line 0's shapes after the next, and mode 3 not stopped.
`KaniFirstEdge` is that claim, `first_line_edge` puts it in the edge.
-/

namespace ceres_core.rest
open ceres_core.ppu.display.background.relation.rest
open ceres_core.ppu.display.background.relation.pipeline
open ceres_core.ppu.display.objects.relation
open ceres_netlist.render_edge (NetPipeline)
open ceres_netlist.oam (NetOamLatches)
open ceres_netlist.oam_scan (NetScan)

/-- What Kani's `netlist_first_line_edge` proves. -/
-- @kani ppu::display::background::bisim::netlist_first_line_edge
def KaniFirstEdge : Prop :=
  ∀ net odd pipe oamX h line y free, first_agrees net odd pipe oamX h line y free = ok true

/-- Render's inputs as the Rust claims build them (`out_inputs`) are the
line's (`outInputs`). -/
theorem out_inputs_rust (scan : NetScan) (h : I32) (f : Free) :
    out_inputs scan h f = outInputs scan h f := by
  unfold out_inputs outInputs
  simp

/-- An edge of line 0 after the LCD is turned on, `h + 1`, from its shapes
after `h` (`0` to `165`): the scan's edge, the pipeline's on its outputs and
the store's go through, mode 3 does not stop, and the shapes are line 0's
after `h + 1`; at `166`, the pipeline as `before_start` has it. -/
-- @assumes pipeline-first-line
-- @assumes mapping-first-line
theorem first_line_edge (k : KaniFirstEdge) {n : NetSide} {h : I32} {p : NetPipeline}
    {o : NetOamLatches} {line : Line} (oamX : Std.Array U8 40#usize) (y : U8) (f : Free)
    (hlo : 0 ≤ h.val) (hhi : h.val ≤ 165) (hs : first_side_at n h = ok true)
    (hp : first_pipe_at p h = ok true) :
    ∃ h' n' e p1 x r, h + 1#i32 = ok h' ∧ net_edge n h' line y = ok n' ∧
      outInputs n'.scan h' f = ok e ∧ NetPipeline.edge p e = ok p1 ∧
      NetPipeline.stop_mode3 p1 = ok false ∧ x_of oamX n'.scan.index = ok x ∧
      store_edge p1.xs o n' h' line x = ok r ∧ first_side_at n' h' = ok true ∧
      first_pipe_at { p1 with xs := r.1 } h' = ok true ∧
      (h'.val = 166 → ∃ q, before_start { p1 with xs := r.1 } = ok q ∧
        NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq { p1 with xs := r.1 } q = ok true) := by
  have h0 := k n o p oamX h line y f
  unfold first_agrees at h0
  simp only [hs, hp, bind_ok] at h0
  split at h0
  · obtain ⟨h', hh, h0⟩ := bind_eq_ok h0
    obtain ⟨n', hn, h0⟩ := bind_eq_ok h0
    obtain ⟨e, he, h0⟩ := bind_eq_ok h0
    obtain ⟨p1, hp1, h0⟩ := bind_eq_ok h0
    obtain ⟨s, hstop, h0⟩ := bind_eq_ok h0
    obtain ⟨x, hx, h0⟩ := bind_eq_ok h0
    obtain ⟨⟨a, o'⟩, hr, h0⟩ := bind_eq_ok h0
    obtain ⟨b2, hb2, h0⟩ := bind_eq_ok h0
    obtain ⟨b3, hb3, h0⟩ := bind_eq_ok h0
    obtain ⟨q, hq, h0⟩ := bind_eq_ok h0
    obtain ⟨b4, hb4, h0⟩ := bind_eq_ok h0
    simp only [Result.ok.injEq, Bool.and_eq_true, Bool.or_eq_true, bne_iff_ne, ne_eq,
      Bool.not_eq_true, decide_eq_true_eq] at h0
    obtain ⟨⟨⟨rfl, rfl⟩, rfl⟩, h166⟩ := h0
    rw [out_inputs_rust] at he
    refine ⟨h', n', e, p1, x, (a, o'), hh, hn, he, hp1, hstop, hx, hr, hb2, hb3, fun h6 => ?_⟩
    rcases h166 with h166 | rfl
    · exact absurd (IScalar.eq_of_val_eq (by simpa using h6)) h166
    · exact ⟨q, hq, hb4⟩
  · rename_i hne
    exfalso
    apply hne
    simp only [Bool.and_true, Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨by scalar_tac, by scalar_tac⟩

/-- What Kani's `netlist_first_side_ends` proves. -/
-- @kani ppu::display::background::bisim::netlist_first_side_ends
def KaniFirstSideEnds : Prop := ∀ net, first_side_ends net = ok true

/-- Line 0's scan's side after its edge `166`, mode 3's start, is the ended
scan's, its last sprite scanned the last. -/
theorem first_side_ended (k : KaniFirstSideEnds) {n : NetSide}
    (h : first_side_at n 166#i32 = ok true) : scan_ended n.scan = ok true ∧ n.scanned = 39#u8 := by
  have h0 := k n
  unfold first_side_ends at h0
  rw [h, bind_ok] at h0
  obtain ⟨b, hb, h0⟩ := bind_eq_ok h0
  cases b
  · simp at h0
  · simp only [Result.ok.injEq] at h0
    exact ⟨hb, by simpa using h0⟩

end ceres_core.rest
