import Ceres.Bisim.LineDotDma
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# The two ghosts of the scan's latched X

Kani's ghost claims beside an OAM DMA (`ghosts_window_agree`,
`ghosts_lead_in_agree`, `ghosts_tail_agree`) compare the netlist's ghost of
the X its reads latched with ceres's on the sprites read so far
(`ghosts_alike`). `ghosts_alike_iff` says what that is: alike entry by
entry on sprites 0 to `last`.
-/

namespace ceres_core.rest
open ppu.display.objects.relation

/-- The two ghosts alike on sprites 0 to `last`. -/
def GhostsAlike (a b : Std.Array U8 40#usize) (last : Nat) : Prop :=
  ∀ m, m < 40 → m ≤ last → a.val[m]! = b.val[m]!

theorem ghosts_alike_loop_step a b last ok1 k :
    ghosts_alike_loop a b last ok1 k =
      Std.bind (ghosts_alike_loop.body a b last ok1 k) fun r =>
        match r with
        | .cont (b', s) => ghosts_alike_loop a b last b' s
        | .done y => ok y := by
  unfold ghosts_alike_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨b', s⟩ | y <;> rfl

/-- The loop from `k`: it decides, and says true exactly where it started
true and the ghosts are alike on the sprites from `k` to `last`. -/
theorem ghosts_alike_loop_iff (a b : Std.Array U8 40#usize) (last : U8) (ok1 : Bool)
    (k : Usize) (hk : k.val ≤ 40) :
    ghosts_alike_loop a b last ok1 k =
      ok (decide (ok1 = true ∧ ∀ m, k.val ≤ m → m < 40 → m ≤ last.val → a.val[m]! = b.val[m]!)) := by
  rw [ghosts_alike_loop_step]
  unfold ghosts_alike_loop.body
  split
  · rename_i hlt
    have hlt' : k.val < 40 := by simpa using hlt
    obtain ⟨x, hx, hxv⟩ := ceres_core.scan.spec_ok_exists
      (Array.index_usize_spec a k (by simp; omega))
    obtain ⟨y, hy, hyv⟩ := ceres_core.scan.spec_ok_exists
      (Array.index_usize_spec b k (by simp; omega))
    obtain ⟨k1, hk1, hk1v⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.add_spec (x := k) (y := 1#usize) (by scalar_tac))
    simp only [lift, hx, hy, hk1, bind_ok]
    have hla : k.val < a.val.length := by simp; omega
    have hlb : k.val < b.val.length := by simp; omega
    have hv : k1.val = k.val + 1 := by simpa using hk1v
    rw [ghosts_alike_loop_iff a b last _ k1 (by omega)]
    congr 1
    have hc : (UScalar.cast UScalarTy.Usize last).val = last.val := by
      have := UScalar.cast_val_mod_pow_greater_numBits_eq .Usize last (by
        simp [UScalarTy.numBits])
      simpa using this
    simp only [hv, hxv, hyv, decide_eq_decide, Bool.and_eq_true, Bool.or_eq_true,
      decide_eq_true_eq, gt_iff_lt, UScalar.lt_equiv, hc]
    constructor
    · rintro ⟨⟨ho, hm⟩, hrest⟩
      refine ⟨ho, fun m hkm hm40 hml => ?_⟩
      rcases Nat.lt_or_eq_of_le hkm with h | rfl
      · exact hrest m (by omega) hm40 hml
      · rcases hm with h | h
        · omega
        · rw [getElem!_pos a.val k.val hla, getElem!_pos b.val k.val hlb]; exact h
    · rintro ⟨ho, hall⟩
      refine ⟨⟨ho, ?_⟩, fun m hkm hm40 hml => hall m (by omega) hm40 hml⟩
      by_cases hl : last.val < k.val
      · exact Or.inl hl
      · right
        have := hall k.val le_rfl hlt' (by omega)
        rwa [getElem!_pos a.val k.val hla, getElem!_pos b.val k.val hlb] at this
  · rename_i hge
    have h40 : k.val = 40 := by simp at hge; omega
    simp only [bind_ok]
    congr 1
    cases ok1
    · simp
    · simp only [true_and, Result.ok.injEq]
      exact (decide_eq_true (fun m hkm hm40 _ => absurd hm40 (by omega))).symm
termination_by 40 - k.val
decreasing_by scalar_tac

/-- `ghosts_alike`: the ghosts alike on sprites 0 to `last`. -/
theorem ghosts_alike_iff (a b : Std.Array U8 40#usize) (last : U8) :
    ghosts_alike a b last = ok true ↔ GhostsAlike a b last.val := by
  unfold ghosts_alike
  rw [ghosts_alike_loop_iff a b last true 0#usize (by simp)]
  simp only [Result.ok.injEq, true_and, decide_eq_true_eq, GhostsAlike]
  exact ⟨fun h m hm hl => h m (by simp) hm hl, fun h m _ hm hl => h m hm hl⟩

end ceres_core.rest
