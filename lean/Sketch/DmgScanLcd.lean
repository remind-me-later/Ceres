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

/-! ### Facts of ceres's PPU in the scan -/

theorem scanPpu_lcdOn {c : CerFull} (h : ScanPpu c) (h161 : c.mh.val ≤ 161) :
    lcdOn c.ppu = true :=
  (frame_lcd_off_from (scan_frame_ok (scanPpu_frame h h161))).2

theorem scanPpu_dmg {c : CerFull} (h : ScanPpu c) (h161 : c.mh.val ≤ 161) :
    ppu.display.PpuCore.is_cgb_hardware c.ppu.core = ok false := by
  have hm := ceres_core.sketch.dmg.line.frame_model (scan_frame_ok (scanPpu_frame h h161))
  unfold ppu.display.PpuCore.is_cgb_hardware
  rw [hm]
  rfl

theorem scanPpu_line {c : CerFull} (h : ScanPpu c) (h161 : c.mh.val ≤ 161) :
    c.ppu.core.d.current_line.val < 144 := by
  have hs := scanPpu_frame h h161
  unfold ppu.display.glue.scan.scan_frame at hs
  obtain ⟨_, -, hs⟩ := bind_eq_ok hs
  obtain ⟨pc, hpc, hs⟩ := bind_eq_ok hs
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hs
  have := hs.2
  rw [← hpc] at this
  simpa [ppu.display.LINES, ppu.PX_HEIGHT, global_simps] using this

/-- Out of the first line's states, line 0's dots are not the PPU's: the
first run is none. -/
theorem first_at_neg {p : ppu.Ppu}
    (hs : p.pace.state = .HBlankHdma ∨ p.pace.state = .HBlankPalettesUnlock ∨
      p.pace.state = .LineEnd ∨ p.pace.state = .NextLine ∨
      p.pace.state = .LineOamWriteLock ∨ p.pace.state = .LineLy ∨
      p.pace.state = .OamScanStart ∨ p.pace.state = .OamScanObject ∨
      p.pace.state = .Mode3Start ∨ p.pace.state = .Mode3PalettesLock) :
    ppu.display.glue.lcd.first_at p ≠ ok true := by
  have hr : ppu.display.glue.lcd.first_run p.pace.state = ok ((-1)#i32, 0#i32) := by
    rcases hs with h | h | h | h | h | h | h | h | h | h <;>
      simp [ppu.display.glue.lcd.first_run, h]
  intro h
  unfold ppu.display.glue.lcd.first_at at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  split at h
  · simp [hr] at h
  · simp at h

theorem scanPpu_first {c : CerFull} (h : ScanPpu c) (_h161 : c.mh.val ≤ 161) :
    ppu.display.glue.lcd.first_from c.ppu ≠ ok true := by
  intro hf
  have hblank : ppu.display.glue.hblank.hblank_at c.ppu = ok true → c.ppu.pace.state = .HBlankHdma ∨
      c.ppu.pace.state = .HBlankPalettesUnlock ∨ c.ppu.pace.state = .LineEnd ∨
      c.ppu.pace.state = .NextLine ∨ c.ppu.pace.state = .LineOamWriteLock ∨
      c.ppu.pace.state = .LineLy ∨ c.ppu.pace.state = .OamScanStart ∨
      c.ppu.pace.state = .OamScanObject ∨ c.ppu.pace.state = .Mode3Start ∨
      c.ppu.pace.state = .Mode3PalettesLock := by
    intro hb
    obtain ⟨-, -, -, -, -, hst, -⟩ := hblank_facts hb
    rcases hst with h | h | h | h | h | h | h | h <;> rw [h] <;> simp
  have hs : c.ppu.pace.state = .HBlankHdma ∨ c.ppu.pace.state = .HBlankPalettesUnlock ∨
      c.ppu.pace.state = .LineEnd ∨ c.ppu.pace.state = .NextLine ∨
      c.ppu.pace.state = .LineOamWriteLock ∨ c.ppu.pace.state = .LineLy ∨
      c.ppu.pace.state = .OamScanStart ∨ c.ppu.pace.state = .OamScanObject ∨
      c.ppu.pace.state = .Mode3Start ∨ c.ppu.pace.state = .Mode3PalettesLock := by
    rcases h with ⟨-, hb, -, -⟩ | ⟨-, hb, -, -⟩ | ⟨-, -, h⟩ | ⟨-, -, h⟩ | ⟨-, h, -, -⟩
    · exact hblank hb
    · exact hblank hb
    · rcases scan_glue_state (c := c.model) (h := c.mh) (Or.inl h) with h' | h' | h' <;> simp [h']
    · rcases scan_glue_state (c := c.model) (h := c.mh) (Or.inr (Or.inl h)) with h' | h' | h' <;> simp [h']
    · rcases scan_glue_state (c := c.model) (h := c.mh) (Or.inr (Or.inr h)) with h' | h' | h' <;> simp [h']
  have hfa := first_at_neg hs
  unfold ppu.display.glue.lcd.first_from at hf
  obtain ⟨b, hb, h⟩ := bind_eq_ok hf
  cases b
  · repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    simp at h
  · exact hfa hb


