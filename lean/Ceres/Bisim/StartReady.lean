import Ceres.Bisim.Mode3
import Ceres.Bisim.GlueLine
import Ceres.Bisim.ScanGhostsDma

/-!
# Mode 3's start is ready

The scan's end, or line 0's after the LCD is turned on, leaves the two sides
where mode 3's first dot takes them (`Starting`) wherever the registers and the
netlist's latches of them are alike (`Ready`): what the scan finds, the store
it fills and the pipeline's shape are never what a start waits on.
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.mode3

open ceres_core.ppu.display.background.relation
open ceres_core.ppu.display.background.relation.pipeline
open ceres_core.ppu.display.background.relation.rest
open ceres_core.ppu.display.objects.relation
open ceres_core.ppu.display.glue
open ceres_core.ppu.display.glue.scan
open ceres_netlist.render_edge
open ceres_netlist.oam
open ceres_core.bisim

/-- What Kani's `glue_start_loop_ready` proves. -/
-- @kani ppu::display::glue::proofs::glue_start_loop_ready
def KaniStartLoopReady : Prop := ∀ q, start_loop_ready q = ok true

/-- What Kani's `netlist_mode3_start_ready` proves. -/
-- @kani ppu::display::background::bisim::netlist_mode3_start_ready
def KaniStartReady : Prop :=
  ∀ l net side odd model oam_x run x,
    start_ready l net side odd model oam_x run x = ok true

/-- What Kani's `netlist_mode3_first_start_ready` proves. -/
-- @kani ppu::display::background::bisim::netlist_mode3_first_start_ready
def KaniFirstStartReady : Prop := ∀ l net, first_start_ready l net = ok true

/-- What leaves the loop at its first dot leaves it ready to start. -/
theorem loop_ready (k : KaniStartLoopReady) {q l} (hd : dot_done q = ok true)
    (hf : first_dot q = ok true) (hl : loop_of q = ok l) :
    loop_ready_to_start l = ok true := by
  have h := k q
  unfold start_loop_ready at h
  simpa [hd, hf, hl] using h

/-- From the objects the scan found, its store (alone or beside an OAM DMA) and
the pipeline after its last edge, a ready start. -/
theorem ready_of_store (k : KaniStartReady) {l net side odd model gx q}
    (hf : found_scanned l.mode3.run.objs side model gx = ok true)
    (hs : store_at side odd net.xs gx 162#i32 = ok true ∨
      ∃ r, store_at_dma side odd net.xs gx 162#i32 r = ok true)
    (hl : loop_ready_to_start l = ok true) (hp : pipe_at net 162#i32 = ok true)
    (hb : before_start net = ok q)
    (he : NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq net q = ok true) : Ready net l := by
  intro hfit
  refine starting_of_at fun x => ?_
  rcases hs with hs | ⟨r, hs⟩
  · have h := k l net side odd model gx false x
    unfold start_ready at h
    simpa [START_EDGE, hf, hs, hl, hp, hb, he, hfit] using h
  · have h := k l net side odd model gx r x
    unfold start_ready at h
    obtain ⟨b, h1, h2⟩ : ∃ b, store_at side odd net.xs gx 162#i32 = ok b ∧ True := by
      simp only [hf, bind_ok, ↓reduceIte, START_EDGE] at h
      obtain ⟨b, hb', -⟩ := bind_eq_ok h
      exact ⟨b, hb', trivial⟩
    cases b <;> simpa [START_EDGE, hf, h1, hs, hl, hp, hb, he, hfit] using h

/-- From line 0's pipeline after its last edge, no object found, a ready
start. -/
theorem ready_of_first (k : KaniFirstStartReady) {l net}
    (hc : l.mode3.run.objs.count = 0#usize) (hl : loop_ready_to_start l = ok true)
    (hp : first_pipe_at net 166#i32 = ok true) : Ready net l := by
  intro hf
  have h := k l net
  unfold first_start_ready at h
  simpa [hc, hl, hp, hf, Starting] using h

end ceres_core.mode3
