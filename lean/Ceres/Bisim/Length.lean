import Ceres.Bisim.Mode3
import Ceres.Bisim.Scan
open Aeneas Aeneas.Std Result

/-!
# The line's length through mode 3

Kani proves that ceres's loop does not outgrow the line
(`ceres-core/src/ppu/display/background/relation/length.rs`; the length
harnesses of `background/bisim.rs`, `ceres_mode3_length_*`): the loop's
first dot leaves the line within its budget (`within_budget`: a dot per
pixel position from the lead-in's start, and a few for the first tile,
the window's start, each object, and each restart of the lead-in), each
dot from a related pair within the budget keeps it there, a restart more
if the dot restarted the lead-in, and a related pair within the budget
has its line at most `LONGEST` dots long, `RESTART` a restart
(`budget_bounds`). `KaniLength` is that claim, on the pairs the dot
harnesses take (`netlist_mode3_dot_split`: every related pair).

With at most seven restarts of the lead-in (`lead-in-restarts-few`), the
line is short of mode 3's longest (`LONGEST_LINE`), which the glue's dot
takes (`dmg-lines-not-cut`): `budget_cfl`.
-/

namespace ceres_core.mode3

open ceres_core.ppu.display.background.relation
open ceres_netlist.render_edge

/-- What Kani's length harnesses prove. -/
-- @kani ppu::display::background::bisim::ceres_mode3_length_armed
-- @kani ppu::display::background::bisim::ceres_mode3_length_inside
-- @kani ppu::display::background::bisim::ceres_mode3_length_off
-- @kani ppu::display::background::bisim::ceres_mode3_length_start
-- @kani ppu::display::background::bisim::ceres_mode3_length_window
def KaniLength : Prop :=
  (∀ l net g restarts, related l net g = ok true →
    length.budget_bounds l net g restarts = ok true) ∧
  (∀ l net g mixer reads restarts, related l net g = ok true →
    length.dot_keeps_budget l net g mixer reads restarts = ok true) ∧
  (∀ l net mixer reads, length.start_keeps_budget l net mixer reads = ok true)
open ceres_core.bisim (bind_eq_ok)

/-- An `I32` sum with its value known. -/
theorem i32_add_eq {x y z : I32} (hz : z.val = x.val + y.val) : x + y = ok z := by
  obtain ⟨w, hw, hv⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.add_spec (x := x) (y := y) (by have := z.hmin; scalar_tac)
      (by have := z.hmax; scalar_tac))
  rw [hw, IScalar.eq_of_val_eq (hv.trans hz.symm)]

/-- An `I32` product with its value known. -/
theorem i32_mul_eq {x y z : I32} (hz : z.val = x.val * y.val) : x * y = ok z := by
  obtain ⟨w, hw, hv⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.mul_spec (x := x) (y := y) (by have := z.hmin; scalar_tac)
      (by have := z.hmax; scalar_tac))
  rw [hw, IScalar.eq_of_val_eq (hv.trans hz.symm)]

/-- An `I32` sum's value. -/
theorem i32_add_val {x y z : I32} (h : x + y = ok z) : z.val = x.val + y.val := by
  have := IScalar.add_equiv x y
  simp [h] at this
  exact this.2.2.1

/-- An `I32` product's value. -/
theorem i32_mul_val {x y z : I32} (h : x * y = ok z) : z.val = x.val * y.val := by
  have := IScalar.mul_equiv x y
  have hm : IScalar.mul x y = ok z := h
  simp [hm] at this
  exact this.2.2.1

