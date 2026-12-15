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

end ceres_core.sketch.dmg.line
