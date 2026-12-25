import Ceres.Bisim.Glue
import Ceres.Bisim.GlueEq
import Ceres.Bisim.DmaSeen
open Aeneas Aeneas.Std Result

/-!
# The PPU's dot in mode 3 is the loop's

`KaniGlue`'s three parts, each from what the one before leaves (each
part's `_agrees` holds only where it leaves the next part's `_from`), put
together into the PPU's dot as ceres runs it: `run_display` twice, a unit
each (`ppuDot`). From a dot's start (`unit_start_from`), the PPU's dot
leaves the loop it holds (`loop_of`) as the loop's dot (`loop_dot`) leaves
it, on the reads the PPU made, with the registers the loop reads as they
were; or WY matched in the dot (`WyMatched`), the window armed in mode 3,
which the mode 3 proofs leave out (`window-armed-in-mode3`). `GlueEq`
turns the glue's comparisons into equality.
-/

namespace ceres_core.glue

open ceres_core.ppu.display.glue
open ceres_core.bisim (bind_eq_ok)
open ceres_core.ppu.display.glue.dma (DmaSeen)

variable {vram : ppu.vram.Vram}

/-- The PPU's dot: two units of the display, as `tick_t_cycle` runs them. -/
def ppuDot (vram : ppu.vram.Vram) (p : ppu.Ppu) (ints : interrupts.Interrupts) :
    Result (ppu.Ppu × interrupts.Interrupts) := do
  let (p1, i1) ← ppu.display.Ppu.run_display p vram ints
  ppu.display.Ppu.run_display p1 vram i1

/-- Where `on_line` holds, the PPU draws that line. -/
theorem on_line_eq {c : ppu.Ppu} {L : ppu.display.objects.relation.Line}
    (h : on_line c L = ok true) : scan.line_of c = ok L := by
  unfold on_line at h
  obtain ⟨now, hn, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  rw [hn]
  obtain ⟨n1, n2⟩ := now
  obtain ⟨l1, l2⟩ := L
  simp only at h
  rw [h.1, h.2]

/-- What a part keeps for any `k` (`Any`), `k'` where the part ends: WY's match
in the frame at `p'` as the M-cycle has it (`wy_follows`), if it was at `p`, and
the mixer's SCX, which the CPU's bus alone writes. -/
def WyKept (p p' : ppu.Ppu) (k k' : Any) : Prop :=
  (k.began.run.val < 8 → wy.wy_follows p k.began = ok true →
    wy.wy_follows p' k'.began = ok true) ∧ p'.core.mixer_scx = p.core.mixer_scx

