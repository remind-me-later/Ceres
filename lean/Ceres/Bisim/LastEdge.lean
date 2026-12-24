import Ceres.Bisim.Periph
import Ceres.Bisim.MayHalt

/-!
# The CPU reads before the M-cycle's last edge

What the netlist's M-cycle blocks give the CPU does not depend on whether mode 3
ends at the M-cycle's last edge, nor on the STAT line's rise there: the same
reads, and the same IF as H ends (`perN_last`). Kani proves the same of the two
blocks, on both sides, from the states related (`reads-before-the-last-dot`);
here it is of any state of the netlist's, for the closed machine's probe
(`next-access-from-reads`).
-/

open Aeneas Aeneas.Std Result
namespace ceres_core.bisim

/-- Alike but in the M-cycle's last edge. -/
def ToLast {α : Type} (a b : Std.Array α 8#usize) : Prop := a.val.take 7 = b.val.take 7

theorem ToLast.index {α : Type} {a b : Std.Array α 8#usize} (h : ToLast a b) {i : Usize}
    (hi : i.val < 7) : Array.index_usize a i = Array.index_usize b i := by
  have e : a.val[i.val]? = b.val[i.val]? := by
    rw [← List.getElem?_take_of_lt hi, ← List.getElem?_take_of_lt (l := b.val) hi, h]
  unfold Array.index_usize
  simp only [Array.getElem?_Usize_eq, e]

theorem update_val {α : Type} {a c : Std.Array α 8#usize} {i : Usize} {v : α}
    (h : Array.update a i v = ok c) : c.val = a.val.set i.val v := by
  unfold Array.update at h
  split at h
  · simp at h
  · cases Result.ok_injective h; simp

theorem ToLast.update {α : Type} {a b a' b' : Std.Array α 8#usize} (h : ToLast a b) {i : Usize}
    {v w : α} (hv : i.val < 7 → v = w) (ha : Array.update a i v = ok a')
    (hb : Array.update b i w = ok b') : ToLast a' b' := by
  unfold ToLast
  rw [update_val ha, update_val hb, List.take_set, List.take_set, h]
  by_cases hi : i.val < 7
  · rw [hv hi]
  · rw [List.set_eq_of_length_le (by simp; omega), List.set_eq_of_length_le (by simp; omega)]

/-! ### The STAT line -/

open ceres_core.ppu.display.timing.relation in
/-- Mode 3 ending alike but in the last edge. -/
def EndToLast (e f : Option U8) : Prop := ∀ k : U8, k.val < 7 → ends_at e k = ends_at f k

open ceres_core.ppu.display.timing.relation in
theorem lcd_loop_last {e f : Option U8} (h : EndToLast e f) (m : ℕ) :
    ∀ {n : Net} {r s : Std.Array Bool 8#usize} {k : U8} {n1 n2 a b}, 8 - k.val = m → ToLast r s →
      k.val ≤ 7 → net_m_cycle_loop n e r k = ok (n1, a) → net_m_cycle_loop n f s k = ok (n2, b) →
      ToLast a b := by
  induction m using Nat.strong_induction_on with
  | _ m ih =>
    intro n r s k n1 n2 a b hm hr hk ha hb
    unfold net_m_cycle_loop at ha hb
    rw [loop] at ha hb
    unfold net_m_cycle_loop.body at ha hb
    simp only at ha hb
    have hlt : k < 8#u8 := by scalar_tac
    simp only [hlt, ↓reduceIte] at ha hb
    obtain ⟨_, a1, ha⟩ := bind_eq_ok ha
    obtain ⟨_, b1, hb⟩ := bind_eq_ok hb
    obtain ⟨x, ax, a1⟩ := bind_eq_ok a1
    obtain ⟨y, bx, b1⟩ := bind_eq_ok b1
    obtain ⟨⟨x1, n1'⟩, ay, a1⟩ := bind_eq_ok a1
    obtain ⟨⟨y1, n2'⟩, b_y, b1⟩ := bind_eq_ok b1
    obtain ⟨i, ai, a1⟩ := bind_eq_ok a1
    obtain ⟨j, bi, b1⟩ := bind_eq_ok b1
    cases Result.ok_injective ai; cases Result.ok_injective bi
    obtain ⟨u, au, a1⟩ := bind_eq_ok a1
    obtain ⟨v, bu, b1⟩ := bind_eq_ok b1
    obtain ⟨k1, ak, a1⟩ := bind_eq_ok a1
    obtain ⟨_, bk, b1⟩ := bind_eq_ok b1
    cases Result.ok_injective (ak.symm.trans bk)
    cases Result.ok_injective a1; cases Result.ok_injective b1
    have hk1 : k1.val = k.val + 1 := by
      have := UScalar.add_equiv k 1#u8
      rw [ak] at this; simpa using this.2.1
    have hc : (UScalar.cast .Usize k : Usize).val = k.val := by simp
    by_cases h7 : k.val < 7
    · rw [h k h7] at ax
      cases Result.ok_injective (ax.symm.trans bx)
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (ay.symm.trans b_y))
      exact ih (8 - k1.val) (by omega) rfl (hr.update (fun _ => rfl) au bu) (by omega) ha hb
    · have hu : ToLast u v := hr.update (fun hh => absurd (hc ▸ hh) h7) au bu
      have hge : ¬ k1 < 8#u8 := by scalar_tac
      simp only at ha hb
      rw [loop] at ha hb
      simp only [hge, ↓reduceIte, bind_ok] at ha hb
      cases Result.ok_injective ha; cases Result.ok_injective hb
      exact hu

open ceres_core.ppu.display.timing.relation in
theorem net_m_cycle_last {e f : Option U8} (h : EndToLast e f) {n n1 n2 : Net} {x : Access}
    {r s a b} (ha : net_m_cycle n x e = ok ((r, a), n1))
    (hb : net_m_cycle n x f = ok ((s, b), n2)) :
    r = s ∧ ToLast a b := by
  unfold net_m_cycle at ha hb
  rw [h 0#u8 (by simp), h 1#u8 (by simp), h 2#u8 (by simp), h 3#u8 (by simp)] at ha
  iterate 22
    obtain ⟨_, p, ha⟩ := bind_eq_ok ha
    obtain ⟨_, q, hb⟩ := bind_eq_ok hb
    cases Result.ok_injective (p.symm.trans q)
  obtain ⟨⟨_, _⟩, p, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨_, _⟩, q, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective ha; cases Result.ok_injective hb
  exact ⟨rfl, lcd_loop_last h _ rfl rfl (by simp) p q⟩

/-! ### IF -/

theorem rises_last {st st' sr : Std.Array Bool 8#usize} (h : ToLast st st') (m : ℕ) :
    ∀ {r s a b : Std.Array U8 8#usize} {i : Usize}, 8 - i.val = m → ToLast r s → i.val ≤ 7 →
      interrupts.relation.net_step_loop st sr r i = ok a →
      interrupts.relation.net_step_loop st' sr s i = ok b → ToLast a b := by
  induction m using Nat.strong_induction_on with
  | _ m ih =>
    intro r s a b i hm hr hi ha hb
    unfold interrupts.relation.net_step_loop at ha hb
    rw [loop] at ha hb
    unfold interrupts.relation.net_step_loop.body at ha hb
    simp only at ha hb
    have hlt : i < 8#usize := by scalar_tac
    simp only [hlt, ↓reduceIte] at ha hb
    obtain ⟨_, a1, ha⟩ := bind_eq_ok ha
    obtain ⟨_, b1, hb⟩ := bind_eq_ok hb
    obtain ⟨x, ax, a1⟩ := bind_eq_ok a1
    obtain ⟨y, bx, b1⟩ := bind_eq_ok b1
    -- One source's rise ored in.
    have or1 : ∀ {r s r' s' : Std.Array U8 8#usize} {x y : Bool} {c : U8}, ToLast r s →
        (i.val < 7 → x = y) →
        (if x then (do let i1 ← Array.index_usize r i
                       let i2 ← lift (i1 ||| c)
                       Array.update r i i2) else ok r) = ok r' →
        (if y then (do let i1 ← Array.index_usize s i
                       let i2 ← lift (i1 ||| c)
                       Array.update s i i2) else ok s) = ok s' → ToLast r' s' := by
      intro r s r' s' x y c hr hxy hr' hs'
      have val : ∀ {t t' : Std.Array U8 8#usize} {z : Bool},
          (if z then (do let i1 ← Array.index_usize t i
                         let i2 ← lift (i1 ||| c)
                         Array.update t i i2) else ok t) = ok t' →
          t' = t ∨ ∃ v, Array.update t i v = ok t' := by
        intro t t' z ht
        split at ht
        · obtain ⟨_, -, ht⟩ := bind_eq_ok ht
          obtain ⟨_, -, ht⟩ := bind_eq_ok ht
          exact Or.inr ⟨_, ht⟩
        · exact Or.inl (Result.ok_injective ht).symm
      by_cases h7 : i.val < 7
      · rw [hxy h7] at hr'
        split at hr'
        · rw [ite_eq_left (by assumption)] at hs'
          obtain ⟨u, au, hr'⟩ := bind_eq_ok hr'
          obtain ⟨v, bu, hs'⟩ := bind_eq_ok hs'
          rw [hr.index h7] at au
          cases Result.ok_injective (au.symm.trans bu)
          obtain ⟨_, au, hr'⟩ := bind_eq_ok hr'
          obtain ⟨_, bu, hs'⟩ := bind_eq_ok hs'
          cases Result.ok_injective (au.symm.trans bu)
          exact hr.update (fun _ => rfl) hr' hs'
        · rw [ite_eq_right (by assumption)] at hs'
          cases Result.ok_injective hr'; cases Result.ok_injective hs'; exact hr
      · have keep : ∀ {t t' : Std.Array U8 8#usize},
            (t' = t ∨ ∃ v, Array.update t i v = ok t') → t'.val.take 7 = t.val.take 7 := by
          rintro t t' (rfl | ⟨v, hv⟩)
          · rfl
          · rw [update_val hv, List.take_set, List.set_eq_of_length_le (by simp; omega)]
        exact (keep (val hr')).trans (hr.trans (keep (val hs')).symm)
    obtain ⟨r1, ay, a1⟩ := bind_eq_ok a1
    obtain ⟨s1, b_y, b1⟩ := bind_eq_ok b1
    have h1 := or1 hr (fun h7 => by
      rw [h.index h7] at ax; exact Result.ok_injective (ax.symm.trans bx)) ay b_y
    obtain ⟨x2, az, a1⟩ := bind_eq_ok a1
    obtain ⟨_, bz, b1⟩ := bind_eq_ok b1
    cases Result.ok_injective (az.symm.trans bz)
    obtain ⟨r2, aw, a1⟩ := bind_eq_ok a1
    obtain ⟨s2, bw, b1⟩ := bind_eq_ok b1
    have h2 := or1 h1 (fun _ => rfl) aw bw
    obtain ⟨i1, ak, a1⟩ := bind_eq_ok a1
    obtain ⟨_, bk, b1⟩ := bind_eq_ok b1
    cases Result.ok_injective (ak.symm.trans bk)
    cases Result.ok_injective a1; cases Result.ok_injective b1
    have hi1 : i1.val = i.val + 1 := by
      have := UScalar.add_equiv i 1#usize
      rw [ak] at this; simpa using this.2.1
    by_cases h7 : i.val < 7
    · exact ih (8 - i1.val) (by omega) rfl h2 (by omega) ha hb
    · have hge : ¬ i1 < 8#usize := by scalar_tac
      simp only at ha hb
      rw [loop] at ha hb
      simp only [hge, ↓reduceIte, bind_ok] at ha hb
      cases Result.ok_injective ha; cases Result.ok_injective hb
      exact h2

open core.iter.range core.ops.range in
theorem next_usize {it it1 : Range Usize} {o : Option Usize}
    (h : IteratorRange.next StepUsize it = ok (o, it1)) :
    if it.start.val < it.end.val then o = some it.start ∧ it1.start.val = it.start.val + 1 ∧
      it1.end = it.end else o = none := by
  split
  · obtain ⟨⟨o', it'⟩, hn, ho, hs, he⟩ :=
      ceres_core.scan.spec_ok_exists (IteratorRange.next_Usize_some_spec it (by assumption))
    rw [hn] at h
    cases Result.ok_injective h
    exact ⟨ho, hs, he⟩
  · obtain ⟨⟨o', it'⟩, hn, ho, he⟩ :=
      ceres_core.scan.spec_ok_exists (IteratorRange.next_Usize_none_spec it (by omega))
    rw [hn] at h
    cases Result.ok_injective h
    exact ho

open ceres_netlist.interrupts in
theorem flags_last {x : Access} {k : U8} {r s : Std.Array U8 8#usize} (hr : ToLast r s) (m : ℕ) :
    ∀ {it : core.ops.range.Range Usize} {n : NetIf} {u : U8} {a b}, 8 - it.start.val = m →
      it.end = 8#usize → it.start.val ≤ 7 →
      NetIf.m_cycle_loop it n x k r u = ok a → NetIf.m_cycle_loop it n x k s u = ok b →
      a.2 = b.2 := by
  induction m using Nat.strong_induction_on with
  | _ m ih =>
    intro it n u a b hm he hi ha hb
    unfold NetIf.m_cycle_loop at ha hb
    rw [loop] at ha hb
    unfold NetIf.m_cycle_loop.body at ha hb
    simp only at ha hb
    obtain ⟨_, a1, ha⟩ := bind_eq_ok ha
    obtain ⟨_, b1, hb⟩ := bind_eq_ok hb
    obtain ⟨⟨o, it1⟩, ax, a1⟩ := bind_eq_ok a1
    obtain ⟨_, bx, b1⟩ := bind_eq_ok b1
    cases Result.ok_injective (ax.symm.trans bx)
    have hn := next_usize ax
    rw [he] at hn
    rw [ite_eq_left (by simp; omega)] at hn
    obtain ⟨rfl, hs1, he1⟩ := hn
    obtain ⟨ph, ap, a1⟩ := bind_eq_ok a1
    obtain ⟨_, bp, b1⟩ := bind_eq_ok b1
    cases Result.ok_injective (ap.symm.trans bp)
    obtain ⟨v, av, a1⟩ := bind_eq_ok a1
    obtain ⟨w, bw, b1⟩ := bind_eq_ok b1
    obtain ⟨⟨it2, ph2, wr⟩, aq, a1⟩ := bind_eq_ok a1
    obtain ⟨⟨it2', ph2', wr'⟩, bq, b1⟩ := bind_eq_ok b1
    have e := Result.ok_injective (aq.symm.trans bq)
    simp only [Prod.mk.injEq] at e
    obtain ⟨rfl, rfl, rfl⟩ := e
    have hq : it2 = it1 ∧ ph2 = ph := by
      split at aq
      · cases Result.ok_injective aq; exact ⟨rfl, rfl⟩
      · cases Result.ok_injective aq; exact ⟨rfl, rfl⟩
      · obtain ⟨_, -, aq⟩ := bind_eq_ok aq
        obtain ⟨_, -, aq⟩ := bind_eq_ok aq
        cases Result.ok_injective aq; exact ⟨rfl, rfl⟩
    obtain ⟨hq, hph'⟩ := hq
    rw [← hq] at hs1 he1
    obtain ⟨c1, p1, a1⟩ := bind_eq_ok a1
    obtain ⟨c2, q1, b1⟩ := bind_eq_ok b1
    obtain rfl := Result.ok_injective (p1.symm.trans q1)
    obtain ⟨d1, p2, a1⟩ := bind_eq_ok a1
    obtain ⟨d2, q2, b1⟩ := bind_eq_ok b1
    obtain rfl := Result.ok_injective (p2.symm.trans q2)
    obtain ⟨n1, ay, a1⟩ := bind_eq_ok a1
    obtain ⟨n2, b_y, b1⟩ := bind_eq_ok b1
    obtain ⟨z, p, a1⟩ := bind_eq_ok a1
    obtain ⟨z', q, b1⟩ := bind_eq_ok b1
    obtain rfl := Result.ok_injective (p.symm.trans q)
    by_cases h7 : it.start.val < 7
    · rw [hr.index h7] at av
      cases Result.ok_injective (av.symm.trans bw)
      cases Result.ok_injective (ay.symm.trans b_y)
      cases z <;> simp only [Bool.false_eq_true, ↓reduceIte] at a1 b1 <;>
        (cases Result.ok_injective a1; cases Result.ok_injective b1
         exact ih (8 - it2.start.val) (by omega) rfl he1 (by omega) ha hb)
    · have h8 : it.start = 7#usize := by scalar_tac
      have hph : ph2 = .D := by
        rw [hph']
        rw [h8] at ap
        simp only [PHASES] at ap
        exact (Result.ok_injective ap).symm
      rw [hph] at p
      have hz := Result.ok_injective p
      rw [← hz] at a1 b1
      simp only [Bool.false_eq_true, ↓reduceIte] at a1 b1
      cases Result.ok_injective a1; cases Result.ok_injective b1
      simp only at ha hb
      rw [loop] at ha hb
      simp only at ha hb
      obtain ⟨_, a1, ha⟩ := bind_eq_ok ha
      obtain ⟨_, b1, hb⟩ := bind_eq_ok hb
      obtain ⟨⟨o, it3⟩, ax, a1⟩ := bind_eq_ok a1
      obtain ⟨_, bx, b1⟩ := bind_eq_ok b1
      cases Result.ok_injective (ax.symm.trans bx)
      have hn := next_usize ax
      rw [he1, ite_eq_right (by simp; omega)] at hn
      subst hn
      cases Result.ok_injective a1; cases Result.ok_injective b1
      cases Result.ok_injective ha; cases Result.ok_injective hb
      rfl

/-- What the CPU reads of IF, and IF as H ends, do not depend on the STAT
line's rise at the last edge. -/
theorem net_step_last {n n1 n2 : ceres_netlist.interrupts.NetIf} {x k r t st st' sr a b}
    (h : ToLast st st') (ha : interrupts.relation.net_step n x k r t st sr = ok (a, n1))
    (hb : interrupts.relation.net_step n x k r t st' sr = ok (b, n2)) :
    a.1 = b.1 ∧ a.2.1 = b.2.1 := by
  unfold interrupts.relation.net_step at ha hb
  obtain ⟨_, p, ha⟩ := bind_eq_ok ha
  obtain ⟨_, q, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective (p.symm.trans q)
  obtain ⟨r1, p, ha⟩ := bind_eq_ok ha
  obtain ⟨r2, q, hb⟩ := bind_eq_ok hb
  have hr := rises_last h _ rfl rfl (by simp) p q
  obtain ⟨⟨⟨_, _⟩, _⟩, p, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨⟨_, _⟩, _⟩, q, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective ha; cases Result.ok_injective hb
  unfold ceres_netlist.interrupts.NetIf.m_cycle at p q
  obtain ⟨⟨_, _⟩, p1, p⟩ := bind_eq_ok p
  obtain ⟨⟨_, _⟩, q1, q⟩ := bind_eq_ok q
  cases Result.ok_injective (p1.symm.trans q1)
  obtain ⟨sl, w1, p⟩ := bind_eq_ok p
  obtain ⟨_, w2, q⟩ := bind_eq_ok q
  cases Result.ok_injective (w1.symm.trans w2)
  have hl : Slice.len sl = 8#usize := by
    rw [← Result.ok_injective w1]
    apply UScalar.eq_of_val_eq
    simp
  obtain ⟨⟨_, _⟩, p2, p⟩ := bind_eq_ok p
  obtain ⟨⟨_, _⟩, q2, q⟩ := bind_eq_ok q
  cases Result.ok_injective p; cases Result.ok_injective q
  exact ⟨rfl, flags_last hr _ rfl hl (by simp) p2 q2⟩

/-! ### The M-cycle blocks -/

/-- With mode 3 ending alike but at the M-cycle's last edge, the blocks give
the CPU the same reads, and IF as H ends. -/
theorem perN_last {s s1 s2 : periph.S_N} {x : periph.PInN} {f : Option U8} {o p : periph.PerOutN}
    (h : EndToLast x.1.mode3End f) (ha : periph.perN s x = ok (o, s1))
    (hb : periph.perN s ({ x.1 with mode3End := f }, x.2) = ok (p, s2)) :
    o.1.1.1 = p.1.1.1 ∧ o.1.2.1 = p.1.2.1 ∧ o.1.2.2.1 = p.1.2.2.1 ∧ o.1.2.2.2.1 = p.1.2.2.2.1 ∧
      o.2 = p.2 := by
  unfold periph.perN periph.netPer at ha hb
  obtain ⟨⟨_, _⟩, a1, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨_, _⟩, b1, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective ha; cases Result.ok_injective hb
  obtain ⟨⟨⟨r, a⟩, l⟩, p1, a1⟩ := bind_eq_ok a1
  obtain ⟨⟨⟨r', a'⟩, l'⟩, q1, b1⟩ := bind_eq_ok b1
  obtain ⟨rfl, hl⟩ := net_m_cycle_last h p1 q1
  obtain ⟨⟨t, ts⟩, p2, a1⟩ := bind_eq_ok a1
  obtain ⟨⟨t', ts'⟩, q2, b1⟩ := bind_eq_ok b1
  have ht := Result.ok_injective (p2.symm.trans (q2 : timer_serial.netTS s.2.1 (x.1, x.2.1) = _))
  simp only [Prod.mk.injEq] at ht
  obtain ⟨⟨j, js⟩, p3, a1⟩ := bind_eq_ok a1
  obtain ⟨⟨j', js'⟩, q3, b1⟩ := bind_eq_ok b1
  have hj := Result.ok_injective (p3.symm.trans q3)
  simp only [Prod.mk.injEq] at hj
  obtain ⟨⟨i, is⟩, p4, a1⟩ := bind_eq_ok a1
  obtain ⟨⟨i', is'⟩, q4, b1⟩ := bind_eq_ok b1
  cases Result.ok_injective a1; cases Result.ok_injective b1
  rw [← ht.1, ← hj.1] at q4
  have hi := net_step_last (sr := t.2.2) hl p4 q4
  exact ⟨rfl, by simp only [periph.perProjN, ht.1], hi.1, hi.2,
    by simp only [periph.perProjN, ht.1, hj.1]⟩
end ceres_core.bisim
