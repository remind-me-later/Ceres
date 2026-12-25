import Sketch.DmgProbe
import Sketch.DmgWyCeres
open Aeneas Aeneas.Std Result ControlFlow
/-!
# What the line holds between two M-cycles

Mode 3's start asks more of the line than its relation says (`StartHeld`,
`DmgStart.lean`). This is what the M-cycles keep of it (`LineHeld`), but for one
whose access writes a register the line drops (`KReg`), which the top theorem
names a known difference:

- `netSVF_regs`: the line's LCD and registers after an M-cycle.
- `regsAfter_offOk`: WX stays where the LCD off takes it.
- `dropsWrite_next`: a write the line drops is one from the state after the M-cycle
  too, so the difference shows where the write's own M-cycle starts.
- `ready_congr`, `kreg_congr`: the access counts as far as `aheadOf` has it,
  which is what the probe finds (`probe_is_next`).
- `LineHeld.step`: an M-cycle keeps it. `LineHeld.lcd_off`: what it asks with the
  LCD off, as at power-on.
- `busAhead_line`, `busAheadK_mono`: the line's M-cycle in the bus's, and the
  bus's known differences with the line's smaller ones.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue (CpuRegisters)
set_option autoImplicit false

/-! ### The registers over an M-cycle -/

/-- The registers after the next access's write, the LCD on or off then
(`netRegW`). -/
def regsAfter (on : Bool) (g : CpuRegisters) : Option (U16 × U8) → CpuRegisters
  | none => g
  | some (a, v) => if takes on g.lcdc g.wx a v then regsW g a v else g

theorem netRegW_regs (l : NetLcdLine) (w : Option (U16 × U8)) :
    (netRegW l w).blocks.regs = regsAfter l.on l.blocks.regs w := by
  rcases w with _ | ⟨a, v⟩
  · rfl
  · unfold netRegW netHeld netRegs regsAfter
    simp only
    split_ifs <;> rfl

theorem netRegW_on (l : NetLcdLine) (w : Option (U16 × U8)) : (netRegW l w).on = l.on := by
  rcases w with _ | ⟨a, v⟩
  · rfl
  · unfold netRegW netHeld netRegs
    simp only
    split_ifs <;> rfl

