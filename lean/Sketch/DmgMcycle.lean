import Sketch.DmgDma
import Sketch.DmgLand
import Sketch.Instance
open ceres_core.mode3 (StartDiff FedStartK)
open Aeneas Aeneas.Std Result

/-!
# The line over an M-cycle, its dots where the M-cycle has them

`DmgOam.lean` steps the line a dot at a time and excuses an OAM write in a
dot that is not the M-cycle's E (`WriteK`), so that its claim says little of
OAM's writes until the dots are tied to the M-cycle. This file does: the
line's M-cycle is four dots from E (`netM`, `cerM`), the CPU's OAM write in
the first, the LCD's bit as the line has it in the first three and as the
input leaves it in the last, where LCDC's write lands (2 half dots before
the access, at `h = 7` mod 8: `mapping-lcdc-write`,
`mapping-lcd-switch-dot`). With the LCD on, an M-cycle starts at `h = 1`
(mod 8) (`Aligned`): each dot moves the line two half dots, at the line's
end too (from 905 to -7), and turned on in an M-cycle's last dot, the line
starts the next at `h = 1`. So the write is at E, and the M-cycle's known
differences (`KM`) are the dots' without `WriteK`'s clauses on where the
write is (`WriteM`).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue.dma (DmaSeen)

/-! ### Steps over a list, the relation by the step's place -/

/-- Inputs related one by one, each by its place's relation, from `j`. -/
def ForallAt {I J : Type} (RI : Nat → I → J → Prop) : Nat → List I → List J → Prop
  | _, [], [] => True
  | j, x :: xs, y :: ys => RI j x y ∧ ForallAt RI (j + 1) xs ys
  | _, _, _ => False

/-- `Steps.iterate` with the states' and inputs' relations by the step's
place. -/
theorem iterate_at {Sn Sc In Ic On Oc : Type}
    {net : Sn → In → Result (On × Sn)} {cer : Sc → Ic → Result (Oc × Sc)}
    {RI : Nat → In → Ic → Prop} {RO : On → Oc → Prop} {K : Sn → Sc → In → Ic → Prop}
    {R : Nat → Sn → Sc → Prop}
    (h : ∀ j, StepsInto net cer (RI j) RO K (R j) (R (j + 1))) :
    ∀ (is : List In) (js : List Ic) (j : Nat), ForallAt RI j is js → ∀ n c, R j n c →
      iterateK net cer K n c is js ∨
      ∃ os n' ps c', iterate net n is = ok (os, n') ∧ iterate cer c js = ok (ps, c') ∧
        List.Forall₂ RO os ps ∧ R (j + is.length) n' c' := by
  intro is
  induction is with
  | nil =>
    intro js j hl n c hr
    cases js with
    | nil => exact Or.inr ⟨[], n, [], c, rfl, rfl, List.Forall₂.nil, hr⟩
    | cons => exact absurd hl (by simp [ForallAt])
  | cons x xs ih =>
    intro js j hl n c hr
    cases js with
    | nil => exact absurd hl (by simp [ForallAt])
    | cons y ys =>
      obtain ⟨hxy, hl⟩ := hl
      rcases h j n c hr x y hxy with hk | ⟨o, n', p, c', hn, hc, ho, hr'⟩
      · exact Or.inl (Or.inl hk)
      rcases ih ys (j + 1) hl n' c' hr' with hk | ⟨os, n2, ps, c2, hn2, hc2, hos, hr2⟩
      · exact Or.inl (Or.inr ⟨o, n', p, c', hn, hc, hk⟩)
      refine Or.inr ⟨o :: os, n2, p :: ps, c2, ?_, ?_, List.Forall₂.cons ho hos, ?_⟩
      · unfold ceres_core.bisim.iterate
        simp [hn, hn2]
      · unfold ceres_core.bisim.iterate
        simp [hc, hc2]
      · have he : j + (x :: xs).length = j + 1 + xs.length := by
          simp only [List.length_cons]; omega
        rw [he]
        exact hr2

/-! ### The line's half dot over a dot -/

/-- The line's dot moves it two half dots, at the line's end modulo 8. -/
theorem lineDot_h {n : NetLine} {i : LineIn} {o n'} (h : lineDot n i = ok (o, n')) :
    n'.h.val % 8 = (n.h.val + 2) % 8 := by
  obtain ⟨m, rfl, hl, -, -⟩ := lineDot_store h
  have hm : m.h.val = n.h.val + 2 := lineStore_h hl
  by_cases he : m.h.val = 905
  · have : m.h = 905#i32 := IScalar.eq_of_val_eq (by simpa using he)
    have hv : (endLine m).h = (-7)#i32 := by simp [endLine, this]
    rw [hv, ← hm, he]
    simp
  · rw [endLine_of_ne he, hm]

