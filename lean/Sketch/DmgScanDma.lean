import Sketch.DmgLatchDma
import Ceres.Bisim.ScanGhostsDma
import Ceres.Bisim.ScanGlue
import Ceres.Bisim.Mode3
open Aeneas Aeneas.Std Result ceres_core

/-!
# The scan beside an OAM DMA, on the line

The scan's dots beside a DMA carry the netlist's store on its ghost of the
X each read latched, and ceres's ghost beside it
(`Ceres/Bisim/ScanGhostsDma.lean`, `scan_ghost_steps_dma`). At the scan's
end the two ghosts are alike on all 40 sprites (`GEnd`), and the line is at
mode 3's start (`gscan_end`). Here: ceres's ghost step in the claims is the
glue's (`ghost_dot_eq_read`).
-/

open ceres_core.ppu.display.objects.relation (CeresSide Line NetSide)
open ceres_core.sketch.dmg.line ceres_core.glue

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

/-! ### Ceres's scan dot beside a DMA -/

-- `cerModelD` and `cerScanBeside` are `Sketch/DmgDma.lean`'s, where
-- `cerDDot` takes the scan's branch with them.

theorem cerModelD_seen (c : CerFull) : cerModelD c (seenDma c.ppu) = cerModel c := by
  simp [cerModelD, cerModel, putDma_seen]

/-- With the DMA the PPU holds, the scan's dot beside it is ceres's plain
dot: the PPU's dot leaves the DMA's fields as they were (the glue's claims,
`scan_dot_at`/`tail_dot_at`, or directly from `ppuDot`). Prove it from
`cerFullDot`'s first branch; if `ppuDot` can change the DMA's fields, use
the claim lemmas `ceres_core.glue.scan_dot_at_dma`/`tail_dot_at_dma`
(Ceres/Bisim/ScanGlue.lean) with `d := seenDma c.ppu`, which give
`seenDma p' = d`, and add the premise they need. -/
theorem cerScanBeside_seen {c : CerFull} (j : U8) (hs : inScan c.mh = true)
    (hl : c.ppu.core.d.current_line.val < 144)
    (hsd : ∀ q ints, ppuDot c.vram c.ppu noInts = ok (q, ints) → seenDma q = seenDma c.ppu) :
    cerScanBeside c (seenDma c.ppu) = cerFullDot c j := by
  have hin : (inScan c.mh && decide (c.ppu.core.d.current_line.val < 144)) = true := by
    simp [hs, hl]
  unfold cerScanBeside cerFullDot
  rw [if_pos hin, cerModelD_seen, putDma_seen]
  congr 1
  funext m
  generalize hr : ppuDot c.vram c.ppu noInts = r
  cases r with
  | ret x =>
    obtain ⟨q, ints⟩ := x
    have hq : putDma q (seenDma c.ppu) = q := by
      rw [← hsd q ints hr, putDma_seen]
    simp [hq]
  | vis i k =>
    cases i with
    | fail e =>
      have hk : k = PEmpty.elim := funext fun a => nomatch a
      subst hk
      simp [← Result.fail_eq_vis]
  | div => simp

/-- The PPU the model reads beside `d`. -/
noncomputable def modelPpuD (c : CerFull) (d : ppu.display.glue.dma.DmaSeen) : Result ppu.Ppu :=
  if c.mh.val ≤ 151 then do
    let (_, p1, _) ← ppu.display.Ppu.unit_start (putDma c.ppu d) noInts
    ok p1
  else ok (putDma c.ppu d)

