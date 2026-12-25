import Sketch.DmgWxMoved
open Aeneas Aeneas.Std Result
open ceres_core
open ceres_core.linedot (NetLine)
open ceres_core.bisim (bind_eq_ok)
open ceres_core.glue
open ceres_core.sketch.dmg ceres_core.sketch.dmg.line

/-!
# The window's registers written outside mode 3

Outside mode 3 the line's relation reads WX and LCDC's window bit of ceres's PPU
in one place: the line held ready for mode 3 (`ended_ready`) has WX as `offOk`
says. So a write that leaves it so keeps the relation in every other phase
(`rm_rest`). WY it does not read: the frame's match with it is beside the line
(`LineHeld`, `DmgHeld.lean`).

So both sides take one write (`netRegW`, `cerRegW`), where the line takes it
(`takes`): one that breaks `offOk`, or changes the objects' size with the LCD on,
is dropped, a known difference (`KReg`), and one of the window's registers in mode
3 is another (`KWin`, `DmgOamRead.lean`).
-/

namespace ceres_core.sketch.dmg.line

/-- Unfold the glue's functions of the PPU, with what `ppuOff` sets. -/
macro "blindOff" : tactic => `(tactic| (
  simp (config := { failIfUnchanged := false }) only [ppuOff, ppuWith, bind_ok,
  ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut,
  ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.Ppu.impl.core,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.mixer_scx,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.window_enabled,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wx,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wy_triggered, ppu.display.Ppu.sleep,
  ppu.display.Ppu.sleep_in_line, ppu.display.PpuCore.double_speed,
  ppu.display.PpuCore.is_cgb_hardware, ppu.display.cgb_c.PpuCore.cgb_c_hblank,
  ppu.display.cgb_c.PpuCore.cgb_c_timing, ppu.display.glue.clock_at, ppu.display.glue.clock_lead,
  ppu.display.glue.cpu_registers_of, ppu.display.glue.dot_done, ppu.display.glue.first_dot,
  ppu.display.glue.mode3_of, ppu.display.glue.loop_ready, ppu.display.glue.rests_in_loop,
  ppu.display.glue.hblank.hblank_at, ppu.display.glue.hblank.hblank_line_at,
  ppu.display.glue.hblank.run_at, ppu.display.glue.in_frame, ppu.display.glue.latches_of,
  ppu.display.glue.lcd.dmg_frame, ppu.display.glue.lcd.first_at,
  ppu.display.glue.lcd.first_dot_of, ppu.display.glue.lcd.off_at, ppu.display.glue.lead_fits,
  ppu.display.glue.line_clock, ppu.display.glue.oam_byte,
  ppu.display.glue.oam_locks_at, ppu.display.glue.registers, ppu.display.glue.scan.ended_ready,
  ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.ghost_at, ppu.display.glue.scan.line_of,
  ppu.display.glue.scan.line_ready, ppu.display.glue.scan.mode3_start_at,
  ppu.display.glue.scan.scan_at, ppu.display.glue.scan.scan_frame,
  ppu.display.glue.scan.scan_pace, ppu.display.glue.scan.tail_at,
  ppu.display.glue.scan.tail_from, ppu.display.glue.scan.tail_pace,
  ppu.display.glue.scan.timing_at, ppu.display.glue.vblank.vblank_at,
  ppu.display.mode3.Ppu.mode3_start, ppu.display.mode3.PpuCore.fill_desynced_line,
  ppu.display.mode3.PpuCore.fill_desynced_line_loop,
  ppu.display.mode3.PpuCore.fill_desynced_line_loop.body,
  ppu.display.pixels.PpuCore.desync_color, ppu.display.state.Ppu.hblank,
  ppu.display.state.Ppu.line_start, ppu.display.timing.PpuCore.timing_line_end,
  ppu.display.timing.PpuCore.timing_mode3_end, ppu.display.wy.Ppu.wy_check,
  ppu.oam.PpuCore.oam]))


/-- The registers `w` and WX `wx` are as the line's relation reads the PPU's
outside mode 3: LCDC's bits 7 and 2 as held, WX as `offOk` has it before and
after. -/
structure Loose (p : ppu.Ppu) (w : Held) (wx : U8) : Prop where
  bits : AlikeOn 132#u8 p w
  old : offOk p.core.lcdc p.core.wx = true
  new : offOk w.lcdc wx = true

theorem offOk_parts {lcdc wx : U8} (h : offOk lcdc wx = true) :
    (wx != 166#u8) = true ∧ (decide (lcdc &&& 32#u8 = 0#u8) || decide (wx ≤ 165#u8)) = true := by
  simpa [offOk] using h

/-- Rewrite what a predicate reads of them to the PPU's own. -/
macro "loose" h:ident : tactic => `(tactic| (
  try simp only [lift, Aeneas.Std.bind_ok, ppu.LCDC_ON_B, ppu.LCDC_WIN_EN_B, ppu.LCDC_OBJ_SIZE_B,
    ppu.display.background.relation.LAST_WX,
    AlikeOn.mask (Loose.bits $h) 128#u8 (by decide), AlikeOn.mask (Loose.bits $h) 4#u8 (by decide),
    (offOk_parts (Loose.old $h)).1, (offOk_parts (Loose.old $h)).2,
    (offOk_parts (Loose.new $h)).1, (offOk_parts (Loose.new $h)).2]
  try rfl))

