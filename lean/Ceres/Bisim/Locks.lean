import Ceres.Bisim.Scan

open Aeneas Aeneas.Std Result

/-!
# The CPU's locks, as the state machine's state has them

Ceres's CPU locks on OAM, VRAM and the CGB palettes, and the OAM row its
search accessed last, are functions of the state the state machine sleeps
in, the search's index, the model and the speed the locks were set under
(`display/locks.rs`): `Ppu::cpu_locks` and `Ppu::accessed_oam_row`, which
always succeed. `locksOf` and `rowOf` name what they give, which the proofs
read in place of the flags ceres once kept; a fact about them at a state
comes from unfolding (`cpu_locks_eq`, `accessed_oam_row_eq`).
-/

namespace ceres_core.bisim

theorem model_ge_cgb_d_ok (m : Model) : ∃ b, ppu.display.model_ge_cgb_d m = ok b := by
  cases m <;> simp [ppu.display.model_ge_cgb_d]

theorem is_cgb_hardware_ok (m : Model) : ∃ c, Model.is_cgb_hardware m = ok c := by
  cases m <;> simp [Model.is_cgb_hardware]

theorem locks_ok (s : ppu.display.state.State) (i : U8) (cgb d ds : Bool) :
    ∃ l, ppu.display.locks.locks s i cgb d ds = ok l := by
  cases s <;> simp only [ppu.display.locks.locks] <;> (try split) <;> exact ⟨_, rfl⟩

