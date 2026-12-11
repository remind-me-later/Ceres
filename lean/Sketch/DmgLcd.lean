import Sketch.DmgLineInst
import Ceres.Bisim.LcdGlue
import Ceres.Bisim.FirstLine
open Aeneas Aeneas.Std Result

/-!
# The LCD turned off, in the line

`DmgLineInst.lean` proves the line's phases with the LCD on; this file
adds the LCD's switch. The line's dot takes it as a bit of its input
(`LcdIn`, `CerLcdIn`), the same on both sides (`mapping-lcd-switch-dot`:
where the CPU's LCDC write lands in an M-cycle is the M-cycle's dots'):

- the netlist's line (`NetLcdLine`) holds whether its LCD is on; its dot
  (`netLcdDotP`) is the line's with the bit set, and with it clear the dot
  under the reset (`offDot`: the scan reset and render's edges taking the
  reset and the line's start, as NetChip steps them, LY 0, the rest held);
- ceres's dot (`cerLcdDot`) is the line's with the LCD on and the bit set;
  with the LCD on and the bit clear, the CPU's LCDC write clearing bit 7
  (`Ppu::write_lcdc`); with the LCD off, nothing runs (`tick_t_cycle`
  returns before the display) but, the bit set, the write turning it on
  and the PPU's dot.

The LCD off's relation (`RLcd .off`): the netlist's scan reset and its
pipeline as the reset holds it (`OffN`), LY 0; ceres's PPU at `LcdOn`
(`off_at`); OAM's X and Y as in the scan. The line's dot keeps it while the bit
stays clear, and reaches it from the scan, HBlank and VBlank
(`lcd_phases`). The known differences (`KLcdP`): the line's, the LCD
turned off in mode 3 (`lcd-off-in-mode3`: the netlist's mode 3 latch set,
the dot of its stop, or ceres in mode 3's states), and the LCD turned on,
whose first line (`first`) has no relation yet.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.background.relation.rest (reset_rest hblank_rest pipe_at
  first_pipe_at)
open ceres_core.ppu.display.objects.relation (off_dot first_side_at)
open ceres_core.ppu.display.glue.lcd (off_at first_at first_from first_dot_of lcd_on_from
  lcd_off_from)
open ceres_core.ppu.display.glue.scan (line_of)
open ceres_core.mode3 (Stops)
open ceres_core.ppu.display.objects.relation (Line)

/-- The netlist's line with its LCD's switch: the line, and whether the LCD
is on (LCDC's bit 7, which holds the line's blocks in reset). -/
structure NetLcdLine where
  blocks : NetLine
  on : Bool

/-- The line's dot inputs with the LCD's switch: whether the LCD is on in
the dot, and the line's input. -/
abbrev LcdIn := Bool × LineIn
abbrev CerLcdIn := Bool × U8

/-- The netlist's line under the LCD's reset: the scan's side and the
pipeline as the reset leaves them, LY 0, the line held at its half dot `1`
(where line 0 starts as the reset falls), OAM's latches held. -/
def offLine (n : NetLine) (s : ppu.display.objects.relation.NetSide)
    (p : ceres_netlist.render_edge.NetPipeline) : NetLine :=
  { n with side := s, pipe := p, h := 1#i32, line := { n.line with ly := 0#u8 } }

/-- The netlist's line's dot under the LCD's reset: the scan reset, its
slots' record emptied, and the pipeline's edges on the reset's inputs
(`off_dot`), then the line held (`offLine`). -/
def offDot (n : NetLine) (i : LineIn) : Result NetLine := do
  let (s, p) ← off_dot n.side n.pipe n.h i.2.1.1 i.2.1.2
  ok (offLine n s p)

/-- The netlist's dot with the LCD's switch: the line's with the LCD on and
the bit set; else the reset's, its LCD on after it as the bit has it. The
reset falls a dot after the bit sets: after ceres's LCDC write lands
(`mapping-lcd-switch-dot`). -/
def netLcdDotP (n : NetLcdLine) (i : LcdIn) : Result (Bool × NetLcdLine) :=
  if i.1 && n.on then do
    let (o, l) ← lineDot n.blocks i.2
    ok (o, ⟨l, true⟩)
  else do
    let l ← offDot n.blocks i.2
    ok (false, ⟨l, i.1⟩)

/-- Line 0's first half dot, where the netlist's line starts as the reset
falls. -/
def firstH : I32 := 1#i32

/-- The restarts of the lead-in line 0's mode 3 starts with: its two dots
more as its loop starts, counted as one (eight dots of the budget). -/
def firstRestarts : U8 := 1#u8

/-- Ceres's dot with the LCD's switch: with the LCD on and the bit set, line
0's before mode 3's loop (the PPU's dot, the loop the PPU holds beside it,
line 0's two dots more as mode 3's loop starts counted as a restart of the
lead-in), else the line's; the CPU's LCDC
write where the bit changes it (clearing bit 7; or setting it, then the
PPU's dot on the write's interrupts, line 0's first, the line's half dot
`1`); with the LCD off and the bit clear, nothing (the display does not
run). -/
noncomputable def cerLcdDot (c : CerFull) (i : CerLcdIn) : Result (Bool × CerFull) :=
  haveI := Classical.propDecidable
  if lcdOn c.ppu then
    if i.1 then
      if first_from c.ppu = ok true then do
        let (p, _) ← ppuDot c.ppu noInts
        ok (false, ⟨p, loopOr p c.loop, firstRestarts, c.model, nextHOr c.mh⟩)
      else cerFullDot c i.2
    else do
      let (p, _) ← ppu.Ppu.write_lcdc c.ppu (c.ppu.core.lcdc &&& ~~~ ppu.LCDC_ON_B) noInts
      ok (false, { c with ppu := p })
  else if i.1 then do
    let (p, i1) ← ppu.Ppu.write_lcdc c.ppu (c.ppu.core.lcdc ||| ppu.LCDC_ON_B) noInts
    let (p', _) ← ppuDot p i1
    ok (false, { c with ppu := p', mh := firstH })
  else ok (false, c)

/-- The netlist's line under the LCD's reset: the scan's side as line 0's
starts, the pipeline as the reset holds it, LY 0, the line at its half dot
`1`. -/
def OffN (n : NetLine) : Prop :=
  first_side_at n.side 0#i32 = ok true ∧ reset_rest n.pipe = ok true ∧ n.line.ly = 0#u8 ∧
    n.h = 1#i32

/-- The netlist's line 0 after the LCD is turned on, at its half dot `h`
(`1` to `167`, odd), up to mode 3's loop: the scan's side and the pipeline
in line 0's shapes after the edge before (`first_side_at`,
`first_pipe_at`), LY 0. -/
def FirstN (n : NetLine) : Prop :=
  1 ≤ n.h.val ∧ n.h.val ≤ 167 ∧ n.h.val % 2 = 1 ∧
    (∃ hp : I32, hp.val = n.h.val - 1 ∧ first_side_at n.side hp = ok true ∧
      first_pipe_at n.pipe hp = ok true) ∧
    n.line.ly = 0#u8

/-- Ceres's line 0 beside it: the line's half dot the netlist's; the PPU at
line 0's dot (`first_at`) whose index puts it there (dot `d` at
`2 d - 1`, the netlist's reset a dot behind the write), short of mode 3's
loop (dot 84); the line drawn the
netlist's; OAM's X and Y as in the scan. -/
def FirstC (n : NetLine) (c : CerFull) : Prop :=
  c.mh = n.h ∧ first_at c.ppu = ok true ∧
    (∃ d : I32, first_dot_of c.ppu = ok d ∧ n.h.val = 2 * d.val - 1 ∧ d.val ≤ 83) ∧
    line_of c.ppu = ok n.line ∧ OamCopy c.ppu n

/-- The line's relation with the LCD's switch: the line's, with the LCD on;
the LCD off's (`OffN`, `off_at`, the line drawn the netlist's, OAM's X and Y as
in the scan); line 0's after it is turned on, up to mode 3's loop (`FirstN`,
`FirstC`). -/
def RLcd : Phase → NetLcdLine → CerFull → Prop
  | .off, n, c => n.on = false ∧ OffN n.blocks ∧ off_at c.ppu = ok true ∧
      line_of c.ppu = ok n.blocks.line ∧ OamCopy c.ppu n.blocks
  | .first, n, c => n.on = true ∧ FirstN n.blocks ∧ FirstC n.blocks c
  | .scan, n, c => n.on = true ∧ RL .scan n.blocks c
  | .start, n, c => n.on = true ∧ RL .start n.blocks c
  | .mode3, n, c => n.on = true ∧ RL .mode3 n.blocks c
  | .hblank, n, c => n.on = true ∧ RL .hblank n.blocks c
  | .vblank, n, c => n.on = true ∧ RL .vblank n.blocks c

/-- Related inputs: the same LCD bit, the line's related inputs. -/
def RDILcd (i : LcdIn) (j : CerLcdIn) : Prop := i.1 = j.1 ∧ RDI i.2 j.2

/-- The line's known differences with the LCD's switch: the line's, with
the LCD on; the LCD turned off in mode 3 (`lcd-off-in-mode3`: the
netlist's mode 3 latch set, the dot of its stop, ceres in mode 3's
states). -/
def KLcdP (n : NetLcdLine) (c : CerFull) (i : LcdIn) (j : CerLcdIn) : Prop :=
  (i.1 = true ∧ n.on = true ∧ KDot n.blocks c i.2 j.2) ∨
  (i.1 = false ∧ n.on = true ∧
    (n.blocks.pipe.mode3 = true ∨ Stops n.blocks.pipe ∨ cerMode3.M3 c))

/-- Line 0's mode 3 start after the LCD is turned on
(`mapping-first-line-start`, measured): the netlist's line at `167`, its
pipeline as `before_start` has it after the edge `166` and its scan's side
line 0's there (no sprites), beside ceres's PPU at line 0's dot 84 (its last
lock, `first_at`) holding the loop `l`, the line drawn the netlist's and
OAM's X and Y as in the scan: the two start mode 3 as `start_before` has it, as on
a visible line (`StartMap`). -/
def FirstStartMap : Prop :=
  ∀ (n : NetLine) (q : ppu.Ppu) (l : ppu.display.background.relation.Mode3Loop),
    first_side_at n.side 166#i32 = ok true →
    (∃ q', ppu.display.background.relation.pipeline.before_start n.pipe = ok q' ∧
      ceres_netlist.render_edge.NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq n.pipe q' =
        ok true) →
    first_at q = ok true → first_dot_of q = ok 84#i32 → ppu.display.glue.loop_of q = ok l →
    line_of q = ok n.line → OamXY q n.oamX n.oamY → ceres_core.mode3.Starting n.pipe l

/-! ### What the line's relation holds of ceres's PPU -/

open ceres_core.ppu.display.glue.scan (frame_ok)

/-- Out of mode 3, the line's relation holds ceres's PPU in the frame the
glue takes. -/
theorem rl_frame {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c)
    (hk : k = .scan ∨ k = .hblank ∨ k = .vblank) : frame_ok c.ppu = ok true := by
  rcases hk with rfl | rfl | rfl
  · obtain ⟨-, -, -, -, -, -, hp, -⟩ := hr
    rcases hp with ⟨-, h, -⟩ | ⟨-, h, -⟩ | ⟨-, -, h⟩ | ⟨-, -, h⟩ | ⟨-, h, -⟩
    · exact hblank_at_frame h
    · exact hblank_at_frame h
    · exact scan_at_frame h
    · exact tail_from_frame h
    · exact mode3_start_at_frame h
  · obtain ⟨-, -, -, h, -⟩ := hr
    exact hblank_at_frame h
  · obtain ⟨-, -, -, h, -⟩ := hr
    rcases h with h | ⟨-, -, h⟩
    · exact vblank_at_frame h
    · exact hblank_at_frame h

/-- In mode 3's phases, ceres is in mode 3's states. -/
theorem rl_m3 {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c)
    (hk : k = .start ∨ k = .mode3) : cerMode3.M3 c := by
  have hm : M3F n c := by
    rcases hk with rfl | rfl
    · exact hr.2.2
    · exact hr.2.2
  obtain ⟨hmh, hs, -, -, -, -, -, -, -, hlo, -⟩ := hm
  refine ⟨?_, hs⟩
  simp only [inScan, decide_eq_false_iff_not, not_and, not_le, hmh]
  omega

/-- In the line's phases, ceres's LCD is on. -/
theorem rl_lcd_on {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c) :
    lcdOn c.ppu = true := by
  cases k
  · exact (frame_lcd_off_from (rl_frame hr (Or.inl rfl))).2
  · obtain ⟨-, -, -, -, -, hst, -⟩ := hr.2.2
    exact in_frame_lcd (dot_done_parts (hst (start_before_at hr.1)).1).1
  · obtain ⟨-, -, -, -, -, hst, hinv, -⟩ := hr.2.2
    by_cases hat : AtStart c.loop.pace.state
    · exact in_frame_lcd (dot_done_parts (hst hat).1).1
    · exact in_frame_lcd (dot_done_parts (hinv hat).1).1
  · exact (frame_lcd_off_from (rl_frame hr (Or.inr (Or.inl rfl)))).2
  · exact (frame_lcd_off_from (rl_frame hr (Or.inr (Or.inr rfl)))).2
  · exact hr.elim
  · exact hr.elim

/-- Out of mode 3, the line's relation holds OAM's X and Y as in the scan. -/
theorem rl_xs {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c)
    (hk : k = .scan ∨ k = .hblank ∨ k = .vblank) : OamCopy c.ppu n := by
  rcases hk with rfl | rfl | rfl
  · exact hr.2.2.2.2.2.2.2
  · exact hr.2.2.2.2.2.2.2.1
  · exact hr.2.2.2.2.2.2.1

/-- Out of mode 3, where the netlist's mode 3 latch is clear and the pipeline
is not at its stop, the line's relation holds the pipeline in a shape the
reset's claim takes: the scan's (at its last edge), HBlank's or VBlank's. -/
theorem rl_pipe {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c)
    (hk : k = .scan ∨ k = .hblank ∨ k = .vblank) (hs : ¬ Stops n.pipe) :
    ∃ pat, hblank_rest n.pipe = ok true ∨ pipe_at n.pipe pat = ok true := by
  rcases hk with rfl | rfl | rfl
  · obtain ⟨-, -, ⟨hp, -, hpa⟩, -⟩ := hr
    exact ⟨hp, Or.inr hpa⟩
  · rcases hr.1 with h | h
    · exact ⟨0#i32, Or.inl h⟩
    · exact absurd h hs
  · rcases hr.1 with h | h
    · exact ⟨0#i32, Or.inl h⟩
    · exact absurd h hs

/-- The reset's shape is out of mode 3. -/
theorem reset_rest_mode3 {p : ceres_netlist.render_edge.NetPipeline}
    (h : reset_rest p = ok true) : p.mode3 = false := by
  unfold reset_rest at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hb' : b = true := by tauto
  subst hb'
  cases hmode : p.mode3
  · rfl
  · simp [ppu.display.background.relation.rest.out_of_mode3, hmode] at hb

/-- With the LCD off, ceres's LCD bit is clear. -/
theorem off_at_lcd {p : ppu.Ppu} (h : off_at p = ok true) : lcdOn p = false := by
  unfold off_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  have h0 : (p.core.lcdc &&& ppu.LCDC_ON_B) = 0#u8 := by tauto
  simp only [lcdOn, ppu.LCDC_ON_B] at h0 ⊢
  simp [h0]

/-- The line's relation, the LCD on, is the line's with it. -/
theorem rlcd_of {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c) :
    RLcd k ⟨n, true⟩ c := by
  cases k <;> first | exact ⟨rfl, hr⟩ | exact hr.elim

/-- A line of LY 0 is itself with LY 0. -/
theorem line_ly0 {L : Line} (h : L.ly = 0#u8) : { L with ly := 0#u8 } = L := by
  cases L
  simp_all

/-- Line 0's pipeline at the reset's edge (`0`) is the reset's. -/
theorem first_pipe_at_zero {p : ceres_netlist.render_edge.NetPipeline}
    (h : reset_rest p = ok true) : first_pipe_at p 0#i32 = ok true := by
  unfold first_pipe_at
  simp [h]

/-- The netlist's line's dot under the reset, from the shapes the reset's
claim takes, from an odd half dot: it goes through, to the LCD off's, LY 0,
OAM's X kept. -/
-- @assumes pipeline-resets
theorem off_dot_line (kOff : KaniOff) {n : NetLine} {i : LineIn} {pat : I32}
    (hodd : n.h.val % 2 = 1) (hm : n.pipe.mode3 = false)
    (hp : hblank_rest n.pipe = ok true ∨ pipe_at n.pipe pat = ok true ∨
      first_pipe_at n.pipe pat = ok true ∨ reset_rest n.pipe = ok true) :
    ∃ l, offDot n i = ok l ∧ OffN l ∧ l.oamX = n.oamX ∧ l.oamY = n.oamY ∧ l.oamT = n.oamT ∧
      (l.oamA = n.oamA ∧ l.regs = n.regs) ∧
      l.line = { n.line with ly := 0#u8 } := by
  obtain ⟨s, p, hd, hs, hrr⟩ := off_dot_rest kOff (net := n.side) (first := i.2.1.1)
    (second := i.2.1.2) (h := n.h) hodd hm hp
  exact ⟨offLine n s p, by simp [offDot, hd], ⟨hs, hrr, rfl, rfl⟩, rfl, rfl, rfl, ⟨rfl, rfl⟩, rfl⟩

/-- Out of mode 3, the line's relation holds the line ceres's PPU draws:
the netlist's objects' height. -/
theorem rl_line {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c)
    (hk : k = .scan ∨ k = .hblank ∨ k = .vblank) :
    ∃ L, line_of c.ppu = ok L ∧ L.tall = n.line.tall := by
  rcases hk with rfl | rfl | rfl
  · exact ⟨n.line, hr.2.2.2.2.1, rfl⟩
  · obtain ⟨-, -, -, -, -, -, ⟨L, hL, ht, -⟩, -, -⟩ := hr
    exact ⟨L, hL, ht⟩
  · obtain ⟨-, -, -, -, -, ⟨L, hL, ht, -⟩, -, -⟩ := hr
    exact ⟨L, hL, ht⟩

/-- Out of mode 3, the line's dots start at odd half dots. -/
theorem rl_odd {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c)
    (hk : k = .scan ∨ k = .hblank ∨ k = .vblank) : n.h.val % 2 = 1 := by
  rcases hk with rfl | rfl | rfl
  · exact scan_rel_odd hr.1.rel
  · exact hr.2.1.2.1
  · exact hr.2.1.2.1

/-- Mode 3's states as the line's relation has them (`m3State`) are the
exclusion's (`mode3_states`). -/
theorem mode3_states_of {st : ppu.display.state.State} (h : m3State st = true)
    (hv : st ≠ .FirstLineVramLock) : ppu.display.glue.lcd.mode3_states st = ok true := by
  cases st <;> simp_all [m3State, ppu.display.glue.lcd.mode3_states]

/-- Line 0's last lock at its last dot's sleep is its dot 84, mode 3's loop's
first: not one of its dots before it. -/
theorem vram_lock_not_first {p : ppu.Ppu} (hs : p.pace.state = .FirstLineVramLock)
    (hw : p.pace.wait = 1#i32) : first_from p ≠ ok true := by
  intro h
  have e84 : ppu.display.MODE2_LENGTH + 4#i32 = ok 84#i32 := by
    simp only [ppu.display.MODE2_LENGTH]
    exact ceres_core.mode3.i32_add_eq (by simp)
  have hd : first_dot_of p = ok 84#i32 := by
    unfold first_dot_of ppu.display.glue.lcd.first_run
    simp only [hs, hw, e84, bind_ok]
    simp [ceres_core.glue.i32_sub_eq (x := 1#i32) (y := 1#i32) (z := 0#i32) (by simp),
      ceres_core.glue.i32_sub_eq (x := 84#i32) (y := 0#i32) (z := 84#i32) (by simp)]
  unfold first_from at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  rw [hd, bind_ok, e84, bind_ok] at h
  simp at h

/-- In the line's phases, ceres's PPU is not at line 0's dots before mode
3's loop. -/
theorem rl_not_first (kX : KaniFirstExcl) {k : Phase} {n : NetLine} {c : CerFull}
    (hr : RL k n c) : first_from c.ppu ≠ ok true := by
  cases k
  · obtain ⟨-, -, -, -, -, -, hp, -⟩ := hr
    rcases hp with ⟨-, h, -⟩ | ⟨-, h, -⟩ | ⟨-, -, h⟩ | ⟨-, -, h⟩ | ⟨-, h, -⟩
    · exact first_excl kX (Or.inr (Or.inr (Or.inl h)))
    · exact first_excl kX (Or.inr (Or.inr (Or.inl h)))
    · exact first_excl kX (Or.inl (scan_glue_state (Or.inl h)))
    · exact first_excl kX (Or.inl (scan_glue_state (Or.inr (Or.inl h))))
    · exact first_excl kX (Or.inl (scan_glue_state (h := c.mh) (Or.inr (Or.inr h))))
  · obtain ⟨hdd, hL, hfd, hcase⟩ := hr.2.2.2.2.2.2.2.1 (start_before_at hr.1)
    have hw := first_dot_wait hfd
    rcases hcase with ⟨-, -, hs⟩ | ⟨-, -, hs⟩
    · exact first_excl kX (Or.inr (Or.inl (mode3_states_of hr.2.2.2.1 (by
        simp only [toLine] at hs; rw [hs]; exact fun e => by cases e))))
    · exact vram_lock_not_first hs hw
  · have hnot : ¬ AtStart c.loop.pace.state := by
      intro hat
      obtain ⟨g, hg⟩ := hr.1
      have hb := between_not_start (related_between hg)
      rcases hat with h | h <;> rw [h] at hb <;> simp at hb
    have hsl := (inv_sleep (m3_inv hr.1 hr.2.2)).1
    simp only [toLine] at hsl
    exact first_excl kX (Or.inr (Or.inl (mode3_states_of hr.2.2.2.1 (fun h =>
      hnot (Or.inr (hsl ▸ h))))))
  · obtain ⟨-, -, -, h, -⟩ := hr
    exact first_excl kX (Or.inr (Or.inr (Or.inl h)))
  · obtain ⟨-, -, -, h, -⟩ := hr
    rcases h with h | ⟨-, -, h⟩
    · exact first_excl kX (Or.inr (Or.inr (Or.inr h)))
    · exact first_excl kX (Or.inr (Or.inr (Or.inl h)))
  · exact hr.elim
  · exact hr.elim

/-- Line 0's dot's start short of mode 3's loop (dot 84) is where line 0's
dots start from. -/
theorem first_from_of {p : ppu.Ppu} {d : I32} (hf : first_at p = ok true)
    (hd : first_dot_of p = ok d) (hlt : d.val < 84) : first_from p = ok true := by
  have e : ppu.display.MODE2_LENGTH + 4#i32 = ok 84#i32 := by
    simp only [ppu.display.MODE2_LENGTH]
    exact ceres_core.mode3.i32_add_eq (by simp)
  simp only [first_from, hf, hd, e, bind_ok, Bool.true_and, Result.ok.injEq,
    decide_eq_true_eq]
  scalar_tac

/-- A dot of the netlist's line 0 short of mode 3's loop: from line 0's
shapes at its half dot `h` (to `165`), the line's dot is the two edges
`first_line_edge` takes, ends nothing, and leaves line 0's shapes at
`h + 2`, the line and OAM's X and Y as they were; at `167` (the edge `166` run),
the pipeline as `before_start` has it. -/
-- @assumes pipeline-first-line
theorem first_dot_line (kE : ceres_core.rest.KaniFirstEdge) {n : NetLine} {i : LineIn}
    (hf : FirstN n) (h165 : n.h.val ≤ 165) :
    ∃ n', lineDot n i = ok (false, n') ∧ FirstN n' ∧ n'.h.val = n.h.val + 2 ∧
      n'.line = n.line ∧ n'.oamX = n.oamX ∧ n'.oamY = n.oamY ∧ n'.oamT = n.oamT ∧
      (n'.oamA = n.oamA ∧ n'.regs = n.regs) ∧
      (n'.h.val = 167 → ∃ q, ppu.display.background.relation.pipeline.before_start n'.pipe = ok q ∧
        ceres_netlist.render_edge.NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq n'.pipe q =
          ok true) := by
  obtain ⟨hlo, -, hodd, ⟨hp, hpv, hs, hpa⟩, hly⟩ := hf
  obtain ⟨h1, n1, e1, p1, x1, r1, hh1, hn1, he1, hp1, hs1, hx1, hr1, hf1, hpa1, -⟩ :=
    ceres_core.rest.first_line_edge kE (o := n.odd) (line := n.line) n.oamX (ysOf n).1 i.2.1.1
      (by omega) (by omega) hs hpa
  have hv1 : h1.val = n.h.val := by
    have := ceres_core.mode3.i32_add_val hh1; simp at this; omega
  have e1' : h1 = n.h := IScalar.eq_of_val_eq hv1
  subst e1'
  obtain ⟨h2, n2, e2, p2, x2, r2, hh2, hn2, he2, hp2, hs2, hx2, hr2, hf2, hpa2, hbs2⟩ :=
    ceres_core.rest.first_line_edge kE (o := r1.2) (line := n.line) n.oamX (ysOf n).2 i.2.1.2
      (by omega) h165 hf1 hpa1
  obtain ⟨b, hb, hbv⟩ := ceres_core.scan.i32_add (x := n.h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hv2 : h2.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val hh2; simpa using this
  refine ⟨{ n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2 }, ?_, ?_,
    by simpa using hbv, rfl, rfl, rfl, rfl, ⟨rfl, rfl⟩, fun h167 => hbs2 (by simp at h167 hbv; omega)⟩
  · have hne : b ≠ 905#i32 := fun e => by rw [e] at hbv; simp at hbv; omega
    unfold lineDot
    simp only [hn1, he1, hp1, hs1, hx1, hr1, hh2, hn2, he2, hp2, hs2, hx2, hr2, hb, bind_ok,
      Bool.and_false, endLine, hne, ↓reduceIte]
  · have hbv' : b.val = n.h.val + 2 := by simpa using hbv
    refine ⟨?_, ?_, ?_, ⟨h2, ?_, hf2, hpa2⟩, hly⟩ <;> simp only <;> omega

/-! ### The line with the LCD's switch -/

/-- The line's phases with the LCD's switch: the line's with the LCD on and
the bit set (`line_phases`); from the scan, HBlank and VBlank, the bit
clear, the LCD off (Kani's `netlist_rest_reset`, `glue_lcd_off`); the LCD
off held while the bit stays clear; turned on, line 0 up to mode 3's loop
(Kani's `glue_lcd_on`, `glue_first_*`, `netlist_first_line_edge`), and
from it turned off; the known differences, the LCD turned off in mode 3
and line 0's mode 3. -/
-- @assumes pipeline-resets
-- @assumes pipeline-first-line
-- @assumes lcd-off-clears-frame
-- @assumes lcd-off-in-mode3
-- @assumes mapping-lcd-switch-dot
theorem lcd_phases_first (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kani : ceres_core.mode3.KaniMode3Dot)
    (kStart : ceres_core.mode3.KaniMode3Start) (kR : ceres_core.mode3.KaniRuns) (kG : KaniGlue)
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kRD : KaniDrawnRests)
    (kHB : KaniHBlank) (kSG : KaniScanGlue) (kMR : KaniModelReads)
    (kST : ceres_core.glue.KaniScanTail)
    (kSS : ceres_core.rest.KaniStoreStart) (kV : KaniVBlank) (hStart : StartMap)
    (kOff : KaniOff) (kLcd : KaniLcdOff) (kOn : KaniLcdOn) (kFirst : KaniFirst)
    (kEdge : ceres_core.rest.KaniFirstEdge) (kExcl : KaniFirstExcl) (kEnter : KaniFirstEnter)
    (kSide : ceres_core.rest.KaniFirstSideEnds) (hFirstStart : FirstStartMap) :
    ∀ k, StepsInto netLcdDotP cerLcdDot RDILcd (fun o p => o = p) KLcdP (RLcd k)
      (fun n c => ∃ k', RLcd k' n c ∧ (k = .first → k' ≠ .scan) ∧
        (k' = .first → k = .off ∨ k = .first) ∧
        (k = .off → k' = .off ∨ k' = .first)) := by
  have hL := line_phases kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD
    kHB kSG kMR kST kSS kV hStart
  intro k n c hr i j hij
  obtain ⟨hb, hrdi⟩ := hij
  -- The LCD off: held off while the bit stays clear, turned on else.
  by_cases hk : k = .off
  · subst hk
    obtain ⟨hon, ⟨hs0, hrr, hly, hh1⟩, hat, hline, hxs⟩ := hr
    have hodd : n.blocks.h.val % 2 = 1 := by rw [hh1]; rfl
    obtain ⟨l, hd, hl, hx, hy, ht, ha, hll⟩ := off_dot_line kOff (i := i.2) (pat := 0#i32) hodd
      (reset_rest_mode3 hrr) (Or.inr (Or.inr (Or.inr hrr)))
    have hnet : netLcdDotP n i = ok (false, ⟨l, i.1⟩) := by simp [netLcdDotP, hon, hd]
    have hll' : l.line = n.blocks.line := by rw [hll, line_ly0 hly]
    cases hi : i.1
    · have hj : j.1 = false := hb ▸ hi
      refine Or.inr ⟨false, ⟨l, false⟩, false, c, by rw [hnet, hi], ?_, rfl, .off, ⟨rfl, hl, hat,
        hll' ▸ hline, hxs.of_eq hx hy ht ha⟩, by simp, by simp [*]⟩
      simp [cerLcdDot, off_at_lcd hat, hj]
    · have hj : j.1 = true := hb ▸ hi
      have hfrom : lcd_on_from c.ppu = ok true := by simp [lcd_on_from, hat]
      obtain ⟨p1, i1, p2, i2, hw, hdot, hfa, hdo, hkept, -, hline2⟩ := lcd_on_dot kOn hfrom
      obtain ⟨hl0, hlr, hlly, hlh⟩ := hl
      refine Or.inr ⟨false, ⟨l, true⟩, false, { c with ppu := p2, mh := firstH },
        by rw [hnet, hi], by simp [cerLcdDot, off_at_lcd hat, hj, hw, hdot], rfl, .first, ⟨rfl,
        ⟨by simp [hlh], by simp [hlh], by simp [hlh], ⟨0#i32, by simp [hlh], hl0,
          first_pipe_at_zero hlr⟩, hlly⟩,
        ⟨by simp [firstH, hlh], hfa, ⟨1#i32, hdo, by simp [hlh], by simp⟩, ?_, ?_⟩⟩, by simp, by simp [*]⟩
      · show line_of p2 = ok l.line
        rw [hline2, hll']
        exact hline
      · show OamCopy p2 l
        exact (hxs.kept hkept).of_eq hx hy ht ha
  by_cases hk' : k = .first
  · subst hk'
    obtain ⟨hon, hfn, hfc⟩ := hr
    cases hi : i.1
    · -- The LCD turned off on line 0, but in mode 3.
      have hj : j.1 = false := hb ▸ hi
      by_cases hm3 : n.blocks.pipe.mode3 = true
      · exact Or.inl (Or.inr ⟨hi, hon, Or.inl hm3⟩)
      obtain ⟨-, -, hodd, ⟨hp, -, -, hpa⟩, hly⟩ := hfn
      obtain ⟨-, hfa, -, hline, hxs⟩ := hfc
      obtain ⟨l, hd, hl, hx, hy, ht, ha, hll⟩ := off_dot_line kOff (i := i.2) (pat := hp) hodd
        (by simpa using hm3) (Or.inr (Or.inr (Or.inl hpa)))
      have hframe := first_at_frame hfa
      have hlcd := (frame_lcd_off_from hframe).2
      obtain ⟨p', i', hw, hoff, hkept, -, hline'⟩ := lcd_off_write kLcd (p := c.ppu) (by simp [lcd_off_from, hframe])
      refine Or.inr ⟨false, ⟨l, false⟩, false, { c with ppu := p' },
        by simp [netLcdDotP, hi, hd], by simp [cerLcdDot, hlcd, hj, hw], rfl, .off, ⟨rfl, hl,
        hoff, ?_, (hxs.kept hkept).of_eq hx hy ht ha⟩, by simp, by simp [*]⟩
      rw [hll, line_ly0 hly]
      have := hline' _ hline
      rwa [line_ly0 hly] at this
    · -- A dot of line 0 before mode 3's loop; from its last (dot 83), mode
      -- 3's start (dot 84, at `167`).
      have hj : j.1 = true := hb ▸ hi
      obtain ⟨hmh, hfa, ⟨d, hdo, hdv, hd83⟩, hline, hxs⟩ := hfc
      have h165 : n.blocks.h.val ≤ 165 := by omega
      obtain ⟨l, hd, hl, hlh, hll, hlx, hly, hlt, hla, hbs⟩ := first_dot_line kEdge (i := i.2) hfn h165
      have hff : first_from c.ppu = ok true := first_from_of hfa hdo (by omega)
      obtain ⟨p', i', hdot, hfa', hdo', hkept, -, hline'⟩ := first_dot_step kFirst hff
      obtain ⟨d', hd'v, hdo''⟩ := hdo' d hdo
      have hlcd := (frame_lcd_off_from (first_at_frame hfa)).2
      have hlo : 1 ≤ n.blocks.h.val := hfn.1
      have hmh' : nextHOr c.mh = l.h := by
        apply IScalar.eq_of_val_eq
        rw [hmh, nextHOr_val (by omega) (by omega), hlh]
      have hnet : netLcdDotP n i = ok (false, ⟨l, true⟩) := by simp [netLcdDotP, hi, hon, hd]
      have hcer : cerLcdDot c j =
          ok (false, ⟨p', loopOr p' c.loop, firstRestarts, c.model, nextHOr c.mh⟩) := by
        simp [cerLcdDot, hlcd, hj, hff, hdot]
      have hline'' : line_of p' = ok l.line := by rw [hline', hll]; exact hline
      have hxs' : OamCopy p' l := (hxs.kept hkept).of_eq hlx hly hlt hla
      by_cases hd84 : d'.val ≤ 83
      · exact Or.inr ⟨false, ⟨l, true⟩, false, _, hnet, hcer, rfl, .first, ⟨rfl, hl, hmh', hfa',
          ⟨d', hdo'', by simp only; omega, hd84⟩, hline'', hxs'⟩, by simp, by simp [*]⟩
      have hd84' : d' = 84#i32 := IScalar.eq_of_val_eq (by simp; omega)
      subst hd84'
      have hl167 : l.h.val = 167 := by simp at hd'v; omega
      obtain ⟨hus, hdd, hfd, hst, hcfl⟩ := first_enter kEnter hfa' hdo''
      obtain ⟨l0, hl0⟩ := dot_done_loop hdd
      obtain ⟨-, -, hodd, ⟨hp, hpv, hside, -⟩, hly⟩ := hl
      have hp166 : hp = 166#i32 := IScalar.eq_of_val_eq (by simp; omega)
      subst hp166
      obtain ⟨hse, hsc⟩ := ceres_core.rest.first_side_ended kSide hside
      have hstart := hFirstStart l p' l0 hside (hbs hl167) hfa' hdo'' hl0 hline'' hxs'.1
      obtain ⟨hls, hlw, hlc⟩ := loop_of_sleep hl0
      have hw := first_dot_wait hfd
      have hlo0 : loopOr p' c.loop = l0 := loopOr_eq hl0
      refine Or.inr ⟨false, ⟨l, true⟩, false, _, hnet, hcer, rfl, .start, ⟨rfl, ?_, ?_, ?_⟩, by simp, by simp [*]⟩
      · show ceres_core.mode3.Starting l.pipe (loopOr p' c.loop)
        rw [hlo0]
        exact hstart
      · exact ⟨⟨hse, hodd, by show 163 ≤ l.h.val; omega, by show l.h.val ≤ 903; omega⟩,
          by show l.h.val ≤ 167; omega⟩
      · refine ⟨hmh', by simp [m3State, hst], hline'', by rw [hly]; decide, ?_, fun _ =>
          ⟨hdd, by simpa [toLine, hlo0] using hl0, hfd, Or.inr ⟨by simp [toLine, hlo0, hlc, hcfl],
            rfl, hst⟩⟩, fun hn => absurd (Or.inr (by simp [hlo0, hls, hst])) hn, hxs', hse,
          by show 163 ≤ l.h.val; omega, by show l.h.val ≤ 873; omega, hsc⟩
        simp only [hlo0, hlc, hlw, hcfl, hw]
        rw [hl167]
        rfl

  -- The LCD on.
  have hon : n.on = true ∧ RL k n.blocks c := by
    cases k <;> first | exact hr | exact absurd rfl hk | exact absurd rfl hk'
  obtain ⟨hon, hrl⟩ := hon
  have hlcd := rl_lcd_on hrl
  have hnf := rl_not_first kExcl hrl
  cases hi : i.1
  · -- The bit clear: the LCD turned off, but in mode 3.
    have hj : j.1 = false := hb ▸ hi
    by_cases hkd : n.blocks.pipe.mode3 = true ∨ Stops n.blocks.pipe ∨ cerMode3.M3 c
    · exact Or.inl (Or.inr ⟨hi, hon, hkd⟩)
    simp only [not_or, Bool.not_eq_true] at hkd
    obtain ⟨hm, hst, hm3⟩ := hkd
    have hk3 : k = .scan ∨ k = .hblank ∨ k = .vblank := by
      cases k
      · exact Or.inl rfl
      · exact absurd (rl_m3 hrl (Or.inl rfl)) hm3
      · exact absurd (rl_m3 hrl (Or.inr rfl)) hm3
      · exact Or.inr (Or.inl rfl)
      · exact Or.inr (Or.inr rfl)
      · exact absurd rfl hk
      · exact absurd rfl hk'
    obtain ⟨pat, hp⟩ := rl_pipe hrl hk3 hst
    obtain ⟨l, hd, hl, hx, hy, ht, ha, hll⟩ := off_dot_line kOff (i := i.2) (pat := pat) (rl_odd hrl hk3) hm
      (by rcases hp with hp | hp
          · exact Or.inl hp
          · exact Or.inr (Or.inl hp))
    obtain ⟨p', i', hw, hoff, hkept, -, hline'⟩ :=
      lcd_off_write kLcd (p := c.ppu) (by simp [lcd_off_from, rl_frame hrl hk3])
    obtain ⟨L, hL, hLt⟩ := rl_line hrl hk3
    refine Or.inr ⟨false, ⟨l, false⟩, false, { c with ppu := p' }, ?_, ?_, rfl, .off, ⟨rfl, hl,
      hoff, ?_, ((rl_xs hrl hk3).kept hkept).of_eq hx hy ht ha⟩, by simp, by simp [*]⟩
    · simp [netLcdDotP, hi, hd]
    · simp [cerLcdDot, hlcd, hj, hw]
    · rw [hline' L hL, hll]
      congr 1
      cases L
      simp_all
  · -- The bit set: the line's dot.
    have hj : j.1 = true := hb ▸ hi
    rcases hL k n.blocks c hrl i.2 j.2 hrdi with hkd | ⟨o, n', p, c', hn, hc, ho, k', hk''⟩
    · exact Or.inl (Or.inl ⟨hi, hon, hkd⟩)
    · refine Or.inr ⟨o, ⟨n', true⟩, p, c', ?_, ?_, ho, k', rlcd_of hk'', fun h => absurd h hk',
        fun h => by subst h; exact hk''.elim, fun h => absurd h ‹¬ k = .off›⟩
      · simp [netLcdDotP, hi, hon, hn]
      · simp [cerLcdDot, hlcd, hj, hnf, hc]

/-- The line's phases with the LCD's switch (`lcd_phases_first`, forgetting
that line 0's first line goes on to its own or to mode 3's start, and
only it or the LCD off go on to it). -/
-- @assumes pipeline-resets
-- @assumes pipeline-first-line
-- @assumes lcd-off-clears-frame
-- @assumes lcd-off-in-mode3
-- @assumes mapping-lcd-switch-dot
theorem lcd_phases (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kani : ceres_core.mode3.KaniMode3Dot)
    (kStart : ceres_core.mode3.KaniMode3Start) (kR : ceres_core.mode3.KaniRuns) (kG : KaniGlue)
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kRD : KaniDrawnRests)
    (kHB : KaniHBlank) (kSG : KaniScanGlue) (kMR : KaniModelReads)
    (kST : ceres_core.glue.KaniScanTail)
    (kSS : ceres_core.rest.KaniStoreStart) (kV : KaniVBlank) (hStart : StartMap)
    (kOff : KaniOff) (kLcd : KaniLcdOff) (kOn : KaniLcdOn) (kFirst : KaniFirst)
    (kEdge : ceres_core.rest.KaniFirstEdge) (kExcl : KaniFirstExcl) (kEnter : KaniFirstEnter)
    (kSide : ceres_core.rest.KaniFirstSideEnds) (hFirstStart : FirstStartMap) :
    ∀ k, StepsInto netLcdDotP cerLcdDot RDILcd (fun o p => o = p) KLcdP (RLcd k)
      (fun n c => ∃ k', RLcd k' n c) := by
  intro k n c hr i j hij
  rcases lcd_phases_first kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD kHB kSG kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide hFirstStart k n c hr i j hij with
    h | ⟨o, n', p, c', hn, hc, ho, k', hk, -, -, -⟩
  · exact Or.inl h
  · exact Or.inr ⟨o, n', p, c', hn, hc, ho, k', hk⟩

section

/-! ### The whole DMG on the real lines, with the LCD's switch

The outline's blocks other than the line, as `Dmg.lean` has them. -/

variable {Lk : Type} {locksN : NetLcdLine → Lk} {locksC : CerFull → Lk}
variable {Mn Mc AccN AccC MON MOC : Type}
variable {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
variable {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop} {RM : Mn → Mc → Prop}
variable {dotsN : AccN × MON → List LcdIn} {dotsC : AccC × MOC → List CerLcdIn}
variable {ended : Bool → Bool}
variable {Pn Pc SeenN SeenC : Type}
variable {perN : Pn → AccN × List Bool → Result (SeenN × Pn)}
variable {perC : Pc → AccC × List Bool → Result (SeenC × Pc)}
variable {RSeen : SeenN → SeenC → Prop} {KP : Pn → Pc → AccN × List Bool → AccC × List Bool → Prop}
variable {RP : Pn → Pc → Prop}
variable {Bn Bc BON BOC : Type}
variable {busN : Bn → AccN → Result (BON × Bn)} {busC : Bc → AccC → Result (BOC × Bc)}
variable {RBO : BON → BOC → Prop} {KBus : Bn → Bc → AccN → AccC → Prop} {RB : Bn → Bc → Prop}
variable {Jn Jc JON JOC X : Type}
variable {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
variable {RJO : JON → JOC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop} {RJ : Jn → Jc → Prop}
variable {An Ac AON AOC : Type}
variable {apuN : An → AccN → Result (AON × An)} {apuC : Ac → AccC → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → AccN → AccC → Prop} {RA : An → Ac → Prop}
variable {Cn Cc : Type}
variable {outN : Cn → X → AccN} {outC : Cc → X → AccC}
variable {RC : Cn → Cc → Prop}

/-- `dmg_agrees` on the real lines with the LCD's switch: `dmg_agrees_line`
with the line's dots taking the LCD's bit (`netLcdDotP`, `cerLcdDot`), its
relation the LCD off's too (`RLcd`), and `hPhase` discharged
(`lcd_phases`). The M-cycle's dots give the bit (`hDots`, where the
LCDC write lands: `mapping-lcd-switch-dot`). -/
-- @assumes mapping-mode3-start
-- @assumes mapping-lcd-switch-dot
theorem dmg_agrees_lcd (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kani : ceres_core.mode3.KaniMode3Dot)
    (kStart : ceres_core.mode3.KaniMode3Start) (kR : ceres_core.mode3.KaniRuns) (kG : KaniGlue)
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kRD : KaniDrawnRests)
    (kHB : KaniHBlank) (kSG : KaniScanGlue) (kMR : KaniModelReads)
    (kST : ceres_core.glue.KaniScanTail)
    (kSS : ceres_core.rest.KaniStoreStart) (kV : KaniVBlank) (hStart : StartMap)
    (kOff : KaniOff) (kLcd : KaniLcdOff) (kOn : KaniLcdOn) (kFirst : KaniFirst)
    (kEdge : ceres_core.rest.KaniFirstEdge) (kExcl : KaniFirstExcl) (kEnter : KaniFirstEnter)
    (kSide : ceres_core.rest.KaniFirstSideEnds) (hFirstStart : FirstStartMap)
    (hLocks : ∀ n c, (∃ k, RLcd k n c) → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RM)
    (hDots : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → List.Forall₂ RDILcd (dotsN a) (dotsC b))
    (hPer : Steps perN perC
      (fun i j => RAcc i.1 j.1 ∧ List.Forall₂ (fun o p => o = p) i.2 j.2) RSeen KP RP)
    (hBusSide : Steps busN busC RAcc RBO KBus RB)
    (hJoySerial : Steps joyN joyC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RJO KJoy RJ)
    (hApu : Steps apuN apuC RAcc RAO KApu RA)
    {nextN : Cn → X → ((((Lk × MON × List Bool) × SeenN) × BON) × JON) × AON → Result Cn}
    {nextC : Cc → X → ((((Lk × MOC × List Bool) × SeenC) × BOC) × JOC) × AOC → Result Cc}
    (hOut : ∀ dn dc x y, RC dn dc → x = y → RAcc (outN dn x) (outC dc y))
    (hNext : ∀ dn dc (x y : X) o p, RC dn dc → x = y → BusOut RMO RSeen RBO RJO RAO o p →
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc y p = ok dc' ∧ RC dn' dc') :
    ∀ n c, RC n.1 c.1 →
      ((((((∃ k, RLcd k n.2.1.1.1.1.1 c.2.1.1.1.1.1) ∧ RM n.2.1.1.1.1.2 c.2.1.1.1.1.2) ∧
        RP n.2.1.1.1.2 c.2.1.1.1.2) ∧ RB n.2.1.1.2 c.2.1.1.2) ∧ RJ n.2.1.2 c.2.1.2) ∧
        RA n.2.2 c.2.2) →
      Agree
        (close (fun d x => (outN d x, x)) nextN
          (bus locksN netLcdDotP dotsN memN ended perN busN joyN apuN))
        (close (fun d x => (outC d x, x)) nextC
          (bus locksC cerLcdDot dotsC memC ended perC busC joyC apuC))
        (fun x y => x = y) (BusOut RMO RSeen RBO RJO RAO)
        (dmgK outN outC
          (busK locksN locksC netLcdDotP cerLcdDot dotsN dotsC memN memC ended perN perC
            busN busC joyN joyC KLcdP KMem KP KBus KJoy KApu)) n c :=
  dmg_agrees
    (lcd_phases kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD kHB kSG
      kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide hFirstStart)
    hLocks hMem hDots hPer hBusSide hJoySerial hApu hOut hNext

end

end ceres_core.sketch.dmg.line