/-! ### What each phase's predicate reads -/

section

variable (p : ppu.Ppu) (w : Held) (wy wx : U8)

theorem first_dot_of_wide  : ppu.display.glue.lcd.first_dot_of (ppuOff p w wy wx)  =
    ppu.display.glue.lcd.first_dot_of p  := by
  unfold ppu.display.glue.lcd.first_dot_of
  blindOff
  try rfl

theorem ghost_at_wide (m g) : ppu.display.glue.scan.ghost_at (ppuOff p w wy wx) m g =
    ppu.display.glue.scan.ghost_at p m g := by
  unfold ppu.display.glue.scan.ghost_at
  blindOff

theorem first_dot_wide  : ppu.display.glue.first_dot (ppuOff p w wy wx)  =
    ppu.display.glue.first_dot p  := by
  unfold ppu.display.glue.first_dot
  blindOff
  try rfl

theorem oam_byte_wide (k) : ppu.display.glue.oam_byte (ppuOff p w wy wx) k =
    ppu.display.glue.oam_byte p k := by
  unfold ppu.display.glue.oam_byte
  blindOff

end

section

variable (p : ppu.Ppu) (w : Held) (wy wx : U8) (hw : Loose p w wx)
include hw

theorem line_of_loose  : ppu.display.glue.scan.line_of (ppuOff p w wy wx)  =
    ppu.display.glue.scan.line_of p  := by
  unfold ppu.display.glue.scan.line_of
  blindOff
  loose hw

theorem first_at_loose  : ppu.display.glue.lcd.first_at (ppuOff p w wy wx)  =
    ppu.display.glue.lcd.first_at p  := by
  unfold ppu.display.glue.lcd.first_at
  blindOff
  loose hw

theorem hblank_at_loose  : ppu.display.glue.hblank.hblank_at (ppuOff p w wy wx)  =
    ppu.display.glue.hblank.hblank_at p  := by
  unfold ppu.display.glue.hblank.hblank_at
  blindOff
  loose hw

theorem vblank_at_loose  : ppu.display.glue.vblank.vblank_at (ppuOff p w wy wx)  =
    ppu.display.glue.vblank.vblank_at p  := by
  unfold ppu.display.glue.vblank.vblank_at
  blindOff
  loose hw

theorem scan_at_loose (m h) : ppu.display.glue.scan.scan_at (ppuOff p w wy wx) m h =
    ppu.display.glue.scan.scan_at p m h := by
  unfold ppu.display.glue.scan.scan_at
  blindOff
  loose hw

theorem tail_from_loose (m h) : ppu.display.glue.scan.tail_from (ppuOff p w wy wx) m h =
    ppu.display.glue.scan.tail_from p m h := by
  unfold ppu.display.glue.scan.tail_from
  blindOff
  loose hw

end

/-- The line ready, its WX is as the LCD off takes it. -/
theorem line_ready_offOk {p : ppu.Ppu} (h : ppu.display.glue.scan.line_ready p = ok true) :
    offOk p.core.lcdc p.core.wx = true := by
  unfold ppu.display.glue.scan.line_ready ppu.display.glue.scan.ended_ready at h
  dsimp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift] at h
  obtain ⟨m, -, h⟩ := bind_eq_ok h
  simp only [bind_ok] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨i, -, hb⟩ := bind_eq_ok hb
  obtain ⟨s, -, hb⟩ := bind_eq_ok hb
  obtain ⟨f, -, hb⟩ := bind_eq_ok hb
  replace hb := Result.ok_injective hb
  replace h := Result.ok_injective h
  subst hb
  simp only [offOk, Bool.and_eq_true, bne_iff_ne, ne_eq, Bool.or_eq_true, beq_iff_eq,
    decide_eq_true_eq, ppu.LCDC_WIN_EN_B, ppu.display.background.relation.LAST_WX] at h ⊢
  tauto


