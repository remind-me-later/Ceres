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

open ceres_core.mode3 (slept)
open ceres_core.bisim ceres_core.mode3 ceres_core.glue
open ceres_core.ppu.display.background.relation (Mode3Loop)

/-- How the line's state holds ceres's line in mode 3: a part of it
(`cl`, put back by `put`), whose dot, from mode 3's states, the line in
mode 3 by its own reckoning (`M3`: the line's dot takes its phase from
the line's state), is ceres's line's (`cerLineDotD`), on the dot input the
line's gives (`inD`), beside the OAM DMA it gives (`dm`; the line's own
dot, the DMA as the PPU holds it). -/
structure CerMode3 {Lc DIc : Type} (dotC : Lc → DIc → Result (Bool × Lc)) where
  cl : Lc → CerLine
  put : Lc → CerLine → Lc
  inD : DIc → DotIn
  dm : Lc → DIc → ppu.display.glue.dma.DmaSeen
  M3 : Lc → Prop
  hGet : ∀ c l, cl (put c l) = l
  hDot : ∀ c j, M3 c → CerInv (cl c) ∨ CerStartInv (cl c) →
    dotC c j = (do let (d, l) ← cerLineDotD (cl c) (inD j) (dm c j); ok (d, put c l))

variable {Lc DIc : Type} {dotC : Lc → DIc → Result (Bool × Lc)}

