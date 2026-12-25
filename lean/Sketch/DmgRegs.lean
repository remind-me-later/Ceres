import Sketch.DmgTurn
open Aeneas Aeneas.Std Result
open ceres_core
open ceres_core.linedot (NetLine)
open ceres_core.sketch.dmg ceres_core.sketch.dmg.line

/-!
# SCY, the palettes and LCDC's pixel bits beside the line

SCY, BGP, OBP0, OBP1 and LCDC's bits 0, 3, 4 and 6 are held with the line
(`NetLine`'s `regs`, ceres's `PpuCore`), and nothing the line's relation states
reads them but `OamCopy`, which holds the two sides' alike. So a write of one
applied on both sides keeps the relation (`rm_with`). So does one of LCDC's
bit 1 (the objects), but in mode 3, whose loop holds it: there with no object
at hand (`Clear`, `m3f_turned`, `DmgTurn.lean`). LCDC's write is ceres's
`Ppu::write_lcdc`, which also sets caches and schedules a WY check, none read
by the relation (`write_lcdc_alike`).
-/

namespace ceres_core.sketch.dmg.line

/-- The netlist's line with SCY, the palettes and LCDC but its bit 7 set. -/
def netWith (l : NetLcdLine) (scy bgp obp0 obp1 lcdc : U8) : NetLcdLine :=
  { l with blocks := { l.blocks with
      regs := { l.blocks.regs with
        scy := scy, bgp := bgp, obp0 := obp0, obp1 := obp1, lcdc := lcdc } } }

/-- What the CPU's writes of these registers change of ceres's PPU: the
registers, and for LCDC (`Ppu::write_lcdc`) its CGB copy, the object fetch's
size and the WY check it schedules. -/
structure Held where
  scy : U8
  bgp : U8
  obp0 : U8
  obp1 : U8
  lcdc : U8
  cgb : ppu.display.cgb_c.CgbC
  fetch : ppu.display.objects.ObjectFetch
  sched : Bool

/-- Ceres's PPU with them. -/
def ppuWith (p : ppu.Ppu) (w : Held) : ppu.Ppu :=
  { p with
    core := { p.core with
      scy := w.scy, bgp := w.bgp, obp0 := w.obp0, obp1 := w.obp1, lcdc := w.lcdc,
      d := { p.core.d with
        cgb_c := w.cgb
        obj_fetch := w.fetch
        wy_match := { p.core.d.wy_match with
          scheduled := p.core.d.wy_match.scheduled || w.sched } } } }

def cerWith (c : CerFull) (w : Held) : CerFull := { c with ppu := ppuWith c.ppu w }

/-- LCDC under a mask, as the PPU holds it. -/
def AlikeOn (k : U8) (p : ppu.Ppu) (w : Held) : Prop := w.lcdc &&& k = p.core.lcdc &&& k

/-- LCDC's bits the line's relation reads outside mode 3: the LCD's, the
window's and the object size's (bits 7, 5 and 2). -/
abbrev Alike (p : ppu.Ppu) (w : Held) : Prop := AlikeOn 164#u8 p w

/-- In mode 3 its loop holds the objects' too (bit 1). The others (0, 3, 4
and 6) choose which pixels and tiles are drawn. -/
abbrev Alike3 (p : ppu.Ppu) (w : Held) : Prop := AlikeOn 166#u8 p w

theorem AlikeOn.mask {k : U8} {p : ppu.Ppu} {w : Held} (h : AlikeOn k p w) (m : U8)
    (hm : k &&& m = m) : w.lcdc &&& m = p.core.lcdc &&& m := by
  rw [← hm]
  unfold AlikeOn at h
  have e : ∀ x : U8, x &&& (k &&& m) = (x &&& k) &&& m := fun x => by
    apply U8.bv_eq_imp_eq; simp [BitVec.and_assoc]
  rw [e, e, h]

/-! ### Nothing the line's relation reads of ceres's PPU reads these registers

Each predicate, unfolded to the fields it reads, is the same, LCDC read under a
mask of the bits alike. -/

