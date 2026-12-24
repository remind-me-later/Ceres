import Sketch.DmgLineCeres
import Ceres.Bisim.StartReady

/-!
# Mode 3's start is ready, from the scan's end

The scan's end, alone or beside an OAM DMA, gives mode 3's first dot its
start (`Ready`): the PPU is where `mode3_start_at` has it, the store holds the
objects the ghost has the Xs of, and the pipeline is as `before_start` has it.
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim
open ceres_core.mode3 (Ready KaniStartLoopReady KaniStartReady)
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.objects.relation (CeresSide NetSide)
open ceres_core.ppu.display.glue (loop_of)
open ceres_core.ppu.display.glue.scan (mode3_start_at ghost_at)
open ceres_netlist.render_edge (NetPipeline)
open ceres_netlist.oam (NetOamLatches)

/-- The loop the PPU holds has its sprite search. -/
theorem loop_of_objs {q : ppu.Ppu} {l} (h : loop_of q = ok l) :
    l.mode3.run.objs = q.mode3.run.objs := by
  obtain ⟨-, hm, -⟩ := ceres_core.glue.loop_of_parts h
  exact (ceres_core.glue.mode3_of_parts hm).1

/-- At mode 3's start ceres has read all forty sprites, its Y latch the
PPU's, its list the search's. -/
theorem mode3_start_read {q : ppu.Ppu} {c : CeresSide} (h : mode3_start_at q c = ok true) :
    c.read = 40#u8 ∧ q.core.d.oam_latches.y = c.latches.y ∧
      ppu.display.glue.scan.entries_match q.mode3.run.objs c = ok true := by
  unfold ppu.display.glue.scan.mode3_start_at at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  unfold ppu.display.glue.scan.tail_at at hb
  split at hb
  · simp at hb
  obtain ⟨fr, -, hb⟩ := bind_eq_ok hb
  cases fr
  · simp at hb
  simp only [↓reduceIte] at hb
  obtain ⟨tp, htp, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq, Bool.and_eq_true] at hb
  obtain ⟨⟨rfl, -⟩, -⟩ := hb
  unfold ppu.display.glue.scan.tail_pace at htp
  obtain ⟨m, hm, htp⟩ := bind_eq_ok htp
  obtain ⟨_, -, htp⟩ := bind_eq_ok htp
  obtain ⟨⟨_, _⟩, -, htp⟩ := bind_eq_ok htp
  obtain ⟨_, -, htp⟩ := bind_eq_ok htp
  obtain ⟨_, -, htp⟩ := bind_eq_ok htp
  obtain ⟨pc, hpc, htp⟩ := bind_eq_ok htp
  obtain ⟨em, hem, htp⟩ := bind_eq_ok htp
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at htp
  obtain ⟨⟨⟨⟨-, hread⟩, -⟩, hy⟩, -⟩ := htp.1
  exact ⟨by simpa [ppu.oam.Oam.OBJECTS] using hread, hy,
    (ceres_core.glue.mode3_of_parts hm).1 ▸ htp.2 ▸ hem⟩