theorem oam_row_ok (s : ppu.display.state.State) (i : U8) (cgb : Bool) :
    ∃ r, ppu.display.locks.oam_row s i cgb = ok r := by
  cases s <;> simp only [ppu.display.locks.oam_row] <;> (try split) <;> (try split) <;>
    (try exact ⟨_, rfl⟩)
  all_goals
    rename_i h
    obtain ⟨j, hj, -⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.sub_spec (x := i) (y := 1#u8) (by scalar_tac))
    simp [hj, lift]

theorem cpu_locks_ok (p : ppu.Ppu) : ∃ l, ppu.display.locks.Ppu.cpu_locks p = ok l := by
  obtain ⟨b, hb⟩ := model_ge_cgb_d_ok p.core.model
  obtain ⟨c, hc⟩ := is_cgb_hardware_ok p.core.model
  obtain ⟨l, hl⟩ := locks_ok p.pace.state p.pace.scan_index c b p.core.d.locks_double_speed
  exact ⟨l, by simp [ppu.display.locks.Ppu.cpu_locks, ppu.display.Pace.impl.state,
    ppu.display.PpuCore.is_cgb_hardware, hb, hc, hl]⟩

theorem accessed_oam_row_ok (p : ppu.Ppu) :
    ∃ r, ppu.display.locks.Ppu.accessed_oam_row p = ok r := by
  obtain ⟨c, hc⟩ := is_cgb_hardware_ok p.core.model
  obtain ⟨r, hr⟩ := oam_row_ok p.pace.state p.pace.scan_index c
  exact ⟨r, by simp [ppu.display.locks.Ppu.accessed_oam_row, ppu.display.Pace.impl.state,
    ppu.display.PpuCore.is_cgb_hardware, hc, hr]⟩

/-- The CPU's locks now, as `Ppu::cpu_locks` gives them. -/
noncomputable def locksOf (p : ppu.Ppu) : ppu.display.bus.CpuAccess :=
  Classical.choose (cpu_locks_ok p)

/-- The OAM row the search accessed last, as `Ppu::accessed_oam_row` gives it. -/
noncomputable def rowOf (p : ppu.Ppu) : U8 :=
  Classical.choose (accessed_oam_row_ok p)

theorem cpu_locks_eq (p : ppu.Ppu) : ppu.display.locks.Ppu.cpu_locks p = ok (locksOf p) :=
  Classical.choose_spec (cpu_locks_ok p)

theorem accessed_oam_row_eq (p : ppu.Ppu) :
    ppu.display.locks.Ppu.accessed_oam_row p = ok (rowOf p) :=
  Classical.choose_spec (accessed_oam_row_ok p)

/-- What `locks` gives a DMG, read off at its state: `cpu_locks` with the model
and the speed latch unfolded. -/
theorem locksOf_dmg {p : ppu.Ppu} (hm : p.core.model = .DmgB) :
    ppu.display.locks.locks p.pace.state p.pace.scan_index false false
      p.core.d.locks_double_speed = ok (locksOf p) := by
  have h := cpu_locks_eq p
  simpa [ppu.display.locks.Ppu.cpu_locks, ppu.display.Pace.impl.state,
    ppu.display.PpuCore.is_cgb_hardware, ppu.display.model_ge_cgb_d, hm,
    Model.is_cgb_hardware] using h

/-- What `oam_row` gives a DMG, at its state. -/
theorem rowOf_dmg {p : ppu.Ppu} (hm : p.core.model = .DmgB) :
    ppu.display.locks.oam_row p.pace.state p.pace.scan_index false = ok (rowOf p) := by
  have h := accessed_oam_row_eq p
  simpa [ppu.display.locks.Ppu.accessed_oam_row, ppu.display.Pace.impl.state,
    ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware] using h

/-- The row reads the state and the model alone: a core with the same model
gives the same. -/
@[simp] theorem rowOf_core (p : ppu.Ppu) (c : ppu.PpuCore) (hm : c.model = p.core.model) :
    rowOf { pace := p.pace, mode3 := p.mode3, core := c } = rowOf p := by
  have h1 := accessed_oam_row_eq { pace := p.pace, mode3 := p.mode3, core := c }
  have h2 := accessed_oam_row_eq p
  have he : ppu.display.locks.Ppu.accessed_oam_row { pace := p.pace, mode3 := p.mode3, core := c } =
      ppu.display.locks.Ppu.accessed_oam_row p := by
    simp [ppu.display.locks.Ppu.accessed_oam_row, ppu.display.PpuCore.is_cgb_hardware, hm]
  rw [he, h2] at h1
  simpa using h1.symm

/-- The locks read the state, the model and the speed latch alone. -/
@[simp] theorem locksOf_core (p : ppu.Ppu) (c : ppu.PpuCore) (hm : c.model = p.core.model)
    (hd : c.d.locks_double_speed = p.core.d.locks_double_speed) :
    locksOf { pace := p.pace, mode3 := p.mode3, core := c } = locksOf p := by
  have h1 := cpu_locks_eq { pace := p.pace, mode3 := p.mode3, core := c }
  have h2 := cpu_locks_eq p
  have he : ppu.display.locks.Ppu.cpu_locks { pace := p.pace, mode3 := p.mode3, core := c } =
      ppu.display.locks.Ppu.cpu_locks p := by
    simp [ppu.display.locks.Ppu.cpu_locks, ppu.display.PpuCore.is_cgb_hardware, hm, hd]
  rw [he, h2] at h1
  simpa using h1.symm

/-- What the glue's frames keep of the locks (`glue::oam_locks_at`): a DMG's,
the search's index in range, and the speed latch single. -/
theorem oam_locks_at_iff {p : ppu.Ppu} :
    ppu.display.glue.oam_locks_at p = ok true ↔
      p.core.model = .DmgB ∧ p.pace.scan_index ≤ 40#u8 ∧
        p.core.d.locks_double_speed = false := by
  unfold ppu.display.glue.oam_locks_at
  cases hm : p.core.model <;>
    simp [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Model.Insts.CoreCmpPartialEqModel.eq,
      Model.read_discriminant, hm]

/-- A DMG's locks in the glue's frames: `locks` at its state, single speed. -/
theorem locksOf_frame {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true) :
    ppu.display.locks.locks p.pace.state p.pace.scan_index false false false =
      ok (locksOf p) := by
  obtain ⟨hm, -, hd⟩ := oam_locks_at_iff.mp hl
  have h := locksOf_dmg hm
  rwa [hd] at h

/-- The locks of two PPUs alike in state, search index, model and speed latch. -/
theorem locksOf_congr {p q : ppu.Ppu} (hs : q.pace.state = p.pace.state)
    (hi : q.pace.scan_index = p.pace.scan_index) (hm : q.core.model = p.core.model)
    (hd : q.core.d.locks_double_speed = p.core.d.locks_double_speed) : locksOf q = locksOf p := by
  have h1 := cpu_locks_eq q
  have h2 := cpu_locks_eq p
  have he : ppu.display.locks.Ppu.cpu_locks q = ppu.display.locks.Ppu.cpu_locks p := by
    simp [ppu.display.locks.Ppu.cpu_locks, ppu.display.Pace.impl.state,
      ppu.display.PpuCore.is_cgb_hardware, hs, hi, hm, hd]
  rw [he, h2] at h1
  simpa using h1.symm

/-- The rows of two PPUs alike in state, search index and model. -/
theorem rowOf_congr {p q : ppu.Ppu} (hs : q.pace.state = p.pace.state)
    (hi : q.pace.scan_index = p.pace.scan_index) (hm : q.core.model = p.core.model) :
    rowOf q = rowOf p := by
  have h1 := accessed_oam_row_eq q
  have h2 := accessed_oam_row_eq p
  have he : ppu.display.locks.Ppu.accessed_oam_row q =
      ppu.display.locks.Ppu.accessed_oam_row p := by
    simp [ppu.display.locks.Ppu.accessed_oam_row, ppu.display.Pace.impl.state,
      ppu.display.PpuCore.is_cgb_hardware, hs, hi, hm]
  rw [he, h2] at h1
  simpa using h1.symm

end ceres_core.bisim
