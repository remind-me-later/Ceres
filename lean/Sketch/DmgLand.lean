import Sketch.DmgScanLcd

/-!
# A write that turns the objects off in an object's fetch

Ceres lands the CPU's write of LCDC up to two dots before the M-cycle's end
(`mapping-lcdc-write`), and a write that clears the objects' bit aborts the
object's fetch its loop is in (`Ppu::write_lcdc`). The netlist's latch takes
the write with the next M-cycle's first edge, and its sprite fetch runs on.
Between the two dots where ceres lands it (`cerLand`), the line stays related
(`land_steps`): the ghost lags (`CerFull.lag`), and follows the netlist's
fetch from there.

The netlist's line holds the CPU's byte in a register no dot reads (`regs`:
its dots take LCDC with their other inputs). Beside ceres's, landed, it is
the line with the register's bit clear (`netClr`), and a dot of the one is a
dot of the other (`netDDotR_reg`).
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.background.relation
open ceres_core.ppu.display.glue (loop_of dot_done cpu_registers_of oam_byte clear_objects
  clear_lands rests_in_loop registers kept_of)
open ceres_core.mode3 (slept)

/-! ### Bits -/

theorem u8_and_assoc (x a b : U8) : (x &&& a) &&& b = x &&& (a &&& b) := by
  apply U8.bv_eq_imp_eq; simp [BitVec.and_assoc]

