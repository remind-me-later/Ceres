import Ceres.Bisim.Compose
open Aeneas Aeneas.Std Result

/-!
# A block closed with its driver

The CPU decides an M-cycle's bus access from its own state, the blocks on
the bus step with it, and the CPU takes what they give back (the byte read,
the interrupt taken). `close` is that loop, cut at the CPU's state, and
`Steps.close` carries the blocks' one-step claim and the driver's two
claims over to the closed machine.
-/

namespace ceres_core.bisim


/-- A block `b` driven by a machine with state `Sd`: the driver's state and
the outside input `x` give the block's input (`out`), the block steps, and
the driver takes the block's output (`next`). -/
def close {Sd Sb X I O : Type} (out : Sd → X → I) (next : Sd → X → O → Result Sd)
    (b : Sb → I → Result (O × Sb)) : Sd × Sb → X → Result (O × (Sd × Sb)) :=
  fun s x => do
    let (o, sb) ← b s.2 (out s.1 x)
    let sd ← next s.1 x o
    ok (o, (sd, sb))

/-- If the block steps (`hB`), related drivers give it related inputs
(`hOut`), and related drivers take related outputs to related drivers
(`hNext`), the closed machines step, with the block's known differences on
the input the driver gives. -/
theorem Steps.close {Sdn Sdc Sbn Sbc Xn Xc In Ic On Oc : Type}
    {outN : Sdn → Xn → In} {outC : Sdc → Xc → Ic}
    {nextN : Sdn → Xn → On → Result Sdn} {nextC : Sdc → Xc → Oc → Result Sdc}
    {nb : Sbn → In → Result (On × Sbn)} {cb : Sbc → Ic → Result (Oc × Sbc)}
    {RX : Xn → Xc → Prop} {RI : In → Ic → Prop} {RO : On → Oc → Prop}
    {K : Sbn → Sbc → In → Ic → Prop} {RD : Sdn → Sdc → Prop} {RB : Sbn → Sbc → Prop}
    (hB : Steps nb cb RI RO K RB)
    (hOut : ∀ dn dc x y, RD dn dc → RX x y → RI (outN dn x) (outC dc y))
    (hNext : ∀ dn dc x y o p, RD dn dc → RX x y → RO o p →
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc y p = ok dc' ∧ RD dn' dc') :
    Steps (close outN nextN nb) (close outC nextC cb) RX RO
      (fun s t x y => K s.2 t.2 (outN s.1 x) (outC t.1 y)) (fun n c => RD n.1 c.1 ∧ RB n.2 c.2) := by
  rintro ⟨dn, bn⟩ ⟨dc, bc⟩ ⟨hd, hb⟩ x y hxy
  rcases hB bn bc hb (outN dn x) (outC dc y) (hOut dn dc x y hd hxy) with
    k | ⟨o, bn', p, bc', hn, hc, ho, hb'⟩
  · exact Or.inl k
  · obtain ⟨dn', dc', hnn, hnc, hd'⟩ := hNext dn dc x y o p hd hxy ho
    refine Or.inr ⟨o, (dn', bn'), p, (dc', bc'), ?_, ?_, ho, hd', hb'⟩
    · unfold ceres_core.bisim.close
      simp [hn, hnn]
    · unfold ceres_core.bisim.close
      simp [hc, hnc]

/-! ### A driver whose next access reaches into this step

Some of what the driver does in its next step reaches the block in this
one's end (the CPU's write of LCDC, which lands before its access), and may
depend on what this step gave the driver (the byte it read). The block
takes it as an input beside the driver's (`W`), and the closed step finds it
by a probe: the block steps with nothing to come (`hold`), the driver takes
that and gives its next input, whose part to come (`ahead`) the block's real
step takes.

It is the machine meant where the probe's driver and the real step's give
the same part to come: where the outputs the driver decides it by do not
depend on it (the CPU reads before the last dot). The claim, which compares
two such machines, does not need it. -/

/-- The driver's closure with a probe. -/
def closeAhead {Sd Sb X I W O : Type} (out : Sd → X → I) (ahead : I → W) (hold : W)
    (next : Sd → X → O → Result Sd) (b : Sb → (I × W) × X → Result (O × Sb)) :
    Sd × Sb → X → Result (O × (Sd × Sb)) :=
  fun s x => do
    let (o0, _) ← b s.2 ((out s.1 x, hold), x)
    let d0 ← next s.1 x o0
    let (o, sb) ← b s.2 ((out s.1 x, ahead (out d0 x)), x)
    let sd ← next s.1 x o
    ok (o, (sd, sb))

