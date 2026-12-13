import Ceres.Bisim.Feedback
import Ceres.Bisim.Scan
open Aeneas Aeneas.Std Result ControlFlow Error

/-!
# The SM83, an M-cycle at a time

Kani proves an instruction of ceres's CPU against the netlist's core
(`ceres-core/src/sm83/claim.rs`, the harnesses `netlist_sm83_*`), from every
related pair, on a memory that answers anything: the same access in each
M-cycle, and a related pair where the next instruction begins
(`KaniInstruction`). The core is a machine of an M-cycle already (`netCpu`).
Ceres's `exec` is not: it becomes one by replay (`cerCpu`,
`doc/sm83-driver.md`). Between M-cycles its state is the CPU where the
instruction began, and what the M-cycles since gave it; an M-cycle's access is
the one `exec` makes there when it runs on those and zeros after them.

`cpu_steps`: the two step together, an M-cycle each, with the same access.
The claim holds of any memory, so of the one with zeros; that the instruction
does not end for a byte not read yet is `reads_ahead_free` (`KaniAhead`).

Ceres's state has a stage (`Stage`): in an instruction, in an interrupt's entry,
halted, or about to wake, each with a claim that starts and ends on the same
conditions (`left_rel`).
-/

namespace ceres_core.cpu
open ceres_core.bisim

abbrev Net := sm83.relation.Net
abbrev Cpu := sm83.Sm83
abbrev Acc := sm83.relation.Access
abbrev Rec := sm83.claim.Recorder

