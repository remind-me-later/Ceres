import Ceres.Bisim.Scan
import Ceres.Bisim.Unbind
open Aeneas Aeneas.Std Result ControlFlow

/-!
# A core that does not halt runs as one that may

Kani proves an instruction other than HALT on a core that must keep its
clocks running (`Net::may_halt` clear), which an M-cycle asserts in each
phase. Such a run is the run of the core that may halt (`follows_allow`), as
an M-cycle reads the flag in that assertion alone.
-/

namespace ceres_core.may_halt
open ceres_core ceres_core.bisim

abbrev Net := sm83.relation.Net

/-- The core, allowed to halt. -/
def allow (n : Net) : Net := { n with may_halt := true }

theorem settle_allow {n n' : Net} {i k s o s'}
    (h : sm83.relation.Net.settle n i k s = ok (o, n', s')) :
    sm83.relation.Net.settle (allow n) i k s = ok (o, allow n', s') := by
  obtain ⟨core, low, confirm, int, int1, acks, halt, may, d, kept⟩ := n
  unfold sm83.relation.Net.settle at h ⊢
  obtain ⟨⟨out, again⟩, e, h⟩ := bind_eq_ok h
  simp only [allow, e, bind_ok, Aeneas.Std.uncurry_apply_pair]
  cases confirm <;> simp only [Bool.false_eq_true, ↓reduceIte] at h ⊢
  · cases Result.ok_injective h; rfl
  · obtain ⟨⟨o1, a1⟩, e1, h⟩ := bind_eq_ok h
    obtain ⟨b, e2, h⟩ := bind_eq_ok h
    obtain ⟨b1, e3, h⟩ := bind_eq_ok h
    simp only [e1, e2, e3, bind_ok, Aeneas.Std.uncurry_apply_pair]
    cases Result.ok_injective h; rfl

/-- What a phase leaves, its core allowed to halt. -/
def up {A B C D E F G H I J K L M N O P : Type _} :
    ControlFlow (A × B × C × D × E × F × G × H × Bool × I × J × K × L × M × N × O × P)
      (B × C × D × E × G × H × Bool × I × J × L × M) →
    ControlFlow (A × B × C × D × E × F × G × H × Bool × I × J × K × L × M × N × O × P)
      (B × C × D × E × G × H × Bool × I × J × L × M)
  | .cont (a, b, c, d, e, f, g, h, _, i, j, k, l, m, n, o, p) =>
    .cont (a, b, c, d, e, f, g, h, true, i, j, k, l, m, n, o, p)
  | .done (b, c, d, e, g, h, _, i, j, l, m) => .done (b, c, d, e, g, h, true, i, j, l, m)

