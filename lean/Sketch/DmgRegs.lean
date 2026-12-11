import Sketch.DmgMcycle
open Aeneas Aeneas.Std Result
open ceres_core
open ceres_core.linedot (NetLine)
open ceres_core.sketch.dmg ceres_core.sketch.dmg.line

/-!
# SCY and the palettes beside the line

SCY, BGP, OBP0 and OBP1 are held with the line (`NetLine`'s `regs`, ceres's
`PpuCore`), and nothing the line's relation states reads them but `OamCopy`,
which holds the two sides' alike. So a write of one applied on both sides
keeps the relation (`rm_with`).
-/

namespace ceres_core.sketch.dmg.line

/-- The netlist's line with SCY and the palettes set. -/
def netWith (l : NetLcdLine) (scy bgp obp0 obp1 : U8) : NetLcdLine :=
  { l with blocks := { l.blocks with
      regs := { l.blocks.regs with scy := scy, bgp := bgp, obp0 := obp0, obp1 := obp1 } } }

/-- Ceres's PPU with the same. -/
def ppuWith (p : ppu.Ppu) (scy bgp obp0 obp1 : U8) : ppu.Ppu :=
  { p with core := { p.core with scy := scy, bgp := bgp, obp0 := obp0, obp1 := obp1 } }

def cerWith (c : CerFull) (scy bgp obp0 obp1 : U8) : CerFull :=
  { c with ppu := ppuWith c.ppu scy bgp obp0 obp1 }

/-! ### Nothing the line's relation reads of ceres's PPU reads these registers

Each predicate, unfolded to the fields it reads, is the same. -/

