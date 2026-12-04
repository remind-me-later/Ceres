import Ceres.Bisim.OamWrite
open Aeneas Aeneas.Std Result

/-!
# The CPU's OAM reads, ceres's side

On the DMG, ceres's CPU read of OAM (`Ppu::cpu_read_oam_area`, below FEA0)
takes OAM's byte where its locks are off and no OAM DMA holds OAM
(`read_plain`), and FF otherwise. A read FF leaves the PPU as it was but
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

/-- The DMG's CPU read of OAM's byte `addr - FE00`, its locks off, no OAM
DMA: OAM's byte, the PPU kept. -/
-- @assumes mapping-oam-read
theorem read_plain {p : ppu.Ppu} {addr : U16} (hlo : 65024 ≤ addr.val) (hhi : addr.val < 65184)
    (hw : p.core.d.cpu.oam_write_blocked = false) (hr : p.core.d.cpu.oam_read_blocked = false) :
    ppu.oam_bug.Ppu.cpu_read_oam_area p addr false =
      (do let b ← ppu.display.glue.oam_byte p ⟨BitVec.ofNat 8 (addr.val - 65024)⟩; ok (b, p)) := by
  rw [oam_byte_read p hlo hhi]
  unfold ppu.oam_bug.Ppu.cpu_read_oam_area
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.Display.impl.cpu, hw, hr,
    bind_ok, Bool.false_eq_true, ↓reduceIte, unusable_lt hhi]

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
