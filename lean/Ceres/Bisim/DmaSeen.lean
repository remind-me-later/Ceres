import Ceres.Gen.Funs
import Ceres.Bisim.Compose
open Aeneas Aeneas.Std Result

/-!
# The OAM DMA as the PPU sees it

The PPU's bus holds what it sees of the OAM DMA, which the machine sets and
the PPU reads in its memories' hooks and the object search alone
(`ceres-core/src/ppu/display/glue/dma.rs`). `seenDma` takes it, `putDma`
puts another in: a get and a put of the PPU's fields, and `same_dma` is
equality.
-/

namespace ceres_core.glue
open ceres_core.ppu.display.glue.dma
open ceres_core.bisim (bind_eq_ok)

/-- What the PPU sees of the DMA. -/
def seenDma (p : ppu.Ppu) : DmaSeen :=
  { phase := p.core.d.bus.dma_phase, runs := p.core.d.bus.dma_runs,
    byte := p.core.d.bus.dma_byte, phase_next := p.core.d.bus.dma_phase_next,
    runs_next := p.core.d.bus.dma_runs_next, byte_next := p.core.d.bus.dma_byte_next,
    chunk_left := p.core.d.bus.chunk_left, src := p.core.d.bus.dma_src,
    modulo := p.core.d.bus.dma_modulo }

/-- The PPU with another DMA. -/
def putDma (p : ppu.Ppu) (d : DmaSeen) : ppu.Ppu :=
  { p with core := { p.core with d := { p.core.d with bus := { p.core.d.bus with
    dma_phase := d.phase, dma_runs := d.runs, dma_byte := d.byte,
    dma_phase_next := d.phase_next, dma_runs_next := d.runs_next,
    dma_byte_next := d.byte_next, chunk_left := d.chunk_left, dma_src := d.src,
    dma_modulo := d.modulo } } } }

theorem seen_dma_eq (p : ppu.Ppu) : seen_dma p = ok (seenDma p) := by
  simp only [seen_dma, ppu.Ppu.impl.core, bind_ok]
  rfl

theorem put_dma_eq (p : ppu.Ppu) (d : DmaSeen) : put_dma p d = ok (putDma p d) := by
  simp only [put_dma, ppu.Ppu.core_mut, bind_ok]
  rfl

theorem putDma_seen (p : ppu.Ppu) : putDma p (seenDma p) = p := rfl

theorem seenDma_put (p : ppu.Ppu) (d : DmaSeen) : seenDma (putDma p d) = d := rfl

theorem putDma_put (p : ppu.Ppu) (d e : DmaSeen) : putDma (putDma p d) e = putDma p e := rfl

theorem same_phase_eq {a b : memory.dma.DmaPhase} (h : same_phase a b = ok true) : a = b := by
  unfold same_phase at h
  cases a <;> cases b <;> simp_all

theorem same_byte_eq {a b : Option U8} (h : same_byte a b = ok true) : a = b := by
  unfold same_byte at h
  cases a <;> cases b <;> simp_all

/-- `same_dma` is equality. -/
theorem same_dma_eq {a b : DmaSeen} (h : same_dma a b = ok true) : a = b := by
  unfold same_dma at h
  obtain ⟨b1, h1, h⟩ := bind_eq_ok h
  obtain ⟨b2, h2, h⟩ := bind_eq_ok h
  obtain ⟨b3, h3, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨rfl, e2⟩, e3⟩, rfl⟩, e5⟩, rfl⟩, e7⟩, e8⟩, e9⟩ := h
  have p1 := same_phase_eq h1
  have p2 := same_phase_eq h2
  have p3 := same_byte_eq h3
  cases a
  cases b
  simp_all

/-- On a DMG, the object search sees its reads hidden as the DMA the machine
put in runs (`dma_hides_object_search`: no lookahead but on a CGB). -/
theorem hides_put {p : ppu.Ppu} (d : DmaSeen)
    (hdmg : ppu.display.PpuCore.is_cgb_hardware p.core = ok false) :
    ppu.display.objects.PpuCore.dma_hides_object_search (putDma p d).core = ok d.runs := by
  have h' : ppu.display.PpuCore.is_cgb_hardware (putDma p d).core = ok false := hdmg
  unfold ppu.display.objects.PpuCore.dma_hides_object_search
    ppu.display.objects.PpuCore.search_dma_runs ppu.display.objects.PpuCore.search_sees_dma_ahead
  simp only [h', bind_ok, Bool.false_eq_true, ↓reduceIte]
  split <;> split <;> simp [putDma]

end ceres_core.glue