/-- The latched line's dot moves it as the plain one does. -/
theorem lineDotDL_store_h {n : NetLine} {i : LineIn} {r : Bool} {o n'}
    (h : lineDotDL n i r = ok (o, n')) :
    ∃ m, n' = endLine m ∧ m.h.val = n.h.val + 2 ∧ m.line = n.line := by
  unfold lineDotDL at h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨b, hb, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  exact ⟨_, rfl, ceres_core.mode3.i32_add_val hb, rfl⟩

theorem lineDotDL_h {n : NetLine} {i : LineIn} {r : Bool} {o n'}
    (h : lineDotDL n i r = ok (o, n')) :
    n'.h.val % 8 = (n.h.val + 2) % 8 := by
  obtain ⟨m, rfl, hm, -⟩ := lineDotDL_store_h h
  by_cases he : m.h.val = 905
  · have : m.h = 905#i32 := IScalar.eq_of_val_eq (by simpa using he)
    have hv : (endLine m).h = (-7)#i32 := by simp [endLine, this]
    rw [hv, ← hm, he]
    simp
  · rw [endLine_of_ne he, hm]

/-- What a dot with the LCD's switch leaves of the line's clock: the LCD as
the bit has it; with the LCD on and held on, two half dots on; from the LCD
off, the line at `h = 1`. -/
theorem netLcdDot_h {l : NetLcdLine} {i : LcdIn} {o l'} (h : netLcdDot l i = ok (o, l')) :
    l'.on = i.1 ∧
    (l.on = true → i.1 = true → l'.blocks.h.val % 8 = (l.blocks.h.val + 2) % 8) ∧
    (l.on = false → l'.blocks.h.val = 1) := by
  unfold netLcdDot at h
  by_cases hb : (i.1 && l.on) = true
  · rw [ite_t hb] at h
    obtain ⟨⟨o1, n1⟩, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    simp only [Bool.and_eq_true] at hb
    exact ⟨hb.1.symm, fun _ _ => lineDotDL_h hn, fun hf => absurd hb.2 (by simp [hf])⟩
  · rw [ite_f hb] at h
    obtain ⟨n1, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    refine ⟨rfl, fun h1 h2 => absurd (by simp [h1, h2]) hb, fun _ => ?_⟩
    unfold offDot at hn
    obtain ⟨⟨s, p⟩, -, hn⟩ := bind_eq_ok hn
    have hn' := Result.ok_injective hn
    rw [← hn']
    rfl

/-- What a plain dot with the LCD's switch leaves of the line's clock: the LCD as
the bit has it; with the LCD on and held on, two half dots on; from the LCD
off, the line at `h = 1`. -/
theorem netLcdDotP_h {l : NetLcdLine} {i : LcdIn} {o l'} (h : netLcdDotP l i = ok (o, l')) :
    l'.on = i.1 ∧
    (l.on = true → i.1 = true → l'.blocks.h.val % 8 = (l.blocks.h.val + 2) % 8) ∧
    (l.on = false → l'.blocks.h.val = 1) := by
  unfold netLcdDotP at h
  by_cases hb : (i.1 && l.on) = true
  · rw [ite_t hb] at h
    obtain ⟨⟨o1, n1⟩, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    simp only [Bool.and_eq_true] at hb
    exact ⟨hb.1.symm, fun _ _ => lineDot_h hn, fun hf => absurd hb.2 (by simp [hf])⟩
  · rw [ite_f hb] at h
    obtain ⟨n1, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    refine ⟨rfl, fun h1 h2 => absurd (by simp [h1, h2]) hb, fun _ => ?_⟩
    unfold offDot at hn
    obtain ⟨⟨s, p⟩, -, hn⟩ := bind_eq_ok hn
    have hn' := Result.ok_injective hn
    rw [← hn']
    rfl

/-- The same of the dot with the CPU's OAM write, which leaves the line's
clock. -/
theorem netWDot_h {l : NetLcdLine} {x : WIn} {o l'} (h : netWDot l x = ok (o, l')) :
    l'.on = x.2.1 ∧
    (l.on = true → x.2.1 = true → l'.blocks.h.val % 8 = (l.blocks.h.val + 2) % 8) ∧
    (l.on = false → l'.blocks.h.val = 1) := by
  unfold netWDot at h
  obtain ⟨⟨o1, l1⟩, h1, h⟩ := bind_eq_ok h
  obtain ⟨w, i⟩ := x
  cases w with
  | none =>
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    exact netLcdDot_h h1
  | some w =>
    obtain ⟨f, -, h⟩ := bind_eq_ok h
    by_cases hb : (f.1 || f.2 || o1) = true
    · have h' : netLcdDot (netWrite l w) i = ok (o, l') := by
        simpa [hb] using h
      have hw := netLcdDot_h h'
      have hh : (netWrite l w).blocks.h = l.blocks.h := by
        rw [netWrite_blocks]; exact (netWriteB_fields l.blocks w).2.1
      rw [netWrite_on, hh] at hw
      exact hw
    · have h' : (o1, l1) = (o, l') := by simpa [hb] using h
      obtain ⟨-, rfl⟩ := Prod.mk.inj h'
      exact netLcdDot_h h1

/-- The same of the dot with the DMA, whose write leaves the line's clock. -/
theorem netDDot_h {l : NetLcdLine} {x : DIn} {o l'} (h : netDDot l x = ok (o, l')) :
    l'.on = x.2.2.1 ∧
    (l.on = true → x.2.2.1 = true → l'.blocks.h.val % 8 = (l.blocks.h.val + 2) % 8) ∧
    (l.on = false → l'.blocks.h.val = 1) := by
  unfold netDDot at h
  cases hx : x.1 with
  | none => rw [hx] at h; exact netWDot_h h
  | some w =>
    rw [hx] at h
    have hw := netLcdDotP_h h
    have hf : (netPut l w).on = l.on ∧ (netPut l w).blocks.h = l.blocks.h := by
      cases w with
      | none => exact ⟨rfl, rfl⟩
      | some v =>
        simp only [netPut, netWrite_on, netWrite_blocks]
        exact ⟨trivial, (netWriteB_fields l.blocks v).2.1⟩
    rw [hf.1, hf.2] at hw
    exact hw

/-! ### The same with the DMA's run -/

section run
open ceres_core.linedot

/-- The line's dot beside the DMA ends at the half dot `n.h + 2`, as the
state's `h` before the line's end (`endLine`). -/
theorem lineDotD_store_h {n : NetLine} {i : LineIn} {r : Bool} {o n'}
    (h : lineDotD n i r = ok (o, n')) :
    ∃ m, n' = endLine m ∧ m.h.val = n.h.val + 2 := by
  unfold lineDotD at h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨_, -, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨b, hb, h⟩ := ceres_core.bisim.bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  exact ⟨_, rfl, ceres_core.mode3.i32_add_val hb⟩

theorem lineDotD_h {n : NetLine} {i : LineIn} {r : Bool} {o n'}
    (h : lineDotD n i r = ok (o, n')) :
    n'.h.val % 8 = (n.h.val + 2) % 8 := by
  obtain ⟨m, rfl, hm⟩ := lineDotD_store_h h
  by_cases he : m.h.val = 905
  · have : m.h = 905#i32 := IScalar.eq_of_val_eq (by simpa using he)
    have hv : (endLine m).h = (-7)#i32 := by simp [endLine, this]
    rw [hv, ← hm, he]
    simp
  · rw [endLine_of_ne he, hm]

theorem netLcdDotR_h {l : NetLcdLine} {i : LcdIn} {r : Bool} {o l'}
    (h : netLcdDotR l i r = ok (o, l')) :
    l'.on = i.1 ∧
    (l.on = true → i.1 = true → l'.blocks.h.val % 8 = (l.blocks.h.val + 2) % 8) ∧
    (l.on = false → l'.blocks.h.val = 1) := by
  by_cases hb : (i.1 && l.on) = true
  · unfold netLcdDotR at h
    rw [ite_t hb] at h
    obtain ⟨⟨o1, n1⟩, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    simp only [Bool.and_eq_true] at hb
    exact ⟨hb.1.symm, fun _ _ => lineDotDL_h hn, fun hf => absurd hb.2 (by simp [hf])⟩
  · rw [netLcdDotR_off r (by simpa using hb)] at h
    exact netLcdDotP_h h

/-- `netDDot_h` with the DMA's run. -/
theorem netDDotR_h {l : NetLcdLine} {x : DIn} {o l'} (h : netDDotR l x = ok (o, l')) :
    l'.on = x.2.2.1 ∧
    (l.on = true → x.2.2.1 = true → l'.blocks.h.val % 8 = (l.blocks.h.val + 2) % 8) ∧
    (l.on = false → l'.blocks.h.val = 1) := by
  unfold netDDotR at h
  cases hx : x.1 with
  | none => rw [hx] at h; exact netWDot_h h
  | some w =>
    rw [hx] at h
    have hw := netLcdDotR_h h
    have hf : (netPut l w).on = l.on ∧ (netPut l w).blocks.h = l.blocks.h := by
      cases w with
      | none => exact ⟨rfl, rfl⟩
      | some v =>
        simp only [netPut, netWrite_on, netWrite_blocks]
        exact ⟨trivial, (netWriteB_fields l.blocks v).2.1⟩
    rw [hf.1, hf.2] at hw
    exact hw

end run

/-! ### The line's M-cycle -/

/-- The line's M-cycle's input: the CPU's OAM write; the LCD's bit as LCDC's
write, landing in the last dot, leaves it (`none`: no write to it); the four
dots' line inputs. -/
structure McIn where
  dma : Fin 4 → Option (Option OamWr)
  write : Option OamWr
  lcd : Option Bool
  dots : Fin 4 → LineIn

/-- The same on ceres, whose dots take the mixer's SCX, and LCDC's byte as the
next access writes it (`none`: no such write), which can land on an object's
fetch (`cerLand`). -/
structure CerMcIn where
  dma : Fin 4 → Option (DmaSeen × Option OamWr)
  write : Option OamWr
  lcd : Option Bool
  dots : Fin 4 → U8
  clear : Option U8

/-- The M-cycle's dots on the netlist's line, its LCD on or not (`on`). -/
def mDotsN (on : Bool) (x : McIn) : List DIn :=
  [(x.dma 0, (x.write, (on, x.dots 0))), (x.dma 1, (none, (on, x.dots 1))),
    (x.dma 2, (none, (on, x.dots 2))), (x.dma 3, (none, (x.lcd.getD on, x.dots 3)))]

/-- LCDC's byte the next access writes, the LCD on. -/
def clearIn (on : Bool) (y : CerMcIn) : Option U8 := if on then y.clear else none

/-- On ceres's: its bus lands the next access's write of LCDC early, before the
third dot, or with the rest, before the last. With the LCD off nothing is
fetched. -/
def mDotsC (on : Bool) (y : CerMcIn) : List (LandIn × CerDIn) :=
  [(none, (y.dma 0, (y.write, (on, y.dots 0)))), (none, (y.dma 1, (none, (on, y.dots 1)))),
    ((clearIn on y).map (true, ·), (y.dma 2, (none, (on, y.dots 2)))),
    ((clearIn on y).map (false, ·), (y.dma 3, (none, (y.lcd.getD on, y.dots 3))))]

/-- The netlist's line's M-cycle: whether mode 3 ended in each dot. -/
def netM (l : NetLcdLine) (x : McIn) : Result (List Bool × NetLcdLine) :=
  iterate netDDotR l (mDotsN l.on x)

/-- Ceres's. -/
noncomputable def cerM (c : CerFull) (y : CerMcIn) : Result (List Bool × CerFull) :=
  iterate cerLDot c (mDotsC (lcdOn c.ppu) y)

/-- Related inputs: the same OAM write, to OAM, and LCD's bit; the dots'
inputs related. -/
def RMc (x : McIn) (y : CerMcIn) : Prop :=
  x.write = y.write ∧ (∀ w, x.write = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
    x.lcd = y.lcd ∧ (∀ d, RDI (x.dots d) (y.dots d)) ∧
    (∀ d, DmaAlikeAt d (x.dma d) (y.dma d) ∧
      ∀ w, x.dma d = some (some w) → 65024 ≤ w.1.val ∧ w.1.val < 65184)

/-- An OAM write the line leaves out, by what ceres is doing (`WriteK`
without its clauses on the write's address and dot). -/
def WriteM (c : CerFull) : Prop :=
  CerOdd c.ppu ∨ (c.mh.val ≤ 161 ∧ scanState c.ppu.pace.state = true) ∨
    c.ppu.pace.state = .HBlankStart ∨
    c.ppu.pace.state = .FirstLineMode3 ∨ c.ppu.pace.state = .FirstLinePalettesLock ∨
    c.ppu.pace.state = .FirstLineVramLock

/-- A dot's known differences in an M-cycle: `KW`'s, the write's `WriteM`. -/
-- @difference-unshown
def KMDot (n : NetLcdLine) (c : CerFull) (i : WIn) (j : CerWIn) (S : StartDiff := FedStartK) :
    Prop :=
  KLcd n c i.2 j.2 S ∨ ∃ w, i.1 = some w ∧ (WriteM c ∨
    KLcd (netWrite n w) { c with ppu := ceres_core.oam_write.setOam c.ppu (w.1.val - 65024) w.2 }
      i.2 j.2 S)

/-- The same with the DMA: a DMA the line leaves out (`KDma`), or, none on,
the dot's. -/
-- @composes
def KPhaseDot (n : NetLcdLine) (c : CerFull) (x : DIn) (y : CerDIn) (S : StartDiff := FedStartK) :
    Prop :=
  ((x.1 ≠ none ∨ y.1 ≠ none) ∧ KDma n c x y S) ∨ (x.1 = none ∧ KMDot n c x.2 y.2 S)

/-- A dot's known differences: left out only where no way through it holds,
the line's phases' (`KPhaseDot`) nor the scan's beside a DMA (`KScanDot`). -/
-- @difference
def KDDot (n : NetLcdLine) (c : CerFull) (x : DIn) (y : CerDIn) (S : StartDiff := FedStartK) :
    Prop :=
  ((∃ k, RLcd k n c) → KPhaseDot n c x y S) ∧ (DScanL n c → KScanDot n c x y)

/-- With the landing before the dot: the landing's, or the dot's past it. -/
-- @composes
def KLDot (n : NetLcdLine) (c : CerFull) (x : DIn) (y : LandIn × CerDIn) (S : StartDiff := FedStartK) :
    Prop :=
  KLand n c y.1 ∨ ∃ c1, cerLandIn c y.1 = ok c1 ∧ KDDot (seenBy n c1) c1 x y.2 S

/-- Where nothing lands, the dot's. -/
theorem KDDot.first {n : NetLcdLine} {c : CerFull} {x : DIn} {y : CerDIn} (h : LineRel n c)
    (hk : KDDot n c x y) : KLDot n c x (none, y) :=
  Or.inr ⟨c, rfl, by rw [seenBy_rel h]; exact hk⟩

theorem cerLDot_none (c : CerFull) (y : CerDIn) : cerLDot c (none, y) = cerDDot c y := by
  simp [cerLDot, cerLandIn]

/-- The M-cycle's known differences: one of its dots'. -/
-- @composes
def KM (l : NetLcdLine) (c : CerFull) (x : McIn) (y : CerMcIn) (S : StartDiff := FedStartK) :
    Prop :=
  iterateK netDDotR cerLDot (KLDot · · · · S) l c (mDotsN l.on x) (mDotsC (lcdOn c.ppu) y)

/-- An M-cycle starts at E: with the LCD on, at `h = 1` (mod 8). -/
def Aligned (l : NetLcdLine) : Prop := l.on = true → l.blocks.h.val % 8 = 1

/-- The line's relation at an M-cycle's start. -/
def RM (l : NetLcdLine) (c : CerFull) : Prop := LineRel l c ∧ Aligned l

/-- And at its end, where the next access writes `v` to LCDC: the netlist's line
takes the write from there, and ceres's may have landed it. -/
def RML (v : Option U8) (l : NetLcdLine) (c : CerFull) : Prop := LandRel v l c ∧ Aligned l

/-- The same, the line in one of its phases: what the CPU's read of OAM is
taken from. -/
def RMk (l : NetLcdLine) (c : CerFull) : Prop := (∃ k, RLcd k l c) ∧ Aligned l

theorem RMk.rm {l : NetLcdLine} {c : CerFull} (h : RMk l c) : RM l c := ⟨Or.inl h.1, h.2⟩

/-- The line's relation from the LCD off, which is how both sides power on:
the netlist's line as the reset holds it (`OffN`), ceres's PPU off
(`off_at`), the line drawn and OAM's X and Y alike. -/
theorem rm_off {l : NetLcdLine} {c : CerFull} (hon : l.on = false) (hl : OffN l.blocks)
    (hat : ppu.display.glue.lcd.off_at c.ppu = ok true)
    (hline : ppu.display.glue.scan.line_of c.ppu = ok l.blocks.line)
    (hxy : OamCopy c.ppu l.blocks) : RM l c :=
  ⟨Or.inl ⟨.off, hon, hl, hat, hline, hxy⟩, fun h => absurd h (by simp [hon])⟩

/-- The dot with the DMA on, as `dma_dot` and `dma_dot_run` have it: what
the M-cycle takes. The netlist runs its dot with the DMA's run; where its
DMA is off but ceres's PPU sees one, its dot is the plain one. -/
def DmaStep : Prop :=
  ∀ (k : Phase) (n : NetLcdLine) (c : CerFull) (x : DIn) (y : CerDIn) (w : Option OamWr),
    RLcd k n c → RDID x y → x.1 = some w → ¬ KDma n c x y →
    (∃ o n' c', netDDot n x = ok (o, n') ∧ cerDDot c y = ok (o, c') ∧ ∃ k', RLcd k' n' c') ∧
    (∃ o n' c', netDDotR n x = ok (o, n') ∧ cerDDot c y = ok (o, c') ∧ ∃ k', RLcd k' n' c')

/-- The dot from the scan beside or after a DMA, as `dscan_m_dot` has it. -/
def DScanStep : Prop :=
  ∀ (n : NetLcdLine) (c : CerFull) (x : DIn) (y : CerDIn),
    DScanL n c → RDID x y → ¬ KScanDot n c x y →
    ∃ o n' c', netDDotR n x = ok (o, n') ∧ cerDDot c y = ok (o, c') ∧
      (DScanL n' c' ∨ RLcd .start n' c')

/-- The DMA scan's claims (Kani), together. -/
structure KaniDmaScan : Prop where
  step : ceres_core.scan.KaniScanStepDma
  lead : ceres_core.scan.KaniScanLeadInDma
  tail : ceres_core.scan.KaniScanTailDma
  window : ceres_core.rest.KaniGhostsWindow
  leadIn : ceres_core.rest.KaniGhostsLeadIn
  tailGhosts : ceres_core.rest.KaniGhostsTail
  storeEdge : ceres_core.rest.KaniStoreEdgeDma

theorem dscan_step (k : KaniDmaScan) (kc : LineKani) : DScanStep := fun _ _ _ _ h hi hK =>
  dscan_m_dot k.step k.lead k.tail k.window k.leadIn k.tailGhosts kc k.storeEdge h hi hK

theorem landIn_byte {v : Option U8} {b e : Bool} {w : U8} (h : v.map (b, ·) = some (e, w)) :
    v = some w := by
  cases v with
  | none => cases h
  | some x =>
    simp only [Option.map_some, Option.some.injEq, Prod.mk.injEq] at h
    rw [h.2]

/-- What a dot of the line does, wherever it is in the line: a known difference, or
a step on both sides to related states. An OAM write is at the M-cycle's first
dot. -/
def LineDot : Prop := ∀ (n : NetLcdLine) (d : CerFull) (i : DIn) (i' : CerDIn), LineRel n d →
  RDID i i' → (∀ w, i.2.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184 ∧ i.2.2.1 = n.on ∧
    (n.on = true → n.blocks.h.val % 8 = 1)) →
  KDDot n d i i' ∨ ∃ o n' p d', netDDotR n i = ok (o, n') ∧ cerDDot d i' = ok (p, d') ∧
    o = p ∧ LineRel n' d'

/-- It does, from the dots' phases. -/
theorem line_dot (kE : ceres_core.rest.KaniScanEnded)
    (hP : ∀ k, StepsInto netWDot cerWDot RDIW (fun o p => o = p) KW (RLcd k)
      (fun n c => ∃ k', RLcd k' n c)) (hD : DmaStep) (hDS : DScanStep) : LineDot := by
  intro n d i i' hrel hi hw
  by_cases hsc : DScanL n d ∧ ¬ KScanDot n d i i'
  · obtain ⟨o, n', d', hn, hc, hr2⟩ := hDS n d i i' hsc.1 hi hsc.2
    exact Or.inr ⟨o, n', o, d', hn, hc, rfl, hr2.symm.imp (fun h => ⟨.start, h⟩) id⟩
  have hsc' : DScanL n d → KScanDot n d i i' :=
    fun h1 => Classical.byContradiction fun h2 => hsc ⟨h1, h2⟩
  by_cases hph : ∃ k, RLcd k n d
  case neg => exact Or.inl ⟨fun h => absurd h hph, hsc'⟩
  obtain ⟨k', hr'⟩ := hph
  suffices h : KPhaseDot n d i i' ∨ ∃ o n' p d', netDDotR n i = ok (o, n') ∧
      cerDDot d i' = ok (p, d') ∧ o = p ∧ ∃ k2, RLcd k2 n' d' by
    rcases h with h | ⟨o, n', p, d', hn, hc, ho, hr2⟩
    · exact Or.inl ⟨fun _ => h, hsc'⟩
    · exact Or.inr ⟨o, n', p, d', hn, hc, ho, Or.inl hr2⟩
  cases hx : i.1 with
  | some w =>
    by_cases hK : KDma n d i i'
    · exact Or.inl (Or.inl ⟨Or.inl (by simp [hx]), hK⟩)
    · obtain ⟨o, n', d', hn, hc, hr2⟩ := (hD k' n d i i' w hr' hi hx hK).2
      exact Or.inr ⟨o, n', o, d', hn, hc, rfl, hr2⟩
  | none =>
    -- Ceres's PPU may see the DMA running where the netlist's is off:
    -- its dot is then the one with the DMA on, writing nothing.
    by_cases hseen : i'.1 = none
    case neg =>
      by_cases hK : KDma n d i i'
      · exact Or.inl (Or.inl ⟨Or.inr hseen, hK⟩)
      obtain ⟨e, he⟩ : ∃ e, i'.1 = some (e, none) := by
        rcases hi.1 with h | ⟨-, h⟩
        · rw [hx] at h
          cases h' : i'.1 with
          | none => exact absurd h' hseen
          | some _ => rw [h'] at h; cases h
        · exact h
      have hw0 : i.2.1 = none := by
        by_contra h
        exact hK (Or.inl h)
      have hi' : RDID (some none, i.2) i' := ⟨Or.inl (by simp [he]), by simp, hi.2.2⟩
      obtain ⟨o, n', d', hn, hc, k2, hr2⟩ := (hD k' n d (some none, i.2) i' none hr' hi' rfl hK).1
      have hnp : netLcdDotP n i.2.2 = ok (o, n') := by simpa [netDDot, netPut] using hn
      have hk' : k' = .off ∨ k' = .hblank ∨ k' = .vblank ∨ k' = .mode3 ∨ k' = .start := by
        cases k' with
        | scan => exact absurd (Or.inr (Or.inr (Or.inr (Or.inl hr')))) hK
        | first => exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl hr'))))) hK
        | _ => simp
      obtain ⟨nl, hnl, hrl⟩ := latched_of_plain kE hk' hr' hnp hr2
      have hnet : netDDotR n i = netLcdDot n i.2.2 := by
        simp [netDDotR, hx, netWDot, hw0]
      exact Or.inr ⟨o, nl, o, d', hnet ▸ hnl, hc, rfl, k2, hrl⟩
    have hy : i'.1 = none := hseen
    rcases hP k' n d hr' i.2 i'.2 hi.2.2 with hK | ⟨o, n', p, d', hn, hc, ho, hr2⟩
    · refine Or.inl (Or.inr ⟨hx, ?_⟩)
      rcases hK with hK | ⟨w, hiw, hK | hK⟩
      · exact Or.inl hK
      · refine Or.inr ⟨w, hiw, Or.inl ?_⟩
        obtain ⟨hlo, hhi, hbn, hh⟩ := hw w hiw
        have hE : n.blocks.h.val % 8 = 1 := by
          cases hb : n.on
          · rw [rlcd_off_h hr' hb]; rfl
          · exact hh (by simpa using hb)
        rcases hK with h1 | h2 | h3 | hrest
        · exact absurd ⟨hlo, hhi⟩ h1
        · exact absurd hE h2
        · exact absurd hbn h3
        · exact hrest
      · exact Or.inr ⟨w, hiw, Or.inr hK⟩
    · exact Or.inr ⟨o, n', p, d', by simp [netDDotR, hx, hn], by simp [cerDDot, hy, hc], ho, hr2⟩

/-- The two lines in an M-cycle from `l`, ceres's inputs `y`, before its dot `j`:
related, at the dot's half dot, the LCD as it was. -/
def InDot (l : NetLcdLine) (y : CerMcIn) (j : Nat) (n : NetLcdLine) (d : CerFull) : Prop :=
  LandRel (clearIn l.on y) n d ∧ (j ≤ 3 → n.on = l.on) ∧
    (n.on = true → n.blocks.h.val % 8 = (1 + 2 * (j : Int)) % 8)

/-- And the inputs of its dot `j`: the CPU's OAM write in the first, the LCD's
switch in the last, LCDC's write landed for the next access's. -/
def DotIn (l : NetLcdLine) (y : CerMcIn) (j : Nat) (i : DIn) (i' : LandIn × CerDIn) : Prop :=
  RDID i i'.2 ∧ (j ≠ 0 → i.2.1 = none) ∧ (j < 3 → i.2.2.1 = l.on) ∧
    (∀ w, i.2.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧ j ≤ 3 ∧
    ∀ early w, i'.1 = some (early, w) → clearIn l.on y = some w

/-- The M-cycle's dot steps, from the line's (`LineDot`). -/
theorem dot_steps (hL : LineDot) (kC : ceres_core.mode3.KaniFetchAborted)
    (kL : KaniClearLands) (l : NetLcdLine) (y : CerMcIn) :
    ∀ j, StepsInto netDDotR cerLDot (DotIn l y j) (fun o p => o = p) KLDot (InDot l y j)
      (InDot l y (j + 1)) := by
  rintro j n d ⟨hrel, hon', hh⟩ i i' ⟨hi, hnone, hbit, hadr', hj3, hland⟩
  by_cases hKL : KLand n d i'.1
  · exact Or.inl (Or.inl hKL)
  obtain ⟨d1, hd1, hr1⟩ := land_in kC kL hrel hland hKL
  rcases hL (seenBy n d1) d1 i i'.2 hr1.1 hi (fun w hw => by
      obtain rfl : j = 0 := by
        by_contra h0
        rw [hnone h0] at hw
        cases hw
      rw [seenBy_on, seenBy_h]
      exact ⟨(hadr' w hw).1, (hadr' w hw).2, by rw [hbit (by omega), hon' (by omega)],
        fun hb => by simpa using hh hb⟩) with
    hK | ⟨o, m, p, d', hm, hc, ho, hr2⟩
  · exact Or.inl (Or.inr ⟨d1, hd1, hK⟩)
  obtain ⟨n', hn, hr3⟩ := seenBy_dot hr1.2 hm hr2
  right
  refine ⟨o, n', p, d', hn, by unfold cerLDot; rw [hd1, bind_ok]; exact hc, ho, hr3, ?_, ?_⟩
  · intro hj
    rw [(netDDotR_h hn).1, hbit (by omega)]
  · intro hb
    obtain ⟨h1, h2, h3⟩ := netDDotR_h hn
    cases hb' : n.on
    · -- Turned on: in the last dot, the next M-cycle from `h = 1`.
      have hj : j = 3 := by
        by_contra hne
        have : n'.on = n.on := by rw [h1, hbit (by omega), hon' hj3]
        rw [hb, hb'] at this
        cases this
      rw [h3 hb', hj]
      rfl
    · have := h2 hb' (by rw [← h1, hb])
      have hh' := hh hb'
      push_cast
      omega

/-- The M-cycle's dots have such inputs. -/
theorem dots_in {x : McIn} {y : CerMcIn} (h : RMc x y) (l : NetLcdLine) :
    ForallAt (DotIn l y) 0 (mDotsN l.on x) (mDotsC l.on y) := by
  obtain ⟨hw, hadr, hlcd, hd, hdma⟩ := h
  refine ⟨?_, ?_, ?_, ?_, trivial⟩
  · exact ⟨⟨(hdma 0).1.alike, (hdma 0).2, hw, rfl, hd 0⟩, by simp, fun _ => rfl, hadr, by omega, by simp⟩
  · exact ⟨⟨(hdma 1).1.alike, (hdma 1).2, rfl, rfl, hd 1⟩, by simp, fun _ => rfl, by simp, by omega,
      by simp⟩
  · exact ⟨⟨(hdma 2).1.alike, (hdma 2).2, rfl, rfl, hd 2⟩, by simp, fun _ => rfl, by simp, by omega,
      fun _ _ h => landIn_byte h⟩
  · exact ⟨⟨(hdma 3).1.alike, (hdma 3).2, rfl, by simp [hlcd], hd 3⟩, by simp, by simp, by simp,
      by omega, fun _ _ h => landIn_byte h⟩

/-- The line's M-cycle steps, aligned, from its dot's: with the M-cycle's known
differences, and the next access's write of LCDC landed on ceres's line where it
aborts an object's fetch. -/
theorem m_steps_of (hL : LineDot) (kC : ceres_core.mode3.KaniFetchAborted)
    (kL : KaniClearLands) :
    ∀ l c, RM l c → ∀ x y, RMc x y → KM l c x y ∨
      ∃ os l' ps c', netM l x = ok (os, l') ∧ cerM c y = ok (ps, c') ∧
        List.Forall₂ (fun o p => o = p) os ps ∧ RML (clearIn l.on y) l' c' := by
  rintro l c ⟨hr, hal⟩ x y hxy
  have hon : lcdOn c.ppu = l.on := by
    rcases hr with ⟨k, hr⟩ | ⟨ho, hg, -⟩
    · exact rlcd_on hr
    · obtain ⟨-, hp, hmh, -, h161, -⟩ := hg
      rw [ho]
      exact scanPpu_lcdOn hp (by omega)
  have hl : ForallAt (DotIn l y) 0 (mDotsN l.on x) (mDotsC (lcdOn c.ppu) y) := by
    rw [hon]; exact dots_in hxy l
  rcases iterate_at (dot_steps hL kC kL l y) _ _ 0 hl l c
      ⟨hr.land, fun _ => rfl, fun hb => by simpa using hal hb⟩ with
    hk | ⟨os, l', ps, c', hn, hc, ho, hr', -, hh⟩
  · exact Or.inl hk
  · refine Or.inr ⟨os, l', ps, c', hn, hc, ho, hr', fun hb => ?_⟩
    have := hh hb
    simpa [mDotsN] using this

/-- The same from the dots' phases (`oam_phases`). -/
theorem m_steps (kE : ceres_core.rest.KaniScanEnded)
    (kC : ceres_core.mode3.KaniFetchAborted) (kL : KaniClearLands)
    (hP : ∀ k, StepsInto netWDot cerWDot RDIW (fun o p => o = p) KW (RLcd k)
      (fun n c => ∃ k', RLcd k' n c)) (hD : DmaStep) (hDS : DScanStep) :
    ∀ l c, RM l c → ∀ x y, RMc x y → KM l c x y ∨
      ∃ os l' ps c', netM l x = ok (os, l') ∧ cerM c y = ok (ps, c') ∧
        List.Forall₂ (fun o p => o = p) os ps ∧ RML (clearIn l.on y) l' c' :=
  m_steps_of (line_dot kE hP hD hDS) kC kL

/-- What each dot keeps, where it is no known difference, the M-cycle does. -/
theorem iterate_inv {Sn Sc In Ic On Oc : Type}
    {net : Sn → In → Result (On × Sn)} {cer : Sc → Ic → Result (Oc × Sc)}
    {RI : Nat → In → Ic → Prop} {RO : On → Oc → Prop} {K : Sn → Sc → In → Ic → Prop}
    {R P : Nat → Sn → Sc → Prop}
    (h : ∀ j, StepsInto net cer (RI j) RO K (R j) (R (j + 1)))
    (hP : ∀ j n c x y o n' p c', R j n c → RI j x y → ¬ K n c x y → net n x = ok (o, n') →
      cer c y = ok (p, c') → P j n c → P (j + 1) n' c') :
    ∀ (is : List In) (js : List Ic) (j : Nat), ForallAt RI j is js → ∀ n c, R j n c → P j n c →
      ¬ iterateK net cer K n c is js → ∀ os n' ps c', iterate net n is = ok (os, n') →
        iterate cer c js = ok (ps, c') → P (j + is.length) n' c' := by
  intro is
  induction is with
  | nil =>
    intro js j hl n c _ hp _ os n' ps c' hn hc
    cases js with
    | nil =>
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
      exact hp
    | cons _ _ => exact hl.elim
  | cons x xs ih =>
    intro js j hl n c hr hp hK os n' ps c' hn hc
    cases js with
    | nil => exact hl.elim
    | cons y ys =>
      obtain ⟨hxy, hl⟩ := hl
      have hK0 : ¬ K n c x y := fun hk => hK (Or.inl hk)
      obtain ⟨⟨o1, n1⟩, hn1, hn⟩ := bind_eq_ok hn
      obtain ⟨⟨os2, n2⟩, hn2, hn⟩ := bind_eq_ok hn
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
      obtain ⟨⟨p1, c1⟩, hc1, hc⟩ := bind_eq_ok hc
      obtain ⟨⟨ps2, c2⟩, hc2, hc⟩ := bind_eq_ok hc
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
      rcases h j n c hr x y hxy with hk | ⟨o, m, p, d, hm, hd, -, hr2⟩
      · exact absurd hk hK0
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hn1.symm.trans hm))
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hc1.symm.trans hd))
      have := ih ys (j + 1) hl n1 c1 hr2 (hP j n c x y _ _ _ _ hr hxy hK0 hn1 hc1 hp)
        (fun hk => hK (Or.inr ⟨_, _, _, _, hn1, hc1, hk⟩)) _ _ _ _ hn2 hc2
      rwa [show j + (x :: xs).length = j + 1 + xs.length by simp; omega]

end ceres_core.sketch.dmg.line
