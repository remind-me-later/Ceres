import Ceres.Bisim.Sm83
open Aeneas Aeneas.Std Result ControlFlow Error

/-!
# The CPU's next write, from what it has read

`closeAhead` (`Close.lean`) finds what the CPU's next access writes by a
probe: the M-cycle stepped with nothing to come. The probe may give the CPU
other IF lines as the M-cycle ends than the real step does (a source raised
in its last dot), so it is the machine meant only if the CPU's next write
does not depend on them (`next-access-from-reads`). This file proves that of
ceres's CPU (`next_write_from_reads`): two inputs alike but for IF's lines as
the M-cycle ends lead to states whose next access writes the same, or
neither writes.

It rests on two of Kani's claims on ceres alone: no stage's write depends on
IF's lines (`KaniWritesLines`), and no stage's choice looks at IF's lines as
its last M-cycle ends (`KaniLastLine`), so that those reach the next stage
only as the lines before it. Where IF's lines do decide the next access, as
HALT's sample or the vector's fetch, the access is a read or none.
-/

namespace ceres_core.cpu
open ceres_core.bisim

/-! ### The claims -/

/-- What `ceres_sm83_writes_lines_free` proves. -/
-- @kani sm83::bisim::instructions::ceres_sm83_writes_lines_free
def KaniWritesLines : Prop :=
  ∀ run (cpu : Cpu) op bytes lines mids before ie peeked mem lines' before' m,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.writes_lines_free run cpu op mem lines' before' m = ok true

/-- What `ceres_sm83_last_line_free` proves. -/
-- @kani sm83::bisim::instructions::ceres_sm83_last_line_free
def KaniLastLine : Prop :=
  ∀ run (cpu : Cpu) op bytes lines mids before ie peeked mem line m,
    sm83.claim.Recorder.new bytes lines mids before ie peeked = ok mem →
    sm83.claim.last_line_free run cpu op mem line m = ok true

/-! ### Writes, choices and CPUs alike -/

/-- What an access writes. -/
def writeOf : Option Acc → Option (U16 × U8)
  | some (.Write a v) => some (a, v)
  | _ => none

theorem writeOf_same {a b : Acc} (h : sm83.claim.same_write a b = ok true) :
    writeOf (some a) = writeOf (some b) := by
  cases a <;> cases b <;> simp_all [sm83.claim.same_write, writeOf]

theorem same_begin_eq {a b : sm83.Begin} (h : sm83.claim.same_begin a b = ok true) : a = b := by
  cases a <;> cases b <;> simp_all [sm83.claim.same_begin]

theorem same_cpu_eq {a b : Cpu} (h : sm83.claim.same_cpu a b = ok true) : a = b := by
  cases a with
  | mk af bc de it hl ime hb p hd pc sp =>
  cases b with
  | mk af' bc' de' it' hl' ime' hb' p' hd' pc' sp' =>
  unfold sm83.claim.same_cpu at h
  cases p <;> cases p' <;> cases hd <;> cases hd' <;> simp_all

theorem copy_eq (cpu : Cpu) : sm83.claim.copy cpu = ok cpu := rfl

/-! ### A stage's run -/

/-- The claims' run of a stage of `cerCpu` (a locked step is a halted one). -/
def runOf : Stage → sm83.claim.Run
  | .instr => .Instr
  | .entry => .Entry
  | .halted => .Halted
  | .waking => .Wakes
  | .locked => .Halted

/-- The M-cycles a stage's run takes, `i` the step's. -/
def insOf (c : CerCpu) (i : CpuIn) : List CpuIn :=
  match c.stage with
  | .instr | .entry => c.ins ++ [i]
  | _ => [i]

/-- The step's M-cycle in its stage's run. -/
def idxOf (c : CerCpu) : Usize :=
  match c.stage with
  | .instr | .entry => idx c.ins.length
  | _ => 0#usize

