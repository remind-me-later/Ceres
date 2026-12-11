import Sketch.DmgVram
import Sketch.DmgVramSet

open Aeneas Aeneas.Std Result
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue.scan (line_of)

/-!
# The CPU's write of VRAM

Ceres writes at the M-cycle's start, under its locks as its state has them;
the netlist's write lands if mode 3's latch is low as E, F or G ends. Both
are set before the M-cycle, whose edges read no VRAM (`rm_sv`), so the
M-cycle's own theorems take the states after the write.
-/

namespace ceres_core.sketch.dmg.line

/-- VRAM's page with the byte at `a - 8000` set. -/
def setVram (f : Nat → U8) (a : U16) (v : U8) : Nat → U8 := Function.update f (a.val - 32768) v

/-- Whether the netlist's write lands: mode 3's latch low as E or F ends (the
first dot's edges), or as G ends (the second's first). -/
def netLands (l : NetLcdLine) (x : McIn) : Result Bool := do
  let m0 ← netMode3 l (l.on, x.dots 0)
  if !m0.1 || !m0.2 then ok true
  else do
    let r ← netDDotR l (x.dma 0, (none, (l.on, x.dots 0)))
    let m1 ← netMode3 r.2 (l.on, x.dots 1)
    ok (!m1.1)

/-- The netlist's line after the write: its VRAM's byte set if it lands. -/
def netVramWriteS (l : NetLcdLine) (x : McIn) (a : U16) (v : U8) : Result NetLcdLine := do
  let b ← netLands l x
  ok (if b then withVram l (setVram l.blocks.vram a v) else l)

/-- Ceres's: `write_vram` at the M-cycle's start. -/
noncomputable def cerVramWriteS (c : CerFull) (a : U16) (v : U8) : Result CerFull := do
  let q ← ppu.vram.PpuCore.write_vram c.ppu.core a v
  ok { c with ppu := { c.ppu with core := q } }

/-- Where the first edge leaves mode 3's latch low, the write lands. -/
theorem netLands_of_first {l : NetLcdLine} {x : McIn} {m2 : Bool}
    (h : netMode3 l (l.on, x.dots 0) = ok (false, m2)) : netLands l x = ok true := by
  unfold netLands
  rw [h]
  simp

/-- With both sides' locks open and the write landing, they set the same byte
and the relations hold after. -/
theorem vram_write_through {l : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {v : U8}
    (hr : RM l c) (hland : netLands l x = ok true)
    (hm : c.ppu.core.model = .DmgB) (hlock : c.ppu.core.d.cpu.vram_write_blocked = false)
    (hv : VramCopy c.ppu l.blocks) (hlo : 32768 ≤ a.val) (hhi : a.val < 40960) :
    ∃ l0 c0, netVramWriteS l x a v = ok l0 ∧ cerVramWriteS c a v = ok c0 ∧ RM l0 c0 ∧
      VramCopy c0.ppu l0.blocks := by
  obtain ⟨q, hq, hqv, hqb, hqe⟩ := write_vram_open (v := v) hm hlock hv.1 hlo hhi
  have hqs : q = { c.ppu.core with vram := q.vram } := by
    conv_rhs => rw [← hqe]
  have hc0 : ({ c with ppu := { c.ppu with core := q } } : CerFull) = svC c q.vram := by
    simp only [svC, sv]; rw [← hqs]
  refine ⟨withVram l (setVram l.blocks.vram a v), { c with ppu := { c.ppu with core := q } },
    ?_, ?_, ?_, ?_⟩
  · unfold netVramWriteS; rw [hland]; simp only [bind_ok, ite_true]
  · unfold cerVramWriteS; rw [hq]; simp only [bind_ok]
  · rw [hc0]; exact rm_sv _ _ hr
  · exact vramCopy_write (n := l.blocks) (i := a.val - 32768) hv hqv (by
      intro a'; rw [hqb a'])

/-- In HBlank or VBlank, a dot before its edge `899` leaves mode 3's latch low
as its first edge ends. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem idle_first_mode3 (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) {n : NetLine} {i : LineIn}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hodd : n.h.val % 2 = 1) (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 899)
    (hp : ceres_core.rest.HRest n.pipe) :
    ∃ f2, lineMode3 n i = ok (false, f2) := by
  obtain ⟨r, hl, hrv, hre, hrr⟩ := ceres_core.rest.line_idle_dot kE kEnd kH (line := n.line)
    (s := ((n.side.scan, n.h), n.pipe)) (ysOf n, i.2.1) he hodd hlo (by simp only; omega) hp
  obtain ⟨side', odd', hd', hsc, -, -⟩ :=
    lineDot_hblank kE kEnd kH (i := i) he hodd hlo (by omega) hp hl
  obtain ⟨f2, hf⟩ := idle_first_free kE kEnd kH (i := i) he hodd hlo (by omega) hp hd'
  obtain ⟨m1, m2, hm, h1, -⟩ := lineMode3_of_frees hf
  exact ⟨m2, by rw [hm, h1 rfl]⟩

