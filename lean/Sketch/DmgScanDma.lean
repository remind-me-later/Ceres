import Sketch.DmgDma
import Ceres.Bisim.StartDma
open Aeneas Aeneas.Std Result ceres_core

/-!
# The scan beside an OAM DMA, on the line

The scan's dots beside a DMA carry the netlist's store on its ghost of the
X each read latched, and ceres's ghost beside it
(`Ceres/Bisim/ScanGhostsDma.lean`, `scan_ghost_steps_dma`). At the scan's
end the two ghosts are alike on all 40 sprites (`GEnd`), and mode 3's
start takes them (`Ceres/Bisim/StartDma.lean`). Here: ceres's ghost step
in the claims is the glue's (`ghost_dot_eq_read`).
-/

open ceres_core.ppu.display.objects.relation (CeresSide Line NetSide)

section ghosts
open ceres_core.sketch.dmg.line (read_cond ghost_dot_read)

/-- The glue's `read_before` as a value. -/
theorem read_before_val (k : U8) (hk : k.val < 40) :
    ∃ b, ppu.display.glue.scan.read_before k = ok b ∧
      b.val = if k.val = 0 then 39 else k.val - 1 := by
  unfold ppu.display.glue.scan.read_before
  by_cases hk0 : k = 0#u8
  · exact ⟨39#u8, by simp [hk0], by subst hk0; rfl⟩
  · have hne : k.val ≠ 0 := fun h0 => hk0 (UScalar.eq_of_val_eq (h0.trans rfl))
    obtain ⟨z, hz, hzv, -⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.sub_spec (x := k) (y := 1#u8) (by scalar_tac))
    refine ⟨z, by simp [hk0, hz], ?_⟩
    have h1 : (1#u8 : U8).val = 1 := rfl
    split <;> omega

/-- At a read dot with the DMA hiding OAM from the search, the ghost takes
the X of the read before. -/
theorem ghost_dot_read_hidden {p : ppu.Ppu} {c : CeresSide} {gx : Std.Array U8 40#usize} {h : I32}
    (hr : -7 ≤ h.val ∧ h.val ≤ 161) (hy : ceres_core.scan.reads h = true) (hc : c.read.val < 40)
    (hd : ppu.display.objects.PpuCore.dma_hides_object_search p.core = ok true) :
    ∃ gx', ppu.display.glue.scan.ghost_dot p c gx h = ok gx' ∧
      gx'.val = gx.val.set c.read.val gx.val[if c.read.val = 0 then 39 else c.read.val - 1]! := by
  unfold ppu.display.glue.scan.ghost_dot
  obtain ⟨i, hi, -⟩ := ceres_core.scan.i32_add (x := h) (y := 4#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨i1, hi1, -⟩ := ceres_core.scan.spec_ok_exists (IScalar.rem_spec i (y := 4#i32) (by simp))
  obtain ⟨h1, h2⟩ := (read_cond hr hi hi1).mpr hy
  have hc' : c.read < ppu.oam.Oam.OBJECTS := by
    simp only [ppu.oam.Oam.OBJECTS]
    scalar_tac
  obtain ⟨b, hb, hbv⟩ := read_before_val c.read hc
  have hb40 : b.val < 40 := by rw [hbv]; split <;> omega
  obtain ⟨j, hj, hjv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.cast_inBounds_spec .Usize b (by scalar_tac))
  obtain ⟨x, hxg, hxv⟩ := ceres_core.scan.spec_ok_exists
    (Std.Array.index_usize_spec gx j (by simp; scalar_tac))
  obtain ⟨j2, hj2, hj2v⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.cast_inBounds_spec .Usize c.read (by scalar_tac))
  obtain ⟨gx', hu, hgx⟩ := ceres_core.scan.spec_ok_exists
    (Std.Array.update_spec gx j2 x (by simp; scalar_tac))
  refine ⟨gx', ?_, ?_⟩
  · simp [hi, hi1, h1, h2, hc', ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hd, hb, hj, hxg, hj2, hu]
  · have hbi : (if c.read.val = 0 then 39 else c.read.val - 1) < 40 := by split <;> omega
    rw [hgx, Std.Array.set_val_eq, hj2v, hxv]
    simp [hjv, hbv, hbi]

/-- The claims' read, as a value. -/
theorem ceres_ghost_read_val (gx : Std.Array U8 40#usize) (k : U8) (hidden : Bool)
    (oamX : Std.Array U8 40#usize) (hk : k.val < 40) :
    ∃ g, ppu.display.objects.relation.ceres_ghost_read gx k hidden oamX = ok g ∧
      g.val = gx.val.set k.val
        (if hidden then gx.val[if k.val = 0 then 39 else k.val - 1]! else oamX.val[k.val]!) := by
  obtain ⟨b, hb, hbv⟩ := read_before_val k hk
  have hb' : (if k = 0#u8 then ok 39#u8 else k - 1#u8) = ok b := hb
  have hb40 : b.val < 40 := by rw [hbv]; split <;> omega
  unfold ppu.display.objects.relation.ceres_ghost_read
  cases hidden
  · obtain ⟨j, hj, hjv⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.cast_inBounds_spec .Usize k (by scalar_tac))
    obtain ⟨y, hy, hyv⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec oamX j (by simp; scalar_tac))
    obtain ⟨g, hu, hgv⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.update_spec gx j y (by simp; scalar_tac))
    refine ⟨g, ?_, ?_⟩
    · simp [hb', hj, hy, hu]
    · simp [hgv, hyv, hjv, hk]
  · obtain ⟨j, hj, hjv⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.cast_inBounds_spec .Usize b (by scalar_tac))
    obtain ⟨y, hy, hyv⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec gx j (by simp; scalar_tac))
    obtain ⟨j2, hj2, hj2v⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.cast_inBounds_spec .Usize k (by scalar_tac))
    obtain ⟨g, hu, hgv⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.update_spec gx j2 y (by simp; scalar_tac))
    refine ⟨g, ?_, ?_⟩
    · simp [hb', hj, hy, hj2, hu]
    · have hbi : (if k.val = 0 then 39 else k.val - 1) < 40 := by split <;> omega
      simp [hgv, hyv, hjv, hj2v, hbv, hbi]

/-- T2's goal: at a read dot, the glue's ghost step is the claims' read of
sprite `c.read`, hidden as the PPU's DMA hides it, OAM's X `oamX` where it
does not. -/
theorem ghost_dot_eq_read {p : ppu.Ppu} {c : CeresSide} {gx oamX : Std.Array U8 40#usize} {h : I32}
    {hid : Bool}
    (hr : -7 ≤ h.val ∧ h.val ≤ 161) (hy : ceres_core.scan.reads h = true) (hc : c.read.val < 40)
    (hd : ppu.display.objects.PpuCore.dma_hides_object_search p.core = ok hid)
    (hx : hid = false → ppu.display.glue.scan.search_x p = ok oamX.val[c.read.val]!) :
    ppu.display.glue.scan.ghost_dot p c gx h =
      ppu.display.objects.relation.ceres_ghost_read gx c.read hid oamX := by
  cases hid
  · obtain ⟨g, hg, hgv⟩ := ceres_ghost_read_val gx c.read false oamX hc
    obtain ⟨gx', hq, hqv⟩ := ghost_dot_read hr hy hc hd (hx rfl)
    rw [hq, hg]
    congr 1
    rw [Std.Array.eq_iff, hqv, hgv]
    simp
  · obtain ⟨g, hg, hgv⟩ := ceres_ghost_read_val gx c.read true oamX hc
    obtain ⟨gx', hq, hqv⟩ := ghost_dot_read_hidden hr hy hc hd
    rw [hq, hg]
    congr 1
    rw [Std.Array.eq_iff, hqv, hgv]
    simp

end ghosts
