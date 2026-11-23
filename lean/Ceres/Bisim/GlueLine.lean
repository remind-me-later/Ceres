import Ceres.Bisim.GlueNext
open Aeneas Aeneas.Std Result

/-!
# Ceres's line in mode 3

Ceres's side of `Sketch/DmgMode3.lean`'s `Mode3InLine`, on the real PPU.
The line holds the PPU, the loop the mode 3 relation relates (a ghost: once
the loop has drawn the line, the PPU has also ended it, `finish`), and the
lead-in's restarts so far (`CerLine`). Its dot (`cerLineDot`) runs the
PPU's dot, the mixer's SCX the dot input's (the CPU's other register
writes in mode 3 are left out), beside the loop's (its first at
`Mode3Start`), on the reads the PPU makes (`cerIn`).

From the scan's end (`CerStartInv`, the loop as `start_before` has it) and
between two dots of mode 3 (`CerInv`, the loop related to the netlist's
pipeline), the line's dot gives what the loop's gives, the loop beside the
PPU after it, and leaves the line as the next dot takes it
(`cer_line_start`, `cer_line_dot`: `Mode3InLine`'s `hCs` and `hC`, ceres's
side); or the line leaves the dot out (`CerK`): WY matched in it
(`window-armed-in-mode3`), or it restarted the lead-in an eighth time
(`lead-in-restarts-few`). Once the loop has drawn the line, the PPU's dot
runs (HBlank's relation takes no more).
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue
open ceres_core.bisim (bind_eq_ok)

/-- The PPU with the mixer's SCX the dot's. -/
def withMixer (p : ppu.Ppu) (m : U8) : ppu.Ppu :=
  { p with core := { p.core with mixer_scx := m } }

/-- The loop the PPU holds, with the mixer's SCX the dot's. -/
theorem loop_of_mixer {p : ppu.Ppu} {l} (h : loop_of p = ok l) (m : U8) :
    loop_of (withMixer p m) = ok { l with mixer_scx := m } := by
  have e1 : ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled
      (withMixer p m).core =
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled p.core := rfl
  have e2 : ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled
      (withMixer p m).core =
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled p.core := rfl
  have e3 : ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.wx (withMixer p m).core =
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.wx p.core := rfl
  unfold loop_of at h ⊢
  rw [e1, e2, e3]
  obtain ⟨pace, hp, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  obtain ⟨f, hf, h⟩ := bind_eq_ok h
  obtain ⟨i, hi, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  obtain ⟨i1, hi1, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx,
    Result.ok.injEq] at hi
  subst hi
  simp only [Result.ok.injEq] at h
  subst h
  simp [withMixer, hp, hf, hb, hb1, hi1, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx]

/-- The mixer's SCX is no part of the PPU in the line. -/
theorem in_frame_mixer {p : ppu.Ppu} {l} (hl : loop_of p = ok l) (m : U8) :
    in_frame (withMixer p m) = in_frame p := by
  have hof : ppu.display.background.relation.objects_fit { l with mixer_scx := m } =
      ppu.display.background.relation.objects_fit l := rfl
  unfold in_frame
  rw [loop_of_mixer hl m, hl]
  simp only [bind_ok, hof, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, withMixer]
  rfl

/-- Nor of what a dot leaves. -/
theorem dot_done_mixer {p : ppu.Ppu} {l} (hl : loop_of p = ok l) (m : U8) :
    dot_done (withMixer p m) = dot_done p := by
  unfold dot_done
  rw [in_frame_mixer hl m]
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, withMixer, bind_ok]

open ppu.display.background.relation (Mode3Loop Reads drawn ceres_dot)

/-- The loop as the PPU holds it, the line `line`'s end once it is drawn
(`mode3_done`, `line_done`). -/
def finish (l : Mode3Loop) (line : U8) : Result Mode3Loop := do
  let d ← drawn l.pace
  if d then line_done l line else ok l

