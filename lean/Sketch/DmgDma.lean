import Sketch.DmgOam
import Ceres.Bisim.LineDotDma
import Ceres.Bisim.LineLatches
open Aeneas Aeneas.Std Result

/-!
# The line beside an OAM DMA

The OAM DMA reaches the line in two ways: what the PPU sees of it (fields of
its bus, which the machine sets before each dot: the PPU leaves them as they
were, `same_dma` in `vblank_agrees`), and the bytes it writes to OAM. On the
netlist the pixel pipeline reads no OAM, and the scan alone looks at the DMA.

This file takes both in a dot where OAM's bytes matter to nothing the line
does: VBlank, where most games run their transfers, HBlank, mode 3 and the
LCD off. Elsewhere a DMA is a known difference (`KDma`): the scan's reads
beside one (`oam-scan-during-dma`, which `netlist_scan_dma` proves of whole
scans alone), line 0's after the LCD is turned on, and in mode 3 a DMA from
VRAM, whose fetches write OAM (`PpuCore::vram_read`), which the glue's
hooks do not have.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue.hblank (hblank_at)
open ceres_core.ppu.display.glue.vblank (vblank_at)
open ceres_core.ppu.display.glue.scan (line_of)
open ceres_core.ppu.display.glue.dma (DmaSeen)

/-- Related lines have the LCD on alike. -/
theorem rlcd_on {k : Phase} {l : NetLcdLine} {c : CerFull} (h : RLcd k l c) :
    lcdOn c.ppu = l.on := by
  cases k
  case off => rw [off_at_lcd h.2.2.1, h.1]
  case first => rw [(frame_lcd_off_from (first_at_frame h.2.2.2.1)).2, h.1]
  all_goals rw [rl_lcd_on h.2, h.1]

/-- The LCD off, the netlist's line is held at `h = 1`. -/
theorem rlcd_off_h {k : Phase} {l : NetLcdLine} {c : CerFull} (h : RLcd k l c)
    (hoff : l.on = false) : l.blocks.h.val = 1 := by
  cases k
  case off => simp [h.2.1.2.2.2]
  all_goals exact absurd h.1 (by simp [hoff])

/-- Ceres's dot outside the scan and mode 3, the PPU seeing the DMA `d`:
what it saw before is put back after the dot (the machine sets it again
before the next). -/
noncomputable def cerBeside (c : CerFull) (d : DmaSeen) : Result (Bool × CerFull) := do
  let (q, _) ← ppuDot (putDma c.ppu d) noInts
  let p' := putDma q (seenDma c.ppu)
  ok (false, { c with ppu := p', model := modelStart p', mh := nextHOr c.mh })

