import Ceres.Bisim.Scan
import Ceres.Bisim.Unbind
open Aeneas Aeneas.Std Result

/-!
# The CPU's write to OAM changes OAM alone

`Ppu::cpu_write_oam_area`, the OAM bug's corruption with it, leaves a PPU
that differs in OAM alone (`write_same`), and the glue's states read none of
OAM's bytes (`so_hblank_at` and the rest): so a write keeps them
(`OamWrite.lean`'s `write_keeps_of`), whatever the PPU, with no claim of
Kani's.
-/

namespace ceres_core.oam_frame
open ceres_core ceres_core.bisim

/-- The PPU with its OAM replaced. -/
def so (p : ppu.Ppu) (o : ppu.oam.Oam) : ppu.Ppu := { p with core := { p.core with oam := o } }

/-- `p'` is `p` but for OAM. -/
def Same (p p' : ppu.Ppu) : Prop := p' = so p p'.core.oam

/-- `c'` is `c` but for OAM. -/
def SameCore (c c' : ppu.PpuCore) : Prop := c' = { c with oam := c'.oam }

theorem Same.refl (p : ppu.Ppu) : Same p p := rfl

theorem Same.trans {p q r : ppu.Ppu} (h : Same p q) (k : Same q r) : Same p r := by
  unfold Same at *; rw [k, h]; rfl

theorem SameCore.trans {p q r : ppu.PpuCore} (h : SameCore p q) (k : SameCore q r) :
    SameCore p r := by
  unfold SameCore at *; rw [k, h]

theorem SameCore.same {p : ppu.Ppu} {c : ppu.PpuCore} (h : SameCore p.core c) :
    Same p { p with core := c } := by
  unfold SameCore at h; unfold Same so; rw [h]

/-! ## The glue's states read none of it -/

theorem so_pace (p : ppu.Ppu) (v) : (so p v).pace = p.pace := rfl

theorem so_mode3_of (p : ppu.Ppu) (v) :
    ppu.display.glue.mode3_of (so p v) = ppu.display.glue.mode3_of p := by
  simp only [ppu.display.glue.mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, so, bind_ok]

theorem so_frame_ok (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.frame_ok (so p v) = ppu.display.glue.scan.frame_ok p := by
  simp only [ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of, ppu.display.glue.oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, so, bind_ok]
  rfl

theorem so_hblank_line_at (p : ppu.Ppu) (v) (n : U8) :
    ppu.display.glue.hblank.hblank_line_at (so p v) n =
      ppu.display.glue.hblank.hblank_line_at p n := by
  simp only [ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, so, bind_ok]
  rfl

theorem so_hblank_at (p : ppu.Ppu) (v) :
    ppu.display.glue.hblank.hblank_at (so p v) = ppu.display.glue.hblank.hblank_at p := by
  simp only [ppu.display.glue.hblank.hblank_at, ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, so, bind_ok]
  rfl

theorem so_vblank_at (p : ppu.Ppu) (v) :
    ppu.display.glue.vblank.vblank_at (so p v) = ppu.display.glue.vblank.vblank_at p := by
  unfold ppu.display.glue.vblank.vblank_at
  simp only [so_frame_ok, so_hblank_line_at, so_pace, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    bind_ok]
  rfl

theorem so_first_at (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.first_at (so p v) = ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.lcd.first_at
  simp only [so_frame_ok, so_mode3_of, so_pace,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem so_dmg_frame (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.dmg_frame (so p v) = ppu.display.glue.lcd.dmg_frame p := by
  simp only [ppu.display.glue.lcd.dmg_frame, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    so, bind_ok]

theorem so_line_ready (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.line_ready (so p v) = ppu.display.glue.scan.line_ready p := by
  simp only [ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready,
    ppu.display.glue.mode3_of,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, so, bind_ok]

theorem so_oam_locks_at (p : ppu.Ppu) (v) :
    ppu.display.glue.oam_locks_at (so p v) = ppu.display.glue.oam_locks_at p := by
  simp only [ppu.display.glue.oam_locks_at, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    so, bind_ok]
  rfl

theorem so_with_pace (p : ppu.Ppu) (v) (q : ppu.display.Pace) :
    ({ so p v with pace := q } : ppu.Ppu) = so { p with pace := q } v := rfl

theorem so_off_at (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.off_at (so p v) = ppu.display.glue.lcd.off_at p := by
  unfold ppu.display.glue.lcd.off_at
  simp only [so_dmg_frame, so_mode3_of, so_pace, so_with_pace, so_line_ready, so_oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-! ## The write -/

/-- `next` of a `Usize` range: at its end nothing, else the range past its start. -/
theorem next_cases {it it1 : core.ops.range.Range Usize} {o : Option Usize}
    (h : core.iter.range.IteratorRange.next core.iter.range.StepUsize it = ok (o, it1)) :
    o = none ∨ it1.end.val - it1.start.val < it.end.val - it.start.val := by
  by_cases hlt : it.start.val < it.end.val
  · obtain ⟨⟨o', it'⟩, hn, ho, hs, he⟩ :=
      ceres_core.scan.spec_ok_exists (core.iter.range.IteratorRange.next_Usize_some_spec it hlt)
    rw [hn] at h
    cases Result.ok_injective h
    right
    rw [he]; omega
  · obtain ⟨⟨o', it'⟩, hn, ho, he⟩ :=
      ceres_core.scan.spec_ok_exists
        (core.iter.range.IteratorRange.next_Usize_none_spec it (by omega))
    rw [hn] at h
    cases Result.ok_injective h
    exact Or.inl ho

/-- What the body of a loop over a range keeps, the loop keeps. -/
theorem range_loop_keeps {β : Type}
    {body : core.ops.range.Range Usize × β →
      Result (ControlFlow (core.ops.range.Range Usize × β) β)} (I : β → Prop)
    (step : ∀ it p r, I p → body (it, p) = ok r → match r with
      | .cont (it1, q) => I q ∧ it1.end.val - it1.start.val < it.end.val - it.start.val
      | .done q => I q)
    (it : core.ops.range.Range Usize) (p q : β) (hp : I p) (h : loop body (it, p) = ok q) :
    I q := by
  rw [loop] at h
  obtain ⟨r, hr, h⟩ := bind_eq_ok h
  have s := step it p r hp hr
  match r, s, h with
  | .cont (it1, p1), s, h => exact range_loop_keeps I step it1 p1 q s.1 h
  | .done p1, s, h => cases Result.ok_injective h; exact s
termination_by it.end.val - it.start.val
decreasing_by exact s.2

theorem set_oam_byte_same {c c' : ppu.PpuCore} {i : Usize} {b : U8}
    (h : ppu.oam_bug.PpuCore.set_oam_byte c i b = ok c') : SameCore c c' := by
  unfold ppu.oam_bug.PpuCore.set_oam_byte at h
  obtain ⟨⟨s, back⟩, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨o, back'⟩, -, h⟩ := bind_eq_ok h
  cases o <;> (cases Result.ok_injective h; rfl)

theorem set_oam_word_same {c c' : ppu.PpuCore} {i : Usize} {b : U16}
    (h : ppu.oam_bug.PpuCore.set_oam_word c i b = ok c') : SameCore c c' := by
  unfold ppu.oam_bug.PpuCore.set_oam_word at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, h1, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  exact (set_oam_byte_same h1).trans (set_oam_byte_same h)

theorem write_unusable_same {c c' : ppu.PpuCore} {a : U16} {v : U8}
    (h : ppu.oam_bug.PpuCore.write_unusable c a v = ok c') : SameCore c c' := by
  unfold ppu.oam_bug.PpuCore.write_unusable at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨o, -, h⟩ := bind_eq_ok h
  cases o with
  | none => cases Result.ok_injective h; rfl
  | some i =>
    obtain ⟨⟨_, _⟩, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    cases Result.ok_injective h; rfl

/-- A loop's body that writes OAM's bytes alone: `hr` its run, `hq` what
holds before it. -/
macro "body_keeps" hr:ident hq:ident : tactic => `(tactic| (
  obtain ⟨⟨o, it1⟩, hn, $hr:ident⟩ := bind_eq_ok $hr
  have d := next_cases hn
  cases o with
  | none => cases Result.ok_injective $hr; exact $hq
  | some i =>
    have d := d.resolve_left (by simp)
    simp only [uncurry_apply_pair, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, ppu.oam.Oam.bytes_mut,
      Array.to_slice_mut, lift, bind_ok] at $hr:ident
    repeat obtain ⟨_, -, $hr:ident⟩ := bind_eq_ok $hr
    cases Result.ok_injective $hr
    exact ⟨Eq.trans (by first | rfl | (rw [$hq:ident]; done) | (rw [$hq:ident]; rfl)) rfl, d⟩))

theorem copy_loop_same {it : core.ops.range.Range Usize} {c c' : ppu.PpuCore} {dst src : Usize}
    (h : ppu.oam_bug.PpuCore.copy_oam_bytes_loop it c dst src = ok c') : SameCore c c' := by
  refine range_loop_keeps (SameCore c) (fun it q r hq hr => ?_) it c c' rfl h
  simp only at hr
  unfold ppu.oam_bug.PpuCore.copy_oam_bytes_loop.body at hr
  body_keeps hr hq

theorem write_loop0_same {it : core.ops.range.Range Usize} {p p' : ppu.Ppu} {low : Usize}
    (h : ppu.oam_bug.Ppu.cpu_write_oam_area_loop0 it p low = ok p') : Same p p' := by
  refine range_loop_keeps (Same p) (fun it q r hq hr => ?_) it p p' (Same.refl p) h
  simp only at hr
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop0.body at hr
  body_keeps hr hq

theorem write_loop1_same {it : core.ops.range.Range Usize} {p p' : ppu.Ppu} {low : Usize}
    (h : ppu.oam_bug.Ppu.cpu_write_oam_area_loop1 it p low = ok p') : Same p p' := by
  refine range_loop_keeps (Same p) (fun it q r hq hr => ?_) it p p' (Same.refl p) h
  simp only at hr
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop1.body at hr
  body_keeps hr hq

theorem write_loop2_same {it : core.ops.range.Range Usize} {p p' : ppu.Ppu} {low : Usize}
    (h : ppu.oam_bug.Ppu.cpu_write_oam_area_loop2 it p low = ok p') : Same p p' := by
  refine range_loop_keeps (Same p) (fun it q r hq hr => ?_) it p p' (Same.refl p) h
  simp only at hr
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop2.body at hr
  body_keeps hr hq

theorem bug_loop_same {it : core.ops.range.Range Usize} {p p' : ppu.Ppu} {row : Usize}
    (h : ppu.oam_bug.Ppu.trigger_oam_bug_loop it p row = ok p') : Same p p' := by
  refine range_loop_keeps (Same p) (fun it q r hq hr => ?_) it p p' (Same.refl p) h
  simp only at hr
  unfold ppu.oam_bug.Ppu.trigger_oam_bug_loop.body at hr
  obtain ⟨⟨o, it1⟩, hn, hr⟩ := bind_eq_ok hr
  have d := next_cases hn
  cases o with
  | none => cases Result.ok_injective hr; exact hq
  | some i =>
    have d := d.resolve_left (by simp)
    simp only [uncurry_apply_pair, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, bind_ok] at hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨c, hc, hr⟩ := bind_eq_ok hr
    cases Result.ok_injective hr
    exact ⟨hq.trans (set_oam_byte_same hc).same, d⟩

theorem bug_same {p p' : ppu.Ppu} {a : U16}
    (h : ppu.oam_bug.Ppu.trigger_oam_bug p a = ok p') : Same p p' := by
  unfold ppu.oam_bug.Ppu.trigger_oam_bug at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, bind_ok, uncurry_apply_pair] at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  swap
  · cases Result.ok_injective h; exact Same.refl p
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  · cases Result.ok_injective h; exact Same.refl p
  obtain ⟨o, -, h⟩ := bind_eq_ok h
  cases o with
  | none => cases Result.ok_injective h; exact Same.refl p
  | some row =>
    simp only at h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨c, hc, h⟩ := bind_eq_ok h
    exact (set_oam_word_same hc).same.trans (bug_loop_same h)

/-- The write of the DMG's OAM bytes, what follows it where the search is at
its row 0 included. -/
theorem write_tail_same {q p' : ppu.Ppu} {low : Usize} {v : U8}
    {f : ppu.Ppu → Result ppu.Ppu} (hf : ∀ {r r'}, f r = ok r' → Same r r')
    (h : (do
      let (pc1, back) ← ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut q
      let (s, back') ← ppu.oam.Oam.bytes_mut pc1.oam
      let s1 ← Slice.update s low v
      let q2 := back { pc1 with oam := back' s1 }
      let row ← ppu.display.locks.Ppu.accessed_oam_row q2
      if row = 0#u8 then
        let q3 ← f q2
        let base ← lift (low &&& 248#usize)
        let (pc2, back1) ← ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut q3
        let i3 ← base + 2#usize
        let pc3 ← ppu.oam_bug.PpuCore.copy_oam_bytes pc2 2#usize i3 6#usize
        ok (back1 pc3)
      else ok q2) = ok p') : Same q p' := by
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, ppu.oam.Oam.bytes_mut,
    Array.to_slice_mut, lift, bind_ok, uncurry_apply_pair] at h
  obtain ⟨s, -, h⟩ := bind_eq_ok h
  obtain ⟨row, -, h⟩ := bind_eq_ok h
  split at h
  · obtain ⟨q3, h3, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨c, hc, h⟩ := bind_eq_ok h
    cases Result.ok_injective h
    exact (Same.trans (by exact Eq.refl _) (hf h3)).trans (copy_loop_same hc).same
  · cases Result.ok_injective h; rfl

/-- The CPU's write to OAM changes OAM alone. -/
theorem write_same {p p' : ppu.Ppu} {a : U16} {v : U8} {d : Bool}
    (h : ppu.oam_bug.Ppu.cpu_write_oam_area p a v d = ok p') : Same p p' := by
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  swap
  · exact bug_same h
  cases d
  swap
  · cases Result.ok_injective h; exact Same.refl p
  simp only [Bool.false_eq_true, ↓reduceIte] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  swap
  · simp only [↓reduceIte, ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, bind_ok,
      uncurry_apply_pair] at h
    split at h
    · obtain ⟨_, -, h⟩ := bind_eq_ok h
      cases Result.ok_injective h; rfl
    · obtain ⟨c, hc, h⟩ := bind_eq_ok h
      cases Result.ok_injective h
      exact (write_unusable_same hc).same
  simp only [Bool.false_eq_true, ↓reduceIte] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨low, -, h⟩ := bind_eq_ok h
  split at h
  · obtain ⟨row, -, h⟩ := bind_eq_ok h
    split at h
    · obtain ⟨q, h0, h⟩ := bind_eq_ok h
      exact (write_loop0_same h0).trans (write_tail_same write_loop1_same h)
    · exact write_tail_same write_loop2_same h
  · obtain ⟨row, -, h⟩ := bind_eq_ok h
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, ppu.oam.Oam.bytes_mut,
      Array.to_slice_mut, lift, bind_ok, uncurry_apply_pair] at h
    split at h
    · obtain ⟨_, -, h⟩ := bind_eq_ok h
      cases Result.ok_injective h; rfl
    · cases Result.ok_injective h; exact Same.refl p

end ceres_core.oam_frame
