import Ceres.Bisim.VBlankGlue
open Aeneas Aeneas.Std Result

/-!
# The LCD turned off

Kani proves the two sides' halves of the LCD turned off as the line's dot
takes it (a bit of each dot's input, `mapping-lcd-switch-dot`):

- ceres's (`glue_lcd_off`, `ceres-core/src/ppu/display/glue/lcd.rs`): from
  any DMG-B's PPU in DMG mode at single speed, the LCD on and its timing
  sound (`lcd_off_from`), the CPU's LCDC write clearing bit 7
  (`Ppu::write_lcdc`) leaves it off (`off_at`: at `LcdOn`, not sleeping),
  OAM as it was. `KaniLcdOff` is that claim, `lcd_off_write` puts it in the
  write.
- the netlist's (`netlist_rest_reset`,
  `ceres-core/src/ppu/display/background/relation/rest.rs`): from any scan,
  the pipeline out of mode 3 in the scan's, HBlank's, VBlank's or the
  reset's shape, the line's dot under the reset (`off_dot`) leaves the scan
  reset and the pipeline as the reset holds it (`reset_rest`). `KaniOff` is
  that claim, `off_dot_rest` puts it in the dot.

Where the line's relation holds ceres's PPU, it is in the frame the glue
takes (`frame_ok`, or mode 3's `in_frame`): the LCD on, and, out of mode 3,
where turning it off starts from (`frame_lcd_off_from`).
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue.lcd
open ceres_core.ppu.display.glue.scan (frame_ok scan_frame scan_at tail_at tail_from
  mode3_start_at)
open ceres_core.ppu.display.glue.hblank (hblank_at hblank_line_at)
open ceres_core.ppu.display.glue.vblank (vblank_at)
open ceres_core.ppu.display.background.relation.rest (off_dot off_agrees reset_rest scan_reset
  hblank_rest pipe_at)
open ceres_core.ppu.display.glue (in_frame)
open ceres_core.bisim (bind_eq_ok)

/-- What Kani's `glue_lcd_off` proves. -/
def KaniLcdOff : Prop :=
  ∀ ppu ints k, lcd_off_from ppu = ok true → ∃ p, lcd_off_agrees ppu ints k = ok (true, p)

/-- What Kani's `netlist_rest_reset` proves. -/
def KaniOff : Prop :=
  ∀ scan pipe h pat first second, off_agrees scan pipe h pat first second = ok true

/-- The LCD's bit of the PPU's LCDC, which `tick_t_cycle` reads before it
runs the display. -/
def lcdOn (p : ppu.Ppu) : Bool := (p.core.lcdc &&& 128#u8) != 0#u8

/-! ### The frame the glue takes -/

/-- In the frame the glue takes, the LCD is on, and turning it off starts
from there. -/
theorem frame_lcd_off_from {p : ppu.Ppu} (h : frame_ok p = ok true) :
    lcd_off_from p = ok true ∧ lcdOn p = true := by
  unfold frame_ok at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
  obtain ⟨b3, -, h⟩ := bind_eq_ok h
  obtain ⟨b4, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, bne_iff_ne, ne_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨h0, h1⟩, h2⟩, h3⟩, h4⟩, -⟩, -⟩, -⟩, -⟩, -⟩, -⟩, -⟩ := h
  subst h0 h1 h4
  have hcm : p.core.cgb_mode = CgbMode.Dmg := by
    cases hc : p.core.cgb_mode <;> simp only [hc] at hb1 <;> first | rfl | simp at hb1
  refine ⟨?_, by simp [lcdOn, h3]⟩
  simp only [lcd_off_from, dmg_frame, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok,
    lift, hb, hcm, ppu.LCDC_ON_B, h2, hb2]
  simp [h3]

/-- In mode 3's frame, the LCD is on. -/
theorem in_frame_lcd {p : ppu.Ppu} (h : in_frame p = ok true) : lcdOn p = true := by
  unfold in_frame at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, bne_iff_ne, ne_eq] at h
  simp only [lcdOn, bne_iff_ne, ne_eq]
  tauto

/-- The scan's frame is the glue's. -/
theorem scan_frame_ok {p : ppu.Ppu} (h : scan_frame p = ok true) : frame_ok p = ok true := by
  unfold scan_frame at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · simp [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref] at h
  · exact hb

theorem scan_at_frame {p : ppu.Ppu} {c h} (hs : scan_at p c h = ok true) :
    frame_ok p = ok true := by
  unfold scan_at at hs
  obtain ⟨b, hb, hs'⟩ := bind_eq_ok hs
  cases b
  · simp at hs'
  · exact scan_frame_ok hb

theorem tail_at_frame {p : ppu.Ppu} {c h} (ht : tail_at p c h = ok true) :
    frame_ok p = ok true := by
  unfold tail_at at ht
  split at ht
  · simp at ht
  obtain ⟨b, hb, ht'⟩ := bind_eq_ok ht
  cases b
  · simp at ht'
  · exact scan_frame_ok hb

theorem tail_from_frame {p : ppu.Ppu} {c h} (ht : tail_from p c h = ok true) :
    frame_ok p = ok true := by
  unfold tail_from at ht
  split at ht
  · exact scan_at_frame ht
  · split at ht
    · exact tail_at_frame ht
    · simp at ht

theorem mode3_start_at_frame {p : ppu.Ppu} {c} (hm : mode3_start_at p c = ok true) :
    frame_ok p = ok true := by
  unfold mode3_start_at at hm
  obtain ⟨b, hb, hm'⟩ := bind_eq_ok hm
  cases b
  · simp at hm'
  · exact tail_at_frame hb

theorem hblank_line_at_frame {p : ppu.Ppu} {line} (h : hblank_line_at p line = ok true) :
    frame_ok p = ok true := by
  unfold hblank_line_at at h
  obtain ⟨b, hb, h'⟩ := bind_eq_ok h
  cases b
  · simp at h'
  · exact scan_frame_ok hb

theorem hblank_at_frame {p : ppu.Ppu} (h : hblank_at p = ok true) : frame_ok p = ok true := by
  unfold hblank_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at h
  exact hblank_line_at_frame h

theorem vblank_at_frame {p : ppu.Ppu} (h : vblank_at p = ok true) : frame_ok p = ok true := by
  unfold vblank_at at h
  obtain ⟨b, hb, h'⟩ := bind_eq_ok h
  cases b
  · simp at h'
  · exact hb

/-! ### The claims in the dot -/

/-- The LCD turned off: from where turning it off starts, the CPU's LCDC
write clearing bit 7 goes through, and leaves the PPU off, OAM as it was. -/
-- @assumes mapping-lcd-switch-dot
-- @assumes lcd-off-clears-frame
theorem lcd_off_write (k : KaniLcdOff) {p : ppu.Ppu} (h : lcd_off_from p = ok true) :
    ∃ p' i', ppu.Ppu.write_lcdc p (p.core.lcdc &&& ~~~ ppu.LCDC_ON_B) noInts = ok (p', i') ∧
      off_at p' = ok true ∧ OamKept p p' := by
  obtain ⟨p0, h0⟩ := k p noInts 0#u8 h
  unfold lcd_off_agrees at h0
  obtain ⟨_, -, h0⟩ := bind_eq_ok h0
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift, bind_ok] at h0
  obtain ⟨⟨p', i'⟩, hw, h0⟩ := bind_eq_ok h0
  obtain ⟨b, hb, h0⟩ := bind_eq_ok h0
  obtain ⟨_, -, h0⟩ := bind_eq_ok h0
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h0
  obtain ⟨⟨rfl, -⟩, rfl⟩ := h0
  refine ⟨p', i', hw, hb, fun k' => ?_⟩
  obtain ⟨p1, h1⟩ := k p noInts k' h
  unfold lcd_off_agrees at h1
  obtain ⟨byte, hbyte, h1⟩ := bind_eq_ok h1
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift, bind_ok, hw] at h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨byte', hbyte', h1⟩ := bind_eq_ok h1
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, decide_eq_true_eq] at h1
  obtain ⟨⟨-, he⟩, -⟩ := h1
  rw [hbyte, hbyte', he]

/-- The line's dot under the LCD's reset: from the pipeline out of mode 3
in the scan's (at its last edge `pat`), HBlank's, VBlank's or the reset's
shape, it goes through, and leaves the scan reset and the pipeline as the
reset holds it. -/
-- @assumes lcd-off-in-mode3
-- @assumes pipeline-resets
theorem off_dot_rest (k : KaniOff) {scan pipe h pat first second} (hm : pipe.mode3 = false)
    (hp : hblank_rest pipe = ok true ∨ pipe_at pipe pat = ok true ∨ reset_rest pipe = ok true) :
    ∃ s p, off_dot scan pipe h first second = ok (s, p) ∧ scan_reset s = ok true ∧
      reset_rest p = ok true := by
  have h0 := k scan pipe h pat first second
  unfold off_agrees at h0
  obtain ⟨b, hb, h0⟩ := bind_eq_ok h0
  obtain ⟨b1, hb1, h0⟩ := bind_eq_ok h0
  obtain ⟨b2, hb2, h0⟩ := bind_eq_ok h0
  have hc : b = true ∨ b1 = true ∨ b2 = true := by
    rcases hp with hp | hp | hp
    · exact Or.inl (Result.ok_injective (hb.symm.trans hp))
    · exact Or.inr (Or.inl (Result.ok_injective (hb1.symm.trans hp)))
    · exact Or.inr (Or.inr (Result.ok_injective (hb2.symm.trans hp)))
  split at h0
  · obtain ⟨⟨s, p⟩, hd, h0⟩ := bind_eq_ok h0
    obtain ⟨b3, hb3, h0⟩ := bind_eq_ok h0
    obtain ⟨b4, hb4, h0⟩ := bind_eq_ok h0
    simp only [Result.ok.injEq, Bool.and_eq_true] at h0
    obtain ⟨rfl, rfl⟩ := h0
    exact ⟨s, p, hd, hb3, hb4⟩
  · rename_i hne
    exfalso
    rcases hc with rfl | rfl | rfl <;> simp_all

end ceres_core.glue