/-- Unfold the glue's functions of the PPU. -/
macro "blind" : tactic => `(tactic| (simp (config := { failIfUnchanged := false }) only [ppuWith, bind_ok,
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

/-- Rewrite LCDC's masked reads to the PPU's own. -/
macro "alike" h:ident : tactic => `(tactic| (
  try simp only [ppu.LCDC_ON_B, ppu.LCDC_WIN_EN_B, ppu.LCDC_OBJ_SIZE_B, ppu.LCDC_OBJ_EN_B,
    AlikeOn.mask $h 128#u8 (by decide), AlikeOn.mask $h 32#u8 (by decide),
    AlikeOn.mask $h 4#u8 (by decide)]
  try simp only [ppu.LCDC_OBJ_EN_B, AlikeOn.mask $h 2#u8 (by decide)]
  try rfl))

section

variable (p : ppu.Ppu) (w : Held) (hw : Alike p w)
include hw

theorem line_of_with : ppu.display.glue.scan.line_of (ppuWith p w) =
    ppu.display.glue.scan.line_of p := by
  unfold ppu.display.glue.scan.line_of
  blind
  alike hw

theorem off_at_with : ppu.display.glue.lcd.off_at (ppuWith p w) =
    ppu.display.glue.lcd.off_at p := by
  unfold ppu.display.glue.lcd.off_at
  blind
  alike hw

theorem first_at_with : ppu.display.glue.lcd.first_at (ppuWith p w) =
    ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.lcd.first_at
  blind
  alike hw

theorem first_dot_of_with : ppu.display.glue.lcd.first_dot_of (ppuWith p w) =
    ppu.display.glue.lcd.first_dot_of p := by
  unfold ppu.display.glue.lcd.first_dot_of
  blind
  alike hw

theorem hblank_at_with : ppu.display.glue.hblank.hblank_at (ppuWith p w) =
    ppu.display.glue.hblank.hblank_at p := by
  unfold ppu.display.glue.hblank.hblank_at
  blind
  alike hw

theorem vblank_at_with : ppu.display.glue.vblank.vblank_at (ppuWith p w) =
    ppu.display.glue.vblank.vblank_at p := by
  unfold ppu.display.glue.vblank.vblank_at
  blind
  alike hw

theorem scan_at_with (m h) : ppu.display.glue.scan.scan_at (ppuWith p w) m h =
    ppu.display.glue.scan.scan_at p m h := by
  unfold ppu.display.glue.scan.scan_at
  blind
  alike hw

theorem tail_from_with (m h) : ppu.display.glue.scan.tail_from (ppuWith p w) m h =
    ppu.display.glue.scan.tail_from p m h := by
  unfold ppu.display.glue.scan.tail_from
  blind
  alike hw

theorem ghost_at_with (m g) : ppu.display.glue.scan.ghost_at (ppuWith p w) m g =
    ppu.display.glue.scan.ghost_at p m g := by
  unfold ppu.display.glue.scan.ghost_at
  blind
  alike hw

/-- But for LCDC, which the line's relation reads none of. -/
theorem registers_with : ppu.display.glue.registers (ppuWith p w) =
    (ppu.display.glue.registers p >>= fun r => ok { r with lcdc := w.lcdc }) := by
  unfold ppu.display.glue.registers
  blind
  simp only [Bind.bind, Aeneas.Std.bind_ok]

theorem first_dot_with : ppu.display.glue.first_dot (ppuWith p w) =
    ppu.display.glue.first_dot p := by
  unfold ppu.display.glue.first_dot
  blind
  alike hw

theorem latches_of_with : ppu.display.glue.latches_of (ppuWith p w) =
    ppu.display.glue.latches_of p := by
  unfold ppu.display.glue.latches_of
  blind
  alike hw

theorem oam_byte_with (k) : ppu.display.glue.oam_byte (ppuWith p w) k =
    ppu.display.glue.oam_byte p k := by
  unfold ppu.display.glue.oam_byte
  blind
  alike hw

theorem lineClock_with : ceres_core.glue.lineClock (ppuWith p w) =
    ceres_core.glue.lineClock p := by
  unfold ceres_core.glue.lineClock ppuWith
  alike hw

theorem modelStart_with : modelStart (ppuWith p w) = modelStart p := by
  unfold modelStart ppuWith
  alike hw

end

/-! In mode 3 the loop reads the objects' bit, and only the loop does. -/

/-- The loop the PPU holds with them, the objects' bit LCDC's. -/
theorem loop_of_objects (p : ppu.Ppu) (w : Held) (hw : Alike p w) :
    ∃ b, ppu.display.glue.loop_of (ppuWith p w) =
        (do let l ← ppu.display.glue.loop_of p; ok (withObjects l b)) ∧
      (p.core.model = .DmgB → b = (w.lcdc &&& 2#u8 != 0#u8)) := by
  obtain ⟨b, hb⟩ : ∃ b, ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled
      (ppuWith p w).core = ok b := by
    unfold ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled
      ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    simp only [lift, bind_ok]
    split
    · exact ⟨_, rfl⟩
    · cases (ppuWith p w).core.model <;> exact ⟨_, rfl⟩
  obtain ⟨b0, hb0⟩ : ∃ b, ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled
      p.core = ok b := by
    unfold ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled
      ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    simp only [lift, bind_ok]
    split
    · exact ⟨_, rfl⟩
    · cases p.core.model <;> exact ⟨_, rfl⟩
  have em : ppu.display.glue.mode3_of (ppuWith p w) = ppu.display.glue.mode3_of p := by
    simp only [ppu.display.glue.mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppuWith,
      bind_ok]
  refine ⟨b, ?_, fun hm => ?_⟩
  · unfold ppu.display.glue.loop_of
    rw [em, hb, hb0]
    simp only [ppu.display.glue.copy_pace,
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.mixer_scx,
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.window_enabled,
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wx,
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wy_triggered,
      ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppuWith, lift, ppu.LCDC_WIN_EN_B,
      AlikeOn.mask hw 32#u8 (by decide), Aeneas.Std.bind_ok, Aeneas.Std.bind_assoc]
    rfl
  · have hm' : (ppuWith p w).core.model = .DmgB := hm
    unfold ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled at hb
    simp only [lift, bind_ok, ppu.display.PpuCore.is_cgb_hardware, hm', Model.is_cgb_hardware,
      ppu.LCDC_OBJ_EN_B] at hb
    have e : (ppuWith p w).core.lcdc = w.lcdc := rfl
    rw [e] at hb
    cases hc : (w.lcdc &&& 2#u8 != 0#u8) <;> simp [hc] at hb <;> exact hb

/-- Between two dots, or at the loop's first, whatever the objects' bit. -/
theorem dot_done_with (p : ppu.Ppu) (w : Held) (hw : Alike p w) :
    ppu.display.glue.dot_done (ppuWith p w) = ppu.display.glue.dot_done p := by
  have inner : ∀ q : ppu.Ppu, Alike q w →
      ppu.display.glue.in_frame (ppuWith q w) = ppu.display.glue.in_frame q ∧
      ppu.display.glue.rests_in_loop (ppuWith q w) = ppu.display.glue.rests_in_loop q ∧
      ppu.display.glue.loop_ready (ppuWith q w) = ppu.display.glue.loop_ready q ∧
      ppu.display.glue.first_dot (ppuWith q w) = ppu.display.glue.first_dot q ∧
      ppu.display.glue.clock_at (ppuWith q w) false = ppu.display.glue.clock_at q false ∧
      ppu.display.glue.scan.ended_ready (ppuWith q w) = ppu.display.glue.scan.ended_ready q := by
    intro q hq
    obtain ⟨b, hl, -⟩ := loop_of_objects q w hq
    refine ⟨?_, ?_, ?_, first_dot_with q w hq, ?_, ?_⟩
    · unfold ppu.display.glue.in_frame
      rw [hl]
      simp only [Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok,
        ppu.display.background.relation.objects_fit, withObjects]
      blind
      alike hq
    · unfold ppu.display.glue.rests_in_loop
      rw [hl]
      simp only [Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok]
      rfl
    · unfold ppu.display.glue.loop_ready
      rw [hl]
      simp only [Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok]
      rfl
    · unfold ppu.display.glue.clock_at
      blind
      alike hq
    · unfold ppu.display.glue.scan.ended_ready
      blind
      alike hq
  unfold ppu.display.glue.dot_done
  congr 1
  funext ⟨s, d⟩
  have h := inner { p with pace := { p.pace with state := s } } hw
  rw [show ppuWith { p with pace := { p.pace with state := s } } w =
    { ppuWith p w with pace := { (ppuWith p w).pace with state := s } } from rfl] at h
  obtain ⟨h1, h2, h3, h4, h5, h6⟩ := h
  rw [Aeneas.Std.uncurry_apply_pair, Aeneas.Std.uncurry_apply_pair, h1, h2, h3, h4, h5, h6]
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem mode3_start_at_with (p : ppu.Ppu) (w : Held) (hw : Alike p w) (m) :
    ppu.display.glue.scan.mode3_start_at (ppuWith p w) m =
      ppu.display.glue.scan.mode3_start_at p m := by
  unfold ppu.display.glue.scan.mode3_start_at
  try simp only [dot_done_with p w hw, first_dot_with p w hw]
  blind
  alike hw

section

variable (p : ppu.Ppu) (w : Held) (hw : Alike3 p w)
include hw

theorem Alike3.out : Alike p w := by
  have h := hw.mask 164#u8 (by decide)
  exact h

theorem loop_of_with : ppu.display.glue.loop_of (ppuWith p w) =
    ppu.display.glue.loop_of p := by
  unfold ppu.display.glue.loop_of ppu.display.glue.copy_pace
  blind
  rcases p.mode3.run.window.saved with _ | ⟨fifo, step, f⟩ <;>
    simp only [Bind.bind, Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok] <;> alike hw

end

/-- A write keeps WY's match following the line: LCDC's bits 7 and 5 are as
they were, and a check it schedules is one more, never one less. -/
theorem wy_follows_with {p : ppu.Ppu} (w : Held) (hw : Alike p w)
    (h : ppu.display.glue.wy.wy_follows p = ok true) :
    ppu.display.glue.wy.wy_follows (ppuWith p w) = ok true := by
  have e7 : w.lcdc &&& ppu.LCDC_ON_B = p.core.lcdc &&& ppu.LCDC_ON_B :=
    hw.mask _ (by simp only [ppu.LCDC_ON_B]; decide)
  have e5 : w.lcdc &&& ppu.LCDC_WIN_EN_B = p.core.lcdc &&& ppu.LCDC_WIN_EN_B :=
    hw.mask _ (by simp only [ppu.LCDC_WIN_EN_B]; decide)
  have hr : ∀ l, ppu.display.glue.wy.reached (ppuWith p w) l =
      ppu.display.glue.wy.reached p l := fun l => by
    simp only [ppu.display.glue.wy.reached, ppuWith, e5]
    rfl
  have hm : ∀ l, ppu.display.glue.wy.matched (ppuWith p w) l =
      ppu.display.glue.wy.matched p l := fun l => by
    simp only [ppu.display.glue.wy.matched, hr]; rfl
  have hl : ∀ l, ppu.display.glue.wy.line_follows (ppuWith p w) l =
      ppu.display.glue.wy.line_follows p l := fun l => by
    simp only [ppu.display.glue.wy.line_follows, hm]; rfl
  have h0 : ppu.display.glue.wy.line0_follows (ppuWith p w) =
      ppu.display.glue.wy.line0_follows p := by
    simp only [ppu.display.glue.wy.line0_follows, hm]; rfl
  have hf : ppu.display.glue.wy.first_follows p = ok true →
      ppu.display.glue.wy.first_follows (ppuWith p w) = ok true := by
    intro hp
    unfold ppu.display.glue.wy.first_follows at hp ⊢
    simp only [hm]
    dsimp only [ppuWith]
    cases hs : p.pace.state <;> simp only [hs] at hp ⊢
    case LcdOn | FirstLine =>
      simp only [Result.ok.injEq, Bool.and_eq_true] at hp ⊢
      exact ⟨⟨hp.1.1, by rw [hp.1.2]; rfl⟩, hp.2⟩
    all_goals
      obtain ⟨counted, hc, hp⟩ := ceres_core.bisim.bind_eq_ok hp
      obtain ⟨b, hb, hp⟩ := ceres_core.bisim.bind_eq_ok hp
      rw [hc, bind_ok, hb, bind_ok]
      simp only [Result.ok.injEq, Bool.or_eq_true, Bool.and_eq_true] at hp ⊢
      exact hp.imp id fun hp => ⟨⟨⟨hp.1.1.1, Or.inl hp.1.1.2⟩, hp.1.2⟩, hp.2⟩
  unfold ppu.display.glue.wy.wy_follows at h ⊢
  have e1 : (ppuWith p w).core.lcdc = w.lcdc := rfl
  simp only [e1, e7, hl, h0, hm]
  by_cases hF : ppu.display.glue.wy.first_follows p = ok true
  · rw [hF] at h
    rw [hf hF]
    exact h
  · obtain ⟨i, hi, h⟩ := ceres_core.bisim.bind_eq_ok h
    rw [hi, bind_ok]
    split at h
    · rename_i c
      rw [if_pos c]
      exact h
    · rename_i c
      rw [if_neg c]
      split at h
      · rename_i c'
        rw [if_pos (show (ppuWith p w).core.d.current_line ≥ ppu.display.LINES from c')]
        exact h
      · rename_i c'
        rw [if_neg (show ¬ (ppuWith p w).core.d.current_line ≥ ppu.display.LINES from c')]
        have hs' : (ppuWith p w).pace.state = p.pace.state := rfl
        rw [hs']
        cases hs : p.pace.state <;> simp only [hs] at h ⊢
        case LcdOn | FirstLine | FirstLineOamLock =>
          obtain ⟨b, hb, h⟩ := ceres_core.bisim.bind_eq_ok h
          simp only [Result.ok.injEq, Bool.and_eq_true] at h
          exact absurd (h.2 ▸ hb) hF
        all_goals exact h

theorem oamCopy_with {p : ppu.Ppu} {n : NetLine} (h : OamCopy p n) (w : Held) (hw : Alike p w) :
    OamCopy (ppuWith p w)
      { n with regs := { n.regs with
          scy := w.scy, bgp := w.bgp, obp0 := w.obp0, obp1 := w.obp1,
          lcdc := w.lcdc &&& ~~~ ppu.LCDC_ON_B } } := by
  obtain ⟨⟨hx, hy⟩, hta, hg, hwy⟩ := h
  refine ⟨⟨fun k hk => (oam_byte_with p w hw _).trans (hx k hk),
    fun k hk => (oam_byte_with p w hw _).trans (hy k hk)⟩,
    fun k hk => ⟨(oam_byte_with p w hw _).trans (hta k hk).1, (oam_byte_with p w hw _).trans (hta k hk).2⟩, ?_,
    wy_follows_with w hw hwy⟩
  simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    lift, bind_ok] at hg ⊢
  simp only [ppuWith]
  rw [← Result.ok_injective hg]

/-- The scan's PPU, at mode 3's start (`h` 163) with the loop it holds. -/
theorem scanPpu_with {c : CerFull} (h : ScanPpu c) (w : Held) (hw : Alike c.ppu w)
    (hm : m3State c.ppu.pace.state = true → Alike3 c.ppu w) : ScanPpu (cerWith c w) := by
  simp only [ScanPpu, cerWith, hblank_at_with c.ppu w hw, lineClock_with c.ppu w hw,
    modelStart_with c.ppu w hw, scan_at_with c.ppu w hw, tail_from_with c.ppu w hw] at h ⊢
  rcases h with h | h | h | h | ⟨h1, h2, h3, h4⟩
  · exact Or.inl h
  · exact Or.inr (Or.inl h)
  · exact Or.inr (Or.inr (Or.inl h))
  · exact Or.inr (Or.inr (Or.inr (Or.inl h)))
  · have h3w := hm (mode3_start_state h2)
    exact Or.inr (Or.inr (Or.inr (Or.inr ⟨h1, (mode3_start_at_with c.ppu w hw _).trans h2,
      (loop_of_with c.ppu w h3w).trans h3, h4⟩)))

theorem m3f_with {n : NetLine} {c : CerFull} (h : M3F n c) (w : Held) (hw : Alike3 c.ppu w) :
    M3F { n with regs := { n.regs with
      scy := w.scy, bgp := w.bgp, obp0 := w.obp0, obp1 := w.obp1,
      lcdc := w.lcdc &&& ~~~ ppu.LCDC_ON_B } } (cerWith c w) := by
  simp only [M3F, ceres_core.glue.CerInv, ceres_core.glue.CerStartInv, toLine, cerWith,
    line_of_with c.ppu w hw.out, first_dot_with c.ppu w hw.out, loop_of_with c.ppu w hw,
    dot_done_with c.ppu w hw.out, registers_with c.ppu w hw.out] at h ⊢
  obtain ⟨m1, m2, m3, m4, m5, m6, m7, m8, m9⟩ := h
  exact ⟨m1, m2, m3, m4, m5, m6, fun hs =>
    have ⟨r, hr, hf⟩ := (m7 hs).2.1
    ⟨(m7 hs).1, ⟨{ r with lcdc := w.lcdc }, by
      simp only [hr, Bind.bind, Aeneas.Std.bind_ok], hf⟩, (m7 hs).2.2⟩,
    oamCopy_with m8 w hw.out, m9⟩

/-- Nothing between two dots that ceres's loop has reads the objects' bit but
the loop itself: with it turned the PPU holds the loop, the bit turned. -/
theorem m3f_turned {n : NetLine} {c : CerFull} (h : M3F n c)
    (hs : ¬ AtStart (ceres_core.mode3.slept c.loop).state)
    (w : Held) (hw : Alike c.ppu w) (hb : w.lcdc &&& 2#u8 ≠ c.ppu.core.lcdc &&& 2#u8) :
    M3F { n with regs := { n.regs with
      scy := w.scy, bgp := w.bgp, obp0 := w.obp0, obp1 := w.obp1,
      lcdc := w.lcdc &&& ~~~ ppu.LCDC_ON_B } }
      { cerWith c w with loop := withObjects c.loop (!c.loop.objects_enabled) } := by
  obtain ⟨m1, m2, m3, m4, m5, m6, m7, m8, m9⟩ := h
  refine ⟨m1, m2, (line_of_with c.ppu w hw).trans m3, m4, m5, fun h => absurd h hs, fun _ => ?_,
    oamCopy_with m8 w hw, m9⟩
  obtain ⟨hd, ⟨r, hr, hf⟩, hbud, hre⟩ := m7 hs
  simp only [toLine] at hd hr hf hbud hre
  obtain ⟨l, hl⟩ := ceres_core.glue.dot_done_loop hd
  have hm := in_frame_model (ceres_core.glue.dot_done_parts hd).1
  obtain ⟨b, hlo, hbit⟩ := loop_of_objects c.ppu w hw
  rw [hl] at hf
  have hbits := (loop_of_bits hm hl).1
  have hfb := (finish_bits hf).1
  have eb : b = !c.loop.objects_enabled := by
    rw [hbit hm, ← hfb, hbits]
    revert hb
    have two : ∀ x : U8, x &&& 2#u8 = 0#u8 ∨ x &&& 2#u8 = 2#u8 := fun x => by
      have : ∀ y : BitVec 8, y &&& 2#8 = 0#8 ∨ y &&& 2#8 = 2#8 := by decide
      rcases this x.bv with h | h
      · exact Or.inl (U8.bv_eq_imp_eq _ _ (by simpa [UScalar.bv_and] using h))
      · exact Or.inr (U8.bv_eq_imp_eq _ _ (by simpa [UScalar.bv_and] using h))
    rcases two w.lcdc with h1 | h1 <;> rcases two c.ppu.core.lcdc with h2 | h2 <;>
      simp [h1, h2]
  refine ⟨(dot_done_with c.ppu w hw).trans hd, ⟨{ r with lcdc := w.lcdc }, ?_, ?_⟩, hbud, hre⟩
  · simp only [toLine, cerWith, registers_with c.ppu w hw, hr, Bind.bind, Aeneas.Std.bind_ok]
  · simp only [toLine, cerWith]
    rw [hlo, hl, bind_ok, eb]
    exact finish_objects _ hf

/-- The registers set on both sides keep the line's relation, the objects' bit
as held where ceres's PPU is in mode 3. -/
theorem rm_with {l : NetLcdLine} {c : CerFull} (h : RM l c) (w : Held) (hw : Alike c.ppu w)
    (hm : m3State c.ppu.pace.state = true → Alike3 c.ppu w) :
    RM (netWith l w.scy w.bgp w.obp0 w.obp1 (w.lcdc &&& ~~~ ppu.LCDC_ON_B)) (cerWith c w) := by
  obtain ⟨hl, ha⟩ := h
  refine ⟨?_, ha⟩
  rcases hl with ⟨k, hk⟩ | ⟨hon, ⟨hg, hrd⟩⟩
  · refine Or.inl ⟨k, ?_⟩
    cases k
    case start =>
      obtain ⟨h0, h1, h2, h3⟩ := hk
      exact ⟨h0, h1, h2, m3f_with h3 w (hm h3.2.1)⟩
    case mode3 =>
      obtain ⟨h0, h1, h2, h3⟩ := hk
      exact ⟨h0, h1, h2, m3f_with h3 w (hm h3.2.1)⟩
    case scan =>
      obtain ⟨h0, h1, h2, h3, h4, h5, h6, ⟨h7, h8⟩, h9⟩ := hk
      refine ⟨h0, h1, h2, h3, h4, (line_of_with c.ppu w hw).trans h5, h6,
        ⟨scanPpu_with h7 w hw hm, fun hh => ?_⟩, oamCopy_with h9 w hw⟩
      obtain ⟨gx, hg, hr⟩ := h8 hh
      exact ⟨gx, (ghost_at_with c.ppu w hw _ _).trans hg,
        fun i h1 h2 => (oam_byte_with c.ppu w hw _).trans (hr i h1 h2)⟩
    all_goals
      simp only [RLcd, RL, FirstC, HBlankG, VBlankG, netWith, cerWith, line_of_with c.ppu w hw,
        off_at_with c.ppu w hw, first_at_with c.ppu w hw, first_dot_of_with c.ppu w hw,
        hblank_at_with c.ppu w hw, vblank_at_with c.ppu w hw, lineClock_with c.ppu w hw] at hk ⊢
    case off =>
      obtain ⟨h1, h2, h3, h4, h5⟩ := hk
      exact ⟨h1, h2, h3, h4, oamCopy_with h5 w hw⟩
    case first =>
      obtain ⟨h1, h2, h3, h4, h5, h6, h7⟩ := hk
      exact ⟨h1, h2, h3, h4, h5, h6, oamCopy_with h7 w hw⟩
    case hblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, g4, g5, g6, g7⟩ := hk
      exact ⟨h0, h1, h2, g1, g2, g3, g4, g5, oamCopy_with g6 w hw, g7⟩
    case vblank =>
      obtain ⟨h0, h1, h2, g1, g2, g3, g4, g5, g6⟩ := hk
      exact ⟨h0, h1, h2, g1, g2, g3, g4, oamCopy_with g5 w hw, g6⟩
  · refine Or.inr ⟨hon, ?_, hrd⟩
    obtain ⟨g0, g1, g2, g3, g4, g5, g6, g7⟩ := hg
    refine ⟨?_, scanPpu_with g1 w hw hm, g2, g3, g4, g5, (line_of_with c.ppu w hw).trans g6,
      oamCopy_with g7 w hw⟩
    obtain ⟨gx, gc, hr, h1, h2⟩ := g0
    exact ⟨gx, gc, hr, h1, fun hh => (ghost_at_with c.ppu w hw _ _).trans (h2 hh)⟩

/-- Both sides hold the same registers. -/
theorem rm_regs {l : NetLcdLine} {c : CerFull} (h : RM l c) :
    ppu.display.glue.cpu_registers_of c.ppu = ok l.blocks.regs := line_regs h.1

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

/-- Ceres's loop between two of mode 3's dots, and the netlist's line related
to it with no object at hand (`clear_of_objects`), for some ghost. -/
def Clear (n : NetLcdLine) (c : CerFull) : Prop :=
  RLcd .mode3 n c ∧ ∃ g,
    ppu.display.background.relation.related c.loop n.blocks.pipe g = ok true ∧
    ceres_core.mode3.LagAt c.lag g ∧
    ppu.display.background.relation.objects.clear_of_objects c.loop n.blocks.pipe g = ok true

/-- The loop beside ceres's PPU as LCDC is written: in mode 3 its objects' bit
turns with LCDC's. -/
def loopAfter (c : CerFull) (v : U8) : ppu.display.background.relation.Mode3Loop :=
  if m3State c.ppu.pace.state = true ∧ v &&& 2#u8 ≠ c.ppu.core.lcdc &&& 2#u8 then
    withObjects c.loop (!c.loop.objects_enabled)
  else c.loop

/-- The write with the LCD on: LCDC's bits that choose pixels and tiles only
(0, 3, 4 and 6) and the objects' (1), a write whose others but bit 7 are as
held is taken; one that changes them is a known difference (`KReg`), and
nothing is taken of it, nor of WY. WX is `netWx`'s (`DmgRegsRest.lean`). In
mode 3 the objects' bit is the loop's (`loopAfter`), and the line's M-cycle names its change with an object
at hand a known difference (`KObj`, `DmgOamRead.lean`). With the LCD off, `netRegW`
(`DmgRegsRest.lean`) takes the rest. -/
def netRegOn (l : NetLcdLine) : Option (U16 × U8) → NetLcdLine
  | none => l
  | some (a, v) =>
    let g := l.blocks.regs
    if a = 65344#u16 then
      if v &&& 36#u8 = g.lcdc &&& 36#u8 then netWith l g.scy g.bgp g.obp0 g.obp1 (v &&& 127#u8)
      else l
    else
      netWith l (if a = 65346#u16 then v else g.scy) (if a = 65351#u16 then v else g.bgp)
        (if a = 65352#u16 then v else g.obp0) (if a = 65353#u16 then v else g.obp1) g.lcdc

/-- Ceres's write of one of them with the LCD on, its own
(`PpuCore::write_scy`, .., `Ppu::write_lcdc` with LCDC's bit 7 as held, which
the line's M-cycle takes). -/
noncomputable def cerRegOn (c : CerFull) : Option (U16 × U8) → Result CerFull
  | none => ok c
  | some (a, v) =>
    if a = 65344#u16 then
      if v &&& 36#u8 = c.ppu.core.lcdc &&& 36#u8 then do
        let (p, _) ← ppu.Ppu.write_lcdc c.ppu
          ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) ceres_core.glue.noInts
        ok { c with ppu := p, loop := loopAfter c v }
      else ok c
    else do
      let core ←
        if a = 65346#u16 then ppu.PpuCore.write_scy c.ppu.core v
        else if a = 65351#u16 then ppu.PpuCore.write_bgp c.ppu.core v
        else if a = 65352#u16 then ppu.PpuCore.write_obp0 c.ppu.core v
        else if a = 65353#u16 then ppu.PpuCore.write_obp1 c.ppu.core v
        else ok c.ppu.core
      ok { c with ppu := { c.ppu with core := core } }

/-! ### The bits of LCDC's byte -/

theorem bits_held (x : BitVec 8) : (x &&& ~~~128#8) &&& 36#8 = x &&& 36#8 := by
  rw [BitVec.and_assoc, show ~~~128#8 &&& 36#8 = 36#8 by decide]

theorem bits_read {v x : BitVec 8} (h : v &&& 36#8 = x &&& 36#8) :
    ((v &&& 127#8) ||| (x &&& 128#8)) &&& 164#8 = x &&& 164#8 := by
  rw [BitVec.and_or_distrib_right, BitVec.and_assoc, BitVec.and_assoc,
    show 127#8 &&& 164#8 = 36#8 by decide, show 128#8 &&& 164#8 = 128#8 by decide, h,
    ← BitVec.and_or_distrib_left, show 36#8 ||| 128#8 = 164#8 by decide]

/-- With the objects' bit as held too, all mode 3's loop holds. -/
theorem bits_read3 {v x : BitVec 8} (h : v &&& 36#8 = x &&& 36#8) (h2 : v &&& 2#8 = x &&& 2#8) :
    ((v &&& 127#8) ||| (x &&& 128#8)) &&& 166#8 = x &&& 166#8 := by
  rw [show (166#8 : BitVec 8) = 164#8 ||| 2#8 by decide, BitVec.and_or_distrib_left, bits_read h,
    BitVec.and_or_distrib_right, BitVec.and_assoc, BitVec.and_assoc,
    show 127#8 &&& 2#8 = 2#8 by decide, show 128#8 &&& 2#8 = 0#8 by decide, h2, BitVec.and_zero,
    BitVec.or_zero, ← BitVec.and_or_distrib_left]

theorem bits_objects (v x : BitVec 8) : ((v &&& 127#8) ||| (x &&& 128#8)) &&& 2#8 = v &&& 2#8 := by
  rw [BitVec.and_or_distrib_right, BitVec.and_assoc, BitVec.and_assoc,
    show 127#8 &&& 2#8 = 2#8 by decide, show 128#8 &&& 2#8 = 0#8 by decide, BitVec.and_zero,
    BitVec.or_zero]

theorem bits_kept (v x : BitVec 8) :
    ((v &&& 127#8) ||| (x &&& 128#8)) &&& ~~~128#8 = v &&& 127#8 := by
  rw [BitVec.and_or_distrib_right, BitVec.and_assoc, BitVec.and_assoc,
    show 127#8 &&& ~~~128#8 = 127#8 by decide, show 128#8 &&& ~~~128#8 = 0#8 by decide,
    BitVec.and_zero, BitVec.or_zero]

/-- Outside `Mode3`, or with the objects' bit as held, LCDC's write aborts no
object's fetch. -/
theorem no_abort (q : ppu.Ppu) (val : U8)
    (h : q.pace.state = .Mode3 → val &&& 2#u8 = q.core.lcdc &&& 2#u8) :
    ppu.display.objects.Ppu.abort_object_fetch_on_obj_disable q val = ok q := by
  obtain ⟨hw, ehw⟩ : ∃ b, ppu.display.PpuCore.is_cgb_hardware q.core = ok b := by
    unfold ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    cases q.core.model <;> exact ⟨_, rfl⟩
  unfold ppu.display.objects.Ppu.abort_object_fetch_on_obj_disable
  simp only [ehw, lift, Bind.bind, Aeneas.Std.bind_ok, ppu.LCDC_OBJ_EN_B]
  cases hw <;> simp only [Bool.false_eq_true, if_false, if_true]
  · by_cases h1 : q.core.lcdc &&& 2#u8 = 0#u8
    · simp [h1]
    by_cases h2 : val &&& 2#u8 = 0#u8
    · have h3 : q.pace.state ≠ .Mode3 := fun h3 => h1 ((h h3).symm.trans h2)
      cases hf : q.mode3.run.fetching_object
      · simp
      · have h1' : (q.core.lcdc &&& 2#u8 != 0#u8) = true := by simpa using h1
        simp only [h1', h2, if_true]
        obtain ⟨⟨st, wait, cfl, ix, sz⟩, m3, core⟩ := q
        dsimp only at h3 ⊢
        cases st <;> first
          | exact absurd rfl h3
          | (rw [Aeneas.Std.bind_ok]; rfl)
    · simp [h2]

/-- Nor does it have the loop count twice. -/
theorem no_note (q : ppu.Ppu) (val : U8)
    (h : q.pace.state = .Mode3 → val &&& 2#u8 = q.core.lcdc &&& 2#u8) :
    ppu.display.objects.Ppu.note_objects_turned_on q val = ok q := by
  obtain ⟨hw, ehw⟩ : ∃ b, ppu.display.PpuCore.is_cgb_hardware q.core = ok b := by
    unfold ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    cases q.core.model <;> exact ⟨_, rfl⟩
  unfold ppu.display.objects.Ppu.note_objects_turned_on
  simp only [ehw, lift, Bind.bind, Aeneas.Std.bind_ok, ppu.LCDC_OBJ_EN_B]
  cases hw <;> simp only [Bool.false_eq_true, if_false, if_true]
  · by_cases h1 : q.core.lcdc &&& 2#u8 = 0#u8
    · by_cases h2 : val &&& 2#u8 = 0#u8
      · simp [h2]
      · have h3 : q.pace.state ≠ .Mode3 := fun h3 => h2 ((h h3).trans h1)
        have h2' : (val &&& 2#u8 != 0#u8) = true := by simpa using h2
        simp only [h1, h2', if_true]
        obtain ⟨⟨st, wait, cfl, ix, sz⟩, m3, core⟩ := q
        dsimp only at h3 ⊢
        cases st <;> first
          | exact absurd rfl h3
          | (rw [Aeneas.Std.bind_ok]; rfl)
    · simp [h1]

/-- A write of LCDC that leaves the bits the line reads, the objects' too in
the state machine's `Mode3` (where its change aborts an object's fetch, or
has the loop count twice), changes only what `Held` holds, and asks for no
interrupt. -/
theorem write_lcdc_alike (p : ppu.Ppu) (val : U8) (ints : interrupts.Interrupts)
    (h : val &&& 164#u8 = p.core.lcdc &&& 164#u8)
    (hm : p.pace.state = .Mode3 → val &&& 2#u8 = p.core.lcdc &&& 2#u8 ∨ Unread p) :
    ∃ w : Held, w.lcdc = val ∧ w.scy = p.core.scy ∧ w.bgp = p.core.bgp ∧
      w.obp0 = p.core.obp0 ∧ w.obp1 = p.core.obp1 ∧
      ppu.Ppu.write_lcdc p val ints = ok (ppuWith p w, ints) := by
  have bit : ∀ m : U8, 164#u8 &&& m = m → val &&& m = p.core.lcdc &&& m := fun m hm =>
    AlikeOn.mask (k := 164#u8) (p := p) (w := ⟨p.core.scy, p.core.bgp, p.core.obp0, p.core.obp1, val,
      p.core.d.cgb_c, p.core.d.obj_fetch, false⟩) h m hm
  obtain ⟨hw, ehw⟩ : ∃ b, ppu.display.PpuCore.is_cgb_hardware p.core = ok b := by
    unfold ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    cases p.core.model <;> exact ⟨_, rfl⟩
  have bon := bit 128#u8 (by decide)
  have bwin := bit 32#u8 (by decide)
  have abort : ∀ q : ppu.Ppu, q.core.lcdc = p.core.lcdc → q.pace.state = p.pace.state →
      q.mode3 = p.mode3 →
      ppu.display.objects.Ppu.abort_object_fetch_on_obj_disable q val = ok q := by
    intro q hq hs hq3
    by_cases hu : Unread p
    · exact abort_idle q val (hq3 ▸ hu.1)
    · exact no_abort q val fun h3 => by rw [hq]; exact (hm (hs ▸ h3)).resolve_right hu
  have note : ∀ q : ppu.Ppu, q.core.lcdc = p.core.lcdc → q.pace.state = p.pace.state →
      q.mode3 = p.mode3 → ppu.display.objects.Ppu.note_objects_turned_on q val = ok q := by
    intro q hq hs hq3
    by_cases hu : Unread p
    · exact note_unread q val (by unfold Unread; rw [hq3]; exact hu)
    · exact no_note q val fun h3 => by rw [hq]; exact (hm (hs ▸ h3)).resolve_right hu
  refine ⟨⟨p.core.scy, p.core.bgp, p.core.obp0, p.core.obp1, val,
    if p.core.d.cgb_c.lcdc_tracked then p.core.d.cgb_c else
      { p.core.d.cgb_c with lcdc := ⟨val, Array.make 4#usize [none, none, none, none]⟩ },
    { p.core.d.obj_fetch with size_16 := (val &&& 4#u8 != 0#u8) }, true⟩,
    rfl, rfl, rfl, rfl, rfl, ?_⟩
  have a1 := abort p rfl rfl rfl
  unfold ppu.Ppu.write_lcdc
  have em : Model.is_cgb_hardware p.core.model = ok hw := by
    simpa [ppu.display.PpuCore.is_cgb_hardware] using ehw
  cases ht : p.core.d.cgb_c.lcdc_tracked <;>
    by_cases hon : p.core.lcdc.val &&& 128 = 0 <;>
    by_cases hw2 : p.core.lcdc.val &&& 32 = 0 <;>
    cases hw <;>
    simp [lift, Aeneas.Std.bind_ok, ht, hon, hw2, bon, bwin, ehw, em, abort, note, ppu.LCDC_ON_B,
      ppu.LCDC_WIN_EN_B, ppu.LCDC_OBJ_SIZE_B, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut,
      ppu.display.cgb_c.PpuCore.cgb_c_lcdc_tracked, ppu.display.cgb_c.PpuCore.cgb_c_set_lcdc,
      ppu.display.cgb_c.LateReg.set, ppu.display.PpuCore.is_cgb_hardware,
      ppu.display.objects.PpuCore.set_obj_size_fetch, ppu.display.wy.PpuCore.schedule_wy_check, ppuWith]
/-- Both sides hold the same bytes. -/
theorem rm_regVal {l : NetLcdLine} {c : CerFull} (h : RM l c) (a : U16) :
    regVal l.blocks.regs a = cerRegVal c.ppu a := by
  have hg := rm_regs h
  simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    lift, bind_ok] at hg
  unfold regVal cerRegVal
  rw [← Result.ok_injective hg]

/-- A write of LCDC that changes the objects' bit. -/
def ObjW (p : ppu.PpuCore) (w : Option (U16 × U8)) : Prop :=
  ∃ v, w = some (65344#u16, v) ∧ v &&& 2#u8 ≠ p.lcdc &&& 2#u8

/-- A write of one of them on both sides keeps the line's relation, but the
objects' bit changed in mode 3 with an object at hand. -/
theorem rm_regOn (kT : ceres_core.mode3.KaniObjectsTurned) {l : NetLcdLine} {c : CerFull}
    (h : RM l c) (w : Option (U16 × U8))
    (hw : m3State c.ppu.pace.state = true → ObjW c.ppu.core w → Clear l c) :
    ∃ c', cerRegOn c w = ok c' ∧ RM (netRegOn l w) c' := by
  cases w with
  | none => exact ⟨c, rfl, h⟩
  | some w =>
    obtain ⟨a, v⟩ := w
    have hg := rm_regs h
    simp only [ppu.display.glue.cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      lift, bind_ok] at hg
    have hg := (Result.ok_injective hg).symm
    by_cases hl : a = 65344#u16
    · have e : l.blocks.regs.lcdc &&& 36#u8 = c.ppu.core.lcdc &&& 36#u8 := by
        rw [hg]
        apply U8.bv_eq_imp_eq
        simp only [ppu.LCDC_ON_B, UScalar.bv_and, UScalar.bv_not]
        exact bits_held _
      simp only [cerRegOn, netRegOn, if_pos hl, e]
      split_ifs with hv
      · have hb : ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) &&& 164#u8
            = c.ppu.core.lcdc &&& 164#u8 := by
          apply U8.bv_eq_imp_eq
          have := congrArg UScalar.bv hv
          simp only [UScalar.bv_and, UScalar.bv_or] at this ⊢
          exact bits_read this
        have h127 : ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) &&& ~~~ ppu.LCDC_ON_B
            = v &&& 127#u8 := by
          apply U8.bv_eq_imp_eq
          simp only [ppu.LCDC_ON_B, UScalar.bv_and, UScalar.bv_or, UScalar.bv_not]
          exact bits_kept _ _
        have h2v : ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) &&& 2#u8 = v &&& 2#u8 := by
          apply U8.bv_eq_imp_eq
          simp only [UScalar.bv_and, UScalar.bv_or]
          exact bits_objects _ _
        by_cases hT : m3State c.ppu.pace.state = true ∧ v &&& 2#u8 ≠ c.ppu.core.lcdc &&& 2#u8
        · -- The bit turned in mode 3, no object at hand.
          obtain ⟨h3, hne⟩ := hT
          obtain ⟨⟨hon, -, hidle, hf⟩, g, hr, hlg, hcl⟩ := hw h3 ⟨v, by rw [hl], hne⟩
          have hrel : ceres_core.mode3.Related c.lag l.blocks.pipe c.loop := ⟨g, hr, hlg⟩
          obtain ⟨w', hw', h1, h2, h3', h4, hwr⟩ := write_lcdc_alike c.ppu
            ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) ceres_core.glue.noInts hb
            (fun hs => Or.inr (clear_unread (m3_inv hrel hf) hcl hs))
          have hal : Alike c.ppu w' := by unfold Alike AlikeOn; rw [hw']; exact hb
          refine ⟨{ cerWith c w' with loop := withObjects c.loop (!c.loop.objects_enabled) }, ?_,
            Or.inl ⟨.mode3, hon, ⟨g, related_turned kT hr hcl, hlg⟩, hidle, ?_⟩, h.2⟩
          · simp only [hwr, bind_ok, loopAfter, if_pos (And.intro h3 hne)]; rfl
          · have := m3f_turned hf (related_not_start hrel) w' hal (by rw [hw', h2v]; exact hne)
            have hv' : w'.lcdc &&& ~~~ ppu.LCDC_ON_B = v &&& 127#u8 := by rw [hw']; exact h127
            rw [h1, h2, h3', h4, hv', show c.ppu.core.scy = l.blocks.regs.scy by rw [hg],
              show c.ppu.core.bgp = l.blocks.regs.bgp by rw [hg],
              show c.ppu.core.obp0 = l.blocks.regs.obp0 by rw [hg],
              show c.ppu.core.obp1 = l.blocks.regs.obp1 by rw [hg]] at this
            exact this
        have hb3 : m3State c.ppu.pace.state = true →
            ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) &&& 166#u8
              = c.ppu.core.lcdc &&& 166#u8 := fun h3 => by
          have h2 : v &&& 2#u8 = c.ppu.core.lcdc &&& 2#u8 :=
            Classical.byContradiction fun hne => hT ⟨h3, hne⟩
          apply U8.bv_eq_imp_eq
          have h1 := congrArg UScalar.bv hv
          have h2 := congrArg UScalar.bv h2
          simp only [UScalar.bv_and, UScalar.bv_or] at h1 h2 ⊢
          exact bits_read3 h1 h2
        obtain ⟨w', hw, h1, h2, h3, h4, hwr⟩ := write_lcdc_alike c.ppu
          ((v &&& 127#u8) ||| (c.ppu.core.lcdc &&& 128#u8)) ceres_core.glue.noInts hb
          (fun hs => Or.inl (AlikeOn.mask (k := 166#u8) (p := c.ppu)
            (w := ⟨c.ppu.core.scy, c.ppu.core.bgp, c.ppu.core.obp0, c.ppu.core.obp1, _,
              c.ppu.core.d.cgb_c, c.ppu.core.d.obj_fetch, false⟩)
            (hb3 (by rw [hs]; rfl)) 2#u8 (by decide)))
        refine ⟨cerWith c w', by simp only [hwr, bind_ok, loopAfter, if_neg hT]; rfl, ?_⟩
        have := rm_with h w' (by unfold Alike AlikeOn; rw [hw]; exact hb)
          (fun h3 => by unfold Alike3 AlikeOn; rw [hw]; exact hb3 h3)
        have hv' : w'.lcdc &&& ~~~ ppu.LCDC_ON_B = v &&& 127#u8 := by
          rw [hw]; exact h127
        rw [h1, h2, h3, h4, hv'] at this
        rw [hg]
        simpa only [hg] using this
      · exact ⟨c, rfl, h⟩
    · refine ⟨cerWith c ⟨if a = 65346#u16 then v else l.blocks.regs.scy,
        if a = 65351#u16 then v else l.blocks.regs.bgp,
        if a = 65352#u16 then v else l.blocks.regs.obp0,
        if a = 65353#u16 then v else l.blocks.regs.obp1,
        c.ppu.core.lcdc, c.ppu.core.d.cgb_c, c.ppu.core.d.obj_fetch,
        c.ppu.core.d.wy_match.scheduled⟩, ?_, ?_⟩
      · simp only [cerRegOn, cerWith, ppuWith, if_neg hl, hg]
        split_ifs <;>
          first
            | rfl
            | (subst_vars; contradiction)
            | simp [ppu.PpuCore.write_scy, ppu.PpuCore.write_bgp, ppu.PpuCore.write_obp0,
                ppu.PpuCore.write_obp1]
      · have := rm_with h ⟨if a = 65346#u16 then v else l.blocks.regs.scy,
          if a = 65351#u16 then v else l.blocks.regs.bgp,
          if a = 65352#u16 then v else l.blocks.regs.obp0,
          if a = 65353#u16 then v else l.blocks.regs.obp1,
          c.ppu.core.lcdc, c.ppu.core.d.cgb_c, c.ppu.core.d.obj_fetch,
          c.ppu.core.d.wy_match.scheduled⟩ rfl (fun _ => rfl)
        simp only [netRegOn, if_neg hl]
        have el : c.ppu.core.lcdc &&& ~~~ ppu.LCDC_ON_B = l.blocks.regs.lcdc := by rw [hg]
        rwa [el] at this

end ceres_core.sketch.dmg.line