theorem u8_and_zero (x : U8) : x &&& (~~~2#u8 &&& 2#u8) = 0#u8 := by
  apply U8.bv_eq_imp_eq; simp

/-- Clearing a clear bit leaves the byte. -/
theorem clear_same {x : U8} (h : x &&& 2#u8 = 0#u8) : x &&& ~~~2#u8 = x := by
  have e : ∀ y : BitVec 8, y &&& 2#8 = 0#8 → y &&& ~~~2#8 = y := by decide
  apply U8.bv_eq_imp_eq
  simpa using e x.bv (by simpa using congrArg U8.bv h)

/-- LCDC's bit is clear where the register's is cleared. -/
theorem clear_bit {p : ppu.Ppu} {regs : ppu.display.glue.CpuRegisters}
    (h : cpu_registers_of p = ok { regs with lcdc := regs.lcdc &&& ~~~2#u8 }) :
    p.core.lcdc &&& 2#u8 = 0#u8 := by
  simp only [cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift,
    ppu.LCDC_ON_B, Aeneas.Std.bind_ok, Result.ok.injEq] at h
  have e : p.core.lcdc &&& ~~~128#u8 = regs.lcdc &&& ~~~2#u8 :=
    congrArg ppu.display.glue.CpuRegisters.lcdc h
  have k := congrArg (· &&& 2#u8) e
  simp only [u8_and_assoc] at k
  rw [u8_and_zero, show ~~~128#u8 &&& 2#u8 = 2#u8 by decide] at k
  exact k

/-! ### The netlist's line, the register's bit clear -/

/-- The line with `b` for the CPU's registers. -/
def lineB (n : NetLine) (b : ppu.display.glue.CpuRegisters) : NetLine := { n with regs := b }

/-- The same with the LCD's switch. -/
def netB (n : NetLcdLine) (b : ppu.display.glue.CpuRegisters) : NetLcdLine := { n with blocks := lineB n.blocks b }

/-- The line with the objects' bit clear there. -/
def netClr (n : NetLcdLine) : NetLcdLine :=
  netB n { n.blocks.regs with lcdc := n.blocks.regs.lcdc &&& ~~~2#u8 }

theorem bind_of {α β} {x : Result α} {v : α} {f : α → Result β} {y : Result β}
    (hx : x = ok v) (h : f v = y) : (do let a ← x; f a) = y := by
  rw [hx, Aeneas.Std.bind_ok]; exact h

theorem lineDotDL_reg {n : NetLine} {i r o n'} (b : ppu.display.glue.CpuRegisters) (h : lineDotDL n i r = ok (o, n')) :
    lineDotDL (lineB n b) i r = ok (o, lineB n' b) := by
  unfold lineDotDL at h ⊢
  iterate 18
    obtain ⟨_, hx, h⟩ := bind_eq_ok h
    refine bind_of hx ?_
    clear hx
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  simp only [endLine, lineB]
  split <;> rfl

theorem offDot_reg {n : NetLine} {i n'} (b : ppu.display.glue.CpuRegisters) (h : offDot n i = ok n') :
    offDot (lineB n b) i = ok (lineB n' b) := by
  unfold offDot at h ⊢
  obtain ⟨⟨s, p⟩, hs, h⟩ := bind_eq_ok h
  obtain rfl := Result.ok_injective h
  exact bind_of hs rfl

theorem netLcdDotR_reg {n : NetLcdLine} {i r o n'} (b : ppu.display.glue.CpuRegisters) (h : netLcdDotR n i r = ok (o, n')) :
    netLcdDotR (netB n b) i r = ok (o, netB n' b) := by
  unfold netLcdDotR at h ⊢
  show (if i.1 && n.on then _ else _) = _
  split at h
  · rename_i hc
    rw [if_pos hc]
    obtain ⟨⟨o1, l⟩, hl, h⟩ := bind_eq_ok h
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    exact bind_of (lineDotDL_reg b hl) rfl
  · rename_i hc
    rw [if_neg hc]
    obtain ⟨l, hl, h⟩ := bind_eq_ok h
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    exact bind_of (offDot_reg b hl) rfl

theorem netLcdDot_reg {n : NetLcdLine} {i o n'} (b : ppu.display.glue.CpuRegisters) (h : netLcdDot n i = ok (o, n')) :
    netLcdDot (netB n b) i = ok (o, netB n' b) :=
  netLcdDotR_reg (r := false) b h

theorem netWrite_reg (n : NetLcdLine) (w : OamWr) (b : ppu.display.glue.CpuRegisters) :
    netWrite (netB n b) w = netB (netWrite n w) b := by
  unfold netWrite netWriteB netB lineB
  split_ifs <;> rfl

theorem netPut_reg (n : NetLcdLine) (w : Option OamWr) (b : ppu.display.glue.CpuRegisters) :
    netPut (netB n b) w = netB (netPut n w) b := by
  cases w with
  | none => rfl
  | some w => exact netWrite_reg n w b

theorem netFrees_reg (n : NetLcdLine) (i : LcdIn) (b : ppu.display.glue.CpuRegisters) :
    netFrees (netB n b) i = netFrees n i := rfl

/-- A dot of the netlist's line neither reads nor changes the register. -/
theorem netDDotR_reg {n : NetLcdLine} {x : DIn} {o n'} (b : ppu.display.glue.CpuRegisters)
    (h : netDDotR n x = ok (o, n')) : netDDotR (netB n b) x = ok (o, netB n' b) := by
  unfold netDDotR at h ⊢
  cases hx : x.1 with
  | none =>
    rw [hx] at h
    simp only at h ⊢
    unfold netWDot at h ⊢
    obtain ⟨⟨o1, n1⟩, h1, h⟩ := bind_eq_ok h
    rw [netLcdDot_reg b h1, Aeneas.Std.bind_ok]
    cases hw : x.2.1 with
    | none =>
      rw [hw] at h
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      rfl
    | some w =>
      rw [hw] at h
      simp only at h ⊢
      obtain ⟨f, hf, h⟩ := bind_eq_ok h
      rw [netFrees_reg, hf, Aeneas.Std.bind_ok]
      split at h
      · rename_i hc
        rw [if_pos hc, netWrite_reg]
        exact netLcdDot_reg b h
      · rename_i hc
        rw [if_neg hc]
        obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
        rfl
  | some w =>
    rw [hx] at h
    simp only at h ⊢
    rw [netPut_reg]
    exact netLcdDotR_reg b h

/-- Nor does it change the others. -/
theorem netDDotR_regs {n : NetLcdLine} {x : DIn} {o n'} (h : netDDotR n x = ok (o, n')) :
    n'.blocks.regs = n.blocks.regs := by
  have h1 := netDDotR_reg n.blocks.regs h
  rw [show netB n n.blocks.regs = n from rfl, h] at h1
  rw [(Prod.mk.inj (Result.ok_injective h1)).2]
  rfl

/-- So a dot of the line with the bit clear is one of the line itself. -/
theorem netDDotR_of_clr {n : NetLcdLine} {x : DIn} {o m}
    (h : netDDotR (netClr n) x = ok (o, m)) :
    ∃ n', netDDotR n x = ok (o, n') ∧ m = netClr n' := by
  have h1 := netDDotR_reg n.blocks.regs h
  have h2 := netDDotR_reg (netClr n).blocks.regs h
  have e : netB (netClr n) (netClr n).blocks.regs = netClr n := rfl
  rw [e, h] at h2
  refine ⟨netB m n.blocks.regs, h1, ?_⟩
  -- The dot leaves `m` the registers it had.
  exact (Prod.mk.inj (Result.ok_injective h2)).2

/-! ### Ceres's landing -/

/-- Ceres's bus lands the write to come, of `v` to LCDC, on an object's fetch: it
clears the objects' bit, and its bits 2 and 5 are as held (the others are the
closing write's known difference, `KReg`). -/
def Lands (c : CerFull) (v : U8) : Prop :=
  lcdOn c.ppu = true ∧ c.ppu.pace.state = .Mode3 ∧ c.ppu.mode3.run.fetching_object = true ∧
    c.ppu.core.lcdc &&& 2#u8 ≠ 0#u8 ∧
    v &&& 2#u8 = 0#u8 ∧ v &&& 36#u8 = c.ppu.core.lcdc &&& 36#u8

open Classical in
/-- Ceres between two dots as the write to come `v` lands, if it does: `early`,
before the M-cycle's third dot, or with the rest before its last
(`clear_objects`). The netlist's latch then trails it for that dot and the
M-cycle's others (`lag`). -/
noncomputable def cerLand (c : CerFull) (early : Bool) (v : U8) : Result CerFull :=
  if Lands c v then do
    let (p, _) ← clear_objects c.ppu early noInts
    let l ← land_abort c.loop early
    ok { c with ppu := p, loop := l, lag := if early then 2 else 1 }
  else ok c

/-- Where the line follows the landing: between two dots of mode 3, the ghost
at rest (`clearing_taken`) and the netlist done with the fetch before ceres's
loop reaches the window or the line's end (`abort_ok`). Landed with the rest,
not at position 0: there ceres's bus landed it early, with no fetch under way
yet, which kept the fetch off (`land_clear`'s doc). -/
def LandOk (n : NetLcdLine) (c : CerFull) (early : Bool) : Prop :=
  RLcd .mode3 n c ∧ (early = true ∨ c.ppu.mode3.run.bg.position ≠ 0#u8) ∧
    ∃ g g' l', related c.loop n.blocks.pipe g = ok true ∧
      clearing_taken c.loop n.blocks.pipe.scx g early = ok true ∧
      land_clear c.loop g early = ok (g', l') ∧ ghost.abort_ok l' g' = ok true

theorem land_related (kC : ceres_core.mode3.KaniFetchAborted) {l net g early g' l'}
    (hr : related l net g = ok true) (ht : clearing_taken l net.scx g early = ok true)
    (hl : land_clear l g early = ok (g', l')) (ha : ghost.abort_ok l' g' = ok true) :
    related l' net g' = ok true := by
  obtain ⟨m, h⟩ := kC l net g early
  unfold clearing_agrees at h
  simp only [hr, ht, hl, ha, Aeneas.Std.bind_ok, ↓reduceIte, Aeneas.Std.uncurry_apply_pair] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective h)
  exact hb

/-- The landed loop, and how far the netlist's latch lags. -/
theorem landed_of {l : Mode3Loop} {scx g early g' l'}
    (ht : clearing_taken l scx g early = ok true) (hl : land_clear l g early = ok (g', l')) :
    l.objects_enabled = true ∧ l.mode3.run.fetching_object = true ∧
      land_abort l early = ok l' ∧
      ceres_core.mode3.LagAt (if early then 2 else 1) g' := by
  unfold clearing_taken at ht
  obtain ⟨_, -, ht⟩ := bind_eq_ok ht
  obtain ⟨_, -, ht⟩ := bind_eq_ok ht
  obtain ⟨_, -, ht⟩ := bind_eq_ok ht
  simp only [Result.ok.injEq, Bool.and_eq_true] at ht
  have ho : l.objects_enabled = true := by tauto
  have hf : l.mode3.run.fetching_object = true := by tauto
  refine ⟨ho, hf, ?_⟩
  unfold land_clear at hl
  simp only [ho, hf, not_true_eq_false, decide_false, Bool.and_false, Bool.or_self,
    Bool.false_eq_true, ↓reduceIte] at hl
  obtain ⟨g1, hg, hl⟩ := bind_eq_ok hl
  obtain ⟨l1, hl1, hl⟩ := bind_eq_ok hl
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl)
  refine ⟨hl1, ?_⟩
  obtain ⟨i, hi, hg⟩ := bind_eq_ok hg
  unfold ghost.Ghost.landed at hg
  repeat (obtain ⟨_, -, hg⟩ := bind_eq_ok hg)
  obtain rfl := Result.ok_injective hg
  unfold ceres_core.mode3.LagAt
  cases early <;> simp only [Bool.false_eq_true, ↓reduceIte] at hi <;>
    obtain rfl := Result.ok_injective hi <;> simp

/-- In mode 3's own state the line is not drawn, so its loop is the PPU's. -/
theorem loop_undrawn {c : CerFull} (hi : CerInv (toLine c)) (hs : c.ppu.pace.state = .Mode3) :
    loop_of c.ppu = ok c.loop := by
  obtain ⟨hd, ⟨r, -, hf⟩, -⟩ := hi
  simp only [toLine] at hd hf
  obtain ⟨l, hl⟩ := dot_done_loop hd
  rw [hl] at hf
  have hp := (loop_of_pace hl).1
  suffices hcl : c.loop = l by rw [hcl]; exact hl
  unfold finish at hf
  obtain ⟨d, hdr, hf⟩ := bind_eq_ok hf
  cases d
  · simpa only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] using hf
  · simp only [↓reduceIte] at hf
    have hpl : l.pace = c.loop.pace := by
      unfold ppu.display.glue.line_done at hf
      obtain ⟨⟨_, _⟩, -, hf⟩ := bind_eq_ok hf
      repeat (obtain ⟨_, -, hf⟩ := bind_eq_ok hf)
      rw [Result.ok.injEq] at hf
      rw [← hf]
    rw [← hpl] at hdr
    unfold ppu.display.background.relation.drawn at hdr
    rw [hp, hs] at hdr
    simp at hdr

/-- And between two of its dots. -/
theorem rests_of_mode3 {p : ppu.Ppu} (hd : dot_done p = ok true) (hs : p.pace.state = .Mode3) :
    rests_in_loop p = ok true := by
  rcases dot_done_rests hd with h | h | h
  · rw [hs] at h; cases h
  · exact h
  · rcases first_dot_start h with h | h <;> rw [hs] at h <;> cases h

/-- What `clear_lands` gives where it holds. -/
theorem clear_lands_parts (kL : KaniClearLands) {p : ppu.Ppu} {l l' : Mode3Loop} {r early}
    (hl : loop_of p = ok l) (hd : dot_done p = ok true) (hs : p.pace.state = .Mode3)
    (ho : l.objects_enabled = true) (hf : l.mode3.run.fetching_object = true)
    (hb : length.within_budget l r = ok true) (hw : 1 ≤ (slept l).wait.val)
    (hst : 88 ≤ (slept l).cfl.val - (slept l).wait.val) (hla : land_abort l early = ok l') :
    ∃ p' i, clear_objects p early noInts = ok (p', i) ∧ loop_of p' = ok l' ∧
      length.within_budget l' r = ok true ∧
      (slept l').cfl.val - (slept l').wait.val = (slept l).cfl.val - (slept l).wait.val ∧
      dot_done p' = ok true ∧ rests_in_loop p' = ok true ∧
      ppu.display.glue.scan.line_of p' = ppu.display.glue.scan.line_of p ∧
      (∀ k, oam_byte p' k = oam_byte p k) ∧
      (∀ regs, cpu_registers_of p = ok regs →
        cpu_registers_of p' = ok { regs with lcdc := regs.lcdc &&& ~~~2#u8 }) ∧
      ppu.display.glue.latches_of p' = ppu.display.glue.latches_of p ∧ WyKept p p' := by
  have hr := rests_of_mode3 hd hs
  have key : ∀ k, ∃ p' i, clear_objects p early noInts = ok (p', i) ∧ loop_of p' = ok l' ∧
      length.within_budget l' r = ok true ∧
      (slept l').cfl.val - (slept l').wait.val = (slept l).cfl.val - (slept l).wait.val ∧
      dot_done p' = ok true ∧ rests_in_loop p' = ok true ∧
      ppu.display.glue.scan.line_of p' = ppu.display.glue.scan.line_of p ∧
      oam_byte p' k = oam_byte p k ∧
      (∀ regs, cpu_registers_of p = ok regs →
        cpu_registers_of p' = ok { regs with lcdc := regs.lcdc &&& ~~~2#u8 }) ∧
      ppu.display.glue.latches_of p' = ppu.display.glue.latches_of p ∧ WyKept p p' := by
    intro k
    obtain ⟨p2, h⟩ := kL p noInts r k early
    unfold clear_lands at h
    simp only [hl, hd, hr, ho, hf, hb, Aeneas.Std.bind_ok, Bool.and_self, ↓reduceIte] at h
    simp only [ceres_core.mode3.sleep_eq, Aeneas.Std.bind_ok] at h
    obtain ⟨run, hrun, h⟩ := bind_eq_ok h
    obtain ⟨start, hstart, h⟩ := bind_eq_ok h
    obtain ⟨least, hleast, h⟩ := bind_eq_ok h
    have hrv := ceres_core.mode3.i32_sub_val hrun
    have hlv := ceres_core.mode3.i32_sub_val hleast
    have hsv : start.val = 89 := by
      unfold length.START at hstart
      obtain ⟨m, hm, hstart⟩ := bind_eq_ok hstart
      have h1 := ceres_core.mode3.i32_add_val hm
      have h2 := ceres_core.mode3.i32_add_val hstart
      rw [h2, h1]
      simp [ppu.display.MODE2_LENGTH]
    have hn : ((slept l).wait < 1#i32 || run < least) = false := by
      rw [Bool.or_eq_false_iff, decide_eq_false_iff_not, decide_eq_false_iff_not]
      constructor <;> scalar_tac
    simp only [hn, Bool.false_eq_true, ↓reduceIte] at h
    obtain ⟨was, hwas, h⟩ := bind_eq_ok h
    simp only [lift, Aeneas.Std.bind_ok] at h
    obtain ⟨lt, hlt, h⟩ := bind_eq_ok h
    obtain ⟨dma, -, h⟩ := bind_eq_ok h
    obtain ⟨⟨p1, i1⟩, hc, h⟩ := bind_eq_ok h
    simp only [hla, Aeneas.Std.bind_ok, ceres_core.mode3.sleep_eq] at h
    obtain ⟨ml, hml, h⟩ := bind_eq_ok h
    obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
    obtain ⟨b4, hb4, h⟩ := bind_eq_ok h
    obtain ⟨i2, hi2, h⟩ := bind_eq_ok h
    obtain ⟨b5, hb5, h⟩ := bind_eq_ok h
    obtain ⟨b6, hb6, h⟩ := bind_eq_ok h
    obtain ⟨b7, hb7, h⟩ := bind_eq_ok h
    obtain ⟨b8, hb8, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
    obtain ⟨⟨⟨⟨⟨⟨⟨⟨rfl, rfl⟩, hi⟩, rfl⟩, rfl⟩, rfl⟩, rfl⟩, -⟩, rfl⟩ := h
    obtain ⟨w1, w2, w3, -⟩ := kept_of_eq hwas
    obtain ⟨u1, u2, u3, -⟩ := keeps_eq hb7
    refine ⟨p1, i1, hc, by rw [hml, same_eq hb3], hb4, ?_, hb5, hb6, u1.trans w1.symm,
      u2.trans w2.symm, ?_, latches_kept hlt hb8, wyKept_of hwas hb7⟩
    · have e2 := ceres_core.mode3.i32_sub_val hi2
      rw [← e2, ← hrv, hi]
    · intro regs hg
      rw [w3] at hg
      obtain rfl := Result.ok_injective hg
      simpa only [ppu.LCDC_OBJ_EN_B] using u3
  obtain ⟨p', i, hc, h1, h2, h3, h4, h5, h6, -, h8, h9⟩ := key 0#u8
  refine ⟨p', i, hc, h1, h2, h3, h4, h5, h6, fun k => ?_, h8, h9⟩
  obtain ⟨p2, i2, hc2, -, -, -, -, -, -, h7, -⟩ := key k
  obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hc.symm.trans hc2))
  exact h7

/-- Where the landing is not left out, it leaves the line related, the netlist's
with the register's bit clear. -/
-- @assumes mapping-lcdc-write
theorem land_steps (kC : ceres_core.mode3.KaniFetchAborted) (kL : KaniClearLands)
    {n : NetLcdLine} {c : CerFull} {early v} (hv : Lands c v) (h : LandOk n c early) :
    ∃ c', cerLand c early v = ok c' ∧ RLcd .mode3 (netClr n) c' ∧
      c'.ppu.core.lcdc &&& 2#u8 = 0#u8 := by
  obtain ⟨⟨hon, hrel, hidle, hf⟩, -, g, g', l', hr, ht, hl, ha⟩ := h
  have hr' := land_related kC hr ht hl ha
  obtain ⟨ho, hfe, hla, hlag⟩ := landed_of ht hl
  obtain ⟨hmh, -, hline, hly, hh, -, hiv, hoam, hrest⟩ := hf
  have hi := hiv (between_not_at (related_between hr))
  have hcl := loop_undrawn hi hv.2.1
  obtain ⟨hd, -, hbud, h7⟩ := hi
  obtain ⟨p', i, hc, k1, k2, k3, k4, k5, k6, k7, k8, -, k9⟩ :=
    clear_lands_parts kL hcl hd hv.2.1 ho hfe hbud (between_wait (related_between hr))
      (by have := hrest.2.1; omega) hla
  have hs' : p'.pace.state = .Mode3 := by
    have hp := (rests_parts k5 k1).1
    unfold ppu.display.glue.paced at hp
    revert hp
    cases p'.pace.state <;> simp
  have hfin : finish l' p'.core.d.current_line = ok l' := by
    unfold finish ppu.display.background.relation.drawn
    rw [(loop_of_pace k1).1, hs']
    simp
  have hx := k8 _ hoam.2.2.1
  have hrg : registers p' = ok ⟨p'.core.lcdc, p'.core.wy, p'.core.d.current_line,
      p'.core.d.ly_for_comparison⟩ := by
    simp [registers, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]
  refine ⟨{ c with ppu := p', loop := l', lag := if early then 2 else 1 }, ?_,
    ⟨hon, ⟨g', hr', hlag⟩, hidle, hmh, ?_, k6.trans hline, hly, ?_,
      fun h => absurd h (between_not_at (related_between hr')),
      fun _ => ⟨k4, ⟨_, hrg, hfin.trans k1.symm⟩, k2, h7⟩, ?_, hrest⟩, ?_⟩
  · unfold cerLand
    rw [if_pos hv, hc, Aeneas.Std.bind_ok]
    simp only [Aeneas.Std.uncurry_apply_pair, hla, Aeneas.Std.bind_ok]
  · show m3State p'.pace.state = true
    rw [hs']; rfl
  · show _ = 2 * ((slept l').cfl.val - (slept l').wait.val) - 13
    rw [k3]; exact hh
  · exact ⟨⟨fun k hk => (k7 _).trans (hoam.1.1 k hk), fun k hk => (k7 _).trans (hoam.1.2 k hk)⟩,
      fun k hk => ⟨(k7 _).trans (hoam.2.1 k hk).1, (k7 _).trans (hoam.2.1 k hk).2⟩, hx, k9.1 hoam.2.2.2⟩
  · exact clear_bit hx

/-! ### Between the M-cycle's dots -/

/-- The netlist's line beside ceres's: with the register's bit clear once
ceres has its own clear, though the netlist's write comes later. -/
def seenBy (n : NetLcdLine) (c : CerFull) : NetLcdLine :=
  if c.ppu.core.lcdc &&& 2#u8 = 0#u8 then netClr n else n

theorem seenBy_on (n : NetLcdLine) (c : CerFull) : (seenBy n c).on = n.on := by
  unfold seenBy; split <;> rfl

theorem seenBy_h (n : NetLcdLine) (c : CerFull) : (seenBy n c).blocks.h = n.blocks.h := by
  unfold seenBy; split <;> rfl

/-- The line in one of its phases, or in a scan a DMA has run in
(`DScanL`). -/
def LineRel (n : NetLcdLine) (c : CerFull) : Prop := (∃ k, RLcd k n c) ∨ DScanL n c

/-- Both sides hold the same registers. -/
theorem line_regs {l : NetLcdLine} {c : CerFull} (h : LineRel l c) :
    cpu_registers_of c.ppu = ok l.blocks.regs := by
  rcases h with ⟨k, hk⟩ | ⟨-, ⟨hg, -⟩⟩
  · cases k
    case off => exact hk.2.2.2.2.2.2.1
    case first => exact hk.2.2.2.2.2.2.2.2.1
    case scan => exact hk.2.2.2.2.2.2.2.2.2.2.1
    case start => exact hk.2.2.2.2.2.2.2.2.2.2.1.2.2.1
    case mode3 => exact hk.2.2.2.2.2.2.2.2.2.2.1.2.2.1
    case hblank => exact hk.2.2.2.2.2.2.2.2.1.2.2.1
    case vblank => exact hk.2.2.2.2.2.2.2.1.2.2.1
  · exact hg.2.2.2.2.2.2.2.2.2.1

/-- And ceres's WY match in the frame follows the line. -/
theorem line_wy_follows {l : NetLcdLine} {c : CerFull} (h : LineRel l c) :
    ppu.display.glue.wy.wy_follows c.ppu = ok true := by
  rcases h with ⟨k, hk⟩ | ⟨-, ⟨hg, -⟩⟩
  · cases k
    case off => exact hk.2.2.2.2.2.2.2
    case first => exact hk.2.2.2.2.2.2.2.2.2
    case scan => exact hk.2.2.2.2.2.2.2.2.2.2.2
    case start => exact hk.2.2.2.2.2.2.2.2.2.2.1.2.2.2
    case mode3 => exact hk.2.2.2.2.2.2.2.2.2.2.1.2.2.2
    case hblank => exact hk.2.2.2.2.2.2.2.2.1.2.2.2
    case vblank => exact hk.2.2.2.2.2.2.2.1.2.2.2
  · exact hg.2.2.2.2.2.2.2.2.2.2

/-- A mask of LCDC's bits but bit 7 is the register's on both sides. -/
theorem line_bits {l : NetLcdLine} {c : CerFull} (h : LineRel l c) (m : U8)
    (hm : ~~~128#u8 &&& m = m) : l.blocks.regs.lcdc &&& m = c.ppu.core.lcdc &&& m := by
  have hg := line_regs h
  simp only [cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift,
    ppu.LCDC_ON_B, Aeneas.Std.bind_ok, Result.ok.injEq] at hg
  rw [← hg]
  show (_ &&& ~~~128#u8) &&& m = _
  rw [u8_and_assoc, hm]

/-- Related lines hold the same bit. -/
theorem seenBy_rel {l : NetLcdLine} {c : CerFull} (h : LineRel l c) : seenBy l c = l := by
  unfold seenBy
  split
  · rename_i h2
    rw [← line_bits h 2#u8 (by decide)] at h2
    show netB l { l.blocks.regs with lcdc := l.blocks.regs.lcdc &&& ~~~2#u8 } = l
    rw [clear_same h2]
    rfl
  · rfl

/-- What the LCD off's relation needs of LCDC and WX (`ended_ready`): WX not
166, and at most 165 with the window on. -/
def offOk (lcdc wx : U8) : Bool :=
  wx != 166#u8 && (lcdc &&& 32#u8 == 0#u8 || wx ≤ 165#u8)

/-- The write to come, `v`, clears the bit and holds bits 2 and 5, the window as
the LCD off takes it: the netlist's line takes it as the dots are done, whatever
its own bit then. -/
def Clears (v : Option U8) (n : NetLcdLine) : Prop :=
  ∃ w, v = some w ∧ w &&& 2#u8 = 0#u8 ∧ w &&& 36#u8 = n.blocks.regs.lcdc &&& 36#u8 ∧
    offOk n.blocks.regs.lcdc n.blocks.regs.wx = true

/-- WX in the frame is as the LCD off takes it. -/
theorem in_frame_offOk {p : ppu.Ppu} {regs} (h : ppu.display.glue.in_frame p = ok true)
    (hg : cpu_registers_of p = ok regs) : offOk regs.lcdc regs.wx = true := by
  simp only [cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift,
    ppu.LCDC_ON_B, Aeneas.Std.bind_ok, Result.ok.injEq] at hg
  subst hg
  have e : (p.core.lcdc &&& ~~~128#u8) &&& 32#u8 = p.core.lcdc &&& 32#u8 := by
    rw [u8_and_assoc]; rfl
  unfold ppu.display.glue.in_frame at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift, Aeneas.Std.bind_ok,
    ppu.LCDC_WIN_EN_B, ppu.display.background.relation.LAST_WX] at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq, bne_iff_ne,
    ne_eq] at h
  unfold offOk
  simp only [e, Bool.and_eq_true, Bool.or_eq_true, bne_iff_ne, ne_eq, beq_iff_eq,
    decide_eq_true_eq]
  tauto

/-- The line's relation in an M-cycle, a write of `v` to LCDC to come (`none`: no
such write): the netlist's line as ceres's has it, the same but where the write
clears the bit. -/
def LandRel (v : Option U8) (n : NetLcdLine) (c : CerFull) : Prop :=
  LineRel (seenBy n c) c ∧ (seenBy n c = n ∨ Clears v n)

theorem LineRel.land {v : Option U8} {n : NetLcdLine} {c : CerFull} (h : LineRel n c) :
    LandRel v n c := by
  have e := seenBy_rel h
  exact ⟨by rw [e]; exact h, Or.inl e⟩

/-- A landing before a dot, if one comes: whether early, and the byte written. -/
abbrev LandIn := Option (Bool × U8)

/-- Ceres past it. -/
noncomputable def cerLandIn (c : CerFull) : LandIn → Result CerFull
  | none => ok c
  | some (early, v) => cerLand c early v

/-- A dot of ceres's, the write to come landing before it. -/
noncomputable def cerLDot (c : CerFull) (y : LandIn × CerDIn) : Result (Bool × CerFull) := do
  let c1 ← cerLandIn c y.1
  cerDDot c1 y.2

/-- A landing the line leaves out: one that aborts an object's fetch where the
netlist's outlasts what the relation follows, or where ceres's bus may have
landed the write before the fetch (`LandOk`). -/
-- @difference
def KLand (n : NetLcdLine) (c : CerFull) (y : LandIn) : Prop :=
  ∃ early v, y = some (early, v) ∧ Lands c v ∧ ¬ LandOk n c early

/-- The landing, where it is no known difference, keeps the line related. -/
theorem land_in (kC : ceres_core.mode3.KaniFetchAborted) (kL : KaniClearLands) {v : Option U8}
    {n : NetLcdLine} {c : CerFull} (h : LandRel v n c) {y : LandIn}
    (hy : ∀ early w, y = some (early, w) → v = some w) (hK : ¬ KLand n c y) :
    ∃ c', cerLandIn c y = ok c' ∧ LandRel v n c' := by
  cases hyc : y with
  | none => exact ⟨c, rfl, h⟩
  | some e =>
    obtain ⟨early, w⟩ := e
    by_cases hL : Lands c w
    · have hok : LandOk n c early := by
        by_contra hn
        exact hK ⟨early, w, hyc, hL, hn⟩
      obtain ⟨c', hc, hr, hb⟩ := land_steps kC kL hL hok
      have es : seenBy n c' = netClr n := by unfold seenBy; rw [if_pos hb]
      refine ⟨c', hc, by rw [es]; exact Or.inl ⟨_, hr⟩, Or.inr ⟨w, hy _ _ hyc, hL.2.2.2.2.1, ?_, ?_⟩⟩
      · rw [hL.2.2.2.2.2, line_bits (Or.inl ⟨_, hok.1⟩) 36#u8 (by decide)]
      · have hrl := hok.1
        obtain ⟨⟨-, -, -, -, -, -, -, -, -, hiv, -⟩, -, g, _, _, hg, -⟩ := hok
        exact in_frame_offOk (dot_done_parts (hiv (between_not_at (related_between hg))).1).1
          (line_regs (Or.inl ⟨_, hrl⟩))
    · exact ⟨c, by simp only [cerLandIn, cerLand, if_neg hL], h⟩

/-- A dot of the netlist's line as ceres's has it is one of the line itself. -/
theorem seenBy_dot {v : Option U8} {n : NetLcdLine} {c c' : CerFull} {x : DIn} {o m}
    (h : seenBy n c = n ∨ Clears v n) (hn : netDDotR (seenBy n c) x = ok (o, m))
    (hr : LineRel m c') :
    ∃ n', netDDotR n x = ok (o, n') ∧ LandRel v n' c' := by
  by_cases e : seenBy n c = n
  · rw [e] at hn
    exact ⟨m, hn, hr.land⟩
  · have hv := h.resolve_left e
    have ec : seenBy n c = netClr n := by
      unfold seenBy at e ⊢
      split at e
      · rename_i h2; rw [if_pos h2]
      · exact absurd rfl e
    rw [ec] at hn
    obtain ⟨n', hn', rfl⟩ := netDDotR_of_clr hn
    -- The dot leaves the registers.
    have hreg : n'.blocks.regs = n.blocks.regs := by
      exact netDDotR_regs hn'
    have hb : c'.ppu.core.lcdc &&& 2#u8 = 0#u8 := by
      rw [← line_bits hr 2#u8 (by decide)]
      show (_ &&& ~~~2#u8) &&& 2#u8 = _
      rw [u8_and_assoc]
      exact u8_and_zero _
    have es : seenBy n' c' = netClr n' := by unfold seenBy; rw [if_pos hb]
    refine ⟨n', hn', by rw [es]; exact hr, Or.inr ?_⟩
    obtain ⟨w, hw⟩ := hv
    exact ⟨w, by rw [hreg]; exact hw⟩

end ceres_core.sketch.dmg.line
