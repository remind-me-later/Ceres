import Sketch.DmgScanPin
import Sketch.DmgDma
import Sketch.DmgLatchDma
open Aeneas Aeneas.Std Result ceres_core

/-!
# A scan's dots with any OAM DMA

`gscan_step` is one dot in the scan beside a DMA, `gpin_step` one with none
so far. A DMA may start and stop anywhere in the scan, so here are the dots
as the whole scan's run takes them, from `DScan` (`GScan`, and no read of
the CPU's waiting): one with the DMA on, writing its byte or not, and one
with it off again.
-/

open ceres_core.ppu.display.objects.relation (CeresSide Line NetSide)
open ceres_core.sketch.dmg.line ceres_core.glue

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.linedot

/-- The netlist's line and ceres's in a scan, OAM's latches no longer
compared: `GScan`, and no read of the CPU's waiting. -/
def DScan (n : NetLine) (c : CerFull) : Prop :=
  GScan n c ∧ n.reading = false

/-- The DMA's write, taken at a dot's start, keeps `DScan`. -/
theorem dscan_write {n : NetLine} {c : CerFull} (h : DScan n c) (on : Bool)
    (w : Option OamWr) (hw : ∀ v, w = some v → 65024 ≤ v.1.val ∧ v.1.val < 65184) :
    DScan (netPut ⟨n, on⟩ w).blocks (cerPut c w) := by
  cases w with
  | none => exact h
  | some v =>
    obtain ⟨hg, hrd⟩ := h
    obtain ⟨hlo, hhi⟩ := hw v rfl
    have hf := netWriteB_fields n v
    simp only [netPut, netWrite_blocks, cerPut]
    refine ⟨gscan_set hg hf.1 hf.2.1 hf.2.2.1 hf.2.2.2.1 hf.2.2.2.2 ?_, ?_⟩
    · obtain ⟨-, -, -, -, -, -, -, hc⟩ := hg
      exact oamCopy_write hc hlo hhi
    · rw [← hrd]
      unfold netWriteB
      split_ifs <;> rfl

/-- A line starting its scan with the latches alike, and no read of the
CPU's waiting, is in `DScan`: a DMA may start at any of its dots. -/
theorem DScan.of_line {n : NetLine} {c : CerFull} (hr : RL .scan n c) (hh : n.h.val = -7)
    (hl : LatchedEq n c) (hrd : n.reading = false) : DScan n c :=
  ⟨(GPin.of_line hr hh hl).gscan, hrd⟩

