import Ceres.Bisim.GlueDot
import Ceres.Bisim.Length
open Aeneas Aeneas.Std Result

/-!
# One dot of the PPU after another

`ppu_dot` takes the PPU's dot from a dot's start (`unit_start_from`); the
dot it leaves (unless WY matched in it) is the next dot's start where the
loop it holds is between two of its dots and the line is short of mode 3's
longest (`LONGEST_LINE`). The rest the next dot takes, Kani's harness of the
dot's rest checks the PPU keeps (`dot_done`): the PPU in the line
(`in_frame`), an object's fetch of one left, the dot done. Mode 3's
relation holds the loop between two of its dots (`between_dots`, the line
drawn aside), so that, from a dot after which the loop is related to the
netlist's pipeline, the next dot is the loop's again (`dot_chains`). The
line is short of mode 3's longest where it is within its budget, the
lead-in restarted at most seven times (`next_within`, on `Length.lean`'s
`budget_cfl`). Once the loop has drawn the line, the PPU's dot runs and
leaves HBlank's next dot (`drawn_dot`), from what a dot leaves, no blank
pixel nor window tile in flight (`drawn_from_of`).
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue
open ceres_core.bisim (bind_eq_ok)
open ceres_core.mode3 (Related slept sleep_eq slept_pace)
open ceres_core.ppu.display.glue.dma (DmaSeen)

variable {vram : ppu.vram.Vram}

/-- Mode 3's relation holds the loop between two of its dots. -/
theorem related_between {l net g}
    (h : ppu.display.background.relation.related l net g = ok true) :
    ppu.display.background.relation.between_dots (slept l) = ok true := by
  unfold ppu.display.background.relation.related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · exact absurd (Result.ok_injective (h : ok false = ok true)) (by decide)
  unfold ppu.display.background.relation.related_but_pipeline at hb
  obtain ⟨o, ho, -⟩ := bind_eq_ok hb
  cases o
  · simp [ho] at hb
  clear hb
  rename' ho => hb
  unfold ppu.display.background.relation.related_but_objects at hb
  obtain ⟨s, -, hb⟩ := bind_eq_ok hb
  cases s
  · exact absurd (Result.ok_injective (hb : ok false = ok true)) (by decide)
  simp only [↓reduceIte] at hb
  obtain ⟨b1, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b2, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b3, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b4, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b5, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b6, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b7, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b8, -, hb⟩ := bind_eq_ok hb
  rw [sleep_eq, bind_ok] at hb
  obtain ⟨b9, h7, hb⟩ := bind_eq_ok hb
  obtain ⟨b10, -, hb⟩ := bind_eq_ok hb
  repeat (obtain ⟨_, -, hb⟩ := bind_eq_ok hb)
  simp only [Result.ok.injEq, Bool.and_eq_true] at hb
  rw [h7]
  simp [hb]

/-- Between two of its dots, the line not drawn, the loop is between two
dots of its own (`in_loop`). -/
theorem between_in_loop {p : ppu.display.Pace}
    (h : ppu.display.background.relation.between_dots p = ok true)
    (hd : p.state ≠ .HBlankStart) : in_loop p = ok true := by
  unfold ppu.display.background.relation.between_dots at h
  unfold in_loop
  revert h hd
  generalize p.state = st
  cases st <;> simp

/-- The loop the PPU holds sleeps as the PPU does, in a line as long. -/
theorem loop_of_sleep {c : ppu.Ppu} {l} (h : loop_of c = ok l) :
    l.pace.state = c.pace.state ∧ l.pace.wait = c.pace.wait ∧ l.pace.cfl = c.pace.cfl := by
  rw [(loop_of_parts h).1]
  exact ⟨rfl, rfl, rfl⟩

/-- The PPU with its state set to its own: the PPU (as Aeneas rebuilds it
after a `matches!`). -/
theorem rebuild_eq (c : ppu.Ppu) {s} (h : c.pace.state = s) :
    ({ c with pace := { c.pace with state := s } } : ppu.Ppu) = c := by
  subst h
  rfl

theorem paced_parts {p : ppu.display.Pace} (h : paced p = ok true) :
    p.state = .Mode3 ∧ p.wait = 1#i32 := by
  unfold paced at h
  revert h
  generalize p.state = st
  cases st <;> simp

/-- The loop at rest between two dots: the PPU in `Mode3` for the one dot, the
line not drawn. -/
theorem rests_parts {c : ppu.Ppu} {l} (h : rests_in_loop c = ok true) (hl : loop_of c = ok l) :
    paced c.pace = ok true ∧ (slept l).state ≠ .HBlankStart := by
  unfold rests_in_loop at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  rw [hl, bind_ok, sleep_eq, bind_ok] at h
  obtain ⟨d, hd, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  refine ⟨h.1 ▸ hb, fun hs => ?_⟩
  simp [ppu.display.background.relation.drawn, hs] at hd
  simp [hd] at h

