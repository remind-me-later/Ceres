import Sketch.DmgLatchLcd
import Sketch.DmgScanLcd

/-!
# OAM's latches along a run of the line

`latch_lcd` is one dot. Here it is beside the line's own step, so a run of
quiet dots keeps the latches' invariant (`LatchInv`, `latch_run_step`), and
its dot into a visible line's start leaves the line where a DMA may start in
the scan (`DScanL`, `latch_line_start`). The scan's dots need nothing quiet:
mode 3's start has both sides' latches alike whatever they held before.
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline)
open ceres_core.ppu.display.objects.relation (Line NetSide)
open ceres_core.ppu.display.glue (loop_of oam_byte dot_done)
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.background.relation.latches (ids_at_rest ids_held)
open ceres_core.ppu.display.objects.relation (fetch_read line_latches settle_out x_of
  first_side_at)
open ceres_core.ppu.display.background.relation.rest (first_pipe_at xs_empty)
open ceres_core.ppu.display.glue.lcd (off_at first_at first_from lcd_on_from lcd_off_from)
open ceres_core.mode3

/-- The line in one of its phases, the latches' invariant beside it, the
netlist's sprite indices OAM's. -/
def LatchInv (n : NetLcdLine) (c : CerFull) : Prop :=
  IndexOk n.blocks ∧ ∃ k, RLcd k n c ∧ LatchLcd k n c

/-- A dot that disturbs no latch: in mode 3 the CPU off OAM's page and no
DMA, in HBlank and VBlank no CPU read of OAM and no DMA, in the scan
nothing; the LCD turned off in the scan only at its first dot. -/
def LatchQuiet (n : NetLcdLine) (c : CerFull) (i : LcdIn) : Prop :=
  (RLcd .scan n c → i.1 = false → n.blocks.h.val = -7) ∧
    (i.1 = true → n.on = true → ∀ k, RLcd k n c → QuietIn k c i.2)

/-- A quiet dot keeps the line related and the latches' invariant. -/
-- @assumes scan-first-dot-latches-only
-- @assumes mapping-lcd-switch-dot
-- @assumes pipeline-rests
theorem latch_run_step (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kSt : ceres_core.rest.KaniStoreEdge)
    (kFD : ceres_core.scan.KaniFirstDot) (kHB : KaniHBlank) (kSG : KaniScanGlue)
    (kMR : KaniModelReads) (kST : ceres_core.glue.KaniScanTail) (hStart : StartMap)
    (kS : KaniStartHoldsIds) (kStart : KaniMode3Start) (kL3S : KaniMode3LatchesStart)
    (kani : KaniMode3Dot) (kL3 : KaniMode3Latches) (kRuns : KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) (kG : KaniGlue) (kD : KaniDrawn) (kLen : KaniLength)
    (kR : KaniDrawnRests) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kFL : KaniFirstLength)
    (kEdge : ceres_core.rest.KaniFirstEdge) (kFirst : KaniFirst)
    (kOn : KaniLcdOn) (kOff : KaniLcdOff)
    (kExcl : KaniFirstExcl)
    (hL : ∀ k, StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p) KLcd (RLcd k)
      (fun n c => ∃ k', RLcd k' n c ∧ (k = .first → k' ≠ .scan) ∧
        (k' = .first → k = .off ∨ k = .first) ∧ (k = .off → k' = .off ∨ k' = .first))) :
    StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p)
      (fun n c i j => KLcd n c i j ∨ ¬ LatchQuiet n c i) LatchInv LatchInv := by
  rintro n c ⟨hix, k, hr, hl⟩ i j hij
  by_cases hK : KLcd n c i j ∨ ¬ LatchQuiet n c i
  · exact Or.inl hK
  rw [not_or, not_not] at hK
  obtain ⟨hk, hs, hq⟩ := hK
  rcases hL k n c hr i j hij with h | ⟨o, n', p, c', hn, hc, ho, k', hr', -, hff, hoo⟩
  · exact absurd h hk
  subst ho
  have hres := latch_lcd
      kStep kLead kTail kRest kF kX kSt kFD kHB kSG kMR kST hStart kS kStart kL3S kani kL3
      kRuns kE kG kD kLen kR kEnd kH kV kFL kEdge kFirst kOn kOff kExcl
      hr hl hix hij (fun h => hk (Or.inl h)) (fun e => hs (e ▸ hr)) (fun hi hon => hq hi hon k hr)
      (fun _ hi hon hT => hk (Or.inr ⟨hi, hon, hT⟩)) hn hc hr' hoo hff
  exact Or.inr ⟨o, n', o, c', hn, hc, rfl, hres.2, k', hr', hres.1⟩

/-- A quiet dot of HBlank into a visible line's start, the CPU off OAM's
page at its second edge: the line is in `DScanL`. -/
-- @assumes pipeline-rests
-- @assumes scan-outputs
theorem latch_line_start (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kHB : KaniHBlank) (kV : KaniVBlank) (kExcl : KaniFirstExcl)
    {n n' : NetLcdLine} {c c' : CerFull} {i : LcdIn} {j : CerLcdIn} {o p : Bool}
    (h : LatchInv n c) (hij : RDILcd i j) (hon : n.on = true) (hi : i.1 = true)
    (h903 : n.blocks.h.val = 903) (hq : LatchQuiet n c i)
    (hoff : OffOam i.2.2.1.2.addr)
    (hn : netLcdDot n i = ok (o, n')) (hc : cerLcdDot c j = ok (p, c'))
    (hr' : RLcd .scan n' c') (h7 : n'.blocks.h.val = -7) : DScanL n' c' := by
  obtain ⟨-, k, hr, hl⟩ := h
  have hk : k = .hblank ∨ k = .vblank := by
    cases k with
    | hblank => exact Or.inl rfl
    | vblank => exact Or.inr rfl
    | off => exact absurd hr.1 (by simp [hon])
    | first => have := hr.2.1.2.1; omega
    | scan => have := (rl_scan_h hr.2).2.1; omega
    | start => have := (rl_m3_phase (Or.inl rfl) hr.2).2.2; omega
    | mode3 => have := (rl_m3_phase (Or.inr rfl) hr.2).2.2; omega
  have hrl : RL k n.blocks c := by rcases hk with rfl | rfl <;> exact hr.2
  have hl' : LatchedH n.blocks c := by rcases hk with rfl | rfl <;> exact hl
  have hnq : NoRead c i.2 := by
    have := hq.2 hi hon k hr
    rcases hk with rfl | rfl <;> exact this
  have hj : j.1 = true := hij.1 ▸ hi
  have hcf : cerFullDot c j.2 = ok (p, c') := by
    rw [← hc]
    simp [cerLcdDot, rl_lcd_on hrl, hj, rl_not_first kExcl hrl]
  simp only [netLcdDot, hi, hon, Bool.and_self, ↓reduceIte] at hn
  obtain ⟨⟨o', l⟩, hdl, hn⟩ := bind_eq_ok hn
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  obtain ⟨hl2, hrd⟩ := latch_rest_level kE kEnd kH kHB kV hk hrl hl' hdl hcf hnq hoff
  exact ⟨rfl, DScan.of_line hr'.2 h7 hl2 hrd⟩

end ceres_core.sketch.dmg.line
