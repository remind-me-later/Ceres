import Ceres.Bisim.Scan
import Ceres.Bisim.Compose
import Ceres.Bisim.Unbind
import Ceres.Bisim.MemFrame
import Ceres.Bisim.Locks
open Aeneas Aeneas.Std Result

/-!
# The CPU's OAM writes, ceres's side

On the DMG, ceres's CPU write to OAM (`Ppu::cpu_write_oam_area`, below
FEA0, no OAM DMA) gets through where its write lock is off, and sets OAM's
byte alone but where the search's row is one the write's glitches take
(row 0, from the line's start to the scan's first read, and row 0xA0, the
scan's last pair): `write_plain`. Where its lock is on it triggers the OAM
bug, which corrupts the search's row (a row of 8 or more) and does nothing
otherwise: `write_blocked`. The locks and the row are functions of the
state (`locksOf`, `rowOf`: `Locks.lean`).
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
    (hw : (locksOf p).oam_write_blocked = false)
    (hr0 : (rowOf p) ≠ 0#u8) (hrA : (rowOf p) ≠ 160#u8) :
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
  have hcm : Model.is_cgb_hardware p.core.model = ok false := by simp [hm, Model.is_cgb_hardware]
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area ppu.oam_bug.Ppu.search ppu.oam_bug.Oam.cpu_write
  simp only [cpu_locks_eq, hw, accessed_oam_row_eq,
    hblk, bind_ok, Bool.false_eq_true, ↓reduceIte, hcm, lift]
  have hun : addr < memory.UNUSABLE_START := by
    have : memory.UNUSABLE_START = 65184#u16 := by unfold memory.UNUSABLE_START; rfl
    rw [this]
    scalar_tac
  have hidx : (core.convert.num.FromUsizeU16.from (addr &&& 255#u16)).val = addr.val - 65024 := by
    rw [core.convert.num.FromUsizeU16.from_val_eq, hlow]
  have hlen : (Array.to_slice p.core.oam.bytes).val.length = 160 := by
    simp [Array.to_slice]
  simp only [hun, ↓reduceIte, hrA, ppu.oam.Oam.bytes_mut, Array.to_slice_mut]
  obtain ⟨⟨b, back⟩, hb, hs⟩ := ceres_core.scan.spec_ok_exists
    (Slice.index_mut_usize_spec (Array.to_slice p.core.oam.bytes)
      (core.convert.num.FromUsizeU16.from (addr &&& 255#u16))
      (by simp only [Slice.length, hidx, hlen]; omega))
  obtain ⟨-, rfl⟩ : _ ∧ back = _ := hs
  simp only [lift, bind_ok, Aeneas.Std.uncurry_apply_pair, hb, hr0, ↓reduceIte]
  have hset : (Slice.set (Array.to_slice p.core.oam.bytes)
      (core.convert.num.FromUsizeU16.from (addr &&& 255#u16)) v).val =
      p.core.oam.bytes.val.set (addr.val - 65024) v := by
    rw [Slice.set_val_eq, hidx]; simp [Array.to_slice]
  simp [setOam, setBytes, Array.from_slice, hset]

/-- The OAM bug takes no row where the search is on none, or on row 0. -/
theorem bug_row_none {m : Model} {row : U8} (hr : row = 255#u8 ∨ row.val < 8) :
    ppu.oam_bug.Search.bug_row { model := m, row := row } = ok none := by
  have hno : ppu.oam_bug.NO_ROW = 255#u8 := by unfold ppu.oam_bug.NO_ROW; rfl
  have hc : ∃ b, Model.is_cgb_hardware m = ok b := by cases m <;> exact ⟨_, rfl⟩
  obtain ⟨b, hb⟩ := hc
  unfold ppu.oam_bug.Search.bug_row
  simp only [hb, bind_ok, hno]
  rcases hr with h | h
  · cases b <;> simp [h]
  · have : ¬ (row ≥ 8#u8) := by scalar_tac
    cases b <;> simp [this]

/-- The DMG's CPU write to OAM, its lock on, the search on no row of 8 or
more (none, or row 0 before its first read): nothing changes. -/
theorem write_blocked {p : ppu.Ppu} {addr : U16} {v : U8} (hm : p.core.model = .DmgB)
    (hw : (locksOf p).oam_write_blocked = true)
    (hr : (rowOf p) = 255#u8 ∨ (rowOf p).val < 8) :
    ppu.oam_bug.Ppu.cpu_write_oam_area p addr v false = ok p := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hblk : ppu.display.cgb_c.Ppu.cgb_c_oam_write_blocked p true = ok true := by
    simp [ppu.display.cgb_c.Ppu.cgb_c_oam_write_blocked, ppu.display.cgb_c.PpuCore.cgb_c_timing,
      hcgb]
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area ppu.oam_bug.Ppu.search ppu.oam_bug.Oam.corrupt_by_write
  simp only [cpu_locks_eq, hw, accessed_oam_row_eq, hblk, bind_ok, ↓reduceIte, bug_row_none hr]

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

/-- A CPU write to OAM changes OAM alone, as its type says: it hands on
OAM, and no more of the PPU. -/
theorem write_same {p p' : ppu.Ppu} {a : U16} {v : U8} {dma : Bool}
    (h : ppu.oam_bug.Ppu.cpu_write_oam_area p a v dma = ok p') :
    p' = mem_frame.mem p p.core.vram p'.core.oam p.core.d.oam_latches := by
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b <;> cases dma <;> simp only [Bool.false_eq_true, ↓reduceIte] at h
  case false.true => cases Result.ok_injective h; rfl
  all_goals (obtain ⟨_, -, h⟩ := bind_eq_ok h; cases Result.ok_injective h; rfl)

/-- A CPU write to OAM keeps HBlank's, VBlank's, the LCD off's and line 0's
states: it changes OAM alone (`write_same`), which they do not read
(`MemFrame.lean`). -/
-- @assumes mapping-oam-write
theorem write_keeps_of {p p' : ppu.Ppu} {a : U16} {v : U8}
    (hw : ppu.oam_bug.Ppu.cpu_write_oam_area p a v false = ok p') :
    ppu.display.glue.hblank.hblank_at p' = ppu.display.glue.hblank.hblank_at p ∧
      ppu.display.glue.vblank.vblank_at p' = ppu.display.glue.vblank.vblank_at p ∧
      ppu.display.glue.lcd.off_at p' = ppu.display.glue.lcd.off_at p ∧
      ppu.display.glue.lcd.first_at p' = ppu.display.glue.lcd.first_at p := by
  rw [write_same hw]
  open mem_frame in
  exact ⟨mem_hblank_at p _ _ _, mem_vblank_at p _ _ _, mem_off_at p _ _ _, mem_first_at p _ _ _⟩

end ceres_core.oam_write
