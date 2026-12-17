import Ceres.Bisim.Lcd
import Ceres.Bisim.TimerSerial
import Ceres.Bisim.Joypad
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim

/-!
# The line timing, the timer, the serial port, the joypad and IF

The M-cycle's blocks that raise interrupts, wired as the chip does:

- the line timing gives IF the STAT line's rises;
- the timer gives the serial port the divider's bit, by phase on the netlist
  and as falling edges by T-cycle on ceres (`timer_serial_steps`), and the
  serial port gives IF its interrupt's rises the same way;
- the joypad gives IF its interrupt at the A edge, a bit in the other
  sources' rises at the phase (the netlist's A, ceres's third T-cycle:
  `Gb::advance_cycles` and `requests` agree), and its read goes out;
- IF takes them all, with the timer's.

The serial port and the joypad are no longer left to the machine's driver:
their interrupts come from their own steps, which Kani proves
(`netlist_serial`, `netlist_joypad`), and the divider's bit from the timer.
What the driver still gives is what the CPU's one access decides: the
accesses to the timer, to the serial port and to P1, and the buttons held.
Ceres's side keeps the timer and IF as it runs them, T-cycle by T-cycle
(`ceresJoint`), which `joint_in_sequence` makes the timer's step and IF's.
-/

namespace ceres_core.periph

open ceres_core.timer_if ceres_core.lcd

abbrev NetLcdS := ceres_core.lcd.NetLcd
abbrev S_N := NetLcdS × ((NetTimer × serial_block.NetSerial) × (joy_block.NetJoy × NetIf))
abbrev S_C := ceres_core.lcd.CeresLcd ×
  ((CeresTimer × serial_block.CeresPort) × (joy_block.CeresJoy × CeresIf))

/-- The input: the blocks', the serial port's access, P1's access and the
buttons held. -/
abbrev PInN := timer_if.NetIn × (serial_block.SerialAccess × joy_block.JoyIn)
abbrev PInC := timer_if.CeresIn × (serial_block.SerialAccess × joy_block.JoyIn)