/-- `cerCpu`'s access is its stage's run's, in the step's M-cycle. -/
theorem cerCpu_out {c : CerCpu} {i : CpuIn} {x : Option Acc} {d : CerCpu}
    (h : cerCpu c i = ok (x, d)) :
    ∃ b r cp m1 a, sm83.claim.run_stage (runOf c.stage) c.regs c.op (memOf c (insOf c i)) =
        ok ((b, r), cp, m1) ∧
      sm83.claim.access_at m1.trace (idxOf c) = ok a ∧ x = some a := by
  unfold cerCpu at h
  cases hs : c.stage <;> simp only [hs] at h
  · obtain ⟨⟨begun, cpu', m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, ha, h⟩ := bind_eq_ok h
    obtain ⟨il, -, h⟩ := bind_eq_ok h
    refine ⟨begun, false, cpu', m1, a, ?_, by simpa [idxOf, hs] using ha, ?_⟩
    · simp [runOf, insOf, hs, sm83.claim.run_stage, hr]
    · split_ifs at h <;> exact (Prod.mk.inj (Result.ok_injective h)).1.symm
  · obtain ⟨⟨begun, cpu', m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, ha, h⟩ := bind_eq_ok h
    refine ⟨begun, false, cpu', m1, a, ?_, by simpa [idxOf, hs] using ha, ?_⟩
    · simp [runOf, insOf, hs, sm83.claim.run_stage, hr]
    · split_ifs at h <;> exact (Prod.mk.inj (Result.ok_injective h)).1.symm
  · obtain ⟨⟨⟨req, hl⟩, cpu', m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, ha, h⟩ := bind_eq_ok h
    refine ⟨.Halted, req, cpu', m1, a, ?_, by simpa [idxOf, hs] using ha,
      (Prod.mk.inj (Result.ok_injective h)).1.symm⟩
    simp [runOf, insOf, hs, sm83.claim.run_stage, hr]
  · obtain ⟨⟨begun, cpu', m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, ha, h⟩ := bind_eq_ok h
    refine ⟨begun, false, cpu', m1, a, ?_, by simpa [idxOf, hs] using ha,
      (Prod.mk.inj (Result.ok_injective h)).1.symm⟩
    simp [runOf, insOf, hs, sm83.claim.run_stage, hr]
  · obtain ⟨⟨⟨req, hl⟩, cpu', m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, ha, h⟩ := bind_eq_ok h
    refine ⟨.Halted, req, cpu', m1, a, ?_, by simpa [idxOf, hs] using ha,
      (Prod.mk.inj (Result.ok_injective h)).1.symm⟩
    simp [runOf, insOf, hs, sm83.claim.run_stage, hr]

/-! ### Memories alike but for IF's lines -/

