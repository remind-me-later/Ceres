import Sketch.DmgLatchRegs
open Aeneas Aeneas.Std Result ControlFlow

/-!
# The window's WY match, the netlist's

SARY takes the match of WY and LY as hclk rises, once an M-cycle, and REJO holds
it for the frame, reset by VBlank's mode 1. WY and LCDC's window bit may change
between M-cycles, so neither follows from the registers: an M-cycle ends with the
match it began with, or the line's (`latchedN`), which is what ceres's PPU does
with its own (`glue::wy::latched`). One claim of Kani's on an edge of any
pipeline (`KaniWyEdge`) and the line's timing (`lyAt`, `hclkAt`, `mode1At`) give
it in mode 3 and out of it alike.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline EdgeInputs)
open ppu.display.background.relation.rest (Free)
set_option autoImplicit false

/-- What every edge leaves, mode 1 as `m`: under it no match, and else SARY's
among the frame's. -/
def Latch (m sary rejo : Bool) : Prop :=
  (m = true → rejo = false) ∧ (m = false → sary = true → rejo = true)

/-- The edge `e` (`-8` to `904`) of the line `ly` in an M-cycle that began at `e0`
with the frame's match `b`: `b` up to hclk's rise at `e0 + 4`, then that or the
line's, `hit`. -/
def InCycle (b hit : Bool) (ly : U8) (e0 e : Int) (rejo : Bool) : Prop :=
  mode1At ly e = false → rejo = if e0 + 4 ≤ e then b || hit else b

/-- Mode 1: from a line's `-4` in lines 144 to 153, held over the first half dots of
the next. -/
theorem mode1_iff (ly : U8) (e : Int) : mode1At ly e = true ↔
    e < -4 ∧ (145 ≤ ly.val ∨ ly.val = 0) ∨ -4 ≤ e ∧ 144 ≤ ly.val := by
  unfold mode1At
  split_ifs <;> simp only [decide_eq_true_eq] <;> omega

