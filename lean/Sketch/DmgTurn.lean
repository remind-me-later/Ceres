import Sketch.DmgMcycle
open Aeneas Aeneas.Std Result

/-!
# The objects turned on or off between two of mode 3's dots

Mode 3's loop holds LCDC's object bit (`Mode3Loop::objects_enabled`), as the
PPU's LCDC has it. The CPU can turn it with no object at hand on either side
(`clear_of_objects`): the pair stays related, the bit turned, which Kani
proves (`KaniObjectsTurned`), and ceres's write finds nothing to act on
(`Unread`): no object's fetch to abort, no object just passed.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ppu.display.background.relation ceres_core.mode3

/-- The loop's LCDC bits are those of the PPU that holds it. -/
theorem loop_of_bits {p : ppu.Ppu} {l} (hm : p.core.model = .DmgB) (h : ppu.display.glue.loop_of p = ok l) :
    l.objects_enabled = (p.core.lcdc &&& 2#u8 != 0#u8) ∧
      l.window_enabled = (p.core.lcdc &&& 32#u8 != 0#u8) ∧ l.mixer_scx = p.core.mixer_scx := by
  unfold ppu.display.glue.loop_of at h
  simp only [ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.window_enabled, lift, bind_ok,
    ppu.LCDC_OBJ_EN_B, ppu.LCDC_WIN_EN_B, ppu.display.PpuCore.is_cgb_hardware, hm,
    Model.is_cgb_hardware] at h
  have e : (if (p.core.lcdc &&& 2#u8 != 0#u8) = true then ok true else ok false) =
      ok (α := Bool) (p.core.lcdc &&& 2#u8 != 0#u8) := by
    cases (p.core.lcdc &&& 2#u8 != 0#u8) <;> rfl
  simp only [e, bind_ok] at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  rw [Result.ok.injEq] at h
  subst h
  exact ⟨rfl, rfl, rfl⟩

/-- The line's end leaves them. -/
theorem finish_bits {l l' : Mode3Loop} {line} (h : ceres_core.glue.finish l line = ok l') :
    l'.objects_enabled = l.objects_enabled ∧ l'.window_enabled = l.window_enabled ∧
      l'.mixer_scx = l.mixer_scx := by
  unfold ceres_core.glue.finish at h
  obtain ⟨d, -, h⟩ := bind_eq_ok h
  cases d
  · simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h
    subst h
    exact ⟨rfl, rfl, rfl⟩
  · simp only [↓reduceIte] at h
    unfold ppu.display.glue.line_done at h
    obtain ⟨⟨b, bg⟩, -, h⟩ := bind_eq_ok h
    repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    rw [Result.ok.injEq] at h
    subst h
    exact ⟨rfl, rfl, rfl⟩

/-- The loop with the objects' bit `b`. -/
def withObjects (l : Mode3Loop) (b : Bool) : Mode3Loop := { l with objects_enabled := b }

/-- The line's end leaves the bit, and does not read it. -/
theorem finish_objects {l l' : Mode3Loop} {line : U8} (b : Bool) (h : finish l line = ok l') :
    finish (withObjects l b) line = ok (withObjects l' b) := by
  unfold finish at h ⊢
  have e : (withObjects l b).pace = l.pace := rfl
  obtain ⟨d, hd, h⟩ := bind_eq_ok h
  rw [e, hd, bind_ok]
  cases d
  · simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h ⊢
    rw [h]
  · simp only [↓reduceIte] at h ⊢
    unfold ppu.display.glue.line_done at h ⊢
    obtain ⟨⟨b1, bg⟩, h1, h⟩ := bind_eq_ok h
    obtain ⟨f, h2, h⟩ := bind_eq_ok h
    obtain ⟨i, h3, h⟩ := bind_eq_ok h
    obtain ⟨w, h4, h⟩ := bind_eq_ok h
    obtain ⟨w1, h5, h⟩ := bind_eq_ok h
    simp only [Aeneas.Std.uncurry_apply_pair] at h2
    simp only [withObjects, h1, bind_ok, Aeneas.Std.uncurry_apply_pair]
    rw [h2, bind_ok, h3, bind_ok, h4, bind_ok, h5, bind_ok]
    rw [Result.ok.injEq] at h
    rw [← h]

/-- The CPU's pending writes leave the pipeline's position and the objects'
turning on. -/
theorem take_position {m m' : ppu.display.Mode3} {e} (h : ppu.display.Mode3.take m e = ok m') :
    m'.run.bg.position = m.run.bg.position ∧
      m'.run.objects_turned_on = m.run.objects_turned_on := by
  unfold ppu.display.Mode3.take at h
  obtain ⟨m1, h1, h⟩ := bind_eq_ok h
  obtain ⟨m2, h2, h⟩ := bind_eq_ok h
  obtain ⟨m3, h3, h⟩ := bind_eq_ok h
  obtain ⟨m4, h4, h⟩ := bind_eq_ok h
  have k1 : m1.run.bg.position = m.run.bg.position ∧
      m1.run.objects_turned_on = m.run.objects_turned_on := by
    split at h1
    · simp only [ppu.display.Mode3Run.lcdc_landed_early, bind_ok, Result.ok.injEq] at h1
      subst h1; exact ⟨rfl, rfl⟩
    · cases Result.ok_injective h1; exact ⟨rfl, rfl⟩
  have k2 : m2.run.bg.position = m1.run.bg.position ∧
      m2.run.objects_turned_on = m1.run.objects_turned_on := by
    split at h2
    · simp only [ppu.display.Mode3.abort_object_fetch, Result.ok.injEq] at h2
      subst h2; exact ⟨rfl, rfl⟩
    · cases Result.ok_injective h2; exact ⟨rfl, rfl⟩
  have k3 : m3.run.bg.position = m2.run.bg.position ∧
      m3.run.objects_turned_on = m2.run.objects_turned_on := by
    split at h3
    · obtain ⟨r, hr, h3⟩ := bind_eq_ok h3
      cases Result.ok_injective h3
      unfold ppu.display.window.Mode3Run.note_window_disable at hr
      split at hr <;> cases Result.ok_injective hr <;> exact ⟨rfl, rfl⟩
    · cases Result.ok_injective h3; exact ⟨rfl, rfl⟩
  have k4 : m4.run.bg.position = m3.run.bg.position ∧
      m4.run.objects_turned_on = m3.run.objects_turned_on := by
    split at h4
    · unfold ppu.display.window.Mode3.cancel_window_start at h4
      split at h4
      · split at h4
        · obtain ⟨b, -, h4⟩ := bind_eq_ok h4
          split at h4
          · cases ho : m3.run.window.saved with
            | none =>
              simp only [ho, core.option.Option.take] at h4
              cases Result.ok_injective h4; exact ⟨rfl, rfl⟩
            | some t =>
              obtain ⟨t1, t2, t3⟩ := t
              simp only [ho, core.option.Option.take] at h4
              cases Result.ok_injective h4; exact ⟨rfl, rfl⟩
          · cases Result.ok_injective h4; exact ⟨rfl, rfl⟩
        · cases Result.ok_injective h4; exact ⟨rfl, rfl⟩
      · cases Result.ok_injective h4; exact ⟨rfl, rfl⟩
    · cases Result.ok_injective h4; exact ⟨rfl, rfl⟩
  have k5 : m'.run.bg.position = m4.run.bg.position ∧
      m'.run.objects_turned_on = m4.run.objects_turned_on := by
    split at h <;> cases Result.ok_injective h <;> exact ⟨rfl, rfl⟩
  exact ⟨k5.1.trans (k4.1.trans (k3.1.trans (k2.1.trans k1.1))),
    k5.2.trans (k4.2.trans (k3.2.trans (k2.2.trans k1.2)))⟩

/-- The loop the glue reads has them as the PPU has. -/
theorem mode3_of_position {p : ppu.Ppu} {m} (h : ppu.display.glue.mode3_of p = ok m) :
    m.run.bg.position = p.mode3.run.bg.position ∧
      m.run.objects_turned_on = p.mode3.run.objects_turned_on := by
  unfold ppu.display.glue.mode3_of at h
  obtain ⟨m0, h0, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨t1, t2⟩ := take_position h
  unfold ppu.display.glue.copy_mode3 at h0
  obtain ⟨_, -, h0⟩ := bind_eq_ok h0
  obtain ⟨bg, hbg, h0⟩ := bind_eq_ok h0
  obtain ⟨_, -, h0⟩ := bind_eq_ok h0
  cases Result.ok_injective h0
  refine ⟨t1.trans ?_, t2⟩
  unfold ppu.display.background.Background.Insts.CoreCloneClone.clone at hbg
  simp only [lift, bind_ok, core.clone.impls.CloneU8.clone] at hbg
  obtain ⟨_, -, hbg⟩ := bind_eq_ok hbg
  obtain ⟨_, -, hbg⟩ := bind_eq_ok hbg
  cases Result.ok_injective hbg
  rfl

/-- LCDC's write of the objects' bit finds nothing to act on in ceres's loop:
no object's fetch to abort, no object just passed. -/
def Unread (p : ppu.Ppu) : Prop :=
  p.mode3.run.fetching_object = false ∧ p.mode3.run.objects_turned_on = false ∧
    ppu.display.Mode3Run.passed_object p.mode3.run = ok false

/-- Between two dots with no object at hand it finds none. -/
theorem clear_unread {c : CerFull} {net g} (hi : CerInv (toLine c))
    (hc : objects.clear_of_objects c.loop net g = ok true) (hs : c.ppu.pace.state = .Mode3) :
    Unread c.ppu := by
  obtain ⟨hd, ⟨r, -, hf⟩, -⟩ := hi
  simp only [toLine] at hd hf
  obtain ⟨l, hl⟩ := dot_done_loop hd
  rw [hl] at hf
  have hp := (loop_of_pace hl).1
  -- The line not drawn, the loop is the PPU's own.
  have hcl : c.loop = l := by
    unfold finish at hf
    obtain ⟨d, hdr, hf⟩ := bind_eq_ok hf
    cases d
    · simpa only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] using hf
    · simp only [↓reduceIte] at hf
      have hpl : l.pace = c.loop.pace := by
        unfold ppu.display.glue.line_done at hf
        obtain ⟨⟨_, _⟩, -, hf⟩ := bind_eq_ok hf
        repeat (obtain ⟨_, -, hf⟩ := bind_eq_ok hf)
        rw [Result.ok.injEq] at hf
        rw [← hf]
      rw [← hpl] at hdr
      unfold ppu.display.background.relation.drawn at hdr
      rw [hp, hs] at hdr
      simp at hdr
  obtain ⟨-, hm, -⟩ := loop_of_parts hl
  rw [hcl] at hc
  obtain ⟨ho, -⟩ := mode3_of_parts hm
  obtain ⟨hpos, htu⟩ := mode3_of_position hm
  have hfe := mode3_of_fetching hm
  have hin := (dot_done_parts hd).1
  unfold objects.clear_of_objects at hc
  obtain ⟨_, -, hc⟩ := bind_eq_ok hc
  obtain ⟨b, hb, hc⟩ := bind_eq_ok hc
  repeat (obtain ⟨_, -, hc⟩ := bind_eq_ok hc)
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at hc
  refine ⟨?_, ?_, ?_⟩
  · rw [← hfe]; exact hc.1.1.1.1.1.1
  · rw [← htu]
    unfold ppu.display.glue.in_frame at hin
    rw [hm] at hin
    simp only [bind_ok] at hin
    repeat (obtain ⟨_, -, hin⟩ := bind_eq_ok hin)
    simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at hin
    simp [hin]
  · have : b = false := hc.1.1.1.1.1.2
    rw [← this, ← hb]
    unfold ppu.display.Mode3Run.passed_object ppu.display.background.Background.object_match_x
    rw [ho, hpos]

/-- With no object fetched, a write of LCDC aborts none. -/
theorem abort_idle (q : ppu.Ppu) (val : U8) (hf : q.mode3.run.fetching_object = false) :
    ppu.display.objects.Ppu.abort_object_fetch_on_obj_disable q val = ok q := by
  obtain ⟨hw, ehw⟩ : ∃ b, ppu.display.PpuCore.is_cgb_hardware q.core = ok b := by
    unfold ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    cases q.core.model <;> exact ⟨_, rfl⟩
  unfold ppu.display.objects.Ppu.abort_object_fetch_on_obj_disable
  simp only [Aeneas.Std.bind_ok, lift, hf, ehw]
  split_ifs <;> simp_all

/-- With nothing to act on, nor does turning the objects on have the loop count
twice. -/
theorem note_unread (q : ppu.Ppu) (val : U8) (h : Unread q) :
    ppu.display.objects.Ppu.note_objects_turned_on q val = ok q := by
  obtain ⟨hw, ehw⟩ : ∃ b, ppu.display.PpuCore.is_cgb_hardware q.core = ok b := by
    unfold ppu.display.PpuCore.is_cgb_hardware Model.is_cgb_hardware
    cases q.core.model <;> exact ⟨_, rfl⟩
  obtain ⟨-, h2, h3⟩ := h
  have ht : ppu.display.Mode3Run.turn_objects_on q.mode3.run = ok q.mode3.run := by
    unfold ppu.display.Mode3Run.turn_objects_on
    rw [h3, bind_ok, ← h2]
  unfold ppu.display.objects.Ppu.note_objects_turned_on
  simp only [ehw, lift, Bind.bind, Aeneas.Std.bind_ok, ht]
  cases hw <;> simp only [Bool.false_eq_true, if_false, if_true]
  split_ifs <;> first
    | rfl
    | (generalize hs : q.pace.state = st
       cases st <;> simp only [Aeneas.Std.bind_ok, Aeneas.Std.uncurry_apply_pair,
         Bool.false_eq_true, if_false, if_true] <;>
         (obtain ⟨⟨st, wait, cfl, ix, sz⟩, m3, core⟩ := q; dsimp only at hs; subst hs; rfl))

/-- A related pair with no object at hand stays related, the bit turned. -/
theorem related_turned (kT : KaniObjectsTurned) {l : Mode3Loop} {net g}
    (hr : related l net g = ok true) (hc : objects.clear_of_objects l net g = ok true) :
    related (withObjects l (!l.objects_enabled)) net g = ok true := by
  obtain ⟨l', h⟩ := kT l net g
  unfold turning_objects_agrees at h
  simp only [hr, hc, bind_ok, ↓reduceIte] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  rw [Result.ok.injEq, Prod.mk.injEq] at h
  rw [← h.1, ← hb]
  unfold withObjects
  cases l.objects_enabled <;> rfl

end ceres_core.sketch.dmg.line
