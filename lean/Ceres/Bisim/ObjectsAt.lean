import Ceres.Bisim.Unbind
import Ceres.Gen.Funs
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# The objects at one X, for the objects at each

Mode 3's relation holds the netlist's sprite store against ceres's objects
at each X either has one at (`objects_agree`): 21 counts on each side, before
the dot and after, most of what the dot's harnesses cost. They take one X,
any, instead (`objects_agree_at`). Here is why that is enough
(`objects_agree_iff`): where neither side has an object, both count none, so
`objects_agree` holds if and only if `objects_agree_at` does at every X.
-/

namespace ceres_core.objects_at

open ppu.display.background.relation
open ppu.display.background.relation.objects
open ppu.display.background.relation.ghost
open ceres_netlist.render_edge

theorem usize_succ (s : Usize) (h : s.val < 10) :
    ∃ s1, s + 1#usize = ok s1 ∧ s1.val = s.val + 1 := by
  have := Usize.add_spec (x := s) (y := 1#usize) (by scalar_tac)
  cases hs : s + 1#usize <;> simp_all

theorem u8_succ (n : U8) (h : n.val < 100) :
    ∃ n1, n + 1#u8 = ok n1 ∧ n1.val = n.val + 1 := by
  have := U8.add_spec (x := n) (y := 1#u8) (by scalar_tac)
  cases hs : n + 1#u8 <;> simp_all

/-! ### A loop that asks for each of ten -/

/-- `ok &= f(i)`, for `i` to ten. -/
def allBody (f : Usize → Result Bool) : Bool × Usize → Result (ControlFlow (Bool × Usize) Bool) :=
  fun (b, i) =>
    if i < 10#usize then do
      let c ← f i
      let i1 ← i + 1#usize
      ok (.cont (b && c, i1))
    else ok (.done b)

theorem all_loop (f : Usize → Result Bool) (k : Nat) : ∀ (b : Bool) (i : Usize), 10 - i.val = k →
    (loop (allBody f) (b, i) = ok true ↔
      b = true ∧ ∀ j : Usize, i.val ≤ j.val → j.val < 10 → f j = ok true) := by
  induction k with
  | zero =>
    intro b i hk
    rw [loop]
    have : ¬ i < 10#usize := by scalar_tac
    simp only [allBody, this, ↓reduceIte, bind_ok, Result.ok.injEq]
    constructor
    · exact fun h => ⟨h, fun j h1 h2 => by omega⟩
    · exact fun h => h.1
  | succ k ih =>
    intro b i hk
    rw [loop]
    have hi : i < 10#usize := by scalar_tac
    obtain ⟨i1, h1, hv⟩ := usize_succ i (by scalar_tac)
    simp only [allBody, hi, ↓reduceIte, h1]
    have split : (∀ j : Usize, i.val ≤ j.val → j.val < 10 → f j = ok true) ↔
        f i = ok true ∧ ∀ j : Usize, i1.val ≤ j.val → j.val < 10 → f j = ok true := by
      constructor
      · exact fun h => ⟨h i le_rfl (by scalar_tac), fun j h2 h3 => h j (by omega) h3⟩
      · rintro ⟨h, h'⟩ j h2 h3
        by_cases e : j.val = i.val
        · have : j = i := by scalar_tac
          rw [this]; exact h
        · exact h' j (by omega) h3
    rw [split]
    cases hf : f i with
    | ret c =>
      change _ = _ ↔ _ ∧ ok c = ok true ∧ _
      simp only [bind_ok, Result.ok.injEq]
      have := ih (b && c) i1 (by omega)
      rw [this, Bool.and_eq_true, and_assoc]
    | _ => simp

/-! ### A loop that counts among ten -/

/-- `if hit(i) { n += 1 }`, for `i` to ten. -/
def countBody (hit : Usize → Result Bool) :
    U8 × Usize → Result (ControlFlow (U8 × Usize) U8) :=
  fun (n, i) =>
    if i < 10#usize then do
      let h ← hit i
      let n1 ← if h then n + 1#u8 else ok n
      let i1 ← i + 1#usize
      ok (.cont (n1, i1))
    else ok (.done n)

/-- It ends, and counts none where none is hit. -/
theorem count_loop (hit : Usize → Result Bool)
    (total : ∀ i : Usize, i.val < 10 → ∃ b, hit i = ok b) (k : Nat) :
    ∀ (n : U8) (i : Usize), 10 - i.val = k → n.val ≤ i.val + 1 → i.val ≤ 10 →
      ∃ r, loop (countBody hit) (n, i) = ok r ∧
        ((∀ j : Usize, i.val ≤ j.val → j.val < 10 → hit j = ok false) → r = n) := by
  induction k with
  | zero =>
    intro n i hk _ _
    rw [loop]
    have : ¬ i < 10#usize := by scalar_tac
    simp only [countBody, this, ↓reduceIte, bind_ok]
    exact ⟨n, rfl, fun _ => rfl⟩
  | succ k ih =>
    intro n i hk hn hl
    rw [loop]
    have hi : i < 10#usize := by scalar_tac
    obtain ⟨i1, h1, hv⟩ := usize_succ i (by scalar_tac)
    obtain ⟨b, hb⟩ := total i (by scalar_tac)
    simp only [countBody, hi, ↓reduceIte, h1, hb, bind_ok]
    cases b
    · obtain ⟨r, hr, hz⟩ := ih n i1 (by omega) (by omega) (by omega)
      refine ⟨r, by simpa [countBody] using hr, fun h => hz fun j h2 h3 => h j (by omega) h3⟩
    · obtain ⟨n1, hn1, hv1⟩ := u8_succ n (by omega)
      obtain ⟨r, hr, -⟩ := ih n1 i1 (by omega) (by omega) (by omega)
      refine ⟨r, by simpa [countBody, hn1] using hr, fun h => ?_⟩
      have := h i le_rfl (by scalar_tac)
      rw [hb] at this
      simp at this

/-! ### The two sides' counts -/

theorem index_ok {α : Type} (a : Array α 10#usize) (i : Usize) (h : i.val < 10) :
    ∃ x, Array.index_usize a i = ok x := by
  have := Array.index_usize_spec a i (by scalar_tac)
  cases hx : Array.index_usize a i <;> simp_all

theorem net_object_ok (net : NetPipeline) (i : Usize) (h : i.val < 10) :
    ∃ b, net_object net i = ok b := by
  obtain ⟨x, hx⟩ := index_ok net.xs i h
  have : ∃ y, 1#u16 <<< i = ok y := by
    have := U16.ShiftLeft_spec (x := 1#u16) (y := i) (by scalar_tac)
    cases hy : 1#u16 <<< i <;> simp_all
  obtain ⟨y, hy⟩ := this
  exact ⟨_, by simp only [net_object, hx, hy, lift, bind_ok]; rfl⟩

/-- The netlist's slot `i` has an object at `x`. -/
def netHit (net : NetPipeline) (x : U8) (i : Usize) : Result Bool := do
  let b ← net_object net i
  let y ← Array.index_usize net.xs i
  ok (b && decide (y = x))

/-- Ceres's object `i` is left, at `x`. -/
def cerHit (objs : ppu.display.objects.ObjectSearch) (x : U8) (i : Usize) : Result Bool :=
  if i < objs.count then do
    let e ← Array.index_usize objs.entries i
    ok (decide (e.x = x))
  else ok false

theorem net_count (net : NetPipeline) (x : U8) :
    ∃ r, net_objects_at net x = ok r ∧
      ((∀ i : Usize, i.val < 10 → netHit net x i = ok false) → r = 0#u8) := by
  have total : ∀ i : Usize, i.val < 10 → ∃ b, netHit net x i = ok b := by
    intro i h
    obtain ⟨b, hb⟩ := net_object_ok net i h
    obtain ⟨y, hy⟩ := index_ok net.xs i h
    exact ⟨_, by simp only [netHit, hb, hy, bind_ok]; rfl⟩
  obtain ⟨r, hr, hz⟩ := count_loop (netHit net x) total 10 0#u8 0#usize (by simp) (by simp) (by simp)
  refine ⟨r, ?_, fun h => hz fun j _ h2 => h j h2⟩
  rw [← hr]
  unfold net_objects_at net_objects_at_loop
  congr 1
  funext ⟨n, i⟩
  simp only [net_objects_at_loop.body, countBody, SLOTS]
  split
  · next h =>
    obtain ⟨b, hb⟩ := net_object_ok net i (by scalar_tac)
    obtain ⟨y, hy⟩ := index_ok net.xs i (by scalar_tac)
    simp only [netHit, hb, hy, bind_ok]
  · rfl

theorem cer_count (l : Mode3Loop) (net : NetPipeline) (g : Ghost) (x : U8) :
    ∃ r, objects_at l net g x = ok r ∧
      ((∀ i : Usize, i.val < 10 → cerHit l.mode3.run.objs x i = ok false) →
        (g.since_push = 0#u8 ∧ x = net.px → False) → r = 0#u8) := by
  have total : ∀ i : Usize, i.val < 10 → ∃ b, cerHit l.mode3.run.objs x i = ok b := by
    intro i h
    obtain ⟨y, hy⟩ := index_ok l.mode3.run.objs.entries i h
    unfold cerHit
    split
    · exact ⟨_, by simp only [hy, bind_ok]; rfl⟩
    · exact ⟨_, rfl⟩
  have h1 : (core.convert.num.FromU8Bool.from ((g.since_push = 0#u8) && (x = net.px))).val ≤ 1 := by
    cases (decide (g.since_push = 0#u8) && decide (x = net.px)) <;>
      simp [core.convert.num.FromU8Bool.from]
  obtain ⟨r, hr, hz⟩ := count_loop (cerHit l.mode3.run.objs x) total 10
    (core.convert.num.FromU8Bool.from ((g.since_push = 0#u8) && (x = net.px))) 0#usize
    (by simp) (by simpa using h1) (by simp)
  refine ⟨r, ?_, fun h hp => ?_⟩
  · rw [← hr]
    unfold objects_at objects_at_loop
    simp only [lift, bind_ok]
    congr 1
    funext ⟨n, i⟩
    simp only [objects_at_loop.body, countBody, MAX_OBJECTS]
    split
    · next h =>
      obtain ⟨y, hy⟩ := index_ok l.mode3.run.objs.entries i (by scalar_tac)
      unfold cerHit
      split <;> simp [hy]
    · rfl
  · rw [hz fun j _ h2 => h j h2]
    have : (decide (g.since_push = 0#u8) && decide (x = net.px)) = false := by
      simpa using hp
    rw [this]; rfl

theorem same_at_ok (l : Mode3Loop) (net : NetPipeline) (g : Ghost) (x : U8) :
    ∃ b, same_at l net g x = ok b := by
  obtain ⟨r, hr, -⟩ := net_count net x
  obtain ⟨r', hr', -⟩ := cer_count l net g x
  exact ⟨_, by simp only [same_at, hr, hr', bind_ok]; rfl⟩

/-- Where neither side has an object, both count none. -/
theorem same_at_none {l : Mode3Loop} {net : NetPipeline} {g : Ghost} {x : U8}
    (hn : ∀ i : Usize, i.val < 10 → netHit net x i ≠ ok true)
    (hc : ∀ i : Usize, i.val < 10 → cerHit l.mode3.run.objs x i ≠ ok true)
    (hp : ¬ (g.since_push = 0#u8 ∧ x = net.px)) : same_at l net g x = ok true := by
  obtain ⟨r, hr, hz⟩ := net_count net x
  obtain ⟨r', hr', hz'⟩ := cer_count l net g x
  have e : r = 0#u8 := hz fun i h => by
    obtain ⟨b, hb⟩ := net_object_ok net i h
    obtain ⟨y, hy⟩ := index_ok net.xs i h
    have := hn i h
    simp only [netHit, hb, hy, bind_ok, ne_eq, Result.ok.injEq, Bool.not_eq_true] at this ⊢
    exact this
  have e' : r' = 0#u8 := hz' (fun i h => by
    obtain ⟨y, hy⟩ := index_ok l.mode3.run.objs.entries i h
    have := hc i h
    unfold cerHit at this ⊢
    split at this <;> simp_all) hp
  simp [same_at, hr, hr', e, e']

/-! ### `objects_agree`, X by X -/

/-- The first X compared is always one (`compared_from`). -/
theorem compared_from_ok (l : Mode3Loop) : ∃ r, compared_from l = ok r := by
  unfold compared_from ppu.display.background.Background.object_match_x
  simp only [lift, bind_ok]
  split
  · exact ⟨_, rfl⟩
  · split <;> exact ⟨_, rfl⟩

/-- A slot's objects agree, if its X is compared. -/
def slotFrom (l : Mode3Loop) (net : NetPipeline) (g : Ghost) (r : U8) (i : Usize) :
    Result Bool := do
  let y ← Array.index_usize net.xs i
  let b ← slot_agrees l net g i
  ok (decide (y < r) || b)

/-- One of ceres's objects agrees, if its X is compared. -/
def objectFrom (l : Mode3Loop) (net : NetPipeline) (g : Ghost) (r : U8) (i : Usize) :
    Result Bool := do
  let e ← Array.index_usize l.mode3.run.objs.entries i
  let b ← object_agrees l net g i
  ok (decide (e.x < r) || b)

theorem objects_agree_eq (l : Mode3Loop) (net : NetPipeline) (g : Ghost) :
    objects_agree l net g = (do
        let r ← compared_from l
        let b ← same_at l net g net.px
        let b1 ← loop (allBody (slotFrom l net g r))
          (g.since_push != 0#u8 || decide (net.px < r) || b, 0#usize)
        loop (allBody (objectFrom l net g r)) (b1, 0#usize)) := by
  have e : ∀ r, allBody (slotFrom l net g r) = fun (b, i) =>
      if i < 10#usize then do
        let y ← Array.index_usize net.xs i
        let c ← slot_agrees l net g i
        let i1 ← i + 1#usize
        ok (.cont (b && (decide (y < r) || c), i1))
      else ok (.done b) := by
    intro r; funext ⟨b, i⟩
    simp only [allBody, slotFrom, Bind.bind, Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok]
  have e' : ∀ r, allBody (objectFrom l net g r) = fun (b, i) =>
      if i < 10#usize then do
        let y ← Array.index_usize l.mode3.run.objs.entries i
        let c ← object_agrees l net g i
        let i1 ← i + 1#usize
        ok (.cont (b && (decide (y.x < r) || c), i1))
      else ok (.done b) := by
    intro r; funext ⟨b, i⟩
    simp only [allBody, objectFrom, Bind.bind, Aeneas.Std.bind_assoc, Aeneas.Std.bind_ok]
  simp only [e, e']
  unfold objects_agree objects_agree_loop0 objects_agree_loop1
  unfold objects_agree_loop0.body objects_agree_loop1.body
  simp only [SLOTS, MAX_OBJECTS]

/-- `objects_agree` holds if and only if `objects_agree_at` does at every X. -/
theorem objects_agree_iff (l : Mode3Loop) (net : NetPipeline) (g : Ghost) :
    objects_agree l net g = ok true ↔ ∀ x, objects_agree_at l net g x = ok true := by
  rw [objects_agree_eq]
  obtain ⟨r, hr⟩ := compared_from_ok l
  obtain ⟨b, hb⟩ := same_at_ok l net g net.px
  simp only [hr, hb, bind_ok]
  constructor
  · intro h x
    obtain ⟨b1, h1, h2⟩ := bind_eq_ok h
    rw [all_loop _ 10 _ _ (by simp)] at h2
    obtain ⟨rfl, h2⟩ := h2
    rw [all_loop _ 10 _ _ (by simp)] at h1
    obtain ⟨h0, h1⟩ := h1
    unfold objects_agree_at
    simp only [hr, bind_ok]
    split
    swap
    · rfl
    next hx =>
    simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at hx
    obtain ⟨hx, hge⟩ := hx
    have hlt : ¬ x < r := by scalar_tac
    by_cases hp : g.since_push = 0#u8 ∧ x = net.px
    · obtain ⟨hs, rfl⟩ := hp
      simp only [hs, bne_self_eq_false, Bool.false_or, hlt, decide_false] at h0
      rw [hb, h0]
    have hx : x ≤ LAST_OBJECT_X := hx.resolve_right hp
    by_cases hn : ∃ i : Usize, i.val < 10 ∧ netHit net x i = ok true
    · obtain ⟨i, hi, hn⟩ := hn
      have k := h1 i (by simp) hi
      obtain ⟨c, hc⟩ := net_object_ok net i hi
      obtain ⟨y, hy⟩ := index_ok net.xs i hi
      simp only [netHit, hc, hy, bind_ok, Result.ok.injEq, Bool.and_eq_true,
        decide_eq_true_eq] at hn
      obtain ⟨rfl, rfl⟩ := hn
      obtain ⟨d, hd⟩ := same_at_ok l net g y
      simpa only [slotFrom, slot_agrees, hc, hy, hd, bind_ok, ↓reduceIte, hlt, decide_false,
        Bool.false_or] using k
    by_cases hc : ∃ i : Usize, i.val < 10 ∧ cerHit l.mode3.run.objs x i = ok true
    · obtain ⟨i, hi, hc⟩ := hc
      have k := h2 i (by simp) hi
      obtain ⟨e, he⟩ := index_ok l.mode3.run.objs.entries i hi
      unfold cerHit at hc
      split at hc
      · next hl =>
        simp only [he, bind_ok, Result.ok.injEq, decide_eq_true_eq] at hc
        subst hc
        obtain ⟨d, hd⟩ := same_at_ok l net g e.x
        simpa only [objectFrom, object_agrees, hl, he, hx, hd, bind_ok, ↓reduceIte, hlt,
          decide_false, Bool.false_or] using k
      · simp at hc
    exact same_at_none (fun i hi h => hn ⟨i, hi, h⟩) (fun i hi h => hc ⟨i, hi, h⟩) hp
  · intro h
    have near : ∀ x, x ≤ LAST_OBJECT_X → ¬ x < r → same_at l net g x = ok true := by
      intro x hx hge
      have hge : x ≥ r := by scalar_tac
      simpa only [objects_agree_at, hr, bind_ok, hx, hge, decide_true, Bool.true_or, Bool.and_self,
        ↓reduceIte] using h x
    have h1 : loop (allBody (slotFrom l net g r))
        (g.since_push != 0#u8 || decide (net.px < r) || b, 0#usize) = ok true := by
      rw [all_loop _ 10 _ _ (by simp)]
      constructor
      · by_cases hs : g.since_push = 0#u8
        · by_cases hlt : net.px < r
          · simp [hlt]
          · have hge : net.px ≥ r := by scalar_tac
            have := h net.px
            simp only [objects_agree_at, hr, hs, hb, hge, bind_ok, decide_true, Bool.and_self,
              Bool.or_true, ↓reduceIte, Result.ok.injEq] at this
            simp [this]
        · simp [hs]
      · intro i _ hi
        obtain ⟨c, hc⟩ := net_object_ok net i hi
        obtain ⟨y, hy⟩ := index_ok net.xs i hi
        obtain ⟨d, hd⟩ := same_at_ok l net g y
        simp only [slotFrom, slot_agrees, hc, hy, bind_ok]
        by_cases hlt : y < r
        · cases c <;> simp [hd, hlt]
        cases c
        · simp
        have hle : y ≤ LAST_OBJECT_X := by
          unfold net_object at hc
          obtain ⟨_, -, hc⟩ := bind_eq_ok hc
          obtain ⟨_, -, hc⟩ := bind_eq_ok hc
          rw [hy, bind_ok, Result.ok.injEq] at hc
          simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
          exact hc.2
        simp [near y hle hlt]
    rw [h1, bind_ok, all_loop _ 10 _ _ (by simp)]
    refine ⟨rfl, fun i _ hi => ?_⟩
    obtain ⟨e, he⟩ := index_ok l.mode3.run.objs.entries i hi
    obtain ⟨d, hd⟩ := same_at_ok l net g e.x
    simp only [objectFrom, object_agrees, he, bind_ok]
    by_cases hlt : e.x < r
    · split
      · split <;> simp [hd, hlt]
      · simp
    · split
      · split
        · next hx => simp [near _ hx hlt]
        · simp
      · simp

end ceres_core.objects_at
