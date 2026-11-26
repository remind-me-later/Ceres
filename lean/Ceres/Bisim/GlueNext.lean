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
open ceres_core.mode3 (Related)

/-- Mode 3's relation holds the loop between two of its dots. -/
theorem related_between {l net g}
    (h : ppu.display.background.relation.related l net g = ok true) :
    ppu.display.background.relation.between_dots l.pace = ok true := by
  unfold ppu.display.background.relation.related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · exact absurd (Result.ok_injective (h : ok false = ok true)) (by decide)
  unfold ppu.display.background.relation.related_but_pipeline at hb
  obtain ⟨s, -, hb⟩ := bind_eq_ok hb
  cases s
  · exact absurd (Result.ok_injective (hb : ok false = ok true)) (by decide)
  simp only [↓reduceIte] at hb
  obtain ⟨b1, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b2, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b3, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b4, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b5, h5, hb⟩ := bind_eq_ok hb
  obtain ⟨b6, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b7, -, hb⟩ := bind_eq_ok hb
  obtain ⟨b8, -, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq, Bool.and_eq_true] at hb
  rw [h5]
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
  unfold loop_of at h
  obtain ⟨pace, hp, h⟩ := bind_eq_ok h
  obtain ⟨pc, -, h⟩ := bind_eq_ok h
  obtain ⟨f, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨b1, -, h⟩ := bind_eq_ok h
  obtain ⟨i1, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  unfold copy_pace at hp
  obtain ⟨saved, -, hp'⟩ := bind_eq_ok hp
  obtain ⟨bg, -, hp''⟩ := bind_eq_ok hp'
  simp only [Result.ok.injEq] at hp''
  subst hp''
  exact ⟨rfl, rfl, rfl⟩

/-- Whether the PPU is at the loop's first dot is decided. -/
theorem first_dot_ok (c : ppu.Ppu) : ∃ b, first_dot c = ok b := by
  unfold first_dot
  split <;> simp [ppu.display.pos, core.num.I8.cast_unsigned]

/-- The PPU with its state set to its own: the PPU (as Aeneas rebuilds it
after a `matches!`). -/
theorem rebuild_eq (c : ppu.Ppu) {s} (h : c.pace.state = s) :
    ({ c with pace := { c.pace with state := s } } : ppu.Ppu) = c := by
  subst h
  rfl

/-- What a dot leaves (`dot_done`), part by part. -/
theorem dot_done_parts {c : ppu.Ppu} (h : dot_done c = ok true) :
    in_frame c = ok true ∧ object_ready c.pace = ok true ∧ c.core.d.half_dot = false ∧
      clock_at c false = ok true ∧
      (c.pace.state = .HBlankStart → ppu.display.glue.scan.ended_ready c = ok true) := by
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
  obtain ⟨b1, ho, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  obtain ⟨b2, hck, h⟩ := bind_eq_ok h
  obtain ⟨b3, her, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [Result.ok.injEq, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq,
    Bool.not_eq_true] at h
  obtain ⟨⟨⟨⟨rfl, rfl⟩, hh⟩, rfl⟩, hd⟩ := h
  refine ⟨hf, ho, by simpa using hh, hck, fun hst => ?_⟩
  rcases hd with hd | hd
  · exact absurd (hdr.2 hst) (by simp [hd])
  · rw [← hd]
    exact her

/-- What a dot left (`dot_done`) is the next dot's start where the loop it
holds is between two of its dots and the line short of mode 3's longest. -/
theorem next_dot {c : ppu.Ppu} {l} {L : Std.I32} (hd : dot_done c = ok true)
    (hl : loop_of c = ok l) (hloop : in_loop l.pace = ok true) (hL : LONGEST_LINE = ok L)
    (hcut : l.pace.cfl ≤ L) : unit_start_from c = ok true := by
  obtain ⟨hs, hw, hc⟩ := loop_of_sleep hl
  obtain ⟨hf, ho, hh, hck, -⟩ := dot_done_parts hd
  have hloop' : in_loop c.pace = ok true := by
    unfold in_loop at hloop ⊢
    rw [hs, hw] at hloop
    exact hloop
  obtain ⟨b3, h3⟩ := first_dot_ok c
  rw [hc] at hcut
  unfold unit_start_from at_dot in_line
  simp [hloop', ho, hL, hf, h3, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hh, hck]
  exact hcut

/-- What a dot left is the next dot's start where the loop it holds is
related to the netlist's pipeline (mode 3's relation), the line not drawn
and short of mode 3's longest. -/
theorem next_related {c : ppu.Ppu} {l net} {L : Std.I32} (hd : dot_done c = ok true)
    (hl : loop_of c = ok l) (hr : Related net l) (hn : l.pace.state ≠ .HBlankStart)
    (hL : LONGEST_LINE = ok L) (hcut : l.pace.cfl ≤ L) : unit_start_from c = ok true :=
  have ⟨_, hg⟩ := hr
  next_dot hd hl (between_in_loop (related_between hg) hn) hL hcut

