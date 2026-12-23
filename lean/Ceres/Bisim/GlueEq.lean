import Ceres.Gen.Funs
import Ceres.Bisim.Compose
open Aeneas Aeneas.Std Result

/-!
# The glue's comparisons are equality

The glue (`ceres-core/src/ppu/display/glue/mod.rs`) compares the loop
the PPU holds with the loop's own, field by field (`same`, its
`same_pace`, `same_window`, `same_search`, and the derived `PartialEq`s
under them): each holds only of equal values, so what Kani's claims
compare as `same … = ok true` is equality in Lean.
-/

namespace ceres_core.glue

open ceres_core.bisim (bind_eq_ok)

/-- A derived `ne`, `eq`'s negation: false only where `eq` holds. -/
theorem ne_default_false {T : Type} {eq : T → T → Result Bool} {x y : T}
    (h : core.cmp.PartialEq.ne.default eq x y = ok false) : eq x y = ok true := by
  unfold core.cmp.PartialEq.ne.default at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b <;> simp_all [Result.ok.injEq]

/-- Two lists, elementwise not unequal (`ne` false), are equal. -/
theorem allM_zip_eq {T : Type} {ne : T → T → Result Bool}
    (hne : ∀ x y, ne x y = ok false → x = y) :
    ∀ (l m : List T), l.length = m.length →
      List.allM (fun (p : T × T) => do let b ← ne p.1 p.2; ok (decide ¬ b = true))
        (List.zip l m) = ok true → l = m
  | [], [], _, _ => rfl
  | [], _ :: _, hl, _ => by simp at hl
  | _ :: _, [], hl, _ => by simp at hl
  | x :: l, y :: m, hl, h => by
    simp only [List.zip_cons_cons, List.allM_cons] at h
    obtain ⟨c, hc, h⟩ := bind_eq_ok h
    obtain ⟨b, hb, hc'⟩ := bind_eq_ok hc
    cases Result.ok_injective hc'
    cases b
    · rw [hne x y hb]
      simp at h
      exact congrArg _ (allM_zip_eq hne l m (by simpa using hl) h)
    · simp at h
      exact absurd (Result.ok_injective (h : ok false = ok true)) (by decide)

/-- Arrays elementwise not unequal are equal. -/
theorem array_eq {T : Type} {N : Usize} {inst : core.cmp.PartialEq T T}
    (hne : ∀ x y, inst.ne x y = ok false → x = y) {a b : Array T N}
    (h : core.array.equality.PartialEqArray.eq inst a b = ok true) : a = b := by
  unfold core.array.equality.PartialEqArray.eq at h
  split at h
  · apply Std.Array.ext
    exact allM_zip_eq hne a.val b.val (by simp_all) h
  · simp at h

/-- U8's `ne` is false only on equal bytes. -/
theorem u8_ne {x y : U8} (h : core.cmp.PartialEqU8.ne x y = ok false) : x = y := by
  simp [liftFun2, Result.ok.injEq] at h
  exact UScalar.eq_of_val_eq h

/-- A derived `ne` (`trait_default`) is false only where its `eq` holds. -/
theorem trait_ne {T : Type} {inst : core.cmp.PartialEq T T} {x y : T}
    (h : core.cmp.PartialEq.ne.trait_default inst x y = ok false) : inst.eq x y = ok true :=
  ne_default_false h

/-- The states' discriminants tell them apart. -/
theorem state_eq {a b : ppu.display.state.State}
    (h : ppu.display.state.State.Insts.CoreCmpPartialEqState.eq a b = ok true) :
    a = b := by
  unfold ppu.display.state.State.Insts.CoreCmpPartialEqState.eq at h
  simp only [Result.ok.injEq, decide_eq_true_eq] at h
  cases a <;> cases b <;> first | rfl | (simp [ppu.display.state.State.read_discriminant] at h)

