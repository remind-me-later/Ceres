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
-/

namespace ceres_core.cpu
open ceres_core.bisim

abbrev Net := sm83.relation.Net
abbrev Cpu := sm83.Sm83
abbrev Acc := sm83.relation.Access
abbrev Rec := sm83.claim.Recorder

/-- What an M-cycle gives a CPU: the byte the memory answers, IF's lines from
its E on. -/
abbrev CpuIn := U8 × U8

/-! ### The claims -/

/-- What Kani's harnesses prove, a class of instructions and an M-cycle count
each: on a memory as it starts (`Recorder.new`), whatever it gives. -/
def KaniInstruction : Prop :=
  ∀ (net : Net) (cpu : Cpu) op bytes lines before ie peeked mcycles mem,
    sm83.claim.Recorder.new bytes lines before ie peeked = ok mem →
    sm83.claim.instruction_agrees net cpu op mem mcycles = ok true

/-- What `ceres_sm83_reads_ahead_free` proves. -/
def KaniAhead : Prop :=
  ∀ (cpu : Cpu) op bytes lines before ie peeked byte line m mem,
    sm83.claim.Recorder.new bytes lines before ie peeked = ok mem →
    sm83.claim.reads_ahead_free cpu op mem byte line m = ok true

/-- Where an instruction begins: ceres is about to execute `op`, which the
core fetched, the core ready for its M-cycle, `line` on IF's lines since the E
before and IE `ie`. -/
def Begins (net : Net) (cpu : Cpu) (op : U8) (ie line : U8) : Prop :=
  sm83.relation.boundary net.core cpu op = ok true ∧
    sm83.claim.ready net cpu ie line = ok true

/-- The claim takes `op`: HALT, STOP and the opcodes that are none apart. -/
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
where its own register does), `line` on IF's lines from E on. -/
def coreStep (net : Net) (byte line : U8) : Result (Option Acc × Net) := do
  let (a, n) ← sm83.relation.Net.mcycle
    sm83.claim.core_follows_from.closure.Insts.CoreOpsFunctionFnMutTupleU16U8
    { net with int := line } byte
  ok (a, n)

