import Sketch.DmgVramAcc

open ceres_core.mode3 (StartDiff FedStartK)
open Aeneas Aeneas.Std Result
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-!
# The OAM DMA's byte from VRAM

The OAM DMA with its source in VRAM (8000 to 9FFF) copies VRAM's byte at
its source. Both lines hold VRAM (`VramCopy`), so the line takes the byte
itself, from its VRAM as the M-cycle starts (`dmaVramN`, `dmaVramC`), before
the CPU's write of VRAM, which beside a DMA is a known difference anyway
(`AccK0`). On the netlist the DMA's address alone is on VRAM's lines, in
mode 3 too, and OAM's data lines follow VRAM's (`mapping-dma-vram-byte`);
ceres's DMA reads its VRAM without the locks (`Gb::dma_read`) at its
step in the M-cycle before, after that M-cycle's CPU access, and nothing
writes VRAM between.

The line's access carries the source (`Option U16`, VRAM's only), and the
step is `netSV` on the access with the byte put in (`netSVD`, `cerSVD`):
`svd_steps` is `sv_steps` on it, the bytes alike where the line's VRAMs are.
-/

namespace ceres_core.sketch.dmg.line

/-- Whether an address is VRAM's (8000 to 9FFF), as an `Option`: the
address itself if it is. -/
def vramSrc (src : Option (U16 × U8)) : Option U16 :=
  src.bind fun w => if 32768 ≤ w.1.val ∧ w.1.val < 40960 then some w.1 else none

theorem vramSrc_bound {src : Option (U16 × U8)} {a : U16} (h : vramSrc src = some a) :
    32768 ≤ a.val ∧ a.val < 40960 := by
  unfold vramSrc at h
  cases src with
  | none => cases h
  | some w =>
    simp only [Option.bind_some] at h
    split_ifs at h with hb
    cases h
    exact hb

/-- The DMA's writes in the M-cycle with the byte `b`. -/
def withByteN (x : LineAcc) (b : U8) : LineAcc :=
  { x with dma := fun d => (x.dma d).map (Option.map fun w => (w.1, b)) }

/-- Ceres's. -/
def withByteC (y : CerLineAcc) (b : U8) : CerLineAcc :=
  { y with dma := fun d => (y.dma d).map fun e => (e.1, e.2.map fun w => (w.1, b)) }

/-- The line's access with the DMA's byte from the line's VRAM, where its
source (`x.2`) is VRAM's. -/
def dmaVramN (l : NetLcdLine) (x : (LineAcc × VAcc) × Option U16) : LineAcc × VAcc :=
  match x.2 with
  | none => x.1
  | some a => (withByteN x.1.1 (l.blocks.vram (a.val - 32768)), x.1.2)

/-- Ceres's: its DMA's read of VRAM, `Vram::read` (`Gb::dma_read`). -/
def dmaVramC (c : CerFull) (y : (CerLineAcc × VAcc) × Option U16) :
    Result (CerLineAcc × VAcc) :=
  match y.2 with
  | none => ok y.1
  | some a => do
    let b ← ppu.vram.Vram.read c.vram a
    ok (withByteC y.1.1 b, y.1.2)

/-- The line's M-cycle with the CPU's VRAM access and the DMA's byte from
VRAM. -/
def netSVD (l : NetLcdLine × U8) (x : ((LineAcc × VAcc) × Option U16) × Ahead) :
    Result ((List Bool × Option U8) × (NetLcdLine × U8)) :=
  netSV l (dmaVramN l.1 x.1, x.2)

/-- Ceres's. -/
noncomputable def cerSVD (c : CerFull × U8) (y : ((CerLineAcc × VAcc) × Option U16) × Ahead) :
    Result ((List Bool × Option U8) × (CerFull × U8)) := do
  let y1 ← dmaVramC c.1 y.1
  cerSV c (y1, y.2)

/-- Related accesses: the same source, VRAM's; with none, the line's
accesses related, and with one, related with any byte put in (the memory's
bytes, which the line replaces, need not be alike). -/
def RAccD (x : (LineAcc × VAcc) × Option U16) (y : (CerLineAcc × VAcc) × Option U16) : Prop :=
  x.2 = y.2 ∧ (∀ a, x.2 = some a → 32768 ≤ a.val ∧ a.val < 40960) ∧
    (x.2 = none → RAccV x.1 y.1) ∧
    ∀ a v, x.2 = some a → RAccV (withByteN x.1.1 v, x.1.2) (withByteC y.1.1 v, y.1.2)

/-- Related inputs. -/
def RSVDc (x : ((LineAcc × VAcc) × Option U16) × Ahead)
    (y : ((CerLineAcc × VAcc) × Option U16) × Ahead) : Prop :=
  RAccD x.1 y.1 ∧ x.2 = y.2

/-- Its known differences: the step's, on the access with the byte put in. -/
-- @composes
def KSVD (l : NetLcdLine × U8) (c : CerFull × U8) (x : ((LineAcc × VAcc) × Option U16) × Ahead)
    (y : ((CerLineAcc × VAcc) × Option U16) × Ahead) (S : StartDiff := FedStartK) :
    Prop :=
  ∃ y1, dmaVramC c.1 y.1 = ok y1 ∧ KSV l c (dmaVramN l.1 x.1, x.2) (y1, y.2) S

/-- Where the line's VRAMs are alike, ceres's DMA reads the line's byte, and
the two accesses with it put in are related as `sv_steps` takes them. -/
theorem rsvc_dmaVram {l : NetLcdLine} {c : CerFull} (hv : VramCopy c.vram l.blocks)
    {x : ((LineAcc × VAcc) × Option U16) × Ahead} {y : ((CerLineAcc × VAcc) × Option U16) × Ahead}
    (h : RSVDc x y) :
    ∃ y1, dmaVramC c y.1 = ok y1 ∧ RSVc (dmaVramN l x.1, x.2) (y1, y.2) := by
  obtain ⟨⟨hs, hb, hn, hsm⟩, ha⟩ := h
  unfold dmaVramN dmaVramC
  rw [← hs]
  cases hx : x.1.2 with
  | none => exact ⟨_, rfl, hn hx, ha⟩
  | some a =>
    obtain ⟨hlo, hhi⟩ := hb a hx
    simp only
    rw [dma_vram_byte hv hlo hhi, bind_ok]
    exact ⟨_, rfl, hsm a _ hx, ha⟩

/-- The line's M-cycle with the CPU's VRAM access and the DMA's byte from
VRAM steps: `sv_steps` on the access with the byte put in. -/
-- @assumes mapping-dma-vram-byte
theorem svd_steps (h : Steps netSV cerSV RSVc (fun o p => o = p) (KSV · · · ·) RSV) :
    Steps netSVD cerSVD RSVDc (fun o p => o = p) (KSVD · · · ·) RSV := by
  intro l c hr x y hxy
  obtain ⟨y1, hy1, hr1⟩ := rsvc_dmaVram hr.2 hxy
  rcases h l c hr _ _ hr1 with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
  · exact Or.inl ⟨y1, hy1, hk⟩
  · refine Or.inr ⟨o, l', p, c', hn, ?_, ho, hr'⟩
    simp only [cerSVD, hy1, bind_ok]
    exact hc

end ceres_core.sketch.dmg.line
