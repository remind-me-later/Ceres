import Sketch.DmgLineInst
import Ceres.Bisim.StartLatches

/-!
# OAM's latches at mode 3's start

The base case of the latches' proof, from the facts at the scan's end: the
store holds ceres's objects (`ids_at_rest`), and OAM's latches hold on both
sides sprite 39's bytes, its Y in the even latches and its X in the odd.
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.background.relation.latches (ids_at_rest)
open ceres_core.ppu.display.objects.relation (CeresSide Line NetSide)
open ceres_core.ppu.display.glue (loop_of oam_byte)
open ceres_core.ppu.display.glue.scan (mode3_start_at ghost_at)
open ceres_netlist.render_edge (NetPipeline)
open ceres_netlist.oam (NetOamLatches)
open ceres_core.mode3 (Starting KaniStartHoldsIds)
open ceres_core.rest (StoreAt)

/-- A starting pipeline has no sprite fetched. -/
theorem Starting.fetched {p : NetPipeline} {l : Mode3Loop} (h : Starting p l) :
    p.fetched = 0#u16 := by
  unfold Starting ppu.display.background.relation.start_before at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  split at h
  swap
  · simp at h
  obtain ⟨⟨_, _⟩, -, h⟩ := bind_eq_ok h
  iterate 8 obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b8, hb8, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  obtain ⟨-, rfl⟩ := h
  unfold ppu.display.background.relation.objects.starting_objects at hb8
  iterate 3 obtain ⟨_, -, hb8⟩ := bind_eq_ok hb8
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hb8
  exact hb8.1.1.1

/-- The loop the PPU holds has its sprite search. -/
theorem loop_of_objs {q : ppu.Ppu} {l} (h : loop_of q = ok l) : l.pace.objs = q.pace.objs := by
  unfold ppu.display.glue.loop_of at h
  obtain ⟨pace, hp, h⟩ := bind_eq_ok h
  iterate 6 obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain rfl := Result.ok_injective h
  unfold ppu.display.glue.copy_pace at hp
  obtain ⟨_, -, hp⟩ := bind_eq_ok hp
  obtain ⟨_, -, hp⟩ := bind_eq_ok hp
  obtain rfl := Result.ok_injective hp
  rfl

/-- At mode 3's start ceres has read all forty sprites, its Y latch the
PPU's, its list the search's. -/
theorem mode3_start_read {q : ppu.Ppu} {c : CeresSide} (h : mode3_start_at q c = ok true) :
    c.read = 40#u8 ∧ q.core.d.oam_latches.y = c.latches.y ∧
      ppu.display.glue.scan.entries_match q.pace.objs c = ok true := by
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
  exact ⟨by simpa [ppu.oam.Oam.OBJECTS] using hread, hy, htp.2 ▸ hem⟩