/-- The PPU's dot in mode 3, from a dot's start, chained: WY matched in it,
or it leaves the loop the PPU holds as the loop's dot leaves it
(`ppu_dot`), and the PPU at the next dot's start wherever mode 3's
relation holds that loop, the line not drawn and short of mode 3's
longest. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem dot_chains (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints) :
    WyMatched c ints ∨
    ∃ c' ints' l regs first reads l', ppuDot c ints = ok (c', ints') ∧ loop_of c = ok l ∧
      registers c = ok regs ∧ (first = true ↔ c.pace.state = .Mode3Start) ∧
      DotReads c ints reads ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c' = ok l' ∧ registers c' = ok regs ∧ scan.line_of c' = scan.line_of c ∧
      OamKept c c' ∧
      ∀ net L, Related net l' → l'.pace.state ≠ .HBlankStart → LONGEST_LINE = ok L →
        l'.pace.cfl ≤ L → unit_start_from c' = ok true := by
  rcases ppu_dot kani h ints with hw | ⟨c', ints', l, regs, first, reads, l', hd, hl, hr, hf, hrd,
    hld, hl', hr', hdd, hln, hok⟩
  · exact Or.inl hw
  · exact Or.inr ⟨c', ints', l, regs, first, reads, l', hd, hl, hr, hf, hrd, hld, hl', hr',
      hln, hok, fun _ _ hrel hn hL hcut => next_related hdd hl' hrel hn hL hcut⟩

/-- What a dot left is the next dot's start where the loop it holds is
related to the netlist's pipeline, the line not drawn and within its
budget (`within_budget`), the lead-in restarted at most seven times
(`lead-in-restarts-few`): the line is then short of mode 3's longest
(`budget_cfl`). -/
-- @assumes lead-in-restarts-few
theorem next_within (kL : ceres_core.mode3.KaniLength) {c : ppu.Ppu} {l net g r}
    (hd : dot_done c = ok true) (hl : loop_of c = ok l)
    (hr : ppu.display.background.relation.related l net g = ok true)
    (hn : l.pace.state ≠ .HBlankStart)
    (hw : ppu.display.background.relation.length.within_budget l r = ok true)
    (h7 : r.val ≤ 7) : unit_start_from c = ok true :=
  next_related hd hl ⟨g, hr⟩ hn ceres_core.mode3.longest_line
    (ceres_core.mode3.budget_cfl kL hr hw h7)

