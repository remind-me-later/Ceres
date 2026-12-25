import Sketch.DmgLineCeres
import Sketch.DmgStartReady
open Aeneas Aeneas.Std Result

/-!
# The line, the netlist's against ceres's

`DmgLine.lean` gives the netlist's line and `DmgLineCeres.lean` ceres's;
this file relates them, phase by phase, as `ScanInLine`, `Mode3InLine` and
`HBlankInLine` take it, and puts the phases together: from any pair the
line's relation holds (`RL`), a dot of the netlist's line (`lineDot`) and
one of ceres's (`cerFullDot`), on dot inputs with the same mixer's SCX,
give the same output (whether mode 3 ended) into a pair it holds again, or
the dot is a known difference of the line's (`KDot`).

The relation, by phase:

- the scan (`-7` to `161`): the scan's, the pipeline's and the store's
  relations, the scan's Ys pinned to OAM's the line holds (`ScanRelY`:
  each window's Y is the one the line reads), with the line ceres's PPU
  draws the netlist's, ceres's PPU at the scan's glue where the line's
  half dot has it (`ScanPpu`: HBlank's glue at the line's first two dots,
  `scan_at` through the reads, `tail_from` in the tail), and the copy of
  OAM the netlist's line holds ceres's (`OamCopy`);
- mode 3 (`163` on): mode 3's relation, the line and OAM's X and Y as in
  the scan, ceres's line at mode 3's start or between two of its dots
  (`CerStartInv`, `CerInv`), the netlist's half dot two per dot of
  ceres's loop (`2 (cfl - wait) - 13`), short of mode 3's longest;
- HBlank, lines 0 to 142: the pipeline at rest, ceres's PPU at HBlank's
  glue, its clock a half dot behind the netlist's, its LY one more once
  `NextLine` ran (from `898`);
- VBlank, from line 143's mode 3 end to line 153's end: the pipeline at
  rest, the netlist's scan ended (on VBlank's lines over the whole line),
  ceres's PPU at VBlank's glue (`vblank_at`), or, past line 153's
  `FrameEnd`, at line 0's start as HBlank's glue has it, its clock a half
  dot behind the netlist's around the line's end, its line the next once
  its step ran (from `899`);
- the LCD off and line 0 after the LCD is turned on: none. The relation
  covers the frame from line 0's scan to line 153's end, round and round.

The scan has no known difference: the line reads its Ys from its own
copy of OAM, which holds ceres's (`OamCopy`), so the scan's dots take the
Y of their window (`scan_dot_pinned`), and ceres's model reads the same Y
(`cer_model_reads`, Kani's `glue_scan_model_reads`; `scan_model_eq`), and
OAM's X with it, which ceres's ghost of the latched X takes (`GhostOam`,
`ghost_step`).
Mode 3's start (`RL .start`) holds that ceres's loop is at its first dot, and
that the two are ready for it (`Starting`) wherever the registers and the
netlist's latches of them are alike (`Ready`, from Kani's `start_ready` and
`first_start_ready`): a start where they are not alike is a known difference
(`FedStartK`, whose `startInputs` reads `start_fits`).
The known differences (`KDot`) are mode 3's (`FedStartK`, `FedK`, the
lead-in not matching the mixer's SCX, `CerK`), each only at the dots it is
for: the guards are false at nearly every other dot.
-/

namespace ceres_core.sketch.dmg.line

open ceres_core.mode3 (slept)
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.objects.relation (CeresSide Line NetSide)
open ceres_core.ppu.display.glue (loop_of oam_byte)
open ceres_core.ppu.display.glue.hblank (hblank_at model_start)
open ceres_core.ppu.display.glue.scan (scan_at tail_at tail_from mode3_start_at line_of)

/-! ### Helpers -/

/-- The line the PPU draws (or, should it give none, line 0's). -/
noncomputable def lineOr (p : ppu.Ppu) : Line :=
  haveI := Classical.propDecidable
  if h : ∃ L, line_of p = ok L then h.choose else ⟨⟨BitVec.ofNat 8 0⟩, false⟩

theorem lineOr_eq {p : ppu.Ppu} {L : Line} (h : line_of p = ok L) : lineOr p = L := by
  have he : ∃ L, line_of p = ok L := ⟨L, h⟩
  unfold lineOr
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact Result.ok_injective (he.choose_spec.symm.trans h)

theorem line_of_ok (p : ppu.Ppu) : ∃ L, line_of p = ok L := by
  unfold line_of
  simp [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift]

theorem lineOr_congr {p q : ppu.Ppu} (h : line_of p = line_of q) : lineOr p = lineOr q := by
  obtain ⟨L, hL⟩ := line_of_ok q
  rw [lineOr_eq hL, lineOr_eq (h.trans hL)]

/-- OAM's X of each sprite, as the netlist's line holds them (`oamX`), in
the PPU's OAM. -/
def OamXs (p : ppu.Ppu) (xs : Std.Array U8 40#usize) : Prop :=
  ∀ k : Nat, k < 40 → oam_byte p ⟨BitVec.ofNat 8 (4 * k + 1)⟩ = ok xs.val[k]!

theorem OamXs.held {p p' : ppu.Ppu} {xs} (h : OamXs p xs) (hk : OamHeld p p') : OamXs p' xs :=
  fun k hk' => (hk _).1.trans (h k hk')

theorem OamXs.kept {p p' : ppu.Ppu} {xs} (h : OamXs p xs) (hk : OamKept p p') : OamXs p' xs :=
  fun k hk' => (hk _).1.trans (h k hk')

/-- OAM's Ys as the netlist's line holds them: each sprite's byte 0. -/
def OamYs (p : ppu.Ppu) (ys : Std.Array U8 40#usize) : Prop :=
  ∀ k : Nat, k < 40 → oam_byte p ⟨BitVec.ofNat 8 (4 * k)⟩ = ok ys.val[k]!

/-- OAM as the netlist's line holds it: each sprite's X and Y. -/
def OamXY (p : ppu.Ppu) (xs ys : Std.Array U8 40#usize) : Prop := OamXs p xs ∧ OamYs p ys

theorem OamXY.held {p p' : ppu.Ppu} {xs ys} (h : OamXY p xs ys) (hk : OamHeld p p') :
    OamXY p' xs ys :=
  ⟨h.1.held hk, fun k hk' => (hk _).1.trans (h.2 k hk')⟩

theorem OamXY.kept {p p' : ppu.Ppu} {xs ys} (h : OamXY p xs ys) (hk : OamKept p p') :
    OamXY p' xs ys :=
  ⟨h.1.kept hk, fun k hk' => (hk _).1.trans (h.2 k hk')⟩