/-- The line's LCD and registers after the M-cycle. -/
theorem netSVF_regs {l l' : NetLcdLine × U8} {x : AccF} {a : Ahead} {p}
    (hn : netSVF l (x, a) = ok (p, l')) :
    l'.1.on = a.lcd.getD l.1.on ∧ l'.2 = a.scx.getD l.2 ∧
      l'.1.blocks.regs = regsAfter (l.1.on && a.lcd.getD true) l.1.blocks.regs a.regWrite := by
  unfold netSVF netSVD netSV at hn
  simp only at hn
  generalize dmaVramN l.1 (x l.1 a) = y at hn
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
  obtain ⟨e0, r0, n0⟩ := netVW_pipe h0
  have r3 := netM_regs h3
  have o3 := netM_on h3
  simp only [mcN, netPre_on, n0] at o3
  refine ⟨?_, rfl, ?_⟩
  · simp only [netPost]
    split_ifs
    · rw [netRegW_on, o3]
    · exact o3
  · cases hl : l.1.on
    · simp only [netPost, netPre, n0, hl, Bool.false_eq_true, ↓reduceIte, Bool.false_and] at r3 ⊢
      rw [r3, netRegW_regs, n0, hl, r0]
    · simp only [netPost, netPre, n0, hl, ↓reduceIte, Bool.true_and] at r3 ⊢
      rw [netRegW_regs, r3, r0, o3, hl]

/-! ### The writes the line drops -/

/-- `KReg` on the line's registers. -/
def DropsWrite (on : Bool) (g : CpuRegisters) (o : CpuOut) : Prop :=
  match o.1 with
  | some (.Write a v) =>
    takes (on && !(a == 65344#u16 && v &&& 128#u8 == 0#u8)) g.lcdc g.wx a v = false
  | _ => False

theorem kreg_line {l : NetLcdLine} {c : CerFull} (h : RM l c) (o : CpuOut) :
    KReg c.ppu.core o ↔ DropsWrite l.on l.blocks.regs o := by
  have hg := rm_regs h
  rw [cpu_registers_of_eq] at hg
  rw [← Result.ok_injective hg, ← rm_on h]
  obtain ⟨o1, b⟩ := o
  unfold KReg DropsWrite
  rcases o1 with _ | (_ | _ | ⟨a, v⟩) <;> try exact Iff.rfl
  simp only [cerRegs, takes_masked]
  rfl

theorem offOk_win {x y w : U8} (h : x &&& 32#u8 = y &&& 32#u8) : offOk x w = offOk y w := by
  unfold offOk; rw [h]

theorem mask_127 (z : U8) : (z &&& 127#u8) &&& 32#u8 = z &&& 32#u8 :=
  of_byte (f := fun z => (z &&& 127#8) &&& 32#8) (g := fun z => z &&& 32#8) (by decide) z

/-- The M-cycle keeps WX where the line held ready for mode 3 takes it. -/
theorem regsAfter_offOk {on : Bool} {g : CpuRegisters} (h : offOk g.lcdc g.wx = true) (w) :
    offOk (regsAfter on g w).lcdc (regsAfter on g w).wx = true := by
  rcases w with _ | ⟨a, v⟩
  · exact h
  unfold regsAfter
  dsimp only
  split_ifs with ht
  · unfold takes at ht
    unfold regsW
    split_ifs at ht ⊢ with h1 h2 h3 h4 h5 h6 h7 <;> first
      | exact h
      | exact ht
      | (simp only [Bool.and_eq_true] at ht; rw [offOk_win (mask_127 v)]; exact ht.1)
      | (exfalso; simp_all)
  · exact h

/-- What the line drops with the LCD off it drops with it on. -/
theorem takes_on {on : Bool} {x y : U8} {a : U16} {v : U8} (h : takes on x y a v = false) :
    takes true x y a v = false := by
  cases on
  · unfold takes at h ⊢
    split_ifs at h ⊢ <;> simp_all
  · exact h

/-- A write the line drops, it drops from the state after the M-cycle too: the
registers it would change are as they were. -/
theorem dropsWrite_next {on : Bool} {g : CpuRegisters} {o : CpuOut} (h : DropsWrite on g o) :
    DropsWrite ((aheadOf o).lcd.getD on)
      (regsAfter (on && (aheadOf o).lcd.getD true) g (aheadOf o).regWrite) o := by
  obtain ⟨o1, b⟩ := o
  rcases o1 with _ | (_ | _ | ⟨a, v⟩) <;> try exact h
  unfold DropsWrite at h ⊢
  simp only at h ⊢
  by_cases h1 : a = 65344#u16
  · subst h1
    have ha : (aheadOf (some (.Write 65344#u16 v), b)) =
        ⟨some (v &&& 128#u8 != 0#u8), none, some (65344#u16, v)⟩ := by simp [aheadOf]
    rw [ha]
    have e : (v &&& 128#u8 != 0#u8) = !(v &&& 128#u8 == 0#u8) := rfl
    simp only [Option.getD_some, beq_self_eq_true, Bool.true_and, e] at h ⊢
    simp only [regsAfter, h, Bool.false_eq_true, ↓reduceIte]
    cases hb : v &&& 128#u8 == 0#u8
    · rw [hb] at h
      simpa using takes_on h
    · rw [hb] at h
      simpa using h
  by_cases h3 : a = 65355#u16
  · subst h3
    have ha : (aheadOf (some (.Write 65355#u16 v), b)) = ⟨none, none, some (65355#u16, v)⟩ := by
      simp [aheadOf]
    rw [ha]
    have e : ((65355#u16 : U16) == 65344#u16) = false := by decide
    simp only [e, Bool.false_and, Bool.not_false, Bool.and_true, Option.getD_none] at h ⊢
    simp only [regsAfter, h, Bool.false_eq_true, ↓reduceIte]
  · simp [takes, h1, h3] at h

/-! ### What the line holds between two M-cycles -/

/-- A register's latch is ready for an access as `aheadOf` has it. -/
theorem ready_congr {q : RegLatch} {o o' : CpuOut} (h : aheadOf o = aheadOf o') {s : U8}
    {p : ceres_netlist.render_edge.NetPipeline} (hr : Ready q o.1 s p) : Ready q o'.1 s p := by
  have key : ∀ (r : RegLatch) v, o.1 = some (.Write r.addr v) ↔ o'.1 = some (.Write r.addr v) := by
    have one : ∀ (a b : CpuOut), aheadOf a = aheadOf b → ∀ (r : RegLatch) v,
        a.1 = some (.Write r.addr v) → b.1 = some (.Write r.addr v) := by
      rintro ⟨a1, a2⟩ ⟨b1, b2⟩ hab r v ha
      simp only at ha ⊢
      subst ha
      have h1 := congrArg Ahead.scx hab
      have h2 := congrArg Ahead.regWrite hab
      rcases b1 with _ | (_ | _ | ⟨c, w⟩) <;> cases r <;>
        simp [aheadOf, Ahead.hold, RegLatch.addr, isReg] at h1 h2 ⊢
      · exact ⟨h1.1, h1.2.symm⟩
      · exact ⟨h2.2.1.symm, h2.2.2.symm⟩
      · exact ⟨h2.2.1.symm, h2.2.2.symm⟩
    exact fun r v => ⟨one _ _ h r v, one _ _ h.symm r v⟩
  exact ⟨hr.reset, hr.strobe, fun r ha => (hr.addr r ha).imp fun v => (key r v).1,
    hr.latch.imp_left fun ⟨v, hv⟩ => ⟨v, (key q v).1 hv⟩, fun v hv => hr.writes v ((key q v).2 hv)⟩

/-- And so is the write the line drops. -/
theorem kreg_congr {o o' : CpuOut} (h : aheadOf o = aheadOf o') {p : ppu.PpuCore} (hk : KReg p o) :
    KReg p o' := by
  obtain ⟨o1, b⟩ := o
  obtain ⟨o1', b'⟩ := o'
  rcases o1 with _ | (_ | _ | ⟨a, v⟩) <;> try exact hk.elim
  have ha : a = 65344#u16 ∨ a = 65355#u16 := by
    by_contra hc
    push_neg at hc
    simp [KReg, takes, hc.1, hc.2] at hk
  have h2 := congrArg Ahead.regWrite h
  have hw : (aheadOf (some (.Write a v), b)).regWrite = some (a, v) := by
    rcases ha with rfl | rfl <;> simp [aheadOf]
  rw [hw] at h2
  have he : o1' = some (.Write a v) := by
    rcases o1' with _ | (_ | _ | ⟨c, w⟩) <;> simp [aheadOf, Ahead.hold] at h2 ⊢
    exact ⟨h2.2.1.symm, h2.2.2.symm⟩
  subst he
  exact hk

/-- What the line holds between two M-cycles, the CPU's access `o` the next one's:
the registers' latches at their bytes, or ready to take the access's; WX where the
line held ready for mode 3 takes it; the netlist's match of WY as the line's timing
has it, ceres's following it (`wy_follows`), and in mode 3 none left out; and where
mode 3 may start, ceres's mixer at the line's SCX. -/
structure LineHeld (o : Option sm83.relation.Access) (l : NetLcdLine × U8) (c : CerFull × U8) :
    Prop where
  bus : HeldRegs o l
  off : offOk l.1.blocks.regs.lcdc l.1.blocks.regs.wx = true
  wy : WyL l.1
  follow : ppu.display.glue.wy.wy_follows c.1.ppu ⟨l.1.blocks.pipe.wy_latch, 0#u8⟩ = ok true
  hit : HitHeld l.1 c.1
  mixer : MayStart l.1 → c.1.ppu.core.mixer_scx = l.2

theorem LineHeld.start {o : Option sm83.relation.Access} {l : NetLcdLine × U8} {c : CerFull × U8}
    (h : LineHeld o l c) (hm : MayStart l.1) : StartHeld o l c.1 :=
  ⟨h.bus, h.off, h.wy, h.follow, h.hit, h.mixer hm⟩

/-- Where mode 3 may start in the M-cycle ceres's PPU is not in it yet. -/
theorem may_start_not_m3 {l : NetLcdLine} {c : CerFull} (hr : RM l c) (h : MayStart l) :
    (!inScan c.mh && m3State c.ppu.pace.state) = false := by
  obtain ⟨hon, h161⟩ := h
  have scan : c.mh = l.blocks.h → (!inScan c.mh && m3State c.ppu.pace.state) = false := by
    intro e
    simp [inScan, e, h161]
  rcases hr.1 with ⟨k, hk⟩ | ⟨-, ⟨-, -, hmh, -⟩, -⟩
  · cases k with
    | off => exact absurd hk.1 (by simp [hon])
    | first => exact scan hk.2.2.1
    | scan => exact scan (scan_mh hk.2).symm
    | start => have := (rl_m3_phase (Or.inl rfl) hk.2).2.1; omega
    | mode3 => have := (rl_m3_phase (Or.inr rfl) hk.2).2.1; omega
    | hblank => simp [hblank_not_m3 hk.2.2.2.2.1]
    | vblank => simp [rl_rest_phase (Or.inr rfl) hk.2]
  · exact scan (IScalar.eq_of_val_eq hmh)

/-- An M-cycle that writes no register the line drops keeps it, for the access
found. -/
theorem LineHeld.step
    (hL : LineDot) (kc : LineKani) (kW : KaniWyEdge) (kr : KaniWyReset) {l l' : NetLcdLine × U8}
    {c c' : CerFull × U8} {x : AccF} {y : (CerLineAcc × VAcc) × Option U16}
    {o : Option sm83.relation.Access} {o' : CpuOut} {p q} (h : LineHeld o l c) (hr : RSV l c)
    (hx : (x l.1 (aheadOf o')).1.1.free = freeAt o l.1 (aheadOf o'))
    (hn : netSVF l (x, aheadOf o') = ok (p, l')) (hc : cerSVD c (y, aheadOf o') = ok (q, c'))
    (hr' : RSV l' c') (hK : ¬ KReg c'.1.ppu.core o') (hxy : RAccF x y)
    (hKL : ¬ KSVF l c (x, aheadOf o') (y, aheadOf o')) : LineHeld o'.1 l' c' := by
  obtain ⟨n1, -, n3⟩ := netSVF_regs hn
  have hK' : ¬ KReg c.1.ppu.core o' := fun hk => hK <| (kreg_line hr'.1.1 o').2 <| by
    rw [n1, n3]
    exact dropsWrite_next ((kreg_line hr.1.1 o').1 hk)
  obtain ⟨hw, hlt⟩ := netSVF_wy kW kr h.wy hr.1.1.2 (h.bus .wy) hx hn
  obtain ⟨hf, hh⟩ := follow_svf hL kc hr ⟨hxy, rfl⟩ hKL hn hc h.wy hw h.follow hlt hr'
  refine ⟨h.bus.step hr hx hn hK', by rw [n3]; exact regsAfter_offOk h.off _,
    hw, hf, hh, fun hs => ?_⟩
  unfold cerSVD at hc
  obtain ⟨y1, -, hc⟩ := bind_eq_ok hc
  unfold cerSV at hc
  obtain ⟨c0, -, hc⟩ := bind_eq_ok hc
  obtain ⟨⟨o1, c1⟩, h1, hc⟩ := bind_eq_ok hc
  obtain ⟨_, -, hc⟩ := bind_eq_ok hc
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
  unfold cerS at h1
  obtain ⟨c2, -, h1⟩ := bind_eq_ok h1
  obtain ⟨⟨o2, c3⟩, -, h1⟩ := bind_eq_ok h1
  obtain ⟨c4, -, h1⟩ := bind_eq_ok h1
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
  have hm := may_start_not_m3 hr'.1.1 hs
  have hl : l'.2 = _ := hr'.1.2
  rw [hl]
  simp only at hm ⊢
  unfold cerMixer at hm ⊢
  split_ifs at hm ⊢ with h4
  · rw [h4] at hm; cases hm
  · rfl

/-- With the LCD off, what the line holds is that the latches are at the
registers, the bus is on none of them, no line has matched WY on either side, and WX
is one the LCD off takes: what the run from power-on checks (`power_on.rs`). -/
theorem LineHeld.lcd_off {o : Option sm83.relation.Access} {l : NetLcdLine × U8} {c : CerFull × U8}
    (hoff : l.1.on = false) (hr : l.1.blocks.pipe.inputs.hard_reset = false)
    (hs : l.1.blocks.pipe.inputs.cpu_wr_sync = false)
    (ha : ∀ q : RegLatch, l.1.blocks.pipe.inputs.addr ≠ q.addr)
    (hq : ∀ q : RegLatch, q.get l.1.blocks.pipe = regN l q)
    (ho : ∀ (q : RegLatch) v, o ≠ some (.Write q.addr v))
    (hsary : l.1.blocks.pipe.sary = false) (hwy : l.1.blocks.pipe.wy_latch = false)
    (hwx : offOk l.1.blocks.regs.lcdc l.1.blocks.regs.wx = true)
    (hst : c.1.ppu.pace.state = .LcdOn)
    (hf : ppu.display.glue.wy.wy_follows c.1.ppu unmatchedB = ok true) : LineHeld o l c where
  bus q := ⟨hr, hs, fun r h => absurd h (ha r), Or.inr (hq q), fun v h => absurd h (ho q v)⟩
  off := hwx
  wy := by simp [WyL, hoff, hsary, hwy]
  follow := by rw [hwy]; exact hf
  hit h := by rw [hst] at h; cases h
  mixer h := absurd h.1 (by simp [hoff])

/-! ### The line in the bus's M-cycle -/

section
variable {Ls Ms Ps Bs Js As Lk Acc MO DI Seen BO JO AO X : Type}

/-- The line's M-cycle in the bus's: on the access, the memory's answer (`mo`) and
the next access's registers. -/
theorem busAhead_line {locks : Ls → Lk}
    {line : Ls → DI × Ahead → Result ((List Bool × Option U8) × Ls)}
    {lineAcc : Acc × MO → DI} {mem : Ms → Acc × Lk → Result (MO × Ms)}
    {per : Ps → Acc × List (List Bool) → Result (Seen × Ps)}
    {side : Bs → Acc → Result (BO × Bs)} {joy : Js → Acc × X → Result (JO × Js)}
    {apu : As → Acc → Result (AO × As)} {s s'} {i : Acc} {a : Ahead} {x : X} {o}
    (h : busAhead locks line lineAcc mem per side joy apu s ((i, a), x) = ok (o, s')) :
    ∃ mo m' p, mem s.1.1.1.1.2 (i, locks s.1.1.1.1.1) = ok (mo, m') ∧
      line s.1.1.1.1.1 (lineAcc (i, mo), a) = ok (p, s'.1.1.1.1.1) := by
  unfold busAhead bus ppu video at h
  obtain ⟨⟨_, _⟩, h1, h⟩ := bind_eq_ok h
  obtain ⟨⟨_, _⟩, -, h⟩ := bind_eq_ok h
  cases Result.ok_injective h
  obtain ⟨⟨_, _⟩, h2, h1⟩ := bind_eq_ok h1
  obtain ⟨⟨_, _⟩, -, h1⟩ := bind_eq_ok h1
  cases Result.ok_injective h1
  obtain ⟨⟨_, _⟩, h3, h2⟩ := bind_eq_ok h2
  obtain ⟨⟨_, _⟩, -, h2⟩ := bind_eq_ok h2
  cases Result.ok_injective h2
  obtain ⟨⟨_, _⟩, h4, h3⟩ := bind_eq_ok h3
  obtain ⟨⟨_, _⟩, -, h3⟩ := bind_eq_ok h3
  cases Result.ok_injective h3
  unfold feedback at h4
  obtain ⟨⟨mo, _⟩, hm, h4⟩ := bind_eq_ok h4
  obtain ⟨⟨_, _⟩, h5, h4⟩ := bind_eq_ok h4
  cases Result.ok_injective h4
  simp only [iterate] at h5
  obtain ⟨⟨p, _⟩, h6, h5⟩ := bind_eq_ok h5
  obtain ⟨⟨_, _⟩, h7, h5⟩ := bind_eq_ok h5
  cases Result.ok_injective h7
  cases Result.ok_injective h5
  exact ⟨mo, _, p, hm, h6⟩
end

section
variable {Ln Lc Mn Mc Pn Pc Bn Bc Jn Jc An Ac Lk AccN AccC MON MOC DIn DIc SeenN SeenC
  BON BOC JON JOC X : Type}

/-- The bus's known differences with the line's smaller ones, where the line's
are, on the memory's answers to related accesses. -/
theorem busAheadK_mono {locksN : Ln → Lk} {locksC : Lc → Lk}
    {lineN : Ln → DIn × Ahead → Result ((List Bool × Option U8) × Ln)}
    {lineC : Lc → DIc × Ahead → Result ((List Bool × Option U8) × Lc)}
    {accN : AccN × MON → DIn} {accC : AccC × MOC → DIc}
    {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
    {perN : Pn → AccN × List (List Bool) → Result (SeenN × Pn)}
    {perC : Pc → AccC × List (List Bool) → Result (SeenC × Pc)}
    {sideN : Bn → AccN → Result (BON × Bn)} {sideC : Bc → AccC → Result (BOC × Bc)}
    {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
    {KLine KLine' : Ln → Lc → DIn × Ahead → DIc × Ahead → Prop}
    {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop}
    {KP : Pn → Pc → AccN × List (List Bool) → AccC × List (List Bool) → Prop}
    {KBus : Bn → Bc → AccN → AccC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop}
    {KApu : An → Ac → AccN → AccC → Prop}
    {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop} {RMem : Mn → Mc → Prop}
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RMem) {s t}
    {i : AccN} {j : AccC} {a b : Ahead} {x y : X}
    (hm : RMem s.1.1.1.1.2 t.1.1.1.1.2) (hi : RAcc i j)
    (hl : locksN s.1.1.1.1.1 = locksC t.1.1.1.1.1)
    (hK : ∀ mo mo', RMO mo mo' →
      KLine s.1.1.1.1.1 t.1.1.1.1.1 (accN (i, mo), a) (accC (j, mo'), b) →
      KLine' s.1.1.1.1.1 t.1.1.1.1.1 (accN (i, mo), a) (accC (j, mo'), b))
    (h : busAheadK locksN locksC lineN lineC accN accC memN memC perN perC sideN sideC joyN joyC
      KLine KMem KP KBus KJoy KApu s t ((i, a), x) ((j, b), y)) :
    busAheadK locksN locksC lineN lineC accN accC memN memC perN perC sideN sideC joyN joyC
      KLine' KMem KP KBus KJoy KApu s t ((i, a), x) ((j, b), y) := by
  refine h.imp_left fun h => h.imp_left fun h => h.imp_left fun h => h.imp_left ?_
  rintro (h | ⟨mo, m', mo', m1, h1, h2, h⟩)
  · exact Or.inl h
  rcases hMem _ _ hm (i, locksN s.1.1.1.1.1) (j, locksC t.1.1.1.1.1) ⟨hi, hl⟩ with
    k | ⟨o, n1, p, c1, e1, e2, hR, -⟩
  · exact Or.inl k
  cases Result.ok_injective (h1.symm.trans e1)
  cases Result.ok_injective (h2.symm.trans e2)
  refine Or.inr ⟨_, _, _, _, h1, h2, ?_⟩
  rcases h with h | ⟨_, _, _, _, -, -, h⟩
  · exact Or.inl (hK _ _ hR h)
  · exact h.elim

/-- Where the bus's M-cycle is no known difference, the memory's answers are alike
and the line's M-cycle on them is none either. -/
theorem busAhead_not {locksN : Ln → Lk} {locksC : Lc → Lk}
    {lineN : Ln → DIn × Ahead → Result ((List Bool × Option U8) × Ln)}
    {lineC : Lc → DIc × Ahead → Result ((List Bool × Option U8) × Lc)}
    {accN : AccN × MON → DIn} {accC : AccC × MOC → DIc}
    {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
    {perN : Pn → AccN × List (List Bool) → Result (SeenN × Pn)}
    {perC : Pc → AccC × List (List Bool) → Result (SeenC × Pc)}
    {sideN : Bn → AccN → Result (BON × Bn)} {sideC : Bc → AccC → Result (BOC × Bc)}
    {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
    {KLine : Ln → Lc → DIn × Ahead → DIc × Ahead → Prop}
    {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop}
    {KP : Pn → Pc → AccN × List (List Bool) → AccC × List (List Bool) → Prop}
    {KBus : Bn → Bc → AccN → AccC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop}
    {KApu : An → Ac → AccN → AccC → Prop}
    {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop} {RMem : Mn → Mc → Prop}
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RMem) {s t}
    {i : AccN} {j : AccC} {a b : Ahead} {x y : X}
    (hm : RMem s.1.1.1.1.2 t.1.1.1.1.2) (hi : RAcc i j)
    (hl : locksN s.1.1.1.1.1 = locksC t.1.1.1.1.1)
    (h : ¬ busAheadK locksN locksC lineN lineC accN accC memN memC perN perC sideN sideC joyN joyC
      KLine KMem KP KBus KJoy KApu s t ((i, a), x) ((j, b), y)) {mo m' mo' m1}
    (h1 : memN s.1.1.1.1.2 (i, locksN s.1.1.1.1.1) = ok (mo, m'))
    (h2 : memC t.1.1.1.1.2 (j, locksC t.1.1.1.1.1) = ok (mo', m1)) :
    RMO mo mo' ∧
      ¬ KLine s.1.1.1.1.1 t.1.1.1.1.1 (accN (i, mo), a) (accC (j, mo'), b) := by
  refine ⟨?_, fun hk => h (Or.inl (Or.inl (Or.inl (Or.inl
    (Or.inr ⟨_, _, _, _, h1, h2, Or.inl hk⟩)))))⟩
  rcases hMem _ _ hm (i, locksN s.1.1.1.1.1) (j, locksC t.1.1.1.1.1) ⟨hi, hl⟩ with
    k | ⟨o, n1, p, c1, e1, e2, hR, -⟩
  · exact absurd (Or.inl (Or.inl (Or.inl (Or.inl (Or.inl k))))) h
  cases Result.ok_injective (h1.symm.trans e1)
  cases Result.ok_injective (h2.symm.trans e2)
  exact hR
end

end ceres_core.sketch.dmg.line
