import Sketch.DmgLineInst
import Ceres.Bisim.LcdGlue
open Aeneas Aeneas.Std Result

/-!
# The LCD turned off, in the line

`DmgLineInst.lean` proves the line's phases with the LCD on; this file
adds the LCD's switch. The line's dot takes it as a bit of its input
(`LcdIn`, `CerLcdIn`), the same on both sides (`mapping-lcd-switch-dot`:
where the CPU's LCDC write lands in an M-cycle is the M-cycle's dots'):

- the netlist's line (`NetLcdLine`) holds whether its LCD is on; its dot
  (`netLcdDot`) is the line's with the bit set, and with it clear the dot
  under the reset (`offDot`: the scan reset and render's edges taking the
  reset and the line's start, as NetChip steps them, LY 0, the rest held);
- ceres's dot (`cerLcdDot`) is the line's with the LCD on and the bit set;
  with the LCD on and the bit clear, the CPU's LCDC write clearing bit 7
  (`Ppu::write_lcdc`); with the LCD off, nothing runs (`tick_t_cycle`
  returns before the display) but, the bit set, the write turning it on
  and the PPU's dot.

The LCD off's relation (`RLcd .off`): the netlist's scan reset and its
pipeline as the reset holds it (`OffN`), LY 0; ceres's PPU at `LcdOn`
(`off_at`); OAM's X as in the scan. The line's dot keeps it while the bit
stays clear, and reaches it from the scan, HBlank and VBlank
(`lcd_phases`). The known differences (`KLcd`): the line's, the LCD
turned off in mode 3 (`lcd-off-in-mode3`: the netlist's mode 3 latch set,
the dot of its stop, or ceres in mode 3's states), and the LCD turned on,
whose first line (`first`) has no relation yet.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.background.relation.rest (off_dot reset_rest scan_reset hblank_rest
  pipe_at)
open ceres_core.ppu.display.glue.lcd (off_at)
open ceres_core.mode3 (Stops)

/-- The netlist's line with its LCD's switch: the line, and whether the LCD
is on (LCDC's bit 7, which holds the line's blocks in reset). -/
structure NetLcdLine where
  blocks : NetLine
  on : Bool

/-- The line's dot inputs with the LCD's switch: whether the LCD is on in
the dot, and the line's input. -/
abbrev LcdIn := Bool × LineIn
abbrev CerLcdIn := Bool × U8

/-- The netlist's line with the scan and the pipeline as the reset leaves
them, LY 0 (the line timing's reset), the rest held. -/
def offLine (n : NetLine) (s : ceres_netlist.oam_scan.NetScan)
    (p : ceres_netlist.render_edge.NetPipeline) : NetLine :=
  { n with side := { n.side with scan := s }, pipe := p, line := { n.line with ly := 0#u8 } }

/-- The netlist's line's dot under the LCD's reset: the scan reset and the
pipeline's edges on the reset's inputs (`off_dot`), LY 0 (the line
timing's reset), OAM's latches, the store's slots and the line's half dot
held. -/
def offDot (n : NetLine) (i : LineIn) : Result NetLine := do
  let (s, p) ← off_dot n.side.scan n.pipe n.h i.2.1.1 i.2.1.2
  ok (offLine n s p)

/-- The netlist's dot with the LCD's switch: the line's with the LCD on,
the reset's with it off. -/
def netLcdDot (n : NetLcdLine) (i : LcdIn) : Result (Bool × NetLcdLine) :=
  if i.1 then do
    let (o, l) ← lineDot n.blocks i.2
    ok (o, ⟨l, true⟩)
  else do
    let l ← offDot n.blocks i.2
    ok (false, ⟨l, false⟩)

/-- Ceres's dot with the LCD's switch: the line's with the LCD on and the
bit set; the CPU's LCDC write where the bit changes it (clearing bit 7,
or setting it and then the PPU's dot); with the LCD off and the bit clear,
nothing (the display does not run). -/
noncomputable def cerLcdDot (c : CerFull) (i : CerLcdIn) : Result (Bool × CerFull) :=
  if lcdOn c.ppu then
    if i.1 then cerFullDot c i.2
    else do
      let (p, _) ← ppu.Ppu.write_lcdc c.ppu (c.ppu.core.lcdc &&& ~~~ ppu.LCDC_ON_B) noInts
      ok (false, { c with ppu := p })
  else if i.1 then do
    let (p, _) ← ppu.Ppu.write_lcdc c.ppu (c.ppu.core.lcdc ||| ppu.LCDC_ON_B) noInts
    let (p', _) ← ppuDot p noInts
    ok (false, { c with ppu := p' })
  else ok (false, c)

/-- The netlist's line under the LCD's reset: the scan reset, the pipeline
as the reset holds it, LY 0. -/
def OffN (n : NetLine) : Prop :=
  scan_reset n.side.scan = ok true ∧ reset_rest n.pipe = ok true ∧ n.line.ly = 0#u8

/-- The line's relation with the LCD's switch: the line's, with the LCD on;
the LCD off's (`OffN`, `off_at`, OAM's X as in the scan); the first line's
after it is turned on, none yet. -/
def RLcd : Phase → NetLcdLine → CerFull → Prop
  | .off, n, c => n.on = false ∧ OffN n.blocks ∧ off_at c.ppu = ok true ∧ OamXs c.ppu n.blocks.oamX
  | .first, _, _ => False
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
states); the LCD turned on (its first line has no relation yet). -/
def KLcd (n : NetLcdLine) (c : CerFull) (i : LcdIn) (j : CerLcdIn) : Prop :=
  (i.1 = true ∧ n.on = true ∧ KDot n.blocks c i.2 j.2) ∨
  (i.1 = false ∧ n.on = true ∧
    (n.blocks.pipe.mode3 = true ∨ Stops n.blocks.pipe ∨ cerMode3.M3 c)) ∨
  (i.1 = true ∧ n.on = false)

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
    exact in_frame_lcd (dot_done_parts (hst hr.2.1.2).1).1
  · obtain ⟨-, -, -, -, -, hst, hinv, -⟩ := hr.2.2
    by_cases h163 : n.h.val = 163
    · exact in_frame_lcd (dot_done_parts (hst h163).1).1
    · exact in_frame_lcd (dot_done_parts (hinv h163).1).1
  · exact (frame_lcd_off_from (rl_frame hr (Or.inr (Or.inl rfl)))).2
  · exact (frame_lcd_off_from (rl_frame hr (Or.inr (Or.inr rfl)))).2
  · exact hr.elim
  · exact hr.elim

/-- Out of mode 3, the line's relation holds OAM's X as in the scan. -/
theorem rl_xs {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c)
    (hk : k = .scan ∨ k = .hblank ∨ k = .vblank) : OamXs c.ppu n.oamX := by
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
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  simp only [lcdOn, ppu.LCDC_ON_B] at h ⊢
  simp [h.1.1.2]

/-- The line's relation, the LCD on, is the line's with it. -/
theorem rlcd_of {k : Phase} {n : NetLine} {c : CerFull} (hr : RL k n c) :
    RLcd k ⟨n, true⟩ c := by
  cases k <;> first | exact ⟨rfl, hr⟩ | exact hr.elim

/-- The netlist's line's dot under the reset, from the shapes the reset's
claim takes: it goes through, to the LCD off's. -/
-- @assumes pipeline-resets
theorem off_dot_line (kOff : KaniOff) {n : NetLine} {i : LineIn} {pat : I32}
    (hm : n.pipe.mode3 = false)
    (hp : hblank_rest n.pipe = ok true ∨ pipe_at n.pipe pat = ok true ∨
      reset_rest n.pipe = ok true) :
    ∃ l, offDot n i = ok l ∧ OffN l ∧ l.oamX = n.oamX := by
  obtain ⟨s, p, hd, hs, hrr⟩ := off_dot_rest kOff (first := i.2.1.1) (second := i.2.1.2)
    (scan := n.side.scan) (h := n.h) hm hp
  exact ⟨offLine n s p, by simp [offDot, hd], ⟨hs, hrr, rfl⟩, rfl⟩

/-! ### The line with the LCD's switch -/

/-- The line's phases with the LCD's switch: the line's with the LCD on and
the bit set (`line_phases`); from the scan, HBlank and VBlank, the bit
clear, the LCD off (Kani's `netlist_rest_reset`, `glue_lcd_off`); the LCD
off held while the bit stays clear; and the known differences, the LCD
turned off in mode 3 and turned on. -/
-- @assumes pipeline-resets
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
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kRD : KaniDrawnRests)
    (kHB : KaniHBlank) (kSG : KaniScanGlue) (kST : ceres_core.glue.KaniScanTail)
    (kSS : ceres_core.rest.KaniStoreStart) (kV : KaniVBlank) (hStart : StartMap)
    (kOff : KaniOff) (kLcd : KaniLcdOff) :
    ∀ k, StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p) KLcd (RLcd k)
      (fun n c => ∃ k', RLcd k' n c) := by
  have hL := line_phases kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kRD
    kHB kSG kST kSS kV hStart
  intro k n c hr i j hij
  obtain ⟨hb, hrdi⟩ := hij
  -- The LCD off: the bit set is the LCD turned on (a known difference);
  -- clear, the line holds it off.
  by_cases hk : k = .off
  · subst hk
    obtain ⟨hon, hoff, hat, hxs⟩ := hr
    cases hi : i.1
    · have hj : j.1 = false := hb ▸ hi
      obtain ⟨l, hd, hl, hx⟩ := off_dot_line kOff (i := i.2) (pat := 0#i32)
        (reset_rest_mode3 hoff.2.1) (Or.inr (Or.inr hoff.2.1))
      refine Or.inr ⟨false, ⟨l, false⟩, false, c, ?_, ?_, rfl, .off, rfl, hl, hat, hx ▸ hxs⟩
      · simp [netLcdDot, hi, hd]
      · simp [cerLcdDot, off_at_lcd hat, hj]
    · exact Or.inl (Or.inr (Or.inr ⟨hi, hon⟩))
  by_cases hk' : k = .first
  · subst hk'
    exact hr.elim
  -- The LCD on.
  have hon : n.on = true ∧ RL k n.blocks c := by
    cases k <;> first | exact hr | exact absurd rfl hk | exact absurd rfl hk'
  obtain ⟨hon, hrl⟩ := hon
  have hlcd := rl_lcd_on hrl
  cases hi : i.1
  · -- The bit clear: the LCD turned off, but in mode 3.
    have hj : j.1 = false := hb ▸ hi
    by_cases hkd : n.blocks.pipe.mode3 = true ∨ Stops n.blocks.pipe ∨ cerMode3.M3 c
    · exact Or.inl (Or.inr (Or.inl ⟨hi, hon, hkd⟩))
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
    obtain ⟨l, hd, hl, hx⟩ := off_dot_line kOff (i := i.2) (pat := pat) hm
      (by rcases hp with hp | hp
          · exact Or.inl hp
          · exact Or.inr (Or.inl hp))
    obtain ⟨p', i', hw, hoff, hkept⟩ :=
      lcd_off_write kLcd (frame_lcd_off_from (rl_frame hrl hk3)).1
    refine Or.inr ⟨false, ⟨l, false⟩, false, { c with ppu := p' }, ?_, ?_, rfl, .off, rfl, hl,
      hoff, hx ▸ (rl_xs hrl hk3).kept hkept⟩
    · simp [netLcdDot, hi, hd]
    · simp [cerLcdDot, hlcd, hj, hw]
  · -- The bit set: the line's dot.
    have hj : j.1 = true := hb ▸ hi
    rcases hL k n.blocks c hrl i.2 j.2 hrdi with hkd | ⟨o, n', p, c', hn, hc, ho, k', hk'⟩
    · exact Or.inl (Or.inl ⟨hi, hon, hkd⟩)
    · refine Or.inr ⟨o, ⟨n', true⟩, p, c', ?_, ?_, ho, k', rlcd_of hk'⟩
      · simp [netLcdDot, hi, hn]
      · simp [cerLcdDot, hlcd, hj, hc]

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
with the line's dots taking the LCD's bit (`netLcdDot`, `cerLcdDot`), its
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
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kRD : KaniDrawnRests)
    (kHB : KaniHBlank) (kSG : KaniScanGlue) (kST : ceres_core.glue.KaniScanTail)
    (kSS : ceres_core.rest.KaniStoreStart) (kV : KaniVBlank) (hStart : StartMap)
    (kOff : KaniOff) (kLcd : KaniLcdOff)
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
    ∃ K, ∀ n c, RC n.1 c.1 →
      ((((((∃ k, RLcd k n.2.1.1.1.1.1 c.2.1.1.1.1.1) ∧ RM n.2.1.1.1.1.2 c.2.1.1.1.1.2) ∧
        RP n.2.1.1.1.2 c.2.1.1.1.2) ∧ RB n.2.1.1.2 c.2.1.1.2) ∧ RJ n.2.1.2 c.2.1.2) ∧
        RA n.2.2 c.2.2) →
      Agree
        (close (fun d x => (outN d x, x)) nextN
          (bus locksN netLcdDot dotsN memN ended perN busN joyN apuN))
        (close (fun d x => (outC d x, x)) nextC
          (bus locksC cerLcdDot dotsC memC ended perC busC joyC apuC))
        (fun x y => x = y) (BusOut RMO RSeen RBO RJO RAO) K n c :=
  dmg_agrees
    (lcd_phases kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kRD kHB kSG
      kST kSS kV hStart kOff kLcd)
    hLocks hMem hDots hPer hBusSide hJoySerial hApu hOut hNext

end

end ceres_core.sketch.dmg.line