/-- The joypad's interrupt, in the other sources' rises at the A edge. -/
def joyRises (r : Array Std.U8 8#usize) (b : Bool) : Array Std.U8 8#usize :=
  if b then Std.Array.set r 4#usize (r.val.getD 4 0#u8 ||| 16#u8) else r

/-- IF's input: the other inputs, and what the blocks before it give. -/
def ifInN (x : PInN) (lo : Option Std.U8 × Array Bool 8#usize) (bits : Array Bool 8#usize)
    (jb : Bool) : timer_if.NetIn :=
  { x.1 with stat := lo.2, serial := bits, rises := joyRises x.1.rises jb }

def ifInC (y : PInC) (lo : Option Std.U8 × Array Bool 4#usize) (bits : Array Bool 4#usize)
    (jb : Bool) : timer_if.CeresIn :=
  { y.1 with stat := lo.2, serial := bits, rises := joyRises y.1.rises jb }

abbrev OutN := (Option Std.U8 × Array Bool 8#usize) ×
  ((timer_if.NetTimerOut × serial_block.NetOut) × (joy_block.JoyOut ×
    (Option Std.U8 × Std.U8 × Std.U8)))
abbrev OutC := (Option Std.U8 × Array Bool 4#usize) ×
  ((timer_if.CeresTimerOut × serial_block.CeresOut) × (joy_block.JoyOut ×
    (Option Std.U8 × Option Std.U8 × Std.U8 × Std.U8)))

def netPer (s : S_N) (x : PInN) : Result (OutN × S_N) := do
  let (lo, l') ← netLcd s.1 x.1
  let (tso, ts') ← timer_serial.netTS s.2.1 (x.1, x.2.1)
  let (jo, j') ← joy_block.netJoy s.2.2.1 x.2.2
  let (io, f') ← netIf s.2.2.2 (ifInN x lo tso.2.2 jo.2, (tso.1.1, tso.1.2.1))
  ok ((lo, (tso, (jo, io))), (l', (ts', (j', f'))))

def ceresPer (s : S_C) (y : PInC) : Result (OutC × S_C) := do
  let (lo, l') ← ceresLcd s.1 y.1
  let (tso, ts') ← timer_serial.ceresTS s.2.1 (y.1, y.2.1)
  let (jo, j') ← joy_block.ceresJoy s.2.2.1 y.2.2
  let (io, tf') ← ceresJoint (s.2.1.1, s.2.2.2) (ifInC y lo tso.2.2 jo.2)
  ok ((lo, (tso, (jo, io))), (l', ((tf'.1, ts'.2), (j', tf'.2))))

/-- The inputs alike: the blocks', the accesses to the serial port and P1,
the buttons, a serial port that clocks from the DMG's bit, and the CPU's one
access to the timer or the serial port. -/
def PRI (x : PInN) (y : PInC) : Prop :=
  timer_if.SameIn x.1 y.1 ∧ x.2 = y.2 ∧ y.1.mask = 128#u16 ∧ timer_serial.Excl (x.1, x.2.1)

/-- The outputs alike. -/
def POut (o : OutN) (p : OutC) : Prop :=
  LcdOut o.1 p.1 ∧ timer_serial.RO o.2.1 p.2.1 ∧ o.2.2.1 = p.2.2.1 ∧
    JointOut ((o.2.1.1.1, o.2.1.1.2.1), o.2.2.2) p.2.2.2

/-- The known differences: the line timing's, the timer's, and buttons the
driver does not hold as ceres's `press` and `release` have them. -/
-- @difference-unshown
def PK (n : S_N) (c : S_C) (x : PInN) (y : PInC) : Prop :=
  LcdK n.1 c.1 x.1 y.1 ∨ TimerK n.2.1.1 c.2.1.1 x.1 y.1 ∨
    joy_block.Differs n.2.2.1 c.2.2.1 x.2.2 y.2.2

/-- Every block's states related, and the serial port's flip-flop holds the
counter's bit. -/
def PR (n : S_N) (c : S_C) : Prop :=
  ppu.display.timing.relation.related n.1 c.1 = ok true ∧ timer_serial.R n.2.1 c.2.1 ∧
    joy_block.JoyRelated n.2.2.1 c.2.2.1 ∧ interrupts.relation.related n.2.2.2 c.2.2.2 = ok true

-- @assumes lcd-step-agrees
-- @assumes timer-step-agrees
-- @assumes serial-step-agrees
-- @assumes joypad-step-agrees
-- @assumes if-step-agrees
-- @assumes blocks-in-sequence
theorem periph_steps (kl : KaniLcd) (kt : KaniTimer) (ki : KaniIf) (kq : KaniSeq)
    (ks : serial_block.KaniSerial) (kj : joy_block.KaniJoypad) :
    Steps netPer ceresPer PRI POut PK PR := by
  intro n c hR x y hxy
  obtain ⟨hl, hts, hj, hi⟩ := hR
  obtain ⟨hs, hacc, hmask, hex⟩ := hxy
  have e1 := lcd_steps kl n.1 c.1 hl x.1 y.1 hs
  have e2 := timer_serial.timer_serial_steps kt ks n.2.1 c.2.1 hts (x.1, x.2.1) (y.1, y.2.1)
    ⟨hs, congrArg (fun z => z.1) hacc, hmask, hex⟩
  have e3 := joy_block.joypad_steps kj n.2.2.1 c.2.2.1 hj x.2.2 y.2.2
    (congrArg (fun z => z.2) hacc)
  rcases e1 with k | ⟨lo, l', lp, lc', hn1, hc1, ho1, hr1⟩
  · exact Or.inl (Or.inl k)
  rcases e2 with k | ⟨tso, ts', tsp, tsc', hn2, hc2, ho2, hr2⟩
  · exact Or.inl (Or.inr (Or.inl k))
  rcases e3 with k | ⟨jo, j', jp, jc', hn3, hc3, ho3, hr3⟩
  · exact Or.inl (Or.inr (Or.inr k))
  subst ho3
  obtain ⟨a1, a2, a3, a4, a5, a6, a7, a8, a9⟩ := hs
  obtain ⟨hto, hte, hse⟩ := ho2
  have hsame : timer_if.SameIn (ifInN x lo tso.2.2 jo.2) (ifInC y lp tsp.2.2 jo.2) := by
    refine ⟨a1, a2, a3, ?_, a5, ho1.2, a7, a8, hse.2⟩
    simp only [ifInN, ifInC, a4]
  have e4 := if_steps ki n.2.2.2 c.2.2.2 hi
    (ifInN x lo tso.2.2 jo.2, (tso.1.1, tso.1.2.1))
    (ifInC y lp tsp.2.2 jo.2, (tsp.1.1, tsp.1.2.1, tsp.1.2.2.1)) ⟨hsame, hto⟩
  rcases e4 with k | ⟨io, f', ip, fc', hn4, hc4, ho4, hr4⟩
  · exact absurd k id
  -- Ceres's timer step, as the joint run's `joint_in_sequence` wants it.
  have hcT : ceresTimer c.2.1.1 (ifInC y lp tsp.2.2 jo.2) = ok ((tsp.1.1, tsp.1.2.1, tsp.1.2.2.1), tsc'.1) := by
    have h := hc2
    unfold timer_serial.ceresTS at h
    obtain ⟨⟨p, ct⟩, hX, h⟩ := bind_eq_ok h
    obtain ⟨⟨ps, cs⟩, hS, h⟩ := bind_eq_ok h
    change ok ((p, ps), ct, cs) = ok (tsp, tsc') at h
    simp only [Result.ok.injEq, Prod.mk.injEq] at h
    obtain ⟨⟨rfl, rfl⟩, rfl, rfl⟩ := h
    have hX' : ceresTimerX c.2.1.1 (ifInC y lp ps.2 jo.2) = ok (p, ct) := hX
    dsimp only
    simp [ceresTimer, hX']
  have hj := timer_if.joint_in_sequence kq n.2.1.1 c.2.1.1 tsc'.1 c.2.2.2 fc'
    (ifInC y lp tsp.2.2 jo.2) (tsp.1.1, tsp.1.2.1, tsp.1.2.2.1) ip hts.1 hcT hc4 hto.2.2
  right
  refine ⟨(lo, (tso, (jo, io))), (l', (ts', (j', f'))),
    (lp, (tsp, (jo, (tsp.1.1, ip.1, ip.2)))), (lc', ((tsc'.1, tsc'.2), (jc', fc'))),
    ?_, ?_, ?_, ?_⟩
  · simp [netPer, hn1, hn2, hn3, hn4]
  · simp [ceresPer, hc1, hc2, hc3, hj]
  · exact ⟨ho1, ⟨hto, hte, hse⟩, rfl, hto.1, by rw [ho4], by rw [ho4]⟩
  · exact ⟨hr1, hr2, hr3, hr4⟩

/-! ### The blocks as the whole machine takes them

The old M-cycle blocks' output shape (the line timing's and the joint's, as
`Blocks3Out` has them), and the two reads the CPU may take from them: P1's and
the serial port's. -/

abbrev PerOutN := (LcdNetOut × JointNetOut) × (Option Std.U8 × Option Std.U8)
abbrev PerOutC := (LcdCeresOut × JointCeresOut) × (Option Std.U8 × Option Std.U8)

def perProjN (o : OutN) : PerOutN :=
  ((o.1, ((o.2.1.1.1, o.2.1.1.2.1), o.2.2.2)), (o.2.2.1.1, o.2.1.2.1))

def perProjC (p : OutC) : PerOutC :=
  ((p.1, p.2.2.2), (p.2.2.1.1, p.2.1.2.1))

/-- The netlist's blocks, their output projected. -/
def perN (s : S_N) (x : PInN) : Result (PerOutN × S_N) := do
  let (o, s') ← netPer s x
  ok (perProjN o, s')

/-- Ceres's. -/
def perC (s : S_C) (y : PInC) : Result (PerOutC × S_C) := do
  let (p, c') ← ceresPer s y
  ok (perProjC p, c')

/-- The outputs alike: the old blocks', and the two reads. -/
def PerOut (o : PerOutN) (p : PerOutC) : Prop :=
  Blocks3Out o.1 p.1 ∧ o.2 = p.2

-- @assumes lcd-step-agrees
-- @assumes timer-step-agrees
-- @assumes serial-step-agrees
-- @assumes joypad-step-agrees
-- @assumes if-step-agrees
-- @assumes blocks-in-sequence
theorem per_steps (kl : KaniLcd) (kt : KaniTimer) (ki : KaniIf) (kq : KaniSeq)
    (ks : serial_block.KaniSerial) (kj : joy_block.KaniJoypad) :
    Steps perN perC PRI PerOut PK PR :=
  (periph_steps kl kt ki kq ks kj).map_out perProjN perProjC (by
    rintro ⟨lo, ⟨tso, ⟨jo, io⟩⟩⟩ ⟨lp, ⟨tsp, ⟨jp, ip⟩⟩⟩ ⟨h1, ⟨hto, hte, hse⟩, h3, h4⟩
    refine ⟨⟨h1, h4⟩, ?_⟩
    have hj : jo.1 = jp.1 := congrArg Prod.fst h3
    have hs : tso.2.1 = tsp.2.1 := hse.1
    simp only [perProjN, perProjC, hj, hs])

end ceres_core.periph