/-- The same on an M-cycle's input, the lines it acknowledged dropped. -/
def netCpu (n : Net) (i : CpuIn) : Result (Option Acc × Net) := do
  let (a, m) ← coreStep n i.1 (i.2 &&& 31#u8)
  ok (a, { m with int_before := m.int_before &&& ~~~ m.acks })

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
    ∃ byte ln acc mine b i3 k, sm83.claim.byte_at mem.bytes m = ok byte ∧
      sm83.claim.Recorder.line mem m = ok ln ∧
      sm83.relation.Net.mcycle
        sm83.claim.core_follows_from.closure.Insts.CoreOpsFunctionFnMutTupleU16U8
        { net with int := ln &&& ~~~ acked } byte = ok (acc, mine) ∧
      (match acc with
        | none => ok false
        | some a => do
          let t ← sm83.claim.access_at mem.trace m
          sm83.claim.same_access a t) = ok b ∧
      sm83.claim.byte_at mem.acks m = ok i3 ∧ k.val = m.val + 1 ∧
      r = .cont ({ mine with int_before := mine.int_before &&& ~~~ mine.acks },
        acked ||| mine.acks, (same && b) && decide (mine.acks = i3), k) := by
  unfold sm83.claim.core_follows_from_loop.body at hr
  have h : m < last := by scalar_tac
  simp only [h, ite_true] at hr
  obtain ⟨byte, hby, hr⟩ := bind_eq_ok hr
  obtain ⟨ln, hln, hr⟩ := bind_eq_ok hr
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
  obtain ⟨k, hk, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective ha1
  obtain rfl := Result.ok_injective hi4
  obtain rfl := Result.ok_injective hi5
  exact ⟨byte, ln, acc, mine, b, i3, k, hby, hln, hm, hbb, hi3, usize_add_one hk,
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
    obtain ⟨_, _, _, mine, b, i3, k, -, -, -, -, -, hk, rfl⟩ := core_body (by omega) hx
    simp only [Bool.false_and] at h
    exact ih _ k _ r (by omega) h

/-- An M-cycle of the loop that agrees to the end, where nothing is
acknowledged: the core's own, the access ceres's. -/
theorem core_one {net E : Net} {mem : Rec} {last m : Usize} {i : CpuIn}
    (hacks : mem.acks = Array.repeat 7#usize 0#u8) (hm7 : m.val < 7) (hlt : m.val < last.val)
    (hby : sm83.claim.byte_at mem.bytes m = ok i.1)
    (hln : sm83.claim.Recorder.line mem m = ok (i.2 &&& 31#u8))
    (h : sm83.claim.core_follows_from_loop net mem last 0#u8 true m = ok (true, E)) :
    ∃ a net' k, sm83.claim.access_at mem.trace m = ok a ∧ netCpu net i = ok (some a, net') ∧
      k.val = m.val + 1 ∧
      sm83.claim.core_follows_from_loop net' mem last 0#u8 true k = ok (true, E) := by
  rw [core_follows_step] at h
  obtain ⟨x, hx, h⟩ := bind_eq_ok h
  obtain ⟨byte, ln, acc, mine, b, i3, k, hb', hl', hmc, hbb, hi3, hk, rfl⟩ := core_body hlt hx
  rw [hby] at hb'
  obtain rfl := Result.ok_injective hb'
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
    have hint : (i.2 &&& 31#u8) &&& ~~~ (0#u8 : U8) = i.2 &&& 31#u8 :=
      u8_eq_of_bv (mask_none (i.2 &&& 31#u8).bv)
    rw [hint] at hmc
    refine ⟨a, { mine with int_before := mine.int_before &&& ~~~ mine.acks }, k, ht,
      by simp [netCpu, coreStep, hmc], hk, ?_⟩
    have h0 : (0#u8 : U8) ||| mine.acks = 0#u8 := by rw [hma]; rfl
    rw [h0] at h
    simpa [hma, hack0] using h

/-- The loop's M-cycles up to the `j`th are the core's path on what the
memory gives. -/
theorem core_path {net E : Net} {mem : Rec} {last : Usize} {is : List CpuIn}
    (hacks : mem.acks = Array.repeat 7#usize 0#u8) (h7 : is.length ≤ 7)
    (hby : mem.bytes = pad (is.map Prod.fst)) (hln : mem.lines = pad (is.map Prod.snd))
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
    have hb : sm83.claim.byte_at mem.bytes k = ok is[j].1 := by
      rw [hby]
      exact byte_at_pad (by omega) (by rw [hk]; simp [hj])
    have hl' := line_pad (k := k) (v := is[j].2) hln (by omega) (by rw [hk]; simp [hj])
    obtain ⟨a, n', k', -, hn, hk', hl2⟩ := core_one hacks (by omega) (by omega) hb hl' hl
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

/-- Ceres's CPU between two M-cycles: the registers where the instruction
began, its opcode, IE and IF's lines then, and what its M-cycles since gave. -/
structure CerCpu where
  regs : Cpu
  op : U8
  ie : U8
  before : U8
  ins : List CpuIn

/-- The memory the instruction runs on: what its M-cycles gave, zeros after. -/
def memOf (c : CerCpu) (is : List CpuIn) : Rec :=
  { bytes := pad (is.map Prod.fst), trace := Array.repeat 7#usize .Idle, count := 0#usize,
    lines := pad (is.map Prod.snd), before := c.before, ie := c.ie, acked := 0#u8,
    acks := Array.repeat 7#usize 0#u8, time := 0#usize, deferred := 0#usize, peeked := 0#u8,
    clash := false }

theorem memOf_new (c : CerCpu) (is : List CpuIn) :
    sm83.claim.Recorder.new (pad (is.map Prod.fst)) (pad (is.map Prod.snd)) c.before c.ie 0#u8 =
      ok (memOf c is) := rfl

/-- A run's memory, its bytes and lines those it was given, nothing
acknowledged. -/
def given (mem m1 : Rec) : Rec :=
  { m1 with bytes := mem.bytes, lines := mem.lines, acks := Array.repeat 7#usize 0#u8 }

/-- The claim on ceres's instruction, taken apart: it runs, for M-cycles it
may take; and, asked of those, unless an access is at IF's address, the core's
M-cycles make the same accesses, and the next instruction begins, or an
interrupt's entry. -/
theorem claim_parts (k : KaniInstruction) {net : Net} {c : CerCpu} {m0 : Usize}
    (hc : sm83.claim.could_take c.op m0 = ok true) (hb : Begins net c.regs c.op c.ie c.before)
    (hbl : c.before &&& 31#u8 = c.before) (is : List CpuIn) :
    ∃ begun cpu' m1, sm83.claim.ceres_runs c.regs c.op (memOf c is) = ok (begun, cpu', m1) ∧
      (∃ fr, sm83.claim.may_take c.op fr m1.count = ok true) ∧
      (m1.count = m0 → sm83.claim.reaches_if (given (memOf c is) m1) m0 = ok true ∨
        ∃ E i1 ln, sm83.claim.core_follows net (given (memOf c is) m1) m0 = ok (true, E) ∧
          m0 - 1#usize = ok i1 ∧
          sm83.claim.Recorder.line (given (memOf c is) m1) i1 = ok ln ∧
          ((∃ op', begun = .Fetched op' ∧ Begins E cpu' op' m1.ie ln) ∨
            (begun = .Dispatch ∧ sm83.relation.entry_from E.core cpu' = ok true))) := by
  obtain ⟨hbd, hrd⟩ := hb
  have kk := k net c.regs c.op _ _ c.before c.ie 0#u8 m0 _ (memOf_new c is)
  have hlb : sm83.claim.Recorder.line_before (memOf c is) = ok c.before := by
    unfold sm83.claim.Recorder.line_before
    rw [lines_eq, show (memOf c is).before = c.before from rfl, hbl]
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
        let b4 ← sm83.claim.reaches_if (given (memOf c is) m1) m0
        if b4 = true then ok true else do
          let (same, net1) ← sm83.claim.core_follows net (given (memOf c is) m1) m0
          let i1 ← m0 - 1#usize
          let line ← sm83.claim.Recorder.line (given (memOf c is) m1) i1
          let related ← match begun with
            | .Halted => ok false
            | .Dispatch => sm83.relation.entry_from net1.core cpu1
            | .Fetched opcode => do
              let b5 ← sm83.relation.boundary net1.core cpu1 opcode
              let b6 ← sm83.claim.ready net1 cpu1 m1.ie line
              ok (b5 && b6)
          ok (same && related))) = ok true := kk
  clear kk
  split at kk1
  · cases Result.ok_injective kk1
  rename_i hcl
  simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, not_not] at hcl
  obtain ⟨-, rfl⟩ := hcl
  refine ⟨begun, cpu1, m1, hrun, ⟨fr, hb3⟩, fun hcnt => ?_⟩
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
  refine ⟨net1, i1, ln, hfol, hi1, hln1, ?_⟩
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

/-! ### The step -/

/-- Ceres's M-cycle: its `exec` and the next step's `begin` on what the
instruction's M-cycles gave, this one's last; the access it made in this one,
and, where the run ends with it, the next instruction. -/
def cerCpu (c : CerCpu) (i : CpuIn) : Result (Option Acc × CerCpu) := do
  let is := c.ins ++ [i]
  let (begun, cpu', m1) ← sm83.claim.ceres_runs c.regs c.op (memOf c is)
  let a ← sm83.claim.access_at m1.trace (idx c.ins.length)
  if m1.count.val = is.length then
    match begun with
    | .Fetched op' => ok (some a, ⟨cpu', op', m1.ie, i.2 &&& 31#u8, []⟩)
    | _ => fail .panic
  else ok (some a, { c with ins := is })

/-- Ceres's run on what its M-cycles gave has M-cycles to come. -/
def Going (c : CerCpu) : Prop :=
  ∃ begun cpu' m1, sm83.claim.ceres_runs c.regs c.op (memOf c c.ins) = ok (begun, cpu', m1) ∧
    c.ins.length < m1.count.val

/-- The relation between two M-cycles: the core is as many M-cycles from where
the instruction began, on what they gave; and ceres, inside an instruction, has
M-cycles of it to come. -/
def RCpu (n : Net) (c : CerCpu) : Prop :=
  (∃ net, Begins net c.regs c.op c.ie c.before ∧ netPath net c.ins = ok n) ∧
    c.before &&& 31#u8 = c.before ∧ c.ins.length < 7 ∧
    (c.ins = [] ∨ (Takes c.op ∧ Going c))

/-- What the step leaves out: an opcode the claim does not take (HALT, STOP and
those that are none); an instruction that, as far as its bytes are read,
accesses IF (the IF block's); and a fetch that an interrupt takes. -/
def KCpu (_ : Net) (c : CerCpu) (i _ : CpuIn) : Prop :=
  ¬ Takes c.op ∨ ∃ begun cpu' m1,
    sm83.claim.ceres_runs c.regs c.op (memOf c (c.ins ++ [i])) = ok (begun, cpu', m1) ∧
    (sm83.claim.reaches_if (given (memOf c (c.ins ++ [i])) m1) m1.count = ok true ∨
      (begun = .Dispatch ∧ m1.count.val = c.ins.length + 1))

/-- A memory with the next M-cycle's byte and lines in their place. -/
theorem memOf_snoc (c : CerCpu) (i : CpuIn) (h : c.ins.length < 7) :
    (memOf c (c.ins ++ [i])).bytes.val = (memOf c c.ins).bytes.val.set c.ins.length i.1 ∧
      (memOf c (c.ins ++ [i])).lines.val = (memOf c c.ins).lines.val.set c.ins.length i.2 := by
  constructor
  · have := pad_set (l := c.ins.map Prod.fst) (v := i.1) (by simpa using h)
    simpa [memOf] using this
  · have := pad_set (l := c.ins.map Prod.snd) (v := i.2) (by simpa using h)
    simpa [memOf] using this

/-- An array updated in its bounds. -/
theorem array_update {a : Array U8 7#usize} {m : Usize} {v : U8} (h : m.val < 7) :
    ∃ b, Array.update a m v = ok b ∧ b.val = a.val.set m.val v := by
  have hl : m.val < a.val.length := by simpa using h
  have hg := List.getElem?_eq_getElem hl
  unfold Array.update
  simp only [Array.getElem?_Usize_eq, hg]
  exact ⟨_, rfl, by simp⟩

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
  have kk := kA c.regs c.op _ _ c.before c.ie 0#u8 i.1 i.2 (idx c.ins.length) _ (memOf_new c c.ins)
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
  obtain ⟨b2, hb2, kk⟩ := bind_eq_ok kk
  rw [twin_eq hrn] at hb2; obtain rfl := Result.ok_injective hb2
  obtain ⟨⟨_, _, x⟩, hx, kk⟩ := bind_eq_ok kk
  rw [hr2] at hx
  obtain ⟨-, e⟩ := Prod.mk.inj (Result.ok_injective hx)
  obtain ⟨-, rfl⟩ := Prod.mk.inj e
  have hmem : ({ memOf c c.ins with bytes := a, lines := a1 } : Rec) = memOf c (c.ins ++ [i]) := by
    obtain ⟨s1, s2⟩ := memOf_snoc c i h7
    obtain ⟨b', hb', hv⟩ := array_update (a := (memOf c c.ins).bytes) (v := i.1)
      (m := idx c.ins.length) (by omega)
    rw [hb'] at ha; obtain rfl := Result.ok_injective ha
    obtain ⟨l', hl', hv'⟩ := array_update (a := (memOf c c.ins).lines) (v := i.2)
      (m := idx c.ins.length) (by omega)
    rw [hl'] at ha1; obtain rfl := Result.ok_injective ha1
    have e1 : b' = (memOf c (c.ins ++ [i])).bytes := by
      apply Aeneas.Std.Array.ext
      exact hv.trans (by rw [s1, hi])
    have e2 : l' = (memOf c (c.ins ++ [i])).lines := by
      apply Aeneas.Std.Array.ext
      exact hv'.trans (by rw [s2, hi])
    rw [e1, e2]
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

/-- The two CPUs step together, an M-cycle each, with the same access. -/
-- @assumes sm83-instruction-agrees
-- @assumes sm83-reads-ahead-free
theorem cpu_steps (k : KaniInstruction) (kA : KaniAhead) :
    Steps netCpu cerCpu (fun i j => i = j) (fun o p => o = p) KCpu RCpu := by
  rintro n c ⟨⟨net, hb, hp⟩, hbl, h7, hgo⟩ i _ rfl
  by_cases hT : Takes c.op
  swap
  · exact Or.inl (Or.inl hT)
  obtain ⟨m0, hm0⟩ := hT
  -- Ceres runs, for M-cycles the claim is asked of.
  obtain ⟨begun, cpu', m1, hrun, ⟨fr, hfr⟩, -⟩ := claim_parts k hm0 hb hbl (c.ins ++ [i])
  obtain ⟨hct, h1, h6⟩ := may_take_parts hfr
  obtain ⟨begun2, cpu2, m2, hrun2, -, hfull⟩ := claim_parts k hct hb hbl (c.ins ++ [i])
  rw [hrun] at hrun2
  obtain ⟨rfl, e2⟩ := Prod.mk.inj (Result.ok_injective hrun2)
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj e2
  rcases hfull rfl with hif | ⟨E, i1, ln, hfol, hi1, hln, hend⟩
  · exact Or.inl (Or.inr ⟨begun, cpu', m1, hrun, Or.inl hif⟩)
  have hlt : c.ins.length < m1.count.val := by
    rcases hgo with h0 | ⟨hT, hg⟩
    · rw [h0]; simp; omega
    · exact going_snoc kA h7 hT (begins_running hb) hg hrun
  -- The core's M-cycles are its path on what the memory gives.
  unfold sm83.claim.core_follows sm83.claim.core_follows_from at hfol
  have hby : (given (memOf c (c.ins ++ [i])) m1).bytes = pad ((c.ins ++ [i]).map Prod.fst) := rfl
  have hl : (given (memOf c (c.ins ++ [i])) m1).lines = pad ((c.ins ++ [i]).map Prod.snd) := rfl
  obtain ⟨n', km, hpath, hkm, hloop⟩ := core_path rfl (by simp; omega) hby hl hfol c.ins.length
    (by simp) (by omega)
  rw [List.take_left] at hpath
  rw [hp] at hpath
  obtain rfl := Result.ok_injective hpath
  have hkidx : km = idx c.ins.length := UScalar.eq_of_val_eq (by rw [hkm, idx_val h7])
  obtain ⟨a, n2, k2, ha, hn, hk2, hloop2⟩ := core_one (i := i) rfl (by omega) (by omega)
    (by rw [hby]; exact byte_at_pad (by omega) (by rw [hkm]; simp))
    (line_pad hl (by omega) (by rw [hkm]; simp)) hloop
  have ha' : sm83.claim.access_at m1.trace (idx c.ins.length) = ok a := by rw [← hkidx]; exact ha
  have hpath2 : netPath net (c.ins ++ [i]) = ok n2 := by rw [netPath_snoc hp, hn]; simp
  by_cases hlast : m1.count.val = c.ins.length + 1
  · -- The instruction's last M-cycle.
    rw [core_done (by omega)] at hloop2
    obtain rfl := (Prod.mk.inj (Result.ok_injective hloop2)).2
    have hln' : ln = i.2 &&& 31#u8 := by
      have hi1v : i1.val = c.ins.length := by
        obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
          (UScalar.sub_spec (x := m1.count) (y := 1#usize) (by scalar_tac))
        rw [hi1] at hz
        obtain rfl := Result.ok_injective hz
        have := hzv.1
        simp at this
        omega
      rw [line_pad (v := i.2) hl (by omega) (by rw [hi1v]; simp)] at hln
      exact (Result.ok_injective hln).symm
    subst hln'
    rcases hend with ⟨op', rfl, hb'⟩ | ⟨rfl, -⟩
    · refine Or.inr ⟨some a, n2, some a, ⟨cpu', op', m1.ie, i.2 &&& 31#u8, []⟩, hn, ?_, rfl,
        ⟨n2, hb', rfl⟩, u8_eq_of_bv (lines_mask i.2.bv), by simp, Or.inl rfl⟩
      simp [cerCpu, hrun, ha', hlast]
    · exact Or.inl (Or.inr ⟨_, cpu', m1, hrun, Or.inr ⟨rfl, hlast⟩⟩)
  · -- More to come.
    refine Or.inr ⟨some a, n2, some a, { c with ins := c.ins ++ [i] }, hn, ?_, rfl,
      ⟨net, hb, hpath2⟩, hbl, by simp; omega, Or.inr ⟨⟨m0, hm0⟩, begun, cpu', m1, hrun, ?_⟩⟩
    · simp [cerCpu, hrun, ha', hlast]
    · simp; omega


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
