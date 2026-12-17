import Ceres.Bisim.TimerIf
import Ceres.Bisim.Serial
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim

/-!
# The timer gives the serial port its edges

The serial port's M-cycle takes the divider's bit as an input, by phase on the
netlist and as falling edges by T-cycle on ceres, and its claim
(`serial_steps`) covers the inputs `in_scope` accepts: the edges alike on both
sides, and none in the first T-cycle as the CPU writes SB or SC. Here the
timer's step is wired in front, and the claim's inputs are no longer a known
difference.

The timer's step gives the bit and the edges (`TimerOut`, Kani's
`netlist_timer_bisimulation`), and three facts beside them (`TimerExtra`): the
bit it starts from is the counter's, the one it ends with is the counter's
after the M-cycle, and the bit falls in the first T-cycle only as DIV is
written. The serial port's flip-flop that holds the bit keeps the last
phase's (`SerialExtra`). So a pair whose flip-flop holds the counter's bit
(the link) is one whose edges the claim covers, and stays one.

The CPU's one access is to the timer or to the serial port, never to both: a
write of DIV and a write of SB or SC do not share an M-cycle (`Excl`).
-/

namespace ceres_core.timer_serial

abbrev NetInTS := timer_if.NetIn × serial_block.SerialAccess
abbrev CeresInTS := timer_if.CeresIn × serial_block.SerialAccess

/-- The CPU does not write DIV and SB or SC in one M-cycle. -/
def Excl (x : NetInTS) : Prop :=
  ∀ v, x.1.timer = ceres_netlist.timer.Access.Write ceres_netlist.timer.Reg.Div v →
    ∀ w, x.2 ≠ ceres_netlist.serial.Access.WriteSb w ∧
      x.2 ≠ ceres_netlist.serial.Access.WriteSc w

def netTS (s : timer_if.NetTimer × serial_block.NetSerial) (x : NetInTS) :
    Result ((timer_if.NetTimerOut × serial_block.NetOut) ×
      (timer_if.NetTimer × serial_block.NetSerial)) := do
  let (o, nt) ← timer_if.netTimerX s.1 x.1
  let (os, ns) ← serial_block.netSerial s.2 (x.2, o.2.2.2)
  ok ((o, os), (nt, ns))

def ceresTS (s : timer_if.CeresTimer × serial_block.CeresPort) (y : CeresInTS) :
    Result ((timer_if.CeresTimerOut × serial_block.CeresOut) ×
      (timer_if.CeresTimer × serial_block.CeresPort)) := do
  let (p, ct) ← timer_if.ceresTimerX s.1 y.1
  let (ps, cs) ← serial_block.ceresSerial s.2 (y.2, p.2.2.2)
  ok ((p, ps), (ct, cs))

/-- The inputs alike: the timer's, the serial port's access, a serial port
that clocks from the DMG's bit, and the CPU's one access. -/
def RI (x : NetInTS) (y : CeresInTS) : Prop :=
  timer_if.SameIn x.1 y.1 ∧ x.2 = y.2 ∧ y.1.mask = 128#u16 ∧ Excl x

def RO (o : timer_if.NetTimerOut × serial_block.NetOut)
    (p : timer_if.CeresTimerOut × serial_block.CeresOut) : Prop :=
  timer_if.TimerOut (o.1.1, o.1.2.1) (p.1.1, p.1.2.1, p.1.2.2.1) ∧
    timer_if.TimerEdges o.1 p.1 ∧ serial_block.SameOut o.2 p.2

-- @composes
def K (n : timer_if.NetTimer × serial_block.NetSerial)
    (c : timer_if.CeresTimer × serial_block.CeresPort) (x : NetInTS) (y : CeresInTS) : Prop :=
  timer_if.TimerK n.1 c.1 x.1 y.1

/-- The pair's states: each block's, and the serial port's flip-flop holds the
counter's bit. -/
def R (n : timer_if.NetTimer × serial_block.NetSerial)
    (c : timer_if.CeresTimer × serial_block.CeresPort) : Prop :=
  timing.relation.related n.1 c.1 = ok true ∧ serial_block.SerialRelated n.2 c.2 ∧
    ceres_netlist.timer.NetTimer.serial_bit n.1 = ok n.2.div5

