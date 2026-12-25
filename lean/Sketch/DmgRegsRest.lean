import Sketch.DmgRegsOff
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
(`rm_rest`). WY it reads through the frame's match alone (`wy_follows`), which
the lemma takes as given.

WX is written so with the LCD on (`netWx`, `cerWx`); a write that breaks `offOk`
is dropped, a known difference (`KReg`), and so is one in mode 3 (`KWx`,
`DmgOamRead.lean`).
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

theorem oamCopy_loose {p : ppu.Ppu} {n : NetLine} (h : OamCopy p n) (w : Held) (wy wx : U8)
    (hwy : ppu.display.glue.wy.wy_follows (ppuOff p w wy wx) = ok true) :
    OamCopy (ppuOff p w wy wx) { n with regs := heldRegs n.regs w wy wx } := by
  obtain ⟨⟨hx, hy⟩, hta, hg, -⟩ := h
  exact ⟨⟨fun k hk => (oam_byte_off _ _ _ _ _).trans (hx k hk),
    fun k hk => (oam_byte_off _ _ _ _ _).trans (hy k hk)⟩,
    fun k hk => ⟨(oam_byte_off _ _ _ _ _).trans (hta k hk).1,
      (oam_byte_off _ _ _ _ _).trans (hta k hk).2⟩, regs_off _ _ _ _ _ hg, hwy⟩

