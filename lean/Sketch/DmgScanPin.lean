import Sketch.DmgScanDma
open Aeneas Aeneas.Std Result ceres_core

/-!
# A DMA starting mid-scan

The scan beside a DMA is related by `GScan` (`DmgScanDma.lean`), which keeps
what each read latched: it cannot be told from the pinned relation of a
scan without a DMA (`RL .scan`) after the fact. So a scan without a DMA
carries `GPin` beside it from the line's first dot: `GScan`, with the Ys
the line's and no run. Its dots keep it with no known difference, and a DMA
starting at any of them takes it from there (`GPin.gscan`).
-/

open ceres_core.ppu.display.objects.relation (CeresSide Line NetSide)
open ceres_core.sketch.dmg.line ceres_core.glue

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.linedot
open ceres_core.rest (GRel GPinR NetG CerG cerGD GEnd rep)
open ceres_core.ppu.display.glue.hblank (hblank_at)

/-- The netlist's line and ceres's in a scan no DMA has run in: `GScan`'s,
the Ys the line's and every run false (`GPinR`). -/
def GPin (n : NetLine) (c : CerFull) : Prop :=
  (∃ gx gc : Std.Array U8 40#usize,
      GPinR n.oamY n.line n.oamX ((((scanSide n, pipeOf n), oddOf n), gx)) ((c.model, c.mh), gc) ∧
        GhostD c gc) ∧
    ScanPpu c ∧ c.mh.val = n.h.val ∧ -7 ≤ n.h.val ∧ n.h.val ≤ 161 ∧ n.h.val % 2 = 1 ∧
    ppu.display.glue.scan.line_of c.ppu = ok n.line ∧ OamCopy c.ppu n

/-- A DMA starting here takes the two from there. -/
theorem GPin.gscan {n : NetLine} {c : CerFull} (h : GPin n c) : GScan n c := by
  obtain ⟨⟨gx, gc, hg, hgd⟩, rest⟩ := h
  exact ⟨⟨gx, gc, ⟨n.oamX, ceres_core.rest.GRelP.rel hg⟩, hgd⟩, rest⟩

/-- The scan's glue's states, before its last dots, are in its frame: no
DMA runs. -/
theorem scanPpu_frame {c : CerFull} (h : ScanPpu c) (h161 : c.mh.val ≤ 161) :
    ppu.display.glue.scan.scan_frame c.ppu = ok true := by
  have of_bind : ∀ {f : Bool → Result Bool},
      (ppu.display.glue.scan.scan_frame c.ppu >>= fun b => if b = true then f b else ok false) =
        ok true → ppu.display.glue.scan.scan_frame c.ppu = ok true := by
    intro f h
    obtain ⟨b, hb, h⟩ := bind_eq_ok h
    cases b
    · simp at h
    · exact hb
  have scan : ∀ k, ppu.display.glue.scan.scan_at c.ppu c.model k = ok true →
      ppu.display.glue.scan.scan_frame c.ppu = ok true := by
    intro k h
    unfold ppu.display.glue.scan.scan_at at h
    exact of_bind h
  have tail : ∀ k, ppu.display.glue.scan.tail_at c.ppu c.model k = ok true →
      ppu.display.glue.scan.scan_frame c.ppu = ok true := by
    intro k h
    unfold ppu.display.glue.scan.tail_at at h
    split at h
    · simp at h
    · exact of_bind h
  have hb : hblank_at c.ppu = ok true → ppu.display.glue.scan.scan_frame c.ppu = ok true := by
    intro h
    unfold hblank_at at h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    unfold ppu.display.glue.hblank.hblank_line_at at h
    exact of_bind h
  rcases h with ⟨-, h, -⟩ | ⟨-, h, -⟩ | ⟨-, -, h⟩ | ⟨-, -, h⟩ | ⟨h, -⟩
  · exact hb h
  · exact hb h
  · exact scan _ h
  · unfold ppu.display.glue.scan.tail_from at h
    split at h
    · exact scan _ h
    · split at h
      · exact tail _ h
      · simp at h
  · omega

/-- The scan's frame: no DMA runs or is under way. -/
theorem scan_frame_idle {p : ppu.Ppu} (h : ppu.display.glue.scan.scan_frame p = ok true) :
    p.core.d.bus.dma_phase = .Idle ∧ p.core.d.bus.dma_runs = false := by
  unfold ppu.display.glue.scan.scan_frame at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  obtain ⟨rfl, -⟩ := h
  unfold ppu.display.glue.scan.frame_ok at hb
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b3, hb3, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hb
  have e3 : b3 = true := by tauto
  have er : ¬ p.core.d.bus.dma_runs = true := by tauto
  subst e3
  refine ⟨?_, by simpa using er⟩
  revert hb3
  generalize p.core.d.bus.dma_phase = ph
  cases ph <;> simp