/-! ### The dot at the M-cycle's input -/

/-- `DScan` with the LCD on. -/
def DScanL (n : NetLcdLine) (c : CerFull) : Prop := n.on = true ∧ DScan n.blocks c

/-- What the scan's dot beside or after a DMA leaves out: the LCD's switch,
a CPU's OAM write, the CPU on OAM at either edge, a DMA ceres's PPU sees in
a state its scan cannot take, and the known difference (`KScan`: the DMA's
run changing mid sprite window). -/
-- @assumes cpu-does-not-address-oam
def KScanDot (n : NetLcdLine) (c : CerFull) (x : DIn) (y : CerDIn) : Prop :=
  x.2.2.1 = false ∨ x.2.1 ≠ none ∨
    x.2.2.2.2.1.1.addr.val / 256 = 254 ∨ x.2.2.2.2.1.2.addr.val / 256 = 254 ∨
    match y.1 with
    | none => ∃ gx gc, ceres_core.rest.GRelX n.blocks.line
        ((((scanSide n.blocks, pipeOf n.blocks), oddOf n.blocks), gx)) ((c.model, c.mh), gc) ∧
        KScan n.blocks ((c.model, c.mh), gc) gx x.2.2.2 false false
    | some (d, w) =>
      ppu.display.glue.dma.in_oam d ≠ ok true ∨
        (d.runs = false ∧ memory.dma.DmaPhase.written d.phase ≠ ok none) ∨
        ∃ gx gc, ceres_core.rest.GRelX (netPut n w).blocks.line
          ((((scanSide (netPut n w).blocks, pipeOf (netPut n w).blocks),
            oddOf (netPut n w).blocks), gx)) (((cerPut c w).model, (cerPut c w).mh), gc) ∧
          KScan (netPut n w).blocks (((cerPut c w).model, (cerPut c w).mh), gc) gx x.2.2.2
            x.1.isSome d.runs

theorem cerPut_scan {c : CerFull} (h : ScanPpu c) (w : Option OamWr) :
    ScanPpu (cerPut c w) ∧ (cerPut c w).mh = c.mh := by
  cases w with
  | none => exact ⟨h, rfl⟩
  | some v =>
    simp only [cerPut]
    exact ⟨scanPpu_set h, trivial⟩

/-- Ceres's dot with the DMA on, in a visible line's scan. -/
theorem cerDDot_scan {c e : CerFull} {y : CerDIn} {d : ppu.display.glue.dma.DmaSeen}
    {w : Option OamWr} {r : Result (Bool × CerFull)} (hy : y.1 = some (d, w))
    (hon : lcdOn c.ppu = true) (hin : inScan c.mh = true)
    (hl : c.ppu.core.d.current_line.val < 144) (he : cerPut c w = e)
    (hc : cerScanBeside e d = r) : cerDDot c y = r := by
  subst he
  unfold cerDDot
  rw [hy]
  simp only [hon, hin, hl, decide_true, Bool.and_self, ite_true]
  exact hc