/-! ### WX in each phase -/

theorem frame_offOk {p : ppu.Ppu} (h : ppu.display.glue.scan.frame_ok p = ok true) :
    offOk p.core.lcdc p.core.wx = true := by
  unfold ppu.display.glue.scan.frame_ok at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  exact line_ready_offOk (h.1.2 ▸ hb)

/-- Outside mode 3 the PPU's WX is as `offOk` has it. -/
theorem rm_rest_offOk {l : NetLcdLine} {c : CerFull} (h : RM l c)
    (h3 : m3State c.ppu.pace.state = false) : offOk c.ppu.core.lcdc c.ppu.core.wx = true := by
  have scan : ∀ {c : CerFull}, ScanPpu c → m3State c.ppu.pace.state = false →
      offOk c.ppu.core.lcdc c.ppu.core.wx = true := by
    intro c hs h3
    have h161 : c.mh.val ≤ 161 := by
      rcases hs with h | h | h | h | ⟨-, h, -⟩
      · omega
      · omega
      · omega
      · omega
      · exact absurd (mode3_start_state h) (by simp [h3])
    exact frame_offOk (scan_frame_ok (scanPpu_frame hs h161))
  rcases h.1 with ⟨k, hk⟩ | ⟨-, hg, -⟩
  · cases k
    case off => exact line_ready_offOk (off_at_parts hk.2.2.1).2.1
    case first => exact frame_offOk (first_at_frame hk.2.2.2.1)
    case scan => exact scan hk.2.2.2.2.2.2.2.1.1 h3
    case start => exact absurd hk.2.2.2.2.1 (by simp [h3])
    case mode3 => exact absurd hk.2.2.2.2.1 (by simp [h3])
    case hblank => exact frame_offOk (hblank_at_frame hk.2.2.2.2.1)
    case vblank =>
      rcases hk.2.2.2.2.1 with h | ⟨-, -, h⟩
      · exact frame_offOk (vblank_at_frame h)
      · exact frame_offOk (hblank_at_frame h)
  · exact scan hg.2.1 h3

/-! ### The relation -/

/-- The netlist's line with the registers `g`. Its pipeline's latches take them
from the bus. -/
def netHeld (l : NetLcdLine) (g : ppu.display.glue.CpuRegisters) : NetLcdLine :=
  { l with blocks := { l.blocks with regs := g } }

theorem scanPpu_loose {c : CerFull} (h : ScanPpu c) (h3 : m3State c.ppu.pace.state = false)
    (w : Held) (wy wx : U8) (hw : Loose c.ppu w wx) :
    ScanPpu { c with ppu := ppuOff c.ppu w wy wx } := by
  simp only [ScanPpu] at h ⊢
  rcases h with h | h | h | h | ⟨-, h, -⟩
  · exact Or.inl ⟨h.1, (hblank_at_loose _ _ _ _ hw).trans h.2.1, h.2.2⟩
  · exact Or.inr (Or.inl ⟨h.1, (hblank_at_loose _ _ _ _ hw).trans h.2.1, h.2.2⟩)
  · exact Or.inr (Or.inr (Or.inl ⟨h.1, h.2.1, (scan_at_loose _ _ _ _ hw _ _).trans h.2.2⟩))
  · exact Or.inr (Or.inr (Or.inr (Or.inl
      ⟨h.1, h.2.1, (tail_from_loose _ _ _ _ hw _ _).trans h.2.2⟩)))
  · exact absurd (mode3_start_state h) (by simp [h3])

theorem oamCopy_loose {p : ppu.Ppu} {n : NetLine} (h : OamCopy p n) (w : Held) (wy wx : U8) :
    OamCopy (ppuOff p w wy wx) { n with regs := heldRegs n.regs w wy wx } := by
  obtain ⟨⟨hx, hy⟩, hta, hg⟩ := h
  exact ⟨⟨fun k hk => (oam_byte_off _ _ _ _ _).trans (hx k hk),
    fun k hk => (oam_byte_off _ _ _ _ _).trans (hy k hk)⟩,
    fun k hk => ⟨(oam_byte_off _ _ _ _ _).trans (hta k hk).1,
      (oam_byte_off _ _ _ _ _).trans (hta k hk).2⟩, regs_off _ _ _ _ _ hg⟩

