import Ceres.Bisim.Scan
import Ceres.Bisim.Compose
import Ceres.Bisim.VramFrame
open Aeneas Aeneas.Std Result

/-!
# The CPU's OAM writes, ceres's side

On the DMG, ceres's CPU write to OAM (`Ppu::cpu_write_oam_area`, below
FEA0, no OAM DMA) gets through where its write lock is off, and sets OAM's
byte alone but where the search's row is one the write's glitches take
(row 0, from the line's start to the scan's first read, and row 0xA0, the
scan's last pair): `write_plain`. Where its lock is on it triggers the OAM
bug, which corrupts the search's row (a row of 8 or more) and does nothing
otherwise: `write_blocked`. The glue's frames hold the locks and the row
as the state has them (`glue::oam_locks_at`).
-/

namespace ceres_core.oam_write
open ceres_core ceres_core.bisim

/-- OAM's bytes with byte `k` set to `v`. -/
def setBytes (o : ppu.oam.Oam) (k : Nat) (v : U8) : ppu.oam.Oam :=
  { o with bytes := .from (o.bytes.val.set k v) (by simp) }

/-- The PPU with OAM's byte `k` set to `v`, the rest as it was. -/
def setOam (p : ppu.Ppu) (k : Nat) (v : U8) : ppu.Ppu :=
  { p with core := { p.core with oam := setBytes p.core.oam k v } }

/-- The DMG's CPU write to OAM's byte `addr - FE00`, its lock off, the search's
row not one of the write's glitches': OAM's byte is set, the rest kept. -/
-- @assumes mapping-oam-write
theorem write_plain {p : ppu.Ppu} {addr : U16} {v : U8}
    (hlo : 65024 ≤ addr.val) (hhi : addr.val < 65184) (hm : p.core.model = .DmgB)
    (hw : p.core.d.cpu.oam_write_blocked = false)
    (hr0 : p.pace.objs.accessed_oam_row ≠ 0#u8) (hrA : p.pace.objs.accessed_oam_row ≠ 160#u8) :
    ppu.oam_bug.Ppu.cpu_write_oam_area p addr v false = ok (setOam p (addr.val - 65024) v) := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hblk : ppu.display.cgb_c.Ppu.cgb_c_oam_write_blocked p false = ok false := by
    simp [ppu.display.cgb_c.Ppu.cgb_c_oam_write_blocked, ppu.display.cgb_c.PpuCore.cgb_c_timing,
      hcgb]
  have hlow : (addr &&& 255#u16).val = addr.val - 65024 := by
    rw [UScalar.val_and]
    simp only [show (255#u16 : U16).val = 255 from rfl]
    rw [Nat.and_two_pow_sub_one_eq_mod _ 8]
    omega
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.Display.impl.cpu, hw,
    hblk, bind_ok, Bool.false_eq_true, ↓reduceIte, hcgb, lift]
  have hun : addr < memory.UNUSABLE_START := by
    have : memory.UNUSABLE_START = 65184#u16 := by unfold memory.UNUSABLE_START; rfl
    rw [this]
    scalar_tac
  have hidx : (core.convert.num.FromUsizeU16.from (addr &&& 255#u16)).val = addr.val - 65024 := by
    rw [core.convert.num.FromUsizeU16.from_val_eq, hlow]
  have hlen : (Array.to_slice p.core.oam.bytes).val.length = 160 := by
    simp [Array.to_slice]
  have hup : (Array.to_slice p.core.oam.bytes).update
      (core.convert.num.FromUsizeU16.from (addr &&& 255#u16)) v =
      ok (.from ((Array.to_slice p.core.oam.bytes).val.set (addr.val - 65024) v)
        (by simp only [List.length_set, hlen]; scalar_tac)) := by
    unfold Slice.update
    split
    · rename_i h
      simp only [List.getElem?_eq_none_iff, hidx, hlen] at h
      omega
    · simp only [hidx]
  simp only [hun, ↓reduceIte, ppu.display.Pace.accessed_oam_row, bind_ok, hrA,
    ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, ppu.oam.Oam.bytes_mut,
    Array.to_slice_mut]
  simp [lift, hup, hr0, setOam, setBytes, Array.from_slice]

/-- The DMG's CPU write to OAM, its lock on, the search on no row of 8 or
more (none, or row 0 before its first read): nothing changes. -/
theorem write_blocked {p : ppu.Ppu} {addr : U16} {v : U8} (hm : p.core.model = .DmgB)
    (hw : p.core.d.cpu.oam_write_blocked = true)
    (hr : p.pace.objs.accessed_oam_row = 255#u8 ∨ p.pace.objs.accessed_oam_row.val < 8) :
    ppu.oam_bug.Ppu.cpu_write_oam_area p addr v false = ok p := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hblk : ppu.display.cgb_c.Ppu.cgb_c_oam_write_blocked p true = ok true := by
    simp [ppu.display.cgb_c.Ppu.cgb_c_oam_write_blocked, ppu.display.cgb_c.PpuCore.cgb_c_timing,
      hcgb]
  have hrow : ppu.oam_bug.Ppu.bug_row p = ok none := by
    unfold ppu.oam_bug.Ppu.bug_row
    simp only [ppu.display.Pace.accessed_oam_row, bind_ok]
    have hno : ppu.oam_bug.NO_ROW = 255#u8 := by unfold ppu.oam_bug.NO_ROW; rfl
    rw [hno]
    rcases hr with h | h
    · simp [h]
    · have : ¬ (p.pace.objs.accessed_oam_row ≥ 8#u8) := by scalar_tac
      split <;> simp
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area ppu.oam_bug.Ppu.trigger_oam_bug
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.Display.impl.cpu, hw,
    hblk, bind_ok, ↓reduceIte, hcgb, Bool.false_eq_true, hrow, ite_self]
  unfold ppu.oam_bug.in_oam_range
  split <;> simp

/-- OAM's byte `k` (of its 160) after the write: the byte written if it is
the one, else as it was. -/
theorem oam_byte_set {p : ppu.Ppu} {a : Nat} (ha : a < 160) (v : U8) (k : U8) :
    ppu.display.glue.oam_byte (setOam p a v) k =
      if k.val % 160 = a then ok v else ppu.display.glue.oam_byte p k := by
  have hS : ppu.oam.Oam.SIZE = 160#u8 := by unfold ppu.oam.Oam.SIZE; rfl
  obtain ⟨r, hr, hrv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.rem_spec k (y := ppu.oam.Oam.SIZE) (by rw [hS]; simp))
  rw [hS] at hrv
  unfold ppu.display.glue.oam_byte
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.oam.PpuCore.oam, bind_ok,
    setOam, setBytes, hr, ppu.oam.Oam.read, lift]
  generalize hi : UScalar.cast UScalarTy.Usize (core.convert.num.FromU16U8.from r &&& 255#u16) = i
  have hiv : i.val = k.val % 160 := by
    subst hi
    simp only [UScalar.cast_val_eq, core.convert.num.FromU16U8.from_val_eq, UScalar.val_and]
    simp only [show (255#u16 : U16).val = 255 from rfl, hrv, show (160#u8 : U8).val = 160 from rfl]
    rw [Nat.and_two_pow_sub_one_eq_mod _ 8]
    have h1 : k.val % 160 < 256 := by omega
    have h2 : 256 ≤ 2 ^ UScalarTy.Usize.numBits := by
      rw [UScalarTy.Usize_numBits_eq]
      rcases System.Platform.numBits_eq with h | h <;> rw [h] <;> decide
    rw [Nat.mod_eq_of_lt h1, Nat.mod_eq_of_lt (by omega)]
  -- OAM's read is of its index within OAM, as `k`'s is.
  have hSv : (UScalar.cast UScalarTy.Usize ppu.oam.Oam.SIZE).val = 160 := by
    rw [hS]; simp
  have hlt : i < UScalar.cast UScalarTy.Usize ppu.oam.Oam.SIZE := by scalar_tac
  simp only [hlt, ↓reduceIte]
  simp only [Array.index_usize, Array.getElem?_Usize_eq, Array.from_val, hiv]
  have hlen : (p.core.oam.bytes.val).length = 160 := by simp
  by_cases hka : k.val % 160 = a
  · subst hka
    simp only [↓reduceIte, List.getElem?_set_self (by rw [hlen]; omega)]
  · simp only [hka, ↓reduceIte, List.getElem?_set_ne (Ne.symm hka)]

/-- What Kani's `glue_oam_write_keeps_timed` and `glue_oam_write_keeps_rest`
prove: each of the PPUs in HBlank or VBlank, and of the others, VRAM at
power-on (`any_dmg_but_vram`: with it any too, they went past Kani's
memory), which is `w0`. -/
-- @kani ppu::display::glue::proofs::glue_oam_write_keeps_timed
-- @kani ppu::display::glue::proofs::glue_oam_write_keeps_rest
def KaniWriteKeeps : Prop :=
  ∃ w0, ∀ p a v, ppu.display.glue.oam.write_keeps (vram_frame.sv p w0) a v = ok true

/-- `write_keeps_of` of a PPU of which `write_keeps` holds. -/
theorem write_keeps_of_ok {p p' : ppu.Ppu} {a : U16} {v : U8}
    (h : ppu.display.glue.oam.write_keeps p a v = ok true)
    (hlo : 65024 ≤ a.val) (hhi : a.val < 65184)
    (hw : ppu.oam_bug.Ppu.cpu_write_oam_area p a v false = ok p')
    (hany : ppu.display.glue.hblank.hblank_at p = ok true ∨
      ppu.display.glue.vblank.vblank_at p = ok true ∨ ppu.display.glue.lcd.off_at p = ok true ∨
      ppu.display.glue.lcd.first_at p = ok true) :
    ppu.display.glue.hblank.hblank_at p' = ppu.display.glue.hblank.hblank_at p ∧
      ppu.display.glue.vblank.vblank_at p' = ppu.display.glue.vblank.vblank_at p ∧
      ppu.display.glue.lcd.off_at p' = ppu.display.glue.lcd.off_at p ∧
      ppu.display.glue.lcd.first_at p' = ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.oam.write_keeps at h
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
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  rw [hw] at hp1
  cases Result.ok_injective hp1
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, hb', h⟩ := bind_eq_ok h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨e0, e1⟩, e2⟩, e3⟩, -⟩, -⟩, -⟩, -⟩ := h
  subst e0 e1 e2 e3
  exact ⟨by rw [hb', hhb], by rw [hb1, hvb], by rw [hb2, hob], by rw [hb3, hfb]⟩

/-- A CPU write to OAM, from HBlank's, VBlank's, the LCD off's or line 0's
states, keeps them (`glue::oam::write_keeps`), of any VRAM: Kani's claim is
of the PPU with VRAM at power-on, which neither the write nor the states
read, nor does the write change it (`VramFrame.lean`). -/
-- @assumes mapping-oam-write
-- @assumes glue-memories-through-hooks
theorem write_keeps_of (k : KaniWriteKeeps) {p p' : ppu.Ppu} {a : U16} {v : U8}
    (hlo : 65024 ≤ a.val) (hhi : a.val < 65184)
    (hw : ppu.oam_bug.Ppu.cpu_write_oam_area p a v false = ok p')
    (hany : ppu.display.glue.hblank.hblank_at p = ok true ∨
      ppu.display.glue.vblank.vblank_at p = ok true ∨ ppu.display.glue.lcd.off_at p = ok true ∨
      ppu.display.glue.lcd.first_at p = ok true) :
    ppu.display.glue.hblank.hblank_at p' = ppu.display.glue.hblank.hblank_at p ∧
      ppu.display.glue.vblank.vblank_at p' = ppu.display.glue.vblank.vblank_at p ∧
      ppu.display.glue.lcd.off_at p' = ppu.display.glue.lcd.off_at p ∧
      ppu.display.glue.lcd.first_at p' = ppu.display.glue.lcd.first_at p := by
  obtain ⟨w0, k⟩ := k
  open vram_frame in
  have hw' : ppu.oam_bug.Ppu.cpu_write_oam_area (sv p w0) a v false = ok (sv p' w0) := by
    rw [sv_cpu_write_oam_area, hw, bind_ok]
  open vram_frame in
  have := write_keeps_of_ok (k p a v) hlo hhi hw'
    (by simpa only [sv_hblank_at, sv_vblank_at, sv_off_at, sv_first_at] using hany)
  open vram_frame in
  simpa only [sv_hblank_at, sv_vblank_at, sv_off_at, sv_first_at] using this

end ceres_core.oam_write
