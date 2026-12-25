import Sketch.DmgLatchRegs
open Aeneas Aeneas.Std Result ControlFlow

/-!
# The window's WY match, the netlist's

SARY takes the match of WY and LY as hclk rises, and REJO holds it for the
frame, reset by VBlank's mode 1. With WY and LCDC's window bit held, both follow
from the line and its half dot (`WyAt`): on a visible line, from its `-4`, SARY
is whether the line is WY's and REJO whether WY is not past it, with the window
on. One claim of Kani's on an edge of any pipeline (`KaniWyEdge`) and the line's
timing (`lyAt`, `hclkAt`, `mode1At`) give it in mode 3 and out of it alike.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline EdgeInputs)
open ppu.display.background.relation.rest (Free)
set_option autoImplicit false

/-- SARY and REJO after the edge `e` (`-8` to `904`) of the line `ly`, with the
window's bit `en` and WY `wy`. On line 0 before its 4, as after the LCD is
turned on, they may not have it yet. -/
def WyAt (en : Bool) (wy ly : Nat) (e : Int) (sary rejo : Bool) : Prop :=
  (ly = 0 → (sary = true → en = true ∧ wy = 0) ∧ (rejo = true → en = true ∧ wy = 0) ∧
    (4 ≤ e → sary = (en && decide (wy = 0)) ∧ rejo = (en && decide (wy = 0)))) ∧
  (1 ≤ ly → ly ≤ 143 → e < -4 →
    sary = (en && decide (wy = ly - 1)) ∧ rejo = (en && decide (wy ≤ ly - 1))) ∧
  (1 ≤ ly → ly ≤ 143 → -4 ≤ e →
    sary = (en && decide (wy = ly)) ∧ rejo = (en && decide (wy ≤ ly))) ∧
  (144 ≤ ly → (145 ≤ ly ∨ -4 ≤ e) → rejo = false) ∧
  (ly = 153 → 12 ≤ e → sary = (en && decide (wy = 0)))