/-- The loop's dot but its first, as the glue has it: the loop's dot, the
line's end once drawn. -/
theorem loop_dot_finish (l : Mode3Loop) (reads : Reads) (line : U8) :
    loop_dot l false reads line = (do let l1 ← ceres_dot l reads; finish l1 line) := by
  unfold loop_dot finish
  simp only [Bool.false_eq_true, ↓reduceIte]
  congr 1
  funext l1
  obtain ⟨⟨st, wait, cfl, bg, objs, fo, fa, w⟩, f, m, oe, we, wx⟩ := l1
  cases st <;> simp [drawn]

/-- The line's end keeps the loop's sleep. -/
theorem line_done_sleep {l l' : Mode3Loop} {line} (h : line_done l line = ok l') :
    l'.pace.state = l.pace.state ∧ l'.pace.wait = l.pace.wait ∧ l'.pace.cfl = l.pace.cfl := by
  unfold line_done at h
  obtain ⟨⟨b, bg⟩, -, h⟩ := bind_eq_ok h
  obtain ⟨f, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨w, -, h⟩ := bind_eq_ok h
  obtain ⟨w1, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  exact ⟨rfl, rfl, rfl⟩

/-- So does `finish`. -/
theorem finish_sleep {l l' : Mode3Loop} {line} (h : finish l line = ok l') :
    l'.pace.state = l.pace.state ∧ l'.pace.wait = l.pace.wait ∧ l'.pace.cfl = l.pace.cfl := by
  unfold finish at h
  obtain ⟨d, -, h⟩ := bind_eq_ok h
  cases d
  · simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h
    subst h
    exact ⟨rfl, rfl, rfl⟩
  · simp only [↓reduceIte] at h
    exact line_done_sleep h

/-- The reads the PPU's state machine makes in its dot from `p`. -/
def dotReads (p : ppu.Ppu) (ints : interrupts.Interrupts) : Result Reads := do
  let (_, p1, i1) ← ppu.display.Ppu.unit_start p ints
  let before ← ppu.display.fetcher.Fetcher.Insts.CoreCloneClone.clone p1.core.d.fetcher
  let (p2, _) ← ppu.display.state.Ppu.step_state_machine p1 i1
  reads_of before p2.core.d.fetcher

theorem dotReads_of {p ints reads} (h : DotReads p ints reads) : dotReads p ints = ok reads := by
  obtain ⟨c1, i1, c2, i2, h1, hst, before, hb, hr⟩ := h
  simp [dotReads, h1, hb, hst, hr]

theorem drawn_true {p : ppu.display.Pace} (h : drawn p = ok true) : p.state = .HBlankStart := by
  unfold drawn at h
  revert h
  generalize p.state = st
  cases st <;> simp [Result.ok.injEq]

theorem drawn_false {p : ppu.display.Pace} (h : drawn p = ok false) : p.state ≠ .HBlankStart := by
  unfold drawn at h
  revert h
  generalize p.state = st
  cases st <;> simp [Result.ok.injEq]

/-- The drawn line's dot's start, from what a dot left, the PPU in
`HBlankStart` between two dots, the line short of mode 3's longest. -/
theorem drawn_from_of {c : ppu.Ppu} (hd : dot_done c = ok true)
    (hs : c.pace.state = .HBlankStart) (hw : c.pace.wait = 1#i32) (hcut : c.pace.cfl ≤ 443#i32) :
    drawn_from c = ok true := by
  unfold dot_done at hd
  obtain ⟨b, hf, hd⟩ := bind_eq_ok hd
  obtain ⟨b1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨pc, hpc, hd⟩ := bind_eq_ok hd
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hd
  obtain ⟨⟨rfl, -⟩, hh⟩ := hd
  unfold drawn_from in_line
  simp [hf, ceres_core.mode3.longest_line, hs, hw, hh,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]
  exact hcut

/-- Ceres's line in mode 3: the PPU, the loop the line holds (the PPU's,
but once the line is drawn: the PPU has ended it besides, `finish`), and
the lead-in's restarts so far. -/
structure CerLine where
  ppu : ppu.Ppu
  loop : Mode3Loop
  restarts : U8

