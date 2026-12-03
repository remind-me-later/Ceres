import Sketch.DmgDma
import Sketch.Instance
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
    have hw := netLcdDot_h h
    have hf : (netPut l w).on = l.on ∧ (netPut l w).blocks.h = l.blocks.h := by
      cases w with
      | none => exact ⟨rfl, rfl⟩
      | some v =>
        simp only [netPut, netWrite_on, netWrite_blocks]
        exact ⟨trivial, (netWriteB_fields l.blocks v).2.1⟩
    rw [hf.1, hf.2] at hw
    exact hw

/-! ### The line's M-cycle -/

/-- The line's M-cycle's input: the CPU's OAM write; the LCD's bit as LCDC's
write, landing in the last dot, leaves it (`none`: no write to it); the four
dots' line inputs. -/
structure McIn where
  dma : Fin 4 → Option (Option OamWr)
  write : Option OamWr
  lcd : Option Bool
  dots : Fin 4 → LineIn

/-- The same on ceres, whose dots take the mixer's SCX. -/
structure CerMcIn where
  dma : Fin 4 → Option (DmaSeen × Option OamWr)
  write : Option OamWr
  lcd : Option Bool
  dots : Fin 4 → U8

/-- The M-cycle's dots on the netlist's line, its LCD on or not (`on`). -/
def mDotsN (on : Bool) (x : McIn) : List DIn :=
  [(x.dma 0, (x.write, (on, x.dots 0))), (x.dma 1, (none, (on, x.dots 1))),
    (x.dma 2, (none, (on, x.dots 2))), (x.dma 3, (none, (x.lcd.getD on, x.dots 3)))]

/-- On ceres's. -/
def mDotsC (on : Bool) (y : CerMcIn) : List CerDIn :=
  [(y.dma 0, (y.write, (on, y.dots 0))), (y.dma 1, (none, (on, y.dots 1))),
    (y.dma 2, (none, (on, y.dots 2))), (y.dma 3, (none, (y.lcd.getD on, y.dots 3)))]

/-- The netlist's line's M-cycle: whether mode 3 ended in each dot. -/
def netM (l : NetLcdLine) (x : McIn) : Result (List Bool × NetLcdLine) :=
  iterate netDDot l (mDotsN l.on x)

/-- Ceres's. -/
noncomputable def cerM (c : CerFull) (y : CerMcIn) : Result (List Bool × CerFull) :=
  iterate cerDDot c (mDotsC (lcdOn c.ppu) y)