/-- The fetcher's steps' discriminants tell them apart. -/
theorem step_eq {a b : ppu.display.fetcher.FetcherStep}
    (h : ppu.display.fetcher.FetcherStep.Insts.CoreCmpPartialEqFetcherStep.eq a b = ok true) :
    a = b := by
  unfold ppu.display.fetcher.FetcherStep.Insts.CoreCmpPartialEqFetcherStep.eq at h
  simp only [Result.ok.injEq, decide_eq_true_eq] at h
  cases a <;> cases b <;> first | rfl | (simp [ppu.display.fetcher.FetcherStep.read_discriminant] at h)

theorem item_eq {a b : ppu.display.fifo.Item}
    (h : ppu.display.fifo.Item.Insts.CoreCmpPartialEqItem.eq a b = ok true) : a = b := by
  unfold ppu.display.fifo.Item.Insts.CoreCmpPartialEqItem.eq at h
  cases a; cases b
  split_ifs at h <;> simp_all [Result.ok.injEq]

theorem entry_eq {a b : ppu.display.objects.Entry}
    (h : ppu.display.objects.Entry.Insts.CoreCmpPartialEqEntry.eq a b = ok true) : a = b := by
  unfold ppu.display.objects.Entry.Insts.CoreCmpPartialEqEntry.eq at h
  cases a; cases b
  split_ifs at h <;> simp_all [Result.ok.injEq]

theorem size_change_eq {a b : ppu.display.objects.SizeChange}
    (h : ppu.display.objects.SizeChange.Insts.CoreCmpPartialEqSizeChange.eq a b = ok true) :
    a = b := by
  unfold ppu.display.objects.SizeChange.Insts.CoreCmpPartialEqSizeChange.eq at h
  cases a; cases b
  split_ifs at h <;> simp_all [Result.ok.injEq]

theorem fifo_eq {a b : ppu.display.fifo.Fifo}
    (h : ppu.display.fifo.Fifo.Insts.CoreCmpPartialEqFifo.eq a b = ok true) : a = b := by
  unfold ppu.display.fifo.Fifo.Insts.CoreCmpPartialEqFifo.eq at h
  cases a; cases b
  split_ifs at h
  · have := array_eq
      (fun x y hx => item_eq (ne_default_false (eq := ppu.display.fifo.Item.Insts.CoreCmpPartialEqItem.eq) hx)) h
    simp_all
  all_goals simp_all [Result.ok.injEq]

/-- `bind_eq_ok` both ways, for `simp`. -/
theorem bind_ok_iff {α β} {x : Result α} {f : α → Result β} {v : β} :
    (x >>= f) = ok v ↔ ∃ y, x = ok y ∧ f y = ok v :=
  ⟨bind_eq_ok, fun ⟨y, hx, hf⟩ => by rw [hx]; simpa using hf⟩

theorem fetcher_eq {a b : ppu.display.fetcher.Fetcher}
    (h : ppu.display.fetcher.Fetcher.Insts.CoreCmpPartialEqFetcher.eq a b = ok true) : a = b := by
  unfold ppu.display.fetcher.Fetcher.Insts.CoreCmpPartialEqFetcher.eq at h
  cases a; cases b
  split_ifs at h
  · have := array_eq (fun x y hx => u8_ne hx) h
    simp_all
  all_goals simp_all [Result.ok.injEq]

theorem background_eq {a b : ppu.display.background.Background}
    (h : ppu.display.background.Background.Insts.CoreCmpPartialEqBackground.eq a b = ok true) :
    a = b := by
  unfold ppu.display.background.Background.Insts.CoreCmpPartialEqBackground.eq at h
  cases a; cases b
  split_ifs at h
  · obtain ⟨c, hc, h⟩ := bind_eq_ok h
    cases c
    · simp [Result.ok.injEq] at h
    · have := fifo_eq hc
      have := step_eq h
      simp_all
  all_goals simp_all [Result.ok.injEq]

theorem same_search_eq {a b : ppu.display.objects.ObjectSearch}
    (h : ppu.display.glue.same_search a b = ok true) : a = b := by
  unfold ppu.display.glue.same_search at h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨hc, hf⟩, rfl⟩ := h
  have he := array_eq (fun x y hx => entry_eq
    (ne_default_false (eq := ppu.display.objects.Entry.Insts.CoreCmpPartialEqEntry.eq) hx)) hb1
  cases a; cases b; simp_all