/-- The claim's inputs are covered: a related serial port whose flip-flop holds
the bit the timer started from, edges alike, and no write of SB or SC where the
edge is the CPU's write of DIV. -/
theorem in_scope_of {ns : serial_block.NetSerial} {cs : serial_block.CeresPort}
    {acc : ceres_netlist.serial.Access} {bits : Array Bool 8#usize}
    {edges : Array Bool 4#usize} {t : ceres_netlist.timer.Access}
    (hr : serial_block.SerialRelated ns cs)
    (he : serial.relation.same_edges ns.div5 bits edges = ok true)
    (hx : Array.index_usize edges 0#usize = ok true → ∃ v, t = ceres_netlist.timer.Access.Write
      ceres_netlist.timer.Reg.Div v)
    (hexcl : ∀ v, t = ceres_netlist.timer.Access.Write ceres_netlist.timer.Reg.Div v →
      ∀ w, acc ≠ ceres_netlist.serial.Access.WriteSb w ∧
        acc ≠ ceres_netlist.serial.Access.WriteSc w) :
    serial.relation.in_scope ns cs acc bits edges = ok true := by
  obtain ⟨e0, he0⟩ : ∃ b, Array.index_usize edges 0#usize = ok b :=
    ⟨edges.val[0]!, by simp [Array.index_usize]⟩
  unfold serial.relation.in_scope
  have hr' : serial.relation.related ns cs = ok true := hr
  cases acc with
  | None => simp [hr', he, he0]
  | ReadSb => simp [hr', he, he0]
  | ReadSc => simp [hr', he, he0]
  | WriteSb w =>
    cases e0
    · simp [hr', he, he0]
    · obtain ⟨v, hv⟩ := hx he0
      exact absurd rfl (hexcl v hv w).1
  | WriteSc w =>
    cases e0
    · simp [hr', he, he0]
    · obtain ⟨v, hv⟩ := hx he0
      exact absurd rfl (hexcl v hv w).2

/-- The timer's M-cycle and the serial port's after it, from every pair of
states related and linked, with the CPU's one access: a known difference of
the timer's, or the same reads, the same interrupt, the divider's bit falling
alike, and states related and linked again. -/
-- @assumes timer-step-agrees
-- @assumes serial-step-agrees
theorem timer_serial_steps (kt : timer_if.KaniTimer) (ks : serial_block.KaniSerial) :
    Steps netTS ceresTS RI RO K R := by
  rintro ⟨nt, ns⟩ ⟨ct, cs⟩ ⟨hrt, hrs, hl⟩ x y ⟨hij, hacc, hmask, hexcl⟩
  rcases timer_if.timer_steps_full kt nt ct hrt x.1 y.1 hij with k | ⟨o, nt', p, ct', hn, hc, ho, hr', hmx⟩
  · exact Or.inl k
  right
  obtain ⟨hedges, e4, ⟨b7, hb7, e3⟩, e2⟩ := hmx hmask
  have hbefore : ns.div5 = o.2.2.1 := by
    have := hl.symm.trans e4
    simpa using this
  have hscope : serial.relation.in_scope ns cs x.2 o.2.2.2 p.2.2.2 = ok true := by
    refine in_scope_of hrs ?_ e2 (hexcl)
    rw [hbefore]
    exact hedges
  rcases serial_block.serial_steps_full ks ns cs hrs (x.2, o.2.2.2) (y.2, p.2.2.2) hacc with
    k | ⟨os, ns', ps, cs', hn2, hc2, ho2, hr2, b', hb', e5⟩
  · exact absurd hscope k
  refine ⟨(o, os), (nt', ns'), (p, ps), (ct', cs'), ?_, ?_, ⟨ho, hedges, ho2⟩, hr', hr2, ?_⟩
  · simp [netTS, hn, hn2]
  · simp [ceresTS, hc, hc2]
  · simp only at hb'
    rw [hb7] at hb'
    simp only [Result.ok.injEq] at hb'
    subst hb'
    rw [e5]
    exact e3

end ceres_core.timer_serial