/-- OAM's tiles and attributes as the netlist's line holds them: each
sprite's bytes 2 and 3. -/
def OamTA (p : ppu.Ppu) (ts ats : Std.Array U8 40#usize) : Prop :=
  ∀ k : Nat, k < 40 → oam_byte p ⟨BitVec.ofNat 8 (4 * k + 2)⟩ = ok ts.val[k]! ∧
    oam_byte p ⟨BitVec.ofNat 8 (4 * k + 3)⟩ = ok ats.val[k]!

/-- The whole of OAM as the netlist's line holds it, the CPU's registers too;
and ceres's WY match in the frame follows the line (`wy_follows`). -/
def OamCopy (p : ppu.Ppu) (n : NetLine) : Prop :=
  OamXY p n.oamX n.oamY ∧ OamTA p n.oamT n.oamA ∧
    ppu.display.glue.cpu_registers_of p = ok n.regs ∧
    ppu.display.glue.wy.wy_follows p = ok true

theorem OamCopy.held {p p' : ppu.Ppu} {n : NetLine} (h : OamCopy p n) (hk : OamHeld p p') :
    OamCopy p' n :=
  ⟨h.1.held hk, fun k hk' => ⟨(hk _).1.trans (h.2.1 k hk').1, (hk _).1.trans (h.2.1 k hk').2⟩,
    (hk 0#u8).2.1.trans h.2.2.1, (hk 0#u8).2.2 h.2.2.2⟩

theorem OamCopy.kept {p p' : ppu.Ppu} {n : NetLine} (h : OamCopy p n) (hk : OamKept p p') :
    OamCopy p' n := h.held hk.held

/-- Lines that hold the same copy of OAM. -/
theorem OamCopy.of_eq {p : ppu.Ppu} {n m : NetLine} (h : OamCopy p n) (hx : m.oamX = n.oamX)
    (hy : m.oamY = n.oamY) (ht : m.oamT = n.oamT) (ha : (m.oamA = n.oamA ∧ m.regs = n.regs)) : OamCopy p m := by
  unfold OamCopy; rw [hx, hy, ht, ha.1, ha.2]; exact h

/-- The store's check of its slots, a slot at a time. -/
theorem store_at_loop_step (net : NetSide) xs oamX h ok1 i :
    ppu.display.objects.relation.store_at_loop net xs oamX h ok1 i =
      Std.bind (ppu.display.objects.relation.store_at_loop.body net xs oamX h ok1 i) fun r =>
        match r with
        | .cont (b, s) => ppu.display.objects.relation.store_at_loop net xs oamX h b s
        | .done y => ok y := by
  unfold ppu.display.objects.relation.store_at_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨b, s⟩ | y <;> rfl

/-- The store's check of its slots leaves the scan's side as it was. -/
theorem store_at_loop_net {net : NetSide} {xs oamX h ok1 i net1 b}
    (hl : ppu.display.objects.relation.store_at_loop net xs oamX h ok1 i = ok (net1, b)) :
    net1 = net := by
  rw [store_at_loop_step] at hl
  obtain ⟨r, hr, hl⟩ := bind_eq_ok hl
  unfold ppu.display.objects.relation.store_at_loop.body at hr
  split at hr
  · obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨_, -, hr⟩ := bind_eq_ok hr
    obtain ⟨i2, hi2, hr⟩ := bind_eq_ok hr
    obtain rfl := Result.ok_injective hr
    have hv : i2.val = i.val + 1 := by
      have := ceres_core.scan.spec_ok_exists (UScalar.add_spec (x := i) (y := 1#usize)
        (by scalar_tac))
      obtain ⟨z, hz, hzv⟩ := this
      rw [hi2] at hz
      obtain rfl := Result.ok_injective hz
      simpa using hzv
    exact store_at_loop_net (i := i2) hl
  · obtain rfl := Result.ok_injective hr
    simp only [Result.ok.injEq, Prod.mk.injEq] at hl
    exact hl.1.symm
termination_by 10 - i.val
decreasing_by scalar_tac

/-- The store as `store_at` has it from the scan's last read on: the scan's
record of the last sprite scanned is the last sprite. -/
theorem store_at_scanned {net : NetSide} {odd xs oamX} {hp : I32}
    (h : ppu.display.objects.relation.store_at net odd xs oamX hp = ok true)
    (h154 : 154 ≤ hp.val) : net.scanned = 39#u8 := by
  unfold ppu.display.objects.relation.store_at at h
  obtain ⟨⟨net1, ok1⟩, hl, h1⟩ := bind_eq_ok h
  have e := store_at_loop_net hl
  obtain ⟨⟨i, first⟩, hif, h2⟩ := bind_eq_ok h1
  have hi : i = net1.scanned := by
    split at hif
    · obtain ⟨_, -, hif⟩ := bind_eq_ok hif
      obtain ⟨_, -, hif⟩ := bind_eq_ok hif
      obtain ⟨_, -, hif⟩ := bind_eq_ok hif
      exact (Prod.mk.inj (Result.ok_injective hif)).1.symm
    · exact (Prod.mk.inj (Result.ok_injective hif)).1.symm
  obtain ⟨sc, hsc, h3⟩ := bind_eq_ok h2
  have hs : sc = 39#u8 := by
    split at hsc
    · exact (Result.ok_injective hsc).symm
    · rename_i hc
      exfalso
      apply hc
      simp only [Bool.or_eq_true, decide_eq_true_eq]
      right
      scalar_tac
  obtain ⟨_, -, h4⟩ := bind_eq_ok h3
  obtain ⟨_, -, h5⟩ := bind_eq_ok h4
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h5
  obtain ⟨⟨⟨-, his⟩, -⟩, -⟩ := h5
  rw [← e, ← hi, his, hs]

/-- The store where the line's end leaves it, as the next scan starts it
(Kani's `netlist_store_start`). -/
theorem store_start (kS : ceres_core.rest.KaniStoreStart) {count ns latches side}
    (hn : ppu.display.objects.relation.net_at_line_end count ns latches = ok side)
    (oamX : Std.Array U8 40#usize) (p : ceres_netlist.render_edge.NetPipeline) (odd) {e : I32}
    (he : e.val = -7) : ceres_core.rest.StoreAt oamX (side, e) p odd := by
  have k := kS count ns latches odd p.xs oamX
  unfold ppu.display.objects.relation.store_starts at k
  rw [hn, bind_ok] at k
  exact ⟨(-8)#i32, by simp [he], k⟩

/-- The tail's first dot, the scan's last read. -/
theorem tail_from_153 {p : ppu.Ppu} {c : CeresSide} {h : I32} (hh : h.val = 153)
    (hs : scan_at p c h = ok true) : tail_from p c h = ok true := by
  have : h = 153#i32 := IScalar.eq_of_val_eq (by simp [hh])
  subst this
  unfold tail_from
  simp [hs]

/-- The tail's other dots. -/
theorem tail_from_at {p : ppu.Ppu} {c : CeresSide} {h : I32} (h155 : 155 ≤ h.val)
    (h161 : h.val ≤ 161) (ht : tail_at p c h = ok true) : tail_from p c h = ok true := by
  have h1 : h ≠ 153#i32 := fun e => by rw [e] at h155; simp at h155
  have h2 : h ≤ 161#i32 := by scalar_tac
  unfold tail_from
  simp [h1, h2, ht]

/-- The scan's relation is at odd half dots. -/
theorem scan_rel_odd {line s t} (h : ceres_core.scan.ScanRel line s t) : s.2.val % 2 = 1 := by
  obtain ⟨-, ⟨k, ys, hk, hh, -⟩ | ⟨j, y, hh, -⟩ | ⟨j, y, hh, -⟩⟩ := h <;> omega

/-- The model where the next scan starts from keeps OAM's Y latch alone. -/
theorem modelStart_latch {p p' : ppu.Ppu}
    (h : p'.core.d.oam_latches.y = p.core.d.oam_latches.y) : modelStart p' = modelStart p := by
  have e : ({ p'.core.d.oam_latches with x := 0#u8 } : ppu.display.objects.OamLatches) =
      { p.core.d.oam_latches with x := 0#u8 } := by
    show ({ y := p'.core.d.oam_latches.y, x := 0#u8 } : ppu.display.objects.OamLatches) =
      { y := p.core.d.oam_latches.y, x := 0#u8 }
    rw [h]
  unfold modelStart
  rw [e]

/-- The model where the next scan starts from is the line's end's, on the
Y the PPU's latch holds. -/
theorem modelStart_end (p : ppu.Ppu) :
    ppu.display.objects.relation.ceres_at_line_end p.core.d.oam_latches.y = ok (modelStart p) := by
  unfold ppu.display.objects.relation.ceres_at_line_end ppu.display.objects.relation.NO_SPRITES
  rfl

/-- An ended scan, its last sprite recorded as the last scanned, is the
line's end's once the line clears its record of saves. -/
theorem line_end_side {side : NetSide}
    (he : ppu.display.objects.relation.scan_ended side.scan = ok true)
    (hs : side.scanned = 39#u8) :
    ppu.display.objects.relation.net_at_line_end side.scan.count side.scan.not_saving
        side.latches = ok { side with slots := ppu.display.objects.relation.NO_SPRITES } ∧
      side.scan.count ≤ ceres_netlist.oam_scan.SLOTS := by
  obtain ⟨⟨st, anel, scanning, ceno, index, byba, doba, ns, count⟩, latches, scanned, slots⟩ := side
  simp only at hs he ⊢
  subst hs
  unfold ppu.display.objects.relation.scan_ended at he
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at he
  obtain ⟨⟨⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩, h7⟩, h8⟩ := he
  subst h1 h2 h3 h4 h5 h6 h7
  exact ⟨rfl, h8⟩

/-- Where a dot left it (`clock_at`, between two units), the (`lineClock`, the clock less its lead on line 0 after the LCD
is turned on, which only line 0 has) is two half dots per dot of the line,
from mode 3's start. -/
theorem clock_val {c : ppu.Ppu} (h : ppu.display.glue.clock_at c false = ok true)
    (hh : c.core.d.half_dot = false) :
    ceres_core.glue.lineClock c = 2 * (c.pace.cfl.val - c.pace.wait.val) - 14 ∧
      0 ≤ c.pace.wait.val ∧ c.pace.cfl.val ≤ 456 ∧
      (c.core.d.line_clock_valid = true ∨ c.core.d.current_line = 0#u8) := by
  unfold ppu.display.glue.clock_at at h
  split at h
  · simp at h
  rename_i hc
  simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, ppu.display.LINE_LENGTH] at hc
  obtain ⟨⟨⟨hc1, hc2⟩, hc3⟩, hc4⟩ := hc
  simp only [Bool.false_eq_true, ↓reduceIte] at h
  obtain ⟨s, hs, h⟩ := bind_eq_ok h
  obtain ⟨pc, hpc, h⟩ := bind_eq_ok h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, Result.ok.injEq] at hpc
  subst hpc
  obtain ⟨half, hhalf, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨cp, hcp, h⟩ := bind_eq_ok h
  simp only [ppu.display.timing.LcdTiming.position, Result.ok.injEq] at hcp
  subst hcp
  obtain ⟨i, hi, h⟩ := bind_eq_ok h
  obtain ⟨i1, hi1, h⟩ := bind_eq_ok h
  obtain ⟨i2, hi2, h⟩ := bind_eq_ok h
  obtain ⟨i3, hi3, h⟩ := bind_eq_ok h
  obtain ⟨i4, hi4, h⟩ := bind_eq_ok h
  obtain ⟨i5, hi5, h⟩ := bind_eq_ok h
  obtain ⟨i6, hi6, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨hbt, hcl⟩ := h
  rw [hbt] at hb
  have hfit : c.core.d.line_clock_valid = true ∨ c.core.d.current_line = 0#u8 := by
    unfold ppu.display.glue.lead_fits at hb
    simpa [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref] using hb
  rw [hh] at hhalf
  have vh : half.val = 0 := by
    simp only [lift, Result.ok.injEq] at hhalf
    rw [← hhalf]
    rfl
  have vs := ceres_core.mode3.i32_sub_val hs
  have vi := ceres_core.mode3.i32_mul_val hi
  have vi1 := ceres_core.mode3.i32_sub_val hi1
  have vi2 := ceres_core.mode3.i32_mul_val hi2
  have vi3 := ceres_core.mode3.i32_sub_val hi3
  have vi4 := ceres_core.mode3.i32_add_val hi4
  have vi5 := ceres_core.glue.clock_lead_val hi5
  have vi6 := ceres_core.mode3.i32_add_val hi6
  have b1 : 0 ≤ c.pace.cfl.val := by scalar_tac
  have b2 : c.pace.cfl.val ≤ 456 := by scalar_tac
  have b3 : 0 ≤ c.pace.wait.val := by scalar_tac
  simp at vs vi vi1 vi2 vi3 vi4 vi6
  refine ⟨?_, by omega, by omega, hfit⟩
  unfold ceres_core.glue.lineClock
  rw [hcl]
  omega

/-! ### The relation -/

open ceres_core.mode3 (Starting Ready Related StartDiff FedStartK FedK)
open ceres_core.rest (ScanIdle HRest FlagsAt PipeAt StoreAt)

/-- Ceres's PPU through the scan, by the line's half dot: HBlank's glue at
the line's first two dots (the scan's model at its start, `model_start`),
the scan's through its reads (`scan_at`), the tail's (`tail_from`), and,
the scan's last edge run, mode 3's start (`mode3_start_at`), the loop the
PPU holds beside it. -/
def ScanPpu (c : CerFull) : Prop :=
  (c.mh.val = -7 ∧ hblank_at c.ppu = ok true ∧ ceres_core.glue.lineClock c.ppu = 904 ∧
    c.model = modelStart c.ppu) ∨
  (c.mh.val = -5 ∧ hblank_at c.ppu = ok true ∧ ceres_core.glue.lineClock c.ppu = 906 ∧
    c.model = modelStart c.ppu) ∨
  (-3 ≤ c.mh.val ∧ c.mh.val ≤ 151 ∧ scan_at c.ppu c.model c.mh = ok true) ∨
  (153 ≤ c.mh.val ∧ c.mh.val ≤ 161 ∧ tail_from c.ppu c.model c.mh = ok true) ∨
  (c.mh.val = 163 ∧ mode3_start_at c.ppu c.model = ok true ∧ loop_of c.ppu = ok c.loop ∧
    c.restarts = 0#u8)

/-- Ceres's ghost of the X its model's reads latched (`ghost_at`), with no
OAM DMA beside the scan OAM's X of each sprite read. -/
def GhostOam (p : ppu.Ppu) (c : CeresSide) : Prop :=
  ∃ gx : Std.Array U8 40#usize, ppu.display.glue.scan.ghost_at p c gx = ok true ∧
    ∀ k : Nat, k < c.read.val → k < 40 →
      ppu.display.glue.oam_byte p ⟨BitVec.ofNat 8 (4 * k + 1)⟩ = ok gx.val[k]!

/-- Every sprite read, the ghost is OAM's X. -/
theorem GhostOam.at_end {q : ppu.Ppu} {c : CeresSide} {oamX : Std.Array U8 40#usize}
    (hg : GhostOam q c) (hread : c.read = 40#u8) (hx : OamXs q oamX) :
    ppu.display.glue.scan.ghost_at q c oamX = ok true := by
  obtain ⟨gx, hg, hgx⟩ := hg
  -- Every sprite read, the ghost is OAM's X.
  obtain rfl : oamX = gx := by
    have this : gx.val = oamX.val := by
      apply List.ext_getElem (by simp)
      intro k h1 h2
      have hk : k < 40 := by simpa using h2
      have e := (hgx k (by rw [hread]; simpa using hk) hk).symm.trans (hx k hk)
      have e' := Result.ok_injective e
      rwa [getElem!_pos gx.val k h1, getElem!_pos oamX.val k h2] at e'
    exact (Std.Array.ext _ _ this).symm
  exact hg

/-- The ghost from the scan's first read dot, `-3`, on. -/
def GhostS (c : CerFull) : Prop := -3 ≤ c.mh.val → GhostOam c.ppu c.model

/-- The rest of the scan's relation: the line ceres's PPU draws the
netlist's, a visible one, ceres's PPU at the scan's glue, OAM's X the
netlist's line holds ceres's. -/
def ScanF (n : NetLine) (c : CerFull) : Prop :=
  line_of c.ppu = ok n.line ∧ n.line.ly < 144#u8 ∧ (ScanPpu c ∧ GhostS c) ∧ OamCopy c.ppu n

/-- Ceres's state after a dot of the scan: the model's `t`, the line drawn
and OAM as they were, the PPU at the scan's glue. -/
def afterS (c : CerFull) (t : CeresSide × I32) (c' : CerFull) : Prop :=
  c'.model = t.1 ∧ c'.mh = t.2 ∧ line_of c'.ppu = line_of c.ppu ∧ OamKept c.ppu c'.ppu ∧
    ScanPpu c' ∧ GhostS c'

/-- Mode 3's loop at its first dot: from the scan's last sleep, or line 0's
last lock after the LCD is turned on. -/
def AtStart (s : ppu.display.state.State) : Prop := s = .Mode3Start ∨ s = .FirstLineVramLock

/-- From the scan's end as `start_before` has it, mode 3's loop is at its
first dot. -/
theorem start_before_at {net : ceres_netlist.render_edge.NetPipeline}
    {l : ppu.display.background.relation.Mode3Loop} (h : Starting net l) :
    AtStart (slept l).state := by
  replace h := h.but_objects
  unfold ppu.display.background.relation.start_but_objects at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨b1, -, h⟩ := bind_eq_ok h
  split at h
  · rw [ceres_core.mode3.sleep_eq, bind_ok] at h
    obtain ⟨b2, hm, h⟩ := bind_eq_ok h
    repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    simp only [Result.ok.injEq, Bool.and_eq_true] at h
    have hb2 : b2 = true := by tauto
    subst hb2
    clear h
    revert hm
    generalize (slept l).state = st
    cases st <;> simp [AtStart, Result.ok.injEq]
  · simp at h

/-- At its first dot the PPU does not count mode 3's own sleep: the loop's
sleep is its pace. -/
theorem start_slept {l : CerLine} (h : CerStartInv l) : slept l.loop = l.loop.pace := by
  obtain ⟨-, hL, hfd, -⟩ := h
  exact ceres_core.mode3.slept_pace (by
    rw [(loop_of_sleep hL).1]; rcases first_dot_start hfd with h | h <;> simp [h])

/-- Between two of its dots, the loop is not at its first. -/
theorem between_not_at {p : ppu.display.Pace}
    (h : ppu.display.background.relation.between_dots p = ok true) : ¬ AtStart p.state := by
  unfold ppu.display.background.relation.between_dots at h
  revert h
  generalize p.state = st
  cases st <;> simp [AtStart]

/-- The rest of mode 3's relation: the line's half dot the netlist's, two
per dot of ceres's loop from mode 3's start; ceres's PPU in mode 3's
states, at its first dot (`CerStartInv`, the half dot `163`) or between
two (`CerInv`); the line and OAM's X and Y as in the scan; the netlist's scan ended,
its record of the last sprite scanned the last, short of mode 3's longest
(`873`, `dmg-lines-not-cut`). -/
def M3F (n : NetLine) (c : CerFull) : Prop :=
  c.mh = n.h ∧ m3State c.ppu.pace.state = true ∧ line_of c.ppu = ok n.line ∧
    n.line.ly < 144#u8 ∧
    n.h.val = 2 * ((slept c.loop).cfl.val - (slept c.loop).wait.val) - 13 ∧
    (AtStart (slept c.loop).state → CerStartInv (toLine c)) ∧
    (¬ AtStart (slept c.loop).state → CerInv (toLine c)) ∧
    OamCopy c.ppu n ∧ ppu.display.objects.relation.scan_ended n.side.scan = ok true ∧
    163 ≤ n.h.val ∧ n.h.val ≤ 873 ∧ n.side.scanned = 39#u8

/-- Ceres's state after a dot of mode 3: its line's (`afterC`), the rest
of ceres's line as `cerMode3` puts it back. -/
def afterM (c : CerFull) (p : Bool) (t : Mode3Loop) (c' : CerFull) : Prop :=
  ∃ l, c' = cerMode3.put c l ∧ afterC cerMode3 c p t c'

/-- The rest of HBlank's relation: ceres's PPU at HBlank's glue, its line's
clock (`lineClock`: on line 0 after the LCD is turned on, the clock less
its lead up to the line end's resync) a half dot behind the netlist's, its LY the netlist's but one more once
`NextLine` ran (from `898`), its objects' height the netlist's; short of
line 143; OAM's X and Y as in the scan; the netlist's record of the last sprite
scanned the last. -/
def HBlankG (n : NetLine) (c : CerFull) : Prop :=
  c.mh = n.h ∧ hblank_at c.ppu = ok true ∧ ceres_core.glue.lineClock c.ppu = n.h.val - 1 ∧
    n.line.ly < 143#u8 ∧
    (∃ L, line_of c.ppu = ok L ∧ L.tall = n.line.tall ∧
      L.ly.val = n.line.ly.val + (if 898 ≤ ceres_core.glue.lineClock c.ppu then 1 else 0)) ∧
    OamCopy c.ppu n ∧ n.side.scanned = 39#u8

/-- The rest of VBlank's relation, from line 143's mode 3 end to line 153's
end: ceres's PPU at VBlank's glue, or, past line 153's `FrameEnd` (from
`899`), at line 0's start as HBlank's glue has it; its clock a half dot
behind the netlist's, around the line's end; its line the netlist's, but
the next once its step ran (from `899`); OAM's X and Y as in the scan; the
netlist's record of the last sprite scanned the last. -/
def VBlankG (n : NetLine) (c : CerFull) : Prop :=
  c.mh = n.h ∧
    (ppu.display.glue.vblank.vblank_at c.ppu = ok true ∨
      (n.line.ly.val = 153 ∧ 899 ≤ n.h.val ∧ hblank_at c.ppu = ok true)) ∧
    ceres_core.glue.lineClock c.ppu = (n.h.val - 1) % 912 ∧
    (∃ L, line_of c.ppu = ok L ∧ L.tall = n.line.tall ∧
      L.ly = if 899 ≤ n.h.val then nextLy n.line.ly else n.line.ly) ∧
    OamCopy c.ppu n ∧ n.side.scanned = 39#u8

/-- The line's relation, by phase. -/
def RL : Phase → NetLine → CerFull → Prop
  | .scan, n, c => ceres_core.scan.ScanRelY n.oamY n.line (scanSide n) (c.model, c.mh) ∧
      (FlagsAt (scanSide n) ∧ n.line.ly < 144#u8) ∧ PipeAt (pipeOf n, (scanSide n).2) ∧
      StoreAt n.oamX (scanSide n) (pipeOf n) (oddOf n) ∧ ScanF n c
  | .start, n, c => (AtStart (slept c.loop).state ∧ Ready n.pipe c.loop) ∧
      (ScanIdle (fedOf n).2 ∧ (fedOf n).2.2.2.val ≤ 167) ∧ M3F n c
  | .mode3, n, c => Related c.lag (fedOf n).1 c.loop ∧ ScanIdle (fedOf n).2 ∧ M3F n c
  | .hblank, n, c => HRest (idleOf n).2.2 ∧ ScanIdle ((idleOf n).1, (idleOf n).2.1) ∧ HBlankG n c
  | .vblank, n, c => HRest (idleOf n).2.2 ∧ VIdle ((idleOf n).1, (idleOf n).2.1) ∧ VBlankG n c
  | .off, _, _ => False
  | .first, _, _ => False

/-- Related dot inputs: the same mixer's SCX. -/
def RDI (i : LineIn) (j : U8) : Prop := i.2.2 = j

/-- Mode 3's dot input from ceres's line. -/
noncomputable def inC (c : CerFull) (j : U8) : ceres_core.mode3.CerIn :=
  cerIn (toLine c) (dotIn j)

/-- The line's known differences, mode 3's: the guards' (the first dot's holds
a start the two sides are not ready for, `start_before`), the lead-in not
matching the mixer's SCX, `CerK`. -/
-- @difference
def KDot (n : NetLine) (c : CerFull) (i : LineIn) (j : U8) (S : StartDiff := FedStartK) :
    Prop :=
  (RL .start n c ∧ S (fedOf n) c.loop (fedIn n i) (inC c j)) ∨
  (cerMode3.M3 c ∧ ¬ AtStart (slept c.loop).state ∧ FedK c.lag (fedOf n) c.loop (fedIn n i) (inC c j)) ∨
  (cerMode3.M3 c ∧
    (ppu.display.background.relation.window.lead_in_matches c.loop j = ok false ∨
      CerK (toLine c) (dotIn j)))

/-! ### The scan -/

/-- Two lines with the same LY and objects' height are the same. -/
theorem line_eq_of {L L' : Line} (ht : L'.tall = L.tall) (hl : L'.ly.val = L.ly.val) : L' = L := by
  obtain ⟨ly, tall⟩ := L
  obtain ⟨ly', tall'⟩ := L'
  simp only at ht hl
  subst ht
  rw [UScalar.eq_of_val_eq hl]

/-! ### The model's reads -/

/-- At a dot it does not read, the scan's model's dot keeps the model. -/
theorem model_dot_no_read {p : ppu.Ppu} {c c' : CeresSide} {h : I32}
    (hr : -7 ≤ h.val ∧ h.val ≤ 161) (hn : ceres_core.scan.reads h = false)
    (hm : ppu.display.glue.scan.model_dot p c h = ok c') : c' = c := by
  unfold ppu.display.glue.scan.model_dot at hm
  obtain ⟨i, hi, hm⟩ := bind_eq_ok hm
  obtain ⟨i1, hi1, hm⟩ := bind_eq_ok hm
  have vi := ceres_core.mode3.i32_add_val hi
  obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists (IScalar.rem_spec i (y := 4#i32) (by simp))
  rw [hi1] at hz
  obtain rfl := Result.ok_injective hz
  simp only [show ((4#i32 : I32).val) = 4 from rfl] at hzv vi
  have hc : ¬ (i1 = 1#i32 ∧ h ≤ 153#i32) := by
    rintro ⟨h1, h2⟩
    have e1 := congrArg IScalar.val h1
    simp only [show ((1#i32 : I32).val) = 1 from rfl] at e1
    have hle : h.val ≤ 153 := by scalar_tac
    simp only [ceres_core.scan.reads, decide_eq_false_iff_not, not_and, not_le] at hn
    by_cases hneg : 0 ≤ i.val
    · rw [Int.tmod_eq_emod_of_nonneg hneg] at hzv
      have := hn (by omega)
      omega
    · have : i.val = -3 ∨ i.val = -2 ∨ i.val = -1 := by omega
      rcases this with e | e | e <;> rw [e] at hzv <;> rw [hzv] at e1 <;> simp at e1
  have hdf : (decide (i1 = 1#i32) && decide (h ≤ 153#i32)) = false := by
    simpa [Bool.and_eq_true] using hc
  simp only [hdf, Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hm
  exact hm.symm

/-- The glue's test of a read dot (`h + 4` is 1 mod 4, up to `153`) is
the scan's (`reads`). -/
theorem read_cond {h i i1 : I32} (hr : -7 ≤ h.val ∧ h.val ≤ 161) (hi : h + 4#i32 = ok i)
    (hi1 : i % 4#i32 = ok i1) : (i1 = 1#i32 ∧ h ≤ 153#i32) ↔ ceres_core.scan.reads h = true := by
  have vi := ceres_core.mode3.i32_add_val hi
  obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists (IScalar.rem_spec i (y := 4#i32) (by simp))
  rw [hi1] at hz
  obtain rfl := Result.ok_injective hz
  simp only [show ((4#i32 : I32).val) = 4 from rfl] at hzv vi
  simp only [ceres_core.scan.reads, decide_eq_true_eq]
  constructor
  · rintro ⟨h1, h2⟩
    have e1 := congrArg IScalar.val h1
    simp only [show ((1#i32 : I32).val) = 1 from rfl] at e1
    have hle : h.val ≤ 153 := by scalar_tac
    by_cases hneg : 0 ≤ i.val
    · rw [Int.tmod_eq_emod_of_nonneg hneg] at hzv
      omega
    · have : i.val = -3 ∨ i.val = -2 ∨ i.val = -1 := by omega
      rcases this with e | e | e <;> rw [e] at hzv <;> rw [hzv] at e1 <;> simp at e1
  · rintro ⟨h1, h2, h3⟩
    refine ⟨IScalar.eq_of_val_eq ?_, by scalar_tac⟩
    rw [hzv, vi, Int.tmod_eq_emod_of_nonneg (by omega)]
    simp only [show ((1#i32 : I32).val) = 1 from rfl]
    omega

/-- Off a read dot, the ghost of the latched X is kept. -/
theorem ghost_dot_no_read {p : ppu.Ppu} {c : CeresSide} {gx : Std.Array U8 40#usize} {h : I32}
    (hr : -7 ≤ h.val ∧ h.val ≤ 161) (hn : ceres_core.scan.reads h = false) :
    ppu.display.glue.scan.ghost_dot p c gx h = ok gx := by
  unfold ppu.display.glue.scan.ghost_dot
  obtain ⟨i, hi, -⟩ := ceres_core.scan.i32_add (x := h) (y := 4#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨i1, hi1, -⟩ := ceres_core.scan.spec_ok_exists (IScalar.rem_spec i (y := 4#i32) (by simp))
  have hc := (read_cond hr hi hi1).not.mpr (by simp [hn])
  have hdf : (decide (i1 = 1#i32) && decide (h ≤ 153#i32)) = false := by
    simpa [Bool.and_eq_true] using hc
  simp only [hi, hi1, bind_ok, hdf, Bool.false_and, Bool.false_eq_true, ↓reduceIte]

/-- At a read dot, no OAM DMA hiding OAM, the ghost takes the X the search
reads for the sprite the model reads. -/
theorem ghost_dot_read {p : ppu.Ppu} {c : CeresSide} {gx : Std.Array U8 40#usize} {h : I32} {x : U8}
    (hr : -7 ≤ h.val ∧ h.val ≤ 161) (hy : ceres_core.scan.reads h = true) (hc : c.read.val < 40)
    (hd : ppu.display.objects.PpuCore.dma_hides_object_search p.core = ok false)
    (hx : ppu.display.glue.scan.search_x p = ok x) :
    ∃ gx', ppu.display.glue.scan.ghost_dot p c gx h = ok gx' ∧
      gx'.val = gx.val.set c.read.val x := by
  unfold ppu.display.glue.scan.ghost_dot
  obtain ⟨i, hi, -⟩ := ceres_core.scan.i32_add (x := h) (y := 4#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨i1, hi1, -⟩ := ceres_core.scan.spec_ok_exists (IScalar.rem_spec i (y := 4#i32) (by simp))
  obtain ⟨h1, h2⟩ := (read_cond hr hi hi1).mpr hy
  have hc' : c.read < ppu.oam.Oam.OBJECTS := by
    simp only [ppu.oam.Oam.OBJECTS]
    scalar_tac
  obtain ⟨j, hj, hjv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.cast_inBounds_spec .Usize c.read (by scalar_tac))
  obtain ⟨gx', hu, hgx⟩ := ceres_core.scan.spec_ok_exists
    (Std.Array.update_spec gx j x (by simp; scalar_tac))
  refine ⟨gx', ?_, ?_⟩
  · simp [hi, hi1, h1, h2, hc', ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hd, hx, hj, hu]
  · rw [hgx, Std.Array.set_val_eq]
    congr 1

/-- The model's read counts the sprite read. -/
theorem ceres_read_read {c m : CeresSide} {L : Line} {y : U8}
    (h : ppu.display.objects.relation.ceres_read c L y = ok m) : m.read.val = c.read.val + 1 := by
  unfold ppu.display.objects.relation.ceres_read at h
  unbind h
  obtain ⟨-, -, -, -, -, -, -, -, -, r, hr, rfl⟩ := h
  exact ceres_core.mode3.u8_add_val hr

/-- In the scan's relation, ceres's model reading a Y other than the
netlist's is a known difference only at the dots the model reads: at the
others, its dot on any Ys is its own. -/
theorem scan_yk_reads {n : NetLine} {c : CerFull} (hr : RL .scan n c) {m}
    (hm : cerModel c = ok m)
    (hne : ceres_core.scan.cerScan (lineOr c.ppu) (c.model, c.mh) (scanYs n) ≠
      ok ((), (m, nextHOr c.mh))) :
    ceres_core.scan.reads c.mh = true := by
  obtain ⟨hs, -⟩ := hr
  have hmh : n.h = c.mh := hs.1
  have hrange := ceres_core.rest.scan_rel_range hs.rel
  simp only [scanSide] at hrange
  rw [hmh] at hrange
  by_contra hnr
  simp only [Bool.not_eq_true] at hnr
  apply hne
  have hm' : m = c.model := by
    unfold cerModel at hm
    split at hm
    · obtain ⟨⟨_, p1, _⟩, -, hm⟩ := bind_eq_ok hm
      exact model_dot_no_read hrange hnr hm
    · exact model_dot_no_read hrange hnr hm
  subst hm'
  obtain ⟨h2, hh2, hv⟩ := ceres_core.scan.i32_add (x := c.mh) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hn2 : nextHOr c.mh = h2 :=
    IScalar.eq_of_val_eq (by rw [nextHOr_val (by omega) (by omega)]; simpa using hv.symm)
  unfold ceres_core.scan.cerScan
  simp [hnr, hh2, hn2]

/-- What Kani's `glue_scan_model_reads` proves, beside any OAM DMA, and
`glue_scan_ghost_starts`: the ghost of the latched X at the scan's first
dot. -/
-- @kani ppu::display::glue::proofs::glue_scan_model_reads
-- @kani ppu::display::glue::proofs::glue_scan_ghost_starts
def KaniModelReads : Prop :=
  (∀ p c h ints dma, ppu.display.glue.scan.model_reads_oam p c h ints dma = ok true) ∧
    ∀ p, ppu.display.glue.scan.ghost_starts p = ok true

/-- The PPU the scan's model reads at a dot: after the dot's first unit,
or, at the scan's last read (`153`) and after, at the dot's start. -/
noncomputable def modelPpu (c : CerFull) : Result ppu.Ppu :=
  if c.mh.val ≤ 151 then do
    let (_, p1, _) ← ppu.display.Ppu.unit_start c.ppu noInts
    ok p1
  else ok c.ppu

/-- From a dot's start in the scan, the PPU the model reads is in the
scan's frame. -/
-- @assumes glue-memories-through-hooks
theorem modelPpu_frame (kSG : KaniScanGlue) {c : CerFull}
    (hs : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true) :
    ∃ q, modelPpu c = ok q ∧ ppu.display.glue.scan.frame_ok q = ok true ∧
      (c.mh.val ≤ 151 → ∃ i1, ppu.display.Ppu.unit_start c.ppu noInts = ok (true, q, i1)) ∧
      (¬ c.mh.val ≤ 151 → q = c.ppu) := by
  unfold modelPpu
  by_cases h151 : c.mh.val ≤ 151
  · obtain ⟨p1, i1, hu, hf⟩ := start_frame kSG (scan_next hs h151) noInts
    exact ⟨p1, by simp [h151, hu], hf, fun _ => ⟨i1, hu⟩, fun h => absurd h151 h⟩
  · exact ⟨c.ppu, by simp [h151], scan_at_frame hs, fun h => absurd h h151, fun _ => rfl⟩

/-- At a read dot of the scan, ceres's model's dot (`cerModel`) reads OAM's Y
of sprite `(h + 3) / 4` as OAM held it at the dot's start, on the line the
PPU draws, and the search reads its X there (`search_x`, which the ghost
of the latched X takes, `ghost_dot`), no OAM DMA hiding OAM. -/
-- @assumes glue-memories-through-hooks
theorem cer_model_reads (k : KaniModelReads) (kSG : KaniScanGlue) {c : CerFull} {m : CeresSide}
    (hs : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true)
    (hrd : ceres_core.scan.reads c.mh = true) (hm : cerModel c = ok m) :
    ∃ y x L q, ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ =
      ok y ∧
      ppu.display.glue.oam_byte c.ppu ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)⟩ =
        ok x ∧
      line_of c.ppu = ok L ∧ ppu.display.objects.relation.ceres_read c.model L y = ok m ∧
      modelPpu c = ok q ∧ ppu.display.glue.scan.search_x q = ok x ∧
      ppu.display.objects.PpuCore.dma_hides_object_search q.core = ok false ∧
      (c.model.read.val : Int) = (c.mh.val + 3) / 4 := by
  obtain ⟨q, hq, hfq, hq1, hq2⟩ := modelPpu_frame kSG hs
  have hid := frame_hides_not hfq
  have hf0 := scan_at_frame hs
  simp only [ceres_core.scan.reads, decide_eq_true_eq] at hrd
  obtain ⟨hmod, hlo, hhi⟩ := hrd
  obtain ⟨i, hi, hiv⟩ := ceres_core.scan.i32_add (x := c.mh) (y := 4#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨i1, hi1, hi1v⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.rem_spec i (y := 4#i32) (by simp))
  have hone : i1 = 1#i32 := by
    apply IScalar.eq_of_val_eq
    rw [hi1v]
    simp only [show ((4#i32 : I32)).val = 4 from rfl] at hiv ⊢
    rw [hiv, Int.tmod_eq_emod_of_nonneg (by omega)]
    simp only [show ((1#i32 : I32)).val = 1 from rfl]
    omega
  have h0 := k.1 c.ppu c.model c.mh noInts (seenDma c.ppu)
  unfold ppu.display.glue.scan.model_reads_oam at h0
  simp only [hs, frame_in_oam hf0, Bool.not_true, Bool.or_self, Bool.false_eq_true, ↓reduceIte,
    bind_ok, hi, hi1, hone, bne_self_eq_false] at h0
  have hP : (if c.mh ≤ 151#i32 then (do
      let (_, dmg2, _) ← ppu.display.Ppu.unit_start c.ppu noInts
      ok dmg2) else ok c.ppu) = ok q := by
    unfold modelPpu at hq
    by_cases h151 : c.mh.val ≤ 151
    · have h151' : c.mh ≤ 151#i32 := by scalar_tac
      simp only [h151, h151', ↓reduceIte] at hq ⊢
      exact hq
    · have h151' : ¬ c.mh ≤ 151#i32 := by scalar_tac
      simp only [h151, h151', ↓reduceIte] at hq ⊢
      exact hq
  have hw : (seenDma c.ppu).phase = .Idle := (frame_ok_dma hf0).2.1
  simp only [decide_true, Bool.not_true, Bool.false_eq_true, ↓reduceIte, not_true_eq_false,
    decide_false] at h0
  unbind h0 [put_dma_eq, putDma_seen, hP, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hid, hw,
    memory.dma.DmaPhase.written]
  obtain ⟨i2, hi2, i3, hi3, i4, hi4, i5, hi5, y, hy, i5x, hi5x, x, hx, line, hline, i6, hi6,
    e, he, iy, hiy, ry, hry, ix, hix, rx, hrx, after, haft, r9, hr9, r10, hr10, hrd',
    hly, htall, hrdx⟩ := h0
  simp only [Bool.false_or, Bool.and_eq_true, decide_eq_true_eq] at hrd' hly htall hrdx
  obtain ⟨rfl, rfl⟩ := hrd'
  -- The byte's index, `(h + 3) / 4` four times.
  have v2 := ceres_core.mode3.i32_add_val hi2
  simp only [show ((3#i32 : I32)).val = 3 from rfl] at v2
  obtain ⟨z3, hz3, hz3v⟩ := IScalar.div_spec (x := i2) (y := 4#i32) (by simp) (by simp)
  rw [hi3] at hz3
  obtain rfl := Result.ok_injective hz3
  have v3 : i3.val = (c.mh.val + 3) / 4 := by
    rw [hz3v, v2, Int.tdiv_eq_ediv_of_nonneg (by omega)]
    rfl
  obtain ⟨z4, hz4, hz4v⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.hcast_inBounds_spec .U8 i3 (by constructor <;> scalar_tac))
  rw [hi4] at hz4
  obtain rfl := Result.ok_injective hz4
  obtain ⟨z5, hz5, hz5v⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.mul_spec (x := i4) (y := 4#u8) (by scalar_tac))
  rw [hi5] at hz5
  obtain rfl := Result.ok_injective hz5
  have h4 : (i4.val : Int) = (c.mh.val + 3) / 4 := by rw [hz4v, v3]
  have hlt : 4 * ((c.mh.val + 3) / 4).toNat + 1 < 256 := by omega
  simp only [show ((4#u8 : U8)).val = 4 from rfl] at hz5v
  have hidx : i5 = ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)⟩ := by
    apply UScalar.eq_of_val_eq
    rw [hz5v]
    show i4.val * 4 = (BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat)).toNat
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt (by omega)]
    omega
  have hidx1 : i5x = ⟨BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)⟩ := by
    have := ceres_core.mode3.u8_add_val hi5x
    apply UScalar.eq_of_val_eq
    rw [this, hz5v]
    show i4.val * 4 + 1 = (BitVec.ofNat 8 (4 * ((c.mh.val + 3) / 4).toNat + 1)).toNat
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt hlt]
    omega
  have hL : after = line := by
    obtain ⟨_, _⟩ := after
    obtain ⟨_, _⟩ := line
    simp_all
  subst hL
  refine ⟨ry, rx, after, q, hidx ▸ hy, hidx1 ▸ hx, hline, ?_, hq, ?_, hid, ?_⟩
  rotate_right
  · rw [hi3] at hr10
    obtain rfl := Result.ok_injective hr10
    subst hrdx
    simp only [lift, Result.ok.injEq] at hr9
    rw [← v3, ← hr9]
    rw [UScalar.hcast_val_eq]
    have hr : c.model.read.val < 256 := c.model.read.hBounds
    simp only [IScalarTy.numBits]
    rw [Int.bmod_def]
    split <;> omega
  · -- `cerModel`'s read is the claim's.
    have hmq : ppu.display.glue.scan.model_dot q c.model c.mh = ok m := by
      unfold cerModel at hm
      by_cases h151 : c.mh.val ≤ 151
      · obtain ⟨i1', hu⟩ := hq1 h151
        simpa [h151, hu] using hm
      · rw [hq2 h151]
        simpa [h151] using hm
    rw [← hmq]
    unfold ppu.display.glue.scan.model_dot
    have h153 : c.mh ≤ 153#i32 := by scalar_tac
    have hql : line_of q = ok after := haft
    simp only [hi, hi1, hone, bind_ok, h153, decide_true, Bool.and_self, ↓reduceIte,
      ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hi6, he, hiy, hry, hql, hid,
      ceres_read_dma_false]
  · unfold ppu.display.glue.scan.search_x
    simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, hi6, he, hix, hrx, bind_ok]

/-- In the scan's relation, ceres's model's dot on the line's Ys is ceres's
own: at the dots the model reads, it reads OAM's Y of the search's sprite
(`cer_model_reads`), which the line's copy of OAM holds (`OamCopy`); at the
others it reads nothing (`scan_yk_reads`). -/
-- @assumes glue-memories-through-hooks
theorem scan_model_eq (kMR : KaniModelReads) (kSG : KaniScanGlue) {n : NetLine} {c : CerFull} {t m}
    (hr : RL .scan n c) (hm : cerModel c = ok m)
    (hc : ceres_core.scan.cerScan (lineOr c.ppu) (c.model, c.mh) (scanYs n) = ok ((), t)) :
    t = (m, nextHOr c.mh) := by
  by_cases ht : t = (m, nextHOr c.mh)
  · exact ht
  exfalso
  have hrd := scan_yk_reads hr hm (fun e => ht (by
    rw [hc] at e
    exact (Prod.mk.inj (Result.ok_injective e)).2))
  obtain ⟨hs, -, -, -, hL, -, ⟨hp, -⟩, hox⟩ := hr
  have hmh : n.h = c.mh := hs.1
  have hrd' := hrd
  simp only [ceres_core.scan.reads, decide_eq_true_eq] at hrd'
  obtain ⟨hmod, hlo, hhi⟩ := hrd'
  have hsa : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true := by
    rcases hp with ⟨h7, -⟩ | ⟨h5, -⟩ | ⟨-, -, h⟩ | ⟨h153, -, h⟩ | ⟨h163, -⟩
    · omega
    · omega
    · exact h
    · have e : c.mh = 153#i32 := IScalar.eq_of_val_eq (by simp; omega)
      rw [e] at h ⊢
      unfold ppu.display.glue.scan.tail_from at h
      simpa using h
    · omega
  obtain ⟨y, -, L, -, hy, -, hLl, hcr, -⟩ := cer_model_reads kMR kSG hsa hrd hm
  have hk : ((c.mh.val + 3) / 4).toNat < 40 := by omega
  have hyx := hox.1.2 _ hk
  rw [hy, Result.ok.injEq] at hyx
  have hsp : ceres_core.oam_ys.spriteOf n.h.val = ((c.mh.val + 3) / 4).toNat := by
    unfold ceres_core.oam_ys.spriteOf
    rw [hmh]
    split
    · omega
    · omega
  have hye : (scanYs n).1 = y := by
    simp only [scanYs, ysOf, ceres_core.oam_ys.yAt, hsp]
    exact hyx.symm
  unfold ceres_core.scan.cerScan at hc
  simp only [hrd, ↓reduceIte, lineOr_eq hLl, hye, hcr, bind_ok] at hc
  obtain ⟨h2, hh2, hc⟩ := bind_eq_ok hc
  simp only [Result.ok.injEq, Prod.mk.injEq, true_and] at hc
  have hv2 := ceres_core.mode3.i32_add_val hh2
  apply ht
  rw [← hc, nextHOr_of hh2 (by simp at hv2; omega)]

/-- The ghost over a dot of the scan: off a read kept, the model's read
none; at a read, the sprite read's X OAM's (`cer_model_reads`), which the
ghost takes (`ghost_dot_read`), and the model's read one more. -/
-- @assumes glue-memories-through-hooks
theorem ghost_step (kMR : KaniModelReads) (kSG : KaniScanGlue) {c : CerFull} {m q p'}
    (hr : -3 ≤ c.mh.val ∧ c.mh.val ≤ 161) (hg : GhostOam c.ppu c.model)
    (hm : cerModel c = ok m) (hq : modelPpu c = ok q) (hmd : ppu.display.glue.scan.model_dot q c.model c.mh = ok m)
    (hsa : ceres_core.scan.reads c.mh = true →
      ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true)
    (hok : OamKept c.ppu p')
    (hstep : ∀ gx, ppu.display.glue.scan.ghost_at c.ppu c.model gx = ok true →
      ∃ gx', ppu.display.glue.scan.ghost_dot q c.model gx c.mh = ok gx' ∧
        ppu.display.glue.scan.ghost_at p' m gx' = ok true) :
    GhostOam p' m := by
  obtain ⟨gx, hga, hgo⟩ := hg
  obtain ⟨gx', hd, hga'⟩ := hstep gx hga
  refine ⟨gx', hga', ?_⟩
  have hr' : -7 ≤ c.mh.val ∧ c.mh.val ≤ 161 := ⟨by omega, hr.2⟩
  cases hrd : ceres_core.scan.reads c.mh
  · rw [ghost_dot_no_read hr' hrd] at hd
    obtain rfl := Result.ok_injective hd
    obtain rfl := model_dot_no_read hr' hrd hmd
    intro k hk h40
    rw [(hok _).1]
    exact hgo k hk h40
  · obtain ⟨y, x, L, q', hy, hx, hL, hcr, hq', hsx, hid, hrv⟩ :=
      cer_model_reads kMR kSG (hsa hrd) hrd hm
    rw [hq] at hq'
    obtain rfl := Result.ok_injective hq'
    have hrd' := hrd
    simp only [ceres_core.scan.reads, decide_eq_true_eq] at hrd'
    have h40 : c.model.read.val < 40 := by omega
    obtain ⟨g2, hd2, hg2⟩ := ghost_dot_read hr' hrd h40 hid hsx
    rw [hd2] at hd
    obtain rfl := Result.ok_injective hd
    have hmr := ceres_read_read hcr
    have hlen : gx.val.length = 40 := by simp
    intro k hk hk40
    rw [(hok _).1, hg2]
    by_cases hke : k = c.model.read.val
    · subst hke
      have e : ((c.mh.val + 3) / 4).toNat = c.model.read.val := by omega
      rw [e] at hx
      rw [hx]
      simp [hlen, h40]
    · rw [hgo k (by omega) hk40]
      simp [List.getElem?_set, Ne.symm hke]

/-- The ghost at the scan's first read dot, `-3`: no sprite read yet
(Kani's `glue_scan_ghost_starts`). -/
theorem ghost_starts_at (kMR : KaniModelReads) {p : ppu.Ppu}
    (hsa : ppu.display.glue.scan.scan_at p (modelStart p) (-3)#i32 = ok true) :
    GhostOam p (modelStart p) := by
  have h := kMR.2 p
  unfold ppu.display.glue.scan.ghost_starts at h
  rw [model_start_eq] at h
  simp only [hsa, bind_ok, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  simp only [Bool.not_true, Bool.false_or, Result.ok.injEq] at h
  subst h
  refine ⟨_, hb, fun k hk _ => ?_⟩
  simp [modelStart] at hk

/-- `ScanInLine`'s `hC`, ceres's side: from the scan's relation, where
ceres's model's dot on the netlist's Ys gives `t`, the line's dot draws
nothing into a state `afterS` relates to it, or is the line's known
difference. -/
-- @assumes glue-memories-through-hooks
theorem scan_hC (kMR : KaniModelReads) (kH : KaniHBlank) (kSG : KaniScanGlue)
    (kST : ceres_core.glue.KaniScanTail)
    {n : NetLine} {c : CerFull} {i : LineIn} (j : U8) {t} (hr : RL .scan n c)
    (hc : ceres_core.scan.cerScan (lineOr c.ppu) (c.model, c.mh) (scanYs n) = ok ((), t)) :
    KDot n c i j ∨ ∃ c', cerFullDot c j = ok (false, c') ∧ afterS c t c' := by
  have hr0 := hr
  obtain ⟨hs, -, -, -, -, -, ⟨hp, hg⟩, -⟩ := hr
  have hmh : n.h = c.mh := hs.1
  have hrange := ceres_core.rest.scan_rel_range hs.rel
  have hodd := scan_rel_odd hs.rel
  simp only [scanSide] at hrange hodd
  rw [hmh] at hrange hodd
  rcases hp with ⟨h7, hb, htm, hmd⟩ | ⟨h5, hb, htm, hmd⟩ | ⟨hlo, hhi, hsa⟩ | ⟨hlo, hhi, htf⟩ |
    ⟨h163, -⟩
  · -- The line's first dot: HBlank's glue, the search's first wait next.
    obtain ⟨p', ints', -, hmodel, hdot, hcase, htk, hlat, hok, L, L', e, e', hL, hL', he, -, htall,
      hlv⟩ := cer_scan_lead kH j (Or.inl h7) hb
    obtain rfl := scan_model_eq kMR kSG hr0 hmodel hc
    have hf := hblank_facts hb
    have hst : c.ppu.pace.state ≠ .OamScanObject := fun e => by have := hf.2.2.1.2 e; omega
    have he0 : e = false := by
      cases e
      · rfl
      · have := hf.2.2.2.1 he; omega
    subst he0
    have hn := nextHOr_val (h := c.mh) (by omega) (by omega)
    refine Or.inr ⟨_, hdot, rfl, rfl, ?_, hok, ?_, ?ghost⟩
    case ghost => intro h; simp only at h; omega
    · rw [hL', hL, line_eq_of htall (by simpa using hlv)]
    · rcases hcase with ⟨hs', -⟩ | ⟨-, hb'⟩
      · exact absurd hs' hst
      refine Or.inr (Or.inl ⟨by simp only; omega, hb', ?_, ?_⟩)
      · have := htk (by omega) (by omega); simp only; omega
      · simp only; rw [hmd, modelStart_latch hlat]
  · -- The search's first wait: HBlank's glue, the scan's first read next.
    obtain ⟨p', ints', -, hmodel, hdot, hcase, htk, hlat, hok, L, L', e, e', hL, hL', he, -, htall,
      hlv⟩ := cer_scan_lead kH j (Or.inr h5) hb
    obtain rfl := scan_model_eq kMR kSG hr0 hmodel hc
    have hf := hblank_facts hb
    have hst : c.ppu.pace.state = .OamScanObject := hf.2.2.1.1 htm
    have he0 : e = false := by
      cases e
      · rfl
      · have := hf.2.2.2.1 he; omega
    subst he0
    have hn := nextHOr_val (h := c.mh) (by omega) (by omega)
    refine Or.inr ⟨_, hdot, rfl, rfl, ?_, hok, ?_, ?ghost⟩
    case ghost =>
      intro _
      rcases hcase with ⟨-, hsa⟩ | ⟨hs', -⟩
      · simp only
        rw [hmd, ← modelStart_latch hlat]
        exact ghost_starts_at kMR hsa
      · exact absurd hst hs'
    · rw [hL', hL, line_eq_of htall (by simpa using hlv)]
    · rcases hcase with ⟨-, hsa⟩ | ⟨hs', -⟩
      · have e3 : nextHOr c.mh = (-3)#i32 := IScalar.eq_of_val_eq (by rw [hn, h5]; rfl)
        refine Or.inr (Or.inr (Or.inl ⟨by simp only; omega, by simp only; omega, ?_⟩))
        simp only
        rw [e3, hmd, ← modelStart_latch hlat]
        exact hsa
      · exact absurd hst hs'
  · -- The scan's reads.
    obtain ⟨m, p', ints', hmodel, -, hdot, hsa', hl', hok', p1, i1, hu, hmd1, -, -, hgst⟩ :=
      cer_scan_mid kSG j ⟨hlo, hhi⟩ hsa
    obtain rfl := scan_model_eq kMR kSG hr0 hmodel hc
    have hn := nextHOr_val (h := c.mh) (by omega) (by omega)
    refine Or.inr ⟨_, hdot, rfl, rfl, hl', hok', ?_, ?ghost⟩
    case ghost =>
      intro _
      have hq : modelPpu c = ok p1 := by
        unfold modelPpu
        simp [show c.mh.val ≤ 151 by omega, hu]
      exact ghost_step kMR kSG ⟨hlo, by omega⟩ (hg hlo) hmodel hq hmd1 (fun _ => hsa) hok' hgst
    by_cases h151 : c.mh.val ≤ 149
    · exact Or.inr (Or.inr (Or.inl ⟨by simp only; omega, by simp only; omega, hsa'⟩))
    · exact Or.inr (Or.inr (Or.inr (Or.inl ⟨by simp only; omega, by simp only; omega,
        tail_from_153 (by simp only; omega) hsa'⟩)))
  · -- The scan's tail.
    obtain ⟨m, p', ints', hmodel, hmd, -, hdot, hcase, hl', hok', hgst⟩ :=
      cer_scan_tail kST j ⟨hlo, hhi⟩ htf
    obtain rfl := scan_model_eq kMR kSG hr0 hmodel hc
    have hn := nextHOr_val (h := c.mh) (by omega) (by omega)
    refine Or.inr ⟨_, hdot, rfl, rfl, hl', hok', ?_, ?ghost⟩
    case ghost =>
      intro _
      have hq : modelPpu c = ok c.ppu := by
        unfold modelPpu
        simp [show ¬ c.mh.val ≤ 151 by omega]
      refine ghost_step kMR kSG ⟨by omega, hhi⟩ (hg (by omega)) hmodel hq hmd (fun hrd => ?_) hok'
        hgst
      have h153 : c.mh.val = 153 := by
        simp only [ceres_core.scan.reads, decide_eq_true_eq] at hrd
        omega
      have e : c.mh = 153#i32 := IScalar.eq_of_val_eq (by simp; omega)
      rw [e] at htf ⊢
      unfold ppu.display.glue.scan.tail_from at htf
      simpa using htf
    rcases hcase with ⟨h161e, hm3⟩ | ⟨h161, hta⟩
    · have h161 : c.mh.val = 161 := by rw [h161e]; rfl
      obtain ⟨l, hl, -⟩ := mode3_start_inv (vram := c.vram) hm3
      exact Or.inr (Or.inr (Or.inr (Or.inr ⟨by simp only; omega, hm3,
        by simp only; rw [loopOr_eq hl]; exact hl, rfl⟩)))
    · have hne : c.mh.val ≠ 161 := fun e => h161 (IScalar.eq_of_val_eq (by rw [e]; rfl))
      exact Or.inr (Or.inr (Or.inr (Or.inl ⟨by simp only; omega, by simp only; omega,
        tail_from_at (by simp only; omega) (by simp only; omega) hta⟩)))
  · omega

/-- `ScanInLine`'s `hEnd`: once the scan's last edge has run, the line is
at mode 3's start. -/
theorem scan_hEnd (kL : ceres_core.mode3.KaniStartLoopReady)
    (kS : ceres_core.mode3.KaniStartReady) (kTail : ceres_core.scan.KaniScanTail)
    {n : NetLine} {c : CerFull} {s t p o c'}
    (hf : ScanF n c) (ha : afterS c t c') (he : ceres_core.scan.ScanEnd n.line s t)
    (hse : ppu.display.objects.relation.scan_ended s.1.scan = ok true)
    (hbs : ∃ q, ppu.display.background.relation.pipeline.before_start p = ok q ∧
      ceres_netlist.render_edge.NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq p q = ok true)
    (hpp : PipeAt (p, s.2)) (hst : StoreAt n.oamX s p o) :
    RL .start (setOdd (setPipe (setScanSide n s) p) o) c' := by
  obtain ⟨hl, hly, -, hox⟩ := hf
  obtain ⟨hmod, hmh, hl', hok, hp', hg'⟩ := ha
  have hst2 : s.2 = t.2 := he.1
  have h163 : s.2.val = 163 := he.2.1
  have hc163 : c'.mh.val = 163 := by rw [hmh, ← hst2]; exact h163
  have hp5 : mode3_start_at c'.ppu c'.model = ok true ∧ loop_of c'.ppu = ok c'.loop ∧
      c'.restarts = 0#u8 := by
    rcases hp' with ⟨h, -⟩ | ⟨h, -⟩ | ⟨-, h, -⟩ | ⟨-, h, -⟩ | ⟨-, h⟩
    · omega
    · omega
    · omega
    · omega
    · exact h
  obtain ⟨hm3, hlp, hr0⟩ := hp5
  obtain ⟨l, hl0, hinv⟩ := mode3_start_inv (vram := c'.vram) hm3
  rw [hlp] at hl0
  obtain rfl := Result.ok_injective hl0
  obtain ⟨hdd, hL, hfd, hcase⟩ := hinv
  obtain ⟨hcfl, hstate⟩ : c'.loop.pace.cfl = 89#i32 ∧ c'.ppu.pace.state = .Mode3Start := by
    rcases hcase with ⟨h1, -, h3⟩ | ⟨-, h, -⟩
    · exact ⟨h1, h3⟩
    · simp at h
  have hw := first_dot_wait hfd
  obtain ⟨hls, hlw, -⟩ := loop_of_sleep hlp
  have hox' := hox.kept hok
  obtain ⟨hp, hpv, hsa⟩ := hst
  have hsc := store_at_scanned hsa (by omega)
  have h162 : hp = 162#i32 := IScalar.eq_of_val_eq (by simp; omega)
  subst h162
  have hready : Ready p c'.loop := by
    obtain ⟨hp', hpv', hpipe⟩ := hpp
    obtain rfl : hp' = 162#i32 := IScalar.eq_of_val_eq (by simp at hpv'; simp; omega)
    obtain ⟨q, hq, he'⟩ := hbs
    have hrd := (mode3_start_read hm3).1
    exact ready_of_scan kL kS hm3 hlp ((hg' (by omega)).at_end hrd hox'.1.1)
      (by rw [hmod]; exact (ceres_core.scan.scan_end_saves kTail he).1) (Or.inl hsa) hpipe hq he'
  have hat : AtStart (slept c'.loop).state := Or.inl (by
    rw [ceres_core.mode3.slept_pace (by rw [hls, hstate]; simp)]; exact hls.trans hstate)
  refine ⟨⟨hat, hready⟩,
    ⟨⟨hse, by simp only [fedOf, setOdd, setPipe, setScanSide]; omega,
      by simp only [fedOf, setOdd, setPipe, setScanSide]; omega,
      by simp only [fedOf, setOdd, setPipe, setScanSide]; omega⟩,
      by simp only [fedOf, setOdd, setPipe, setScanSide]; omega⟩,
    hmh.trans hst2.symm, by rw [hstate]; rfl, hl'.trans hl, hly, ?_,
    fun _ => ⟨hdd, hL, hfd, Or.inl ⟨hcfl, hr0, hstate⟩⟩,
    fun h => absurd hat h,
    hox', hse,
    by simp only [setOdd, setPipe, setScanSide]; omega,
    by simp only [setOdd, setPipe, setScanSide]; omega, hsc⟩
  simp only [setOdd, setPipe, setScanSide]
  rw [ceres_core.mode3.slept_pace (by rw [hls, hstate]; simp), hcfl, hlw, hw]
  simp [h163]

/-- How the line holds the scan's blocks. -/
-- @assumes glue-memories-through-hooks
noncomputable def scanInLine (kH : KaniHBlank) (kSG : KaniScanGlue) (kMR : KaniModelReads)
    (kST : ceres_core.glue.KaniScanTail) (kL : ceres_core.mode3.KaniStartLoopReady)
    (kS : ceres_core.mode3.KaniStartReady) (kTail : ceres_core.scan.KaniScanTail) :
    ScanInLine lineDot cerFullDot RDI (KDot · · · ·) RL where
  lineN n := n.line
  lineC c := lineOr c.ppu
  pn := scanSide
  pc c := (c.model, c.mh)
  setN := setScanSide
  after := afterS
  inN n _ := scanYs n
  out := false
  pp := pipeOf
  setP := setPipe
  freeN := freeOf
  po := oddOf
  setO := setOdd
  oamX n := n.oamX
  oamY n := n.oamY
  F := ScanF
  hGetN _ _ := rfl
  hGetP _ _ := rfl
  hPN _ _ := rfl
  hLP _ _ := rfl
  hFrameP _ _ _ h := h
  hGetO _ _ := rfl
  hON _ _ := rfl
  hOP _ _ := rfl
  hLO _ _ := rfl
  hFrameO _ _ _ h := h
  hXN _ _ := rfl
  hXP _ _ := rfl
  hXO _ _ := rfl
  hYN _ _ := rfl
  hYP _ _ := rfl
  hYO _ _ := rfl
  hIn _ _ := rfl
  hAfter _ _ _ ha := ⟨Prod.ext ha.1 ha.2.1, lineOr_congr ha.2.2.1⟩
  hKeepN _ _ := rfl
  hLine _ _ hf := (lineOr_eq hf.1).symm
  hRS _ _ := Iff.rfl
  hFrame _ _ _ _ _ hf ha :=
    ⟨ha.2.2.1.trans hf.1, hf.2.1, ha.2.2.2.2, hf.2.2.2.kept ha.2.2.2.1⟩
  hN _ _ _ _ hr hl hp := scan_dot_line hr.1.rel hl hp
  hC _ _ _ j _ hr hc := scan_hC kMR kH kSG kST j hr hc
  hEnd _ _ _ _ _ _ _ hf ha he hse hbs hpp hst := scan_hEnd kL kS kTail hf ha he hse hbs hpp hst

/-! ### Mode 3 -/

/-- Between two of its dots, the loop sleeps a dot at least. -/
theorem between_wait {p : ppu.display.Pace}
    (h : ppu.display.background.relation.between_dots p = ok true) : 1 ≤ p.wait.val := by
  unfold ppu.display.background.relation.between_dots at h
  revert h
  generalize p.state = st
  cases st <;> simp <;> intro h <;> first | (rcases h with h | h <;> simp [h]) | simp [h]

/-- Between two dots of mode 3, ceres's PPU is in mode 3's states. -/
theorem inv_m3 {l : CerLine} (h : CerInv l) : m3State l.ppu.pace.state = true := by
  rcases dot_done_rests h.1 with h | h | h
  · rw [h]; rfl
  · unfold ppu.display.glue.rests_in_loop at h
    obtain ⟨b, hb, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    simp only [Result.ok.injEq, Bool.and_eq_true] at h
    rw [(paced_parts (h.1 ▸ hb)).1]; rfl
  · rcases first_dot_start h with h | h <;> rw [h] <;> rfl

/-- Between two dots of mode 3, ceres's PPU sleeps as its loop. -/
theorem inv_sleep {l : CerLine} (h : CerInv l) :
    l.ppu.pace.state = l.loop.pace.state ∧ l.ppu.pace.wait = l.loop.pace.wait ∧
      l.ppu.pace.cfl = l.loop.pace.cfl := by
  obtain ⟨hdd, ⟨regs, -, hfin⟩, -, -⟩ := h
  obtain ⟨l2, hl2⟩ := dot_done_loop hdd
  rw [hl2] at hfin
  obtain ⟨a1, a2, a3⟩ := finish_sleep hfin
  obtain ⟨b1, b2, b3⟩ := loop_of_sleep hl2
  exact ⟨b1.symm.trans a1, b2.symm.trans a2, b3.symm.trans a3⟩

/-- So does it at mode 3's start. -/
theorem start_inv_sleep {l : CerLine} (h : CerStartInv l) :
    l.ppu.pace.state = l.loop.pace.state ∧ l.ppu.pace.wait = l.loop.pace.wait ∧
      l.ppu.pace.cfl = l.loop.pace.cfl := by
  obtain ⟨-, hL, -⟩ := h
  obtain ⟨b1, b2, b3⟩ := loop_of_sleep hL
  exact ⟨b1.symm, b2.symm, b3.symm⟩

/-- The dots ceres's line has run between two dots of mode 3 are the loop's:
the PPU does not count mode 3's own sleep yet, neither as slept nor in the
line's length. -/
theorem inv_dots {l : CerLine} (h : CerInv l) :
    (slept l.loop).cfl.val - (slept l.loop).wait.val =
      l.ppu.pace.cfl.val - l.ppu.pace.wait.val := by
  obtain ⟨hs, hw, hc⟩ := inv_sleep h
  rw [hw, hc]
  by_cases h3 : l.loop.pace.state = .Mode3
  · have hdd := h.1
    have h0 := ceres_core.mode3.budget_start h.2.2.1
    obtain ⟨hf, -, hh, hck, -⟩ := dot_done_parts hdd
    have h80 := in_frame_cfl hf
    obtain ⟨-, -, h456, -⟩ := clock_val hck hh
    have hw1 : l.ppu.pace.wait = 1#i32 := by
      rcases dot_done_rests hdd with k | k | k
      · rw [hs, h3] at k; cases k
      · obtain ⟨b, hb, k⟩ := bind_eq_ok (by unfold ppu.display.glue.rests_in_loop at k; exact k)
        repeat (obtain ⟨_, -, k⟩ := bind_eq_ok k)
        simp only [Result.ok.injEq, Bool.and_eq_true] at k
        exact (paced_parts (k.1 ▸ hb)).2
      · rcases first_dot_start k with k | k <;> rw [hs, h3] at k <;> cases k
    rw [hw] at hw1
    rw [hc] at h80 h456
    unfold slept at h0 ⊢
    simp only [h3] at h0 ⊢
    rw [hw1] at h0 ⊢
    have b1 := l.loop.mode3.wait.hBounds
    simp only [IScalar.le_equiv, core.num.I32.wrapping_add_val_eq,
      core.num.I32.wrapping_sub_val_eq, Int.bmod_def] at h0 h80 ⊢
    scalar_tac
  · rw [ceres_core.mode3.slept_pace h3]

/-- In mode 3, where the PPU is not at the drawn line's `HBlankStart`, the loop
has not drawn its line. -/
theorem m3_undrawn {n : NetLine} {c : CerFull} (h : M3F n c)
    (hb : c.ppu.pace.state ≠ .HBlankStart) : (slept c.loop).state ≠ .HBlankStart := by
  obtain ⟨-, -, -, -, -, hS, hI, -⟩ := h
  by_cases hat : AtStart (slept c.loop).state
  · rcases hat with h | h <;> rw [h] <;> simp
  · obtain ⟨hdd, ⟨regs, -, hfin⟩, -, -⟩ := hI hat
    obtain ⟨L, hL⟩ := dot_done_loop hdd
    rw [hL] at hfin
    exact fun k => hb (done_drawn hdd hL (by rw [(finish_slept hfin).2]; exact k))

/-- In mode 3, ceres's line's clock (`lineClock`) is a half dot behind the
netlist's. -/
theorem m3_clock {n : NetLine} {c : CerFull} (hf : M3F n c) :
    ceres_core.glue.lineClock c.ppu = n.h.val - 1 := by
  obtain ⟨-, -, -, -, hclk, hS, hI, -⟩ := hf
  have hdd : ppu.display.glue.dot_done c.ppu = ok true ∧
      (slept c.loop).cfl.val - (slept c.loop).wait.val =
        c.ppu.pace.cfl.val - c.ppu.pace.wait.val := by
    by_cases hat : AtStart (slept c.loop).state
    · have hs := hS hat
      have hsl := start_slept hs
      have hp := start_inv_sleep hs
      simp only [toLine] at hsl hp
      exact ⟨hs.1, by rw [hsl, hp.2.1, hp.2.2]⟩
    · have hs := hI hat
      exact ⟨hs.1, inv_dots hs⟩
  obtain ⟨hd, hw⟩ := hdd
  obtain ⟨-, -, hh, hck, -⟩ := dot_done_parts hd
  obtain ⟨hv, -, -⟩ := clock_val hck hh
  rw [hv]
  omega

/-- HBlank's dot on the line's blocks is two half dots on. -/
theorem lineIdle_h {line s i r} (h : ceres_core.rest.lineIdle line s i = ok ((), r)) :
    r.1.2.val = s.1.2.val + 2 := by
  unfold ceres_core.rest.lineIdle at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  simpa using ceres_core.mode3.i32_add_val hb

/-- Mode 3's fed dot, as the line's: the line kept, two half dots on,
OAM's X and Y kept, the scan's record of the last sprite scanned the last. -/
-- @assumes scan-outputs
theorem fed_next (kE : ceres_core.rest.KaniScanEnded) {n : NetLine} {i : LineIn} {o s}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hlo : 163 ≤ n.h.val) (hhi : n.h.val ≤ 902)
    (hn : ceres_core.mode3.netFed (fedOf n) (fedIn n i) = ok (o, s)) :
    s.2.1 = n.line ∧ s.2.2.2.val = n.h.val + 2 ∧ (lineRest n i).oamX = n.oamX ∧
      (lineRest n i).oamY = n.oamY ∧ (lineRest n i).oamT = n.oamT ∧ ((lineRest n i).oamA = n.oamA ∧ (lineRest n i).regs = n.regs) ∧
      (n.side.scanned = 39#u8 → (lineRest n i).side.scanned = 39#u8) := by
  obtain ⟨e, q1, side', odd', -, -, hd, -, -, hl, hsc⟩ := lineDot_fed kE he hlo hhi hn
  rw [lineRest_eq hd]
  refine ⟨hl, ?_, rfl, rfl, rfl, ⟨rfl, rfl⟩, hsc⟩
  have := lineIdle_h (fed_idle hn)
  simpa [fedOf] using this

/-- Ceres's line in mode 3's relation is ceres's mode 3 by its own
reckoning. -/
theorem m3_of {n : NetLine} {c : CerFull} (hf : M3F n c) : cerMode3.M3 c := by
  obtain ⟨hmh, hm3, -, -, -, -, -, -, -, hlo, -⟩ := hf
  refine ⟨?_, hm3⟩
  simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
  intro _
  rw [hmh]
  omega

/-- Past mode 3's first dot, ceres's line is between two of its dots. -/
theorem m3_inv {n : NetLine} {c : CerFull} {k} (hr : Related k n.pipe c.loop) (hf : M3F n c) :
    CerInv (toLine c) := by
  obtain ⟨-, -, -, -, -, -, hI, -⟩ := hf
  apply hI
  intro hat
  obtain ⟨g, hg, -⟩ := hr
  exact between_not_at (related_between hg) hat

/-- `Mode3InLine`'s `hFrame`: a mode 3 dot that leaves the loop related
keeps mode 3's relation's rest. -/
-- @assumes scan-outputs
theorem m3_frame (kE : ceres_core.rest.KaniScanEnded) (kL : ceres_core.mode3.KaniLength)
    {n : NetLine} {c : CerFull} {i o s k t c'} (hf : M3F n c)
    (hn : ceres_core.mode3.netFed (fedOf n) (fedIn n i) = ok (o, s)) (ha : afterM c false t c')
    (hr : Related k s.1 t) (hs : ScanIdle s.2) : M3F (setFed (lineRest n i) s) c' := by
  obtain ⟨hmh, -, hl, hly, hclk, -, -, hox, hse, hlo, hhi, hsc⟩ := hf
  obtain ⟨l, rfl, ⟨hlt, hinv, hln, hok, hck, -⟩⟩ := ha
  obtain ⟨hline, hh2, hox', hoy', hot', hoa', hsc'⟩ := fed_next kE hse hlo (by omega) hn
  have hI := hinv rfl
  have hck := hck rfl
  simp only [cerMode3, toLine] at hlt hI hln hok hck
  obtain ⟨g, hg, -⟩ := hr
  rw [hlt] at hI
  have hb := ceres_core.mode3.budget_cfl kL hg hI.2.2.1 hI.2.2.2
  have hdd := hI.1
  have hn2 := nextHOr_val (h := c.mh) (by rw [hmh]; omega) (by rw [hmh]; omega)
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, hs.1, ?_, ?_, ?_⟩
  · apply IScalar.eq_of_val_eq
    simp only [cerMode3, setFed]
    rw [hn2, hh2, hmh]
  · simp only [cerMode3]
    exact inv_m3 (l := ⟨l.ppu, t, l.restarts, l.vram⟩) hI
  · simp only [cerMode3, setFed]
    rw [hln, hl, hline]
  · simp only [setFed]
    rw [hline]
    exact hly
  · simp only [cerMode3, setFed]
    rw [hh2, hlt]
    omega
  · intro h
    exfalso
    simp only [cerMode3] at h
    rw [hlt] at h
    exact between_not_at (related_between hg) h
  · intro _
    simp only [cerMode3, toLine]
    rw [hlt]
    exact hI
  · simp only [cerMode3, setFed]
    exact (hox.held hok).of_eq hox' hoy' hot' hoa'
  · simp only [setFed]
    omega
  · simp only [setFed]
    rw [hh2]
    have : (slept t).cfl.val ≤ 443 := by scalar_tac
    have := between_wait (related_between hg)
    omega
  · simp only [setFed]
    exact hsc' hsc

/-- The line the PPU draws is its LY's. -/
theorem line_of_ly {p : ppu.Ppu} {L : Line} (h : line_of p = ok L) :
    L.ly = p.core.d.current_line := by
  unfold line_of at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, lift, bind_ok, Result.ok.injEq] at h
  rw [← h]

/-- A line short of 143 that is not 143. -/
theorem ly_lt_143 {ly : U8} (h1 : ly < 144#u8) (h2 : ly ≠ 143#u8) : ly < 143#u8 := by
  have v1 : ly.val < 144 := by scalar_tac
  have v2 : ly.val ≠ 143 := fun e => h2 (UScalar.eq_of_val_eq (by simp [e]))
  scalar_tac

/-- `Mode3InLine`'s `hEnd`: once ceres has drawn the line and the
netlist's mode 3 stopped, the line is in HBlank, or, on line 143, whose
HBlank runs into VBlank, in VBlank's phase. -/
-- @assumes scan-outputs
theorem m3_end (kE : ceres_core.rest.KaniScanEnded) {n : NetLine} {c : CerFull} {i o s t c'}
    (hf : M3F n c) (hn : ceres_core.mode3.netFed (fedOf n) (fedIn n i) = ok (o, s))
    (ha : afterM c true t c') (he : ceres_core.mode3.Ended s.1 t) (hs : ScanIdle s.2) :
    ∃ k, RL k (setFed (lineRest n i) s) c' := by
  have hclk := m3_clock hf
  obtain ⟨hmh, -, hl, hly, -, -, -, hox, hse, hlo, hhi, hsc⟩ := hf
  obtain ⟨l, rfl, ⟨-, -, hln, hok, -, hdr⟩⟩ := ha
  obtain ⟨hline, hh2, hox', hoy', hot', hoa', hsc'⟩ := fed_next kE hse hlo (by omega) hn
  obtain ⟨hcase, htk⟩ := hdr rfl
  simp only [cerMode3, toLine] at hln hok hcase htk
  have htk := htk (by omega) (by omega)
  have hn2 := nextHOr_val (h := c.mh) (by rw [hmh]; omega) (by rw [hmh]; omega)
  have hlv : n.line.ly = l.ppu.core.d.current_line := line_of_ly (hln.trans hl)
  have hl' : line_of l.ppu = ok s.2.1 := by rw [hline, hln, hl]
  have hmh' : (cerMode3.put c l).mh = (setFed (lineRest n i) s).h := by
    apply IScalar.eq_of_val_eq
    simp only [cerMode3, setFed]
    rw [hn2, hh2, hmh]
  have hox'' : OamCopy (cerMode3.put c l).ppu (setFed (lineRest n i) s) := by
    simp only [cerMode3]
    exact (hox.held hok).of_eq hox' hoy' hot' hoa'
  rcases hcase with ⟨h143, hv⟩ | ⟨h143, hb⟩
  · have hly143 : (setFed (lineRest n i) s).line.ly.val = 143 := by
      simp only [setFed]
      rw [hline, hlv, h143]
      rfl
    refine ⟨.vblank, Or.inr he.2.2, ⟨hs.1, hs.2.1, hs.2.2.2, Or.inl ⟨hly143, hs.2.2.1⟩⟩, hmh',
      Or.inl hv, ?_, ⟨s.2.1, hl', rfl, ?_⟩, hox'', ?_⟩
    · simp only [cerMode3, setFed]
      rw [htk, hclk, hh2]
      omega
    · have : ¬ (899 ≤ s.2.2.2.val) := by omega
      simp only [setFed, this, ↓reduceIte]
    · simp only [setFed]
      exact hsc' hsc
  · have h143' : n.line.ly ≠ 143#u8 := fun e => h143 (hlv ▸ e)
    refine ⟨.hblank, Or.inr he.2.2, hs, hmh', hb, ?_, ?_, ⟨n.line, ?_, ?_, ?_⟩, hox'', ?_⟩
    · simp only [cerMode3, setFed]
      rw [htk, hclk, hh2]
      omega
    · simp only [setFed]
      rw [hline]
      exact ly_lt_143 hly h143'
    · simp only [cerMode3]
      rw [hln, hl]
    · simp only [setFed]
      rw [hline]
    · have hnt : ¬ (898 ≤ ceres_core.glue.lineClock l.ppu) := by rw [htk, hclk]; omega
      simp only [cerMode3, setFed, hline]
      simp [hnt]
    · simp only [setFed]
      exact hsc' hsc

/-- `Mode3InLine`'s `hC`, ceres's side, on the line: from mode 3's
relation, the line's dot is the loop's, or a known difference of the
line's (the lead-in not matching the mixer's SCX, `CerK`). -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
theorem m3_hC (kani : ceres_core.mode3.Mode3Dot) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kR : KaniDrawnRests) {n : NetLine} {c : CerFull}
    (j : U8) {p t} (hr : RL .mode3 n c)
    (hc : ceres_core.mode3.cerStep c.loop (inC c j) = ok (p, t)) :
    (∀ i, KDot n c i j) ∨ ∃ c', cerFullDot c j = ok (p, c') ∧ afterM c p t c' ∧
      c'.ppu.core.mixer_scx = j := by
  obtain ⟨hrel, -, hf⟩ := hr
  have hm3 := m3_of hf
  have hinv := m3_inv hrel hf
  rcases hC_ceres kani kG kD kL kR cerMode3 j hrel hm3 hinv
      (ceres_core.glue.from_vram_idle (ceres_core.glue.in_frame_idle (ceres_core.glue.dot_done_parts hinv.1).1)) hc with k | ⟨l, hdot, haft, hmx⟩
  · refine Or.inl fun _ => Or.inr (Or.inr ⟨hm3, ?_⟩)
    rcases k with k | k
    · exact Or.inl k
    · exact Or.inr k
  · exact Or.inr ⟨_, hdot, ⟨l, rfl, haft⟩, hmx⟩

/-- `Mode3InLine`'s `hCs`, ceres's side, on the line: from mode 3's
start, the line's dot is the loop's first, or WY matched in it. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem m3_hCs (kG : KaniGlue) (kL : ceres_core.mode3.KaniLength)
    (kFL : ceres_core.mode3.KaniFirstLength) {n : NetLine} {c : CerFull}
    (j : U8) {p t} (hr : RL .start n c) (hst : Starting (fedOf n).1 c.loop)
    (hc : ceres_core.mode3.cerStart c.loop (inC c j) = ok (p, t)) :
    (∀ i, KDot n c i j) ∨ ∃ c', cerFullDot c j = ok (p, c') ∧ afterM c p t c' ∧
      c'.ppu.core.mixer_scx = j := by
  obtain ⟨⟨hat, -⟩, -, hf⟩ := hr
  have hm3 := m3_of hf
  have hinv := hf.2.2.2.2.2.1 hat
  rcases hCs_ceres kG kL kFL cerMode3 j hst hm3 hinv
      (ceres_core.glue.from_vram_idle (ceres_core.glue.in_frame_idle (ceres_core.glue.dot_done_parts hinv.1).1)) hc with k | ⟨l, hdot, haft, hmx⟩
  · exact Or.inl fun _ => Or.inr (Or.inr ⟨hm3, Or.inr k⟩)
  · exact Or.inr ⟨_, hdot, ⟨l, rfl, haft⟩, hmx⟩

/-- A related loop is past mode 3's start. -/
theorem related_not_start {net : ceres_netlist.render_edge.NetPipeline} {l : Mode3Loop} {k}
    (h : Related k net l) : ¬ AtStart (slept l).state := by
  obtain ⟨g, hg, -⟩ := h
  exact between_not_at (related_between hg)

/-- Mode 3's first dot leaves no write under way. -/
theorem nextLag_start {c : CerFull} (h : AtStart (slept c.loop).state) : nextLag c = 0 := by
  unfold nextLag
  rcases h with h' | h' <;> rw [h']

/-- Its others count the write's lag down. -/
theorem nextLag_mode3 {net : ceres_netlist.render_edge.NetPipeline} {c : CerFull} {k}
    (h : Related k net c.loop) : nextLag c = c.lag - 1 := by
  have h' := related_not_start h
  unfold nextLag
  split
  · next e => exact absurd (Or.inl e) h'
  · next e => exact absurd (Or.inr e) h'
  · rfl

/-- At mode 3's start the start's guard is the line's known difference. -/
theorem kdot_start {n : NetLine} {c : CerFull} {i : LineIn} {j : U8} (hr : RL .start n c)
    (h : FedStartK (fedOf n) c.loop (fedIn n i) (inC c j)) : KDot n c i j :=
  Or.inl ⟨hr, h⟩

/-- Past its first dot, the dot's guard is. -/
theorem kdot_m3 {n : NetLine} {c : CerFull} {i : LineIn} {j : U8} (hr : RL .mode3 n c)
    (h : FedK c.lag (fedOf n) c.loop (fedIn n i) (inC c j)) : KDot n c i j :=
  Or.inr (Or.inl ⟨m3_of hr.2.2, related_not_start hr.1, h⟩)

/-- How the line holds mode 3's blocks. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
-- @assumes scan-outputs
-- @assumes pipeline-rests
noncomputable def mode3InLine (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kani : ceres_core.mode3.Mode3Dot) (kG : KaniGlue)
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kR : KaniDrawnRests) :
    Mode3InLine lineDot cerFullDot RDI (KDot · · · ·) RL where
  pn := fedOf
  pc c := c.loop
  setN := setFed
  restN := lineRest
  after := afterM
  inN := fedIn
  inC := inC
  endN p := p
  outN := fedOut
  F := M3F
  atS n c := AtStart (slept c.loop).state ∧ Ready n.pipe c.loop
  hReady _ _ h := h.2
  lag := CerFull.lag
  hLagS _ _ _ _ _ hr ha := by
    obtain ⟨l, rfl, -⟩ := ha
    exact nextLag_start hr.1.1
  hLag _ _ _ _ _ hr ha := by
    obtain ⟨l, rfl, -⟩ := ha
    exact nextLag_mode3 hr.1
  hGetN _ _ := rfl
  hI _ _ _ _ h := h
  hRS _ _ := Iff.rfl
  hRL _ _ := Iff.rfl
  hFrame _ _ _ _ _ _ _ _ hf hn ha hr hs := m3_frame kE kL hf hn ha hr hs
  hNs _ _ _ _ _ _ _ _ hr _ hn hc ho :=
    mode3_start_line kE hr.2.1.1.1 hr.2.1.1.2.2.1 hr.2.1.2 hn hc ho
  hN _ _ _ _ _ _ _ _ hr hk hn hc ho := by
    obtain ⟨⟨g, hg, hlg⟩, hsi, hf⟩ := hr
    have hhi := hf.2.2.2.2.2.2.2.2.2.2.1
    exact mode3_dot_line kE kEnd kani hg hlg hsi.1 hsi.2.2.1 (by omega) hk hn hc ho
  hOut o p ho := by
    rcases ho with ⟨rfl, h1, h2⟩ | ⟨rfl, h1, h2⟩ <;> simp [fedOut, h1, h2]
  hCs _ _ j _ _ hr hst hc := (m3_hCs kG kL kFL j hr hst hc).imp_right
    fun ⟨c', h1, h2, _⟩ => ⟨c', h1, h2⟩
  hC _ _ j _ _ hr hc := (m3_hC kani kG kD kL kR j hr hc).imp_right
    fun ⟨c', h1, h2, _⟩ => ⟨c', h1, h2⟩
  hStep _ _ _ _ _ _ _ _ _ _ ha _ _ := by
    obtain ⟨l, rfl, ⟨hlt, -⟩⟩ := ha
    exact Or.inl hlt
  hEnd _ _ _ _ _ _ _ _ hf hn ha he hs hp := by
    subst hp
    exact m3_end kE hf hn ha he hs
  hCut _ _ hr := by
    obtain ⟨-, -, -, -, -, -, -, -, -, -, -, -, hhi, -⟩ := hr
    exact le_trans hhi (by decide)
  hKs _ _ _ _ hr k := kdot_start hr k
  hK _ _ _ _ hr k := kdot_m3 hr k

/-! ### Mode 3 beside an OAM DMA

The same phase with ceres's dot beside a DMA (`cerM3Beside`): its input the
dot's with the reads the PPU makes beside the DMA (`inCD`), the dots left
out mode 3's (`KDot`, those reads in them) and those beside a DMA from
VRAM, whose fetches write OAM (`dma::from_vram`). -/

/-- Mode 3's dot input beside the DMA `jd.2`, the mixer's SCX `jd.1`. -/
noncomputable def inCD (c : CerFull) (jd : U8 × ppu.display.glue.dma.DmaSeen) :
    ceres_core.mode3.CerIn :=
  cerInD (toLine c) (dotIn jd.1) jd.2

/-- Related inputs beside a DMA: the same mixer's SCX. -/
def RDIDm (i : LineIn) (jd : U8 × ppu.display.glue.dma.DmaSeen) : Prop := i.2.2 = jd.1

/-- The line's known differences in mode 3 beside a DMA: mode 3's, and a
DMA from VRAM. -/
-- @difference-unshown
def KDotD (n : NetLine) (c : CerFull) (i : LineIn) (jd : U8 × ppu.display.glue.dma.DmaSeen) (S : StartDiff := FedStartK) :
    Prop :=
  (RL .start n c ∧ S (fedOf n) c.loop (fedIn n i) (inCD c jd)) ∨
  (cerMode3.M3 c ∧ ¬ AtStart (slept c.loop).state ∧ FedK c.lag (fedOf n) c.loop (fedIn n i) (inCD c jd)) ∨
  (cerMode3.M3 c ∧
    (ppu.display.background.relation.window.lead_in_matches c.loop jd.1 = ok false ∨
      CerKD (toLine c) (dotIn jd.1) jd.2 ∨
      ppu.display.glue.dma.from_vram jd.2 ≠ ok false))

/-- At mode 3's start the start's guard is the line's known difference beside a DMA. -/
theorem kdotD_start {n : NetLine} {c : CerFull} {i : LineIn} {jd : U8 × ppu.display.glue.dma.DmaSeen} (hr : RL .start n c)
    (h : FedStartK (fedOf n) c.loop (fedIn n i) (inCD c jd)) : KDotD n c i jd :=
  Or.inl ⟨hr, h⟩

/-- Past its first dot, the dot's guard is. -/
theorem kdotD_m3 {n : NetLine} {c : CerFull} {i : LineIn} {jd : U8 × ppu.display.glue.dma.DmaSeen} (hr : RL .mode3 n c)
    (h : FedK c.lag (fedOf n) c.loop (fedIn n i) (inCD c jd)) : KDotD n c i jd :=
  Or.inr (Or.inl ⟨m3_of hr.2.2, related_not_start hr.1, h⟩)

/-- `m3_hC` beside a DMA. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
theorem m3_hCD (kani : ceres_core.mode3.Mode3Dot) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kR : KaniDrawnRests) {n : NetLine} {c : CerFull}
    (jd : U8 × ppu.display.glue.dma.DmaSeen) {p t} (hr : RL .mode3 n c)
    (hc : ceres_core.mode3.cerStep c.loop (inCD c jd) = ok (p, t)) :
    (∀ i, KDotD n c i jd) ∨ ∃ c', cerM3Beside c jd = ok (p, c') ∧ afterM c p t c' ∧
      c'.ppu.core.mixer_scx = jd.1 := by
  obtain ⟨hrel, -, hf⟩ := hr
  have hm3 := m3_of hf
  have hinv := m3_inv hrel hf
  by_cases hv : ppu.display.glue.dma.from_vram jd.2 = ok false
  · rcases hC_ceres kani kG kD kL kR cerMode3D jd hrel hm3 hinv hv hc with k | ⟨l, hdot, haft, hmx⟩
    · refine Or.inl fun _ => Or.inr (Or.inr ⟨hm3, ?_⟩)
      rcases k with k | k
      · exact Or.inl k
      · exact Or.inr (Or.inl k)
    · exact Or.inr ⟨_, hdot, ⟨l, rfl, haft⟩, hmx⟩
  · exact Or.inl fun _ => Or.inr (Or.inr ⟨hm3, Or.inr (Or.inr hv)⟩)

/-- `m3_hCs` beside a DMA. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem m3_hCsD (kG : KaniGlue) (kL : ceres_core.mode3.KaniLength)
    (kFL : ceres_core.mode3.KaniFirstLength) {n : NetLine} {c : CerFull}
    (jd : U8 × ppu.display.glue.dma.DmaSeen) {p t} (hr : RL .start n c) (hst : Starting (fedOf n).1 c.loop)
    (hc : ceres_core.mode3.cerStart c.loop (inCD c jd) = ok (p, t)) :
    (∀ i, KDotD n c i jd) ∨ ∃ c', cerM3Beside c jd = ok (p, c') ∧ afterM c p t c' ∧
      c'.ppu.core.mixer_scx = jd.1 := by
  obtain ⟨⟨hat, -⟩, -, hf⟩ := hr
  have hm3 := m3_of hf
  have hinv := hf.2.2.2.2.2.1 hat
  by_cases hv : ppu.display.glue.dma.from_vram jd.2 = ok false
  · rcases hCs_ceres kG kL kFL cerMode3D jd hst hm3 hinv hv hc with k | ⟨l, hdot, haft, hmx⟩
    · exact Or.inl fun _ => Or.inr (Or.inr ⟨hm3, Or.inr (Or.inl k)⟩)
    · exact Or.inr ⟨_, hdot, ⟨l, rfl, haft⟩, hmx⟩
  · exact Or.inl fun _ => Or.inr (Or.inr ⟨hm3, Or.inr (Or.inr hv)⟩)

/-- How the line holds mode 3's blocks beside a DMA. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
-- @assumes scan-outputs
-- @assumes pipeline-rests
noncomputable def mode3InLineD (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kani : ceres_core.mode3.Mode3Dot) (kG : KaniGlue)
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kR : KaniDrawnRests) :
    Mode3InLine lineDot cerM3Beside RDIDm (KDotD · · · ·) RL where
  pn := fedOf
  pc c := c.loop
  setN := setFed
  restN := lineRest
  after := afterM
  inN := fedIn
  inC := inCD
  endN p := p
  outN := fedOut
  F := M3F
  atS n c := AtStart (slept c.loop).state ∧ Ready n.pipe c.loop
  hReady _ _ h := h.2
  lag := CerFull.lag
  hLagS _ _ _ _ _ hr ha := by
    obtain ⟨l, rfl, -⟩ := ha
    exact nextLag_start hr.1.1
  hLag _ _ _ _ _ hr ha := by
    obtain ⟨l, rfl, -⟩ := ha
    exact nextLag_mode3 hr.1
  hGetN _ _ := rfl
  hI _ _ _ _ h := h
  hRS _ _ := Iff.rfl
  hRL _ _ := Iff.rfl
  hFrame _ _ _ _ _ _ _ _ hf hn ha hr hs := m3_frame kE kL hf hn ha hr hs
  hNs _ _ _ _ _ _ _ _ hr _ hn hc ho :=
    mode3_start_line kE hr.2.1.1.1 hr.2.1.1.2.2.1 hr.2.1.2 hn hc ho
  hN _ _ _ _ _ _ _ _ hr hk hn hc ho := by
    obtain ⟨⟨g, hg, hlg⟩, hsi, hf⟩ := hr
    have hhi := hf.2.2.2.2.2.2.2.2.2.2.1
    exact mode3_dot_line kE kEnd kani hg hlg hsi.1 hsi.2.2.1 (by omega) hk hn hc ho
  hOut o p ho := by
    rcases ho with ⟨rfl, h1, h2⟩ | ⟨rfl, h1, h2⟩ <;> simp [fedOut, h1, h2]
  hCs _ _ jd _ _ hr hst hc := (m3_hCsD kG kL kFL jd hr hst hc).imp_right
    fun ⟨c', h1, h2, _⟩ => ⟨c', h1, h2⟩
  hC _ _ jd _ _ hr hc := (m3_hCD kani kG kD kL kR jd hr hc).imp_right
    fun ⟨c', h1, h2, _⟩ => ⟨c', h1, h2⟩
  hStep _ _ _ _ _ _ _ _ _ _ ha _ _ := by
    obtain ⟨l, rfl, ⟨hlt, -⟩⟩ := ha
    exact Or.inl hlt
  hEnd _ _ _ _ _ _ _ _ hf hn ha he hs hp := by
    subst hp
    exact m3_end kE hf hn ha he hs
  hCut _ _ hr := by
    obtain ⟨-, -, -, -, -, -, -, -, -, -, -, -, hhi, -⟩ := hr
    exact le_trans hhi (by decide)
  hKs _ _ _ _ hr k := kdotD_start hr k
  hK _ _ _ _ hr k := kdotD_m3 hr k

/-! ### HBlank -/

open ceres_core.ppu.display.glue.hblank (ends_line)

/-- Ceres's line after its dot (or, should it fail, as it was). -/
noncomputable def cerRest (c : CerFull) (j : U8) : CerFull :=
  haveI := Classical.propDecidable
  if h : ∃ x, cerFullDot c j = ok x then h.choose.2 else c

theorem cerRest_eq {c : CerFull} {j : U8} {d c'} (h : cerFullDot c j = ok (d, c')) :
    cerRest c j = c' := by
  have he : ∃ x, cerFullDot c j = ok x := ⟨(d, c'), h⟩
  unfold cerRest
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact congrArg Prod.snd (Result.ok_injective (he.choose_spec.symm.trans h))

/-- Ceres's LY a dot on in HBlank: one more where `NextLine` ran in the dot
(its clock from `896` to `898`). -/
theorem hblank_ly {p p' : ppu.Ppu} {L L' : Line} {e e' : Bool} {ly : Nat}
    (hb : hblank_at p = ok true) (hb' : hblank_at p' = ok true)
    (he : ends_line p.pace.state = ok e) (he' : ends_line p'.pace.state = ok e')
    (ht : ceres_core.glue.lineClock p' = ceres_core.glue.lineClock p + 2)
    (hL : L.ly.val = ly + (if 898 ≤ ceres_core.glue.lineClock p then 1 else 0))
    (hL' : L'.ly.val = L.ly.val + (if e && !e' then 1 else 0)) :
    L'.ly.val = ly + (if 898 ≤ ceres_core.glue.lineClock p' then 1 else 0) := by
  obtain ⟨-, -, -, f1, f2, -⟩ := hblank_facts hb
  obtain ⟨-, -, -, f1', f2', -⟩ := hblank_facts hb'
  cases e <;> cases e'
  · have := f2 he
    have := f2' he'
    simp only [Bool.not_false, Bool.and_true, Bool.false_eq_true, ↓reduceIte] at hL'
    split_ifs at hL ⊢
    omega
  · have := f2 he
    have := f1' he'
    omega
  · have := f1 he
    have := f2' he'
    simp only [Bool.not_false, Bool.and_self, ↓reduceIte] at hL'
    split_ifs at hL ⊢ <;> omega
  · have := f1 he
    have := f1' he'
    simp only [Bool.not_true, Bool.and_false, Bool.false_eq_true, ↓reduceIte] at hL'
    split_ifs at hL ⊢ <;> omega

/-- `HBlankInLine`'s `hC`: in HBlank, ceres's dot draws nothing. -/
-- @assumes glue-memories-through-hooks
theorem hb_dot (kHB : KaniHBlank) {n : NetLine} {c : CerFull} (j : U8) (hr : RL .hblank n c) :
    cerFullDot c j = ok (false, cerRest c j) := by
  obtain ⟨-, ⟨-, -, hlo, -⟩, hmh, hb, -⟩ := hr
  have hin : inScan c.mh = false := by
    simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
    intro _
    rw [hmh]
    simp only [idleOf] at hlo
    omega
  obtain ⟨_, _, -, hdot, -⟩ := cer_hblank kHB j hin hb
  rw [cerRest_eq hdot]
  exact hdot

/-- What HBlank's relation takes of ceres's PPU after a dot of HBlank from
`c`'s (`hblank_dot`'s, and `hblank_beside`'s beside a DMA): HBlank's glue
again short of the search's first wait, the line's clock two half dots on,
OAM as it was, and the line drawn as it was, but LY one more where the dot
leaves the line's end. -/
def HbAfter (c : CerFull) (p' : ppu.Ppu) : Prop :=
  (c.ppu.pace.state ≠ .OamScanObject → hblank_at p' = ok true) ∧
    (0 ≤ ceres_core.glue.lineClock c.ppu → ceres_core.glue.lineClock c.ppu ≤ 909 →
      ceres_core.glue.lineClock p' = ceres_core.glue.lineClock c.ppu + 2) ∧
    OamKept c.ppu p' ∧
    ∃ L L' e e', line_of c.ppu = ok L ∧ line_of p' = ok L' ∧ ends_line c.ppu.pace.state = ok e ∧
      ends_line p'.pace.state = ok e' ∧ L'.tall = L.tall ∧
      L'.ly.val = L.ly.val + (if e && !e' then 1 else 0)

/-- Ceres's state after a dot of HBlank whose PPU is `p'`: the model where the
next scan starts from, the half dot two on. -/
noncomputable def hbNext (c : CerFull) (p' : ppu.Ppu) : CerFull :=
  { c with ppu := p', model := modelStart p', mh := nextHOr c.mh }

/-- Ceres's dot in HBlank leaves a PPU of which `HbAfter` holds. -/
-- @assumes glue-memories-through-hooks
theorem hb_after (kHB : KaniHBlank) {n : NetLine} {c : CerFull} (j : U8) (hr : RL .hblank n c) :
    HbAfter c (cerRest c j).ppu ∧
      cerRest c j = hbNext c (cerRest c j).ppu := by
  obtain ⟨-, ⟨-, -, hlo, -⟩, hmh, hb, -⟩ := hr
  have hin : inScan c.mh = false := by
    simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
    intro _
    rw [hmh]
    simp only [idleOf] at hlo
    omega
  obtain ⟨p', ints', -, hdot, hcase, htk, -, hok, hline⟩ := cer_hblank kHB j hin hb
  rw [cerRest_eq hdot]
  refine ⟨⟨fun hs => ?_, htk, hok, hline⟩, rfl⟩
  rcases hcase with ⟨hs', -⟩ | ⟨-, hb'⟩
  · exact absurd hs' hs
  · exact hb'

/-- A dot of HBlank short of the line's end keeps HBlank's relation's rest,
ceres's PPU after it any of which `HbAfter` holds. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem hb_stay_of (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) {n : NetLine} {c : CerFull}
    {i : LineIn} {r} (hr : RL .hblank n c)
    (hl : ceres_core.rest.lineIdle (idleOf n).1 (idleOf n).2 (idleIn n i) = ok ((), r))
    (h903 : r.1.2.val ≤ 903) {p' : ppu.Ppu} (hA : HbAfter c p') :
    HBlankG (setIdle (lineRest n i) ((idleOf n).1, r))
      (hbNext c p') := by
  unfold hbNext
  obtain ⟨hp, ⟨he, hodd, hlo, hhi⟩, hmh, hb, htm, hly, ⟨L0, hL0, ht0, hly0⟩, hox, hsc⟩ := hr
  have hh2 := lineIdle_h hl
  simp only [idleOf] at hh2 he hodd hlo hhi hp hl
  obtain ⟨side', odd', hd, -, -, hsc39⟩ :=
    lineDot_hblank kE kEnd kH (i := i) he hodd (Or.inl hlo) hhi hp hl
  have hne : r.1.2.val ≠ 905 := by omega
  rw [endLine_of_ne (by simp only; exact hne)] at hd
  obtain ⟨hcase, htk, hok, L, L', e, e', hL, hL', hee, hee', htall, hlv⟩ := hA
  rw [lineRest_eq hd]
  have hf := hblank_facts hb
  have hst : c.ppu.pace.state ≠ .OamScanObject := fun e => by have := hf.2.2.1.2 e; omega
  have hb' := hcase hst
  have htk := htk (by omega) (by omega)
  have hn2 := nextHOr_val (h := c.mh) (by rw [hmh]; omega) (by rw [hmh]; omega)
  rw [hL0] at hL
  obtain rfl := Result.ok_injective hL
  unfold setIdle
  rw [endLine_of_ne (by simp only; exact hne)]
  refine ⟨?_, hb', ?_, hly, ⟨L', hL', htall.trans ht0, ?_⟩, hox.kept hok, hsc39 hsc⟩
  · apply IScalar.eq_of_val_eq
    simp only
    rw [hn2, hh2, hmh]
  · simp only
    rw [htk, htm, hh2]
    omega
  · exact hblank_ly hb hb' hee hee' htk hly0 hlv

/-- `HBlankInLine`'s `hStay`: a dot of HBlank short of the line's end
keeps HBlank's relation's rest. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes glue-memories-through-hooks
theorem hb_stay (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kHB : KaniHBlank) {n : NetLine} {c : CerFull}
    {i : LineIn} (j : U8) {r} (hr : RL .hblank n c)
    (hl : ceres_core.rest.lineIdle (idleOf n).1 (idleOf n).2 (idleIn n i) = ok ((), r))
    (h903 : r.1.2.val ≤ 903) :
    HBlankG (setIdle (lineRest n i) ((idleOf n).1, r)) (cerRest c j) := by
  obtain ⟨hA, he⟩ := hb_after kHB j hr
  rw [he]
  exact hb_stay_of kE kEnd kH hr hl h903 hA

/-- The line's last half dot, `903`, steps into the next line's first. -/
theorem nextHOr_903 {h : I32} (hv : h.val = 903) : nextHOr h = (-7)#i32 := by
  have ha : h + 2#i32 = ok 905#i32 := ceres_core.mode3.i32_add_eq (by simp [hv])
  exact nextHOr_eq (by simp [nextH, ha])

/-- The next line at the scan's start, from the line's end: the netlist's
scan ended into the line's end's, its pipeline at rest; ceres's PPU at
HBlank's glue at `904`, its line the next line's, the model where the next
scan starts from. -/
theorem start_rel (kS : ceres_core.rest.KaniStoreStart) {side' : NetSide}
    {r : (ceres_netlist.oam_scan.NetScan × I32) × ceres_netlist.render_edge.NetPipeline}
    {odd' : ceres_netlist.oam.NetOamLatches} {line : Line} {oamX oamY oamT oamA : Std.Array U8 40#usize} {vr : Nat → U8}
    {ix : U8} {rdg : Bool} {rg : ppu.display.glue.CpuRegisters} {c : CerFull} {p' : ppu.Ppu}
    (hre : ppu.display.objects.relation.scan_ended r.1.1 = ok true)
    (hrr : ceres_core.ppu.display.background.relation.rest.hblank_rest r.2 = ok true)
    (hsc : side'.scanned = 39#u8) (hly : line.ly.val < 144)
    (hb : hblank_at p' = ok true) (ht : ceres_core.glue.lineClock p' = 904)
    (hL : line_of p' = ok line)
    (hox : OamXY p' oamX oamY ∧ OamTA p' oamT oamA ∧
      ppu.display.glue.cpu_registers_of p' = ok rg ∧ ppu.display.glue.wy.wy_follows p' = ok true) :
    RL .scan ⟨{ side' with scan := r.1.1, slots := ppu.display.objects.relation.NO_SPRITES },
        (-7)#i32, r.2, odd', line, oamX, oamY, oamT, oamA, vr, ix, rdg, rg⟩
      { c with ppu := p', model := modelStart p', mh := (-7)#i32 } := by
  have hscan : ppu.display.objects.relation.scan_ended { side' with scan := r.1.1 }.scan =
      ok true := hre
  obtain ⟨hn, hcount⟩ := line_end_side hscan hsc
  have hlyu : line.ly < 144#u8 := by scalar_tac
  refine ⟨?_, ⟨⟨(-8)#i32, by simp [scanSide], ?_⟩, hlyu⟩,
    ceres_core.rest.rest_pipe_at hrr (by simp [scanSide]), store_start kS hn _ _ _ (by simp),
    ⟨hL, hlyu, ⟨Or.inl ⟨by simp, hb, ht, rfl⟩, fun h => by simp at h⟩, hox⟩⟩
  · simp only [scanSide]
    exact ceres_core.scan.scan_starts_pinned oamY hcount hlyu hn (modelStart_end p')
      (by simp)
  · unfold ppu.display.objects.relation.flags_at
    simp [scanSide, hre]

/-- The line's last dot leaves the next line at the scan's start, ceres's
PPU after it any of which `HbAfter` holds. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem hb_end_of (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kS : ceres_core.rest.KaniStoreStart)
    {n : NetLine} {c : CerFull} {i : LineIn} {r} (hr : RL .hblank n c)
    (hl : ceres_core.rest.lineIdle (idleOf n).1 (idleOf n).2 (idleIn n i) = ok ((), r))
    (h905 : r.1.2.val = 905)
    (hre : ppu.display.objects.relation.scan_ended r.1.1 = ok true)
    (hrr : ceres_core.ppu.display.background.relation.rest.hblank_rest r.2 = ok true)
    {p' : ppu.Ppu} (hA : HbAfter c p') :
    RL .scan (setIdle (lineRest n i) ((idleOf n).1, r))
      (hbNext c p') := by
  unfold hbNext
  obtain ⟨hp, ⟨he, hodd, hlo, hhi⟩, hmh, hb, htm, hly, ⟨L0, hL0, ht0, hly0⟩, hox, hsc⟩ := hr
  have hh2 := lineIdle_h hl
  simp only [idleOf] at hh2 he hodd hlo hhi hp hl
  obtain ⟨side', odd', hd, -, -, hsc39⟩ :=
    lineDot_hblank kE kEnd kH (i := i) he hodd (Or.inl hlo) hhi hp hl
  obtain ⟨hcase, htk, hok, L, L', e, e', hL, hL', hee, -, htall, hlv⟩ := hA
  rw [lineRest_eq hd]
  have hf := hblank_facts hb
  have hst : c.ppu.pace.state ≠ .OamScanObject := fun e => by have := hf.2.2.1.2 e; omega
  have hb' := hcase hst
  have htk := htk (by omega) (by omega)
  have hend : r.1.2 = 905#i32 := IScalar.eq_of_val_eq (by simp [h905])
  have h7 : nextHOr c.mh = (-7)#i32 := nextHOr_903 (by rw [hmh]; omega)
  rw [hL0] at hL
  obtain rfl := Result.ok_injective hL
  have he0 : e = false := by
    cases e
    · rfl
    · have := hf.2.2.2.1 hee; omega
  subst he0
  have hly1 : n.line.ly.val < 153 := by scalar_tac
  have hny := nextLy_val hly1
  have hL'' : L' = { n.line with ly := nextLy n.line.ly } := by
    apply line_eq_of (by simp only; rw [htall, ht0])
    simp only
    rw [hny]
    simp only [Bool.false_and, Bool.false_eq_true, ↓reduceIte] at hlv
    rw [hlv, hly0, htm]
    have : 898 ≤ n.h.val - 1 := by omega
    simp [this]
  have hN : setIdle (endLine ⟨side', r.1.2, r.2, odd', n.line, n.oamX, n.oamY, n.oamT, n.oamA, n.vram, n.index, n.reading, n.regs⟩) (n.line, r) =
      ⟨{ side' with scan := r.1.1, slots := ppu.display.objects.relation.NO_SPRITES },
        (-7)#i32, r.2, odd', { n.line with ly := nextLy n.line.ly }, n.oamX, n.oamY, n.oamT, n.oamA, n.vram, n.index, n.reading, n.regs⟩ := by
    simp [setIdle, endLine, hend]
  simp only [idleOf]
  rw [hN, h7]
  exact start_rel kS hre hrr (hsc39 hsc) (by simp only; rw [hny]; scalar_tac) hb'
    (by rw [htk, htm]; omega) (by rw [hL', hL'']) (hox.kept hok)

/-- `HBlankInLine`'s `hEnd`: the line's last dot leaves the next line at
the scan's start. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes glue-memories-through-hooks
theorem hb_end (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kHB : KaniHBlank) (kS : ceres_core.rest.KaniStoreStart)
    {n : NetLine} {c : CerFull} {i : LineIn} (j : U8) {r} (hr : RL .hblank n c)
    (hl : ceres_core.rest.lineIdle (idleOf n).1 (idleOf n).2 (idleIn n i) = ok ((), r))
    (h905 : r.1.2.val = 905)
    (hre : ppu.display.objects.relation.scan_ended r.1.1 = ok true)
    (hrr : ceres_core.ppu.display.background.relation.rest.hblank_rest r.2 = ok true) :
    RL .scan (setIdle (lineRest n i) ((idleOf n).1, r)) (cerRest c j) := by
  obtain ⟨hA, he⟩ := hb_after kHB j hr
  rw [he]
  exact hb_end_of kE kEnd kH kS hr hl h905 hre hrr hA

/-- How the line holds the pipeline, and the rest, in HBlank. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes glue-memories-through-hooks
noncomputable def hblankInLine (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kHB : KaniHBlank) (kS : ceres_core.rest.KaniStoreStart) :
    HBlankInLine lineDot cerFullDot RDI RL where
  ph := idleOf
  setH := setIdle
  idleN := idleIn
  restN := lineRest
  restC := cerRest
  out := false
  G := HBlankG
  hGetH n x h := idleOf_setIdle n x h
  hRH _ _ := Iff.rfl
  hN _ _ _ _ hr hl := hblank_dot_line kE kEnd kH hr.1 hr.2.1 hl
  hC _ _ j hr := hb_dot kHB j hr
  hStay _ _ _ j _ _ hr hl h903 := hb_stay kE kEnd kH kHB j hr hl h903
  hEnd _ _ _ j _ _ hr hl h905 hre hrr := hb_end kE kEnd kH kHB kS j hr hl h905 hre hrr

/-! ### VBlank -/

/-- The next line's LY, by value. -/
theorem nextLy_val' (ly : U8) : (nextLy ly).val = if ly.val < 153 then ly.val + 1 else 0 := by
  by_cases h : ly.val < 153
  · rw [ite_eq_left h, nextLy_val h]
  · simp [nextLy, h]

/-- In VBlank's relation ceres's dot does not take the scan's branch: on
VBlank's lines its PPU's line is past the visible ones, and line 143's
half dots are past the scan's. -/
theorem vb_guard {n : NetLine} {c : CerFull} (hv : VIdle ((idleOf n).1, (idleOf n).2.1))
    (hmh : c.mh = n.h) {L : Line} (hL : line_of c.ppu = ok L)
    (hLy : L.ly = if 899 ≤ n.h.val then nextLy n.line.ly else n.line.ly) :
    (inScan c.mh && decide (c.ppu.core.d.current_line.val < 144)) = false := by
  obtain ⟨-, -, hhi, hly⟩ := hv
  simp only [idleOf] at hhi hly
  by_cases hin : inScan c.mh = true
  · have hin' := hin
    simp only [inScan, decide_eq_true_eq] at hin'
    rw [hmh] at hin'
    have hlt : ¬ (899 ≤ n.h.val) := by omega
    rw [ite_eq_right hlt] at hLy
    rw [← line_of_ly hL, hLy]
    rcases hly with ⟨h1, h2⟩ | ⟨h1, h2, h3⟩
    · omega
    · have : ¬ (n.line.ly.val < 144) := by omega
      simp [this]
  · simp only [Bool.not_eq_true] at hin
    simp [hin]

/-- `VBlankInLine`'s `hC`: in VBlank, ceres's dot draws nothing. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vb_dot (kV : KaniVBlank) (kHB : KaniHBlank) {n : NetLine} {c : CerFull} (j : U8)
    (hr : RL .vblank n c) : cerFullDot c j = ok (false, cerRest c j) := by
  obtain ⟨-, hvi, hmh, hat, -, ⟨L, hL, -, hLy⟩, -⟩ := hr
  rcases hat with hv | ⟨-, h899, hb⟩
  · obtain ⟨_, _, -, hdot, -⟩ := cer_vblank kV j (vb_guard hvi hmh hL hLy) hv
    rw [cerRest_eq hdot]
    exact hdot
  · have hin : inScan c.mh = false := by
      simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
      intro _
      rw [hmh]
      omega
    obtain ⟨_, _, -, hdot, -⟩ := cer_hblank kHB j hin hb
    rw [cerRest_eq hdot]
    exact hdot

/-- `VBlankInLine`'s `hStay`: a dot of VBlank short of the line's end keeps
VBlank's relation's rest. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vb_stay (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kHB : KaniHBlank) {n : NetLine}
    {c : CerFull} {i : LineIn} (j : U8) {r} (hr : RL .vblank n c)
    (hl : ceres_core.rest.lineIdle (idleOf n).1 (idleOf n).2 (idleIn n i) = ok ((), r))
    (h903 : r.1.2.val ≤ 903) :
    VBlankG (setIdle (lineRest n i) ((idleOf n).1, r)) (cerRest c j) := by
  obtain ⟨hp, hvi, hmh, hat, htm, ⟨L, hL, ht0, hLy⟩, hox, hsc⟩ := hr
  have hea := hvi.ended_at
  have hg := vb_guard hvi hmh hL hLy
  obtain ⟨he, hodd, hhi, hly⟩ := hvi
  have hh2 := lineIdle_h hl
  simp only [idleOf] at hh2 he hodd hhi hp hl hly hea
  obtain ⟨side', odd', hd, -, -, hsc39⟩ :=
    lineDot_hblank kE kEnd kH (i := i) he hodd hea hhi hp hl
  have hne : r.1.2.val ≠ 905 := by omega
  rw [endLine_of_ne (by simp only; exact hne)] at hd
  have hlo : -7 ≤ n.h.val := by rcases hly with h | h <;> omega
  have hn2 := nextHOr_val (h := c.mh) (by rw [hmh]; exact hlo) (by rw [hmh]; omega)
  rw [lineRest_eq hd]
  unfold setIdle
  rw [endLine_of_ne (by simp only; exact hne)]
  have hmh' : nextHOr c.mh = r.1.2 := IScalar.eq_of_val_eq (by rw [hn2, hh2, hmh])
  simp only [idleOf]
  rcases hat with hv | ⟨h153, h899, hb⟩
  · obtain ⟨p', ints', -, hdot, hcase, htk, hok, L1, L', hL1, hL', ht', hl'⟩ :=
      cer_vblank kV j hg hv
    rw [cerRest_eq hdot]
    rw [hL] at hL1
    obtain rfl := Result.ok_injective hL1
    obtain ⟨-, -, -, -, -, hfe⟩ := vblank_facts hv
    refine ⟨hmh', ?_, ?_, ⟨L', hL', ht'.trans ht0, ?_⟩, hox.kept hok, hsc39 hsc⟩
    · rcases hcase with ⟨hf, hw1, hb'⟩ | ⟨-, hv'⟩
      · obtain ⟨h896, h153⟩ := hfe hf hw1
        have h897 : n.h.val = 897 := by omega
        right
        refine ⟨?_, by simp only; omega, hb'⟩
        rw [ite_eq_right (by omega)] at hLy
        have hcl := line_of_ly hL
        simp only
        rw [← hLy, hcl]
        exact h153
      · exact Or.inl hv'
    · simp only
      rw [htk, htm, hh2]
      omega
    · simp only
      apply UScalar.eq_of_val_eq
      rw [hl']
      by_cases h897 : n.h.val = 897
      · have ht896 : ceres_core.glue.lineClock c.ppu = 896 := by rw [htm, h897]; omega
        have hle : ¬ (899 ≤ n.h.val) := by omega
        have hge : 899 ≤ r.1.2.val := by omega
        rw [ite_eq_left ht896, ite_eq_left hge, hLy, ite_eq_right hle, nextLy_val']
      · have ht896 : ceres_core.glue.lineClock c.ppu ≠ 896 := by rw [htm]; omega
        rw [ite_eq_right ht896, hLy]
        by_cases h899 : 899 ≤ n.h.val
        · rw [ite_eq_left h899, ite_eq_left (by omega)]
        · rw [ite_eq_right h899, ite_eq_right (by omega)]
  · have hin : inScan c.mh = false := by
      simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
      intro _
      rw [hmh]
      omega
    obtain ⟨p', ints', -, hdot, hcase, htk, -, hok, L0, L', e, e', hL0, hL', hee, -, htall,
      hlv⟩ := cer_hblank kHB j hin hb
    rw [cerRest_eq hdot]
    rw [hL] at hL0
    obtain rfl := Result.ok_injective hL0
    have hf := hblank_facts hb
    have hst : c.ppu.pace.state ≠ .OamScanObject := fun e => by have := hf.2.2.1.2 e; omega
    rcases hcase with ⟨hs', -⟩ | ⟨-, hb'⟩
    · exact absurd hs' hst
    have htk := htk (by omega) (by omega)
    have he0 : e = false := by
      cases e
      · rfl
      · have := hf.2.2.2.1 hee; omega
    subst he0
    simp only [Bool.false_and, Bool.false_eq_true, ↓reduceIte, Nat.add_zero] at hlv
    refine ⟨hmh', Or.inr ⟨h153, by simp only; omega, hb'⟩, ?_, ⟨L', hL', htall.trans ht0, ?_⟩,
      hox.kept hok, hsc39 hsc⟩
    · simp only
      rw [htk, htm, hh2]
      omega
    · simp only
      apply UScalar.eq_of_val_eq
      rw [hlv, hLy, ite_eq_left h899, ite_eq_left (by omega)]

/-- `VBlankInLine`'s `hEnd`: a VBlank line's last dot leaves the next line in
VBlank, or, after line 153, line 0 at the scan's start. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vb_end (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kHB : KaniHBlank)
    (kS : ceres_core.rest.KaniStoreStart) {n : NetLine} {c : CerFull} {i : LineIn} (j : U8) {r}
    (hr : RL .vblank n c)
    (hl : ceres_core.rest.lineIdle (idleOf n).1 (idleOf n).2 (idleIn n i) = ok ((), r))
    (h905 : r.1.2.val = 905)
    (hre : ppu.display.objects.relation.scan_ended r.1.1 = ok true)
    (hrr : ceres_core.ppu.display.background.relation.rest.hblank_rest r.2 = ok true) :
    ∃ k, RL k (setIdle (lineRest n i) ((idleOf n).1, r)) (cerRest c j) := by
  obtain ⟨hp, hvi, hmh, hat, htm, ⟨L, hL, ht0, hLy⟩, hox, hsc⟩ := hr
  have hea := hvi.ended_at
  have hg := vb_guard hvi hmh hL hLy
  obtain ⟨he, hodd, hhi, hly⟩ := hvi
  have hh2 := lineIdle_h hl
  simp only [idleOf] at hh2 he hodd hhi hp hl hly hea
  obtain ⟨side', odd', hd, -, -, hsc39⟩ :=
    lineDot_hblank kE kEnd kH (i := i) he hodd hea hhi hp hl
  have h903 : n.h.val = 903 := by omega
  have hend : r.1.2 = 905#i32 := IScalar.eq_of_val_eq (by simp [h905])
  have h7 : nextHOr c.mh = (-7)#i32 := nextHOr_903 (by rw [hmh]; exact h903)
  have hN : setIdle (endLine ⟨side', r.1.2, r.2, odd', n.line, n.oamX, n.oamY, n.oamT, n.oamA, n.vram, n.index, n.reading, n.regs⟩) (n.line, r) =
      ⟨{ side' with scan := r.1.1, slots := ppu.display.objects.relation.NO_SPRITES },
        (-7)#i32, r.2, odd', { n.line with ly := nextLy n.line.ly }, n.oamX, n.oamY, n.oamT, n.oamA, n.vram, n.index, n.reading, n.regs⟩ := by
    simp [setIdle, endLine, hend]
  rw [lineRest_eq hd]
  simp only [idleOf]
  rw [hN]
  have hLy' : L.ly = nextLy n.line.ly := by rw [hLy, ite_eq_left (by omega)]
  have hcl := line_of_ly hL
  have hsc' := hsc39 hsc
  by_cases h153 : n.line.ly.val = 153
  · have hin : inScan c.mh = false := by
      simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
      intro _
      rw [hmh]
      omega
    have hb : hblank_at c.ppu = ok true := by
      rcases hat with hv | ⟨-, -, hb⟩
      · exfalso
        obtain ⟨-, -, h143, -⟩ := vblank_facts hv
        have h0 : (nextLy n.line.ly).val = 0 := by rw [nextLy_val']; simp [h153]
        rw [← hcl, hLy', h0] at h143
        omega
      · exact hb
    obtain ⟨p', ints', -, hdot, hcase, htk, -, hok, L0, L', e, e', hL0, hL', hee, -, htall,
      hlv⟩ := cer_hblank kHB j hin hb
    rw [cerRest_eq hdot, h7]
    rw [hL] at hL0
    obtain rfl := Result.ok_injective hL0
    have hf := hblank_facts hb
    have hst : c.ppu.pace.state ≠ .OamScanObject := fun e => by have := hf.2.2.1.2 e; omega
    rcases hcase with ⟨hs', -⟩ | ⟨-, hb'⟩
    · exact absurd hs' hst
    have htk := htk (by omega) (by omega)
    have he0 : e = false := by
      cases e
      · rfl
      · have := hf.2.2.2.1 hee; omega
    subst he0
    simp only [Bool.false_and, Bool.false_eq_true, ↓reduceIte, Nat.add_zero] at hlv
    have hLL : L' = { n.line with ly := nextLy n.line.ly } :=
      line_eq_of (by simp only; rw [htall, ht0]) (by simp only; rw [hlv, hLy'])
    have h0 : (nextLy n.line.ly).val = 0 := by rw [nextLy_val']; simp [h153]
    exact ⟨.scan, start_rel kS hre hrr hsc' (by simp only; omega) hb'
      (by rw [htk, htm, h903]; omega) (by rw [hL', hLL]) (hox.kept hok)⟩
  · have hv : ppu.display.glue.vblank.vblank_at c.ppu = ok true := by
      rcases hat with hv | ⟨h153', -, -⟩
      · exact hv
      · exact absurd h153' h153
    obtain ⟨p', ints', -, hdot, hcase, htk, hok, L1, L', hL1, hL', ht', hl'⟩ :=
      cer_vblank kV j hg hv
    rw [cerRest_eq hdot, h7]
    rw [hL] at hL1
    obtain rfl := Result.ok_injective hL1
    obtain ⟨-, -, -, -, -, hfe⟩ := vblank_facts hv
    have ht902 : ceres_core.glue.lineClock c.ppu = 902 := by rw [htm, h903]; omega
    have hv' : ppu.display.glue.vblank.vblank_at p' = ok true := by
      rcases hcase with ⟨hf, hw1, -⟩ | ⟨-, hv'⟩
      · have := (hfe hf hw1).1
        omega
      · exact hv'
    have hly152 : n.line.ly.val < 153 := by
      rcases hly with h | h <;> omega
    have hny := nextLy_val hly152
    refine ⟨.vblank, Or.inl hrr, ⟨hre, by simp [idleOf], by simp [idleOf],
      Or.inr ⟨?_, ?_, by simp [idleOf]⟩⟩, rfl, Or.inl hv', ?_, ⟨L', hL', ht'.trans ht0, ?_⟩,
      hox.kept hok, hsc'⟩
    · simp only [idleOf]
      rw [hny]
      rcases hly with h | h <;> omega
    · simp only [idleOf]
      rw [hny]
      omega
    · simp only
      rw [htk, ht902]
      decide
    · simp only
      apply UScalar.eq_of_val_eq
      rw [hl', ite_eq_right (by omega), hLy']
      simp

/-- How the line holds the pipeline, and the rest, in VBlank. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
noncomputable def vblankInLine (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kV : KaniVBlank) (kHB : KaniHBlank) (kS : ceres_core.rest.KaniStoreStart) :
    VBlankInLine lineDot cerFullDot RDI RL where
  ph := idleOf
  setH := setIdle
  idleN := idleIn
  restN := lineRest
  restC := cerRest
  out := false
  G := VBlankG
  hGetH n x h := idleOf_setIdle n x h
  hRV _ _ := Iff.rfl
  hN _ _ _ _ hr hl := vblank_dot_line kE kEnd kH hr.1 hr.2.1 hl
  hC _ _ j hr := vb_dot kV kHB j hr
  hStay _ _ _ j _ _ hr hl h903 := vb_stay kE kEnd kH kV kHB j hr hl h903
  hEnd _ _ _ j _ _ hr hl h905 hre hrr := vb_end kE kEnd kH kV kHB kS j hr hl h905 hre hrr

/-! ### The line -/

/-- The netlist's line against ceres's, a dot at a time: from any pair the
line's relation holds, in whichever phase, a dot of each on dot inputs
with the same mixer's SCX gives the same output into a pair the relation
holds again, in its phase or the next, or is a known difference of the
line's. The phases come from the scan's, mode 3's and HBlank's Kani
claims (`phases_with_hblank`), ceres's side from the glue's. -/
theorem line_phases (kStep : ceres_core.scan.KaniScanStep) (kLead : ceres_core.scan.KaniScanLeadIn)
    (kTail : ceres_core.scan.KaniScanTail) (kRest : ceres_core.rest.KaniRestScan)
    (kF : ceres_core.rest.KaniScanFlags) (kX : ceres_core.rest.KaniScanKeepsXs)
    (kS : ceres_core.rest.KaniStoreEdge) (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kani : ceres_core.mode3.Mode3Dot) (kStart : ceres_core.mode3.KaniMode3Start)
    (kR : ceres_core.mode3.KaniRuns) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kRD : KaniDrawnRests) (kHB : KaniHBlank)
    (kSG : KaniScanGlue) (kMR : KaniModelReads) (kST : ceres_core.glue.KaniScanTail)
    (kSS : ceres_core.rest.KaniStoreStart) (kV : KaniVBlank)
    (kLR : ceres_core.mode3.KaniStartLoopReady) (kSR : ceres_core.mode3.KaniStartReady) :
    ∀ k, StepsInto lineDot cerFullDot RDI (fun o p => o = p) KDot (RL k)
      (fun n c => ∃ k', RL k' n c) :=
  phases_with_vblank kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR
    (scanInLine kHB kSG kMR kST kLR kSR kTail) (mode3InLine kE kEnd kani kG kD kL kFL kRD)
    (hblankInLine kE kEnd kH kHB kSS) (vblankInLine kE kEnd kH kV kHB kSS)
    fun k h1 h2 h3 h4 h5 => by
      cases k
      · exact absurd rfl h1
      · exact absurd rfl h2
      · exact absurd rfl h3
      · exact absurd rfl h4
      · exact absurd rfl h5
      all_goals
        intro n c hr
        exact hr.elim


section

/-! ### The whole DMG on the real lines

The outline's blocks other than the line, as `Dmg.lean` has them. -/

variable {Lk : Type} {locksN : NetLine → Lk} {locksC : CerFull → Lk}
variable {Mn Mc AccN AccC MON MOC : Type}
variable {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
variable {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop} {RM : Mn → Mc → Prop}
variable {dotsN : AccN × MON → List LineIn} {dotsC : AccC × MOC → List U8}
variable {ended : Bool → Bool}
variable {Pn Pc SeenN SeenC : Type}
variable {perN : Pn → AccN × List Bool → Result (SeenN × Pn)}
variable {perC : Pc → AccC × List Bool → Result (SeenC × Pc)}
variable {RSeen : SeenN → SeenC → Prop} {KP : Pn → Pc → AccN × List Bool → AccC × List Bool → Prop}
variable {RP : Pn → Pc → Prop}
variable {Bn Bc BON BOC : Type}
variable {busN : Bn → AccN → Result (BON × Bn)} {busC : Bc → AccC → Result (BOC × Bc)}
variable {RBO : BON → BOC → Prop} {KBus : Bn → Bc → AccN → AccC → Prop} {RB : Bn → Bc → Prop}
variable {Jn Jc JON JOC X : Type}
variable {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
variable {RJO : JON → JOC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop} {RJ : Jn → Jc → Prop}
variable {An Ac AON AOC : Type}
variable {apuN : An → AccN → Result (AON × An)} {apuC : Ac → AccC → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → AccN → AccC → Prop} {RA : An → Ac → Prop}
variable {Cn Cc : Type}
variable {outN : Cn → X → AccN} {outC : Cc → X → AccC}
variable {RC : Cn → Cc → Prop}

/-- `dmg_agrees` on the real lines: the netlist's line and ceres's, with
the line's relation and known differences as this file has them, and
`hPhase` discharged (`line_phases`). What is left is the rest of the
outline's hypotheses (the locks, the memory, the dots of an M-cycle, the
M-cycle blocks, the bus's other blocks, the CPU). -/
theorem dmg_agrees_line (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kani : ceres_core.mode3.Mode3Dot)
    (kStart : ceres_core.mode3.KaniMode3Start) (kR : ceres_core.mode3.KaniRuns) (kG : KaniGlue)
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kRD : KaniDrawnRests)
    (kHB : KaniHBlank) (kSG : KaniScanGlue) (kMR : KaniModelReads)
    (kST : ceres_core.glue.KaniScanTail)
    (kSS : ceres_core.rest.KaniStoreStart) (kV : KaniVBlank)
    (kLR : ceres_core.mode3.KaniStartLoopReady) (kSR : ceres_core.mode3.KaniStartReady)
    (hLocks : ∀ n c, (∃ k, RL k n c) → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RM)
    (hDots : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → List.Forall₂ RDI (dotsN a) (dotsC b))
    (hPer : Steps perN perC
      (fun i j => RAcc i.1 j.1 ∧ List.Forall₂ (fun o p => o = p) i.2 j.2) RSeen KP RP)
    (hBusSide : Steps busN busC RAcc RBO KBus RB)
    (hJoySerial : Steps joyN joyC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RJO KJoy RJ)
    (hApu : Steps apuN apuC RAcc RAO KApu RA)
    {nextN : Cn → X → ((((Lk × MON × List Bool) × SeenN) × BON) × JON) × AON → Result Cn}
    {nextC : Cc → X → ((((Lk × MOC × List Bool) × SeenC) × BOC) × JOC) × AOC → Result Cc}
    (hOut : ∀ dn dc x y, RC dn dc → x = y → RAcc (outN dn x) (outC dc y))
    (hNext : ∀ dn dc (x y : X) o p, RC dn dc → x = y → BusOut RMO RSeen RBO RJO RAO o p →
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc y p = ok dc' ∧ RC dn' dc') :
    ∀ n c, RC n.1 c.1 →
      ((((((∃ k, RL k n.2.1.1.1.1.1 c.2.1.1.1.1.1) ∧ RM n.2.1.1.1.1.2 c.2.1.1.1.1.2) ∧
        RP n.2.1.1.1.2 c.2.1.1.1.2) ∧ RB n.2.1.1.2 c.2.1.1.2) ∧ RJ n.2.1.2 c.2.1.2) ∧
        RA n.2.2 c.2.2) →
      Agree
        (close (fun d x => (outN d x, x)) nextN
          (bus locksN lineDot dotsN memN ended perN busN joyN apuN))
        (close (fun d x => (outC d x, x)) nextC
          (bus locksC cerFullDot dotsC memC ended perC busC joyC apuC))
        (fun x y => x = y) (BusOut RMO RSeen RBO RJO RAO)
        (dmgK outN outC
          (busK locksN locksC lineDot cerFullDot dotsN dotsC memN memC ended perN perC
            busN busC joyN joyC (KDot · · · ·) KMem KP KBus KJoy KApu)) n c :=
  dmg_agrees
    (line_phases kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD kHB kSG
      kMR kST kSS kV kLR kSR)
    hLocks hMem hDots hPer hBusSide hJoySerial hApu hOut hNext

end

end ceres_core.sketch.dmg.line
