import Sketch.DmgRegs
open Aeneas Aeneas.Std Result
open ceres_core
open ceres_core.linedot (NetLine)
open ceres_core.bisim (bind_eq_ok)
open ceres_core.glue (lcdOn)
open ceres_core.sketch.dmg ceres_core.sketch.dmg.line

/-!
# The line's registers written with the LCD off

With the LCD off nothing runs, so the CPU's write of LCDC's bits 1, 2 and 5
(the objects, their size, the window), WY or WX is free but for what the LCD
off's relation holds of ceres's PPU: WX not 166, and at most 165 with the
window on (`ended_ready`, `offOk`). Such a write keeps the relation
(`rlcd_off_regW`): ceres's own (`cerOffW`: `Ppu::write_lcdc` with bit 7 as
held, `Ppu::write_wy`, `PpuCore::write_wx`) changes only the registers, their
CGB copies, the object fetch's size and the WY check it schedules
(`ppuOff`), none of which `off_at` reads but WX and the window's bit; the
netlist's (`netRegs`) sets render's registers, the line's object size and the
pipeline's WY and WX latches, which the reset's shape (`reset_rest`) leaves
alone.

`netRegW` and `cerRegW` take the write with the LCD on as `DmgRegs.lean` does
(`netRegOn`), and with it off as here; the line's M-cycle applies it before
its dots with the LCD off, so the write turning the LCD on carries its other
bits into the first dot (`netPre`, `DmgOamRead.lean`).
-/

namespace ceres_core.sketch.dmg.line

/-- Ceres's PPU with what `Held` holds, WY and WX. -/
def ppuOff (p : ppu.Ppu) (w : Held) (wy wx : U8) : ppu.Ppu :=
  ppuWith { p with core := { p.core with wy := wy, wx := wx } } w

/-- None of it is mode 3's, nor its pending writes. -/
theorem mode3_off (p : ppu.Ppu) (w : Held) (wy wx : U8) :
    ppu.display.glue.mode3_of (ppuOff p w wy wx) = ppu.display.glue.mode3_of p := by
  simp only [ppu.display.glue.mode3_of, ppuOff, ppuWith,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]

theorem line_ready_off (p : ppu.Ppu) (w : Held) (wy wx : U8)
    (h : ppu.display.glue.scan.line_ready p = ok true) (hx : offOk w.lcdc wx = true) :
    ppu.display.glue.scan.line_ready (ppuOff p w wy wx) = ok true := by
  unfold ppu.display.glue.scan.line_ready ppu.display.glue.scan.ended_ready at h ⊢
  rw [mode3_off]
  obtain ⟨m, hm, h⟩ := bind_eq_ok h
  rw [hm, bind_ok] at h ⊢
  dsimp only [ppuOff, ppuWith, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift] at h ⊢
  simp only [bind_ok] at h ⊢
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨i, hi, hb⟩ := bind_eq_ok hb
  obtain ⟨s, hs, hb⟩ := bind_eq_ok hb
  rw [hi, hs]
  simp only [bind_ok]
  replace hb := Result.ok_injective hb
  replace h := Result.ok_injective h
  subst hb
  apply congrArg ok
  simp only [offOk, Bool.and_eq_true, bne_iff_ne, ne_eq, Bool.or_eq_true, beq_iff_eq,
    decide_eq_true_eq, ppu.LCDC_WIN_EN_B, ppu.display.background.relation.LAST_WX] at hx h ⊢
  simp_all