/-- The interrupts the PPU's dot takes: any, as it only requests them. -/
def noInts : interrupts.Interrupts := ⟨0#u8, 0#u8⟩

/-- The reads the PPU makes in its dot from `p` (or, should it fail, any). -/
noncomputable def readsOr (p : ppu.Ppu) : Reads :=
  haveI := Classical.propDecidable
  if h : ∃ r, dotReads p noInts = ok r then h.choose else ⟨p.core.d.fetcher, p.core.d.fetcher⟩

theorem readsOr_eq {p : ppu.Ppu} {r} (h : dotReads p noInts = ok r) : readsOr p = r := by
  have he : ∃ r, dotReads p noInts = ok r := ⟨r, h⟩
  unfold readsOr
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact Result.ok_injective (he.choose_spec.symm.trans h)

open ceres_core.mode3 (DotIn CerIn cerStep KaniLength)

/-- What the line gives the mode 3 loop's dot: the dot's input, and the
reads the PPU makes in it, its mixer's SCX the dot's. -/
noncomputable def cerIn (c : CerLine) (i : DotIn) : CerIn := (i, readsOr (withMixer c.ppu i.1))

/-- The loop at its first dot. -/
def isStart (l : Mode3Loop) : Bool :=
  match l.pace.state with
  | .Mode3Start => true
  | _ => false

/-- The loop's dot as the line takes it: its first at `Mode3Start`
(`cerStart`), else `cerStep`. -/
def loopStep (l : Mode3Loop) (j : CerIn) : Result (Bool × Mode3Loop) :=
  if isStart l then ceres_core.mode3.cerStart l j else cerStep l j