/-- What a dot leaves (`dot_done`), part by part. -/
theorem dot_done_all {c : ppu.Ppu} (h : dot_done c = ok true) :
    in_frame c = ok true ∧ loop_ready c = ok true ∧ c.core.d.half_dot = false ∧
      clock_at c false = ok true ∧
      (c.pace.state = .HBlankStart → ppu.display.glue.scan.ended_ready c = ok true) ∧
      (c.pace.state = .HBlankStart ∨ rests_in_loop c = ok true ∨ first_dot c = ok true) ∧
      ∃ b, first_dot c = ok b := by
  unfold dot_done at h
  obtain ⟨⟨s, drawn⟩, hm, h⟩ := bind_eq_ok h
  have hs : s = c.pace.state ∧ (drawn = true ↔ c.pace.state = .HBlankStart) := by
    clear * - hm
    revert hm
    generalize c.pace.state = st
    cases st <;> simp [Result.ok.injEq] <;> intro h1 h2 <;> simp [← h1, ← h2]
  obtain ⟨rfl, hdr⟩ := hs
  dsimp only at h
  obtain ⟨b, hf, h⟩ := bind_eq_ok h
  obtain ⟨b1, hre, h⟩ := bind_eq_ok h
  obtain ⟨b2, hfd, h⟩ := bind_eq_ok h
  obtain ⟨b3, ho, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  obtain ⟨b4, hck, h⟩ := bind_eq_ok h
  obtain ⟨b5, her, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [Result.ok.injEq, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq,
    Bool.not_eq_true] at h
  obtain ⟨⟨⟨⟨⟨rfl, hr⟩, rfl⟩, hh⟩, rfl⟩, hd⟩ := h
  refine ⟨hf, ho, by simpa using hh, hck, fun hst => ?_, ?_, b2, hfd⟩
  · rcases hd with hd | hd
    · exact absurd (hdr.2 hst) (by simp [hd])
    · rw [← hd]
      exact her
  · rcases hr with (hr | rfl) | rfl
    · exact Or.inl (hdr.1 hr)
    · exact Or.inr (Or.inl hre)
    · exact Or.inr (Or.inr hfd)

/-- The parts of `dot_done` but where the PPU rests (`dot_done_all`). -/
theorem dot_done_parts {c : ppu.Ppu} (h : dot_done c = ok true) :
    in_frame c = ok true ∧ loop_ready c = ok true ∧ c.core.d.half_dot = false ∧
      clock_at c false = ok true ∧
      (c.pace.state = .HBlankStart → ppu.display.glue.scan.ended_ready c = ok true) :=
  have ⟨h1, h2, h3, h4, h5, _⟩ := dot_done_all h
  ⟨h1, h2, h3, h4, h5⟩

/-- Where a dot leaves the PPU: the line drawn, the loop at rest between two
dots, or at its first. -/
theorem dot_done_rests {c : ppu.Ppu} (h : dot_done c = ok true) :
    c.pace.state = .HBlankStart ∨ rests_in_loop c = ok true ∨ first_dot c = ok true :=
  (dot_done_all h).2.2.2.2.2.1

/-- At `first_dot` the PPU is where mode 3's loop starts: the scan's last
sleep, or line 0's last lock after the LCD is turned on. -/
theorem first_dot_start {p : ppu.Ppu} (h : first_dot p = ok true) :
    p.pace.state = .Mode3Start ∨ p.pace.state = .FirstLineVramLock := by
  unfold first_dot at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hb' : b = true := h.1.1.1.1.1.1.1.1
  subst hb'
  revert hb
  unfold starts_loop
  generalize p.pace.state = st
  cases st <;> simp [Result.ok.injEq]

/-- And its sleep is of one dot. -/
theorem first_dot_wait {p : ppu.Ppu} (h : first_dot p = ok true) : p.pace.wait = 1#i32 := by
  unfold first_dot at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  exact h.1.1.1.1.1.1.1.2

/-- What a dot leaves has drawn its line by the loop's sleep where it has by
the PPU's pace: then the two are the same. -/
theorem done_drawn {c : ppu.Ppu} {l} (h : dot_done c = ok true) (hl : loop_of c = ok l)
    (hs : (slept l).state = .HBlankStart) : c.pace.state = .HBlankStart := by
  have hp := (loop_of_parts hl).1
  rcases dot_done_rests h with h | h | h
  · exact h
  · exact absurd hs (rests_parts h hl).2
  · have hst := first_dot_start h
    rw [slept_pace (by rw [hp]; rcases hst with h | h <;> simp [h]), hp] at hs
    exact hs

