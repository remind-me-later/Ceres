import Ceres.Gen.Funs
open Aeneas Aeneas.Std Result

/-!
# The PPU's dot against mode 3's loop

Kani proves that a dot of ceres's PPU in mode 3 is the mode 3 loop's
(`ceres-core/src/ppu/display/glue/mod.rs`; the harnesses of
`glue/proofs.rs`): from any DMG's PPU in the loop, the dot's three parts,
which `run_display` runs one after the other, each from what the one
before leaves, hold. The first unit up to the state machine
(`unit_start_agrees`) and the rest of the dot (`unit_rest_agrees`) leave
the loop and the registers it reads as they were; the state machine's step
(`machine_agrees`) leaves what the loop's dot (`ceres_dot`, or
`ceres_first_dot` at mode 3's start) leaves, with the reads the PPU made,
and, the line drawn, what `mode3_done` adds. The two units hold where WY
matched in them, whatever they leave: the window armed in mode 3, which the
mode 3 proofs leave out. Each part keeps the line drawn and OAM's byte
`k`, any `k` (`keeps`): `GlueDot.lean` puts that together into OAM kept
(`OamKept`).

`KaniGlue` is that claim, part by part, each from its `_from`; each part
gives the PPU it leaves. Each part does so beside any OAM DMA the PPU
sees, which it leaves as it was (`DmaSeen.lean`): the state machine's step
beside one from VRAM, whose fetches write OAM, it leaves out
(`dma::from_vram`). The harnesses take any PPU, its memories too
(`glue-memories-through-hooks`), and the state machine's step with mode
3's hooks stubbed, each stub checked to leave whatever its hook leaves and
to panic nowhere it would not (`glue::hooks`, `glue-stubs-cover-hooks`):
the claim here is of any PPU. It is what stands for
ceres's dot in `Sketch/DmgMode3.lean`'s `Mode3InLine` (`hC`, `hCs`, and
`after`), once that is instantiated on the PPU.
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue

/-- What Kani's glue harnesses prove, part by part (the state machine's
step in nine harnesses: one per sleep of the loop, and two for its first
dot, the window off or armed; `machine_from` takes those and no other). -/
-- @kani ppu::display::glue::proofs::glue_unit_start
-- @kani ppu::display::glue::proofs::glue_unit_rest
-- @kani ppu::display::glue::proofs::glue_machine_*
def KaniGlue : Prop :=
  (∀ ppu ints k dma, unit_start_from ppu = ok true →
    ∃ p, unit_start_agrees ppu ints k dma = ok (true, p)) ∧
  (∀ ppu vram ints k dma, machine_from ppu = ok true →
    ∃ p, machine_agrees ppu vram ints k dma = ok (true, p)) ∧
  (∀ ppu ints k dma, unit_rest_from ppu = ok true →
    ∃ p, unit_rest_agrees ppu ints k dma = ok (true, p))

/-- What Kani proves of ceres's landing of a write that clears LCDC's object bit
in an object's fetch (`clear_objects`): the PPU as a dot leaves it, its loop
the landed one, the rest of the line as it was. -/
-- @kani ppu::display::glue::proofs::glue_clear_lands
def KaniClearLands : Prop :=
  ∀ ppu ints restarts k early, ∃ p, clear_lands ppu ints restarts k early = ok (true, p)

/-- The dot's first unit, up to the state machine. -/
-- @assumes glue-memories-through-hooks
theorem unit_start_holds (kani : KaniGlue) {ppu} (h : unit_start_from ppu = ok true) (ints k dma) :
    ∃ p, unit_start_agrees ppu ints k dma = ok (true, p) :=
  kani.1 ppu ints k dma h

/-- The state machine's step against the loop's dot. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem machine_holds (kani : KaniGlue) {ppu} (h : machine_from ppu = ok true) (vram ints k dma) :
    ∃ p, machine_agrees ppu vram ints k dma = ok (true, p) :=
  kani.2.1 ppu vram ints k dma h

/-- The dot's rest, after the state machine. -/
-- @assumes glue-memories-through-hooks
theorem unit_rest_holds (kani : KaniGlue) {ppu} (h : unit_rest_from ppu = ok true) (ints k dma) :
    ∃ p, unit_rest_agrees ppu ints k dma = ok (true, p) :=
  kani.2.2 ppu ints k dma h

/-- What Kani's harnesses of the drawn line's dot prove (`glue_drawn_*`),
part by part as `KaniGlue`: from a dot's start once the loop has drawn the
line (`drawn_from`), the dot's first unit runs the state machine,
`HBlankStart`'s step leaves HBlank's next state, and the rest of the dot
runs no state machine. -/
-- @kani ppu::display::glue::proofs::glue_drawn_*
def KaniDrawn : Prop :=
  (∀ ppu ints k dma, drawn_from ppu = ok true →
    ∃ p, drawn_start_agrees ppu ints k dma = ok (true, p)) ∧
  (∀ ppu vram ints k dma, drawn_machine_from ppu = ok true →
    ∃ p, drawn_machine_agrees ppu vram ints k dma = ok (true, p)) ∧
  (∀ ppu ints k dma, drawn_rest_from ppu = ok true →
    ∃ p, drawn_rest_agrees ppu ints k dma = ok (true, p))

/-- How far the LCD timing's clock runs ahead of the line's length
(`clock_lead`): two half dots on line 0 after the LCD is turned on, up to
its line end's resync, where the PPU's line clock becomes valid; none
elsewhere. -/
def leadOf (p : ppu.Ppu) : Int := if p.core.d.line_clock_valid then 0 else 2

theorem clock_lead_val {p : ppu.Ppu} {x : I32} (h : clock_lead p = ok x) : x.val = leadOf p := by
  unfold clock_lead at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at h
  unfold leadOf
  split at h <;> rename_i hv <;> simp only [hv, Result.ok.injEq] at h ⊢ <;> subst h <;> rfl

theorem clock_lead_ok (p : ppu.Ppu) : clock_lead p = ok (if p.core.d.line_clock_valid then 0#i32
    else 2#i32) := by
  unfold clock_lead
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  split <;> rfl

theorem leadOf_valid {p : ppu.Ppu} (h : p.core.d.line_clock_valid = true) : leadOf p = 0 := by
  simp [leadOf, h]

/-- The LCD timing's clock as the line's length has it (`line_clock`): the
clock less its lead (`leadOf`). -/
def lineClock (p : ppu.Ppu) : Int := p.core.d.timing.h.val - leadOf p

theorem lineClock_valid {p : ppu.Ppu} (h : p.core.d.line_clock_valid = true) :
    lineClock p = p.core.d.timing.h.val := by
  simp [lineClock, leadOf_valid h]

end ceres_core.glue