/-- Its known differences: the block's on the probe, or on the real step
the probe leads both sides to. -/
-- @composes
def closeAheadK {Sdn Sdc Sbn Sbc X In Ic Wn Wc On Oc : Type}
    (outN : Sdn → X → In) (outC : Sdc → X → Ic)
    (aheadN : In → Wn) (aheadC : Ic → Wc) (holdN : Wn) (holdC : Wc)
    (nextN : Sdn → X → On → Result Sdn) (nextC : Sdc → X → Oc → Result Sdc)
    (nb : Sbn → (In × Wn) × X → Result (On × Sbn)) (cb : Sbc → (Ic × Wc) × X → Result (Oc × Sbc))
    (K : Sbn → Sbc → (In × Wn) × X → (Ic × Wc) × X → Prop) :
    Sdn × Sbn → Sdc × Sbc → X → X → Prop :=
  fun s t x y =>
    K s.2 t.2 ((outN s.1 x, holdN), x) ((outC t.1 y, holdC), y) ∨
    ∃ o sb p tb d e, nb s.2 ((outN s.1 x, holdN), x) = ok (o, sb) ∧
      cb t.2 ((outC t.1 y, holdC), y) = ok (p, tb) ∧
      nextN s.1 x o = ok d ∧ nextC t.1 y p = ok e ∧
      K s.2 t.2 ((outN s.1 x, aheadN (outN d x)), x) ((outC t.1 y, aheadC (outC e y)), y)

/-- Where the block's known differences do not hold, the closure's do not. -/
theorem closeAheadK_none {Sdn Sdc Sbn Sbc X In Ic Wn Wc On Oc : Type}
    {outN : Sdn → X → In} {outC : Sdc → X → Ic}
    {aheadN : In → Wn} {aheadC : Ic → Wc} {holdN : Wn} {holdC : Wc}
    {nextN : Sdn → X → On → Result Sdn} {nextC : Sdc → X → Oc → Result Sdc}
    {nb : Sbn → (In × Wn) × X → Result (On × Sbn)} {cb : Sbc → (Ic × Wc) × X → Result (Oc × Sbc)}
    {K : Sbn → Sbc → (In × Wn) × X → (Ic × Wc) × X → Prop} (h : ∀ n c i j, ¬ K n c i j)
    (s : Sdn × Sbn) (t : Sdc × Sbc) (x y : X) :
    ¬ closeAheadK outN outC aheadN aheadC holdN holdC nextN nextC nb cb K s t x y := by
  rintro (hk | ⟨_, _, _, _, _, _, -, -, -, -, hk⟩) <;> exact h _ _ _ _ hk

