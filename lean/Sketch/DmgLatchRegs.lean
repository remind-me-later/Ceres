import Sketch.DmgScx
open Aeneas Aeneas.Std Result ControlFlow

/-!
# The latches hold the registers

The pipeline's latches of SCX, WY and WX hold the registers' bytes at each
M-cycle's start (`HeldRegs`), but where the CPU's access writes the register and
the latch is about to take it: from M-cycle to M-cycle, in mode 3 and out of it,
the LCD on or off, unless the CPU's write is one no block takes (`KReg`), which
is a known difference of the top theorem already.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-- With the LCD off, WX is as its state takes it. -/
theorem rm_offOk {l : NetLcdLine} {c : CerFull} (h : RM l c) (hl : l.on = false) :
    offOk l.blocks.regs.lcdc l.blocks.regs.wx = true := by
  obtain ⟨-, -, hat, -⟩ := rm_off_phase h hl
  have hg := rm_regs h
  rw [cpu_registers_of_eq] at hg
  rw [← Result.ok_injective hg]
  simp only [cerRegs, offOk_masked]
  exact line_ready_offOk (off_at_parts hat).2.1

/-- The LCD's switch over an M-cycle. -/
theorem netM_on {l l' : NetLcdLine} {x : McIn} {os} (hn : netM l x = ok (os, l')) :
    l'.on = x.lcd.getD l.on := by
  unfold netM mDotsN at hn
  simp only [iterate] at hn
  obtain ⟨⟨o0, l0⟩, -, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨os1, l1'⟩, hn1, hn⟩ := bind_eq_ok hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  obtain ⟨⟨o1, l1⟩, -, hn1⟩ := bind_eq_ok hn1
  obtain ⟨⟨os2, l2'⟩, hn2, hn1⟩ := bind_eq_ok hn1
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn1)
  obtain ⟨⟨o2, l2⟩, -, hn2⟩ := bind_eq_ok hn2
  obtain ⟨⟨os3, l3'⟩, hn3, hn2⟩ := bind_eq_ok hn2
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn2)
  obtain ⟨⟨o3, l3⟩, h3, hn3⟩ := bind_eq_ok hn3
  obtain ⟨⟨os4, l4'⟩, hn4, hn3⟩ := bind_eq_ok hn3
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn3)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn4)
  exact (netDDotR_h h3).1

/-- A write of WY or WX that is not one of `KReg`'s is the register's byte after
the M-cycle. -/
theorem netSVF_takes {q : RegLatch} (hq : q ≠ .scx) {l l' : NetLcdLine × U8} {c : CerFull × U8}
    {x : AccF} {o' : CpuOut} {p} (hr : RSV l c)
    (hn : netSVF l (x, aheadOf o') = ok (p, l')) (hK : ¬ KReg c.1.ppu.core o') {v : U8}
    (hv : o'.1 = some (.Write q.addr v)) : v = regN l' q := by
  have hm : RM l.1 c.1 := hr.1.1
  have hg := rm_regs hm
  rw [cpu_registers_of_eq] at hg
  have hg := Result.ok_injective hg
  unfold netSVF netSVD netSV at hn
  obtain ⟨l0, h0, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨o1, l1⟩, h1, hn⟩ := bind_eq_ok hn
  obtain ⟨_, -, hn⟩ := bind_eq_ok hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  unfold netS at h1
  obtain ⟨⟨o2, l2⟩, h2, h1⟩ := bind_eq_ok h1
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
  unfold netMR at h2
  obtain ⟨⟨os, l3⟩, h3, h2⟩ := bind_eq_ok h2
  have hl3 : l3 = l2 := by
    simp only at h2
    split at h2
    · exact (Prod.mk.inj (Result.ok_injective h2)).2
    · obtain ⟨_, -, h2⟩ := bind_eq_ok h2
      exact (Prod.mk.inj (Result.ok_injective h2)).2
  subst hl3
  obtain ⟨-, r0, n0⟩ := netVW_pipe h0
  have r3 := netM_regs h3
  obtain ⟨a, b⟩ := o'
  simp only at hv
  subst hv
  have hw : (aheadOf (some (.Write q.addr v), b)).regWrite = some (q.addr, v) := by
    cases q <;> first | exact absurd rfl hq | rfl
  simp only [hw] at r3 ⊢
  have key : ∀ (m : NetLcdLine) (s : U8), m.blocks.regs = l.1.blocks.regs →
      v = regN (netRegW m (some (q.addr, v)), s) q := by
    intro m s e
    have ht : takes m.on m.blocks.regs.lcdc m.blocks.regs.wx q.addr v = true := by
      rw [e, ← hg]
      refine (takes_masked _ _ _ _ _).trans ?_
      cases q with
      | scx => exact absurd rfl hq
      | wy => simp [takes, RegLatch.addr]
      | wx => simpa [KReg, takes, RegLatch.addr] using hK
    simp only [netRegW, ht, ↓reduceIte]
    cases q <;> first
      | exact absurd rfl hq
      | (split_ifs <;> simp [regN, netHeld, netRegs, regsW, RegLatch.addr])
  unfold netPost
  split_ifs with hl
  · -- On, taken after the dots.
    simp only [netPre, hl, ↓reduceIte] at r3
    exact key l3 _ (r3.trans r0)
  · -- Off, before them.
    simp only [netPre, hl, ↓reduceIte] at r3
    have := key l0 0#u8 r0
    rw [this]
    cases q <;> simp [regN, r3] at hq ⊢

/-- At an M-cycle's start, the CPU's access `o`, the latches hold the registers. -/
def HeldRegs (o : Option sm83.relation.Access) (l : NetLcdLine × U8) : Prop :=
  ∀ q : RegLatch, Ready q o (regN l q) l.1.blocks.pipe

/-- An M-cycle keeps the latches the registers', but for `KReg`'s writes. -/
theorem HeldRegs.step {l l' : NetLcdLine × U8} {c : CerFull × U8} {x : AccF}
    {o : Option sm83.relation.Access} {o' : CpuOut} {p} (h : HeldRegs o l) (hr : RSV l c)
    (hx : (x l.1 (aheadOf o')).1.1.free = freeAt o l.1 (aheadOf o'))
    (hn : netSVF l (x, aheadOf o') = ok (p, l')) (hK : ¬ KReg c.1.ppu.core o') :
    HeldRegs o'.1 l' := by
  intro q
  by_cases hq : q = .scx
  · subst hq
    exact netSVF_ready_scx (h .scx) hx hn
  · exact netSVF_ready q (h q) hx hn fun v hv => netSVF_takes hq hr hn hK hv

end ceres_core.sketch.dmg.line
