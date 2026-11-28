import Sketch.DmgHBlank
open Aeneas Aeneas.Std Result

/-!
# VBlank in the outline's line

`DmgHBlank.lean` discharges HBlank's phase; this file discharges VBlank's
(`vblank`), from the last visible line's mode 3 end to line 153's end. The
netlist's line runs there as in HBlank: its scan ended (on VBlank's lines,
LY 144 to 153, over the whole line, whose LY keeps the scan from
starting: Kani's `netlist_scan_ended`) and its pipeline at rest
(`pipe_hblank_dot`, which takes VBlank's inputs too). What stands for it is
how the line holds the pipeline, the scan beside it, and the rest in
VBlank (`VBlankInLine`), as `HBlankInLine` has it in HBlank:

- `hN`, `hC`: the netlist's dot is HBlank's (`lineIdle`) on the line's
  blocks taken apart (`ph`) and put back (`setH`), and the rest of the
  line's dot (`restN`, `restC`); the dot gives `out`, drawing nothing.
- `hRV`: VBlank's relation is the pipeline's (`HRest`: at rest, or just
  stopped on line 143) and the scan's (`VIdle`: ended, at an odd edge, on
  line 143 from mode 3's end, on VBlank's lines from the line's start)
  with the rest of the line's (`G`).
- `hStay`, `hEnd`: after a dot short of the line's end, the rest of the
  line is still in VBlank (`G`); after its last, the next line is in one
  of the line's phases (VBlank's next line, or line 0's scan).

VBlank has no known difference: a dot always goes through.
-/

namespace ceres_core.sketch.dmg
open ceres_core.bisim ceres_core.scan ceres_core.rest
open ceres_core.ppu.display.background.relation.rest
open ceres_netlist.render_edge ceres_netlist.oam_scan

/-- The scan in VBlank's phase: ended, at an odd edge up to `903`; on line
143 from mode 3's end (`163`), on VBlank's lines (144 to 153) from the
line's start. -/
def VIdle (s : ppu.display.objects.relation.Line × (NetScan × I32)) : Prop :=
  ppu.display.objects.relation.scan_ended s.2.1 = ok true ∧ s.2.2.val % 2 = 1 ∧
    s.2.2.val ≤ 903 ∧
    ((s.1.ly.val = 143 ∧ 163 ≤ s.2.2.val) ∨
      (144 ≤ s.1.ly.val ∧ s.1.ly.val ≤ 153 ∧ -7 ≤ s.2.2.val))

/-- Where VBlank's phase has it, the scan stays ended. -/
theorem VIdle.ended_at {s : ppu.display.objects.relation.Line × (NetScan × I32)} (h : VIdle s) :
    EndedAt s.1 s.2.2 := by
  obtain ⟨-, -, -, h | h⟩ := h
  · exact Or.inl h.2
  · exact Or.inr ⟨by omega, h.1, by omega⟩

/-- How the line holds the netlist's pipeline, and the rest, in VBlank. -/
structure VBlankInLine {Ln Lc DIn DIc DO : Type}
    (dotN : Ln → DIn → Result (DO × Ln)) (dotC : Lc → DIc → Result (DO × Lc))
    (RDI : DIn → DIc → Prop) (RL : Phase → Ln → Lc → Prop) where
  ph : Ln → ppu.display.objects.relation.Line × ((NetScan × I32) × NetPipeline)
  setH : Ln → ppu.display.objects.relation.Line × ((NetScan × I32) × NetPipeline) → Ln
  idleN : Ln → DIn → (U8 × U8) × (Free × Free)
  restN : Ln → DIn → Ln
  restC : Lc → DIc → Lc
  out : DO
  G : Ln → Lc → Prop
  hGetH : ∀ n x, x.2.1.2.val ≤ 903 → ph (setH n x) = x
  hRV : ∀ n c, RL .vblank n c ↔
    HRest (ph n).2.2 ∧ VIdle ((ph n).1, (ph n).2.1) ∧ G n c
  hN : ∀ n c i r, RL .vblank n c → lineIdle (ph n).1 (ph n).2 (idleN n i) = ok ((), r) →
    dotN n i = ok (out, setH (restN n i) ((ph n).1, r))
  hC : ∀ n c j, RL .vblank n c → dotC c j = ok (out, restC c j)
  hStay : ∀ n c i j r, RDI i j → RL .vblank n c →
    lineIdle (ph n).1 (ph n).2 (idleN n i) = ok ((), r) → r.1.2.val ≤ 903 →
    G (setH (restN n i) ((ph n).1, r)) (restC c j)
  hEnd : ∀ n c i j r, RDI i j → RL .vblank n c →
    lineIdle (ph n).1 (ph n).2 (idleN n i) = ok ((), r) → r.1.2.val = 905 →
    ppu.display.objects.relation.scan_ended r.1.1 = ok true → hblank_rest r.2 = ok true →
    ∃ k, RL k (setH (restN n i) ((ph n).1, r)) (restC c j)

section

variable {Ln Lc DIn DIc DO : Type}
variable {dotN : Ln → DIn → Result (DO × Ln)} {dotC : Lc → DIc → Result (DO × Lc)}
variable {RDI : DIn → DIc → Prop} {KDot : Ln → Lc → DIn → DIc → Prop}
variable {RL : Phase → Ln → Lc → Prop}

/-- VBlank's phase of the line: a dot leaves the pipeline at rest, the line
in VBlank or, at its end, in the next line's phase. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem vblank_phase (kE : KaniScanEnded) (kEnd : KaniRestEnd) (kH : KaniRestHBlank)
    (m : VBlankInLine dotN dotC RDI RL) :
    StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL .vblank)
      (fun n c => ∃ k', RL k' n c) := by
  intro n c hr i j hij
  obtain ⟨hp, hv, -⟩ := (m.hRV n c).1 hr
  have hat := hv.ended_at
  obtain ⟨he, hodd, hhi, hly⟩ := hv
  simp only at he hodd hhi hly hat
  obtain ⟨r, hl, hrv, hre, hrr⟩ := line_idle_dot kE kEnd kH (m.idleN n i) he hodd hat hhi hp
  refine Or.inr ⟨m.out, m.setH (m.restN n i) ((m.ph n).1, r), m.out, m.restC c j,
    m.hN n c i r hr hl, m.hC n c j hr, rfl, ?_⟩
  by_cases hcut : (m.ph n).2.1.2.val ≤ 901
  · refine ⟨.vblank, (m.hRV _ _).2 ⟨?_, ?_, m.hStay n c i j r hij hr hl (by omega)⟩⟩
    · rw [m.hGetH _ _ (by simp only; omega)]
      exact Or.inl hrr
    · rw [m.hGetH _ _ (by simp only; omega)]
      refine ⟨hre, by simp only; omega, by simp only; omega, ?_⟩
      simp only
      rcases hly with ⟨h1, h2⟩ | ⟨h1, h2, h3⟩
      · exact Or.inl ⟨h1, by omega⟩
      · exact Or.inr ⟨h1, h2, by omega⟩
  · exact m.hEnd n c i j r hij hr hl (by omega) hre hrr

