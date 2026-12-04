import Ceres.Bisim.Compose
open Aeneas Aeneas.Std Result

/-!
# Unpacking a translated `do` that succeeded

A Kani claim comes to Lean as `h : f … = ok v`, `f` a translated function:
a chain of `Std.bind`s. Taking it apart one `bind_eq_ok` at a time costs a
line a step, and leaves a copy of `h` at each one in the goal.

`unbind h [defs]` does it in one `simp only`: with `defs` (the functions to
open, and rewrites such as `seen_dma_eq`), each step `let x ← g` becomes
`∃ x, g = ok x ∧ …`, a tuple's pattern its components, and `ok (a, b) =
ok (c, d)` and `p && q = true` their parts. One `obtain` then names them,
with `rfl` for the equations.

    obtain ⟨c1, h1⟩ := kD.1 c ints k d h
    unbind h1 [drawn_start_agrees, seen_dma_eq, put_dma_eq]
    obtain ⟨was, hwas, clk, hclk, runs, q1, ⟨i1, hu1⟩, l, hleft, t1, ht1,
      b, hb, b1, hb1, b2, hb2, rfl, rfl, rfl, rfl, rfl, rfl⟩ := h1

took 22 lines in `drawn_dot_beside_at`, with the same facts after.
-/

namespace ceres_core.bisim

universe u

/-- `bind_eq_ok` both ways, for `simp`: the translation's `Std.bind`. -/
theorem bind_eq_ok_iff {α β : Type u} {x : Result α} {f : α → Result β} {v : β} :
    Std.bind x f = ok v ↔ ∃ y, x = ok y ∧ f y = ok v :=
  ⟨bind_eq_ok, fun ⟨y, hx, hf⟩ => by rw [hx]; simpa using hf⟩

/-- The same for `>>=`, a hand-written `do`'s. -/
theorem bind_tc_eq_ok_iff {α β : Type u} {x : Result α} {f : α → Result β} {v : β} :
    (x >>= f) = ok v ↔ ∃ y, x = ok y ∧ f y = ok v :=
  bind_eq_ok_iff

/-- `unbind h [defs]`: `h : (do …) = ok v` taken apart into its steps
(the module's doc). -/
syntax (name := unbind) "unbind " ident (" [" Lean.Parser.Tactic.simpLemma,* "]")? : tactic

macro_rules
  | `(tactic| unbind $h:ident) => `(tactic| unbind $h [bind_ok])
  | `(tactic| unbind $h:ident [$ls,*]) =>
    `(tactic| simp only [$ls,*, bind_eq_ok_iff, bind_tc_eq_ok_iff, bind_ok, bind_tc_ok,
        Prod.exists, Aeneas.Std.uncurry_apply_pair, ok.injEq, Prod.mk.injEq,
        Bool.and_eq_true, and_assoc, and_true, true_and, exists_and_left,
        exists_and_right, exists_eq_left, exists_const, Bool.false_eq_true, false_and,
        and_false, false_or, or_false, exists_false] at $h:ident)

example (f : Nat → Result Nat) (g : Nat → Result Bool) (x c : Nat)
    (h : (do let a ← f x; let b ← g a; ok (b, a)) = ok (true, c)) :
    f x = ok c ∧ g c = ok true := by
  unbind h
  obtain ⟨a, ha, b, hb, rfl, rfl⟩ := h
  exact ⟨ha, hb⟩

end ceres_core.bisim