/-- Sprite 39's X. -/
theorem index_39 (xs : Std.Array U8 40#usize) :
    Std.Array.index_usize xs (UScalar.cast .Usize 39#u8) = ok (xs.val[39]'(by simp)) := by
  have e : UScalar.cast .Usize 39#u8 = 39#usize := by
    apply UScalar.eq_of_val_eq
    simp
  rw [e]
  obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (Std.Array.index_usize_spec xs 39#usize (by simp))
  rw [hz, hzv]
  rfl

/-- After the scan's last edge, `162`, OAM's odd latches both hold sprite
39's X. -/
theorem store_at_end {net : NetSide} {odd : NetOamLatches} {xs oamX} {hp : I32}
    (h : ppu.display.objects.relation.store_at net odd xs oamX hp = ok true)
    (h162 : hp.val = 162) :
    odd.first = oamX.val[39]'(by simp) ∧ odd.second = oamX.val[39]'(by simp) := by
  have hsc := store_at_scanned h (by omega)
  obtain rfl : hp = 162#i32 := IScalar.eq_of_val_eq (by rw [h162]; rfl)
  unfold ppu.display.objects.relation.store_at at h
  obtain ⟨⟨net1, ok1⟩, hl, h1⟩ := bind_eq_ok h
  have e := store_at_loop_net hl
  obtain ⟨⟨i, first⟩, hif, h2⟩ := bind_eq_ok h1
  have hadd : (162#i32 + 2#i32 : Result I32) = ok 164#i32 := by
    obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
      (IScalar.add_spec (x := 162#i32) (y := 2#i32) (by scalar_tac) (by scalar_tac))
    rw [hz, show z = 164#i32 from IScalar.eq_of_val_eq (by rw [hzv]; rfl)]
  have hrem : (164#i32 % 4#i32 : Result I32) = ok 0#i32 := by
    obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
      (IScalar.rem_spec 164#i32 (y := 4#i32) (by decide))
    rw [hz, show z = 0#i32 from IScalar.eq_of_val_eq (by rw [hzv]; rfl)]
  rw [hadd] at hif
  simp only [bind_ok] at hif
  rw [hrem] at hif
  simp [e, hsc] at hif
  obtain ⟨rfl, rfl⟩ := hif
  obtain ⟨sc, -, h3⟩ := bind_eq_ok h2
  rw [show ppu.display.objects.relation.x_of oamX 39#u8 = ok (oamX.val[39]'(by simp)) from by
    unfold ppu.display.objects.relation.x_of
    rw [ite_eq_left (by decide)]
    simp only [lift, bind_ok]
    exact index_39 oamX] at h3
  simp only [bind_ok, Result.ok.injEq, Bool.and_eq_true, Bool.or_eq_true,
    decide_eq_true_eq] at h3
  obtain ⟨⟨-, h4⟩, h5⟩ := h3
  exact ⟨h4.resolve_left (by decide), h5.resolve_left (by decide)⟩

/-- The facts at the scan's end give the relation of the latches its start:
`ids_at_rest`, and both sides' latches the same sprite's bytes. -/
-- @assumes mapping-mode3-start
theorem start_latches (kS : KaniStartHoldsIds) (kTail : ceres_core.scan.KaniScanTail)
    {line s t p o l} {oamX : Std.Array U8 40#usize} {q : ppu.Ppu}
    (he : ceres_core.scan.ScanEnd line s t) (hp : Starting p l) (hs : StoreAt oamX s p o)
    (hm : mode3_start_at q t.1 = ok true) (hl : loop_of q = ok l) (hx : OamXs q oamX)
    (hg : GhostOam q t.1) :
    ids_at_rest l p s.1.slots = ok true ∧
      q.core.d.oam_latches.y = t.1.latches.y ∧
      q.core.d.oam_latches.x = oamX.val[39]'(by simp) ∧
      s.1.latches.first = t.1.latches.y ∧ s.1.latches.second = t.1.latches.y ∧
      o.first = oamX.val[39]'(by simp) ∧ o.second = oamX.val[39]'(by simp) := by
  obtain ⟨hread, hy, hem⟩ := mode3_start_read hm
  obtain ⟨gx, hg, hgx⟩ := hg
  -- Every sprite read, the ghost is OAM's X.
  obtain rfl : oamX = gx := by
    have this : gx.val = oamX.val := by
      apply List.ext_getElem (by simp)
      intro k h1 h2
      have hk : k < 40 := by simpa using h2
      have e := (hgx k (by rw [hread]; simpa using hk) hk).symm.trans (hx k hk)
      have e' := Result.ok_injective e
      rwa [getElem!_pos gx.val k h1, getElem!_pos oamX.val k h2] at e'
    exact (Std.Array.ext _ _ this).symm
  unfold ppu.display.glue.scan.ghost_at at hg
  split at hg
  · simp at hg
  obtain ⟨pc, hpc, hg⟩ := bind_eq_ok hg
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨i, hi, hg⟩ := bind_eq_ok hg
  rw [hread, show ppu.display.glue.scan.read_before 40#u8 = ok 39#u8 from rfl] at hi
  obtain rfl := Result.ok_injective hi
  obtain ⟨i1, hi1, hg⟩ := bind_eq_ok hg
  obtain ⟨x, hxi, hg⟩ := bind_eq_ok hg
  obtain ⟨eh, heh, hg⟩ := bind_eq_ok hg
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hg
  obtain ⟨hxl, rfl⟩ := hg
  -- The store after the scan's last edge.
  obtain ⟨hh, hhv, hsa⟩ := hs
  have h162 : hh.val = 162 := by have := he.2.1; omega
  obtain ⟨ho1, ho2⟩ := store_at_end hsa h162
  obtain ⟨hn1, hn2⟩ := ceres_core.mode3.scan_end_latches kTail he
  have hx39 : x = oamX.val[39]'(by simp) := by
    simp only [lift, Result.ok.injEq] at hi1
    subst hi1
    rw [index_39] at hxi
    exact (Result.ok_injective hxi).symm
  have hsc : ppu.display.glue.scan.start_scanned l.pace.objs p s.1 o t.1 oamX hh = ok true := by
    unfold ppu.display.glue.scan.start_scanned
    rw [(ceres_core.scan.scan_end_saves kTail he).1, loop_of_objs hl]
    simp only [bind_ok, ↓reduceIte]
    rw [hem]
    simp only [bind_ok, ↓reduceIte]
    rw [heh]
    have h7 : hh > (-7)#i32 := by scalar_tac
    simp only [bind_ok, ↓reduceIte, h7]
    rw [hsa]
    simp [Starting.fetched hp]
  have k := kS l p s.1 o t.1 oamX hh
  unfold ppu.display.glue.scan.start_holds_ids at k
  rw [hsc] at k
  simp only [bind_ok, ↓reduceIte] at k
  exact ⟨k, hy, hxl.trans hx39, hn1, hn2, ho1, ho2⟩

end ceres_core.sketch.dmg.line
