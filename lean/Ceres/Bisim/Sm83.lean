import Ceres.Bisim.Feedback
import Ceres.Bisim.Scan
open Aeneas Aeneas.Std Result ControlFlow Error

/-!
# The SM83, an M-cycle at a time (a pilot)

Kani proves an instruction of ceres's CPU against the netlist's core
(`ceres-core/src/sm83/claim.rs`, the harnesses `netlist_sm83_*`), from every
related pair, on a memory that answers anything: the same accesses, and a
related pair where the next instruction begins (`KaniInstruction`).

`doc/sm83-driver.md` is the design. This file takes the instructions of one
M-cycle through it, where ceres's access is the fetch of the next opcode, which
no byte read decides: `one_mcycle_steps` is the claim as a step of the two
CPUs, ceres's its own `exec` and `begin` (`ceres_runs`), the core's its M-cycle
on the byte and IF's lines.
-/

namespace ceres_core.cpu
open ceres_core.bisim

abbrev Net := sm83.relation.Net
abbrev Cpu := sm83.Sm83
abbrev Acc := sm83.relation.Access
abbrev Rec := sm83.claim.Recorder

/-- What Kani's harnesses prove, a class of instructions and an M-cycle count
each: on a memory as it starts (`Recorder.new`), whatever it gives. -/
def KaniInstruction : Prop :=
  ∀ (net : Net) (cpu : Cpu) op bytes lines before ie peeked mcycles mem,
    sm83.claim.Recorder.new bytes lines before ie peeked = ok mem →
    sm83.claim.instruction_agrees net cpu op mem mcycles = ok true

/-- Where an instruction begins: ceres is about to execute `op`, which the
core fetched, the core ready for its M-cycle, `line` on IF's lines since the E
before and IE `ie`. -/
def Begins (net : Net) (cpu : Cpu) (op : U8) (ie line : U8) : Prop :=
  sm83.relation.boundary net.core cpu op = ok true ∧
    sm83.claim.ready net cpu ie line = ok true

/-- The memory of an M-cycle: `byte` at what it reads, `line` on IF's lines
from its E on, `before` till then. -/
def memOf (byte line before ie peeked : U8) : Result Rec :=
  sm83.claim.Recorder.new (Array.repeat 7#usize byte) (Array.repeat 7#usize line) before ie peeked

/-- The core's M-cycle, the memory answering `byte` (but at IE's address,
where its own register does), `line` on IF's lines from E on. -/
def coreStep (net : Net) (byte line : U8) : Result (Option Acc × Net) := do
  let (a, n) ← sm83.relation.Net.mcycle
    sm83.claim.core_follows_from.closure.Insts.CoreOpsFunctionFnMutTupleU16U8
    { net with int := line } byte
  ok (a, n)

/-- An instruction that takes one M-cycle, the next one's fetch. -/
def OneCycle (op : U8) : Prop :=
  sm83.claim.could_take op 1#usize = ok true ∧
    ∀ cb n, sm83.claim.may_take op cb n = ok true → n = 1#usize

/-- The loop of the core's M-cycles against ceres's, an M-cycle at a time. -/
theorem core_follows_step (net : Net) (mem : Rec) (last : Usize) acked same m :
    sm83.claim.core_follows_from_loop net mem last acked same m =
      Std.bind (sm83.claim.core_follows_from_loop.body mem last net acked same m) fun r =>
        match r with
        | .cont (n, a, s, k) => sm83.claim.core_follows_from_loop n mem last a s k
        | .done y => ok y := by
  unfold sm83.claim.core_follows_from_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨n, a, s, k⟩ | y <;> rfl

theorem same_access_eq {a b : Acc} (h : sm83.claim.same_access a b = ok true) : a = b := by
  unfold sm83.claim.same_access at h
  cases a <;> cases b <;> simp_all

/-- A run's memory, its bytes and lines those it was given. -/
def given (mem m1 : Rec) : Rec := { m1 with bytes := mem.bytes, lines := mem.lines }