/-- Related inputs: the same OAM write, to OAM, and LCD's bit; the dots'
inputs related. -/
def RMc (x : McIn) (y : CerMcIn) : Prop :=
  x.write = y.write ∧ (∀ w, x.write = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
    x.lcd = y.lcd ∧ (∀ d, RDI (x.dots d) (y.dots d)) ∧
    (∀ d, x.dma d = (y.dma d).map Prod.snd ∧
      ∀ w, x.dma d = some (some w) → 65024 ≤ w.1.val ∧ w.1.val < 65184)

/-- An OAM write the line leaves out, by what ceres is doing (`WriteK`
without its clauses on the write's address and dot). -/
def WriteM (c : CerFull) : Prop :=
  CerOdd c.ppu ∨ (c.mh.val ≤ 161 ∧ scanState c.ppu.pace.state = true) ∨
    c.ppu.pace.state = .HBlankStart ∨ c.loop.pace.state = .HBlankStart ∨
    c.ppu.pace.state = .FirstLineMode3 ∨ c.ppu.pace.state = .FirstLinePalettesLock ∨
    c.ppu.pace.state = .FirstLineVramLock

/-- A dot's known differences in an M-cycle: `KW`'s, the write's `WriteM`. -/
def KMDot (n : NetLcdLine) (c : CerFull) (i : WIn) (j : CerWIn) : Prop :=
  KLcd n c i.2 j.2 ∨ ∃ w, i.1 = some w ∧ (WriteM c ∨
    KLcd (netWrite n w) { c with ppu := ceres_core.oam_write.setOam c.ppu (w.1.val - 65024) w.2 }
      i.2 j.2)

/-- The same with the DMA: a DMA the line leaves out (`KDma`), or, none on,
the dot's. -/
def KDDot (n : NetLcdLine) (c : CerFull) (x : DIn) (y : CerDIn) : Prop :=
  (x.1 ≠ none ∧ KDma n x) ∨ (x.1 = none ∧ KMDot n c x.2 y.2)

/-- The M-cycle's known differences: one of its dots'. -/
def KM (l : NetLcdLine) (c : CerFull) (x : McIn) (y : CerMcIn) : Prop :=
  iterateK netDDot cerDDot KDDot l c (mDotsN l.on x) (mDotsC (lcdOn c.ppu) y)

/-- An M-cycle starts at E: with the LCD on, at `h = 1` (mod 8). -/
def Aligned (l : NetLcdLine) : Prop := l.on = true → l.blocks.h.val % 8 = 1

/-- The line's relation at an M-cycle's start. -/
def RM (l : NetLcdLine) (c : CerFull) : Prop := (∃ k, RLcd k l c) ∧ Aligned l

/-- The line's relation from the LCD off, which is how both sides power on:
the netlist's line as the reset holds it (`OffN`), ceres's PPU off
(`off_at`), the line drawn and OAM's X and Y alike. -/
theorem rm_off {l : NetLcdLine} {c : CerFull} (hon : l.on = false) (hl : OffN l.blocks)
    (hat : ppu.display.glue.lcd.off_at c.ppu = ok true)
    (hline : ppu.display.glue.scan.line_of c.ppu = ok l.blocks.line)
    (hxy : OamXY c.ppu l.blocks.oamX l.blocks.oamY) : RM l c :=
  ⟨⟨.off, hon, hl, hat, hline, hxy⟩, fun h => absurd h (by simp [hon])⟩

/-- The dot with the DMA on, as `dma_dot` has it: what the M-cycle takes. -/
def DmaStep : Prop :=
  ∀ (k : Phase) (n : NetLcdLine) (c : CerFull) (x : DIn) (y : CerDIn) (w : Option OamWr),
    RLcd k n c → RDID x y → x.1 = some w → ¬ KDma n x →
    ∃ o n' c', netDDot n x = ok (o, n') ∧ cerDDot c y = ok (o, c') ∧ ∃ k', RLcd k' n' c'

/-- The line's M-cycle steps, aligned: from the dots' phases (`oam_phases`),
with the M-cycle's known differences. -/
theorem m_steps
    (hP : ∀ k, StepsInto netWDot cerWDot RDIW (fun o p => o = p) KW (RLcd k)
      (fun n c => ∃ k', RLcd k' n c)) (hD : DmaStep) :
    Steps netM cerM RMc (List.Forall₂ (fun o p => o = p)) KM RM := by
  rintro l c ⟨⟨k, hr⟩, hal⟩ x y ⟨hw, hadr, hlcd, hd, hdma⟩
  have hon := rlcd_on hr
  -- By the dot's place: related, at the dot's half dot, the LCD as it was.
  let R : Nat → NetLcdLine → CerFull → Prop := fun j n d =>
    (∃ k', RLcd k' n d) ∧ (j ≤ 3 → n.on = l.on) ∧
      (n.on = true → n.blocks.h.val % 8 = (1 + 2 * (j : Int)) % 8)
  let RI : Nat → DIn → CerDIn → Prop := fun j i i' =>
    RDID i i' ∧ (j ≠ 0 → i.2.1 = none) ∧ (j < 3 → i.2.2.1 = l.on) ∧
      (∀ w, i.2.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧ j ≤ 3
  have hstep : ∀ j, StepsInto netDDot cerDDot (RI j) (fun o p => o = p) KDDot (R j)
      (R (j + 1)) := by
    rintro j n d ⟨⟨k', hr'⟩, hon', hh⟩ i i' ⟨hi, hnone, hbit, hadr', hj3⟩
    -- The dot on either side, a known difference or not.
    have hdot : KDDot n d i i' ∨ ∃ o n' p d', netDDot n i = ok (o, n') ∧ cerDDot d i' = ok (p, d') ∧
        o = p ∧ ∃ k2, RLcd k2 n' d' := ?hd
    case hd =>
      cases hx : i.1 with
      | some w =>
        by_cases hK : KDma n i
        · exact Or.inl (Or.inl ⟨by simp [hx], hK⟩)
        · obtain ⟨o, n', d', hn, hc, hr2⟩ := hD k' n d i i' w hr' hi hx hK
          exact Or.inr ⟨o, n', o, d', hn, hc, rfl, hr2⟩
      | none =>
        have hy : i'.1 = none := by
          have := hi.1
          rw [hx] at this
          cases h : i'.1 with
          | none => rfl
          | some e => rw [h] at this; cases this
        rcases hP k' n d hr' i.2 i'.2 hi.2.2 with hK | ⟨o, n', p, d', hn, hc, ho, hr2⟩
        · refine Or.inl (Or.inr ⟨hx, ?_⟩)
          rcases hK with hK | ⟨w, hiw, hK | hK⟩
          · exact Or.inl hK
          · refine Or.inr ⟨w, hiw, Or.inl ?_⟩
            have hj0 : j = 0 := by
              by_contra h0
              rw [hnone h0] at hiw
              cases hiw
            subst hj0
            have hE : n.blocks.h.val % 8 = 1 := by
              cases hb : n.on
              · rw [rlcd_off_h hr' hb]; rfl
              · simpa using hh hb
            have hbn : i.2.2.1 = n.on := by rw [hbit (by omega), hon' (by omega)]
            rcases hK with h1 | h2 | h3 | hrest
            · exact absurd (hadr' w hiw) h1
            · exact absurd hE h2
            · exact absurd hbn h3
            · exact hrest
          · exact Or.inr ⟨w, hiw, Or.inr hK⟩
        · exact Or.inr ⟨o, n', p, d', by simp [netDDot, hx, hn], by simp [cerDDot, hy, hc], ho, hr2⟩
    rcases hdot with hK | ⟨o, n', p, d', hn, hc, ho, hr2⟩
    · exact Or.inl hK
    right
    refine ⟨o, n', p, d', hn, hc, ho, hr2, ?_, ?_⟩
    · intro hj
      rw [(netDDot_h hn).1, hbit (by omega)]
    · intro hb
      obtain ⟨h1, h2, h3⟩ := netDDot_h hn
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
  have hl : ForallAt RI 0 (mDotsN l.on x) (mDotsC (lcdOn c.ppu) y) := by
    rw [hon]
    refine ⟨?_, ?_, ?_, ?_, trivial⟩
    · exact ⟨⟨(hdma 0).1, (hdma 0).2, hw, rfl, hd 0⟩, by simp, fun _ => rfl, hadr, by omega⟩
    · exact ⟨⟨(hdma 1).1, (hdma 1).2, rfl, rfl, hd 1⟩, by simp, fun _ => rfl, by simp, by omega⟩
    · exact ⟨⟨(hdma 2).1, (hdma 2).2, rfl, rfl, hd 2⟩, by simp, fun _ => rfl, by simp, by omega⟩
    · exact ⟨⟨(hdma 3).1, (hdma 3).2, rfl, by simp [hlcd], hd 3⟩, by simp, by simp, by simp,
        by omega⟩
  rcases iterate_at hstep _ _ 0 hl l c ⟨⟨k, hr⟩, fun _ => rfl, fun hb => by simpa using hal hb⟩ with
    hk | ⟨os, l', ps, c', hn, hc, ho, hr', -, hh⟩
  · exact Or.inl hk
  · refine Or.inr ⟨os, l', ps, c', hn, hc, ho, hr', fun hb => ?_⟩
    have := hh hb
    simpa [mDotsN] using this

/-! ### The registers the CPU's next access writes

Ceres's LCDC write lands 2 half dots before its access (`mapping-lcdc-write`)
and its SCX write reaches the mixer from the dot at `h = 7` (mod 8)
(`mapping-scx-write`): in the last dot of the M-cycle before the access's.
The line's M-cycle takes them apart from its own access's part (`Ahead`),
and the mixer's SCX, a level between writes, is a register beside the
line. -/

/-- What the CPU's next access writes of the line's registers: LCDC's bit 7,
the mixer's SCX (`none`: not written). -/
structure Ahead where
  lcd : Option Bool
  scx : Option U8

/-- Nothing written. -/
def Ahead.hold : Ahead := ⟨none, none⟩

/-- The line's part of the M-cycle's own access, on the netlist's side: the
OAM DMA in each dot, if it is on, with the byte it writes; the CPU's OAM write, and each dot's inputs render takes that the scan does not
drive. -/
structure LineAcc where
  dma : Fin 4 → Option (Option OamWr)
  write : Option OamWr
  free : Fin 4 → ceres_core.ppu.display.background.relation.rest.Free ×
    ceres_core.ppu.display.background.relation.rest.Free

/-- The mixer's SCX in the M-cycle's dots: the register's, the last dot's as
the write to come leaves it. -/
def scxAt (s : U8) (a : Ahead) (d : Fin 4) : U8 := if d = 3 then a.scx.getD s else s

/-- The netlist's line's M-cycle, with the mixer's SCX beside it. -/
def netS (l : NetLcdLine × U8) (x : LineAcc × Ahead) : Result (List Bool × (NetLcdLine × U8)) := do
  let (o, l') ← netM l.1 ⟨x.1.dma, x.1.write, x.2.lcd, fun d => ((0#u8, 0#u8), (x.1.free d, scxAt l.2 x.2 d))⟩
  ok (o, (l', x.2.scx.getD l.2))

/-- Ceres's part of the access: the DMA as the PPU sees it in each dot, with
the byte it writes, and the CPU's OAM write. -/
structure CerLineAcc where
  dma : Fin 4 → Option (DmaSeen × Option OamWr)
  write : Option OamWr

/-- Ceres's. -/
noncomputable def cerS (c : CerFull × U8) (y : CerLineAcc × Ahead) :
    Result (List Bool × (CerFull × U8)) := do
  let (o, c') ← cerM c.1 ⟨y.1.dma, y.1.write, y.2.lcd, scxAt c.2 y.2⟩
  ok (o, (c', y.2.scx.getD c.2))

/-- Related accesses: the same OAM write, to OAM, the DMA on alike in each
dot with the same write, to OAM. -/
def RAccS (x : LineAcc) (y : CerLineAcc) : Prop :=
  x.write = y.write ∧ (∀ w, x.write = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
    ∀ d, x.dma d = (y.dma d).map Prod.snd ∧
      ∀ w, x.dma d = some (some w) → 65024 ≤ w.1.val ∧ w.1.val < 65184

/-- Related inputs: the accesses', and the same registers written. -/
def RSc (x : LineAcc × Ahead) (y : CerLineAcc × Ahead) : Prop := RAccS x.1 y.1 ∧ x.2 = y.2

/-- The line's relation with the register: the same SCX. -/
def RS (l : NetLcdLine × U8) (c : CerFull × U8) : Prop := RM l.1 c.1 ∧ l.2 = c.2

/-- Its known differences: the line's M-cycle's. -/
def KS (l : NetLcdLine × U8) (c : CerFull × U8) (x : LineAcc × Ahead) (y : CerLineAcc × Ahead) :
    Prop :=
  KM l.1 c.1 ⟨x.1.dma, x.1.write, x.2.lcd, fun d => ((0#u8, 0#u8), (x.1.free d, scxAt l.2 x.2 d))⟩
    ⟨y.1.dma, y.1.write, y.2.lcd, scxAt c.2 y.2⟩

/-- The line's M-cycle steps with the registers the next access writes. -/
theorem s_steps
    (hP : ∀ k, StepsInto netWDot cerWDot RDIW (fun o p => o = p) KW (RLcd k)
      (fun n c => ∃ k', RLcd k' n c)) (hD : DmaStep) :
    Steps netS cerS RSc (fun o p => o = p) KS RS := by
  rintro ⟨l, s⟩ ⟨c, t⟩ ⟨hr, hst⟩ ⟨⟨e, w, f⟩, a⟩ ⟨⟨e', w'⟩, a'⟩ ⟨⟨hw, hadr, hdma⟩, ha⟩
  simp only at hst hw ha hadr hdma
  subst hst hw ha
  rcases m_steps hP hD l c hr ⟨e, w, a.lcd, fun d => ((0#u8, 0#u8), (f d, scxAt s a d))⟩
      ⟨e', w, a.lcd, scxAt s a⟩ ⟨rfl, hadr, rfl, fun _ => rfl, hdma⟩ with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
  · exact Or.inl hk
  · exact Or.inr ⟨o, (l', a.scx.getD s), p, (c', a.scx.getD s), by simp [netS, hn],
      by simp [cerS, hc], ceres_core.sketch.forall2_eq_list ho, hr', rfl⟩

end ceres_core.sketch.dmg.line