/-- OAM's byte at `p'` as at `p`, the CPU's registers, WY's match following the
M-cycle, and the mixer's SCX. A part within the dot ends at its own `k`. -/
def ByteKept (p p' : ppu.Ppu) (k : Any) (k' : Any := k) : Prop :=
  oam_byte p' k.byte = oam_byte p k.byte ∧ cpu_registers_of p' = cpu_registers_of p ∧
    WyKept p p' k k'

/-- And of a dot: the M-cycle is two half dots on (`after_dot`). -/
def DotKept (p p' : ppu.Ppu) (k : Any) : Prop :=
  ∃ k', after_dot k = ok k' ∧ ByteKept p p' k k'

theorem ByteKept.trans {p p1 p2 : ppu.Ppu} {k k' : Any} (h1 : ByteKept p p1 k)
    (h2 : ByteKept p1 p2 k k') : ByteKept p p2 k k' :=
  ⟨h2.1.trans h1.1, h2.2.1.trans h1.2.1, fun hr hw => h2.2.2.1 hr (h1.2.2.1 hr hw),
    h2.2.2.2.trans h1.2.2.2⟩

theorem ByteKept.dot {p p1 p2 : ppu.Ppu} {k : Any} (h1 : ByteKept p p1 k)
    (h2 : DotKept p1 p2 k) : DotKept p p2 k :=
  let ⟨k', hk, h⟩ := h2
  ⟨k', hk, h1.trans h⟩

/-- A dot on, the byte is the same. -/
theorem after_dot_byte {k k' : Any} (h : after_dot k = ok k') : k'.byte = k.byte := by
  unfold after_dot at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  exact (Result.ok_injective h) ▸ rfl

/-- And the M-cycle two half dots on (`dot_on`). -/
theorem after_dot_began {k k' : Any} (h : after_dot k = ok k') :
    wy.dot_on k.began = ok k'.began := by
  unfold after_dot at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  rw [hb]
  exact congrArg ok ((Result.ok_injective h) ▸ rfl)

theorem same_cpu_registers_eq {a b : CpuRegisters} (h : same_cpu_registers a b = ok true) : a = b := by
  unfold same_cpu_registers at h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩, h7⟩, h8⟩ := h
  cases a
  cases b
  simp_all

/-- Where `keeps` holds, the PPU draws `K`'s line and holds `K`'s byte as
OAM's byte `k`, its WY match following the line if `K`'s did. -/
theorem keeps_eq {c : ppu.Ppu} {K : Kept} {k : Any} (h : keeps c K k = ok true) :
    scan.line_of c = ok K.line ∧ oam_byte c k.byte = ok K.byte ∧
      cpu_registers_of c = ok K.registers ∧
        (K.wy = true → wy.wy_follows c k.began = ok true) := by
  unfold keeps at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨i, hi, h⟩ := bind_eq_ok h
  obtain ⟨r, hr, h⟩ := bind_eq_ok h
  obtain ⟨b1, hb1, h⟩ := bind_eq_ok h
  obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨⟨rfl, rfl⟩, rfl⟩, hw⟩, -⟩ := h
  exact ⟨on_line_eq hb, hi, same_cpu_registers_eq hb1 ▸ hr,
    fun hk => by rw [hb2]; simpa [hk] using hw⟩

/-- What `kept_of` takes of the PPU: the line it draws, OAM's byte `k`, the
CPU's registers, whether WY's match follows the line. -/
theorem kept_of_eq {c : ppu.Ppu} {k : Any} {K : Kept} (h : kept_of c k = ok K) :
    scan.line_of c = ok K.line ∧ oam_byte c k.byte = ok K.byte ∧
      cpu_registers_of c = ok K.registers ∧
        (k.began.run.val < 8 → wy.wy_follows c k.began = ok true → K.wy = true) := by
  unfold kept_of at h
  obtain ⟨l, hl, h⟩ := bind_eq_ok h
  obtain ⟨i, hi, h⟩ := bind_eq_ok h
  obtain ⟨r, hr, h⟩ := bind_eq_ok h
  obtain ⟨w, hw, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  refine ⟨hl, hi, hr, fun h8 hf => ?_⟩
  obtain rfl := Result.ok_injective (hw.symm.trans hf)
  simpa using h8

/-- And the mixer's SCX. -/
theorem kept_of_mixer {c : ppu.Ppu} {k : Any} {K : Kept} (h : kept_of c k = ok K) :
    K.mixer_scx = c.core.mixer_scx := by
  unfold kept_of at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨m, hm, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  exact (Result.ok_injective hm).symm

/-- Where `keeps` holds, the mixer's SCX is `K`'s. -/
theorem keeps_mixer {c : ppu.Ppu} {k : Any} {K : Kept} (h : keeps c K k = ok true) :
    c.core.mixer_scx = K.mixer_scx := by
  unfold keeps at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨m, hm, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  exact (Result.ok_injective hm).trans h.2

/-- The byte a dot keeps, from the `Kept` it starts with and leaves. -/
theorem byteKept_of {p q : ppu.Ppu} {k k' : Any} {K K' : Kept} (hk : after_dot k = ok k')
    (h : kept_of p k = ok K) (h' : keeps q K' k' = ok true) (e : K'.byte = K.byte := by rfl) :
    oam_byte q k.byte = oam_byte p k.byte := by
  have h2 := (keeps_eq h').2.1
  rw [after_dot_byte hk, e] at h2
  exact h2.trans (kept_of_eq h).2.1.symm

/-- What `keeps` holds of the WY match and the mixer from what `kept_of` took, the line the
same or the next one (`K'`). -/
theorem wyKept_of {c c' : ppu.Ppu} {k k' : Any} {K K' : Kept} (h0 : kept_of c k = ok K)
    (h1 : keeps c' K' k' = ok true) (hw : K'.wy = K.wy := by rfl)
    (hm : K'.mixer_scx = K.mixer_scx := by rfl) : WyKept c c' k k' :=
  ⟨fun h8 h => (keeps_eq h1).2.2.2 (hw.trans ((kept_of_eq h0).2.2.2 h8 h)),
    (keeps_mixer h1).trans (hm.trans (kept_of_mixer h0))⟩

/-- A part's end that keeps what `kept_of` took at its start: the line
drawn as it was, OAM's byte `k`, and the CPU's registers. -/
-- @assumes mapping-render-registers
theorem keeps_of {c c' : ppu.Ppu} {k : Any} {K : Kept} (h0 : kept_of c k = ok K)
    (h1 : keeps c' K k = ok true) :
    scan.line_of c' = scan.line_of c ∧ ByteKept c c' k := by
  obtain ⟨l0, b0, r0, -⟩ := kept_of_eq h0
  obtain ⟨l1, b1, r1, -⟩ := keeps_eq h1
  exact ⟨l1.trans l0.symm, b1.trans b0.symm, r1.trans r0.symm, wyKept_of h0 h1⟩

/-- And a dot's end, or its last part's (`after_dot`). -/
theorem keeps_dot {c c' : ppu.Ppu} {k k' : Any} {K : Kept} (h0 : kept_of c k = ok K)
    (hk : after_dot k = ok k') (h1 : keeps c' K k' = ok true) :
    scan.line_of c' = scan.line_of c ∧ DotKept c c' k := by
  obtain ⟨l0, b0, r0, -⟩ := kept_of_eq h0
  obtain ⟨l1, b1, r1, -⟩ := keeps_eq h1
  rw [after_dot_byte hk] at b1
  exact ⟨l1.trans l0.symm, k', hk, b1.trans b0.symm, r1.trans r0.symm, wyKept_of h0 h1⟩

/-- What a dot keeps of OAM, every byte, the CPU's registers, WY's match
following the M-cycle however it began, and the mixer's SCX. -/
def OamKept (p p' : ppu.Ppu) : Prop := ∀ k, DotKept p p' k

/-- A run keeps OAM and the registers where, whichever byte, the run (the
same, whichever byte) keeps that byte: the claims keep OAM's byte `k`, any
`k`. -/
theorem oam_kept_each {α} {r : Result α} {a : α} (f : α → ppu.Ppu) (hr : r = ok a)
    {p : ppu.Ppu} (h : ∀ k, ∃ a', r = ok a' ∧ DotKept p (f a') k) :
    OamKept p (f a) := by
  intro k
  obtain ⟨a', hr', he⟩ := h k
  rw [hr] at hr'
  obtain rfl := Result.ok_injective hr'
  exact he

/-- A DMA put aside or back changes no register. -/
theorem registers_of_putDma (p : ppu.Ppu) (d : DmaSeen) :
    cpu_registers_of (putDma p d) = cpu_registers_of p := by
  simp only [cpu_registers_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-- The line's clock reads the timing, and whether it is valid. -/
theorem line_clock_congr {p q : ppu.Ppu}
    (h1 : q.core.d.line_clock_valid = p.core.d.line_clock_valid)
    (h2 : q.core.d.timing = p.core.d.timing) : line_clock q = line_clock p := by
  simp only [line_clock, clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, h1, h2]

/-- What of WY's match reads neither LCDC, WY nor the check to come. -/
theorem wy_parts_congr {p q : ppu.Ppu} (h1 : q.pace = p.pace)
    (h2 : q.core.d.current_line = p.core.d.current_line)
    (h3 : q.core.d.line_clock_valid = p.core.d.line_clock_valid)
    (h4 : q.core.d.timing = p.core.d.timing) (h5 : q.core.d.half_dot = p.core.d.half_dot)
    (h6 : q.core.d.wy_match.phase = p.core.d.wy_match.phase)
    (h7 : q.core.d.ly_for_comparison = p.core.d.ly_for_comparison) :
    (∀ r, wy.on_grid q r = wy.on_grid p r) ∧
      (∀ b, wy.vblank_follows q b = wy.vblank_follows p b) ∧ wy.counted q = wy.counted p := by
  have hl := line_clock_congr h3 h4
  simp only [wy.on_grid, wy.vblank_follows, wy.counted, hl, h1, h2, h5, h6, h7, implies_true,
    and_self]

/-- WY's match reads the PPU's pace, its line and clock, LCDC, WY and the match. -/
theorem wy_follows_congr {p q : ppu.Ppu} (h1 : q.pace = p.pace)
    (h2 : q.core.d.current_line = p.core.d.current_line)
    (h3 : q.core.d.line_clock_valid = p.core.d.line_clock_valid)
    (h4 : q.core.d.timing = p.core.d.timing) (h5 : q.core.d.half_dot = p.core.d.half_dot)
    (h6 : q.core.d.wy_match = p.core.d.wy_match)
    (h7 : q.core.d.ly_for_comparison = p.core.d.ly_for_comparison)
    (h8 : q.core.lcdc = p.core.lcdc) (h9 : q.core.wy = p.core.wy) (b : wy.Began) :
    wy.wy_follows q b = wy.wy_follows p b := by
  have hl := line_clock_congr h3 h4
  simp only [wy.wy_follows, wy.on_grid, wy.vblank_follows, wy.frame_starts, wy.counted, wy.compares,
    wy.checked, wy.hits, hl, h1, h2, h4, h5, h6, h7, h8, h9]

/-- A DMA put aside or back is none of WY's match. -/
theorem wy_follows_putDma (p : ppu.Ppu) (d : DmaSeen) (b : wy.Began) :
    wy.wy_follows (putDma p d) b = wy.wy_follows p b :=
  wy_follows_congr (p := p) (q := putDma p d) rfl rfl rfl rfl rfl rfl rfl rfl rfl b

/-- The same but for the mixer's SCX, which mode 3's dots take as an input. -/
def OamHeld (p p' : ppu.Ppu) : Prop := ∀ k, ∃ k', after_dot k = ok k' ∧
  oam_byte p' k.byte = oam_byte p k.byte ∧ cpu_registers_of p' = cpu_registers_of p ∧
    (k.began.run.val < 8 → wy.wy_follows p k.began = ok true →
      wy.wy_follows p' k'.began = ok true)

theorem OamKept.held {p p' : ppu.Ppu} (h : OamKept p p') : OamHeld p p' :=
  fun k => let ⟨k', hk, h⟩ := h k
  ⟨k', hk, h.1, h.2.1, h.2.2.1⟩

/-- And of a part within a dot, the M-cycle where it was. -/
def OamPart (p p' : ppu.Ppu) : Prop := ∀ k : Any,
  oam_byte p' k.byte = oam_byte p k.byte ∧ cpu_registers_of p' = cpu_registers_of p ∧
    (k.began.run.val < 8 → wy.wy_follows p k.began = ok true →
      wy.wy_follows p' k.began = ok true)

theorem ByteKept.part {p p' : ppu.Ppu} {k : Any} (h : ByteKept p p' k) :
    oam_byte p' k.byte = oam_byte p k.byte ∧ cpu_registers_of p' = cpu_registers_of p ∧
      (k.began.run.val < 8 → wy.wy_follows p k.began = ok true →
        wy.wy_follows p' k.began = ok true) :=
  ⟨h.1, h.2.1, h.2.2.1⟩

theorem OamPart.trans {p p1 p2 : ppu.Ppu} (h1 : OamPart p p1) (h2 : OamPart p1 p2) :
    OamPart p p2 :=
  fun k => ⟨(h2 k).1.trans (h1 k).1, (h2 k).2.1.trans (h1 k).2.1,
    fun h8 h => (h2 k).2.2 h8 ((h1 k).2.2 h8 h)⟩

theorem OamPart.dot {p p1 p2 : ppu.Ppu} (h1 : OamPart p p1) (h2 : OamHeld p1 p2) :
    OamHeld p p2 :=
  fun k => let ⟨k', hk, h⟩ := h2 k
  ⟨k', hk, h.1.trans (h1 k).1, h.2.1.trans (h1 k).2.1,
    fun h8 hw => h.2.2 h8 ((h1 k).2.2 h8 hw)⟩

/-- Any byte, the M-cycle at its start: what the facts no M-cycle is in take. -/
def anyOf (n : U8) : Any := { byte := n, began := { matched := false, run := 0#u8 } }

/-- OAM, every byte, and the CPU's registers the same: what the line's copy
of them reads. -/
def OamSame (p p' : ppu.Ppu) : Prop :=
  (∀ n, oam_byte p' n = oam_byte p n) ∧ cpu_registers_of p' = cpu_registers_of p

theorem OamHeld.same {p p' : ppu.Ppu} (h : OamHeld p p') : OamSame p p' :=
  ⟨fun n => let ⟨_, _, h, _⟩ := h (anyOf n); h, let ⟨_, _, _, h, _⟩ := h (anyOf 0#u8); h⟩

theorem OamPart.same {p p' : ppu.Ppu} (h : OamPart p p') : OamSame p p' :=
  ⟨fun n => (h (anyOf n)).1, (h (anyOf 0#u8)).2.1⟩

theorem OamKept.same {p p' : ppu.Ppu} (h : OamKept p p') : OamSame p p' := h.held.same

theorem dot_on_eq {b : wy.Began} {r : U8} (h : r.val = b.run.val + 2) :
    wy.dot_on b = ok { matched := b.matched, run := r } := by
  unfold wy.dot_on
  have : core.num.U8.wrapping_add b.run 2#u8 = r := by
    refine UScalar.eq_of_val_eq ?_
    rw [core.num.U8.wrapping_add_val_eq, h]
    exact Nat.mod_eq_of_lt (by have := r.hBounds; scalar_tac)
  simp [lift, this]

/-- WY's match a dot on, from how the M-cycle began. -/
theorem OamHeld.follows {p p' : ppu.Ppu} (h : OamHeld p p') {b b' : wy.Began} (h8 : b.run.val < 8)
    (hb : wy.dot_on b = ok b') (hw : wy.wy_follows p b = ok true) :
    wy.wy_follows p' b' = ok true := by
  obtain ⟨k', hk, -, -, h⟩ := h { byte := 0#u8, began := b }
  obtain rfl := Result.ok_injective ((after_dot_began hk).symm.trans hb)
  exact h h8 hw

/-- What a run keeps, the mixer's SCX among it. -/
theorem OamKept.mixer {p p' : ppu.Ppu} (h : OamKept p p') :
    p'.core.mixer_scx = p.core.mixer_scx := let ⟨_, _, h⟩ := h (anyOf 0#u8); h.2.2.2

/-- What the PPU sees of the DMA is no part of the loop it holds. -/
theorem loop_of_putDma (p : ppu.Ppu) (d : DmaSeen) : loop_of (putDma p d) = loop_of p := by
  simp only [loop_of, mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-- What the PPU sees of the DMA is no part of the bytes a run keeps. -/
theorem byteKept_putDma {c p : ppu.Ppu} {d : DmaSeen} {k k'}
    (h : ByteKept c (putDma p d) k k') : ByteKept c p k k' := by
  have e : oam_byte (putDma p d) k.byte = oam_byte p k.byte := by
    simp [oam_byte, putDma, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, ppu.oam.PpuCore.oam]
  exact ⟨e.symm.trans h.1, (registers_of_putDma _ _).symm.trans h.2.1,
    fun h8 hw => (wy_follows_putDma p d _).symm.trans (h.2.2.1 h8 hw), h.2.2.2⟩

theorem dotKept_putDma {c p : ppu.Ppu} {d : DmaSeen} {k} (h : DotKept c (putDma p d) k) :
    DotKept c p k :=
  let ⟨k', hk, h⟩ := h
  ⟨k', hk, byteKept_putDma h⟩

/-- A DMA put aside or back moves no latch. -/
theorem latches_of_putDma (p : ppu.Ppu) (d : DmaSeen) :
    ppu.display.glue.latches_of (putDma p d) = ppu.display.glue.latches_of p := by
  simp only [ppu.display.glue.latches_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
  rfl

/-- A part that keeps OAM's latches (`latches_are`) leaves `latches_of` as
it was. -/
theorem latches_kept {c c' : ppu.Ppu} {lt} (h0 : ppu.display.glue.latches_of c = ok lt)
    (h1 : ppu.display.glue.latches_are c' lt = ok true) :
    ppu.display.glue.latches_of c' = ppu.display.glue.latches_of c := by
  obtain ⟨y, x⟩ := lt
  rw [h0]
  simp [ppu.display.glue.latches_are, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref] at h1
  simp [ppu.display.glue.latches_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, h1.1, h1.2]

/-- What the first unit gives where it holds, the PPU seeing the DMA `d`:
the state machine runs, and, what the PPU saw before put back, unless WY
matched, the loop and the registers are as they were and the state
machine's step can start; the line drawn as it was. -/
theorem unit_start_parts {c c1 : ppu.Ppu} {ints k d}
    (h : unit_start_agrees c ints k d = ok (true, c1)) :
    ∃ q1 i1, ppu.display.Ppu.unit_start (putDma c d) ints = ok (true, q1, i1) ∧
      seenDma q1 = d ∧ c1 = putDma q1 (seenDma c) ∧
      ((∃ l, loop_of c = ok l ∧ c1.core.d.wy_match.triggered ≠ l.wy_triggered) ∨
        loop_of c1 = loop_of c ∧ registers c1 = registers c ∧ machine_from c1 = ok true) ∧
      scan.line_of c1 = scan.line_of c ∧ ByteKept c c1 k ∧
      ppu.display.glue.latches_of c1 = ppu.display.glue.latches_of c := by
  unfold unit_start_agrees at h
  obtain ⟨was, hwas, h⟩ := bind_eq_ok h
  obtain ⟨lt, hlt, h⟩ := bind_eq_ok h
  obtain ⟨before, hb, h⟩ := bind_eq_ok h
  obtain ⟨regs, hr, h⟩ := bind_eq_ok h
  obtain ⟨held, hheld, h⟩ := bind_eq_ok h
  rw [seen_dma_eq] at hheld
  obtain rfl := Result.ok_injective hheld
  obtain ⟨d1, hd1, h⟩ := bind_eq_ok h
  rw [put_dma_eq] at hd1
  obtain rfl := Result.ok_injective hd1
  obtain ⟨⟨runs, q1, i1⟩, hu, h⟩ := bind_eq_ok h
  obtain ⟨ds, hds, h⟩ := bind_eq_ok h
  rw [seen_dma_eq] at hds
  obtain rfl := Result.ok_injective hds
  obtain ⟨left, hleft, h⟩ := bind_eq_ok h
  obtain ⟨d3, hd3, h⟩ := bind_eq_ok h
  rw [put_dma_eq] at hd3
  obtain rfl := Result.ok_injective hd3
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨ml, hml, h⟩ := bind_eq_ok h
  obtain ⟨b, hs, h⟩ := bind_eq_ok h
  obtain ⟨r, hr1, h⟩ := bind_eq_ok h
  obtain ⟨b1, hsr, h⟩ := bind_eq_ok h
  obtain ⟨mf, hmf, h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  obtain ⟨b4, hb4, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, Bool.or_eq_true, bne_iff_ne,
    ne_eq] at h
  obtain ⟨⟨⟨⟨⟨⟨rfl, -⟩, hk⟩, rfl⟩, rfl⟩, rfl⟩, rfl⟩ := h
  refine ⟨q1, i1, hu, same_dma_eq hleft, rfl, ?_, (keeps_of hwas hb3).1, (keeps_of hwas hb3).2,
    latches_kept hlt hb4⟩
  rcases hk with hw | ⟨⟨rfl, rfl⟩, rfl⟩
  · exact Or.inl ⟨before, hb, hw⟩
  · right
    rw [same_eq hs] at hb
    rw [same_registers_eq hsr] at hr1
    exact ⟨hml.trans hb.symm, hr1.trans hr.symm, hmf⟩

/-- The reads the state machine's step made, from `c1` to `c2`: the
fetcher before, and after (`reads_of`). -/
def MachineReads (c1 c2 : ppu.Ppu) (reads : ppu.display.background.relation.Reads) : Prop :=
  ∃ m, mode3_of c1 = ok m ∧ reads_of m.fetcher c2.mode3.fetcher = ok reads

/-- What the PPU sees of the DMA is no part of the reads. -/
theorem machineReads_putDma {c1 c2 : ppu.Ppu} {d e : DmaSeen} {reads}
    (h : MachineReads (putDma c1 d) (putDma c2 e) reads) : MachineReads c1 c2 reads := by
  obtain ⟨m, hm, hr⟩ := h
  have e : mode3_of (putDma c1 d) = mode3_of c1 := by
    simp only [mode3_of, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
    rfl
  exact ⟨m, e ▸ hm, hr⟩

/-- What the state machine's step gives where it holds, the PPU seeing the
DMA `d`, not one from VRAM: what the PPU saw before put back, the PPU's step
leaves the loop the loop's dot leaves, the registers as they were, and what
the dot's rest takes, the line drawn as it was. -/
theorem machine_parts {c1 c2 : ppu.Ppu} {ints k d}
    (h : machine_agrees c1 vram ints k d = ok (true, c2)) (hv : dma.from_vram d = ok false) :
    ∃ q2 i2 l regs first reads l',
      ppu.display.state.Ppu.step_state_machine (putDma c1 d) vram ints = ok (q2, i2) ∧
      seenDma q2 = d ∧ c2 = putDma q2 (seenDma c1) ∧
      loop_of c1 = ok l ∧ registers c1 = ok regs ∧ MachineReads c1 c2 reads ∧
      (first = true ↔ (c1.pace.state = .Mode3Start ∨ c1.pace.state = .FirstLineVramLock)) ∧
      loop_dot l first reads regs.line = ok l' ∧
      loop_of c2 = ok l' ∧ registers c2 = ok regs ∧ unit_rest_from c2 = ok true ∧
      scan.line_of c2 = scan.line_of c1 ∧ ByteKept c1 c2 k ∧
      ∃ lt, ppu.display.glue.latches_before_step (putDma c1 d) = ok lt ∧
        ppu.display.glue.latches_follow q2 lt = ok true ∧
        ppu.display.glue.latches_of c2 = ppu.display.glue.latches_of q2 := by
  unfold machine_agrees at h
  rw [hv, bind_ok] at h
  simp only [Bool.false_eq_true, ↓reduceIte] at h
  obtain ⟨was, hwas, h⟩ := bind_eq_ok h
  obtain ⟨l, hl, h⟩ := bind_eq_ok h
  obtain ⟨before, hbf, h⟩ := bind_eq_ok h
  obtain ⟨regs, hr, h⟩ := bind_eq_ok h
  obtain ⟨first, hm, h⟩ := bind_eq_ok h
  obtain ⟨held, hheld, h⟩ := bind_eq_ok h
  rw [seen_dma_eq] at hheld
  obtain rfl := Result.ok_injective hheld
  obtain ⟨d1, hd1, h⟩ := bind_eq_ok h
  rw [put_dma_eq] at hd1
  obtain rfl := Result.ok_injective hd1
  obtain ⟨lt, hlt, h⟩ := bind_eq_ok h
  obtain ⟨⟨q2, i2⟩, hst, h⟩ := bind_eq_ok h
  obtain ⟨ds, hds, h⟩ := bind_eq_ok h
  rw [seen_dma_eq] at hds
  obtain rfl := Result.ok_injective hds
  obtain ⟨left, hleft, h⟩ := bind_eq_ok h
  obtain ⟨follow, hfo, h⟩ := bind_eq_ok h
  obtain ⟨d3, hd3, h⟩ := bind_eq_ok h
  rw [put_dma_eq] at hd3
  obtain rfl := Result.ok_injective hd3
  obtain ⟨reads, hrd, h⟩ := bind_eq_ok h
  obtain ⟨l1, hld, h⟩ := bind_eq_ok h
  obtain ⟨ml, hml, h⟩ := bind_eq_ok h
  obtain ⟨b, hs, h⟩ := bind_eq_ok h
  obtain ⟨r, hr1, h⟩ := bind_eq_ok h
  obtain ⟨b1, hsr, h⟩ := bind_eq_ok h
  obtain ⟨b2, hrf, h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  split at h
  · rename_i hb
    obtain ⟨i, -, h⟩ := bind_eq_ok h
    simp only [Result.ok.injEq, Prod.mk.injEq] at h
    obtain ⟨-, hc2⟩ := h
    rw [← hc2]
    simp only [Bool.and_eq_true] at hb
    obtain ⟨⟨⟨⟨⟨hb0, hb1'⟩, hb2'⟩, hb3'⟩, hfo'⟩, hl'⟩ := hb
    rw [hfo'] at hfo
    rw [hb0] at hs; rw [hb1'] at hsr; rw [hb2'] at hrf; rw [hb3'] at hb3; rw [hl'] at hleft
    have hf : first = true ↔ (c1.pace.state = .Mode3Start ∨ c1.pace.state = .FirstLineVramLock) := by
      clear * - hm
      revert hm
      unfold starts_loop
      generalize c1.pace.state = st
      cases st <;> simp [Result.ok.injEq]
    refine ⟨q2, i2, l, regs, first, reads, l1, by simpa using hst, same_dma_eq hleft, rfl, hl, hr,
      ⟨before, hbf, hrd⟩, hf, hld, ?_, ?_, hrf, (keeps_of hwas hb3).1,
      (keeps_of hwas hb3).2, lt, hlt, hfo, latches_of_putDma _ _⟩
    · rw [same_eq hs]; exact hml
    · rw [← same_registers_eq hsr]; exact hr1
  · simp [Result.ok.injEq] at h

/-- What the dot's rest gives where it holds, the PPU seeing the DMA `d`:
the second unit runs no state machine, and, what the PPU saw before put
back, unless WY matched, the loop and the registers are as they were, and
the PPU as the next dot takes it but for the loop's place in the line
(`dot_done`); the line drawn as it was. -/
theorem unit_rest_parts {c2 c3 : ppu.Ppu} {ints k d}
    (h : unit_rest_agrees c2 ints k d = ok (true, c3)) :
    ∃ q2a q2b i3 q3, ppu.display.Ppu.unit_end (putDma c2 d) = ok q2a ∧
      ppu.display.Ppu.unit_start q2a ints = ok (false, q2b, i3) ∧
      ppu.display.Ppu.unit_end q2b = ok q3 ∧ seenDma q3 = d ∧ c3 = putDma q3 (seenDma c2) ∧
      ((∃ l, loop_of c2 = ok l ∧ c3.core.d.wy_match.triggered ≠ l.wy_triggered) ∨
        loop_of c3 = loop_of c2 ∧ registers c3 = registers c2 ∧ dot_done c3 = ok true) ∧
      scan.line_of c3 = scan.line_of c2 ∧ DotKept c2 c3 k ∧
      ppu.display.glue.latches_of c3 = ppu.display.glue.latches_of c2 := by
  unfold unit_rest_agrees at h
  obtain ⟨was, hwas, h⟩ := bind_eq_ok h
  obtain ⟨lt, hlt, h⟩ := bind_eq_ok h
  obtain ⟨before, hb, h⟩ := bind_eq_ok h
  obtain ⟨regs, hr, h⟩ := bind_eq_ok h
  obtain ⟨held, hheld, h⟩ := bind_eq_ok h
  rw [seen_dma_eq] at hheld
  obtain rfl := Result.ok_injective hheld
  obtain ⟨d1, hd1, h⟩ := bind_eq_ok h
  rw [put_dma_eq] at hd1
  obtain rfl := Result.ok_injective hd1
  obtain ⟨q2a, he1, h⟩ := bind_eq_ok h
  obtain ⟨⟨runs, q2b, i3⟩, hu, h⟩ := bind_eq_ok h
  obtain ⟨q3, he2, h⟩ := bind_eq_ok h
  obtain ⟨ds, hds, h⟩ := bind_eq_ok h
  rw [seen_dma_eq] at hds
  obtain rfl := Result.ok_injective hds
  obtain ⟨left, hleft, h⟩ := bind_eq_ok h
  obtain ⟨d5, hd5, h⟩ := bind_eq_ok h
  rw [put_dma_eq] at hd5
  obtain rfl := Result.ok_injective hd5
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨ml, hml, h⟩ := bind_eq_ok h
  obtain ⟨b, hs, h⟩ := bind_eq_ok h
  obtain ⟨r, hr1, h⟩ := bind_eq_ok h
  obtain ⟨b1, hsr, h⟩ := bind_eq_ok h
  obtain ⟨b2, hdd, h⟩ := bind_eq_ok h
  obtain ⟨k', hk', h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  obtain ⟨b4, hb4, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, Bool.or_eq_true, bne_iff_ne,
    ne_eq, decide_eq_true_eq, Bool.not_eq_true] at h
  obtain ⟨⟨⟨⟨⟨⟨rfl, -⟩, hk⟩, rfl⟩, rfl⟩, rfl⟩, rfl⟩ := h
  refine ⟨q2a, q2b, i3, q3, he1, hu, he2, same_dma_eq hleft, rfl, ?_, (keeps_dot hwas hk' hb3).1,
    (keeps_dot hwas hk' hb3).2, latches_kept hlt hb4⟩
  rcases hk with hw | ⟨⟨rfl, rfl⟩, rfl⟩
  · exact Or.inl ⟨before, hb, hw⟩
  · right
    rw [same_eq hs] at hb
    rw [same_registers_eq hsr] at hr1
    exact ⟨hml.trans hb.symm, hr1.trans hr.symm, hdd⟩

/-- What `loop_of` copies of the PPU: its pace whole, mode 3's state
with the pending writes taken (`mode3_of`), and WY's match. -/
theorem loop_of_parts {c : ppu.Ppu} {l} (h : loop_of c = ok l) :
    l.pace = c.pace ∧ mode3_of c = ok l.mode3 ∧
      l.wy_triggered = c.core.d.wy_match.triggered := by
  unfold loop_of at h
  obtain ⟨pace, hp, h⟩ := bind_eq_ok h
  obtain ⟨m3, hm, h⟩ := bind_eq_ok h
  iterate 4 obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  subst h
  simp only [ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wy_triggered,
    Result.ok.injEq] at hb2
  simp only [copy_pace, Result.ok.injEq] at hp
  subst hp hb2
  exact ⟨rfl, hm, rfl⟩

/-- What `copy_mode3` keeps: the line's objects and the window's fetch as
they are, and the pipeline a clone. -/
theorem copy_mode3_parts {m m' : ppu.display.Mode3} (h : copy_mode3 m = ok m') :
    m'.run.objs = m.run.objs ∧ m'.run.window.being_fetched = m.run.window.being_fetched ∧
      ∃ bg, ppu.display.background.Background.Insts.CoreCloneClone.clone m.run.bg = ok bg ∧
        m'.run.bg = bg := by
  unfold copy_mode3 at h
  obtain ⟨saved, -, h⟩ := bind_eq_ok h
  obtain ⟨bg, hbg, h⟩ := bind_eq_ok h
  obtain ⟨f, -, h⟩ := bind_eq_ok h
  cases Result.ok_injective h
  exact ⟨rfl, rfl, bg, hbg, rfl⟩

theorem cancel_keeps {m m' : ppu.display.Mode3}
    (h : ppu.display.window.Mode3.cancel_window_start m = ok m') :
    m'.run.objs = m.run.objs ∧ m'.run.window.being_fetched = m.run.window.being_fetched ∧
      m'.run.bg.insert_blank = m.run.bg.insert_blank ∧
        m'.run.fetching_object = m.run.fetching_object := by
  unfold ppu.display.window.Mode3.cancel_window_start at h
  split at h
  · split at h
    · obtain ⟨b, -, h⟩ := bind_eq_ok h
      split at h
      · cases hs : m.run.window.saved with
        | none =>
          simp [hs, core.option.Option.take] at h
          subst h; exact ⟨rfl, rfl, rfl, rfl⟩
        | some t =>
          obtain ⟨f, s, x⟩ := t
          simp [hs, core.option.Option.take] at h
          subst h; exact ⟨rfl, rfl, rfl, rfl⟩
      · cases Result.ok_injective h; exact ⟨rfl, rfl, rfl, rfl⟩
    · cases Result.ok_injective h; exact ⟨rfl, rfl, rfl, rfl⟩
  · cases Result.ok_injective h; exact ⟨rfl, rfl, rfl, rfl⟩

/-- The CPU's pending writes to mode 3 leave the line's objects, the window's
fetch, the blank pixel and whether an object is fetched as they are. -/
theorem take_keeps {m m' : ppu.display.Mode3} {e} (h : ppu.display.Mode3.take m e = ok m') :
    m'.run.objs = m.run.objs ∧ m'.run.window.being_fetched = m.run.window.being_fetched ∧
      m'.run.bg.insert_blank = m.run.bg.insert_blank ∧
        m'.run.fetching_object = m.run.fetching_object := by
  unfold ppu.display.Mode3.take at h
  obtain ⟨m1, h1, h⟩ := bind_eq_ok h
  obtain ⟨m2, h2, h⟩ := bind_eq_ok h
  obtain ⟨m3, h3, h⟩ := bind_eq_ok h
  obtain ⟨m4, h4, h⟩ := bind_eq_ok h
  have k1 : m1.run.objs = m.run.objs ∧
      m1.run.window.being_fetched = m.run.window.being_fetched ∧
      m1.run.bg.insert_blank = m.run.bg.insert_blank ∧
        m1.run.fetching_object = m.run.fetching_object := by
    split at h1
    · simp only [ppu.display.Mode3Run.lcdc_landed_early, bind_ok, Result.ok.injEq] at h1
      subst h1; exact ⟨rfl, rfl, rfl, rfl⟩
    · cases Result.ok_injective h1; exact ⟨rfl, rfl, rfl, rfl⟩
  have k2 : m2.run.objs = m1.run.objs ∧
      m2.run.window.being_fetched = m1.run.window.being_fetched ∧
      m2.run.bg.insert_blank = m1.run.bg.insert_blank ∧
        m2.run.fetching_object = m1.run.fetching_object := by
    split at h2
    · simp only [ppu.display.Mode3.abort_object_fetch, Result.ok.injEq] at h2
      subst h2; exact ⟨rfl, rfl, rfl, rfl⟩
    · cases Result.ok_injective h2; exact ⟨rfl, rfl, rfl, rfl⟩
  have k3 : m3.run.objs = m2.run.objs ∧
      m3.run.window.being_fetched = m2.run.window.being_fetched ∧
      m3.run.bg.insert_blank = m2.run.bg.insert_blank ∧
        m3.run.fetching_object = m2.run.fetching_object := by
    split at h3
    · obtain ⟨r, hr, h3⟩ := bind_eq_ok h3
      cases Result.ok_injective h3
      unfold ppu.display.window.Mode3Run.note_window_disable at hr
      split at hr <;> cases Result.ok_injective hr <;> exact ⟨rfl, rfl, rfl, rfl⟩
    · cases Result.ok_injective h3; exact ⟨rfl, rfl, rfl, rfl⟩
  have k4 : m4.run.objs = m3.run.objs ∧
      m4.run.window.being_fetched = m3.run.window.being_fetched ∧
      m4.run.bg.insert_blank = m3.run.bg.insert_blank ∧
        m4.run.fetching_object = m3.run.fetching_object := by
    split at h4
    · exact cancel_keeps h4
    · cases Result.ok_injective h4; exact ⟨rfl, rfl, rfl, rfl⟩
  have k5 : m'.run.objs = m4.run.objs ∧
      m'.run.window.being_fetched = m4.run.window.being_fetched ∧
      m'.run.bg.insert_blank = m4.run.bg.insert_blank ∧
        m'.run.fetching_object = m4.run.fetching_object := by
    split at h <;> cases Result.ok_injective h <;> exact ⟨rfl, rfl, rfl, rfl⟩
  exact ⟨k5.1.trans (k4.1.trans (k3.1.trans (k2.1.trans k1.1))),
    k5.2.1.trans (k4.2.1.trans (k3.2.1.trans (k2.2.1.trans k1.2.1))),
    k5.2.2.1.trans (k4.2.2.1.trans (k3.2.2.1.trans (k2.2.2.1.trans k1.2.2.1))),
    k5.2.2.2.trans (k4.2.2.2.trans (k3.2.2.2.trans (k2.2.2.2.trans k1.2.2.2)))⟩

/-- What the glue reads of the PPU's mode 3 past the pending writes, which
leave it: the line's objects and the window's fetch as the PPU has them, and
the pipeline's blank pixel as in a clone of its. -/
theorem mode3_of_parts {c : ppu.Ppu} {m} (h : mode3_of c = ok m) :
    m.run.objs = c.mode3.run.objs ∧
      m.run.window.being_fetched = c.mode3.run.window.being_fetched ∧
      ∃ bg, ppu.display.background.Background.Insts.CoreCloneClone.clone c.mode3.run.bg = ok bg ∧
        m.run.bg.insert_blank = bg.insert_blank := by
  unfold mode3_of at h
  obtain ⟨m0, h0, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨k1, k2, bg, hbg, k3⟩ := copy_mode3_parts h0
  obtain ⟨t1, t2, t3, -⟩ := take_keeps h
  exact ⟨t1.trans k1, t2.trans k2, bg, hbg, by rw [t3, k3]⟩

/-- The CPU's pending writes start and end no object's fetch. -/
theorem mode3_of_fetching {c : ppu.Ppu} {m} (h : mode3_of c = ok m) :
    m.run.fetching_object = c.mode3.run.fetching_object := by
  unfold mode3_of at h
  obtain ⟨m0, h0, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  rw [(take_keeps h).2.2.2]
  unfold copy_mode3 at h0
  obtain ⟨_, -, h0⟩ := bind_eq_ok h0
  obtain ⟨_, -, h0⟩ := bind_eq_ok h0
  obtain ⟨_, -, h0⟩ := bind_eq_ok h0
  cases Result.ok_injective h0
  rfl

/-- The loop the PPU holds is in the PPU's state, WY matched in the frame or
not as the PPU has it. -/
theorem loop_of_pace {c : ppu.Ppu} {l} (h : loop_of c = ok l) :
    l.pace.state = c.pace.state ∧
      l.wy_triggered = c.core.d.wy_match.triggered := by
  obtain ⟨hp, -, hw⟩ := loop_of_parts h
  exact ⟨by rw [hp], hw⟩

/-- WY matched in the PPU's dot from `c` beside the DMA `d`: in its first
unit, or in its rest (the window armed in mode 3, `window-armed-in-mode3`). -/
def WyMatchedD (vram : ppu.vram.Vram) (c : ppu.Ppu) (d : DmaSeen) (ints : interrupts.Interrupts) :
    Prop :=
  (∃ c1 i1, ppu.display.Ppu.unit_start (putDma c d) ints = ok (true, c1, i1) ∧
    c1.core.d.wy_match.triggered ≠ c.core.d.wy_match.triggered) ∨
  (∃ c1 i1 c2 i2 c2a c2b i3 c3, ppu.display.Ppu.unit_start (putDma c d) ints = ok (true, c1, i1) ∧
    ppu.display.state.Ppu.step_state_machine c1 vram i1 = ok (c2, i2) ∧
    ppu.display.Ppu.unit_end c2 = ok c2a ∧
    ppu.display.Ppu.unit_start c2a i2 = ok (false, c2b, i3) ∧
    ppu.display.Ppu.unit_end c2b = ok c3 ∧
    c3.core.d.wy_match.triggered ≠ c2.core.d.wy_match.triggered)

/-- WY matched in the PPU's dot from `c` (`WyMatchedD`, the DMA as it is). -/
def WyMatched (vram : ppu.vram.Vram) (c : ppu.Ppu) (ints : interrupts.Interrupts) : Prop :=
  WyMatchedD vram c (seenDma c) ints

/-- The reads the PPU's state machine makes in its dot from `c` beside the
DMA `d`. -/
def DotReadsD (vram : ppu.vram.Vram) (c : ppu.Ppu) (d : DmaSeen) (ints : interrupts.Interrupts)
    (reads : ppu.display.background.relation.Reads) : Prop :=
  ∃ c1 i1 c2 i2, ppu.display.Ppu.unit_start (putDma c d) ints = ok (true, c1, i1) ∧
    ppu.display.state.Ppu.step_state_machine c1 vram i1 = ok (c2, i2) ∧ MachineReads c1 c2 reads

/-- The reads the PPU's state machine makes in its dot from `c`. -/
def DotReads (vram : ppu.vram.Vram) (c : ppu.Ppu) (ints : interrupts.Interrupts)
    (reads : ppu.display.background.relation.Reads) : Prop :=
  DotReadsD vram c (seenDma c) ints reads

/-- In the glue's frame there is no OAM DMA. -/
theorem in_frame_idle {p : ppu.Ppu} (h : in_frame p = ok true) :
    p.core.d.bus.dma_phase = .Idle := by
  unfold in_frame at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at h
  obtain ⟨m, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨b1, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨b2, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨i1, -, h⟩ := bind_eq_ok h
  obtain ⟨b3, hb3, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have : b3 = true := by tauto
  subst this
  revert hb3
  generalize p.core.d.bus.dma_phase = ph
  cases ph <;> simp

/-- In the glue's frame OAM is open to the PPU's reads. -/
theorem in_frame_open {p : ppu.Ppu} (h : in_frame p = ok true) :
    p.core.d.bus.oam_ppu_blocked = false := by
  unfold in_frame at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at h
  obtain ⟨m, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨b1, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨b2, -, h⟩ := bind_eq_ok h
  obtain ⟨i1, -, h⟩ := bind_eq_ok h
  obtain ⟨b3, -, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at h
  tauto

/-- What the state machine's step leaves has OAM open, and no OAM DMA. -/
theorem unit_rest_open {p : ppu.Ppu} (h : unit_rest_from p = ok true) :
    p.core.d.bus.oam_ppu_blocked = false ∧ p.core.d.bus.dma_phase = .Idle := by
  unfold unit_rest_from at h
  obtain ⟨⟨s, drawn⟩, hs, h⟩ := bind_eq_ok h
  have e : s = p.pace.state := by
    cases hst : p.pace.state <;> simp only [hst, Result.ok.injEq, Prod.mk.injEq] at hs <;>
      exact hs.1.symm
  subst e
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  split_ifs at h with hc
  · have eb : b = true := by
      simp only [Bool.and_eq_true] at hc
      exact hc.1.1.1.1.1.1
    subst eb
    unfold in_line at hb
    obtain ⟨f, hf, hb⟩ := bind_eq_ok hb
    have ef : f = true := by
      simp only [Result.ok.injEq, Bool.and_eq_true] at hb
      exact hb.1
    subst ef
    exact ⟨in_frame_open hf, in_frame_idle hf⟩
  · simp at h

/-- From a dot's start, or the state machine's, the PPU is in the glue's
frame. -/
theorem at_dot_frame {p : ppu.Ppu} (h : at_dot p = ok true) : in_frame p = ok true := by
  unfold at_dot at h
  iterate 6 obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  obtain ⟨rfl, -⟩ := h
  unfold in_line at hb2
  obtain ⟨b, hb, hb2⟩ := bind_eq_ok hb2
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hb2
  rw [hb2.1] at hb
  exact hb

/-- From a dot's start, or the state machine's, there is no OAM DMA. -/
theorem at_dot_idle {p : ppu.Ppu} (h : at_dot p = ok true) : p.core.d.bus.dma_phase = .Idle :=
  in_frame_idle (at_dot_frame h)

/-- From the state machine's step's start OAM is open to the PPU's reads. -/
theorem machine_from_open {p : ppu.Ppu} (h : machine_from p = ok true) :
    p.core.d.bus.oam_ppu_blocked = false := by
  unfold machine_from at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have : b = true := by tauto
  subst this
  exact in_frame_open (at_dot_frame hb)

theorem unit_start_idle {p : ppu.Ppu} (h : unit_start_from p = ok true) :
    p.core.d.bus.dma_phase = .Idle := by
  unfold unit_start_from at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  obtain ⟨⟨rfl, -⟩, -⟩ := h
  exact at_dot_idle hb

/-- A DMA that has written nothing is none from VRAM. -/
theorem from_vram_idle {d : DmaSeen} (h : d.phase = .Idle) : dma.from_vram d = ok false := by
  unfold dma.from_vram memory.dma.DmaPhase.written
  simp [h, lift]

/-- The PPU's dot in mode 3, from a dot's start, the PPU seeing the DMA
`d`, not one from VRAM: WY matched in it, or, what the PPU saw before put
back, it leaves the loop the PPU holds as the loop's dot (its first, at
`Mode3Start`) leaves it, on the reads the PPU made, the line drawn ended
as `mode3_done` ends it (`loop_dot`), the registers the loop reads as
they were, and the rest of the PPU as the next dot takes it (`dot_done`),
the line drawn and OAM's byte `k` as they were. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem ppu_dot_beside_at (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints k)
    (d : DmaSeen) (hv : dma.from_vram d = ok false) :
    WyMatchedD vram c d ints ∨
    ∃ q c' ints' l regs first reads l', ppuDot vram (putDma c d) ints = ok (q, ints') ∧
      seenDma q = d ∧ c' = putDma q (seenDma c) ∧ loop_of c = ok l ∧
      registers c = ok regs ∧ (first = true ↔ (c.pace.state = .Mode3Start ∨ c.pace.state = .FirstLineVramLock)) ∧
      DotReadsD vram c d ints reads ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c' = ok l' ∧ registers c' = ok regs ∧ dot_done c' = ok true ∧
      scan.line_of c' = scan.line_of c ∧ DotKept c c' k := by
  obtain ⟨c1, h1⟩ := unit_start_holds kani h ints k d
  obtain ⟨q1, i1, hu1, hs1, rfl, hk1, hn1l, hn1k, -⟩ := unit_start_parts h1
  rcases hk1 with ⟨l0, hl0, hw⟩ | ⟨hl1, hr1, hm1⟩
  · exact Or.inl (Or.inl ⟨q1, i1, hu1, (loop_of_pace hl0).2 ▸ hw⟩)
  obtain ⟨c2, h2⟩ := machine_holds kani hm1 vram i1 k d
  obtain ⟨q2, i2, l, regs, first, reads, l', hst, hs2, rfl, hl, hr, hrd, hf, hld, hl2, hr2, hrf,
    hn2l, hn2k, -⟩ := machine_parts h2 hv
  have hq1 : putDma (putDma q1 (seenDma c)) d = q1 := by rw [putDma_put, ← hs1, putDma_seen]
  rw [hq1] at hst
  obtain ⟨c3, h3⟩ := unit_rest_holds kani hrf i2 k d
  obtain ⟨q2a, q2b, i3, q3, he1, hu2, he2, hs3, rfl, hk3, hn3l, hn3k, -⟩ := unit_rest_parts h3
  have hq2 : putDma (putDma q2 (seenDma (putDma q1 (seenDma c)))) d = q2 := by
    rw [putDma_put, ← hs2, putDma_seen]
  rw [hq2] at he1
  rcases hk3 with ⟨l2, hl2', hw⟩ | ⟨hl3, hr3, hd3⟩
  · exact Or.inl (Or.inr ⟨q1, i1, q2, i2, q2a, q2b, i3, q3, hu1, hst, he1, hu2, he2,
      (loop_of_pace hl2').2 ▸ hw⟩)
  right
  have hst1 : (putDma q1 (seenDma c)).pace.state = c.pace.state := by
    have hl0 : loop_of c = ok l := hl1 ▸ hl
    exact (loop_of_pace hl).1.symm.trans (loop_of_pace hl0).1
  refine ⟨q3, _, i3, l, regs, first, reads, l', ?_, hs3, by simp [seenDma_put], hl1 ▸ hl,
    hr1 ▸ hr, hst1 ▸ hf, ⟨q1, i1, q2, i2, hu1, hst, machineReads_putDma hrd⟩, hld,
    hl3.trans hl2, hr3.trans hr2, hd3,
    hn3l.trans (hn2l.trans hn1l), (hn1k.trans hn2k).dot hn3k⟩
  unfold ppuDot ppu.display.Ppu.run_display
  simp [hu1, hst, he1, hu2, he2]

/-- OAM's latches over the PPU's dot in mode 3 (`ppu_dot_beside_at`'s):
the dot's first unit keeps them, its state machine's step takes them as
`latches_before_step` says and leaves them as `latches_follow` does, and the
rest of the dot keeps them. `p` is the PPU before that step and `q` after it;
`c'`, after the dot, holds `q`'s loop and its latches. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem ppu_dot_latches (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints)
    (d : DmaSeen) (hv : dma.from_vram d = ok false) :
    WyMatchedD vram c d ints ∨
    ∃ qd ints' p q lt, ppuDot vram (putDma c d) ints = ok (qd, ints') ∧
      (ppu.display.glue.latches_of p = ppu.display.glue.latches_of c ∧ loop_of p = loop_of c ∧
        seenDma p = d ∧ p.core.d.bus.oam_ppu_blocked = false ∧ OamPart c p) ∧
      ppu.display.glue.latches_before_step p = ok lt ∧
      ppu.display.glue.latches_follow q lt = ok true ∧
      ppu.display.glue.latches_of (putDma qd (seenDma c)) = ppu.display.glue.latches_of q ∧
      loop_of (putDma qd (seenDma c)) = loop_of (putDma q (seenDma c)) ∧
      seenDma q = d ∧ q.core.d.bus.oam_ppu_blocked = false ∧ OamPart c q := by
  obtain ⟨c1, h1⟩ := unit_start_holds kani h ints (anyOf 0#u8) d
  obtain ⟨q1, i1, hu1, hs1, rfl, hk1, -, -, hlt1⟩ := unit_start_parts h1
  rcases hk1 with ⟨l0, hl0, hw⟩ | ⟨hlp, -, hm1⟩
  · exact Or.inl (Or.inl ⟨q1, i1, hu1, (loop_of_pace hl0).2 ▸ hw⟩)
  obtain ⟨c2, h2⟩ := machine_holds kani hm1 vram i1 (anyOf 0#u8) d
  obtain ⟨q2, i2, l, regs, first, reads, l', hst, hs2, rfl, -, -, -, -, -, -, -, hrf, -, -, lt,
    hlt, hfo, hlt2⟩ := machine_parts h2 hv
  have hq1 : putDma (putDma q1 (seenDma c)) d = q1 := by rw [putDma_put, ← hs1, putDma_seen]
  rw [hq1] at hst
  obtain ⟨c3, h3⟩ := unit_rest_holds kani hrf i2 (anyOf 0#u8) d
  obtain ⟨q2a, q2b, i3, q3, he1, hu2, he2, hs3, rfl, hk3, -, -, hlt3⟩ := unit_rest_parts h3
  have hq2 : putDma (putDma q2 (seenDma (putDma q1 (seenDma c)))) d = q2 := by
    rw [putDma_put, ← hs2, putDma_seen]
  rw [hq2] at he1
  rcases hk3 with ⟨l2, hl2', hw⟩ | ⟨hl3, -, -⟩
  · exact Or.inl (Or.inr ⟨q1, i1, q2, i2, q2a, q2b, i3, q3, hu1, hst, he1, hu2, he2,
      (loop_of_pace hl2').2 ▸ hw⟩)
  right
  have hopen := (unit_rest_open hrf).1
  rw [hq1] at hlt
  refine ⟨q3, i3, q1, q2, lt, ?_, ⟨?_, ?_, hs1, ?_, ?_⟩, hlt, hfo, ?_, ?_, hs2, hopen, ?_⟩
  rotate_left 7
  · intro k
    obtain ⟨c1', h1'⟩ := unit_start_holds kani h ints k d
    obtain ⟨q1', i1', hu1', -, rfl, hk1', -, hk0, -⟩ := unit_start_parts h1'
    rw [hu1] at hu1'
    simp only [Result.ok.injEq, Prod.mk.injEq, true_and] at hu1'
    obtain ⟨rfl, rfl⟩ := hu1'
    rcases hk1' with ⟨l0, hl0, hw⟩ | ⟨-, -, hm1'⟩
    · exact absurd (loop_of_pace (hlp.trans hl0)).2.symm hw
    obtain ⟨c2', h2'⟩ := machine_holds kani hm1' vram i1 k d
    obtain ⟨q2', i2', -, -, -, -, -, hst', -, rfl, -, -, -, -, -, -, -, -, -, hk2, -⟩ :=
      machine_parts h2' hv
    rw [hq1, hst] at hst'
    simp only [Result.ok.injEq, Prod.mk.injEq] at hst'
    obtain ⟨rfl, rfl⟩ := hst'
    exact (byteKept_putDma (hk0.trans hk2)).part
  · unfold ppuDot ppu.display.Ppu.run_display
    simp [hu1, hst, he1, hu2, he2]
  · exact (latches_of_putDma _ _).symm.trans hlt1
  · exact (loop_of_putDma _ _).symm.trans hlp
  · exact machine_from_open (p := putDma q1 (seenDma c)) hm1
  · intro k
    obtain ⟨c1', h1'⟩ := unit_start_holds kani h ints k d
    obtain ⟨q1', i1', hu1', -, rfl, -, -, hk0, -⟩ := unit_start_parts h1'
    rw [hu1] at hu1'
    simp only [Result.ok.injEq, Prod.mk.injEq, true_and] at hu1'
    obtain ⟨rfl, rfl⟩ := hu1'
    exact (byteKept_putDma hk0).part
  · simp only [seenDma_put] at hlt3
    exact hlt3.trans hlt2
  · simp only [seenDma_put] at hl3
    exact hl3

/-- The same with the DMA as it is (`ppu_dot_beside_at`, the PPU's own,
which in the loop is none). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem ppu_dot_at (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints k) :
    WyMatched vram c ints ∨
    ∃ c' ints' l regs first reads l', ppuDot vram c ints = ok (c', ints') ∧ loop_of c = ok l ∧
      registers c = ok regs ∧ (first = true ↔ (c.pace.state = .Mode3Start ∨ c.pace.state = .FirstLineVramLock)) ∧
      DotReads vram c ints reads ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c' = ok l' ∧ registers c' = ok regs ∧ dot_done c' = ok true ∧
      scan.line_of c' = scan.line_of c ∧ DotKept c c' k := by
  rcases ppu_dot_beside_at kani h ints k (seenDma c) (from_vram_idle (unit_start_idle h)) with
    hw | ⟨q, c', ints', l, regs, first, reads, l', hd, hs, rfl, rest⟩
  · exact Or.inl hw
  rw [putDma_seen] at hd
  have hq : putDma q (seenDma c) = q := by rw [← hs, putDma_seen]
  rw [hq] at rest
  exact Or.inr ⟨q, ints', l, regs, first, reads, l', hd, rest⟩

/-- The PPU's dot in mode 3 beside the DMA `d`, not one from VRAM
(`ppu_dot_beside_at`), OAM as it was. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem ppu_dot_beside (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints)
    (d : DmaSeen) (hv : dma.from_vram d = ok false) :
    WyMatchedD vram c d ints ∨
    ∃ q c' ints' l regs first reads l', ppuDot vram (putDma c d) ints = ok (q, ints') ∧
      seenDma q = d ∧ c' = putDma q (seenDma c) ∧ loop_of c = ok l ∧
      registers c = ok regs ∧ (first = true ↔ (c.pace.state = .Mode3Start ∨ c.pace.state = .FirstLineVramLock)) ∧
      DotReadsD vram c d ints reads ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c' = ok l' ∧ registers c' = ok regs ∧ dot_done c' = ok true ∧
      scan.line_of c' = scan.line_of c ∧ OamKept c c' := by
  by_cases hw : WyMatchedD vram c d ints
  · exact Or.inl hw
  rcases ppu_dot_beside_at kani h ints (anyOf 0#u8) d hv with hw' | ⟨q, c', ints', l, regs, first, reads, l',
    hd, hs, hc', hl, hr, hf, hrd, hld, hl', hr', hdd, hn, -⟩
  · exact absurd hw' hw
  refine Or.inr ⟨q, c', ints', l, regs, first, reads, l', hd, hs, hc', hl, hr, hf, hrd, hld, hl',
    hr', hdd, hn, ?_⟩
  rw [hc']
  refine oam_kept_each (fun x : ppu.Ppu × interrupts.Interrupts => putDma x.1 (seenDma c)) hd
    fun k => ?_
  rcases ppu_dot_beside_at kani h ints k d hv with hw' | ⟨q', c'', ints'', _, _, _, _, _, hd', -,
    hc'', _, _, _, _, _, _, _, _, _, hk⟩
  · exact absurd hw' hw
  · exact ⟨(q', ints''), hd', by rw [← hc'']; exact hk⟩

/-- The PPU's dot in mode 3, from a dot's start: WY matched in it, or it
leaves the loop the PPU holds as the loop's dot leaves it (`ppu_dot_at`),
the line drawn and OAM as they were. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem ppu_dot (kani : KaniGlue) {c : ppu.Ppu} (h : unit_start_from c = ok true) (ints) :
    WyMatched vram c ints ∨
    ∃ c' ints' l regs first reads l', ppuDot vram c ints = ok (c', ints') ∧ loop_of c = ok l ∧
      registers c = ok regs ∧ (first = true ↔ (c.pace.state = .Mode3Start ∨ c.pace.state = .FirstLineVramLock)) ∧
      DotReads vram c ints reads ∧ loop_dot l first reads regs.line = ok l' ∧
      loop_of c' = ok l' ∧ registers c' = ok regs ∧ dot_done c' = ok true ∧
      scan.line_of c' = scan.line_of c ∧ OamKept c c' := by
  by_cases hw : WyMatched vram c ints
  · exact Or.inl hw
  rcases ppu_dot_at kani h ints (anyOf 0#u8) with hw' | ⟨c', ints', l, regs, first, reads, l', hd, hl, hr,
    hf, hrd, hld, hl', hr', hdd, hn, -⟩
  · exact absurd hw' hw
  refine Or.inr ⟨c', ints', l, regs, first, reads, l', hd, hl, hr, hf, hrd, hld, hl', hr', hdd, hn,
    oam_kept_each Prod.fst hd fun k => ?_⟩
  rcases ppu_dot_at kani h ints k with hw' | ⟨c'', ints'', _, _, _, _, _, hd', _, _, _, _, _, _, _,
    _, _, hk⟩
  · exact absurd hw' hw
  · exact ⟨(c'', ints''), hd', hk⟩

end ceres_core.glue