/-- A dot of the scan with the DMA on: its write at the dot's start, then
the dot, the netlist's with the run `r` (`netDDotR`'s true), ceres's the
scan's beside the DMA its PPU sees (`cerDDot`'s). -/
-- @assumes mapping-mode3-start-dma
-- @assumes dma-seen-is-input
theorem dscan_dma_dot (hS : StartMapD) (kStep : ceres_core.scan.KaniScanStepDma)
    (kLead : ceres_core.scan.KaniScanLeadInDma) (kTail : ceres_core.scan.KaniScanTailDma)
    (kG : ceres_core.rest.KaniGhostsWindow) (kL : ceres_core.rest.KaniGhostsLeadIn)
    (kT : ceres_core.rest.KaniGhostsTail) (kFl : ceres_core.rest.KaniScanFlags)
    (kRest : ceres_core.rest.KaniRestScan) (kX : ceres_core.rest.KaniScanKeepsXs)
    (kS : ceres_core.rest.KaniStoreEdgeDma) (kHB : KaniHBlank) (kMR : KaniModelReads)
    (kSG : KaniScanGlue) (kST : ceres_core.glue.KaniScanTail) {n : NetLine} {c : CerFull}
    (h : DScan n c) (on : Bool) (w : Option OamWr)
    (hw : ∀ v, w = some v → 65024 ≤ v.1.val ∧ v.1.val < 65184)
    {i : LineIn} {d : ppu.display.glue.dma.DmaSeen} {r : Bool}
    (hdmg : ppu.display.PpuCore.is_cgb_hardware (cerPut c w).ppu.core = ok false)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hnw : d.runs = false → memory.dma.DmaPhase.written d.phase = ok none)
    (h1 : i.2.1.1.addr.val / 256 ≠ 254) (h2 : i.2.1.2.addr.val / 256 ≠ 254)
    (hK : ∀ gx gc, ceres_core.rest.GRelX (netPut ⟨n, on⟩ w).blocks.line
        ((((scanSide (netPut ⟨n, on⟩ w).blocks, pipeOf (netPut ⟨n, on⟩ w).blocks),
          oddOf (netPut ⟨n, on⟩ w).blocks), gx)) (((cerPut c w).model, (cerPut c w).mh), gc) →
      ¬ KScan (netPut ⟨n, on⟩ w).blocks (((cerPut c w).model, (cerPut c w).mh), gc) gx i r
        d.runs) :
    ∃ n' c', lineDotDL (netPut ⟨n, on⟩ w).blocks i r = ok (false, n') ∧
      cerScanBeside (cerPut c w) d = ok (false, c') ∧ (DScan n' c' ∨ RL .start n' c') := by
  obtain ⟨hg, hrd⟩ := dscan_write h on w hw
  obtain ⟨n', c', hn, hc, hrd', hr⟩ := gscan_step hS kStep kLead kTail kG kL kT kFl kRest kX kS
    kHB kMR kSG kST hg hdmg hio hnw h1 h2 (Or.inl hrd) hK
  exact ⟨n', c', hn, hc, hr.imp (⟨·, hrd'⟩) id⟩

/-- A dot of the scan with the DMA off, after it or before: ceres's own
dot (`cerFullDot`). -/
-- @assumes mapping-mode3-start-dma
theorem dscan_dot (hS : StartMapD) (kStep : ceres_core.scan.KaniScanStepDma)
    (kLead : ceres_core.scan.KaniScanLeadInDma) (kTail : ceres_core.scan.KaniScanTailDma)
    (kG : ceres_core.rest.KaniGhostsWindow) (kL : ceres_core.rest.KaniGhostsLeadIn)
    (kT : ceres_core.rest.KaniGhostsTail) (kFl : ceres_core.rest.KaniScanFlags)
    (kRest : ceres_core.rest.KaniRestScan) (kX : ceres_core.rest.KaniScanKeepsXs)
    (kS : ceres_core.rest.KaniStoreEdgeDma) (kHB : KaniHBlank) (kMR : KaniModelReads)
    (kSG : KaniScanGlue) (kST : ceres_core.glue.KaniScanTail) {n : NetLine} {c : CerFull}
    (h : DScan n c) {i : LineIn} (j : U8)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false)
    (h1 : i.2.1.1.addr.val / 256 ≠ 254) (h2 : i.2.1.2.addr.val / 256 ≠ 254)
    (hK : ∀ gx gc, ceres_core.rest.GRelX n.line ((((scanSide n, pipeOf n), oddOf n), gx)) ((c.model, c.mh), gc) →
      ¬ KScan n ((c.model, c.mh), gc) gx i false false) :
    ∃ n' c', lineDotDL n i false = ok (false, n') ∧ cerFullDot c j = ok (false, c') ∧
      (DScan n' c' ∨ RL .start n' c') := by
  obtain ⟨hg, hrd⟩ := h
  have hg' := hg
  obtain ⟨-, hp, hmh, hlo, hhi, hodd, -, -⟩ := hg'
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
  obtain ⟨n', c', hn, hc, hrd', hrel⟩ := gscan_step hS kStep kLead kTail kG kL kT kFl kRest kX
    kS kHB kMR kSG kST hg (d := seenDma c.ppu) (r := false) hdmg hio hnw h1 h2 (Or.inl hrd)
    (fun gx gc hx => by rw [hr]; exact hK gx gc hx)
  rw [cerFullDot_pin kHB kSG kST j hp (by omega) (by omega) (by omega) hio] at hc
  exact ⟨n', c', hn, hc, hrel.imp (⟨·, hrd'⟩) id⟩

end ceres_core.sketch.dmg.line