/-- A dot of the M-cycle from `DScanL`, whatever the DMA does: both sides
step, into the scan again or mode 3's start. -/
-- @assumes mapping-mode3-start-dma
-- @assumes dma-seen-is-input
theorem dscan_m_dot (hS : StartMapD) (kStep : ceres_core.scan.KaniScanStepDma)
    (kLead : ceres_core.scan.KaniScanLeadInDma) (kTail : ceres_core.scan.KaniScanTailDma)
    (kG : ceres_core.rest.KaniGhostsWindow) (kL : ceres_core.rest.KaniGhostsLeadIn)
    (kT : ceres_core.rest.KaniGhostsTail) (kFl : ceres_core.rest.KaniScanFlags)
    (kRest : ceres_core.rest.KaniRestScan) (kX : ceres_core.rest.KaniScanKeepsXs)
    (kS : ceres_core.rest.KaniStoreEdgeDma) (kHB : KaniHBlank) (kMR : KaniModelReads)
    (kSG : KaniScanGlue) (kST : ceres_core.glue.KaniScanTail)
    {n : NetLcdLine} {c : CerFull} {x : DIn} {y : CerDIn}
    (h : DScanL n c) (hi : RDID x y) (hK : ¬ KScanDot n c x y) :
    ∃ o n' c', netDDotR n x = ok (o, n') ∧ cerDDot c y = ok (o, c') ∧
      (DScanL n' c' ∨ RLcd .start n' c') := by
  obtain ⟨n, no⟩ := n
  obtain ⟨hon, hd⟩ := h
  dsimp only at hon hd
  obtain ⟨hxy, hadr, hj, hlcd, -⟩ := hi
  simp only [KScanDot, not_or] at hK
  obtain ⟨hbit, hw, h1, h2, hK⟩ := hK
  replace hbit : x.2.2.1 = true := by simpa using hbit
  replace hw : x.2.1 = none := by simpa using hw
  have hg := hd.1
  obtain ⟨-, hp, hmh, -, hhi, -, -, -⟩ := hg
  have h161 : c.mh.val ≤ 161 := by omega
  have hybit : y.2.2.1 = true := by rw [← hlcd, hbit]
  have hon' : lcdOn c.ppu = true := scanPpu_lcdOn hp h161
  have done : ∀ {l : NetLine} {e : CerFull}, DScan l e ∨ RL .start l e →
      DScanL ⟨l, true⟩ e ∨ RLcd .start ⟨l, true⟩ e :=
    fun h => h.imp (⟨rfl, ·⟩) (⟨rfl, ·⟩)
  cases hy : y.1 with
  | none =>
    have hx : x.1 = none := by
      rcases hxy with h | ⟨h, -⟩
      · rw [h, hy]; rfl
      · exact h
    rw [hy] at hK
    obtain ⟨n', c', hn, hc, hr⟩ := dscan_dot hS kStep kLead kTail kG kL kT kFl kRest kX kS kHB
      kMR kSG kST hd (i := x.2.2.2) y.2.2.2 (scanPpu_dmg hp h161) h1 h2
      (fun gx gc hg hk => hK ⟨gx, gc, hg, hk⟩)
    have hyw : y.2.1 = none := hj.symm.trans hw
    refine ⟨false, ⟨n', true⟩, c', ?_, ?_, done hr⟩
    · simp [netDDotR, hx, netWDot, hw, netLcdDot, hbit, hon, hn]
    · simp [cerDDot, hy, cerWDot, hyw, cerLcdDot, hon', hybit, scanPpu_first hp h161, hc]
  | some e =>
    obtain ⟨d, w⟩ := e
    rw [hy] at hK
    simp only [not_or, not_not, not_and] at hK
    obtain ⟨hio, hnw, hK⟩ := hK
    have hx : x.1 = some w ∨ (x.1 = none ∧ w = none) := by
      rcases hxy with h | ⟨h, d', e⟩
      · exact Or.inl (by rw [h, hy]; rfl)
      · rw [hy] at e
        exact Or.inr ⟨h, (Prod.mk.inj (Option.some.inj e)).2⟩
    have hwb : ∀ v, w = some v → 65024 ≤ v.1.val ∧ v.1.val < 65184 := by
      rintro v rfl
      rcases hx with h | ⟨-, h⟩
      · exact hadr v h
      · cases h
    obtain ⟨hpp, hp'⟩ := cerPut_scan hp w
    have h161' : (cerPut c w).mh.val ≤ 161 := by rw [hp']; exact h161
    have hdmg := scanPpu_dmg hpp h161'
    obtain ⟨n', c', hn, hc, hr⟩ := dscan_dma_dot hS kStep kLead kTail kG kL kT kFl kRest kX kS
      kHB kMR kSG kST hd no w hwb (i := x.2.2.2) (d := d) (r := x.1.isSome) hdmg hio
      hnw h1 h2 (fun gx gc hg hk => hK ⟨gx, gc, hg, hk⟩)
    have hin : inScan c.mh = true := by
      simp only [inScan, decide_eq_true_eq]
      have := hd.1
      obtain ⟨-, -, hm, hlo, -⟩ := this
      omega
    have hline0 : c.ppu.core.d.current_line.val < 144 := scanPpu_line hp h161
    refine ⟨false, ⟨n', true⟩, c', ?_, ?_, done hr⟩
    · rcases hx with hx | ⟨hx, rfl⟩
      · have hon2 : (netPut ⟨n, no⟩ w).on = true := by
          cases w with
          | none => exact hon
          | some v => simpa only [netPut, netWrite] using hon
        rw [hx] at hn
        simp only [Option.isSome_some] at hn
        simp [netDDotR, hx, netLcdDotR, hbit, hon2, hn]
      · simp only [hx, Option.isSome_none] at hn
        simp [netDDotR, hx, netWDot, hw, netLcdDot, hbit, hon, netPut] at hn ⊢
        simp [hn]
    · exact cerDDot_scan hy hon' hin hline0 rfl hc

end ceres_core.sketch.dmg.line