/-- Where a write is no known difference: the netlist's and ceres's CPU write
of VRAM. -/
def WriteKV (l : NetLcdLine) (c : CerFull) (x : McIn) : Prop :=
  WriteM c ∨ (x.dma 0).isSome = true ∨ (x.dma 1).isSome = true ∨ RLcd .mode3 l c

/-- Where the write is no known difference, both sides set the same byte of
VRAM, or neither does: the line's phases where ceres's locks are off. -/
-- @assumes mapping-oam-read
-- @assumes pipeline-first-line
theorem vram_write_agrees (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kEdge : ceres_core.rest.KaniFirstEdge)
    {l : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {v : U8}
    (hr : RMk l c) (hlo : 32768 ≤ a.val) (hhi : a.val < 40960)
    (hv : VramCopy c.ppu l.blocks) (hR : ¬ WriteKV l c x) :
    ∃ l0 c0, netVramWriteS l x a v = ok l0 ∧ cerVramWriteS c a v = ok c0 ∧ RM l0 c0 ∧
      VramCopy c0.ppu l0.blocks := by
  obtain ⟨⟨k, hrk⟩, hal⟩ := hr
  have hwm : ¬ WriteM c := fun h => hR (Or.inl h)
  have hm : c.ppu.core.model = .DmgB := by
    cases k
    case off => exact off_model hrk.2.2.1
    case first => exact frame_model (first_at_frame hrk.2.2.2.1)
    case start => exact in_frame_model (m3_in_frame hrk.2.2.2)
    case mode3 => exact in_frame_model (m3_in_frame hrk.2.2.2)
    all_goals exact frame_model (rl_frame hrk.2 (by simp))
  have hrm : RM l c := RMk.rm ⟨⟨k, hrk⟩, hal⟩
  have hon := rlcd_on hrk
  cases k
  case off =>
    obtain ⟨hoff, -, hat, -, -⟩ := hrk
    exact vram_write_through hrm (netLands_of_first (m2 := false) (by simp [netMode3, hoff])) hm
      (off_vram_open hat).2 hv hlo hhi
  case first =>
    obtain ⟨hon', hfn, hfc⟩ := hrk
    have hfc' := hfc
    obtain ⟨-, -, ⟨d, hdo, hdv, -⟩, -, -⟩ := hfc'
    have hd0' : 0 ≤ d.val := by have h1 := hfn.1; omega
    have hst : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock := by
      rcases first_dot_state hdo hd0' with e | e | e | e | e
      · exact Or.inl e
      · exact Or.inr e
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl e))))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl e)))))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr e)))))) hwm
    have hd77 := first_dot_le hdo hst
    obtain ⟨r, f2, -, hfr⟩ := first_first_free kEdge (i := x.dots 0) hfn (by omega)
    obtain ⟨m1, m2, hm3, h1, -⟩ := lineMode3_of_frees hfr
    exact vram_write_through hrm (netLands_of_first (m2 := m2)
      (by simp [netMode3, hon', hm3, h1 rfl])) hm (first_vram_open hfc hst).2 hv hlo hhi
  case scan =>
    have hE := hal hrk.1
    exact absurd (Or.inr (Or.inl (scan_write_state hrk.2 hE))) hwm
  case start =>
    exact absurd (hal hrk.1) (start_not_E hrk.2)
  case mode3 => exact absurd (Or.inr (Or.inr (Or.inr hrk))) hR
  case hblank =>
    obtain ⟨hon', hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ := hrk
    have hE := hal hon'
    have hrb := (hblank_vram_open ⟨hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ hE).2
    simp only [idleOf] at he hodd' hlo' hhi' hp
    obtain ⟨f2, hf⟩ := idle_first_mode3 kE kEnd kH (i := x.dots 0) he hodd' (Or.inl hlo')
      (by omega) hp
    exact vram_write_through hrm (netLands_of_first (m2 := f2)
      (by simp [netMode3, hon', hf])) hm hrb hv hlo hhi
  case vblank =>
    obtain ⟨hon', hp, hvi, hg⟩ := hrk
    have hE := hal hon'
    have hrb := (vblank_vram_open ⟨hp, hvi, hg⟩ hE).2
    have hea := hvi.ended_at
    obtain ⟨he, hodd', hhi', -⟩ := hvi
    simp only [idleOf] at he hodd' hhi' hp hea
    obtain ⟨f2, hf⟩ := idle_first_mode3 kE kEnd kH (i := x.dots 0) he hodd' hea (by omega) hp
    exact vram_write_through hrm (netLands_of_first (m2 := f2)
      (by simp [netMode3, hon', hf])) hm hrb hv hlo hhi

end ceres_core.sketch.dmg.line
