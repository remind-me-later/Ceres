import Sketch.DmgVramWrite

open Aeneas Aeneas.Std Result
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-!
# The line's access with the CPU's VRAM read or write

The CPU's access to VRAM (8000 to 9FFF) beside the line's own (`LineAcc`):
a write sets the byte on both sides before the M-cycle (`vram_write_agrees`),
a read takes the byte before it (`vram_read_agrees`). The M-cycle's own
steps (`s_steps`) take the states after the write.
-/

namespace ceres_core.sketch.dmg.line

/-- The CPU's access to VRAM: the address it reads, or the address and byte it
writes. -/
structure VAcc where
  read : Option U16
  write : Option (U16 × U8)

theorem netRegW_vram (l : NetLcdLine) (w : Option (U16 × U8)) :
    (netRegW l w).blocks.vram = l.blocks.vram := by
  cases w with
  | none => rfl
  | some w =>
    obtain ⟨a, v⟩ := w
    simp only [netRegW, netWith]
    split_ifs <;> rfl

/-- A step of the netlist's line's M-cycle with the registers keeps its VRAM. -/
theorem netS_vram {l l' : NetLcdLine × U8} {x : LineAcc × Ahead} {o}
    (h : netS l x = ok (o, l')) : l'.1.blocks.vram = l.1.blocks.vram := by
  unfold netS at h
  obtain ⟨⟨o1, l1⟩, h1, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  simp only
  rw [netRegW_vram]
  unfold netMR at h1
  obtain ⟨⟨os, l2⟩, h2, h1⟩ := bind_eq_ok h1
  have e := netM_vram h2
  cases hr : x.1.read with
  | none =>
    rw [hr] at h1
    simp only at h1
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
    exact e
  | some a =>
    rw [hr] at h1
    obtain ⟨b, -, h1⟩ := bind_eq_ok h1
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
    exact e

theorem cerS_vram (K : KeepsVram) {c c' : CerFull × U8} {y : CerLineAcc × Ahead} {o}
    (h : cerS c y = ok (o, c')) : c'.1.ppu.core.vram = c.1.ppu.core.vram := by
  unfold cerS at h
  obtain ⟨⟨o1, c1⟩, h1, h⟩ := bind_eq_ok h
  obtain ⟨c2, h2, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  simp only
  have e2 := K.regs c1 _ c2 h2
  unfold cerMR at h1
  cases hr : y.1.read with
  | none =>
    rw [hr] at h1
    simp only at h1
    obtain ⟨⟨os, c3⟩, h3, h1⟩ := bind_eq_ok h1
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
    rw [e2]
    exact K.cycle _ _ _ _ h3
  | some a =>
    rw [hr] at h1
    simp only at h1
    obtain ⟨⟨b, c0⟩, h0, h1⟩ := bind_eq_ok h1
    obtain ⟨⟨os, c3⟩, h3, h1⟩ := bind_eq_ok h1
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
    rw [e2, K.cycle _ _ _ _ h3, K.read _ _ _ _ _ h0]

/-- The netlist's line after the CPU's write of VRAM, if the access is one. -/
def netVW (l : NetLcdLine) (mc : McIn) : Option (U16 × U8) → Result NetLcdLine
  | none => ok l
  | some w => netVramWriteS l mc w.1 w.2

/-- Ceres's. -/
noncomputable def cerVW (c : CerFull) : Option (U16 × U8) → Result CerFull
  | none => ok c
  | some w => cerVramWriteS c w.1 w.2

/-- The byte the CPU's read of VRAM takes on the netlist's side. -/
def netVR (l : NetLcdLine) (mc : McIn) : Option U16 → Result (Option U8)
  | none => ok none
  | some a => do
    let b ← netVramRead l mc a
    ok (some b)

/-- Ceres's. -/
noncomputable def cerVR (c : CerFull) : Option U16 → Result (Option U8)
  | none => ok none
  | some a => do
    let b ← cerVramRead c a
    ok (some b)

/-- The line's M-cycle with the CPU's VRAM access: the write before it, the
read from the state before it. -/
def netSV (l : NetLcdLine × U8) (x : (LineAcc × VAcc) × Ahead) :
    Result ((List Bool × Option U8) × (NetLcdLine × U8)) := do
  let l0 ← netVW l.1 (mcN x.1.1 x.2 l.2) x.1.2.write
  let r ← netS (l0, l.2) (x.1.1, x.2)
  let vb ← netVR l.1 (mcN x.1.1 x.2 l.2) x.1.2.read
  ok ((r.1.1, r.1.2.or vb), r.2)

/-- Ceres's. -/
noncomputable def cerSV (c : CerFull × U8) (y : (CerLineAcc × VAcc) × Ahead) :
    Result ((List Bool × Option U8) × (CerFull × U8)) := do
  let c0 ← cerVW c.1 y.1.2.write
  let r ← cerS (c0, c.2) (y.1.1, y.2)
  let vb ← cerVR c.1 y.1.2.read
  ok ((r.1.1, r.1.2.or vb), r.2)

/-- Related accesses: the line's, the same VRAM access, in 8000 to 9FFF, in an
access that does nothing else. -/
def RAccV (x : LineAcc × VAcc) (y : CerLineAcc × VAcc) : Prop :=
  RAccS x.1 y.1 ∧ x.2 = y.2 ∧
    (∀ a, x.2.read = some a → 32768 ≤ a.val ∧ a.val < 40960 ∧ x.1.read = none ∧
      x.1.write = none ∧ x.2.write = none) ∧
    ∀ a v, x.2.write = some (a, v) → 32768 ≤ a.val ∧ a.val < 40960 ∧ x.1.read = none ∧
      x.1.write = none ∧ x.2.read = none

/-- Related inputs. -/
def RSVc (x : (LineAcc × VAcc) × Ahead) (y : (CerLineAcc × VAcc) × Ahead) : Prop :=
  RAccV x.1 y.1 ∧ x.2 = y.2

/-- The line's relation with the VRAM's copy. -/
def RSV (l : NetLcdLine × U8) (c : CerFull × U8) : Prop := RS l c ∧ VramCopy c.1.ppu l.1.blocks

/-- Its known differences: the M-cycle's, a read or write of VRAM the line
leaves out (`ReadKV`, `WriteKV`, the DMA scan), or the M-cycle's after the write. -/
def KSV (l : NetLcdLine × U8) (c : CerFull × U8) (x : (LineAcc × VAcc) × Ahead)
    (y : (CerLineAcc × VAcc) × Ahead) : Prop :=
  KS l c (x.1.1, x.2) (y.1.1, y.2) ∨
  (∃ a, x.1.2.read = some a ∧
    (¬ (∃ k, RLcd k l.1 c.1) ∨ ReadKV l.1 c.1 (mcN x.1.1 x.2 l.2))) ∨
  (∃ a v, x.1.2.write = some (a, v) ∧
    (¬ (∃ k, RLcd k l.1 c.1) ∨ WriteKV l.1 c.1 (mcN x.1.1 x.2 l.2) ∨
      ∃ l0 c0, netVramWriteS l.1 (mcN x.1.1 x.2 l.2) a v = ok l0 ∧ cerVramWriteS c.1 a v = ok c0 ∧
        KS (l0, l.2) (c0, c.2) (x.1.1, x.2) (y.1.1, y.2)))

/-- The M-cycle of a step. -/
theorem netS_netM {l l' : NetLcdLine × U8} {x : LineAcc × Ahead} {o}
    (h : netS l x = ok (o, l')) (hr : x.1.read = none) :
    ∃ os l1, netM l.1 (mcN x.1 x.2 l.2) = ok (os, l1) := by
  unfold netS at h
  obtain ⟨⟨o1, l1⟩, h1, -⟩ := bind_eq_ok h
  unfold netMR at h1
  obtain ⟨⟨os, l2⟩, h2, -⟩ := bind_eq_ok h1
  exact ⟨os, l2, h2⟩

/-- The line's M-cycle with the CPU's VRAM access steps: the same byte read
on both sides, the same byte set, but the known differences. -/
-- @assumes mapping-oam-read
theorem sv_steps (hS : Steps netS cerS RSc (fun o p => o = p) KS RS) (K : KeepsVram)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kEdge : ceres_core.rest.KaniFirstEdge) :
    Steps netSV cerSV RSVc (fun o p => o = p) KSV RSV := by
  rintro ⟨l, s⟩ ⟨c, t⟩ ⟨⟨hr, hst⟩, hv⟩ ⟨⟨x, v⟩, a⟩ ⟨⟨y, v'⟩, a'⟩ ⟨⟨hRA, hvv, hrd, hwr⟩, ha⟩
  simp only at hst ha hvv hrd hwr hRA
  subst hst ha hvv
  have hRS : RSc (x, a) (y, a) := ⟨hRA, rfl⟩
  have hrs : RS (l, s) (c, s) := ⟨hr, rfl⟩
  cases hw : v.write with
  | none =>
    cases hrdv : v.read with
    | none =>
      rcases hS (l, s) (c, s) hrs (x, a) (y, a) hRS with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
      · exact Or.inl (Or.inl hk)
      · refine Or.inr ⟨o, l', p, c', ?_, ?_, ho, hr', ?_⟩
        · simp [netSV, netVW, netVR, hw, hrdv, hn]
        · simp [cerSV, cerVW, cerVR, hw, hrdv, hc]
        · refine ⟨by rw [cerS_vram K hc]; exact hv.1, fun i hi => ?_⟩
          rw [cerS_vram K hc, netS_vram hn]; exact hv.2 i hi
    | some ad =>
      obtain ⟨hlo, hhi, hr0, hw0, -⟩ := hrd ad hrdv
      by_cases hph : ∃ k, RLcd k l c
      case neg => exact Or.inl (Or.inr (Or.inl ⟨ad, hrdv, Or.inl hph⟩))
      have hrk : RMk l c := ⟨hph, hr.2⟩
      by_cases hRK : ReadKV l c (mcN x a s)
      · exact Or.inl (Or.inr (Or.inl ⟨ad, hrdv, Or.inr hRK⟩))
      rcases hS (l, s) (c, s) hrs (x, a) (y, a) hRS with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
      · exact Or.inl (Or.inl hk)
      obtain ⟨os, l1, hnm⟩ := netS_netM hn hr0
      obtain ⟨b, hnb, hcb⟩ := vram_read_agrees kE kEnd kH kEdge hrk hw0 hlo hhi hnm hv hRK
      refine Or.inr ⟨(o.1, o.2.or (some b)), l', (p.1, p.2.or (some b)), c', ?_, ?_,
        by rw [ho], hr', ?_⟩
      · simp [netSV, netVW, netVR, hw, hrdv, hn, hnb]
      · simp [cerSV, cerVW, cerVR, hw, hrdv, hc, hcb]
      · refine ⟨by rw [cerS_vram K hc]; exact hv.1, fun i hi => ?_⟩
        rw [cerS_vram K hc, netS_vram hn]; exact hv.2 i hi
  | some w =>
    obtain ⟨ad, val⟩ := w
    obtain ⟨hlo, hhi, hr0, hw0, hrv⟩ := hwr ad val hw
    by_cases hph : ∃ k, RLcd k l c
    case neg => exact Or.inl (Or.inr (Or.inr ⟨ad, val, hw, Or.inl hph⟩))
    have hrk : RMk l c := ⟨hph, hr.2⟩
    by_cases hWK : WriteKV l c (mcN x a s)
    · exact Or.inl (Or.inr (Or.inr ⟨ad, val, hw, Or.inr (Or.inl hWK)⟩))
    obtain ⟨l0, c0, hnw, hcw, hr0', hv0⟩ :=
      vram_write_agrees kE kEnd kH kEdge (x := mcN x a s) (a := ad) (v := val) hrk hlo hhi hv hWK
    have hrs0 : RS (l0, s) (c0, s) := ⟨hr0', rfl⟩
    rcases hS (l0, s) (c0, s) hrs0 (x, a) (y, a) hRS with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
    · exact Or.inl (Or.inr (Or.inr ⟨ad, val, hw, Or.inr (Or.inr ⟨l0, c0, hnw, hcw, hk⟩)⟩))
    refine Or.inr ⟨(o.1, o.2.or none), l', (p.1, p.2.or none), c', ?_, ?_, by rw [ho], hr', ?_⟩
    · simp [netSV, netVW, netVR, hw, hrv, hnw, hn]
    · simp [cerSV, cerVW, cerVR, hw, hrv, hcw, hc]
    · refine ⟨by rw [cerS_vram K hc]; exact hv0.1, fun i hi => ?_⟩
      rw [cerS_vram K hc, netS_vram hn]; exact hv0.2 i hi

end ceres_core.sketch.dmg.line
