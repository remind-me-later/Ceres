import Sketch.DmgRegsOff
open Aeneas Aeneas.Std Result

/-!
# WX and WY written between two of mode 3's dots

The CPU can move WX with the window clear of it before and after, or unable to
start on the line (`clear_of_wx`): the pair stays related, the netlist's latch at
the old one until the next dot's first edge, which Kani proves (`KaniWxMoved`). Ceres's PPU
holds the loop with the new one: nothing between two dots reads WX but the loop
itself, where the window takes it (up to 165, `LAST_WX`).

Ceres lands the write up to two dots before the M-cycle's end; those dots go
alike with either WX, which Kani proves of the loop alone
(`netlist_mode3_wx_unread`).

WY the loop does not hold, only the frame's match with it. So a write of WY leaves
the line related (`m3f_wy`), and with the window off, or WY matched already
(`UnreadWy`), it makes no match on either side.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ppu.display.background.relation ceres_core.mode3

/-- The loop with WX `x`. -/
def withWx (l : Mode3Loop) (x : U8) : Mode3Loop := { l with wx := x }

/-- Ceres's PPU with WX `x`. -/
def ppuWx (p : ppu.Ppu) (x : U8) : ppu.Ppu := { p with core := { p.core with wx := x } }

/-- Ceres's loop between two of mode 3's dots, and the netlist's line related
to it with the window clear of a move of WX to `x`, for some ghost. -/
def ClearWx (n : NetLcdLine) (c : CerFull) (x : U8) : Prop :=
  RLcd .mode3 n c ∧ ∃ g, related c.loop n.blocks.pipe g = ok true ∧ LagAt c.lag g ∧
    clear_of_wx c.loop n.blocks.pipe g x = ok true

/-- Ceres's PPU with WY `y`. -/
def ppuWy (p : ppu.Ppu) (y : U8) : ppu.Ppu := { p with core := { p.core with wy := y } }