/-- From the line's first dot, OAM's latches alike. -/
theorem GPin.of_line {n : NetLine} {c : CerFull} (hr : RL .scan n c) (hh : n.h.val = -7)
    (hl : LatchedEq n c) : GPin n c := by
  have hg := gpin_of_line hr hh hl
  obtain ⟨⟨hh2, -⟩, ⟨-, -⟩, -, -, hF⟩ := hr
  obtain ⟨hline, -, ⟨hppu, -⟩, hcopy⟩ := hF
  have hmh : c.mh.val = n.h.val := (congrArg IScalar.val hh2).symm
  refine ⟨⟨_, _, hg, ?_, fun h3 => by omega⟩, hppu, hmh, by omega, by omega, by omega, hline,
    hcopy⟩
  intro _
  obtain ⟨y, x, hlt, -, he1, he2⟩ := hl
  have hx : c.ppu.core.d.oam_latches.x = x := by
    unfold ppu.display.glue.latches_of at hlt
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hlt
    exact (Prod.mk.inj (Result.ok_injective hlt)).2
  show rep (oddOf n) = Std.Array.repeat 40#usize c.ppu.core.d.oam_latches.x
  rw [hx]
  unfold rep
  exact congrArg _ he1

/-- Ceres's dot of a scan no DMA has run in is the scan's beside the DMA its
PPU holds: the dot leaves the DMA's fields as they were. -/
-- @assumes glue-memories-through-hooks
theorem cerFullDot_pin (kHB : KaniHBlank) (kSG : KaniScanGlue)
    (kST : ceres_core.glue.KaniScanTail) {c : CerFull} (j : U8) (hp : ScanPpu c)
    (h7 : -7 ≤ c.mh.val) (h161 : c.mh.val ≤ 161) (hodd : c.mh.val % 2 = 1)
    (hio : ppu.display.glue.dma.in_oam (seenDma c.ppu) = ok true) :
    cerScanBeside c (seenDma c.ppu) = cerFullDot c j := by
  have hframe := scanPpu_frame hp h161
  refine cerScanBeside_seen j (by simp only [inScan, decide_eq_true_eq]; omega) ?_ ?_
  · have h := hframe
    unfold ppu.display.glue.scan.scan_frame at h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
    simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
    have := h.2
    rw [← hpc] at this
    simpa [ppu.display.LINES, ppu.PX_HEIGHT, global_simps] using this
  intro q ints hq
  have lead : (c.mh.val = -7 ∨ c.mh.val = -5) → hblank_at c.ppu = ok true →
      seenDma q = seenDma c.ppu := by
    intro hh hb
    obtain ⟨q', ints', hd, hs, -⟩ := cer_scan_lead_dma kHB (seenDma c.ppu) hh hb
    rw [putDma_seen] at hd
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hq.symm.trans hd))
    exact hs
  have tail : ppu.display.glue.scan.tail_from c.ppu c.model c.mh = ok true →
      seenDma q = seenDma c.ppu := by
    intro ht
    obtain ⟨-, p', ints', -, -, -, hd, hs, -⟩ :=
      ceres_core.glue.tail_dot_at_dma kST ht noInts 0#u8 (Std.Array.repeat 40#usize 0#u8)
        (seenDma c.ppu) hio
    rw [putDma_seen] at hd
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hq.symm.trans hd))
    exact hs
  rcases hp with ⟨h, hb, -⟩ | ⟨h, hb, -⟩ | ⟨-, h151, hsa⟩ | ⟨-, -, htf⟩ | ⟨h, -⟩
  · exact lead (Or.inl h) hb
  · exact lead (Or.inr h) hb
  · obtain ⟨-, -, -, -, p', ints', -, -, -, -, -, hd, -, hs, -⟩ :=
      ceres_core.glue.scan_dot_at_dma kSG (ceres_core.glue.scan_next hsa h151) noInts 0#u8
        (Std.Array.repeat 40#usize 0#u8) (seenDma c.ppu) hio
    rw [putDma_seen] at hd
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hq.symm.trans hd))
    exact hs
  · exact tail htf
  · omega