/-- Where `ticked` holds of a half dot within the line, the LCD timing's
clock is at it. -/
theorem ticked_eq {d : ppu.Ppu} {x : I32} (h : ticked d x = ok true) (h0 : 0 ≤ x.val)
    (h1 : x.val < 912) : d.core.d.timing.h = x := by
  unfold ticked at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.display.timing.LcdTiming.position,
    bind_ok, ppu.display.LINE_LENGTH,
    ceres_core.mode3.i32_mul_eq (x := 2#i32) (y := 456#i32) (z := 912#i32) (by simp)] at h
  obtain ⟨r, hr, h⟩ := bind_eq_ok h
  obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec x (y := 912#i32) (by simp))
  rw [hr] at hz
  obtain rfl := Result.ok_injective hz
  simp only [Result.ok.injEq, decide_eq_true_eq] at h
  rw [h]
  apply IScalar.eq_of_val_eq
  rw [hzv, Int.tmod_eq_emod_of_nonneg h0]
  exact Int.emod_eq_of_lt h0 (by simpa using h1)

/-- The PPU's dot once the loop has drawn the line runs, and leaves HBlank's
next dot as the HBlank glue takes it (`hblank_at`), or, on the last visible
line, as VBlank's does (`vblank_at`); the line drawn and OAM's byte `k` as
they were, and the LCD timing's clock two half dots on. -/
-- @assumes glue-memories-through-hooks
theorem drawn_dot_at (kD : KaniDrawn) {c : ppu.Ppu} (h : drawn_from c = ok true) (ints k) :
    ∃ c' ints', ppuDot c ints = ok (c', ints') ∧
      ((c'.core.d.current_line = 143#u8 ∧ vblank.vblank_at c' = ok true) ∨
        (c'.core.d.current_line ≠ 143#u8 ∧ hblank.hblank_at c' = ok true)) ∧
      scan.line_of c' = scan.line_of c ∧
      oam_byte c' k = oam_byte c k ∧
      (0 ≤ c.core.d.timing.h.val → c.core.d.timing.h.val ≤ 909 →
        c'.core.d.timing.h.val = c.core.d.timing.h.val + 2) := by
  obtain ⟨c1, h1⟩ := kD.1 c ints k h
  unfold drawn_start_agrees at h1
  obtain ⟨was, hwas, h1⟩ := bind_eq_ok h1
  obtain ⟨pc, hpc, h1⟩ := bind_eq_ok h1
  obtain ⟨cp, hcp, h1⟩ := bind_eq_ok h1
  obtain ⟨⟨runs, d1, i1⟩, hu1, h1⟩ := bind_eq_ok h1
  obtain ⟨t1, ht1, h1⟩ := bind_eq_ok h1
  obtain ⟨b, hb, h1⟩ := bind_eq_ok h1
  obtain ⟨b1, hb1, h1⟩ := bind_eq_ok h1
  obtain ⟨b2, hb2, h1⟩ := bind_eq_ok h1
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h1
  obtain ⟨⟨⟨rfl, rfl⟩, rfl, rfl⟩, -⟩ := h1
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  simp only [ppu.display.timing.LcdTiming.position, Result.ok.injEq] at hcp
  subst hcp
  obtain ⟨c2, h2⟩ := kD.2.1 d1 i1 k hb2
  unfold drawn_machine_agrees at h2
  obtain ⟨was2, hwas2, h2⟩ := bind_eq_ok h2
  obtain ⟨pc2, hpc2, h2⟩ := bind_eq_ok h2
  obtain ⟨cp2, hcp2, h2⟩ := bind_eq_ok h2
  obtain ⟨⟨d2, i2⟩, hst, h2⟩ := bind_eq_ok h2
  obtain ⟨b3, hb3, h2⟩ := bind_eq_ok h2
  obtain ⟨b4, hb4, h2⟩ := bind_eq_ok h2
  obtain ⟨b5, hb5, h2⟩ := bind_eq_ok h2
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at h2
  obtain ⟨⟨⟨rfl, rfl⟩, rfl⟩, -⟩ := h2
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc2
  subst hpc2
  simp only [ppu.display.timing.LcdTiming.position, Result.ok.injEq] at hcp2
  subst hcp2
  obtain ⟨c3, h3⟩ := kD.2.2 d2 i2 k hb3
  unfold drawn_rest_agrees at h3
  obtain ⟨was3, hwas3, h3⟩ := bind_eq_ok h3
  obtain ⟨pc3, hpc3, h3⟩ := bind_eq_ok h3
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc3
  subst hpc3
  obtain ⟨cp3, hcp3, h3⟩ := bind_eq_ok h3
  simp only [ppu.display.timing.LcdTiming.position, Result.ok.injEq] at hcp3
  subst hcp3
  obtain ⟨d3, he1, h3⟩ := bind_eq_ok h3
  obtain ⟨⟨runs2, d4, i4⟩, hu2, h3⟩ := bind_eq_ok h3
  obtain ⟨d5, he2, h3⟩ := bind_eq_ok h3
  obtain ⟨pc, hpc, h3⟩ := bind_eq_ok h3
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨i, hi, h3⟩ := bind_eq_ok h3
  obtain ⟨b6, hb6, h3⟩ := bind_eq_ok h3
  obtain ⟨t3, ht3, h3⟩ := bind_eq_ok h3
  obtain ⟨b7, hb7, h3⟩ := bind_eq_ok h3
  obtain ⟨b8, hb8, h3⟩ := bind_eq_ok h3
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true,
    decide_eq_true_eq, Bool.not_eq_true] at h3
  obtain ⟨⟨⟨⟨hr2, rfl⟩, rfl⟩, rfl⟩, -⟩ := h3
  refine ⟨d5, i4, ?_, ?_, ?_, ?_, ?_⟩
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
    split at hb6
    · rename_i hc
      exact Or.inl ⟨hc.trans hi143, hb6⟩
    · rename_i hc
      exact Or.inr ⟨fun e => hc (e.trans hi143.symm), hb6⟩
  · exact (keeps_of hwas3 hb8).1.trans ((keeps_of hwas2 hb5).1.trans (keeps_of hwas hb1).1)
  · exact (keeps_of hwas3 hb8).2.trans ((keeps_of hwas2 hb5).2.trans (keeps_of hwas hb1).2)
  · intro h0 h909
    dsimp only at hb4 ht3 ht1
    have v1 : t1.val = c.core.d.timing.h.val + 1 := by
      have := ceres_core.mode3.i32_add_val ht1
      simpa using this
    have e1 := ticked_eq hb (by omega) (by omega)
    rw [e1] at hb4
    have e2 := ticked_eq hb4 (by omega) (by omega)
    rw [e2] at ht3
    have v3 : t3.val = t1.val + 1 := by
      have := ceres_core.mode3.i32_add_val ht3
      simpa using this
    rw [ticked_eq hb7 (by omega) (by omega)]
    omega

/-- The PPU's dot once the loop has drawn the line (`drawn_dot_at`), the line
drawn and OAM as they were. -/
-- @assumes glue-memories-through-hooks
theorem drawn_dot (kD : KaniDrawn) {c : ppu.Ppu} (h : drawn_from c = ok true) (ints) :
    ∃ c' ints', ppuDot c ints = ok (c', ints') ∧
      ((c'.core.d.current_line = 143#u8 ∧ vblank.vblank_at c' = ok true) ∨
        (c'.core.d.current_line ≠ 143#u8 ∧ hblank.hblank_at c' = ok true)) ∧
      scan.line_of c' = scan.line_of c ∧ OamKept c c' ∧
      (0 ≤ c.core.d.timing.h.val → c.core.d.timing.h.val ≤ 909 →
        c'.core.d.timing.h.val = c.core.d.timing.h.val + 2) := by
  obtain ⟨c', ints', hd, hn, hl, -, ht⟩ := drawn_dot_at kD h ints 0#u8
  refine ⟨c', ints', hd, hn, hl, oam_kept_each Prod.fst hd fun k => ?_, ht⟩
  obtain ⟨c'', ints'', hd', -, -, hk, -⟩ := drawn_dot_at kD h ints k
  exact ⟨(c'', ints''), hd', hk⟩

/-- The drawn line's dot's start, from what a dot left, the PPU in
`HBlankStart` between two dots, the line short of mode 3's longest, no
blank pixel inserted and the window's tile not being fetched (which mode 3's
relation holds of a drawn line). -/
theorem drawn_from_of {c : ppu.Ppu} (hd : dot_done c = ok true)
    (hs : c.pace.state = .HBlankStart) (hw : c.pace.wait = 1#i32) (hcut : c.pace.cfl ≤ 443#i32)
    (hib : c.pace.bg.insert_blank = false) (hbf : c.pace.window.being_fetched = false) :
    drawn_from c = ok true := by
  obtain ⟨hf, -, hh, hck, her⟩ := dot_done_parts hd
  have her := her hs
  have hl : in_line c 443#i32 = ok true := by
    unfold in_line
    simp [hf]
    exact hcut
  have hlr : ppu.display.glue.scan.line_ready c = ok true := by
    unfold ppu.display.glue.scan.line_ready
    simp [her, hib, hbf]
  obtain ⟨⟨st, wait, cfl, bg, objs, fo, fa, w⟩, core⟩ := c
  simp only at hs hw hh
  subst hs hw
  unfold drawn_from
  rw [ceres_core.mode3.longest_line, bind_ok, hl, bind_ok]
  simp [hck, hlr, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]
  exact hh

end ceres_core.glue
