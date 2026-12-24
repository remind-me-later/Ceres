import Sketch.DmgVBlank
import Ceres.Bisim.LineDot
open Aeneas Aeneas.Std Result

/-!
# The netlist's line in the outline's phases

`DmgScan.lean`, `DmgMode3.lean` and `DmgHBlank.lean` leave how the line
holds each phase's blocks open (`ScanInLine`, `Mode3InLine`,
`HBlankInLine`). This file gives the netlist's side of it, on its line
(`Ceres/Bisim/LineDot.lean`'s `NetLine`, its dot `lineDot`, input
`LineIn`, output whether mode 3 ended):

- the views each phase takes the line apart with and puts it back
  together by (`scanSide`, `setScanSide`, `pipeOf`, `setPipe`, `oddOf`,
  `setOdd` for the scan; `fedOf`, `setFed` for mode 3; `idleOf`,
  `setIdle` for HBlank, which past the line's end puts back the next
  line, `endLine`), and what each phase takes of the dot's input
  (`scanYs`, `freeOf`, `fedIn`, `idleIn`): all of the line, the get-put
  laws by definition (HBlank's short of the line's end, `idleOf_setIdle`);
- the rest of the line after its dot (`lineRest`: the state the line's
  dot leaves, which mode 3's and HBlank's dots, the pipeline fed by the
  ended scan, leave as they find it but for OAM's latches, the store's
  index and its X);
- each phase's dot as the line's (`scan_dot_line`, `mode3_start_line`,
  `mode3_dot_line`, `hblank_dot_line`), from what the phase's relation
  holds: the line's dot is the phase's, and ends mode 3 only where mode
  3's stop rises with ceres's line drawn.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline)
open ceres_netlist.oam_scan (NetScan)
open ppu.display.objects.relation (Line NetSide)

/-! ### The views -/

/-- The scan's side of the line: the scan's block and the half dot. -/
def scanSide (n : NetLine) : NetSide × I32 := (n.side, n.h)

/-- The line with the scan's side put back. -/
def setScanSide (n : NetLine) (s : NetSide × I32) : NetLine := { n with side := s.1, h := s.2 }

/-- The pixel pipeline, and the line with it put back. -/
def pipeOf (n : NetLine) : NetPipeline := n.pipe

def setPipe (n : NetLine) (p : NetPipeline) : NetLine := { n with pipe := p }

/-- OAM's odd latches (the store's X), and the line with them put back. -/
def oddOf (n : NetLine) : ceres_netlist.oam.NetOamLatches := n.odd

def setOdd (n : NetLine) (o : ceres_netlist.oam.NetOamLatches) : NetLine := { n with odd := o }

/-- Mode 3's blocks: the pipeline, the line, the scan and the half dot. -/
def fedOf (n : NetLine) : NetPipeline × (Line × (NetScan × I32)) :=
  (n.pipe, (n.line, (n.side.scan, n.h)))

def setFed (n : NetLine) (s : NetPipeline × (Line × (NetScan × I32))) : NetLine :=
  { n with pipe := s.1, line := s.2.1, side := { n.side with scan := s.2.2.1 }, h := s.2.2.2 }

/-- HBlank's blocks: the line, the scan and the half dot, the pipeline. -/
def idleOf (n : NetLine) : Line × ((NetScan × I32) × NetPipeline) :=
  (n.line, ((n.side.scan, n.h), n.pipe))

/-- HBlank's blocks put back, past the line's end the next line's
(`endLine`). -/
def setIdle (n : NetLine) (x : Line × ((NetScan × I32) × NetPipeline)) : NetLine :=
  endLine { n with line := x.1, side := { n.side with scan := x.2.1.1 }, h := x.2.1.2, pipe := x.2.2 }

/-- Short of the line's end, HBlank takes back the blocks it put back. -/
theorem idleOf_setIdle (n : NetLine) (x : Line × ((NetScan × I32) × NetPipeline))
    (h : x.2.1.2.val ≤ 903) : idleOf (setIdle n x) = x := by
  rw [setIdle, endLine_of_ne (by simp only; omega)]
  rfl

/-- What the scan takes at the line's dot: OAM's Ys at the two edges, the
line's own (`ysOf`). -/
def scanYs (n : NetLine) : ceres_core.scan.ScanIn := ysOf n

/-- The inputs render takes that the scan does not drive. -/
def freeOf (i : LineIn) : ceres_core.ppu.display.background.relation.rest.Free ×
    ceres_core.ppu.display.background.relation.rest.Free := i.2.1