/-- A phase that runs on a core that must not halt runs so on one that may. -/
theorem phase_allow {T : Type} (f : core.ops.function.FnMut T U16 U8) {iter nc i b int int1 i1 clk
    mh i2 i3 read access settled i4 out clk1 r}
    (h : sm83.relation.Net.mcycle_loop.body f iter nc i b int int1 i1 clk mh i2 i3 read access
      settled i4 out clk1 = ok r) :
    sm83.relation.Net.mcycle_loop.body f iter nc i b int int1 i1 clk true i2 i3 read access
      settled i4 out clk1 = ok (up r) := by
  unfold sm83.relation.Net.mcycle_loop.body at h ⊢
  obtain ⟨⟨o, it⟩, e, h⟩ := bind_eq_ok h
  simp only [e, bind_ok, Aeneas.Std.uncurry_apply_pair]
  cases o with
  | none => cases Result.ok_injective h; rfl
  | some phase =>
    simp only [Aeneas.Std.uncurry_apply_pair] at h ⊢
    obtain ⟨int2, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
    obtain ⟨i5, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
    obtain ⟨stale, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
    obtain ⟨again, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
    obtain ⟨b2, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
    by_cases c : (b2 && decide (clk = clk1)) = true
    · simp only [c, ↓reduceIte] at h ⊢
      obtain ⟨settled1, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
      obtain ⟨i6, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
      by_cases w : out.wr = true
      · simp only [w, ↓reduceIte] at h ⊢; cases Result.ok_injective h; rfl
      · simp only [w, Bool.false_eq_true, ↓reduceIte] at h ⊢
        obtain ⟨i7, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
        split at h <;> rename_i d <;> simp only [d, Bool.false_eq_true, ↓reduceIte] <;>
          (cases Result.ok_injective h; rfl)
    · simp only [c, Bool.false_eq_true, ↓reduceIte] at h ⊢
      obtain ⟨⟨first, self, settled1⟩, e, h⟩ := bind_eq_ok h
      have e' := settle_allow e
      simp only [allow] at e'
      simp only [e', bind_ok, Aeneas.Std.uncurry_apply_pair]
      obtain ⟨⟨read1, low⟩, e, h⟩ := bind_eq_ok h
      simp only [e, bind_ok, Aeneas.Std.uncurry_apply_pair]
      obtain ⟨i6, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
      obtain ⟨i7, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
      obtain ⟨driven, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
      obtain ⟨⟨self1, settled2, out1⟩, e, h⟩ := bind_eq_ok h
      have es : (if first.rd = true then do
            let (out2, self2, settled3) ←
              sm83.relation.Net.settle (allow self) driven nc.db settled1
            ok (self2, settled3, out2)
          else ok (allow self, settled1, first)) = ok (allow self1, settled2, out1) := by
        split at e
        · rename_i hr
          obtain ⟨⟨o2, s2, t2⟩, e2, e⟩ := bind_eq_ok e
          cases Result.ok_injective e
          simp only [hr, ↓reduceIte, settle_allow e2, bind_ok, Aeneas.Std.uncurry_apply_pair]
        · rename_i hr
          cases Result.ok_injective e
          simp only [hr, Bool.false_eq_true, ↓reduceIte]
      simp only [allow] at es
      simp only [es, bind_ok, Aeneas.Std.uncurry_apply_pair]
      obtain ⟨b3, e, h⟩ := bind_eq_ok h
      obtain ⟨u, em, e⟩ := bind_eq_ok e
      have hb : b3 = out1.halt_n := by
        unfold massert at em
        split at em
        · rename_i hm
          split at e
          · exact (Result.ok_injective e).symm
          · rename_i hn
            cases Result.ok_injective e
            simpa [hn] using hm
        · simp at em
      subst hb
      have et : massert (true || out1.halt_n) = ok () := by simp [massert]
      simp only [et, bind_ok, ↓reduceIte]
      obtain ⟨i8, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
      by_cases w : out1.wr = true
      · simp only [w, ↓reduceIte] at h ⊢; cases Result.ok_injective h; rfl
      · simp only [w, Bool.false_eq_true, ↓reduceIte] at h ⊢
        obtain ⟨i9, e, h⟩ := bind_eq_ok h; simp only [e, bind_ok]
        split at h <;> rename_i d <;> simp only [d, Bool.false_eq_true, ↓reduceIte] <;>
          (cases Result.ok_injective h; rfl)

theorem next_u8_cases {it it1 : core.ops.range.Range U8} {o : Option U8}
    (h : core.iter.range.IteratorRange.next core.iter.range.StepU8 it = ok (o, it1)) :
    o = none ∨ it1.end.val - it1.start.val < it.end.val - it.start.val := by
  by_cases hlt : it.start.val < it.end.val
  · obtain ⟨⟨o', it'⟩, hn, ho, hs, he⟩ :=
      ceres_core.scan.spec_ok_exists (core.iter.range.IteratorRange.next_U8_some_spec it hlt)
    rw [hn] at h
    cases Result.ok_injective h
    right
    rw [he]; omega
  · obtain ⟨⟨o', it'⟩, hn, ho, he⟩ :=
      ceres_core.scan.spec_ok_exists
        (core.iter.range.IteratorRange.next_U8_none_spec it (by omega))
    rw [hn] at h
    cases Result.ok_injective h
    exact Or.inl ho

/-- A phase goes on to the rest of its M-cycle's phases. -/
theorem phase_next {T : Type} (f : core.ops.function.FnMut T U16 U8) {iter nc i b int int1 i1 clk
    mh i2 i3 read access settled i4 out clk1 x}
    (h : sm83.relation.Net.mcycle_loop.body f iter nc i b int int1 i1 clk mh i2 i3 read access
      settled i4 out clk1 = ok (.cont x)) :
    x.1.end.val - x.1.start.val < iter.end.val - iter.start.val := by
  unfold sm83.relation.Net.mcycle_loop.body at h
  obtain ⟨⟨o, it⟩, e, h⟩ := bind_eq_ok h
  rcases next_u8_cases e with rfl | hlt
  · cases Result.ok_injective h
  · have : x.1 = it := by
      cases o with
      | none => cases Result.ok_injective h
      | some phase =>
        simp only [Aeneas.Std.uncurry_apply_pair] at h
        repeat' first
          | (obtain ⟨_, -, h⟩ := bind_eq_ok h)
          | (cases Result.ok_injective h; rfl)
          | (split at h)
    rw [this]; exact hlt

/-- What an M-cycle's phases leave, the core allowed to halt. -/
def upDone {B C D E G H I J L M : Type _} :
    B × C × D × E × G × H × Bool × I × J × L × M → B × C × D × E × G × H × Bool × I × J × L × M
  | (b, c, d, e, g, h, _, i, j, l, m) => (b, c, d, e, g, h, true, i, j, l, m)

theorem phases_allow {T : Type} (f : core.ops.function.FnMut T U16 U8) (k : Nat) : ∀ {iter nc i b
    int int1 i1 clk mh i2 i3 read access settled i4 out clk1 r},
    iter.end.val - iter.start.val = k →
    sm83.relation.Net.mcycle_loop f iter nc i b int int1 i1 clk mh i2 i3 read access
      settled i4 out clk1 = ok r →
    sm83.relation.Net.mcycle_loop f iter nc i b int int1 i1 clk true i2 i3 read access
      settled i4 out clk1 = ok (upDone r) := by
  induction k using Nat.strong_induction_on with
  | _ k ih =>
    intro iter nc i b int int1 i1 clk mh i2 i3 read access settled i4 out clk1 r hk h
    unfold sm83.relation.Net.mcycle_loop at h ⊢
    rw [loop] at h ⊢
    obtain ⟨x, hx, h⟩ := bind_eq_ok h
    have hx' := phase_allow f hx
    simp only [hx', bind_ok]
    match x, hx, h with
    | .done y, _, h => cases Result.ok_injective h; rfl
    | .cont (a, b, c, d, e, f', g, h1, m, i, j, k1, l, m1, n, o, p), hx, h =>
      exact ih _ (hk ▸ phase_next f hx) rfl h

/-- An M-cycle of a core that must not halt is one of a core that may. -/
theorem mcycle_allow {T : Type} (f : core.ops.function.FnMut T U16 U8) {n n' : Net} {read : T} {a}
    (h : sm83.relation.Net.mcycle f n read = ok (a, n')) :
    sm83.relation.Net.mcycle f (allow n) read = ok (a, allow n') := by
  unfold sm83.relation.Net.mcycle at h ⊢
  obtain ⟨out, e, h⟩ := bind_eq_ok h
  simp only [e, bind_ok]
  obtain ⟨⟨nc, i, b, i1, i2, b1, b2, i3, i4, access, settled⟩, e, h⟩ := bind_eq_ok h
  have e' := phases_allow f _ rfl e
  simp only [allow, e', upDone, bind_ok]
  cases settled <;> (cases Result.ok_injective h; rfl)

/-- The M-cycles against ceres's, the same. -/
theorem follows_loop_allow {mem : sm83.claim.Recorder} {last : Usize} (k : Nat) :
    ∀ {n n' : Net} {acked : U8} {same s : Bool} {m : Usize}, last.val - m.val = k →
    sm83.claim.core_follows_from_loop n mem last acked same m = ok (s, n') →
    sm83.claim.core_follows_from_loop (allow n) mem last acked same m = ok (s, allow n') := by
  induction k using Nat.strong_induction_on with
  | _ k ih =>
    intro n n' acked same s m hk h
    unfold sm83.claim.core_follows_from_loop at h ⊢
    rw [loop] at h ⊢
    obtain ⟨x, hx, h⟩ := bind_eq_ok h
    simp only [Aeneas.Std.uncurry_apply_pair] at hx ⊢
    unfold sm83.claim.core_follows_from_loop.body at hx ⊢
    by_cases hlt : m < last
    · simp only [hlt, ↓reduceIte] at hx ⊢
      obtain ⟨byte, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      obtain ⟨i, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      obtain ⟨i1, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      obtain ⟨i2, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      obtain ⟨⟨a, n1⟩, e, hx⟩ := bind_eq_ok hx
      have e' := mcycle_allow _ e
      simp only [allow] at e'
      simp only [allow, e', bind_ok, Aeneas.Std.uncurry_apply_pair]
      obtain ⟨b, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      obtain ⟨i3, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      obtain ⟨a1, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      obtain ⟨i4, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      obtain ⟨m1, e, hx⟩ := bind_eq_ok hx; simp only [e, bind_ok]
      cases Result.ok_injective hx
      have hm : m1.val = m.val + 1 := by
        have := UScalar.add_equiv m 1#usize
        rw [e] at this; have := this.2.1; scalar_tac
      exact ih (last.val - m1.val) (by scalar_tac) rfl h
    · simp only [hlt, ↓reduceIte] at hx ⊢
      cases Result.ok_injective hx
      cases Result.ok_injective h
      simp only [bind_ok]

theorem follows_allow {n n' : Net} {mem : sm83.claim.Recorder} {m : Usize} {s : Bool}
    (h : sm83.claim.core_follows n mem m = ok (s, n')) :
    sm83.claim.core_follows (allow n) mem m = ok (s, allow n') :=
  follows_loop_allow _ rfl h

theorem follows_from_allow {n n' : Net} {mem : sm83.claim.Recorder} {first last : Usize} {s : Bool}
    (h : sm83.claim.core_follows_from n mem first last = ok (s, n')) :
    sm83.claim.core_follows_from (allow n) mem first last = ok (s, allow n') :=
  follows_loop_allow _ rfl h

/-- A core allowed to halt, forbidden and allowed again. -/
theorem allow_forbid {n : Net} {b : Bool} (h : n.may_halt = true) :
    allow { n with may_halt := b } = n := by
  cases n; simp only [allow] at h ⊢; rw [h]

/-- A core where an M-cycle ended may halt. -/
theorem core_ready_may_halt {n : Net} {ie line : U8}
    (h : sm83.claim.core_ready n ie line = ok true) : n.may_halt = true := by
  unfold sm83.claim.core_ready at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  have h := Result.ok_injective h
  simp only [Bool.and_eq_true] at h
  exact h.1.2

theorem ready_may_halt {n : Net} {cpu : sm83.Sm83} {ie line : U8}
    (h : sm83.claim.ready n cpu ie line = ok true) : n.may_halt = true := by
  unfold sm83.claim.ready at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, h1, h⟩ := bind_eq_ok h
  have h := Result.ok_injective h
  simp only [Bool.and_eq_true] at h
  exact core_ready_may_halt (h.2 ▸ h1)

theorem enters_may_halt {n : Net} {cpu : sm83.Sm83} {ie line : U8}
    (h : sm83.claim.enters n cpu ie line = ok true) : n.may_halt = true := by
  unfold sm83.claim.enters at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, h1, h⟩ := bind_eq_ok h
  have h := Result.ok_injective h
  simp only [Bool.and_eq_true] at h
  exact core_ready_may_halt (h.2 ▸ h1)

end ceres_core.may_halt
