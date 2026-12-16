import Sketch.DmgVramM3

open Aeneas Aeneas.Std Result
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-!
# The line's access with the CPU's VRAM read or write

The CPU's access to VRAM (8000 to 9FFF) beside the line's own (`LineAcc`):
a write sets the byte on both sides before the M-cycle (`vram_write_agrees`),
a read takes the byte as the M-cycle starts (`vram_read_agrees`), after the
register write that goes before it with the LCD off (`netPre`), which touches
neither VRAM nor its lock. The M-cycle's own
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
    simp only [netRegW, netRegOn, netWith, netRegs]
    split_ifs <;> rfl

theorem netPre_vram (l : NetLcdLine) (w : Option (U16 × U8)) :
    (netPre l w).blocks.vram = l.blocks.vram := by
  unfold netPre
  split_ifs
  · rfl
  · exact netRegW_vram l w

theorem netPost_vram (l l' : NetLcdLine) (w : Option (U16 × U8)) :
    (netPost l l' w).blocks.vram = l'.blocks.vram := by
  unfold netPost
  split_ifs
  · exact netRegW_vram l' w
  · rfl

/-- A step of the netlist's line's M-cycle with the registers keeps its VRAM. -/
theorem netS_vram {l l' : NetLcdLine × U8} {x : LineAcc × Ahead} {o}
    (h : netS l x = ok (o, l')) : l'.1.blocks.vram = l.1.blocks.vram := by
  unfold netS at h
  obtain ⟨⟨o1, l1⟩, h1, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  simp only
  rw [netPost_vram, ← netPre_vram l.1 x.2.regWrite]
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

theorem cerPre_vram (K : KeepsVram) {c c0 : CerFull} {w : Option (U16 × U8)}
    (h : cerPre c w = ok c0) : c0.ppu.core.vram = c.ppu.core.vram := by
  unfold cerPre at h
  split_ifs at h
  · rw [Result.ok_injective h]
  · exact K.regs c w c0 h

theorem cerPost_vram (K : KeepsVram) {c c' c'' : CerFull} {w : Option (U16 × U8)}
    (h : cerPost c c' w = ok c'') : c''.ppu.core.vram = c'.ppu.core.vram := by
  unfold cerPost at h
  split_ifs at h
  · exact K.regs c' w c'' h
  · rw [Result.ok_injective h]

theorem cerS_vram (K : KeepsVram) {c c' : CerFull × U8} {y : CerLineAcc × Ahead} {o}
    (h : cerS c y = ok (o, c')) : c'.1.ppu.core.vram = c.1.ppu.core.vram := by
  unfold cerS at h
  obtain ⟨c0, h0', h⟩ := bind_eq_ok h
  obtain ⟨⟨o1, c1⟩, h1, h⟩ := bind_eq_ok h
  obtain ⟨c2, h2, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  simp only
  have e2 := cerPost_vram K h2
  rw [← cerPre_vram K h0']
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

/-- The byte the CPU's read of VRAM takes, from the line as the M-cycle starts
it (`netPre`: with the LCD off, the next access's register write, which
touches neither VRAM nor its lock, before it). -/
def netVRP (l : NetLcdLine) (mc : McIn) (w : Option (U16 × U8)) : Option U16 → Result (Option U8)
  | none => ok none
  | some a => netVR (netPre l w) mc (some a)

/-- Ceres's. -/
noncomputable def cerVRP (c : CerFull) (w : Option (U16 × U8)) : Option U16 → Result (Option U8)
  | none => ok none
  | some a => do
    let c0 ← cerPre c w
    cerVR c0 (some a)

/-- The line's M-cycle with the CPU's VRAM access: the write before it, the
read from the state the M-cycle starts from. -/
def netSV (l : NetLcdLine × U8) (x : (LineAcc × VAcc) × Ahead) :
    Result ((List Bool × Option U8) × (NetLcdLine × U8)) := do
  let l0 ← netVW l.1 (mcN x.1.1 x.2 l.2) x.1.2.write
  let r ← netS (l0, l.2) (x.1.1, x.2)
  let vb ← netVRP l.1 (mcN x.1.1 x.2 l.2) x.2.regWrite x.1.2.read
  ok ((r.1.1, r.1.2.or vb), r.2)

/-- Ceres's. -/
noncomputable def cerSV (c : CerFull × U8) (y : (CerLineAcc × VAcc) × Ahead) :
    Result ((List Bool × Option U8) × (CerFull × U8)) := do
  let c0 ← cerVW c.1 y.1.2.write
  let r ← cerS (c0, c.2) (y.1.1, y.2)
  let vb ← cerVRP c.1 y.2.regWrite y.1.2.read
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
  (∃ a, x.1.2.read = some a ∧ ∃ c0, cerPre c.1 y.2.regWrite = ok c0 ∧
    (¬ (∃ k, RLcd k (netPre l.1 x.2.regWrite) c0) ∨ AccK0 c0 (mcN x.1.1 x.2 l.2))) ∨
  (∃ a v, x.1.2.write = some (a, v) ∧
    (¬ (∃ k, RLcd k l.1 c.1) ∨ AccK0 c.1 (mcN x.1.1 x.2 l.2) ∨
      ∃ l0 c0, netVramWriteS l.1 (mcN x.1.1 x.2 l.2) a v = ok l0 ∧ cerVramWriteS c.1 a v = ok c0 ∧
        KS (l0, l.2) (c0, c.2) (x.1.1, x.2) (y.1.1, y.2)))

/-- The M-cycle of a step. -/
theorem netS_netM {l l' : NetLcdLine × U8} {x : LineAcc × Ahead} {o}
    (h : netS l x = ok (o, l')) (hr : x.1.read = none) :
    ∃ os l1, netM (netPre l.1 x.2.regWrite) (mcN x.1 x.2 l.2) = ok (os, l1) := by
  unfold netS at h
  obtain ⟨⟨o1, l1⟩, h1, -⟩ := bind_eq_ok h
  unfold netMR at h1
  obtain ⟨⟨os, l2⟩, h2, -⟩ := bind_eq_ok h1
  exact ⟨os, l2, h2⟩

/-- The line's M-cycle with the CPU's VRAM access steps: the same byte read
on both sides, the same byte set, but the known differences. -/
-- @assumes mapping-oam-read
theorem sv_steps (hS : Steps netS cerS RSc (fun o p => o = p) KS RS) (K : KeepsVram)
    (kani : ceres_core.mode3.KaniMode3Dot) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kRD : KaniDrawnRests) (kX : KaniFirstExcl)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kEdge : ceres_core.rest.KaniFirstEdge)
    (kF : ceres_core.rest.KaniScanFlags) (kR : ceres_core.rest.KaniRestScan)
    (kXs : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kStart : ceres_core.mode3.KaniMode3Start) (kRuns : ceres_core.mode3.KaniRuns)
    (kST : ceres_core.glue.KaniScanTail) :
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
        · simp [netSV, netVW, netVRP, hw, hrdv, hn]
        · simp [cerSV, cerVW, cerVRP, hw, hrdv, hc]
        · refine ⟨by rw [cerS_vram K hc]; exact hv.1, fun i hi => ?_⟩
          rw [cerS_vram K hc, netS_vram hn]; exact hv.2 i hi
    | some ad =>
      obtain ⟨hlo, hhi, hr0, hw0, -⟩ := hrd ad hrdv
      obtain ⟨c0, hc0, hrp⟩ := rm_pre hr a.regWrite
      by_cases hph : ∃ k, RLcd k (netPre l a.regWrite) c0
      case neg => exact Or.inl (Or.inr (Or.inl ⟨ad, hrdv, c0, hc0, Or.inl hph⟩))
      have hrk : RMk (netPre l a.regWrite) c0 := ⟨hph, hrp.2⟩
      by_cases hRK0 : AccK0 c0 (mcN x a s)
      · exact Or.inl (Or.inr (Or.inl ⟨ad, hrdv, c0, hc0, Or.inr hRK0⟩))
      by_cases hKS : KS (l, s) (c, s) (x, a) (y, a)
      · exact Or.inl (Or.inl hKS)
      rcases hS (l, s) (c, s) hrs (x, a) (y, a) hRS with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
      · exact absurd hk hKS
      obtain ⟨os, l1, hnm⟩ := netS_netM hn hr0
      have hv0 : VramCopy c0.ppu (netPre l a.regWrite).blocks := by
        unfold VramCopy
        rw [netPre_vram, cerPre_vram K hc0]
        exact hv
      have hb : ∃ b, netVramRead (netPre l a.regWrite) (mcN x a s) ad = ok b ∧
          cerVramRead c0 ad = ok b := by
        by_cases hm3 : HeldV (netPre l a.regWrite) c0
        · obtain ⟨hwm, hd0, hd1⟩ := not_accK0 hRK0
          obtain ⟨hw1, hadr, -, -, -, hdma⟩ := hRA
          have hy0 : y.dma 0 = none := by
            have h := (hdma 0).1.zero
            have h' : x.dma 0 = none := hd0
            rw [h'] at h
            exact Option.map_eq_none_iff.1 h.symm
          have hnK : ¬ KM (netPre l a.regWrite) c0 (mcN x a s) (mcC y a s) :=
            fun h => hKS ⟨c0, hc0, Or.inl ⟨hr0, h⟩⟩
          have hRMc : RMc (mcN x a s) (mcC y a s) := ⟨hw1, hadr, rfl, fun _ => rfl, hdma⟩
          obtain ⟨h1, h2⟩ := vram_read_m3 kani kE kEnd kG kD kL kRD kX (a := ad) kStart kRuns kF kR
            kST hm3
            hRMc hw0 hwm hd0 hd1 hy0 hnm hnK
          exact ⟨255#u8, h1, h2⟩
        · exact vram_read_agrees kE kEnd kH kEdge kF kR hrk hw0 hlo hhi hnm hv0 (readKV_of hRK0 hm3)
      obtain ⟨b, hnb, hcb⟩ := hb
      refine Or.inr ⟨(o.1, o.2.or (some b)), l', (p.1, p.2.or (some b)), c', ?_, ?_,
        by rw [ho], hr', ?_⟩
      · simp [netSV, netVW, netVRP, netVR, hw, hrdv, hn, hnb]
      · simp [cerSV, cerVW, cerVRP, cerVR, hw, hrdv, hc, hc0, hcb]
      · refine ⟨by rw [cerS_vram K hc]; exact hv.1, fun i hi => ?_⟩
        rw [cerS_vram K hc, netS_vram hn]; exact hv.2 i hi
  | some w =>
    obtain ⟨ad, val⟩ := w
    obtain ⟨hlo, hhi, hr0, hw0, hrv⟩ := hwr ad val hw
    by_cases hph : ∃ k, RLcd k l c
    case neg => exact Or.inl (Or.inr (Or.inr ⟨ad, val, hw, Or.inl hph⟩))
    have hrk : RMk l c := ⟨hph, hr.2⟩
    by_cases hWK0 : AccK0 c (mcN x a s)
    · exact Or.inl (Or.inr (Or.inr ⟨ad, val, hw, Or.inr (Or.inl hWK0)⟩))
    by_cases hm3 : HeldV l c
    · by_cases hKS : KS (l, s) (c, s) (x, a) (y, a)
      · exact Or.inl (Or.inl hKS)
      rcases hS (l, s) (c, s) hrs (x, a) (y, a) hRS with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
      · exact absurd hk hKS
      obtain ⟨os, l1, hnm⟩ := netS_netM hn hr0
      have hon : l.on = true := heldV_on hm3
      have hpre : netPre l a.regWrite = l := by simp [netPre, hon]
      have hcpre : cerPre c a.regWrite = ok c := by
        obtain ⟨k, hk⟩ := hph
        simp [cerPre, (rlcd_on hk).trans hon]
      rw [hpre] at hnm
      obtain ⟨hwm, hd0, hd1⟩ := not_accK0 hWK0
      obtain ⟨hw1, hadr, -, -, -, hdma⟩ := hRA
      have hy0 : y.dma 0 = none := by
        have h := (hdma 0).1.zero
        have h' : x.dma 0 = none := hd0
        rw [h'] at h
        exact Option.map_eq_none_iff.1 h.symm
      have hnK : ¬ KM l c (mcN x a s) (mcC y a s) :=
        fun h => hKS ⟨c, hcpre, by rw [hpre]; exact Or.inl ⟨hr0, h⟩⟩
      have hRMc : RMc (mcN x a s) (mcC y a s) := ⟨hw1, hadr, rfl, fun _ => rfl, hdma⟩
      obtain ⟨hnw, hcw⟩ := vram_write_m3 kani kE kEnd kG kD kL kRD kX (a := ad) (v := val) kStart
        kRuns kF kR kST hm3
        hRMc hw0 hwm hd0 hd1 hy0 hnm hnK
      refine Or.inr ⟨(o.1, o.2.or none), l', (p.1, p.2.or none), c', ?_, ?_, by rw [ho], hr', ?_⟩
      · simp [netSV, netVW, netVRP, hw, hrv, hnw, hn]
      · simp [cerSV, cerVW, cerVRP, hw, hrv, hcw, hc]
      · refine ⟨by rw [cerS_vram K hc]; exact hv.1, fun i hi => ?_⟩
        rw [cerS_vram K hc, netS_vram hn]; exact hv.2 i hi
    obtain ⟨l0, c0, hnw, hcw, hr0', hv0⟩ :=
      vram_write_agrees kE kEnd kH kEdge kF kR kXs kS (x := mcN x a s) (a := ad) (v := val) hrk hlo hhi hv
        (writeKV_of hWK0 hm3)
    have hrs0 : RS (l0, s) (c0, s) := ⟨hr0', rfl⟩
    rcases hS (l0, s) (c0, s) hrs0 (x, a) (y, a) hRS with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
    · exact Or.inl (Or.inr (Or.inr ⟨ad, val, hw, Or.inr (Or.inr ⟨l0, c0, hnw, hcw, hk⟩)⟩))
    refine Or.inr ⟨(o.1, o.2.or none), l', (p.1, p.2.or none), c', ?_, ?_, by rw [ho], hr', ?_⟩
    · simp [netSV, netVW, netVRP, hw, hrv, hnw, hn]
    · simp [cerSV, cerVW, cerVRP, hw, hrv, hcw, hc]
    · refine ⟨by rw [cerS_vram K hc]; exact hv0.1, fun i hi => ?_⟩
      rw [cerS_vram K hc, netS_vram hn]; exact hv0.2 i hi

end ceres_core.sketch.dmg.line
