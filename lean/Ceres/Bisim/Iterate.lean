import Ceres.Bisim.Compose
open Aeneas Aeneas.Std Result

/-!
# A block stepped several times

A block proved a step at a time meets blocks proved over a longer span:
`iterate` runs a step over a list of inputs, and `Steps.iterate` carries
the one-step claim over to the run. The OAM scan, proved a sprite's window
at a time (`Scan.lean`), runs over a line's windows so; in the chip's
outline (`lean/Sketch`), mode 3's pipeline, proved a dot at a time, runs
over an M-cycle's dots.
-/

namespace ceres_core.bisim

/-- A block's step over a list of inputs, in order: the outputs, and the
last state. -/
def iterate {S I O : Type} (step : S → I → Result (O × S)) :
    S → List I → Result (List O × S)
  | s, [] => ok ([], s)
  | s, i :: is => do
      let (o, s') ← step s i
      let (os, s'') ← iterate step s' is
      ok (o :: os, s'')

/-- A run's known differences: one of its steps is one, the two sides
stepped to it (a step that fails before is no known difference). -/
-- @composes
def iterateK {S T I J O P : Type} (step : S → I → Result (O × S))
    (cstep : T → J → Result (P × T)) (K : S → T → I → J → Prop) :
    S → T → List I → List J → Prop
  | s, t, i :: is, j :: js => K s t i j ∨
      ∃ o s' p t', step s i = ok (o, s') ∧ cstep t j = ok (p, t') ∧
        iterateK step cstep K s' t' is js
  | _, _, _, _ => False

/-- If a step agrees from the states `R` relates, so does a run of steps
over inputs related one by one. -/
theorem Steps.iterate {Sn Sc In Ic On Oc : Type}
    {net : Sn → In → Result (On × Sn)} {cer : Sc → Ic → Result (Oc × Sc)}
    {RI : In → Ic → Prop} {RO : On → Oc → Prop} {K : Sn → Sc → In → Ic → Prop}
    {R : Sn → Sc → Prop} (h : Steps net cer RI RO K R) :
    Steps (iterate net) (iterate cer) (List.Forall₂ RI) (List.Forall₂ RO)
      (iterateK net cer K) R := by
  intro n c hr is js hij
  induction hij generalizing n c with
  | nil =>
    refine Or.inr ⟨[], n, [], c, ?_, ?_, List.Forall₂.nil, hr⟩
    · rfl
    · rfl
  | @cons i j is js hab hl ih =>
    rcases h n c hr i j hab with hk | ⟨o, n', p, c', hn, hc, ho, hr'⟩
    · exact Or.inl (Or.inl hk)
    rcases ih n' c' hr' with hK | ⟨os, n'', ps, c'', hn2, hc2, hos, hr2⟩
    · exact Or.inl (Or.inr ⟨o, n', p, c', hn, hc, hK⟩)
    · refine Or.inr ⟨o :: os, n'', p :: ps, c'', ?_, ?_, List.Forall₂.cons ho hos, hr2⟩
      · unfold ceres_core.bisim.iterate
        simp [hn, hn2]
      · unfold ceres_core.bisim.iterate
        simp [hc, hc2]

/-- Along a run whose steps keep `Inv` (indexed by the step) but for its known
differences, a known difference is one of the smaller `K'`, if one from a state
with `Inv` is. -/
theorem iterateK_mono_inv {S T I J O P : Type} {step : S → I → Result (O × S)}
    {cstep : T → J → Result (P × T)} {K K' : S → T → I → J → Prop}
    (Inv : Nat → S → T → Prop) (G : Nat → I → J → Prop)
    (hK : ∀ n s t i j, Inv n s t → G n i j → K s t i j → K' s t i j)
    (hI : ∀ n s t i j o s' p t', Inv n s t → G n i j → ¬ K s t i j → step s i = ok (o, s') →
      cstep t j = ok (p, t') → Inv (n + 1) s' t') :
    ∀ (is : List I) (js : List J) (n : Nat) (s : S) (t : T), Inv n s t →
      (∀ (m : Nat) i j, is[m]? = some i → js[m]? = some j → G (n + m) i j) →
      iterateK step cstep K s t is js → iterateK step cstep K' s t is js := by
  intro is
  induction is with
  | nil => intro js n s t _ _ h; simp [iterateK] at h
  | cons i is ih =>
    intro js n s t hi hg h
    cases js with
    | nil => simp [iterateK] at h
    | cons j js =>
      have g0 := hg 0 i j rfl rfl
      by_cases hk : K s t i j
      · exact Or.inl (hK n s t i j hi g0 hk)
      rcases h with h | ⟨o, s', p, t', h1, h2, h3⟩
      · exact absurd h hk
      · refine Or.inr ⟨o, s', p, t', h1, h2,
          ih js (n + 1) s' t' (hI n s t i j o s' p t' hi g0 hk h1 h2) ?_ h3⟩
        intro m i' j' e1 e2
        have := hg (m + 1) i' j' (by simpa using e1) (by simpa using e2)
        rwa [show n + 1 + m = n + (m + 1) by omega]

end ceres_core.bisim