/-- What an M-cycle gives a CPU: the byte the memory answers, IF's lines as it
ends (the core's from the next E), and from its E to its H (ceres's sample
into it, and the core's while halted). -/
structure CpuIn where
  byte : U8
  line : U8
  mid : U8

/-! ### The claims -/

/-- What Kani's harnesses prove, a class of instructions and an M-cycle count
each: on a memory as it starts (`Recorder.new`), whatever it gives. -/
def KaniInstruction : Prop :=
  ∀ (net : Net) (cpu : Cpu) op bytes lines mids before ie peeked mcycles mem,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.instruction_agrees net cpu op mem mcycles = ok true

/-- What `ceres_sm83_reads_ahead_free` proves. -/
def KaniAhead : Prop :=
  ∀ (cpu : Cpu) op bytes lines mids before ie peeked byte line mid m mem,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.reads_ahead_free cpu op mem byte line mid m = ok true

/-- Where an instruction begins: ceres is about to execute `op`, which the
core fetched, the core ready for its M-cycle, `line` on IF's lines since the E
before and IE `ie`. -/
def Begins (net : Net) (cpu : Cpu) (op : U8) (ie line : U8) : Prop :=
  sm83.relation.boundary net.core cpu op = ok true ∧
    sm83.claim.ready net cpu ie line = ok true

/-- The claim takes `op`: STOP and the opcodes that are none apart. -/
def Takes (op : U8) : Prop := ∃ m, sm83.claim.could_take op m = ok true

/-! ### Bytes and arrays -/

theorem u8_eq_of_bv {x y : U8} (h : x.bv = y.bv) : x = y := by
  cases x
  cases y
  simp_all

/-- IF's lines masked again are the same. -/
theorem lines_mask : ∀ b : BitVec 8, (b &&& 31#8) &&& 31#8 = b &&& 31#8 := by
  decide

theorem mask_none : ∀ b : BitVec 8, b &&& ~~~ 0#8 = b := by
  decide

/-- The M-cycles' bytes, zeros after them. -/
def pad (l : List U8) : Array U8 7#usize :=
  .from ((l ++ List.replicate 7 0#u8).take 7) (by simp)

theorem pad_val (l : List U8) : (pad l).val = (l ++ List.replicate 7 0#u8).take 7 := by
  simp [pad]

/-- An M-cycle's index. -/
def idx : Nat → Usize
  | 0 => 0#usize
  | 1 => 1#usize
  | 2 => 2#usize
  | 3 => 3#usize
  | 4 => 4#usize
  | 5 => 5#usize
  | _ => 6#usize

theorem idx_val {n : Nat} (h : n < 7) : (idx n).val = n := by
  match n, h with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ | 6, _ => rfl

theorem mcycles_eq : sm83.claim.MCYCLES = 7#usize := by unfold sm83.claim.MCYCLES; rfl

theorem lines_eq : sm83.claim.LINES = 31#u8 := by unfold sm83.claim.LINES; rfl

theorem byte_at_pad {l : List U8} {k : Usize} {v : U8} (hk : k.val < 7) (hv : l[k.val]? = some v) :
    sm83.claim.byte_at (pad l) k = ok v := by
  have hlt : k < sm83.claim.MCYCLES := by rw [mcycles_eq]; scalar_tac
  have hg : (pad l).val[k.val]? = some v := by
    have hl : k.val < l.length := by
      rw [List.getElem?_eq_some_iff] at hv
      exact hv.1
    rw [pad_val, List.getElem?_take_of_lt hk, List.getElem?_append_left hl, hv]
  unfold sm83.claim.byte_at
  simp only [hlt, ite_true]
  unfold Array.index_usize
  simp only [Array.getElem?_Usize_eq, hg]

theorem line_pad {mem : Rec} {l : List U8} {k : Usize} {v : U8} (hm : mem.lines = pad l)
    (hk : k.val < 7) (hv : l[k.val]? = some v) :
    sm83.claim.Recorder.line mem k = ok (v &&& 31#u8) := by
  unfold sm83.claim.Recorder.line
  rw [hm, byte_at_pad hk hv, lines_eq]
  simp

theorem mid_pad {mem : Rec} {l : List U8} {k : Usize} {v : U8} (hm : mem.mids = pad l)
    (hk : k.val < 7) (hv : l[k.val]? = some v) :
    sm83.claim.Recorder.mid mem k = ok (v &&& 31#u8) := by
  unfold sm83.claim.Recorder.mid
  rw [hm, byte_at_pad hk hv, lines_eq]
  simp

theorem zero_or_bv : ∀ b : BitVec 8, 0#8 ||| b = b := by
  decide

theorem zero_or (x : U8) : (0#u8 : U8) ||| x = x := u8_eq_of_bv (zero_or_bv x.bv)

/-- A byte more is the pad with it in its place. -/
theorem pad_set {l : List U8} {v : U8} (h : l.length < 7) :
    (pad (l ++ [v])).val = (pad l).val.set l.length v := by
  rw [pad_val, pad_val]
  apply List.ext_getElem?
  intro k
  by_cases hk : k < 7
  · rw [List.getElem?_take_of_lt hk, List.getElem?_set]
    rcases Nat.lt_trichotomy k l.length with hl | hl | hl
    · rw [List.append_assoc, List.getElem?_append_left hl, ite_eq_right (by omega),
        List.getElem?_take_of_lt hk, List.getElem?_append_left hl]
    · subst hl
      simp [h]
    · rw [ite_eq_right (by omega), List.getElem?_take_of_lt hk,
        List.getElem?_append_right (by simp; omega), List.getElem?_append_right (by omega)]
      rw [List.getElem?_replicate, List.getElem?_replicate]
      simp only [List.length_append, List.length_singleton]
      rw [ite_eq_left (by omega), ite_eq_left (by omega)]
  · rw [List.getElem?_eq_none (by simp; omega), List.getElem?_eq_none (by simp; omega)]

/-! ### The core's M-cycles -/

/-- The core's M-cycle, the memory answering `byte` (but at IE's address,
where its own register does), `line` on IF's lines from E to H. -/
def coreStep (net : Net) (byte line : U8) : Result (Option Acc × Net) := do
  let (a, n) ← sm83.relation.Net.mcycle
    sm83.claim.core_follows_from.closure.Insts.CoreOpsFunctionFnMutTupleU16U8
    { net with int := line } byte
  ok (a, n)

/-- The same on an M-cycle's input: IF's lines from E to H, then those it ends
with, less what it acknowledged, for the next M-cycle's A to D. -/
def netCpu (n : Net) (i : CpuIn) : Result (Option Acc × Net) := do
  let (a, m) ← coreStep n i.byte (i.mid &&& 31#u8)
  ok (a, { m with int_before := (i.line &&& 31#u8) &&& ~~~ m.acks })

/-- The core over several. -/
def netPath : Net → List CpuIn → Result Net
  | n, [] => ok n
  | n, i :: is => do
    let (_, m) ← netCpu n i
    netPath m is

theorem netPath_snoc {n m : Net} {is : List CpuIn} {i : CpuIn} (h : netPath n is = ok m) :
    netPath n (is ++ [i]) = (do let (_, k) ← netCpu m i; ok k) := by
  induction is generalizing n with
  | nil =>
    obtain rfl := Result.ok_injective h
    rfl
  | cons j js ih =>
    simp only [netPath, List.cons_append] at h ⊢
    obtain ⟨⟨a, k⟩, hk, h⟩ := bind_eq_ok h
    rw [hk]
    simpa using ih h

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

theorem usize_add_one {m k : Usize} (h : m + 1#usize = ok k) : k.val = m.val + 1 := by
  have hle : m.val + (1#usize : Usize).val ≤ UScalar.max .Usize := by
    by_contra hgt
    have := UScalar.add_equiv m 1#usize
    rw [h] at this
    have := this.1
    scalar_tac
  obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists (UScalar.add_spec (x := m) (y := 1#usize) hle)
  rw [h] at hz
  obtain rfl := Result.ok_injective hz
  simpa using hzv

/-- The loop's body, an M-cycle before the last: taken apart. -/
theorem core_body {net : Net} {mem : Rec} {last m : Usize} {acked : U8} {same : Bool} {r}
    (hlt : m.val < last.val)
    (hr : sm83.claim.core_follows_from_loop.body mem last net acked same m = ok r) :
    ∃ byte md ln acc mine b i3 k, sm83.claim.byte_at mem.bytes m = ok byte ∧
      sm83.claim.Recorder.mid mem m = ok md ∧
      sm83.relation.Net.mcycle
        sm83.claim.core_follows_from.closure.Insts.CoreOpsFunctionFnMutTupleU16U8
        { net with int := md &&& ~~~ acked } byte = ok (acc, mine) ∧
      (match acc with
        | none => ok false
        | some a => do
          let t ← sm83.claim.access_at mem.trace m
          sm83.claim.same_access a t) = ok b ∧
      sm83.claim.byte_at mem.acks m = ok i3 ∧
      sm83.claim.Recorder.line mem m = ok ln ∧ k.val = m.val + 1 ∧
      r = .cont ({ mine with int_before := ln &&& ~~~ (acked ||| mine.acks) },
        acked ||| mine.acks, (same && b) && decide (mine.acks = i3), k) := by
  unfold sm83.claim.core_follows_from_loop.body at hr
  have h : m < last := by scalar_tac
  simp only [h, ite_true] at hr
  obtain ⟨byte, hby, hr⟩ := bind_eq_ok hr
  obtain ⟨md, hmd, hr⟩ := bind_eq_ok hr
  obtain ⟨i1, hi1, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective hi1
  obtain ⟨i2, hi2, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective hi2
  obtain ⟨⟨acc, mine⟩, hm, hr⟩ := bind_eq_ok hr
  obtain ⟨b, hbb, hr⟩ := bind_eq_ok hr
  obtain ⟨i3, hi3, hr⟩ := bind_eq_ok hr
  obtain ⟨a1, ha1, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective ha1
  obtain ⟨ln, hln, hr⟩ := bind_eq_ok hr
  obtain ⟨i5, hi5, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective hi5
  obtain ⟨i6, hi6, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective hi6
  obtain ⟨k, hk, hr⟩ := bind_eq_ok hr
  exact ⟨byte, md, ln, acc, mine, b, i3, k, hby, hmd, hm, hbb, hi3, hln, usize_add_one hk,
    (Result.ok_injective hr).symm⟩

/-- Past the last, the loop is done. -/
theorem core_done {net : Net} {mem : Rec} {last m : Usize} {acked : U8} {same : Bool}
    (hge : last.val ≤ m.val) :
    sm83.claim.core_follows_from_loop net mem last acked same m = ok (same, net) := by
  rw [core_follows_step]
  unfold sm83.claim.core_follows_from_loop.body
  have h : ¬ (m < last) := by scalar_tac
  simp [h]

/-- Once they differ, they do to the end. -/
theorem core_false {mem : Rec} {last : Usize} : ∀ (d : Nat) (net : Net) (m : Usize) (acked : U8) r,
    last.val - m.val = d →
    sm83.claim.core_follows_from_loop net mem last acked false m = ok r → r.1 = false := by
  intro d
  induction d with
  | zero =>
    intro net m acked r hd h
    rw [core_done (by omega)] at h
    rw [← Result.ok_injective h]
  | succ d ih =>
    intro net m acked r hd h
    rw [core_follows_step] at h
    obtain ⟨x, hx, h⟩ := bind_eq_ok h
    obtain ⟨_, _, _, _, mine, b, i3, k, -, -, -, -, -, -, hk, rfl⟩ := core_body (by omega) hx
    simp only [Bool.false_and] at h
    exact ih _ k _ r (by omega) h

/-- An M-cycle of the loop that agrees to the end, where nothing is
acknowledged: the core's own, the access ceres's. -/
theorem core_one {net E : Net} {mem : Rec} {last m : Usize} {i : CpuIn}
    (hacks : mem.acks = Array.repeat 7#usize 0#u8) (hm7 : m.val < 7) (hlt : m.val < last.val)
    (hby : sm83.claim.byte_at mem.bytes m = ok i.byte)
    (hmd : sm83.claim.Recorder.mid mem m = ok (i.mid &&& 31#u8))
    (hln : sm83.claim.Recorder.line mem m = ok (i.line &&& 31#u8))
    (h : sm83.claim.core_follows_from_loop net mem last 0#u8 true m = ok (true, E)) :
    ∃ a net' k, sm83.claim.access_at mem.trace m = ok a ∧ netCpu net i = ok (some a, net') ∧
      net'.acks = 0#u8 ∧ k.val = m.val + 1 ∧
      sm83.claim.core_follows_from_loop net' mem last 0#u8 true k = ok (true, E) := by
  rw [core_follows_step] at h
  obtain ⟨x, hx, h⟩ := bind_eq_ok h
  obtain ⟨byte, md, ln, acc, mine, b, i3, k, hb', hm', hmc, hbb, hi3, hl', hk, rfl⟩ :=
    core_body hlt hx
  rw [hby] at hb'
  obtain rfl := Result.ok_injective hb'
  rw [hmd] at hm'
  obtain rfl := Result.ok_injective hm'
  rw [hln] at hl'
  obtain rfl := Result.ok_injective hl'
  simp only [Bool.true_and] at h
  have hs : (b && decide (mine.acks = i3)) = true := by
    cases hc : (b && decide (mine.acks = i3))
    · rw [hc] at h
      exact absurd (core_false _ _ _ _ _ rfl h) (by simp)
    · rfl
  have hack0 : i3 = 0#u8 := by
    have : sm83.claim.byte_at (Array.repeat 7#usize 0#u8) m = ok 0#u8 := by
      unfold sm83.claim.byte_at
      have hlt' : m < sm83.claim.MCYCLES := by rw [mcycles_eq]; scalar_tac
      simp only [hlt', ite_true]
      have hg : (Array.repeat 7#usize (0#u8 : U8)).val[m.val]? = some 0#u8 := by
        rw [show (Array.repeat 7#usize (0#u8 : U8)).val = List.replicate 7 0#u8 from by simp,
          List.getElem?_replicate, ite_eq_left hm7]
      unfold Array.index_usize
      simp only [Array.getElem?_Usize_eq, hg]
    rw [hacks, this] at hi3
    exact (Result.ok_injective hi3).symm
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hs
  obtain ⟨rfl, hma⟩ := hs
  rw [hack0] at hma
  cases acc with
  | none => cases Result.ok_injective hbb
  | some a =>
    obtain ⟨t, ht, hsa⟩ := bind_eq_ok hbb
    obtain rfl := same_access_eq hsa
    have hint : (i.mid &&& 31#u8) &&& ~~~ (0#u8 : U8) = i.mid &&& 31#u8 :=
      u8_eq_of_bv (mask_none (i.mid &&& 31#u8).bv)
    rw [hint] at hmc
    refine ⟨a, { mine with int_before := (i.line &&& 31#u8) &&& ~~~ mine.acks }, k, ht,
      by simp [netCpu, coreStep, hmc], hma, hk, ?_⟩
    rw [zero_or] at h
    simpa [hma, hack0] using h

/-- The loop's M-cycles up to the `j`th are the core's path on what the
memory gives. -/
theorem core_path {net E : Net} {mem : Rec} {last : Usize} {is : List CpuIn}
    (hacks : mem.acks = Array.repeat 7#usize 0#u8) (h7 : is.length ≤ 7)
    (hby : mem.bytes = pad (is.map CpuIn.byte)) (hln : mem.lines = pad (is.map CpuIn.line))
    (hmd : mem.mids = pad (is.map CpuIn.mid))
    (h : sm83.claim.core_follows_from_loop net mem last 0#u8 true 0#usize = ok (true, E)) :
    ∀ j, j ≤ is.length → j ≤ last.val → ∃ n k, netPath net (is.take j) = ok n ∧ k.val = j ∧
      sm83.claim.core_follows_from_loop n mem last 0#u8 true k = ok (true, E) := by
  intro j
  induction j with
  | zero => exact fun _ _ => ⟨net, 0#usize, rfl, rfl, h⟩
  | succ j ih =>
    intro h1 h2
    obtain ⟨n, k, hp, hk, hl⟩ := ih (by omega) (by omega)
    have hj : j < is.length := by omega
    have hb : sm83.claim.byte_at mem.bytes k = ok is[j].byte := by
      rw [hby]
      exact byte_at_pad (by omega) (by rw [hk]; simp [hj])
    have hl' := line_pad (k := k) (v := is[j].line) hln (by omega) (by rw [hk]; simp [hj])
    have hm' := mid_pad (k := k) (v := is[j].mid) hmd (by omega) (by rw [hk]; simp [hj])
    obtain ⟨a, n', k', -, hn, -, hk', hl2⟩ := core_one hacks (by omega) (by omega) hb hm' hl' hl
    refine ⟨n', k', ?_, by omega, hl2⟩
    rw [List.take_succ_eq_append_getElem hj, netPath_snoc hp, hn]
    simp

/-! ### An instruction's M-cycles -/

theorem counts_bounds {op : U8} {a b : Usize} (h : sm83.claim.counts op = ok (a, b)) :
    (1 ≤ a.val ∧ a.val ≤ 6) ∧ 1 ≤ b.val ∧ b.val ≤ 6 := by
  unfold sm83.claim.counts at h
  simp only [lift, bind_ok] at h
  repeat' split at h
  all_goals
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    decide

/-- The M-cycles an instruction may take are some the claim is asked of, one
to six; and its opcode is an instruction's. -/
theorem may_take_parts {op cb : U8} {n : Usize} (h : sm83.claim.may_take op cb n = ok true) :
    sm83.claim.could_take op n = ok true ∧ 1 ≤ n.val ∧ n.val ≤ 6 := by
  unfold sm83.claim.could_take
  by_cases hcb : op = 203#u8
  · subst hcb
    unfold sm83.claim.may_take at h
    simp only [ite_true, lift, bind_ok] at h ⊢
    obtain ⟨o, ho, h⟩ := bind_eq_ok h
    have hn := Result.ok_injective h
    simp only [decide_eq_true_eq] at hn
    subst hn
    split_ifs at ho <;> obtain rfl := Result.ok_injective ho <;> simp
  · unfold sm83.claim.may_take at h ⊢
    simp only [hcb, ite_false] at h ⊢
    obtain ⟨⟨a, b⟩, hc, h⟩ := bind_eq_ok h
    obtain ⟨l, hl, h⟩ := bind_eq_ok h
    have hab := counts_bounds hc
    have h' := Result.ok_injective h
    simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at h'
    refine ⟨by simp [hc, hl, h'], ?_, ?_⟩ <;> rcases h'.2 with e | e <;> rw [e] <;> omega

theorem takes_legal {op : U8} (h : Takes op) : sm83.claim.legal op = ok true := by
  obtain ⟨m, h⟩ := h
  unfold sm83.claim.could_take at h
  by_cases hcb : op = 203#u8
  · subst hcb
    unfold sm83.claim.legal
    split <;> first
      | (rename_i e; exact absurd e (by decide))
      | simp
  · simp only [hcb, ite_false] at h
    unfold sm83.claim.may_take at h
    simp only [hcb, ite_false] at h
    obtain ⟨⟨a, b⟩, hc, h⟩ := bind_eq_ok h
    obtain ⟨l, hl, h⟩ := bind_eq_ok h
    have h' := Result.ok_injective h
    simp only [Bool.and_eq_true] at h'
    rw [hl, h'.1]

/-! ### Ceres's CPU between M-cycles -/

/-- An opcode the claim takes is not one of the eleven that lock the core. -/
theorem takes_not_illegal {op : U8} (h : Takes op) : sm83.relation.illegal_op op = ok false := by
  have hl := takes_legal h
  unfold sm83.claim.legal at hl
  unfold sm83.relation.illegal_op
  split
  all_goals first | rfl | (simp at hl)

/-- An illegal opcode is not one the claim takes. -/
theorem illegal_not_takes {op : U8} (h : sm83.relation.illegal_op op = ok true) : ¬ Takes op := by
  intro hT
  rw [takes_not_illegal hT] at h
  simp at h

/-- Where ceres's CPU is: in an instruction, in an interrupt's entry, halted,
about to wake, or locked by an illegal opcode. -/
inductive Stage
  | instr
  | entry
  | halted
  | waking
  | locked

/-- Ceres's CPU between two M-cycles: the registers where its stage began, the
opcode of an instruction, IE and IF's lines then, and what its M-cycles since
gave (an entry's from the fetch it takes). -/
structure CerCpu where
  stage : Stage
  regs : Cpu
  op : U8
  ie : U8
  before : U8
  ins : List CpuIn

/-- The memory its stage runs on: what its M-cycles gave, zeros after. -/
def memOf (c : CerCpu) (is : List CpuIn) : Rec :=
  { bytes := pad (is.map CpuIn.byte), trace := Array.repeat 7#usize .Idle, count := 0#usize,
    lines := pad (is.map CpuIn.line), mids := pad (is.map CpuIn.mid), before := c.before,
    ie := c.ie, acked := 0#u8, acks := Array.repeat 7#usize 0#u8, time := 0#usize,
    deferred := 0#usize, peeked := 0#u8, clash := false }

theorem memOf_new (c : CerCpu) (is : List CpuIn) :
    sm83.claim.Recorder.new (pad (is.map CpuIn.byte)) (pad (is.map CpuIn.line))
      (pad (is.map CpuIn.mid)) c.before c.ie 0#u8 = ok (memOf c is) := rfl

/-- A run's memory, its bytes and lines those it was given. -/
def given (mem m1 : Rec) : Rec :=
  { m1 with bytes := mem.bytes, lines := mem.lines, mids := mem.mids }

/-- The same, nothing acknowledged. -/
def quiet (mem m1 : Rec) : Rec := { given mem m1 with acks := Array.repeat 7#usize 0#u8 }

/-- What Kani proves of the other stages (`netlist_sm83_interrupt_entry`,
`netlist_sm83_halted`, `netlist_sm83_halted_from_halt`, `netlist_sm83_wake`). -/
def KaniEntry : Prop :=
  ∀ (net : Net) (cpu : Cpu) bytes lines mids before ie peeked mem,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.entry_agrees net cpu mem = ok true

def KaniHalted : Prop :=
  ∀ (net : Net) (cpu : Cpu) bytes lines mids before ie peeked mem,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.halted_agrees net cpu mem = ok true

def KaniWake : Prop :=
  ∀ (net : Net) (cpu : Cpu) bytes lines mids before ie peeked mem,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.wake_agrees net cpu mem = ok true

theorem line_before_of {c : CerCpu} (hbl : c.before &&& 31#u8 = c.before) (is : List CpuIn) :
    sm83.claim.Recorder.line_before (memOf c is) = ok c.before := by
  unfold sm83.claim.Recorder.line_before
  rw [lines_eq, show (memOf c is).before = c.before from rfl, hbl]

/-- The claim on ceres's instruction, taken apart: it runs, for M-cycles it
may take; and, asked of those, the core's
M-cycles make the same accesses, and the next stage begins (`left`). -/
theorem claim_parts (k : KaniInstruction) {net : Net} {c : CerCpu} {m0 : Usize}
    (hc : sm83.claim.could_take c.op m0 = ok true) (hb : Begins net c.regs c.op c.ie c.before)
    (hbl : c.before &&& 31#u8 = c.before) (is : List CpuIn) :
    ∃ begun cpu' m1, sm83.claim.ceres_runs c.regs c.op (memOf c is) = ok (begun, cpu', m1) ∧
      (∃ fr, sm83.claim.may_take c.op fr m1.count = ok true) ∧
      (m1.count = m0 →
        ∃ E i1 ln, sm83.claim.core_follows net (quiet (memOf c is) m1) m0 = ok (true, E) ∧
          m0 - 1#usize = ok i1 ∧
          sm83.claim.Recorder.line (quiet (memOf c is) m1) i1 = ok ln ∧
          sm83.claim.left E cpu' begun m1.ie ln = ok true) := by
  obtain ⟨hbd, hrd⟩ := hb
  have kk := k net c.regs c.op _ _ _ c.before c.ie 0#u8 m0 _ (memOf_new c is)
  have hlb := line_before_of hbl is
  unfold sm83.claim.instruction_agrees at kk
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [hc] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b1, h, kk⟩ := bind_eq_ok kk
  rw [hbd] at h; obtain rfl := Result.ok_injective h
  obtain ⟨i, h, kk⟩ := bind_eq_ok kk
  rw [hlb] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b2, h, kk⟩ := bind_eq_ok kk
  rw [show (memOf c is).ie = c.ie from rfl, hrd] at h; obtain rfl := Result.ok_injective h
  simp only [Bool.or_self, not_true_eq_false, decide_false, Bool.false_eq_true, ite_false] at kk
  obtain ⟨⟨begun, cpu1, m1⟩, hrun, kk⟩ := bind_eq_ok kk
  obtain ⟨fr, -, kk⟩ := bind_eq_ok kk
  obtain ⟨b3, hb3, kk⟩ := bind_eq_ok kk
  have kk1 : (if (m1.clash || (m1.acked != 0#u8) || decide (¬ (b3 = true))) = true then ok false else
      (if (m1.count != m0) = true then ok true else do
          let (same, net1) ← sm83.claim.core_follows net (quiet (memOf c is) m1) m0
          let i1 ← m0 - 1#usize
          let line ← sm83.claim.Recorder.line (quiet (memOf c is) m1) i1
          let b5 ← sm83.claim.left net1 cpu1 begun m1.ie line
          ok (same && b5))) = ok true := kk
  clear kk
  split at kk1
  · cases Result.ok_injective kk1
  rename_i hcl
  simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, not_not] at hcl
  obtain ⟨-, rfl⟩ := hcl
  refine ⟨begun, cpu1, m1, hrun, ⟨fr, hb3⟩, fun hcnt => ?_⟩
  rw [hcnt] at kk1
  simp only [bne_self_eq_false, Bool.false_eq_true, ite_false] at kk1
  obtain ⟨⟨same, net1⟩, hfol, kk1⟩ := bind_eq_ok kk1
  obtain ⟨i1, hi1, kk1⟩ := bind_eq_ok kk1
  obtain ⟨ln, hln1, kk1⟩ := bind_eq_ok kk1
  obtain ⟨rel, hrel, kk1⟩ := bind_eq_ok kk1
  simp only [Result.ok.injEq, Bool.and_eq_true] at kk1
  obtain ⟨rfl, rfl⟩ := kk1
  exact ⟨net1, i1, ln, hfol, hi1, hln1, hrel⟩

/-- One of the core's M-cycles against ceres's, whatever it acknowledges. -/
theorem core_last {net E : Net} {mem : Rec} {m k : Usize} {i : CpuIn} (hk : k.val = m.val + 1)
    (hby : sm83.claim.byte_at mem.bytes m = ok i.byte)
    (hmd : sm83.claim.Recorder.mid mem m = ok (i.mid &&& 31#u8))
    (hln : sm83.claim.Recorder.line mem m = ok (i.line &&& 31#u8))
    (h : sm83.claim.core_follows_from net mem m k = ok (true, E)) :
    ∃ a, sm83.claim.access_at mem.trace m = ok a ∧ netCpu net i = ok (some a, E) ∧
      sm83.claim.byte_at mem.acks m = ok E.acks := by
  unfold sm83.claim.core_follows_from at h
  rw [core_follows_step] at h
  obtain ⟨x, hx, h⟩ := bind_eq_ok h
  obtain ⟨byte, md, ln, acc, mine, b, i3, k', hb', hm', hmc, hbb, hi3, hl', hk', rfl⟩ :=
    core_body (by omega) hx
  rw [hby] at hb'
  obtain rfl := Result.ok_injective hb'
  rw [hmd] at hm'
  obtain rfl := Result.ok_injective hm'
  rw [hln] at hl'
  obtain rfl := Result.ok_injective hl'
  simp only at h
  rw [core_done (by omega)] at h
  obtain ⟨hs, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  simp only [Bool.true_and, Bool.and_eq_true, decide_eq_true_eq] at hs
  obtain ⟨rfl, hack⟩ := hs
  cases acc with
  | none => cases Result.ok_injective hbb
  | some a =>
    obtain ⟨t, ht, hsa⟩ := bind_eq_ok hbb
    obtain rfl := same_access_eq hsa
    have hint : (i.mid &&& 31#u8) &&& ~~~ (0#u8 : U8) = i.mid &&& 31#u8 :=
      u8_eq_of_bv (mask_none (i.mid &&& 31#u8).bv)
    rw [hint] at hmc
    exact ⟨a, ht, by simp [netCpu, coreStep, hmc], by rw [hi3, hack]⟩

/-- An array updated in its bounds. -/
theorem array_update {a : Array U8 7#usize} {m : Usize} {v : U8} (h : m.val < 7) :
    ∃ b, Array.update a m v = ok b ∧ b.val = a.val.set m.val v := by
  have hl : m.val < a.val.length := by simpa using h
  have hg := List.getElem?_eq_getElem hl
  unfold Array.update
  simp only [Array.getElem?_Usize_eq, hg]
  exact ⟨_, rfl, by simp⟩


/-! ### The stages of one M-cycle, and an interrupt's entry -/

/-- A check that fails at once on `c`, passed: the rest passed. -/
theorem rest_ok {c : Bool} {x : Result Bool} (h : (if c = true then ok false else x) = ok true) :
    x = ok true := by
  cases c <;> simp_all

theorem byte_zero (c : CerCpu) (i : CpuIn) (m1 : Rec) :
    sm83.claim.byte_at (quiet (memOf c [i]) m1).bytes 0#usize = ok i.byte :=
  byte_at_pad (l := [i.byte]) (by simp) (by simp)

theorem line_zero (c : CerCpu) (i : CpuIn) (m1 : Rec) :
    sm83.claim.Recorder.line (quiet (memOf c [i]) m1) 0#usize = ok (i.line &&& 31#u8) :=
  line_pad (l := [i.line]) rfl (by simp) (by simp)

theorem mid_zero (c : CerCpu) (i : CpuIn) (m1 : Rec) :
    sm83.claim.Recorder.mid (quiet (memOf c [i]) m1) 0#usize = ok (i.mid &&& 31#u8) :=
  mid_pad (l := [i.mid]) rfl (by simp) (by simp)

/-- A memory with nothing acknowledged has nothing in any M-cycle. -/
theorem acks_zero {m : Usize} (hm7 : m.val < 7) :
    sm83.claim.byte_at (Array.repeat 7#usize 0#u8) m = ok 0#u8 := by
  unfold sm83.claim.byte_at
  have hlt' : m < sm83.claim.MCYCLES := by rw [mcycles_eq]; scalar_tac
  simp only [hlt', ite_true]
  have hg : (Array.repeat 7#usize (0#u8 : U8)).val[m.val]? = some 0#u8 := by
    rw [show (Array.repeat 7#usize (0#u8 : U8)).val = List.replicate 7 0#u8 from by simp,
      List.getElem?_replicate, ite_eq_left hm7]
  unfold Array.index_usize
  simp only [Array.getElem?_Usize_eq, hg]

/-- The core's M-cycle on a memory with nothing acknowledged acknowledges
nothing. -/
theorem quiet_acks {c : CerCpu} {i : CpuIn} {m1 : Rec} {E : Net}
    (h : sm83.claim.byte_at (quiet (memOf c [i]) m1).acks 0#usize = ok E.acks) : E.acks = 0#u8 := by
  have : sm83.claim.byte_at (Array.repeat 7#usize 0#u8) 0#usize = ok E.acks := h
  rw [acks_zero (by simp)] at this
  exact (Result.ok_injective this).symm

/-- A halted M-cycle: ceres's halted step, beside the core's M-cycle, no access
on either, and both halted after it or about to wake; where the requests of its
E to H are there still as it ends (`stays`), as nothing takes one away while
the CPU is halted. -/
theorem halted_step (k : KaniHalted) {net : Net} {c : CerCpu}
    (hh : sm83.claim.halts net c.regs c.ie c.before = ok true)
    (hbl : c.before &&& 31#u8 = c.before) {i : CpuIn}
    (hs : sm83.claim.stays (memOf c [i]) = ok true) :
    ∃ req cpu' m1 a E, sm83.claim.ceres_halted c.regs (memOf c [i]) = ok ((req, true), cpu', m1) ∧
      sm83.claim.access_at m1.trace 0#usize = ok a ∧ netCpu net i = ok (some a, E) ∧
      E.acks = 0#u8 ∧ (if req then sm83.claim.wakes E cpu' m1.ie (i.line &&& 31#u8)
        else sm83.claim.halts E cpu' m1.ie (i.line &&& 31#u8)) = ok true := by
  have kk := k net c.regs _ _ _ c.before c.ie 0#u8 _ (memOf_new c [i])
  unfold sm83.claim.halted_agrees at kk
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [line_before_of hbl] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [show (memOf c [i]).ie = c.ie from rfl, hh] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b1, h1, kk⟩ := bind_eq_ok kk
  rw [hs] at h1; obtain rfl := Result.ok_injective h1
  simp only [Bool.or_self] at kk
  obtain ⟨⟨⟨req, hal⟩, cpu1, m1⟩, hrun, kk⟩ := bind_eq_ok kk
  obtain ⟨⟨same, E⟩, hfol, kk⟩ := bind_eq_ok kk
  obtain ⟨ln, hln, kk⟩ := bind_eq_ok kk
  obtain ⟨aft, haft, kk⟩ := bind_eq_ok kk
  have h' := Result.ok_injective kk
  simp only [Bool.and_eq_true] at h'
  obtain ⟨⟨⟨-, rfl⟩, rfl⟩, rfl⟩ := h'
  have hl := line_zero c i m1
  have hln' : sm83.claim.Recorder.line (quiet (memOf c [i]) m1) 0#usize = ok ln := hln
  rw [hl] at hln'
  obtain rfl := Result.ok_injective hln'
  obtain ⟨a, ha, hn, hk⟩ := core_last (m := 0#usize) (k := 1#usize) (by simp) (byte_zero c i m1)
    (mid_zero c i m1) hl hfol
  exact ⟨req, cpu1, m1, a, E, hrun, ha, hn, quiet_acks hk, haft⟩

/-- The wake-up's M-cycle: ceres's step from the request it sampled, the same
access as the core's, and the next stage. -/
theorem wake_step (k : KaniWake) {net : Net} {c : CerCpu}
    (hh : sm83.claim.wakes net c.regs c.ie c.before = ok true)
    (hbl : c.before &&& 31#u8 = c.before) (i : CpuIn) :
    ∃ begun cpu' m1 a E, sm83.claim.ceres_wakes c.regs (memOf c [i]) = ok (begun, cpu', m1) ∧
      sm83.claim.access_at m1.trace 0#usize = ok a ∧ netCpu net i = ok (some a, E) ∧
      E.acks = 0#u8 ∧ sm83.claim.left E cpu' begun m1.ie (i.line &&& 31#u8) = ok true := by
  have kk := k net c.regs _ _ _ c.before c.ie 0#u8 _ (memOf_new c [i])
  unfold sm83.claim.wake_agrees at kk
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [line_before_of hbl] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [show (memOf c [i]).ie = c.ie from rfl, hh] at h; obtain rfl := Result.ok_injective h
  simp only [ite_true] at kk
  obtain ⟨⟨begun, cpu1, m1⟩, hrun, kk⟩ := bind_eq_ok kk
  replace kk := rest_ok kk
  obtain ⟨⟨same, E⟩, hfol, kk⟩ := bind_eq_ok kk
  obtain ⟨b2, -, kk⟩ := bind_eq_ok kk
  obtain ⟨ln, hln, kk⟩ := bind_eq_ok kk
  obtain ⟨b3, hb3, kk⟩ := bind_eq_ok kk
  have h' := Result.ok_injective kk
  simp only [Bool.and_eq_true] at h'
  obtain ⟨⟨-, rfl⟩, rfl⟩ := h'
  have hl := line_zero c i m1
  have hln' : sm83.claim.Recorder.line (quiet (memOf c [i]) m1) 0#usize = ok ln := hln
  rw [hl] at hln'
  obtain rfl := Result.ok_injective hln'
  obtain ⟨a, ha, hn, hk⟩ := core_last (m := 0#usize) (k := 1#usize) (by simp) (byte_zero c i m1)
    (mid_zero c i m1) hl hfol
  exact ⟨begun, cpu1, m1, a, E, hrun, ha, hn, quiet_acks hk, hb3⟩

/-- What Kani proves of the lock (`netlist_sm83_lock_begins`,
`netlist_sm83_locked`). -/
def KaniLockBegins : Prop :=
  ∀ (net : Net) (cpu : Cpu) (op : U8) bytes lines mids before ie peeked mem,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.lock_begins_agrees net cpu op mem = ok true

def KaniLocked : Prop :=
  ∀ (net : Net) (cpu : Cpu) bytes lines mids before ie peeked mem,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.locked_agrees net cpu mem = ok true

/-- The step that executes an illegal opcode, from where it begins: ceres runs
it and halts with IE clear, makes no access, and the core makes none either;
both are locked after. -/
theorem lock_begin_step (k : KaniLockBegins) {net : Net} {c : CerCpu}
    (hb : Begins net c.regs c.op c.ie c.before)
    (hil : sm83.relation.illegal_op c.op = ok true)
    (hbl : c.before &&& 31#u8 = c.before) (i : CpuIn) :
    ∃ begun cpu' m1 a E, sm83.claim.ceres_runs c.regs c.op (memOf c [i]) = ok (begun, cpu', m1) ∧
      sm83.claim.access_at m1.trace 0#usize = ok a ∧ netCpu net i = ok (some a, E) ∧
      E.acks = 0#u8 ∧ m1.count = 0#usize ∧
      sm83.claim.locks E cpu' m1.ie (i.line &&& 31#u8) = ok true := by
  have kk := k net c.regs c.op _ _ _ c.before c.ie 0#u8 _ (memOf_new c [i])
  unfold sm83.claim.lock_begins_agrees at kk
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [hil] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [hb.1] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [line_before_of hbl] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [show (memOf c [i]).ie = c.ie from rfl, hb.2] at h; obtain rfl := Result.ok_injective h
  simp only [Bool.not_true, Bool.or_self, ite_false, Bool.false_or] at kk
  obtain ⟨⟨begun, cpu1, m1⟩, hrun, kk⟩ := bind_eq_ok kk
  obtain ⟨⟨same, E⟩, hfol, kk⟩ := bind_eq_ok kk
  obtain ⟨ln, hln, kk⟩ := bind_eq_ok kk
  obtain ⟨b3, hb3, kk⟩ := bind_eq_ok kk
  obtain ⟨b4, hb4, kk⟩ := bind_eq_ok kk
  have h' := Result.ok_injective kk
  simp only [Bool.and_eq_true] at h'
  obtain ⟨⟨⟨⟨⟨-, hcount⟩, -⟩, hb3t⟩, rfl⟩, rfl⟩ := h'
  have hcount' : m1.count = 0#usize := by simpa using hcount
  have hl := line_zero c i m1
  have hln' : sm83.claim.Recorder.line (quiet (memOf c [i]) m1) 0#usize = ok ln := hln
  rw [hl] at hln'
  obtain rfl := Result.ok_injective hln'
  obtain ⟨a, ha, hn, hk⟩ := core_last (m := 0#usize) (k := 1#usize) (by simp) (byte_zero c i m1)
    (mid_zero c i m1) hl hfol
  exact ⟨begun, cpu1, m1, a, E, hrun, ha, hn, quiet_acks hk, hcount', hb4⟩

/-- A locked M-cycle: ceres's halted step, which samples nothing (its IE is
clear), beside the core's, no access on either; both are locked after it. -/
theorem locked_step (k : KaniLocked) {net : Net} {c : CerCpu}
    (hh : sm83.claim.locks net c.regs c.ie c.before = ok true)
    (hbl : c.before &&& 31#u8 = c.before) (i : CpuIn) :
    ∃ req cpu' m1 a E, sm83.claim.ceres_halted c.regs (memOf c [i]) = ok ((req, true), cpu', m1) ∧
      req = false ∧ sm83.claim.access_at m1.trace 0#usize = ok a ∧ netCpu net i = ok (some a, E) ∧
      E.acks = 0#u8 ∧ sm83.claim.locks E cpu' m1.ie (i.line &&& 31#u8) = ok true := by
  have kk := k net c.regs _ _ _ c.before c.ie 0#u8 _ (memOf_new c [i])
  unfold sm83.claim.locked_agrees at kk
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [line_before_of hbl] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [show (memOf c [i]).ie = c.ie from rfl, hh] at h; obtain rfl := Result.ok_injective h
  simp only [ite_true] at kk
  obtain ⟨⟨⟨req, hal⟩, cpu1, m1⟩, hrun, kk⟩ := bind_eq_ok kk
  obtain ⟨⟨same, E⟩, hfol, kk⟩ := bind_eq_ok kk
  obtain ⟨ln, hln, kk⟩ := bind_eq_ok kk
  obtain ⟨aft, haft, kk⟩ := bind_eq_ok kk
  have h' := Result.ok_injective kk
  simp only [Bool.and_eq_true] at h'
  obtain ⟨⟨⟨⟨⟨⟨-, -⟩, -⟩, hreq'⟩, rfl⟩, rfl⟩, rfl⟩ := h'
  have hreq : req = false := by simpa using hreq'
  have hl := line_zero c i m1
  have hln' : sm83.claim.Recorder.line (quiet (memOf c [i]) m1) 0#usize = ok ln := hln
  rw [hl] at hln'
  obtain rfl := Result.ok_injective hln'
  obtain ⟨a, ha, hn, hk⟩ := core_last (m := 0#usize) (k := 1#usize) (by simp) (byte_zero c i m1)
    (mid_zero c i m1) hl hfol
  exact ⟨req, cpu1, m1, a, E, hrun, hreq, ha, hn, quiet_acks hk, haft⟩

/-- Zeros after the M-cycles are the memory's anyway. -/
theorem pad_zeros (l : List U8) (z : Nat) : pad (l ++ List.replicate z 0#u8) = pad l := by
  apply Aeneas.Std.Array.ext
  rw [pad_val, pad_val]
  apply List.ext_getElem?
  intro k
  by_cases hk : k < 7
  · rw [List.getElem?_take_of_lt hk, List.getElem?_take_of_lt hk, List.append_assoc,
      List.replicate_append_replicate]
    by_cases hl : k < l.length
    · rw [List.getElem?_append_left hl, List.getElem?_append_left hl]
    · rw [List.getElem?_append_right (by omega), List.getElem?_append_right (by omega),
        List.getElem?_replicate, List.getElem?_replicate, ite_eq_left (by omega),
        ite_eq_left (by omega)]
  · rw [List.getElem?_eq_none (by simp; omega), List.getElem?_eq_none (by simp; omega)]

theorem memOf_zeros (c : CerCpu) (is : List CpuIn) (z : Nat) :
    memOf c (is ++ List.replicate z ⟨0#u8, 0#u8, 0#u8⟩) = memOf c is := by
  unfold memOf
  simp only [List.map_append, List.map_replicate, pad_zeros]

theorem entry_eq : sm83.claim.ENTRY = 6#usize := by unfold sm83.claim.ENTRY; rfl

/-- A run's memory with other lines. -/
def withLines (mem : Rec) (l : Array U8 7#usize) : Rec := { mem with lines := l }

/-- An interrupt's entry, on the six M-cycles the fetch it takes starts: the
core's next five make the accesses of ceres's dispatch and its next fetch, the
last with the request it acknowledged off the lines, and the vector's
instruction begins. -/
theorem entry_full (k : KaniEntry) {net : Net} {c : CerCpu} {f x1 x2 x3 x4 x5 : CpuIn}
    (hh : sm83.claim.enters net c.regs c.ie (f.line &&& 31#u8) = ok true) :
    ∃ begun cpu' m1, sm83.claim.ceres_enters c.regs (memOf c [f, x1, x2, x3, x4, x5]) =
        ok (begun, cpu', m1) ∧
      ∃ a1 a2 a3 a4 a5 N1 N2 N3 N4 N5 op',
          sm83.claim.access_at m1.trace 1#usize = ok a1 ∧ netCpu net x1 = ok (some a1, N1) ∧
          sm83.claim.byte_at m1.acks 1#usize = ok N1.acks ∧
          sm83.claim.access_at m1.trace 2#usize = ok a2 ∧ netCpu N1 x2 = ok (some a2, N2) ∧
          sm83.claim.byte_at m1.acks 2#usize = ok N2.acks ∧
          sm83.claim.access_at m1.trace 3#usize = ok a3 ∧ netCpu N2 x3 = ok (some a3, N3) ∧
          sm83.claim.byte_at m1.acks 3#usize = ok N3.acks ∧
          sm83.claim.access_at m1.trace 4#usize = ok a4 ∧ netCpu N3 x4 = ok (some a4, N4) ∧
          sm83.claim.byte_at m1.acks 4#usize = ok N4.acks ∧
          sm83.claim.access_at m1.trace 5#usize = ok a5 ∧
          netCpu N4 { x5 with line := x5.line &&& ~~~ m1.acked } = ok (some a5, N5) ∧
          sm83.claim.byte_at m1.acks 5#usize = ok N5.acks ∧
          begun = .Fetched op' ∧ Begins N5 cpu' op' m1.ie ((x5.line &&& ~~~ m1.acked) &&& 31#u8) := by
  have kk := k net c.regs _ _ _ c.before c.ie 0#u8 _ (memOf_new c [f, x1, x2, x3, x4, x5])
  have hl0 : sm83.claim.Recorder.line (memOf c [f, x1, x2, x3, x4, x5]) 0#usize =
      ok (f.line &&& 31#u8) := line_pad (l := [f.line, x1.line, x2.line, x3.line, x4.line, x5.line]) rfl (by simp) (by simp)
  unfold sm83.claim.entry_agrees at kk
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [hl0] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [show (memOf c [f, x1, x2, x3, x4, x5]).ie = c.ie from rfl, hh] at h
  obtain rfl := Result.ok_injective h
  simp only [ite_true] at kk
  obtain ⟨⟨begun, cpu1, m1⟩, hrun, kk⟩ := bind_eq_ok kk
  refine ⟨begun, cpu1, m1, hrun, ?_⟩
  simp only [entry_eq] at kk
  replace kk := rest_ok kk
  obtain ⟨⟨s1, N1⟩, h1, kk⟩ := bind_eq_ok kk
  obtain ⟨⟨s2, N2⟩, h2, kk⟩ := bind_eq_ok kk
  obtain ⟨⟨s3, N3⟩, h3, kk⟩ := bind_eq_ok kk
  obtain ⟨⟨s4, N4⟩, h4, kk⟩ := bind_eq_ok kk
  obtain ⟨i1, hi1, kk⟩ := bind_eq_ok kk
  obtain rfl := Result.ok_injective hi1
  obtain ⟨i2, hi2, kk⟩ := bind_eq_ok kk
  obtain ⟨i3, hi3, kk⟩ := bind_eq_ok kk
  obtain ⟨i4, hi4, kk⟩ := bind_eq_ok kk
  obtain rfl := Result.ok_injective hi4
  obtain ⟨ls, hls, kk⟩ := bind_eq_ok kk
  obtain ⟨⟨s5, N5⟩, h5, kk⟩ := bind_eq_ok kk
  obtain ⟨ln, hln, kk⟩ := bind_eq_ok kk
  obtain ⟨v, hv, kk⟩ := bind_eq_ok kk
  have h' := Result.ok_injective kk
  simp only [Bool.and_eq_true] at h'
  obtain ⟨⟨⟨⟨⟨rfl, rfl⟩, rfl⟩, rfl⟩, rfl⟩, rfl⟩ := h'
  have hi2' : i2 = 5#usize := by
    obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.sub_spec (x := 6#usize) (y := 1#usize) (by scalar_tac))
    rw [hi2] at hz
    obtain rfl := Result.ok_injective hz
    exact UScalar.eq_of_val_eq (by simpa using hzv.1)
  subst hi2'
  let ys := [f.byte, x1.byte, x2.byte, x3.byte, x4.byte, x5.byte]
  let zs := [f.line, x1.line, x2.line, x3.line, x4.line, x5.line]
  let ms := [f.mid, x1.mid, x2.mid, x3.mid, x4.mid, x5.mid]
  have gb : (given (memOf c [f, x1, x2, x3, x4, x5]) m1).bytes = pad ys := rfl
  have gl : (given (memOf c [f, x1, x2, x3, x4, x5]) m1).lines = pad zs := rfl
  have gm : (given (memOf c [f, x1, x2, x3, x4, x5]) m1).mids = pad ms := rfl
  have byte : ∀ {m : Usize} {v : U8}, m.val < 7 → ys[m.val]? = some v →
      sm83.claim.byte_at (given (memOf c [f, x1, x2, x3, x4, x5]) m1).bytes m = ok v :=
    fun h hv => by rw [gb]; exact byte_at_pad h hv
  obtain ⟨a1, ha1, hn1, hk1⟩ := core_last (i := x1) (by simp) (byte (by simp) (by simp [ys]))
    (mid_pad gm (by simp) (by simp [ms])) (line_pad gl (by simp) (by simp [zs])) h1
  obtain ⟨a2, ha2, hn2, hk2⟩ := core_last (i := x2) (by simp) (byte (by simp) (by simp [ys]))
    (mid_pad gm (by simp) (by simp [ms])) (line_pad gl (by simp) (by simp [zs])) h2
  obtain ⟨a3, ha3, hn3, hk3⟩ := core_last (i := x3) (by simp) (byte (by simp) (by simp [ys]))
    (mid_pad gm (by simp) (by simp [ms])) (line_pad gl (by simp) (by simp [zs])) h3
  obtain ⟨a4, ha4, hn4, hk4⟩ := core_last (i := x4) (by simp) (byte (by simp) (by simp [ys]))
    (mid_pad gm (by simp) (by simp [ms])) (line_pad gl (by simp) (by simp [zs])) h4
  -- The last M-cycle's lines, the request acknowledged off them.
  have hi3' : i3 = x5.line := by
    have hb5 : sm83.claim.byte_at (pad zs) 5#usize = ok x5.line := byte_at_pad (by simp) (by simp [zs])
    unfold sm83.claim.byte_at at hb5
    have hlt : (5#usize : Usize) < sm83.claim.MCYCLES := by rw [mcycles_eq]; decide
    simp only [hlt, ite_true] at hb5
    have : Array.index_usize (pad zs) 5#usize = ok i3 := hi3
    rw [hb5] at this
    exact (Result.ok_injective this).symm
  subst hi3'
  have hls' : ls = pad [f.line, x1.line, x2.line, x3.line, x4.line, x5.line &&& ~~~ m1.acked] := by
    obtain ⟨b', hb', hv'⟩ := array_update (a := pad zs) (v := x5.line &&& ~~~ m1.acked)
      (m := 5#usize) (by simp)
    have hls2 : Array.update (pad zs) 5#usize (x5.line &&& ~~~ m1.acked) = ok ls := hls
    rw [hb'] at hls2
    obtain rfl := Result.ok_injective hls2
    apply Aeneas.Std.Array.ext
    rw [hv', pad_val, pad_val]
    simp [zs]
  subst hls'
  have hl5 := line_pad (mem := withLines (given (memOf c [f, x1, x2, x3, x4, x5]) m1)
    (pad [f.line, x1.line, x2.line, x3.line, x4.line, x5.line &&& ~~~ m1.acked])) (k := 5#usize)
    (v := x5.line &&& ~~~ m1.acked) rfl (by simp) (by simp)
  have hb5 : sm83.claim.byte_at (withLines (given (memOf c [f, x1, x2, x3, x4, x5]) m1)
      (pad [f.line, x1.line, x2.line, x3.line, x4.line, x5.line &&& ~~~ m1.acked])).bytes 5#usize = ok x5.byte :=
    byte (by simp) (by simp [ys])
  obtain ⟨a5, ha5, hn5, hk5⟩ := core_last (mem := withLines (given (memOf c [f, x1, x2, x3, x4, x5]) m1)
    (pad [f.line, x1.line, x2.line, x3.line, x4.line, x5.line &&& ~~~ m1.acked])) (m := 5#usize) (k := 6#usize)
    (i := { x5 with line := x5.line &&& ~~~ m1.acked }) (by simp) hb5
    (mid_pad (l := ms) rfl (by simp) (by simp [ms])) hl5 h5
  have hln' : sm83.claim.Recorder.line (withLines (given (memOf c [f, x1, x2, x3, x4, x5]) m1)
    (pad [f.line, x1.line, x2.line, x3.line, x4.line, x5.line &&& ~~~ m1.acked])) 5#usize = ok ln := hln
  rw [hl5] at hln'
  obtain rfl := Result.ok_injective hln'
  cases begun with
  | Halted => cases Result.ok_injective hv
  | Dispatch => cases Result.ok_injective hv
  | Fetched op' =>
    obtain ⟨b5, h5', hv⟩ := bind_eq_ok hv
    obtain ⟨b6, h6', hv⟩ := bind_eq_ok hv
    have := Result.ok_injective hv
    simp only [Bool.and_eq_true] at this
    obtain ⟨rfl, rfl⟩ := this
    exact ⟨a1, a2, a3, a4, a5, N1, N2, N3, N4, N5, op', ha1, hn1, hk1, ha2, hn2, hk2, ha3, hn3,
      hk3, ha4, hn4, hk4, ha5, hn5, hk5, rfl, h5', h6'⟩

/-! ### The step -/

/-- Ceres's run on what its M-cycles gave has M-cycles to come. -/
def Going (c : CerCpu) : Prop :=
  ∃ begun cpu' m1, sm83.claim.ceres_runs c.regs c.op (memOf c c.ins) = ok (begun, cpu', m1) ∧
    c.ins.length < m1.count.val

/-- A memory with the next M-cycle's byte and lines in their place. -/
theorem memOf_snoc (c : CerCpu) (i : CpuIn) (h : c.ins.length < 7) :
    (memOf c (c.ins ++ [i])).bytes.val = (memOf c c.ins).bytes.val.set c.ins.length i.byte ∧
      (memOf c (c.ins ++ [i])).lines.val = (memOf c c.ins).lines.val.set c.ins.length i.line ∧
      (memOf c (c.ins ++ [i])).mids.val = (memOf c c.ins).mids.val.set c.ins.length i.mid := by
  refine ⟨?_, ?_, ?_⟩
  · have := pad_set (l := c.ins.map CpuIn.byte) (v := i.byte) (by simpa using h)
    simpa [memOf] using this
  · have := pad_set (l := c.ins.map CpuIn.line) (v := i.line) (by simpa using h)
    simpa [memOf] using this
  · have := pad_set (l := c.ins.map CpuIn.mid) (v := i.mid) (by simpa using h)
    simpa [memOf] using this

/-- A CPU that runs is its twin. -/
theorem twin_eq {cpu : Cpu} (h : sm83.claim.running cpu = ok true) :
    sm83.claim.twin cpu = ok cpu := by
  unfold sm83.claim.running at h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  have h' := Result.ok_injective h
  simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at h'
  obtain ⟨⟨⟨⟨-, h1⟩, h2⟩, h3⟩, h4⟩ := h'
  cases cpu
  simp only at h1 h2 h3 h4
  unfold sm83.claim.twin
  simp_all

/-- The instruction does not end for a byte not read yet. -/
theorem going_snoc (kA : KaniAhead) {c : CerCpu} {i : CpuIn} (h7 : c.ins.length < 7)
    (hT : Takes c.op) (hrn : sm83.claim.running c.regs = ok true) (hg : Going c)
    {begun cpu' m1} (hr : sm83.claim.ceres_runs c.regs c.op (memOf c (c.ins ++ [i])) =
      ok (begun, cpu', m1)) : c.ins.length < m1.count.val := by
  obtain ⟨bg, cp, m2, hr2, hlt⟩ := hg
  have kk := kA c.regs c.op _ _ _ c.before c.ie 0#u8 i.byte i.line i.mid (idx c.ins.length) _
    (memOf_new c c.ins)
  have hi := idx_val h7
  unfold sm83.claim.reads_ahead_free at kk
  obtain ⟨b, h, kk⟩ := bind_eq_ok kk
  rw [hrn] at h; obtain rfl := Result.ok_injective h
  obtain ⟨b1, h, kk⟩ := bind_eq_ok kk
  rw [takes_legal hT] at h; obtain rfl := Result.ok_injective h
  have hge : ¬ (idx c.ins.length ≥ sm83.claim.MCYCLES) := by rw [mcycles_eq]; scalar_tac
  simp only [Bool.and_self, not_true_eq_false, decide_false, hge, Bool.or_self, Bool.false_eq_true,
    ite_false] at kk
  obtain ⟨a, ha, kk⟩ := bind_eq_ok kk
  obtain ⟨a1, ha1, kk⟩ := bind_eq_ok kk
  obtain ⟨a2, ha2, kk⟩ := bind_eq_ok kk
  obtain ⟨b2, hb2, kk⟩ := bind_eq_ok kk
  rw [twin_eq hrn] at hb2; obtain rfl := Result.ok_injective hb2
  obtain ⟨⟨_, _, x⟩, hx, kk⟩ := bind_eq_ok kk
  rw [hr2] at hx
  obtain ⟨-, e⟩ := Prod.mk.inj (Result.ok_injective hx)
  obtain ⟨-, rfl⟩ := Prod.mk.inj e
  have hmem : ({ memOf c c.ins with bytes := a, lines := a1, mids := a2 } : Rec) =
      memOf c (c.ins ++ [i]) := by
    obtain ⟨s1, s2, s3⟩ := memOf_snoc c i h7
    obtain ⟨b', hb', hv⟩ := array_update (a := (memOf c c.ins).bytes) (v := i.byte)
      (m := idx c.ins.length) (by omega)
    rw [hb'] at ha; obtain rfl := Result.ok_injective ha
    obtain ⟨l', hl', hv'⟩ := array_update (a := (memOf c c.ins).lines) (v := i.line)
      (m := idx c.ins.length) (by omega)
    rw [hl'] at ha1; obtain rfl := Result.ok_injective ha1
    obtain ⟨d', hd', hv''⟩ := array_update (a := (memOf c c.ins).mids) (v := i.mid)
      (m := idx c.ins.length) (by omega)
    rw [hd'] at ha2; obtain rfl := Result.ok_injective ha2
    have e1 : b' = (memOf c (c.ins ++ [i])).bytes := by
      apply Aeneas.Std.Array.ext
      exact hv.trans (by rw [s1, hi])
    have e2 : l' = (memOf c (c.ins ++ [i])).lines := by
      apply Aeneas.Std.Array.ext
      exact hv'.trans (by rw [s2, hi])
    have e3 : d' = (memOf c (c.ins ++ [i])).mids := by
      apply Aeneas.Std.Array.ext
      exact hv''.trans (by rw [s3, hi])
    rw [e1, e2, e3]
    rfl
  obtain ⟨⟨_, _, y⟩, hy, kk⟩ := bind_eq_ok kk
  rw [hmem, hr] at hy
  obtain ⟨-, e⟩ := Prod.mk.inj (Result.ok_injective hy)
  obtain ⟨-, rfl⟩ := Prod.mk.inj e
  obtain ⟨_, -, kk⟩ := bind_eq_ok kk
  obtain ⟨_, -, kk⟩ := bind_eq_ok kk
  obtain ⟨_, -, kk⟩ := bind_eq_ok kk
  have h' := Result.ok_injective kk
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h'
  have hiff := h'.1
  have h1 : idx c.ins.length < m2.count := by scalar_tac
  have h2 : idx c.ins.length < m1.count := by simpa [h1] using hiff
  scalar_tac

theorem begins_running {net : Net} {cpu : Cpu} {op ie line : U8} (h : Begins net cpu op ie line) :
    sm83.claim.running cpu = ok true := by
  have hr := h.2
  unfold sm83.claim.ready at hr
  obtain ⟨b, hb, hr⟩ := bind_eq_ok hr
  cases b
  · exfalso
    repeat (obtain ⟨_, -, hr⟩ := bind_eq_ok hr)
    simp at hr
  · exact hb

/-- Where ceres's step goes from what its `begin` chose, after the M-cycle `i`:
the next instruction, an interrupt's entry (from the fetch it takes), or
halted. -/
def nextOf (begun : sm83.Begin) (cpu' : Cpu) (ie : U8) (i : CpuIn) : CerCpu :=
  match begun with
  | .Fetched op' => ⟨.instr, cpu', op', ie, i.line &&& 31#u8, []⟩
  | .Dispatch => ⟨.entry, cpu', 0#u8, ie, i.line &&& 31#u8, [i]⟩
  | .Halted => ⟨.halted, cpu', 0#u8, ie, i.line &&& 31#u8, []⟩

/-- Ceres's M-cycle, by its stage: an instruction's, on what its M-cycles gave
and this one; an entry's; a halted step; the wake-up's. The access it makes in
it, and where it is after. -/
def cerCpu (c : CerCpu) (i : CpuIn) : Result (Option Acc × CerCpu) :=
  match c.stage with
  | .instr => do
    let is := c.ins ++ [i]
    let (begun, cpu', m1) ← sm83.claim.ceres_runs c.regs c.op (memOf c is)
    let a ← sm83.claim.access_at m1.trace (idx c.ins.length)
    let il ← sm83.relation.illegal_op c.op
    if m1.count.val = is.length then ok (some a, nextOf begun cpu' m1.ie i)
    else if il then ok (some a, ⟨.locked, cpu', 0#u8, m1.ie, i.line &&& 31#u8, []⟩)
    else ok (some a, { c with ins := is })
  | .entry => do
    let is := c.ins ++ [i]
    let (begun, cpu', m1) ← sm83.claim.ceres_enters c.regs (memOf c is)
    let a ← sm83.claim.access_at m1.trace (idx c.ins.length)
    if is.length = 6 then ok (some a, nextOf begun cpu' m1.ie i)
    else ok (some a, { c with ins := is })
  | .halted => do
    let ((req, _), cpu', m1) ← sm83.claim.ceres_halted c.regs (memOf c [i])
    let a ← sm83.claim.access_at m1.trace 0#usize
    ok (some a, ⟨if req then .waking else .halted, cpu', 0#u8, m1.ie, i.line &&& 31#u8, []⟩)
  | .waking => do
    let (begun, cpu', m1) ← sm83.claim.ceres_wakes c.regs (memOf c [i])
    let a ← sm83.claim.access_at m1.trace 0#usize
    ok (some a, nextOf begun cpu' m1.ie i)
  | .locked => do
    let (_, cpu', m1) ← sm83.claim.ceres_halted c.regs (memOf c [i])
    let a ← sm83.claim.access_at m1.trace 0#usize
    ok (some a, ⟨.locked, cpu', 0#u8, m1.ie, i.line &&& 31#u8, []⟩)

/-- What ceres acknowledges in the M-cycle: in an interrupt's entry, what its
run acknowledges there; nothing in the other stages, whose claims check that
they acknowledge nothing (`acked`). -/
def ackOf (c : CerCpu) (i : CpuIn) : Result U8 :=
  match c.stage with
  | .entry => do
    let (_, _, m1) ← sm83.claim.ceres_enters c.regs (memOf c (c.ins ++ [i]))
    sm83.claim.byte_at m1.acks (idx c.ins.length)
  | _ => ok 0#u8

/-- The core's M-cycle, with what it acknowledged in it beside its access. -/
def netCpuA (n : Net) (i : CpuIn) : Result ((Option Acc × U8) × Net) := do
  let (a, n') ← netCpu n i
  ok ((a, n'.acks), n')

/-- Ceres's. -/
def cerCpuA (c : CerCpu) (i : CpuIn) : Result ((Option Acc × U8) × CerCpu) := do
  let (a, c') ← cerCpu c i
  let k ← ackOf c i
  ok ((a, k), c')

theorem ackOf_entry {c : CerCpu} {i : CpuIn} {begun cpu' m1} {v : U8} (hst : c.stage = .entry)
    (hrun : sm83.claim.ceres_enters c.regs (memOf c (c.ins ++ [i])) = ok (begun, cpu', m1))
    (hv : sm83.claim.byte_at m1.acks (idx c.ins.length) = ok v) : ackOf c i = ok v := by
  simp [ackOf, hst, hrun, hv]

theorem ackOf_other {c : CerCpu} {i : CpuIn} (hst : c.stage ≠ .entry) : ackOf c i = ok 0#u8 := by
  unfold ackOf
  cases h : c.stage <;> simp_all

/-- The relation between two M-cycles, by ceres's stage. In an instruction, the
core is as many M-cycles from where it began, on what they gave, and ceres has
M-cycles of it to come; in an entry, as many from where it began, after the
fetch it takes; halted or about to wake, where that begins. -/
def RCpu (n : Net) (c : CerCpu) : Prop :=
  c.before &&& 31#u8 = c.before ∧
  match c.stage with
  | .instr => (∃ net, Begins net c.regs c.op c.ie c.before ∧ netPath net c.ins = ok n) ∧
      c.ins.length < 7 ∧ (c.ins = [] ∨ (Takes c.op ∧ Going c))
  | .entry => ∃ f rest net, c.ins = f :: rest ∧ rest.length ≤ 4 ∧
      sm83.claim.enters net c.regs c.ie (f.line &&& 31#u8) = ok true ∧ netPath net rest = ok n
  | .halted => sm83.claim.halts n c.regs c.ie c.before = ok true
  | .waking => sm83.claim.wakes n c.regs c.ie c.before = ok true
  | .locked => sm83.claim.locks n c.regs c.ie c.before = ok true

/-- What the step leaves out: STOP, the one opcode the claims do not take (the
illegal ones lock the CPU); an interrupt acknowledged whose request is up again as the
entry's last M-cycle ends; and a halted M-cycle whose requests from E to H are
not all there as it ends, which nothing makes while the CPU is halted. -/
def KCpu (_ : Net) (c : CerCpu) (i _ : CpuIn) : Prop :=
  match c.stage with
  | .instr => ¬ Takes c.op ∧ sm83.relation.illegal_op c.op ≠ ok true
  | .entry => ∃ r, sm83.claim.ceres_enters c.regs (memOf c (c.ins ++ [i])) = ok r ∧
      c.ins.length = 5 ∧ i.line &&& ~~~ r.2.2.acked ≠ i.line
  | .halted => sm83.claim.stays (memOf c [i]) ≠ ok true
  | .waking => False
  | .locked => False

theorem mask_of (x : U8) : (x &&& 31#u8) &&& 31#u8 = x &&& 31#u8 := u8_eq_of_bv (lines_mask x.bv)

/-- Where the claims leave the two is where ceres's machine goes. -/
theorem left_rel {E : Net} {cpu' : Cpu} {begun ie} {i : CpuIn}
    (h : sm83.claim.left E cpu' begun ie (i.line &&& 31#u8) = ok true) :
    RCpu E (nextOf begun cpu' ie i) := by
  unfold sm83.claim.left at h
  cases begun with
  | Halted => exact ⟨mask_of _, h⟩
  | Dispatch => exact ⟨mask_of _, i, [], E, rfl, by simp, h, rfl⟩
  | Fetched op' =>
    obtain ⟨b5, h5, h⟩ := bind_eq_ok h
    obtain ⟨b6, h6, h⟩ := bind_eq_ok h
    have := Result.ok_injective h
    simp only [Bool.and_eq_true] at this
    obtain ⟨rfl, rfl⟩ := this
    exact ⟨mask_of _, ⟨E, ⟨h5, h6⟩, rfl⟩, by simp [nextOf], Or.inl rfl⟩

/-- The two CPUs step together in an instruction. -/
theorem instr_steps (k : KaniInstruction) (kA : KaniAhead) (kL : KaniLockBegins) {n : Net} {c : CerCpu}
    (hst : c.stage = .instr) (hr : RCpu n c) (i : CpuIn) :
    KCpu n c i i ∨ ∃ a n' c', netCpu n i = ok (a, n') ∧ cerCpu c i = ok (a, c') ∧
      ackOf c i = ok n'.acks ∧ RCpu n' c' := by
  obtain ⟨hbl, hr⟩ := hr
  simp only [hst] at hr
  obtain ⟨⟨net, hb, hp⟩, h7, hgo⟩ := hr
  by_cases hI : sm83.relation.illegal_op c.op = ok true
  · -- An illegal opcode locks both.
    have h0 : c.ins = [] := by
      rcases hgo with h | ⟨hT, -⟩
      · exact h
      · exact absurd hT (illegal_not_takes hI)
    obtain ⟨begun, cpu', m1, a, E, hrun, ha, hn, hz, hcnt, hlk⟩ := lock_begin_step kL hb hI hbl i
    have hn0 : net = n := by
      rw [h0] at hp
      simp [netPath] at hp
      exact hp
    subst hn0
    right
    refine ⟨some a, E, ⟨.locked, cpu', 0#u8, m1.ie, i.line &&& 31#u8, []⟩, hn, ?_, ?_, mask_of _, ?_⟩
    · have hi0 : idx 0 = 0#usize := rfl
      simp [cerCpu, hst, h0, hrun, ha, hi0, hcnt, hI]
    · rw [hz, ackOf_other (by rw [hst]; simp)]
    · exact hlk
  by_cases hT : Takes c.op
  swap
  · exact Or.inl (by simp only [KCpu, hst]; exact ⟨hT, hI⟩)
  obtain ⟨m0, hm0⟩ := hT
  have hnil : sm83.relation.illegal_op c.op = ok false := takes_not_illegal ⟨m0, hm0⟩
  -- Ceres runs, for M-cycles the claim is asked of.
  obtain ⟨begun, cpu', m1, hrun, ⟨fr, hfr⟩, -⟩ := claim_parts k hm0 hb hbl (c.ins ++ [i])
  obtain ⟨hct, h1, h6⟩ := may_take_parts hfr
  obtain ⟨begun2, cpu2, m2, hrun2, -, hfull⟩ := claim_parts k hct hb hbl (c.ins ++ [i])
  rw [hrun] at hrun2
  obtain ⟨rfl, e2⟩ := Prod.mk.inj (Result.ok_injective hrun2)
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj e2
  obtain ⟨E, i1, ln, hfol, hi1, hln, hend⟩ := hfull rfl
  right
  have hlt : c.ins.length < m1.count.val := by
    rcases hgo with h0 | ⟨hT, hg⟩
    · rw [h0]; simp; omega
    · exact going_snoc kA h7 hT (begins_running hb) hg hrun
  -- The core's M-cycles are its path on what the memory gives.
  unfold sm83.claim.core_follows sm83.claim.core_follows_from at hfol
  have hby : (quiet (memOf c (c.ins ++ [i])) m1).bytes = pad ((c.ins ++ [i]).map CpuIn.byte) := rfl
  have hl : (quiet (memOf c (c.ins ++ [i])) m1).lines = pad ((c.ins ++ [i]).map CpuIn.line) := rfl
  have hm : (quiet (memOf c (c.ins ++ [i])) m1).mids = pad ((c.ins ++ [i]).map CpuIn.mid) := rfl
  obtain ⟨n', km, hpath, hkm, hloop⟩ := core_path rfl (by simp; omega) hby hl hm hfol c.ins.length
    (by simp) (by omega)
  rw [List.take_left] at hpath
  rw [hp] at hpath
  obtain rfl := Result.ok_injective hpath
  have hkidx : km = idx c.ins.length := UScalar.eq_of_val_eq (by rw [hkm, idx_val h7])
  have hack : ackOf c i = ok 0#u8 := ackOf_other (by rw [hst]; simp)
  obtain ⟨a, n2, k2, ha, hn, hz0, hk2, hloop2⟩ := core_one (i := i) rfl (by omega) (by omega)
    (by rw [hby]; exact byte_at_pad (by omega) (by rw [hkm]; simp))
    (mid_pad hm (by omega) (by rw [hkm]; simp)) (line_pad hl (by omega) (by rw [hkm]; simp)) hloop
  have ha' : sm83.claim.access_at m1.trace (idx c.ins.length) = ok a := by rw [← hkidx]; exact ha
  have hpath2 : netPath net (c.ins ++ [i]) = ok n2 := by rw [netPath_snoc hp, hn]; simp
  by_cases hlast : m1.count.val = c.ins.length + 1
  · -- The instruction's last M-cycle.
    rw [core_done (by omega)] at hloop2
    obtain rfl := (Prod.mk.inj (Result.ok_injective hloop2)).2
    have hln' : ln = i.line &&& 31#u8 := by
      have hi1v : i1.val = c.ins.length := by
        obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
          (UScalar.sub_spec (x := m1.count) (y := 1#usize) (by scalar_tac))
        rw [hi1] at hz
        obtain rfl := Result.ok_injective hz
        have := hzv.1
        simp at this
        omega
      rw [line_pad (v := i.line) hl (by omega) (by rw [hi1v]; simp)] at hln
      exact (Result.ok_injective hln).symm
    subst hln'
    exact ⟨some a, n2, nextOf begun cpu' m1.ie i, hn, by simp [cerCpu, hst, hrun, ha', hlast, hnil],
      by rw [hz0, hack], left_rel hend⟩
  · -- More to come.
    refine ⟨some a, n2, { c with ins := c.ins ++ [i] }, hn,
      by simp [cerCpu, hst, hrun, ha', hlast, hnil], by rw [hz0, hack], hbl, ?_⟩
    simp only [hst]
    exact ⟨⟨net, hb, hpath2⟩, by simp; omega,
      Or.inr ⟨⟨m0, hm0⟩, begun, cpu', m1, hrun, by simp; omega⟩⟩

/-- The two CPUs step together in an interrupt's entry. -/
theorem entry_steps (k : KaniEntry) {n : Net} {c : CerCpu}
    (hst : c.stage = .entry) (hr : RCpu n c) (i : CpuIn) :
    KCpu n c i i ∨ ∃ a n' c', netCpu n i = ok (a, n') ∧ cerCpu c i = ok (a, c') ∧
      ackOf c i = ok n'.acks ∧ RCpu n' c' := by
  obtain ⟨hbl, hr⟩ := hr
  simp only [hst] at hr
  obtain ⟨f, rest, net, hins, hlen, hent, hp⟩ := hr
  let z : CpuIn := ⟨0#u8, 0#u8, 0#u8⟩
  -- What its M-cycles gave, zeros after, is the memory of the whole entry.
  have hz : ∀ m, memOf c ((c.ins ++ [i]) ++ List.replicate m z) = memOf c (c.ins ++ [i]) :=
    fun m => memOf_zeros c _ m
  have kK : ∀ {r}, sm83.claim.ceres_enters c.regs (memOf c (c.ins ++ [i])) = ok r →
      c.ins.length = 5 ∧ i.line &&& ~~~ r.2.2.acked ≠ i.line → KCpu n c i i := fun h1 h2 => by
    simp only [KCpu, hst]
    exact ⟨_, h1, h2⟩
  have more : ∀ {begun cpu' m1 a n2},
      sm83.claim.ceres_enters c.regs (memOf c (c.ins ++ [i])) = ok (begun, cpu', m1) →
      sm83.claim.access_at m1.trace (idx c.ins.length) = ok a → rest.length ≤ 3 →
      netCpu n i = ok (some a, n2) → sm83.claim.byte_at m1.acks (idx c.ins.length) = ok n2.acks →
      ∃ a n' c', netCpu n i = ok (a, n') ∧ cerCpu c i = ok (a, c') ∧ ackOf c i = ok n'.acks ∧
        RCpu n' c' := by
    intro begun cpu' m1 a n2 hrun ha h3 hn hk
    have h6 : ¬ ((c.ins ++ [i]).length = 6) := by rw [hins]; simp; omega
    refine ⟨some a, n2, { c with ins := c.ins ++ [i] }, hn, ?_,
      ackOf_entry hst hrun hk, hbl, ?_⟩
    · simp only [cerCpu, hst]
      simp [hrun, ha]
      exact fun h => absurd h (by simpa using h6)
    · simp only [hst]
      refine ⟨f, rest ++ [i], net, by rw [hins]; rfl, by simp; omega, hent, ?_⟩
      rw [netPath_snoc hp, hn]
      simp
  match rest, hlen with
  | [], _ =>
    have e : [f, i, z, z, z, z] = (c.ins ++ [i]) ++ List.replicate 4 z := by rw [hins]; rfl
    obtain ⟨begun, cpu', m1, hrun, h⟩ := entry_full k (x1 := i) (x2 := z) (x3 := z) (x4 := z)
      (x5 := z) hent
    rw [e, hz] at hrun
    obtain ⟨a1, _, _, _, _, N1, _, _, _, _, _, ha, hn, hk, -⟩ := h
    · obtain rfl := Result.ok_injective hp
      exact Or.inr (more hrun (by rw [hins]; exact ha) (by simp) hn (by rw [hins]; exact hk))
  | [r1], _ =>
    have e : [f, r1, i, z, z, z] = (c.ins ++ [i]) ++ List.replicate 3 z := by rw [hins]; rfl
    obtain ⟨begun, cpu', m1, hrun, h⟩ := entry_full k (x1 := r1) (x2 := i) (x3 := z) (x4 := z)
      (x5 := z) hent
    rw [e, hz] at hrun
    obtain ⟨_, a2, _, _, _, N1, N2, _, _, _, _, -, hn1, -, ha, hn, hk, -⟩ := h
    · have hp' : n = N1 := by simpa [netPath, hn1, eq_comm] using hp
      subst hp'
      exact Or.inr (more hrun (by rw [hins]; exact ha) (by simp) hn (by rw [hins]; exact hk))
  | [r1, r2], _ =>
    have e : [f, r1, r2, i, z, z] = (c.ins ++ [i]) ++ List.replicate 2 z := by rw [hins]; rfl
    obtain ⟨begun, cpu', m1, hrun, h⟩ := entry_full k (x1 := r1) (x2 := r2) (x3 := i) (x4 := z)
      (x5 := z) hent
    rw [e, hz] at hrun
    obtain ⟨_, _, a3, _, _, N1, N2, N3, _, _, _, -, hn1, -, -, hn2, -, ha, hn, hk, -⟩ := h
    · have hp' : n = N2 := by simpa [netPath, hn1, hn2, eq_comm] using hp
      subst hp'
      exact Or.inr (more hrun (by rw [hins]; exact ha) (by simp) hn (by rw [hins]; exact hk))
  | [r1, r2, r3], _ =>
    have e : [f, r1, r2, r3, i, z] = (c.ins ++ [i]) ++ List.replicate 1 z := by rw [hins]; rfl
    obtain ⟨begun, cpu', m1, hrun, h⟩ := entry_full k (x1 := r1) (x2 := r2) (x3 := r3) (x4 := i)
      (x5 := z) hent
    rw [e, hz] at hrun
    obtain ⟨_, _, _, a4, _, N1, N2, N3, N4, _, _, -, hn1, -, -, hn2, -, -, hn3, -, ha, hn, hk,
      -⟩ := h
    · have hp' : n = N3 := by simpa [netPath, hn1, hn2, hn3, eq_comm] using hp
      subst hp'
      exact Or.inr (more hrun (by rw [hins]; exact ha) (by simp) hn (by rw [hins]; exact hk))
  | [r1, r2, r3, r4], _ =>
    have e : [f, r1, r2, r3, r4, i] = c.ins ++ [i] := by rw [hins]; rfl
    obtain ⟨begun, cpu', m1, hrun, h⟩ := entry_full k (x1 := r1) (x2 := r2) (x3 := r3) (x4 := r4)
      (x5 := i) hent
    rw [e] at hrun
    obtain ⟨_, _, _, _, a5, N1, N2, N3, N4, N5, op', -, hn1, -, -, hn2, -, -, hn3, -, -, hn4, -, ha,
      hn, hk, rfl, hb⟩ := h
    · have hp' : n = N4 := by simpa [netPath, hn1, hn2, hn3, hn4, eq_comm] using hp
      subst hp'
      by_cases hack : i.line &&& ~~~ m1.acked = i.line
      · have hi : ({ i with line := i.line &&& ~~~ m1.acked } : CpuIn) = i := by rw [hack]
        rw [hi] at hn
        rw [hack] at hb
        refine Or.inr ⟨some a5, N5, nextOf (.Fetched op') cpu' m1.ie i, hn, ?_,
          ackOf_entry hst hrun (by rw [hins]; exact hk), mask_of _,
          ⟨N5, hb, rfl⟩, by simp [nextOf], Or.inl rfl⟩
        have ha' : sm83.claim.access_at m1.trace (idx c.ins.length) = ok a5 := by rw [hins]; exact ha
        have h6 : (c.ins ++ [i]).length = 6 := by rw [hins]; rfl
        simp only [cerCpu, hst]
        simp [hrun, ha']
        exact fun h => absurd (by simpa using h6) h
      · exact Or.inl (kK hrun ⟨by rw [hins]; rfl, hack⟩)

/-- The two CPUs step together, an M-cycle each, with the same access and the
same acknowledge: through instructions, interrupts' entries, HALT and the wake
from it. -/
-- @assumes sm83-instruction-agrees
-- @assumes sm83-reads-ahead-free
-- @assumes sm83-stages-agree
theorem cpu_steps (k : KaniInstruction) (kA : KaniAhead) (kE : KaniEntry) (kH : KaniHalted)
    (kW : KaniWake) (kL : KaniLockBegins) (kLk : KaniLocked) :
    Steps netCpuA cerCpuA (fun i j => i = j) (fun o p => o = p) KCpu RCpu := by
  rintro n c hr i _ rfl
  have done : (KCpu n c i i ∨ ∃ a n' c', netCpu n i = ok (a, n') ∧ cerCpu c i = ok (a, c') ∧
      ackOf c i = ok n'.acks ∧ RCpu n' c') → _ := fun h => h.imp id fun ⟨a, n', c', hn, hc, hk, hr⟩ =>
    (⟨(a, n'.acks), n', (a, n'.acks), c', by simp [netCpuA, hn], by simp [cerCpuA, hc, hk],
      rfl, hr⟩ : ∃ o n' p c', netCpuA n i = ok (o, n') ∧
      cerCpuA c i = ok (p, c') ∧ o = p ∧ RCpu n' c')
  have hack : c.stage ≠ .entry → ackOf c i = ok 0#u8 := ackOf_other
  cases hst : c.stage
  case instr => exact done (instr_steps k kA kL hst hr i)
  case entry => exact done (entry_steps kE hst hr i)
  case halted =>
    obtain ⟨hbl, hr⟩ := hr
    simp only [hst] at hr
    by_cases hs : sm83.claim.stays (memOf c [i]) = ok true
    swap
    · exact done (Or.inl (by simp only [KCpu, hst]; exact hs))
    obtain ⟨req, cpu', m1, a, E, hrun, ha, hn, hz, hnext⟩ := halted_step kH hr hbl hs
    refine done (Or.inr ⟨some a, E, _, hn, by simp [cerCpu, hst, hrun, ha]; rfl,
      by rw [hz, hack (by rw [hst]; simp)], mask_of _, ?_⟩)
    cases req
    · simpa using hnext
    · simpa using hnext
  case waking =>
    obtain ⟨hbl, hr⟩ := hr
    simp only [hst] at hr
    obtain ⟨begun, cpu', m1, a, E, hrun, ha, hn, hz, hl⟩ := wake_step kW hr hbl i
    exact done (Or.inr ⟨some a, E, _, hn, by simp [cerCpu, hst, hrun, ha],
      by rw [hz, hack (by rw [hst]; simp)], left_rel hl⟩)
  case locked =>
    obtain ⟨hbl, hr⟩ := hr
    simp only [hst] at hr
    obtain ⟨req, cpu', m1, a, E, hrun, -, ha, hn, hz, hl⟩ := locked_step kLk hr hbl i
    exact done (Or.inr ⟨some a, E, ⟨.locked, cpu', 0#u8, m1.ie, i.line &&& 31#u8, []⟩, hn,
      by simp [cerCpu, hst, hrun, ha], by rw [hz, hack (by rw [hst]; simp)], mask_of _, hl⟩)

/-- The CPU takes what the bus gives: where related outputs of the bus give it
the same input (`hIn`: the byte the bus answers with, which the read
multiplexer picks, and IF's lines), the two step together but for `KCpu`. -/
-- @assumes cpu-reads-the-bus
theorem cpu_takes (k : KaniInstruction) (kA : KaniAhead) (kE : KaniEntry) (kH : KaniHalted)
    (kW : KaniWake) (kL : KaniLockBegins) (kLk : KaniLocked) {O P : Type} {RO : O → P → Prop} (inN : O → CpuIn) (inC : P → CpuIn)
    (hIn : ∀ o p, RO o p → inN o = inC p) (n : Net) (c : CerCpu) (o : O) (p : P)
    (hr : RCpu n c) (ho : RO o p) :
    KCpu n c (inN o) (inC p) ∨ ∃ a n' c', netCpuA n (inN o) = ok (a, n') ∧
      cerCpuA c (inC p) = ok (a, c') ∧ RCpu n' c' := by
  rw [hIn o p ho]
  rcases cpu_steps k kA kE kH kW kL kLk n c hr (inC p) (inC p) rfl with kk | ⟨a, n', b, c', hn, hc, rfl, hr'⟩
  · exact Or.inl kk
  · exact Or.inr ⟨a, n', c', hn, hc, hr'⟩

/-! The claim takes instructions of each length: the step is not vacuous. -/

/-- ADD A,B, in one M-cycle. -/
theorem takes_add_a_b : Takes 128#u8 := by
  have hl : sm83.claim.legal 128#u8 = ok true := by
    unfold sm83.claim.legal
    split <;> first
      | (rename_i e; exact absurd e (by decide))
      | simp
  exact ⟨1#usize, by
    simp [sm83.claim.could_take, sm83.claim.may_take, sm83.claim.counts, lift, hl]⟩

/-- CALL a16, in six. -/
theorem takes_call : Takes 205#u8 := by
  have hl : sm83.claim.legal 205#u8 = ok true := by
    unfold sm83.claim.legal
    split <;> first
      | (rename_i e; exact absurd e (by decide))
      | simp
  exact ⟨6#usize, by
    simp [sm83.claim.could_take, sm83.claim.may_take, sm83.claim.counts, lift, hl]⟩

end ceres_core.cpu