/-- What the edge `e + 1` makes of them (`wy_edge_agrees`), mode 1 as the line has
it. -/
theorem latch_edge {b hit : Bool} {ly : U8} {e0 e : Int} {s r s' r' : Bool}
    (h : Latch (mode1At ly e) s r) (hc : InCycle b hit ly e0 e r)
    (hb : mode1At ly e0 = true → b = false)
    (h8 : e0 % 8 = 0) (hlo : -8 ≤ e0) (h1 : e0 ≤ e) (h2 : e < e0 + 8)
    (hs : s' = if e % 8 = 3 then hit else s)
    (hr : r' = (!mode1At ly (e + 1) && ((!mode1At ly e && (r || s)) || s'))) :
    Latch (mode1At ly (e + 1)) s' r' ∧ InCycle b hit ly e0 (e + 1) r' := by
  have rise : e % 8 = 3 ↔ e = e0 + 3 := by omega
  -- Mode 1 falls at line 0's `-4` alone, where hclk rises.
  have fall : mode1At ly e = true → mode1At ly (e + 1) = false →
      e = e0 + 3 ∧ mode1At ly e0 = true := by
    rw [← Bool.not_eq_true, mode1_iff, mode1_iff, mode1_iff]
    omega
  refine ⟨⟨fun m => by rw [hr, m]; rfl, fun m hs' => by rw [hr, m, hs']; simp⟩, fun m => ?_⟩
  rw [hr, m]
  cases m0 : mode1At ly e
  · have g := hc m0
    have g' := h.2 m0
    simp only [Bool.not_false, Bool.true_and]
    by_cases c : e = e0 + 3
    · rw [ite_eq_left (rise.2 c)] at hs
      rw [ite_eq_left (by omega), hs]
      rw [ite_eq_right (by omega)] at g
      cases s <;> cases r <;> simp_all
    · rw [ite_eq_right (fun q => c (rise.1 q))] at hs
      subst hs
      by_cases c' : e0 + 4 ≤ e
      · rw [ite_eq_left (by omega)]
        rw [ite_eq_left c'] at g
        rw [← g]
        cases s' <;> cases r <;> simp_all
      · rw [ite_eq_right (by omega)]
        rw [ite_eq_right c'] at g
        rw [← g]
        cases s' <;> cases r <;> simp_all
  · obtain ⟨c, m1⟩ := fall m0 m
    rw [ite_eq_left (rise.2 c)] at hs
    rw [ite_eq_left (by omega), hs, hb m1]
    simp

/-! ### The pipeline's -/

/-- An edge takes the match as hclk rises (`wy_edge_agrees`). -/
-- @kani ppu::display::background::bisim::netlist_wy_edge
def KaniWyEdge : Prop :=
  ∀ p i, ppu.display.background.relation.rest.wy_edge_agrees p i = ok true

/-- The PPU's reset clears it (`wy_reset_agrees`). -/
-- @kani ppu::display::background::bisim::netlist_wy_reset
def KaniWyReset : Prop :=
  ∀ p i, ppu.display.background.relation.rest.wy_reset_agrees p i = ok true

theorem wy_edge_of (k : KaniWyEdge) {p p' : NetPipeline} {i : EdgeInputs}
    (h : NetPipeline.edge p i = ok p') (hr : i.ppu_reset = false) (hh : i.hard_reset = false)
    (hw : p.inputs.hard_reset = false)
    (h0 : p.inputs.ppu_reset = true → p.sary = false ∧ p.wy_latch = false)
    (hs : p.inputs.hclk = false → i.hclk = true → i.cpu_wr_sync = false) :
    p'.sary = (if p.inputs.hclk = false ∧ i.hclk = true then
        (p.inputs.lcdc &&& 32#u8 != 0#u8) && decide (p.wy = p.inputs.ly) else p.sary) ∧
      p'.wy_latch = (!i.mode1 && ((!p.inputs.mode1 && (p.wy_latch || p.sary)) || p'.sary)) := by
  have hk := k p i
  unfold ppu.display.background.relation.rest.wy_edge_agrees
    ppu.display.background.relation.rest.wy_matches at hk
  simp only [hr, hh, hw, h, lift, bind_ok, Bool.or_false, Bool.false_or,
    ppu.display.background.relation.LCDC_WIN_EN] at hk
  cases c1 : p.inputs.hclk <;> cases c2 : i.hclk <;> cases c3 : i.cpu_wr_sync <;>
    cases c4 : p.inputs.ppu_reset <;> simp_all

theorem wy_reset_of (k : KaniWyReset) {p p' : NetPipeline} {i : EdgeInputs}
    (h : NetPipeline.edge p i = ok p') (hr : i.ppu_reset = true) :
    p'.sary = false ∧ p'.wy_latch = false := by
  have hk := k p i
  unfold ppu.display.background.relation.rest.wy_reset_agrees at hk
  simpa [hr, h] using hk

/-- The pipeline after the edge `e` of the line `ly`: its inputs the line's, SARY
and REJO as an edge leaves them. -/
structure WyPipe (ly : U8) (e : Int) (p : NetPipeline) : Prop where
  hard : p.inputs.hard_reset = false
  reset : p.inputs.ppu_reset = true → p.sary = false ∧ p.wy_latch = false
  hclk : p.inputs.hclk = hclkAt e
  mode1 : p.inputs.mode1 = mode1At ly e
  lyIn : p.inputs.ly = lyAt ly e
  latch : Latch (mode1At ly e) p.sary p.wy_latch

/-- The free inputs of the line's edge `h`. -/
structure Timed (ly : U8) (h : Int) (f : Free) : Prop where
  hclk : f.hclk = hclkAt h
  mode1 : f.mode1 = mode1At ly h
  ly : f.ly = lyAt ly h

/-- Whether the line's LY is WY, with the window on. -/
def lineHit (en : Bool) (wy ly : U8) : Bool := en && decide (wy = ly)

theorem WyPipe.edge (k : KaniWyEdge) {en b wy ly e0 e p p' i} {f : Free}
    (h : WyPipe ly e p) (hc : InCycle b (lineHit en wy ly) ly e0 e p.wy_latch)
    (hb : mode1At ly e0 = true → b = false) (h8 : e0 % 8 = 0) (hlo : -8 ≤ e0) (h1 : e0 ≤ e)
    (h2 : e < e0 + 8) (hhi : e < 904) (hly : ly.val ≤ 153)
    (hf : Fed false f i) (ht : Timed ly (e + 1) f)
    (hw : e % 8 = 3 → p.wy = wy ∧ (p.inputs.lcdc &&& 32#u8 != 0#u8) = en ∧
      f.cpu_wr_sync = false)
    (he : NetPipeline.edge p i = ok p') :
    WyPipe ly (e + 1) p' ∧ InCycle b (lineHit en wy ly) ly e0 (e + 1) p'.wy_latch := by
  have hi := edge_inputs he
  have rise : (p.inputs.hclk = false ∧ i.hclk = true) ↔ e % 8 = 3 := by
    rw [h.hclk, hf.hclk, ht.hclk]
    simp only [hclkAt, decide_eq_false_iff_not, decide_eq_true_eq]
    omega
  obtain ⟨s1, s2⟩ := wy_edge_of k he hf.reset hf.hard h.hard h.reset
    (fun a b => by rw [hf.strobe]; exact (hw (rise.1 ⟨a, b⟩)).2.2)
  -- On line 153 LY reads 0 by the rise, where mode 1 holds no match.
  let hit : Bool := en && decide (wy = lyAt ly e)
  have hs : p'.sary = if e % 8 = 3 then hit else p.sary := by
    rw [s1]
    by_cases c : e % 8 = 3
    · obtain ⟨w1, w2, -⟩ := hw c
      rw [ite_eq_left (rise.2 c), ite_eq_left c, w1, w2, h.lyIn]
    · rw [ite_eq_right (fun x => c (rise.1 x)), ite_eq_right c]
  have hr := s2
  rw [hf.mode1, ht.mode1, h.mode1] at hr
  have hc' : InCycle b hit ly e0 e p.wy_latch ∧
      (InCycle b hit ly e0 (e + 1) p'.wy_latch →
        InCycle b (lineHit en wy ly) ly e0 (e + 1) p'.wy_latch) := by
    by_cases c : ly.val = 153
    · refine ⟨fun m => ?_, fun _ m => ?_⟩ <;>
      · exfalso
        rw [← Bool.not_eq_true, mode1_iff] at m
        omega
    · have : hit = lineHit en wy ly := by
        simp only [hit, lineHit]
        congr 2
        unfold lyAt
        rw [ite_eq_right (by omega), ite_eq_right (fun q => c q.1)]
      rw [this]
      exact ⟨hc, id⟩
  obtain ⟨g1, g2⟩ := latch_edge h.latch hc'.1 hb h8 hlo h1 h2 hs hr
  exact ⟨⟨by rw [hi]; exact hf.hard, fun hc => (by rw [hi, hf.reset] at hc; cases hc),
    by rw [hi, hf.hclk, ht.hclk], by rw [hi, hf.mode1, ht.mode1], by rw [hi, hf.ly, ht.ly], g1⟩,
    hc'.2 g2⟩

theorem WyPipe.xs {ly e p} (h : WyPipe ly e p) (xs) :
    WyPipe ly e { p with xs := xs } := ⟨h.1, h.2, h.3, h.4, h.5, h.6⟩

/-- A dot's two edges, from `h`: WY's latch is the register as it is over, the
strobe down in its second edge, where hclk may rise. -/
theorem WyPipe.dot (k : KaniWyEdge) {en b wy ly} {e0 h : Int} {p p'} {f : Free × Free}
    (hp : WyPipe ly (h - 1) p) (hc : InCycle b (lineHit en wy ly) ly e0 (h - 1) p.wy_latch)
    (hb : mode1At ly e0 = true → b = false) (h8 : e0 % 8 = 0) (hlo : -8 ≤ e0) (hge : e0 < h)
    (hlt : h < e0 + 8) (hhi : h < 904) (hodd : h % 2 = 1)
    (hly : ly.val ≤ 153) (hs : PipeStepR false p f p') (h1 : Timed ly h f.1)
    (h2 : Timed ly (h + 1) f.2)
    (hw : h % 8 = 3 → p'.wy = wy ∧ (f.1.lcdc &&& 32#u8 != 0#u8) = en ∧
      f.2.cpu_wr_sync = false) :
    WyPipe ly (h + 1) p' ∧ InCycle b (lineHit en wy ly) ly e0 (h + 1) p'.wy_latch := by
  obtain ⟨e1, e2, p1, p2, xs, xs', a1, a2, rfl, b1, b2⟩ := hs
  obtain ⟨g1, c1⟩ := hp.edge k hc hb h8 hlo (by omega) (by omega) (by omega) hly b1
    (by simpa using h1) (fun c => by omega) a1
  rw [show h - 1 + 1 = h by omega] at g1 c1
  have i1 := edge_inputs a1
  have hw2 : h % 8 = 3 → p1.wy = wy ∧ (p1.inputs.lcdc &&& 32#u8 != 0#u8) = en ∧
      f.2.cpu_wr_sync = false := by
    intro c
    obtain ⟨w1, w2, w3⟩ := hw c
    refine ⟨?_, by simp only [i1, b1.lcdc]; exact w2, w3⟩
    have := edge_latch .wy (by simp only [i1]; exact b1.hard) b2.hard
      (fun hc => by rw [b2.strobe, w3] at hc; cases hc) a2
    rw [b2.strobe, w3] at this
    simp only [Bool.false_eq_true, false_and, ↓reduceIte, RegLatch.get] at this
    exact this.symm.trans w1
  obtain ⟨g2, c2⟩ := (g1.xs xs).edge k c1 hb h8 hlo (by omega) (by omega) hhi hly b2 h2
    hw2 a2
  exact ⟨g2.xs xs', c2⟩

/-- Under the reset, a dot leaves neither. -/
theorem wy_reset_dot (k : KaniWyReset) {p p'} {f : Free × Free} (hs : PipeStepR true p f p') :
    p'.sary = false ∧ p'.wy_latch = false ∧ Fed true f.2 p'.inputs := by
  obtain ⟨e1, e2, p1, p2, xs, xs', a1, a2, rfl, b1, b2⟩ := hs
  obtain ⟨c1, c2⟩ := wy_reset_of k a2 b2.reset
  exact ⟨c1, c2, by simpa only [edge_inputs a2] using b2⟩

/-- Mode 1 at a line's last edge and at the next one's first. -/
theorem mode1_wrap {ly : U8} (hly : ly.val ≤ 153) :
    mode1At (nextLy ly) (-8) = mode1At ly 904 := by
  have hn : (nextLy ly).val = if ly.val < 153 then ly.val + 1 else 0 := by
    split_ifs with c
    · exact nextLy_val c
    · simp [nextLy, c]
  have z : ∀ x : U8, (x = 0#u8) ↔ x.val = 0 := fun x => by rw [UScalar.eq_equiv]; rfl
  simp only [mode1At]
  rw [ite_eq_left (by omega), ite_eq_right (by omega)]
  apply decide_eq_decide.mpr
  split_ifs at hn <;> omega

/-- Past the line's last edge, the next line's pipeline. -/
theorem WyPipe.wrap {ly p} (h : WyPipe ly 904 p) (hly : ly.val ≤ 153) :
    WyPipe (nextLy ly) (-8) p := by
  refine ⟨h.hard, h.reset, h.hclk, ?_, ?_, ?_⟩
  · rw [h.mode1, mode1_wrap hly]
  · rw [h.lyIn]; simp [lyAt]
  · rw [mode1_wrap hly]; exact h.latch

/-! ### The line's -/

/-- What a dot does to the line's clock and its pipeline, the LCD on in it or
not (`i.1`). -/
def LineMoves (l : NetLcdLine) (i : LcdIn) (l' : NetLcdLine) : Prop :=
  PipeStepR (!(i.1 && l.on)) l.blocks.pipe i.2.2.1 l'.blocks.pipe ∧ l'.on = i.1 ∧
    if (i.1 && l.on) = true then
      if l.blocks.h.val = 903 then
        l'.blocks.h.val = -7 ∧ l'.blocks.line.ly = nextLy l.blocks.line.ly
      else l'.blocks.h.val = l.blocks.h.val + 2 ∧ l'.blocks.line.ly = l.blocks.line.ly
    else l'.blocks.h.val = 1 ∧ l'.blocks.line.ly = 0#u8

theorem lineDotDL_moves {n n' : NetLine} {i : LineIn} {r : Bool} {o}
    (h : lineDotDL n i r = ok (o, n')) :
    if n.h.val = 903 then n'.h.val = -7 ∧ n'.line.ly = nextLy n.line.ly
    else n'.h.val = n.h.val + 2 ∧ n'.line.ly = n.line.ly := by
  obtain ⟨m, rfl, hm, hl⟩ := lineDotDL_store_h h
  split_ifs with c
  · have he : m.h = 905#i32 := IScalar.eq_of_val_eq (by simp; omega)
    simp [endLine, he, hl]
  · rw [endLine_of_ne (by omega)]
    exact ⟨hm, by rw [hl]⟩

theorem netLcdDotR_moves {l l' : NetLcdLine} {i : LcdIn} {r o}
    (h : netLcdDotR l i r = ok (o, l')) : LineMoves l i l' := by
  refine ⟨netLcdDotR_pipeR h, (netLcdDotR_h h).1, ?_⟩
  unfold netLcdDotR at h
  split_ifs at h ⊢ with hc hd
  all_goals
    first
    | (obtain ⟨⟨o1, n⟩, h1, h⟩ := bind_eq_ok h
       obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
       have := lineDotDL_moves h1
       simpa [hd] using this)
    | (obtain ⟨n, h1, h⟩ := bind_eq_ok h
       obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
       unfold offDot at h1
       obtain ⟨⟨a, b⟩, -, h1⟩ := bind_eq_ok h1
       cases Result.ok_injective h1
       exact ⟨rfl, rfl⟩)

/-- A write to OAM moves none of it. -/
theorem LineMoves.put {l l' : NetLcdLine} {i : LcdIn} (w : Option OamWr)
    (h : LineMoves (netPut l w) i l') : LineMoves l i l' := by
  cases w with
  | none => exact h
  | some w =>
    obtain ⟨-, f2, f3, -, f5⟩ := netWriteB_fields l.blocks w
    simpa only [LineMoves, netPut, netWrite_on, netWrite_blocks, f2, f3, f5] using h

theorem netDDotR_moves {l l' : NetLcdLine} {x : DIn} {o} (h : netDDotR l x = ok (o, l')) :
    LineMoves l x.2.2 l' := by
  unfold netDDotR at h
  split at h
  · unfold netWDot at h
    obtain ⟨⟨o1, l1⟩, hr, h⟩ := bind_eq_ok h
    have hr' := netLcdDotR_moves (r := false) hr
    split at h
    · obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      exact hr'
    · rename_i w _
      obtain ⟨f, -, h⟩ := bind_eq_ok h
      split_ifs at h
      · exact LineMoves.put (some w) (netLcdDotR_moves (r := false) h)
      · obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
        exact hr'
  · exact LineMoves.put _ (netLcdDotR_moves h)

/-- LCDC's window bit. -/
def winOn (lcdc : U8) : Bool := lcdc &&& 32#u8 != 0#u8

/-- At a dot's start: with the LCD on, the pipeline's WY match as an edge at the
line's place leaves it (`WyPipe`); off, none. -/
def WyL (l : NetLcdLine) : Prop :=
  if l.on = true then
    -7 ≤ l.blocks.h.val ∧ l.blocks.h.val < 904 ∧ l.blocks.h.val % 2 = 1 ∧
      l.blocks.line.ly.val ≤ 153 ∧
      WyPipe l.blocks.line.ly (l.blocks.h.val - 1) l.blocks.pipe
  else l.blocks.pipe.sary = false ∧ l.blocks.pipe.wy_latch = false

/-- The same in an M-cycle that began at the edge `e0` with the frame's match `b`,
WY at `wy` and LCDC's window bit at `en` over it, the LCD on. -/
structure WyIn (en : Bool) (wy : U8) (b : Bool) (e0 : Int) (l : NetLcdLine) : Prop where
  lo : -7 ≤ l.blocks.h.val
  hi : l.blocks.h.val < 904
  odd : l.blocks.h.val % 2 = 1
  ly : l.blocks.line.ly.val ≤ 153
  pipe : WyPipe l.blocks.line.ly (l.blocks.h.val - 1) l.blocks.pipe
  cycle : InCycle b (lineHit en wy l.blocks.line.ly) l.blocks.line.ly e0 (l.blocks.h.val - 1)
    l.blocks.pipe.wy_latch
  none : mode1At l.blocks.line.ly e0 = true → b = false
  began : e0 % 8 = 0 ∧ -8 ≤ e0 ∧ e0 < l.blocks.h.val ∧ l.blocks.h.val < e0 + 8

/-- An M-cycle starts with the match its first dot finds. -/
theorem WyL.cycle {l : NetLcdLine} (h : WyL l) (hon : l.on = true) (hal : l.blocks.h.val % 8 = 1)
    (en wy) : WyIn en wy l.blocks.pipe.wy_latch (l.blocks.h.val - 1) l := by
  simp only [WyL, hon, ↓reduceIte] at h
  obtain ⟨h1, h2, h3, h4, h5⟩ := h
  exact ⟨h1, h2, h3, h4, h5, fun _ => (ite_eq_right (by omega)).symm, h5.latch.1, by omega⟩

/-- The match the M-cycle that ends on the line `l` leaves, `b` as it began: on
a visible line, that or the line's. At the line's first half dot (`-7`) that is
the line before's. -/
def latchedN (en : Bool) (wy : U8) (l : NetLcdLine) (b : Bool) : Bool :=
  if l.blocks.h.val = -7 then
    decide (1 ≤ l.blocks.line.ly.val ∧ l.blocks.line.ly.val ≤ 144) &&
      (b || (en && decide (wy.val + 1 = l.blocks.line.ly.val)))
  else decide (l.blocks.line.ly.val < 144) && (b || lineHit en wy l.blocks.line.ly)

/-- A dot's edges with the LCD on, on the line's timing. -/
theorem WyIn.edges (k : KaniWyEdge) {en wy b e0} {l l' : NetLcdLine} {i : LcdIn}
    (h : WyIn en wy b e0 l) (hon : l.on = true) (hi : i.1 = true) (hm : LineMoves l i l')
    (h1 : Timed l.blocks.line.ly l.blocks.h.val i.2.2.1.1)
    (h2 : Timed l.blocks.line.ly (l.blocks.h.val + 1) i.2.2.1.2)
    (hw : l.blocks.h.val % 8 = 3 → l'.blocks.pipe.wy = wy ∧ winOn i.2.2.1.1.lcdc = en ∧
      i.2.2.1.2.cpu_wr_sync = false) :
    WyPipe l.blocks.line.ly (l.blocks.h.val + 1) l'.blocks.pipe ∧
      InCycle b (lineHit en wy l.blocks.line.ly) l.blocks.line.ly e0 (l.blocks.h.val + 1)
        l'.blocks.pipe.wy_latch := by
  obtain ⟨m1, -, -⟩ := hm
  simp only [hon, hi, Bool.and_self, Bool.not_true] at m1
  obtain ⟨b1, b2, b3, b4⟩ := h.began
  exact h.pipe.dot k h.cycle h.none b1 b2 b3 b4 h.hi h.odd h.ly m1 h1 h2 hw

/-- A dot within the M-cycle. -/
theorem WyIn.dot (k : KaniWyEdge) {en wy b e0} {l l' : NetLcdLine} {i : LcdIn}
    (h : WyIn en wy b e0 l) (hon : l.on = true) (hi : i.1 = true) (hm : LineMoves l i l')
    (hlt : l.blocks.h.val + 2 < e0 + 8)
    (h1 : Timed l.blocks.line.ly l.blocks.h.val i.2.2.1.1)
    (h2 : Timed l.blocks.line.ly (l.blocks.h.val + 1) i.2.2.1.2)
    (hw : l.blocks.h.val % 8 = 3 → l'.blocks.pipe.wy = wy ∧ winOn i.2.2.1.1.lcdc = en ∧
      i.2.2.1.2.cpu_wr_sync = false) : WyIn en wy b e0 l' := by
  obtain ⟨g1, g2⟩ := h.edges k hon hi hm h1 h2 hw
  obtain ⟨-, -, m3⟩ := hm
  obtain ⟨b1, b2, b3, b4⟩ := h.began
  have hhi := h.hi
  have hlo := h.lo
  have hodd := h.odd
  simp only [hon, hi, Bool.and_self, ↓reduceIte] at m3
  rw [ite_eq_right (by omega)] at m3
  obtain ⟨c1, c2⟩ := m3
  have e : l'.blocks.h.val - 1 = l.blocks.h.val + 1 := by omega
  exact ⟨by omega, by omega, by omega, by rw [c2]; exact h.ly, by rw [c2, e]; exact g1,
    by rw [c2, e]; exact g2, by rw [c2]; exact h.none, by omega⟩

/-- The M-cycle's last dot, the LCD on after it. -/
theorem WyIn.last (k : KaniWyEdge) {en wy b e0} {l l' : NetLcdLine} {i : LcdIn}
    (h : WyIn en wy b e0 l) (hon : l.on = true) (hi : i.1 = true) (hm : LineMoves l i l')
    (hlt : l.blocks.h.val = e0 + 7)
    (h1 : Timed l.blocks.line.ly l.blocks.h.val i.2.2.1.1)
    (h2 : Timed l.blocks.line.ly (l.blocks.h.val + 1) i.2.2.1.2) :
    WyL l' ∧ l'.blocks.pipe.wy_latch = latchedN en wy l' b := by
  obtain ⟨b1, b2, b3, b4⟩ := h.began
  obtain ⟨g1, g2⟩ := h.edges k hon hi hm h1 h2 (fun c => by omega)
  obtain ⟨-, m2, m3⟩ := hm
  have hlo := h.lo
  have hhi := h.hi
  have hodd := h.odd
  have hly := h.ly
  simp only [hon, hi, Bool.and_self, ↓reduceIte] at m3
  have hr : l'.blocks.pipe.wy_latch = (decide (l.blocks.line.ly.val < 144) &&
      (b || lineHit en wy l.blocks.line.ly)) := by
    have hm1 : mode1At l.blocks.line.ly (l.blocks.h.val + 1) =
        decide (144 ≤ l.blocks.line.ly.val) := by
      simp only [mode1At]; rw [ite_eq_right (by omega)]
    by_cases c : l.blocks.line.ly.val < 144
    · have := g2 (by rw [hm1]; simpa using c)
      rw [this, ite_eq_left (by omega)]; simp [c]
    · rw [g1.latch.1 (by rw [hm1]; simpa using c)]; simp [c]
  simp only [WyL, m2.trans hi, ↓reduceIte, latchedN]
  split_ifs at m3 with c
  · obtain ⟨c1, c2⟩ := m3
    rw [c] at g1
    have hn : (nextLy l.blocks.line.ly).val =
        if l.blocks.line.ly.val < 153 then l.blocks.line.ly.val + 1 else 0 := by
      split_ifs with q
      · exact nextLy_val q
      · simp [nextLy, q]
    refine ⟨?_, ?_⟩
    · rw [c1, c2]
      refine ⟨by omega, by omega, by omega, ?_, by simpa using g1.wrap hly⟩
      rw [hn]; split_ifs <;> omega
    · rw [ite_eq_left c1, hr, c2, hn]
      by_cases q : l.blocks.line.ly.val < 144
      · have q' : l.blocks.line.ly.val < 153 := by omega
        have q2 : l.blocks.line.ly.val + 1 ≤ 144 := by omega
        have q3 : (wy = l.blocks.line.ly) ↔ wy.val = l.blocks.line.ly.val := UScalar.eq_equiv _ _
        simp [q, q', q2, lineHit, q3]
      · have : ¬ (1 ≤ (if l.blocks.line.ly.val < 153 then l.blocks.line.ly.val + 1 else 0) ∧
            (if l.blocks.line.ly.val < 153 then l.blocks.line.ly.val + 1 else 0) ≤ 144) := by
          split_ifs <;> omega
        simp [q, this]
  · obtain ⟨c1, c2⟩ := m3
    refine ⟨?_, ?_⟩
    · rw [c1, c2]
      exact ⟨by omega, by omega, by omega, hly, by
        rwa [show l.blocks.h.val + 2 - 1 = l.blocks.h.val + 1 by omega]⟩
    · rw [ite_eq_right (by omega), hr, c2]

/-- A dot under the reset: none matched, and the line at its start if the LCD is
on after it. -/
theorem WyL.off_dot (k : KaniWyReset) {l l' : NetLcdLine} {i : LcdIn}
    (hoff : (i.1 && l.on) = false) (hm : LineMoves l i l')
    (h2 : i.1 = true → Timed 0#u8 0 i.2.2.1.2) :
    WyL l' ∧ l'.blocks.pipe.wy_latch = false := by
  obtain ⟨m1, m2, m3⟩ := hm
  simp only [hoff, Bool.not_false, Bool.false_eq_true, ↓reduceIte] at m1 m3
  obtain ⟨c1, c2, c3⟩ := wy_reset_dot k m1
  refine ⟨?_, c2⟩
  unfold WyL
  split_ifs with c
  · obtain ⟨b1, b2⟩ := m3
    have ht := h2 (m2 ▸ c)
    rw [b1, b2]
    refine ⟨by omega, by omega, by omega, by simp, c3.hard, fun _ => ⟨c1, c2⟩, ?_, ?_, ?_, ?_⟩
    · rw [c3.hclk, ht.hclk]; rfl
    · rw [c3.mode1, ht.mode1]; rfl
    · rw [c3.ly, ht.ly]; rfl
    · rw [c1, c2]; exact ⟨fun _ => rfl, fun _ h => by cases h⟩
  · exact ⟨c1, c2⟩

/-! ### An M-cycle's -/

theorem freeEdge_timed (o l a e) (hon : l.on = true) :
    Timed l.blocks.line.ly (l.blocks.h.val + (e : Nat)) (freeEdge o l a e) :=
  ⟨by simp [freeEdge, hon], by simp [freeEdge, hon], by simp [freeEdge, hon]⟩

theorem freeEdge_timed_off (o l a e) (hoff : l.on = false) :
    Timed 0#u8 0 (freeEdge o l a e) :=
  ⟨by simp [freeEdge, hoff, hclkAt], by simp [freeEdge, hoff, mode1At],
    by simp [freeEdge, hoff, lyAt]⟩

theorem winOn_or (x : U8) : winOn (x ||| 128#u8) = winOn x := by
  have : (x ||| 128#u8) &&& 32#u8 = x &&& 32#u8 := by
    apply U8.bv_eq_imp_eq
    simp only [UScalar.bv_and, UScalar.bv_or]
    show (x.bv ||| 128#8) &&& 32#8 = x.bv &&& 32#8
    rw [BitVec.and_comm, BitVec.and_or_distrib_left, BitVec.and_comm]
    simp
  simp [winOn, this]

theorem freeEdge_win (o l a e) (hon : l.on = true) :
    winOn (freeEdge o l a e).lcdc = winOn l.blocks.regs.lcdc := by
  simp [freeEdge, hon, winOn_or]

/-- A write to VRAM leaves the line's place. -/
theorem netVW_place {l l' : NetLcdLine} {x : McIn} {w} (h : netVW l x w = ok l') :
    l'.blocks.h = l.blocks.h ∧ l'.blocks.line.ly = l.blocks.line.ly := by
  cases w with
  | none => cases Result.ok_injective h; exact ⟨rfl, rfl⟩
  | some w =>
    unfold netVW netVramWriteS at h
    obtain ⟨b, -, h⟩ := bind_eq_ok h
    cases Result.ok_injective h
    cases b <;> exact ⟨rfl, rfl⟩

/-- The M-cycle's four dots follow the match, the inputs those of a line `m` at
the same place, whose registers hold WY and LCDC's window bit over them: `l`, or
`l` before a write with the LCD off. -/
theorem netM_wy (k : KaniWyEdge) (kr : KaniWyReset) {en wy} {l m l' : NetLcdLine} {x : McIn} {os}
    {o : Option sm83.relation.Access} {a : Ahead} (h : WyL l) (hal : Aligned l)
    (hr : l.on = true → Ready .wy o wy l.blocks.pipe)
    (hf : ∀ d : Fin 4, (x.dots d).2.1 = freeAt o m a d) (hon : m.on = l.on)
    (hh : m.blocks.h = l.blocks.h) (hly : m.blocks.line.ly = l.blocks.line.ly)
    (hw : l.on = true → winOn m.blocks.regs.lcdc = en)
    (hn : netM l x = ok (os, l')) :
    WyL l' ∧ (l'.on = true → l'.blocks.pipe.wy_latch =
      if l.on = true then latchedN en wy l' l.blocks.pipe.wy_latch else false) := by
  unfold netM mDotsN at hn
  simp only [iterate] at hn
  obtain ⟨⟨o0, l0⟩, h0, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨os1, l1'⟩, hn1, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨o1, l1⟩, h1, hn1⟩ := bind_eq_ok hn1
  obtain ⟨⟨os2, l2'⟩, hn2, hn1⟩ := bind_eq_ok hn1
  obtain ⟨⟨o2, l2⟩, h2, hn2⟩ := bind_eq_ok hn2
  obtain ⟨⟨os3, l3'⟩, hn3, hn2⟩ := bind_eq_ok hn2
  obtain ⟨⟨o3, l3⟩, h3, hn3⟩ := bind_eq_ok hn3
  simp only [bind_ok] at hn3
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn3)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn2)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn1)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  have m0 := netDDotR_moves h0
  have m1 := netDDotR_moves h1
  have m2 := netDDotR_moves h2
  have m3 := netDDotR_moves h3
  cases c : l.on
  · -- Off, so the three dots before the write lands, and the last under the reset.
    obtain ⟨g1, g2⟩ := WyL.off_dot kr (l := l2) (by rw [m2.2.1, c]; simp) m3 fun _ => by
      simp only [hf]
      exact freeEdge_timed_off _ _ _ _ (hon.trans c)
    exact ⟨g1, fun _ => by simp [g2]⟩
  · have h8 := hal c
    have hr := hr c
    rw [c] at hon
    have T : ∀ d : Fin 4, ∀ z : Int, z = l.blocks.h.val + 2 * (d.val : Int) →
        Timed l.blocks.line.ly z (x.dots d).2.1.1 ∧
          Timed l.blocks.line.ly (z + 1) (x.dots d).2.1.2 := fun d z hz => by
      have t0 := freeEdge_timed o m a (2 * d.val) hon
      have t1 := freeEdge_timed o m a (2 * d.val + 1) hon
      rw [hh, hly] at t0 t1
      rw [hf d, hz]
      have z0 : l.blocks.h.val + ((2 * d.val : Nat) : Int) =
          l.blocks.h.val + 2 * (d.val : Int) := by push_cast; ring
      have z1 : l.blocks.h.val + ((2 * d.val + 1 : Nat) : Int) =
          l.blocks.h.val + 2 * (d.val : Int) + 1 := by push_cast; ring
      exact ⟨z0 ▸ t0, z1 ▸ t1⟩
    have h' := h.cycle c h8 en wy
    have hrange := h'.hi
    simp only [LineMoves, c, Bool.and_self, ↓reduceIte] at m0
    have m0' : LineMoves l (l.on, x.dots 0) l0 := netDDotR_moves h0
    obtain ⟨-, n0, m0⟩ := m0
    rw [ite_eq_right (by omega)] at m0
    have m1' := m1
    simp only [LineMoves, n0, c, Bool.and_self, ↓reduceIte] at m1
    obtain ⟨-, n1, m1⟩ := m1
    rw [ite_eq_right (by omega)] at m1
    have m2' := m2
    simp only [LineMoves, n1, c, Bool.and_self, ↓reduceIte] at m2
    obtain ⟨-, n2, m2⟩ := m2
    rw [ite_eq_right (by omega)] at m2
    have g0 := hr.step (netDDotR_pipe h0) (by simp only [hf]; exact freeAt_bus o m a 0)
    have g1 := Going.step (d := 1) (by omega) g0 hr.writes (netDDotR_pipe h1)
      (by simp only [hf]; exact freeAt_bus o m a 1)
    have a0 : l0.blocks.h.val = l.blocks.h.val + 2 := m0.1
    have b0 : l0.blocks.line.ly = l.blocks.line.ly := m0.2
    have a1 : l1.blocks.h.val = l.blocks.h.val + 4 := by have := m1.1; omega
    have b1 : l1.blocks.line.ly = l.blocks.line.ly := m1.2.trans b0
    have a2 : l2.blocks.h.val = l.blocks.h.val + 6 := by have := m2.1; omega
    have b2 : l2.blocks.line.ly = l.blocks.line.ly := m2.2.trans b1
    obtain ⟨t0, t0'⟩ := T 0 l.blocks.h.val (by simp)
    obtain ⟨t1, t1'⟩ := T 1 l0.blocks.h.val a0
    obtain ⟨t2, t2'⟩ := T 2 l1.blocks.h.val a1
    obtain ⟨t3, t3'⟩ := T 3 l2.blocks.h.val a2
    have w0 := h'.dot k c c m0' (by omega) t0 t0' (fun q => by omega)
    have w1 := w0.dot k n0 c m1' (by omega) (b0 ▸ t1) (b0 ▸ t1')
      (fun _ => ⟨g1.latch, by simp only [hf]; exact (freeEdge_win _ _ _ _ hon).trans (hw c), by
        simp only [hf]
        exact Bool.eq_false_iff.mpr fun hc => by
          have := ((busAt_strobe o (aheadAddr a) _).1 hc).1
          omega⟩)
    have w2 := w1.dot k n1 c m2' (by omega) (b1 ▸ t2) (b1 ▸ t2') (fun q => by omega)
    cases b : x.lcd.getD l.on
    · obtain ⟨u1, u2⟩ := WyL.off_dot kr (l := l2) (by simp [b]) m3 fun hc => by
        simp only [b] at hc; cases hc
      exact ⟨u1, fun hc => by rw [m3.2.1, b] at hc; cases hc⟩
    · obtain ⟨u1, u2⟩ := w2.last k n2 b m3 (by omega) (b2 ▸ t3) (b2 ▸ t3')
      exact ⟨u1, fun _ => by simpa using u2⟩

/-- A write leaves the pipeline's match, and the line's place. -/
theorem netRegW_wy (l : NetLcdLine) (w : Option (U16 × U8)) :
    (netRegW l w).on = l.on ∧ (netRegW l w).blocks.h = l.blocks.h ∧
      (netRegW l w).blocks.line.ly = l.blocks.line.ly ∧
      (netRegW l w).blocks.pipe.sary = l.blocks.pipe.sary ∧
      (netRegW l w).blocks.pipe.wy_latch = l.blocks.pipe.wy_latch ∧
      (netRegW l w).blocks.pipe.inputs = l.blocks.pipe.inputs := by
  rcases w with _ | ⟨a, v⟩
  · exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩
  · simp only [netRegW, netHeld]
    split_ifs <;> exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem WyL.regW {l} (w) (h : WyL l) : WyL (netRegW l w) := by
  obtain ⟨a, b, c, d, e, f⟩ := netRegW_wy l w
  unfold WyL at h ⊢
  rw [a, b, c, d, e]
  split_ifs at h ⊢
  · obtain ⟨h1, h2, h3, h4, h5⟩ := h
    exact ⟨h1, h2, h3, h4, ⟨by rw [f]; exact h5.hard, by rw [f, d, e]; exact h5.reset,
      by rw [f]; exact h5.hclk, by rw [f]; exact h5.mode1, by rw [f]; exact h5.lyIn,
      by rw [d, e]; exact h5.latch⟩⟩
  · exact h

/-- The line's M-cycle on the access `o`'s bus follows the WY match: nothing is
asked of ceres's side, nor of the writes. The match it ends with is the one it
began with, or the line's, by the registers the M-cycle ran on. -/
theorem netSVF_wy (k : KaniWyEdge) (kr : KaniWyReset) {l l' : NetLcdLine × U8} {x : AccF}
    {o : Option sm83.relation.Access} {o' : CpuOut} {p} (h : WyL l.1) (hal : Aligned l.1)
    (hr : Ready .wy o l.1.blocks.regs.wy l.1.blocks.pipe)
    (hx : (x l.1 (aheadOf o')).1.1.free = freeAt o l.1 (aheadOf o'))
    (hn : netSVF l (x, aheadOf o') = ok (p, l')) :
    WyL l'.1 ∧ (l'.1.on = true → l'.1.blocks.pipe.wy_latch =
      if l.1.on = true then latchedN (winOn l.1.blocks.regs.lcdc) l.1.blocks.regs.wy l'.1
        l.1.blocks.pipe.wy_latch else false) := by
  have hx' : (dmaVramN l.1 (x l.1 (aheadOf o'))).1.free = freeAt o l.1 (aheadOf o') := by
    rw [← hx]; unfold dmaVramN; split <;> rfl
  unfold netSVF netSVD netSV at hn
  simp only at hn
  generalize dmaVramN l.1 (x l.1 (aheadOf o')) = y at hn hx'
  obtain ⟨l0, h0, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨o1, l1⟩, h1, hn⟩ := bind_eq_ok hn
  obtain ⟨_, -, hn⟩ := bind_eq_ok hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  unfold netS at h1
  obtain ⟨⟨o2, l2⟩, h2, h1⟩ := bind_eq_ok h1
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h1)
  unfold netMR at h2
  obtain ⟨⟨os, l3⟩, h3, h2⟩ := bind_eq_ok h2
  have hl3 : l3 = l2 := by
    simp only at h2
    split at h2
    · exact (Prod.mk.inj (Result.ok_injective h2)).2
    · obtain ⟨_, -, h2⟩ := bind_eq_ok h2
      exact (Prod.mk.inj (Result.ok_injective h2)).2
  subst hl3
  obtain ⟨e0, r0, n0⟩ := netVW_pipe h0
  obtain ⟨e1, e2⟩ := netVW_place h0
  have hm0 : WyL l0 := by
    unfold WyL at h ⊢
    rw [e0, n0, e1, e2]; exact h
  cases c : l.1.on
  · -- Off: no match before or after, whatever the registers.
    have c0 : l0.on = false := n0.trans c
    simp only [netPre, netPost, c0, Bool.false_eq_true, ↓reduceIte] at h3 ⊢
    obtain ⟨f1, f2, f3, f4, f5, -⟩ := netRegW_wy l0 (aheadOf o').regWrite
    obtain ⟨g1, g2⟩ := netM_wy (en := false) (wy := 0#u8) (m := l.1) (o := o) (a := aheadOf o')
      k kr (hm0.regW _) (fun e => by rw [f1, c0] at e; cases e)
      (fun e => by rw [f1, c0] at e; cases e) (fun d => by simp only [mcN, hx'])
      (by rw [f1, n0]) (by rw [f2, e1]) (by rw [f3, e2])
      (fun e => by rw [f1, c0] at e; cases e) h3
    refine ⟨g1, fun hc => ?_⟩
    simpa [f1, c0] using g2 hc
  · have c0 : l0.on = true := n0.trans c
    simp only [netPre, netPost, c0, ↓reduceIte] at h3 ⊢
    obtain ⟨g1, g2⟩ := netM_wy (m := l.1) (o := o) (a := aheadOf o') k kr hm0
      (fun _ => by rw [e1]; exact hal c) (fun _ => by rw [e0]; exact hr)
      (fun d => by simp only [mcN, hx']) n0.symm e1.symm (by rw [e2]) (fun _ => rfl) h3
    obtain ⟨f1, f2, f3, -, f5, -⟩ := netRegW_wy l3 (aheadOf o').regWrite
    refine ⟨g1.regW _, fun hc => ?_⟩
    rw [f5, g2 (f1 ▸ hc), ite_eq_left c0, e0]
    simp only [latchedN, f2, f3]

end ceres_core.sketch.dmg.line
