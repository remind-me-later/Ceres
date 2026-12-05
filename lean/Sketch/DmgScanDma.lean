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

/-- The model's dot on the PPU as it sees the DMA `d`. -/
noncomputable def cerModelD (c : CerFull) (d : ppu.display.glue.dma.DmaSeen) :
    Result ppu.display.objects.relation.CeresSide :=
  if c.mh.val ≤ 151 then do
    let (_, p1, _) ← ppu.display.Ppu.unit_start (putDma c.ppu d) noInts
    ppu.display.glue.scan.model_dot p1 c.model c.mh
  else ppu.display.glue.scan.model_dot (putDma c.ppu d) c.model c.mh

/-- Ceres's dot in the scan beside the DMA `d`. -/
noncomputable def cerScanBeside (c : CerFull) (d : ppu.display.glue.dma.DmaSeen) :
    Result (Bool × CerFull) := do
  let m ← cerModelD c d
  let (q, _) ← ppuDot (putDma c.ppu d) noInts
  let p' := putDma q (seenDma c.ppu)
  ok (false, ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh⟩)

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
    (hsd : ∀ q ints, ppuDot c.ppu noInts = ok (q, ints) → seenDma q = seenDma c.ppu) :
    cerScanBeside c (seenDma c.ppu) = cerFullDot c j := by
  have hin : (inScan c.mh && decide (c.ppu.core.d.current_line.val < 144)) = true := by
    simp [hs, hl]
  unfold cerScanBeside cerFullDot
  rw [if_pos hin, cerModelD_seen, putDma_seen]
  congr 1
  funext m
  generalize hr : ppuDot c.ppu noInts = r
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
    (hs : ppu.display.glue.scan.scan_start_from p c h = ok true) (ints) (n : Std.U8)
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
    obtain ⟨p1, i1, hu, hseen, hm⟩ := dma_unit_frame kSG (scan_next hs h151) noInts 0#u8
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