/-- A dot of a scan no DMA has run in, the CPU off OAM's page: both sides
step, keeping `GPin` a dot on, or, from the scan's last dot, into mode 3's
start. No known difference. -/
-- @assumes mapping-mode3-start-dma
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem gpin_step (hS : StartMapD) (kStep : ceres_core.scan.KaniScanStepDma)
    (kLead : ceres_core.scan.KaniScanLeadInDma) (kTail : ceres_core.scan.KaniScanTailDma)
    (kG : ceres_core.rest.KaniGhostsWindow) (kL : ceres_core.rest.KaniGhostsLeadIn)
    (kT : ceres_core.rest.KaniGhostsTail) (kFl : ceres_core.rest.KaniScanFlags)
    (kRest : ceres_core.rest.KaniRestScan) (kX : ceres_core.rest.KaniScanKeepsXs)
    (kS : ceres_core.rest.KaniStoreEdgeDma) (kHB : KaniHBlank) (kMR : KaniModelReads)
    (kSG : KaniScanGlue) (kST : ceres_core.glue.KaniScanTail) {n : NetLine} {c : CerFull}
    (h : GPin n c) {i : LineIn} (j : U8)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (h1 : i.2.1.1.addr.val / 256 ≠ 254) (h2 : i.2.1.2.addr.val / 256 ≠ 254) :
    ∃ n' c', lineDotDL n i false = ok (false, n') ∧ cerFullDot c j = ok (false, c') ∧
      n'.reading = false ∧ (GPin n' c' ∨ RL .start n' c') := by
  obtain ⟨⟨gx, gc, hg, hgd⟩, hp, hmh, hlo, hhi, hodd, hline, hc⟩ := h
  obtain ⟨hidle, hruns⟩ := scan_frame_idle (scanPpu_frame hp (by omega))
  have hr : (seenDma c.ppu).runs = false := hruns
  have hio : ppu.display.glue.dma.in_oam (seenDma c.ppu) = ok true := by
    unfold ppu.display.glue.dma.in_oam
    rw [show (seenDma c.ppu).phase = .Idle from hidle]
  have hnw : (seenDma c.ppu).runs = false →
      memory.dma.DmaPhase.written (seenDma c.ppu).phase = ok none := by
    intro _
    rw [show (seenDma c.ppu).phase = .Idle from hidle]
    rfl
  obtain ⟨c', gc', hdot, hcd, hp', hl', hkept, hgd'⟩ :=
    gscan_cer_dot kHB kMR kSG kST false hp hmh hhi hodd hdmg hio hnw hline hc hgd
  rw [cerFullDot_pin kHB kSG kST j hp (by omega) (by omega) (by omega) hio] at hdot
  rw [hr] at hcd
  obtain ⟨s', t', hL, hc', hrel⟩ :=
    ceres_core.rest.scan_ghost_step_pin kStep kLead kTail kG kL kT kFl kRest kX kS hg (freeOf i)
      (y1 := (ysOf n).1) (y2 := (ysOf n).2) rfl
  obtain rfl : t' = ((c'.model, c'.mh), gc') :=
    (Prod.mk.inj (Result.ok_injective (hc'.symm.trans hcd))).2
  have hg0 := ceres_core.rest.GRelP.rel hg
  obtain ⟨-, hly, hF, hP, -⟩ := hg0
  have hpa : ceres_core.rest.PipeAt (s'.1.1.2, s'.1.1.1.2) := by
    rcases hrel with h | h
    · exact h.2.2.2.1
    · exact h.2.2.2.1
  obtain ⟨n', hDL, e, hh, hl, hx, hy, ht, ha, hrd⟩ :=
    net_of_store (n := n) (i := i) (r := false) (hidden := false) (gx := gx) kFl kRest hF hP hly
      hlo hhi h1 h2 (Or.inr rfl) hL hpa
  have hcopy' : OamCopy c'.ppu n' := (hc.kept hkept).of_eq hx hy ht ha
  refine ⟨n', c', hDL, hdot, hrd, ?_⟩
  have es : s' = ((((scanSide n', pipeOf n'), oddOf n'), s'.2)) := by rw [e]
  rcases hrel with hrel | hrel
  · have hmh' : c'.mh = n'.h := IScalar.eq_of_val_eq (by
      have h1 := congrArg IScalar.val hrel.1
      rw [es] at h1
      simpa [scanSide] using h1.symm)
    have h161 : n'.h.val ≤ 161 := by
      have := gRel_le (ceres_core.rest.GRelP.rel hrel)
      rw [es] at this
      simpa [scanSide] using this
    rw [es] at hrel
    refine Or.inl ⟨⟨s'.2, gc', ?_, hgd'⟩, hp', by rw [hmh'], by omega, h161, by omega, hl ▸ hl',
      hcopy'⟩
    rw [hl, hx, hy]
    exact hrel
  · rw [es] at hrel
    have hmh' : c'.mh = n'.h := hrel.1.1.symm
    exact Or.inr (gscan_end hS (hl ▸ hrel) hp' (by rw [hmh']) (hl ▸ hl') hcopy' hgd' (hl ▸ hly))

end ceres_core.sketch.dmg.line