/-- What the edge `e + 1` makes of them (`wy_edge_agrees`), LY and mode 1 as the
line's timing has them. -/
theorem WyAt.edge {en : Bool} {wy ly : Nat} {e : Int} {s r : Bool} (h : WyAt en wy ly e s r)
    (hlo : -8 ≤ e) (hly : ly ≤ 153) {s' r' : Bool} {l : Nat}
    (hl : l = if ly = 153 ∧ 4 ≤ e then 0 else ly)
    (hs : s' = if e % 8 = 3 then (en && decide (wy = l)) else s)
    (hr : r' = (!(if e + 1 < -4 then decide (145 ≤ ly ∨ ly = 0) else decide (144 ≤ ly)) &&
      ((!(if e < -4 then decide (145 ≤ ly ∨ ly = 0) else decide (144 ≤ ly)) && (r || s)) || s'))) :
    WyAt en wy ly (e + 1) s' r' := by
  obtain ⟨h0, h1, h2, h3, h4⟩ := h
  refine ⟨fun hz => ?_, fun a b c => ?_, fun a b c => ?_, fun a c => ?_, fun a c => ?_⟩
  · obtain ⟨g1, g2, g3⟩ := h0 hz
    subst hz
    have hl0 : l = 0 := by rw [hl]; split_ifs <;> rfl
    subst hl0
    refine ⟨?_, ?_, fun h4e => ?_⟩
    · rw [hs]; split_ifs
      · simp
      · exact g1
    · intro hrt
      rw [hr] at hrt
      simp only [Bool.and_eq_true, Bool.or_eq_true] at hrt
      rcases hrt.2 with ⟨-, k | k⟩ | k
      · exact g2 k
      · exact g1 k
      · rw [hs] at k
        split_ifs at k
        · simpa using k
        · exact g1 k
    · have hs2 : s' = (en && decide (wy = 0)) := by
        rw [hs]; split_ifs with k
        · rfl
        · exact (g3 (by omega)).1
      refine ⟨hs2, ?_⟩
      rw [hr, hs2]
      cases hq : (en && decide (wy = 0))
      · have hn : ¬ (en = true ∧ wy = 0) := by simpa using hq
        have e1 : r = false := by simpa using fun k => hn (g2 k)
        have e2 : s = false := by simpa using fun k => hn (g1 k)
        simp [e1, e2]
      · have : ¬ (e + 1 < -4) := by omega
        simp [this]
  · obtain ⟨g1, g2⟩ := h1 a b (by omega)
    have hs2 : s' = s := by rw [hs, ite_eq_right (by omega)]
    refine ⟨hs2.trans g1, ?_⟩
    rw [hr, hs2, g1, g2, ite_eq_left c, ite_eq_left (by omega)]
    have : ¬ (145 ≤ ly ∨ ly = 0) := by omega
    cases en <;> simp [this]
    omega
  · have hl2 : l = ly := by rw [hl, ite_eq_right (by omega)]
    subst hl2
    have hm : ¬ (e + 1 < -4) := by omega
    have hn : ¬ (144 ≤ l) := by omega
    by_cases k : e < -4
    · obtain ⟨g1, g2⟩ := h1 a b k
      have hs2 : s' = (en && decide (wy = l)) := by rw [hs, ite_eq_left (by omega)]
      refine ⟨hs2, ?_⟩
      have ho : ¬ (145 ≤ l ∨ l = 0) := by omega
      rw [hr, hs2, g1, g2, ite_eq_right hm, ite_eq_left k]
      cases en
      · simp
      · simp only [hn, ho, decide_false, Bool.not_false, Bool.true_and, ← Bool.decide_or]
        exact decide_eq_decide.mpr (by omega)
    · obtain ⟨g1, g2⟩ := h2 a b (by omega)
      have hs2 : s' = (en && decide (wy = l)) := by
        rw [hs]; split_ifs
        · rfl
        · exact g1
      refine ⟨hs2, ?_⟩
      rw [hr, hs2, g1, g2, ite_eq_right hm, ite_eq_right k]
      cases en <;> simp [hn]
      omega
  · rw [hr]
    by_cases k : e + 1 < -4
    · have : 145 ≤ ly ∨ ly = 0 := by omega
      rw [ite_eq_left k]; simp [this]
    · rw [ite_eq_right k]; simp [a]
  · rw [hs]
    split_ifs with k
    · rw [hl, ite_eq_left ⟨a, by omega⟩]
    · exact h4 a (by omega)

/-- Past a line's last edge, the next line's `-8`. -/
theorem WyAt.wrap {en : Bool} {wy ly : Nat} {s r : Bool} (h : WyAt en wy ly 904 s r)
    (hly : ly ≤ 153) : WyAt en wy (if ly < 153 then ly + 1 else 0) (-8) s r := by
  obtain ⟨h0, h1, h2, h3, h4⟩ := h
  by_cases a : ly < 153
  · rw [ite_eq_left a]
    refine ⟨by omega, fun _ b _ => ?_, by omega, fun b c => ?_, by omega⟩
    · rcases Nat.eq_zero_or_pos ly with z | z
      · subst z
        simpa using (h0 rfl).2.2 (by omega)
      · simpa using h2 z (by omega) (by omega)
    · exact h3 (by omega) (Or.inr (by omega))
  · have z : ly = 153 := by omega
    rw [ite_eq_right a]
    have g := h4 z (by omega)
    have g' := h3 (by omega) (Or.inr (by omega))
    exact ⟨fun _ => ⟨by rw [g]; simp, by rw [g']; simp, by omega⟩, by omega, by omega, by omega,
      by omega⟩

/-- As the PPU's reset leaves them, line 0 at its `0`. -/
theorem WyAt.reset (en : Bool) (wy : Nat) : WyAt en wy 0 0 false false :=
  ⟨fun _ => ⟨by simp, by simp, by omega⟩, by omega, by omega, by omega, by omega⟩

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
and REJO as `WyAt` has them. -/
structure WyPipe (en : Bool) (wy ly : U8) (e : Int) (p : NetPipeline) : Prop where
  hard : p.inputs.hard_reset = false
  reset : p.inputs.ppu_reset = true → p.sary = false ∧ p.wy_latch = false
  hclk : p.inputs.hclk = hclkAt e
  mode1 : p.inputs.mode1 = mode1At ly e
  lyIn : p.inputs.ly = lyAt ly e
  wyAt : WyAt en wy.val ly.val e p.sary p.wy_latch

/-- The free inputs of the line's edge `h`. -/
structure Timed (ly : U8) (h : Int) (f : Free) : Prop where
  hclk : f.hclk = hclkAt h
  mode1 : f.mode1 = mode1At ly h
  ly : f.ly = lyAt ly h

theorem WyPipe.edge (k : KaniWyEdge) {en wy ly e p p' i} {f : Free}
    (h : WyPipe en wy ly e p) (hlo : -8 ≤ e) (hhi : e < 904) (hly : ly.val ≤ 153)
    (hf : Fed false f i) (ht : Timed ly (e + 1) f)
    (hw : e % 8 = 3 → p.wy = wy ∧ (p.inputs.lcdc &&& 32#u8 != 0#u8) = en ∧
      f.cpu_wr_sync = false)
    (he : NetPipeline.edge p i = ok p') : WyPipe en wy ly (e + 1) p' := by
  have hi := edge_inputs he
  have rise : (p.inputs.hclk = false ∧ i.hclk = true) ↔ e % 8 = 3 := by
    rw [h.hclk, hf.hclk, ht.hclk]
    simp only [hclkAt, decide_eq_false_iff_not, decide_eq_true_eq]
    omega
  obtain ⟨s1, s2⟩ := wy_edge_of k he hf.reset hf.hard h.hard h.reset
    (fun a b => by rw [hf.strobe]; exact (hw (rise.1 ⟨a, b⟩)).2.2)
  refine ⟨by rw [hi]; exact hf.hard, fun hc => ?_, by rw [hi, hf.hclk, ht.hclk],
    by rw [hi, hf.mode1, ht.mode1], by rw [hi, hf.ly, ht.ly], ?_⟩
  · rw [hi, hf.reset] at hc; cases hc
  · refine h.wyAt.edge hlo hly rfl ?_ ?_
    · rw [s1]
      by_cases c : e % 8 = 3
      · obtain ⟨w1, w2, -⟩ := hw c
        rw [ite_eq_left (rise.2 c), ite_eq_left c, w1, w2, h.lyIn]
        congr 1
        apply decide_eq_decide.mpr
        rw [UScalar.eq_equiv]
        unfold lyAt
        rw [ite_eq_right (by omega)]
        split_ifs <;> simp_all
      · rw [ite_eq_right (fun x => c (rise.1 x)), ite_eq_right c]
    · rw [s2, hf.mode1, ht.mode1, h.mode1]
      have z : (ly = 0#u8) ↔ ly.val = 0 := by rw [UScalar.eq_equiv]; rfl
      simp only [mode1At]

theorem WyPipe.xs {en wy ly e p} (h : WyPipe en wy ly e p) (xs) :
    WyPipe en wy ly e { p with xs := xs } := ⟨h.1, h.2, h.3, h.4, h.5, h.6⟩

/-- A dot's two edges, from `h`: WY's latch is the register as it is over, the
strobe down in its second edge, where hclk may rise. -/
theorem WyPipe.dot (k : KaniWyEdge) {en wy ly} {h : Int} {p p'} {f : Free × Free}
    (hp : WyPipe en wy ly (h - 1) p) (hlo : -7 ≤ h) (hhi : h < 904) (hodd : h % 2 = 1)
    (hly : ly.val ≤ 153) (hs : PipeStepR false p f p') (h1 : Timed ly h f.1)
    (h2 : Timed ly (h + 1) f.2)
    (hw : h % 8 = 3 → p'.wy = wy ∧ (f.1.lcdc &&& 32#u8 != 0#u8) = en ∧
      f.2.cpu_wr_sync = false) : WyPipe en wy ly (h + 1) p' := by
  obtain ⟨e1, e2, p1, p2, xs, xs', a1, a2, rfl, b1, b2⟩ := hs
  have g1 := hp.edge k (by omega) (by omega) hly b1 (by simpa using h1) (fun c => by omega) a1
  rw [show h - 1 + 1 = h by omega] at g1
  have i1 := edge_inputs a1
  refine ((g1.xs xs).edge k (by omega) hhi hly b2 h2 (fun c => ?_) a2).xs xs'
  obtain ⟨w1, w2, w3⟩ := hw c
  refine ⟨?_, by simp only [i1, b1.lcdc]; exact w2, w3⟩
  have := edge_latch .wy (by simp only [i1]; exact b1.hard) b2.hard
    (fun hc => by rw [b2.strobe, w3] at hc; cases hc) a2
  rw [b2.strobe, w3] at this
  simp only [Bool.false_eq_true, false_and, ↓reduceIte, RegLatch.get] at this
  exact this.symm.trans w1

/-- Under the reset, a dot leaves neither. -/
theorem wy_reset_dot (k : KaniWyReset) {p p'} {f : Free × Free} (hs : PipeStepR true p f p') :
    p'.sary = false ∧ p'.wy_latch = false ∧ Fed true f.2 p'.inputs := by
  obtain ⟨e1, e2, p1, p2, xs, xs', a1, a2, rfl, b1, b2⟩ := hs
  obtain ⟨c1, c2⟩ := wy_reset_of k a2 b2.reset
  exact ⟨c1, c2, by simpa only [edge_inputs a2] using b2⟩

/-- Past the line's last edge, the next line's pipeline. -/
theorem WyPipe.wrap {en wy ly p} (h : WyPipe en wy ly 904 p) (hly : ly.val ≤ 153) :
    WyPipe en wy (nextLy ly) (-8) p := by
  have hn : (nextLy ly).val = if ly.val < 153 then ly.val + 1 else 0 := by
    split_ifs with c
    · exact nextLy_val c
    · simp [nextLy, c]
  refine ⟨h.hard, h.reset, h.hclk, ?_, ?_, ?_⟩
  · rw [h.mode1]
    have z : ∀ x : U8, (x = 0#u8) ↔ x.val = 0 := fun x => by rw [UScalar.eq_equiv]; rfl
    simp only [mode1At]
    rw [ite_eq_right (by omega), ite_eq_left (by omega)]
    apply decide_eq_decide.mpr
    split_ifs at hn <;> omega
  · rw [h.lyIn]; simp [lyAt]
  · rw [hn]; exact h.wyAt.wrap hly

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

/-- At a dot's start: with the LCD on, the pipeline's WY match as the line's place
has it (`WyPipe`); off, none. -/
def WyL (en : Bool) (wy : U8) (l : NetLcdLine) : Prop :=
  if l.on = true then
    -7 ≤ l.blocks.h.val ∧ l.blocks.h.val < 904 ∧ l.blocks.h.val % 2 = 1 ∧
      l.blocks.line.ly.val ≤ 153 ∧
      WyPipe en wy l.blocks.line.ly (l.blocks.h.val - 1) l.blocks.pipe
  else l.blocks.pipe.sary = false ∧ l.blocks.pipe.wy_latch = false

/-- A dot with the LCD on, on the line's timing. -/
theorem WyL.dot (k : KaniWyEdge) {en wy} {l l' : NetLcdLine} {i : LcdIn} (h : WyL en wy l)
    (hon : l.on = true) (hi : i.1 = true) (hm : LineMoves l i l')
    (h1 : Timed l.blocks.line.ly l.blocks.h.val i.2.2.1.1)
    (h2 : Timed l.blocks.line.ly (l.blocks.h.val + 1) i.2.2.1.2)
    (hw : l.blocks.h.val % 8 = 3 → l'.blocks.pipe.wy = wy ∧ winOn i.2.2.1.1.lcdc = en ∧
      i.2.2.1.2.cpu_wr_sync = false) : WyL en wy l' := by
  obtain ⟨m1, m2, m3⟩ := hm
  simp only [WyL, hon, ↓reduceIte] at h
  obtain ⟨a1, a2, a3, a4, a5⟩ := h
  simp only [hon, hi, Bool.and_self, Bool.not_true, ↓reduceIte] at m1 m2 m3
  have hp := a5.dot k a1 a2 a3 a4 m1 h1 h2 hw
  simp only [WyL, m2, ↓reduceIte]
  split_ifs at m3 with c
  · obtain ⟨b1, b2⟩ := m3
    rw [b1, b2]
    rw [c] at hp
    refine ⟨by omega, by omega, by omega, ?_, by simpa using hp.wrap a4⟩
    unfold nextLy
    split_ifs
    · show (BitVec.ofNat 8 _).toNat ≤ 153
      rw [BitVec.toNat_ofNat]; omega
    · simp
  · obtain ⟨b1, b2⟩ := m3
    rw [b1, b2]
    exact ⟨by omega, by omega, by omega, a4, by
      rwa [show l.blocks.h.val + 2 - 1 = l.blocks.h.val + 1 by omega]⟩

/-- A dot under the reset: none matched, and the line at its start if the LCD is
on after it. -/
theorem WyL.off_dot (k : KaniWyReset) (en wy) {l l' : NetLcdLine} {i : LcdIn}
    (hoff : (i.1 && l.on) = false) (hm : LineMoves l i l')
    (h2 : i.1 = true → Timed 0#u8 0 i.2.2.1.2) : WyL en wy l' := by
  obtain ⟨m1, m2, m3⟩ := hm
  simp only [hoff, Bool.not_false, Bool.false_eq_true, ↓reduceIte] at m1 m3
  obtain ⟨c1, c2, c3⟩ := wy_reset_dot k m1
  unfold WyL
  split_ifs with c
  · obtain ⟨b1, b2⟩ := m3
    have ht := h2 (m2 ▸ c)
    rw [b1, b2]
    refine ⟨by omega, by omega, by omega, by simp, c3.hard, fun _ => ⟨c1, c2⟩, ?_, ?_, ?_, ?_⟩
    · rw [c3.hclk, ht.hclk]; rfl
    · rw [c3.mode1, ht.mode1]; rfl
    · rw [c3.ly, ht.ly]; rfl
    · rw [c1, c2]; exact WyAt.reset en _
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

/-- The M-cycle's four dots keep the match, the inputs those of a line `m` at the
same place: `l`, or `l` before a write with the LCD off. -/
theorem netM_wy (k : KaniWyEdge) (kr : KaniWyReset) {en wy} {l m l' : NetLcdLine} {x : McIn} {os}
    {o : Option sm83.relation.Access} {a : Ahead} (h : WyL en wy l) (hal : Aligned l)
    (hr : l.on = true → Ready .wy o wy l.blocks.pipe)
    (hf : ∀ d : Fin 4, (x.dots d).2.1 = freeAt o m a d) (hon : m.on = l.on)
    (hh : m.blocks.h = l.blocks.h) (hly : m.blocks.line.ly = l.blocks.line.ly)
    (hw : l.on = true → winOn m.blocks.regs.lcdc = en)
    (hn : netM l x = ok (os, l')) : WyL en wy l' := by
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
    refine WyL.off_dot kr en wy (l := l2) ?_ m3 fun _ => ?_
    · rw [m2.2.1, c]; simp
    · simp only [hf]
      exact freeEdge_timed_off _ _ _ _ (hon.trans c)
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
    have hrange : l.blocks.h.val < 904 := by
      simp only [WyL, c, ↓reduceIte] at h; exact h.2.1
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
    have w0 := h.dot k c c m0' t0 t0' (fun q => by omega)
    have w1 := w0.dot k n0 c m1' (b0 ▸ t1) (b0 ▸ t1')
      (fun _ => ⟨g1.latch, by simp only [hf]; exact (freeEdge_win _ _ _ _ hon).trans (hw c), by
        simp only [hf]
        exact Bool.eq_false_iff.mpr fun hc => by
          have := ((busAt_strobe o (aheadAddr a) _).1 hc).1
          omega⟩)
    have w2 := w1.dot k n1 c m2' (b1 ▸ t2) (b1 ▸ t2') (fun q => by omega)
    cases b : x.lcd.getD l.on
    · exact WyL.off_dot kr en wy (l := l2) (by simp [b]) m3 fun hc => by
        simp only [b] at hc; cases hc
    · exact w2.dot k n2 b m3 (b2 ▸ t3) (b2 ▸ t3') (fun q => by omega)

/-- The CPU's writes with the LCD on change neither WY nor LCDC's window bit: the
others are known differences, of which nothing is taken (`netRegOn`). -/
theorem netRegOn_wy (l : NetLcdLine) (w : Option (U16 × U8)) :
    (netRegOn l w).blocks.regs.wy = l.blocks.regs.wy ∧
      winOn (netRegOn l w).blocks.regs.lcdc = winOn l.blocks.regs.lcdc := by
  rcases w with _ | ⟨a, v⟩
  · exact ⟨rfl, rfl⟩
  · unfold netRegOn
    by_cases c1 : a = 65344#u16
    · by_cases c2 : v &&& 36#u8 = l.blocks.regs.lcdc &&& 36#u8
      swap
      · simp [c1, c2]
      simp only [c1, c2, ↓reduceIte]
      refine ⟨rfl, ?_⟩
      have e : ∀ x : U8, x &&& 32#u8 = (x &&& 36#u8) &&& 32#u8 := fun x => by
        apply U8.bv_eq_imp_eq; simp [BitVec.and_assoc]
      have e' : (v &&& 127#u8) &&& 32#u8 = v &&& 32#u8 := by
        apply U8.bv_eq_imp_eq; simp [BitVec.and_assoc]
      simp only [winOn, netWith]
      rw [e', e v, c2, ← e]
    · simp only [c1, ↓reduceIte]; exact ⟨rfl, rfl⟩

theorem netRegW_wy_on {l : NetLcdLine} (h : l.on = true) (w : Option (U16 × U8)) :
    (netRegW l w).blocks.regs.wy = l.blocks.regs.wy ∧
      winOn (netRegW l w).blocks.regs.lcdc = winOn l.blocks.regs.lcdc := by
  rcases w with _ | ⟨a, v⟩
  · exact ⟨rfl, rfl⟩
  · simp only [netRegW, h, ↓reduceIte]
    split_ifs
    · unfold netWx netHeld
      split_ifs <;> exact ⟨rfl, rfl⟩
    · exact netRegOn_wy _ _

/-- A write leaves the pipeline's match, and the line's place. -/
theorem netRegW_wy (l : NetLcdLine) (w : Option (U16 × U8)) :
    (netRegW l w).on = l.on ∧ (netRegW l w).blocks.h = l.blocks.h ∧
      (netRegW l w).blocks.line.ly = l.blocks.line.ly ∧
      (netRegW l w).blocks.pipe.sary = l.blocks.pipe.sary ∧
      (netRegW l w).blocks.pipe.wy_latch = l.blocks.pipe.wy_latch ∧
      (netRegW l w).blocks.pipe.inputs = l.blocks.pipe.inputs := by
  rcases w with _ | ⟨a, v⟩
  · exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩
  · simp only [netRegW, netWx, netHeld, netRegOn]
    split_ifs <;> exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem WyL.regW {en wy l} (w) (h : WyL en wy l) : WyL en wy (netRegW l w) := by
  obtain ⟨a, b, c, d, e, f⟩ := netRegW_wy l w
  unfold WyL at h ⊢
  rw [a, b, c, d, e]
  split_ifs at h ⊢
  · obtain ⟨h1, h2, h3, h4, h5⟩ := h
    exact ⟨h1, h2, h3, h4, ⟨by rw [f]; exact h5.hard, by rw [f, d, e]; exact h5.reset,
      by rw [f]; exact h5.hclk, by rw [f]; exact h5.mode1, by rw [f]; exact h5.lyIn,
      by rw [d, e]; exact h5.wyAt⟩⟩
  · exact h

/-- The match as the line's own registers have it. -/
def WyRegs (l : NetLcdLine) : Prop := WyL (winOn l.blocks.regs.lcdc) l.blocks.regs.wy l

/-- The line's M-cycle on the access `o`'s bus keeps the WY match the registers'
and the line's: nothing is asked of ceres's side, nor of the writes. -/
theorem netSVF_wy (k : KaniWyEdge) (kr : KaniWyReset) {l l' : NetLcdLine × U8} {x : AccF}
    {o : Option sm83.relation.Access} {o' : CpuOut} {p} (h : WyRegs l.1) (hal : Aligned l.1)
    (hr : Ready .wy o l.1.blocks.regs.wy l.1.blocks.pipe)
    (hx : (x l.1 (aheadOf o')).1.1.free = freeAt o l.1 (aheadOf o'))
    (hn : netSVF l (x, aheadOf o') = ok (p, l')) : WyRegs l'.1 := by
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
  have hm0 : WyL (winOn l.1.blocks.regs.lcdc) l.1.blocks.regs.wy l0 := by
    unfold WyRegs WyL at h; unfold WyL
    rw [e0, n0, e1, e2]; exact h
  cases c : l.1.on
  · -- Off: no match before or after, whatever the registers.
    have c0 : l0.on = false := n0.trans c
    simp only [netPre, netPost, c0, Bool.false_eq_true, ↓reduceIte] at h3 ⊢
    obtain ⟨f1, f2, f3, f4, f5, -⟩ := netRegW_wy l0 (aheadOf o').regWrite
    have hs : ∀ en wy, WyL en wy (netRegW l0 (aheadOf o').regWrite) := fun en wy => by
      simp only [WyL, c0, Bool.false_eq_true, ↓reduceIte] at hm0
      simp only [WyL, f1, f4, f5, c0, Bool.false_eq_true, ↓reduceIte]
      exact hm0
    exact netM_wy (m := l.1) (o := o) (a := aheadOf o') k kr (hs _ _) (fun e => by rw [f1, c0] at e; cases e)
      (fun e => by rw [f1, c0] at e; cases e) (fun d => by simp only [mcN, hx'])
      (by rw [f1, n0]) (by rw [f2, e1]) (by rw [f3, e2])
      (fun e => by rw [f1, c0] at e; cases e) h3
  · have c0 : l0.on = true := n0.trans c
    simp only [netPre, netPost, c0, ↓reduceIte] at h3 ⊢
    have hm := netM_wy (m := l.1) (o := o) (a := aheadOf o') k kr hm0 (fun _ => by rw [e1]; exact hal c) (fun _ => by rw [e0]; exact hr)
      (fun d => by simp only [mcN, hx']) n0.symm e1.symm (by rw [e2]) (fun _ => rfl) h3
    have r3 := netM_regs h3
    by_cases c3 : l3.on = true
    · have q : (netRegW l3 (aheadOf o').regWrite).blocks.regs.wy = l.1.blocks.regs.wy ∧
          winOn (netRegW l3 (aheadOf o').regWrite).blocks.regs.lcdc =
            winOn l.1.blocks.regs.lcdc := by
        rw [← r0, ← r3]
        exact netRegW_wy_on c3 _
      unfold WyRegs
      rw [q.1, q.2]
      exact hm.regW _
    · -- Turned off in the M-cycle's last dot.
      obtain ⟨f1, -, -, f4, f5, -⟩ := netRegW_wy l3 (aheadOf o').regWrite
      simp only [WyL, c3, Bool.false_eq_true, ↓reduceIte] at hm
      simp only [WyRegs, WyL, f1, f4, f5, c3, Bool.false_eq_true, ↓reduceIte]
      exact hm

end ceres_core.sketch.dmg.line