/-- In VBlank, the line's relation reads of ceres's state its PPU's state,
clock, line and OAM alone. -/
theorem rl_vblank_swap {n : NetLine} {c c' : CerFull} (hr : RL .vblank n c)
    (hmh : c'.mh = c.mh)
    (hat : vblank_at c'.ppu = ok true ∨
      (n.line.ly.val = 153 ∧ 899 ≤ n.h.val ∧ hblank_at c'.ppu = ok true))
    (hclk : lineClock c'.ppu = lineClock c.ppu) (hline : line_of c'.ppu = line_of c.ppu)
    (hoam : ∀ k, ppu.display.glue.oam_byte c'.ppu k = ppu.display.glue.oam_byte c.ppu k) :
    RL .vblank n c' := by
  obtain ⟨hp, hv, h1, -, h3, ⟨L, hL, hLt, hLy⟩, hxy, hsc⟩ := hr
  exact ⟨hp, hv, hmh.trans h1, hat, hclk.trans h3, ⟨L, hline.trans hL, hLt, hLy⟩,
    hxy.kept hoam, hsc⟩

/-- From VBlank's states short of `FrameEnd`'s run, a dot leaves the line in
VBlank: neither the scan nor mode 3 nor HBlank follows on those lines. -/
theorem vb_next {k : Phase} {n n' : NetLine} {c c1 : CerFull} {i : LineIn} {o}
    (hr : RL .vblank n c) (hv : vblank_at c.ppu = ok true)
    (hn : lineDot n i = ok (o, n')) (hmh : c1.mh = nextHOr c.mh)
    (hst : vblank_at c1.ppu = ok true ∨ hblank_at c1.ppu = ok true) (hr1 : RL k n' c1) :
    k = .vblank := by
  obtain ⟨-, ⟨-, hodd, hhi, hly⟩, h1, -, -, ⟨L, hL, -, hLy⟩, -, -⟩ := hr
  simp only [idleOf] at hodd hhi hly
  obtain ⟨m, rfl, hl, hline, -⟩ := lineDot_store hn
  have hm : m.h.val = n.h.val + 2 := lineStore_h hl
  -- LY of the line the dot leaves is a line of VBlank's, or 143's past the scan.
  have hm3 : m3State c1.ppu.pace.state = false := by
    rcases hst with h | h
    · exact vblank_not_m3 h
    · exact hblank_not_m3 h
  have hlyn : (143 = (endLine m).line.ly.val ∧ m.h.val ≠ 905) ∨ 144 ≤ (endLine m).line.ly.val := by
    by_cases he : m.h.val = 905
    · right
      have he' : m.h = 905#i32 := IScalar.eq_of_val_eq (by simpa using he)
      have : (endLine m).line.ly = nextLy n.line.ly := by simp [endLine, he', hline]
      rw [this, nextLy_val']
      have h899 : 899 ≤ n.h.val := by omega
      rw [ite_eq_left h899] at hLy
      obtain ⟨-, -, h143, -⟩ := vblank_facts hv
      rw [← line_of_ly hL, hLy, nextLy_val'] at h143
      exact by split_ifs at h143 ⊢ <;> rcases hly with h | h <;> omega
    · rw [endLine_of_ne he, hline]
      rcases hly with h | h
      · exact Or.inl ⟨h.1.symm, he⟩
      · exact Or.inr h.1
  cases k
  case vblank => rfl
  case scan =>
    exfalso
    obtain ⟨-, -, -, -, -, hlt, hp, -⟩ := hr1
    have hlt' : (endLine m).line.ly.val < 144 := by simpa using hlt
    rcases hlyn with ⟨h143, hne⟩ | h144
    · have h163 : 163 ≤ n.h.val := by
        rw [endLine_of_ne hne, hline] at h143
        rcases hly with h | h
        · exact h.2
        · omega
      have hmv : c1.mh.val = n.h.val + 2 := by
        rw [hmh, nextHOr_val (by rw [h1]; omega) (by rw [h1]; omega), h1]
      rcases hp with h | h | h | h | h
      · omega
      · omega
      · omega
      · omega
      · omega
    · omega
  case start => exact absurd hr1.2.2.2.1 (by simp [hm3])
  case mode3 => exact absurd hr1.2.2.2.1 (by simp [hm3])
  case hblank =>
    exfalso
    obtain ⟨-, -, -, -, -, hlt, -⟩ := hr1
    have hlt' : (endLine m).line.ly.val < 143 := by simpa using hlt
    omega
  case off => exact hr1.elim
  case first => exact hr1.elim

/-- A dot of VBlank beside an OAM DMA, on the line: the netlist's is the
line's, which the DMA does not reach, and ceres's leaves the relation. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vb_beside (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kHB : KaniHBlank)
    (kS : ceres_core.rest.KaniStoreStart) {n : NetLine} {c : CerFull} (i : LineIn) (d : DmaSeen)
    (hr : RL .vblank n c) (hv : vblank_at c.ppu = ok true) :
    ∃ n' c', lineDot n i = ok (false, n') ∧ cerBeside c d = ok (false, c') ∧ RL .vblank n' c' := by
  have hr0 := hr
  obtain ⟨-, hvi, hmh, -, htm, ⟨L, hL, -, hLy⟩, -⟩ := hr
  have hg := vb_guard hvi hmh hL hLy
  rcases vblank_phase (KDot := fun _ _ _ _ => False) kE kEnd kH
      (vblankInLine kE kEnd kH kV kHB kS) n c hr0 i i.2.2 rfl with
    h | ⟨o, n', p, c1, hn, hc, ho, k', hr1⟩
  · exact h.elim
  obtain ⟨p1, i1, -, hdot, hcase1, hclk1, hok1, L1, L1', hL1, hL1', ht1, hl1⟩ :=
    cer_vblank kV i.2.2 hg hv
  rw [hdot] at hc
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
  subst ho
  have hk : k' = .vblank := vb_next hr0 hv hn rfl
    (by rcases hcase1 with ⟨-, -, h⟩ | ⟨-, h⟩
        · exact Or.inr h
        · exact Or.inl h) hr1
  subst hk
  obtain ⟨q, i2, hq, -, p2, hp2, hcase2, hclk2, hok2, L2, L2', hL2, hL2', ht2, hl2⟩ :=
    vblank_beside kV hv noInts d
  refine ⟨n', { c with ppu := p2, model := modelStart p2, mh := nextHOr c.mh }, hn,
    by simp [cerBeside, hq, hp2], rl_vblank_swap hr1 rfl ?_ (hclk2.trans hclk1.symm) ?_
      fun k => (hok2 k).trans (hok1 k).symm⟩
  · rcases hcase2 with ⟨hs, hw, h2⟩ | ⟨-, h2⟩
    · -- `FrameEnd` ran: line 153, its dot from `897`.
      obtain ⟨h896, h153⟩ := (vblank_facts hv).2.2.2.2.2 hs hw
      obtain ⟨-, hodd, hhi, hly⟩ := hvi
      simp only [idleOf] at hodd hhi hly
      have h897 : n.h.val = 897 := by rw [h896] at htm; omega
      have hly153 : n.line.ly.val = 153 := by
        rw [ite_eq_right (by omega)] at hLy
        rw [← hLy, line_of_ly hL, h153]
      obtain ⟨m, rfl, hl, hline, -⟩ := lineDot_store hn
      have hm : m.h.val = n.h.val + 2 := lineStore_h hl
      rw [endLine_of_ne (by omega), hline]
      exact Or.inr ⟨hly153, by omega, h2⟩
    · exact Or.inl h2
  · rw [hL1] at hL2
    obtain rfl := Result.ok_injective hL2
    show line_of p2 = line_of p1
    rw [hL1', hL2']
    exact congrArg ok (line_eq_of (by rw [ht1, ht2]) (by rw [hl1, hl2]))

/-! ### HBlank beside a DMA

HBlank's glue has the dot beside any DMA the PPU sees (`hblank_beside`),
with all that its dot without one has (`HbAfter`), so the dot beside one is
HBlank's phase again with ceres's dot `cerBeside` (`hblankBeside`); the
netlist's dot is the line's, which the DMA does not reach
(`dma-outside-the-scan`). -/

/-- Ceres's state after its dot beside the DMA `d` (or, should it not go
through, `c`). -/
noncomputable def besideRest (c : CerFull) (d : DmaSeen) : CerFull :=
  haveI := Classical.propDecidable
  if h : ∃ x, cerBeside c d = ok x then h.choose.2 else c

theorem besideRest_eq {c : CerFull} {d : DmaSeen} {o c'} (h : cerBeside c d = ok (o, c')) :
    besideRest c d = c' := by
  have he : ∃ x, cerBeside c d = ok x := ⟨(o, c'), h⟩
  unfold besideRest
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact congrArg Prod.snd (Result.ok_injective (he.choose_spec.symm.trans h))

/-- In HBlank, ceres's dot beside a DMA draws nothing and leaves a PPU of
which `HbAfter` holds. -/
-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
-- @assumes glue-memories-through-hooks
theorem hb_beside_after (kHB : KaniHBlank) {n : NetLine} {c : CerFull} (d : DmaSeen)
    (hr : RL .hblank n c) :
    ∃ p', cerBeside c d = ok (false, hbNext c p') ∧ HbAfter c p' := by
  obtain ⟨-, -, -, hb, -⟩ := hr
  obtain ⟨q, i', hq, -, p', rfl, hcase, htk, -, hok, hline⟩ := hblank_beside kHB hb noInts d
  refine ⟨_, by simp [cerBeside, hq, hbNext], fun hs => ?_, htk, hok, hline⟩
  rcases hcase with ⟨hs', -⟩ | ⟨-, hb'⟩
  · exact absurd hs' hs
  · exact hb'

/-- HBlank's phase with ceres's dot beside a DMA. -/
noncomputable def hblankBeside (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kHB : KaniHBlank) (kS : ceres_core.rest.KaniStoreStart) :
    HBlankInLine lineDot cerBeside (fun _ _ => True) RL where
  ph := idleOf
  setH := setIdle
  idleN := idleIn
  restN := lineRest
  restC := besideRest
  out := false
  G := HBlankG
  hGetH n x h := idleOf_setIdle n x h
  hRH _ _ := Iff.rfl
  hN _ _ _ _ hr hl := hblank_dot_line kE kEnd kH hr.1 hr.2.1 hl
  hC _ _ d hr := by
    obtain ⟨p', hc, -⟩ := hb_beside_after kHB d hr
    rw [besideRest_eq hc]
    exact hc
  hStay _ _ _ d _ _ hr hl h903 := by
    obtain ⟨p', hc, hA⟩ := hb_beside_after kHB d hr
    rw [besideRest_eq hc]
    exact hb_stay_of kE kEnd kH hr hl h903 hA
  hEnd _ _ _ d _ _ hr hl h905 hre hrr := by
    obtain ⟨p', hc, hA⟩ := hb_beside_after kHB d hr
    rw [besideRest_eq hc]
    exact hb_end_of kE kEnd kH kS hr hl h905 hre hrr hA

/-- A dot of HBlank beside an OAM DMA, on the line: the netlist's is the
line's, which the DMA does not reach, and ceres's leaves the relation. -/
-- @assumes pipeline-rests
-- @assumes scan-outputs
-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
-- @assumes glue-memories-through-hooks
theorem hb_beside (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kHB : KaniHBlank)
    (kS : ceres_core.rest.KaniStoreStart) {n : NetLine} {c : CerFull} (i : LineIn) (d : DmaSeen)
    (hr : RL .hblank n c) :
    ∃ n' c', lineDot n i = ok (false, n') ∧ cerBeside c d = ok (false, c') ∧ ∃ k', RL k' n' c' := by
  rcases hblank_phase (KDot := fun _ _ _ _ => False) kE kEnd kH
      (hblankBeside kE kEnd kH kHB kS) n c hr i d trivial with
    h | ⟨o, n', p, c', hn, hc, ho, hr'⟩
  · exact h.elim
  have hc' := (hblankBeside kE kEnd kH kHB kS).hC n c d hr
  rw [hc] at hc'
  obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective hc')
  subst ho
  exact ⟨n', c', hn, hc, hr'⟩

/-! ### Mode 3 beside a DMA

Mode 3's phase with ceres's dot beside a DMA (`mode3InLineD`): the
netlist's dot is the line's, which the DMA does not reach
(`dma-outside-the-scan`); ceres's is `cerM3Beside`, a DMA from VRAM left
out (`KDotD`). -/

/-- A dot of mode 3 beside an OAM DMA, on the line. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
theorem m3_beside (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kani : ceres_core.mode3.KaniMode3Dot) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kR : KaniDrawnRests) (kRuns : ceres_core.mode3.KaniRuns) :
    StepsInto lineDot cerM3Beside RDIDm (fun o p => o = p) KDotD (RL .mode3)
      (fun n c => ∃ k', RL k' n c) :=
  mode3_phase kani kRuns kE (mode3InLineD kE kEnd kani kG kD kL kFL kR)

/-- Mode 3's first dot beside an OAM DMA, on the line. -/
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
-- @assumes lead-in-restarts-few
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes dma-seen-is-input
-- @assumes dma-outside-the-scan
theorem start_beside (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kani : ceres_core.mode3.KaniMode3Dot) (kStart : ceres_core.mode3.KaniMode3Start)
    (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kR : KaniDrawnRests) (kRuns : ceres_core.mode3.KaniRuns) :
    StepsInto lineDot cerM3Beside RDIDm (fun o p => o = p) KDotD (RL .start)
      (fun n c => ∃ k', RL k' n c) :=
  start_phase kStart kRuns kE (mode3InLineD kE kEnd kani kG kD kL kFL kR)

open ceres_core.oam_write (setOam setBytes) in
/-- A plain write of OAM's byte keeps HBlank's glue: `hblank_at` reads no
byte of OAM. -/
theorem setOam_hblank_at (p : ppu.Ppu) (k : Nat) (v : U8) :
    hblank_at (setOam p k v) = hblank_at p := by
  simp only [hblank_at, ppu.display.glue.hblank.hblank_line_at,
    ppu.display.glue.scan.scan_frame, ppu.display.glue.scan.frame_ok,
    ppu.display.glue.scan.line_ready, ppu.display.glue.scan.ended_ready,
    ppu.display.glue.oam_locks_at, ppu.display.glue.hblank.run_at, ppu.display.glue.line_clock,
    ppu.display.glue.clock_lead, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, setOam, bind_ok]
  rfl

open ceres_core.oam_write (setOam) in
/-- In HBlank the DMA's write on both sides, OAM's byte set alone (whatever
ceres's CPU locks and the OAM bug's row, which the DMA does not reach),
keeps the line's relation. -/
theorem rl_hblank_set {l : NetLcdLine} {c : CerFull} {w : OamWr} (hr : RLcd .hblank l c)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184) :
    RLcd .hblank (netWrite l w) { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } := by
  obtain ⟨hs, hh, hp, ho, hl⟩ := netWriteB_fields l.blocks w
  obtain ⟨eL, eC, -⟩ := setOam_line c.ppu (w.1.val - 65024) w.2
  obtain ⟨hon, hrest, hidle, ⟨c1, hat, hclk, hly, hL, hxy, hsc⟩⟩ := hr
  have hio : idleOf (netWriteB l.blocks w) = idleOf l.blocks := by
    simp only [idleOf, hs, hh, hp, hl]
  have hon' : (netWrite l w).on = true := by rw [netWrite_on]; exact hon
  simp only [RLcd, hon', netWrite_blocks]
  refine ⟨trivial, by rw [hio]; exact hrest, by rw [hio]; exact hidle, ?_⟩
  unfold HBlankG
  rw [hh, hl, hs]
  exact ⟨c1, by rw [setOam_hblank_at]; exact hat, by rw [eC]; exact hclk, hly, by rw [eL]; exact hL,
    oamCopy_write hxy hlo hhi, hsc⟩


open ceres_core.oam_write (setOam) in
/-- A plain write of OAM's byte keeps mode 3's glue: none of these reads
a byte of OAM. -/
theorem setOam_loop_of (p : ppu.Ppu) (k : Nat) (v : U8) :
    ppu.display.glue.loop_of (setOam p k v) = ppu.display.glue.loop_of p := by
  simp only [ppu.display.glue.loop_of, ppu.display.glue.copy_pace,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, setOam, bind_ok,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled]
  rfl

open ceres_core.oam_write (setOam) in
theorem setOam_registers (p : ppu.Ppu) (k : Nat) (v : U8) :
    ppu.display.glue.registers (setOam p k v) = ppu.display.glue.registers p := by
  simp only [ppu.display.glue.registers, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
    setOam, bind_ok]

open ceres_core.oam_write (setOam) in
theorem setOam_first_dot (p : ppu.Ppu) (k : Nat) (v : U8) :
    ppu.display.glue.first_dot (setOam p k v) = ppu.display.glue.first_dot p := by
  simp only [ppu.display.glue.first_dot, ppu.display.glue.starts_loop, ppu.display.pos,
    setOam]
  rfl

open ceres_core.oam_write (setOam) in
theorem setOam_dot_done (p : ppu.Ppu) (k : Nat) (v : U8) :
    ppu.display.glue.dot_done (setOam p k v) = ppu.display.glue.dot_done p := by
  simp only [ppu.display.glue.dot_done, ppu.display.glue.in_frame, ppu.display.glue.clock_at,
    ppu.display.glue.scan.ended_ready, ppu.display.glue.oam_locks_at,
    ppu.display.glue.oam_locks_of, ppu.display.glue.oam_row_of, ppu.display.glue.clock_lead,
    ppu.display.glue.lead_fits, ppu.display.glue.object_ready, ppu.display.glue.loop_of,
    ppu.display.glue.copy_pace,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.mixer_scx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.objects_enabled,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3Ppu.window_enabled,
    ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, setOam, bind_ok]
  rfl

section
open ceres_core.oam_write (setOam)

/-- The write leaves the PPU's pace. -/
theorem setOam_pace (p : ppu.Ppu) (k : Nat) (v : U8) : (setOam p k v).pace = p.pace := rfl

/-- Ceres's line between two dots of mode 3 is as it was after the write. -/
theorem cerInv_set (c : CerFull) (k : Nat) (v : U8) :
    CerInv (toLine { c with ppu := setOam c.ppu k v }) ↔ CerInv (toLine c) := by
  simp only [CerInv, toLine, setOam_dot_done, setOam_registers, setOam_loop_of]

/-- So is ceres's line at mode 3's first dot. -/
theorem cerStartInv_set (c : CerFull) (k : Nat) (v : U8) :
    CerStartInv (toLine { c with ppu := setOam c.ppu k v }) ↔ CerStartInv (toLine c) := by
  simp only [CerStartInv, toLine, setOam_dot_done, setOam_loop_of, setOam_first_dot, setOam_pace]

/-- The DMA's write on both sides keeps mode 3's relation's rest. -/
theorem m3f_set {b : NetLine} {c : CerFull} {w : OamWr} (hm : M3F b c)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184) :
    M3F (netWriteB b w) { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } := by
  obtain ⟨hs, hh, hp, ho, hl⟩ := netWriteB_fields b w
  obtain ⟨eL, eC, -⟩ := setOam_line c.ppu (w.1.val - 65024) w.2
  obtain ⟨m1, m2, m3, m4, m5, m6, m7, m8, m9, m10, m11, m12⟩ := hm
  unfold M3F
  dsimp only
  rw [hh, hl, hs]
  refine ⟨m1, m2, by rw [eL]; exact m3, m4, m5, fun h => (cerStartInv_set c _ _).2 (m6 h),
    fun h => (cerInv_set c _ _).2 (m7 h), oamCopy_write m8 hlo hhi, m9, m10, m11, m12⟩

/-- In mode 3 the DMA's write on both sides keeps the line's relation: none
of ceres's glue reads a byte of OAM, and the netlist's line keeps its
fields. -/
theorem rl_mode3_set {l : NetLcdLine} {c : CerFull} {w : OamWr} (hr : RLcd .mode3 l c)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184) :
    RLcd .mode3 (netWrite l w) { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } := by
  obtain ⟨hon, hrel, hsi, hm⟩ := hr
  have hon' : (netWrite l w).on = true := by rw [netWrite_on]; exact hon
  have hf : fedOf (netWriteB l.blocks w) = fedOf l.blocks := by
    obtain ⟨hs, hh, hp, -, hl⟩ := netWriteB_fields l.blocks w
    unfold fedOf; rw [hs, hh, hp, hl]
  simp only [RLcd, RL, netWrite_blocks, hf]
  exact ⟨hon', hrel, hsi, m3f_set hm hlo hhi⟩

/-- The same at mode 3's first dot. -/
theorem rl_start_set {l : NetLcdLine} {c : CerFull} {w : OamWr} (hr : RLcd .start l c)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184) :
    RLcd .start (netWrite l w) { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } := by
  obtain ⟨hon, hst, ⟨hsi, hle⟩, hm⟩ := hr
  have hon' : (netWrite l w).on = true := by rw [netWrite_on]; exact hon
  have hf : fedOf (netWriteB l.blocks w) = fedOf l.blocks := by
    obtain ⟨hs, hh, hp, -, hl⟩ := netWriteB_fields l.blocks w
    unfold fedOf; rw [hs, hh, hp, hl]
  simp only [RLcd, RL, netWrite_blocks, hf]
  exact ⟨hon', hst, ⟨hsi, hle⟩, m3f_set hm hlo hhi⟩

end

/-- At mode 3's start, the scan done, ceres's state machine is at
`Mode3Start`. -/
theorem mode3_start_state {p : ppu.Ppu} {c : ppu.display.objects.relation.CeresSide}
    (h : ppu.display.glue.scan.mode3_start_at p c = ok true) : m3State p.pace.state = true := by
  obtain ⟨l, -, hinv⟩ := mode3_start_inv h
  rcases hinv.2.2.2 with ⟨-, -, hst⟩ | ⟨-, -, hst⟩
  · have e : p.pace.state = .Mode3Start := hst
    simp [m3State, e]
  · have e : p.pace.state = .FirstLineVramLock := hst
    simp [m3State, e]

/-! ### The DMA's write to OAM -/

open ceres_core.oam_write (setOam setBytes) in
/-- Ceres's DMA write to OAM sets its byte, and what the PPU sees the DMA
copied (`dma_byte`, which `putDma` holds): OAM's `setOam`. -/
theorem dma_write_eq {p : ppu.Ppu} {addr : U16} {v : U8} (hlo : 65024 ≤ addr.val)
    (hhi : addr.val < 65184) :
    ppu.oam.PpuCore.write_oam_by_dma p.core addr v =
      ok (putDma (setOam p (addr.val - 65024) v) { seenDma p with byte := v }).core := by
  have hlow : (addr &&& 255#u16).val = addr.val - 65024 := by
    rw [UScalar.val_and]
    simp only [show (255#u16 : U16).val = 255 from rfl]
    rw [Nat.and_two_pow_sub_one_eq_mod _ 8]
    omega
  have hidx : (UScalar.cast .Usize (addr &&& 255#u16)).val = addr.val - 65024 := by
    rw [UScalar.cast_val_eq, hlow]
    apply Nat.mod_eq_of_lt
    have := addr.hBounds
    scalar_tac
  have hlen : p.core.oam.bytes.val.length = 160 := by simp
  have hup : Array.update p.core.oam.bytes (UScalar.cast .Usize (addr &&& 255#u16)) v =
      ok (.from (p.core.oam.bytes.val.set (addr.val - 65024) v) (by simp)) := by
    have hlt : addr.val - 65024 < p.core.oam.bytes.val.length := by rw [hlen]; omega
    have hget := List.getElem?_eq_getElem hlt
    unfold Array.update
    simp only [hidx, Array.getElem?_Usize_eq, hget]
  simp [ppu.oam.PpuCore.write_oam_by_dma, ppu.oam.Oam.write, lift, hup,
    ppu.display.bus.PpuCore.set_dma_byte, putDma, setOam, setBytes, seenDma]

/-- The states where the search is on no row of OAM. -/
def noRow : ppu.display.state.State → Bool
  | .LineOamWriteLock | .LineLy | .OamScanStart | .OamScanNext | .OamScanObject => false
  | _ => true

/-- There, the row ceres's search accessed is none. -/
theorem row_none {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true)
    (hs : noRow p.pace.state = true) : p.pace.objs.accessed_oam_row = 255#u8 := by
  unfold ppu.display.glue.oam_locks_at at hl
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  obtain ⟨a, ha, hl⟩ := bind_eq_ok hl
  obtain ⟨row, hrow, hl⟩ := bind_eq_ok hl
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hl
  have hr : a = row := hl.2
  unfold ppu.display.glue.oam_row_of at hrow
  have hrow' : row = core.convert.num.FromU16U8.from ppu.oam_bug.NO_ROW := by
    clear hl hr ha
    revert hrow hs
    generalize p.pace.state = s
    intro h1 h2
    cases s <;> first
      | exact (Result.ok_injective h2).symm
      | exact absurd h1 Bool.false_ne_true
  subst hr
  have ha' := Result.ok_injective ha
  rw [← ha'] at hrow'
  apply UScalar.eq_of_val_eq
  have := congrArg UScalar.val hrow'
  simpa [ppu.oam_bug.NO_ROW] using this

/-- With the LCD off, ceres's state machine is at `LcdOn`, OAM's locks as
the state has them. -/
theorem off_parts {p : ppu.Ppu} (h : ppu.display.glue.lcd.off_at p = ok true) :
    p.pace.state = .LcdOn ∧ ppu.display.glue.oam_locks_at p = ok true := by
  unfold ppu.display.glue.lcd.off_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨s, b1⟩, hsb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b6, hb6, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hb1 : b1 = true := by tauto
  have hb6t : b6 = true := h.2
  subst hb1 hb6t
  have hs : p.pace.state = .LcdOn := by
    cases hs : p.pace.state <;> simp [hs] at hsb
    rfl
  refine ⟨hs, ?_⟩
  have hs' : s = p.pace.state := by
    rw [hs] at hsb ⊢
    simpa using (Prod.mk.inj (Result.ok_injective hsb)).1.symm
  subst hs'
  exact hb6

/-- In VBlank and with the LCD off, the DMA's write on both sides keeps the
relation (the CPU's write there sets the byte alone, `write_plain`). -/
-- @assumes glue-memories-through-hooks
theorem dma_write_rel (kW : ceres_core.oam_write.KaniWriteKeeps) {k : Phase} {l : NetLcdLine} {c : CerFull} {w : OamWr}
    (hk : (k = .vblank ∧ vblank_at c.ppu = ok true) ∨ k = .off) (hr : RLcd k l c)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184) :
    RLcd k (netWrite l w)
      { c with ppu := ceres_core.oam_write.setOam c.ppu (w.1.val - 65024) w.2 } := by
  have hw : c.ppu.core.model = .DmgB ∧ c.ppu.core.d.cpu.oam_write_blocked = false ∧
      c.ppu.pace.objs.accessed_oam_row = 255#u8 := by
    rcases hk with ⟨rfl, hv⟩ | rfl
    · have hf := vblank_at_frame hv
      have hst := (vblank_facts hv).2.2.2.2.1
      refine ⟨frame_model hf, (write_lock (frame_locks hf)).1 ?_, row_none (frame_locks hf) ?_⟩ <;>
        rcases hst with e | e | e | e | e | e | e | e | e | e | e | e | e | e <;>
          rw [e] <;> rfl
    · have hat := hr.2.2.1
      obtain ⟨hs, hl⟩ := off_parts hat
      exact ⟨off_model hat, off_unlocked hat, row_none hl (by simp [hs, noRow])⟩
  exact rlcd_write kW (by tauto) hr hlo hhi
    (ceres_core.oam_write.write_plain hlo hhi hw.1 hw.2.1 (by rw [hw.2.2]; decide)
      (by rw [hw.2.2]; decide))

/-! ### A dot with the DMA -/

/-- The line's dot's input with the OAM DMA's: none, or a DMA on (`some`),
with the byte it writes in the dot, if it does. -/
abbrev DIn := Option (Option OamWr) × WIn

/-- The same on ceres, with what the PPU sees of the DMA. -/
abbrev CerDIn := Option (DmaSeen × Option OamWr) × CerWIn

/-- OAM with the DMA's byte, if it writes one. -/
def netPut (l : NetLcdLine) : Option OamWr → NetLcdLine
  | none => l
  | some w => netWrite l w

/-- The same on ceres. -/
def cerPut (c : CerFull) : Option OamWr → CerFull
  | none => c
  | some w => { c with ppu := ceres_core.oam_write.setOam c.ppu (w.1.val - 65024) w.2 }

/-- The netlist's dot with the DMA: its write (OAM is its own, whatever the
CPU's access), taken at the dot's start, then the line's dot, which reads no
OAM where this is claimed. -/
def netDDot (l : NetLcdLine) (x : DIn) : Result (Bool × NetLcdLine) :=
  match x.1 with
  | none => netWDot l x.2
  | some w => netLcdDot (netPut l w) x.2.2

/-- The model's dot on the PPU as it sees the DMA `d`. -/
noncomputable def cerModelD (c : CerFull) (d : ppu.display.glue.dma.DmaSeen) :
    Result ppu.display.objects.relation.CeresSide :=
  if c.mh.val ≤ 151 then do
    let (_, p1, _) ← ppu.display.Ppu.unit_start (putDma c.ppu d) noInts
    ppu.display.glue.scan.model_dot p1 c.model c.mh
  else ppu.display.glue.scan.model_dot (putDma c.ppu d) c.model c.mh

/-- Ceres's dot in the scan beside the DMA `d`. -/
noncomputable def cerScanBeside (c : CerFull) (d : ppu.display.glue.dma.DmaSeen) :
    Result (Bool × CerFull) := do
  let m ← cerModelD c d
  let (q, _) ← ppuDot (putDma c.ppu d) noInts
  let p' := putDma q (seenDma c.ppu)
  ok (false, ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh⟩)

/-- Ceres's: the DMA's write, then the PPU's dot as it sees the DMA (in a
visible line's scan the scan's model beside it, `cerScanBeside`, as
`cerFullDot` takes it there; in mode 3's states past the scan ceres's
line's, `cerM3Beside`; elsewhere `cerBeside`), or, the LCD off, nothing. -/
noncomputable def cerDDot (c : CerFull) (y : CerDIn) : Result (Bool × CerFull) :=
  match y.1 with
  | none => cerWDot c y.2
  | some (d, w) =>
    if lcdOn c.ppu then
      (if inScan c.mh && decide (c.ppu.core.d.current_line.val < 144) then
        cerScanBeside (cerPut c w) d
      else if !inScan c.mh && m3State c.ppu.pace.state then cerM3Beside (cerPut c w) (y.2.2.2, d)
        else cerBeside (cerPut c w) d)
    else ok (false, cerPut c w)

/-- The DMA alike in a dot: on alike, with the same write; or off on the
netlist while ceres's PPU sees it running, writing nothing (the M-cycle where
the transfer ends, after its A edge, where the PPU sees the run before it). -/
def DmaAlike (a : Option (Option OamWr)) (b : Option (DmaSeen × Option OamWr)) : Prop :=
  a = b.map Prod.snd ∨ (a = none ∧ ∃ d, b = some (d, none))

/-- The same at the M-cycle's dot `d`: in its first, where the transfer runs
whenever the PPU sees it run, on alike. -/
def DmaAlikeAt (d : Fin 4) (a : Option (Option OamWr)) (b : Option (DmaSeen × Option OamWr)) :
    Prop :=
  a = b.map Prod.snd ∨ (d ≠ 0 ∧ a = none ∧ ∃ e, b = some (e, none))

theorem DmaAlikeAt.alike {d a b} (h : DmaAlikeAt d a b) : DmaAlike a b := by
  rcases h with h | ⟨-, h⟩
  · exact Or.inl h
  · exact Or.inr h

theorem DmaAlikeAt.zero {a b} (h : DmaAlikeAt 0 a b) : a = b.map Prod.snd := by
  rcases h with h | ⟨h, -⟩
  · exact h
  · exact absurd rfl h

/-- Related inputs: the DMA alike, to OAM; the dot's other inputs related. -/
def RDID (x : DIn) (y : CerDIn) : Prop :=
  DmaAlike x.1 y.1 ∧ (∀ w, x.1 = some (some w) → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
    RDIW x.2 y.2

/-- A DMA the line leaves out: beside a CPU's write to OAM or the LCD's
switch; at the end of line 153, where ceres's PPU is at line 0's start
(from `899`); in a visible line's scan, and line 0's after the LCD is
turned on; in mode 3, where its dot is a known difference of mode 3's
beside the DMA (`KDotD`: a DMA from VRAM among them). -/
def KDma (n : NetLcdLine) (c : CerFull) (x : DIn) (y : CerDIn) : Prop :=
  x.2.1 ≠ none ∨ x.2.2.1 ≠ n.on ∨
    (n.on = true ∧ n.blocks.line.ly.val = 153 ∧ 899 ≤ n.blocks.h.val) ∨
    RLcd .scan n c ∨ RLcd .first n c ∨
    ((RLcd .mode3 n c ∨ RLcd .start n c) ∧ ∃ d w, y.1 = some (d, w) ∧
      KDotD (netPut n w).blocks (cerPut c w) x.2.2.2 (y.2.2.2, d))

/-- Outside the scan's phases (HBlank, VBlank, mode 3, its start) ceres's
dot does not take the scan's branch. -/
theorem rl_noscan {k : Phase} {n : NetLine} {c : CerFull}
    (hk : k = .hblank ∨ k = .vblank ∨ k = .mode3 ∨ k = .start) (hr : RL k n c) :
    (inScan c.mh && decide (c.ppu.core.d.current_line.val < 144)) = false := by
  have hout : c.mh = n.h → 163 ≤ n.h.val →
      (inScan c.mh && decide (c.ppu.core.d.current_line.val < 144)) = false := by
    intro hmh hlo
    have : inScan c.mh = false := by
      simp only [inScan, decide_eq_false_iff_not, not_and, not_le]
      intro _
      rw [hmh]
      omega
    simp [this]
  rcases hk with rfl | rfl | rfl | rfl
  · obtain ⟨-, ⟨-, -, hlo, -⟩, hmh, -⟩ := hr
    exact hout hmh hlo
  · obtain ⟨-, hvi, hmh, -, -, ⟨L, hL, -, hLy⟩, -⟩ := hr
    exact vb_guard hvi hmh hL hLy
  · obtain ⟨-, ⟨-, -, hlo, -⟩, hmh, -⟩ := hr
    exact hout hmh hlo
  · obtain ⟨-, ⟨⟨-, -, hlo, -⟩, -⟩, hmh, -⟩ := hr
    exact hout hmh hlo

/-- A dot with the DMA on keeps the line's relation, but for `KDma`. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem dma_dot (kW : ceres_core.oam_write.KaniWriteKeeps) (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kHB : KaniHBlank)
    (kS : ceres_core.rest.KaniStoreStart) (kani : ceres_core.mode3.KaniMode3Dot)
    (kStart : ceres_core.mode3.KaniMode3Start) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kRD : KaniDrawnRests) (kRuns : ceres_core.mode3.KaniRuns)
    (hL : ∀ k, StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p) KLcd (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    {k : Phase} {n : NetLcdLine} {c : CerFull} {x : DIn} {y : CerDIn} {w : Option OamWr}
    (hr : RLcd k n c) (hi : RDID x y) (hx : x.1 = some w) (hK : ¬ KDma n c x y) :
    ∃ o n' c', netDDot n x = ok (o, n') ∧ cerDDot c y = ok (o, c') ∧ ∃ k', RLcd k' n' c' := by
  obtain ⟨hxy, hadr, hw, hlcd⟩ := hi
  have hbit : x.2.2.1 = n.on := by
    by_contra h
    exact hK (Or.inr (Or.inl h))
  have h153 : n.on = true → n.blocks.line.ly.val = 153 → n.blocks.h.val < 899 := by
    intro ho hl
    by_contra h
    exact hK (Or.inr (Or.inr (Or.inl ⟨ho, hl, by omega⟩)))
  replace hxy : x.1 = y.1.map Prod.snd := by
    rcases hxy with h | ⟨h, -⟩
    · exact h
    · rw [hx] at h; cases h
  obtain ⟨⟨d, w'⟩, hy, hdw⟩ : ∃ e, y.1 = some e ∧ e.2 = w := by
    rw [hx] at hxy
    cases h : y.1 with
    | none => rw [h] at hxy; cases hxy
    | some e => rw [h] at hxy; exact ⟨e, rfl, (Option.some.inj hxy).symm⟩
  simp only at hdw
  subst hdw
  have hput : ∀ {k : Phase}, (k = .vblank ∧ vblank_at c.ppu = ok true) ∨ k = .off →
      RLcd k n c → RLcd k (netPut n w') (cerPut c w') := by
    intro k hk h
    cases w' with
    | none => exact h
    | some v => exact dma_write_rel kW hk h (hadr v hx).1 (hadr v hx).2
  have hon := rlcd_on hr
  cases hb : n.on
  · -- The LCD off.
    have hk : k = .off := by cases k <;> first | rfl | exact absurd hr.1 (by simp [hb])
    subst hk
    have hr' := hput (Or.inr rfl) hr
    have hb' : (netPut n w').on = false := hr'.1
    rcases hL .off _ _ hr' x.2.2 y.2.2 hlcd with hk | ⟨o, n', p, c', hn, hc, ho, hr2⟩
    · exact absurd hk (by simp [KLcd, hb'])
    · have hxb : x.2.2.1 = false := by rw [hbit, hb]
      have hyb : y.2.2.1 = false := by rw [← hlcd.1, hxb]
      have hoff : lcdOn (cerPut c w').ppu = false := by rw [rlcd_on hr', hb']
      have hc' : cerLcdDot (cerPut c w') y.2.2 = ok (false, cerPut c w') := by
        simp [cerLcdDot, hoff, hyb]
      rw [hc'] at hc
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
      subst ho
      exact ⟨false, n', _, by simp [netDDot, hx, hn], by simp [cerDDot, hy, hon, hb], hr2⟩
  · -- The LCD on: by phase.
    have hxb : x.2.2.1 = true := by rw [hbit, hb]
    have hjd : RDIDm x.2.2.2 (y.2.2.2, d) := hlcd.2
    cases k
    case off => exact absurd hr.1 (by simp [hb])
    case first => exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl hr))))) hK
    case scan => exact absurd (Or.inr (Or.inr (Or.inr (Or.inl hr)))) hK
    case mode3 =>
      have hr' : RLcd .mode3 (netPut n w') (cerPut c w') := by
        cases w' with
        | none => exact hr
        | some v => exact rl_mode3_set hr (hadr v hx).1 (hadr v hx).2
      have hm3 : (!inScan c.mh && m3State c.ppu.pace.state) = true := by
        obtain ⟨h1, h2⟩ := m3_of hr.2.2.2
        simp [h1, h2]
      rcases m3_beside kE kEnd kani kG kD kL kFL kRD kRuns _ _ hr'.2 x.2.2.2 (y.2.2.2, d) hjd with
        hK' | ⟨o, n', p, c', hn, hc, ho, k', hr2⟩
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr ⟨Or.inl hr, d, w', hy, hK'⟩))))) hK
      subst ho
      refine ⟨o, ⟨n', true⟩, c', ?_, ?_, k', ?_⟩
      · simp [netDDot, hx, netLcdDot, hxb, hr'.1, hn]
      · simp [cerDDot, hy, hon, hb, hm3, hc, rl_noscan (Or.inr (Or.inr (Or.inl rfl))) hr.2]
      · cases k' <;> first | exact hr2.elim | exact ⟨rfl, hr2⟩
    case start =>
      have hr' : RLcd .start (netPut n w') (cerPut c w') := by
        cases w' with
        | none => exact hr
        | some v => exact rl_start_set hr (hadr v hx).1 (hadr v hx).2
      have hm3 : (!inScan c.mh && m3State c.ppu.pace.state) = true := by
        obtain ⟨h1, h2⟩ := m3_of hr.2.2.2
        simp [h1, h2]
      rcases start_beside kE kEnd kani kStart kG kD kL kFL kRD kRuns _ _ hr'.2 x.2.2.2 (y.2.2.2, d)
          hjd with
        hK' | ⟨o, n', p, c', hn, hc, ho, k', hr2⟩
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr ⟨Or.inr hr, d, w', hy, hK'⟩))))) hK
      subst ho
      refine ⟨o, ⟨n', true⟩, c', ?_, ?_, k', ?_⟩
      · simp [netDDot, hx, netLcdDot, hxb, hr'.1, hn]
      · simp [cerDDot, hy, hon, hb, hm3, hc, rl_noscan (Or.inr (Or.inr (Or.inr rfl))) hr.2]
      · cases k' <;> first | exact hr2.elim | exact ⟨rfl, hr2⟩
    case hblank =>
      have hm3 : m3State c.ppu.pace.state = false := hblank_not_m3 hr.2.2.2.2.1
      have hr' : RLcd .hblank (netPut n w') (cerPut c w') := by
        cases w' with
        | none => exact hr
        | some v => exact rl_hblank_set hr (hadr v hx).1 (hadr v hx).2
      obtain ⟨n', c', hn, hc, k', hr2⟩ := hb_beside kE kEnd kH kHB kS x.2.2.2 d hr'.2
      refine ⟨false, ⟨n', true⟩, c', ?_, ?_, k', ?_⟩
      · simp [netDDot, hx, netLcdDot, hxb, hr'.1, hn]
      · simp [cerDDot, hy, hon, hb, hm3, hc, rl_noscan (Or.inl rfl) hr.2]
      · cases k' <;> first | exact hr2.elim | exact ⟨rfl, hr2⟩
    case vblank =>
      have hm3 : m3State c.ppu.pace.state = false := by
        rcases hr.2.2.2.2.1 with h | ⟨-, -, h⟩
        · exact vblank_not_m3 h
        · exact hblank_not_m3 h
      have hvat : ∀ {m : NetLcdLine} {e : CerFull}, RLcd .vblank m e → m.blocks.line = n.blocks.line →
          m.blocks.h = n.blocks.h → vblank_at e.ppu = ok true := by
        intro m e h hl hh
        rcases h.2.2.2.2.1 with h | ⟨a, b, -⟩
        · exact h
        · rw [hl] at a; rw [hh] at b
          have := h153 hb a
          omega
      have hv := hvat hr rfl rfl
      have hr' := hput (Or.inl ⟨rfl, hv⟩) hr
      have hflds : (netPut n w').blocks.line = n.blocks.line ∧ (netPut n w').blocks.h = n.blocks.h := by
        cases w' with
        | none => exact ⟨rfl, rfl⟩
        | some v =>
          have hf := netWriteB_fields n.blocks v
          simp only [netPut, netWrite_blocks]
          exact ⟨hf.2.2.2.2, hf.2.1⟩
      have hv' := hvat hr' hflds.1 hflds.2
      obtain ⟨n', c', hn, hc, hr2⟩ := vb_beside kE kEnd kH kV kHB kS x.2.2.2 d hr'.2 hv'
      refine ⟨false, ⟨n', true⟩, c', ?_, ?_, .vblank, rfl, hr2⟩
      · simp [netDDot, hx, netLcdDot, hxb, hr'.1, hn]
      · simp [cerDDot, hy, hon, hb, hm3, hc, rl_noscan (Or.inr (Or.inl rfl)) hr.2]
/-! ### The netlist's OAM latches outside the scan

With the DMA running the netlist's dot changes its OAM latches where the
plain one would not (`ceres_core.linedot.lineDotD_run_idle`); the line's
relation does not read them outside the scan, nor at its first state. -/

section latches
open ceres_core.linedot ceres_core.bisim

/-- Outside the scan, the line's relation reads none of the netlist's OAM
latches. -/
theorem rl_latchesOnly {k : Phase} (hk : k ≠ .scan) {m m' : NetLine} {c : CerFull}
    (hl : LatchesOnly m m') (hr : RL k m c) : RL k m' c := by
  unfold LatchesOnly at hl
  generalize m'.side.latches = l at hl
  generalize m'.odd = o at hl
  subst hl
  cases k with
  | scan => exact absurd rfl hk
  | off => exact hr.elim
  | first => exact hr.elim
  | _ => exact hr

/-- The store's loop body, given a slot-equal netlist side: the body reads the slots only. -/
theorem store_body_slots {net net' : ppu.display.objects.relation.NetSide}
    {xs : Std.Array U8 10#usize} {oamX : Std.Array U8 40#usize} {h : I32} {ok1 : Bool}
    {i : Std.Usize} (hs : net'.slots = net.slots) (hi : i < 10#usize) :
    ppu.display.objects.relation.store_at_loop.body net' xs oamX h ok1 i =
      ppu.display.objects.relation.store_at_loop.body net xs oamX h ok1 i := by
  unfold ppu.display.objects.relation.store_at_loop.body
  simp only [if_pos hi, hs]

theorem store_body_ge {net : ppu.display.objects.relation.NetSide}
    {xs : Std.Array U8 10#usize} {oamX : Std.Array U8 40#usize} {h : I32} {ok1 : Bool}
    {i : Std.Usize} (hi : ¬ i < 10#usize) :
    ppu.display.objects.relation.store_at_loop.body net xs oamX h ok1 i =
      ok (.done (net, ok1)) := by
  unfold ppu.display.objects.relation.store_at_loop.body
  simp only [if_neg hi]

theorem store_body_lt {net : ppu.display.objects.relation.NetSide}
    {xs : Std.Array U8 10#usize} {oamX : Std.Array U8 40#usize} {h : I32} {ok1 : Bool}
    {i : Std.Usize} {r : ControlFlow (Bool × Std.Usize) (ppu.display.objects.relation.NetSide × Bool)}
    (hi : i < 10#usize)
    (hr : ppu.display.objects.relation.store_at_loop.body net xs oamX h ok1 i = ok r) :
    ∃ (b1 : Bool) (s1 : Std.Usize), r = .cont (b1, s1) ∧ s1.val = i.val + 1 := by
  unfold ppu.display.objects.relation.store_at_loop.body at hr
  rw [if_pos hi] at hr
  obtain ⟨_, -, hr⟩ := bind_eq_ok hr
  obtain ⟨_, -, hr⟩ := bind_eq_ok hr
  obtain ⟨_, -, hr⟩ := bind_eq_ok hr
  obtain ⟨_, -, hr⟩ := bind_eq_ok hr
  obtain ⟨i2, hi2, hr⟩ := bind_eq_ok hr
  obtain rfl := Result.ok_injective hr
  refine ⟨_, i2, rfl, ?_⟩
  have := ceres_core.scan.spec_ok_exists (UScalar.add_spec (x := i) (y := 1#usize) (by scalar_tac))
  obtain ⟨z, hz, hzv⟩ := this
  rw [hi2] at hz
  obtain rfl := Result.ok_injective hz
  simpa using hzv

/-- The store's loop, from a netlist side with the same slots: it returns the side it is given,
so the same result, with the side's latches (and the rest) as they are. -/
theorem store_loop_latches {net net' : ppu.display.objects.relation.NetSide}
    {xs : Std.Array U8 10#usize} {oamX : Std.Array U8 40#usize} {h : I32}
    (hs : net'.slots = net.slots) :
    ∀ (n : Nat) (ok1 : Bool) (i : Std.Usize) (b : Bool), 10 - i.val ≤ n →
      ppu.display.objects.relation.store_at_loop net xs oamX h ok1 i = ok (net, b) →
      ppu.display.objects.relation.store_at_loop net' xs oamX h ok1 i = ok (net', b) := by
  have ge : ∀ (ok1 : Bool) (i : Std.Usize) (b : Bool), ¬ i < 10#usize →
      ppu.display.objects.relation.store_at_loop net xs oamX h ok1 i = ok (net, b) →
      ppu.display.objects.relation.store_at_loop net' xs oamX h ok1 i = ok (net', b) := by
    intro ok1 i b hi hl
    rw [ceres_core.sketch.dmg.line.store_at_loop_step] at hl
    rw [ceres_core.sketch.dmg.line.store_at_loop_step]
    rw [store_body_ge hi] at hl
    rw [store_body_ge hi]
    simp only [bind_ok, Result.ok.injEq, Prod.mk.injEq, true_and] at hl ⊢
    exact hl
  intro n
  induction n with
  | zero =>
    intro ok1 i b hi hl
    have hi10 : ¬ i < 10#usize := by
      intro h10
      have : i.val < 10 := by scalar_tac
      omega
    exact ge ok1 i b hi10 hl
  | succ n ih =>
    intro ok1 i b hi hl
    by_cases hi10 : i < 10#usize
    · rw [ceres_core.sketch.dmg.line.store_at_loop_step] at hl
      rw [ceres_core.sketch.dmg.line.store_at_loop_step]
      rw [store_body_slots hs hi10]
      obtain ⟨r, hr, hl⟩ := bind_eq_ok hl
      obtain ⟨b1, s1, rfl, hv⟩ := store_body_lt hi10 hr
      rw [hr]
      have h10 : i.val < 10 := by scalar_tac
      simp only [bind_ok] at hl ⊢
      exact ih b1 s1 b (by omega) hl
    · exact ge ok1 i b hi10 hl

/-- The store at `hp = -8` (the scan's first edge's half dot): the same as on a side with
the same slots, scanned and scan, whatever its latches (`store_at` reads none of them). -/
theorem store_at_lead_latches {net : ppu.display.objects.relation.NetSide}
    {l : ceres_netlist.oam.NetOamLatches} {odd odd' : ceres_netlist.oam.NetOamLatches}
    {xs : Std.Array U8 10#usize} {oamX : Std.Array U8 40#usize} {hp : I32}
    (hh : hp.val = -8)
    (h0 : ppu.display.objects.relation.store_at net odd xs oamX hp = ok true) :
    ppu.display.objects.relation.store_at { net with latches := l } odd' xs oamX hp = ok true := by
  unfold ppu.display.objects.relation.store_at at h0 ⊢
  obtain ⟨⟨net1, ok1⟩, hl, h1⟩ := bind_eq_ok h0
  have e := ceres_core.sketch.dmg.line.store_at_loop_net hl
  subst e
  rw [store_loop_latches (net := net1) (net' := { net1 with latches := l }) rfl 10 true 0#usize ok1 (by simp) hl]
  have a1 : decide (hp ≤ (-6)#i32) = true := decide_eq_true (by scalar_tac)
  have a2 : decide (hp ≤ (-3)#i32) = true := decide_eq_true (by scalar_tac)
  simp only [bind_ok, a1, a2, Bool.true_or, Bool.or_true] at h1 ⊢
  exact h1

/-- `net_at_line_end` passes its latches on, and nothing else depends on them. -/
theorem net_at_line_end_latches {count : Std.U8} {ns : Bool} {l l' : ceres_netlist.oam.NetOamLatches}
    {side : ppu.display.objects.relation.NetSide}
    (h : ppu.display.objects.relation.net_at_line_end count ns l = ok side) :
    ppu.display.objects.relation.net_at_line_end count ns l' = ok { side with latches := l' } := by
  unfold ppu.display.objects.relation.net_at_line_end at h ⊢
  have e := Result.ok_injective h
  subst e
  rfl

theorem rl_scan_start_latchesOnly {m m' : NetLine} {c : CerFull} (hh : m.h.val = -7)
    (hl : LatchesOnly m m') (hr : RL .scan m c) : RL .scan m' c := by
  unfold LatchesOnly at hl
  generalize m'.side.latches = l at hl
  generalize m'.odd = o at hl
  subst hl
  simp only [RL] at hr ⊢
  obtain ⟨hS, ⟨hF, hly⟩, hP, hSt, hSF⟩ := hr
  refine ⟨?_, ⟨hF, hly⟩, hP, ?_, hSF⟩
  · unfold ceres_core.scan.ScanRelY at hS ⊢
    obtain ⟨hst, hcase⟩ := hS
    refine ⟨hst, ?_⟩
    rcases hcase with ⟨k, hk, hs, hw⟩ | ⟨j, hs, hm⟩ | ⟨j, hs, hm⟩
    · have hs' : m.h.val = 2 * (k : Int) - 7 := hs
      have hk0 : k = 0 := by omega
      subst hk0
      unfold ceres_core.scan.LeadW at hw
      obtain ⟨count, ns, latches, mid, held, n0, c0, hc, hl1, hn, hce, hln, hlc⟩ := hw
      have e0 : n0 = m.side := by
        have h2 := hln
        simp only [ceres_core.scan.leadNet, Result.ok.injEq] at h2
        exact h2
      subst e0
      refine Or.inl ⟨0, hk, ?_, count, ns, l, mid, held, { m.side with latches := l }, c0, hc, hl1,
        net_at_line_end_latches hn, hce, rfl, hlc⟩
      change m.h.val = 2 * ((0 : Nat) : Int) - 7
      omega
    · exfalso
      have hs' : m.h.val = 4 * (j.val : Int) - 1 := hs
      omega
    · exfalso
      have hs' : m.h.val = 4 * (j.val : Int) + 1 := hs
      omega
  · unfold ceres_core.rest.StoreAt at hSt ⊢
    obtain ⟨hp, hhp, hs⟩ := hSt
    refine ⟨hp, hhp, ?_⟩
    have hp8 : hp.val = -8 := by
      change hp.val = m.h.val - 1 at hhp
      omega
    exact store_at_lead_latches (net := m.side) (l := l) hp8 hs

end latches

/-! ### The netlist's dot beside a DMA with its run -/

/-- The scan as the next phase, after a dot ended where it stays ended, is at
its start: the line's end wrapped (`h = -7`). -/
theorem h_neg7_of_scan {n n' : NetLine} {o : Bool} {i : LineIn} {c' : CerFull}
    (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 903)
    (hn : lineDot n i = ok (o, n')) (hr : RL .scan n' c') : n'.h.val = -7 := by
  obtain ⟨m, hm, hst, hml, -⟩ := lineDot_store hn
  have hmh : m.h.val = n.h.val + 2 := by
    have := lineStore_h hst
    simpa using this
  by_cases hw : m.h.val = 905
  · have hw' : m.h = 905#i32 := by scalar_tac
    rw [hm, endLine]
    simp [hw']
  · have hmn : n' = m := by rw [hm]; exact endLine_of_ne hw
    have hh : n'.h.val = m.h.val := by rw [hmn]
    have hnl : n'.line = n.line := by rw [hmn, hml]
    simp only [RL] at hr
    obtain ⟨hS, ⟨-, hly⟩, -, -, -⟩ := hr
    have hr2 := ceres_core.rest.scan_rel_range hS.rel
    simp only [scanSide] at hr2
    have hly' : n'.line.ly.val < 144 := hly
    unfold ceres_core.rest.EndedAt at hlo
    rw [hnl] at hly'
    rcases hlo with h1 | ⟨h1, h2, h3⟩
    · exfalso
      omega
    · exfalso
      omega

theorem run_transfer (kE : ceres_core.rest.KaniScanEnded) {n : NetLine} {i : LineIn} {o : Bool}
    {n' : NetLine} {k' : Phase} {c' : CerFull}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 903)
    (hn : lineDot n i = ok (o, n')) (hr : RL k' n' c') :
    ∃ n'', lineDotD n i true = ok (o, n'') ∧ RL k' n'' c' := by
  obtain ⟨n'', hn'', hL⟩ := lineDotD_run_idle n i (by omega) (notScanning_ended kE he hlo hhi) hn
  refine ⟨n'', hn'', ?_⟩
  by_cases hk : k' = .scan
  · subst hk
    exact rl_scan_start_latchesOnly (h_neg7_of_scan hlo hhi hn hr) hL hr
  · exact rl_latchesOnly hk hL hr

/-- Where the line's dot is the plain one, outside the scan, the scan is
ended and stays so to the line's end. -/
theorem rl_ended {k : Phase} {n : NetLine} {c : CerFull}
    (hk : k = .hblank ∨ k = .vblank ∨ k = .mode3 ∨ k = .start) (hr : RL k n c) :
    ppu.display.objects.relation.scan_ended n.side.scan = ok true ∧
      ceres_core.rest.EndedAt n.line n.h ∧ n.h.val ≤ 903 := by
  rcases hk with rfl | rfl | rfl | rfl
  · obtain ⟨-, ⟨he, -, hlo, hhi⟩, -⟩ := hr
    exact ⟨he, Or.inl hlo, hhi⟩
  · obtain ⟨-, ⟨he, -, hhi, hv⟩, -⟩ := hr
    simp only [idleOf] at he hhi hv
    refine ⟨he, ?_, hhi⟩
    rcases hv with ⟨-, h⟩ | ⟨h1, h2, h3⟩
    · exact Or.inl h
    · exact Or.inr ⟨by omega, h1, by omega⟩
  · obtain ⟨-, ⟨he, -, hlo, hhi⟩, -⟩ := hr
    exact ⟨he, Or.inl hlo, hhi⟩
  · obtain ⟨-, ⟨⟨he, -, hlo, hhi⟩, -⟩, -⟩ := hr
    exact ⟨he, Or.inl hlo, hhi⟩

/-- The LCD's dot with the OAM DMA's run `r`. -/
def netLcdDotR (n : NetLcdLine) (i : LcdIn) (r : Bool) : Result (Bool × NetLcdLine) :=
  if i.1 && n.on then do
    let (o, l) ← lineDotD n.blocks i.2 r
    ok (o, ⟨l, true⟩)
  else do
    let l ← offDot n.blocks i.2
    ok (false, ⟨l, i.1⟩)

theorem netLcdDotR_off {n : NetLcdLine} {i : LcdIn} (r : Bool) (h : (i.1 && n.on) = false) :
    netLcdDotR n i r = netLcdDot n i := by
  simp [netLcdDotR, netLcdDot, h]

/-- The netlist's dot with the DMA, its run in the line's dot. -/
def netDDotR (l : NetLcdLine) (x : DIn) : Result (Bool × NetLcdLine) :=
  match x.1 with
  | none => netWDot l x.2
  | some w => netLcdDotR (netPut l w) x.2.2 true


/-- `dma_dot` with the netlist's dot running the DMA's run (`netDDotR`). -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem dma_dot_run (kW : ceres_core.oam_write.KaniWriteKeeps) (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kHB : KaniHBlank)
    (kS : ceres_core.rest.KaniStoreStart) (kani : ceres_core.mode3.KaniMode3Dot)
    (kStart : ceres_core.mode3.KaniMode3Start) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kRD : KaniDrawnRests) (kRuns : ceres_core.mode3.KaniRuns)
    (hL : ∀ k, StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p) KLcd (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    {k : Phase} {n : NetLcdLine} {c : CerFull} {x : DIn} {y : CerDIn} {w : Option OamWr}
    (hr : RLcd k n c) (hi : RDID x y) (hx : x.1 = some w) (hK : ¬ KDma n c x y) :
    ∃ o n' c', netDDotR n x = ok (o, n') ∧ cerDDot c y = ok (o, c') ∧ ∃ k', RLcd k' n' c' := by
  obtain ⟨hxy, hadr, hw, hlcd⟩ := hi
  have hbit : x.2.2.1 = n.on := by
    by_contra h
    exact hK (Or.inr (Or.inl h))
  have h153 : n.on = true → n.blocks.line.ly.val = 153 → n.blocks.h.val < 899 := by
    intro ho hl
    by_contra h
    exact hK (Or.inr (Or.inr (Or.inl ⟨ho, hl, by omega⟩)))
  replace hxy : x.1 = y.1.map Prod.snd := by
    rcases hxy with h | ⟨h, -⟩
    · exact h
    · rw [hx] at h; cases h
  obtain ⟨⟨d, w'⟩, hy, hdw⟩ : ∃ e, y.1 = some e ∧ e.2 = w := by
    rw [hx] at hxy
    cases h : y.1 with
    | none => rw [h] at hxy; cases hxy
    | some e => rw [h] at hxy; exact ⟨e, rfl, (Option.some.inj hxy).symm⟩
  simp only at hdw
  subst hdw
  have hput : ∀ {k : Phase}, (k = .vblank ∧ vblank_at c.ppu = ok true) ∨ k = .off →
      RLcd k n c → RLcd k (netPut n w') (cerPut c w') := by
    intro k hk h
    cases w' with
    | none => exact h
    | some v => exact dma_write_rel kW hk h (hadr v hx).1 (hadr v hx).2
  have hon := rlcd_on hr
  cases hb : n.on
  · -- The LCD off.
    have hk : k = .off := by cases k <;> first | rfl | exact absurd hr.1 (by simp [hb])
    subst hk
    have hr' := hput (Or.inr rfl) hr
    have hb' : (netPut n w').on = false := hr'.1
    rcases hL .off _ _ hr' x.2.2 y.2.2 hlcd with hk | ⟨o, n', p, c', hn, hc, ho, hr2⟩
    · exact absurd hk (by simp [KLcd, hb'])
    · have hxb : x.2.2.1 = false := by rw [hbit, hb]
      have hyb : y.2.2.1 = false := by rw [← hlcd.1, hxb]
      have hoff : lcdOn (cerPut c w').ppu = false := by rw [rlcd_on hr', hb']
      have hc' : cerLcdDot (cerPut c w') y.2.2 = ok (false, cerPut c w') := by
        simp [cerLcdDot, hoff, hyb]
      rw [hc'] at hc
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
      subst ho
      exact ⟨false, n', _, by simp only [netDDotR, hx]; rw [netLcdDotR_off true (by simp [hxb])]; exact hn,
        by simp [cerDDot, hy, hon, hb], hr2⟩
  · -- The LCD on: by phase.
    have hxb : x.2.2.1 = true := by rw [hbit, hb]
    have hjd : RDIDm x.2.2.2 (y.2.2.2, d) := hlcd.2
    cases k
    case off => exact absurd hr.1 (by simp [hb])
    case first => exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl hr))))) hK
    case scan => exact absurd (Or.inr (Or.inr (Or.inr (Or.inl hr)))) hK
    case mode3 =>
      have hr' : RLcd .mode3 (netPut n w') (cerPut c w') := by
        cases w' with
        | none => exact hr
        | some v => exact rl_mode3_set hr (hadr v hx).1 (hadr v hx).2
      have hm3 : (!inScan c.mh && m3State c.ppu.pace.state) = true := by
        obtain ⟨h1, h2⟩ := m3_of hr.2.2.2
        simp [h1, h2]
      rcases m3_beside kE kEnd kani kG kD kL kFL kRD kRuns _ _ hr'.2 x.2.2.2 (y.2.2.2, d) hjd with
        hK' | ⟨o, n', p, c', hn, hc, ho, k', hr2⟩
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr ⟨Or.inl hr, d, w', hy, hK'⟩))))) hK
      subst ho
      obtain ⟨n'', hd, hr3⟩ := run_transfer kE
        (rl_ended (Or.inr (Or.inr (Or.inl rfl))) hr'.2).1 (rl_ended (Or.inr (Or.inr (Or.inl rfl))) hr'.2).2.1 (rl_ended (Or.inr (Or.inr (Or.inl rfl))) hr'.2).2.2 hn hr2
      refine ⟨o, ⟨n'', true⟩, c', ?_, ?_, k', ?_⟩
      · simp [netDDotR, hx, netLcdDotR, hxb, hr'.1, hd]
      · simp [cerDDot, hy, hon, hb, hm3, hc, rl_noscan (Or.inr (Or.inr (Or.inl rfl))) hr.2]
      · cases k' <;> first | exact hr3.elim | exact ⟨rfl, hr3⟩
    case start =>
      have hr' : RLcd .start (netPut n w') (cerPut c w') := by
        cases w' with
        | none => exact hr
        | some v => exact rl_start_set hr (hadr v hx).1 (hadr v hx).2
      have hm3 : (!inScan c.mh && m3State c.ppu.pace.state) = true := by
        obtain ⟨h1, h2⟩ := m3_of hr.2.2.2
        simp [h1, h2]
      rcases start_beside kE kEnd kani kStart kG kD kL kFL kRD kRuns _ _ hr'.2 x.2.2.2 (y.2.2.2, d)
          hjd with
        hK' | ⟨o, n', p, c', hn, hc, ho, k', hr2⟩
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr ⟨Or.inr hr, d, w', hy, hK'⟩))))) hK
      subst ho
      obtain ⟨n'', hd, hr3⟩ := run_transfer kE
        (rl_ended (Or.inr (Or.inr (Or.inr rfl))) hr'.2).1 (rl_ended (Or.inr (Or.inr (Or.inr rfl))) hr'.2).2.1 (rl_ended (Or.inr (Or.inr (Or.inr rfl))) hr'.2).2.2 hn hr2
      refine ⟨o, ⟨n'', true⟩, c', ?_, ?_, k', ?_⟩
      · simp [netDDotR, hx, netLcdDotR, hxb, hr'.1, hd]
      · simp [cerDDot, hy, hon, hb, hm3, hc, rl_noscan (Or.inr (Or.inr (Or.inr rfl))) hr.2]
      · cases k' <;> first | exact hr3.elim | exact ⟨rfl, hr3⟩
    case hblank =>
      have hm3 : m3State c.ppu.pace.state = false := hblank_not_m3 hr.2.2.2.2.1
      have hr' : RLcd .hblank (netPut n w') (cerPut c w') := by
        cases w' with
        | none => exact hr
        | some v => exact rl_hblank_set hr (hadr v hx).1 (hadr v hx).2
      obtain ⟨n', c', hn, hc, k', hr2⟩ := hb_beside kE kEnd kH kHB kS x.2.2.2 d hr'.2
      obtain ⟨n'', hd, hr3⟩ := run_transfer kE
        (rl_ended (Or.inl rfl) hr'.2).1 (rl_ended (Or.inl rfl) hr'.2).2.1 (rl_ended (Or.inl rfl) hr'.2).2.2 hn hr2
      refine ⟨false, ⟨n'', true⟩, c', ?_, ?_, k', ?_⟩
      · simp [netDDotR, hx, netLcdDotR, hxb, hr'.1, hd]
      · simp [cerDDot, hy, hon, hb, hm3, hc, rl_noscan (Or.inl rfl) hr.2]
      · cases k' <;> first | exact hr3.elim | exact ⟨rfl, hr3⟩
    case vblank =>
      have hm3 : m3State c.ppu.pace.state = false := by
        rcases hr.2.2.2.2.1 with h | ⟨-, -, h⟩
        · exact vblank_not_m3 h
        · exact hblank_not_m3 h
      have hvat : ∀ {m : NetLcdLine} {e : CerFull}, RLcd .vblank m e → m.blocks.line = n.blocks.line →
          m.blocks.h = n.blocks.h → vblank_at e.ppu = ok true := by
        intro m e h hl hh
        rcases h.2.2.2.2.1 with h | ⟨a, b, -⟩
        · exact h
        · rw [hl] at a; rw [hh] at b
          have := h153 hb a
          omega
      have hv := hvat hr rfl rfl
      have hr' := hput (Or.inl ⟨rfl, hv⟩) hr
      have hflds : (netPut n w').blocks.line = n.blocks.line ∧ (netPut n w').blocks.h = n.blocks.h := by
        cases w' with
        | none => exact ⟨rfl, rfl⟩
        | some v =>
          have hf := netWriteB_fields n.blocks v
          simp only [netPut, netWrite_blocks]
          exact ⟨hf.2.2.2.2, hf.2.1⟩
      have hv' := hvat hr' hflds.1 hflds.2
      obtain ⟨n', c', hn, hc, hr2⟩ := vb_beside kE kEnd kH kV kHB kS x.2.2.2 d hr'.2 hv'
      obtain ⟨n'', hd, hr3⟩ := run_transfer kE
        (rl_ended (Or.inr (Or.inl rfl)) hr'.2).1 (rl_ended (Or.inr (Or.inl rfl)) hr'.2).2.1 (rl_ended (Or.inr (Or.inl rfl)) hr'.2).2.2 hn hr2
      refine ⟨false, ⟨n'', true⟩, c', ?_, ?_, .vblank, rfl, hr3⟩
      · simp [netDDotR, hx, netLcdDotR, hxb, hr'.1, hd]
      · simp [cerDDot, hy, hon, hb, hm3, hc, rl_noscan (Or.inr (Or.inl rfl)) hr.2]

/-! ### The scan's relation over the line's first dot, OAM's latches settled -/

/-- The store at `hp ≤ -6` (the scan's first edge's half dot): the same as on a side with
the same slots, scanned and scan, whatever its latches (`store_at` reads none of them). -/
theorem store_at_first_latches {net : ppu.display.objects.relation.NetSide}
    {l : ceres_netlist.oam.NetOamLatches} {odd odd' : ceres_netlist.oam.NetOamLatches}
    {xs : Std.Array U8 10#usize} {oamX : Std.Array U8 40#usize} {hp : I32}
    (hh : hp.val ≤ -6)
    (h0 : ppu.display.objects.relation.store_at net odd xs oamX hp = ok true) :
    ppu.display.objects.relation.store_at { net with latches := l } odd' xs oamX hp = ok true := by
  unfold ppu.display.objects.relation.store_at at h0 ⊢
  obtain ⟨⟨net1, ok1⟩, hl, h1⟩ := bind_eq_ok h0
  have e := ceres_core.sketch.dmg.line.store_at_loop_net hl
  subst e
  rw [store_loop_latches (net := net1) (net' := { net1 with latches := l }) rfl 10 true 0#usize ok1 (by simp) hl]
  have a1 : decide (hp ≤ (-6)#i32) = true := decide_eq_true (by scalar_tac)
  have a2 : decide (hp ≤ (-3)#i32) = true := decide_eq_true (by scalar_tac)
  simp only [bind_ok, a1, a2, Bool.true_or, Bool.or_true] at h1 ⊢
  exact h1

/-- After the line's first dot (`-7` to `-5`): where the plain dot left the
pair in the scan's relation (`hr`), the dot with OAM's latches settled
leaves it so too (`m'`, alike but for the latches, the index lines and the
CPU's read), its side the scan's first edge from the latches `l` the CPU's
access left after the line's first edge (`h1`, `h2`). The lead-in takes
them (`LeadW`'s `mid`), and the store at `-6` reads neither the side's
latches nor its odd ones. -/
theorem rl_scan_first {n m m' : NetLine} {c c' : CerFull} (hh : n.h.val = -7)
    (hr0 : RL .scan n c) (hr : RL .scan m c') (hmh : m.h.val = -5)
    (hline : m.line = n.line) (hY : m.oamY = n.oamY)
    (hl : LatchesIdx m m') {l n1}
    (h1 : ppu.display.objects.relation.net_edge n.side (-7)#i32 n.line (ysOf n).1 = ok n1)
    (h2 : ppu.display.objects.relation.net_edge { n1 with latches := l } (-6)#i32 n.line
      (ysOf n).2 = ok m'.side) :
    RL .scan m' c' := by
  unfold LatchesIdx at hl
  have hh' : m'.h = m.h := by rw [hl]
  have hline' : m'.line = m.line := by rw [hl]
  have hY' : m'.oamY = m.oamY := by rw [hl]
  have hX' : m'.oamX = m.oamX := by rw [hl]
  have hT' : m'.oamT = m.oamT := by rw [hl]
  have hA' : m'.oamA = m.oamA := by rw [hl]
  have hP' : m'.pipe = m.pipe := by rw [hl]
  have hside : m'.side = { m.side with latches := m'.side.latches } := by rw [hl]
  have hsc : m'.side.scan = m.side.scan := by rw [hside]
  have hpo : pipeOf m' = pipeOf m := hP'
  have hLn : m'.line = n.line := hline'.trans hline
  have hhv : m'.h.val = -5 := by rw [hh']; exact hmh
  have hnv : n.h.val = -7 := hh
  have e1 : (ysOf n).1 = (ceres_core.scan.pinYs m'.oamY).y39 := by
    rw [hY', hY]; simp [ysOf, ceres_core.scan.pinYs, ceres_core.oam_ys.yAt, ceres_core.oam_ys.spriteOf, hnv]
  have e2 : (ysOf n).2 = (ceres_core.scan.pinYs m'.oamY).y0 := by
    rw [hY', hY]; simp [ysOf, ceres_core.scan.pinYs, ceres_core.oam_ys.yAt, ceres_core.oam_ys.spriteOf, hnv]
  have hL : ceres_core.scan.leadNet m'.line n.side (some l) (ceres_core.scan.pinYs m'.oamY) 1 = ok m'.side := by
    rw [hLn]
    simp only [ceres_core.scan.leadNet, ceres_core.scan.leadStep, bind_ok]
    rw [← e1, h1, ← e2]
    simp only [bind_ok]
    exact h2
  simp only [RL] at hr0 ⊢
  obtain ⟨hS, ⟨hF, hly⟩, hP, hSt, hSF⟩ := hr
  obtain ⟨hS0, -, -, -, -⟩ := hr0
  unfold ceres_core.scan.ScanRelY at hS0 hS ⊢
  obtain ⟨hst0, hcase0⟩ := hS0
  obtain ⟨hst, hcase⟩ := hS
  rcases hcase0 with ⟨k0, hk0, hs0, hw0⟩ | ⟨j0, hs0, -⟩ | ⟨j0, hs0, -⟩
  · have hs0' : n.h.val = 2 * (k0 : Int) - 7 := hs0
    have hk00 : k0 = 0 := by omega
    subst hk00
    unfold ceres_core.scan.LeadW at hw0
    obtain ⟨count, ns, latches, mid0, held0, n0, c0, hc, hl0, hn0, hce0, hln0, hlc0⟩ := hw0
    have e0 : n0 = n.side := by
      have h2 := hln0
      simp only [ceres_core.scan.leadNet, Result.ok.injEq] at h2
      exact h2
    subst e0
    rcases hcase with ⟨k, hk, hs, hw⟩ | ⟨j, hs, -⟩ | ⟨j, hs, -⟩
    · have hs' : m.h.val = 2 * (k : Int) - 7 := hs
      have hk1 : k = 1 := by omega
      subst hk1
      unfold ceres_core.scan.LeadW at hw
      obtain ⟨count1, ns1, latches1, mid1, held1, n01, c01, hc1, hl1, hn1, hce1, hln1, hlc1⟩ := hw
      have hl0' : m'.line.ly < 144#u8 := by rw [hLn]; exact hl0
      have hlc' : ceres_core.scan.leadCer m'.line c01 (ceres_core.scan.pinYs m'.oamY) 1 = ok c'.model := by
        rw [hline', hY']; exact hlc1
      have hW : ceres_core.scan.LeadW m'.line 1 m'.side c'.model (ceres_core.scan.pinYs m'.oamY) := by
        unfold ceres_core.scan.LeadW
        exact ⟨count, ns, latches, some l, held1, n.side, c01, hc, hl0', hn0, hce1, hL, hlc'⟩
      refine ⟨⟨?_, Or.inl ⟨1, by norm_num, ?_, hW⟩⟩, ⟨?_, ?_⟩, ?_, ?_, ?_⟩
      · show m'.h = c'.mh
        rw [hh']; exact hst
      · show m'.h.val = 2 * ((1 : Nat) : Int) - 7
        omega
      · unfold ceres_core.rest.FlagsAt at hF ⊢
        obtain ⟨hp, hhp, hf⟩ := hF
        refine ⟨hp, ?_, ?_⟩
        · show hp.val = m'.h.val - 1
          rw [hh']; exact hhp
        · show ppu.display.objects.relation.flags_at m'.side.scan hp = ok true
          rw [hsc]; exact hf
      · rw [hline']; exact hly
      · unfold ceres_core.rest.PipeAt at hP ⊢
        obtain ⟨hp, hhp, hpa⟩ := hP
        refine ⟨hp, ?_, ?_⟩
        · show hp.val = m'.h.val - 1
          rw [hh']; exact hhp
        · rw [hpo]; exact hpa
      · unfold ceres_core.rest.StoreAt at hSt ⊢
        obtain ⟨hp, hhp, hs2⟩ := hSt
        have hhp' : hp.val = m.h.val - 1 := hhp
        have hp6 : hp.val ≤ -6 := by omega
        refine ⟨hp, ?_, ?_⟩
        · show hp.val = m'.h.val - 1
          rw [hh']; exact hhp'
        · show ppu.display.objects.relation.store_at m'.side m'.odd m'.pipe.xs m'.oamX hp = ok true
          rw [hside, hP', hX']
          exact store_at_first_latches (l := m'.side.latches) hp6 hs2
      · unfold ScanF at hSF ⊢
        obtain ⟨hL0, hlyS, hG, hOC⟩ := hSF
        refine ⟨?_, ?_, hG, ?_⟩
        · rw [hline']; exact hL0
        · rw [hline']; exact hlyS
        · unfold OamCopy at hOC ⊢
          rw [hX', hY', hT', hA']; exact hOC
    · exfalso
      have hs' : m.h.val = 4 * (j.val : Int) - 1 := hs
      omega
    · exfalso
      have hs' : m.h.val = 4 * (j.val : Int) + 1 := hs
      omega
  · exfalso
    have hs' : n.h.val = 4 * (j0.val : Int) - 1 := hs0
    omega
  · exfalso
    have hs' : n.h.val = 4 * (j0.val : Int) + 1 := hs0
    omega

/-! ### The line's phases over a dot with OAM's latches settled -/

/-- The line's phases but the scan read neither OAM's latches nor the
store's index lines nor the CPU's read. -/
theorem rl_latchesIdx {k : Phase} (hk : k ≠ .scan) {m m' : NetLine} {c : CerFull}
    (hl : LatchesIdx m m') (hr : RL k m c) : RL k m' c := by
  unfold LatchesIdx at hl
  rw [hl]
  cases k with
  | scan => exact absurd rfl hk
  | _ => exact hr

/-- Nor does the scan read the index lines or the CPU's read. -/
theorem rl_index {k : Phase} {m : NetLine} {c : CerFull} (ix : U8) (rd : Bool)
    (hr : RL k m c) : RL k { m with index := ix, reading := rd } c := by
  cases k <;> exact hr

/-- At the scan's start (`-7`) the scan takes any latches, and neither
reads the index lines nor the CPU's read. -/
theorem rl_scan_start_latchesIdx {m m' : NetLine} {c : CerFull} (hh : m.h.val = -7)
    (hl : LatchesIdx m m') (hr : RL .scan m c) : RL .scan m' c := by
  have h1 := rl_scan_start_latchesOnly
    (m' := { m with side := { m.side with latches := m'.side.latches }, odd := m'.odd }) hh rfl hr
  unfold LatchesIdx at hl
  rw [hl]
  exact rl_index m'.index m'.reading h1

/-- Outside the scan the dot with OAM's latches settled leaves the pair
related as the plain one does: the scan ended, it differs in the latches,
the index lines and the CPU's read alone, which the next phase does not
read (at the scan's start, `-7`, the scan takes any latches). -/
theorem latched_transfer (kE : ceres_core.rest.KaniScanEnded) {n : NetLine} {i : LineIn} {o : Bool}
    {n' : NetLine} {k' : Phase} {c' : CerFull}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 903)
    (hn : lineDot n i = ok (o, n')) (hr : RL k' n' c') :
    ∃ n'', lineDotDL n i false = ok (o, n'') ∧ RL k' n'' c' := by
  rw [← lineDotD_off n i (by omega)] at hn
  obtain ⟨n'', hn'', hL⟩ := lineDotDL_idle n i false (by omega) (notScanning_ended kE he hlo hhi) hn
  refine ⟨n'', hn'', ?_⟩
  rw [lineDotD_off n i (by omega)] at hn
  by_cases hk : k' = .scan
  · subst hk
    exact rl_scan_start_latchesIdx (h_neg7_of_scan hlo hhi hn hr) hL hr
  · exact rl_latchesIdx hk hL hr

/-! ### The scan's dots with OAM's latches settled -/

/-- A dot keeps OAM's Ys (`oamY`). -/
theorem lineDot_oamY {n n' : NetLine} {i : LineIn} {o : Bool} (h : lineDot n i = ok (o, n')) :
    n'.oamY = n.oamY := by
  unfold lineDot at h
  obtain ⟨n1, hn1, h⟩ := bind_eq_ok h
  obtain ⟨e1, he1, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨s1, -, h⟩ := bind_eq_ok h
  obtain ⟨x1, hx1, h⟩ := bind_eq_ok h
  obtain ⟨r1, hr1, h⟩ := bind_eq_ok h
  obtain ⟨a, ha, h⟩ := bind_eq_ok h
  obtain ⟨n2, hn2, h⟩ := bind_eq_ok h
  obtain ⟨e2, he2, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  obtain ⟨s2, -, h⟩ := bind_eq_ok h
  obtain ⟨x2, hx2, h⟩ := bind_eq_ok h
  obtain ⟨r2, hr2, h⟩ := bind_eq_ok h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  unfold endLine
  split <;> rfl

/-- Flags at `-6` are the scan's `scanning` (`h <= 153` there). -/
theorem scanning_of_flags {s : ceres_netlist.oam_scan.NetScan} {h : Std.I32}
    (hh : h = (-6)#i32) (hf : ppu.display.objects.relation.flags_at s h = ok true) :
    s.scanning = true := by
  subst hh
  unfold ppu.display.objects.relation.flags_at at hf
  simp at hf
  simp_all

/-- The scan's first dot (`-7`), with OAM's latches settled (the DMA off):
where the plain dot leaves the pair related, so does it. -/
-- @assumes scan-first-dot-latches-only
theorem latched_first (kF : ceres_core.scan.KaniFirstDot) (kFl : ceres_core.rest.KaniScanFlags)
    {n n' : NetLine} {i : LineIn} {o : Bool} {c c' : CerFull} {k' : Phase}
    (hh : n.h.val = -7) (hr0 : RL .scan n c) (hn : lineDot n i = ok (o, n'))
    (hr : RL k' n' c') :
    ∃ n'', lineDotDL n i false = ok (o, n'') ∧ RL k' n'' c' := by
  have hr0u := hr0
  simp only [RL] at hr0u
  obtain ⟨hS0, ⟨hF0, hly0⟩, -, -, -⟩ := hr0u
  have hF0' : ceres_core.rest.FlagsAt (n.side, n.h) := hF0
  unfold ceres_core.scan.ScanRelY at hS0
  obtain ⟨-, hcase0⟩ := hS0
  have hh' : n.h = (-7)#i32 := IScalar.eq_of_val_eq (by rw [hh]; rfl)
  have hd : lineDotD n i false = ok (o, n') := by
    rw [lineDotD_off n i (by omega)]
    exact hn
  rcases hcase0 with ⟨k0, hk0, hs0, hw0⟩ | ⟨j0, hs0, -⟩ | ⟨j0, hs0, -⟩
  · have hs0' : n.h.val = 2 * (k0 : Int) - 7 := hs0
    have hk00 : k0 = 0 := by omega
    subst hk00
    unfold ceres_core.scan.LeadW at hw0
    obtain ⟨count, ns, latches, mid0, held0, n0, c0, hc, hl0, hn0, hce0, hln0, hlc0⟩ := hw0
    have e0 : n0 = n.side := by
      have h2 := hln0
      simp only [ceres_core.scan.leadNet, Result.ok.injEq] at h2
      exact h2
    subst e0
    have hFD : ∀ n1 a l (xs : Std.Array U8 10#usize) odd odd_mid x ra,
        ppu.display.objects.relation.net_edge n.side (-7)#i32 n.line (ysOf n).1 = ok n1 →
        ppu.display.objects.relation.net_edge n1 (-6)#i32 n.line (ysOf n).2 = ok a →
        ppu.display.objects.relation.store_edge xs odd a (-6)#i32 n.line x = ok ra →
        ∃ b rb, ppu.display.objects.relation.net_edge { n1 with latches := l } (-6)#i32 n.line
            (ysOf n).2 = ok b ∧
          ppu.display.objects.relation.store_edge xs odd_mid b (-6)#i32 n.line x = ok rb ∧
          b = { a with latches := b.latches } ∧ rb.1 = ra.1 := by
      intro n1 a l xs odd odd_mid x ra h1 ha hsa
      exact ceres_core.scan.first_dot_alike_ex kF l hc hl0 hn0 h1 ha xs odd odd_mid x hsa
    have hs6 : ∀ n1 l b, ppu.display.objects.relation.net_edge n.side (-7)#i32 n.line
        (ysOf n).1 = ok n1 →
        ppu.display.objects.relation.net_edge { n1 with latches := l } (-6)#i32 n.line
          (ysOf n).2 = ok b → b.scan.scanning = true := by
      intro n1 l b h1 h2
      obtain ⟨hp, hpv, hpf⟩ := hF0'
      have hpv' : hp.val = n.h.val - 1 := hpv
      obtain ⟨h', n', he', hn', -, hf'⟩ :=
        ceres_core.rest.flags_edge kFl (ysOf n).1 (h := hp) (by omega) (by omega) hly0 hpf
      have hv' : h'.val = -7 := by
        have := ceres_core.rest.add_val he' (by scalar_tac) (by scalar_tac)
        simp at this
        omega
      have e7 : h' = (-7)#i32 := IScalar.eq_of_val_eq (by rw [hv']; rfl)
      subst e7
      have hn1 : n' = n1 := Result.ok_injective (hn'.symm.trans h1)
      rw [hn1] at hf'
      obtain ⟨h'', b'', he'', hb'', -, hf''⟩ :=
        ceres_core.rest.flags_edge kFl (ysOf n).2 (net := { n1 with latches := l }) (h := (-7)#i32)
          (by decide) (by decide) hly0 hf'
      have hv'' : h''.val = -6 := by
        have := ceres_core.rest.add_val he'' (by scalar_tac) (by scalar_tac)
        simp at this
        omega
      have e6 : h'' = (-6)#i32 := IScalar.eq_of_val_eq (by rw [hv'']; rfl)
      subst e6
      have hb_eq : b'' = b := Result.ok_injective (hb''.symm.trans h2)
      rw [hb_eq] at hf''
      exact scanning_of_flags rfl hf''
    obtain ⟨m', l, n1, hL, hLI, h1, h2⟩ := ceres_core.linedot.lineDotDL_first n i hh' hFD hs6 hd
    by_cases hk : k' = .scan
    · subst hk
      obtain ⟨m, hm, hst, hml, -⟩ := lineDot_store hn
      have hmh : m.h.val = n.h.val + 2 := by
        have := lineStore_h hst
        simpa using this
      have hne : m.h.val ≠ 905 := by omega
      have hnm : n' = m := by rw [hm, endLine_of_ne hne]
      have hmh' : n'.h.val = -5 := by rw [hnm]; omega
      have hline' : n'.line = n.line := by rw [hnm, hml]
      have hY : n'.oamY = n.oamY := lineDot_oamY hn
      exact ⟨m', hL, rl_scan_first hh hr0 hr hmh' hline' hY hLI h1 h2⟩
    · exact ⟨m', hL, rl_latchesIdx hk hLI hr⟩
  · exfalso
    have hs' : n.h.val = 4 * (j0.val : Int) - 1 := hs0
    omega
  · exfalso
    have hs' : n.h.val = 4 * (j0.val : Int) + 1 := hs0
    omega

/-- The scan's `flags_at` in its running span (`-6` to `153`) says it scans. -/
theorem flags_at_scanning {scan : ceres_netlist.oam_scan.NetScan} {h : I32}
    (hlo : -6 ≤ h.val) (hhi : h.val ≤ 153)
    (hf : ppu.display.objects.relation.flags_at scan h = ok true) :
    scan.scanning = true := by
  unfold ppu.display.objects.relation.flags_at at hf
  have c1 : (h <= (-7)#i32) = false := by simp; scalar_tac
  have c2 : (h >= 158#i32) = false := by simp; scalar_tac
  simp only [c1, c2, Bool.false_eq_true] at hf
  split at hf
  · simp_all
  · split at hf
    · simp_all
    · obtain ⟨idx, -, h2⟩ := bind_eq_ok hf
      simp_all

/-- A dot of the scan with the scan running at both its edges (`-5` to
`151`), with OAM's latches settled (the DMA off): the latches are the
scan's, and the pair stays related as the plain dot leaves it. -/
-- @assumes scan-outputs
theorem latched_mid (kFl : ceres_core.rest.KaniScanFlags)
    {n n' : NetLine} {i : LineIn} {o : Bool} {c c' : CerFull} {k' : Phase}
    (hlo : -5 ≤ n.h.val) (hhi : n.h.val ≤ 151) (hr0 : RL .scan n c)
    (hn : lineDot n i = ok (o, n')) (hr : RL k' n' c') :
    ∃ n'', lineDotDL n i false = ok (o, n'') ∧ RL k' n'' c' := by
  have hb : n.h.val ≤ 9000 := by omega
  have hn' : lineDotD n i false = ok (o, n') := by
    rw [lineDotD_off n i hb]; exact hn
  have hr0' := hr0
  unfold RL at hr0'
  obtain ⟨-, ⟨hF, hly⟩, -, -, -⟩ := hr0'
  simp only [scanSide] at hF
  obtain ⟨hp, hpv, hfp⟩ := hF
  dsimp only at hpv hfp
  obtain ⟨h1, m1, hh1, hm1, -, hf1⟩ := ceres_core.rest.flags_edge kFl (net := n.side) (h := hp)
    (line := n.line) (ysOf n).1 (by omega) (by omega) hly hfp
  have hv1 : h1.val = n.h.val := by
    have := ceres_core.rest.add_val hh1 (by scalar_tac) (by scalar_tac); simp at this; omega
  have hs1 : h1 = n.h := IScalar.eq_of_val_eq hv1
  rw [hs1] at hm1 hf1
  have hs : ∀ n1, ppu.display.objects.relation.net_edge_dma n.side n.h n.line (ysOf n).1 false
      = ok n1 → n1.scan.scanning = true ∧
      ∀ a n2, n.h + 1#i32 = ok a →
        ppu.display.objects.relation.net_edge_dma n1 a n.line (ysOf n).2 false = ok n2 →
        n2.scan.scanning = true := by
    intro n1 hn1
    rw [net_edge_dma_off _ _ _ _ (by omega), hm1] at hn1
    have e1 := Result.ok_injective hn1
    rw [e1] at hf1
    refine ⟨flags_at_scanning (by omega) (by omega) hf1, ?_⟩
    intro a n2 ha hn2
    obtain ⟨h2, m2, hh2, hm2, -, hf2⟩ := ceres_core.rest.flags_edge kFl (net := n1) (h := n.h)
      (line := n.line) (ysOf n).2 (by omega) (by omega) hly hf1
    have hav : a.val = n.h.val + 1 := by
      have := ceres_core.rest.add_val ha (by scalar_tac) (by scalar_tac); simpa using this
    have hv2 : h2.val = n.h.val + 1 := by
      have := ceres_core.rest.add_val hh2 (by scalar_tac) (by scalar_tac); simpa using this
    have has : a = h2 := IScalar.eq_of_val_eq (by omega)
    rw [← has] at hm2 hf2
    rw [net_edge_dma_off _ _ _ _ (by omega), hm2] at hn2
    have e2 := Result.ok_injective hn2
    rw [e2] at hf2
    exact flags_at_scanning (by omega) (by omega) hf2
  obtain ⟨ix, rd, hL⟩ := lineDotDL_scanning2 n i false hs hn'
  exact ⟨_, hL, rl_index ix rd hr⟩

/-! ### The scan's last dots with OAM's latches settled -/

section scan_tail
open ppu.display.objects.relation

/-- `pipe_at` at an edge position from `-6` to `162` leaves the fetch's flags
off: outside mode 3 up to `153`, at the sprite's rest (`SPRITE_DONE`, 5) after. -/
theorem fetch_off_of_pipe (p : ceres_netlist.render_edge.NetPipeline) (h : Std.I32)
    (hb1 : -6 ≤ h.val) (hb2 : h.val ≤ 162)
    (hp : ceres_core.ppu.display.background.relation.rest.pipe_at p h = ok true) :
    fetch_read p = ok false ∧ fetch_hold p = ok false := by
  unfold ceres_core.ppu.display.background.relation.rest.pipe_at at hp
  have hc : ¬ (h <= (-7)#i32) := by scalar_tac
  by_cases hA : h ≤ 153#i32
  · simp only [hc, hA, ↓reduceIte] at hp
    obtain ⟨b, hb, hp⟩ := bind_eq_ok hp
    obtain ⟨b1, -, hp⟩ := bind_eq_ok hp
    obtain ⟨b2, -, hp⟩ := bind_eq_ok hp
    obtain ⟨i, -, hp⟩ := bind_eq_ok hp
    simp only [Result.ok.injEq] at hp
    have hb3 : b = true := by cases b <;> simp_all
    subst hb3
    unfold ceres_core.ppu.display.background.relation.rest.out_of_mode3 at hb
    simp only [Result.ok.injEq] at hb
    have hm : p.mode3 = false := by
      simp only [Bool.and_eq_true] at hb
      simp at hb
      exact hb.1
    unfold fetch_read fetch_hold
    simp only [lift, bind_ok]
    simp [hm]
  · simp only [hc, hA, ↓reduceIte] at hp
    obtain ⟨b, -, hp⟩ := bind_eq_ok hp
    obtain ⟨b1, -, hp⟩ := bind_eq_ok hp
    obtain ⟨i, -, hp⟩ := bind_eq_ok hp
    obtain ⟨b2, -, hp⟩ := bind_eq_ok hp
    simp only [Result.ok.injEq] at hp
    have hs : p.sprite.step = 5#u8 := by
      simp only [ceres_core.ppu.display.background.relation.SPRITE_DONE, Bool.and_eq_true,
        decide_eq_true_eq] at hp
      tauto
    have h56 : p.sprite.step &&& 6#u8 = 4#u8 := by rw [hs]; rfl
    unfold fetch_read fetch_hold
    simp only [lift, bind_ok, h56]
    simp

/-- The scan's last dots (`153` to `161`: the scan stops, mode 3's
pipeline starts with its sprite fetch at rest), the CPU off FExx, with
OAM's latches settled (the DMA off): the dot is the plain one but for the
index lines, and the pair stays related. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem latched_tail (kFl : ceres_core.rest.KaniScanFlags) (kRest : ceres_core.rest.KaniRestScan)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    {n n' : NetLine} {i : LineIn} {o : Bool} {c c' : CerFull} {k' : Phase}
    (hlo : 153 ≤ n.h.val) (hhi : n.h.val ≤ 161) (hr0 : RL .scan n c)
    (hf1 : i.2.1.1.addr.val / 256 ≠ 254) (hf2 : i.2.1.2.addr.val / 256 ≠ 254)
    (hn : lineDot n i = ok (o, n')) (hr : RL k' n' c') :
    ∃ n'', lineDotDL n i false = ok (o, n'') ∧ RL k' n'' c' := by
  obtain ⟨-, ⟨hfl0, hly⟩, hpa0, hst0, -⟩ := hr0
  have hfl : ∃ hp : Std.I32, hp.val = n.h.val - 1 ∧ flags_at n.side.scan hp = ok true := hfl0
  have hpa : ∃ hp : Std.I32, hp.val = n.h.val - 1 ∧
      ceres_core.ppu.display.background.relation.rest.pipe_at n.pipe hp = ok true := hpa0
  have hst : ∃ hp : Std.I32, hp.val = n.h.val - 1 ∧
      store_at n.side n.odd n.pipe.xs n.oamX hp = ok true := hst0
  obtain ⟨hp0, hpv, hpf⟩ := hfl
  obtain ⟨hq, hqv, hpp⟩ := hpa
  obtain ⟨hw, hwv, hps⟩ := hst
  have eqq : hq = hp0 := IScalar.eq_of_val_eq (by omega)
  have eqw : hw = hp0 := IScalar.eq_of_val_eq (by omega)
  rw [eqq] at hpp
  rw [eqw] at hps
  -- the first edge (at `n.h`) and the store's, from the scan's state at `n.h - 1`
  obtain ⟨h1, n1, e1, p1, x1, r1, hh1, hn1, he1, hp1, hx1, hr1, -, hfa1, hpa1, hsa1, -⟩ :=
    ceres_core.rest.store_line_edge kFl kRest kX kS n.oamX (ysOf n).1 i.2.1.1 (by omega)
      (by omega) hly hpf hpp hps
  have hv1 : h1.val = n.h.val := by
    have := ceres_core.rest.add_val hh1 (by scalar_tac) (by scalar_tac)
    simp at this
    omega
  have hs1' : h1 = n.h := IScalar.eq_of_val_eq hv1
  subst hs1'
  -- the second edge (at `n.h + 1`)
  obtain ⟨a, n2, e2, p2, x2, r2, ha, hn2, he2, hp2, hx2, hr2, -, hfa2, hpa2, hsa2, -⟩ :=
    ceres_core.rest.store_line_edge (p := { p1 with xs := r1.1 }) kFl kRest kX kS n.oamX
      (ysOf n).2 i.2.1.2 (by omega) (by omega) hly hfa1 hpa1 hsa1
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.rest.add_val ha (by scalar_tac) (by scalar_tac)
    simpa using this
  have hq' : QuietAt n i := by
    unfold QuietAt
    refine ⟨hf1, hf2, ?_⟩
    intro n1' e1' p1' hn1' he1' hp1'
    rw [net_edge_dma_off n.side n.h n.line (ysOf n).1 (by omega), hn1] at hn1'
    obtain rfl := Result.ok_injective hn1'
    rw [he1] at he1'
    obtain rfl := Result.ok_injective he1'
    rw [hp1] at hp1'
    obtain rfl := Result.ok_injective hp1'
    have hf := fetch_off_of_pipe _ _ (by omega) (by omega) hpa1
    rw [fetch_read_xs, fetch_hold_xs] at hf
    refine ⟨hf.1, hf.2, ?_⟩
    intro x1' r1' a' n2' e2' p2' hx hr ha' hn2' he2' hp2'
    rw [hx1] at hx
    obtain rfl := Result.ok_injective hx
    rw [store_edge_dma_off p1.xs n.odd n1 n.h n.line x1 (by omega), hr1] at hr
    obtain rfl := Result.ok_injective hr
    rw [ha] at ha'
    obtain rfl := Result.ok_injective ha'
    rw [net_edge_dma_off n1 a n.line (ysOf n).2 (by omega), hn2] at hn2'
    obtain rfl := Result.ok_injective hn2'
    rw [he2] at he2'
    obtain rfl := Result.ok_injective he2'
    rw [hp2] at hp2'
    obtain rfl := Result.ok_injective hp2'
    have hf2' := fetch_off_of_pipe _ a (by omega) (by omega) hpa2
    rw [fetch_read_xs, fetch_hold_xs] at hf2'
    exact hf2'
  have hd : lineDotD n i false = ok (o, n') := by
    rw [lineDotD_off n i (by omega)]
    exact hn
  obtain ⟨ix, hL⟩ := lineDotDL_quietAt n i (by omega) hq' hd
  exact ⟨{ n' with index := ix, reading := false }, hL, rl_index ix false hr⟩

end scan_tail

/-! ### Line 0's first line with OAM's latches settled -/

section first_line
open ceres_core.ppu.display.objects.relation

/-- `NotScanning` with the scan only held low: not scanning and CENO low before
the dot and after each of its edges, for the run `r` and any latches. -/
def NotScanningC (n : NetLine) (r : Bool) : Prop :=
  n.side.scan.scanning = false ∧ n.side.scan.ceno = false ∧
  ∀ (l : ceres_netlist.oam.NetOamLatches) (n1 : ceres_core.ppu.display.objects.relation.NetSide),
    net_edge_dma { n.side with latches := l } n.h n.line (ysOf n).1 r = ok n1 →
    (n1.scan.scanning = false ∧ n1.scan.ceno = false) ∧
    ∀ (a : I32) (l' : ceres_netlist.oam.NetOamLatches)
      (n2 : ceres_core.ppu.display.objects.relation.NetSide),
      n.h + 1#i32 = ok a → net_edge_dma { n1 with latches := l' } a n.line (ysOf n).2 r = ok n2 →
      n2.scan.scanning = false ∧ n2.scan.ceno = false

/-- `lineDotDL_idle` from `NotScanningC`: the same proof, with CENO's facts from it. -/
theorem lineDotDL_idle_c (n : NetLine) (i : LineIn) (r : Bool) (hb : n.h.val ≤ 9000)
    (hs : NotScanningC n r) {o m} (hd : lineDotD n i r = ok (o, m)) :
    ∃ m', lineDotDL n i r = ok (o, m') ∧ LatchesIdx m m' := by
  obtain ⟨-, -, hs2⟩ := hs
  have hh10 : n.h.val ≤ 10000 := by omega
  unfold lineDotD at hd
  obtain ⟨n1, hn1, hd⟩ := bind_eq_ok hd
  obtain ⟨e1, he1, hd⟩ := bind_eq_ok hd
  obtain ⟨p1, hp1, hd⟩ := bind_eq_ok hd
  obtain ⟨s1, hs1, hd⟩ := bind_eq_ok hd
  obtain ⟨x1, hx1, hd⟩ := bind_eq_ok hd
  obtain ⟨r1, hr1, hd⟩ := bind_eq_ok hd
  obtain ⟨a, ha, hd⟩ := bind_eq_ok hd
  obtain ⟨n2, hn2, hd⟩ := bind_eq_ok hd
  obtain ⟨e2, he2, hd⟩ := bind_eq_ok hd
  obtain ⟨p2, hp2, hd⟩ := bind_eq_ok hd
  obtain ⟨s2, hs2', hd⟩ := bind_eq_ok hd
  obtain ⟨x2, hx2, hd⟩ := bind_eq_ok hd
  obtain ⟨r2, hr2, hd⟩ := bind_eq_ok hd
  obtain ⟨b, hbb, hd⟩ := bind_eq_ok hd
  simp only [Result.ok.injEq, Prod.mk.injEq] at hd
  obtain ⟨ho, hm⟩ := hd
  subst ho hm
  rcases r1 with ⟨xs1, o1⟩
  rcases r2 with ⟨xs2, o2⟩
  have hd1 := hs2 n.side.latches n1 hn1
  have hn1c : n1.scan.ceno = false := hd1.1.2
  have hn2' := hd1.2 a n1.latches n2 ha hn2
  have hn2c : n2.scan.ceno = false := hn2'.2
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simpa using this
  have ha10 : a.val ≤ 10000 := by omega
  have hxs2 : xs2 = p2.xs := store_dma_xs hn2c hr2
  subst hxs2
  -- the second edge's latches, the index lines, the store and the CPU's read
  obtain ⟨q1, hq1, hq1P⟩ := line_latches_ok n1 o1 n.side.latches n.odd n.reading
    { p1 with xs := xs1 } n.index n.h hh10 i.2.1.1.addr r i.1.1 (arraysOf n)
  have hq1s : q1.2.1.scan = n1.scan := by
    have := congrArg (fun s : NetSide => s.scan) hq1P
    exact this
  have hq1c : q1.2.1.scanned = n1.scanned := by
    have := congrArg (fun s : NetSide => s.scanned) hq1P
    exact this
  have hq1l : q1.2.1.slots = n1.slots := by
    have := congrArg (fun s : NetSide => s.slots) hq1P
    exact this
  obtain ⟨ix1, hix1⟩ := index_lines_ok n.index { p1 with xs := xs1 } q1.2.1
  obtain ⟨D2, hD2, hDsc, hDsd, hDsl⟩ := net_edge_dma_latch (S := n1) (S' := q1.2.1)
    (y := (ysOf n).2) (r := r) ha10 hn1c hq1s hq1c hq1l hn2 hn2c
  have hD2c : D2.scan.ceno = false := by rw [hDsc]; exact hn2c
  obtain ⟨⟨xs2', o2'⟩, hst2⟩ := store_dma_ex p2.xs q1.2.2 D2 a n.line x2 r ha10 hD2c
  have hxs2' : xs2' = p2.xs := store_dma_xs hD2c hst2
  subst hxs2'
  obtain ⟨q2, hq2, hq2P⟩ := line_latches_ok D2 o2' q1.2.1.latches q1.2.2 q1.1
    { p2 with xs := p2.xs } ix1 a ha10 i.2.1.2.addr r i.1.2 (arraysOf n)
  have hq2s : q2.2.1.scan = D2.scan := by
    have := congrArg (fun s : NetSide => s.scan) hq2P
    exact this
  have hq2c : q2.2.1.scanned = D2.scanned := by
    have := congrArg (fun s : NetSide => s.scanned) hq2P
    exact this
  have hq2l : q2.2.1.slots = D2.slots := by
    have := congrArg (fun s : NetSide => s.slots) hq2P
    exact this
  obtain ⟨ix2, hix2⟩ := index_lines_ok ix1 { p2 with xs := p2.xs } q2.2.1
  have hL : lineDotDL n i r = ok (p1.mode3 && !s1 && s2, endLine { n with side := q2.2.1, h := b, pipe := { p2 with xs := p2.xs }, odd := q2.2.2, index := ix2, reading := q2.1 }) := by
    unfold lineDotDL
    simp only [hn1, he1, hp1, hs1, hx1, hr1, hq1, hix1, ha, hD2, hDsc, he2, hp2, hs2', hx2,
      hst2, hq2, hix2, hbb, bind_ok]
  refine ⟨_, hL, ?_⟩
  apply endLine_latchesIdx
  all_goals first
    | rfl
    | (simp [hq2s, hDsc]; done)
    | (simp [hq2c, hDsd]; done)
    | simp [hq2l, hDsl]

theorem s4_eq_fields {s t : ceres_netlist.oam_scan.NetScan}
    (h : ceres_netlist.oam_scan.NetScan.Insts.CoreCmpPartialEqNetScan.eq s t = ok true) :
    s.scanning = t.scanning ∧ s.ceno = t.ceno := by
  unfold ceres_netlist.oam_scan.NetScan.Insts.CoreCmpPartialEqNetScan.eq at h
  repeat' split at h
  all_goals simp_all

theorem s4_first_scan_idle {h : I32} {ns : ceres_netlist.oam_scan.NetScan}
    (hns : ceres_core.ppu.display.objects.relation.first_scan h = ok ns) :
    ns.scanning = false ∧ ns.ceno = false := by
  unfold ceres_core.ppu.display.objects.relation.first_scan at hns
  obtain ⟨i, -, hns⟩ := bind_eq_ok hns
  split at hns <;> (simp only [Result.ok.injEq] at hns; subst hns; simp)

theorem s4_first_side_idle {net : ceres_core.ppu.display.objects.relation.NetSide} {h : I32}
    (hs : ceres_core.ppu.display.objects.relation.first_side_at net h = ok true) :
    net.scan.scanning = false ∧ net.scan.ceno = false := by
  unfold ceres_core.ppu.display.objects.relation.first_side_at at hs
  obtain ⟨ns, hns, hs⟩ := bind_eq_ok hs
  obtain ⟨b, hb, hs⟩ := bind_eq_ok hs
  obtain ⟨b1, -, hs⟩ := bind_eq_ok hs
  simp only [Result.ok.injEq, Bool.and_eq_true] at hs
  have hbt : b = true := hs.1.1
  rw [hbt] at hb
  have e := s4_eq_fields hb
  have f := s4_first_scan_idle hns
  exact ⟨e.1.trans f.1, e.2.trans f.2⟩

/-- One edge beside the DMA, from a side and pipeline in line 0's shapes at `h`
(`0` to `165`), with any latches: the edge at `a = h + 1` gives a side in line 0's
shapes at `a`, and a pipeline in them too (from `first_line_edge`). -/
theorem s4_first_edge (kE : ceres_core.rest.KaniFirstEdge)
    {S : ceres_core.ppu.display.objects.relation.NetSide} {h a : I32}
    {p : ceres_netlist.render_edge.NetPipeline}
    (line : ceres_core.ppu.display.objects.relation.Line)
    (oamX : Std.Array Std.U8 40#usize) (y : Std.U8)
    (o : ceres_netlist.oam.NetOamLatches)
    (f : ceres_core.ppu.display.background.relation.rest.Free)
    (l : ceres_netlist.oam.NetOamLatches)
    (hlo : 0 ≤ h.val) (hhi : h.val ≤ 165)
    (hs : ceres_core.ppu.display.objects.relation.first_side_at S h = ok true)
    (hp : ceres_core.ppu.display.background.relation.rest.first_pipe_at p h = ok true)
    (ha : h + 1#i32 = ok a) :
    ∃ n' p', ceres_core.ppu.display.objects.relation.net_edge { S with latches := l } a line y
        = ok n' ∧
      ceres_core.ppu.display.objects.relation.first_side_at n' a = ok true ∧
      ceres_core.ppu.display.background.relation.rest.first_pipe_at p' a = ok true := by
  obtain ⟨h', n', -, p1, -, r, hh, hn, -, -, -, -, -, hs', hp', -⟩ :=
    ceres_core.rest.first_line_edge kE (n := { S with latches := l }) (o := o) (line := line)
      oamX y f hlo hhi hs hp
  rw [ha] at hh
  simp only [Result.ok.injEq] at hh
  subst hh
  exact ⟨n', _, hn, hs', hp'⟩

/-- Line 0's scan not scanning, CENO low, at its dots `h` (`1` to `165`, odd) and
after both of its edges, whatever the latches: `FirstN`'s shapes give both. -/
theorem s4_notScanning_line0 (kE : ceres_core.rest.KaniFirstEdge) {n : NetLine} {i : LineIn}
    (hf : FirstN n) (h165 : n.h.val ≤ 165) : NotScanningC n false := by
  obtain ⟨hlo, -, -, ⟨hp, hpv, hs, hpa⟩, -⟩ := hf
  have hb10 : n.h.val ≤ 10000 := by omega
  obtain ⟨b, hb, -⟩ := ceres_core.scan.i32_add (x := hp) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  have hbh : b = n.h := IScalar.eq_of_val_eq (by
    have := ceres_core.mode3.i32_add_val hb
    simp at this
    omega)
  rw [hbh] at hb
  have hsc := s4_first_side_idle hs
  refine ⟨hsc.1, hsc.2, fun l n1 hd => ?_⟩
  rw [net_edge_dma_off _ _ _ _ hb10] at hd
  obtain ⟨n', p1, hn', hs1, hp1⟩ := s4_first_edge kE n.line n.oamX (ysOf n).1 n.odd i.2.1.1 l
    (by omega) (by omega) hs hpa hb
  rw [hn'] at hd
  simp only [Result.ok.injEq] at hd
  subst hd
  refine ⟨s4_first_side_idle hs1, fun a l' n2 ha hd2 => ?_⟩
  have hav : a.val ≤ 10000 := by
    have := ceres_core.mode3.i32_add_val ha
    simp at this
    omega
  rw [net_edge_dma_off _ _ _ _ hav] at hd2
  obtain ⟨n3, -, hn3, hs3, -⟩ := s4_first_edge kE n.line n.oamX (ysOf n).2 n.odd i.2.1.2 l'
    (by omega) h165 hs1 hp1 ha
  rw [hn3] at hd2
  simp only [Result.ok.injEq] at hd2
  subst hd2
  exact s4_first_side_idle hs3

/-- Line 0's dots after the LCD is turned on, up to mode 3's start (`1` to
`165`), with OAM's latches settled (the DMA off): the scan does not run
on that line, so the dot is the plain one but for the latches, the index
lines and the CPU's read. -/
theorem latched_first_line (kE : ceres_core.rest.KaniFirstEdge) {n n' : NetLine} {i : LineIn}
    {o : Bool} (hf : FirstN n) (h165 : n.h.val ≤ 165) (hn : lineDot n i = ok (o, n')) :
    ∃ n'', lineDotDL n i false = ok (o, n'') ∧ LatchesIdx n' n'' := by
  have hb : n.h.val ≤ 9000 := by omega
  have hd : lineDotD n i false = ok (o, n') := by
    rw [lineDotD_off n i hb]
    exact hn
  exact lineDotDL_idle_c n i false hb (s4_notScanning_line0 kE (i := i) hf h165) hd

end first_line

/-! ### The scan's dots, put together -/

/-- The CPU on OAM (FExx) at an edge of the scan's last dots (`153` to
`161`): the one dot of the scan whose latches ceres does not follow. -/
def ScanTailCpu (n : NetLine) (i : LineIn) : Prop :=
  153 ≤ n.h.val ∧ n.h.val ≤ 161 ∧
    (i.2.1.1.addr.val / 256 = 254 ∨ i.2.1.2.addr.val / 256 = 254)

/-- The scan's dots are odd, from `-7` to `161`. -/
theorem rl_scan_h {n : NetLine} {c : CerFull} (hr : RL .scan n c) :
    -7 ≤ n.h.val ∧ n.h.val ≤ 161 ∧ n.h.val % 2 = 1 := by
  obtain ⟨⟨-, ⟨k, hk, hh, -⟩ | ⟨j, hh, hm⟩ | ⟨j, hh, hm⟩⟩, -⟩ := hr
  · simp only [scanSide] at hh; omega
  · obtain ⟨_, _, ha, -⟩ := hm
    have := ceres_core.scan.anchor_range ha
    simp only [scanSide] at hh; omega
  · obtain ⟨_, _, _, ha, -⟩ := hm
    have := ceres_core.scan.anchor_range ha
    simp only [scanSide] at hh; omega

/-- A dot of the scan with OAM's latches settled (the DMA off), but for
the CPU on OAM at its last dots: where the plain dot leaves the pair
related, so does it. -/
-- @assumes scan-first-dot-latches-only
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem latched_scan (kF : ceres_core.scan.KaniFirstDot) (kFl : ceres_core.rest.KaniScanFlags)
    (kRest : ceres_core.rest.KaniRestScan) (kX : ceres_core.rest.KaniScanKeepsXs)
    (kS : ceres_core.rest.KaniStoreEdge)
    {n n' : NetLine} {i : LineIn} {o : Bool} {c c' : CerFull} {k' : Phase}
    (hr0 : RL .scan n c) (hk : ¬ ScanTailCpu n i)
    (hn : lineDot n i = ok (o, n')) (hr : RL k' n' c') :
    ∃ n'', lineDotDL n i false = ok (o, n'') ∧ RL k' n'' c' := by
  obtain ⟨hlo, hhi, hodd⟩ := rl_scan_h hr0
  by_cases h7 : n.h.val = -7
  · exact latched_first kF kFl h7 hr0 hn hr
  by_cases h151 : n.h.val ≤ 151
  · exact latched_mid kFl (by omega) h151 hr0 hn hr
  have h153 : 153 ≤ n.h.val := by omega
  simp only [ScanTailCpu, not_and, not_or] at hk
  obtain ⟨hf1, hf2⟩ := hk h153 hhi
  exact latched_tail kFl kRest kX kS h153 hhi hr0 hf1 hf2 hn hr

/-! ### The line with the LCD's switch, OAM's latches settled -/

/-- The netlist's dot with the LCD's switch, OAM's latches settled (the
DMA off): the line's dot `lineDotDL`. -/
def netLcdDotL (n : NetLcdLine) (i : LcdIn) : Result (Bool × NetLcdLine) :=
  if i.1 && n.on then do
    let (o, l) ← lineDotDL n.blocks i.2 false
    ok (o, ⟨l, true⟩)
  else do
    let l ← offDot n.blocks i.2
    ok (false, ⟨l, i.1⟩)

/-- `KLcd`, and the CPU on OAM at the scan's last dots (`ScanTailCpu`),
whose latches ceres does not follow. -/
-- @assumes cpu-does-not-address-oam
def KLcdL (n : NetLcdLine) (c : CerFull) (i : LcdIn) (j : CerLcdIn) : Prop :=
  KLcd n c i j ∨ (i.1 = true ∧ n.on = true ∧ ScanTailCpu n.blocks i.2)

/-- A phase other than the scan's keeps its relation with the LCD's switch
under other latches, index lines and CPU's read. -/
theorem rlcd_latchesIdx {k : Phase} (hk : k ≠ .scan) {m m' : NetLine} {c : CerFull}
    (hl : LatchesIdx m m') (hr : RLcd k ⟨m, true⟩ c) : RLcd k ⟨m', true⟩ c := by
  unfold LatchesIdx at hl
  rw [hl]
  cases k with
  | scan => exact absurd rfl hk
  | _ => exact hr

/-- The relation with the LCD's switch, the LCD on, out of line 0's first
line: the line's. -/
theorem rl_of_rlcd {k : Phase} {l : NetLine} {c : CerFull} (hk : k ≠ .first)
    (h : RLcd k ⟨l, true⟩ c) : RL k l c := by
  cases k with
  | off => exact absurd h.1 (by simp)
  | first => exact absurd rfl hk
  | _ => exact h.2

/-- The line's phases with the LCD's switch, OAM's latches settled (the DMA
off): `lcd_phases_first`'s, but for the CPU on OAM at the scan's last dots. -/
-- @assumes scan-first-dot-latches-only
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem lcd_phases_latched (kF : ceres_core.scan.KaniFirstDot)
    (kFl : ceres_core.rest.KaniScanFlags) (kRest : ceres_core.rest.KaniRestScan)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kE : ceres_core.rest.KaniScanEnded) (kEdge : ceres_core.rest.KaniFirstEdge)
    (hL : ∀ k, StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p) KLcd (RLcd k)
      (fun n c => ∃ k', RLcd k' n c ∧ (k = .first → k' ≠ .scan) ∧
        (k' = .first → k = .off ∨ k = .first))) :
    ∀ k, StepsInto netLcdDotL cerLcdDot RDILcd (fun o p => o = p) KLcdL (RLcd k)
      (fun n c => ∃ k', RLcd k' n c) := by
  intro k n c hr i j hij
  rcases hL k n c hr i j hij with hK | ⟨o, n', p, c', hn, hc, ho, k', hk', hfs, hff⟩
  · exact Or.inl (Or.inl hK)
  by_cases hb : (i.1 && n.on) = true
  swap
  · refine Or.inr ⟨o, n', p, c', ?_, hc, ho, k', hk'⟩
    have hb' : (i.1 && n.on) = false := by simpa using hb
    simpa [netLcdDotL, netLcdDot, hb'] using hn
  have hon : n.on = true := by simp at hb; exact hb.2
  have hi1 : i.1 = true := by simp at hb; exact hb.1
  simp only [netLcdDot, hb, ↓reduceIte] at hn
  obtain ⟨⟨o0, l⟩, hl, hn⟩ := bind_eq_ok hn
  simp at hn
  obtain ⟨rfl, rfl⟩ := hn
  have hlift : ∀ l'', lineDotDL n.blocks i.2 false = ok (o0, l'') → RLcd k' ⟨l'', true⟩ c' →
      ∃ o n' p c', netLcdDotL n i = ok (o, n') ∧ cerLcdDot c j = ok (p, c') ∧ o = p ∧
        ∃ k', RLcd k' n' c' := by
    intro l'' h1 h2
    exact ⟨o0, ⟨l'', true⟩, p, c', by simp [netLcdDotL, hb, h1], hc, ho, k', h2⟩
  cases k with
  | off => exact absurd hr.1 (by simp [hon])
  | first =>
    obtain ⟨-, hfn, hfc⟩ := hr
    obtain ⟨-, -, ⟨d, -, hdv, hd83⟩, -, -⟩ := hfc
    have hks : k' ≠ .scan := hfs rfl
    obtain ⟨l'', h1, hLI⟩ := latched_first_line kEdge hfn (by omega) hl
    exact Or.inr (hlift l'' h1 (rlcd_latchesIdx hks hLI hk'))
  | scan =>
    have hrl := hr.2
    by_cases hT : ScanTailCpu n.blocks i.2
    · exact Or.inl (Or.inr ⟨hi1, hon, hT⟩)
    have hkf : k' ≠ .first := fun h => by simpa using hff h
    obtain ⟨l'', h1, h2⟩ := latched_scan kF kFl kRest kX kS hrl hT hl (rl_of_rlcd hkf hk')
    exact Or.inr (hlift l'' h1 (rlcd_of h2))
  | _ =>
    have hrl := hr.2
    have hkf : k' ≠ .first := fun h => by simpa using hff h
    obtain ⟨he, hlo, hhi⟩ := rl_ended (by simp) hrl
    obtain ⟨l'', h1, h2⟩ := latched_transfer kE he hlo hhi hl (rl_of_rlcd hkf hk')
    exact Or.inr (hlift l'' h1 (rlcd_of h2))

end ceres_core.sketch.dmg.line
