import Ceres.Gen.Funs
import Ceres.Bisim.Compose
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim

/-!
# ceres's timer and IF, together, are bisimilar to the netlist's

Kani proves each block's M-cycle for every pair of states: the harnesses
`netlist_timer_bisimulation` and `netlist_if_bisimulation` assert
`timing::relation::step_agrees` and `interrupts::relation::step_agrees` (ceres-core)
with every argument free, every field of both states included. Lean takes
those as the hypotheses `KaniTimer` and `KaniIf`, on Aeneas's translation of
the same functions (`Ceres.Gen`), proves each block's `Agree` by
coinduction, and wires the timer's interrupt into IF with `agree_wire`.

Both blocks' netlist steps are cut at the start of E, where ceres's
M-cycle begins, and the netlist's side of the pair is the two steps one
after the other: NetTimer and NetIf share no state but the interrupt's
wire. IF also takes the STAT line's rises, by phase on the netlist and by
T-cycle on ceres, as inputs (`SameIn` relates them as IF tells them apart),
which the line timing's step gives when it is wired in front
(`Ceres/Bisim/Lcd.lean`). Ceres runs the two T-cycle by T-cycle (`timer_if::relation::ceres_m_cycle_joint`);
Kani proves that this is the two steps in sequence (`timer_if::relation::in_sequence`,
`ceres_timer_and_if_in_sequence`), the hypothesis `KaniSeq`, so the main
theorem, `timer_and_if_agree`, is about ceres's M-cycle as it runs it.
-/

namespace ceres_core.timer_if

abbrev NetTimer := ceres_netlist.timer.NetTimer
abbrev CeresTimer := timing.timer.Clock
abbrev NetIf := ceres_netlist.interrupts.NetIf
abbrev CeresIf := interrupts.Interrupts

