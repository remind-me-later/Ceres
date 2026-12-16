import Ceres.Bisim.LineDot
import Ceres.Bisim.Sm83
open Aeneas Aeneas.Std Result

/-!
# Render's inputs from the line timing and the CPU's bus, edge by edge

Where LY, hclk and VBlank's mode 1 change on the line's half dot, and when
the CPU's strobe is up in the line's M-cycle, which runs from the netlist's E
(phases E to H of the access, then A to D of the next). Both are measured on
the netlist (`mapping-line-inputs`, `mapping-render-bus`);
`Sketch/DmgFree.lean` gives them to the line.
-/

namespace ceres_core.bisim
open ceres_core.linedot

/-- hclk at the line's half dot `h`: high in an M-cycle's second half
(`rest::hclk_at`). -/
def hclkAt (h : Int) : Bool := decide (4 ≤ h % 8)

/-- LY at the edge `h` of the line `ly`: the next line's from 904, and 0 in
line 153 from its 4. -/
def lyAt (ly : U8) (h : Int) : U8 :=
  if 904 ≤ h then nextLy ly else if ly.val = 153 ∧ 4 ≤ h then 0#u8 else ly

/-- Mode 1 there: it takes LY at the line's -4, hclk's first rise past the
line before's end (904 is the next line's -8). -/
def mode1At (ly : U8) (h : Int) : Bool :=
  if h < -4 then decide (145 ≤ ly.val ∨ ly.val = 0) else decide (144 ≤ ly.val)

/-- The bus at the M-cycle's edge `e` (0 to 7, E to D) of the access `o`,
`next` the address the next one puts on it: its strobe, address and byte. -/
def busAt (o : Option sm83.relation.Access) (next : U16) (e : Nat) : Bool × U16 × U8 :=
  if e < 4 then
    match o with
    | some (.Write r v) => if e < 3 then (true, r, v) else (false, r, 255#u8)
    | some (.Read r _) => (false, r, 255#u8)
    | _ => (false, 0#u16, 255#u8)
  else (false, next, 255#u8)

/-- The strobe is up at the edges E, F and G of a write, on its address with
its byte, and at no other edge of any M-cycle. -/
-- @assumes mapping-render-bus
theorem busAt_strobe (o : Option sm83.relation.Access) (next : U16) (e : Nat) :
    (busAt o next e).1 = true ↔ e < 3 ∧ ∃ r v, o = some (.Write r v) ∧ busAt o next e = (true, r, v) := by
  unfold busAt
  rcases o with _ | (_ | ⟨r, _⟩ | ⟨r, v⟩) <;> split_ifs <;> simp_all

/-- On a visible line, from its -4 to its end, mode 1 is low; on VBlank's,
high. -/
-- @assumes mapping-render-bus
theorem mode1At_line {ly : U8} {h : Int} (hlo : -4 ≤ h) :
    mode1At ly h = decide (144 ≤ ly.val) := by
  unfold mode1At
  rw [ite_eq_right (by omega)]

/-- From a line's start to its end but line 153's, LY is the line's. -/
-- @assumes mapping-line-inputs
theorem lyAt_line {ly : U8} {h : Int} (hly : ly.val ≠ 153) (hhi : h < 904) : lyAt ly h = ly := by
  unfold lyAt
  rw [ite_eq_right (by omega), ite_eq_right (by omega)]

end ceres_core.bisim