/-- Unfold the glue's functions of the PPU. -/
macro "blind" : tactic => `(tactic| (simp (config := { failIfUnchanged := false }) only [ppuWith, bind_ok,
  ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut,
  ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.Ppu.impl.core,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.fetcher,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled,
  ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.wx, ppu.display.Ppu.sleep,
  ppu.display.Ppu.sleep_in_line, ppu.display.PpuCore.double_speed,
  ppu.display.PpuCore.is_cgb_hardware, ppu.display.cgb_c.PpuCore.cgb_c_hblank,
  ppu.display.cgb_c.PpuCore.cgb_c_timing, ppu.display.glue.clock_at, ppu.display.glue.clock_lead,
  ppu.display.glue.cpu_registers_of, ppu.display.glue.dot_done, ppu.display.glue.first_dot,
  ppu.display.glue.hblank.hblank_at, ppu.display.glue.hblank.hblank_line_at,
  ppu.display.glue.hblank.run_at, ppu.display.glue.in_frame, ppu.display.glue.latches_of,
  ppu.display.glue.lcd.dmg_frame, ppu.display.glue.lcd.first_at,
  ppu.display.glue.lcd.first_dot_of, ppu.display.glue.lcd.off_at, ppu.display.glue.lead_fits,
  ppu.display.glue.line_clock, ppu.display.glue.loop_of, ppu.display.glue.oam_byte,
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
  ppu.display.timing.PpuCore.timing_mode3_end, ppu.display.window.Ppu.wy_check,
  ppu.oam.PpuCore.oam]))

variable (p : ppu.Ppu) (scy bgp obp0 obp1 : U8)

theorem line_of_with : ppu.display.glue.scan.line_of (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.scan.line_of p := by
  unfold ppu.display.glue.scan.line_of
  blind
  try rfl

theorem off_at_with : ppu.display.glue.lcd.off_at (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.lcd.off_at p := by
  unfold ppu.display.glue.lcd.off_at
  blind
  try rfl

theorem first_at_with : ppu.display.glue.lcd.first_at (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.lcd.first_at
  blind
  try rfl

theorem first_dot_of_with : ppu.display.glue.lcd.first_dot_of (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.lcd.first_dot_of p := by
  unfold ppu.display.glue.lcd.first_dot_of
  blind
  try rfl

theorem hblank_at_with : ppu.display.glue.hblank.hblank_at (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.hblank.hblank_at p := by
  unfold ppu.display.glue.hblank.hblank_at
  blind
  try rfl

theorem vblank_at_with : ppu.display.glue.vblank.vblank_at (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.vblank.vblank_at p := by
  unfold ppu.display.glue.vblank.vblank_at
  blind
  try rfl

theorem scan_at_with (m h) : ppu.display.glue.scan.scan_at (ppuWith p scy bgp obp0 obp1) m h =
    ppu.display.glue.scan.scan_at p m h := by
  unfold ppu.display.glue.scan.scan_at
  blind
  try rfl

theorem tail_from_with (m h) : ppu.display.glue.scan.tail_from (ppuWith p scy bgp obp0 obp1) m h =
    ppu.display.glue.scan.tail_from p m h := by
  unfold ppu.display.glue.scan.tail_from
  blind
  try rfl

theorem mode3_start_at_with (m) : ppu.display.glue.scan.mode3_start_at (ppuWith p scy bgp obp0 obp1) m =
    ppu.display.glue.scan.mode3_start_at p m := by
  unfold ppu.display.glue.scan.mode3_start_at
  blind
  try rfl

theorem loop_of_with : ppu.display.glue.loop_of (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.loop_of p := by
  unfold ppu.display.glue.loop_of
  blind
  try rfl

theorem ghost_at_with (m g) : ppu.display.glue.scan.ghost_at (ppuWith p scy bgp obp0 obp1) m g =
    ppu.display.glue.scan.ghost_at p m g := by
  unfold ppu.display.glue.scan.ghost_at
  blind
  try rfl

theorem dot_done_with : ppu.display.glue.dot_done (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.dot_done p := by
  unfold ppu.display.glue.dot_done
  blind
  try rfl

theorem registers_with : ppu.display.glue.registers (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.registers p := by
  unfold ppu.display.glue.registers
  blind
  try rfl

theorem first_dot_with : ppu.display.glue.first_dot (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.first_dot p := by
  unfold ppu.display.glue.first_dot
  blind
  try rfl

theorem latches_of_with : ppu.display.glue.latches_of (ppuWith p scy bgp obp0 obp1) =
    ppu.display.glue.latches_of p := by
  unfold ppu.display.glue.latches_of
  blind
  try rfl

theorem oam_byte_with (k) : ppu.display.glue.oam_byte (ppuWith p scy bgp obp0 obp1) k =
    ppu.display.glue.oam_byte p k := by
  unfold ppu.display.glue.oam_byte
  blind
  try rfl

theorem lineClock_with : ceres_core.glue.lineClock (ppuWith p scy bgp obp0 obp1) =
    ceres_core.glue.lineClock p := by
  unfold ceres_core.glue.lineClock ppuWith
  try rfl

theorem modelStart_with : modelStart (ppuWith p scy bgp obp0 obp1) = modelStart p := by
  unfold modelStart ppuWith
  try rfl

theorem oamCopy_with {p : ppu.Ppu} {n : NetLine} (h : OamCopy p n) (scy bgp obp0 obp1 : U8) :
    OamCopy (ppuWith p scy bgp obp0 obp1)
      { n with regs := { n.regs with scy := scy, bgp := bgp, obp0 := obp0, obp1 := obp1 } } := by
  obtain ⟨⟨hx, hy⟩, hta, hg⟩ := h
  refine ⟨⟨fun k hk => (oam_byte_with ..).trans (hx k hk),
    fun k hk => (oam_byte_with ..).trans (hy k hk)⟩,
    fun k hk => ⟨(oam_byte_with ..).trans (hta k hk).1, (oam_byte_with ..).trans (hta k hk).2⟩, ?_⟩
  simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    lift, bind_ok] at hg ⊢
  simp only [ppuWith]
  rw [← Result.ok_injective hg]

theorem rm_with {l : NetLcdLine} {c : CerFull} (h : RM l c) (scy bgp obp0 obp1 : U8) :
    RM (netWith l scy bgp obp0 obp1) (cerWith c scy bgp obp0 obp1) := by
  obtain ⟨hl, ha⟩ := h
  refine ⟨?_, ha⟩
  rcases hl with ⟨k, hk⟩ | ⟨hon, ⟨hg, hrd⟩⟩
  · refine Or.inl ⟨k, ?_⟩
    cases k <;>
      simp only [RLcd, RL, FirstC, ScanF, M3F, HBlankG, VBlankG, ScanPpu, GhostS, GhostOam,
        ceres_core.glue.CerInv, ceres_core.glue.CerStartInv, toLine, netWith, cerWith, line_of_with, off_at_with, first_at_with,
        first_dot_of_with, hblank_at_with, vblank_at_with, scan_at_with, tail_from_with,
        mode3_start_at_with, loop_of_with, ghost_at_with, dot_done_with, registers_with,
        first_dot_with, lineClock_with, modelStart_with, oam_byte_with] at hk ⊢
    case off =>
      obtain ⟨h1, h2, h3, h4, h5⟩ := hk
      exact ⟨h1, h2, h3, h4, oamCopy_with h5 _ _ _ _⟩
    case first =>
      obtain ⟨h1, h2, h3, h4, h5, h6, h7⟩ := hk
      exact ⟨h1, h2, h3, h4, h5, h6, oamCopy_with h7 _ _ _ _⟩
    case scan =>
      obtain ⟨h0, h1, h2, h3, h4, h5, h6, h7, h8⟩ := hk
      exact ⟨h0, h1, h2, h3, h4, h5, h6, h7, oamCopy_with h8 _ _ _ _⟩
    case start =>
      obtain ⟨h0, h1, h2, m1, m2, m3, m4, m5, m6, m7, m8, m9⟩ := hk
      exact ⟨h0, h1, h2, m1, m2, m3, m4, m5, m6, m7, oamCopy_with m8 _ _ _ _, m9⟩
    case mode3 =>
      obtain ⟨h0, h1, h2, m1, m2, m3, m4, m5, m6, m7, m8, m9⟩ := hk
      exact ⟨h0, h1, h2, m1, m2, m3, m4, m5, m6, m7, oamCopy_with m8 _ _ _ _, m9⟩
    case hblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, g4, g5, g6, g7⟩ := hk
      exact ⟨h0, h1, h2, g1, g2, g3, g4, g5, oamCopy_with g6 _ _ _ _, g7⟩
    case vblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, g4, g5, g6⟩ := hk
      exact ⟨h0, h1, h2, g1, g2, g3, g4, oamCopy_with g5 _ _ _ _, g6⟩
  · refine Or.inr ⟨hon, ?_, hrd⟩
    unfold GScan GhostD ScanPpu at hg ⊢
    simp only [netWith, cerWith, line_of_with, ghost_at_with, hblank_at_with, scan_at_with,
      tail_from_with, mode3_start_at_with, loop_of_with, lineClock_with, modelStart_with]
    obtain ⟨g0, g1, g2, g3, g4, g5, g6, g7⟩ := hg
    exact ⟨g0, g1, g2, g3, g4, g5, g6, oamCopy_with g7 _ _ _ _⟩

/-- Both sides hold the same registers. -/
theorem rm_regs {l : NetLcdLine} {c : CerFull} (h : RM l c) :
    ppu.display.glue.cpu_registers_of c.ppu = ok l.blocks.regs := by
  rcases h.1 with ⟨k, hk⟩ | ⟨-, ⟨hg, -⟩⟩
  · cases k
    case off => exact hk.2.2.2.2.2.2
    case first => exact hk.2.2.2.2.2.2.2.2
    case scan => exact hk.2.2.2.2.2.2.2.2.2.2
    case start => exact hk.2.2.2.2.2.2.2.2.2.2.1.2.2
    case mode3 => exact hk.2.2.2.2.2.2.2.2.2.2.1.2.2
    case hblank => exact hk.2.2.2.2.2.2.2.2.1.2.2
    case vblank => exact hk.2.2.2.2.2.2.2.1.2.2
  · exact hg.2.2.2.2.2.2.2.2.2

/-! ### The CPU's accesses to them -/

/-- SCY's and the palettes' addresses (FF42, FF47 to FF49). -/
def isReg (a : U16) : Bool :=
  a = 65346#u16 || a = 65351#u16 || a = 65352#u16 || a = 65353#u16

/-- The byte the netlist's line holds for one of them. -/
def regVal (g : ppu.display.glue.CpuRegisters) (a : U16) : U8 :=
  if a = 65346#u16 then g.scy
  else if a = 65351#u16 then g.bgp else if a = 65352#u16 then g.obp0 else g.obp1

/-- The byte ceres's PPU holds for one of them. -/
def cerRegVal (p : ppu.Ppu) (a : U16) : U8 :=
  if a = 65346#u16 then p.core.scy
  else if a = 65351#u16 then p.core.bgp
  else if a = 65352#u16 then p.core.obp0 else p.core.obp1

/-- The netlist's line with the CPU's write of one of them taken. -/
def netRegW (l : NetLcdLine) : Option (U16 × U8) → NetLcdLine
  | none => l
  | some (a, v) =>
    let g := l.blocks.regs
    netWith l (if a = 65346#u16 then v else g.scy) (if a = 65351#u16 then v else g.bgp)
      (if a = 65352#u16 then v else g.obp0) (if a = 65353#u16 then v else g.obp1)

/-- Ceres's write of one of them, its own (`PpuCore::write_scy`, ..). -/
def cerRegW (c : CerFull) : Option (U16 × U8) → Result CerFull
  | none => ok c
  | some (a, v) => do
    let core ←
      if a = 65346#u16 then ppu.PpuCore.write_scy c.ppu.core v
      else if a = 65351#u16 then ppu.PpuCore.write_bgp c.ppu.core v
      else if a = 65352#u16 then ppu.PpuCore.write_obp0 c.ppu.core v
      else if a = 65353#u16 then ppu.PpuCore.write_obp1 c.ppu.core v
      else ok c.ppu.core
    ok { c with ppu := { c.ppu with core := core } }

/-- Both sides hold the same bytes. -/
theorem rm_regVal {l : NetLcdLine} {c : CerFull} (h : RM l c) (a : U16) :
    regVal l.blocks.regs a = cerRegVal c.ppu a := by
  have hg := rm_regs h
  simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    lift, bind_ok] at hg
  unfold regVal cerRegVal
  rw [← Result.ok_injective hg]

/-- A write of one of them on both sides keeps the line's relation. -/
theorem rm_regW {l : NetLcdLine} {c : CerFull} (h : RM l c) (w : Option (U16 × U8)) :
    ∃ c', cerRegW c w = ok c' ∧ RM (netRegW l w) c' := by
  cases w with
  | none => exact ⟨c, rfl, h⟩
  | some w =>
    obtain ⟨a, v⟩ := w
    have hg := rm_regs h
    simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      lift, bind_ok] at hg
    have hg := (Result.ok_injective hg).symm
    refine ⟨cerWith c (if a = 65346#u16 then v else l.blocks.regs.scy)
      (if a = 65351#u16 then v else l.blocks.regs.bgp)
      (if a = 65352#u16 then v else l.blocks.regs.obp0)
      (if a = 65353#u16 then v else l.blocks.regs.obp1), ?_, rm_with h _ _ _ _⟩
    simp only [cerRegW, cerWith, ppuWith, hg]
    split_ifs <;>
      first
        | rfl
        | (subst_vars; contradiction)
        | simp [ppu.PpuCore.write_scy, ppu.PpuCore.write_bgp, ppu.PpuCore.write_obp0,
            ppu.PpuCore.write_obp1]

end ceres_core.sketch.dmg.line
