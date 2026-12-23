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
open ceres_core.mode3 (slept sleep_eq slept_pace)
open ceres_core.ppu.display.glue.dma (DmaSeen)

variable {vram : ppu.vram.Vram}

/-- The PPU with the mixer's SCX the dot's. -/
def withMixer (p : ppu.Ppu) (m : U8) : ppu.Ppu :=
  { p with core := { p.core with mixer_scx := m } }

/-- The mixer's SCX is not the line the PPU draws. -/
theorem line_of_mixer (p : ppu.Ppu) (m : U8) :
    ppu.display.glue.scan.line_of (withMixer p m) = ppu.display.glue.scan.line_of p := by
  simp [ppu.display.glue.scan.line_of, withMixer, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]

/-- Nor OAM. -/
theorem oam_mixer (p : ppu.Ppu) (m : U8) : OamKept p (withMixer p m) := by
  intro k
  refine ⟨by simp [oam_byte, withMixer, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    ppu.oam.PpuCore.oam], ?_⟩
  simp only [cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-- Nor what the glue reads of mode 3. -/
theorem mode3_mixer (p : ppu.Ppu) (m : U8) : mode3_of (withMixer p m) = mode3_of p := by
  simp only [mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

theorem first_dot_mixer (p : ppu.Ppu) (m : U8) : first_dot (withMixer p m) = first_dot p := by
  unfold first_dot
  rw [mode3_mixer]
  rfl

theorem ended_ready_mixer (p : ppu.Ppu) (m : U8) :
    ppu.display.glue.scan.ended_ready (withMixer p m) = ppu.display.glue.scan.ended_ready p := by
  unfold ppu.display.glue.scan.ended_ready
  rw [mode3_mixer]
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-- The loop the PPU holds, with the mixer's SCX the dot's. -/
theorem loop_of_mixer {p : ppu.Ppu} {l} (h : loop_of p = ok l) (m : U8) :
    loop_of (withMixer p m) = ok { l with mixer_scx := m } := by
  have e1 : ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled
      (withMixer p m).core =
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.objects_enabled p.core := rfl
  have e2 : ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.window_enabled
      (withMixer p m).core =
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.window_enabled p.core := rfl
  have e3 : ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wx (withMixer p m).core =
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wx p.core := rfl
  have e4 : ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wy_triggered
      (withMixer p m).core =
      ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wy_triggered p.core := rfl
  unfold loop_of at h ⊢
  rw [e1, e2, e3, e4, mode3_mixer]
  obtain ⟨pace, hp, h⟩ := bind_eq_ok h
  obtain ⟨m3, hm3, h⟩ := bind_eq_ok h
  obtain ⟨i, hi, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  obtain ⟨i1, hi1, h⟩ := bind_eq_ok h
  obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.mixer_scx,
    Result.ok.injEq] at hi
  subst hi
  simp only [Result.ok.injEq] at h
  subst h
  simp [withMixer, hp, hm3, hb, hb1, hi1, hb2, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.mixer_scx]

/-- The mixer's SCX is no part of the PPU in the line. -/
theorem in_frame_mixer {p : ppu.Ppu} {l} (hl : loop_of p = ok l) (m : U8) :
    in_frame (withMixer p m) = in_frame p := by
  have hof : ppu.display.background.relation.objects_fit { l with mixer_scx := m } =
      ppu.display.background.relation.objects_fit l := rfl
  have hlk : ppu.display.glue.oam_locks_at (withMixer p m) = ppu.display.glue.oam_locks_at p := by
    simp only [ppu.display.glue.oam_locks_at, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
      withMixer, bind_ok]
    rfl
  unfold in_frame
  rw [loop_of_mixer hl m, hl, hlk, mode3_mixer]
  simp only [bind_ok, hof, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, withMixer]
  rfl

/-- `dot_done` as its parts of the PPU itself (Aeneas gives them the PPU
rebuilt after a `matches!`, `rebuild_eq`). -/
theorem dot_done_eq (c : ppu.Ppu) : dot_done c = (do
    let drawn ← ppu.display.background.relation.drawn c.pace
    let b ← in_frame c
    let b1 ← rests_in_loop c
    let b2 ← first_dot c
    let b3 ← loop_ready c
    let b4 ← clock_at c false
    let b5 ← ppu.display.glue.scan.ended_ready c
    ok (((((b && ((drawn || b1) || b2)) && b3) && (¬ c.core.d.half_dot)) && b4) &&
      ((¬ drawn) || b5))) := by
  obtain ⟨⟨st, wait, cfl, si, sc⟩, m3, core⟩ := c
  unfold dot_done
  cases st <;>
  · simp only [ppu.display.background.relation.drawn, bind_ok,
      ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]
    rfl

/-- Nor of what a dot leaves. -/
theorem dot_done_mixer {p : ppu.Ppu} {l} (hl : loop_of p = ok l) (m : U8)
    (hd : dot_done p = ok true) : dot_done (withMixer p m) = ok true := by
  have hck : clock_at (withMixer p m) false = clock_at p false := by
    unfold clock_at lead_fits clock_lead
    simp [withMixer, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]
  have hlr : loop_ready (withMixer p m) = loop_ready p := by
    unfold loop_ready
    rw [loop_of_mixer hl m, hl]
    simp only [bind_ok, sleep_eq]
    rfl
  have hre : rests_in_loop (withMixer p m) = rests_in_loop p := by
    unfold rests_in_loop
    rw [loop_of_mixer hl m, hl]
    simp only [bind_ok, sleep_eq]
    rfl
  rw [← hd, dot_done_eq, dot_done_eq, in_frame_mixer hl m, hre, first_dot_mixer, hlr, hck,
    ended_ready_mixer]
  rfl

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
  obtain ⟨⟨st, wait, cfl, si, sc⟩, m3, f, m, oe, we, wx⟩ := l1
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
def dotReads (vram : ppu.vram.Vram) (p : ppu.Ppu) (ints : interrupts.Interrupts) :
    Result Reads := do
  let (_, p1, i1) ← ppu.display.Ppu.unit_start p ints
  let before ← mode3_of p1
  let (p2, _) ← ppu.display.state.Ppu.step_state_machine p1 vram i1
  reads_of before.fetcher p2.mode3.fetcher

/-- The same beside the DMA `d`: the reads of the dot from `putDma p d`. -/
theorem dotReadsD_of {p d ints reads} (h : DotReadsD vram p d ints reads) :
    dotReads vram (putDma p d) ints = ok reads := by
  obtain ⟨c1, i1, c2, i2, h1, hst, before, hb, hr⟩ := h
  simp [dotReads, h1, hb, hst, hr]

theorem dotReads_of {p ints reads} (h : DotReads vram p ints reads) :
    dotReads vram p ints = ok reads := by
  have := dotReadsD_of h
  rwa [putDma_seen] at this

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

/-- So does the line's end (`end_line`), which restarts the lead-in. -/
theorem end_line_blank {b b' : ppu.display.background.Background} {x}
    (h : ppu.display.background.Background.end_line b = ok (x, b')) :
    b'.insert_blank = b.insert_blank := by
  unfold ppu.display.background.Background.end_line at h
  obtain ⟨s1, hs1, h⟩ := bind_eq_ok h
  unfold ppu.display.background.Background.restart_line at hs1
  obtain ⟨i, -, hs1⟩ := bind_eq_ok hs1
  simp only [Result.ok.injEq] at hs1
  subst hs1
  split at h <;> simp only [Result.ok.injEq, Prod.mk.injEq] at h <;> obtain ⟨-, rfl⟩ := h <;> rfl

/-- The loop the PPU holds has the PPU's blank pixel and window fetch. -/
theorem loop_of_flags {c : ppu.Ppu} {l} (h : loop_of c = ok l) :
    l.mode3.run.bg.insert_blank = c.mode3.run.bg.insert_blank ∧
      l.mode3.run.window.being_fetched = c.mode3.run.window.being_fetched := by
  obtain ⟨-, hm, -⟩ := loop_of_parts h
  obtain ⟨-, hw, bg, hbg, hb⟩ := mode3_of_parts hm
  exact ⟨hb.trans (bg_clone_blank hbg), hw⟩

/-- The line's end keeps them too. -/
theorem line_done_flags {l l' : Mode3Loop} {line} (h : line_done l line = ok l') :
    l'.mode3.run.bg.insert_blank = l.mode3.run.bg.insert_blank ∧
      l'.mode3.run.window.being_fetched = l.mode3.run.window.being_fetched := by
  unfold line_done at h
  obtain ⟨⟨b, bg⟩, hbg, h⟩ := bind_eq_ok h
  obtain ⟨f, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨w, hw, h⟩ := bind_eq_ok h
  obtain ⟨w1, hw1, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  refine ⟨end_line_blank hbg, ?_⟩
  have hw1' : w1.being_fetched = w.being_fetched := by
    unfold ppu.display.window.Window.line_done at hw1
    simp only [Bool.false_eq_true, ↓reduceIte] at hw1
    split at hw1 <;> simp only [Result.ok.injEq] at hw1 <;> subst hw1 <;> rfl
  rw [hw1']
  split at hw <;> simp only [Result.ok.injEq] at hw <;> subst hw <;> rfl

theorem line_done_slept {l l' : Mode3Loop} {line} (h : line_done l line = ok l') :
    l'.pace = l.pace ∧ slept l' = slept l := by
  unfold line_done at h
  obtain ⟨⟨b, bg⟩, -, h⟩ := bind_eq_ok h
  obtain ⟨f, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨w, -, h⟩ := bind_eq_ok h
  obtain ⟨w1, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  exact ⟨rfl, rfl⟩

/-- The line's end leaves the loop's pace and its sleep. -/
theorem finish_slept {l l' : Mode3Loop} {line} (h : finish l line = ok l') :
    l'.pace = l.pace ∧ slept l' = slept l := by
  unfold finish at h
  obtain ⟨d, -, h⟩ := bind_eq_ok h
  split at h
  · exact line_done_slept h
  · cases Result.ok_injective h
    exact ⟨rfl, rfl⟩

/-- In what a dot leaves, the line's loop is drawn by its pace, which the
line's end goes by, where it is by its sleep, which mode 3's relation goes
by. -/
theorem done_drawn_eq {c : ppu.Ppu} {l L0 : Mode3Loop} {line} (hd : dot_done c = ok true)
    (hL0 : loop_of c = ok L0) (hf : finish l line = ok L0) :
    drawn l.pace = drawn (slept l) := by
  obtain ⟨hp, hs⟩ := finish_slept hf
  have hp0 := (loop_of_parts hL0).1
  by_cases h3 : l.pace.state = .Mode3
  · have hn : (slept l).state ≠ .HBlankStart := fun h => by
      have := done_drawn hd hL0 (hs ▸ h)
      rw [← hp0, hp, h3] at this
      cases this
    unfold drawn
    rw [h3]
    revert hn
    generalize (slept l).state = st
    cases st <;> simp
  · rw [slept_pace h3]

/-- What Kani's harnesses of the background where mode 3 leaves it prove
(`ceres_drawn_rests*`: from every related pair where the line is drawn). -/
-- @kani ppu::display::background::bisim::ceres_drawn_rests*
def KaniDrawnRests : Prop :=
  ∀ l net g, ppu.display.background.relation.related l net g = ok true →
    ppu.display.background.relation.rest.drawn_agrees l net g = ok true

/-- A related loop that has drawn the line has no blank pixel inserted and
no window tile being fetched. -/
theorem drawn_flags (k : KaniDrawnRests) {l : Mode3Loop} {net g}
    (hr : ppu.display.background.relation.related l net g = ok true)
    (hd : drawn (slept l) = ok true) :
    l.mode3.run.bg.insert_blank = false ∧ l.mode3.run.window.being_fetched = false := by
  have h := k l net g hr
  unfold ppu.display.background.relation.rest.drawn_agrees at h
  simp only [hr, sleep_eq, hd, bind_ok, Bool.and_self, ↓reduceIte] at h
  obtain ⟨bg, hbg, h⟩ := bind_eq_ok h
  obtain ⟨⟨x, bg1⟩, hb1, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨b2, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at h
  obtain ⟨⟨⟨⟨⟨-, hib⟩, -⟩, -⟩, -⟩, hbf⟩ := h
  refine ⟨?_, by simpa using hbf⟩
  rw [← bg_clone_blank hbg, ← end_line_blank hb1]
  simpa using hib

/-- Ceres's line in mode 3: the PPU, the loop the line holds (the PPU's,
but once the line is drawn: the PPU has ended it besides, `finish`), and
the lead-in's restarts so far. -/
structure CerLine where
  ppu : ppu.Ppu
  loop : Mode3Loop
  restarts : U8
  vram : ceres_core.ppu.vram.Vram

/-- The interrupts the PPU's dot takes: any, as it only requests them. -/
def noInts : interrupts.Interrupts := ⟨0#u8, 0#u8⟩

/-- The reads the PPU makes in its dot from `p` (or, should it fail, any). -/
noncomputable def readsOr (vram : ppu.vram.Vram) (p : ppu.Ppu) : Reads :=
  haveI := Classical.propDecidable
  if h : ∃ r, dotReads vram p noInts = ok r then h.choose else ⟨p.mode3.fetcher, p.mode3.fetcher⟩

theorem readsOr_eq {p : ppu.Ppu} {r} (h : dotReads vram p noInts = ok r) : readsOr vram p = r := by
  have he : ∃ r, dotReads vram p noInts = ok r := ⟨r, h⟩
  unfold readsOr
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact Result.ok_injective (he.choose_spec.symm.trans h)

open ceres_core.mode3 (DotIn CerIn cerStep KaniLength KaniFirstLength)

/-- What the line gives the mode 3 loop's dot beside the DMA `d`: the dot's
input, and the reads the PPU makes in it, its mixer's SCX the dot's, the
PPU seeing `d`. -/
noncomputable def cerInD (c : CerLine) (i : DotIn) (d : DmaSeen) : CerIn :=
  (i, readsOr c.vram (putDma (withMixer c.ppu i.1) d))

/-- What the line gives the mode 3 loop's dot (`cerInD`, the DMA as it is). -/
noncomputable def cerIn (c : CerLine) (i : DotIn) : CerIn := cerInD c i (seenDma c.ppu)

/-- The loop at its first dot: from the scan's last sleep, or line 0's last
lock after the LCD is turned on. -/
def isStart (l : Mode3Loop) : Bool :=
  match l.pace.state with
  | .Mode3Start => true
  | .FirstLineVramLock => true
  | _ => false

/-- The loop's dot as the line takes it: its first at `Mode3Start`
(`cerStart`), else `cerStep`. -/
def loopStep (l : Mode3Loop) (j : CerIn) : Result (Bool × Mode3Loop) :=
  if isStart l then ceres_core.mode3.cerStart l j else cerStep l j

/-- Ceres's dot in the line beside the DMA `dm`: the PPU's dot, its mixer's
SCX the dot's (the only register a dot input sets: the CPU's other writes
in mode 3 are left out), the PPU seeing `dm` and what it saw before put
back after it, beside the loop's, its restarts counted; whether the line
was drawn. -/
noncomputable def cerLineDotD (c : CerLine) (i : DotIn) (dm : DmaSeen) :
    Result (Bool × CerLine) := do
  let (d, l') ← loopStep c.loop (cerInD c i dm)
  let (q, _) ← ppuDot c.vram (putDma (withMixer c.ppu i.1) dm) noInts
  let r' ← if d || isStart c.loop then ok c.restarts
    else ceres_core.mode3.restartsAfter c.loop l' c.restarts
  ok (d, ⟨putDma q (seenDma c.ppu), l', r', c.vram⟩)

/-- Ceres's dot in the line (`cerLineDotD`, the DMA as it is). -/
noncomputable def cerLineDot (c : CerLine) (i : DotIn) : Result (Bool × CerLine) :=
  cerLineDotD c i (seenDma c.ppu)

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
-- @difference-unshown
def CerKD (c : CerLine) (i : DotIn) (dm : DmaSeen) : Prop :=
  WyMatchedD c.vram (withMixer c.ppu i.1) dm noInts ∨
  ∃ d l' r', cerStep c.loop (cerInD c i dm) = ok (d, l') ∧
    ceres_core.mode3.restartsAfter c.loop l' c.restarts = ok r' ∧ 7 < r'.val

/-- The same with the DMA as it is. -/
-- @composes
def CerK (c : CerLine) (i : DotIn) : Prop := CerKD c i (seenDma c.ppu)

/-- What a dot leaves has a loop. -/
theorem dot_done_loop {p : ppu.Ppu} (h : dot_done p = ok true) : ∃ l, loop_of p = ok l := by
  have hf := (dot_done_parts h).1
  unfold in_frame at hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
  obtain ⟨_, -, hf⟩ := bind_eq_ok hf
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
    ¬ (p.state = .Mode3Start ∨ p.state = .FirstLineVramLock) := by
  unfold in_loop at h
  revert h
  generalize p.state = st
  cases st <;> simp [Result.ok.injEq]

/-- Between two dots of mode 3's relation, the loop is not at its first. -/
theorem between_not_start {l : Mode3Loop}
    (h : ppu.display.background.relation.between_dots (slept l) = ok true) :
    isStart l = false := by
  by_cases h3 : l.pace.state = .Mode3
  · simp [isStart, h3]
  · rw [slept_pace h3] at h
    unfold ppu.display.background.relation.between_dots at h
    unfold isStart
    revert h
    generalize l.pace.state = st
    cases st <;> simp [Result.ok.injEq]

/-- Ceres's dot in the line beside the DMA `dm`, not one from VRAM, from mode
3's states: from a loop related to
the netlist's pipeline, on a dot input whose mixer's SCX the lead-in
matches as the guard has it, where the loop's dot gives `(p, t)`, the
line's dot is left out (`CerK`), or it gives `p` too, the loop `t` beside
the PPU after it, and, the line not drawn before it, leaves the line as
the next dot takes it (`CerInv`). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
theorem cer_line_dot_beside (kani : KaniGlue) (kD : KaniDrawn) (kL : KaniLength) (kR : KaniDrawnRests)
    {c : CerLine} {net g}
    (hinv : CerInv c) (hr : ppu.display.background.relation.related c.loop net g = ok true)
    {i : DotIn} (hm : ppu.display.background.relation.window.lead_in_matches c.loop i.1 = ok true)
    (dm : DmaSeen) (hv : dma.from_vram dm = ok false)
    {p t} (hs : cerStep c.loop (cerInD c i dm) = ok (p, t)) :
    CerKD c i dm ∨ ∃ c', cerLineDotD c i dm = ok (p, c') ∧ c'.loop = t ∧ (p = false → CerInv c') ∧
      ppu.display.glue.scan.line_of c'.ppu = ppu.display.glue.scan.line_of c.ppu ∧
      OamKept c.ppu c'.ppu ∧
      (p = false →
        (slept t).cfl.val - (slept t).wait.val =
          (slept c.loop).cfl.val - (slept c.loop).wait.val + 1) ∧
      (p = true → ((c'.ppu.core.d.current_line = 143#u8 ∧ vblank.vblank_at c'.ppu = ok true) ∨
          (c'.ppu.core.d.current_line ≠ 143#u8 ∧ hblank.hblank_at c'.ppu = ok true)) ∧
        (0 ≤ lineClock c.ppu → lineClock c.ppu ≤ 909 → lineClock c'.ppu = lineClock c.ppu + 2)) := by
  obtain ⟨hdd, ⟨regs, hregs, hfin⟩, hw, h7⟩ := hinv
  have hcut := ceres_core.mode3.budget_cfl kL hr hw h7
  have hbd := related_between hr
  have hns : isStart c.loop = false := between_not_start hbd
  have hstep : loopStep c.loop (cerInD c i dm) = cerStep c.loop (cerInD c i dm) := by
    simp [loopStep, hns]
  have hs0 := hs
  unfold cerStep ceres_core.mode3.cerDot at hs
  obtain ⟨d, hd, hs⟩ := bind_eq_ok hs
  simp only [show (cerInD c i dm).1.1 = i.1 from rfl] at hs
  obtain ⟨L0, hL0⟩ := dot_done_loop hdd
  have hdP : dot_done (withMixer c.ppu i.1) = ok true := dot_done_mixer hL0 i.1 hdd
  obtain ⟨hs1, hw1, hc1⟩ := loop_of_sleep hL0
  have hde : drawn c.loop.pace = ok d := by
    rw [done_drawn_eq hdd hL0 (hfin.trans hL0)]; exact hd
  cases d with
  | true =>
    simp only [↓reduceIte, Result.ok.injEq, Prod.mk.injEq] at hs
    obtain ⟨rfl, rfl⟩ := hs
    have hst := drawn_true hde
    have hsp : slept c.loop = c.loop.pace := slept_pace (by rw [hst]; simp)
    rw [hsp] at hbd hcut
    unfold finish at hfin
    rw [hde, bind_ok, hL0] at hfin
    simp only [↓reduceIte] at hfin
    obtain ⟨hs2, hw2, hc2⟩ := line_done_sleep hfin
    have hwait : c.loop.pace.wait = 1#i32 := by
      unfold ppu.display.background.relation.between_dots at hbd
      rw [hst] at hbd
      simpa using hbd
    obtain ⟨hib0, hbf0⟩ := drawn_flags kR hr hd
    obtain ⟨hib1, hbf1⟩ := line_done_flags hfin
    obtain ⟨hib2, hbf2⟩ := loop_of_flags hL0
    have hdf : drawn_from (withMixer c.ppu i.1) = ok true :=
      drawn_from_of hdP (by simp only [withMixer]; rw [← hs1, hs2, hst])
        (by simp only [withMixer]; rw [← hw1, hw2, hwait])
        (by simp only [withMixer]; rw [← hc1, hc2]; exact hcut)
        (by simp only [withMixer]; rw [← hib2, hib1, hib0])
        (by simp only [withMixer]; rw [← hbf2, hbf1, hbf0])
    obtain ⟨q, c', ints', hdot, -, hc', hhb, hln, hok, -, htk⟩ := drawn_dot_beside
      (vram := c.vram) kD hdf noInts dm
    right
    refine ⟨⟨c', { c.loop with mixer_scx := i.1 }, c.restarts, c.vram⟩, ?_, rfl, by simp,
      hln.trans (line_of_mixer _ _), (oam_mixer _ _).trans hok, by simp, fun _ => ⟨hhb, htk⟩⟩
    unfold cerLineDotD
    rw [hstep, hs0]
    simp [hdot, hc']
    rfl
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte] at hs
    obtain ⟨l1, hl1, hs⟩ := bind_eq_ok hs
    simp only [Result.ok.injEq, Prod.mk.injEq] at hs
    obtain ⟨rfl, rfl⟩ := hs
    unfold finish at hfin
    rw [hde, bind_ok] at hfin
    simp only [Bool.false_eq_true, ↓reduceIte] at hfin
    have hL : loop_of c.ppu = ok c.loop := hfin.symm
    have hLP := loop_of_mixer hL i.1
    have hloop : in_loop (slept { c.loop with mixer_scx := i.1 }) = ok true :=
      between_in_loop hbd (drawn_false hd)
    have hstart := next_dot hdP hLP hloop ceres_core.mode3.longest_line
      (ceres_core.mode3.budget_nonneg hw)
      (ceres_core.mode3.le_longest hcut)
    rcases ppu_dot_beside (vram := c.vram) kani hstart noInts dm hv with
      hwy | ⟨q, c', ints', l, regs', first, reads, l',
      hdot, -, hc', hl, -, hf, hrd, hld, hl', hr'', hdd'⟩
    · exact Or.inl (Or.inl hwy)
    rw [hLP] at hl
    obtain rfl := Result.ok_injective hl.symm
    have hfirst : first = false := by
      cases first
      · rfl
      · have hh : c.loop.pace.state = .Mode3Start ∨ c.loop.pace.state = .FirstLineVramLock := by
          have := hf.1 rfl
          simp only [withMixer] at this
          rwa [← (loop_of_sleep hL).1] at this
        have hloop' : in_loop (slept c.loop) = ok true := hloop
        rw [slept_pace (by rcases hh with h | h <;> simp [h])] at hloop'
        exact absurd hh (in_loop_not_start hloop')
    subst hfirst
    have hreads : (cerInD c i dm).2 = reads := readsOr_eq (dotReadsD_of (vram := c.vram) hrd)
    rw [hreads] at hl1
    rw [loop_dot_finish] at hld
    obtain ⟨t1, ht1, hfin'⟩ := bind_eq_ok hld
    rw [hl1] at ht1
    obtain rfl := Result.ok_injective ht1
    obtain ⟨r', hra, -, hw', hck⟩ := ceres_core.mode3.dot_budget kL hr hm hw (by omega) hd hl1
    by_cases h8 : r'.val ≤ 7
    · right
      refine ⟨⟨c', l1, r', c.vram⟩, ?_, rfl, fun _ => ⟨hdd'.1, ⟨regs', hr'', hfin'.trans hl'.symm⟩,
        hw', h8⟩,
        hdd'.2.1.trans (line_of_mixer _ _), (oam_mixer _ _).trans hdd'.2.2, fun _ => hck,
        fun h => absurd h (by decide)⟩
      unfold cerLineDotD
      rw [hstep, hs0]
      simp [hdot, hra, hns, hc']
      rfl
    · exact Or.inl (Or.inr ⟨false, l1, r', hs0, hra, by omega⟩)

/-- Ceres's dot in the line, from mode 3's states: from a loop related to
the netlist's pipeline, on a dot input whose mixer's SCX the lead-in
matches as the guard has it, where the loop's dot gives `(p, t)`, the
line's dot is left out (`CerK`), or it gives `p` too, the loop `t` beside
the PPU after it, and, the line not drawn before it, leaves the line as
the next dot takes it (`CerInv`). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
theorem cer_line_dot (kani : KaniGlue) (kD : KaniDrawn) (kL : KaniLength) (kR : KaniDrawnRests)
    {c : CerLine} {net g}
    (hinv : CerInv c) (hr : ppu.display.background.relation.related c.loop net g = ok true)
    {i : DotIn} (hm : ppu.display.background.relation.window.lead_in_matches c.loop i.1 = ok true)
    {p t} (hs : cerStep c.loop (cerIn c i) = ok (p, t)) :
    CerK c i ∨ ∃ c', cerLineDot c i = ok (p, c') ∧ c'.loop = t ∧ (p = false → CerInv c') ∧
      ppu.display.glue.scan.line_of c'.ppu = ppu.display.glue.scan.line_of c.ppu ∧
      OamKept c.ppu c'.ppu ∧
      (p = false →
        (slept t).cfl.val - (slept t).wait.val =
          (slept c.loop).cfl.val - (slept c.loop).wait.val + 1) ∧
      (p = true → ((c'.ppu.core.d.current_line = 143#u8 ∧ vblank.vblank_at c'.ppu = ok true) ∨
          (c'.ppu.core.d.current_line ≠ 143#u8 ∧ hblank.hblank_at c'.ppu = ok true)) ∧
        (0 ≤ lineClock c.ppu → lineClock c.ppu ≤ 909 → lineClock c'.ppu = lineClock c.ppu + 2)) :=
  cer_line_dot_beside kani kD kL kR hinv hr hm (seenDma c.ppu)
    (from_vram_idle (in_frame_idle (dot_done_parts hinv.1).1)) hs

/-- The loop's first dot, as the glue has it: the loop's, the line's end
once drawn. -/
theorem loop_dot_first (l : Mode3Loop) (reads : Reads) (line : U8) :
    loop_dot l true reads line =
      (do let l1 ← ppu.display.background.relation.ceres_first_dot l reads; finish l1 line) := by
  unfold loop_dot finish
  simp only [↓reduceIte]
  congr 1
  funext l1
  obtain ⟨⟨st, wait, cfl, si, sc⟩, m3, f, m, oe, we, wx⟩ := l1
  cases st <;> simp [drawn]

/-- At `first_dot` the PPU's sleep ends in the dot. -/
theorem first_dot_wait {p : ppu.Ppu} (h : first_dot p = ok true) : p.pace.wait = 1#i32 := by
  unfold first_dot at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  exact h.1.1.1.1.1.1.1.2

/-- The loop's first dot's start, from what the scan left: at `first_dot`,
the line short of mode 3's longest. -/
theorem next_first {c : ppu.Ppu} (hd : dot_done c = ok true) (hf : first_dot c = ok true)
    (hcut : c.pace.cfl ≤ 443#i32) : unit_start_from c = ok true := by
  obtain ⟨l, hl⟩ := dot_done_loop hd
  exact start_of hd hl ceres_core.mode3.longest_line (by scalar_tac) (Or.inr hf)

/-- What the line holds of ceres at mode 3's start, as the scan leaves it:
what a dot leaves, the loop the PPU holds the line's, at its first dot
(`first_dot`): from the scan's last sleep (`Mode3Start`), the line 89 dots
long, no restart of the lead-in yet; or, on line 0 after the LCD is turned
on, from its last lock (`FirstLineVramLock`), the line 91 dots long, its
two dots more counted as a restart (eight dots of the budget). -/
def CerStartInv (c : CerLine) : Prop :=
  dot_done c.ppu = ok true ∧ loop_of c.ppu = ok c.loop ∧ first_dot c.ppu = ok true ∧
  ((c.loop.pace.cfl = 89#i32 ∧ c.restarts = 0#u8 ∧ c.ppu.pace.state = .Mode3Start) ∨
    (c.loop.pace.cfl = 91#i32 ∧ c.restarts = 1#u8 ∧ c.ppu.pace.state = .FirstLineVramLock))

/-- Ceres's first dot of mode 3 in the line beside the DMA `dm`, not one from
VRAM: from the scan's end, the loop
as `start_before` has it, where the loop's first dot gives `(p, t)`, the
line's dot is left out (WY matched in it), or gives `p` too, the loop `t`
beside the PPU after it, and leaves the line as the next dot takes it. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem cer_line_start_beside (kani : KaniGlue) (kL : KaniLength) (kFL : KaniFirstLength)
    {c : CerLine} {net}
    (hinv : CerStartInv c) (hsb : ppu.display.background.relation.start_before c.loop net = ok true)
    {i : DotIn} (dm : DmaSeen) (hv : dma.from_vram dm = ok false)
    {p t} (hs : ceres_core.mode3.cerStart c.loop (cerInD c i dm) = ok (p, t)) :
    CerKD c i dm ∨ ∃ c', cerLineDotD c i dm = ok (p, c') ∧ c'.loop = t ∧ CerInv c' ∧
      ppu.display.glue.scan.line_of c'.ppu = ppu.display.glue.scan.line_of c.ppu ∧
      OamKept c.ppu c'.ppu ∧
      (slept t).cfl.val - (slept t).wait.val = c.loop.pace.cfl.val := by
  obtain ⟨hdd, hL, hfd, hcase⟩ := hinv
  have hst : c.ppu.pace.state = .Mode3Start ∨ c.ppu.pace.state = .FirstLineVramLock := by
    rcases hcase with ⟨-, -, h⟩ | ⟨-, -, h⟩
    · exact Or.inl h
    · exact Or.inr h
  have hc443 : c.loop.pace.cfl ≤ 443#i32 := by
    rcases hcase with ⟨h, -, -⟩ | ⟨h, -, -⟩ <;> rw [h] <;> decide
  have hs0 := hs
  unfold ceres_core.mode3.cerStart at hs
  simp only [show (cerInD c i dm).1.1 = i.1 from rfl] at hs
  obtain ⟨l1, hl1, hs⟩ := bind_eq_ok hs
  simp only [Result.ok.injEq, Prod.mk.injEq] at hs
  obtain ⟨rfl, rfl⟩ := hs
  have hLP := loop_of_mixer hL i.1
  have hdP : dot_done (withMixer c.ppu i.1) = ok true := dot_done_mixer hL i.1 hdd
  have hfP : first_dot (withMixer c.ppu i.1) = ok true := (first_dot_mixer _ _).trans hfd
  obtain ⟨hs1, -, hc1⟩ := loop_of_sleep hL
  have hstart := next_first hdP hfP (by simp only [withMixer]; rw [← hc1]; exact hc443)
  have hns : isStart c.loop = true := by
    rcases hst with h | h <;> simp [isStart, hs1, h]
  have hstep : loopStep c.loop (cerInD c i dm) = ceres_core.mode3.cerStart c.loop (cerInD c i dm) := by
    simp [loopStep, hns]
  rcases ppu_dot_beside (vram := c.vram) kani hstart noInts dm hv with
    hwy | ⟨q, c', ints', l, regs', first, reads, l',
    hdot, -, hc', hl, -, hf, hrd, hld, hl', hr'', hdd'⟩
  · exact Or.inl (Or.inl hwy)
  rw [hLP] at hl
  obtain rfl := Result.ok_injective hl.symm
  have hfirst : first = true := hf.2 hst
  subst hfirst
  have hreads : (cerInD c i dm).2 = reads := readsOr_eq (dotReadsD_of (vram := c.vram) hrd)
  rw [hreads] at hl1
  rw [loop_dot_first] at hld
  obtain ⟨t1, ht1, hfin'⟩ := bind_eq_ok hld
  rw [hl1] at ht1
  obtain rfl := Result.ok_injective ht1
  have hsl : slept c.loop = c.loop.pace :=
    slept_pace (by rw [(loop_of_sleep hL).1]; rcases hst with h | h <;> simp [h])
  have hbud : ppu.display.background.relation.length.within_budget l1 c.restarts = ok true ∧
      c.restarts.val ≤ 7 ∧ (slept l1).cfl.val - (slept l1).wait.val = c.loop.pace.cfl.val := by
    rcases hcase with ⟨hc, hr0, -⟩ | ⟨hc, hr0, -⟩
    · obtain ⟨hw', hck⟩ := ceres_core.mode3.start_budget kL hsb (hsl ▸ hc) hl1
      exact ⟨hr0 ▸ hw', by rw [hr0]; decide, by rw [hc]; exact hck⟩
    · obtain ⟨hw', hck⟩ := ceres_core.mode3.first_start_budget kFL hsb (hsl ▸ hc) hl1
      exact ⟨hr0 ▸ hw', by rw [hr0]; decide, by rw [hc]; exact hck⟩
  right
  refine ⟨⟨c', l1, c.restarts, c.vram⟩, ?_, rfl,
    ⟨hdd'.1, ⟨regs', hr'', hfin'.trans hl'.symm⟩, hbud.1, hbud.2.1⟩,
    hdd'.2.1.trans (line_of_mixer _ _), (oam_mixer _ _).trans hdd'.2.2, hbud.2.2⟩
  unfold cerLineDotD
  rw [hstep, hs0]
  simp [hdot, hns, hc']
  rfl

/-- Ceres's first dot of mode 3 in the line: from the scan's end, the loop
as `start_before` has it, where the loop's first dot gives `(p, t)`, the
line's dot is left out (WY matched in it), or gives `p` too, the loop `t`
beside the PPU after it, and leaves the line as the next dot takes it. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem cer_line_start (kani : KaniGlue) (kL : KaniLength) (kFL : KaniFirstLength)
    {c : CerLine} {net}
    (hinv : CerStartInv c) (hsb : ppu.display.background.relation.start_before c.loop net = ok true)
    {i : DotIn} {p t} (hs : ceres_core.mode3.cerStart c.loop (cerIn c i) = ok (p, t)) :
    CerK c i ∨ ∃ c', cerLineDot c i = ok (p, c') ∧ c'.loop = t ∧ CerInv c' ∧
      ppu.display.glue.scan.line_of c'.ppu = ppu.display.glue.scan.line_of c.ppu ∧
      OamKept c.ppu c'.ppu ∧
      (slept t).cfl.val - (slept t).wait.val = c.loop.pace.cfl.val :=
  cer_line_start_beside kani kL kFL hinv hsb (seenDma c.ppu)
    (from_vram_idle (in_frame_idle (dot_done_parts hinv.1).1)) hs

end ceres_core.glue