/-- Mode 3's line without the lead-in's restarts: 387 dots. -/
theorem longest : length.LONGEST = ok 387#i32 := by
  simp only [length.LONGEST, length.START, ppu.display.MODE2_LENGTH, length.FIRST_TILE,
    length.WINDOW_START, length.OBJECT,
    i32_add_eq (x := 80#i32) (y := 4#i32) (z := 84#i32) (by simp),
    i32_add_eq (x := 84#i32) (y := 5#i32) (z := 89#i32) (by simp),
    i32_add_eq (x := 89#i32) (y := 176#i32) (z := 265#i32) (by simp),
    i32_add_eq (x := 265#i32) (y := 6#i32) (z := 271#i32) (by simp),
    i32_add_eq (x := 271#i32) (y := 6#i32) (z := 277#i32) (by simp),
    i32_mul_eq (x := 11#i32) (y := 10#i32) (z := 110#i32) (by simp),
    i32_add_eq (x := 277#i32) (y := 110#i32) (z := 387#i32) (by simp), bind_ok]

/-- Mode 3's longest line, the lead-in restarted seven times, and line 0's
two dots more after the LCD is turned on: 445 dots. -/
theorem longest_line : ppu.display.glue.LONGEST_LINE = ok 445#i32 := by
  simp only [ppu.display.glue.LONGEST_LINE, longest, length.RESTART,
    i32_mul_eq (x := 7#i32) (y := 8#i32) (z := 56#i32) (by simp),
    i32_add_eq (x := 387#i32) (y := 56#i32) (z := 443#i32) (by simp),
    i32_add_eq (x := 443#i32) (y := 2#i32) (z := 445#i32) (by simp), bind_ok]

/-- A line short of mode 3's longest on a visible line is short of the
glue's longest (`longest_line`, line 0's two dots more). -/
theorem le_longest {x : I32} (h : x ≤ 443#i32) : x ≤ 445#i32 := by scalar_tac

/-- A related pair is related but for the pipeline's own flip-flops. -/
theorem related_rbp {l net g} (h : related l net g = ok true) :
    related_but_pipeline l net g = ok true := by
  unfold related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · exact absurd (Result.ok_injective (h : ok false = ok true)) (by decide)
  exact hb

/-- A related pair within the budget, the lead-in restarted at most seven
times (`lead-in-restarts-few`), has its line short of mode 3's longest. -/
-- @assumes lead-in-restarts-few
theorem budget_cfl (k : KaniLength) {l net g r} (hr : related l net g = ok true)
    (hw : length.within_budget l r = ok true) (h7 : r.val ≤ 7) : (slept l).cfl ≤ 443#i32 := by
  have hb := k.1 l net g r hr
  unfold length.budget_bounds at hb
  simp only [related_rbp hr, hw, sleep_eq, bind_ok] at hb
  obtain ⟨i, hi, hb⟩ := bind_eq_ok hb
  obtain ⟨i1, hi1, hb⟩ := bind_eq_ok hb
  rw [longest, bind_ok] at hb
  obtain ⟨i3, hi3, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq] at hb
  have hc : (slept l).cfl ≤ i3 := by simpa using hb
  have hv : i.val = r.val := by
    have := UScalar.hcast_inBounds_spec .I32 r (by scalar_tac)
    rw [hi, WP.spec_ok] at this
    exact this
  have v1 := i32_mul_val hi1
  have v3 := i32_add_val hi3
  simp only [length.RESTART] at v1
  scalar_tac

/-- An `I32` difference's value. -/
theorem i32_sub_val {x y z : I32} (h : x - y = ok z) : z.val = x.val - y.val := by
  have := IScalar.sub_equiv x y
  simp [h] at this
  exact this.2.2.1

/-- A `U8` sum's value. -/
theorem u8_add_val {x y z : U8} (h : x + y = ok z) : z.val = x.val + y.val := by
  have := UScalar.add_equiv x y
  simp [h] at this
  exact this.2.1

/-- A `U8` difference's value. -/
theorem u8_sub_val {x y z : U8} (h : x - y = ok z) : z.val = x.val - y.val ∧ y.val ≤ x.val := by
  have := UScalar.sub_equiv x y
  simp [h] at this
  omega

/-- The lead-in's restarts after a dot of the loop from `l` to `l1`, from
`r`: one more if the dot took the lead-in back from -9 to its start, as
`dot_keeps_budget` counts them. -/
def restartsAfter (l l1 : Mode3Loop) (r : U8) : Result U8 := do
  let i ← ppu.display.pos (-9)#i8
  let i1 ← ppu.display.pos (-16)#i8
  let i2 ← lift (core.convert.num.FromU8Bool.from
    ((l.mode3.run.bg.position = i) && (l1.mode3.run.bg.position = i1)))
  r + i2

/-- A dot of ceres's loop from a related pair within the budget, the line
not drawn and the lead-in matched as the guard has it, leaves the line
within the budget, its restarts counted (`restartsAfter`): a restart more
at most; and the dots it has run (its length less what it has yet to
sleep) one more. -/
theorem dot_budget (k : KaniLength) {l net g mixer reads r l1}
    (hr : related l net g = ok true) (hm : window.lead_in_matches l mixer = ok true)
    (hw : length.within_budget l r = ok true) (h255 : r.val < 255)
    (hd : drawn (slept l) = ok false)
    (hl1 : ceres_dot { l with mixer_scx := mixer } reads = ok l1) :
    ∃ r' : U8, restartsAfter l l1 r = ok r' ∧ r'.val ≤ r.val + 1 ∧
      length.within_budget l1 r' = ok true ∧
      (slept l1).cfl.val - (slept l1).wait.val = (slept l).cfl.val - (slept l).wait.val + 1 := by
  have hb := k.2.1 l net g mixer reads r hr
  unfold length.dot_keeps_budget at hb
  have hlt : decide (r < core.num.U8.MAX) = true := by
    simp only [decide_eq_true_eq]
    show r.val < (core.num.U8.MAX).val
    simp [core.num.U8.MAX, U8.rMax]
    scalar_tac
  simp only [related_rbp hr, hm, hw, sleep_eq, bind_ok, Bool.and_self, hlt, ↓reduceIte, hd,
    Bool.false_eq_true] at hb
  obtain ⟨ck, hck, hb⟩ := bind_eq_ok hb
  rw [hl1, bind_ok] at hb
  obtain ⟨i, hi, hb⟩ := bind_eq_ok hb
  obtain ⟨i1, hi1, hb⟩ := bind_eq_ok hb
  obtain ⟨i2, hi2, hb⟩ := bind_eq_ok hb
  obtain ⟨i3, hi3, hb⟩ := bind_eq_ok hb
  obtain ⟨b4, hb4, hb⟩ := bind_eq_ok hb
  obtain ⟨i4, hi4, hb⟩ := bind_eq_ok hb
  obtain ⟨i5, hi5, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hb
  obtain ⟨rfl, rfl⟩ := hb
  refine ⟨i3, by simp only [restartsAfter, hi, hi1, hi2, hi3, bind_ok], ?_, hb4, ?_⟩
  rotate_left
  · have := i32_sub_val hck
    have := i32_sub_val hi4
    have := i32_add_val hi5
    simp only [show (1#i32 : I32).val = 1 from rfl] at *
    omega
  simp only [lift, Result.ok.injEq] at hi2
  have v3 := u8_add_val hi3
  have : i2.val ≤ 1 := by
    rw [← hi2]
    unfold core.convert.num.FromU8Bool.from
    split <;> simp
  scalar_tac

/-- The line's length as mode 3's loop starts: 89 dots. -/
theorem start_val : length.START = ok 89#i32 := by
  simp only [length.START, ppu.display.MODE2_LENGTH,
    i32_add_eq (x := 80#i32) (y := 4#i32) (z := 84#i32) (by simp),
    i32_add_eq (x := 84#i32) (y := 5#i32) (z := 89#i32) (by simp), bind_ok]

/-- A line within its budget is at least as long as at mode 3's start. -/
theorem budget_start {l r} (h : length.within_budget l r = ok true) :
    89#i32 ≤ (slept l).cfl := by
  unfold length.within_budget at h
  rw [sleep_eq, bind_ok, start_val, bind_ok] at h
  split at h
  · simp at h
  · rename_i hn
    scalar_tac

theorem budget_nonneg {l r} (h : length.within_budget l r = ok true) :
    0#i32 ≤ (slept l).cfl := by
  have := budget_start h
  scalar_tac

/-- The loop's first dot, from the scan's end as `start_before` has it and
the line 89 dots long, leaves the line within its budget, the lead-in not
restarted, and its dots, its length less what it has yet to sleep, 89. -/
theorem start_budget (k : KaniLength) {l net mixer reads l1}
    (hs : start_before l net = ok true) (hc : (slept l).cfl = 89#i32)
    (hl1 : ceres_first_dot { l with mixer_scx := mixer } reads = ok l1) :
    length.within_budget l1 0#u8 = ok true ∧ (slept l1).cfl.val - (slept l1).wait.val = 89 := by
  have hb := k.2.2 l net mixer reads
  unfold length.start_keeps_budget at hb
  simp only [hs, start_val, sleep_eq, hc, hl1, bind_ok, decide_true, Bool.and_self,
    ↓reduceIte] at hb
  obtain ⟨b1, hb1, hb⟩ := bind_eq_ok hb
  obtain ⟨i1, hi1, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hb
  obtain ⟨rfl, rfl⟩ := hb
  refine ⟨hb1, ?_⟩
  have := i32_sub_val hi1
  simpa using this.symm

/-- What Kani's `ceres_mode3_length_first_line` proves. -/
-- @kani ppu::display::background::bisim::ceres_mode3_length_first_line
def KaniFirstLength : Prop :=
  ∀ l net mixer reads, length.first_start_keeps_budget l net mixer reads = ok true

/-- Line 0's first dot after the LCD is turned on, from `start_before` and
the line 91 dots long, leaves the line within the budget of one restart of
the lead-in (its two dots more), and its dots 91. -/
theorem first_start_budget (k : KaniFirstLength) {l net mixer reads l1}
    (hs : start_before l net = ok true) (hc : (slept l).cfl = 91#i32)
    (hl1 : ceres_first_dot { l with mixer_scx := mixer } reads = ok l1) :
    length.within_budget l1 1#u8 = ok true ∧ (slept l1).cfl.val - (slept l1).wait.val = 91 := by
  have hb := k l net mixer reads
  unfold length.first_start_keeps_budget at hb
  simp only [hs, start_val, sleep_eq, hc, hl1, bind_ok,
    i32_add_eq (x := 89#i32) (y := 2#i32) (z := 91#i32) (by simp), decide_true, Bool.and_self,
    ↓reduceIte] at hb
  obtain ⟨b1, hb1, hb⟩ := bind_eq_ok hb
  obtain ⟨i1, hi1, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hb
  obtain ⟨rfl, rfl⟩ := hb
  refine ⟨hb1, ?_⟩
  have := i32_sub_val hi1
  simpa using this.symm

/-- What the length harnesses also prove (`related_runs`, asserted beside
the budget): a related pair's netlist is in mode 3, its mode 3 latch set
and not stopped. -/
-- @kani ppu::display::background::bisim::ceres_mode3_length_armed
-- @kani ppu::display::background::bisim::ceres_mode3_length_inside
-- @kani ppu::display::background::bisim::ceres_mode3_length_off
-- @kani ppu::display::background::bisim::ceres_mode3_length_start
-- @kani ppu::display::background::bisim::ceres_mode3_length_window
def KaniRuns : Prop :=
  ∀ l net g, related l net g = ok true → related_runs l net g = ok true

/-- A related pair's netlist has not stopped mode 3: the dot that stops it
leaves the pair `Ended`, not related. -/
theorem related_stop (k : KaniRuns) {l net g} (h : related l net g = ok true) :
    NetPipeline.stop_mode3 net = ok false := by
  have hr := k l net g h
  unfold related_runs at hr
  rw [related_rbp h, bind_ok] at hr
  obtain ⟨b1, hb1, hr⟩ := bind_eq_ok hr
  simp only [Result.ok.injEq] at hr
  rw [hb1]
  cases b1 <;> simp_all

/-- A related pair's netlist has its mode 3 latch set (XYMU). -/
theorem related_mode3 (k : KaniRuns) {l net g} (h : related l net g = ok true) :
    net.mode3 = true := by
  have hr := k l net g h
  unfold related_runs at hr
  rw [related_rbp h, bind_ok] at hr
  obtain ⟨b1, -, hr⟩ := bind_eq_ok hr
  simp at hr
  exact hr.2

end ceres_core.mode3