/-- Outside mode 3 the registers set on both sides keep the line's relation, WX
as `offOk` has it. -/
theorem rm_rest {l : NetLcdLine} {c : CerFull} (h : RM l c)
    (h3 : m3State c.ppu.pace.state = false) (w : Held) (wy wx : U8)
    (hb : AlikeOn 132#u8 c.ppu w) (hx : offOk w.lcdc wx = true) :
    RM (netHeld l (heldRegs l.blocks.regs w wy wx)) { c with ppu := ppuOff c.ppu w wy wx } := by
  have hw : Loose c.ppu w wx := ⟨hb, rm_rest_offOk h h3, hx⟩
  obtain ⟨hl, ha⟩ := h
  refine ⟨?_, ha⟩
  rcases hl with ⟨k, hk⟩ | ⟨hon, ⟨hg, hrd⟩⟩
  · refine Or.inl ⟨k, ?_⟩
    cases k
    case start => exact absurd hk.2.2.2.2.1 (by simp [h3])
    case mode3 => exact absurd hk.2.2.2.2.1 (by simp [h3])
    case off =>
      obtain ⟨h1, h2, h3', h4, h5⟩ := hk
      obtain ⟨hst, hlr, -⟩ := off_at_parts h3'
      exact ⟨h1, h2, (off_at_off c.ppu w wy wx hst (hb.mask 128#u8 (by decide))
        ((line_ready_off c.ppu w wy wx hlr hx).trans hlr.symm)).trans h3',
        (line_of_loose _ _ _ _ hw).trans h4, oamCopy_loose h5 w wy wx⟩
    case first =>
      obtain ⟨h1, h2, h4, h5, h6, h7, h8⟩ := hk
      refine ⟨h1, h2, h4, (first_at_loose _ _ _ _ hw).trans h5, ?_,
        (line_of_loose _ _ _ _ hw).trans h7, oamCopy_loose h8 w wy wx⟩
      obtain ⟨d, hd, hd'⟩ := h6
      exact ⟨d, (first_dot_of_wide _ _ _ _).trans hd, hd'⟩
    case scan =>
      obtain ⟨h0, h1, h2, h4, h5, h6, h7, ⟨h8, h9⟩, h10⟩ := hk
      refine ⟨h0, h1, h2, h4, h5, (line_of_loose _ _ _ _ hw).trans h6, h7,
        ⟨scanPpu_loose h8 h3 w wy wx hw, fun hh => ?_⟩, oamCopy_loose h10 w wy wx⟩
      obtain ⟨gx, hg, hr⟩ := h9 hh
      exact ⟨gx, (ghost_at_wide _ _ _ _ _ _).trans hg,
        fun i h1 h2 => (oam_byte_off _ _ _ _ _).trans (hr i h1 h2)⟩
    case hblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, g4, ⟨L, g5, g5'⟩, g6, g7⟩ := hk
      exact ⟨h0, h1, h2, g1, (hblank_at_loose _ _ _ _ hw).trans g2, g3, g4,
        ⟨L, (line_of_loose _ _ _ _ hw).trans g5, g5'⟩, oamCopy_loose g6 w wy wx, g7⟩
    case vblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, ⟨L, g4, g4'⟩, g5, g6⟩ := hk
      exact ⟨h0, h1, h2, g1,
        g2.imp (fun h => (vblank_at_loose _ _ _ _ hw).trans h)
          (fun h => ⟨h.1, h.2.1, (hblank_at_loose _ _ _ _ hw).trans h.2.2⟩), g3,
        ⟨L, (line_of_loose _ _ _ _ hw).trans g4, g4'⟩, oamCopy_loose g5 w wy wx, g6⟩
  · refine Or.inr ⟨hon, ?_, hrd⟩
    obtain ⟨g0, g1, g2, g3, g4, g5, g6, g7⟩ := hg
    refine ⟨?_, scanPpu_loose g1 h3 w wy wx hw, g2, g3, g4, g5,
      (line_of_loose _ _ _ _ hw).trans g6, oamCopy_loose g7 w wy wx⟩
    obtain ⟨gx, gc, hr, h1, h2⟩ := g0
    exact ⟨gx, gc, hr, h1, fun hh => (ghost_at_wide _ _ _ _ _ _).trans (h2 hh)⟩

/-! ### The CPU's write of the line's registers -/

/-- The netlist's line after the CPU's write of LCDC (but bit 7, which the
line's M-cycle takes), SCY, a palette, WY or WX, where the line takes it
(`takes`). With the LCD on, the line's object size stays and the pipeline's
latches take WY and WX from the bus. -/
def netRegW (l : NetLcdLine) : Option (U16 × U8) → NetLcdLine
  | none => l
  | some (a, v) =>
    if takes l.on l.blocks.regs.lcdc l.blocks.regs.wx a v then
      if l.on then netHeld l (regsW l.blocks.regs a v) else netRegs l (regsW l.blocks.regs a v)
    else l

/-- The loop beside ceres's PPU as the CPU writes `v` to the register `a`: in mode
3 its objects' bit turns with LCDC's (`loopAfter`), and its WX is the PPU's. -/
def loopW (c : CerFull) (a : U16) (v : U8) : ppu.display.background.relation.Mode3Loop :=
  if a = 65344#u16 then loopAfter c v
  else if a = 65355#u16 ∧ m3State c.ppu.pace.state = true ∧ v ≠ c.ppu.core.wx then
    withWx c.loop v
  else c.loop

/-- Ceres's: its own (`cerWrite`), the loop beside it as `loopW` has it. -/
noncomputable def cerRegW (c : CerFull) : Option (U16 × U8) → Result CerFull
  | none => ok c
  | some (a, v) =>
    if takes (lcdOn c.ppu) c.ppu.core.lcdc c.ppu.core.wx a v then do
      let p ← cerWrite c.ppu a v
      ok { c with ppu := p, loop := loopW c a v }
    else ok c

/-- A write that changes one of the window's registers: LCDC's bit 5, WY or WX. -/
def WinW (p : ppu.PpuCore) (w : Option (U16 × U8)) : Prop :=
  ∃ a v, w = some (a, v) ∧ ((a = 65344#u16 ∧ v &&& 32#u8 ≠ p.lcdc &&& 32#u8) ∨
    (a = 65354#u16 ∧ v ≠ p.wy) ∨ (a = 65355#u16 ∧ v ≠ p.wx))

/-- The line's relation holds a DMG-B. -/
theorem rm_model {l : NetLcdLine} {c : CerFull} (h : RM l c) : c.ppu.core.model = .DmgB := by
  rcases h.1 with ⟨k, hk⟩ | ⟨-, ⟨-, hs, hmh, -, h161, -⟩, -⟩
  · cases k
    case off => exact off_model hk.2.2.1
    case first => exact frame_model (first_at_frame hk.2.2.2.1)
    case start => exact in_frame_model (m3_in_frame hk.2.2.2)
    case mode3 => exact in_frame_model (m3_in_frame hk.2.2.2)
    case scan => exact frame_model (rl_frame hk.2 (by simp))
    case hblank => exact frame_model (rl_frame hk.2 (by simp))
    case vblank => exact frame_model (rl_frame hk.2 (by simp))
  · exact frame_model (scan_frame_ok (scanPpu_frame hs (by omega)))

/-- The LCD's bit masked off leaves what `takes` reads. -/
theorem takes_masked (on : Bool) (x y : U8) (a : U16) (v : U8) :
    takes on (x &&& ~~~ ppu.LCDC_ON_B) y a v = takes on x y a v := by
  have e : (x &&& ~~~ ppu.LCDC_ON_B) &&& 4#u8 = x &&& 4#u8 := by
    apply U8.bv_eq_imp_eq
    simp only [ppu.LCDC_ON_B, UScalar.bv_and, UScalar.bv_not]
    rw [BitVec.and_assoc]
    rfl
  unfold takes
  rw [e, offOk_masked]

/-- WX and the window's bit as `offOk` has them stay so through a write the line
takes. -/
theorem takes_offOk {on : Bool} {lcdc wx : U8} {a : U16} {v : U8} {p : ppu.Ppu}
    (h : takes on lcdc wx a v = true) (hx : offOk lcdc wx = true) (hl : lcdc = p.core.lcdc) :
    offOk (if a = 65344#u16 then (v &&& 127#u8) ||| (p.core.lcdc &&& 128#u8) else p.core.lcdc)
      (if a = 65355#u16 then v else wx) = true := by
  subst hl
  unfold takes at h
  by_cases h40 : a = 65344#u16
  · subst h40
    simp only [↓reduceIte, Bool.and_eq_true] at h
    simp only [↓reduceIte, show ¬ (65344#u16 = 65355#u16) by decide]
    have h := h.1
    unfold offOk at h ⊢
    rwa [merged_low v p.core.lcdc 32#u8 (by decide) (by decide)]
  · by_cases h4b : a = 65355#u16
    · subst h4b
      simpa using h
    · simpa [h40, h4b] using hx

/-- A write on both sides keeps the line's relation, but in mode 3 with the LCD
on: the objects' bit changed with an object at hand, and the window's registers
changed, but WX with the window clear of the move, or WY where nothing reads it
(`WinTaken`). -/
theorem rm_regW (kT : ceres_core.mode3.KaniObjectsTurned) (kW : ceres_core.mode3.KaniWxMoved)
    {l : NetLcdLine} {c : CerFull}
    (h : RM l c) (w : Option (U16 × U8))
    (hw : lcdOn c.ppu = true → m3State c.ppu.pace.state = true → ObjW c.ppu.core w → Clear l c)
    (hx : lcdOn c.ppu = true → m3State c.ppu.pace.state = true → WinW c.ppu.core w →
      WinTaken l c w) :
    ∃ c', cerRegW c w = ok c' ∧ RM (netRegW l w) c' := by
  rcases w with _ | ⟨a, v⟩
  · exact ⟨c, rfl, h⟩
  have hon := rm_on h
  have hg : cerRegs c.ppu = l.blocks.regs := by
    have := rm_regs h
    rw [cpu_registers_of_eq] at this
    exact Result.ok_injective this
  have et : takes l.on l.blocks.regs.lcdc l.blocks.regs.wx a v =
      takes (lcdOn c.ppu) c.ppu.core.lcdc c.ppu.core.wx a v := by
    rw [hon, ← hg]; exact takes_masked _ _ _ _ _
  simp only [netRegW, cerRegW, et]
  cases ht : takes (lcdOn c.ppu) c.ppu.core.lcdc c.ppu.core.wx a v
  · exact ⟨c, by simp, by simpa using h⟩
  simp only [↓reduceIte]
  -- In mode 3 the LCD is on.
  have h3on : m3State c.ppu.pace.state = true → lcdOn c.ppu = true := by
    intro h3
    cases hl : l.on
    · rw [(off_at_parts (rm_off_phase h hl).2.2.1).1] at h3; cases h3
    · rw [hon, hl]
  have low := fun m => merged_low v c.ppu.core.lcdc m
  have h128 : ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) &&& 128#u8 =
      c.ppu.core.lcdc &&& 128#u8 := by
    apply U8.bv_eq_imp_eq
    simp only [UScalar.bv_and, UScalar.bv_or]
    exact bits_on _ _
  by_cases hW : a = 65355#u16 ∧ m3State c.ppu.pace.state = true ∧ v ≠ c.ppu.core.wx
  · -- WX moved in mode 3, the window clear of it.
    obtain ⟨rfl, h3, hne⟩ := hW
    have hO := h3on h3
    obtain ⟨v', ⟨hv, ⟨hLon, -, hidle, hf⟩, g, hr, hlg, hcl⟩ | ⟨hv, -⟩⟩ :=
      hx hO h3 ⟨_, v, rfl, Or.inr (Or.inr ⟨rfl, hne⟩)⟩
    swap
    · cases hv
    obtain rfl : v = v' := by cases hv; rfl
    have hrel : ceres_core.mode3.Related c.lag l.blocks.pipe c.loop := ⟨g, hr, hlg⟩
    obtain ⟨h165, h0⟩ := clear_wx_parts hcl
    obtain ⟨w', wy, wx, hwr, hw', -, he⟩ := cer_write c.ppu 65355#u16 v (rm_model h)
      (fun ha => absurd ha (by decide))
    rw [if_neg (by decide)] at hw'
    obtain rfl : wy = c.ppu.core.wy := congrArg (·.wy) he
    obtain rfl : wx = v := congrArg (·.wx) he
    have hal : Alike3 (ppuWx c.ppu wx) w' := by
      unfold Alike3 AlikeOn
      rw [hw']; rfl
    refine ⟨{ cerWith { c with ppu := ppuWx c.ppu wx } w' with loop := withWx c.loop wx }, ?_,
      Or.inl ⟨.mode3, ?_⟩, by
        have := h.2; revert this; unfold Aligned; split_ifs <;> exact id⟩
    · have el : loopW c 65355#u16 wx = withWx c.loop wx := by
        unfold loopW
        rw [if_neg (by decide), if_pos ⟨rfl, h3, hne⟩]
      simp only [hwr, bind_ok, el]
      rfl
    · have := m3f_with (m3f_wx hf (related_not_start hrel) h0 h165) w' hal
      rw [← hg, ← he]
      rw [← hg] at this
      simp only [hLon, ↓reduceIte]
      exact ⟨hLon, ⟨g, related_wx kW hr hcl, hlg⟩, hidle, this⟩
  by_cases hY : a = 65354#u16 ∧ m3State c.ppu.pace.state = true ∧ v ≠ c.ppu.core.wy
  · -- WY written in mode 3, where nothing reads it.
    obtain ⟨rfl, h3, hne⟩ := hY
    have hO := h3on h3
    obtain ⟨v', ⟨hv, -⟩ | ⟨-, ⟨hLon, hrel, hidle, hf⟩, -⟩⟩ :=
      hx hO h3 ⟨_, v, rfl, Or.inr (Or.inl ⟨rfl, hne⟩)⟩
    · cases hv
    obtain ⟨w', wy, wx, hwr, hw', -, he⟩ := cer_write c.ppu 65354#u16 v (rm_model h)
      (fun ha => absurd ha (by decide))
    rw [if_neg (by decide)] at hw'
    obtain rfl : wy = v := congrArg (·.wy) he
    obtain rfl : wx = c.ppu.core.wx := congrArg (·.wx) he
    have hal : Alike3 (ppuWy c.ppu wy) w' := by
      unfold Alike3 AlikeOn
      rw [hw']; rfl
    refine ⟨cerWith { c with ppu := ppuWy c.ppu wy } w', ?_, Or.inl ⟨.mode3, ?_⟩, by
        have := h.2; revert this; unfold Aligned; split_ifs <;> exact id⟩
    · have el : loopW c 65354#u16 wy = c.loop := by
        unfold loopW
        rw [if_neg (by decide), if_neg (by simp)]
      simp only [hwr, bind_ok, el]
      rfl
    · have := m3f_with (m3f_wy hf (related_not_start hrel)) w' hal
      rw [← hg, ← he]
      rw [← hg] at this
      simp only [hLon, ↓reduceIte]
      exact ⟨hLon, hrel, hidle, this⟩
  by_cases hT : a = 65344#u16 ∧ m3State c.ppu.pace.state = true ∧
      v &&& 2#u8 ≠ c.ppu.core.lcdc &&& 2#u8
  · -- The objects' bit turned in mode 3, no object at hand.
    obtain ⟨rfl, h3, hne⟩ := hT
    have hO := h3on h3
    obtain ⟨⟨hLon, -, hidle, hf⟩, g, hr, hlg, hcl⟩ := hw hO h3 ⟨v, rfl, hne⟩
    have hrel : ceres_core.mode3.Related c.lag l.blocks.pipe c.loop := ⟨g, hr, hlg⟩
    obtain ⟨w', wy, wx, hwr, hw', -, he⟩ := cer_write c.ppu 65344#u16 v (rm_model h)
      (fun _ hs => Or.inr (clear_unread (m3_inv hrel hf) hcl hs))
    rw [if_pos rfl] at hw'
    have e4 : v &&& 4#u8 = c.ppu.core.lcdc &&& 4#u8 := by
      exact (by simpa [takes, hO] using ht : _ ∧ _).2
    have e32 : v &&& 32#u8 = c.ppu.core.lcdc &&& 32#u8 :=
      Classical.byContradiction fun hc => by
        obtain ⟨_, ⟨hv, -⟩ | ⟨hv, -⟩⟩ := hx hO h3 ⟨_, v, rfl, Or.inl ⟨rfl, hc⟩⟩ <;> cases hv
    obtain rfl : wy = c.ppu.core.wy := congrArg (·.wy) he
    obtain rfl : wx = c.ppu.core.wx := congrArg (·.wx) he
    have hal : Alike c.ppu w' := by
      unfold Alike AlikeOn
      rw [hw', show (164#u8 : U8) = (128#u8 ||| 32#u8) ||| 4#u8 by decide]
      exact mask_or (mask_or h128 ((low 32#u8 (by decide) (by decide)).trans e32))
        ((low 4#u8 (by decide) (by decide)).trans e4)
    refine ⟨{ cerWith c w' with loop := withObjects c.loop (!c.loop.objects_enabled) }, ?_,
      Or.inl ⟨.mode3, ?_⟩, by
        have := h.2; revert this; unfold Aligned; split_ifs <;> exact id⟩
    · simp only [hwr, bind_ok, ↓reduceIte, loopW, loopAfter, if_pos (And.intro h3 hne)]; rfl
    · have := m3f_turned hf (related_not_start hrel) w' hal
        (by rw [hw', low 2#u8 (by decide) (by decide)]; exact hne)
      rw [← hg, ← he]
      rw [← hg] at this
      simp only [hLon, ↓reduceIte]
      exact ⟨hLon, ⟨g, related_turned kT hr hcl, hlg⟩, hidle, this⟩
  · obtain ⟨w', wy, wx, hwr, hw', -, he⟩ := cer_write c.ppu a v (rm_model h)
      (fun ha hs => Or.inl (Classical.byContradiction fun hc =>
        hT ⟨ha, by rw [hs]; rfl, hc⟩))
    have el : loopW c a v = c.loop := by
      unfold loopW
      split_ifs with ha
      · exact if_neg fun hc => hT ⟨ha, hc⟩
      · rfl
    refine ⟨{ c with ppu := ppuOff c.ppu w' wy wx }, by simp only [hwr, bind_ok, el], ?_⟩
    have hwx : wx = if a = 65355#u16 then v else c.ppu.core.wx := by
      have := congrArg (·.wx) he
      simp only [heldRegs, cerRegs, regsW] at this
      rw [this]
      split_ifs <;> simp_all
    have b128 : AlikeOn 128#u8 c.ppu w' := by
      unfold AlikeOn; rw [hw']
      split_ifs
      · exact h128
      · rfl
    rw [← hg, ← he]
    cases h3 : m3State c.ppu.pace.state
    · -- Out of mode 3 the line held ready alone reads WX and the window's bit.
      have hok : offOk w'.lcdc wx = true := by
        rw [hw', hwx]; exact takes_offOk ht (rm_rest_offOk h h3) rfl
      cases hl : l.on
      · simp only [Bool.false_eq_true, ↓reduceIte]
        have hr := rm_off_phase h hl
        rw [hg]
        exact Or.inl ⟨.off, rlcd_off_with hr w' wy wx b128 hok⟩ |>.elim
          (fun h1 => ⟨Or.inl h1, fun h' => absurd h' (by simp [netRegs, hl])⟩)
          (fun h1 => h1)
      · simp only [↓reduceIte]
        have e4 : AlikeOn 4#u8 c.ppu w' := by
          unfold AlikeOn; rw [hw']
          split_ifs with ha
          · rw [low 4#u8 (by decide) (by decide)]
            exact (by simpa [takes, ha, hon, hl] using ht : _ ∧ _).2
          · rfl
        rw [hg]
        exact rm_rest h h3 w' wy wx (mask_or b128 e4) hok
    · -- In mode 3 the write changes nothing the loop reads.
      have hO := h3on h3
      have hl : l.on = true := by rw [← hon]; exact hO
      have hX : ¬ WinW c.ppu.core (some (a, v)) := fun hk => by
        have ht := hx hO h3 hk
        obtain ⟨_, _, e, h⟩ := hk
        cases e
        rcases h with ⟨rfl, -⟩ | ⟨rfl, h⟩ | ⟨rfl, h⟩
        · obtain ⟨_, ⟨hv, -⟩ | ⟨hv, -⟩⟩ := ht <;> cases hv
        · exact hY ⟨rfl, h3, h⟩
        · exact hW ⟨rfl, h3, h⟩
      have e : ∀ m, 127#8 &&& m.bv = m.bv → 128#8 &&& m.bv = 0#8 →
          (a = 65344#u16 → v &&& m = c.ppu.core.lcdc &&& m) → AlikeOn m c.ppu w' := by
        intro m h1 h2 h3
        unfold AlikeOn; rw [hw']
        split_ifs with ha
        · exact (low m h1 h2).trans (h3 ha)
        · rfl
      have e4 := e 4#u8 (by decide) (by decide) (fun ha => by
        exact (by simpa [takes, ha, hO] using ht : _ ∧ _).2)
      have e32 := e 32#u8 (by decide) (by decide) (fun ha => Classical.byContradiction fun hc =>
        hX ⟨a, v, rfl, Or.inl ⟨ha, hc⟩⟩)
      have e2 := e 2#u8 (by decide) (by decide) (fun ha => Classical.byContradiction fun hc =>
        hT ⟨ha, h3, hc⟩)
      have hal : Alike c.ppu w' := mask_or (mask_or b128 e32) e4
      obtain rfl : wx = c.ppu.core.wx := by
        rw [hwx]
        split_ifs with ha
        · exact Classical.byContradiction fun hc => hX ⟨a, v, rfl, Or.inr (Or.inr ⟨ha, hc⟩)⟩
        · rfl
      obtain rfl : wy = c.ppu.core.wy := by
        have := congrArg (·.wy) he
        simp only [heldRegs, cerRegs, regsW] at this
        rw [this]
        split_ifs with h1 h2 h3 h4 h5 h6 <;> try rfl
        exact Classical.byContradiction fun hc => hX ⟨a, v, rfl, Or.inr (Or.inl ⟨h6, hc⟩)⟩
      have := rm_with h w' hal (fun _ => mask_or hal e2)
      simp only [hl, ↓reduceIte]
      have en : netHeld l (heldRegs (cerRegs c.ppu) w' c.ppu.core.wy c.ppu.core.wx) =
          netWith l w'.scy w'.bgp w'.obp0 w'.obp1 (w'.lcdc &&& ~~~ ppu.LCDC_ON_B) := by
        rw [hg]
        simp only [netHeld, netWith, heldRegs, ← hg, cerRegs]
      rw [en]
      exact this

end ceres_core.sketch.dmg.line
