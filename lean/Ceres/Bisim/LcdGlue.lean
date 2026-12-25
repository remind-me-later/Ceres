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
  mode3_start_at line_of scan_pace tail_pace)
open ceres_core.ppu.display.glue.hblank (hblank_at hblank_line_at)
open ceres_core.ppu.display.glue.vblank (vblank_at)
open ceres_core.ppu.display.background.relation.rest (reset_rest hblank_rest pipe_at
  first_pipe_at)
open ceres_core.ppu.display.objects.relation (off_dot off_agrees first_side_at)
open ceres_core.ppu.display.glue (in_frame dot_done)
open ceres_core.ppu.display.objects.relation (CeresSide)
open ceres_core.bisim (bind_eq_ok)

variable {vram : ppu.vram.Vram}

/-- What Kani's `glue_lcd_off` proves. -/
-- @kani ppu::display::glue::proofs::glue_lcd_off
def KaniLcdOff : Prop :=
  ∀ ppu ints k, lcd_off_from ppu = ok true → ∃ p, lcd_off_agrees ppu ints k = ok (true, p)

/-- What Kani's `netlist_rest_reset` proves. -/
-- @kani ppu::display::background::bisim::netlist_rest_reset
def KaniOff : Prop :=
  ∀ net pipe h pat first second, off_agrees net pipe h pat first second = ok true

/-- The LCD's bit of the PPU's LCDC, which `tick_t_cycle` reads before it
runs the display. -/
def lcdOn (p : ppu.Ppu) : Bool := (p.core.lcdc &&& 128#u8) != 0#u8

/-! ### The frame the glue takes -/

/-- In the frame the glue takes, the LCD is on, and turning it off starts
from there. -/
theorem frame_lcd_off_from {p : ppu.Ppu} (h : frame_ok p = ok true) :
    lcd_off_from p = ok true ∧ lcdOn p = true := by
  refine ⟨by simp [lcd_off_from, h], ?_⟩
  unfold frame_ok at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true, bne_iff_ne, ne_eq] at h
  simp only [lcdOn, bne_iff_ne, ne_eq]
  tauto

/-- In mode 3's frame, the LCD is on. -/
theorem in_frame_lcd {p : ppu.Ppu} (h : in_frame p = ok true) : lcdOn p = true := by
  unfold in_frame at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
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

/-- What Kani's `glue_lcd_on` proves. -/
-- @kani ppu::display::glue::proofs::glue_lcd_on
def KaniLcdOn : Prop :=
  ∀ ppu vram ints k, lcd_on_from ppu = ok true → ∃ p, lcd_on_agrees ppu vram ints k = ok (true, p)

/-- What Kani's `glue_first_*` prove. -/
-- @kani ppu::display::glue::proofs::glue_first_line
-- @kani ppu::display::glue::proofs::glue_first_mode3
-- @kani ppu::display::glue::proofs::glue_first_oam_lock
-- @kani ppu::display::glue::proofs::glue_first_palettes_lock
-- @kani ppu::display::glue::proofs::glue_first_vram_lock
def KaniFirst : Prop :=
  ∀ ppu vram ints k, first_from ppu = ok true → ∃ p, first_agrees ppu vram ints k = ok (true, p)