/-- Two memories of the same stage, of M-cycles alike in their bytes and
their lines from E to H: one is the other with other lines. -/
theorem memOf_alike {c c' : CerCpu} {is is' : List CpuIn} (hie : c'.ie = c.ie)
    (hb : is'.map CpuIn.byte = is.map CpuIn.byte) (hm : is'.map CpuIn.mid = is.map CpuIn.mid) :
    memOf c' is' = { memOf c is with lines := pad (is'.map CpuIn.line), before := c'.before } := by
  simp only [memOf, hie, hb, hm]

/-- The memory with the last M-cycle's lines another's. -/
theorem lines_set {c : CerCpu} {l : List CpuIn} {i i' : CpuIn} (h7 : l.length < 7)
    (hb : i'.byte = i.byte) (hm : i'.mid = i.mid) {a : Array U8 7#usize}
    (ha : Array.update (memOf c (l ++ [i])).lines (idx l.length) i'.line = ok a) :
    ({ memOf c (l ++ [i]) with lines := a } : Rec) = memOf c (l ++ [i']) := by
  have hi := idx_val h7
  obtain ⟨b, hb', hv⟩ := array_update (a := (memOf c (l ++ [i])).lines) (v := i'.line)
    (m := idx l.length) (by omega)
  rw [hb'] at ha
  obtain rfl := Result.ok_injective ha
  have hl : (l.map CpuIn.line).length < 7 := by simpa using h7
  have e : b = pad ((l ++ [i']).map CpuIn.line) := by
    apply Aeneas.Std.Array.ext
    rw [hv, hi]
    show (pad ((l ++ [i]).map CpuIn.line)).val.set l.length i'.line = _
    simp only [List.map_append, List.map_cons, List.map_nil]
    rw [pad_set hl, pad_set hl, List.length_map, List.set_set]
  rw [e]
  unfold memOf
  simp [hb, hm]

/-! ### Kani's claims, on `cerCpu`'s memories -/

/-- The same stage's run on a memory and on it with other lines makes the same
writes. -/
theorem writes_free (kW : KaniWritesLines) (run : sm83.claim.Run) (cpu : Cpu) (op : U8)
    (c : CerCpu) (is : List CpuIn) (L : Array U8 7#usize) (B : U8) (k : Usize)
    {b r cp m1 b' r' cp' m1' a a'}
    (h : sm83.claim.run_stage run cpu op (memOf c is) = ok ((b, r), cp, m1))
    (h' : sm83.claim.run_stage run cpu op { memOf c is with lines := L, before := B } =
      ok ((b', r'), cp', m1'))
    (ha : sm83.claim.access_at m1.trace k = ok a) (ha' : sm83.claim.access_at m1'.trace k = ok a') :
    writeOf (some a) = writeOf (some a') := by
  have kk := kW run cpu op _ _ _ c.before c.ie 0#u8 _ L B k (memOf_new c is)
  unfold sm83.claim.writes_lines_free at kk
  obtain ⟨cb, hcb, kk⟩ := bind_eq_ok kk
  rw [copy_eq] at hcb; obtain rfl := Result.ok_injective hcb
  obtain ⟨⟨_, _, x1⟩, h1, kk⟩ := bind_eq_ok kk
  rw [h] at h1
  obtain ⟨-, e⟩ := Prod.mk.inj (Result.ok_injective h1); obtain ⟨-, rfl⟩ := Prod.mk.inj e
  obtain ⟨⟨_, _, x2⟩, h2, kk⟩ := bind_eq_ok kk
  rw [h'] at h2
  obtain ⟨-, e⟩ := Prod.mk.inj (Result.ok_injective h2); obtain ⟨-, rfl⟩ := Prod.mk.inj e
  obtain ⟨y1, hy1, kk⟩ := bind_eq_ok kk
  rw [ha] at hy1; obtain rfl := Result.ok_injective hy1
  obtain ⟨y2, hy2, kk⟩ := bind_eq_ok kk
  rw [ha'] at hy2; obtain rfl := Result.ok_injective hy2
  exact writeOf_same kk

/-- Where a stage's run has its last M-cycle: an instruction's fetch (or one
that locks the CPU), an entry's sixth, and any of a halted step or a
wake-up. -/
def IsLast : sm83.claim.Run → Nat → Nat → U8 → Prop
  | .Instr, count, n, op => count ≤ n + 1 ∨ sm83.relation.illegal_op op = ok true
  | .Entry, _, n, _ => 5 ≤ n
  | _, _, _, _ => True

/-- Where it is a stage's last M-cycle, the run does not look at its lines. -/
theorem last_free (kL : KaniLastLine) (run : sm83.claim.Run) (cpu : Cpu) (op : U8)
    (c : CerCpu) (l : List CpuIn) (h7 : l.length < 7) {i i' : CpuIn}
    (hb : i'.byte = i.byte) (hm : i'.mid = i.mid)
    (hin : run = .Instr → sm83.claim.running cpu = ok true ∧ op ≠ 16#u8)
    {b r cp m1 b' r' cp' m1'}
    (h : sm83.claim.run_stage run cpu op (memOf c (l ++ [i])) = ok ((b, r), cp, m1))
    (h' : sm83.claim.run_stage run cpu op (memOf c (l ++ [i'])) = ok ((b', r'), cp', m1'))
    (hlast : IsLast run m1.count.val l.length op) :
    m1.count = m1'.count ∧ b = b' ∧ r = r' ∧ cp = cp' ∧ m1.ie = m1'.ie := by
  have kk := kL run cpu op _ _ _ c.before c.ie 0#u8 _ i'.line (idx l.length)
    (memOf_new c (l ++ [i]))
  have hi := idx_val h7
  unfold sm83.claim.last_line_free at kk
  obtain ⟨ins, hins, kk⟩ := bind_eq_ok kk
  obtain ⟨rn, hrn, kk⟩ := bind_eq_ok kk
  have hge : ¬ (idx l.length ≥ sm83.claim.MCYCLES) := by rw [mcycles_eq]; scalar_tac
  have hge' : decide (idx l.length ≥ sm83.claim.MCYCLES) = false := decide_eq_false hge
  split at kk
  · rename_i hc
    exfalso
    cases run <;> simp only [Result.ok.injEq] at hins <;> subst hins
    · obtain ⟨h1, h2⟩ := hin rfl
      rw [h1] at hrn
      obtain rfl := Result.ok_injective hrn
      rw [decide_eq_false h2, hge'] at hc
      simp at hc
    all_goals rw [hge'] at hc; simp at hc
  obtain ⟨a, ha, kk⟩ := bind_eq_ok kk
  rw [lines_set h7 hb hm ha] at kk
  obtain ⟨cb, hcb, kk⟩ := bind_eq_ok kk
  rw [copy_eq] at hcb; obtain rfl := Result.ok_injective hcb
  obtain ⟨⟨⟨ba, ra⟩, ca, x1⟩, h1, kk⟩ := bind_eq_ok kk
  rw [h] at h1
  obtain ⟨e1, e⟩ := Prod.mk.inj (Result.ok_injective h1)
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj e1; obtain ⟨rfl, rfl⟩ := Prod.mk.inj e
  obtain ⟨⟨⟨bb, rb⟩, cb, x2⟩, h2, kk⟩ := bind_eq_ok kk
  rw [h'] at h2
  obtain ⟨e1, e⟩ := Prod.mk.inj (Result.ok_injective h2)
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj e1; obtain ⟨rfl, rfl⟩ := Prod.mk.inj e
  obtain ⟨⟨x3, last⟩, hl, kk⟩ := bind_eq_ok kk
  have hlt : x3 = m1 ∧ last = true := by
    cases run <;> simp only at hl
    · obtain ⟨j, hj, hl⟩ := bind_eq_ok hl
      obtain ⟨il, hil, hl⟩ := bind_eq_ok hl
      have hj' := usize_add_one hj
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl).symm
      refine ⟨rfl, ?_⟩
      rcases hlast with hc | hc
      · simp only [Bool.or_eq_true, decide_eq_true_eq]
        left; scalar_tac
      · rw [hc] at hil; obtain rfl := Result.ok_injective hil; simp
    · obtain ⟨j, hj, hl⟩ := bind_eq_ok hl
      have hj' := usize_add_one hj
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl).symm
      refine ⟨rfl, ?_⟩
      simp only [decide_eq_true_eq, entry_eq]
      simp only [IsLast] at hlast
      scalar_tac
    all_goals exact ⟨(Prod.mk.inj (Result.ok_injective hl)).1.symm,
      (Prod.mk.inj (Result.ok_injective hl)).2.symm⟩
  obtain ⟨rfl, rfl⟩ := hlt
  obtain ⟨s1, hs1, kk⟩ := bind_eq_ok kk
  obtain ⟨s2, hs2, kk⟩ := bind_eq_ok kk
  have := Result.ok_injective kk
  simp only [Bool.and_eq_true, decide_eq_true_eq] at this
  obtain ⟨⟨⟨⟨e1, rfl⟩, e3⟩, rfl⟩, e5⟩ := this
  exact ⟨e1, same_begin_eq hs1, e3, same_cpu_eq hs2, e5⟩

/-! ### Ceres's CPU an M-cycle at a time -/

/-- Two states of ceres's CPU alike but for IF's lines: as their stage began
(`before`), and as each M-cycle since ended. -/
structure Alike (c c' : CerCpu) : Prop where
  stage : c'.stage = c.stage
  regs : c'.regs = c.regs
  op : c'.op = c.op
  ie : c'.ie = c.ie
  bytes : c'.ins.map CpuIn.byte = c.ins.map CpuIn.byte
  mids : c'.ins.map CpuIn.mid = c.ins.map CpuIn.mid

/-- States alike make accesses that write the same, on the same input. -/
theorem out_alike (kW : KaniWritesLines) {c c' : CerCpu} (hc : Alike c c') (j : CpuIn)
    {x x' : Option Acc} {d d' : CerCpu} (h : cerCpu c j = ok (x, d)) (h' : cerCpu c' j = ok (x', d')) :
    writeOf x = writeOf x' := by
  obtain ⟨b, r, cp, m1, a, hr, ha, rfl⟩ := cerCpu_out h
  obtain ⟨b', r', cp', m1', a', hr', ha', rfl⟩ := cerCpu_out h'
  have hlen : c'.ins.length = c.ins.length := by
    simpa using congrArg List.length hc.bytes
  have hidx : idxOf c' = idxOf c := by
    cases hs : c.stage <;> simp [idxOf, hs, hc.stage, hlen]
  have hmem : memOf c' (insOf c' j) =
      { memOf c (insOf c j) with lines := pad ((insOf c' j).map CpuIn.line), before := c'.before } := by
    apply memOf_alike hc.ie
    · cases hs : c.stage <;> simp [insOf, hs, hc.stage, hc.bytes]
    · cases hs : c.stage <;> simp [insOf, hs, hc.stage, hc.mids]
  rw [hc.stage, hc.regs, hc.op, hmem] at hr'
  rw [hidx] at ha'
  exact writes_free kW _ _ _ c _ _ _ _ hr hr' ha ha'

/-- Where a stage's run leads, from inputs alike but for IF's lines as the
M-cycle ends: states alike. -/
theorem nextOf_alike (b : sm83.Begin) (cp : Cpu) (ie : U8) {i i' : CpuIn}
    (hb : i'.byte = i.byte) (hm : i'.mid = i.mid) : Alike (nextOf b cp ie i) (nextOf b cp ie i') := by
  cases b <;> exact ⟨rfl, rfl, rfl, rfl, by simp [nextOf, hb], by simp [nextOf, hm]⟩

/-- Ceres's step on inputs alike but for IF's lines as the M-cycle ends leaves
states alike: no stage's choice looks at those lines. An instruction's is
from where it began, running, and not STOP. -/
theorem next_alike (kL : KaniLastLine) {c : CerCpu}
    (h7 : c.stage = .instr ∨ c.stage = .entry → c.ins.length < 7)
    (hin : c.stage = .instr → sm83.claim.running c.regs = ok true ∧ c.op ≠ 16#u8)
    {i i' : CpuIn} (hb : i'.byte = i.byte) (hm : i'.mid = i.mid)
    {x x' : Option Acc} {d d' : CerCpu} (h : cerCpu c i = ok (x, d)) (h' : cerCpu c i' = ok (x', d')) :
    Alike d d' := by
  have hl1 : ([] : List CpuIn).length < 7 := by simp
  unfold cerCpu at h h'
  cases hs : c.stage <;> simp only [hs] at h h'
  · -- An instruction's M-cycle.
    have h7' := h7 (Or.inl hs)
    obtain ⟨⟨bg, cp, m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, -, h⟩ := bind_eq_ok h
    obtain ⟨il, hil, h⟩ := bind_eq_ok h
    obtain ⟨⟨bg', cp', m1'⟩, hr', h'⟩ := bind_eq_ok h'
    obtain ⟨a', -, h'⟩ := bind_eq_ok h'
    obtain ⟨il', hil', h'⟩ := bind_eq_ok h'
    rw [hil] at hil'; obtain rfl := Result.ok_injective hil'
    have hrs : sm83.claim.run_stage .Instr c.regs c.op (memOf c (c.ins ++ [i])) =
        ok ((bg, false), cp, m1) := by simp [sm83.claim.run_stage, hr]
    have hrs' : sm83.claim.run_stage .Instr c.regs c.op (memOf c (c.ins ++ [i'])) =
        ok ((bg', false), cp', m1') := by simp [sm83.claim.run_stage, hr']
    have hin' : sm83.claim.Run.Instr = .Instr → sm83.claim.running c.regs = ok true ∧ c.op ≠ 16#u8 :=
      fun _ => hin hs
    have hlen : (c.ins ++ [i']).length = (c.ins ++ [i]).length := by simp
    by_cases hc1 : m1.count.val = (c.ins ++ [i]).length
    · obtain ⟨e1, rfl, -, rfl, e5⟩ := last_free kL .Instr c.regs c.op c c.ins h7' hb hm hin' hrs hrs'
        (Or.inl (by simp at hc1; omega) : IsLast .Instr _ _ _)
      have hc1' : m1'.count.val = (c.ins ++ [i']).length := by rw [← e1, hlen, hc1]
      rw [ite_eq_left hc1] at h
      rw [ite_eq_left hc1'] at h'
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h')
      rw [e5]
      exact nextOf_alike _ _ _ hb hm
    have hc1' : ¬ m1'.count.val = (c.ins ++ [i']).length := by
      intro hc1'
      obtain ⟨e1, -⟩ := last_free kL .Instr c.regs c.op c c.ins h7' hb.symm hm.symm hin' hrs' hrs
        (Or.inl (by simp at hc1'; omega) : IsLast .Instr _ _ _)
      exact hc1 (by rw [← e1, hc1', hlen])
    rw [ite_eq_right hc1] at h
    rw [ite_eq_right hc1'] at h'
    cases il
    · simp only [Bool.false_eq_true, ite_false] at h h'
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h')
      exact ⟨rfl, rfl, rfl, rfl, by simp [hb], by simp [hm]⟩
    · simp only [ite_true] at h h'
      obtain ⟨-, -, -, rfl, e5⟩ := last_free kL .Instr c.regs c.op c c.ins h7' hb hm hin' hrs hrs'
        (Or.inr hil : IsLast .Instr _ _ _)
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h')
      exact ⟨rfl, rfl, rfl, e5.symm, rfl, rfl⟩
  · -- An entry's.
    have h7' := h7 (Or.inr hs)
    obtain ⟨⟨bg, cp, m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, -, h⟩ := bind_eq_ok h
    obtain ⟨⟨bg', cp', m1'⟩, hr', h'⟩ := bind_eq_ok h'
    obtain ⟨a', -, h'⟩ := bind_eq_ok h'
    have hrs : sm83.claim.run_stage .Entry c.regs c.op (memOf c (c.ins ++ [i])) =
        ok ((bg, false), cp, m1) := by simp [sm83.claim.run_stage, hr]
    have hrs' : sm83.claim.run_stage .Entry c.regs c.op (memOf c (c.ins ++ [i'])) =
        ok ((bg', false), cp', m1') := by simp [sm83.claim.run_stage, hr']
    have hlen : (c.ins ++ [i']).length = (c.ins ++ [i]).length := by simp
    by_cases h6 : (c.ins ++ [i]).length = 6
    · obtain ⟨-, rfl, -, rfl, e5⟩ := last_free kL .Entry c.regs c.op c c.ins h7' hb hm
        (fun e => by cases e) hrs hrs' (by simp [IsLast] at h6 ⊢; omega)
      rw [ite_eq_left h6] at h
      rw [ite_eq_left (hlen.trans h6)] at h'
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h')
      rw [e5]
      exact nextOf_alike _ _ _ hb hm
    · rw [ite_eq_right h6] at h
      rw [ite_eq_right (by rwa [hlen])] at h'
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h')
      exact ⟨rfl, rfl, rfl, rfl, by simp [hb], by simp [hm]⟩
  · -- A halted step.
    obtain ⟨⟨⟨req, hl⟩, cp, m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, -, h⟩ := bind_eq_ok h
    obtain ⟨⟨⟨req', hl'⟩, cp', m1'⟩, hr', h'⟩ := bind_eq_ok h'
    obtain ⟨a', -, h'⟩ := bind_eq_ok h'
    have hrs : sm83.claim.run_stage .Halted c.regs c.op (memOf c ([] ++ [i])) =
        ok ((.Halted, req), cp, m1) := by simp [sm83.claim.run_stage, hr]
    have hrs' : sm83.claim.run_stage .Halted c.regs c.op (memOf c ([] ++ [i'])) =
        ok ((.Halted, req'), cp', m1') := by simp [sm83.claim.run_stage, hr']
    obtain ⟨-, -, rfl, rfl, e5⟩ := last_free kL .Halted c.regs c.op c [] hl1 hb hm
      (fun e => by cases e) hrs hrs' trivial
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h')
    exact ⟨rfl, rfl, rfl, e5.symm, rfl, rfl⟩
  · -- The wake-up's.
    obtain ⟨⟨bg, cp, m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, -, h⟩ := bind_eq_ok h
    obtain ⟨⟨bg', cp', m1'⟩, hr', h'⟩ := bind_eq_ok h'
    obtain ⟨a', -, h'⟩ := bind_eq_ok h'
    have hrs : sm83.claim.run_stage .Wakes c.regs c.op (memOf c ([] ++ [i])) =
        ok ((bg, false), cp, m1) := by simp [sm83.claim.run_stage, hr]
    have hrs' : sm83.claim.run_stage .Wakes c.regs c.op (memOf c ([] ++ [i'])) =
        ok ((bg', false), cp', m1') := by simp [sm83.claim.run_stage, hr']
    obtain ⟨-, rfl, -, rfl, e5⟩ := last_free kL .Wakes c.regs c.op c [] hl1 hb hm
      (fun e => by cases e) hrs hrs' trivial
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h')
    rw [e5]
    exact nextOf_alike _ _ _ hb hm
  · -- A locked step.
    obtain ⟨⟨⟨req, hl⟩, cp, m1⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨a, -, h⟩ := bind_eq_ok h
    obtain ⟨⟨⟨req', hl'⟩, cp', m1'⟩, hr', h'⟩ := bind_eq_ok h'
    obtain ⟨a', -, h'⟩ := bind_eq_ok h'
    have hrs : sm83.claim.run_stage .Halted c.regs c.op (memOf c ([] ++ [i])) =
        ok ((.Halted, req), cp, m1) := by simp [sm83.claim.run_stage, hr]
    have hrs' : sm83.claim.run_stage .Halted c.regs c.op (memOf c ([] ++ [i'])) =
        ok ((.Halted, req'), cp', m1') := by simp [sm83.claim.run_stage, hr']
    obtain ⟨-, -, -, rfl, e5⟩ := last_free kL .Halted c.regs c.op c [] hl1 hb hm
      (fun e => by cases e) hrs hrs' trivial
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h')
    exact ⟨rfl, rfl, rfl, e5.symm, rfl, rfl⟩

/-- What the relation gives the step: an instruction's or an entry's
M-cycles so far are fewer than seven, and an instruction's CPU runs and is
not at STOP but where the step is a known difference. -/
theorem rcpu_ahead {n : Net} {c : CerCpu} {i j : CpuIn} (hr : RCpu n c) (hk : ¬ KCpu n c i j) :
    (c.stage = .instr ∨ c.stage = .entry → c.ins.length < 7) ∧
      (c.stage = .instr → sm83.claim.running c.regs = ok true ∧ c.op ≠ 16#u8) := by
  obtain ⟨-, hr⟩ := hr
  refine ⟨fun hs7 => ?_, fun hs => ?_⟩
  · rcases hs7 with hs | hs <;> simp only [hs] at hr
    · exact hr.2.1
    · obtain ⟨f, rest, net, hins, hlen, -⟩ := hr
      rw [hins]
      simp
      omega
  · simp only [hs] at hr
    unfold KCpu at hk
    simp only [hs] at hk
    obtain ⟨⟨net, hB, -⟩, -, -⟩ := hr
    refine ⟨begins_running hB, fun e => hk ⟨fun ht => ?_, ?_⟩⟩
    · have := takes_legal ht
      rw [e] at this
      unfold sm83.claim.legal at this
      obtain ⟨v, hv, this⟩ := bind_eq_ok this
      revert hv
      split <;> first
        | (rename_i e; exact absurd e (by decide))
        | (intro hv; obtain rfl := Result.ok_injective hv; simp at this; done)
        | (simp_all; rename_i h1 _ _ _ _ _ _ _ _ _ _ _; exact h1 (by decide))
    · rw [e]
      unfold sm83.relation.illegal_op
      split <;> first
        | (rename_i e; exact absurd e (by decide))
        | simp

/-- The next access ceres's CPU makes, as far as it writes, does not depend on
IF's lines as the M-cycle before ended: from related states, on two inputs
alike but for those lines, and where the step is not a known difference, the
accesses that follow (on any input) write the same, or neither writes. -/
-- @assumes sm83-writes-lines-free
theorem next_write_from_reads (kW : KaniWritesLines) (kL : KaniLastLine) {n : Net} {c : CerCpu}
    (hr : RCpu n c) {i i' : CpuIn} (hk : ¬ KCpu n c i i) (hb : i'.byte = i.byte)
    (hm : i'.mid = i.mid) {x x' : Option Acc} {d d' : CerCpu}
    (h : cerCpu c i = ok (x, d)) (h' : cerCpu c i' = ok (x', d')) (j : CpuIn)
    {y y' : Option Acc} {e e' : CerCpu} (hy : cerCpu d j = ok (y, e)) (hy' : cerCpu d' j = ok (y', e')) :
    writeOf y = writeOf y' :=
  have ⟨h7, hin⟩ := rcpu_ahead hr hk
  out_alike kW (next_alike kL h7 hin hb hm h h') j hy hy'

end ceres_core.cpu