/-- Outside mode 3 the registers set on both sides keep the line's relation, WX
as `offOk` has it and WY's match following the line. -/
theorem rm_rest {l : NetLcdLine} {c : CerFull} (h : RM l c)
    (h3 : m3State c.ppu.pace.state = false) (w : Held) (wy wx : U8)
    (hb : AlikeOn 132#u8 c.ppu w) (hx : offOk w.lcdc wx = true)
    (hwy : ppu.display.glue.wy.wy_follows (ppuOff c.ppu w wy wx) = ok true) :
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
        (line_of_loose _ _ _ _ hw).trans h4, oamCopy_loose h5 w wy wx hwy⟩
    case first =>
      obtain ⟨h1, h2, h4, h5, h6, h7, h8⟩ := hk
      refine ⟨h1, h2, h4, (first_at_loose _ _ _ _ hw).trans h5, ?_,
        (line_of_loose _ _ _ _ hw).trans h7, oamCopy_loose h8 w wy wx hwy⟩
      obtain ⟨d, hd, hd'⟩ := h6
      exact ⟨d, (first_dot_of_wide _ _ _ _).trans hd, hd'⟩
    case scan =>
      obtain ⟨h0, h1, h2, h4, h5, h6, h7, ⟨h8, h9⟩, h10⟩ := hk
      refine ⟨h0, h1, h2, h4, h5, (line_of_loose _ _ _ _ hw).trans h6, h7,
        ⟨scanPpu_loose h8 h3 w wy wx hw, fun hh => ?_⟩, oamCopy_loose h10 w wy wx hwy⟩
      obtain ⟨gx, hg, hr⟩ := h9 hh
      exact ⟨gx, (ghost_at_wide _ _ _ _ _ _).trans hg,
        fun i h1 h2 => (oam_byte_off _ _ _ _ _).trans (hr i h1 h2)⟩
    case hblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, g4, ⟨L, g5, g5'⟩, g6, g7⟩ := hk
      exact ⟨h0, h1, h2, g1, (hblank_at_loose _ _ _ _ hw).trans g2, g3, g4,
        ⟨L, (line_of_loose _ _ _ _ hw).trans g5, g5'⟩, oamCopy_loose g6 w wy wx hwy, g7⟩
    case vblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, ⟨L, g4, g4'⟩, g5, g6⟩ := hk
      exact ⟨h0, h1, h2, g1,
        g2.imp (fun h => (vblank_at_loose _ _ _ _ hw).trans h)
          (fun h => ⟨h.1, h.2.1, (hblank_at_loose _ _ _ _ hw).trans h.2.2⟩), g3,
        ⟨L, (line_of_loose _ _ _ _ hw).trans g4, g4'⟩, oamCopy_loose g5 w wy wx hwy, g6⟩
  · refine Or.inr ⟨hon, ?_, hrd⟩
    obtain ⟨g0, g1, g2, g3, g4, g5, g6, g7⟩ := hg
    refine ⟨?_, scanPpu_loose g1 h3 w wy wx hw, g2, g3, g4, g5,
      (line_of_loose _ _ _ _ hw).trans g6, oamCopy_loose g7 w wy wx hwy⟩
    obtain ⟨gx, gc, hr, h1, h2⟩ := g0
    exact ⟨gx, gc, hr, h1, fun hh => (ghost_at_wide _ _ _ _ _ _).trans (h2 hh)⟩

/-! ### The CPU's write of the line's registers -/

/-- WX written with the LCD on, where the line held ready for mode 3 takes it. -/
def netWx (l : NetLcdLine) (v : U8) : NetLcdLine :=
  if offOk l.blocks.regs.lcdc v then netHeld l { l.blocks.regs with wx := v } else l

/-- Ceres's, its own (`PpuCore::write_wx`). -/
noncomputable def cerWx (c : CerFull) (v : U8) : Result CerFull :=
  if offOk c.ppu.core.lcdc v then do
    let core ← ppu.PpuCore.write_wx c.ppu.core v
    ok { c with ppu := { c.ppu with core := core } }
  else ok c

/-- A write of WX that changes it. -/
def WxW (p : ppu.PpuCore) (w : Option (U16 × U8)) : Prop :=
  ∃ v, w = some (65355#u16, v) ∧ v ≠ p.wx

/-- On both sides it keeps the line's relation, but where it changes WX in mode
3. -/
theorem rm_wx {l : NetLcdLine} {c : CerFull} (h : RM l c) (v : U8)
    (h3 : m3State c.ppu.pace.state = true → v = c.ppu.core.wx) :
    ∃ c', cerWx c v = ok c' ∧ RM (netWx l v) c' := by
  have hg : cerRegs c.ppu = l.blocks.regs := by
    have := rm_regs h
    rw [cpu_registers_of_eq] at this
    exact Result.ok_injective this
  have e : offOk l.blocks.regs.lcdc v = offOk c.ppu.core.lcdc v := by
    rw [← hg]; exact offOk_masked _ _
  unfold cerWx netWx
  rw [e]
  split_ifs with hx
  · obtain ⟨w, hw, h1, h2, h3', h4, hwr⟩ := write_wx_off c.ppu v
    have hwr' : (do
        let core ← ppu.PpuCore.write_wx c.ppu.core v
        ok { c with ppu := { c.ppu with core := core } }) =
        ok { c with ppu := ppuOff c.ppu w c.ppu.core.wy v } := by
      obtain ⟨core, hc, he⟩ := bind_eq_ok hwr
      rw [hc, bind_ok, Result.ok_injective he]
    refine ⟨_, hwr', ?_⟩
    have hr : heldRegs l.blocks.regs w c.ppu.core.wy v = { l.blocks.regs with wx := v } := by
      simp only [heldRegs, ← hg, cerRegs, hw, h1, h2, h3', h4]
    cases hm : m3State c.ppu.pace.state
    · rw [← hr]
      refine rm_rest h hm w _ v (by unfold AlikeOn; rw [hw]) (by rw [hw]; exact hx) ?_
      exact wy_follows_with (p := { c.ppu with core := { c.ppu.core with wx := v } }) w
        (by unfold Alike AlikeOn; rw [hw]) (line_wy_follows h.1)
    · obtain rfl := h3 hm
      have e1 : ({ l.blocks.regs with wx := c.ppu.core.wx } : ppu.display.glue.CpuRegisters) =
          l.blocks.regs := by rw [← hg]; rfl
      have e2 : ppuOff c.ppu w c.ppu.core.wy c.ppu.core.wx = c.ppu := by
        have := hwr
        simp only [ppu.PpuCore.write_wx, bind_ok] at this
        exact (Result.ok_injective this).symm
      rw [e1, e2]
      exact h
  · exact ⟨c, rfl, h⟩

/-- The netlist's line after the CPU's write of LCDC (but bit 7, which the
line's M-cycle takes), SCY, a palette, WY or WX: with the LCD on, the pixels'
(`netRegOn`) and WX (`netWx`); with it off, any, where WX is as `ended_ready`
takes it (`netRegs`), the others a known difference (`KReg`) of which nothing is
taken. -/
def netRegW (l : NetLcdLine) : Option (U16 × U8) → NetLcdLine
  | none => l
  | some (a, v) =>
    if l.on then if a = 65355#u16 then netWx l v else netRegOn l (some (a, v))
    else
      let g := regsW l.blocks.regs a v
      if offOk g.lcdc g.wx then netRegs l g else l

/-- Ceres's: with the LCD on, `cerRegOn` and `cerWx`; off, `cerOffW`. -/
noncomputable def cerRegW (c : CerFull) : Option (U16 × U8) → Result CerFull
  | none => ok c
  | some (a, v) =>
    if lcdOn c.ppu then if a = 65355#u16 then cerWx c v else cerRegOn c (some (a, v))
    else
      let g := regsW (cerRegs c.ppu) a v
      if offOk g.lcdc g.wx then cerOffW c a v else ok c

/-- A write on both sides keeps the line's relation, but in mode 3 with the LCD
on: the objects' bit changed with an object at hand, and WX changed. -/
theorem rm_regW (kT : ceres_core.mode3.KaniObjectsTurned) {l : NetLcdLine} {c : CerFull}
    (h : RM l c) (w : Option (U16 × U8))
    (hw : lcdOn c.ppu = true → m3State c.ppu.pace.state = true → ObjW c.ppu.core w → Clear l c)
    (hx : lcdOn c.ppu = true → m3State c.ppu.pace.state = true → ¬ WxW c.ppu.core w) :
    ∃ c', cerRegW c w = ok c' ∧ RM (netRegW l w) c' := by
  cases w with
  | none => exact ⟨c, rfl, h⟩
  | some w =>
    obtain ⟨a, v⟩ := w
    have hon := rm_on h
    cases hl : l.on
    · have hr := rm_off_phase h hl
      have hg : l.blocks.regs = cerRegs c.ppu := by
        have := hr.2.2.2.2.2.2.1
        rw [cpu_registers_of_eq] at this
        exact (Result.ok_injective this).symm
      rw [hl] at hon
      simp only [netRegW, cerRegW, hl, hon, Bool.false_eq_true, ↓reduceIte, ← hg]
      split_ifs with hx
      · obtain ⟨c', hc, hr'⟩ := rlcd_off_regW hr a v hx
        refine ⟨c', hc, Or.inl ⟨.off, hr'⟩, fun h' => absurd h' ?_⟩
        simp [netRegs, hl]
      · exact ⟨c, rfl, h⟩
    · rw [hl] at hon
      simp only [netRegW, cerRegW, hl, hon, ↓reduceIte]
      by_cases ha : a = 65355#u16
      · subst ha
        simp only [↓reduceIte]
        exact rm_wx h v fun h3 => Classical.byContradiction fun hne => hx hon h3 ⟨v, rfl, hne⟩
      · simp only [if_neg ha]
        exact rm_regOn kT h (some (a, v)) (hw hon)

end ceres_core.sketch.dmg.line