/-- Ceres's dot in the line: the PPU's dot, its mixer's SCX the dot's
(the only register a dot input sets: the CPU's other writes in mode 3 are
left out), beside the loop's, its restarts counted; whether the line was
drawn. -/
noncomputable def cerLineDot (c : CerLine) (i : DotIn) : Result (Bool × CerLine) := do
  let (d, l') ← loopStep c.loop (cerIn c i)
  let (p', _) ← ppuDot (withMixer c.ppu i.1) noInts
  let r' ← if d || isStart c.loop then ok c.restarts
    else ceres_core.mode3.restartsAfter c.loop l' c.restarts
  ok (d, ⟨p', l', r'⟩)

/-- What the line holds of ceres between two dots of mode 3: what a dot
leaves, the loop the PPU holds the line's (its end added once drawn), the
line within its budget, the lead-in restarted at most seven times
(`lead-in-restarts-few`). -/
def CerInv (c : CerLine) : Prop :=
  dot_done c.ppu = ok true ∧
  (∃ regs, registers c.ppu = ok regs ∧ finish c.loop regs.line = loop_of c.ppu) ∧
  ppu.display.background.relation.length.within_budget c.loop c.restarts = ok true ∧
  c.restarts.val ≤ 7

/-- The dots the line leaves out: WY matched in it (the window armed in
mode 3, `window-armed-in-mode3`), or it restarted the lead-in an eighth
time (`lead-in-restarts-few`). -/
def CerK (c : CerLine) (i : DotIn) : Prop :=
  WyMatched (withMixer c.ppu i.1) noInts ∨
  ∃ d l' r', cerStep c.loop (cerIn c i) = ok (d, l') ∧
    ceres_core.mode3.restartsAfter c.loop l' c.restarts = ok r' ∧ 7 < r'.val

/-- What a dot leaves has a loop. -/
theorem dot_done_loop {p : ppu.Ppu} (h : dot_done p = ok true) : ∃ l, loop_of p = ok l := by
  unfold dot_done at h
  obtain ⟨b, hf, -⟩ := bind_eq_ok h
  unfold in_frame at hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
  obtain ⟨l, hl, -⟩ := bind_eq_ok hf
  exact ⟨l, hl⟩

/-- Between two of the loop's dots it is not at its first. -/
theorem in_loop_not_start {p : ppu.display.Pace} (h : in_loop p = ok true) :
    p.state ≠ .Mode3Start := by
  unfold in_loop at h
  revert h
  generalize p.state = st
  cases st <;> simp [Result.ok.injEq]

/-- Between two dots of mode 3's relation, the loop is not at its first. -/
theorem between_not_start {p : ppu.display.Pace}
    (h : ppu.display.background.relation.between_dots p = ok true) :
    (match p.state with | .Mode3Start => true | _ => false) = false := by
  unfold ppu.display.background.relation.between_dots at h
  revert h
  generalize p.state = st
  cases st <;> simp [Result.ok.injEq]

/-- Ceres's dot in the line, from mode 3's states: from a loop related to
the netlist's pipeline, on a dot input whose mixer's SCX the lead-in
matches as the guard has it, where the loop's dot gives `(p, t)`, the
line's dot is left out (`CerK`), or it gives `p` too, the loop `t` beside
the PPU after it, and, the line not drawn before it, leaves the line as
the next dot takes it (`CerInv`). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
theorem cer_line_dot (kani : KaniGlue) (kD : KaniDrawn) (kL : KaniLength) {c : CerLine} {net g}
    (hinv : CerInv c) (hr : ppu.display.background.relation.related c.loop net g = ok true)
    {i : DotIn} (hm : ppu.display.background.relation.window.lead_in_matches c.loop i.1 = ok true)
    {p t} (hs : cerStep c.loop (cerIn c i) = ok (p, t)) :
    CerK c i ∨ ∃ c', cerLineDot c i = ok (p, c') ∧ c'.loop = t ∧ (p = false → CerInv c') := by
  obtain ⟨hdd, ⟨regs, hregs, hfin⟩, hw, h7⟩ := hinv
  have hcut := ceres_core.mode3.budget_cfl kL hr hw h7
  have hbd := related_between hr
  have hns : isStart c.loop = false := between_not_start hbd
  have hstep : loopStep c.loop (cerIn c i) = cerStep c.loop (cerIn c i) := by
    simp [loopStep, hns]
  have hs0 := hs
  unfold cerStep ceres_core.mode3.cerDot at hs
  obtain ⟨d, hd, hs⟩ := bind_eq_ok hs
  simp only [show (cerIn c i).1.1 = i.1 from rfl] at hs
  obtain ⟨L0, hL0⟩ := dot_done_loop hdd
  have hdP : dot_done (withMixer c.ppu i.1) = ok true := by rw [dot_done_mixer hL0]; exact hdd
  obtain ⟨hs1, hw1, hc1⟩ := loop_of_sleep hL0
  cases d with
  | true =>
    simp only [↓reduceIte, Result.ok.injEq, Prod.mk.injEq] at hs
    obtain ⟨rfl, rfl⟩ := hs
    have hst := drawn_true hd
    unfold finish at hfin
    rw [hd, bind_ok, hL0] at hfin
    simp only [↓reduceIte] at hfin
    obtain ⟨hs2, hw2, hc2⟩ := line_done_sleep hfin
    have hwait : c.loop.pace.wait = 1#i32 := by
      unfold ppu.display.background.relation.between_dots at hbd
      rw [hst] at hbd
      simpa using hbd
    have hdf : drawn_from (withMixer c.ppu i.1) = ok true :=
      drawn_from_of hdP (by simp only [withMixer]; rw [← hs1, hs2, hst])
        (by simp only [withMixer]; rw [← hw1, hw2, hwait])
        (by simp only [withMixer]; rw [← hc1, hc2]; exact hcut)
    obtain ⟨c', ints', hdot⟩ := drawn_dot kD hdf noInts
    right
    refine ⟨⟨c', { c.loop with mixer_scx := i.1 }, c.restarts⟩, ?_, rfl, by simp⟩
    unfold cerLineDot
    rw [hstep, hs0]
    simp [hdot]
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte] at hs
    obtain ⟨l1, hl1, hs⟩ := bind_eq_ok hs
    simp only [Result.ok.injEq, Prod.mk.injEq] at hs
    obtain ⟨rfl, rfl⟩ := hs
    unfold finish at hfin
    rw [hd, bind_ok] at hfin
    simp only [Bool.false_eq_true, ↓reduceIte] at hfin
    have hL : loop_of c.ppu = ok c.loop := hfin.symm
    have hLP := loop_of_mixer hL i.1
    have hloop : in_loop { c.loop with mixer_scx := i.1 }.pace = ok true :=
      between_in_loop hbd (drawn_false hd)
    have hstart := next_dot hdP hLP hloop ceres_core.mode3.longest_line hcut
    rcases ppu_dot kani hstart noInts with hwy | ⟨c', ints', l, regs', first, reads, l', hdot, hl,
      -, hf, hrd, hld, hl', hr'', hdd'⟩
    · exact Or.inl (Or.inl hwy)
    rw [hLP] at hl
    obtain rfl := Result.ok_injective hl.symm
    have hfirst : first = false := by
      cases first
      · rfl
      · exact absurd (hf.1 rfl) (by
          simp only [withMixer]
          rw [← (loop_of_sleep hL).1]
          exact in_loop_not_start hloop)
    subst hfirst
    have hreads : (cerIn c i).2 = reads := readsOr_eq (dotReads_of hrd)
    rw [hreads] at hl1
    rw [loop_dot_finish] at hld
    obtain ⟨t1, ht1, hfin'⟩ := bind_eq_ok hld
    rw [hl1] at ht1
    obtain rfl := Result.ok_injective ht1
    obtain ⟨r', hra, -, hw'⟩ := ceres_core.mode3.dot_budget kL hr hm hw (by omega) hd hl1
    by_cases h8 : r'.val ≤ 7
    · right
      refine ⟨⟨c', l1, r'⟩, ?_, rfl, fun _ => ⟨hdd', ⟨regs', hr'', hfin'.trans hl'.symm⟩, hw', h8⟩⟩
      unfold cerLineDot
      rw [hstep, hs0]
      simp [hdot, hra, hns]
    · exact Or.inl (Or.inr ⟨false, l1, r', hs0, hra, by omega⟩)

/-- The loop's first dot, as the glue has it: the loop's, the line's end
once drawn. -/
theorem loop_dot_first (l : Mode3Loop) (reads : Reads) (line : U8) :
    loop_dot l true reads line =
      (do let l1 ← ppu.display.background.relation.ceres_first_dot l reads; finish l1 line) := by
  unfold loop_dot finish
  simp only [↓reduceIte]
  congr 1
  funext l1
  obtain ⟨⟨st, wait, cfl, bg, objs, fo, fa, w⟩, f, m, oe, we, wx⟩ := l1
  cases st <;> simp [drawn]

theorem in_loop_ok (p : ppu.display.Pace) : ∃ b, in_loop p = ok b := by
  unfold in_loop
  split <;> simp

theorem object_ready_ok (p : ppu.display.Pace) : ∃ b, object_ready p = ok b := by
  unfold object_ready
  generalize p.state = st
  cases st <;> simp

theorem first_dot_start {p : ppu.Ppu} (h : first_dot p = ok true) :
    p.pace.state = .Mode3Start := by
  unfold first_dot at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hb' : b = true := h.1.1.1.1.1.1.1.1
  subst hb'
  revert hb
  generalize p.pace.state = st
  cases st <;> simp [Result.ok.injEq]

/-- The loop's first dot's start, from what the scan left: at `first_dot`,
the line short of mode 3's longest. -/
theorem next_first {c : ppu.Ppu} (hd : dot_done c = ok true) (hf : first_dot c = ok true)
    (hcut : c.pace.cfl ≤ 443#i32) : unit_start_from c = ok true := by
  unfold dot_done at hd
  obtain ⟨b, hfr, hd⟩ := bind_eq_ok hd
  obtain ⟨b1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨pc, hpc, hd⟩ := bind_eq_ok hd
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hd
  obtain ⟨⟨rfl, -⟩, hh⟩ := hd
  obtain ⟨bl, hbl⟩ := in_loop_ok c.pace
  obtain ⟨bo, hbo⟩ := object_ready_ok c.pace
  unfold unit_start_from at_dot in_line
  simp [hbl, hbo, ceres_core.mode3.longest_line, hfr, hf, hh,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]
  exact hcut

/-- What the line holds of ceres at mode 3's start, as the scan leaves it:
what a dot leaves, the loop the PPU holds the line's, at its first dot
(`first_dot`), the line 89 dots long, no restart of the lead-in yet. -/
def CerStartInv (c : CerLine) : Prop :=
  dot_done c.ppu = ok true ∧ loop_of c.ppu = ok c.loop ∧ first_dot c.ppu = ok true ∧
  c.loop.pace.cfl = 89#i32 ∧ c.restarts = 0#u8

/-- Ceres's first dot of mode 3 in the line: from the scan's end, the loop
as `start_before` has it, where the loop's first dot gives `(p, t)`, the
line's dot is left out (WY matched in it), or gives `p` too, the loop `t`
beside the PPU after it, and leaves the line as the next dot takes it. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem cer_line_start (kani : KaniGlue) (kL : KaniLength) {c : CerLine} {net}
    (hinv : CerStartInv c) (hsb : ppu.display.background.relation.start_before c.loop net = ok true)
    {i : DotIn} {p t} (hs : ceres_core.mode3.cerStart c.loop (cerIn c i) = ok (p, t)) :
    CerK c i ∨ ∃ c', cerLineDot c i = ok (p, c') ∧ c'.loop = t ∧ CerInv c' := by
  obtain ⟨hdd, hL, hfd, hc, hr0⟩ := hinv
  have hs0 := hs
  unfold ceres_core.mode3.cerStart at hs
  simp only [show (cerIn c i).1.1 = i.1 from rfl] at hs
  obtain ⟨l1, hl1, hs⟩ := bind_eq_ok hs
  simp only [Result.ok.injEq, Prod.mk.injEq] at hs
  obtain ⟨rfl, rfl⟩ := hs
  have hLP := loop_of_mixer hL i.1
  have hdP : dot_done (withMixer c.ppu i.1) = ok true := by rw [dot_done_mixer hL]; exact hdd
  have hfP : first_dot (withMixer c.ppu i.1) = ok true := hfd
  obtain ⟨hs1, -, hc1⟩ := loop_of_sleep hL
  have hst : c.ppu.pace.state = .Mode3Start := first_dot_start hfd
  have hstart := next_first hdP hfP (by
    simp only [withMixer]; rw [← hc1, hc]; decide)
  have hns : isStart c.loop = true := by simp [isStart, hs1, hst]
  have hstep : loopStep c.loop (cerIn c i) = ceres_core.mode3.cerStart c.loop (cerIn c i) := by
    simp [loopStep, hns]
  rcases ppu_dot kani hstart noInts with hwy | ⟨c', ints', l, regs', first, reads, l', hdot, hl,
    -, hf, hrd, hld, hl', hr'', hdd'⟩
  · exact Or.inl (Or.inl hwy)
  rw [hLP] at hl
  obtain rfl := Result.ok_injective hl.symm
  have hfirst : first = true := hf.2 hst
  subst hfirst
  have hreads : (cerIn c i).2 = reads := readsOr_eq (dotReads_of hrd)
  rw [hreads] at hl1
  rw [loop_dot_first] at hld
  obtain ⟨t1, ht1, hfin'⟩ := bind_eq_ok hld
  rw [hl1] at ht1
  obtain rfl := Result.ok_injective ht1
  have hw' := ceres_core.mode3.start_budget kL hsb hc hl1
  right
  refine ⟨⟨c', l1, c.restarts⟩, ?_, rfl,
    ⟨hdd', ⟨regs', hr'', hfin'.trans hl'.symm⟩, hr0 ▸ hw', by rw [hr0]; decide⟩⟩
  unfold cerLineDot
  rw [hstep, hs0]
  simp [hdot, hns]

end ceres_core.glue