/-- An M-cycle's inputs on the netlist: an access to the timer, one to IF,
one to the OAM DMA, the other sources' rises by phase, an access to the
line timing, the STAT line's rises by phase (which the line timing's
step gives, `Ceres/Bisim/Lcd.lean`), and the half dot of the M-cycle in
which mode 3 ends, if it does (the pixel pipeline's, which the line
timing's HBlank source takes). -/
structure NetIn where
  timer : ceres_netlist.timer.Access
  ifAccess : ceres_netlist.interrupts.Access
  ack : Std.U8
  dma : memory.dma.relation.Access
  rises : Array Std.U8 8#usize
  lcd : ppu.display.timing.relation.Access
  stat : Array Bool 8#usize
  serial : Array Bool 8#usize
  mode3End : Option Std.U8

/-- The same on ceres, which also takes the serial's DIV mask, and has the
STAT line's rises by T-cycle. -/
structure CeresIn where
  timer : ceres_netlist.timer.Access
  mask : Std.U16
  ifAccess : ceres_netlist.interrupts.Access
  ack : Std.U8
  dma : memory.dma.relation.Access
  rises : Array Std.U8 8#usize
  lcd : ppu.display.timing.relation.Access
  stat : Array Bool 4#usize
  serial : Array Bool 4#usize
  mode3End : Option Std.U8

def SameIn (i : NetIn) (j : CeresIn) : Prop :=
  i.timer = j.timer ∧ i.ifAccess = j.ifAccess ∧ i.dma = j.dma ∧ i.rises = j.rises ∧
    i.lcd = j.lcd ∧ interrupts.relation.same_stat i.stat j.stat = ok true ∧
    i.ack = j.ack ∧ i.mode3End = j.mode3End ∧ serial.relation.same_rises i.serial j.serial = ok true

/-! The timer: the read and the interrupt (the netlist's at the A edge;
ceres's T-cycle, and whether a second came). -/

/-- What the netlist's timer gives out: the read, the interrupt, the serial
port's bit of the divider before the M-cycle, and in each phase after it. -/
abbrev NetTimerOut := Option Std.U8 × Bool × Bool × Array Bool 8#usize

/-- Ceres's: the read, the T-cycle of the interrupt, whether a second came,
and the T-cycles in which the serial port's bit fell. -/
abbrev CeresTimerOut := Option Std.U8 × Option Std.U8 × Bool × Array Bool 4#usize

def netTimerX (n : NetTimer) (i : NetIn) : Result (NetTimerOut × NetTimer) :=
  n.m_cycle i.timer

def ceresTimerX (c : CeresTimer) (j : CeresIn) : Result (CeresTimerOut × CeresTimer) := do
  let host ← timing.relation.CheckHost.new j.mask
  let (o, c', _) ← timing.relation.ceres_m_cycle c host j.timer
  ok (o, c')

/-- The read and the interrupt, which IF takes. -/
def netTimer (n : NetTimer) (i : NetIn) : Result ((Option Std.U8 × Bool) × NetTimer) := do
  let (o, n') ← netTimerX n i
  ok ((o.1, o.2.1), n')

def ceresTimer (c : CeresTimer) (j : CeresIn) :
    Result ((Option Std.U8 × Option Std.U8 × Bool) × CeresTimer) := do
  let (o, c') ← ceresTimerX c j
  ok ((o.1, o.2.1, o.2.2.1), c')

def TimerOut (o : Option Std.U8 × Bool) (p : Option Std.U8 × Option Std.U8 × Bool) : Prop :=
  o.1 = p.1 ∧ timing.relation.same_interrupt o.2 p.2.1 = ok true ∧ p.2.2 = false

-- @difference-unshown
def TimerK (n : NetTimer) (_ : CeresTimer) (i : NetIn) (_ : CeresIn) : Prop :=
  timing.relation.known_difference n i.timer = ok true

/-! For the serial port: the divider's bit falls in the same T-cycles. -/

def TimerEdges (o : NetTimerOut) (p : CeresTimerOut) : Prop :=
  serial.relation.same_edges o.2.2.1 o.2.2.2 p.2.2.2 = ok true


/-! IF: its access, the other sources' rises, the STAT line's and the
timer's interrupt; the read and IF as H ends. -/

def netIf (n : NetIf) (x : NetIn × (Option Std.U8 × Bool)) :
    Result ((Option Std.U8 × Std.U8 × Std.U8) × NetIf) :=
  interrupts.relation.net_step n x.1.ifAccess x.1.ack x.1.rises x.2.2 x.1.stat x.1.serial

def ceresIf (c : CeresIf) (x : CeresIn × (Option Std.U8 × Option Std.U8 × Bool)) :
    Result ((Option Std.U8 × Std.U8 × Std.U8) × CeresIf) :=
  interrupts.relation.ceres_step c x.1.ifAccess x.1.ack x.1.rises x.2.2.1 x.1.stat x.1.serial

/-! Ceres's M-cycle of the two, as it runs them: the timer's read, IF's
read and IF as H ends. -/

def ceresJoint (s : CeresTimer × CeresIf) (j : CeresIn) :
    Result ((Option Std.U8 × Option Std.U8 × Std.U8 × Std.U8) × (CeresTimer × CeresIf)) := do
  let host ← timer_if.relation.JointHost.new j.mask s.2
  let (o, c', h') ← timer_if.relation.ceres_m_cycle_joint s.1 host j.timer j.ifAccess j.ack
    j.rises j.stat j.serial
  ok (o, (c', h'.ints))

/-- The pair's outputs alike: the timer's read, IF's read, IF as H ends
(the timer's interrupt itself goes into IF). -/
def JointOut (o : (Option Std.U8 × Bool) × (Option Std.U8 × Std.U8 × Std.U8))
    (p : Option Std.U8 × Option Std.U8 × Std.U8 × Std.U8) : Prop :=
  o.1.1 = p.1 ∧ o.2.1 = p.2.1 ∧ o.2.2 = p.2.2

/-- What Kani proves. -/
-- @kani timing::bisim::netlist_timer_bisimulation
def KaniTimer : Prop :=
  ∀ net clock access mask, timing.relation.step_agrees net clock access mask = ok true

-- @kani interrupts::bisim::netlist_if_bisimulation
def KaniIf : Prop :=
  ∀ net ints access ack rises nt ct ns cs ss sc,
    interrupts.relation.step_agrees net ints access ack rises nt ct ns cs ss sc = ok true

-- @kani timer_if::bisim::ceres_timer_and_if_in_sequence
def KaniSeq : Prop :=
  ∀ net clock clock' ints ints' ta mask ia ack rises stat serial,
    timer_if.relation.in_sequence net clock clock' ints ints' ta mask ia ack rises stat serial
      = ok true

theorem same_read_true {a b : Option Std.U8}
    (h : timing.relation.same_read a b = ok true) : a = b := by
  unfold timing.relation.same_read at h
  rcases a with _ | x <;> rcases b with _ | y <;> simp_all

theorem same_clock_refl (c : CeresTimer) : timing.relation.same_clock c c = ok true := by
  unfold timing.relation.same_clock
  rcases c.apu_late_bit with _ | x <;> simp

theorem same_clock_eq {a b : CeresTimer}
    (h : timing.relation.same_clock a b = ok true) : a = b := by
  unfold timing.relation.same_clock at h
  obtain ⟨l, hl, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩, h7⟩, h8⟩, h9⟩, h10⟩, h11⟩, h12⟩, h13⟩ := h
  subst h12
  have hlb : a.apu_late_bit = b.apu_late_bit := by
    rcases ha : a.apu_late_bit with _ | x <;> rcases hb : b.apu_late_bit with _ | y <;>
      simp_all
  cases a
  cases b
  simp_all

theorem same_ints_refl (c : CeresIf) : interrupts.relation.same_ints c c = ok true := by
  simp [interrupts.relation.same_ints]

theorem same_ints_eq {a b : CeresIf}
    (h : interrupts.relation.same_ints a b = ok true) : a = b := by
  simp only [interrupts.relation.same_ints, Result.ok.injEq, Bool.and_eq_true,
    decide_eq_true_eq] at h
  cases a
  cases b
  simp_all

/-- What the timer's step gives besides `TimerOut`, for the serial port wired
after it: the divider's bit before the M-cycle is the counter's, the last
phase's is the counter's after it, and the bit falls in the first T-cycle
only as the CPU writes DIV. -/
def TimerExtra (n : NetTimer) (a : ceres_netlist.timer.Access) (o : NetTimerOut)
    (p : CeresTimerOut) (n' : NetTimer) : Prop :=
  ceres_netlist.timer.NetTimer.serial_bit n = ok o.2.2.1 ∧
  (∃ b, Array.index_usize o.2.2.2 7#usize = ok b ∧
    ceres_netlist.timer.NetTimer.serial_bit n' = ok b) ∧
  (Array.index_usize p.2.2.2 0#usize = ok true → ∃ v, a = ceres_netlist.timer.Access.Write
    ceres_netlist.timer.Reg.Div v)

/-- The timer's M-cycle, from every related pair (Kani's step), with what the
serial port takes from it. -/
-- @assumes timer-step-agrees
theorem timer_steps_full (kani : KaniTimer) :
    ∀ (n : NetTimer) (c : CeresTimer), timing.relation.related n c = ok true →
      ∀ (i : NetIn) (j : CeresIn), SameIn i j → TimerK n c i j ∨
        ∃ o n' p c', netTimerX n i = ok (o, n') ∧ ceresTimerX c j = ok (p, c') ∧
          TimerOut (o.1, o.2.1) (p.1, p.2.1, p.2.2.1) ∧
          timing.relation.related n' c' = ok true ∧
          (j.mask = 128#u16 → TimerEdges o p ∧ TimerExtra n i.timer o p n') := by
  intro n c h i j hij
  obtain ⟨ht, -, -, -⟩ := hij
  have k := kani n c i.timer j.mask
  unfold timing.relation.step_agrees at k
  obtain ⟨b, hb, k⟩ := bind_eq_ok k
  rw [h, Result.ok.injEq] at hb
  subst hb
  obtain ⟨d, hd, k⟩ := bind_eq_ok k
  cases d
  · right
    simp only [Bool.false_eq_true, ↓reduceIte, decide_not, decide_false, not_true_eq_false,
      Bool.or_false] at k
    obtain ⟨host, hh, k⟩ := bind_eq_ok k
    obtain ⟨bnow, hbnow, k⟩ := bind_eq_ok k
    obtain ⟨⟨⟨nr, ni, nb, nbits⟩, n'⟩, hn, k⟩ := bind_eq_ok k
    obtain ⟨⟨⟨cr, ct, twice, cedges⟩, c', host'⟩, hc, k⟩ := bind_eq_ok k
    obtain ⟨s, hs, k⟩ := bind_eq_ok k
    obtain ⟨si, hsi, k⟩ := bind_eq_ok k
    obtain ⟨r, hr, k⟩ := bind_eq_ok k
    obtain ⟨se, hse, k⟩ := bind_eq_ok k
    simp only [Result.ok.injEq, Bool.and_eq_true, Bool.not_eq_true', Bool.decide_eq_true] at k
    obtain ⟨⟨⟨⟨hs', hsi'⟩, htw⟩, hr'⟩, hse'⟩ := k
    subst hs' hsi' htw hr' hse'
    refine ⟨(nr, ni, nb, nbits), n', (cr, ct, false, cedges), c', hn, ?_,
      ⟨same_read_true hs, hsi, rfl⟩, hr, ?_⟩
    · simp [ceresTimerX, ← ht, hh, hc]
    -- The serial port's edges, as the claim has them (the DMG's).
    intro hm
    have hcb : serial.CLOCK_BIT = 128#u16 := by
      unfold serial.CLOCK_BIT
      rfl
    unfold timing.relation.serial_edges_alike at hse
    obtain ⟨dw, hdw, hse⟩ := bind_eq_ok hse
    obtain ⟨be, hbe, hse⟩ := bind_eq_ok hse
    obtain ⟨e0, he0, hse⟩ := bind_eq_ok hse
    obtain ⟨b7, hb7, hse⟩ := bind_eq_ok hse
    obtain ⟨sb, hsb, hse⟩ := bind_eq_ok hse
    simp only [Result.ok.injEq, hm, hcb, bne_self_eq_false, Bool.false_or,
      Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at hse
    obtain ⟨⟨⟨hnb, hbe'⟩, he0dw⟩, hb7sb⟩ := hse
    subst hbe' hnb
    refine ⟨hbe, hbnow, ⟨b7, hb7, hb7sb ▸ hsb⟩, ?_⟩
    intro h0
    simp only [he0, Result.ok.injEq] at h0
    subst h0
    have hdw' : dw = true := by simpa using he0dw
    subst hdw'
    rcases hacc : i.timer with _ | r | ⟨r, v⟩
    · simp [hacc] at hdw
    · simp [hacc] at hdw
    · cases r <;> simp [hacc] at hdw ⊢
  · left
    exact hd

/-- The timer's M-cycle, from every related pair (Kani's step). -/
-- @assumes timer-step-agrees
theorem timer_steps (kani : KaniTimer) :
    Steps netTimer ceresTimer SameIn TimerOut TimerK
      (fun n c => timing.relation.related n c = ok true) := by
  intro n c h i j hij
  rcases timer_steps_full kani n c h i j hij with k | ⟨o, n', p, c', hn, hc, ho, hr, -⟩
  · exact Or.inl k
  · refine Or.inr ⟨(o.1, o.2.1), n', (p.1, p.2.1, p.2.2.1), c', ?_, ?_, ho, hr⟩
    · simp [netTimer, hn]
    · simp [ceresTimer, hc]

/-- IF's M-cycle, from every related pair, with the timer's interrupt as
the timer's step gives it on both sides (Kani's step). -/
-- @assumes if-step-agrees
theorem if_steps (kani : KaniIf) :
    Steps netIf ceresIf (fun x y => SameIn x.1 y.1 ∧ TimerOut x.2 y.2) (· = ·)
      (fun _ _ _ _ => False) (fun n c => interrupts.relation.related n c = ok true) := by
  intro n c h x y hxy
  right
  obtain ⟨i, o⟩ := x
  obtain ⟨j, p⟩ := y
  obtain ⟨⟨-, ha, -, hr, -, hst, hk, -, hse⟩, -, hsi, -⟩ := hxy
  have k := kani n c i.ifAccess i.ack i.rises o.2 p.2.1 i.stat j.stat i.serial j.serial
  unfold interrupts.relation.step_agrees at k
  obtain ⟨b, hb, k⟩ := bind_eq_ok k
  rw [h, Result.ok.injEq] at hb
  subst hb
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  rw [hsi, Result.ok.injEq] at hb1
  subst hb1
  obtain ⟨b2, hb2, k⟩ := bind_eq_ok k
  rw [hst, Result.ok.injEq] at hb2
  subst hb2
  obtain ⟨b3, hb3, k⟩ := bind_eq_ok k
  rw [hse, Result.ok.injEq] at hb3
  subst hb3
  simp only [Bool.false_eq_true, ↓reduceIte, decide_false, not_true_eq_false,
    Bool.or_false] at k
  obtain ⟨⟨⟨nr, nm, ne⟩, n'⟩, hn, k⟩ := bind_eq_ok k
  obtain ⟨⟨⟨cr, cm, ce⟩, c'⟩, hc, k⟩ := bind_eq_ok k
  obtain ⟨s1, hs1, k⟩ := bind_eq_ok k
  obtain ⟨r, hr', k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at k
  obtain ⟨⟨⟨e1, e2⟩, e2'⟩, e3⟩ := k
  subst e1 e2 e2' e3
  refine ⟨(nr, nm, ne), n', (cr, nm, ne), c', hn, ?_, ?_, hr'⟩
  · simp only [ceresIf]
    rw [← ha, ← hr, ← hk]
    exact hc
  · rw [same_read_true hs1]

/-- Ceres's M-cycle of the two is the timer's and then IF's. -/
-- @assumes blocks-in-sequence
theorem joint_in_sequence (kani : KaniSeq) (n : NetTimer) (c c' : CeresTimer)
    (cif cif' : CeresIf) (j : CeresIn) (p : Option Std.U8 × Option Std.U8 × Bool)
    (p2 : Option Std.U8 × Std.U8 × Std.U8)
    (h : timing.relation.related n c = ok true) (hc : ceresTimer c j = ok (p, c'))
    (hc2 : ceresIf cif (j, p) = ok (p2, cif')) (htw : p.2.2 = false) :
    ceresJoint (c, cif) j = ok ((p.1, p2.1, p2.2), (c', cif')) := by
  obtain ⟨r1, r2, r3⟩ := p
  obtain ⟨q1, q2, q3⟩ := p2
  simp only at htw
  subst htw
  have k := kani n c c cif cif j.timer j.mask j.ifAccess j.ack j.rises j.stat j.serial
  unfold timer_if.relation.in_sequence at k
  obtain ⟨b, hb, k⟩ := bind_eq_ok k
  rw [h, Result.ok.injEq] at hb
  subst hb
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  rw [same_clock_refl, Result.ok.injEq] at hb1
  subst hb1
  obtain ⟨b2, hb2, k⟩ := bind_eq_ok k
  rw [same_ints_refl, Result.ok.injEq] at hb2
  subst hb2
  simp only [Bool.false_eq_true, ↓reduceIte, decide_false, not_true_eq_false,
    Bool.or_false] at k
  -- The timer's step and IF's, as `hc` and `hc2` give them.
  simp only [ceresTimer] at hc
  obtain ⟨⟨px, cx⟩, hX, hc⟩ := bind_eq_ok hc
  simp at hc
  obtain ⟨hp1, hp2, hp3, rfl⟩ := hc
  subst hp1 hp2
  simp only [ceresTimerX] at hX
  obtain ⟨host, hh, hX⟩ := bind_eq_ok hX
  obtain ⟨⟨p', c'', host'⟩, hm, hX⟩ := bind_eq_ok hX
  simp at hX
  obtain ⟨rfl, rfl⟩ := hX
  obtain ⟨host1, hh1, k⟩ := bind_eq_ok k
  rw [hh, Result.ok.injEq] at hh1
  subst hh1
  obtain ⟨x, hx, k⟩ := bind_eq_ok k
  rw [hm, Result.ok.injEq] at hx
  subst hx
  obtain ⟨x2, hx2, k⟩ := bind_eq_ok k
  simp only [ceresIf] at hc2
  rw [hc2, Result.ok.injEq] at hx2
  subst hx2
  -- The joint M-cycle.
  obtain ⟨jh, hjh, k⟩ := bind_eq_ok k
  obtain ⟨⟨⟨jr, ji, jm, je⟩, cj, hj⟩, hjm, k⟩ := bind_eq_ok k
  obtain ⟨s3, hs3, k⟩ := bind_eq_ok k
  obtain ⟨s4, hs4, k⟩ := bind_eq_ok k
  obtain ⟨s6, hs6, k⟩ := bind_eq_ok k
  obtain ⟨s7, hs7, k⟩ := bind_eq_ok k
  simp only [hp3, Result.ok.injEq, Bool.false_or, Bool.and_eq_true, decide_eq_true_eq] at k
  obtain ⟨⟨⟨⟨⟨e3, e4⟩, e5⟩, e5'⟩, e6⟩, e7⟩ := k
  subst e3 e4 e5 e5' e6 e7
  rw [same_read_true hs3, same_read_true hs4, same_clock_eq hs6, same_ints_eq hs7]
  simp [ceresJoint, hjh, hjm]

/-- The two blocks wired together, as ceres runs them, T-cycle by T-cycle:
from every related pair, the M-cycle gives the same timer read, IF read
and IF as H ends, and related states, but for the timer's known
differences. -/
-- @assumes timer-step-agrees
-- @assumes if-step-agrees
-- @assumes blocks-in-sequence
theorem timer_and_if_steps (kt : KaniTimer) (ki : KaniIf) (ks : KaniSeq) :
    Steps (wire netTimer netIf) ceresJoint SameIn JointOut
      (wireK netTimer ceresTimer TimerK (fun _ _ _ _ => False))
      (fun n c => timing.relation.related n.1 c.1 = ok true ∧
        interrupts.relation.related n.2 c.2 = ok true) := by
  refine ((timer_steps kt).wire (if_steps ki)).map_cer (fun p => (p.1.1, p.2.1, p.2.2)) ?_ ?_
  · rintro ⟨n, nif⟩ ⟨c, cif⟩ i j o ⟨p, p2⟩ ⟨c', cif'⟩ ⟨h, -⟩ - ⟨⟨-, -, htw⟩, -⟩ hc
    obtain ⟨hc1, hc2⟩ := wire_eq_ok hc
    exact joint_in_sequence ks n c c' cif cif' j p p2 h hc1 hc2 htw
  · rintro o ⟨p, p2⟩ ⟨⟨h1, -, -⟩, rfl⟩
    exact ⟨h1, rfl, rfl⟩

/-- ceres's timer and IF agree with the netlist's from any related states,
as ceres runs them, T-cycle by T-cycle: every M-cycle gives the same timer
read, the same IF read and the same IF as H ends, unless it is one of
the timer's known differences. -/
-- @assumes timer-step-agrees
-- @assumes if-step-agrees
-- @assumes blocks-in-sequence
theorem timer_and_if_agree (kt : KaniTimer) (ki : KaniIf) (ks : KaniSeq)
    (n : NetTimer) (c : CeresTimer) (nif : NetIf) (cif : CeresIf)
    (h : timing.relation.related n c = ok true)
    (hif : interrupts.relation.related nif cif = ok true) :
    Agree (wire netTimer netIf) ceresJoint SameIn JointOut
      (wireK netTimer ceresTimer TimerK (fun _ _ _ _ => False)) (n, nif) (c, cif) :=
  (timer_and_if_steps kt ki ks).agree (n := (n, nif)) (c := (c, cif)) ⟨h, hif⟩

end ceres_core.timer_if
