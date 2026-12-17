import Ceres.Bisim.Compose
import Ceres.Gen.Funs
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim

/-!
# The serial port

Kani proves the serial port's M-cycle for every pair of states, every access
to SB or SC and every edges of the divider's bit (`netlist_serial` asserts
`serial::relation::step_agrees`): the hypothesis `KaniSerial`, on Aeneas's
translation of the same function. From a pair `related` matches (SB, SC, the
master clock for the half clock, the bit counter, the netlist between
phases), an M-cycle reads the same, requests the interrupt in the same
T-cycle, and leaves the pair related.

The divider's bit is the timer's, and its edges are inputs of the M-cycle on
both sides: the netlist's by phase, ceres's by T-cycle. The claim covers
the inputs `in_scope` accepts (the edges alike, and none in the phases of a
write of SB or SC); the rest is the known difference `Differs`, which the
timer's step, wired in front, rules out.
-/

namespace ceres_core.serial_block

abbrev NetSerial := ceres_netlist.serial.NetSerial
abbrev CeresPort := serial.Port
abbrev SerialAccess := ceres_netlist.serial.Access

/-- The netlist's M-cycle input: the access and the divider's bit by phase. -/
abbrev NetIn := SerialAccess × Array Bool 8#usize

/-- Ceres's: the access and the divider's edges by T-cycle. -/
abbrev CeresIn := SerialAccess × Array Bool 4#usize

/-- What the serial port gives out: a read, and the interrupt's rises by
phase (the netlist) or by T-cycle (ceres). -/
abbrev NetOut := Option Std.U8 × Array Bool 8#usize
abbrev CeresOut := Option Std.U8 × Array Bool 4#usize

def netSerial (n : NetSerial) (i : NetIn) : Result (NetOut × NetSerial) :=
  n.m_cycle i.1 i.2

def ceresSerial (c : CeresPort) (j : CeresIn) : Result (CeresOut × CeresPort) :=
  serial.relation.ceres_step c j.1 j.2

def SerialRelated (n : NetSerial) (c : CeresPort) : Prop :=
  serial.relation.related n c = ok true

/-- The inputs the same: the access, and the edges as the claim has them. -/
def SameIn (i : NetIn) (j : CeresIn) : Prop := i.1 = j.1

/-- The outputs the same: the read, and the rises as ceres tells them. -/
def SameOut (o : NetOut) (p : CeresOut) : Prop :=
  o.1 = p.1 ∧ serial.relation.same_rises o.2 p.2 = ok true

/-- The inputs the claim does not cover: the edges not alike, or in the phases
of a write. -/
-- @difference-unshown
def Differs (n : NetSerial) (c : CeresPort) (i : NetIn) (j : CeresIn) : Prop :=
  ¬ serial.relation.in_scope n c i.1 i.2 j.2 = ok true

/-- What Kani proves. -/
-- @kani serial::bisim::netlist_serial
def KaniSerial : Prop :=
  ∀ net port access div5 edges,
    serial.relation.step_agrees net port access div5 edges = ok true

theorem same_read_true {a b : Option Std.U8}
    (h : timing.relation.same_read a b = ok true) : a = b := by
  unfold timing.relation.same_read at h
  rcases a with _ | x <;> rcases b with _ | y <;> simp_all

/-- What the serial port's step gives besides `SameOut`: its flip-flop that
holds the divider's bit keeps the last phase's. -/
def SerialExtra (i : NetIn) (n' : NetSerial) : Prop :=
  ∃ b, Array.index_usize i.2 7#usize = ok b ∧ n'.div5 = b

/-- The serial port's M-cycle, from every related pair, with any access to SB
or SC and any edges the claim covers (Kani's step). -/
-- @assumes serial-step-agrees
theorem serial_steps_full (kani : KaniSerial) :
    ∀ (n : NetSerial) (c : CeresPort), SerialRelated n c → ∀ (i : NetIn) (j : CeresIn),
      SameIn i j → Differs n c i j ∨
        ∃ o n' p c', netSerial n i = ok (o, n') ∧ ceresSerial c j = ok (p, c') ∧
          SameOut o p ∧ SerialRelated n' c' ∧ SerialExtra i n' := by
  intro n c h i j hij
  by_cases hk : serial.relation.in_scope n c i.1 i.2 j.2 = ok true
  swap
  · exact Or.inl hk
  right
  have k := kani n c i.1 i.2 j.2
  unfold serial.relation.step_agrees at k
  rw [hk] at k
  obtain ⟨b0, hb0, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq] at hb0
  subst hb0
  simp only [↓reduceIte] at k
  obtain ⟨⟨⟨nr, nrises⟩, n'⟩, hn, k⟩ := bind_eq_ok k
  obtain ⟨⟨⟨cr, crises⟩, c'⟩, hc, k⟩ := bind_eq_ok k
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  obtain ⟨b2, hb2, k⟩ := bind_eq_ok k
  obtain ⟨b3, hb3, k⟩ := bind_eq_ok k
  obtain ⟨b4, hb4, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at k
  obtain ⟨⟨⟨k1, k2⟩, k3⟩, k4⟩ := k
  subst k1 k2 k3
  have hr : nr = cr := same_read_true hb1
  subst hr
  refine ⟨(nr, nrises), n', (nr, crises), c', hn, ?_, ⟨rfl, hb2⟩, hb3, b4, hb4, k4⟩
  have hij' : i.1 = j.1 := hij
  simp only [ceresSerial]
  rw [← hij']
  exact hc

/-- The serial port's M-cycle, from every related pair. -/
-- @assumes serial-step-agrees
theorem serial_steps (kani : KaniSerial) :
    Steps netSerial ceresSerial SameIn SameOut Differs SerialRelated := by
  intro n c h i j hij
  rcases serial_steps_full kani n c h i j hij with k | ⟨o, n', p, c', hn, hc, ho, hr, -⟩
  · exact Or.inl k
  · exact Or.inr ⟨o, n', p, c', hn, hc, ho, hr⟩

end ceres_core.serial_block