/-- What mode 3's fed dot takes: the mixer's SCX, the free inputs, the line's
Ys. -/
def fedIn (n : NetLine) (i : LineIn) : ceres_core.mode3.FedIn := (i.2.2, (i.2.1, ysOf n))

/-- What HBlank's dot takes: the line's Ys (which the ended scan ignores) and
the free inputs. -/
def idleIn (n : NetLine) (i : LineIn) : (U8 × U8) × (ceres_core.ppu.display.background.relation.rest.Free ×
    ceres_core.ppu.display.background.relation.rest.Free) := (ysOf n, i.2.1)

/-- Mode 3's output from its fed dot's stops: the stop risen at the second
edge, not at the first. -/
def fedOut (o : Bool × Bool) : Bool := !o.1 && o.2

/-- The rest of the line after its dot: the state the line's dot leaves
(or, should it fail, the line as it was). -/
noncomputable def lineRest (n : NetLine) (i : LineIn) : NetLine :=
  haveI := Classical.propDecidable
  if h : ∃ x, lineDot n i = ok x then h.choose.2 else n

theorem lineRest_eq {n : NetLine} {i : LineIn} {o n'} (h : lineDot n i = ok (o, n')) :
    lineRest n i = n' := by
  have he : ∃ x, lineDot n i = ok x := ⟨(o, n'), h⟩
  unfold lineRest
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact congrArg Prod.snd (Result.ok_injective (he.choose_spec.symm.trans h))

/-- `lineStore`'s state is two half dots on. -/
theorem lineStore_h {line oamX s i r}
    (h : ceres_core.rest.lineStore line oamX s i = ok ((), r)) :
    r.1.1.2.val = s.1.1.2.val + 2 := by
  unfold ceres_core.rest.lineStore at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  simpa using ceres_core.mode3.i32_add_val hb

/-! ### Each phase's dot as the line's -/

/-- In the scan, from the scan's states (`ScanRel`), where `lineStore` goes
through and leaves the pipeline as `pipe_at` has it, the line's dot is
`lineStore`'s and ends nothing. -/
theorem scan_dot_line {n : NetLine} {i : LineIn} {t r}
    (hs : ceres_core.scan.ScanRel n.line (scanSide n) t)
    (hl : ceres_core.rest.lineStore n.line n.oamX ((scanSide n, pipeOf n), oddOf n)
      (scanYs n, freeOf i) = ok ((), r))
    (hp : ceres_core.rest.PipeAt (r.1.2, r.1.1.2)) :
    lineDot n i = ok (false, setOdd (setPipe (setScanSide n r.1.1) r.1.2) r.2) := by
  have hr := ceres_core.rest.scan_rel_range hs
  have hh := lineStore_h hl
  simp only [scanSide] at hr hh
  exact lineDot_scan hl hp (by omega) (by omega)

/-- A mode 3 dot's state put back: where the line's dot leaves the fed
dot's pipeline, scan and half dot, the line kept, it is the rest of the
line with mode 3's blocks put back. -/
theorem fed_rest {n : NetLine} {i : LineIn} {b : Bool} {side' odd'}
    {s : NetPipeline × (Line × (NetScan × I32))}
    (hd : lineDot n i = ok (b, { n with side := side', h := s.2.2.2, pipe := s.1, odd := odd' }))
    (hsc : side'.scan = s.2.2.1) (hl : s.2.1 = n.line) :
    { n with side := side', h := s.2.2.2, pipe := s.1, odd := odd' } =
      setFed (lineRest n i) s := by
  rw [lineRest_eq hd]
  obtain ⟨p, l, sc, h⟩ := s
  simp only at hsc hl ⊢
  subst hsc hl
  rfl

/-- Mode 3's first dot as the line's: from the scan ended at `163` (or, on
line 0 after the LCD is turned on, `167`), where
the fed dot goes through, ceres's first dot draws nothing, and the outputs
agree, the line's dot is the fed dot, ending nothing. -/
-- @assumes scan-outputs
theorem mode3_start_line (kE : ceres_core.rest.KaniScanEnded) {n : NetLine} {i : LineIn}
    {l j o s p t}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true) (hlo : 163 ≤ n.h.val)
    (h167 : n.h.val ≤ 167)
    (hf : ceres_core.mode3.netFed (fedOf n) (fedIn n i) = ok (o, s))
    (hc : ceres_core.mode3.cerStart l j = ok (p, t)) (ho : ceres_core.mode3.DotOut o p) :
    lineDot n i = ok (fedOut o, setFed (lineRest n i) s) := by
  obtain ⟨e, q1, side', odd', -, -, hd, hsc, -, hl, -⟩ :=
    lineDot_fed kE he (by omega) (by omega) hf
  have hp : p = false := by
    unfold ceres_core.mode3.cerStart at hc
    obtain ⟨_, -, hc⟩ := bind_eq_ok hc
    exact (Prod.mk.inj (Result.ok_injective hc)).1.symm
  subst hp
  obtain ⟨h0, -⟩ | ⟨-, h1, h2⟩ := ho
  · exact absurd h0 (by decide)
  have hb : (q1.mode3 && !o.1 && o.2) = fedOut o := by simp [fedOut, h1, h2]
  rw [hb] at hd
  rw [hd, fed_rest hd hsc hl]

/-- A dot of mode 3 as the line's: from a related pair, the scan ended
and short of the line's last dot, where the fed dot goes through, the
guard lets its edges through, ceres's dot runs, and the outputs agree, the
line's dot is the fed dot, ending mode 3 where its stop rose. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem mode3_dot_line (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kani : ceres_core.mode3.Mode3Dot) {n : NetLine} {i : LineIn} {l g j o s p t} {k : ℕ}
    (hr : ppu.display.background.relation.related l n.pipe g = ok true)
    (hlg : ceres_core.mode3.LagAt k g)
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hlo : 163 ≤ n.h.val) (hhi : n.h.val ≤ 901)
    (hk : ¬ ceres_core.mode3.FedK k (fedOf n) l (fedIn n i) j)
    (hf : ceres_core.mode3.netFed (fedOf n) (fedIn n i) = ok (o, s))
    (hc : ceres_core.mode3.cerStep l j = ok (p, t)) (ho : ceres_core.mode3.DotOut o p) :
    lineDot n i = ok (fedOut o, setFed (lineRest n i) s) := by
  obtain ⟨e, q1, side', odd', he', hq, hd, hsc, -, hl, -⟩ :=
    lineDot_fed kE he hlo (by omega) hf
  have hb := fed_latch (x := fedOf n) kEnd kani hr hlg hk hc ho he' hq
  rw [hb] at hd
  rw [hd, fed_rest hd hsc hl]
  rfl

