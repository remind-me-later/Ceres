import Sketch.DmgMode3
import Ceres.Bisim.GlueLine
open Aeneas Aeneas.Std Result

/-!
# Ceres's side of mode 3 in the outline's line

`Mode3InLine`'s `hC` and `hCs` are claims of ceres's line dot against the
mode 3 loop's. On the real PPU they are `Ceres/Bisim/GlueLine.lean`'s
`cer_line_dot` and `cer_line_start`, for a line whose state holds ceres's
line in mode 3 (`CerLine`) and whose dot is `cerLineDot` there
(`CerMode3`). Here they are put in `Mode3InLine`'s terms: the loop the line
holds is the ghost (`pc`), ceres's input the dot's with the PPU's reads
(`cerIn`), and the state after a dot (`afterC`) holds the loop's, and, the
dot not ending mode 3, the line as the next dot takes it (`CerInv`). The
dots left out are the guard's (`DotK`) and the line's (`CerK`: WY matched,
an eighth restart of the lead-in).
-/

namespace ceres_core.sketch.dmg
open ceres_core.bisim ceres_core.mode3 ceres_core.glue
open ceres_core.ppu.display.background.relation (Mode3Loop)

/-- How the line's state holds ceres's line in mode 3: a part of it
(`cl`, put back by `put`), whose dot, from mode 3's states, is ceres's
line's (`cerLineDot`), on the dot input the line's gives (`inD`). -/
structure CerMode3 {Lc DIc : Type} (dotC : Lc → DIc → Result (Bool × Lc)) where
  cl : Lc → CerLine
  put : Lc → CerLine → Lc
  inD : DIc → DotIn
  hGet : ∀ c l, cl (put c l) = l
  hDot : ∀ c j, CerInv (cl c) ∨ CerStartInv (cl c) →
    dotC c j = (do let (d, l) ← cerLineDot (cl c) (inD j); ok (d, put c l))

variable {Lc DIc : Type} {dotC : Lc → DIc → Result (Bool × Lc)}

/-- The state after a dot of mode 3: the loop's, and, the dot not ending
mode 3, ceres's line as the next dot takes it. -/
def afterC (m : CerMode3 dotC) (c : Lc) (p : Bool) (t : Mode3Loop) (c' : Lc) : Prop :=
  (m.cl c').loop = t ∧ (p = false → CerInv (m.cl c'))

/-- `Mode3InLine`'s `hC`, ceres's side: from the loop related to the
netlist's pipeline and ceres's line between two dots, the line's dot is
the loop's, or the guard turns the input away, or the line leaves the dot
out. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
theorem hC_ceres (kani : KaniMode3Dot) (kG : KaniGlue) (kD : KaniDrawn) (kL : KaniLength)
    (kR : KaniDrawnRests)
    (m : CerMode3 dotC) {net : ceres_netlist.render_edge.NetPipeline} {c : Lc} (j : DIc) {p t}
    (hr : Related net (m.cl c).loop) (hinv : CerInv (m.cl c))
    (hs : cerStep (m.cl c).loop (cerIn (m.cl c) (m.inD j)) = ok (p, t)) :
    (DotK net (m.cl c).loop (m.inD j) (cerIn (m.cl c) (m.inD j)) ∨ CerK (m.cl c) (m.inD j)) ∨
    ∃ c', dotC c j = ok (p, c') ∧ afterC m c p t c' := by
  obtain ⟨g, hg⟩ := hr
  have hd := m.hDot c j (Or.inl hinv)
  generalize hi : m.inD j = i at hs hd ⊢
  obtain ⟨mixer, rising, falling⟩ := i
  obtain ⟨l', net', k⟩ := kani (m.cl c).loop net g mixer
    (cerIn (m.cl c) (mixer, rising, falling)).2 rising falling hg
  obtain ⟨b, hb⟩ := guard_ok k
  cases b
  · exact Or.inl (Or.inl hb)
  have hm : ppu.display.background.relation.window.lead_in_matches (m.cl c).loop mixer =
      ok true := by
    unfold mode3.guard at hb
    obtain ⟨b0, -, hb⟩ := bind_eq_ok hb
    obtain ⟨b1, -, hb⟩ := bind_eq_ok hb
    obtain ⟨b2, -, hb⟩ := bind_eq_ok hb
    obtain ⟨b3, -, hb⟩ := bind_eq_ok hb
    obtain ⟨b4, -, hb⟩ := bind_eq_ok hb
    obtain ⟨b5, h5, hb⟩ := bind_eq_ok hb
    simp only [Result.ok.injEq, Bool.and_eq_true] at hb
    rw [h5, hb.2]
  rcases cer_line_dot kG kD kL kR hinv hg (i := (mixer, rising, falling)) hm hs with hk |
    ⟨l, hl, hlt, hi⟩
  · exact Or.inl (Or.inr hk)
  · refine Or.inr ⟨m.put c l, ?_, by rw [m.hGet]; exact hlt, fun hp => by rw [m.hGet]; exact hi hp⟩
    rw [hd, hl]
    simp

/-- `Mode3InLine`'s `hCs`, ceres's side: from the scan's end, the loop as
`start_before` has it and ceres's line at mode 3's start, the line's dot is
the loop's first, or the line leaves it out (WY matched in it). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem hCs_ceres (kG : KaniGlue) (kL : KaniLength) (m : CerMode3 dotC)
    {net : ceres_netlist.render_edge.NetPipeline} {c : Lc} (j : DIc) {p t}
    (hr : Starting net (m.cl c).loop) (hinv : CerStartInv (m.cl c))
    (hs : cerStart (m.cl c).loop (cerIn (m.cl c) (m.inD j)) = ok (p, t)) :
    CerK (m.cl c) (m.inD j) ∨ ∃ c', dotC c j = ok (p, c') ∧ afterC m c p t c' := by
  have hd := m.hDot c j (Or.inr hinv)
  rcases cer_line_start kG kL hinv hr hs with hk | ⟨l, hl, hlt, hi⟩
  · exact Or.inl hk
  · refine Or.inr ⟨m.put c l, ?_, by rw [m.hGet]; exact hlt, fun _ => by rw [m.hGet]; exact hi⟩
    rw [hd, hl]
    simp

end ceres_core.sketch.dmg
