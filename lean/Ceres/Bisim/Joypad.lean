import Ceres.Bisim.Compose
import Ceres.Gen.Funs
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim

/-!
# The joypad

Kani proves the joypad's M-cycle for every pair of states, every access to
P1 and every buttons held (`netlist_joypad` asserts
`joypad::relation::step_agrees`): the hypothesis `KaniJoypad`, on Aeneas's
translation of the same function. From a pair `related` matches (the select
lines, the latch of the pins, the history of the last four A edges, the
netlist between phases and ceres at the M-cycle's start), an M-cycle reads
the same and requests the interrupt at the A edge on both, and leaves the
pair related.

The buttons are an input of the M-cycle on both sides. Ceres keeps them in
its state (`press` and `release` change it between M-cycles); the machine's
driver must hold the input to them, which is the known difference
(`Differs`) a theorem about the whole machine rules out.
-/

namespace ceres_core.joy_block

abbrev NetJoy := ceres_netlist.joypad.NetJoypad
abbrev CeresJoy := joypad.Matrix
abbrev JoyAccess := ceres_netlist.joypad.Access

/-- An M-cycle's input: the access to P1 and the buttons held. -/
abbrev JoyIn := JoyAccess × Std.U8

/-- What the joypad gives out: a read of P1 and whether its interrupt
rises (at the A edge). -/
abbrev JoyOut := Option Std.U8 × Bool

def netJoy (n : NetJoy) (i : JoyIn) : Result (JoyOut × NetJoy) :=
  n.m_cycle i.1 i.2

/-- Ceres's M-cycle: the boundary's access, then four T-cycles; the interrupt
is the third's (the others do not request it: Kani's step). -/
def ceresJoy (c : CeresJoy) (i : JoyIn) : Result (JoyOut × CeresJoy) := do
  let ((r, rises), c') ← joypad.relation.ceres_step c i.1
  let b ← Array.index_usize rises 2#usize
  ok ((r, b), c')

/-- The pair's states match. -/
def JoyRelated (n : NetJoy) (c : CeresJoy) : Prop :=
  joypad.relation.related n c = ok true

/-- The machine's driver holds the buttons, as ceres's `press` and
`release` have them: the known difference is an input that does not. -/
-- @difference-unshown
def Differs (_ : NetJoy) (c : CeresJoy) (i : JoyIn) (_ : JoyIn) : Prop :=
  c.button_mask ≠ i.2

/-- What Kani proves. -/
-- @kani joypad::bisim::netlist_joypad
def KaniJoypad : Prop :=
  ∀ net matrix access buttons, joypad.relation.step_agrees net matrix access buttons = ok true

theorem same_read_true {a b : Option Std.U8}
    (h : timing.relation.same_read a b = ok true) : a = b := by
  unfold timing.relation.same_read at h
  rcases a with _ | x <;> rcases b with _ | y <;> simp_all

/-- The joypad's M-cycle, from every related pair, with any access to P1 and
any buttons held (Kani's step). -/
-- @assumes joypad-step-agrees
theorem joypad_steps (kani : KaniJoypad) :
    Steps netJoy ceresJoy (fun i j => i = j) (fun o p => o = p) Differs JoyRelated := by
  intro n c h i j hij
  subst hij
  by_cases hk : c.button_mask = i.2
  swap
  · exact Or.inl hk
  right
  have k := kani n c i.1 i.2
  unfold joypad.relation.step_agrees at k
  rw [h] at k
  simp only [hk, bne_self_eq_false, Bool.or_false] at k
  obtain ⟨b0, hb0, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq] at hb0
  subst hb0
  simp only [not_true_eq_false, decide_false, Bool.false_eq_true,
    ↓reduceIte] at k
  obtain ⟨⟨⟨nr, nrise⟩, n'⟩, hn, k⟩ := bind_eq_ok k
  obtain ⟨⟨⟨cr, rises⟩, c'⟩, hc, k⟩ := bind_eq_ok k
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  obtain ⟨b2, hb2, k⟩ := bind_eq_ok k
  obtain ⟨b3, hb3, k⟩ := bind_eq_ok k
  obtain ⟨b4, hb4, k⟩ := bind_eq_ok k
  obtain ⟨b5, hb5, k⟩ := bind_eq_ok k
  obtain ⟨b6, hb6, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at k
  obtain ⟨⟨⟨⟨⟨k1, -⟩, -⟩, k4⟩, -⟩, k6⟩ := k
  subst k6
  subst k1
  have hr : nr = cr := same_read_true hb1
  subst hr
  refine ⟨(nr, nrise), n', (nr, b4), c', hn, ?_, ?_, hb6⟩
  · simp [ceresJoy, hc, hb4]
  · simp [k4]

end ceres_core.joy_block