theorem same_window_eq {a b : ppu.display.window.Window}
    (h : ppu.display.glue.same_window a b = ok true) : a = b := by
  unfold ppu.display.glue.same_window at h
  obtain ⟨sv, hsv, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨h, rfl⟩ := h
  have hs : a.saved = b.saved := by
    revert hsv
    rcases a.saved with _ | ⟨f1, s1, g1⟩ <;> rcases b.saved with _ | ⟨f2, s2, g2⟩ <;>
      simp [Result.ok.injEq]
    intro hsv
    obtain ⟨c1, h1, hsv⟩ := bind_eq_ok hsv
    obtain ⟨c2, h2, hsv⟩ := bind_eq_ok hsv
    obtain ⟨c3, h3, hsv⟩ := bind_eq_ok hsv
    simp only [Result.ok.injEq, Bool.and_eq_true] at hsv
    obtain ⟨⟨rfl, rfl⟩, rfl⟩ := hsv
    exact ⟨fifo_eq h1, step_eq h2, fetcher_eq h3⟩
  cases a; cases b; simp_all

theorem same_pace_eq {a b : ppu.display.Pace}
    (h : ppu.display.glue.same_pace a b = ok true) : a = b := by
  unfold ppu.display.glue.same_pace at h
  obtain ⟨sc, hsc, h⟩ := bind_eq_ok h
  obtain ⟨b1, h1, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨rfl, hw⟩, hc⟩, hi⟩, rfl⟩ := h
  have := state_eq h1
  have hz : a.size_change = b.size_change := by
    revert hsc
    cases a.size_change <;> cases b.size_change <;> simp [Result.ok.injEq]
    exact size_change_eq
  cases a; cases b; simp_all

theorem same_mode3_eq {a b : ppu.display.Mode3}
    (h : ppu.display.glue.same_mode3 a b = ok true) : a = b := by
  unfold ppu.display.glue.same_mode3 at h
  obtain ⟨b1, h1, h⟩ := bind_eq_ok h
  obtain ⟨b2, h2, h⟩ := bind_eq_ok h
  obtain ⟨b3, h3, h⟩ := bind_eq_ok h
  obtain ⟨b4, h4, h⟩ := bind_eq_ok h
  obtain ⟨b5, h5, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨rfl, rfl⟩, hf⟩, ho⟩, hj⟩, ht⟩, rfl⟩, ⟨rfl, rfl⟩, hw⟩ := h
  have := fetcher_eq h1
  have := state_eq h2
  have := background_eq h3
  have := same_search_eq h4
  have := same_window_eq h5
  obtain ⟨ra, fa, sa, wa⟩ := a
  obtain ⟨rb, fb, sb, wb⟩ := b
  cases ra; cases rb; simp_all

theorem same_writes_eq {a b : ppu.display.Mode3Writes}
    (h : ppu.display.glue.same_writes a b = ok true) : a = b := by
  unfold ppu.display.glue.same_writes at h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  cases a; cases b; simp_all

/-- What `same` compares is the whole loop: `same a b` holds only of `a = b`. -/
theorem same_eq {a b : ppu.display.background.relation.Mode3Loop}
    (h : ppu.display.glue.same a b = ok true) : a = b := by
  unfold ppu.display.glue.same at h
  obtain ⟨b1, h1, h⟩ := bind_eq_ok h
  obtain ⟨b2, h2, h⟩ := bind_eq_ok h
  obtain ⟨b3, h3, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨rfl, rfl⟩, hm⟩, ho⟩, hw⟩, hx⟩, hy⟩, rfl⟩ := h
  have := same_pace_eq h1
  have := same_mode3_eq h2
  have := same_writes_eq h3
  cases a; cases b; simp_all

theorem same_registers_eq {a b : ppu.display.glue.Registers}
    (h : ppu.display.glue.same_registers a b = ok true) : a = b := by
  unfold ppu.display.glue.same_registers at h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  cases a; cases b; simp_all

end ceres_core.glue