/-- With the LCD off, ceres's PPU is a DMG's at `LcdOn`, holds the line
ready, fetches no object and has its LCD timing off. -/
theorem off_at_parts {p : ppu.Ppu} (h : ppu.display.glue.lcd.off_at p = ok true) :
    p.pace.state = .LcdOn ∧ ppu.display.glue.scan.line_ready p = ok true ∧
      p.mode3.run.fetching_object = false ∧ p.core.d.timing.is_on = ok false ∧
      p.core.model = .DmgB := by
  unfold ppu.display.glue.lcd.off_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨b0, hdf, h⟩ := bind_eq_ok h
  obtain ⟨⟨st, b1⟩, hm, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨m, hm0, h⟩ := bind_eq_ok h
  obtain ⟨b3, h3, h⟩ := bind_eq_ok h
  obtain ⟨b4, h4, h⟩ := bind_eq_ok h
  obtain ⟨b5, h5, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  have hb0 : b0 = true := by tauto
  have hb1 : b1 = true := by tauto
  have hb3 : b3 = false := by simp_all
  have hb4 : b4 = false := by simp_all
  have hb5 : b5 = true := by tauto
  subst hb0 hb1 hb3 hb4 hb5
  have hs : p.pace.state = .LcdOn ∧ st = .LcdOn := by
    generalize hq : p.pace.state = q at hm
    cases q <;> simp only [Result.ok.injEq, Prod.mk.injEq, reduceCtorEq, and_false, and_true] at hm
    exact ⟨rfl, hm.symm⟩
  obtain ⟨hs, rfl⟩ := hs
  have hmod : p.core.model = .DmgB := by
    unfold ppu.display.glue.lcd.dmg_frame at hdf
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hdf
    obtain ⟨bm, hbm, hdf⟩ := bind_eq_ok hdf
    obtain ⟨_, -, hdf⟩ := bind_eq_ok hdf
    simp only [Result.ok.injEq, Bool.and_eq_true] at hdf
    have : bm = true := by tauto
    subst this
    revert hbm
    generalize p.core.model = m
    cases m <;> simp [Model.Insts.CoreCmpPartialEqModel.eq, Model.read_discriminant]
  refine ⟨hs, ?_, ?_, h4, hmod⟩
  · rw [← h5, ← hs]
  · rw [← ceres_core.glue.mode3_of_fetching hm0]
    simpa [ppu.display.Mode3Run.impl.fetching_object] using h3