/-- Latches that are what `latches_of` had them are read the same. -/
theorem latches_of_are {p q : ppu.Ppu} {l} (h : ppu.display.glue.latches_of p = ok l)
    (h' : ppu.display.glue.latches_are q l = ok true) :
    ppu.display.glue.latches_of q = ppu.display.glue.latches_of p := by
  obtain ⟨y, x⟩ := latches_are_eq h h'
  simp only [ppu.display.glue.latches_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok,
    y, x]

/-- What the LCD's switch keeps of ceres's PPU: OAM, the CPU's registers and the
mixer's SCX. -/
def SwitchKept (p p' : ppu.Ppu) : Prop :=
  OamSame p p' ∧ p'.core.mixer_scx = p.core.mixer_scx

/-- No match of WY's in the frame, an M-cycle at its start: the LCD off's. -/
def unmatchedB : ppu.display.glue.wy.Began := { matched := false, run := 0#u8 }

theorem unmatched_eq {k k' : ppu.display.glue.Any}
    (h : ppu.display.glue.lcd.unmatched k = ok k') : k' = anyOf k.byte := by
  unfold ppu.display.glue.lcd.unmatched at h
  exact (Result.ok_injective h).symm

/-- The LCD turned off: from where turning it off starts, the CPU's LCDC
write clearing bit 7 goes through, and leaves the PPU off, drawing line 0
(LCDC's object size as it was), OAM and its latches as they were. -/
-- @assumes lcd-off-clears-frame
-- @assumes mapping-lcd-switch-dot
theorem lcd_off_write (k : KaniLcdOff) {p : ppu.Ppu} (h : lcd_off_from p = ok true) :
    ∃ p' i', ppu.Ppu.write_lcdc p (p.core.lcdc &&& ~~~ ppu.LCDC_ON_B) noInts = ok (p', i') ∧
      off_at p' = ok true ∧
      (SwitchKept p p' ∧ ppu.display.glue.wy.wy_follows p' unmatchedB = ok true) ∧
      ppu.display.glue.latches_of p' = ppu.display.glue.latches_of p ∧
      ∀ L, line_of p = ok L → line_of p' = ok { L with ly := 0#u8 } := by
  obtain ⟨p0, h0⟩ := k p noInts (anyOf 0#u8) h
  unfold lcd_off_agrees at h0
  obtain ⟨_, hu, h0⟩ := bind_eq_ok h0
  obtain rfl := unmatched_eq hu
  obtain ⟨was, hwas, h0⟩ := bind_eq_ok h0
  obtain ⟨lat, hlat, h0⟩ := bind_eq_ok h0
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift, bind_ok] at h0
  obtain ⟨⟨p', i'⟩, hw, h0⟩ := bind_eq_ok h0
  obtain ⟨b, hb, h0⟩ := bind_eq_ok h0
  obtain ⟨b1, hb1, h0⟩ := bind_eq_ok h0
  obtain ⟨b2, hb2, h0⟩ := bind_eq_ok h0
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h0
  obtain ⟨⟨⟨rfl, rfl⟩, rfl⟩, rfl⟩ := h0
  have g0 := kept_of_eq hwas
  have g1 := keeps_eq hb1
  refine ⟨p', i', hw, hb, ⟨⟨⟨fun n => ?_, g1.2.2.1.trans g0.2.2.1.symm⟩,
    (keeps_mixer hb1).trans (kept_of_mixer hwas : was.mixer_scx = _)⟩, g1.2.2.2 rfl⟩, latches_of_are hlat hb2,
    fun L hL => ?_⟩
  · obtain ⟨p1, h1⟩ := k p noInts (anyOf n) h
    unfold lcd_off_agrees at h1
    obtain ⟨_, hu', h1⟩ := bind_eq_ok h1
    obtain rfl := unmatched_eq hu'
    obtain ⟨was', hwas', h1⟩ := bind_eq_ok h1
    obtain ⟨_, -, h1⟩ := bind_eq_ok h1
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift, bind_ok, hw] at h1
    obtain ⟨_, -, h1⟩ := bind_eq_ok h1
    obtain ⟨b3, hb3, h1⟩ := bind_eq_ok h1
    obtain ⟨_, -, h1⟩ := bind_eq_ok h1
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h1
    obtain ⟨⟨⟨-, rfl⟩, -⟩, -⟩ := h1
    exact (keeps_eq hb3).2.1.trans (kept_of_eq hwas').2.1.symm
  · have hl := g1.1
    have hl' := g0.1
    rw [hL] at hl'
    obtain rfl := Result.ok_injective hl'
    exact hl

/-- The LCD turned on: from the LCD off, the CPU's LCDC write setting bit 7
goes through, and the PPU's dot after it (on the write's interrupts) leaves
line 0's first dot's start after the write's, the line drawn, OAM and its
latches as they were. -/
-- @assumes mapping-lcd-switch-dot
theorem lcd_on_dot (k : KaniLcdOn) {p : ppu.Ppu} (h : lcd_on_from p = ok true) :
    ∃ p1 i1 p2 i2, ppu.Ppu.write_lcdc p (p.core.lcdc ||| ppu.LCDC_ON_B) noInts = ok (p1, i1) ∧
      ppuDot vram p1 i1 = ok (p2, i2) ∧ first_at p2 = ok true ∧ first_dot_of p2 = ok 1#i32 ∧
      (SwitchKept p p2 ∧ (ppu.display.glue.wy.wy_follows p unmatchedB = ok true →
        ppu.display.glue.wy.wy_follows p2 unmatchedB = ok true)) ∧
      ppu.display.glue.latches_of p2 = ppu.display.glue.latches_of p ∧
      line_of p2 = line_of p := by
  obtain ⟨p0, h0⟩ := k p vram noInts (anyOf 0#u8) h
  unfold lcd_on_agrees at h0
  obtain ⟨_, hu, h0⟩ := bind_eq_ok h0
  obtain rfl := unmatched_eq hu
  obtain ⟨was, hwas, h0⟩ := bind_eq_ok h0
  obtain ⟨lat, hlat, h0⟩ := bind_eq_ok h0
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift, bind_ok] at h0
  obtain ⟨⟨p1, i1⟩, hw, h0⟩ := bind_eq_ok h0
  obtain ⟨⟨p2, i2⟩, hr1, h0⟩ := bind_eq_ok h0
  obtain ⟨⟨p3, i3⟩, hr2, h0⟩ := bind_eq_ok h0
  obtain ⟨b, hb, h0⟩ := bind_eq_ok h0
  obtain ⟨d, hd, h0⟩ := bind_eq_ok h0
  obtain ⟨b1, hb1, h0⟩ := bind_eq_ok h0
  obtain ⟨b2, hb2, h0⟩ := bind_eq_ok h0
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, decide_eq_true_eq] at h0
  obtain ⟨⟨⟨⟨rfl, rfl⟩, rfl⟩, rfl⟩, rfl⟩ := h0
  have hdot : ppuDot vram p1 i1 = ok (p3, i3) := by simp [ppuDot, hr1, hr2]
  refine ⟨p1, i1, p3, i3, hw, hdot, hb, hd, ⟨⟨⟨fun n => ?_, (keeps_of hwas hb1).2.2.1⟩,
    (keeps_of hwas hb1).2.2.2.2⟩, (keeps_of hwas hb1).2.2.2.1 (by decide)⟩,
    latches_of_are hlat hb2, (keeps_of hwas hb1).1⟩
  obtain ⟨q, hq⟩ := k p vram noInts (anyOf n) h
  unfold lcd_on_agrees at hq
  obtain ⟨_, hu', hq⟩ := bind_eq_ok hq
  obtain rfl := unmatched_eq hu'
  obtain ⟨was', hwas', hq⟩ := bind_eq_ok hq
  obtain ⟨_, -, hq⟩ := bind_eq_ok hq
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift, bind_ok] at hq
  obtain ⟨⟨q1, j1⟩, hw', hq⟩ := bind_eq_ok hq
  rw [hw] at hw'
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hw')
  obtain ⟨⟨q2, j2⟩, hr1', hq⟩ := bind_eq_ok hq
  rw [hr1] at hr1'
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hr1')
  obtain ⟨⟨q3, j3⟩, hr2', hq⟩ := bind_eq_ok hq
  rw [hr2] at hr2'
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hr2')
  obtain ⟨_, -, hq⟩ := bind_eq_ok hq
  obtain ⟨_, -, hq⟩ := bind_eq_ok hq
  obtain ⟨b3, hb3, hq⟩ := bind_eq_ok hq
  obtain ⟨_, -, hq⟩ := bind_eq_ok hq
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at hq
  obtain ⟨⟨⟨-, rfl⟩, -⟩, -⟩ := hq
  exact (keeps_of hwas' hb3).2.1

/-- A dot of line 0 before mode 3's loop: it goes through, and leaves the
next dot's start, the line drawn, OAM and its latches as they were. -/
-- @assumes glue-memories-through-hooks
theorem first_dot_step (k : KaniFirst) {p : ppu.Ppu} (h : first_from p = ok true) :
    ∃ p' i', ppuDot vram p noInts = ok (p', i') ∧ first_at p' = ok true ∧
      (∀ d, first_dot_of p = ok d → ∃ d', d'.val = d.val + 1 ∧ first_dot_of p' = ok d') ∧
      OamKept p p' ∧ ppu.display.glue.latches_of p' = ppu.display.glue.latches_of p ∧
      line_of p' = line_of p := by
  obtain ⟨p0, h0⟩ := k p vram noInts (anyOf 0#u8) h
  unfold first_agrees at h0
  obtain ⟨d0, hd0, h0⟩ := bind_eq_ok h0
  obtain ⟨was, hwas, h0⟩ := bind_eq_ok h0
  obtain ⟨lat, hlat, h0⟩ := bind_eq_ok h0
  obtain ⟨⟨p1, i1⟩, hr1, h0⟩ := bind_eq_ok h0
  obtain ⟨⟨p2, i2⟩, hr2, h0⟩ := bind_eq_ok h0
  obtain ⟨b, hb, h0⟩ := bind_eq_ok h0
  obtain ⟨d, hd, h0⟩ := bind_eq_ok h0
  obtain ⟨d1, hd1, h0⟩ := bind_eq_ok h0
  obtain ⟨_, hk1, h0⟩ := bind_eq_ok h0
  obtain ⟨b1, hb1, h0⟩ := bind_eq_ok h0
  obtain ⟨b2, hb2, h0⟩ := bind_eq_ok h0
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, decide_eq_true_eq] at h0
  obtain ⟨⟨⟨⟨rfl, rfl⟩, rfl⟩, rfl⟩, rfl⟩ := h0
  have hdot : ppuDot vram p noInts = ok (p2, i2) := by simp [ppuDot, hr1, hr2]
  refine ⟨p2, i2, hdot, hb, fun e he => ?_, fun k' => ?_, latches_of_are hlat hb2,
    (keeps_dot hwas hk1 hb1).1⟩
  · rw [hd0] at he
    obtain rfl := Result.ok_injective he
    exact ⟨_, by simpa using ceres_core.mode3.i32_add_val hd1, hd⟩
  · obtain ⟨q, hq⟩ := k p vram noInts k' h
    unfold first_agrees at hq
    obtain ⟨_, -, hq⟩ := bind_eq_ok hq
    obtain ⟨was', hwas', hq⟩ := bind_eq_ok hq
    obtain ⟨_, -, hq⟩ := bind_eq_ok hq
    obtain ⟨⟨q1, j1⟩, hr1', hq⟩ := bind_eq_ok hq
    rw [hr1] at hr1'
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hr1')
    obtain ⟨⟨q2, j2⟩, hr2', hq⟩ := bind_eq_ok hq
    rw [hr2] at hr2'
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hr2')
    obtain ⟨_, -, hq⟩ := bind_eq_ok hq
    obtain ⟨_, -, hq⟩ := bind_eq_ok hq
    obtain ⟨_, -, hq⟩ := bind_eq_ok hq
    obtain ⟨_, hk3, hq⟩ := bind_eq_ok hq
    obtain ⟨b3, hb3, hq⟩ := bind_eq_ok hq
    obtain ⟨_, -, hq⟩ := bind_eq_ok hq
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at hq
    obtain ⟨⟨⟨-, rfl⟩, -⟩, -⟩ := hq
    exact (keeps_dot hwas' hk3 hb3).2

/-- An odd `I32`'s remainder by 2 is not 0. -/
theorem odd_rem {h : I32} (hodd : h.val % 2 = 1) : ∃ i, h % 2#i32 = ok i ∧ i ≠ 0#i32 := by
  obtain ⟨i, hi, hv⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec (x := h) (y := 2#i32) (by simp))
  refine ⟨i, hi, fun e => ?_⟩
  subst e
  have h2 : (2 : Int) ∣ h.val := Int.dvd_of_tmod_eq_zero (by simpa using hv.symm)
  omega

/-- The line's dot under the LCD's reset: from the pipeline out of mode 3
in the scan's (at its last edge `pat`), HBlank's, VBlank's, line 0's or the
reset's shape, from an odd half dot, it goes through, and leaves the scan's
side as line 0's starts and the pipeline as the reset holds it. -/
-- @assumes pipeline-resets
-- @assumes transcription-net-line-off
-- @assumes lcd-off-in-mode3
theorem off_dot_rest (k : KaniOff) {net pipe h pat first second} (hodd : h.val % 2 = 1)
    (hm : pipe.mode3 = false)
    (hp : hblank_rest pipe = ok true ∨ pipe_at pipe pat = ok true ∨
      first_pipe_at pipe pat = ok true ∨ reset_rest pipe = ok true) :
    ∃ s p, off_dot net pipe h first second = ok (s, p) ∧ first_side_at s 0#i32 = ok true ∧
      reset_rest p = ok true := by
  have h0 := k net pipe h pat first second
  unfold off_agrees at h0
  obtain ⟨b, hb, h0⟩ := bind_eq_ok h0
  obtain ⟨b1, hb1, h0⟩ := bind_eq_ok h0
  obtain ⟨b2, hb2, h0⟩ := bind_eq_ok h0
  obtain ⟨b3, hb3, h0⟩ := bind_eq_ok h0
  obtain ⟨i, hi, hi0⟩ := odd_rem hodd
  simp only [hi, bind_ok] at h0
  have hc : b = true ∨ b1 = true ∨ b2 = true ∨ b3 = true := by
    rcases hp with hp | hp | hp | hp
    · exact Or.inl (Result.ok_injective (hb.symm.trans hp))
    · exact Or.inr (Or.inl (Result.ok_injective (hb1.symm.trans hp)))
    · exact Or.inr (Or.inr (Or.inl (Result.ok_injective (hb2.symm.trans hp))))
    · exact Or.inr (Or.inr (Or.inr (Result.ok_injective (hb3.symm.trans hp))))
  split at h0
  · obtain ⟨⟨s, p⟩, hd, h0⟩ := bind_eq_ok h0
    obtain ⟨b4, hb4, h0⟩ := bind_eq_ok h0
    obtain ⟨b5, hb5, h0⟩ := bind_eq_ok h0
    simp only [Result.ok.injEq, Bool.and_eq_true] at h0
    obtain ⟨rfl, rfl⟩ := h0
    exact ⟨s, p, hd, hb4, hb5⟩
  · rename_i hne
    exfalso
    rcases hc with rfl | rfl | rfl | rfl <;> simp_all

/-- What Kani's `glue_first_excludes` proves. -/
-- @kani ppu::display::glue::proofs::glue_first_excludes
def KaniFirstExcl : Prop := ∀ ppu, first_excludes ppu = ok true

/-- In the scan's glue's states or mode 3's, or where HBlank's or VBlank's
glue takes it, the PPU is not at line 0's dots before mode 3's loop. -/
theorem first_excl (k : KaniFirstExcl) {p : ppu.Ppu}
    (ho : (p.pace.state = .OamScanObject ∨ p.pace.state = .Mode3Start ∨
      p.pace.state = .Mode3PalettesLock) ∨ mode3_states p.pace.state = ok true ∨
      hblank_at p = ok true ∨ vblank_at p = ok true) :
    first_from p ≠ ok true := by
  intro hf
  have h0 := k p
  unfold first_excludes at h0
  obtain ⟨b, hb, h0⟩ := bind_eq_ok h0
  obtain ⟨b1, hb1, h0⟩ := bind_eq_ok h0
  obtain ⟨b2, hb2, h0⟩ := bind_eq_ok h0
  obtain ⟨b3, hb3, h0⟩ := bind_eq_ok h0
  obtain ⟨b4, hb4, h0⟩ := bind_eq_ok h0
  rw [hf] at hb4
  obtain rfl := Result.ok_injective hb4
  rcases ho with (hs | hs | hs) | ho | ho | ho
  · simp only [scan_states, hs] at hb; obtain rfl := Result.ok_injective hb; simp at h0
  · simp only [scan_states, hs] at hb; obtain rfl := Result.ok_injective hb; simp at h0
  · simp only [scan_states, hs] at hb; obtain rfl := Result.ok_injective hb; simp at h0
  · rw [ho] at hb1; obtain rfl := Result.ok_injective hb1; simp at h0
  · rw [ho] at hb2; obtain rfl := Result.ok_injective hb2; simp at h0
  · rw [ho] at hb3; obtain rfl := Result.ok_injective hb3; simp at h0

/-- The scan's reads' glue holds the PPU in `OamScanObject`. -/
theorem scan_pace_state {p : ppu.Ppu} {c h} (hs : scan_pace p c h = ok true) :
    p.pace.state = .OamScanObject := by
  unfold scan_pace at hs
  split at hs
  · simp at hs
  obtain ⟨_, -, hs⟩ := bind_eq_ok hs
  simp only [lift, bind_ok] at hs
  obtain ⟨⟨_, _⟩, -, hs⟩ := bind_eq_ok hs
  obtain ⟨⟨_, _⟩, -, hs⟩ := bind_eq_ok hs
  obtain ⟨⟨s, b⟩, hsb, hs⟩ := bind_eq_ok hs
  repeat (obtain ⟨_, -, hs⟩ := bind_eq_ok hs)
  simp only [Result.ok.injEq, Bool.and_eq_true] at hs
  have hb : b = true := by tauto
  subst hb
  cases hst : p.pace.state <;> simp [hst] at hsb ⊢

theorem scan_at_state {p : ppu.Ppu} {c h} (hs : scan_at p c h = ok true) :
    p.pace.state = .OamScanObject := by
  unfold scan_at at hs
  obtain ⟨b, -, hs'⟩ := bind_eq_ok hs
  cases b
  · simp at hs'
  · simp only [↓reduceIte] at hs'
    obtain ⟨b1, hb1, hs'⟩ := bind_eq_ok hs'
    repeat (obtain ⟨_, -, hs'⟩ := bind_eq_ok hs')
    simp only [Result.ok.injEq, Bool.and_eq_true] at hs'
    have : b1 = true := by tauto
    subst this
    exact scan_pace_state hb1

/-- The scan's glue holds the PPU in the scan's glue's states. -/
theorem scan_glue_state {p : ppu.Ppu} {c h}
    (hs : scan_at p c h = ok true ∨ tail_from p c h = ok true ∨ mode3_start_at p c = ok true) :
    p.pace.state = .OamScanObject ∨ p.pace.state = .Mode3Start ∨
      p.pace.state = .Mode3PalettesLock := by
  rcases hs with hs | hs | hs
  · exact Or.inl (scan_at_state hs)
  · unfold tail_from at hs
    split at hs
    · exact Or.inl (scan_at_state hs)
    · split at hs
      · exact Or.inr (tail_at_state hs)
      · simp at hs
  · unfold mode3_start_at at hs
    obtain ⟨b, hb, hs'⟩ := bind_eq_ok hs
    cases b
    · simp at hs'
    · exact Or.inr (tail_at_state hb)

/-- Line 0's dot's start is in the glue's frame. -/
theorem first_at_frame {p : ppu.Ppu} (h : first_at p = ok true) : frame_ok p = ok true := by
  unfold first_at at h
  obtain ⟨b, hb, h'⟩ := bind_eq_ok h
  cases b
  · simp at h'
  · exact hb

/-- What Kani's `glue_first_enters` proves. -/
-- @kani ppu::display::glue::proofs::glue_first_enters
def KaniFirstEnter : Prop := ∀ ppu, first_enters ppu = ok true

/-- Line 0's dot 84, where its last lock runs and mode 3's loop starts, is
the mode 3 glue's first dot's start (`unit_start_from`), what a dot leaves
(`dot_done`) at the loop's first (`first_dot`), its last lock's, the line
91 dots long, the clock two half dots ahead of the line's length. -/
theorem first_enter (k : KaniFirstEnter) {p : ppu.Ppu} (h : first_at p = ok true)
    (hd : first_dot_of p = ok 84#i32) :
    ppu.display.glue.unit_start_from p = ok true ∧ dot_done p = ok true ∧
      ppu.display.glue.first_dot p = ok true ∧ p.pace.state = .FirstLineVramLock ∧
      p.pace.cfl = 91#i32 := by
  have h0 := k p
  unfold first_enters at h0
  simp only [h, hd, bind_ok, ppu.display.MODE2_LENGTH,
    ceres_core.mode3.i32_add_eq (x := 80#i32) (y := 4#i32) (z := 84#i32) (by simp),
    ceres_core.mode3.i32_add_eq (x := 80#i32) (y := 11#i32) (z := 91#i32) (by simp)] at h0
  simp only [decide_true, Bool.and_self, ↓reduceIte] at h0
  obtain ⟨b1, hb1, h0⟩ := bind_eq_ok h0
  obtain ⟨b2, hb2, h0⟩ := bind_eq_ok h0
  obtain ⟨b3, hb3, h0⟩ := bind_eq_ok h0
  obtain ⟨b4, hb4, h0⟩ := bind_eq_ok h0
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h0
  obtain ⟨⟨⟨⟨rfl, rfl⟩, rfl⟩, rfl⟩, hc⟩ := h0
  refine ⟨hb1, hb2, hb3, ?_, hc⟩
  revert hb4
  cases p.pace.state <;> simp

end ceres_core.glue
