import Ceres.Bisim.LineDot
import Ceres.Bisim.Locks
open Aeneas Aeneas.Std Result

/-!
# VRAM, ceres's side and the line's

The line holds VRAM (`NetLine.vram`); ceres holds it in `Vram`, beside its
PPU. They are related by `VramCopy`: a DMG's bank (the first) and the 8192
bytes the CPU addresses at 8000 to 9FFF alike. The PPU's dots take VRAM as
`&Vram` and give none back, so no step but the CPU's write changes it.
-/

namespace ceres_core.bisim

/-- The line holds ceres's VRAM. -/
def VramCopy (m : ppu.vram.Vram) (n : ceres_core.linedot.NetLine) : Prop :=
  m.vbk = false ∧ ∀ a : Nat, a < 8192 → m.bytes.val[a]! = n.vram a

/-- Ceres's read of its VRAM's first bank (`Vram::read`), at 8000 to 9FFF:
the byte at the address less 8000. -/
theorem vram_read_eq {v : ppu.vram.Vram} {addr : Std.U16} (hv : v.vbk = false)
    (hlo : 32768 ≤ addr.val) (hhi : addr.val < 40960) :
    ppu.vram.Vram.read v addr = ok (v.bytes.val[addr.val - 32768]!) := by
  have hmask : (addr &&& 8191#u16).val = addr.val - 32768 := by
    have : (addr &&& 8191#u16).val = addr.val &&& 8191 := by simp
    rw [this]
    have h8 : (8191 : Nat) = 2 ^ 13 - 1 := by norm_num
    rw [h8, Nat.and_two_pow_sub_one_eq_mod]
    omega
  unfold ppu.vram.Vram.read ppu.vram.Vram.vram_at_bank ppu.vram.Vram.index
  simp [hv, ppu.vram.Vram.SIZE_GB]
  have hz : UScalar.cast UScalarTy.U16 (UScalar.cast_fromBool UScalarTy.U8 false) = 0#u16 := by
    decide
  simp only [lift, bind_ok, hz]
  have hm0 : (0#u16 * 8192#u16 : Result Std.U16) = ok 0#u16 := by rfl
  rw [hm0]
  simp only [bind_ok]
  obtain ⟨z, hzz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.add_spec (x := addr &&& 8191#u16) (y := 0#u16) (by have := hmask; scalar_tac))
  rw [hzz]
  simp only [bind_ok]
  have hzv' : z.val = addr.val - 32768 := by simpa [hmask] using hzv
  have hcast : (UScalar.cast UScalarTy.Usize z).val = addr.val - 32768 := by scalar_tac
  have hlen16 : v.bytes.val.length = 16384 := by
    simp
  have hlen : (UScalar.cast UScalarTy.Usize z).val < v.bytes.length := by
    simp only [Array.length]
    omega
  obtain ⟨b, hb, hbv⟩ := ceres_core.scan.spec_ok_exists
    (Array.index_usize_spec v.bytes (UScalar.cast UScalarTy.Usize z) hlen)
  rw [hb, hbv]
  congr 1
  have hi : addr.val - 32768 < v.bytes.val.length := by omega
  simp only [List.getElem?_eq_getElem hi, Option.getD_some]
  simp [hcast]

/-- The OAM DMA's byte from VRAM: ceres's DMA reads its VRAM
(`Gb::dma_read`, `Vram::read`, no lock), the netlist's DMA puts its address
alone on VRAM's lines and OAM's data lines follow VRAM's
(`mapping-dma-vram-byte`); where the line holds ceres's VRAM, both copy the
line's byte at the source. -/
-- @assumes mapping-dma-vram-byte
theorem dma_vram_byte {m : ppu.vram.Vram} {n : ceres_core.linedot.NetLine} (h : VramCopy m n)
    {src : Std.U16} (hlo : 32768 ≤ src.val) (hhi : src.val < 40960) :
    ppu.vram.Vram.read m src = ok (n.vram (src.val - 32768)) := by
  rw [vram_read_eq h.1 hlo hhi, h.2 _ (by omega)]

/-! ### The CPU's access, under ceres's locks

Ceres's reads and writes of VRAM as its locks leave them: where its PPU's
state has them on, FF and nothing; off, VRAM's byte. That the netlist's
access falls where the line compares it with these is `mapping-vram-access`. -/

/-- Ceres's read of VRAM at `addr` (8000 to 9FFF) with its locks off, a DMG's,
its first bank: the byte at `addr - 8000`. -/
-- @assumes mapping-vram-access
theorem read_vram_open {p : ppu.Ppu} {m : ppu.vram.Vram} {addr : U16} (hm : p.core.model = .DmgB)
    (hl : (locksOf p).vram_read_blocked = false) (hv : m.vbk = false)
    (hlo : 32768 ≤ addr.val) (hhi : addr.val < 40960) :
    ppu.vram.Ppu.read_vram p m addr = ok (m.bytes.val[addr.val - 32768]!) := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hb : ppu.display.bus.Ppu.vram_read_blocked p = ok false := by
    simp [ppu.display.bus.Ppu.vram_read_blocked, cpu_locks_eq, ppu.display.cgb_c.PpuCore.cgb_c_vram_blocked,
      ppu.display.cgb_c.PpuCore.cgb_c_timing, hcgb, hl]
  have hmask : (addr &&& 8191#u16).val = addr.val - 32768 := by
    have : (addr &&& 8191#u16).val = addr.val &&& 8191 := by simp
    rw [this]
    have h8 : (8191 : Nat) = 2 ^ 13 - 1 := by norm_num
    rw [h8, Nat.and_two_pow_sub_one_eq_mod]
    omega
  unfold ppu.vram.Ppu.read_vram
  rw [hb]
  simp only [bind_ok, Bool.false_eq_true, ↓reduceIte]
  unfold ppu.vram.Vram.read ppu.vram.Vram.vram_at_bank ppu.vram.Vram.index
  simp [hv, ppu.vram.Vram.SIZE_GB]
  have hz : UScalar.cast UScalarTy.U16 (UScalar.cast_fromBool UScalarTy.U8 false) = 0#u16 := by
    decide
  simp only [lift, bind_ok, hz]
  have hm0 : (0#u16 * 8192#u16 : Result U16) = ok 0#u16 := by rfl
  rw [hm0]
  simp only [bind_ok]
  obtain ⟨z, hzz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.add_spec (x := addr &&& 8191#u16) (y := 0#u16) (by have := hmask; scalar_tac))
  rw [hzz]
  simp only [bind_ok]
  have hzv' : z.val = addr.val - 32768 := by simpa [hmask] using hzv
  have hcast : (UScalar.cast UScalarTy.Usize z).val = addr.val - 32768 := by scalar_tac
  have hlen16 : m.bytes.val.length = 16384 := by
    have := m.bytes.property
    simpa using this
  have hlen : (UScalar.cast UScalarTy.Usize z).val < m.bytes.length := by
    simp only [Array.length]
    omega
  obtain ⟨b, hb, hbv⟩ := ceres_core.scan.spec_ok_exists
    (Array.index_usize_spec m.bytes (UScalar.cast UScalarTy.Usize z) hlen)
  rw [hb, hbv]
  congr 1
  have hi : addr.val - 32768 < m.bytes.val.length := by omega
  simp only [List.getElem?_eq_getElem hi, Option.getD_some]
  simp [hcast]

/-- Ceres's write of VRAM at `addr` (8000 to 9FFF) with its lock off, a DMG's,
its first bank: that byte set and no other changed. -/
-- @assumes mapping-vram-access
theorem write_vram_open {p : ppu.Ppu} {m : ppu.vram.Vram} {addr : U16} {v : U8}
    (hm : p.core.model = .DmgB)
    (hl : (locksOf p).vram_write_blocked = false) (hv : m.vbk = false)
    (hlo : 32768 ≤ addr.val) (hhi : addr.val < 40960) :
    ∃ q, ppu.vram.Ppu.write_vram p m addr v = ok q ∧ q.vbk = false ∧
      ∀ a, q.bytes.val[a]! = if a = addr.val - 32768 then v else m.bytes.val[a]! := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hb : ppu.display.bus.Ppu.vram_write_blocked p = ok false := by
    simp [ppu.display.bus.Ppu.vram_write_blocked, cpu_locks_eq, ppu.display.cgb_c.PpuCore.cgb_c_vram_blocked,
      ppu.display.cgb_c.PpuCore.cgb_c_timing, hcgb, hl]
  have hmask : (addr &&& 8191#u16).val = addr.val - 32768 := by
    have : (addr &&& 8191#u16).val = addr.val &&& 8191 := by simp
    rw [this]
    have h8 : (8191 : Nat) = 2 ^ 13 - 1 := by norm_num
    rw [h8, Nat.and_two_pow_sub_one_eq_mod]
    omega
  unfold ppu.vram.Ppu.write_vram
  rw [hb]
  simp only [bind_ok, Bool.false_eq_true, ↓reduceIte]
  unfold ppu.vram.Vram.write ppu.vram.Vram.index
  simp [hv, ppu.vram.Vram.SIZE_GB]
  have hz : UScalar.cast_fromBool UScalarTy.U16 false = 0#u16 := by decide
  have hm0 : (0#u16 * 8192#u16 : Result U16) = ok 0#u16 := by rfl
  simp only [lift, bind_ok, hz, hm0]
  obtain ⟨z, hzz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.add_spec (x := addr &&& 8191#u16) (y := 0#u16) (by have := hmask; scalar_tac))
  rw [hzz]
  simp only [bind_ok]
  have hzv' : z.val = addr.val - 32768 := by simpa [hmask] using hzv
  have hcast : (UScalar.cast UScalarTy.Usize z).val = addr.val - 32768 := by scalar_tac
  have hlen16 : m.bytes.val.length = 16384 := by
    have := m.bytes.property
    simpa using this
  have hlen : (UScalar.cast UScalarTy.Usize z).val < m.bytes.length := by
    simp only [Array.length]
    omega
  obtain ⟨arr, hup, hupv⟩ := ceres_core.scan.spec_ok_exists
    (Array.update_spec m.bytes (UScalar.cast UScalarTy.Usize z) v hlen)
  rw [hup]
  simp only [bind_ok]
  refine ⟨_, rfl, rfl, fun a => ?_⟩
  simp only [getElem!_def]
  show arr.val[a]?.getD default = _
  rw [hupv]
  simp only [Std.Array.set, hcast]
  rw [Std.Array.from_val]
  have hi : addr.val - 32768 < m.bytes.val.length := by omega
  by_cases h : a = addr.val - 32768
  · simp only [h, List.getElem?_set_self hi, Option.getD_some, eq_self_iff_true, if_true]
  · simp only [List.getElem?_set_ne (Ne.symm h), h, ite_false]

/-- Ceres's read of VRAM with its lock on, a DMG's: FF. -/
-- @assumes mapping-vram-access
theorem read_vram_locked {p : ppu.Ppu} {m : ppu.vram.Vram} {addr : U16} (hm : p.core.model = .DmgB)
    (hl : (locksOf p).vram_read_blocked = true) :
    ppu.vram.Ppu.read_vram p m addr = ok 255#u8 := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hb : ppu.display.bus.Ppu.vram_read_blocked p = ok true := by
    simp [ppu.display.bus.Ppu.vram_read_blocked, cpu_locks_eq, ppu.display.cgb_c.PpuCore.cgb_c_vram_blocked,
      ppu.display.cgb_c.PpuCore.cgb_c_timing, hcgb, hl]
  unfold ppu.vram.Ppu.read_vram
  rw [hb]
  simp

/-- Ceres's write of VRAM with its lock on, a DMG's: nothing. -/
-- @assumes mapping-vram-access
theorem write_vram_locked {p : ppu.Ppu} {m : ppu.vram.Vram} {addr : U16} {v : U8}
    (hm : p.core.model = .DmgB)
    (hl : (locksOf p).vram_write_blocked = true) :
    ppu.vram.Ppu.write_vram p m addr v = ok m := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hb : ppu.display.bus.Ppu.vram_write_blocked p = ok true := by
    simp [ppu.display.bus.Ppu.vram_write_blocked, cpu_locks_eq, ppu.display.cgb_c.PpuCore.cgb_c_vram_blocked,
      ppu.display.cgb_c.PpuCore.cgb_c_timing, hcgb, hl]
  unfold ppu.vram.Ppu.write_vram
  rw [hb]
  simp

end ceres_core.bisim
