import Sketch.DmgDmaVram
import Ceres.Bisim.RenderIn
open ceres_core.mode3 (StartDiff FedStartK)
open Aeneas Aeneas.Std Result

/-!
# What render takes besides the scan, from the line and the CPU's bus

The line's dot takes LCDC, LY, hclk, VBlank's mode 1 and the CPU's bus as
free inputs (`rest.Free`): Kani's claims hold for any, but where mode 3's
guards read them (`writes::quiet`, `writes::writes`). Here they are the
machine's (`freeAt`), each dot's two edges from the netlist's line as the
M-cycle starts, the CPU's access in it and what the next one writes:

- LCDC, the line's register with its LCD's switch. A write reaches the
  latch as its strobe rises, the next M-cycle's first edge, where the line
  has it already (`netPost`).
- LY, hclk and mode 1 by the edge's half dot (`mapping-line-inputs`,
  `mapping-render-bus`, measured by ceres-netlist's `tests/render_edge.rs`),
  all low in reset.
- The bus (`mapping-render-bus`). The line's M-cycle runs from the netlist's E: its phases E to H
  are the access's own, A to D the next access's. The strobe is up in E, F
  and G, three edges, with the byte on the data bus, FF elsewhere. Of the
  next access only the address of a register render latches matters (the
  guards look at the address the edge before a strobe); another's is taken
  as 0.

As they depend on the line's state, the line's M-cycle takes its access as a
function of it (`netSVF`), which the step holds for as it holds for any.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.linedot
open ceres_core.ppu.display.background.relation.rest (Free)

/-- The line's M-cycle's access as the line's state gives it. -/
abbrev AccF : Type := NetLcdLine → Ahead → (LineAcc × VAcc) × Option U16

/-- The line's M-cycle on it. -/
def netSVF (l : NetLcdLine × U8) (x : AccF × Ahead) :
    Result ((List Bool × Option U8) × (NetLcdLine × U8)) :=
  netSVD l (x.1 l.1 x.2, x.2)

/-- Related accesses, whatever the line's state. -/
def RAccF (f : AccF) (y : (CerLineAcc × VAcc) × Option U16) : Prop := ∀ l a, RAccD (f l a) y

/-- Related inputs. -/
def RSVFc (x : AccF × Ahead) (y : ((CerLineAcc × VAcc) × Option U16) × Ahead) : Prop :=
  RAccF x.1 y.1 ∧ x.2 = y.2

/-- Its known differences: the step's, on the access the state gives. -/
-- @composes
def KSVF (l : NetLcdLine × U8) (c : CerFull × U8) (x : AccF × Ahead)
    (y : ((CerLineAcc × VAcc) × Option U16) × Ahead) (S : StartDiff := FedStartK) :
    Prop :=
  KSVD l c (x.1 l.1 x.2, x.2) y S

/-- The step holds for any access, so for the one the state gives. -/
theorem svf_steps (h : Steps netSVD cerSVD RSVDc (fun o p => o = p) (KSVD · · · ·) RSV) :
    Steps netSVF cerSVD RSVFc (fun o p => o = p) (KSVF · · · ·) RSV :=
  fun l c hr x y hxy => h l c hr (x.1 l.1 x.2, x.2) y ⟨hxy.1 l.1 x.2, hxy.2⟩

/-! ### The inputs at an edge -/

/-- The address the next access puts on the bus before its strobe, where it
writes one of the line's registers. -/
def aheadAddr (a : Ahead) : U16 :=
  match a.regWrite with
  | some (r, _) => r
  | none => if a.scx.isSome then 65347#u16 else 0#u16

/-- What render takes at the M-cycle's edge `e`. -/
def freeEdge (o : Option sm83.relation.Access) (l : NetLcdLine) (a : Ahead) (e : Nat) : Free :=
  let b := busAt o (aheadAddr a) e
  let h : Int := l.blocks.h.val + e
  { lcdc := if l.on then l.blocks.regs.lcdc ||| 128#u8 else l.blocks.regs.lcdc
    ly := if l.on then lyAt l.blocks.line.ly h else 0#u8
    hclk := l.on && hclkAt h
    mode1 := l.on && mode1At l.blocks.line.ly h
    cpu_wr_sync := b.1
    addr := b.2.1
    data := b.2.2 }

/-- The M-cycle's dots' inputs, each dot's two edges. -/
def freeAt (o : Option sm83.relation.Access) (l : NetLcdLine) (a : Ahead) (d : Fin 4) : Free × Free :=
  (freeEdge o l a (2 * d.val), freeEdge o l a (2 * d.val + 1))

end ceres_core.sketch.dmg.line