theorem off_at_off (p : ppu.Ppu) (w : Held) (wy wx : U8)
    (hs : p.pace.state = .LcdOn)
    (h7 : w.lcdc &&& 128#u8 = p.core.lcdc &&& 128#u8)
    (hl : ppu.display.glue.scan.line_ready (ppuOff p w wy wx) =
      ppu.display.glue.scan.line_ready p) :
    ppu.display.glue.lcd.off_at (ppuOff p w wy wx) = ppu.display.glue.lcd.off_at p := by
  have hs' : (ppuOff p w wy wx).pace.state = .LcdOn := hs
  have e1 : { ppuOff p w wy wx with
      pace := { (ppuOff p w wy wx).pace with state := .LcdOn } } = ppuOff p w wy wx := by
    rw [← hs']
  have e2 : { p with pace := { p.pace with state := .LcdOn } } = p := by rw [← hs]
  have hl' : ppu.display.glue.scan.line_ready { ppuOff p w wy wx with
      pace := { (ppuOff p w wy wx).pace with state := .LcdOn } } =
      ppu.display.glue.scan.line_ready { p with pace := { p.pace with state := .LcdOn } } := by
    rw [e1, e2, hl]
  unfold ppu.display.glue.lcd.off_at
  rw [hs, hs']
  simp only [bind_ok, uncurry_apply_pair]
  dsimp only at hl' ⊢
  rw [hl']
  simp only [ppuOff]
  blind
  simp only [ppu.LCDC_ON_B, h7, ppu.display.Mode3Run.impl.fetching_object]
  rfl

/-- Out of mode 3, a write of LCDC turns no objects on for its loop. -/
theorem note_idle (q : ppu.Ppu) (val : U8) (hs : q.pace.state = .LcdOn) :
    ppu.display.objects.Ppu.note_objects_turned_on q val = ok q := by
  obtain ⟨hw, ehw⟩ : ∃ b, ppu.display.PpuCore.is_cgb_hardware q.core = ok b := by
    unfold ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    cases q.core.model <;> exact ⟨_, rfl⟩
  unfold ppu.display.objects.Ppu.note_objects_turned_on
  simp only [Aeneas.Std.bind_ok, lift, hs, ehw]
  split_ifs <;> simp_all [← hs]

/-- A DMG's write of LCDC with the LCD off and left off, fetching no object,
changes only what `Held` holds. -/
theorem write_lcdc_off (p : ppu.Ppu) (val : U8) (ints : interrupts.Interrupts)
    (hoff : p.core.lcdc &&& 128#u8 = 0#u8) (h7 : val &&& 128#u8 = 0#u8)
    (hs : p.pace.state = .LcdOn) (hf : p.mode3.run.fetching_object = false)
    (hm : p.core.model = .DmgB) :
    ∃ w : Held, w.lcdc = val ∧ w.scy = p.core.scy ∧ w.bgp = p.core.bgp ∧
      w.obp0 = p.core.obp0 ∧ w.obp1 = p.core.obp1 ∧
      ppu.Ppu.write_lcdc p val ints = ok (ppuWith p w, ints) := by
  have ehw : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    unfold ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    rw [hm]
  have em : Model.is_cgb_hardware p.core.model = ok false := by
    simpa [ppu.display.PpuCore.is_cgb_hardware] using ehw
  refine ⟨⟨p.core.scy, p.core.bgp, p.core.obp0, p.core.obp1, val,
    if p.core.d.cgb_c.lcdc_tracked then p.core.d.cgb_c else
      { p.core.d.cgb_c with lcdc := ⟨val, Array.make 4#usize [none, none, none, none]⟩ },
    { p.core.d.obj_fetch with size_16 := (val &&& 4#u8 != 0#u8) }, true⟩,
    rfl, rfl, rfl, rfl, rfl, ?_⟩
  have hoff' : p.core.lcdc.val &&& 128 = 0 := by
    have := congrArg UScalar.val hoff; simpa using this
  have h7' : val.val &&& 128 = 0 := by
    have := congrArg UScalar.val h7; simpa using this
  unfold ppu.Ppu.write_lcdc
  cases ht : p.core.d.cgb_c.lcdc_tracked <;>
    simp [lift, Aeneas.Std.bind_ok, ht, hoff', h7', em, abort_idle, note_idle, hs, hf, ppu.LCDC_ON_B,
      ppu.LCDC_WIN_EN_B, ppu.LCDC_OBJ_SIZE_B, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut,
      ppu.display.cgb_c.PpuCore.cgb_c_lcdc_tracked, ppu.display.cgb_c.PpuCore.cgb_c_set_lcdc,
      ppu.display.cgb_c.LateReg.set, ppu.display.PpuCore.is_cgb_hardware,
      ppu.display.objects.PpuCore.set_obj_size_fetch, ppu.display.wy.PpuCore.schedule_wy_check, ppuWith]

/-- A write of WY with the LCD timing off: WY, its CGB copy set, and WY's
check scheduled. -/
theorem write_wy_off (p : ppu.Ppu) (v : U8) (ht : p.core.d.timing.is_on = ok false) :
    ∃ w : Held, w.lcdc = p.core.lcdc ∧ w.scy = p.core.scy ∧ w.bgp = p.core.bgp ∧
      w.obp0 = p.core.obp0 ∧ w.obp1 = p.core.obp1 ∧
      ppu.Ppu.write_wy p v = ok (ppuOff p w v p.core.wx) := by
  refine ⟨⟨p.core.scy, p.core.bgp, p.core.obp0, p.core.obp1, p.core.lcdc,
    { p.core.d.cgb_c with wy := ⟨v, Array.make 4#usize [none, none, none, none]⟩ },
    p.core.d.obj_fetch, true⟩, rfl, rfl, rfl, rfl, rfl, ?_⟩
  unfold ppu.Ppu.write_wy
  simp [ht, ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut,
    ppu.display.cgb_c.PpuCore.cgb_c_write_wy, ppu.display.PpuCore.double_speed,
    ppu.display.cgb_c.LateReg.set, ppu.display.wy.PpuCore.schedule_wy_check, ppuOff, ppuWith]

/-- A write of WX: WX. -/
theorem write_wx_off (p : ppu.Ppu) (v : U8) :
    ∃ w : Held, w.lcdc = p.core.lcdc ∧ w.scy = p.core.scy ∧ w.bgp = p.core.bgp ∧
      w.obp0 = p.core.obp0 ∧ w.obp1 = p.core.obp1 ∧
      (do let core ← ppu.PpuCore.write_wx p.core v; ok { p with core := core }) =
        ok (ppuOff p w p.core.wy v) := by
  refine ⟨⟨p.core.scy, p.core.bgp, p.core.obp0, p.core.obp1, p.core.lcdc, p.core.d.cgb_c,
    p.core.d.obj_fetch, p.core.d.wy_match.scheduled⟩, rfl, rfl, rfl, rfl, rfl, ?_⟩
  simp [ppu.PpuCore.write_wx, ppuOff, ppuWith]

/-! ### The LCD off's relation through the write -/

/-- The netlist's line with the registers `g`: render's copy, its line's
object size (`line_of`'s) and its pipeline's WY and WX latches. -/
def netRegs (l : NetLcdLine) (g : ppu.display.glue.CpuRegisters) : NetLcdLine :=
  { l with blocks := { l.blocks with
      regs := g,
      line := { l.blocks.line with tall := (g.lcdc &&& 4#u8 != 0#u8) },
      pipe := { l.blocks.pipe with wy := g.wy, wx := g.wx } } }

/-- The registers `g` with what `Held` holds, WY and WX: ceres's after the
write (`regs_off`). -/
def heldRegs (g : ppu.display.glue.CpuRegisters) (w : Held) (wy wx : U8) :
    ppu.display.glue.CpuRegisters :=
  { g with
    lcdc := (w.lcdc &&& ~~~ ppu.LCDC_ON_B)
    scy := w.scy
    wy := wy
    wx := wx
    bgp := w.bgp
    obp0 := w.obp0
    obp1 := w.obp1 }

theorem regs_off (p : ppu.Ppu) (w : Held) (wy wx : U8) (g : ppu.display.glue.CpuRegisters)
    (h : ppu.display.glue.cpu_registers_of p = ok g) :
    ppu.display.glue.cpu_registers_of (ppuOff p w wy wx) = ok (heldRegs g w wy wx) := by
  simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    lift, bind_ok] at h ⊢
  rw [← Result.ok_injective h]
  simp [ppuOff, ppuWith, heldRegs]

theorem line_of_eq (p : ppu.Ppu) : ppu.display.glue.scan.line_of p =
    ok { ly := p.core.d.current_line, tall := p.core.lcdc &&& ppu.LCDC_OBJ_SIZE_B != 0#u8 } := by
  simp [ppu.display.glue.scan.line_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift]

theorem oam_byte_off (p : ppu.Ppu) (w : Held) (wy wx k : U8) :
    ppu.display.glue.oam_byte (ppuOff p w wy wx) k = ppu.display.glue.oam_byte p k := by
  unfold ppu.display.glue.oam_byte
  simp only [ppuOff]
  blind

theorem tall_masked (x : U8) :
    ((x &&& ~~~ ppu.LCDC_ON_B) &&& 4#u8 != 0#u8) = (x &&& ppu.LCDC_OBJ_SIZE_B != 0#u8) := by
  have e : (x &&& ~~~ ppu.LCDC_ON_B) &&& 4#u8 = x &&& ppu.LCDC_OBJ_SIZE_B := by
    apply U8.bv_eq_imp_eq
    simp only [ppu.LCDC_ON_B, ppu.LCDC_OBJ_SIZE_B, UScalar.bv_and, UScalar.bv_not]
    rw [BitVec.and_assoc]
    rfl
  rw [e]

/-- With the LCD off, no register written is WY's match in the frame, which is
off: `wy_follows` reads LCDC's bit 7 alone of them. -/
theorem wy_follows_off {p : ppu.Ppu} (w : Held) (wy wx : U8) (hoff : p.core.lcdc &&& 128#u8 = 0#u8)
    (h7 : w.lcdc &&& 128#u8 = p.core.lcdc &&& 128#u8)
    (h : ppu.display.glue.wy.wy_follows p = ok true) :
    ppu.display.glue.wy.wy_follows (ppuOff p w wy wx) = ok true := by
  have e : ppu.LCDC_ON_B = 128#u8 := by simp [ppu.LCDC_ON_B]
  have e1 : (ppuOff p w wy wx).core.lcdc &&& ppu.LCDC_ON_B = 0#u8 := by
    rw [e]; exact h7.trans hoff
  unfold ppu.display.glue.wy.wy_follows at h ⊢
  simp only [e1, lift, bind_ok, ↓reduceIte]
  simp only [e, hoff, lift, bind_ok, ↓reduceIte] at h
  exact h

/-- With the LCD off, a write of LCDC but bit 7, SCY, a palette, WY or WX
keeps the LCD off's relation, where WX is as `ended_ready` takes it. -/
theorem rlcd_off_with {l : NetLcdLine} {c : CerFull} (h : RLcd .off l c) (w : Held) (wy wx : U8)
    (h7 : w.lcdc &&& 128#u8 = c.ppu.core.lcdc &&& 128#u8) (hx : offOk w.lcdc wx = true) :
    RLcd .off (netRegs l (heldRegs l.blocks.regs w wy wx)) { c with ppu := ppuOff c.ppu w wy wx } := by
  obtain ⟨hon, ⟨hside, hr, hly, hh⟩, hat, hline, ⟨⟨hxs, hys⟩, hta, hg, hwy⟩⟩ := h
  obtain ⟨hst, hlr, -, -, -⟩ := off_at_parts hat
  refine ⟨hon, ⟨hside, ?_, hly, hh⟩, ?_, ?_, ⟨⟨?_, ?_⟩, ?_, ?_,
    wy_follows_off w wy wx (by simpa [lcdOn] using off_at_lcd hat) h7 hwy⟩⟩
  · rw [← hr]
    rfl
  · rw [off_at_off c.ppu w wy wx hst h7 ((line_ready_off c.ppu w wy wx hlr hx).trans hlr.symm)]
    exact hat
  · rw [line_of_eq] at hline
    have hline := Result.ok_injective hline
    simp only [line_of_eq, netRegs, heldRegs, ppuOff, ppuWith, tall_masked, ← hline]
  · exact fun k hk => (oam_byte_off _ _ _ _ _).trans (hxs k hk)
  · exact fun k hk => (oam_byte_off _ _ _ _ _).trans (hys k hk)
  · exact fun k hk => ⟨(oam_byte_off _ _ _ _ _).trans (hta k hk).1,
      (oam_byte_off _ _ _ _ _).trans (hta k hk).2⟩
  · exact regs_off c.ppu w wy wx _ hg

/-! ### The write with the LCD off -/

/-- The registers ceres's PPU holds, as `cpu_registers_of` gives them. -/
def cerRegs (p : ppu.Ppu) : ppu.display.glue.CpuRegisters :=
  { lcdc := p.core.lcdc &&& ~~~ ppu.LCDC_ON_B, scy := p.core.scy, scx := p.core.scx,
    wy := p.core.wy, wx := p.core.wx, bgp := p.core.bgp, obp0 := p.core.obp0,
    obp1 := p.core.obp1 }

theorem cpu_registers_of_eq (p : ppu.Ppu) :
    ppu.display.glue.cpu_registers_of p = ok (cerRegs p) := by
  simp [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift,
    cerRegs]

/-- The registers after the CPU's write of LCDC (bits 0 to 6), SCY, a palette,
WY or WX. -/
def regsW (g : ppu.display.glue.CpuRegisters) (a : U16) (v : U8) :
    ppu.display.glue.CpuRegisters :=
  if a = 65344#u16 then { g with lcdc := v &&& 127#u8 }
  else if a = 65346#u16 then { g with scy := v }
  else if a = 65351#u16 then { g with bgp := v }
  else if a = 65352#u16 then { g with obp0 := v }
  else if a = 65353#u16 then { g with obp1 := v }
  else if a = 65354#u16 then { g with wy := v }
  else if a = 65355#u16 then { g with wx := v }
  else g

/-- Ceres's write of one of them with the LCD off: its own
(`Ppu::write_lcdc` with LCDC's bit 7 as held, `Ppu::write_wy`,
`PpuCore::write_wx`, `PpuCore::write_scy`, ..). -/
noncomputable def cerOffW (c : CerFull) (a : U16) (v : U8) : Result CerFull :=
  if a = 65344#u16 then do
    let (p, _) ← ppu.Ppu.write_lcdc c.ppu
      ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) ceres_core.glue.noInts
    ok { c with ppu := p }
  else if a = 65354#u16 then do
    let p ← ppu.Ppu.write_wy c.ppu v
    ok { c with ppu := p }
  else do
    let core ←
      if a = 65346#u16 then ppu.PpuCore.write_scy c.ppu.core v
      else if a = 65351#u16 then ppu.PpuCore.write_bgp c.ppu.core v
      else if a = 65352#u16 then ppu.PpuCore.write_obp0 c.ppu.core v
      else if a = 65353#u16 then ppu.PpuCore.write_obp1 c.ppu.core v
      else if a = 65355#u16 then ppu.PpuCore.write_wx c.ppu.core v
      else ok c.ppu.core
    ok { c with ppu := { c.ppu with core := core } }

theorem offOk_masked (x y : U8) : offOk (x &&& ~~~ ppu.LCDC_ON_B) y = offOk x y := by
  have e : (x &&& ~~~ ppu.LCDC_ON_B) &&& 32#u8 = x &&& 32#u8 := by
    apply U8.bv_eq_imp_eq
    simp only [ppu.LCDC_ON_B, UScalar.bv_and, UScalar.bv_not]
    rw [BitVec.and_assoc]
    rfl
  simp only [offOk, e]

theorem bits_on (v x : BitVec 8) : ((v &&& 127#8) ||| (x &&& 128#8)) &&& 128#8 = x &&& 128#8 := by
  rw [BitVec.and_or_distrib_right, BitVec.and_assoc, BitVec.and_assoc,
    show 127#8 &&& 128#8 = 0#8 by decide, show 128#8 &&& 128#8 = 128#8 by decide,
    BitVec.and_zero, BitVec.zero_or]

/-- Ceres's write with the LCD off is its PPU with `Held`, WY and WX, its
registers the write's. -/
theorem cer_off_write (c : CerFull) (a : U16) (v : U8)
    (hat : ppu.display.glue.lcd.off_at c.ppu = ok true) :
    ∃ w wy wx, cerOffW c a v = ok { c with ppu := ppuOff c.ppu w wy wx } ∧
      w.lcdc &&& 128#u8 = c.ppu.core.lcdc &&& 128#u8 ∧
      heldRegs (cerRegs c.ppu) w wy wx = regsW (cerRegs c.ppu) a v := by
  obtain ⟨hs, -, hf, ht, hm⟩ := off_at_parts hat
  have hoff : c.ppu.core.lcdc &&& 128#u8 = 0#u8 := by
    have := off_at_lcd hat
    simpa [ceres_core.glue.lcdOn, ppu.LCDC_ON_B] using this
  by_cases h40 : a = 65344#u16
  · have h7 : ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) &&& 128#u8 = 0#u8 := by
      rw [← hoff]
      apply U8.bv_eq_imp_eq
      simp only [UScalar.bv_and, UScalar.bv_or]
      exact bits_on _ _
    obtain ⟨w, hw, h1, h2, h3, h4, hwr⟩ := write_lcdc_off c.ppu _ ceres_core.glue.noInts hoff h7 hs hf hm
    refine ⟨w, c.ppu.core.wy, c.ppu.core.wx, ?_, by rw [hw, h7, hoff], ?_⟩
    · simp only [cerOffW, h40, ↓reduceIte, hwr, bind_ok]
      rfl
    · have hk := bits_kept v.bv c.ppu.core.lcdc.bv
      simp only [heldRegs, regsW, cerRegs, h40, ↓reduceIte, hw, h1, h2, h3, h4]
      congr 1
      apply U8.bv_eq_imp_eq
      simp only [ppu.LCDC_ON_B, UScalar.bv_and, UScalar.bv_or, UScalar.bv_not]
      exact hk
  by_cases h4a : a = 65354#u16
  · obtain ⟨w, hw, h1, h2, h3, h4, hwr⟩ := write_wy_off c.ppu v ht
    refine ⟨w, v, c.ppu.core.wx, ?_, by rw [hw], ?_⟩
    · subst h4a
      simp [cerOffW, hwr]
    · subst h4a
      simp [heldRegs, regsW, cerRegs, hw, h1, h2, h3, h4]
  · refine ⟨⟨if a = 65346#u16 then v else c.ppu.core.scy,
      if a = 65351#u16 then v else c.ppu.core.bgp,
      if a = 65352#u16 then v else c.ppu.core.obp0,
      if a = 65353#u16 then v else c.ppu.core.obp1,
      c.ppu.core.lcdc, c.ppu.core.d.cgb_c, c.ppu.core.d.obj_fetch,
      c.ppu.core.d.wy_match.scheduled⟩, c.ppu.core.wy,
      if a = 65355#u16 then v else c.ppu.core.wx, ?_, rfl, ?_⟩
    · clear hf ht hm hoff hat
      simp only [cerOffW, h40, h4a, ↓reduceIte]
      split_ifs <;> subst_vars <;> simp_all [ppu.PpuCore.write_scy, ppu.PpuCore.write_bgp,
        ppu.PpuCore.write_obp0, ppu.PpuCore.write_obp1, ppu.PpuCore.write_wx, ppuOff, ppuWith]
    · simp only [heldRegs, regsW, cerRegs, h40, h4a, ↓reduceIte]
      split_ifs <;> subst_vars <;> simp_all

/-- With the LCD off, a write keeps the LCD off's relation, where WX is as
`ended_ready` takes it. -/
theorem rlcd_off_regW {l : NetLcdLine} {c : CerFull} (h : RLcd .off l c) (a : U16) (v : U8)
    (hx : offOk (regsW l.blocks.regs a v).lcdc (regsW l.blocks.regs a v).wx = true) :
    ∃ c', cerOffW c a v = ok c' ∧ RLcd .off (netRegs l (regsW l.blocks.regs a v)) c' := by
  have hg : l.blocks.regs = cerRegs c.ppu := by
    have := h.2.2.2.2.2.2.1
    rw [cpu_registers_of_eq] at this
    exact (Result.ok_injective this).symm
  obtain ⟨w, wy, wx, hw, h7, he⟩ := cer_off_write c a v h.2.2.1
  refine ⟨_, hw, ?_⟩
  rw [hg, ← he] at hx
  have hx' : offOk w.lcdc wx = true := by
    simpa only [heldRegs, offOk_masked] using hx
  have := rlcd_off_with h w wy wx h7 hx'
  rw [hg, ← he]
  rwa [hg] at this

/-- Related lines have the LCD on alike. -/
theorem rm_on {l : NetLcdLine} {c : CerFull} (h : RM l c) : lcdOn c.ppu = l.on := by
  rcases h.1 with ⟨k, hr⟩ | ⟨ho, hg, -⟩
  · exact rlcd_on hr
  · obtain ⟨-, hp, hmh, -, h161, -⟩ := hg
    rw [ho]
    exact scanPpu_lcdOn hp (by omega)

/-- With the LCD off, the line is in the LCD off's phase. -/
theorem rm_off_phase {l : NetLcdLine} {c : CerFull} (h : RM l c) (hl : l.on = false) :
    RLcd .off l c := by
  rcases h.1 with ⟨k, hr⟩ | ⟨ho, -⟩
  · cases k
    case off => exact hr
    all_goals exact absurd hr.1 (by simp [hl])
  · exact absurd ho (by simp [hl])

/-! ### The CPU's write of the line's registers -/

/-- The netlist's line after the CPU's write of LCDC (but bit 7, which the
line's M-cycle takes), SCY, a palette, WY or WX: with the LCD on, the
pixels' (`netRegOn`); with it off, any, where WX is as `ended_ready` takes it
(`netRegs`), the others a known difference (`KReg`) of which nothing is
taken. -/
def netRegW (l : NetLcdLine) : Option (U16 × U8) → NetLcdLine
  | none => l
  | some (a, v) =>
    if l.on then netRegOn l (some (a, v))
    else
      let g := regsW l.blocks.regs a v
      if offOk g.lcdc g.wx then netRegs l g else l

/-- Ceres's: with the LCD on, `cerRegOn`; off, `cerOffW`. -/
noncomputable def cerRegW (c : CerFull) : Option (U16 × U8) → Result CerFull
  | none => ok c
  | some (a, v) =>
    if lcdOn c.ppu then cerRegOn c (some (a, v))
    else
      let g := regsW (cerRegs c.ppu) a v
      if offOk g.lcdc g.wx then cerOffW c a v else ok c

/-- A write on both sides keeps the line's relation, but the objects' bit
changed in mode 3 with an object at hand and the LCD on. -/
theorem rm_regW (kT : ceres_core.mode3.KaniObjectsTurned) {l : NetLcdLine} {c : CerFull}
    (h : RM l c) (w : Option (U16 × U8))
    (hw : lcdOn c.ppu = true → m3State c.ppu.pace.state = true → ObjW c.ppu.core w → Clear l c) :
    ∃ c', cerRegW c w = ok c' ∧ RM (netRegW l w) c' := by
  cases w with
  | none => exact ⟨c, rfl, h⟩
  | some w =>
    obtain ⟨a, v⟩ := w
    have hon := rm_on h
    cases hl : l.on
    · have hr := rm_off_phase h hl
      have hg : l.blocks.regs = cerRegs c.ppu := by
        have := hr.2.2.2.2.2.2.1
        rw [cpu_registers_of_eq] at this
        exact (Result.ok_injective this).symm
      rw [hl] at hon
      simp only [netRegW, cerRegW, hl, hon, Bool.false_eq_true, ↓reduceIte, ← hg]
      split_ifs with hx
      · obtain ⟨c', hc, hr'⟩ := rlcd_off_regW hr a v hx
        refine ⟨c', hc, Or.inl ⟨.off, hr'⟩, fun h' => absurd h' ?_⟩
        simp [netRegs, hl]
      · exact ⟨c, rfl, h⟩
    · rw [hl] at hon
      simp only [netRegW, cerRegW, hl, hon, ↓reduceIte]
      exact rm_regOn kT h (some (a, v)) (hw hon)

end ceres_core.sketch.dmg.line
