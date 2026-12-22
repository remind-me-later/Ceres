import Ceres.Bisim.Scan
open Aeneas Aeneas.Std Result

/-!
# What leaves VRAM out of ceres's PPU

The glue's states read none of VRAM's bytes, and the CPU's write to OAM
(`Ppu::cpu_write_oam_area`) neither reads nor changes them: each is the
same of a PPU with another `Vram` (`sv`). Kani's harnesses of the OAM's
writes take VRAM at power-on (`any_dmg_but_vram`): with these, Lean takes
their claim to any VRAM (`OamWrite.lean`'s `write_keeps_of`).
-/

namespace ceres_core.vram_frame
open ceres_core

/-- The PPU with its VRAM replaced. -/
def sv (p : ppu.Ppu) (v : ppu.vram.Vram) : ppu.Ppu := { p with core := { p.core with vram := v } }

/-- The PPU's core with its VRAM replaced. -/
def svc (c : ppu.PpuCore) (v : ppu.vram.Vram) : ppu.PpuCore := { c with vram := v }

theorem sv_pace (p : ppu.Ppu) (v) : (sv p v).pace = p.pace := rfl

theorem sv_mode3_of (p : ppu.Ppu) (v) :
    ppu.display.glue.mode3_of (sv p v) = ppu.display.glue.mode3_of p := by
  simp only [ppu.display.glue.mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]

theorem sv_frame_ok (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.frame_ok (sv p v) = ppu.display.glue.scan.frame_ok p := by
  simp only [ppu.display.glue.scan.frame_ok, ppu.display.glue.scan.line_ready,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of, ppu.display.glue.oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_hblank_line_at (p : ppu.Ppu) (v) (n : U8) :
    ppu.display.glue.hblank.hblank_line_at (sv p v) n =
      ppu.display.glue.hblank.hblank_line_at p n := by
  simp only [ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_hblank_at (p : ppu.Ppu) (v) :
    ppu.display.glue.hblank.hblank_at (sv p v) = ppu.display.glue.hblank.hblank_at p := by
  simp only [ppu.display.glue.hblank.hblank_at, ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready, ppu.display.glue.mode3_of,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]
  rfl

theorem sv_vblank_at (p : ppu.Ppu) (v) :
    ppu.display.glue.vblank.vblank_at (sv p v) = ppu.display.glue.vblank.vblank_at p := by
  unfold ppu.display.glue.vblank.vblank_at
  simp only [sv_frame_ok, sv_hblank_line_at, sv_pace, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    bind_ok]
  rfl

theorem sv_first_at (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.first_at (sv p v) = ppu.display.glue.lcd.first_at p := by
  unfold ppu.display.glue.lcd.first_at
  simp only [sv_frame_ok, sv_mode3_of, sv_pace,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem sv_dmg_frame (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.dmg_frame (sv p v) = ppu.display.glue.lcd.dmg_frame p := by
  simp only [ppu.display.glue.lcd.dmg_frame, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    sv, bind_ok]

theorem sv_line_ready (p : ppu.Ppu) (v) :
    ppu.display.glue.scan.line_ready (sv p v) = ppu.display.glue.scan.line_ready p := by
  simp only [ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready,
    ppu.display.glue.mode3_of,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, sv, bind_ok]

theorem sv_oam_locks_at (p : ppu.Ppu) (v) :
    ppu.display.glue.oam_locks_at (sv p v) = ppu.display.glue.oam_locks_at p := by
  simp only [ppu.display.glue.oam_locks_at, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    sv, bind_ok]
  rfl

theorem sv_with_pace (p : ppu.Ppu) (v) (q : ppu.display.Pace) :
    ({ sv p v with pace := q } : ppu.Ppu) = sv { p with pace := q } v := rfl

theorem sv_off_at (p : ppu.Ppu) (v) :
    ppu.display.glue.lcd.off_at (sv p v) = ppu.display.glue.lcd.off_at p := by
  unfold ppu.display.glue.lcd.off_at
  simp only [sv_dmg_frame, sv_mode3_of, sv_pace, sv_with_pace, sv_line_ready, sv_oam_locks_at,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-! ## The CPU's write to OAM -/

/-- `next` of a `Usize` range short of its end: its start, and the range past it. -/
theorem next_some (it : core.ops.range.Range Usize) (h : it.start.val < it.end.val) :
    ∃ it1 : core.ops.range.Range Usize,
      core.iter.range.IteratorRange.next core.iter.range.StepUsize it = ok (some it.start, it1) ∧
      it1.start.val = it.start.val + 1 ∧ it1.end = it.end := by
  obtain ⟨⟨o, it1⟩, hn, ho, hs, he⟩ :=
    ceres_core.scan.spec_ok_exists (core.iter.range.IteratorRange.next_Usize_some_spec it h)
  subst ho
  exact ⟨it1, hn, hs, he⟩

/-- `next` of a `Usize` range at its end. -/
theorem next_none (it : core.ops.range.Range Usize) (h : ¬ it.start.val < it.end.val) :
    core.iter.range.IteratorRange.next core.iter.range.StepUsize it = ok (none, it) := by
  obtain ⟨⟨o, it1⟩, hn, ho, he⟩ :=
    ceres_core.scan.spec_ok_exists
      (core.iter.range.IteratorRange.next_Usize_none_spec it (by omega))
  subst ho he
  exact hn

theorem bind_congr' {α β : Type} {m : Result α} {f g : α → Result β} (h : ∀ x, f x = g x) :
    Std.bind m f = Std.bind m g := by
  rw [funext h]

theorem sv_set_oam_byte (c : ppu.PpuCore) (v) (i : Usize) (b : U8) :
    ppu.oam_bug.PpuCore.set_oam_byte (svc c v) i b =
      Std.bind (ppu.oam_bug.PpuCore.set_oam_byte c i b) fun c' => ok (svc c' v) := by
  simp only [ppu.oam_bug.PpuCore.set_oam_byte, svc, ppu.oam.Oam.bytes_mut, Array.to_slice_mut,
    lift, bind_ok, Std.bind_assoc, uncurry_apply_pair]
  refine bind_congr' fun x => ?_
  rcases x with ⟨o, back⟩
  cases o <;> simp only [bind_ok, uncurry_apply_pair]

theorem sv_set_oam_word (c : ppu.PpuCore) (v) (i : Usize) (b : U16) :
    ppu.oam_bug.PpuCore.set_oam_word (svc c v) i b =
      Std.bind (ppu.oam_bug.PpuCore.set_oam_word c i b) fun c' => ok (svc c' v) := by
  simp only [ppu.oam_bug.PpuCore.set_oam_word, lift, bind_ok, Std.bind_assoc,
    sv_set_oam_byte]

theorem copy_oam_bytes_loop_step (it : core.ops.range.Range Usize) (c : ppu.PpuCore)
    (dst src : Usize) :
    ppu.oam_bug.PpuCore.copy_oam_bytes_loop it c dst src =
      Std.bind (ppu.oam_bug.PpuCore.copy_oam_bytes_loop.body dst src it c) fun r =>
        match r with
        | .cont (it', c') => ppu.oam_bug.PpuCore.copy_oam_bytes_loop it' c' dst src
        | .done y => ok y := by
  unfold ppu.oam_bug.PpuCore.copy_oam_bytes_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨it', c'⟩ | y <;> rfl

/-- `sv_copy_oam_bytes_loop` of a core `t` that is `c`'s with VRAM replaced. -/
theorem sv_copy_oam_bytes_loop' (dst src : Usize) (it : core.ops.range.Range Usize)
    (c t : ppu.PpuCore) (v) (ht : t = svc c v) :
    ppu.oam_bug.PpuCore.copy_oam_bytes_loop it t dst src =
      Std.bind (ppu.oam_bug.PpuCore.copy_oam_bytes_loop it c dst src) fun c' => ok (svc c' v) := by
  subst ht
  rw [copy_oam_bytes_loop_step, copy_oam_bytes_loop_step]
  unfold ppu.oam_bug.PpuCore.copy_oam_bytes_loop.body
  by_cases hlt : it.start.val < it.end.val
  · obtain ⟨it1, hn, hs, he⟩ := next_some it hlt
    simp only [hn, ppu.oam.Oam.impl.bytes, ppu.oam.Oam.bytes_mut, Array.to_slice_mut, lift,
      bind_ok, Std.bind_assoc, uncurry_apply_pair]
    repeat (refine bind_congr' fun _ => ?_)
    exact sv_copy_oam_bytes_loop' dst src it1 _ _ v rfl
  · simp only [next_none it hlt, bind_ok, uncurry_apply_pair]
termination_by it.end.val - it.start.val
decreasing_by rw [he]; omega

theorem sv_copy_oam_bytes_loop (dst src : Usize) (it : core.ops.range.Range Usize)
    (c : ppu.PpuCore) (v) :
    ppu.oam_bug.PpuCore.copy_oam_bytes_loop it (svc c v) dst src =
      Std.bind (ppu.oam_bug.PpuCore.copy_oam_bytes_loop it c dst src) fun c' => ok (svc c' v) :=
  sv_copy_oam_bytes_loop' dst src it c _ v rfl

theorem sv_write_unusable (c : ppu.PpuCore) (v) (a : U16) (b : U8) :
    ppu.oam_bug.PpuCore.write_unusable (svc c v) a b =
      Std.bind (ppu.oam_bug.PpuCore.write_unusable c a b) fun c' => ok (svc c' v) := by
  simp only [ppu.oam_bug.PpuCore.write_unusable, ppu.oam.Oam.extra_mut, lift, bind_ok,
    Std.bind_assoc, uncurry_apply_pair]
  refine bind_congr' fun o => ?_
  cases o <;> simp only [bind_ok, Std.bind_assoc]
  rfl

theorem sv_copy_oam_bytes (c : ppu.PpuCore) (v) (dst src len : Usize) :
    ppu.oam_bug.PpuCore.copy_oam_bytes (svc c v) dst src len =
      Std.bind (ppu.oam_bug.PpuCore.copy_oam_bytes c dst src len) fun c' => ok (svc c' v) :=
  sv_copy_oam_bytes_loop dst src _ c v

theorem sv_core (p : ppu.Ppu) (v) : (sv p v).core = svc p.core v := rfl

theorem svc_is_cgb_hardware (c : ppu.PpuCore) (v) :
    ppu.display.PpuCore.is_cgb_hardware (svc c v) = ppu.display.PpuCore.is_cgb_hardware c := rfl

theorem svc_oam_byte (c : ppu.PpuCore) (v) (i : Usize) :
    ppu.oam_bug.PpuCore.oam_byte (svc c v) i = ppu.oam_bug.PpuCore.oam_byte c i := rfl

theorem svc_oam_word (c : ppu.PpuCore) (v) (i : Usize) :
    ppu.oam_bug.PpuCore.oam_word (svc c v) i = ppu.oam_bug.PpuCore.oam_word c i := rfl

theorem sv_bug_row (p : ppu.Ppu) (v) :
    ppu.oam_bug.Ppu.bug_row (sv p v) = ppu.oam_bug.Ppu.bug_row p := rfl

theorem sv_cgb_c_oam_write_blocked (p : ppu.Ppu) (v) (b : Bool) :
    ppu.display.cgb_c.Ppu.cgb_c_oam_write_blocked (sv p v) b =
      ppu.display.cgb_c.Ppu.cgb_c_oam_write_blocked p b := rfl

theorem trigger_oam_bug_loop_step (it : core.ops.range.Range Usize) (p : ppu.Ppu) (row : Usize) :
    ppu.oam_bug.Ppu.trigger_oam_bug_loop it p row =
      Std.bind (ppu.oam_bug.Ppu.trigger_oam_bug_loop.body row it p) fun r =>
        match r with
        | .cont (it', p') => ppu.oam_bug.Ppu.trigger_oam_bug_loop it' p' row
        | .done y => ok y := by
  unfold ppu.oam_bug.Ppu.trigger_oam_bug_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨it', p'⟩ | y <;> rfl

theorem sv_trigger_oam_bug_loop' (row : Usize) (it : core.ops.range.Range Usize)
    (p t : ppu.Ppu) (v) (ht : t = sv p v) :
    ppu.oam_bug.Ppu.trigger_oam_bug_loop it t row =
      Std.bind (ppu.oam_bug.Ppu.trigger_oam_bug_loop it p row) fun q => ok (sv q v) := by
  subst ht
  rw [trigger_oam_bug_loop_step, trigger_oam_bug_loop_step]
  unfold ppu.oam_bug.Ppu.trigger_oam_bug_loop.body
  by_cases hlt : it.start.val < it.end.val
  · obtain ⟨it1, hn, hs, he⟩ := next_some it hlt
    simp only [hn, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, sv_core, svc_oam_byte, sv_set_oam_byte,
      bind_ok, Std.bind_assoc, uncurry_apply_pair]
    repeat (refine bind_congr' fun _ => ?_)
    exact sv_trigger_oam_bug_loop' row it1 _ _ v rfl
  · simp only [next_none it hlt, bind_ok, uncurry_apply_pair]
termination_by it.end.val - it.start.val
decreasing_by rw [he]; omega

theorem sv_trigger_oam_bug (p : ppu.Ppu) (v) (a : U16) :
    ppu.oam_bug.Ppu.trigger_oam_bug (sv p v) a =
      Std.bind (ppu.oam_bug.Ppu.trigger_oam_bug p a) fun q => ok (sv q v) := by
  unfold ppu.oam_bug.Ppu.trigger_oam_bug
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, sv_core, svc_is_cgb_hardware, sv_bug_row,
    svc_oam_word, sv_set_oam_word, bind_ok, Std.bind_assoc, uncurry_apply_pair]
  refine bind_congr' fun b => ?_
  cases b
  · simp only [Bool.false_eq_true, ↓reduceIte, Std.bind_assoc]
    refine bind_congr' fun b1 => ?_
    cases b1
    · simp only [Bool.false_eq_true, ↓reduceIte, bind_ok]
    · simp only [↓reduceIte, Std.bind_assoc]
      refine bind_congr' fun o => ?_
      cases o
      · simp only [bind_ok]
      · simp only [Std.bind_assoc]
        repeat (refine bind_congr' fun _ => ?_)
        exact sv_trigger_oam_bug_loop' _ _ _ _ v rfl
  · simp only [↓reduceIte, bind_ok]

/-- A bind whose first computation is another's, mapped by `g`. -/
theorem bind_frame {α β γ : Type} {m1 : Result α} {m2 : Result β} {g : β → α}
    {k1 : α → Result γ} {k2 : β → Result γ} (h : m1 = Std.bind m2 fun q => ok (g q))
    (hk : ∀ q, k1 (g q) = k2 q) : Std.bind m1 k1 = Std.bind m2 k2 := by
  rw [h, Std.bind_assoc]
  exact bind_congr' fun q => by rw [bind_ok]; exact hk q

theorem cpu_write_oam_area_loop0_step (it : core.ops.range.Range Usize) (p : ppu.Ppu)
    (low : Usize) :
    ppu.oam_bug.Ppu.cpu_write_oam_area_loop0 it p low =
      Std.bind (ppu.oam_bug.Ppu.cpu_write_oam_area_loop0.body low it p) fun r =>
        match r with
        | .cont (it', p') => ppu.oam_bug.Ppu.cpu_write_oam_area_loop0 it' p' low
        | .done y => ok y := by
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop0
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨it', p'⟩ | y <;> rfl

theorem sv_cpu_write_oam_area_loop0 (low : Usize) (it : core.ops.range.Range Usize)
    (p t : ppu.Ppu) (v) (ht : t = sv p v) :
    ppu.oam_bug.Ppu.cpu_write_oam_area_loop0 it t low =
      Std.bind (ppu.oam_bug.Ppu.cpu_write_oam_area_loop0 it p low) fun q => ok (sv q v) := by
  subst ht
  rw [cpu_write_oam_area_loop0_step, cpu_write_oam_area_loop0_step]
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop0.body
  by_cases hlt : it.start.val < it.end.val
  · obtain ⟨it1, hn, hs, he⟩ := next_some it hlt
    simp only [hn, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, sv_core, ppu.oam.Oam.impl.bytes,
      ppu.oam.Oam.bytes_mut, Array.to_slice_mut, lift, bind_ok, Std.bind_assoc,
      uncurry_apply_pair]
    repeat (refine bind_congr' fun _ => ?_)
    exact sv_cpu_write_oam_area_loop0 low it1 _ _ v rfl
  · simp only [next_none it hlt, bind_ok, uncurry_apply_pair]
termination_by it.end.val - it.start.val
decreasing_by rw [he]; omega

theorem cpu_write_oam_area_loop1_step (it : core.ops.range.Range Usize) (p : ppu.Ppu)
    (low : Usize) :
    ppu.oam_bug.Ppu.cpu_write_oam_area_loop1 it p low =
      Std.bind (ppu.oam_bug.Ppu.cpu_write_oam_area_loop1.body low it p) fun r =>
        match r with
        | .cont (it', p') => ppu.oam_bug.Ppu.cpu_write_oam_area_loop1 it' p' low
        | .done y => ok y := by
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop1
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨it', p'⟩ | y <;> rfl

theorem sv_cpu_write_oam_area_loop1 (low : Usize) (it : core.ops.range.Range Usize)
    (p t : ppu.Ppu) (v) (ht : t = sv p v) :
    ppu.oam_bug.Ppu.cpu_write_oam_area_loop1 it t low =
      Std.bind (ppu.oam_bug.Ppu.cpu_write_oam_area_loop1 it p low) fun q => ok (sv q v) := by
  subst ht
  rw [cpu_write_oam_area_loop1_step, cpu_write_oam_area_loop1_step]
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop1.body
  by_cases hlt : it.start.val < it.end.val
  · obtain ⟨it1, hn, hs, he⟩ := next_some it hlt
    simp only [hn, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, sv_core, ppu.oam.Oam.impl.bytes,
      ppu.oam.Oam.bytes_mut, Array.to_slice_mut, lift, bind_ok, Std.bind_assoc,
      uncurry_apply_pair]
    repeat (refine bind_congr' fun _ => ?_)
    exact sv_cpu_write_oam_area_loop1 low it1 _ _ v rfl
  · simp only [next_none it hlt, bind_ok, uncurry_apply_pair]
termination_by it.end.val - it.start.val
decreasing_by rw [he]; omega

theorem cpu_write_oam_area_loop2_step (it : core.ops.range.Range Usize) (p : ppu.Ppu)
    (low : Usize) :
    ppu.oam_bug.Ppu.cpu_write_oam_area_loop2 it p low =
      Std.bind (ppu.oam_bug.Ppu.cpu_write_oam_area_loop2.body low it p) fun r =>
        match r with
        | .cont (it', p') => ppu.oam_bug.Ppu.cpu_write_oam_area_loop2 it' p' low
        | .done y => ok y := by
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop2
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨it', p'⟩ | y <;> rfl

theorem sv_cpu_write_oam_area_loop2 (low : Usize) (it : core.ops.range.Range Usize)
    (p t : ppu.Ppu) (v) (ht : t = sv p v) :
    ppu.oam_bug.Ppu.cpu_write_oam_area_loop2 it t low =
      Std.bind (ppu.oam_bug.Ppu.cpu_write_oam_area_loop2 it p low) fun q => ok (sv q v) := by
  subst ht
  rw [cpu_write_oam_area_loop2_step, cpu_write_oam_area_loop2_step]
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area_loop2.body
  by_cases hlt : it.start.val < it.end.val
  · obtain ⟨it1, hn, hs, he⟩ := next_some it hlt
    simp only [hn, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, sv_core, ppu.oam.Oam.impl.bytes,
      ppu.oam.Oam.bytes_mut, Array.to_slice_mut, lift, bind_ok, Std.bind_assoc,
      uncurry_apply_pair]
    repeat (refine bind_congr' fun _ => ?_)
    exact sv_cpu_write_oam_area_loop2 low it1 _ _ v rfl
  · simp only [next_none it hlt, bind_ok, uncurry_apply_pair]
termination_by it.end.val - it.start.val
decreasing_by rw [he]; omega

/-- The CPU's write to OAM, of a PPU with another VRAM: the write of the PPU,
VRAM replaced. -/
theorem sv_cpu_write_oam_area (p : ppu.Ppu) (v) (a : U16) (b : U8) (d : Bool) :
    ppu.oam_bug.Ppu.cpu_write_oam_area (sv p v) a b d =
      Std.bind (ppu.oam_bug.Ppu.cpu_write_oam_area p a b d) fun q => ok (sv q v) := by
  unfold ppu.oam_bug.Ppu.cpu_write_oam_area
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    ppu.Ppu.Insts.CoreOpsDerefDerefMutPpuCore.deref_mut, sv_core, svc_is_cgb_hardware,
    sv_cgb_c_oam_write_blocked, sv_trigger_oam_bug, sv_write_unusable,
    ppu.oam.Oam.bytes_mut, Array.to_slice_mut, lift, bind_ok, Std.bind_assoc,
    uncurry_apply_pair]
  refine bind_congr' fun ca => ?_
  refine bind_congr' fun bl => ?_
  cases bl
  swap
  · simp only [↓reduceIte]
  cases d
  swap
  · simp only [Bool.false_eq_true, ↓reduceIte, bind_ok]
  simp only [Bool.false_eq_true, ↓reduceIte, Std.bind_assoc]
  refine bind_congr' fun cgb => ?_
  cases cgb
  swap
  · by_cases hu : a < memory.UNUSABLE_START
    · simp only [hu, ↓reduceIte, Std.bind_assoc, bind_ok]
      refine bind_congr' fun _ => ?_
      rfl
    · simp only [hu, ↓reduceIte, Std.bind_assoc, bind_ok]
      refine bind_congr' fun _ => ?_
      rfl
  simp only [Bool.false_eq_true, ↓reduceIte]
  by_cases hu : a < memory.UNUSABLE_START
  · simp only [hu, ↓reduceIte, Std.bind_assoc]
    refine bind_congr' fun r => ?_
    by_cases hr : r = 160#u8
    · simp only [hr, ↓reduceIte, Std.bind_assoc]
      refine bind_frame (sv_cpu_write_oam_area_loop0 _ _ _ _ v rfl) fun q => ?_
      simp only [sv_core]
      refine bind_congr' fun _ => ?_
      refine bind_congr' fun r2 => ?_
      by_cases h0 : r2 = 0#u8
      · simp only [h0, ↓reduceIte, Std.bind_assoc]
        refine bind_frame (sv_cpu_write_oam_area_loop1 _ _ _ _ v rfl) fun q3 => ?_
        simp only [sv_core, sv_copy_oam_bytes, Std.bind_assoc, bind_ok]
        repeat (refine bind_congr' fun _ => ?_)
        rfl
      · simp only [h0, ↓reduceIte, bind_ok]
        rfl
    · simp only [hr, ↓reduceIte, Std.bind_assoc]
      refine bind_congr' fun _ => ?_
      refine bind_congr' fun r2 => ?_
      by_cases h0 : r2 = 0#u8
      · simp only [h0, ↓reduceIte, Std.bind_assoc]
        refine bind_frame (sv_cpu_write_oam_area_loop2 _ _ _ _ v rfl) fun q3 => ?_
        simp only [sv_core, sv_copy_oam_bytes, Std.bind_assoc, bind_ok]
        repeat (refine bind_congr' fun _ => ?_)
        rfl
      · simp only [h0, ↓reduceIte, bind_ok]
        rfl
  · simp only [hu, ↓reduceIte, Std.bind_assoc]
    refine bind_congr' fun r => ?_
    by_cases h0 : r = 0#u8
    · simp only [h0, ↓reduceIte, Std.bind_assoc, bind_ok]
      repeat (refine bind_congr' fun _ => ?_)
      rfl
    · simp only [h0, ↓reduceIte, bind_ok]

end ceres_core.vram_frame