/-- The state after a dot of mode 3: the loop's, and, the dot not ending
mode 3, ceres's line as the next dot takes it, the loop a dot on (its
length less what it has yet to sleep one more); the line the PPU draws,
and OAM, as they were; and, the dot ending mode 3, the PPU at HBlank's
next dot (on the last visible line, VBlank's), the line's clock
(`lineClock`) two half dots on. -/
def afterC (m : CerMode3 dotC) (c : Lc) (p : Bool) (t : Mode3Loop) (c' : Lc) : Prop :=
  (m.cl c').loop = t ∧ (p = false → CerInv (m.cl c')) ∧
  ppu.display.glue.scan.line_of (m.cl c').ppu = ppu.display.glue.scan.line_of (m.cl c).ppu ∧
  OamHeld (m.cl c).ppu (m.cl c').ppu ∧
  (p = false → (slept t).cfl.val - (slept t).wait.val =
    (slept (m.cl c).loop).cfl.val - (slept (m.cl c).loop).wait.val + 1) ∧
  (p = true → (((m.cl c').ppu.core.d.current_line = 143#u8 ∧
        ppu.display.glue.vblank.vblank_at (m.cl c').ppu = ok true) ∨
      ((m.cl c').ppu.core.d.current_line ≠ 143#u8 ∧
        ppu.display.glue.hblank.hblank_at (m.cl c').ppu = ok true)) ∧
    (0 ≤ ceres_core.glue.lineClock (m.cl c).ppu → ceres_core.glue.lineClock (m.cl c).ppu ≤ 909 →
      ceres_core.glue.lineClock (m.cl c').ppu = ceres_core.glue.lineClock (m.cl c).ppu + 2))

/-- `Mode3InLine`'s `hC`, ceres's side: from the loop related to the
netlist's pipeline and ceres's line between two dots, the line's dot is
the loop's, the mixer's SCX left the dot's, or the lead-in does not match it
(which the guard turns away, `FedK`), or the line leaves the dot out. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
theorem hC_ceres (kani : Mode3Dot) (kG : KaniGlue) (kD : KaniDrawn) (kL : KaniLength)
    (kR : KaniDrawnRests)
    (m : CerMode3 dotC) {net : ceres_netlist.render_edge.NetPipeline} {c : Lc} (j : DIc) {p t}
    {k} (hr : Related k net (m.cl c).loop) (hm3 : m.M3 c) (hinv : CerInv (m.cl c))
    (hv : ppu.display.glue.dma.from_vram (m.dm c j) = ok false)
    (hs : cerStep (m.cl c).loop (cerInD (m.cl c) (m.inD j) (m.dm c j)) = ok (p, t)) :
    (ppu.display.background.relation.window.lead_in_matches (m.cl c).loop (m.inD j).1 = ok false ∨
      CerKD (m.cl c) (m.inD j) (m.dm c j)) ∨
    ∃ l, dotC c j = ok (p, m.put c l) ∧ afterC m c p t (m.put c l) ∧
      (m.cl (m.put c l)).ppu.core.mixer_scx = (m.inD j).1 := by
  obtain ⟨g, hg, -⟩ := hr
  have hd := m.hDot c j hm3 (Or.inl hinv)
  generalize hi : m.inD j = i at hs hd ⊢
  obtain ⟨mixer, rising, falling⟩ := i
  obtain ⟨l', net', k⟩ := kani (m.cl c).loop net g mixer
    (cerInD (m.cl c) (mixer, rising, falling) (m.dm c j)).2 rising falling hg
  obtain ⟨b, hb⟩ := guard_ok k
  unfold mode3.guard at hb
  obtain ⟨b0, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b1, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b2, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b3, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b4, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b5, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b7, hm, -⟩ := bind_eq_ok hb
  cases b7
  · exact Or.inl (Or.inl hm)
  rcases cer_line_dot_beside kG kD kL kR hinv hg (i := (mixer, rising, falling)) hm (m.dm c j) hv hs
    with hk |
    ⟨l, hl, hlt, hi, hln, hok, hck, hdr⟩
  · exact Or.inl (Or.inr hk)
  · refine Or.inr ⟨l, ?_, ⟨by rw [m.hGet]; exact hlt, fun hp => by rw [m.hGet]; exact hi hp,
      by rw [m.hGet]; exact hln, by rw [m.hGet]; exact (oam_mixer _ _).trans hok.held, hck, by rw [m.hGet]; exact hdr⟩, by rw [m.hGet]; exact hok.mixer⟩
    rw [hd, hl]
    simp

/-- `Mode3InLine`'s `hCs`, ceres's side: from the scan's end, the loop as
`start_before` has it and ceres's line at mode 3's start, the line's dot is
the loop's first, or the line leaves it out (WY matched in it). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem hCs_ceres (kG : KaniGlue) (kL : KaniLength) (kFL : KaniFirstLength) (m : CerMode3 dotC)
    {net : ceres_netlist.render_edge.NetPipeline} {c : Lc} (j : DIc) {p t}
    (hr : Starting net (m.cl c).loop) (hm3 : m.M3 c) (hinv : CerStartInv (m.cl c))
    (hv : ppu.display.glue.dma.from_vram (m.dm c j) = ok false)
    (hs : cerStart (m.cl c).loop (cerInD (m.cl c) (m.inD j) (m.dm c j)) = ok (p, t)) :
    CerKD (m.cl c) (m.inD j) (m.dm c j) ∨
    ∃ l, dotC c j = ok (p, m.put c l) ∧ afterC m c p t (m.put c l) ∧
      (m.cl (m.put c l)).ppu.core.mixer_scx = (m.inD j).1 := by
  have hd := m.hDot c j hm3 (Or.inr hinv)
  have hck0 : (slept (m.cl c).loop).cfl.val - (slept (m.cl c).loop).wait.val =
      (m.cl c).loop.pace.cfl.val - 1 := by
    obtain ⟨-, hL, hfd, -⟩ := hinv
    obtain ⟨hs, hw, -⟩ := loop_of_sleep hL
    rw [ceres_core.mode3.slept_pace (by
      rw [hs]; rcases first_dot_start hfd with h | h <;> simp [h])]
    rw [hw, first_dot_wait hfd]
    simp
  rcases cer_line_start_beside kG kL kFL hinv hr (m.dm c j) hv hs with hk | ⟨l, hl, hlt, hi, hln, hok, hck⟩
  · exact Or.inl hk
  · have hp : p = false := by
      unfold cerStart at hs
      obtain ⟨_, -, hs⟩ := bind_eq_ok hs
      exact (Prod.mk.inj (Result.ok_injective hs)).1.symm
    subst hp
    refine Or.inr ⟨l, ?_, ⟨by rw [m.hGet]; exact hlt, fun _ => by rw [m.hGet]; exact hi,
      by rw [m.hGet]; exact hln, by rw [m.hGet]; exact (oam_mixer _ _).trans hok.held, fun _ => by omega,
      fun h => absurd h (by decide)⟩, by rw [m.hGet]; exact hok.mixer⟩
    rw [hd, hl]
    simp

end ceres_core.sketch.dmg