/-- Ceres's loop between two of mode 3's dots, and the netlist's line related to
it, where nothing on the line reads WY: LCDC's window bit is clear, or WY matched
in the frame. -/
def UnreadWy (n : NetLcdLine) (c : CerFull) : Prop :=
  RLcd .mode3 n c ∧ (c.ppu.core.lcdc &&& 32#u8 = 0#u8 ∨ n.blocks.pipe.wy_latch = true)

/-- A write of WX or WY in mode 3 that both sides take: WX with the window clear of
the move, or WY where nothing reads it. -/
def WinTaken (n : NetLcdLine) (c : CerFull) (w : Option (U16 × U8)) : Prop :=
  ∃ v, (w = some (65355#u16, v) ∧ ClearWx n c v) ∨ (w = some (65354#u16, v) ∧ UnreadWy n c)

/-- A related pair clear of the move stays related. -/
theorem related_wx (kW : KaniWxMoved) {l : Mode3Loop} {net g x}
    (hr : related l net g = ok true) (hc : clear_of_wx l net g x = ok true) :
    related (withWx l x) net g = ok true := by
  obtain ⟨l', h⟩ := kW l net g x
  unfold moving_wx_agrees at h
  simp only [hr, hc, bind_ok, ↓reduceIte] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  rw [Result.ok.injEq, Prod.mk.injEq] at h
  rw [← h.1, ← hb]
  rfl

/-- The move is from a WX up to 165 to another. -/
theorem clear_wx_parts {l : Mode3Loop} {net g x} (h : clear_of_wx l net g x = ok true) :
    x ≤ 165#u8 ∧ l.wx ≤ 165#u8 := by
  unfold clear_of_wx at h
  simp only [window.window_live, LAST_WX, bind_ok, lift] at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  tauto

/-- The PPU's loop with the WX the PPU has. -/
theorem loop_of_wx (p : ppu.Ppu) (x : U8) :
    ppu.display.glue.loop_of (ppuWx p x) =
      (do let l ← ppu.display.glue.loop_of p; ok (withWx l x)) := by
  unfold ppu.display.glue.loop_of
  rw [show ppu.display.glue.mode3_of (ppuWx p x) = ppu.display.glue.mode3_of p by
    simp only [ppu.display.glue.mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppuWx,
      bind_ok]]
  simp only [ppu.display.glue.copy_pace, ppuWx, withWx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.window_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wy_triggered,
    ppu.display.PpuCore.is_cgb_hardware, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift,
    Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok]

/-- The line's end does not read WX up to 165, as WX 166 alone carries over. -/
theorem finish_wx {l l' : Mode3Loop} {line x : U8} (h0 : l.wx ≤ 165#u8) (hx : x ≤ 165#u8)
    (h : finish l line = ok l') : finish (withWx l x) line = ok (withWx l' x) := by
  unfold finish at h ⊢
  have e : (withWx l x).pace = l.pace := rfl
  obtain ⟨d, hd, h⟩ := bind_eq_ok h
  rw [e, hd, bind_ok]
  cases d
  · simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h ⊢
    rw [h]
  · have n0 : ¬ l.wx = 166#u8 := by intro k; rw [k] at h0; exact absurd h0 (by decide)
    have n1 : ¬ x = 166#u8 := by intro k; rw [k] at hx; exact absurd hx (by decide)
    simp only [↓reduceIte] at h ⊢
    unfold ppu.display.glue.line_done at h ⊢
    obtain ⟨⟨b1, bg⟩, h1, h⟩ := bind_eq_ok h
    obtain ⟨f, h2, h⟩ := bind_eq_ok h
    obtain ⟨i, h3, h⟩ := bind_eq_ok h
    obtain ⟨w, h4, h⟩ := bind_eq_ok h
    obtain ⟨w1, h5, h⟩ := bind_eq_ok h
    have h5' : ppu.display.window.Window.line_done w false x l.wy_triggered = ok w1 := by
      rw [← h5]
      unfold ppu.display.window.Window.line_done
      simp only [n0, n1, decide_false]
    simp only [Aeneas.Std.uncurry_apply_pair] at h2
    simp only [withWx, h1, bind_ok, Aeneas.Std.uncurry_apply_pair]
    rw [h2, bind_ok, h3, bind_ok, h4, bind_ok, h5', bind_ok]
    rw [Result.ok.injEq] at h
    rw [← h]

/-- The line's end leaves WX. -/
theorem finish_keeps_wx {l l' : Mode3Loop} {line : U8} (h : finish l line = ok l') :
    l'.wx = l.wx := by
  unfold finish at h
  obtain ⟨d, -, h⟩ := bind_eq_ok h
  cases d
  · simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h
    rw [h]
  · simp only [↓reduceIte] at h
    unfold ppu.display.glue.line_done at h
    obtain ⟨⟨b, bg⟩, -, h⟩ := bind_eq_ok h
    repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    rw [Result.ok.injEq] at h
    rw [← h]

/-- Between two dots, or at the loop's first, whatever WX up to 165. -/
theorem dot_done_wx {p : ppu.Ppu} {x : U8} (h0 : p.core.wx ≤ 165#u8) (hx : x ≤ 165#u8) :
    ppu.display.glue.dot_done (ppuWx p x) = ppu.display.glue.dot_done p := by
  have n : ∀ {y : U8}, y ≤ 165#u8 → (y != 166#u8) = true := fun {y} h => by
    rw [bne_iff_ne]; intro k; rw [k] at h; exact absurd h (by decide)
  have inner : ∀ q : ppu.Ppu, q.core.wx ≤ 165#u8 →
      ppu.display.glue.in_frame (ppuWx q x) = ppu.display.glue.in_frame q ∧
      ppu.display.glue.rests_in_loop (ppuWx q x) = ppu.display.glue.rests_in_loop q ∧
      ppu.display.glue.loop_ready (ppuWx q x) = ppu.display.glue.loop_ready q ∧
      ppu.display.glue.first_dot (ppuWx q x) = ppu.display.glue.first_dot q ∧
      ppu.display.glue.clock_at (ppuWx q x) false = ppu.display.glue.clock_at q false ∧
      ppu.display.glue.scan.ended_ready (ppuWx q x) = ppu.display.glue.scan.ended_ready q := by
    intro q hq
    have hl := loop_of_wx q x
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
    · unfold ppu.display.glue.in_frame
      rw [hl]
      simp only [Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok,
        ppu.display.background.relation.objects_fit, withWx, ppuWx]
      blind
      simp only [LAST_WX, hq, hx, n hq, n hx, decide_true, Bool.or_true]
      try rfl
    · unfold ppu.display.glue.rests_in_loop
      rw [hl]
      simp only [Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok]
      rfl
    · unfold ppu.display.glue.loop_ready
      rw [hl]
      simp only [Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok]
      rfl
    · unfold ppu.display.glue.first_dot
      simp only [ppuWx]
      blind
      rfl
    · unfold ppu.display.glue.clock_at
      simp only [ppuWx]
      blind
      rfl
    · unfold ppu.display.glue.scan.ended_ready
      simp only [ppuWx]
      blind
      simp only [LAST_WX, hq, hx, n hq, n hx, decide_true, Bool.or_true]
      try rfl
  unfold ppu.display.glue.dot_done
  congr 1
  funext ⟨s, d⟩
  have h := inner { p with pace := { p.pace with state := s } } h0
  rw [show ppuWx { p with pace := { p.pace with state := s } } x =
    { ppuWx p x with pace := { (ppuWx p x).pace with state := s } } from rfl] at h
  obtain ⟨h1, h2, h3, h4, h5, h6⟩ := h
  rw [Aeneas.Std.uncurry_apply_pair, Aeneas.Std.uncurry_apply_pair, h1, h2, h3, h4, h5, h6]
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-- Between two dots nothing but the loop reads WX: with it moved the PPU holds
the loop with the new one. -/
theorem m3f_wx {n : NetLine} {c : CerFull} {x : U8} (h : M3F n c)
    (hs : ¬ AtStart (ceres_core.mode3.slept c.loop).state) (h0 : c.loop.wx ≤ 165#u8)
    (hx : x ≤ 165#u8) :
    M3F { n with regs := { n.regs with wx := x } }
      { c with ppu := ppuWx c.ppu x, loop := withWx c.loop x } := by
  obtain ⟨m1, m2, m3, m4, m5, m6, m7, m8, m9⟩ := h
  obtain ⟨hd, ⟨r, hr, hf⟩, hbud, hre⟩ := m7 hs
  simp only [toLine] at hd hr hf hbud hre
  obtain ⟨l, hl⟩ := ceres_core.glue.dot_done_loop hd
  have ew : l.wx = c.ppu.core.wx := (loop_of_window hl).1
  have h0' : c.ppu.core.wx ≤ 165#u8 := by
    rw [hl] at hf
    rw [← ew, finish_keeps_wx hf]; exact h0
  refine ⟨m1, m2, ?_, m4, m5, fun h => absurd h hs, fun _ => ?_, ?_, m9⟩
  · rw [← m3]
    simp only [ppu.display.glue.scan.line_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppuWx, bind_ok]
  · refine ⟨(dot_done_wx h0' hx).trans hd, ⟨r, ?_, ?_⟩, hbud, hre⟩
    · simp only [toLine]
      rw [← hr]
      simp only [ppu.display.glue.registers, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
        ppuWx, bind_ok]
    · simp only [toLine]
      rw [loop_of_wx, hl, bind_ok]
      exact finish_wx h0 hx (hl ▸ hf)
  · obtain ⟨⟨a1, a2⟩, a3, a4⟩ := m8
    have o : ∀ k, ppu.display.glue.oam_byte (ppuWx c.ppu x) k =
        ppu.display.glue.oam_byte c.ppu k := fun k => by
      simp only [ppu.display.glue.oam_byte, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
        ppu.oam.PpuCore.oam, ppuWx, bind_ok]
    refine ⟨⟨fun k hk => (o _).trans (a1 k hk), fun k hk => (o _).trans (a2 k hk)⟩,
      fun k hk => ⟨(o _).trans (a3 k hk).1, (o _).trans (a3 k hk).2⟩, ?_⟩
    simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      lift, bind_ok] at a4 ⊢
    simp only [ppuWx]
    rw [← Result.ok_injective a4]

/-- The PPU's loop does not hold WY. -/
theorem loop_of_wy (p : ppu.Ppu) (y : U8) :
    ppu.display.glue.loop_of (ppuWy p y) = ppu.display.glue.loop_of p := by
  unfold ppu.display.glue.loop_of
  rw [show ppu.display.glue.mode3_of (ppuWy p y) = ppu.display.glue.mode3_of p by
    simp only [ppu.display.glue.mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppuWy,
      bind_ok]]
  simp only [ppu.display.glue.copy_pace, ppuWy,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.window_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wy_triggered,
    ppu.display.PpuCore.is_cgb_hardware, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift,
    Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok]

/-- Between two dots, or at the loop's first, whatever WY. -/
theorem dot_done_wy (p : ppu.Ppu) (y : U8) :
    ppu.display.glue.dot_done (ppuWy p y) = ppu.display.glue.dot_done p := by
  have inner : ∀ q : ppu.Ppu,
      ppu.display.glue.in_frame (ppuWy q y) = ppu.display.glue.in_frame q ∧
      ppu.display.glue.rests_in_loop (ppuWy q y) = ppu.display.glue.rests_in_loop q ∧
      ppu.display.glue.loop_ready (ppuWy q y) = ppu.display.glue.loop_ready q ∧
      ppu.display.glue.first_dot (ppuWy q y) = ppu.display.glue.first_dot q ∧
      ppu.display.glue.clock_at (ppuWy q y) false = ppu.display.glue.clock_at q false ∧
      ppu.display.glue.scan.ended_ready (ppuWy q y) = ppu.display.glue.scan.ended_ready q := by
    intro q
    have hl := loop_of_wy q y
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
    · unfold ppu.display.glue.in_frame
      rw [hl]
      simp only [ppuWy]
      blind
      try rfl
    · unfold ppu.display.glue.rests_in_loop
      rw [hl]
      rfl
    · unfold ppu.display.glue.loop_ready
      rw [hl]
    · unfold ppu.display.glue.first_dot
      simp only [ppuWy]
      blind
      try rfl
    · unfold ppu.display.glue.clock_at
      simp only [ppuWy]
      blind
      try rfl
    · unfold ppu.display.glue.scan.ended_ready
      simp only [ppuWy]
      blind
      try rfl
  unfold ppu.display.glue.dot_done
  congr 1
  funext ⟨s, d⟩
  have h := inner { p with pace := { p.pace with state := s } }
  rw [show ppuWy { p with pace := { p.pace with state := s } } y =
    { ppuWy p y with pace := { (ppuWy p y).pace with state := s } } from rfl] at h
  obtain ⟨h1, h2, h3, h4, h5, h6⟩ := h
  rw [Aeneas.Std.uncurry_apply_pair, Aeneas.Std.uncurry_apply_pair, h1, h2, h3, h4, h5, h6]
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-- Between two dots nothing reads WY. -/
theorem m3f_wy {n : NetLine} {c : CerFull} {y : U8} (h : M3F n c)
    (hs : ¬ AtStart (ceres_core.mode3.slept c.loop).state) :
    M3F { n with regs := { n.regs with wy := y } } { c with ppu := ppuWy c.ppu y } := by
  obtain ⟨m1, m2, m3, m4, m5, m6, m7, m8, m9⟩ := h
  obtain ⟨hd, ⟨r, hr, hf⟩, hbud, hre⟩ := m7 hs
  simp only [toLine] at hd hr hf hbud hre
  refine ⟨m1, m2, ?_, m4, m5, fun h => absurd h hs, fun _ => ?_, ?_, m9⟩
  · rw [← m3]
    simp only [ppu.display.glue.scan.line_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppuWy, bind_ok]
  · refine ⟨(dot_done_wy _ _).trans hd, ⟨{ r with wy := y }, ?_, ?_⟩, hbud, hre⟩
    · simp only [toLine]
      simp only [ppu.display.glue.registers, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
        ppuWy, bind_ok] at hr ⊢
      rw [← Result.ok_injective hr]
    · simp only [toLine]
      rw [loop_of_wy]
      exact hf
  · obtain ⟨⟨a1, a2⟩, a3, a4⟩ := m8
    have o : ∀ k, ppu.display.glue.oam_byte (ppuWy c.ppu y) k =
        ppu.display.glue.oam_byte c.ppu k := fun k => by
      simp only [ppu.display.glue.oam_byte, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
        ppu.oam.PpuCore.oam, ppuWy, bind_ok]
    refine ⟨⟨fun k hk => (o _).trans (a1 k hk), fun k hk => (o _).trans (a2 k hk)⟩,
      fun k hk => ⟨(o _).trans (a3 k hk).1, (o _).trans (a3 k hk).2⟩, ?_⟩
    simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      lift, bind_ok] at a4 ⊢
    simp only [ppuWy]
    rw [← Result.ok_injective a4]

end ceres_core.sketch.dmg.line