/-- HBlank's dot as the line's: from the scan ended at an odd edge and the
pipeline at rest or just stopped (`HRest`, `ScanIdle`), where HBlank's dot
goes through, the line's dot is HBlank's and ends nothing. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem hblank_dot_line (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) {n : NetLine} {i : LineIn} {r}
    (hp : ceres_core.rest.HRest (idleOf n).2.2)
    (hs : ceres_core.rest.ScanIdle ((idleOf n).1, (idleOf n).2.1))
    (hid : ceres_core.rest.lineIdle (idleOf n).1 (idleOf n).2 (idleIn n i) = ok ((), r)) :
    lineDot n i = ok (false, setIdle (lineRest n i) ((idleOf n).1, r)) := by
  obtain ⟨he, hodd, hlo, hhi⟩ := hs
  obtain ⟨side', odd', hd, hsc, -, -⟩ :=
    lineDot_hblank kE kEnd kH (i := i) he hodd (Or.inl hlo) hhi hp hid
  rw [hd, lineRest_eq hd]
  obtain ⟨⟨sc, h⟩, p⟩ := r
  simp only at hsc ⊢
  subst hsc
  by_cases hh : h = 905#i32 <;> simp [setIdle, endLine, hh, idleOf]


/-- VBlank's dot as the line's: from the scan ended where it stays ended
(`VIdle`: line 143 from mode 3's end, VBlank's lines from their start) and
the pipeline at rest or just stopped, where HBlank's dot goes through, the
line's dot is it and ends nothing. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem vblank_dot_line (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) {n : NetLine} {i : LineIn} {r}
    (hp : ceres_core.rest.HRest (idleOf n).2.2)
    (hs : VIdle ((idleOf n).1, (idleOf n).2.1))
    (hid : ceres_core.rest.lineIdle (idleOf n).1 (idleOf n).2 (idleIn n i) = ok ((), r)) :
    lineDot n i = ok (false, setIdle (lineRest n i) ((idleOf n).1, r)) := by
  have hat := hs.ended_at
  obtain ⟨he, hodd, hhi, -⟩ := hs
  obtain ⟨side', odd', hd, hsc, -, -⟩ := lineDot_hblank kE kEnd kH (i := i) he hodd hat hhi hp hid
  rw [hd, lineRest_eq hd]
  obtain ⟨⟨sc, h⟩, p⟩ := r
  simp only at hsc ⊢
  subst hsc
  by_cases hh : h = 905#i32 <;> simp [setIdle, endLine, hh, idleOf]

end ceres_core.sketch.dmg.line
