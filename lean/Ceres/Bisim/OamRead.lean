import Ceres.Bisim.OamWrite
open Aeneas Aeneas.Std Result

/-!
# The CPU's OAM reads, ceres's side

On the DMG, ceres's CPU read of OAM (`Ppu::cpu_read_oam_area`, below FEA0)
takes OAM's byte where its locks are off and no OAM DMA holds OAM, and
latches the word read (`read_plain`, `read_keeps_of`), and takes FF
otherwise. A read FF leaves the PPU as it was but
where the OAM bug takes it: its write lock on, the search on a row of 8 or
more (`trigger_oam_bug_read`); its read lock alone on, the search on row 0
or 0xA0 (`oam_read_row_corruption`). `read_locked`, `read_write_locked`
and `read_dma` are the reads that leave it.
-/

namespace ceres_core.oam_read
open ceres_core ceres_core.bisim

theorem cgb_false {p : ppu.Ppu} (hm : p.core.model = .DmgB) :
    ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
  simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]

theorem unusable_lt {addr : U16} (hhi : addr.val < 65184) : addr < memory.UNUSABLE_START := by
  have : memory.UNUSABLE_START = 65184#u16 := by unfold memory.UNUSABLE_START; rfl
  rw [this]
  scalar_tac

/-- OAM's read takes the address's low byte alone. -/
theorem read_congr (o : ppu.oam.Oam) {a b : U16}
    (h : (a &&& 255#u16).val = (b &&& 255#u16).val) :
    ppu.oam.Oam.read o a = ppu.oam.Oam.read o b := by
  unfold ppu.oam.Oam.read
  have e : UScalar.cast UScalarTy.Usize (a &&& 255#u16) =
      UScalar.cast UScalarTy.Usize (b &&& 255#u16) := by
    apply UScalar.eq_of_val_eq
    simp only [UScalar.cast_val_eq, h]
  simp only [lift, bind_ok, e]

/-- The low byte of an address in OAM. -/
theorem low_byte {addr : U16} (hlo : 65024 ≤ addr.val) (hhi : addr.val < 65184) :
    (addr &&& 255#u16).val = addr.val - 65024 := by
  rw [UScalar.val_and]
  simp only [show (255#u16 : U16).val = 255 from rfl]
  rw [Nat.and_two_pow_sub_one_eq_mod _ 8]
  omega

/-- OAM's byte `addr - FE00`, as the glue reads it, is OAM's read at
`addr`. -/
theorem oam_byte_read (p : ppu.Ppu) {addr : U16} (hlo : 65024 ≤ addr.val)
    (hhi : addr.val < 65184) :
    ppu.display.glue.oam_byte p ⟨BitVec.ofNat 8 (addr.val - 65024)⟩ =
      ppu.oam.Oam.read p.core.oam addr := by
  have hS : ppu.oam.Oam.SIZE = 160#u8 := by unfold ppu.oam.Oam.SIZE; rfl
  obtain ⟨r, hr, hrv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.rem_spec (⟨BitVec.ofNat 8 (addr.val - 65024)⟩ : U8) (y := ppu.oam.Oam.SIZE)
      (by rw [hS]; simp))
  rw [hS] at hrv
  unfold ppu.display.glue.oam_byte
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.oam.PpuCore.oam, bind_ok, hr, lift]
  apply read_congr
  rw [low_byte hlo hhi, UScalar.val_and]
  simp only [show (255#u16 : U16).val = 255 from rfl, core.convert.num.FromU16U8.from_val_eq, hrv,
    show (160#u8 : U8).val = 160 from rfl]
  rw [Nat.and_two_pow_sub_one_eq_mod _ 8]
  have hv : (⟨BitVec.ofNat 8 (addr.val - 65024)⟩ : U8).val = addr.val - 65024 := by
    show (BitVec.ofNat 8 (addr.val - 65024)).toNat = _
    rw [BitVec.toNat_ofNat]; omega
  rw [hv]
  omega

/-- Ceres's PPU as a CPU read of OAM that gets through leaves it: OAM's
latches holding the word read. -/
def latched (p : ppu.Ppu) (y x : U8) : ppu.Ppu :=
  { p with core := { p.core with d := { p.core.d with oam_latches := { y := y, x := x } } } }

theorem oam_read_ok (o : ppu.oam.Oam) (a : U16) (h : (a &&& 255#u16).val < 160) :
    ∃ b, ppu.oam.Oam.read o a = ok b := by
  have hc : (UScalar.cast UScalarTy.Usize (a &&& 255#u16)).val < 160 := by
    have := UScalar.cast_val_mod_pow_greater_numBits_eq UScalarTy.Usize (a &&& 255#u16)
      (by simp [UScalarTy.numBits])
    scalar_tac
  obtain ⟨b, hb, -⟩ := ceres_core.scan.spec_ok_exists
    (Std.Array.index_usize_spec o.bytes (UScalar.cast UScalarTy.Usize (a &&& 255#u16))
      (by simp only [Std.Array.length_eq]; scalar_tac))
  -- Past OAM the read gives 0xFF; within it, the byte.
  unfold ppu.oam.Oam.read
  simp only [lift, bind_ok]
  split
  · exact ⟨b, hb⟩
  · exact ⟨255#u8, rfl⟩

theorem latch_cpu_read_ok (p : ppu.Ppu) {addr : U16} (hlo : 65024 ≤ addr.val)
    (hhi : addr.val < 65184) :
    ∃ y x, ppu.display.objects.PpuCore.latch_cpu_read p.core addr = ok (latched p y x).core := by
  have hw : (addr &&& ~~~ 1#u16).val = addr.val / 2 * 2 := by
    have h2 : (addr &&& ~~~ 1#u16).bv = addr.bv &&& ~~~ 1#16 := rfl
    have e : (addr.bv &&& ~~~ 1#16).toNat = addr.val / 2 * 2 := by
      have : addr.bv &&& ~~~ 1#16 = (addr.bv >>> 1) <<< 1 := by
        ext i hi
        rcases i with _ | i
        · simp
        · have : (65534#16 : BitVec 16)[i + 1] = true := by
            have h16 : i < 15 := by omega
            rw [BitVec.getElem_eq_testBit_toNat]
            have all : ∀ j : Fin 15, (65534#16).toNat.testBit (j.val + 1) = true := by decide
            exact all ⟨i, h16⟩
          simp [Nat.add_comm, hi, this]
      rw [this, BitVec.toNat_shiftLeft, BitVec.toNat_ushiftRight, Nat.shiftLeft_eq,
        Nat.shiftRight_eq_div_pow]
      have hv : addr.bv.toNat = addr.val := rfl
      rw [hv]; omega
    rw [← e, ← h2]; rfl
  have hw1 : (addr &&& ~~~ 1#u16 ||| 1#u16).val = addr.val / 2 * 2 + 1 := by
    have h2 : (addr &&& ~~~ 1#u16 ||| 1#u16).bv = (addr.bv &&& ~~~ 1#16) ||| 1#16 := rfl
    have e : ((addr.bv &&& ~~~ 1#16) ||| 1#16).toNat = (addr.bv &&& ~~~ 1#16).toNat + 1 := by
      have : (addr.bv &&& ~~~ 1#16) ||| 1#16 = (addr.bv &&& ~~~ 1#16) + 1#16 := by
        have h0 : (addr.bv &&& ~~~ 1#16) &&& 1#16 = 0#16 := by
          rw [BitVec.and_assoc, show (~~~ 1#16) &&& 1#16 = 0#16 from by decide, BitVec.and_zero]
        exact (BitVec.add_eq_or_of_and_eq_zero _ _ h0).symm
      rw [this, BitVec.toNat_add]
      have : (addr.bv &&& ~~~ 1#16).toNat = addr.val / 2 * 2 := hw
      rw [this]
      have : (1#16).toNat = 1 := rfl
      rw [this]; omega
    show (addr &&& ~~~ 1#u16 ||| 1#u16).bv.toNat = _
    rw [h2, e]
    congr 1
  have low : ∀ w : U16, 65024 ≤ w.val → w.val < 65184 → (w &&& 255#u16).val < 160 := by
    intro w h1 h2
    rw [low_byte h1 h2]; omega
  obtain ⟨y, hy⟩ := oam_read_ok p.core.oam _ (low (addr &&& ~~~ 1#u16) (by omega) (by omega))
  obtain ⟨x, hx⟩ := oam_read_ok p.core.oam _
    (low (addr &&& ~~~ 1#u16 ||| 1#u16) (by omega) (by omega))
  refine ⟨y, x, ?_⟩
  unfold ppu.display.objects.PpuCore.latch_cpu_read
  simp only [lift, bind_ok, hy, hx, latched]

/-- What Kani's `glue_oam_read_keeps` proves. -/
-- @kani ppu::display::glue::proofs::glue_oam_read_keeps
def KaniReadKeeps : Prop := ∀ p a, ppu.display.glue.oam.read_keeps p a = ok true

/-- A CPU read of OAM that gets through, from HBlank's, VBlank's, the LCD
off's or line 0's states, keeps them, line 0's dot and the line drawn
(`glue::oam::read_keeps`). -/
-- @assumes glue-memories-through-hooks
theorem read_keeps_of (k : KaniReadKeeps) {p : ppu.Ppu} {a : U16} {y x : U8}
    (hlo : 65024 ≤ a.val) (hhi : a.val < 65184)
    (hl : ppu.display.objects.PpuCore.latch_cpu_read p.core a = ok (latched p y x).core)
    (hany : ppu.display.glue.hblank.hblank_at p = ok true ∨
      ppu.display.glue.vblank.vblank_at p = ok true ∨ ppu.display.glue.lcd.off_at p = ok true ∨
      ppu.display.glue.lcd.first_at p = ok true) :
    ppu.display.glue.hblank.hblank_at (latched p y x) = ppu.display.glue.hblank.hblank_at p ∧
      ppu.display.glue.vblank.vblank_at (latched p y x) = ppu.display.glue.vblank.vblank_at p ∧
      ppu.display.glue.lcd.off_at (latched p y x) = ppu.display.glue.lcd.off_at p ∧
      ppu.display.glue.lcd.first_at (latched p y x) = ppu.display.glue.lcd.first_at p ∧
      (∀ d, ppu.display.glue.lcd.first_dot_of p = ok d →
        ppu.display.glue.lcd.first_dot_of (latched p y x) = ok d) ∧
      (∀ L, ppu.display.glue.scan.line_of p = ok L →
        ppu.display.glue.scan.line_of (latched p y x) = ok L) := by
  have h := k p a
  unfold ppu.display.glue.oam.read_keeps at h
  have hr : ((a >= 65024#u16) && (a < 65184#u16)) = true := by
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    constructor <;> scalar_tac
  simp only [hr, ↓reduceIte] at h
  obtain ⟨hb, hhb, h⟩ := bind_eq_ok h
  obtain ⟨vb, hvb, h⟩ := bind_eq_ok h
  obtain ⟨ob, hob, h⟩ := bind_eq_ok h
  obtain ⟨fb, hfb, h⟩ := bind_eq_ok h
  have hif : (((hb || vb) || ob) || fb) = true := by
    rcases hany with e | e | e | e
    · rw [hhb] at e; cases Result.ok_injective e; simp
    · rw [hvb] at e; cases Result.ok_injective e; simp
    · rw [hob] at e; cases Result.ok_injective e; simp
    · rw [hfb] at e; cases Result.ok_injective e; simp
  simp only [hif, ↓reduceIte] at h
  obtain ⟨dot, hdot, h⟩ := bind_eq_ok h
  obtain ⟨line, hline, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, bind_ok] at h
  try simp only [Aeneas.Std.uncurry_apply_pair] at h
  rw [hl] at h
  have e : ({ p with core := (latched p y x).core } : ppu.Ppu) = latched p y x := rfl
  simp only [bind_ok, e] at h
  obtain ⟨now, hnow, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, hb', h⟩ := bind_eq_ok h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  obtain ⟨i, hi, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨e0, e1⟩, e2⟩, e3⟩, e4⟩, e5⟩, e6⟩, -⟩ := h
  subst e0 e1 e2 e3 e4
  refine ⟨by rw [hb', hhb], by rw [hb1, hvb], by rw [hb2, hob], by rw [hb3, hfb], ?_, ?_⟩
  · intro d hd
    rw [hdot] at hd; rw [hi]; exact hd
  · intro L hL
    rw [hline] at hL
    cases Result.ok_injective hL
    rw [hnow]
    obtain ⟨ly, tall⟩ := now
    obtain ⟨ly', tall'⟩ := line
    simp only at e5 e6
    subst e5 e6
    rfl

/-- The DMG's CPU read of OAM's byte `addr - FE00`, its locks off, no OAM
DMA: OAM's byte, the PPU kept but for OAM's latches, which hold the word
read. -/
-- @assumes mapping-oam-read
theorem read_plain {p : ppu.Ppu} {addr : U16} (hlo : 65024 ≤ addr.val) (hhi : addr.val < 65184)
    (hm : p.core.model = .DmgB) (hw : p.core.d.cpu.oam_write_blocked = false)
    (hr : p.core.d.cpu.oam_read_blocked = false) :
    ∃ y x, ppu.display.objects.PpuCore.latch_cpu_read p.core addr = ok (latched p y x).core ∧
      ppu.oam_bug.Ppu.cpu_read_oam_area p addr false =
        (do let b ← ppu.display.glue.oam_byte p ⟨BitVec.ofNat 8 (addr.val - 65024)⟩
            ok (b, latched p y x)) := by
  obtain ⟨y, x, hl⟩ := latch_cpu_read_ok p hlo hhi
  refine ⟨y, x, hl, ?_⟩
  rw [oam_byte_read p hlo hhi]
  have e : ({ p with core := (latched p y x).core } : ppu.Ppu) = latched p y x := rfl
  have eo : (latched p y x).core.oam = p.core.oam := rfl
  unfold ppu.oam_bug.Ppu.cpu_read_oam_area
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.Display.impl.cpu, hw, hr,
    bind_ok, Bool.false_eq_true, ↓reduceIte, unusable_lt hhi, cgb_false hm,
    ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut]
  try simp only [Aeneas.Std.uncurry_apply_pair]
  simp only [hl, bind_ok, e, eo]

/-- Its read lock alone on, the search on no row the read's glitches take
(0, 0xA0): FF, the PPU kept. -/
theorem read_locked {p : ppu.Ppu} {addr : U16} {dma : Bool} (hhi : addr.val < 65184)
    (hm : p.core.model = .DmgB) (hw : p.core.d.cpu.oam_write_blocked = false)
    (hr : p.core.d.cpu.oam_read_blocked = true)
    (hr0 : p.pace.objs.accessed_oam_row ≠ 0#u8) (hrA : p.pace.objs.accessed_oam_row ≠ 160#u8) :
    ppu.oam_bug.Ppu.cpu_read_oam_area p addr dma = ok (255#u8, p) := by
  unfold ppu.oam_bug.Ppu.cpu_read_oam_area
  cases dma
  · simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.Display.impl.cpu, hw, hr,
      bind_ok, Bool.false_eq_true, ↓reduceIte, cgb_false hm]
    unfold ppu.oam_bug.Ppu.oam_read_row_corruption
    have hge : ¬ (addr ≥ memory.UNUSABLE_START) := by
      have := unusable_lt hhi; scalar_tac
    simp only [hge, ↓reduceIte, lift, bind_ok, ppu.display.Pace.accessed_oam_row]
    split
    · rename_i h; exact absurd h hr0
    · rename_i h; exact absurd h hrA
    · simp
  · simp [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.Display.impl.cpu, hw]

/-- Its write lock on, the search on no row of 8 or more (none, or row 0
before its first read): FF, the PPU kept. -/
theorem read_write_locked {p : ppu.Ppu} {addr : U16} {dma : Bool} (hm : p.core.model = .DmgB)
    (hw : p.core.d.cpu.oam_write_blocked = true)
    (hr : p.pace.objs.accessed_oam_row = 255#u8 ∨ p.pace.objs.accessed_oam_row.val < 8) :
    ppu.oam_bug.Ppu.cpu_read_oam_area p addr dma = ok (255#u8, p) := by
  have hrow : ppu.oam_bug.Ppu.bug_row p = ok none := by
    unfold ppu.oam_bug.Ppu.bug_row
    simp only [ppu.display.Pace.accessed_oam_row, bind_ok]
    have hno : ppu.oam_bug.NO_ROW = 255#u8 := by unfold ppu.oam_bug.NO_ROW; rfl
    rw [hno]
    rcases hr with h | h
    · simp [h]
    · have : ¬ (p.pace.objs.accessed_oam_row ≥ 8#u8) := by scalar_tac
      split <;> simp
  unfold ppu.oam_bug.Ppu.cpu_read_oam_area ppu.oam_bug.Ppu.trigger_oam_bug_read
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.Display.impl.cpu, hw,
    bind_ok, ↓reduceIte, cgb_false hm, Bool.false_eq_true, hrow]
  simp only [ite_self]
  unfold ppu.oam_bug.in_oam_range
  split <;> simp

/-- Its write lock off, an OAM DMA on: FF, the PPU kept. -/
theorem read_dma {p : ppu.Ppu} {addr : U16} (hw : p.core.d.cpu.oam_write_blocked = false) :
    ppu.oam_bug.Ppu.cpu_read_oam_area p addr true = ok (255#u8, p) := by
  unfold ppu.oam_bug.Ppu.cpu_read_oam_area
  simp [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.Display.impl.cpu, hw]

end ceres_core.oam_read
