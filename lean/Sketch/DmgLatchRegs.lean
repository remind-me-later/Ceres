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
  have hon := rm_on hm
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
  cases hl : l.1.on
  · -- Off, before the dots: taken, WX as the LCD off takes it.
    have hl0 : l0.on = false := by rw [n0, hl]
    have hok := rm_offOk hm hl
    have hoff : c.1.ppu.core.lcdc &&& 128#u8 = 0#u8 := by
      rw [hl] at hon
      simpa [lcdOn] using hon
    have hK' : offOk (regsW l0.blocks.regs q.addr v).lcdc (regsW l0.blocks.regs q.addr v).wx =
        true := by
      rw [r0]
      cases q with
      | scx => exact absurd rfl hq
      | wy => simpa [regsW] using hok
      | wx =>
        have : offOk c.1.ppu.core.lcdc v = true := by
          by_contra hf
          exact hK (by simp [KReg, hoff, hf])
        rw [← offOk_masked] at this
        rw [← hg]
        simpa [regsW, cerRegs] using this
    simp only [netPost, netPre, hl0, Bool.false_eq_true, ↓reduceIte, netRegW, hK'] at r3 ⊢
    cases q with
    | scx => exact absurd rfl hq
    | wy => simp [regN, r3, netRegs, regsW]
    | wx => simp [regN, r3, netRegs, regsW]
  · have hl0 : l0.on = true := by rw [n0, hl]
    have hne : c.1.ppu.core.lcdc &&& 128#u8 ≠ 0#u8 := by
      rw [hl] at hon
      simpa [lcdOn] using hon
    have hl3 : l3.on = true := by
      rw [netM_on h3]
      cases q <;> first | exact absurd rfl hq | simp [netPre, hl0, mcN, aheadOf, RegLatch.addr]
    simp only [netPre, hl0, ↓reduceIte] at r3
    cases q with
    | scx => exact absurd rfl hq
    | wy =>
      -- On, the byte the register had.
      have hv : v = l.1.blocks.regs.wy := by
        by_contra hf
        refine hK ?_
        have : v ≠ c.1.ppu.core.wy := by simpa [← hg, cerRegs] using hf
        simp [KReg, hne, this]
      have hr3 : l3.blocks.regs.wy = v := by rw [hv, r3, r0]
      simp [netPost, hl0, hl3, netRegW, netRegOn, netWith, regN, RegLatch.addr, hr3]
    | wx =>
      -- On, taken after the dots.
      have hx : offOk l3.blocks.regs.lcdc v = true := by
        by_contra hf
        refine hK ?_
        have : offOk c.1.ppu.core.lcdc v = false := by
          rw [← offOk_masked]
          simpa [r3, r0, ← hg, cerRegs] using hf
        simp [KReg, hne, this]
      simp [netPost, hl0, hl3, netRegW, netWx, netHeld, regN, RegLatch.addr, hx]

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