/-- If the block steps, what is to come related beside the driver's input,
the closures with a probe step. -/
-- @assumes next-access-from-reads
theorem Steps.closeAhead {Sdn Sdc Sbn Sbc X In Ic Wn Wc On Oc : Type}
    {outN : Sdn → X → In} {outC : Sdc → X → Ic}
    {aheadN : In → Wn} {aheadC : Ic → Wc} {holdN : Wn} {holdC : Wc}
    {nextN : Sdn → X → On → Result Sdn} {nextC : Sdc → X → Oc → Result Sdc}
    {nb : Sbn → (In × Wn) × X → Result (On × Sbn)} {cb : Sbc → (Ic × Wc) × X → Result (Oc × Sbc)}
    {RI : In → Ic → Prop} {RW : Wn → Wc → Prop} {RO : On → Oc → Prop}
    {K : Sbn → Sbc → (In × Wn) × X → (Ic × Wc) × X → Prop}
    {RD : Sdn → Sdc → Prop} {RB : Sbn → Sbc → Prop}
    (hB : Steps nb cb (fun i j => (RI i.1.1 j.1.1 ∧ RW i.1.2 j.1.2) ∧ i.2 = j.2) RO K RB)
    (hOut : ∀ dn dc x y, RD dn dc → x = y → RI (outN dn x) (outC dc y))
    (hHold : RW holdN holdC) (hAhead : ∀ i j, RI i j → RW (aheadN i) (aheadC j))
    (hNext : ∀ dn dc (x y : X) o p, RD dn dc → x = y → RO o p →
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc y p = ok dc' ∧ RD dn' dc') :
    Steps (closeAhead outN aheadN holdN nextN nb) (closeAhead outC aheadC holdC nextC cb)
      (fun x y => x = y) RO
      (closeAheadK outN outC aheadN aheadC holdN holdC nextN nextC nb cb K)
      (fun n c => RD n.1 c.1 ∧ RB n.2 c.2) := by
  rintro ⟨dn, bn⟩ ⟨dc, bc⟩ ⟨hd, hb⟩ x y hxy
  have hi := hOut dn dc x y hd hxy
  rcases hB bn bc hb ((outN dn x, holdN), x) ((outC dc y, holdC), y) ⟨⟨hi, hHold⟩, hxy⟩ with
    k | ⟨o0, b0, p0, c0, hn0, hc0, ho0, -⟩
  · exact Or.inl (Or.inl k)
  obtain ⟨d, e, hd1, he1, hde⟩ := hNext dn dc x y o0 p0 hd hxy ho0
  rcases hB bn bc hb ((outN dn x, aheadN (outN d x)), x) ((outC dc y, aheadC (outC e y)), y)
      ⟨⟨hi, hAhead _ _ (hOut d e x y hde hxy)⟩, hxy⟩ with
    k | ⟨o, bn', p, bc', hn, hc, ho, hb'⟩
  · exact Or.inl (Or.inr ⟨o0, b0, p0, c0, d, e, hn0, hc0, hd1, he1, k⟩)
  obtain ⟨dn', dc', hnn, hnc, hd'⟩ := hNext dn dc x y o p hd hxy ho
  refine Or.inr ⟨o, (dn', bn'), p, (dc', bc'), ?_, ?_, ho, hd', hb'⟩
  · unfold ceres_core.bisim.closeAhead
    simp [hn0, hd1, hn, hnn]
  · unfold ceres_core.bisim.closeAhead
    simp [hc0, he1, hc, hnc]

/-! ### A driver with known differences of its own

The CPU is such a driver, but its claims leave cases out (`KD` for the
access it gives, `KN` for what it takes back). The closure's known
differences are then the block's, as above, and the driver's: on its access
in this step, on what it takes from the probe, on the access the probe leads
it to, and on what it takes from the real step. -/

/-- The closure's known differences with the driver's. -/
-- @composes
def closeAheadKD {Sdn Sdc Sbn Sbc X In Ic Wn Wc On Oc : Type}
    (outN : Sdn → X → In) (outC : Sdc → X → Ic)
    (aheadN : In → Wn) (aheadC : Ic → Wc) (holdN : Wn) (holdC : Wc)
    (nextN : Sdn → X → On → Result Sdn) (nextC : Sdc → X → Oc → Result Sdc)
    (nb : Sbn → (In × Wn) × X → Result (On × Sbn)) (cb : Sbc → (Ic × Wc) × X → Result (Oc × Sbc))
    (K : Sbn → Sbc → (In × Wn) × X → (Ic × Wc) × X → Prop)
    (KD : Sdn → Sdc → X → Prop) (KN : Sdn → Sdc → X → On → Oc → Prop) :
    Sdn × Sbn → Sdc × Sbc → X → X → Prop :=
  fun s t x y =>
    KD s.1 t.1 x ∨
    K s.2 t.2 ((outN s.1 x, holdN), x) ((outC t.1 y, holdC), y) ∨
    ∃ o0 b0 p0 c0, nb s.2 ((outN s.1 x, holdN), x) = ok (o0, b0) ∧
      cb t.2 ((outC t.1 y, holdC), y) = ok (p0, c0) ∧
      (KN s.1 t.1 x o0 p0 ∨ ∃ d e, nextN s.1 x o0 = ok d ∧ nextC t.1 y p0 = ok e ∧
        (KD d e x ∨
          K s.2 t.2 ((outN s.1 x, aheadN (outN d x)), x) ((outC t.1 y, aheadC (outC e y)), y) ∨
          ∃ o bn p bc, nb s.2 ((outN s.1 x, aheadN (outN d x)), x) = ok (o, bn) ∧
            cb t.2 ((outC t.1 y, aheadC (outC e y)), y) = ok (p, bc) ∧ KN s.1 t.1 x o p))

/-- `Steps.closeAhead` with a driver that has known differences: where it
gives related accesses but on `KD`, and takes related outputs to related
states but on `KN`. -/
-- @assumes next-access-from-reads
theorem Steps.closeAheadD {Sdn Sdc Sbn Sbc X In Ic Wn Wc On Oc : Type}
    {outN : Sdn → X → In} {outC : Sdc → X → Ic}
    {aheadN : In → Wn} {aheadC : Ic → Wc} {holdN : Wn} {holdC : Wc}
    {nextN : Sdn → X → On → Result Sdn} {nextC : Sdc → X → Oc → Result Sdc}
    {nb : Sbn → (In × Wn) × X → Result (On × Sbn)} {cb : Sbc → (Ic × Wc) × X → Result (Oc × Sbc)}
    {RI : In → Ic → Prop} {RW : Wn → Wc → Prop} {RO : On → Oc → Prop}
    {K : Sbn → Sbc → (In × Wn) × X → (Ic × Wc) × X → Prop}
    {KD : Sdn → Sdc → X → Prop} {KN : Sdn → Sdc → X → On → Oc → Prop}
    {RD : Sdn → Sdc → Prop} {RB : Sbn → Sbc → Prop}
    (hB : Steps nb cb (fun i j => (RI i.1.1 j.1.1 ∧ RW i.1.2 j.1.2) ∧ i.2 = j.2) RO K RB)
    (hOut : ∀ dn dc x, RD dn dc → KD dn dc x ∨ RI (outN dn x) (outC dc x))
    (hHold : RW holdN holdC) (hAhead : ∀ i j, RI i j → RW (aheadN i) (aheadC j))
    (hNext : ∀ dn dc (x : X) o p, RD dn dc → RO o p → KN dn dc x o p ∨
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc x p = ok dc' ∧ RD dn' dc') :
    Steps (ceres_core.bisim.closeAhead outN aheadN holdN nextN nb)
      (ceres_core.bisim.closeAhead outC aheadC holdC nextC cb)
      (fun x y => x = y) RO
      (closeAheadKD outN outC aheadN aheadC holdN holdC nextN nextC nb cb K KD KN)
      (fun n c => RD n.1 c.1 ∧ RB n.2 c.2) := by
  rintro ⟨dn, bn⟩ ⟨dc, bc⟩ ⟨hd, hb⟩ x y rfl
  rcases hOut dn dc x hd with kd | hi
  · exact Or.inl (Or.inl kd)
  rcases hB bn bc hb ((outN dn x, holdN), x) ((outC dc x, holdC), x) ⟨⟨hi, hHold⟩, rfl⟩ with
    k | ⟨o0, b0, p0, c0, hn0, hc0, ho0, -⟩
  · exact Or.inl (Or.inr (Or.inl k))
  rcases hNext dn dc x o0 p0 hd ho0 with kn | ⟨d, e, hd1, he1, hde⟩
  · exact Or.inl (Or.inr (Or.inr ⟨o0, b0, p0, c0, hn0, hc0, Or.inl kn⟩))
  rcases hOut d e x hde with kd' | hi'
  · exact Or.inl (Or.inr (Or.inr ⟨o0, b0, p0, c0, hn0, hc0,
      Or.inr ⟨d, e, hd1, he1, Or.inl kd'⟩⟩))
  rcases hB bn bc hb ((outN dn x, aheadN (outN d x)), x) ((outC dc x, aheadC (outC e x)), x)
      ⟨⟨hi, hAhead _ _ hi'⟩, rfl⟩ with
    k | ⟨o, bn', p, bc', hn, hc, ho, hb'⟩
  · exact Or.inl (Or.inr (Or.inr ⟨o0, b0, p0, c0, hn0, hc0,
      Or.inr ⟨d, e, hd1, he1, Or.inr (Or.inl k)⟩⟩))
  rcases hNext dn dc x o p hd ho with kn | ⟨dn', dc', hnn, hnc, hd'⟩
  · exact Or.inl (Or.inr (Or.inr ⟨o0, b0, p0, c0, hn0, hc0,
      Or.inr ⟨d, e, hd1, he1, Or.inr (Or.inr ⟨o, bn', p, bc', hn, hc, kn⟩)⟩⟩))
  refine Or.inr ⟨o, (dn', bn'), p, (dc', bc'), ?_, ?_, ho, hd', hb'⟩
  · unfold ceres_core.bisim.closeAhead
    simp [hn0, hd1, hn, hnn]
  · unfold ceres_core.bisim.closeAhead
    simp [hc0, he1, hc, hnc]

/-! ### What the closure holds between two steps

The relation of a closed block may leave out what only its steps give it: that
what its state holds fits the access its driver gives next. `Inv` is that, held
beside the relation; with it the block's known differences `K` are `K'`'s, none of
which its step then is, and `E` names the states the claim leaves out at once. -/

/-- `Steps.closeAheadD` with `Inv` held beside the relation, and the smaller
known differences it leaves. -/
-- @assumes next-access-from-reads
theorem Steps.closeAheadD_held {Sdn Sdc Sbn Sbc X In Ic Wn Wc On Oc : Type}
    {outN : Sdn → X → In} {outC : Sdc → X → Ic}
    {aheadN : In → Wn} {aheadC : Ic → Wc} {holdN : Wn} {holdC : Wc}
    {nextN : Sdn → X → On → Result Sdn} {nextC : Sdc → X → Oc → Result Sdc}
    {nb : Sbn → (In × Wn) × X → Result (On × Sbn)} {cb : Sbc → (Ic × Wc) × X → Result (Oc × Sbc)}
    {RI : In → Ic → Prop} {RW : Wn → Wc → Prop} {RO : On → Oc → Prop}
    {K K' : Sbn → Sbc → (In × Wn) × X → (Ic × Wc) × X → Prop}
    {KD : Sdn → Sdc → X → Prop} {KN : Sdn → Sdc → X → On → Oc → Prop}
    {RD : Sdn → Sdc → Prop} {RB : Sbn → Sbc → Prop}
    {E Inv : Sdn × Sbn → Sdc × Sbc → Prop}
    (hB : Steps nb cb (fun i j => (RI i.1.1 j.1.1 ∧ RW i.1.2 j.1.2) ∧ i.2 = j.2) RO K RB)
    (hOut : ∀ dn dc x, RD dn dc → KD dn dc x ∨ RI (outN dn x) (outC dc x))
    (hHold : RW holdN holdC) (hAhead : ∀ i j, RI i j → RW (aheadN i) (aheadC j))
    (hNext : ∀ dn dc (x : X) o p, RD dn dc → RO o p → KN dn dc x o p ∨
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc x p = ok dc' ∧ RD dn' dc')
    (hK : ∀ s t w v x, RD s.1 t.1 → RB s.2 t.2 → Inv s t → ¬ E s t → ¬ KD s.1 t.1 x →
      RI (outN s.1 x) (outC t.1 x) → RW w v →
      K s.2 t.2 ((outN s.1 x, w), x) ((outC t.1 x, v), x) →
      K' s.2 t.2 ((outN s.1 x, w), x) ((outC t.1 x, v), x))
    (hI : ∀ s t x o0 b0 p0 c0 d e o b p c d' e', RD s.1 t.1 → RB s.2 t.2 → Inv s t → ¬ E s t →
      ¬ KD s.1 t.1 x →
      -- The probe.
      nb s.2 ((outN s.1 x, holdN), x) = ok (o0, b0) →
      cb t.2 ((outC t.1 x, holdC), x) = ok (p0, c0) → RO o0 p0 → ¬ KN s.1 t.1 x o0 p0 →
      nextN s.1 x o0 = ok d → nextC t.1 x p0 = ok e → ¬ KD d e x → RI (outN d x) (outC e x) →
      -- The step, no known difference.
      ¬ K' s.2 t.2 ((outN s.1 x, aheadN (outN d x)), x) ((outC t.1 x, aheadC (outC e x)), x) →
      nb s.2 ((outN s.1 x, aheadN (outN d x)), x) = ok (o, b) →
      cb t.2 ((outC t.1 x, aheadC (outC e x)), x) = ok (p, c) → RO o p → ¬ KN s.1 t.1 x o p →
      nextN s.1 x o = ok d' → nextC t.1 x p = ok e' → RD d' e' → RB b c → Inv (d', b) (e', c)) :
    Steps (ceres_core.bisim.closeAhead outN aheadN holdN nextN nb)
      (ceres_core.bisim.closeAhead outC aheadC holdC nextC cb)
      (fun x y => x = y) RO
      (fun s t x y => E s t ∨
        closeAheadKD outN outC aheadN aheadC holdN holdC nextN nextC nb cb K' KD KN s t x y)
      (fun n c => (RD n.1 c.1 ∧ RB n.2 c.2) ∧ Inv n c) := by
  rintro ⟨dn, bn⟩ ⟨dc, bc⟩ ⟨⟨hd, hb⟩, hi0⟩ x y rfl
  by_cases hE : E (dn, bn) (dc, bc)
  · exact Or.inl (Or.inl hE)
  by_cases hKD : KD dn dc x
  · exact Or.inl (Or.inr (Or.inl hKD))
  have hi := (hOut dn dc x hd).resolve_left hKD
  have mono := fun w v hw k => hK (dn, bn) (dc, bc) w v x hd hb hi0 hE hKD hi hw k
  suffices h : closeAheadKD outN outC aheadN aheadC holdN holdC nextN nextC nb cb K' KD KN
      (dn, bn) (dc, bc) x x ∨ ∃ o s' p t', ceres_core.bisim.closeAhead outN aheadN holdN nextN nb
        (dn, bn) x = ok (o, s') ∧ ceres_core.bisim.closeAhead outC aheadC holdC nextC cb
        (dc, bc) x = ok (p, t') ∧ RO o p ∧ (RD s'.1 t'.1 ∧ RB s'.2 t'.2) ∧ Inv s' t' from
    h.imp_left Or.inr
  rcases hB bn bc hb ((outN dn x, holdN), x) ((outC dc x, holdC), x) ⟨⟨hi, hHold⟩, rfl⟩ with
    k | ⟨o0, b0, p0, c0, hn0, hc0, ho0, -⟩
  · exact Or.inl (Or.inr (Or.inl (mono _ _ hHold k)))
  by_cases kn0 : KN dn dc x o0 p0
  · exact Or.inl (Or.inr (Or.inr ⟨o0, b0, p0, c0, hn0, hc0, Or.inl kn0⟩))
  obtain ⟨d, e, hd1, he1, hde⟩ := (hNext dn dc x o0 p0 hd ho0).resolve_left kn0
  by_cases kd' : KD d e x
  · exact Or.inl (Or.inr (Or.inr ⟨o0, b0, p0, c0, hn0, hc0,
      Or.inr ⟨d, e, hd1, he1, Or.inl kd'⟩⟩))
  have hi' := (hOut d e x hde).resolve_left kd'
  by_cases k : K' bn bc ((outN dn x, aheadN (outN d x)), x) ((outC dc x, aheadC (outC e x)), x)
  · exact Or.inl (Or.inr (Or.inr ⟨o0, b0, p0, c0, hn0, hc0,
      Or.inr ⟨d, e, hd1, he1, Or.inr (Or.inl k)⟩⟩))
  obtain ⟨o, bn', p, bc', hn, hc, ho, hb'⟩ :=
    (hB bn bc hb ((outN dn x, aheadN (outN d x)), x) ((outC dc x, aheadC (outC e x)), x)
      ⟨⟨hi, hAhead _ _ hi'⟩, rfl⟩).resolve_left fun h => k (mono _ _ (hAhead _ _ hi') h)
  by_cases kn : KN dn dc x o p
  · exact Or.inl (Or.inr (Or.inr ⟨o0, b0, p0, c0, hn0, hc0,
      Or.inr ⟨d, e, hd1, he1, Or.inr (Or.inr ⟨o, bn', p, bc', hn, hc, kn⟩)⟩⟩))
  obtain ⟨dn', dc', hnn, hnc, hd'⟩ := (hNext dn dc x o p hd ho).resolve_left kn
  refine Or.inr ⟨o, (dn', bn'), p, (dc', bc'), ?_, ?_, ho, ⟨hd', hb'⟩,
    hI (dn, bn) (dc, bc) x o0 b0 p0 c0 d e o bn' p bc' dn' dc' hd hb hi0 hE hKD hn0 hc0 ho0 kn0
      hd1 he1 kd' hi' k hn hc ho kn hnn hnc hd' hb'⟩
  · unfold ceres_core.bisim.closeAhead
    simp [hn0, hd1, hn, hnn]
  · unfold ceres_core.bisim.closeAhead
    simp [hc0, he1, hc, hnc]

end ceres_core.bisim
