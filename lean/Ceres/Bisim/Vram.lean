import Ceres.Bisim.LineDot
open Aeneas Aeneas.Std Result

/-!
# VRAM, ceres's side and the line's

The line holds VRAM (`NetLine.vram`); ceres's PPU holds it in `Vram`. They are
related by `VramCopy`: a DMG's bank (the first) and the 8192 bytes the CPU
addresses at 8000 to 9FFF alike. What keeps the relation through a step that
writes no VRAM is that ceres's PPU writes none of its own (`ppu-keeps-vram`).
-/

namespace ceres_core.bisim

/-- The line holds ceres's VRAM. -/
def VramCopy (p : ppu.Ppu) (n : ceres_core.linedot.NetLine) : Prop :=
  p.core.vram.vbk = false ∧ ∀ a : Nat, a < 8192 → p.core.vram.bytes.val[a]! = n.vram a

/-- A step of ceres's state `S`, whose PPU is `ppuOf s`, leaves the PPU's VRAM
as it was. -/
def KeepsVramBy {S I O : Type} (step : S → I → Result (O × S)) (ppuOf : S → ppu.Ppu) : Prop :=
  ∀ s i o s', step s i = ok (o, s') → (ppuOf s').core.vram = (ppuOf s).core.vram

/-- Where ceres's PPU writes no VRAM and the line's step leaves its own, the
relation holds after the step. -/
-- @assumes ppu-keeps-vram
theorem vramCopy_step {S I O : Type} {step : S → I → Result (O × S)} {ppuOf : S → ppu.Ppu}
    (K : KeepsVramBy step ppuOf) {s s' : S} {i : I} {o : O}
    {n n' : ceres_core.linedot.NetLine} (h : VramCopy (ppuOf s) n)
    (hs : step s i = ok (o, s')) (hn : n'.vram = n.vram) : VramCopy (ppuOf s') n' := by
  unfold VramCopy at *
  rw [K s i o s' hs, hn]
  exact h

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

/-- The OAM DMA's byte from VRAM: ceres's DMA reads its PPU's VRAM
(`Gb::dma_read`, `Vram::read`, no lock), the netlist's DMA puts its address
alone on VRAM's lines and OAM's data lines follow VRAM's
(`mapping-dma-vram-byte`); where the line holds ceres's VRAM, both copy the
line's byte at the source. -/
-- @assumes mapping-dma-vram-byte
theorem dma_vram_byte {p : ppu.Ppu} {n : ceres_core.linedot.NetLine} (h : VramCopy p n)
    {src : Std.U16} (hlo : 32768 ≤ src.val) (hhi : src.val < 40960) :
    ppu.vram.Vram.read p.core.vram src = ok (n.vram (src.val - 32768)) := by
  rw [vram_read_eq h.1 hlo hhi, h.2 _ (by omega)]

end ceres_core.bisim