/-- The outline's `hPhase` with the scan's, mode 3's, HBlank's and VBlank's
phases discharged: the other phases' claims (`hOther`: the LCD off, line
0) and how the line holds the blocks give it all. -/
theorem phases_with_vblank (kStep : KaniScanStep) (kLead : KaniScanLeadIn)
    (kTail : KaniScanTail) (kRest : KaniRestScan) (kF : KaniScanFlags)
    (kX : KaniScanKeepsXs) (kS : KaniStoreEdge) (kE : KaniScanEnded)
    (kEnd : KaniRestEnd) (kH : KaniRestHBlank)
    (kani : ceres_core.mode3.KaniMode3Dot) (kStart : ceres_core.mode3.KaniMode3Start)
    (kR : ceres_core.mode3.KaniRuns)
    (ms : ScanInLine dotN dotC RDI KDot RL) (m : Mode3InLine dotN dotC RDI KDot RL)
    (mh : HBlankInLine dotN dotC RDI RL) (mv : VBlankInLine dotN dotC RDI RL)
    (hOther : ∀ k, k ≠ .scan → k ≠ .start → k ≠ .mode3 → k ≠ .hblank → k ≠ .vblank →
      StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL k) (fun n c => ∃ k', RL k' n c)) :
    ∀ k, StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL k)
      (fun n c => ∃ k', RL k' n c) :=
  phases_with_hblank kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR ms m mh
    fun k h1 h2 h3 h4 => by
      cases k with
      | vblank => exact vblank_phase kE kEnd kH mv
      | scan => exact absurd rfl h1
      | start => exact absurd rfl h2
      | mode3 => exact absurd rfl h3
      | hblank => exact absurd rfl h4
      | off => exact hOther _ h1 h2 h3 h4 (by intro h; cases h)
      | first => exact hOther _ h1 h2 h3 h4 (by intro h; cases h)

end

end ceres_core.sketch.dmg