/-- The dot's first unit with the DMA `d` put in: the PPU then sees `d`, and
its model is a DMG-B's (`scan_dot_at_dma`'s first part, the frame). -/
-- @assumes glue-memories-through-hooks
theorem dma_unit_frame (k : KaniScanGlue) {p : ppu.Ppu}
    {c : ppu.display.objects.relation.CeresSide} {h : Std.I32}
    (hs : ppu.display.glue.scan.scan_start_from p c h = ok true) (ints) (n : ppu.display.glue.Any)
    (gx : Std.Array Std.U8 40#usize)
    (d : ppu.display.glue.dma.DmaSeen) :
    ∃ p1 i1, ppu.display.Ppu.unit_start (putDma p d) ints = ok (true, p1, i1) ∧
      seenDma p1 = d ∧ p1.core.model = .DmgB := by
  obtain ⟨_, h1⟩ := k.1 p c h ints n d gx hs
  unbind h1 [ppu.display.glue.scan.scan_start_agrees, seen_dma_eq, put_dma_eq, putDma_seen]
  obtain ⟨was, hwas, g0, hg0, r1, p1, ⟨i1, hu1⟩, l1, hl1, b1, hb1, k1, hk1, g1, hg1,
    rfl, rfl, rfl, rfl, hgg, -⟩ := h1
  have hsd := same_dma_eq hl1
  exact ⟨p1, i1, hu1, hsd, (frame_ok_dma (machine_from_frame hb1)).1⟩

/-- The PPU the model reads beside `d`, and what the claims need of it: the
DMG's, hiding by `d.runs`, and ceres's model's dot on it. -/
-- @assumes glue-memories-through-hooks
theorem dma_facts (kSG : KaniScanGlue) {c : CerFull} {d : ppu.display.glue.dma.DmaSeen}
    (hs : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false) :
    ∃ q, modelPpuD c d = ok q ∧
      (if c.mh ≤ 151#i32 then (do
        let (_, dmg2, _) ← ppu.display.Ppu.unit_start (putDma c.ppu d) noInts
        ok dmg2) else ok (putDma c.ppu d)) = ok q ∧
      ppu.display.PpuCore.is_cgb_hardware q.core = ok false ∧
      ppu.display.objects.PpuCore.dma_hides_object_search q.core = ok d.runs ∧
      cerModelD c d = ppu.display.glue.scan.model_dot q c.model c.mh := by
  by_cases h151 : c.mh.val ≤ 151
  · have h151' : c.mh ≤ 151#i32 := by scalar_tac
    obtain ⟨p1, i1, hu, hseen, hm⟩ := dma_unit_frame kSG (scan_next hs h151) noInts (anyOf 0#u8)
      (Std.Array.repeat 40#usize 0#u8) d
    have hcgb : ppu.display.PpuCore.is_cgb_hardware p1.core = ok false := by
      simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
    have hid : ppu.display.objects.PpuCore.dma_hides_object_search p1.core = ok d.runs := by
      have := hides_put (p := p1) d hcgb
      rwa [put_seen_of hseen] at this
    refine ⟨p1, ?_, ?_, hcgb, hid, ?_⟩
    · unfold modelPpuD; simp [h151, hu]
    · simp [h151', hu]
    · unfold cerModelD; simp [h151, hu]
  · have h151' : ¬ c.mh ≤ 151#i32 := by scalar_tac
    refine ⟨putDma c.ppu d, ?_, ?_, hdmg, hides_put d hdmg, ?_⟩
    · unfold modelPpuD; simp [h151]
    · simp [h151']
    · unfold cerModelD; simp [h151]

-- @assumes glue-memories-through-hooks
theorem cer_model_reads_dma (kMR : KaniModelReads)
    (kSG : ceres_core.glue.KaniScanGlue) {c : CerFull} {d : ppu.display.glue.dma.DmaSeen}
    {m : ppu.display.objects.relation.CeresSide}
    (hs : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true)
    (hrd : ceres_core.scan.reads c.mh = true)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hnw : d.runs = false → memory.dma.DmaPhase.written d.phase = ok none)
    (hm : cerModelD c d = ok m) :
    ∃ y x L q, ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ =
        ok y ∧
      ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)⟩ =
        ok x ∧
      ppu.display.glue.scan.line_of c.ppu = ok L ∧
      ppu.display.objects.relation.ceres_read_dma c.model L y d.runs = ok m ∧
      modelPpuD c d = ok q ∧
      ppu.display.objects.PpuCore.dma_hides_object_search q.core = ok d.runs ∧
      (d.runs = false → ppu.display.glue.scan.search_x q = ok x) ∧
      (c.model.read.val : Int) = (c.mh.val + 3) / 4 := by
  obtain ⟨q, hq, hP, hcgbq, hidq, hcm⟩ := dma_facts kSG hs hdmg
  have hmq : ppu.display.glue.scan.model_dot q c.model c.mh = ok m := by
    rw [← hcm]; exact hm
  simp only [ceres_core.scan.reads, decide_eq_true_eq] at hrd
  obtain ⟨hmod, hlo, hhi⟩ := hrd
  obtain ⟨i, hi, hiv⟩ := ceres_core.scan.i32_add (x := c.mh) (y := 4#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨i1, hi1, hi1v⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec i (y := 4#i32) (by simp))
  have hone : i1 = 1#i32 := by
    apply IScalar.eq_of_val_eq
    rw [hi1v]
    simp only [show ((4#i32 : I32)).val = 4 from rfl] at hiv ⊢
    rw [hiv, Int.tmod_eq_emod_of_nonneg (by omega)]
    simp only [show ((1#i32 : I32)).val = 1 from rfl]
    omega
  have h0 := kMR.1 c.ppu c.model c.mh noInts d
  unfold ppu.display.glue.scan.model_reads_oam at h0
  simp only [hs, hio, Bool.or_self, Bool.false_eq_true, ↓reduceIte,
    bind_ok, hi, hi1, hone, bne_self_eq_false] at h0
  have hP' : (if c.mh ≤ 151#i32 then (do
      let (_, dmg2, _) ← ppu.display.Ppu.unit_start (putDma c.ppu d) noInts
      ok dmg2) else ok (putDma c.ppu d)) = ok q := hP
  simp only [Bool.false_eq_true, ↓reduceIte, not_true_eq_false, decide_false] at h0
  unbind h0 [put_dma_eq, hP', ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hidq]
  obtain ⟨i2, hi2, i3, hi3, i4, hi4, i5, hi5, y, hy, i5x, hi5x, x, hx, line, hline, o, ho, w, hw,
    i6, hi6, e, he, iy, hiy, ry, hry, ix, hix, rx, hrx, after, haft, r9, hr9, r10, hr10,
    hrd', hly, htall, hrdx⟩ := h0
  simp only [decide_eq_true_eq] at hly htall hrdx
  -- The byte's index, `(h + 3) / 4` four times.
  have v2 := ceres_core.mode3.i32_add_val hi2
  simp only [show ((3#i32 : I32)).val = 3 from rfl] at v2
  obtain ⟨z3, hz3, hz3v⟩ := IScalar.div_spec (x := i2) (y := 4#i32) (by simp) (by simp)
  rw [hi3] at hz3
  obtain rfl := Result.ok_injective hz3
  have v3 : i3.val = (c.mh.val + 3) / 4 := by
    rw [hz3v, v2, Int.tdiv_eq_ediv_of_nonneg (by omega)]
    rfl
  obtain ⟨z4, hz4, hz4v⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.hcast_inBounds_spec .U8 i3 (by constructor <;> scalar_tac))
  rw [hi4] at hz4
  obtain rfl := Result.ok_injective hz4
  obtain ⟨z5, hz5, hz5v⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.mul_spec (x := i4) (y := 4#u8) (by scalar_tac))
  rw [hi5] at hz5
  obtain rfl := Result.ok_injective hz5
  have h4 : (i4.val : Int) = (c.mh.val + 3) / 4 := by rw [hz4v, v3]
  have hlt : 4 * ((c.mh.val + 3) / 4).toNat + 1 < 256 := by omega
  simp only [show ((4#u8 : U8)).val = 4 from rfl] at hz5v
  have hidx : i5 = ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ := by
    apply UScalar.eq_of_val_eq
    rw [hz5v]
    show i4.val * 4 = (BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)).toNat
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt (by omega)]
    omega
  have hidx1 : i5x = ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)⟩ := by
    have := ceres_core.mode3.u8_add_val hi5x
    apply UScalar.eq_of_val_eq
    rw [this, hz5v]
    show i4.val * 4 + 1 = (BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)).toNat
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt hlt]
    omega
  have hread : (c.model.read.val : Int) = (c.mh.val + 3) / 4 := by
    rw [hi3] at hr10
    obtain rfl := Result.ok_injective hr10
    subst hrdx
    simp only [lift, Result.ok.injEq] at hr9
    rw [← v3, ← hr9]
    rw [UScalar.hcast_val_eq]
    have hr : c.model.read.val < 256 := c.model.read.hBounds
    simp only [IScalarTy.numBits]
    rw [Int.bmod_def]
    split <;> omega
  have hL : after = line := by
    obtain ⟨_, _⟩ := after
    obtain ⟨_, _⟩ := line
    simp_all
  subst hL
  have h153 : c.mh ≤ 153#i32 := by scalar_tac
  by_cases hr : d.runs = true
  · refine ⟨y, x, after, q, hidx ▸ hy, hidx1 ▸ hx, hline, ?_, hq, hidq, ?_, hread⟩
    · rw [← hmq]
      unfold ppu.display.glue.scan.model_dot
      simp only [hi, hi1, hone, bind_ok, h153, decide_true, Bool.and_self, ↓reduceIte,
        ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hi6, he, hiy, hry, haft, hidq, hr]
      unfold ppu.display.objects.relation.ceres_read_dma
      simp
    · intro h
      rw [hr] at h
      cases h
  · have hr' : d.runs = false := by simpa using hr
    have ho' : o = none := (Result.ok_injective ((hnw hr').symm.trans ho)).symm
    subst ho'
    have hw0 : w = false := (Result.ok_injective (show Result.ok false = Result.ok w from hw)).symm
    subst hw0
    simp only [hr', Bool.false_or, Bool.and_eq_true, decide_eq_true_eq] at hrd'
    obtain ⟨rfl, rfl⟩ := hrd'
    refine ⟨ry, rx, after, q, hidx ▸ hy, hidx1 ▸ hx, hline, ?_, hq, hidq, ?_, hread⟩
    · rw [hr', ← hmq]
      unfold ppu.display.glue.scan.model_dot
      simp only [hi, hi1, hone, bind_ok, h153, decide_true, Bool.and_self, ↓reduceIte,
        ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hi6, he, hiy, hry, haft, hidq, hr',
        ceres_read_dma_false]
    · intro _
      unfold ppu.display.glue.scan.search_x
      simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hi6, he, hix, hrx, bind_ok]

/-! ### Ceres's scan dots beside a DMA

Ceres's dot beside an OAM DMA its PPU sees, through the scan: at the
line's first two dots HBlank's glue (`cer_scan_lead_dma`); through the
reads, the model's dot the claims' on OAM's Y, hidden as the DMA runs, and
its ghost of the latched X the claims' read (`cer_scan_mid_dma`); the
tail's the same (`cer_scan_tail_dma`). -/

section lead
open ceres_core.bisim
open ceres_core.ppu.display.glue.hblank (hblank_at model_start)

-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
-- @assumes glue-memories-through-hooks
theorem cer_scan_lead_dma (k : KaniHBlank) {c : CerFull} (d : ppu.display.glue.dma.DmaSeen)
    (hh : c.mh.val = -7 ∨ c.mh.val = -5) (hb : hblank_at c.ppu = ok true) :
    ∃ q ints', ppuDot c.vram (putDma c.ppu d) noInts = ok (q, ints') ∧ seenDma q = d ∧
      cerModelD c d = ok c.model ∧
      cerScanBeside c d = ok (false, ⟨putDma q (seenDma c.ppu),
        loopOr (putDma q (seenDma c.ppu)) c.loop, 0#u8, c.model, nextHOr c.mh, c.vram, 0⟩) ∧
      ((c.ppu.pace.state = .OamScanObject ∧ ppu.display.glue.scan.scan_at
          (putDma q (seenDma c.ppu)) (modelStart (putDma q (seenDma c.ppu))) (-3)#i32 = ok true) ∨
        (c.ppu.pace.state ≠ .OamScanObject ∧ hblank_at (putDma q (seenDma c.ppu)) = ok true)) ∧
      (0 ≤ ceres_core.glue.lineClock c.ppu → ceres_core.glue.lineClock c.ppu ≤ 909 →
        ceres_core.glue.lineClock (putDma q (seenDma c.ppu)) = ceres_core.glue.lineClock c.ppu + 2) ∧
      ((putDma q (seenDma c.ppu)).core.d.oam_latches.y = c.ppu.core.d.oam_latches.y ∧
        (putDma q (seenDma c.ppu)).core.d.oam_latches.x = c.ppu.core.d.oam_latches.x) ∧
      OamKept c.ppu (putDma q (seenDma c.ppu)) ∧
      ∃ L L' e e', ppu.display.glue.scan.line_of c.ppu = ok L ∧
        ppu.display.glue.scan.line_of (putDma q (seenDma c.ppu)) = ok L' ∧
        ppu.display.glue.hblank.ends_line c.ppu.pace.state = ok e ∧
        ppu.display.glue.hblank.ends_line (putDma q (seenDma c.ppu)).pace.state = ok e' ∧
        L'.tall = L.tall ∧ L'.ly.val = L.ly.val + (if e && !e' then 1 else 0) := by
  obtain ⟨q, ints', hd, hs, p', hp', hcase, htk, hlat, hok, hline⟩ :=
    hblank_beside (vram := c.vram) k hb noInts d
  subst hp'
  obtain ⟨r, p1, i1, hu⟩ := ppuDot_unit_start hd
  have hmodel : cerModelD c d = ok c.model := by
    unfold cerModelD
    have : c.mh.val ≤ 151 := by omega
    simp only [this, ↓reduceIte, hu, bind_ok]
    exact model_dot_lead hh
  have hcs : cerScanBeside c d = ok (false, ⟨putDma q (seenDma c.ppu),
      loopOr (putDma q (seenDma c.ppu)) c.loop, 0#u8, c.model, nextHOr c.mh, c.vram, 0⟩) := by
    unfold cerScanBeside
    simp [hmodel, hd]
  refine ⟨q, ints', hd, hs, hmodel, hcs, ?_, htk, hlat, hok, hline⟩
  rcases hcase with ⟨hst, m, hm, hsa⟩ | hn
  · rw [model_start_eq] at hm
    obtain rfl := Result.ok_injective hm
    exact Or.inl ⟨hst, hsa⟩
  · exact Or.inr hn

end lead

-- @assumes glue-memories-through-hooks
theorem cer_scan_mid_dma (kMR : KaniModelReads) (kSG : KaniScanGlue) {c : CerFull}
    {d : ppu.display.glue.dma.DmaSeen} {gc oamX : Std.Array U8 40#usize}
    (hh : -3 ≤ c.mh.val ∧ c.mh.val ≤ 151)
    (hsa : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hnw : d.runs = false → memory.dma.DmaPhase.written d.phase = ok none)
    (hox : OamXs c.ppu oamX)
    (hg : ppu.display.glue.scan.ghost_at c.ppu c.model gc = ok true) :
    ∃ c' y gc', cerScanBeside c d = ok (false, c') ∧
      (ceres_core.scan.reads c.mh = true →
        ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ = ok y) ∧
      ceres_core.scan.cerScanD (lineOr c.ppu) (c.model, c.mh) (y, y, false, d.runs) =
        ok ((), (c'.model, c'.mh)) ∧
      (if ceres_core.scan.reads c.mh then
        ppu.display.objects.relation.ceres_ghost_read gc c.model.read d.runs oamX else ok gc) =
        ok gc' ∧
      ppu.display.glue.scan.ghost_at c'.ppu c'.model gc' = ok true ∧
      ppu.display.glue.scan.scan_at c'.ppu c'.model c'.mh = ok true ∧
      ppu.display.glue.scan.line_of c'.ppu = ppu.display.glue.scan.line_of c.ppu ∧
      OamKept c.ppu c'.ppu := by
  have h151 : c.mh.val ≤ 151 := hh.2
  have hr7 : -7 ≤ c.mh.val ∧ c.mh.val ≤ 161 := ⟨by omega, by omega⟩
  have hs' := scan_next hsa hh.2
  obtain ⟨p1, i1, cc, h2, p', ints', gx', hu, hcc, hgx, hh2, hq, -, -, hsa2, hl, -, hgh⟩ :=
    scan_dot_at_dma (vram := c.vram) kSG hs' noInts (anyOf 0#u8) gc d hio
  have hv := ceres_core.mode3.i32_add_val hh2
  have hn : nextHOr c.mh = h2 := nextHOr_of hh2 (by simp at hv; omega)
  have hcm : cerModelD c d = ok cc := by
    unfold cerModelD
    simp [h151, hu, hcc]
  have hqpp : modelPpuD c d = ok p1 := by
    unfold modelPpuD
    simp [h151, hu]
  have hkeep : OamKept c.ppu (putDma p' (seenDma c.ppu)) := by
    intro k
    obtain ⟨-, -, -, -, pk, intsk, -, -, -, -, -, hqk, -, -, -, -, hok, -⟩ :=
      scan_dot_at_dma (vram := c.vram) kSG hs' noInts k gc d hio
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hq.symm.trans hqk))
    exact hok
  by_cases hrd : ceres_core.scan.reads c.mh = true
  · obtain ⟨y, x, L, q, hy, hx, hL, hmr, hq0, hidq, hxs, hread⟩ :=
      cer_model_reads_dma kMR kSG hsa hrd hdmg hio hnw hcm
    have hqp : q = p1 := Result.ok_injective (hq0.symm.trans hqpp)
    rw [hqp] at hidq hxs
    have hc40 : c.model.read.val < 40 := by omega
    have e : c.model.read.val = ((c.mh.val + 3) / 4).toNat := by omega
    have hxe : x = oamX.val[c.model.read.val]! := by
      rw [← e] at hx
      exact Result.ok_injective (hx.symm.trans (hox c.model.read.val hc40))
    have hxf : d.runs = false → ppu.display.glue.scan.search_x p1 = ok oamX.val[c.model.read.val]! :=
      fun hf => by rw [hxs hf, hxe]
    have hgg := ghost_dot_eq_read (p := p1) (c := c.model) (gx := gc) (oamX := oamX) (h := c.mh)
      (hid := d.runs) hr7 hrd hc40 hidq hxf
    have hL' : lineOr c.ppu = L := lineOr_eq hL
    refine ⟨⟨putDma p' (seenDma c.ppu), loopOr (putDma p' (seenDma c.ppu)) c.loop, 0#u8, cc,
      nextHOr c.mh, c.vram, 0⟩, y, gx', ?_, fun _ => hy, ?_, ?_, ?_, ?_, ?_, ?_⟩
    · unfold cerScanBeside
      simp [hcm, hq]
    · unfold ceres_core.scan.cerScanD
      simp [hrd, hL', hmr, hh2, hn]
    · rw [if_pos hrd, ← hgg]
      exact hgx
    · exact hgh hg
    · show ppu.display.glue.scan.scan_at (putDma p' (seenDma c.ppu)) cc (nextHOr c.mh) = ok true
      rw [hn]
      exact hsa2
    · show ppu.display.glue.scan.line_of (putDma p' (seenDma c.ppu)) =
        ppu.display.glue.scan.line_of c.ppu
      exact hl
    · intro k
      exact hkeep k
  · have hnr : ceres_core.scan.reads c.mh = false := by simpa using hrd
    have hcc' : cc = c.model := model_dot_no_read (p := p1) hr7 hnr hcc
    subst hcc'
    have hgc : gc = gx' :=
      Result.ok_injective ((ghost_dot_no_read (p := p1) (gx := gc) hr7 hnr).symm.trans hgx)
    refine ⟨⟨putDma p' (seenDma c.ppu), loopOr (putDma p' (seenDma c.ppu)) c.loop, 0#u8, c.model,
      nextHOr c.mh, c.vram, 0⟩, 0#u8, gx', ?_, fun h => absurd h hrd, ?_, ?_, ?_, ?_, ?_, ?_⟩
    · unfold cerScanBeside
      simp [hcm, hq]
    · unfold ceres_core.scan.cerScanD
      simp [hnr, hh2, hn]
    · rw [if_neg hrd, hgc]
    · exact hgh hg
    · show ppu.display.glue.scan.scan_at (putDma p' (seenDma c.ppu)) c.model (nextHOr c.mh) = ok true
      rw [hn]
      exact hsa2
    · show ppu.display.glue.scan.line_of (putDma p' (seenDma c.ppu)) =
        ppu.display.glue.scan.line_of c.ppu
      exact hl
    · intro k
      exact hkeep k

/-- `cer_model_reads_dma` at the scan's last read (153) with the tail's
PPU: no first unit, so no `KaniScanGlue` (the scan's dot-start facts are
`scan_at`, given). -/
-- @assumes glue-memories-through-hooks
theorem tail_reads_153 (kMR : KaniModelReads) {c : CerFull} {d : ppu.display.glue.dma.DmaSeen}
    {m : ppu.display.objects.relation.CeresSide}
    (hs : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true)
    (hrd : ceres_core.scan.reads c.mh = true) (hv153 : c.mh.val = 153)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hnw : d.runs = false → memory.dma.DmaPhase.written d.phase = ok none)
    (hm : cerModelD c d = ok m) :
    ∃ y x L, ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ =
        ok y ∧
      ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)⟩ =
        ok x ∧
      ppu.display.glue.scan.line_of c.ppu = ok L ∧
      ppu.display.objects.relation.ceres_read_dma c.model L y d.runs = ok m ∧
      (d.runs = false → ppu.display.glue.scan.search_x (putDma c.ppu d) = ok x) ∧
      (c.model.read.val : Int) = (c.mh.val + 3) / 4 := by
  have h151' : ¬ c.mh ≤ 151#i32 := by scalar_tac
  have hidq : ppu.display.objects.PpuCore.dma_hides_object_search (putDma c.ppu d).core =
      ok d.runs := hides_put d hdmg
  have hmq : ppu.display.glue.scan.model_dot (putDma c.ppu d) c.model c.mh = ok m := by
    have hcm : cerModelD c d =
        ppu.display.glue.scan.model_dot (putDma c.ppu d) c.model c.mh := by
      unfold cerModelD; simp [show ¬ c.mh.val ≤ 151 by omega]
    rw [← hcm]; exact hm
  have hP : (if c.mh ≤ 151#i32 then (do
      let (_, dmg2, _) ← ppu.display.Ppu.unit_start (putDma c.ppu d) noInts
      ok dmg2) else ok (putDma c.ppu d)) = ok (putDma c.ppu d) := by
    simp [h151']
  simp only [ceres_core.scan.reads, decide_eq_true_eq] at hrd
  obtain ⟨hmod, hlo, hhi⟩ := hrd
  obtain ⟨i, hi, hiv⟩ := ceres_core.scan.i32_add (x := c.mh) (y := 4#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨i1, hi1, hi1v⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec i (y := 4#i32) (by simp))
  have hone : i1 = 1#i32 := by
    apply IScalar.eq_of_val_eq
    rw [hi1v]
    simp only [show ((4#i32 : I32)).val = 4 from rfl] at hiv ⊢
    rw [hiv, Int.tmod_eq_emod_of_nonneg (by omega)]
    simp only [show ((1#i32 : I32)).val = 1 from rfl]
    omega
  have h0 := kMR.1 c.ppu c.model c.mh noInts d
  unfold ppu.display.glue.scan.model_reads_oam at h0
  simp only [hs, hio, Bool.or_self, Bool.false_eq_true, ↓reduceIte,
    bind_ok, hi, hi1, hone, bne_self_eq_false] at h0
  simp only [Bool.false_eq_true, ↓reduceIte, not_true_eq_false, decide_false] at h0
  unbind h0 [put_dma_eq, hP, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hidq]
  obtain ⟨i2, hi2, i3, hi3, i4, hi4, i5, hi5, y, hy, i5x, hi5x, x, hx, line, hline, o, ho, w, hw,
    i6, hi6, e, he, iy, hiy, ry, hry, ix, hix, rx, hrx, after, haft, r9, hr9, r10, hr10,
    hrd', hly, htall, hrdx⟩ := h0
  simp only [decide_eq_true_eq] at hly htall hrdx
  have v2 := ceres_core.mode3.i32_add_val hi2
  simp only [show ((3#i32 : I32)).val = 3 from rfl] at v2
  obtain ⟨z3, hz3, hz3v⟩ := IScalar.div_spec (x := i2) (y := 4#i32) (by simp) (by simp)
  rw [hi3] at hz3
  obtain rfl := Result.ok_injective hz3
  have v3 : i3.val = (c.mh.val + 3) / 4 := by
    rw [hz3v, v2, Int.tdiv_eq_ediv_of_nonneg (by omega)]
    rfl
  obtain ⟨z4, hz4, hz4v⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.hcast_inBounds_spec .U8 i3 (by constructor <;> scalar_tac))
  rw [hi4] at hz4
  obtain rfl := Result.ok_injective hz4
  obtain ⟨z5, hz5, hz5v⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.mul_spec (x := i4) (y := 4#u8) (by scalar_tac))
  rw [hi5] at hz5
  obtain rfl := Result.ok_injective hz5
  have h4 : (i4.val : Int) = (c.mh.val + 3) / 4 := by rw [hz4v, v3]
  have hlt : 4 * ((c.mh.val + 3) / 4).toNat + 1 < 256 := by omega
  simp only [show ((4#u8 : U8)).val = 4 from rfl] at hz5v
  have hidx : i5 = ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ := by
    apply UScalar.eq_of_val_eq
    rw [hz5v]
    show i4.val * 4 = (BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)).toNat
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt (by omega)]
    omega
  have hidx1 : i5x = ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)⟩ := by
    have := ceres_core.mode3.u8_add_val hi5x
    apply UScalar.eq_of_val_eq
    rw [this, hz5v]
    show i4.val * 4 + 1 = (BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)).toNat
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt hlt]
    omega
  have hread : (c.model.read.val : Int) = (c.mh.val + 3) / 4 := by
    rw [hi3] at hr10
    obtain rfl := Result.ok_injective hr10
    subst hrdx
    simp only [lift, Result.ok.injEq] at hr9
    rw [← v3, ← hr9]
    rw [UScalar.hcast_val_eq]
    have hr : c.model.read.val < 256 := c.model.read.hBounds
    simp only [IScalarTy.numBits]
    rw [Int.bmod_def]
    split <;> omega
  have hL : after = line := by
    obtain ⟨_, _⟩ := after
    obtain ⟨_, _⟩ := line
    simp_all
  subst hL
  have h153 : c.mh ≤ 153#i32 := by
    have : c.mh.val ≤ 153 := by omega
    exact this
  by_cases hr : d.runs = true
  · refine ⟨y, x, after, hidx ▸ hy, hidx1 ▸ hx, hline, ?_, ?_, hread⟩
    · rw [← hmq]
      unfold ppu.display.glue.scan.model_dot
      simp only [hi, hi1, hone, bind_ok, h153, decide_true, Bool.and_self, ↓reduceIte,
        ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hi6, he, hiy, hry, haft, hidq, hr]
      unfold ppu.display.objects.relation.ceres_read_dma
      simp
    · intro h
      rw [hr] at h
      cases h
  · have hr' : d.runs = false := by simpa using hr
    have ho' : o = none := (Result.ok_injective ((hnw hr').symm.trans ho)).symm
    subst ho'
    have hw0 : w = false := (Result.ok_injective (show Result.ok false = Result.ok w from hw)).symm
    subst hw0
    simp only [hr', Bool.false_or, Bool.and_eq_true, decide_eq_true_eq] at hrd'
    obtain ⟨rfl, rfl⟩ := hrd'
    refine ⟨ry, rx, after, hidx ▸ hy, hidx1 ▸ hx, hline, ?_, ?_, hread⟩
    · rw [hr', ← hmq]
      unfold ppu.display.glue.scan.model_dot
      simp only [hi, hi1, hone, bind_ok, h153, decide_true, Bool.and_self, ↓reduceIte,
        ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hi6, he, hiy, hry, haft, hidq, hr',
        ceres_read_dma_false]
    · intro _
      unfold ppu.display.glue.scan.search_x
      simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hi6, he, hix, hrx, bind_ok]

-- @assumes glue-memories-through-hooks
theorem cer_scan_tail_dma (kMR : KaniModelReads) (kST : KaniScanTail) {c : CerFull}
    {d : ppu.display.glue.dma.DmaSeen} {gc oamX : Std.Array U8 40#usize}
    (hh : 153 ≤ c.mh.val ∧ c.mh.val ≤ 161)
    (ht : ppu.display.glue.scan.tail_from c.ppu c.model c.mh = ok true)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hnw : d.runs = false → memory.dma.DmaPhase.written d.phase = ok none)
    (hox : OamXs c.ppu oamX)
    (hg : ppu.display.glue.scan.ghost_at c.ppu c.model gc = ok true) :
    ∃ c' y gc', cerScanBeside c d = ok (false, c') ∧
      (ceres_core.scan.reads c.mh = true →
        ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ = ok y) ∧
      ceres_core.scan.cerScanD (lineOr c.ppu) (c.model, c.mh) (y, y, false, d.runs) =
        ok ((), (c'.model, c'.mh)) ∧
      (if ceres_core.scan.reads c.mh then
        ppu.display.objects.relation.ceres_ghost_read gc c.model.read d.runs oamX else ok gc) =
        ok gc' ∧
      ppu.display.glue.scan.ghost_at c'.ppu c'.model gc' = ok true ∧
      ((c.mh = 161#i32 ∧ ppu.display.glue.scan.mode3_start_at c'.ppu c'.model = ok true) ∨
        (c.mh ≠ 161#i32 ∧ ppu.display.glue.scan.tail_at c'.ppu c'.model c'.mh = ok true)) ∧
      ppu.display.glue.scan.line_of c'.ppu = ppu.display.glue.scan.line_of c.ppu ∧
      OamKept c.ppu c'.ppu := by
  have hmh : ¬ c.mh.val ≤ 151 := by omega
  obtain ⟨c1, p2, i2, gx1, hc1, hgx1, hd2, -, hph, hl, -, hgh⟩ :=
    tail_dot_at_dma (vram := c.vram) kST ht noInts (anyOf 0#u8) gc d hio
  have hkept : OamKept c.ppu (putDma p2 (seenDma c.ppu)) := by
    intro n
    obtain ⟨-, p2', i2', -, -, -, hd2', -, -, -, hob', -⟩ :=
      tail_dot_at_dma (vram := c.vram) kST ht noInts n gc d hio
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hd2.symm.trans hd2'))
    exact hob'
  have hmod : cerModelD c d = ok c1 := by
    unfold cerModelD; rw [if_neg hmh]; exact hc1
  have hcs : cerScanBeside c d = ok (false, ⟨putDma p2 (seenDma c.ppu),
      loopOr (putDma p2 (seenDma c.ppu)) c.loop, 0#u8, c1, nextHOr c.mh, c.vram, 0⟩) := by
    simp [cerScanBeside, hmod, hd2]
  have hphase : (c.mh = 161#i32 ∧
      ppu.display.glue.scan.mode3_start_at (putDma p2 (seenDma c.ppu)) c1 = ok true) ∨
      (c.mh ≠ 161#i32 ∧ ppu.display.glue.scan.tail_at (putDma p2 (seenDma c.ppu)) c1
        (nextHOr c.mh) = ok true) := by
    rcases hph with ⟨h161, hm3⟩ | ⟨hne, h2, hh2, ht2⟩
    · exact Or.inl ⟨h161, hm3⟩
    · have hv := ceres_core.mode3.i32_add_val hh2
      have hne2 : h2.val ≠ 905 := by simp at hv; omega
      exact Or.inr ⟨hne, by rw [nextHOr_of hh2 hne2]; exact ht2⟩
  by_cases hrd : ceres_core.scan.reads c.mh = true
  · have h153 : c.mh.val = 153 := by
      simp only [ceres_core.scan.reads, decide_eq_true_eq] at hrd; omega
    have hs : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true := by
      unfold ppu.display.glue.scan.tail_from at ht
      have e : c.mh = 153#i32 := IScalar.eq_of_val_eq (by simp; omega)
      rw [e] at ht ⊢
      simpa using ht
    obtain ⟨y, x, L, hy, hx, hL, hread, hsx, hk⟩ :=
      tail_reads_153 kMR hs hrd h153 hdmg hio hnw hmod
    have hr : -7 ≤ c.mh.val ∧ c.mh.val ≤ 161 := by omega
    have hc : c.model.read.val < 40 := by omega
    have hx' : d.runs = false → ppu.display.glue.scan.search_x (putDma c.ppu d) =
        ok oamX.val[c.model.read.val]! := by
      intro hn
      have e1 : 4 * ((c.mh.val + 3) / 4).toNat + 1 = 4 * c.model.read.val + 1 := by omega
      have e2 : (⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)⟩ : U8) =
          ⟨BitVec.ofNat 8 (4 * c.model.read.val + 1)⟩ := by rw [e1]
      rw [e2] at hx
      rw [hsx hn]
      exact hx.symm.trans (hox _ hc)
    have hgg := (ghost_dot_eq_read hr hrd hc (hides_put d hdmg) hx').symm.trans hgx1
    have hb : (nextHOr c.mh).val = c.mh.val + 2 := nextHOr_val (by omega) (by omega)
    refine ⟨⟨putDma p2 (seenDma c.ppu), loopOr (putDma p2 (seenDma c.ppu)) c.loop, 0#u8, c1,
      nextHOr c.mh, c.vram, 0⟩, y, gx1, hcs, fun _ => hy, ?_, ?_, hgh hg, hphase, hl, hkept⟩
    · rw [ceres_core.scan.cerScanD_eq _ _ _ _ _ hb (by omega), if_pos hrd, lineOr_eq hL]
      simp [hread]
    · rw [if_pos hrd]; exact hgg
  · have hn : ceres_core.scan.reads c.mh = false := by simpa using hrd
    have hr : -7 ≤ c.mh.val ∧ c.mh.val ≤ 161 := by omega
    have hc1' : c1 = c.model := model_dot_no_read hr hn hc1
    have hgx : gx1 = gc := by
      rw [ghost_dot_no_read (p := putDma c.ppu d) hr hn] at hgx1
      exact (Result.ok_injective hgx1).symm
    have hb : (nextHOr c.mh).val = c.mh.val + 2 := nextHOr_val (by omega) (by omega)
    refine ⟨⟨putDma p2 (seenDma c.ppu), loopOr (putDma p2 (seenDma c.ppu)) c.loop, 0#u8, c1,
      nextHOr c.mh, c.vram, 0⟩, 0#u8, gx1, hcs, fun h => absurd h hrd, ?_, ?_, hgh hg, hphase, hl,
        hkept⟩
    · rw [ceres_core.scan.cerScanD_eq _ _ _ _ _ hb (by omega), if_neg hrd]
      simp [hc1']
    · rw [if_neg hrd, hgx]

/-! ### The scan's start beside a DMA

The scan beside a DMA is related by `GRel`, the store and both ghosts with
it (`ScanGhostsDma.lean`). It starts from the line's relation at the scan's
first dot with both sides' latches equal (`LatchedEq`, which
`latch_rest_level` leaves). -/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.linedot
open ceres_core.mode3 (Holds)
open ceres_core.rest (GRel rep gscan_starts)
open ceres_core.ppu.display.objects.relation (net_at_line_end ceres_at_line_end store_at_dma)

/-- The store's loop over empty slots changes nothing, at the line's
start. -/
theorem store_loop_empty (net : NetSide) (hs : net.slots = ppu.display.objects.relation.NO_SPRITES)
    (hsc : net.scan.scanning = false) (xs : Std.Array U8 10#usize) (gx : Std.Array U8 40#usize)
    (ok1 : Bool) :
    ppu.display.objects.relation.store_at_dma_loop net xs gx (-8)#i32 ok1 0#usize =
      ok (net, ok1) := by
  have step : ∀ (b : Bool) (i : Usize), i.val < 10 → ∃ j : Usize, j.val = i.val + 1 ∧
      ppu.display.objects.relation.store_at_dma_loop.body net xs gx (-8)#i32 b i =
        ok (ControlFlow.cont (b, j)) := by
    intro b i hi
    obtain ⟨o, ho, hov⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec ppu.display.objects.relation.NO_SPRITES i
        (by simp [ppu.display.objects.relation.NO_SPRITES]; scalar_tac))
    obtain rfl : o = none := by
      rw [hov]
      have : ∀ k (hk : k < 10), (ppu.display.objects.relation.NO_SPRITES).val[k]'(by
          simpa [ppu.display.objects.relation.NO_SPRITES] using hk) = none := by
        intro k hk
        simp only [ppu.display.objects.relation.NO_SPRITES, Std.Array.make]
        match k, hk with
        | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ | 6, _ | 7, _ | 8, _ | 9, _ => rfl
      exact this _ hi
    obtain ⟨x, hx, -⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec xs i (by simp; scalar_tac))
    obtain ⟨j, hj, hjv⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.add_spec (x := i) (y := 1#usize) (by scalar_tac))
    have hi10 : i < 10#usize := by scalar_tac
    refine ⟨j, by simpa using hjv, ?_⟩
    unfold ppu.display.objects.relation.store_at_dma_loop.body
    simp (config := {decide := true}) [hi10, hs, ho, hx, hj, hsc,
      ppu.display.objects.relation.same_slot, ppu.display.objects.relation.slot_holds,
      ppu.display.objects.relation.slot_passed]
  have run : ∀ (m : Nat) (b : Bool) (i : Usize), i.val + m = 10 →
      ppu.display.objects.relation.store_at_dma_loop net xs gx (-8)#i32 b i = ok (net, b) := by
    intro m
    induction m with
    | zero =>
      intro b i hi
      have hi10 : ¬ i < 10#usize := by scalar_tac
      unfold ppu.display.objects.relation.store_at_dma_loop
      rw [loop.eq_def]
      simp [ppu.display.objects.relation.store_at_dma_loop.body, hi10]
    | succ m ih =>
      intro b i hi
      obtain ⟨j, hj, hb⟩ := step b i (by omega)
      have := ih b j (by omega)
      unfold ppu.display.objects.relation.store_at_dma_loop at this ⊢
      rw [loop.eq_def]
      simp only [hb, bind_ok]
      exact this
  exact run 10 ok1 0#usize (by simp)

/-- At the line's start the store is empty: it holds whatever the odd
latches, the pipeline's X and the ghost. -/
theorem store_at_dma_start (count : U8) (ns : Bool) (l o : ceres_netlist.oam.NetOamLatches)
    (xs : Std.Array U8 10#usize) (gx : Std.Array U8 40#usize) (rb : Bool) {n0 : NetSide}
    (hn : net_at_line_end count ns l = ok n0) :
    store_at_dma n0 o xs gx (-8)#i32 rb = ok true := by
  unfold net_at_line_end at hn
  cases Result.ok_injective hn
  unfold store_at_dma
  rw [store_loop_empty _ rfl rfl]
  obtain ⟨v, hv⟩ := ceres_core.rest.x_of_ok gx 39#u8
  simp (config := {decide := true}) [hv]
  obtain ⟨i1, h1, -⟩ := ceres_core.scan.i32_add (x := (-8)#i32) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨i2, h2, -⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec i1 (y := 4#i32) (by decide))
  obtain ⟨i3, h3, -⟩ := ceres_core.scan.i32_add (x := (-8)#i32) (y := 11#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨i4, h4, -⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec i3 (y := 8#i32) (by decide))
  simp [h1, h2, h3, h4]

/-- The same, with the Ys the line's and no run (`GPinR`). -/
theorem gpin_of_line {n : NetLine} {c : CerFull} (hr : RL .scan n c) (hh : n.h.val = -7)
    (hl : LatchedEq n c) :
    ceres_core.rest.GPinR n.oamY n.line n.oamX
      ((((scanSide n, pipeOf n), oddOf n), rep (oddOf n))) ((c.model, c.mh), rep (oddOf n)) := by
  obtain ⟨hrel, ⟨hfl, hly⟩, hpa, -, hF⟩ := hr
  obtain ⟨y, x, hlt, ⟨he1, he2⟩, -⟩ := hl
  obtain ⟨hh2, hrel⟩ := hrel
  have hsh : (scanSide n).2.val = -7 := hh
  have hmh : c.mh.val = -7 := (congrArg IScalar.val hh2).symm.trans hsh
  obtain ⟨-, -, ⟨hppu, -⟩, -⟩ := hF
  have hmodel : c.model = modelStart c.ppu := by
    rcases hppu with ⟨-, -, -, h⟩ | ⟨h, -⟩ | ⟨h, -⟩ | ⟨h, -⟩ | ⟨h, -⟩
    · exact h
    all_goals omega
  rcases hrel with ⟨k, hk, hv, hw⟩ | ⟨j, hv, -⟩ | ⟨j, hv, -⟩
  rotate_left
  · omega
  · omega
  obtain rfl : k = 0 := by omega
  obtain ⟨count, ns, latches, mid, held, n0, c0, hc, -, hn, hce, hN, hC⟩ := hw
  have e0 : n0 = (scanSide n).1 := by
    simpa [ceres_core.scan.leadNet] using hN
  have e1 : c0 = c.model := by
    simpa [ceres_core.scan.leadCer] using hC
  have hlat : latches = ⟨y, y⟩ := by
    have h := hn
    unfold net_at_line_end at h
    have e := congrArg NetSide.latches (Result.ok_injective h)
    rw [e0] at e
    simp only at e
    rw [e]
    have hb := he2 rfl
    show n.side.latches = _
    generalize n.side.latches = l at he1 hb ⊢
    obtain ⟨a, b⟩ := l
    simp only at he1 hb
    rw [he1, hb]
  have hheld : held = y := by
    have h := hce
    unfold ceres_at_line_end at h
    have e := congrArg (fun s => s.latches.y) (Result.ok_injective h)
    simp only at e
    rw [e, e1, hmodel]
    unfold ppu.display.glue.latches_of at hlt
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hlt
    exact (Prod.mk.inj (Result.ok_injective hlt)).1
  subst hlat hheld
  have hs : scanSide n = (n0, n.h) := by rw [e0]; rfl
  have ht : (c.model, c.mh) = (c0, n.h) := by
    rw [e1]
    exact congrArg _ (IScalar.eq_of_val_eq (by rw [hmh, hh]))
  rw [hs] at hfl hpa ⊢
  rw [ht]
  refine ceres_core.rest.gpin_starts n.oamY hc hly hn hce hh hfl hpa ⟨(-8)#i32, by simp [hh], ?_⟩
  exact store_at_dma_start count ns _ _ _ _ false hn

/-- The scan's first dot with both sides' latches equal: related with the
store and both ghosts, the ghosts all the X the latches hold. -/
theorem gscan_of_line {n : NetLine} {c : CerFull} (hr : RL .scan n c) (hh : n.h.val = -7)
    (hl : LatchedEq n c) :
    GRel n.line n.oamX ((((scanSide n, pipeOf n), oddOf n), rep (oddOf n)))
      ((c.model, c.mh), rep (oddOf n)) :=
  ceres_core.rest.GRelP.rel (gpin_of_line hr hh hl)

/-! ### The scan's dots beside a DMA

The netlist's dot is its line's, the DMA's run `r` in it
(`lineDotDL n i r`, `netDDotR`'s); ceres's is the scan's beside the DMA its
PPU sees (`cerScanBeside`). The dot's input to the scan is OAM's Y on both
sides, the netlist's run and ceres's read hidden. -/

section dots
open ceres_core.bisim ceres_core.linedot
open ceres_core.rest (GRel NetG CerG KG KGX GRelX cerGD GEnd)
open ceres_core.ppu.display.objects.relation (net_edge net_edge_dma)
open ceres_core.ppu.display.glue.hblank (hblank_at)

/-- The scan's input for the netlist's line `n` with the DMA's run `r`,
ceres's read hidden as `hidden` has it. -/
def scanInD (n : NetLine) (r hidden : Bool) : ceres_core.scan.ScanInD :=
  ((ysOf n).1, (ysOf n).2, r, hidden)

/-- A dot whose pipeline's pixel counter is not at the stop ends no
mode 3. -/
theorem lineDotD_ends_nothing {n n' : NetLine} {i : LineIn} {r o : Bool}
    (h : lineDotD n i r = ok (o, n')) (hpx : n'.pipe.px = 0#u8) : o = false := by
  unfold lineDotD at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨p1, -, h⟩ := bind_eq_ok h
  obtain ⟨s1, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨p2, -, h⟩ := bind_eq_ok h
  obtain ⟨s2, hs2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨r2, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  have hp2 : p2.px = 0#u8 := by
    revert hpx
    unfold endLine
    split <;> exact id
  have : s2 = false := by
    unfold ceres_netlist.render_edge.NetPipeline.stop_mode3 at hs2
    obtain ⟨_, -, hs2⟩ := bind_eq_ok hs2
    rw [← Result.ok_injective hs2, hp2]
    simp [ceres_netlist.render_edge.STOP_PX]
  simp [this]

/-- OAM's Y at a read of the scan is the sprite's it reads. -/
theorem ysOf_read {n : NetLine} {h : I32} (hh : h.val = n.h.val)
    (hr : ceres_core.scan.reads h = true) :
    (ysOf n).1 = n.oamY.val[((h.val + 3) / 4).toNat]! := by
  have hk : -3 ≤ h.val ∧ h.val ≤ 153 ∧ (h.val + 3) % 4 = 0 := by
    simp only [ceres_core.scan.reads, decide_eq_true_eq] at hr
    omega
  have e : ceres_core.oam_ys.spriteOf n.h.val = ((h.val + 3) / 4).toNat := by
    unfold ceres_core.oam_ys.spriteOf
    rw [← hh, if_neg (by omega)]
    omega
  show ceres_core.oam_ys.yAt n.oamY n.h.val = _
  unfold ceres_core.oam_ys.yAt
  rw [e]

/-- A dot of ceres's scan beside a DMA leaves the loop the PPU holds and no
restart. -/
theorem cerScanBeside_shape {c c' : CerFull} {d : ppu.display.glue.dma.DmaSeen} {o : Bool}
    (h : cerScanBeside c d = ok (o, c')) :
    c'.loop = loopOr c'.ppu c.loop ∧ c'.restarts = 0#u8 := by
  unfold cerScanBeside at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨q, _⟩, -, h⟩ := bind_eq_ok h
  have e := (Prod.mk.inj (Result.ok_injective h)).2
  subst e
  exact ⟨rfl, rfl⟩

/-- The netlist's dot of the scan with OAM's latches settled is the line's
dot but for the index lines and the CPU's read, with the CPU off OAM's page
and, where the DMA runs, no read of OAM just before. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem quiet_scan_dma (kFl : ceres_core.rest.KaniScanFlags) (kRest : ceres_core.rest.KaniRestScan)
    {n m : NetLine} {i : LineIn} {r o : Bool}
    (hF : ceres_core.rest.FlagsAt (n.side, n.h)) (hP : ceres_core.rest.PipeAt (n.pipe, n.h))
    (hly : n.line.ly < 144#u8) (hlo : -7 ≤ n.h.val) (hhi : n.h.val ≤ 161)
    (h1 : i.2.1.1.addr.val / 256 ≠ 254) (h2 : i.2.1.2.addr.val / 256 ≠ 254)
    (hrd : n.reading = false ∨ r = false) (hd : lineDotD n i r = ok (o, m)) :
    ∃ ix, lineDotDL n i r = ok (o, { m with index := ix, reading := false }) := by
  refine lineDotDL_quietAt n i (by omega) ⟨h1, h2, ?_⟩ hrd hd
  intro n1 e1 p1 hn1 he1 hp1
  obtain ⟨hp, hpv, hfp⟩ := hF
  obtain ⟨hq, hqv, hpp⟩ := hP
  dsimp only at hpv hfp hqv hpp
  obtain rfl : hq = hp := IScalar.eq_of_val_eq (by omega)
  have off : ∀ (p : ceres_netlist.render_edge.NetPipeline) (h : I32), -7 ≤ h.val → h.val ≤ 162 →
      ceres_core.ppu.display.background.relation.rest.pipe_at p h = ok true →
      ppu.display.objects.relation.fetch_read p = ok false ∧
        ppu.display.objects.relation.fetch_hold p = ok false := by
    intro p h hl hu hpa
    by_cases h7 : h.val ≤ -7
    · unfold ceres_core.ppu.display.background.relation.rest.pipe_at at hpa
      have c7 : h <= (-7)#i32 := by scalar_tac
      simp only [c7, ↓reduceIte] at hpa
      have := rest_fetch_read hpa
      exact ⟨this.2, rest_fetch_hold this.1⟩
    · exact fetch_off_of_pipe p h (by omega) hu hpa
  -- the first edge
  obtain ⟨h', m1, hh, hm1, ho1, hf1⟩ := ceres_core.rest.flags_edge kFl (net := n.side) (h := hq)
    (line := n.line) (ysOf n).1 (by omega) (by omega) hly hfp
  have hv : h'.val = n.h.val := by
    have := ceres_core.rest.add_val hh (by scalar_tac) (by scalar_tac); simp at this; omega
  obtain rfl : h' = n.h := IScalar.eq_of_val_eq hv
  have es1 := (net_edge_dma_scan hm1 hn1).1
  obtain ⟨h'', e, q1, hh'', he, hq1, hpa1, -⟩ :=
    ceres_core.rest.scan_edge kRest i.2.1.1 (p := n.pipe) (h := hq) (by omega) (by omega) hpp
  obtain rfl : n.h = h'' := Result.ok_injective (hh.symm.trans hh'')
  rw [es1, ceres_core.rest.out_inputs_eq i.2.1.1 ho1] at he1
  obtain rfl : e = e1 := Result.ok_injective (he.symm.trans he1)
  obtain rfl : q1 = p1 := Result.ok_injective (hq1.symm.trans hp1)
  have a1 := off _ _ hlo (by omega) hpa1
  refine ⟨a1.1, a1.2, ?_⟩
  intro x1 r1 a n2 e2 p2 _ _ ha hn2 he2 hp2
  -- the second edge
  obtain ⟨a', m2, hh2, hm2, ho2, -⟩ := ceres_core.rest.flags_edge kFl (net := n1) (h := n.h)
    (line := n.line) (ysOf n).2 (by omega) (by omega) hly (es1 ▸ hf1)
  obtain rfl : a' = a := Result.ok_injective (hh2.symm.trans ha)
  have hav : a'.val = n.h.val + 1 := by
    have := ceres_core.rest.add_val ha (by scalar_tac) (by scalar_tac); simpa using this
  have es2 := (net_edge_dma_scan hm2 hn2).1
  obtain ⟨a'', f, q2, hh3, hf, hq2, hpa2, -⟩ := ceres_core.rest.scan_edge kRest i.2.1.2
    (p := { q1 with xs := r1.1 }) (h := n.h) (by omega) (by omega) hpa1
  obtain rfl : a' = a'' := Result.ok_injective (hh2.symm.trans hh3)
  rw [es2, ceres_core.rest.out_inputs_eq i.2.1.2 ho2] at he2
  obtain rfl : f = e2 := Result.ok_injective (hf.symm.trans he2)
  obtain rfl : q2 = p2 := Result.ok_injective (hq2.symm.trans hp2)
  exact off _ _ (by omega) (by omega) hpa2

/-- The store's dot of the scan on the line's own Ys, the CPU off OAM, is
the netlist's line dot: the same scan, pipeline and odd latches. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem net_of_store (kFl : ceres_core.rest.KaniScanFlags) (kRest : ceres_core.rest.KaniRestScan)
    {n : NetLine} {i : LineIn} {r hidden : Bool} {gx : Std.Array U8 40#usize}
    {s' : ceres_core.rest.NetG}
    (hF : ceres_core.rest.FlagsAt (n.side, n.h)) (hP : ceres_core.rest.PipeAt (n.pipe, n.h))
    (hly : n.line.ly < 144#u8) (hlo : -7 ≤ n.h.val) (hhi : n.h.val ≤ 161)
    (h1 : i.2.1.1.addr.val / 256 ≠ 254) (h2 : i.2.1.2.addr.val / 256 ≠ 254)
    (hrd : n.reading = false ∨ r = false)
    (hL : ceres_core.rest.lineStoreD n.line n.oamX ((((n.side, n.h), n.pipe), n.odd), gx)
      (scanInD n r hidden, freeOf i) = ok ((), s'))
    (hpa : ceres_core.rest.PipeAt (s'.1.1.2, s'.1.1.1.2)) :
    ∃ n', lineDotDL n i r = ok (false, n') ∧ ((scanSide n', pipeOf n'), oddOf n') = s'.1 ∧
      n'.h.val = n.h.val + 2 ∧ n'.line = n.line ∧ n'.oamX = n.oamX ∧ n'.oamY = n.oamY ∧
      n'.oamT = n.oamT ∧ (n'.oamA = n.oamA ∧ n'.regs = n.regs) ∧ n'.reading = false := by
  have hst : ceres_core.rest.lineStoreD n.line n.oamX ((((n.side, n.h), n.pipe), n.odd), gx)
      ((((ysOf n).1, (ysOf n).2, r, hidden)), i.2.1) = ok ((), s') := hL
  obtain ⟨o, hD⟩ := lineDotD_of_store (n := n) (i := i) (r := r) (hid := hidden) (gx := gx)
    (s := s') hst
  have hh : s'.1.1.1.2.val = n.h.val + 2 := by
    unfold ceres_core.rest.lineStoreD at hst
    iterate 15 obtain ⟨_, -, hst⟩ := bind_eq_ok hst
    obtain ⟨b, hb, hst⟩ := bind_eq_ok hst
    have e := Result.ok_injective hst
    rw [← (Prod.mk.inj e).2]
    simpa using ceres_core.mode3.i32_add_val hb
  have hne : s'.1.1.1.2.val ≠ 905 := by omega
  obtain ⟨ix, hDL⟩ := quiet_scan_dma kFl kRest hF hP hly hlo hhi h1 h2 hrd hD
  rw [endLine_of_ne hne] at hDL hD
  have ho : o = false := by
    obtain ⟨_, hev, hpe⟩ := hpa
    exact lineDotD_ends_nothing hD (pipe_at_px (by simp at hev; omega) hpe)
  subst ho
  exact ⟨_, hDL, rfl, hh, rfl, rfl, rfl, rfl, ⟨rfl, rfl⟩, rfl⟩

/-- The Ys a dot of the scan can be taken with: the line's own, or, where
the DMA runs and hides ceres's read, any two, since neither side reads the
ones given then (`lineStoreD_ys_free`, `cerGD_hidden`, `cerGD_inputs`). So a
DMA's write to a sprite's Y in the scan's window is no difference. -/
def DotYs (n : NetLine) (r hidden : Bool) (y1 y2 : U8) : Prop :=
  (r = true ∧ hidden = true) ∨ (y1 = (ysOf n).1 ∧ y2 = (ysOf n).2)

/-- What a dot of the scan beside a DMA leaves out: the DMA scan's known
difference (`KGX`) for every Ys the dot can be taken with (`DotYs`). -/
-- @difference-unshown
def KScan (n : NetLine) (t : CerG) (gx : Std.Array U8 40#usize) (i : LineIn) (r hidden : Bool) :
    Prop :=
  ∀ y1 y2, DotYs n r hidden y1 y2 →
    KGX n.line ((((scanSide n, pipeOf n), oddOf n), gx)) t
      (((y1, y2, r, hidden), freeOf i), n.oamX) ((y1, y2, r, hidden), n.oamX)

/-- The netlist's dot of the scan beside a DMA, from the DMA scan's
relation and ceres's side of the dot: related again, or, at the scan's end,
ended with the ghosts alike. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem gscan_net_dot (kStep : ceres_core.scan.KaniScanStepDma)
    (kLead : ceres_core.scan.KaniScanLeadInDma) (kTail : ceres_core.scan.KaniScanTailDma)
    (kG : ceres_core.rest.KaniGhostsWindow) (kL : ceres_core.rest.KaniGhostsLeadIn)
    (kT : ceres_core.rest.KaniGhostsTail) (kFl : ceres_core.rest.KaniScanFlags)
    (kRest : ceres_core.rest.KaniRestScan) (kX : ceres_core.rest.KaniScanKeepsXs)
    (kS : ceres_core.rest.KaniStoreEdgeDma) {n : NetLine} {gx : Std.Array U8 40#usize}
    {t t' : CerG} {i : LineIn} {r hidden : Bool}
    (hg : GRelX n.line ((((scanSide n, pipeOf n), oddOf n), gx)) t)
    (hlo : -7 ≤ n.h.val) (hhi : n.h.val ≤ 161)
    (h1 : i.2.1.1.addr.val / 256 ≠ 254) (h2 : i.2.1.2.addr.val / 256 ≠ 254)
    (hrd : n.reading = false ∨ r = false)
    (hcd : cerGD n.line n.oamX t (scanInD n r hidden) = ok ((), t'))
    (hK : ¬ KScan n t gx i r hidden) :
    ∃ n' gx', lineDotDL n i r = ok (false, n') ∧
      (GRelX n.line ((((scanSide n', pipeOf n'), oddOf n'), gx')) t' ∨
        GEnd n.line ((((scanSide n', pipeOf n'), oddOf n'), gx')) t') ∧
      n'.h.val = n.h.val + 2 ∧ n'.line = n.line ∧ n'.oamX = n.oamX ∧ n'.oamY = n.oamY ∧
      n'.oamT = n.oamT ∧ (n'.oamA = n.oamA ∧ n'.regs = n.regs) ∧ n'.reading = false := by
  have hg0 := hg
  obtain ⟨_, -, hly, hF, hP, -⟩ := hg
  obtain ⟨y1, y2, hy, hk0⟩ : ∃ y1 y2, DotYs n r hidden y1 y2 ∧
      ¬ KGX n.line ((((scanSide n, pipeOf n), oddOf n), gx)) t
        (((y1, y2, r, hidden), freeOf i), n.oamX) ((y1, y2, r, hidden), n.oamX) := by
    simpa only [KScan, Classical.not_forall, exists_prop] using hK
  rcases ceres_core.rest.scan_ghost_steps_dmaX kStep kLead kTail kG kL kT kFl kRest kX kS n.line
      _ _ hg0 (((y1, y2, r, hidden), freeOf i), n.oamX) ((y1, y2, r, hidden), n.oamX)
      ⟨rfl, rfl⟩ with
    hk | ⟨_, s', _, t'', hL, hc, -, hrel⟩
  · exact absurd hk hk0
  -- The dot with the line's own Ys is the same.
  replace hL : ceres_core.rest.lineStoreD n.line n.oamX
      ((((n.side, n.h), n.pipe), n.odd), gx) (scanInD n r hidden, freeOf i) = ok ((), s') := by
    rcases hy with ⟨rfl, -⟩ | ⟨rfl, rfl⟩
    · exact (ceres_core.rest.lineStoreD_ys_free).trans hL
    · exact hL
  replace hc : cerGD n.line n.oamX t (scanInD n r hidden) = ok ((), t'') := by
    rcases hy with ⟨-, rfl⟩ | ⟨rfl, rfl⟩
    · unfold scanInD
      rw [ceres_core.rest.cerGD_hidden (y1' := y1), ceres_core.rest.cerGD_inputs (y2' := y2)]
      exact hc
    · exact hc
  obtain rfl := (Prod.mk.inj (Result.ok_injective (hc.symm.trans hcd))).2
  have hpa : ceres_core.rest.PipeAt (s'.1.1.2, s'.1.1.1.2) := by
    rcases hrel with ⟨_, h⟩ | h
    · exact h.2.2.2.1
    · exact h.2.2.2.1
  obtain ⟨n', hDL, e, hh, hl, hx, hy, ht, ha, hr⟩ :=
    net_of_store kFl kRest hF hP hly hlo hhi h1 h2 hrd hL hpa
  refine ⟨n', s'.2, hDL, ?_, hh, hl, hx, hy, ht, ha, hr⟩
  rw [e]
  exact hrel

/-- Ceres's ghost as the scan beside a DMA carries it: before the model's
first read, the X its latches hold; from `-3` on, `ghost_at`'s. -/
def GhostD (c : CerFull) (gc : Std.Array U8 40#usize) : Prop :=
  (c.mh.val < -3 → gc = Std.Array.repeat 40#usize c.ppu.core.d.oam_latches.x) ∧
    (-3 ≤ c.mh.val → ppu.display.glue.scan.ghost_at c.ppu c.model gc = ok true)

/-- Ceres's side of the DMA scan's input from the claims' own: the model's
read of OAM's Y, and its ghost's of the X. -/
theorem cerGD_of {n : NetLine} {c c' : CerFull} {gc gc' : Std.Array U8 40#usize} {y : U8}
    {r : Bool} {d : ppu.display.glue.dma.DmaSeen} (hmh : c.mh.val = n.h.val)
    (hr : -7 ≤ n.h.val ∧ n.h.val ≤ 161) (hy : OamYs c.ppu n.oamY)
    (hyr : ceres_core.scan.reads c.mh = true →
      ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ = ok y)
    (hcer : ceres_core.scan.cerScanD n.line (c.model, c.mh) (y, y, false, d.runs) =
      ok ((), (c'.model, c'.mh)))
    (hgr : (if ceres_core.scan.reads c.mh then
      ppu.display.objects.relation.ceres_ghost_read gc c.model.read d.runs n.oamX else ok gc) =
      ok gc') :
    cerGD n.line n.oamX ((c.model, c.mh), gc) (scanInD n r d.runs) =
      ok ((), ((c'.model, c'.mh), gc')) := by
  have hcd : ceres_core.scan.cerScanD n.line (c.model, c.mh) (scanInD n r d.runs) =
      ok ((), (c'.model, c'.mh)) := by
    rw [← hcer]
    unfold ceres_core.scan.cerScanD scanInD
    by_cases hrd : ceres_core.scan.reads c.mh = true
    · have hyn : (ysOf n).1 = y := by
        rw [ysOf_read hmh hrd]
        have hk : ((c.mh.val + 3) / 4).toNat < 40 := by
          simp only [ceres_core.scan.reads, decide_eq_true_eq] at hrd
          omega
        exact (Result.ok_injective ((hyr hrd).symm.trans (hy _ hk))).symm
      simp only [hrd, ↓reduceIte, hyn]
    · simp only [hrd, Bool.false_eq_true, ↓reduceIte]
  rw [ceres_core.rest.cerGD_eq hcd]
  have e : (scanInD n r d.runs).2.2.2 = d.runs := rfl
  rw [e, hgr, bind_ok]

/-- Ceres's dot of the scan beside the DMA its PPU sees. -/
-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
-- @assumes glue-memories-through-hooks
theorem gscan_cer_dot (kHB : KaniHBlank) (kMR : KaniModelReads) (kSG : KaniScanGlue)
    (kST : ceres_core.glue.KaniScanTail) {n : NetLine} {c : CerFull}
    {gc : Std.Array U8 40#usize} {d : ppu.display.glue.dma.DmaSeen} (r : Bool)
    (hp : ScanPpu c) (hmh : c.mh.val = n.h.val) (hhi : n.h.val ≤ 161) (hodd : n.h.val % 2 = 1)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hnw : d.runs = false → memory.dma.DmaPhase.written d.phase = ok none)
    (hline : ppu.display.glue.scan.line_of c.ppu = ok n.line) (hcopy : OamCopy c.ppu n)
    (hgd : GhostD c gc) :
    ∃ c' gc', cerScanBeside c d = ok (false, c') ∧
      cerGD n.line n.oamX ((c.model, c.mh), gc) (scanInD n r d.runs) =
        ok ((), ((c'.model, c'.mh), gc')) ∧
      ScanPpu c' ∧ ppu.display.glue.scan.line_of c'.ppu = ok n.line ∧ OamKept c.ppu c'.ppu ∧
      GhostD c' gc' := by
  have hL : lineOr c.ppu = n.line := lineOr_eq hline
  have hox : OamXs c.ppu n.oamX := hcopy.1.1
  -- The model's next dot from ceres's DMA scan's step.
  have next : ∀ {c' : CerFull} {y : U8}, ceres_core.scan.cerScanD (lineOr c.ppu) (c.model, c.mh)
      (y, y, false, d.runs) = ok ((), (c'.model, c'.mh)) → c'.mh.val = c.mh.val + 2 := by
    intro c' y h
    unfold ceres_core.scan.cerScanD at h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨h2, hh2, h⟩ := bind_eq_ok h
    have e := (Prod.mk.inj (Prod.mk.inj (Result.ok_injective h)).2).2
    rw [← e]
    simpa using ceres_core.mode3.i32_add_val hh2
  -- The line's first two dots: HBlank's glue.
  have lead : (c.mh.val = -7 ∨ c.mh.val = -5) → hblank_at c.ppu = ok true →
      c.model = modelStart c.ppu →
      (c.mh.val = -7 → ceres_core.glue.lineClock c.ppu = 904) →
      (c.mh.val = -5 → ceres_core.glue.lineClock c.ppu = 906) →
      ∃ c' gc', cerScanBeside c d = ok (false, c') ∧
        cerGD n.line n.oamX ((c.model, c.mh), gc) (scanInD n r d.runs) =
          ok ((), ((c'.model, c'.mh), gc')) ∧
        ScanPpu c' ∧ ppu.display.glue.scan.line_of c'.ppu = ok n.line ∧ OamKept c.ppu c'.ppu ∧
        GhostD c' gc' := by
    intro hh hb hmd k7 k5
    obtain ⟨q, ints', -, -, -, hdot, hcase, htk, hlat, hkept, L, L', e, e', hl, hl', he, -,
      htall, hlv⟩ := cer_scan_lead_dma kHB d hh hb
    have hf := hblank_facts hb
    have he0 : e = false := by
      cases e
      · rfl
      · have := hf.2.2.2.1 he
        rcases hh with h | h
        · have := k7 h; omega
        · have := k5 h; omega
    subst he0
    have hn := nextHOr_val (h := c.mh) (by omega) (by omega)
    have hcer : ceres_core.scan.cerScanD n.line (c.model, c.mh) (0#u8, 0#u8, false, d.runs) =
        ok ((), (c.model, nextHOr c.mh)) := by
      have hr : ceres_core.scan.reads c.mh = false := by
        simp only [ceres_core.scan.reads, decide_eq_false_iff_not]; omega
      rw [ceres_core.scan.cerScanD_eq n.line c.model c.mh (nextHOr c.mh) _ hn
        ⟨by omega, by omega⟩]
      simp [hr]
    have hr : ceres_core.scan.reads c.mh = false := by
      simp only [ceres_core.scan.reads, decide_eq_false_iff_not]; omega
    have hgx : gc = Std.Array.repeat 40#usize c.ppu.core.d.oam_latches.x := hgd.1 (by omega)
    refine ⟨_, gc, hdot, ?_, ?_, ?_, hkept, ?_, ?_⟩
    · refine cerGD_of (y := 0#u8) (c' := ⟨_, _, _, c.model, nextHOr c.mh, c.vram, 0⟩) hmh
        ⟨by omega, hhi⟩ hcopy.1.2 (fun h => ?_) hcer (by rw [hr]; rfl)
      rw [hr] at h; cases h
    · rcases hh with h7 | h5
      · have hst : c.ppu.pace.state ≠ .OamScanObject := fun x => by
          have := hf.2.2.1.2 x; have := k7 h7; omega
        rcases hcase with ⟨x, -⟩ | ⟨-, hb'⟩
        · exact absurd x hst
        refine Or.inr (Or.inl ⟨by simp only; omega, hb', ?_, ?_⟩)
        · have := k7 h7
          have := htk (by omega) (by omega)
          simp only; omega
        · simp only; rw [hmd, modelStart_latch hlat.1]
      · have hst : c.ppu.pace.state = .OamScanObject := hf.2.2.1.1 (k5 h5)
        rcases hcase with ⟨-, hsa⟩ | ⟨x, -⟩
        · have e3 : nextHOr c.mh = (-3)#i32 := IScalar.eq_of_val_eq (by rw [hn, h5]; rfl)
          refine Or.inr (Or.inr (Or.inl ⟨by simp only; omega, by simp only; omega, ?_⟩))
          simp only
          rw [e3, hmd, ← modelStart_latch hlat.1]
          exact hsa
        · exact absurd hst x
    · rw [hl', ← hL, lineOr_eq hl, line_eq_of htall (by simpa using hlv)]
    · intro _
      simp only
      rw [hlat.2]
      exact hgx
    · intro h3
      simp only at h3 ⊢
      have h5 : c.mh.val = -5 := by omega
      have hst : c.ppu.pace.state = .OamScanObject := hf.2.2.1.1 (k5 h5)
      rcases hcase with ⟨-, hsa⟩ | ⟨x, -⟩
      swap
      · exact absurd hst x
      have h := kMR.2 (putDma q (seenDma c.ppu))
      unfold ppu.display.glue.scan.ghost_starts at h
      rw [model_start_eq] at h
      simp only [hsa, bind_ok, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref] at h
      obtain ⟨b, hb', h⟩ := bind_eq_ok h
      simp only [Bool.not_true, Bool.false_or, Result.ok.injEq] at h
      subst h
      rw [hmd, ← modelStart_latch hlat.1, hgx, ← hlat.2]
      exact hb'
  rcases hp with ⟨h7, hb, htm, hmd⟩ | ⟨h5, hb, htm, hmd⟩ | ⟨hlo, hmid, hsa⟩ | ⟨hlo, htl, htf⟩ |
    ⟨h163, -⟩
  · exact lead (Or.inl h7) hb hmd (fun _ => htm) (fun x => by omega)
  · exact lead (Or.inr h5) hb hmd (fun x => by omega) (fun _ => htm)
  · -- The scan's reads.
    obtain ⟨c', y, gc', hdot, hy, hcer, hgr, hgh, hsa', hl, hkept⟩ :=
      cer_scan_mid_dma kMR kSG ⟨hlo, hmid⟩ hsa hdmg hio hnw hox (hgd.2 hlo)
    have hn := next hcer
    rw [hL] at hcer
    refine ⟨c', gc', hdot, cerGD_of hmh ⟨by omega, hhi⟩ hcopy.1.2 hy hcer hgr, ?_,
      hl.trans hline, hkept, fun x => by omega, fun _ => hgh⟩
    by_cases h149 : c.mh.val ≤ 149
    · exact Or.inr (Or.inr (Or.inl ⟨by omega, by omega, hsa'⟩))
    · exact Or.inr (Or.inr (Or.inr (Or.inl ⟨by omega, by omega,
        tail_from_153 (by omega) hsa'⟩)))
  · -- The scan's tail.
    obtain ⟨c', y, gc', hdot, hy, hcer, hgr, hgh, hcase, hl, hkept⟩ :=
      cer_scan_tail_dma kMR kST ⟨hlo, htl⟩ htf hdmg hio hnw hox (hgd.2 (by omega))
    have hn := next hcer
    rw [hL] at hcer
    refine ⟨c', gc', hdot, cerGD_of hmh ⟨by omega, hhi⟩ hcopy.1.2 hy hcer hgr, ?_,
      hl.trans hline, hkept, fun x => by omega, fun _ => hgh⟩
    rcases hcase with ⟨h161e, hm3⟩ | ⟨h161, hta⟩
    · have h161 : c.mh.val = 161 := by rw [h161e]; rfl
      obtain ⟨l, hl3, -⟩ := mode3_start_inv (vram := c.vram) hm3
      have hshape := cerScanBeside_shape hdot
      exact Or.inr (Or.inr (Or.inr (Or.inr ⟨by omega, hm3,
        by rw [hshape.1, loopOr_eq hl3]; exact hl3, hshape.2⟩)))
    · have hne : c.mh.val ≠ 161 := fun e => h161 (IScalar.eq_of_val_eq (by rw [e]; rfl))
      exact Or.inr (Or.inr (Or.inr (Or.inl ⟨by omega, by omega,
        tail_from_at (by omega) (by omega) hta⟩)))
  · omega

/-- A dot of the scan beside a DMA, from `-7` to `161`: the netlist's line
dot, the DMA's run in it, and ceres's dot with the DMA its PPU sees keep the
DMA scan's relation on some copy of OAM's X (`GRelX`; past the scan's last edge `GEnd`), ceres's PPU
and ghost and OAM's copy, but where the dot's input does not fit that
relation (`KScan`). The CPU is off OAM's page at both edges, and no read of its
waits from the dot before where the DMA runs. -/
-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
-- @assumes glue-memories-through-hooks
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem gscan_dot (kStep : ceres_core.scan.KaniScanStepDma)
    (kLead : ceres_core.scan.KaniScanLeadInDma) (kTail : ceres_core.scan.KaniScanTailDma)
    (kG : ceres_core.rest.KaniGhostsWindow) (kL : ceres_core.rest.KaniGhostsLeadIn)
    (kT : ceres_core.rest.KaniGhostsTail) (kc : LineKani) (kS : ceres_core.rest.KaniStoreEdgeDma)
    {n : NetLine} {c : CerFull} {gx gc : Std.Array U8 40#usize} {i : LineIn}
    {d : ppu.display.glue.dma.DmaSeen} {r : Bool}
    (hg : GRelX n.line ((((scanSide n, pipeOf n), oddOf n), gx)) ((c.model, c.mh), gc))
    (hp : ScanPpu c) (hmh : c.mh.val = n.h.val) (hlo : -7 ≤ n.h.val) (hhi : n.h.val ≤ 161)
    (hodd : n.h.val % 2 = 1) (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hnw : d.runs = false → memory.dma.DmaPhase.written d.phase = ok none)
    (hline : ppu.display.glue.scan.line_of c.ppu = ok n.line) (hcopy : OamCopy c.ppu n)
    (hgd : GhostD c gc) (h1 : i.2.1.1.addr.val / 256 ≠ 254) (h2 : i.2.1.2.addr.val / 256 ≠ 254)
    (hrd : n.reading = false ∨ r = false) (hK : ¬ KScan n ((c.model, c.mh), gc) gx i r d.runs) :
    ∃ n' c' gx' gc', lineDotDL n i r = ok (false, n') ∧ cerScanBeside c d = ok (false, c') ∧
      (GRelX n.line ((((scanSide n', pipeOf n'), oddOf n'), gx')) ((c'.model, c'.mh), gc') ∨
        GEnd n.line ((((scanSide n', pipeOf n'), oddOf n'), gx')) ((c'.model, c'.mh), gc')) ∧
      n'.h.val = n.h.val + 2 ∧ n'.line = n.line ∧ n'.reading = false ∧ ScanPpu c' ∧
      ppu.display.glue.scan.line_of c'.ppu = ok n.line ∧ OamCopy c'.ppu n' ∧ GhostD c' gc' := by
  obtain ⟨c', gc', hdot, hcd, hp', hl', hkept, hgd'⟩ :=
    gscan_cer_dot kc.hblank kc.modelReads kc.scanGlue kc.glueScanTail r hp hmh hhi hodd hdmg hio
        hnw hline hcopy hgd
  obtain ⟨n', gx', hDL, hrel, hh, hl, hx, hy, ht, ha, hr⟩ :=
    gscan_net_dot kStep kLead kTail kG kL kT kc.scanFlags kc.restScan kc.scanKeepsXs kS hg hlo hhi
        h1 h2 hrd hcd hK
  exact ⟨n', c', gx', gc', hDL, hdot, hrel, hh, hl, hr, hp', hl',
    (hcopy.kept hkept).of_eq hx hy ht ha, hgd'⟩

/-- The store's check beside a DMA leaves the scan's side as it was. -/
theorem store_at_dma_loop_net {net : NetSide} {xs gx : _} {h : I32} {ok1 i net1 b}
    (hl : ppu.display.objects.relation.store_at_dma_loop net xs gx h ok1 i = ok (net1, b)) :
    net1 = net := by
  have step : ppu.display.objects.relation.store_at_dma_loop net xs gx h ok1 i =
      Std.bind (ppu.display.objects.relation.store_at_dma_loop.body net xs gx h ok1 i) fun r =>
        match r with
        | .cont (b, s) => ppu.display.objects.relation.store_at_dma_loop net xs gx h b s
        | .done y => ok y := by
    unfold ppu.display.objects.relation.store_at_dma_loop
    rw [loop]
    congr 1
    funext r
    rcases r with ⟨b, s⟩ | y <;> rfl
  rw [step] at hl
  obtain ⟨r, hr, hl⟩ := bind_eq_ok hl
  unfold ppu.display.objects.relation.store_at_dma_loop.body at hr
  split at hr
  · obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨i2, hi2, hr⟩ := bind_eq_ok hr
    obtain rfl := Result.ok_injective hr
    have hv : i2.val = i.val + 1 := by
      obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
        (UScalar.add_spec (x := i) (y := 1#usize) (by scalar_tac))
      rw [hi2] at hz
      obtain rfl := Result.ok_injective hz
      simpa using hzv
    exact store_at_dma_loop_net (i := i2) hl
  · obtain rfl := Result.ok_injective hr
    simp only [Result.ok.injEq, Prod.mk.injEq] at hl
    exact hl.1.symm
termination_by 10 - i.val
decreasing_by scalar_tac

/-- A passed check of the store beside a DMA past the scan: the netlist's
record of the last sprite scanned is the last. -/
theorem store_at_dma_scanned {net : NetSide} {odd : ceres_netlist.oam.NetOamLatches}
    {xs : Std.Array U8 10#usize} {gx : Std.Array U8 40#usize} {hp : I32} {r : Bool}
    (h : ppu.display.objects.relation.store_at_dma net odd xs gx hp r = ok true)
    (h154 : 154 ≤ hp.val) : net.scanned = 39#u8 := by
  unfold ppu.display.objects.relation.store_at_dma at h
  obtain ⟨⟨net1, ok1⟩, hl, h⟩ := bind_eq_ok h
  have e := store_at_dma_loop_net hl
  obtain ⟨⟨i, first⟩, hif, h⟩ := bind_eq_ok h
  have hi : i = net1.scanned := by
    split at hif
    · obtain ⟨_, -, hif⟩ := bind_eq_ok hif
      obtain ⟨_, -, hif⟩ := bind_eq_ok hif
      obtain ⟨_, -, hif⟩ := bind_eq_ok hif
      exact (Prod.mk.inj (Result.ok_injective hif)).1.symm
    · exact (Prod.mk.inj (Result.ok_injective hif)).1.symm
  obtain ⟨sc, hsc, h⟩ := bind_eq_ok h
  have c1 : (hp >= 154#i32) = true := by simp; scalar_tac
  have hs : sc = 39#u8 := by
    simp only [c1, Bool.or_true, decide_true, ↓reduceIte, Result.ok.injEq] at hsc
    exact hsc.symm
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  rw [← e, ← hi, h.1.1.1.2, hs]

/-- At the scan's end beside a DMA, the two lines are related as mode 3's
start takes them (`RL .start`), as after a plain scan. -/
theorem gscan_end (kc : LineKani) (kTail : ceres_core.scan.KaniScanTailDma)
    {n : NetLine} {c : CerFull}
    {gx gc : Std.Array U8 40#usize}
    (hg : GEnd n.line ((((scanSide n, pipeOf n), oddOf n), gx)) ((c.model, c.mh), gc))
    (hp : ScanPpu c) (hmh : c.mh.val = n.h.val)
    (hline : ppu.display.glue.scan.line_of c.ppu = ok n.line) (hcopy : OamCopy c.ppu n)
    (hgd : GhostD c gc) (hly : n.line.ly < 144#u8) : RL .start n c := by
  obtain ⟨hend, hga, hfl, hpp, ⟨rb, hsa⟩, ⟨pb, hpb, heb⟩⟩ := hg
  have h163 : n.h.val = 163 := hend.2.1
  have hc163 : c.mh.val = 163 := by omega
  obtain ⟨hm3, hlp, hr0⟩ : ppu.display.glue.scan.mode3_start_at c.ppu c.model = ok true ∧
      ppu.display.glue.loop_of c.ppu = ok c.loop ∧ c.restarts = 0#u8 := by
    rcases hp with ⟨h, -⟩ | ⟨h, -⟩ | ⟨-, h, -⟩ | ⟨-, h, -⟩ | ⟨-, h⟩
    · omega
    · omega
    · omega
    · omega
    · exact h
  obtain ⟨l, hl0, hinv⟩ := mode3_start_inv (vram := c.vram) hm3
  rw [hlp] at hl0
  obtain rfl := Result.ok_injective hl0
  obtain ⟨hdd, hL, hfd, hcase⟩ := hinv
  obtain ⟨hcfl, hstate⟩ : c.loop.pace.cfl = 89#i32 ∧ c.ppu.pace.state = .Mode3Start := by
    rcases hcase with ⟨h1, -, h3⟩ | ⟨-, h, -⟩
    · exact ⟨h1, h3⟩
    · simp at h
  have hw := first_dot_wait hfd
  obtain ⟨hls, hlw, -⟩ := loop_of_sleep hlp
  -- The netlist's scan, ended.
  have hse : ppu.display.objects.relation.scan_ended n.side.scan = ok true := by
    obtain ⟨h', hh', hf⟩ := hfl
    dsimp only [scanSide] at hh' hf
    unfold ppu.display.objects.relation.flags_at at hf
    have c1 : (h' >= 158#i32) = true := by simp; scalar_tac
    simp only [c1, Bool.or_true, decide_true, ↓reduceIte] at hf
    exact hf
  have hsc : n.side.scanned = 39#u8 := by
    obtain ⟨h', hv, hsa⟩ := hsa
    dsimp only [scanSide] at hv hsa
    exact store_at_dma_scanned hsa (by omega)
  have hsp : ceres_core.mode3.slept c.loop = c.loop.pace :=
    ceres_core.mode3.slept_pace (by rw [show c.loop.pace.state = _ from hls.trans hstate]; simp)
  -- The two ghosts are one, each on the store it filled.
  have hgx : gc = gx := by
    refine Std.Array.ext _ _ (List.ext_getElem (by simp) fun k h1 h2 => ?_)
    have hk : k < 40 := by simpa using h1
    have e := hga k hk (by omega)
    dsimp only at e
    rw [getElem!_pos gx.val k h2, getElem!_pos gc.val k h1] at e
    exact e.symm
  subst hgx
  have hready : ceres_core.mode3.Ready n.pipe c.loop := by
    obtain ⟨h1, hv1, hpipe⟩ := hpp
    obtain ⟨h2, hv2, hsa⟩ := hsa
    dsimp only [scanSide, pipeOf] at hv1 hv2
    obtain rfl : h1 = 162#i32 := IScalar.eq_of_val_eq (by simp; omega)
    obtain rfl : h2 = 162#i32 := IScalar.eq_of_val_eq (by simp; omega)
    exact ready_of_scan kc.startLoopReady kc.startReady hm3 hlp (hgd.2 (by omega))
      (ceres_core.scan.scan_end_saves_dma kTail hend).1 (Or.inr ⟨_, hsa⟩) hpipe hpb heb
  refine ⟨⟨Or.inl (by rw [hsp]; exact hls.trans hstate), hready⟩,
    ⟨⟨hse, by simp only [fedOf]; omega, by simp only [fedOf]; omega, by simp only [fedOf]; omega⟩,
      by simp only [fedOf]; omega⟩,
    IScalar.eq_of_val_eq hmh, by rw [hstate]; rfl, hline, hly, by
      have hw' : c.loop.pace.wait.val = 1 := by rw [hlw]; simpa [toLine] using congrArg IScalar.val hw
      rw [hsp, hcfl, hw', h163]; rfl,
    fun _ => ⟨hdd, hL, hfd, Or.inl ⟨hcfl, hr0, hstate⟩⟩,
    fun h => absurd (Or.inl (by rw [hsp]; exact hls.trans hstate)) h,
    hcopy, hse, by omega, by omega, hsc⟩

/-! ### The scan beside a DMA, a dot and its write at a time -/

open ceres_core.oam_write (setOam) in
/-- A write of OAM's byte keeps the scan's checks of ceres's PPU: none reads
a byte of OAM. -/
theorem setOam_scan_at (p : ppu.Ppu) (k : Nat) (v : U8)
    (c : ppu.display.objects.relation.CeresSide) (h : I32) :
    ppu.display.glue.scan.scan_at (setOam p k v) c h = ppu.display.glue.scan.scan_at p c h :=
  ceres_core.mem_frame.mem_scan_at p _ c h

open ceres_core.oam_write (setOam) in
theorem setOam_tail_at (p : ppu.Ppu) (k : Nat) (v : U8)
    (c : ppu.display.objects.relation.CeresSide) (h : I32) :
    ppu.display.glue.scan.tail_at (setOam p k v) c h = ppu.display.glue.scan.tail_at p c h :=
  ceres_core.mem_frame.mem_tail_at p _ c h

open ceres_core.oam_write (setOam) in
/-- The DMA's write on both sides keeps the scan's ceres state. -/
theorem scanPpu_set {c : CerFull} {k : Nat} {v : U8} (h : ScanPpu c) :
    ScanPpu { c with ppu := setOam c.ppu k v } := by
  have h1 : ppu.display.glue.scan.tail_from (setOam c.ppu k v) c.model c.mh =
      ppu.display.glue.scan.tail_from c.ppu c.model c.mh := by
    simp only [ppu.display.glue.scan.tail_from, setOam_scan_at, setOam_tail_at]
  have h2 : ppu.display.glue.scan.mode3_start_at (setOam c.ppu k v) c.model =
      ppu.display.glue.scan.mode3_start_at c.ppu c.model := by
    simp only [ppu.display.glue.scan.mode3_start_at, setOam_tail_at, setOam_dot_done,
      setOam_first_dot, setOam_pace]
    rfl
  unfold ScanPpu
  dsimp only
  rw [setOam_hblank_at, (setOam_line c.ppu k v).2.1, h1, h2, setOam_scan_at, setOam_loop_of]
  exact h

open ceres_core.oam_write (setOam) in
/-- The DMA's write keeps ceres's ghost: it is of the X the reads latched. -/
theorem ghostD_set {c : CerFull} {gc : Std.Array U8 40#usize} {k : Nat} {v : U8}
    (h : GhostD c gc) : GhostD { c with ppu := setOam c.ppu k v } gc := by
  have e : ppu.display.glue.scan.ghost_at (setOam c.ppu k v) c.model gc =
      ppu.display.glue.scan.ghost_at c.ppu c.model gc := by
    simp only [ppu.display.glue.scan.ghost_at, ppu.display.glue.mode3_of,
      ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      setOam, bind_ok]
  exact ⟨h.1, fun h3 => e.trans (h.2 h3)⟩

/-- The netlist's line and ceres's in the scan beside a DMA: the DMA scan's
relation on some copy of OAM's X (`GRelX`) with ceres's ghost, ceres's PPU
at its place in the scan, and OAM alike. -/
def GScan (n : NetLine) (c : CerFull) : Prop :=
  (∃ gx gc : Std.Array U8 40#usize,
      GRelX n.line ((((scanSide n, pipeOf n), oddOf n), gx)) ((c.model, c.mh), gc) ∧ GhostD c gc) ∧
    ScanPpu c ∧ c.mh.val = n.h.val ∧ -7 ≤ n.h.val ∧ n.h.val ≤ 161 ∧ n.h.val % 2 = 1 ∧
    ppu.display.glue.scan.line_of c.ppu = ok n.line ∧ OamCopy c.ppu n

/-- The scan beside a DMA is not past its last dot. -/
theorem gRel_le {line oamX s t} (h : GRel line oamX s t) : s.1.1.1.2.val ≤ 161 := by
  obtain ⟨-, -, -, -, hr⟩ := h
  rcases hr with ⟨k, ys, rs, hk, hv, -⟩ | ⟨j, y, lo, hv, hw, -⟩ | ⟨j, y, lo, hv, hw, -⟩
  · omega
  all_goals
    rcases hw with ⟨hj, -⟩ | ⟨rfl, -⟩
    · scalar_tac
    · simp at hv; omega

open ceres_core.oam_write (setOam) in
/-- OAM's byte set on ceres, and a netlist line with the same scan side,
pipeline, odd latches and line holding the same OAM, keep `GScan`. -/
theorem gscan_set {n m : NetLine} {c : CerFull} (h : GScan n c) {k : Nat} {v : U8}
    (hs : m.side = n.side) (hh : m.h = n.h) (hp : m.pipe = n.pipe) (ho : m.odd = n.odd)
    (hl : m.line = n.line) (hcopy : OamCopy (setOam c.ppu k v) m) :
    GScan m { c with ppu := setOam c.ppu k v } := by
  obtain ⟨⟨gx, gc, hg, hgd⟩, hsp, hmh, h1, h2, h3, hline, -⟩ := h
  have e1 : scanSide m = scanSide n := by simp only [scanSide, hs, hh]
  have e2 : pipeOf m = pipeOf n := by simp only [pipeOf, hp]
  have e3 : oddOf m = oddOf n := by simp only [oddOf, ho]
  refine ⟨⟨gx, gc, by rw [e1, e2, e3, hl]; exact hg, ghostD_set hgd⟩, scanPpu_set hsp,
    by rw [hh]; exact hmh, by rw [hh]; exact h1, by rw [hh]; exact h2, by rw [hh]; exact h3,
    ?_, hcopy⟩
  rw [hl, ← hline]
  exact (setOam_line c.ppu k v).1

/-- A dot of the scan beside a DMA, in `GScan`: both sides step, into the
scan beside it a dot on, or, from its last dot, into mode 3's start
(`RL .start`). -/
theorem gscan_step (kStep : ceres_core.scan.KaniScanStepDma)
    (kLead : ceres_core.scan.KaniScanLeadInDma) (kTail : ceres_core.scan.KaniScanTailDma)
    (kG : ceres_core.rest.KaniGhostsWindow) (kL : ceres_core.rest.KaniGhostsLeadIn)
    (kT : ceres_core.rest.KaniGhostsTail) (kc : LineKani) (kS : ceres_core.rest.KaniStoreEdgeDma)
    {n : NetLine} {c : CerFull} (h : GScan n c) {i : LineIn} {d : ppu.display.glue.dma.DmaSeen}
    {r : Bool} (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hnw : d.runs = false → memory.dma.DmaPhase.written d.phase = ok none)
    (h1 : i.2.1.1.addr.val / 256 ≠ 254) (h2 : i.2.1.2.addr.val / 256 ≠ 254)
    (hrd : n.reading = false ∨ r = false)
    (hK : ∀ gx gc, GRelX n.line ((((scanSide n, pipeOf n), oddOf n), gx)) ((c.model, c.mh), gc) →
      ¬ KScan n ((c.model, c.mh), gc) gx i r d.runs) :
    ∃ n' c', lineDotDL n i r = ok (false, n') ∧ cerScanBeside c d = ok (false, c') ∧
      n'.reading = false ∧ (GScan n' c' ∨ RL .start n' c') := by
  obtain ⟨⟨gx, gc, hg, hgd⟩, hp, hmh, hlo, hhi, hodd, hline, hc⟩ := h
  obtain ⟨n', c', gx', gc', hDL, hdot, hrel, hh, hl, hr, hp', hl', hc', hgd'⟩ :=
    gscan_dot kStep kLead kTail kG kL kT kc kS hg hp hmh hlo hhi hodd
      hdmg hio hnw hline hc hgd h1 h2 hrd (hK gx gc hg)
  have hly : n.line.ly < 144#u8 := by obtain ⟨_, h⟩ := hg; exact h.2.1
  refine ⟨n', c', hDL, hdot, hr, ?_⟩
  rcases hrel with ⟨ox, hrel⟩ | hrel
  · have hmh' : c'.mh = n'.h := IScalar.eq_of_val_eq (by
      have := congrArg IScalar.val hrel.1
      simpa [scanSide] using this.symm)
    have h161 : n'.h.val ≤ 161 := by simpa [scanSide] using gRel_le hrel
    exact Or.inl ⟨⟨gx', gc', hl ▸ ⟨ox, hrel⟩, hgd'⟩, hp', by rw [hmh'], by omega, h161,
      by omega, hl ▸ hl', hc'⟩
  · have hmh' : c'.mh = n'.h := by
      have := hrel.1.1
      exact this.symm
    exact Or.inr (gscan_end kc kTail (hl ▸ hrel) hp' (by rw [hmh']) (hl ▸ hl') hc' hgd' (hl ▸ hly))

end dots

end ceres_core.sketch.dmg.line