theorem byte_at_repeat (v : U8) : sm83.claim.byte_at (Array.repeat 7#usize v) 0#usize = ok v := by
  unfold sm83.claim.byte_at
  have : (0#usize : Usize) < sm83.claim.MCYCLES := by
    unfold sm83.claim.MCYCLES
    decide
  simp only [this, ite_true]
  rfl

theorem line_repeat {mem : Rec} {line : U8} (hl : mem.lines = Array.repeat 7#usize line) :
    sm83.claim.Recorder.line mem 0#usize = ok (line &&& 31#u8) := by
  unfold sm83.claim.Recorder.line
  rw [hl, byte_at_repeat, show sm83.claim.LINES = 31#u8 from by unfold sm83.claim.LINES; rfl]
  simp

/-- IF's lines masked again are the same, and masked by nothing taken. -/
theorem lines_masks : ∀ b : BitVec 8, (b &&& 31#8) &&& 31#8 = b &&& 31#8 ∧
    (b &&& 31#8) &&& ~~~ 0#8 = b &&& 31#8 := by
  decide

theorem u8_eq_of_bv {x y : U8} (h : x.bv = y.bv) : x = y := by
  cases x
  cases y
  simp_all

/-- The core's M-cycles against ceres's, one of them. -/
theorem core_follows_one {net net1 : Net} {mem : Rec} {byte line : U8}
    (hb : mem.bytes = Array.repeat 7#usize byte) (hl : mem.lines = Array.repeat 7#usize line)
    (h : sm83.claim.core_follows net mem 1#usize = ok (true, net1)) :
    ∃ a mine, sm83.claim.access_at mem.trace 0#usize = ok a ∧
      coreStep net byte (line &&& 31#u8) = ok (some a, mine) ∧
      net1 = { mine with int_before := mine.int_before &&& ~~~ mine.acks } := by
  unfold sm83.claim.core_follows sm83.claim.core_follows_from at h
  rw [core_follows_step] at h
  obtain ⟨r, hr, h⟩ := bind_eq_ok h
  unfold sm83.claim.core_follows_from_loop.body at hr
  have h01 : (0#usize : Usize) < 1#usize := by decide
  simp only [h01, ite_true] at hr
  obtain ⟨by0, hby, hr⟩ := bind_eq_ok hr
  rw [hb, byte_at_repeat] at hby
  obtain rfl := Result.ok_injective hby
  obtain ⟨i, hi, hr⟩ := bind_eq_ok hr
  rw [line_repeat hl] at hi
  obtain rfl := Result.ok_injective hi
  obtain ⟨i1, hi1, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective hi1
  obtain ⟨i2, hi2, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective hi2
  obtain ⟨⟨acc, mine⟩, hm, hr⟩ := bind_eq_ok hr
  obtain ⟨b, hbb, hr⟩ := bind_eq_ok hr
  obtain ⟨i3, hi3, hr⟩ := bind_eq_ok hr
  obtain ⟨a1, ha1, hr⟩ := bind_eq_ok hr
  obtain ⟨i4, hi4, hr⟩ := bind_eq_ok hr
  obtain ⟨i5, hi5, hr⟩ := bind_eq_ok hr
  obtain ⟨m1, hm1, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective hi4
  obtain rfl := Result.ok_injective hi5
  obtain rfl := Result.ok_injective hr
  have hmv : m1 = 1#usize := by
    obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.add_spec (x := 0#usize) (y := 1#usize) (by scalar_tac))
    rw [hm1] at hz
    obtain rfl := Result.ok_injective hz
    exact UScalar.eq_of_val_eq (by simpa using hzv)
  subst hmv
  simp only at h
  rw [core_follows_step] at h
  obtain ⟨r, hr, h⟩ := bind_eq_ok h
  unfold sm83.claim.core_follows_from_loop.body at hr
  have h11 : ¬ ((1#usize : Usize) < 1#usize) := by decide
  simp only [h11, ite_false] at hr
  obtain rfl := Result.ok_injective hr
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h
  obtain ⟨⟨⟨-, hbt⟩, -⟩, rfl⟩ := h
  subst hbt
  cases acc with
  | none => cases Result.ok_injective hbb
  | some a =>
    obtain ⟨t, ht, hs⟩ := bind_eq_ok hbb
    obtain rfl := same_access_eq hs
    have hall : (line &&& 31#u8) &&& ~~~ (0#u8 : U8) = line &&& 31#u8 := by
      exact u8_eq_of_bv (lines_masks line.bv).2
    rw [hall] at hm
    exact ⟨a, mine, ht, by simp [coreStep, hm], rfl⟩

/-- An instruction of one M-cycle, from where it begins: ceres's `exec` and
its next step's `begin` run, in one M-cycle, and, unless its access is at IF's
address, the core's M-cycle makes the same access, and the next instruction
begins on both sides, or an interrupt's entry. -/
-- @assumes sm83-instruction-agrees
theorem one_mcycle_steps (k : KaniInstruction) {net : Net} {cpu : Cpu} {op ie before : U8}
    (h1 : OneCycle op) (hb : Begins net cpu op ie before) (hbl : before &&& 31#u8 = before)
    (byte line peeked : U8) {mem : Rec} (hm : memOf byte line before ie peeked = ok mem) :
    ∃ begun cpu' m1 mem', sm83.claim.ceres_runs cpu op mem = ok (begun, cpu', m1) ∧
      mem' = given mem m1 ∧
      mem'.count = 1#usize ∧
      (sm83.claim.reaches_if mem' 1#usize = ok true ∨
        ∃ a net' mine, sm83.claim.access_at mem'.trace 0#usize = ok a ∧
          coreStep net byte (line &&& 31#u8) = ok (some a, mine) ∧
          net' = { mine with int_before := mine.int_before &&& ~~~ mine.acks } ∧
          ((∃ op', begun = .Fetched op' ∧ Begins net' cpu' op' mem'.ie (line &&& 31#u8)) ∨
            (begun = .Dispatch ∧ sm83.relation.entry_from net'.core cpu' = ok true))) := by
  obtain ⟨hc, hcount⟩ := h1
  obtain ⟨hbd, hrd⟩ := hb
  have kk := k net cpu op _ _ before ie peeked 1#usize mem hm
  have hmem : mem.bytes = Array.repeat 7#usize byte ∧ mem.lines = Array.repeat 7#usize line ∧
      mem.before = before ∧ mem.ie = ie := by
    unfold memOf sm83.claim.Recorder.new at hm
    obtain rfl := Result.ok_injective hm
    exact ⟨rfl, rfl, rfl, rfl⟩
  obtain ⟨hby, hln, hbf, hie⟩ := hmem
  have hL : sm83.claim.LINES = 31#u8 := by unfold sm83.claim.LINES; rfl
  have hlb : sm83.claim.Recorder.line_before mem = ok before := by
    unfold sm83.claim.Recorder.line_before
    rw [hbf, hL, hbl]
  unfold sm83.claim.instruction_agrees at kk
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [hc] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b1, h, kk⟩ := bind_eq_ok kk
  rw [hbd] at h; obtain rfl := Result.ok_injective h
  obtain ⟨i, h, kk⟩ := bind_eq_ok kk
  rw [hlb] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b2, h, kk⟩ := bind_eq_ok kk
  rw [hie, hrd] at h; obtain rfl := Result.ok_injective h
  simp only [Bool.or_self, not_true_eq_false, decide_false, Bool.false_eq_true, ite_false] at kk
  obtain ⟨⟨begun, cpu1, mem1⟩, hrun, kk⟩ := bind_eq_ok kk
  obtain ⟨fr, -, kk⟩ := bind_eq_ok kk
  obtain ⟨b3, hb3, kk⟩ := bind_eq_ok kk
  have kk1 : (if ((given mem mem1).clash || decide (¬ (b3 = true))) = true then ok false else
      (if ((given mem mem1).count != 1#usize) = true then ok true else do
        let b4 ← sm83.claim.reaches_if (given mem mem1) 1#usize
        if b4 = true then ok true else do
          let (same, net1) ← sm83.claim.core_follows net (given mem mem1) 1#usize
          let i1 ← 1#usize - 1#usize
          let line ← sm83.claim.Recorder.line (given mem mem1) i1
          let related ← match begun with
            | .Halted => ok false
            | .Dispatch => sm83.relation.entry_from net1.core cpu1
            | .Fetched opcode => do
              let b5 ← sm83.relation.boundary net1.core cpu1 opcode
              let b6 ← sm83.claim.ready net1 cpu1 (given mem mem1).ie line
              ok (b5 && b6)
          ok (same && related))) = ok true := kk
  clear kk
  split at kk1
  · cases Result.ok_injective kk1
  rename_i hcl
  simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, not_not] at hcl
  obtain ⟨-, hb3t⟩ := hcl
  subst hb3t
  have hcnt : (given mem mem1).count = 1#usize := hcount _ _ hb3
  refine ⟨begun, cpu1, mem1, given mem mem1, hrun, rfl, hcnt, ?_⟩
  rw [hcnt] at kk1
  simp only [bne_self_eq_false, Bool.false_eq_true, ite_false] at kk1
  obtain ⟨b4, hb4, kk1⟩ := bind_eq_ok kk1
  cases b4
  case true => exact Or.inl hb4
  right
  simp only [Bool.false_eq_true, ite_false] at kk1
  obtain ⟨⟨same, net1⟩, hfol, kk1⟩ := bind_eq_ok kk1
  obtain ⟨i1, hi1, kk1⟩ := bind_eq_ok kk1
  obtain ⟨ln, hln1, kk1⟩ := bind_eq_ok kk1
  obtain ⟨rel, hrel, kk1⟩ := bind_eq_ok kk1
  simp only [Result.ok.injEq, Bool.and_eq_true] at kk1
  obtain ⟨rfl, rfl⟩ := kk1
  have hbytes : (given mem mem1).bytes = Array.repeat 7#usize byte := hby
  have hlines : (given mem mem1).lines = Array.repeat 7#usize line := hln
  obtain ⟨a, mine, ha, hcore, hnet⟩ := core_follows_one hbytes hlines hfol
  have hl1 : ln = line &&& 31#u8 := by
    have h0 : i1 = 0#usize := by
      obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
        (UScalar.sub_spec (x := 1#usize) (y := 1#usize) (by scalar_tac))
      rw [hi1] at hz
      obtain rfl := Result.ok_injective hz
      exact UScalar.eq_of_val_eq (by simpa using hzv.1)
    rw [h0, line_repeat hlines] at hln1
    exact (Result.ok_injective hln1).symm
  subst hl1
  refine ⟨a, net1, mine, ha, hcore, hnet, ?_⟩
  cases begun with
  | Halted => cases Result.ok_injective hrel
  | Dispatch => exact Or.inr ⟨rfl, hrel⟩
  | Fetched op' =>
    obtain ⟨b5, h5, hrel⟩ := bind_eq_ok hrel
    obtain ⟨b6, h6, hrel⟩ := bind_eq_ok hrel
    have := Result.ok_injective hrel
    simp only [Bool.and_eq_true] at this
    obtain ⟨rfl, rfl⟩ := this
    exact Or.inl ⟨op', rfl, h5, h6⟩

/-! ### The two CPUs as machines of an M-cycle -/

/-- Ceres's CPU where an instruction begins: the opcode it holds, IE, and
IF's lines since the E before. -/
structure CerCpu where
  regs : Cpu
  op : U8
  ie : U8
  before : U8

/-- What an M-cycle gives a CPU: the byte the memory answers, IF's lines from
its E on. -/
abbrev CpuIn := U8 × U8

/-- The netlist's core's M-cycle, the lines it acknowledged dropped. -/
def netCpu (n : Net) (i : CpuIn) : Result (Option Acc × Net) := do
  let (a, m) ← coreStep n i.1 (i.2 &&& 31#u8)
  ok (a, { m with int_before := m.int_before &&& ~~~ m.acks })

/-- Ceres's, where an instruction takes one M-cycle: its `exec`, and the next
step's `begin`, on the memory of that M-cycle (nothing looked at out of time). -/
def cerCpu (c : CerCpu) (i : CpuIn) : Result (Option Acc × CerCpu) := do
  let mem ← memOf i.1 i.2 c.before c.ie 0#u8
  let (begun, cpu', m1) ← sm83.claim.ceres_runs c.regs c.op mem
  let a ← sm83.claim.access_at m1.trace 0#usize
  match begun with
  | .Fetched op' => ok (some a, ⟨cpu', op', m1.ie, i.2 &&& 31#u8⟩)
  | _ => fail .panic

/-- The relation where an instruction begins. -/
def RCpu (n : Net) (c : CerCpu) : Prop :=
  Begins n c.regs c.op c.ie c.before ∧ c.before &&& 31#u8 = c.before

/-- What the pilot leaves out: an instruction of more M-cycles (or none), an
access at IF's address (the IF block's), and a fetch that an interrupt takes
(ceres's `begin` chooses to dispatch). -/
def KCpu (_ : Net) (c : CerCpu) (i _ : CpuIn) : Prop :=
  ¬ OneCycle c.op ∨ ∃ mem begun cpu' m1, memOf i.1 i.2 c.before c.ie 0#u8 = ok mem ∧
    sm83.claim.ceres_runs c.regs c.op mem = ok (begun, cpu', m1) ∧
    (sm83.claim.reaches_if (given mem m1) 1#usize = ok true ∨ begun = .Dispatch)

/-- The two CPUs step together over the instructions of one M-cycle: the same
access, and the next instruction begins on both. -/
-- @assumes sm83-instruction-agrees
theorem cpu_steps (k : KaniInstruction) :
    Steps netCpu cerCpu (fun i j => i = j) (fun o p => o = p) KCpu RCpu := by
  rintro n ⟨cpu, op, ie, before⟩ ⟨hb, hbl⟩ ⟨byte, line⟩ _ rfl
  by_cases h1 : OneCycle op
  swap
  · exact Or.inl (Or.inl h1)
  obtain ⟨mem, hm⟩ : ∃ mem, memOf byte line before ie 0#u8 = ok mem := ⟨_, rfl⟩
  obtain ⟨begun, cpu', m1, mem', hrun, rfl, -, h⟩ :=
    one_mcycle_steps k h1 hb hbl byte line 0#u8 hm
  rcases h with hif | ⟨a, net', mine, ha, hcore, hnet, h⟩
  · exact Or.inl (Or.inr ⟨mem, begun, cpu', m1, hm, hrun, Or.inl hif⟩)
  rcases h with ⟨op', rfl, hb'⟩ | ⟨rfl, -⟩
  · refine Or.inr ⟨some a, net', some a, ⟨cpu', op', m1.ie, line &&& 31#u8⟩, ?_, ?_, rfl, hb', ?_⟩
    · simp [netCpu, hcore, hnet]
    · have ha' : sm83.claim.access_at m1.trace 0#usize = ok a := ha
      simp [cerCpu, hm, hrun, ha']
    · exact u8_eq_of_bv (lines_masks line.bv).1
  · exact Or.inl (Or.inr ⟨mem, _, cpu', m1, hm, hrun, Or.inr rfl⟩)

/-- The masks of the instructions of more M-cycles, on the arithmetic's
opcodes: none. -/
theorem alu_a_r_masks : ∀ b : BitVec 8, 128 ≤ b.toNat → b.toNat ≤ 191 → b.toNat % 8 ≠ 6 →
    (b &&& 199#8 ≠ 199#8 ∧ b &&& 199#8 ≠ 6#8 ∧ b &&& 199#8 ≠ 198#8 ∧ b &&& 199#8 ≠ 70#8 ∧
      b &&& 199#8 ≠ 134#8 ∧ b &&& 199#8 ≠ 3#8 ∧ b &&& 199#8 ≠ 2#8) ∧
    (b &&& 207#8 ≠ 197#8 ∧ b &&& 207#8 ≠ 1#8 ∧ b &&& 207#8 ≠ 193#8 ∧ b &&& 207#8 ≠ 9#8) ∧
    (b &&& 231#8 ≠ 32#8 ∧ b &&& 231#8 ≠ 192#8 ∧ b &&& 231#8 ≠ 194#8 ∧ b &&& 231#8 ≠ 196#8) ∧
    (b &&& 239#8 ≠ 201#8 ∧ b &&& 239#8 ≠ 234#8 ∧ b &&& 239#8 ≠ 224#8 ∧ b &&& 239#8 ≠ 226#8) ∧
    b &&& 248#8 ≠ 112#8 := by
  decide

/-- The arithmetic and logic on A with a register, which the pilot's harness
takes (`netlist_sm83_alu_a_r`), takes one M-cycle: the step is not vacuous. -/
theorem one_cycle_alu_a_r {op : U8} (h0 : 128 ≤ op.val) (h1 : op.val ≤ 191) (h6 : op.val % 8 ≠ 6) :
    OneCycle op := by
  obtain ⟨⟨a1, a2, a3, a4, a5, a6, a7⟩, ⟨b1, b2, b3, b4⟩, ⟨c1, c2, c3, c4⟩, ⟨d1, d2, d3, d4⟩, e1⟩ :=
    alu_a_r_masks op.bv h0 h1 h6
  have hm : ∀ (x m y : U8), x.bv &&& m.bv ≠ y.bv → ¬ (x &&& m) = y := fun x m y h e => by
    have : (x &&& m).bv = y.bv := by rw [e]
    exact h this
  have hv : ∀ y : U8, y.val < 128 ∨ 191 < y.val → ¬ op = y := fun y h e => by
    rw [e] at h0 h1
    omega
  have hcounts : sm83.claim.counts op = ok (1#usize, 1#usize) := by
    simp only [sm83.claim.counts, lift, bind_ok, hv 24#u8 (by simp), hv 195#u8 (by simp),
      hv 205#u8 (by simp), hv 8#u8 (by simp), hv 232#u8 (by simp), hv 248#u8 (by simp),
      hv 249#u8 (by simp), hm op 199#u8 199#u8 a1, hm op 199#u8 6#u8 a2, hm op 199#u8 198#u8 a3,
      hm op 199#u8 70#u8 a4, hm op 199#u8 134#u8 a5, hm op 199#u8 3#u8 a6, hm op 199#u8 2#u8 a7,
      hm op 207#u8 197#u8 b1, hm op 207#u8 1#u8 b2, hm op 207#u8 193#u8 b3, hm op 207#u8 9#u8 b4,
      hm op 231#u8 32#u8 c1, hm op 231#u8 192#u8 c2, hm op 231#u8 194#u8 c3, hm op 231#u8 196#u8 c4,
      hm op 239#u8 201#u8 d1, hm op 239#u8 234#u8 d2, hm op 239#u8 224#u8 d3, hm op 239#u8 226#u8 d4,
      hm op 248#u8 112#u8 e1]
    simp
    intro _
    omega
  have hlegal : sm83.claim.legal op = ok true := by
    unfold sm83.claim.legal
    split
    case h_14 => simp
    all_goals
      exfalso
      first
        | exact absurd h1 (of_decide_eq_false rfl)
        | exact absurd h0 (of_decide_eq_false rfl)
  have hcb := hv 203#u8 (by simp)
  have key : ∀ cb n, sm83.claim.may_take op cb n = ok (decide (n = 1#usize)) := by
    intro cb n
    simp [sm83.claim.may_take, hcb, hcounts, hlegal]
  constructor
  · simp [sm83.claim.could_take, hcb, key]
  · intro cb n h
    rw [key] at h
    simpa using Result.ok_injective h

end ceres_core.cpu
