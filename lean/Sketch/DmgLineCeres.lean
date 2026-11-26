import Sketch.DmgMode3Ceres
import Sketch.DmgLine
import Ceres.Bisim.HBlankGlue
open Aeneas Aeneas.Std Result

/-!
# Ceres's line in the outline's phases

`DmgLine.lean` gives the netlist's side of the line; this file gives
ceres's: its state between two dots (`CerFull`: the PPU, mode 3's loop and
the lead-in's restarts, which `CerLine` holds, the scan's model, and the
line's half dot, which the netlist's line holds too) and its dot
(`cerFullDot`), which takes its phase from that state:

- the scan, its half dot from `-7` to `161`: the PPU's dot, the model's
  beside it on the Y the PPU's search reads (`model_dot`), the loop the
  PPU holds after it (`loopOr`: at the scan's end, mode 3's first);
- mode 3's states past it (`m3State`): ceres's line's dot (`cerLineDot`),
  on the dot input's mixer SCX (`dotIn`: the edges are the netlist's,
  which ceres's dot does not read);
- else HBlank, to the next line's scan: the PPU's dot, the model where the
  next scan starts from (`model_start`).

The dot gives whether the line was drawn in it, in mode 3 only. Its input
is the mixer's SCX alone: ceres's PPU reads VRAM and OAM from its own
state, and the CPU's other writes do not reach it (`window-armed-in-mode3`
and the other known differences take the rest).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.objects.relation (CeresSide)
open ceres_core.ppu.display.glue (loop_of)

/-- Ceres's line between two dots: the PPU, mode 3's loop and the lead-in's
restarts (`CerLine`'s), the scan's model, and the line's half dot (the
netlist's line's `h`). -/
structure CerFull where
  ppu : ppu.Ppu
  loop : Mode3Loop
  restarts : U8
  model : CeresSide
  mh : I32

/-- The line's next half dot: two on, past the line's end (`905`) the next
line's first (`-7`). -/
def nextH (h : I32) : Result I32 := do
  let a ← h + 2#i32
  ok (if a = 905#i32 then (-7)#i32 else a)

/-- `nextH` as a function (or, should it fail, the half dot as it was). -/
noncomputable def nextHOr (h : I32) : I32 :=
  haveI := Classical.propDecidable
  if hh : ∃ a, nextH h = ok a then hh.choose else h

theorem nextHOr_eq {h a : I32} (hh : nextH h = ok a) : nextHOr h = a := by
  have he : ∃ a, nextH h = ok a := ⟨a, hh⟩
  unfold nextHOr
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact Result.ok_injective (he.choose_spec.symm.trans hh)

/-- Short of the line's end, the next half dot is two on. -/
theorem nextHOr_val {h : I32} (h0 : -7 ≤ h.val) (h1 : h.val ≤ 901) :
    (nextHOr h).val = h.val + 2 := by
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hne : a ≠ 905#i32 := fun e => by rw [e] at hav; simp at hav; omega
  rw [nextHOr_eq (a := a) (by simp [nextH, ha, hne])]
  simpa using hav

/-- Mode 3's states: its first dot's, the loop's between two dots, and the
drawn line's (`HBlankStart`). -/
def m3State : ppu.display.state.State → Bool
  | .Mode3Start | .Mode3Pixel | .Mode3ObjectWait | .Mode3ObjectFetch | .Mode3ObjectHigh
  | .Mode3WindowDelay | .Mode3ObjectAttributes | .Mode3ObjectLow | .HBlankStart => true
  | _ => false

/-- The line's half dot in the scan, from its first edge to its last dot. -/
def inScan (h : I32) : Bool := decide (-7 ≤ h.val ∧ h.val ≤ 161)

/-- The loop the PPU holds (or, should it hold none, `l`). -/
noncomputable def loopOr (p : ppu.Ppu) (l : Mode3Loop) : Mode3Loop :=
  haveI := Classical.propDecidable
  if h : ∃ l', loop_of p = ok l' then h.choose else l

theorem loopOr_eq {p : ppu.Ppu} {l l' : Mode3Loop} (h : loop_of p = ok l') : loopOr p l = l' := by
  have he : ∃ l', loop_of p = ok l' := ⟨l', h⟩
  unfold loopOr
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact Result.ok_injective (he.choose_spec.symm.trans h)

/-- Ceres's line in mode 3. -/
def toLine (c : CerFull) : CerLine := ⟨c.ppu, c.loop, c.restarts⟩

/-- Mode 3's dot input from the line's: the mixer's SCX (the edges any: the
netlist's, which ceres's dot does not read). -/
def dotIn (j : U8) : ceres_core.mode3.DotIn := (j, ceres_core.linedot.idleRise,
  ceres_core.linedot.idleRise)

/-- Ceres's dot over the whole line, its phase from the line's state. -/
noncomputable def cerFullDot (c : CerFull) (j : U8) : Result (Bool × CerFull) :=
  if inScan c.mh then do
    let (_, p1, _) ← ppu.display.Ppu.unit_start c.ppu noInts
    let m ← ppu.display.glue.scan.model_dot p1 c.model c.mh
    let (p', _) ← ppuDot c.ppu noInts
    let c' : CerFull := ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh⟩
    ok (false, c')
  else if m3State c.ppu.pace.state then do
    let (d, l) ← cerLineDot (toLine c) (dotIn j)
    ok (d, { c with ppu := l.ppu, loop := l.loop, restarts := l.restarts, mh := nextHOr c.mh })
  else do
    let (p', _) ← ppuDot c.ppu noInts
    let m ← ppu.display.glue.hblank.model_start p'
    ok (false, { c with ppu := p', model := m, mh := nextHOr c.mh })

/-- Ceres's line in mode 3 is the line's state's: past the scan, in mode
3's states, the line's dot is ceres's line's. -/
noncomputable def cerMode3 : CerMode3 cerFullDot where
  cl := toLine
  put c l := { c with ppu := l.ppu, loop := l.loop, restarts := l.restarts, mh := nextHOr c.mh }
  inD := dotIn
  M3 c := inScan c.mh = false ∧ m3State c.ppu.pace.state = true
  hGet _ l := by cases l; rfl
  hDot c j hm _ := by
    unfold cerFullDot
    simp only [hm.1, hm.2, Bool.false_eq_true, ↓reduceIte]

end ceres_core.sketch.dmg.line