/-- At line 0's last state before mode 3's loop, no object is found. -/
theorem first_at_count {p : ppu.Ppu} (h : ppu.display.glue.lcd.first_at p = ok true)
    (hs : p.pace.state = .FirstLineVramLock) : p.mode3.run.objs.count = 0#usize := by
  unfold ppu.display.glue.lcd.first_at at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  obtain ⟨m, hm0, h⟩ := bind_eq_ok h
  obtain ⟨⟨run, most⟩, -, h⟩ := bind_eq_ok h
  change (if (decide (run < 0#i32) || decide (p.pace.wait < 1#i32) ||
    decide (p.pace.wait > most)) = true then ok false else _) = ok true at h
  split at h
  · cases Result.ok_injective h
  obtain ⟨pc, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨st, b1⟩, hm, h⟩ := bind_eq_ok h
  rw [hs] at hm
  cases Result.ok_injective hm
  iterate 4 obtain ⟨_, -, h⟩ := bind_eq_ok h
  rw [← (ceres_core.glue.mode3_of_parts hm0).1]
  by_contra hc
  simp [hc] at h

/-- A PPU of line 0 before mode 3's loop in one of mode 3's states is at its
last. -/
theorem first_at_m3 {p : ppu.Ppu} (h : ppu.display.glue.lcd.first_at p = ok true)
    (hm : m3State p.pace.state = true) : p.pace.state = .FirstLineVramLock := by
  unfold ppu.display.glue.lcd.first_at at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨run, most⟩, hrun, h⟩ := bind_eq_ok h
  cases hs : p.pace.state <;> rw [hs] at hm hrun <;> simp [m3State] at hm
  all_goals
    simp only [ppu.display.glue.lcd.first_run, Result.ok.injEq, Prod.mk.injEq] at hrun
    obtain ⟨rfl, rfl⟩ := hrun
    simp at h

/-- The loop of the PPU's dot holds the objects it found. -/
theorem loopOr_count {p : ppu.Ppu} {l l0 : Mode3Loop} (h : loop_of p = ok l0) :
    (loopOr p l).mode3.run.objs.count = p.mode3.run.objs.count := by
  rw [loopOr_eq h]
  obtain ⟨-, hm, -⟩ := ceres_core.glue.loop_of_parts h
  rw [(ceres_core.glue.mode3_of_parts hm).1]

/-- Mode 3's start is what a dot leaves (`dot_done`), at the loop's first
(`first_dot`). -/
theorem mode3_start_done {q : ppu.Ppu} {c : CeresSide} (h : mode3_start_at q c = ok true) :
    ppu.display.glue.dot_done q = ok true ∧ ppu.display.glue.first_dot q = ok true := by
  unfold ppu.display.glue.scan.mode3_start_at at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  simp only [↓reduceIte] at h
  obtain ⟨d, hd, h⟩ := bind_eq_ok h
  obtain ⟨f, hf, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  obtain ⟨⟨rfl, rfl⟩, -⟩ := h
  exact ⟨hd, hf⟩

/-- The scan's end leaves a ready start. `gx` holds the X each read latched on
both sides: OAM's, or beside a DMA the ghost's. -/
theorem ready_of_scan (kL : KaniStartLoopReady) (kS : KaniStartReady)
    {q : ppu.Ppu} {c : CeresSide} {l : Mode3Loop} {side : NetSide} {p b : NetPipeline}
    {o : NetOamLatches} {gx : Std.Array U8 40#usize}
    (hm : mode3_start_at q c = ok true) (hl : loop_of q = ok l) (hg : ghost_at q c gx = ok true)
    (hsl : ppu.display.objects.relation.slots_are side c c.found = ok true)
    (hsa : ppu.display.objects.relation.store_at side o p.xs gx 162#i32 = ok true ∨
      ∃ r, ppu.display.objects.relation.store_at_dma side o p.xs gx 162#i32 r = ok true)
    (hp : ppu.display.background.relation.rest.pipe_at p 162#i32 = ok true)
    (hb : ppu.display.background.relation.pipeline.before_start p = ok b)
    (he : NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq p b = ok true) : Ready p l := by
  obtain ⟨-, -, hem⟩ := mode3_start_read hm
  obtain ⟨hdd, hfd⟩ := mode3_start_done hm
  have hlr := ceres_core.mode3.loop_ready kL hdd hfd hl
  -- The list's Xs, the ghost's.
  unfold ghost_at at hg
  obtain ⟨m, hm3, hg⟩ := bind_eq_ok hg
  rw [(ceres_core.glue.mode3_of_parts hm3).1] at hg
  split at hg
  · simp at hg
  obtain ⟨_, -, hg⟩ := bind_eq_ok hg
  obtain ⟨_, -, hg⟩ := bind_eq_ok hg
  obtain ⟨_, -, hg⟩ := bind_eq_ok hg
  obtain ⟨_, -, hg⟩ := bind_eq_ok hg
  obtain ⟨eh, heh, hg⟩ := bind_eq_ok hg
  simp only [Result.ok.injEq, Bool.and_eq_true] at hg
  obtain ⟨-, rfl⟩ := hg
  have hf : ppu.display.glue.scan.found_scanned l.mode3.run.objs side c gx = ok true := by
    unfold ppu.display.glue.scan.found_scanned
    rw [loop_of_objs hl]
    simp [hsl, hem, heh]
  exact ceres_core.mode3.ready_of_store kS hf hsa hlr hp hb he

end ceres_core.sketch.dmg.line