theorem in_loop_ok (p : ppu.display.Pace) : ∃ b, in_loop p = ok b := by
  unfold in_loop
  split <;> simp

theorem object_ready_ok (p : ppu.display.Pace) (r : ppu.display.Mode3Run) :
    ∃ b, object_ready p r = ok b := by
  unfold object_ready
  generalize p.state = st
  cases st <;> simp

theorem paced_ok (p : ppu.display.Pace) : ∃ b, paced p = ok b := by
  unfold paced
  generalize p.state = st
  cases st <;> simp

/-- Between two of its dots the loop sleeps one dot or two. -/
theorem in_loop_wait {p : ppu.display.Pace} (h : in_loop p = ok true) :
    p.wait = 1#i32 ∨ p.wait = 2#i32 := by
  unfold in_loop at h
  revert h
  generalize p.state = st
  cases st <;> simp <;> intro h <;> simp [h]

/-- The line's length in the PPU's frame is at least the scan's. -/
theorem in_frame_cfl {c : ppu.Ppu} (h : in_frame c = ok true) : 80#i32 ≤ c.pace.cfl := by
  unfold in_frame at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq,
    ppu.display.MODE2_LENGTH] at h
  tauto

/-- At rest between two of the loop's dots the PPU's line is no longer than
the loop's, whose own sleep it does not count yet. -/
theorem rests_cfl {l : ppu.display.background.relation.Mode3Loop} (hs : l.pace.state = .Mode3)
    (hw : l.pace.wait = 1#i32) (hc : 80#i32 ≤ l.pace.cfl) (hloop : in_loop (slept l) = ok true)
    (h0 : 0#i32 ≤ (slept l).cfl) : l.pace.cfl ≤ (slept l).cfl := by
  have hwt := in_loop_wait hloop
  unfold slept at hwt h0 ⊢
  simp only [hs] at hwt h0 ⊢
  generalize core.num.I32.wrapping_sub
    (core.num.I32.wrapping_add l.mode3.wait l.pace.wait) 1#i32 = left at hwt h0 ⊢
  rw [hw] at h0 ⊢
  rcases hwt with rfl | rfl <;>
  · simp only [IScalar.le_equiv, core.num.I32.wrapping_add_val_eq,
      core.num.I32.wrapping_sub_val_eq] at hc h0 ⊢
    have := l.pace.cfl.hBounds
    simp only [Int.bmod_def] at h0 ⊢
    scalar_tac

/-- The dot's start, from what a dot left and where the loop is. -/
theorem start_of {c : ppu.Ppu} {l} {L : Std.I32} (hd : dot_done c = ok true)
    (hl : loop_of c = ok l) (hL : LONGEST_LINE = ok L) (hcut : c.pace.cfl ≤ L)
    (hat : (paced c.pace = ok true ∧ in_loop (slept l) = ok true) ∨ first_dot c = ok true) :
    unit_start_from c = ok true := by
  obtain ⟨hf, ho, hh, hck, -, -, bf, hbf⟩ := dot_done_all hd
  unfold loop_ready at ho
  rw [hl, bind_ok, sleep_eq, bind_ok] at ho
  obtain ⟨bp, hbp⟩ := paced_ok c.pace
  obtain ⟨bl, hbl⟩ := in_loop_ok (slept l)
  have hin : in_line c L = ok true := by
    unfold in_line
    simp [hf]
    exact hcut
  unfold unit_start_from at_dot
  simp only [hl, sleep_eq, bind_ok, hL, hin, hbf, ho, hbp, hbl, hck,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hh]
  rcases hat with ⟨h1, h2⟩ | h1
  · rw [hbp] at h1; rw [hbl] at h2
    obtain rfl := Result.ok_injective h1
    obtain rfl := Result.ok_injective h2
    simp
  · rw [hbf] at h1
    obtain rfl := Result.ok_injective h1
    simp

/-- What a dot left (`dot_done`) is the next dot's start where the loop it
holds is between two of its dots and the line short of mode 3's longest. -/
theorem next_dot {c : ppu.Ppu} {l} {L : Std.I32} (hd : dot_done c = ok true)
    (hl : loop_of c = ok l) (hloop : in_loop (slept l) = ok true) (hL : LONGEST_LINE = ok L)
    (h0 : 0#i32 ≤ (slept l).cfl) (hcut : (slept l).cfl ≤ L) : unit_start_from c = ok true := by
  have hp := (loop_of_parts hl).1
  rcases dot_done_rests hd with h | h | h
  · rw [slept_pace (by rw [hp, h]; simp), hp] at hloop
    simp [in_loop, h] at hloop
  · have hpc := (rests_parts h hl).1
    obtain ⟨hs, hw⟩ := paced_parts hpc
    have hc := rests_cfl (hp ▸ hs) (hp ▸ hw) (hp ▸ in_frame_cfl (dot_done_parts hd).1) hloop h0
    rw [hp] at hc
    exact start_of hd hl hL (by scalar_tac) (Or.inl ⟨hpc, hloop⟩)
  · have hst := first_dot_start h
    rw [slept_pace (by rw [hp]; rcases hst with h | h <;> simp [h]), hp] at hcut
    exact start_of hd hl hL hcut (Or.inr h)

/-- What a dot left is the next dot's start where the loop it holds is
related to the netlist's pipeline (mode 3's relation), the line not drawn
and short of mode 3's longest. -/
theorem next_related {c : ppu.Ppu} {k l net} {L : Std.I32} (hd : dot_done c = ok true)
    (hl : loop_of c = ok l) (hr : Related k net l) (hn : (slept l).state ≠ .HBlankStart)
    (hL : LONGEST_LINE = ok L) (h0 : 0#i32 ≤ (slept l).cfl) (hcut : (slept l).cfl ≤ L) :
    unit_start_from c = ok true :=
  have ⟨_, hg, _⟩ := hr
  next_dot hd hl (between_in_loop (related_between hg) hn) hL h0 hcut

/-- The PPU's dot in mode 3, from a dot's start, chained: WY matched in it,
or it leaves the loop the PPU holds as the loop's dot leaves it
(`ppu_dot`), and the PPU at the next dot's start wherever mode 3's
relation holds that loop, the line not drawn and short of mode 3's
longest. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem dot_chains (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints) :
    WyMatched vram c ints ∨
    ∃ c' ints' l regs first reads l', ppuDot vram c ints = ok (c', ints') ∧ loop_of c = ok l ∧
      registers c = ok regs ∧ (first = true ↔ (c.pace.state = .Mode3Start ∨ c.pace.state = .FirstLineVramLock)) ∧
      DotReads vram c ints reads ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c' = ok l' ∧ registers c' = ok regs ∧ scan.line_of c' = scan.line_of c ∧
      OamKept c c' ∧
      ∀ k net L, Related k net l' → (slept l').state ≠ .HBlankStart → LONGEST_LINE = ok L →
        0#i32 ≤ (slept l').cfl → (slept l').cfl ≤ L → unit_start_from c' = ok true := by
  rcases ppu_dot kani h ints with hw | ⟨c', ints', l, regs, first, reads, l', hd, hl, hr, hf, hrd,
    hld, hl', hr', hdd, hln, hok⟩
  · exact Or.inl hw
  · exact Or.inr ⟨c', ints', l, regs, first, reads, l', hd, hl, hr, hf, hrd, hld, hl', hr',
      hln, hok, fun _ _ _ hrel hn hL h0 hcut => next_related hdd hl' hrel hn hL h0 hcut⟩

/-- What a dot left is the next dot's start where the loop it holds is
related to the netlist's pipeline, the line not drawn and within its
budget (`within_budget`), the lead-in restarted at most seven times
(`lead-in-restarts-few`): the line is then short of mode 3's longest
(`budget_cfl`). -/
-- @assumes lead-in-restarts-few
theorem next_within (kL : ceres_core.mode3.KaniLength) {c : ppu.Ppu} {l net g r}
    (hd : dot_done c = ok true) (hl : loop_of c = ok l)
    (hr : ppu.display.background.relation.related l net g = ok true)
    (hn : (slept l).state ≠ .HBlankStart)
    (hw : ppu.display.background.relation.length.within_budget l r = ok true)
    (h7 : r.val ≤ 7) : unit_start_from c = ok true :=
  next_related hd hl (ceres_core.mode3.related_some hr).choose_spec hn
    ceres_core.mode3.longest_line
    (ceres_core.mode3.budget_nonneg hw)
    (ceres_core.mode3.le_longest (ceres_core.mode3.budget_cfl kL hr hw h7))

/-- The line's clock as Rust computes it (`line_clock`) is `lineClock`. -/
theorem line_clock_val {p : ppu.Ppu} {x : I32} (h : line_clock p = ok x) :
    x.val = lineClock p := by
  unfold line_clock at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.timing.LcdTiming.position,
    bind_ok] at h
  obtain ⟨i, hi, h⟩ := bind_eq_ok h
  have vi := clock_lead_val hi
  have vh := ceres_core.mode3.i32_sub_val h
  unfold lineClock
  omega

/-- Where `ticked` holds of a half dot within the line, the line's clock
(`lineClock`) is at it. -/
theorem ticked_eq {d : ppu.Ppu} {x : I32} (h : ticked d x = ok true) (h0 : 0 ≤ x.val)
    (h1 : x.val < 912) : lineClock d = x.val := by
  unfold ticked at h
  simp only [ppu.display.LINE_LENGTH,
    ceres_core.mode3.i32_mul_eq (x := 2#i32) (y := 456#i32) (z := 912#i32) (by simp)] at h
  obtain ⟨c, hc, h⟩ := bind_eq_ok h
  simp only [bind_ok] at h
  obtain ⟨r, hr, h⟩ := bind_eq_ok h
  obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec x (y := 912#i32) (by simp))
  rw [hr] at hz
  obtain rfl := Result.ok_injective hz
  simp only [Result.ok.injEq, decide_eq_true_eq] at h
  rw [← line_clock_val hc, h, hzv, Int.tmod_eq_emod_of_nonneg h0]
  exact Int.emod_eq_of_lt h0 (by simpa using h1)

/-- What the PPU sees of the DMA is no part of the line's clock. -/
theorem lineClock_putDma (p : ppu.Ppu) (d : DmaSeen) : lineClock (putDma p d) = lineClock p := rfl

/-- The PPU's dot once the loop has drawn the line, beside the DMA `d`,
runs, and, what the PPU saw before put back, leaves HBlank's next dot as the
HBlank glue takes it (`hblank_at`), or, on the last visible line, as
VBlank's does (`vblank_at`); the line drawn and OAM's byte `k` as they
were, and the line's clock (`lineClock`) two half dots on. -/
-- @assumes glue-memories-through-hooks
theorem drawn_dot_beside_at (kD : KaniDrawn) {c : ppu.Ppu} (h : drawn_from c = ok true) (ints k)
    (d : DmaSeen) :
    ∃ q c' ints', ppuDot vram (putDma c d) ints = ok (q, ints') ∧ seenDma q = d ∧
      c' = putDma q (seenDma c) ∧
      ((c'.core.d.current_line = 143#u8 ∧ vblank.vblank_at c' = ok true) ∨
        (c'.core.d.current_line ≠ 143#u8 ∧ hblank.hblank_at c' = ok true)) ∧
      scan.line_of c' = scan.line_of c ∧
      DotKept c c' k ∧
      ppu.display.glue.latches_of c' = ppu.display.glue.latches_of c ∧
      (0 ≤ lineClock c → lineClock c ≤ 909 → lineClock c' = lineClock c + 2) := by
  obtain ⟨c1, h1⟩ := kD.1 c ints k d h
  unfold drawn_start_agrees at h1
  obtain ⟨was, hwas, h1⟩ := bind_eq_ok h1
  obtain ⟨lt1, hlt1, h1⟩ := bind_eq_ok h1
  obtain ⟨clk, hclk, h1⟩ := bind_eq_ok h1
  obtain ⟨held, hheld, h1⟩ := bind_eq_ok h1
  rw [seen_dma_eq] at hheld
  obtain rfl := Result.ok_injective hheld
  obtain ⟨e1, he1', h1⟩ := bind_eq_ok h1
  rw [put_dma_eq] at he1'
  obtain rfl := Result.ok_injective he1'
  obtain ⟨⟨runs, q1, i1⟩, hu1, h1⟩ := bind_eq_ok h1
  obtain ⟨ds, hds, h1⟩ := bind_eq_ok h1
  rw [seen_dma_eq] at hds
  obtain rfl := Result.ok_injective hds
  obtain ⟨left, hleft, h1⟩ := bind_eq_ok h1
  obtain ⟨e3, he3, h1⟩ := bind_eq_ok h1
  rw [put_dma_eq] at he3
  obtain rfl := Result.ok_injective he3
  obtain ⟨t1, ht1, h1⟩ := bind_eq_ok h1
  obtain ⟨b, hb, h1⟩ := bind_eq_ok h1
  obtain ⟨b1, hb1, h1⟩ := bind_eq_ok h1
  obtain ⟨bl1, hbl1, h1⟩ := bind_eq_ok h1
  obtain ⟨b2, hb2, h1⟩ := bind_eq_ok h1
  have k1 := (show bl1 = true by
    have := h1
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at this
    tauto) ▸ hbl1
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h1
  obtain ⟨⟨⟨⟨rfl, rfl⟩, ⟨rfl, rfl⟩, -⟩, rfl⟩, -⟩ := h1
  have hs1 := same_dma_eq hleft
  obtain ⟨c2, h2⟩ := kD.2.1 _ vram i1 k d hb2
  unfold drawn_machine_agrees at h2
  obtain ⟨was2, hwas2, h2⟩ := bind_eq_ok h2
  obtain ⟨lt2, hlt2, h2⟩ := bind_eq_ok h2
  obtain ⟨clk2, hclk2, h2⟩ := bind_eq_ok h2
  obtain ⟨held2, hheld2, h2⟩ := bind_eq_ok h2
  rw [seen_dma_eq] at hheld2
  obtain rfl := Result.ok_injective hheld2
  obtain ⟨f1, hf1, h2⟩ := bind_eq_ok h2
  rw [put_dma_eq] at hf1
  obtain rfl := Result.ok_injective hf1
  obtain ⟨⟨q2, i2⟩, hst, h2⟩ := bind_eq_ok h2
  obtain ⟨ds2, hds2, h2⟩ := bind_eq_ok h2
  rw [seen_dma_eq] at hds2
  obtain rfl := Result.ok_injective hds2
  obtain ⟨left2, hleft2, h2⟩ := bind_eq_ok h2
  obtain ⟨f3, hf3, h2⟩ := bind_eq_ok h2
  rw [put_dma_eq] at hf3
  obtain rfl := Result.ok_injective hf3
  obtain ⟨b3, hb3, h2⟩ := bind_eq_ok h2
  obtain ⟨b4, hb4, h2⟩ := bind_eq_ok h2
  obtain ⟨b5, hb5, h2⟩ := bind_eq_ok h2
  obtain ⟨bl2, hbl2, h2⟩ := bind_eq_ok h2
  have k2 := (show bl2 = true by
    have := h2
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at this
    tauto) ▸ hbl2
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h2
  obtain ⟨⟨⟨⟨⟨rfl, rfl⟩, rfl⟩, -⟩, rfl⟩, -⟩ := h2
  have hs2 := same_dma_eq hleft2
  have hq1 : putDma (putDma q1 (seenDma c)) d = q1 := by rw [putDma_put, ← hs1, putDma_seen]
  rw [hq1] at hst
  obtain ⟨c3, h3⟩ := kD.2.2 _ i2 k d hb3
  unfold drawn_rest_agrees at h3
  obtain ⟨was3, hwas3, h3⟩ := bind_eq_ok h3
  obtain ⟨lt3, hlt3, h3⟩ := bind_eq_ok h3
  obtain ⟨clk3, hclk3, h3⟩ := bind_eq_ok h3
  obtain ⟨held3, hheld3, h3⟩ := bind_eq_ok h3
  rw [seen_dma_eq] at hheld3
  obtain rfl := Result.ok_injective hheld3
  obtain ⟨g1, hg1, h3⟩ := bind_eq_ok h3
  rw [put_dma_eq] at hg1
  obtain rfl := Result.ok_injective hg1
  obtain ⟨d3, he1, h3⟩ := bind_eq_ok h3
  obtain ⟨⟨runs2, d4, i4⟩, hu2, h3⟩ := bind_eq_ok h3
  obtain ⟨d5, he2, h3⟩ := bind_eq_ok h3
  obtain ⟨ds3, hds3, h3⟩ := bind_eq_ok h3
  rw [seen_dma_eq] at hds3
  obtain rfl := Result.ok_injective hds3
  obtain ⟨left3, hleft3, h3⟩ := bind_eq_ok h3
  obtain ⟨g5, hg5, h3⟩ := bind_eq_ok h3
  rw [put_dma_eq] at hg5
  obtain rfl := Result.ok_injective hg5
  obtain ⟨pc, hpc, h3⟩ := bind_eq_ok h3
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨i, hi, h3⟩ := bind_eq_ok h3
  obtain ⟨b6, hb6, h3⟩ := bind_eq_ok h3
  obtain ⟨t3, ht3, h3⟩ := bind_eq_ok h3
  obtain ⟨b7, hb7, h3⟩ := bind_eq_ok h3
  obtain ⟨k8, hk8, h3⟩ := bind_eq_ok h3
  obtain ⟨b8, hb8, h3⟩ := bind_eq_ok h3
  obtain ⟨bl3, hbl3, h3⟩ := bind_eq_ok h3
  have k3 := (show bl3 = true by
    have := h3
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at this
    tauto) ▸ hbl3
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true,
    decide_eq_true_eq, Bool.not_eq_true] at h3
  obtain ⟨⟨⟨⟨⟨⟨hr2, rfl⟩, rfl⟩, rfl⟩, -⟩, rfl⟩, -⟩ := h3
  have hs3 := same_dma_eq hleft3
  have hq2 : putDma (putDma q2 (seenDma (putDma q1 (seenDma c)))) d = q2 := by
    rw [putDma_put, ← hs2, putDma_seen]
  rw [hq2] at he1
  simp only [seenDma_put] at hb6 hwas3 hb8 hclk3 hb7
  refine ⟨d5, putDma d5 (seenDma c), i4, ?_, hs3, rfl, ?_, ?_, ?_, ?_, ?_⟩
  · unfold ppuDot ppu.display.Ppu.run_display
    simp [hu1, hst, he1, hu2, hr2, he2]
  · have hi143 : i = 143#u8 := by
      obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
        (UScalar.sub_spec (x := ppu.display.LINES) (y := 1#u8)
          (by simp [ppu.display.LINES, ppu.PX_HEIGHT]))
      rw [hi] at hz
      obtain rfl := Result.ok_injective hz
      apply UScalar.eq_of_val_eq
      simp only [hzv.1, ppu.display.LINES, ppu.PX_HEIGHT]
      simp
    by_cases hc : (putDma d5 (seenDma c)).core.d.current_line = i
    · simp only [hc, ↓reduceIte] at hb6
      exact Or.inl ⟨hc.trans hi143, hb6⟩
    · simp only [hc, ↓reduceIte] at hb6
      exact Or.inr ⟨fun e => hc (e.trans hi143.symm), hb6⟩
  · exact (keeps_dot hwas3 hk8 hb8).1.trans ((keeps_of hwas2 hb5).1.trans (keeps_of hwas hb1).1)
  · exact ((keeps_of hwas hb1).2.trans (keeps_of hwas2 hb5).2).dot (keeps_dot hwas3 hk8 hb8).2
  · exact (latches_kept hlt3 k3).trans ((latches_kept hlt2 k2).trans (latches_kept hlt1 k1))
  · intro h0 h909
    have v0 := line_clock_val hclk
    have v1 : t1.val = clk.val + 1 := by
      have := ceres_core.mode3.i32_add_val ht1
      simpa using this
    have e1 := ticked_eq hb (by omega) (by omega)
    have v2 := line_clock_val hclk2
    have e2 := ticked_eq hb4 (by omega) (by omega)
    have v3c := line_clock_val hclk3
    have v3 : t3.val = clk3.val + 1 := by
      have := ceres_core.mode3.i32_add_val ht3
      simpa using this
    simp only [seenDma_put, lineClock_putDma] at v0 v2 v3c e1 e2
    have e3 := ticked_eq hb7 (by omega) (by omega)
    simp only [seenDma_put, lineClock_putDma] at e3 ⊢
    omega

/-- The same with the DMA as it is (`drawn_dot_beside_at`). -/
-- @assumes glue-memories-through-hooks
theorem drawn_dot_at (kD : KaniDrawn) {c : ppu.Ppu} (h : drawn_from c = ok true) (ints k) :
    ∃ c' ints', ppuDot vram c ints = ok (c', ints') ∧
      ((c'.core.d.current_line = 143#u8 ∧ vblank.vblank_at c' = ok true) ∨
        (c'.core.d.current_line ≠ 143#u8 ∧ hblank.hblank_at c' = ok true)) ∧
      scan.line_of c' = scan.line_of c ∧
      DotKept c c' k ∧
      (0 ≤ lineClock c → lineClock c ≤ 909 → lineClock c' = lineClock c + 2) := by
  obtain ⟨q, c', ints', hd, hs, rfl, rest⟩ := drawn_dot_beside_at kD h ints k (seenDma c)
  rw [putDma_seen] at hd
  have hq : putDma q (seenDma c) = q := by rw [← hs, putDma_seen]
  rw [hq] at rest
  exact ⟨q, ints', hd, rest.1, rest.2.1, rest.2.2.1, rest.2.2.2.2⟩

/-- The PPU's dot once the loop has drawn the line (`drawn_dot_at`), the line
drawn and OAM as they were. -/
-- @assumes glue-memories-through-hooks
theorem drawn_dot (kD : KaniDrawn) {c : ppu.Ppu} (h : drawn_from c = ok true) (ints) :
    ∃ c' ints', ppuDot vram c ints = ok (c', ints') ∧
      ((c'.core.d.current_line = 143#u8 ∧ vblank.vblank_at c' = ok true) ∨
        (c'.core.d.current_line ≠ 143#u8 ∧ hblank.hblank_at c' = ok true)) ∧
      scan.line_of c' = scan.line_of c ∧ OamKept c c' ∧
      (0 ≤ lineClock c → lineClock c ≤ 909 → lineClock c' = lineClock c + 2) := by
  obtain ⟨c', ints', hd, hn, hl, -, ht⟩ := drawn_dot_at kD h ints (anyOf 0#u8)
  refine ⟨c', ints', hd, hn, hl, oam_kept_each Prod.fst hd fun k => ?_, ht⟩
  obtain ⟨c'', ints'', hd', -, -, hk, -⟩ := drawn_dot_at kD h ints k
  exact ⟨(c'', ints''), hd', hk⟩

/-- The PPU's dot once the loop has drawn the line, beside the DMA `d`
(`drawn_dot_beside_at`), the line drawn and OAM as they were. -/
-- @assumes glue-memories-through-hooks
theorem drawn_dot_beside (kD : KaniDrawn) {c : ppu.Ppu} (h : drawn_from c = ok true) (ints)
    (d : DmaSeen) :
    ∃ q c' ints', ppuDot vram (putDma c d) ints = ok (q, ints') ∧ seenDma q = d ∧
      c' = putDma q (seenDma c) ∧
      ((c'.core.d.current_line = 143#u8 ∧ vblank.vblank_at c' = ok true) ∨
        (c'.core.d.current_line ≠ 143#u8 ∧ hblank.hblank_at c' = ok true)) ∧
      scan.line_of c' = scan.line_of c ∧ OamKept c c' ∧
      ppu.display.glue.latches_of c' = ppu.display.glue.latches_of c ∧
      (0 ≤ lineClock c → lineClock c ≤ 909 → lineClock c' = lineClock c + 2) := by
  obtain ⟨q, c', ints', hd, hs, hc', hn, hl, -, hlat, ht⟩ := drawn_dot_beside_at kD h ints (anyOf 0#u8) d
  refine ⟨q, c', ints', hd, hs, hc', hn, hl, ?_, hlat, ht⟩
  rw [hc']
  refine oam_kept_each (fun x : ppu.Ppu × interrupts.Interrupts => putDma x.1 (seenDma c)) hd
    fun k => ?_
  obtain ⟨q', c'', ints'', hd', -, hc'', -, -, hk, -, -⟩ := drawn_dot_beside_at kD h ints k d
  exact ⟨(q', ints''), hd', by rw [← hc'']; exact hk⟩

/-- The background's copy keeps its blank pixel. -/
theorem bg_clone_blank {b b' : ppu.display.background.Background}
    (h : ppu.display.background.Background.Insts.CoreCloneClone.clone b = ok b') :
    b'.insert_blank = b.insert_blank := by
  unfold ppu.display.background.Background.Insts.CoreCloneClone.clone at h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨x, -, h⟩ := bind_eq_ok h
  obtain ⟨y, hy, h⟩ := bind_eq_ok h
  obtain ⟨f, -, h⟩ := bind_eq_ok h
  obtain ⟨s, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  simpa [lift, core.clone.impls.CloneBool.clone] using hy.symm

/-- The drawn line's dot's start, from what a dot left, the PPU in
`HBlankStart` between two dots, the line short of mode 3's longest, no
blank pixel inserted and the window's tile not being fetched (which mode 3's
relation holds of a drawn line). -/
theorem drawn_from_of {c : ppu.Ppu} (hd : dot_done c = ok true)
    (hs : c.pace.state = .HBlankStart) (hw : c.pace.wait = 1#i32) (hcut : c.pace.cfl ≤ 443#i32)
    (hib : c.mode3.run.bg.insert_blank = false) (hbf : c.mode3.run.window.being_fetched = false) :
    drawn_from c = ok true := by
  obtain ⟨hf, -, hh, hck, her⟩ := dot_done_parts hd
  have her := her hs
  have hl : in_line c 445#i32 = ok true := by
    unfold in_line
    simp [hf]
    scalar_tac
  have hlr : ppu.display.glue.scan.line_ready c = ok true := by
    have ho := (dot_done_parts hd).2.1
    unfold loop_ready at ho
    obtain ⟨l, hl, -⟩ := bind_eq_ok ho
    have hm := (loop_of_parts hl).2.1
    obtain ⟨-, hw', bg, hbg, hb⟩ := mode3_of_parts hm
    have hib' : l.mode3.run.bg.insert_blank = false := by
      rw [hb, bg_clone_blank hbg, hib]
    unfold ppu.display.glue.scan.line_ready
    simp [her, hm, hib', hw', hbf]
  obtain ⟨⟨st, wait, cfl, si, sc⟩, m3, core⟩ := c
  simp only at hs hw hh
  subst hs hw
  unfold drawn_from
  rw [ceres_core.mode3.longest_line, bind_ok, hl, bind_ok]
  simp [hck, hlr, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]
  exact hh

end ceres_core.glue
