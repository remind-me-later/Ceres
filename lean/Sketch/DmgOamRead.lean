import Sketch.DmgMixer
import Ceres.Bisim.OamRead
import Ceres.Bisim.Locks
open ceres_core.mode3 (StartDiff FedStartK)
open Aeneas Aeneas.Std Result

/-!
# The CPU's OAM reads in the line

A CPU read of OAM's page (FE00 to FEFF) is the M-cycle's access, as a write is
(`mapping-oam-read`): ceres's reads OAM as `cpu_read_oam_area` has it at
the start of the dot that starts at the netlist's E, under its locks as its
state has them (on the DMG its write lock holds reads off too), FF where an
OAM DMA is on; the netlist's takes FF unless OAM is free (the scan's BESU,
render's mode 3 latch XYMU and the OAM DMA low) as G and H end, the
M-cycle's second dot's two edges, and then OAM's byte, as OAM held it as F
ended (the first dot's end); past OAM's 160 bytes (the unusable area, FEA0
to FEFF) FF, OAM's RAM having no word there.

The line gives the byte read beside its M-cycle (`netMR`, `cerMR`). The
reads it leaves out (`ReadK`): ceres's OAM bug (`CerOdd`), the scan's (as
the writes'), mode 3's last dot (`HBlankStart`: where mode 3 ends between F
and G, the netlist takes the byte render's address left in OAM's latches,
`oam-read-as-mode-3-ends`), line 0 from its OAM lock (as the writes'), an
OAM DMA that starts or ends between E and G, and the unusable area's reads
with ceres's locks off, where ceres's DMG reads 00 (`unusable-area-reads`).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.oam_read (latched read_keeps_of)
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue.dma (DmaSeen)

/-! ### Ceres's read lock -/

/-- The states where both of ceres's OAM locks are off, whatever the
search's index (`locks.rs`). -/
def readOpen : ppu.display.state.State → Bool
  | .LcdOn | .FirstLine | .FirstLineOamLock | .LineOamWriteLock | .LineLy
  | .HBlankStart | .HBlankHdma | .HBlankPalettesUnlock | .LineEnd | .NextLine
  | .LongLineEnd | .VBlankLine | .VBlankLy | .VBlankLyCompare
  | .VBlankLineRest | .VBlankLineEnd | .Line153 | .Line153Ly | .Line153LyZero | .Line153Compare
  | .Line153CompareZero | .Line153LycGlitch | .FrameEnd => true
  | _ => false

/-- Ceres's OAM locks, where its locks are as its state has them (`locks.rs`). -/
theorem read_lock {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true)
    (hs : readOpen p.pace.state = true) :
    (locksOf p).oam_read_blocked = false ∧ (locksOf p).oam_write_blocked = false := by
  have h := locksOf_frame hl
  revert hs
  cases hst : p.pace.state <;> rw [hst] at h <;>
    simp only [ppu.display.locks.locks, Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h <;>
    simp [readOpen, ← h]

/-- In HBlank's relation, at the M-cycle's E, ceres's OAM locks are off. -/
theorem hblank_open {n : NetLine} {c : CerFull} (hr : RL .hblank n c) (hE : n.h.val % 8 = 1) :
    (locksOf c.ppu).oam_read_blocked = false ∧ (locksOf c.ppu).oam_write_blocked = false := by
  obtain ⟨-, ⟨-, -, -, hhi⟩, ⟨-, hat, hclk, -⟩⟩ := hr
  simp only [idleOf] at hhi
  have hf := hblank_facts hat
  apply read_lock (frame_locks (hblank_at_frame hat))
  have hle : ceres_core.glue.lineClock c.ppu ≤ 896 := by omega
  have hnot : ppu.display.glue.hblank.ends_line c.ppu.pace.state ≠ ok false := fun e => by
    have := hf.2.2.2.2.1 e; omega
  rcases hf.2.2.2.2.2.1 with e | e | e | e | e | e | e | e <;>
    simp_all [readOpen, ppu.display.glue.hblank.ends_line]

/-- In VBlank's relation, at the M-cycle's E, ceres's OAM locks are off. -/
theorem vblank_open {n : NetLine} {c : CerFull} (hr : RL .vblank n c) (hE : n.h.val % 8 = 1) :
    (locksOf c.ppu).oam_read_blocked = false ∧ (locksOf c.ppu).oam_write_blocked = false := by
  obtain ⟨-, ⟨-, -, hhi, -⟩, ⟨-, hat, -⟩⟩ := hr
  simp only [idleOf] at hhi
  rcases hat with hat | ⟨-, h899, -⟩
  · have hf := vblank_facts hat
    apply read_lock (frame_locks (vblank_at_frame hat))
    rcases hf.2.2.2.2.1 with e | e | e | e | e | e | e | e | e | e | e | e | e | e <;>
      simp_all [readOpen]
  · omega

/-- With the LCD off, ceres's OAM locks are off. -/
theorem off_open {p : ppu.Ppu} (h : ppu.display.glue.lcd.off_at p = ok true) :
    (locksOf p).oam_read_blocked = false ∧ (locksOf p).oam_write_blocked = false := by
  unfold ppu.display.glue.lcd.off_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨s, b1⟩, hsb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b6, hb6, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hb1 : b1 = true := by tauto
  have hb6t : b6 = true := h.2
  subst hb1 hb6t
  have hst : p.pace.state = .LcdOn ∧ s = .LcdOn := by
    cases hs : p.pace.state <;> simp [hs] at hsb <;> simp_all
  obtain ⟨hp, rfl⟩ := hst
  have hr := read_lock hb6 (by simp [readOpen])
  have e : locksOf { pace := { p.pace with state := .LcdOn }, mode3 := p.mode3, core := p.core } = locksOf p :=
    locksOf_congr (by simp [hp]) rfl rfl rfl
  rwa [e] at hr

/-- On line 0 after the LCD is turned on, before its OAM lock, ceres's OAM
locks are off. -/
theorem first_open {n : NetLine} {c : CerFull} (hc : FirstC n c)
    (hs : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock) :
    (locksOf c.ppu).oam_read_blocked = false ∧ (locksOf c.ppu).oam_write_blocked = false := by
  obtain ⟨-, hat, -⟩ := hc
  apply read_lock (frame_locks (first_at_frame hat))
  rcases hs with e | e <;> simp [e, readOpen]

/-! ### The netlist's copy of OAM through its dots -/

/-- The line's copy of OAM, and its VRAM (which no dot of the line changes
either). -/
def copyOf (b : NetLine) : Std.Array U8 40#usize × Std.Array U8 40#usize ×
    Std.Array U8 40#usize × Std.Array U8 40#usize × (Nat → U8) :=
  (b.oamX, b.oamY, b.oamT, b.oamA, b.vram)

theorem netOamByte_congr {m n : NetLine} (h : copyOf m = copyOf n) (a : Nat) :
    netOamByte m a = netOamByte n a := by
  simp only [copyOf, Prod.mk.injEq] at h
  obtain ⟨hx, hy, ht, ha, -⟩ := h
  unfold netOamByte oamOf
  split <;> simp [hx, hy, ht, ha]

/-- The line's dot leaves its copy of OAM. -/
theorem lineDot_copy {n : NetLine} {i : LineIn} {o n'} (h : lineDot n i = ok (o, n')) :
    copyOf n' = copyOf n := by
  unfold lineDot at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  unfold endLine
  split <;> rfl

/-- So does the dot with OAM's latches settled. -/
theorem lineDotDL_copy {n : NetLine} {i : LineIn} {r : Bool} {o n'}
    (h : lineDotDL n i r = ok (o, n')) : copyOf n' = copyOf n := by
  unfold lineDotDL at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  unfold endLine
  split <;> rfl

/-- So does the dot with the LCD's switch. -/
theorem netLcdDot_copy {l : NetLcdLine} {i : LcdIn} {o l'} (h : netLcdDot l i = ok (o, l')) :
    copyOf l'.blocks = copyOf l.blocks := by
  unfold netLcdDot at h
  split at h
  · obtain ⟨⟨o1, n1⟩, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    exact lineDotDL_copy hn
  · obtain ⟨n1, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    unfold offDot at hn
    obtain ⟨_, -, hn⟩ := bind_eq_ok hn
    rw [← Result.ok_injective hn]
    rfl

/-- Past the scan the line is not in the DMA scan's. -/
theorem m3_not_dscan {n : NetLcdLine} {c : CerFull} (hr : RL .mode3 n.blocks c) :
    ¬ DScanL n c := by
  rintro ⟨-, hg, -⟩
  obtain ⟨-, -, -, -, h161, -⟩ := hg
  obtain ⟨-, ⟨-, -, hlo, -⟩, -⟩ := hr
  simp only [fedOf] at hlo
  omega

/-- Whatever the relation's phase, it holds the whole of OAM as ceres's. -/
theorem rlcd_copy {k : Phase} {l : NetLcdLine} {c : CerFull} (h : RLcd k l c) :
    OamCopy c.ppu l.blocks := by
  cases k
  case off => exact h.2.2.2.2
  case first => exact h.2.2.2.2.2.2
  case start => exact h.2.2.2.2.2.2.2.2.2.2.1
  case mode3 => exact h.2.2.2.2.2.2.2.2.2.2.1
  all_goals exact rl_xs h.2 (by simp)

/-! ### OAM free as the netlist's dot's edges end -/

/-- On line 0 after the LCD is turned on, up to the edge `156`, OAM is free
as both of the dot's edges end: no scan, mode 3 not yet risen (`158`). -/
-- @assumes pipeline-first-line
theorem first_frees (kE : ceres_core.rest.KaniFirstEdge) {n : NetLine} {i : LineIn}
    (hf : FirstN n) (h155 : n.h.val ≤ 155) : lineFrees n i = ok (true, true) := by
  obtain ⟨hlo, -, -, ⟨hp, hpv, hs, hpa⟩, -⟩ := hf
  obtain ⟨h1, n1, e1, p1, x1, r1, hh1, hn1, he1, hp1, -, hx1, hr1, hf1, hpa1, -⟩ :=
    ceres_core.rest.first_line_edge kE (o := n.odd) (line := n.line) n.oamX (ysOf n).1 i.2.1.1
      (by omega) (by omega) hs hpa
  have hv1 : h1.val = n.h.val := by
    have := ceres_core.mode3.i32_add_val hh1; simp at this; omega
  have e1' : h1 = n.h := IScalar.eq_of_val_eq hv1
  subst e1'
  obtain ⟨h2, n2, e2, p2, x2, r2, hh2, hn2, he2, hp2, -, hx2, hr2, hf2, hpa2, -⟩ :=
    ceres_core.rest.first_line_edge kE (o := r1.2) (line := n.line) n.oamX (ysOf n).2 i.2.1.2
      (by omega) (by omega) hf1 hpa1
  have hv2 : h2.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val hh2; simpa using this
  have hm1 : p1.mode3 = false :=
    first_pipe_low (p := { p1 with xs := r1.1 }) hpa1 (by omega) (by omega)
  have hm2 : p2.mode3 = false :=
    first_pipe_low (p := { p2 with xs := r2.1 }) hpa2 (by omega) (by omega)
  unfold lineFrees
  simp only [hn1, he1, hp1, hx1, hr1, hh2, hn2, he2, hp2, bind_ok]
  simp [oamFree, first_side_scanning hf1, first_side_scanning hf2, hm1, hm2]

/-- Out of mode 3, the scan ended and the pipeline at rest or just stopped
(HBlank, VBlank) short of the line's end: OAM is free as both edges of the
next dot end. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem idle_read_frees (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) {n n1 : NetLine} {i0 i1 : LineIn} {o}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hodd : n.h.val % 2 = 1) (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 899)
    (hp : ceres_core.rest.HRest n.pipe) (hd : lineDotDL n i0 false = ok (o, n1)) :
    lineFrees n1 i1 = ok (true, true) := by
  obtain ⟨r, hl, hrv, hre, hrr⟩ := ceres_core.rest.line_idle_dot kE kEnd kH (line := n.line)
    (s := ((n.side.scan, n.h), n.pipe)) (ysOf n, i0.2.1) he hodd hlo (by simp only; omega) hp
  obtain ⟨side', odd', hd', hsc, -, -⟩ :=
    lineDot_hblank kE kEnd kH (i := i0) he hodd hlo (by omega) hp hl
  rw [← lineDotD_off n i0 (by omega)] at hd'
  obtain ⟨m', hm', hLI⟩ := lineDotDL_idle n i0 false (by omega)
    (notScanning_ended kE he hlo (by omega)) hd'
  rw [hd] at hm'
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hm')
  unfold LatchesIdx at hLI
  simp only at hrv
  rw [endLine_of_ne (by simp only; omega)] at hLI
  have hs1 : n1.side.scan = r.1.1 := by rw [hLI]; exact hsc
  have hh1 : n1.h = r.1.2 := by rw [hLI]
  have hp1 : n1.pipe = r.2 := by rw [hLI]
  have hln : n1.line = n.line := by rw [hLI]
  have he1 : ppu.display.objects.relation.scan_ended n1.side.scan = ok true := by rw [hs1]; exact hre
  have hlo1 : ceres_core.rest.EndedAt n1.line n1.h := by
    rw [hln, hh1]
    rcases hlo with h | ⟨h1, h2, h3⟩
    · exact Or.inl (by omega)
    · exact Or.inr ⟨by omega, h2, h3⟩
  have hrr1 : ceres_core.rest.HRest n1.pipe := by rw [hp1]; exact Or.inl hrr
  have hv1 : n1.h.val = n.h.val + 2 := by rw [hh1]; exact hrv
  obtain ⟨r2, hl2, hrv2, hre2, hrr2⟩ := ceres_core.rest.line_idle_dot kE kEnd kH (line := n1.line)
    (s := ((n1.side.scan, n1.h), n1.pipe)) (ysOf n1, i1.2.1) he1 (by simp only; omega) hlo1 (by simp only; omega) hrr1
  obtain ⟨side2, odd2, hd2, hsc2, -, -⟩ :=
    lineDot_hblank kE kEnd kH (i := i1) he1 (by omega) hlo1 (by omega) hrr1 hl2
  obtain ⟨f2, hf⟩ := idle_first_free kE kEnd kH (i := i1) he1 (by omega) hlo1 (by omega) hrr1 hd2
  obtain ⟨_, _, _, f2', -, -, -, hf', hf2⟩ := lineFrees_of_lineDot hd2
  rw [hf] at hf'
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hf')
  rw [hf, hf2]
  simp only at hrv2
  rw [endLine_of_ne (by simp only; omega)]
  simp [oamFree, hsc2, ended_not_scanning hre2, rest_latch_low hrr2]

/-- In mode 3, related, where the guard lets the dot's first edge through,
OAM stays mode 3's as that edge ends: its mode 3 latch set
(`mode3_dot`). -/
-- @assumes scan-outputs
theorem mode3_first_held (kani : ceres_core.mode3.Mode3Dot)
    (kE : ceres_core.rest.KaniScanEnded) {n : NetLine}
    {l : ppu.display.background.relation.Mode3Loop} {i : LineIn} {j : ceres_core.mode3.CerIn} {r}
    {k} (hr : ceres_core.mode3.Related k n.pipe l) (hs : ceres_core.rest.ScanIdle (fedOf n).2)
    (hcut : n.h.val ≤ 901) (hk : ¬ ceres_core.mode3.FedK k (fedOf n) l (fedIn n i) j)
    (hd : lineDotDL n i false = ok r) : ∃ f2, lineFrees n i = ok (false, f2) := by
  obtain ⟨g, hrg, hlg⟩ := hr
  obtain ⟨he, hodd, hlo, hhi⟩ := hs
  simp only [fedOf] at he hodd hlo hhi
  obtain ⟨n1, e1, p1, f2, hn1, he1, hp1, hf, -⟩ :=
    lineFrees_of_lineDotDL (by omega) (notScanning_ended kE he (Or.inl hlo) (by omega)) hd
  obtain ⟨s1, e, hs1, hend1, hoi, -, -⟩ :=
    ceres_core.rest.ended_edge (line := n.line) kE (ysOf n).1 he (Or.inl hlo) (by omega) i.2.1.1
  obtain ⟨nol, i2, hn1', -⟩ := net_edge_idle (y := (ysOf n).1) (ended_ceno he)
    ⟨by omega, by omega⟩ hs1 (ended_ceno hend1)
  rw [hn1] at hn1'
  obtain rfl := Result.ok_injective hn1'
  rw [he1] at hoi
  obtain rfl := Result.ok_injective hoi
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := n.h) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨s2, e2, hs2, he2, ho2, -, -⟩ := ceres_core.rest.ended_edge (line := n.line) (h := a) kE
    (ysOf n).2 hend1 (Or.inl (by simp at hav; omega)) (by simp at hav; omega) i.2.1.2
  obtain ⟨b, hb, -⟩ := ceres_core.scan.i32_add (x := n.h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hfe : ceres_core.mode3.fedEdges (fedOf n).2 (fedIn n i) = ok ((e1, e2), (s2, b)) := by
    simp [ceres_core.mode3.fedEdges, fedOf, fedIn, hs1, he1, ha, hs2, ho2, hb]
  have hgb := ceres_core.mode3.guard_of_not_dotK kani (i := (i.2.2, e1, e2)) (j := j)
    (fun h => hk ⟨(e1, e2), (s2, b), hfe, h⟩) hrg hlg
  obtain ⟨-, -, -, -, -, -, -, -, m1, hm1, hm1v, -⟩ :=
    ceres_core.mode3.mode3_dot kani (reads := j.2) hrg hgb
  rw [hp1] at hm1
  obtain rfl := Result.ok_injective hm1
  refine ⟨f2, ?_⟩
  rw [hf]
  simp [oamFree, hm1v]

/-- A dot of mode 3 short of its last (ceres's loop not at `HBlankStart`),
not a known difference: both lines' dots end nothing, and the pair is in
mode 3's relation after it. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem mode3_stay (kc : LineKani) {n : NetLine} {c : CerFull} {i : LineIn} {j : U8}
    (hr : RL .mode3 n c) (hij : RDI i j) (hK : ¬ KDot n c i j)
    (hb : (ceres_core.mode3.slept c.loop).state ≠ .HBlankStart) :
    ∃ n1 c1, lineDot n i = ok (false, n1) ∧ cerFullDot c j = ok (false, c1) ∧ RL .mode3 n1 c1 := by
  have hrl := hr
  obtain ⟨⟨g, hg, hlg⟩, hsi, hf⟩ := hr
  have hcut : n.h.val ≤ 901 := by
    obtain ⟨-, -, -, -, -, -, -, -, -, -, h873, -⟩ := hf
    omega
  have hnf : ¬ ceres_core.mode3.FedK c.lag (fedOf n) c.loop (fedIn n i) (inC c j) :=
    fun h => hK (kdot_m3 hrl h)
  rcases ceres_core.mode3.mode3_fed_steps kc.mode3Dot kc.scanEnded c.lag (fedOf n) c.loop
      ⟨⟨g, hg, hlg⟩, hsi, hcut⟩
      (fedIn n i) (inC c j) hij with hk | ⟨o, s, p, t, hn, hc, ho, hR, hsi'⟩
  · exact absurd hk hnf
  have hnd : ppu.display.background.relation.drawn (ceres_core.mode3.slept c.loop) = ok false := by
    obtain ⟨b, hbd⟩ := drawn_ok (ceres_core.mode3.slept c.loop)
    cases b
    · exact hbd
    · exact absurd (drawn_true hbd) hb
  have hp : p = false := by
    unfold ceres_core.mode3.cerStep ceres_core.mode3.cerDot at hc
    rw [hnd] at hc
    simp only [bind_ok, Bool.false_eq_true, ↓reduceIte] at hc
    obtain ⟨_, -, hc⟩ := bind_eq_ok hc
    exact (Prod.mk.inj (Result.ok_injective hc)).1.symm
  subst hp
  have hrel : ceres_core.mode3.Related (c.lag - 1) s.1 t := by
    rcases hR with h | h
    · exact h
    · have hst := ceres_core.mode3.netFed_stop hn
      rw [h.2.1] at hst
      have := dotOut_ended ho
      rw [← Result.ok_injective hst] at this
      cases this
  rcases m3_hC kc.mode3Dot kc.glue kc.drawn kc.length kc.drawnRests j hrl hc with hk | ⟨c', hdot,
      ha, -⟩
  · exact absurd (hk i) hK
  have hd := mode3_dot_line kc.scanEnded kc.restEnd kc.mode3Dot hg hlg hsi.1 hsi.2.2.1 hcut hnf hn hc ho
  have hout : fedOut o = false := by
    rcases ho with ⟨h0, -, -⟩ | ⟨-, h1, h2⟩
    · cases h0
    · simp [fedOut, h1, h2]
  rw [hout] at hd
  refine ⟨_, c', hd, hdot, ?_, hsi', m3_frame kc.scanEnded kc.length hf hn ha hrel hsi'⟩
  obtain ⟨l, rfl, ⟨hlt, -⟩⟩ := ha
  show ceres_core.mode3.Related (nextLag c) s.1 (cerMode3.put c l).loop
  rw [show (cerMode3.put c l).loop = t from hlt, nextLag_mode3 hrl.1]
  exact hrel

/-! ### The read in an M-cycle -/

/-- The netlist's CPU read of OAM's byte `a - FE00` in the M-cycle `x`
from E: its first dot run (E, F); FF where the OAM DMA holds OAM in the
second (G, H); else OAM's byte as the first dot left it where OAM is free as
both of the second's edges end, FF otherwise; FF past OAM's 160 bytes (FEA0
to FEFF), where OAM's RAM has no word and its bit lines keep the precharge
(`unusable-area-reads`). -/
def netRead (l : NetLcdLine) (x : McIn) (a : U16) : Result U8 := do
  let (_, l1) ← netDDotR l (x.dma 0, (x.write, (l.on, x.dots 0)))
  if (x.dma 1).isSome then ok 255#u8 else do
    let f ← netFrees l1 (l.on, x.dots 1)
    ok (if f.1 && f.2 && decide (a.val < 65184) then netOamByte l1.blocks (a.val - 65024)
      else 255#u8)

/-- Ceres's: `cpu_read_oam_area` at the first dot's start, the OAM DMA on
as it is in the first dot. -/
noncomputable def cerRead (c : CerFull) (y : CerMcIn) (a : U16) : Result (U8 × CerFull) := do
  let (b, p) ← ppu.oam_bug.Ppu.cpu_read_oam_area c.ppu a (y.dma 0).isSome
  ok (b, { c with ppu := p })

/-- A read the line leaves out, by what ceres is doing (`WriteM`: the OAM
bug, the scan, mode 3's last dot, line 0 from its OAM lock), or an OAM DMA
that starts or ends between the first dot and the second, or a read of
the unusable area (FEA0 to FEFF) where ceres's locks are off and no DMA is
on: ceres's DMG reads 00 there, the netlist FF (`unusable-area-reads`). -/
-- @difference-unshown
def ReadK (c : CerFull) (x : McIn) (a : U16) : Prop :=
  WriteM c ∨ (x.dma 0).isSome ≠ (x.dma 1).isSome ∨
    (65184 ≤ a.val ∧ (locksOf c.ppu).oam_read_blocked = false ∧
      (locksOf c.ppu).oam_write_blocked = false ∧ x.dma 0 = none)

theorem iterate_two {S I O : Type} {f : S → I → Result (O × S)} {s : S} {i0 i1 : I}
    {is : List I} {r} (h : iterate f s (i0 :: i1 :: is) = ok r) :
    ∃ o0 s1 o1 s2, f s i0 = ok (o0, s1) ∧ f s1 i1 = ok (o1, s2) := by
  unfold iterate at h
  obtain ⟨⟨o0, s1⟩, h0, h⟩ := bind_eq_ok h
  obtain ⟨⟨os, s2'⟩, h', -⟩ := bind_eq_ok h
  unfold iterate at h'
  obtain ⟨⟨o1, s2⟩, h1, -⟩ := bind_eq_ok h'
  exact ⟨o0, s1, o1, s2, h0, h1⟩

theorem netDDotR_plain {l : NetLcdLine} {x : DIn} (hd : x.1 = none) (hw : x.2.1 = none) {r}
    (h : netDDotR l x = ok r) : netLcdDot l x.2.2 = ok r := by
  obtain ⟨d, w, i⟩ := x
  simp only at hd hw
  subst hd hw
  unfold netDDotR netWDot at h
  obtain ⟨r', hr, h⟩ := bind_eq_ok h
  rw [hr, ← Result.ok_injective h]

theorem cerDDot_plain {c : CerFull} {y : CerDIn} (hd : y.1 = none) (hw : y.2.1 = none) :
    cerDDot c y = cerLcdDot c y.2.2 := by
  obtain ⟨d, w, j⟩ := y
  simp only at hd hw
  subst hd hw
  simp only [cerDDot, cerWDot, bind_ok]

/-- A CPU read of OAM that gets through keeps the line's relation where
reads get through: the LCD off's, line 0's, HBlank's and VBlank's. -/
-- @assumes glue-memories-through-hooks
theorem rlcd_read {k : Phase} {l : NetLcdLine} {c : CerFull}
    {y x : U8} (hk : k = .off ∨ k = .first ∨ k = .hblank ∨ k = .vblank) (hr : RLcd k l c) :
    RLcd k l { c with ppu := latched c.ppu y x } := by
  have hcopy : ∀ n, OamCopy c.ppu n → OamCopy (latched c.ppu y x) n :=
    fun n h => h.held ⟨fun _ => by
      simp only [ppu.display.glue.oam_byte, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref,
        ppu.oam.PpuCore.oam, latched, bind_ok], by
      simp only [ppu.display.glue.cpu_registers_of,
        ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
      rfl⟩
  obtain ⟨eh, ev, eo, ef, ed, el⟩ := read_keeps_of c.ppu y x
  rcases hk with rfl | rfl | rfl | rfl
  · obtain ⟨hon, hoff, hat, hline, hxy⟩ := hr
    exact ⟨hon, hoff, by rw [eo]; exact hat, by rw [el]; exact hline, hcopy _ hxy⟩
  · obtain ⟨hon, hfn, ⟨c1, hat, ⟨d, hdo, hdv⟩, hline, hxy⟩⟩ := hr
    exact ⟨hon, hfn, c1, by rw [ef]; exact hat, ⟨d, by rw [ed]; exact hdo, hdv⟩,
      by rw [el]; exact hline, hcopy _ hxy⟩
  · obtain ⟨hon, hrest, hidle, ⟨c1, hat, hclk, hly, ⟨L, hL, hL'⟩, hxy, hsc⟩⟩ := hr
    exact ⟨hon, hrest, hidle, c1, by rw [eh]; exact hat, hclk, hly, ⟨L, by rw [el]; exact hL, hL'⟩,
      hcopy _ hxy, hsc⟩
  · obtain ⟨hon, hrest, hidle, ⟨c1, hat, hclk, ⟨L, hL, hL'⟩, hxy, hsc⟩⟩ := hr
    refine ⟨hon, hrest, hidle, c1, ?_, hclk, ⟨L, by rw [el]; exact hL, hL'⟩, hcopy _ hxy, hsc⟩
    rcases hat with e | ⟨e1, e2, e⟩
    · exact Or.inl (by rw [ev]; exact e)
    · exact Or.inr ⟨e1, e2, by rw [eh]; exact e⟩

/-- What a read of OAM keeps of ceres's PPU beside the line's relation: the mixer's
SCX, WY's match in the frame and the state machine. -/
def ReadKeeps (c c0 : CerFull) : Prop :=
  c0.ppu.core.mixer_scx = c.ppu.core.mixer_scx ∧
    (∀ b, ppu.display.glue.wy.wy_follows c0.ppu b = ppu.display.glue.wy.wy_follows c.ppu b) ∧
    c0.ppu.pace = c.ppu.pace

/-- Where the read is no known difference, ceres's read runs and leaves the
line related and the mixer's SCX, WY's match in the frame and the state machine as
they were: OAM's latches take the word where it gets through. -/
-- @assumes mapping-oam-read
-- @assumes glue-memories-through-hooks
theorem cer_read_rel (kX : KaniFirstExcl) (kEdge : ceres_core.rest.KaniFirstEdge)
    {l : NetLcdLine} {c : CerFull} {x : McIn} {y : CerMcIn} {a : U16}
    (hr : RMk l c) (hxy : RMc x y) (hlo : 65024 ≤ a.val) (hR : ¬ ReadK c x a) :
    ∃ b c0, cerRead c y a = ok (b, c0) ∧ RMk l c0 ∧ ReadKeeps c c0 := by
  obtain ⟨⟨k, hrk⟩, hal⟩ := hr
  obtain ⟨-, -, -, -, hdma⟩ := hxy
  have hwm : ¬ WriteM c := fun h => hR (Or.inl h)
  have hodd : ¬ CerOdd c.ppu := fun h => hwm (Or.inl h)
  have hm : c.ppu.core.model = .DmgB := by
    cases k
    case off => exact off_model hrk.2.2.1
    case first => exact frame_model (first_at_frame hrk.2.2.2.1)
    case start => exact in_frame_model (m3_in_frame hrk.2.2.2)
    case mode3 => exact in_frame_model (m3_in_frame hrk.2.2.2)
    all_goals exact frame_model (rl_frame hrk.2 (by simp))
  have hff : (locksOf c.ppu).oam_write_blocked = true ∨ (y.dma 0).isSome = true →
      cerRead c y a = ok (255#u8, c) := by
    intro h
    unfold cerRead
    cases hwb : (locksOf c.ppu).oam_write_blocked
    · have hds : (y.dma 0).isSome = true := by simpa [hwb] using h
      rw [hds, ceres_core.oam_read.read_dma hwb]
      simp only [bind_ok]
      rfl
    · have hrow : (rowOf c.ppu) = 255#u8 ∨
          (rowOf c.ppu).val < 8 := by
        by_cases e : (rowOf c.ppu) = 255#u8
        · exact Or.inl e
        · right
          by_contra hc8
          exact hodd (Or.inr ⟨hwb, e, by omega⟩)
      rw [ceres_core.oam_read.read_write_locked hm hwb hrow]
      simp only [bind_ok]
      rfl
  by_cases hd0 : (y.dma 0).isSome = true
  · exact ⟨_, c, hff (Or.inr hd0), ⟨⟨k, hrk⟩, hal⟩, rfl, fun _ => rfl, rfl⟩
  have hy0 : y.dma 0 = none := by simpa using hd0
  have hd0' : x.dma 0 = none := by
    have h := (hdma 0).1.zero
    rw [hy0] at h
    simpa using h
  -- Where ceres's locks are off: the word latched.
  have hopen : (locksOf c.ppu).oam_read_blocked = false →
      (locksOf c.ppu).oam_write_blocked = false →
      (k = .off ∨ k = .first ∨ k = .hblank ∨ k = .vblank) →
      ∃ b c0, cerRead c y a = ok (b, c0) ∧ RMk l c0 ∧ ReadKeeps c c0 := by
    intro hrb hwb hk
    have hun : a.val < 65184 := by
      by_contra h
      exact hR (Or.inr (Or.inr ⟨by omega, hrb, hwb, hd0'⟩))
    obtain ⟨y', x', hl, hp⟩ :=
      ceres_core.oam_read.read_plain (p := c.ppu) hlo hun hm hwb hrb
    obtain ⟨b, hb⟩ : ∃ b, ppu.display.glue.oam_byte c.ppu
        ⟨BitVec.ofNat 8 (a.val - 65024)⟩ = ok b := by
      rw [ceres_core.oam_read.oam_byte_read c.ppu hlo hun]
      exact ceres_core.oam_read.oam_read_ok _ _
        (by rw [ceres_core.oam_read.low_byte hlo hun]; omega)
    refine ⟨b, { c with ppu := latched c.ppu y' x' }, ?_,
      ⟨⟨k, rlcd_read hk hrk⟩, hal⟩, rfl, wy_follows_congr (p := c.ppu)
        (q := latched c.ppu y' x') rfl rfl
        rfl rfl rfl rfl rfl rfl rfl, rfl⟩
    unfold cerRead
    rw [hy0]
    simp only [Option.isSome_none]
    rw [hp, hb]
    simp only [bind_ok]
    try simp only [Aeneas.Std.uncurry_apply_pair]
    try rfl
  cases k
  case off =>
    obtain ⟨hrb, hwb⟩ := off_open hrk.2.2.1
    exact hopen hrb hwb (by simp)
  case first =>
    obtain ⟨-, hfn, hfc⟩ := hrk
    have hfc' := hfc
    obtain ⟨-, -, ⟨d, hdo, hdv, -⟩, -, -⟩ := hfc'
    have hd0 : 0 ≤ d.val := by have h1 := hfn.1; omega
    have hst : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock := by
      rcases first_dot_state hdo hd0 with e | e | e | e | e
      · exact Or.inl e
      · exact Or.inr e
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inl e)))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl e))))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr e))))) hwm
    obtain ⟨hrb, hwb⟩ := first_open hfc hst
    exact hopen hrb hwb (by simp)
  case scan =>
    exact absurd (Or.inr (Or.inl (scan_write_state hrk.2 (hal hrk.1)))) hwm
  case start => exact absurd (hal hrk.1) (start_not_E hrk.2)
  case mode3 =>
    have hb1 : c.ppu.pace.state ≠ .HBlankStart := fun e => hwm (Or.inr (Or.inr (Or.inl e)))
    exact ⟨_, c, hff (Or.inl (mode3_locked hrk.2.2.2 hb1)), ⟨⟨.mode3, hrk⟩, hal⟩, rfl, fun _ => rfl, rfl⟩
  case hblank =>
    obtain ⟨hon, hp, hi, hg⟩ := hrk
    obtain ⟨hrb, hwb⟩ := hblank_open ⟨hp, hi, hg⟩ (hal hon)
    exact hopen hrb hwb (by simp)
  case vblank =>
    obtain ⟨hon, hp, hvi, hg⟩ := hrk
    obtain ⟨hrb, hwb⟩ := vblank_open ⟨hp, hvi, hg⟩ (hal hon)
    exact hopen hrb hwb (by simp)

/-- Where the M-cycle runs and neither it nor the read is a known
difference, both lines read the same byte, and ceres's read leaves its
line related. -/
-- @assumes mapping-oam-read
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes pipeline-first-line
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem read_agrees (kc : LineKani) {l : NetLcdLine} {c : CerFull} {x : McIn} {y : CerMcIn}
    {a : U16} {os l'} (hr : RMk l c) (hxy : RMc x y) (hw : x.write = none) (hlo : 65024 ≤ a.val)
    (hn : netM l x = ok (os, l')) (hK : ∀ b c0, cerRead c y a = ok (b, c0) → ¬ KM l c0 x y)
    (hR : ¬ ReadK c x a) :
    ∃ b c0, netRead l x a = ok b ∧ cerRead c y a = ok (b, c0) ∧ RMk l c0 := by
  obtain ⟨⟨k, hrk⟩, hal⟩ := hr
  obtain ⟨hwy, -, -, hd, hdma⟩ := hxy
  have hon := rlcd_on hrk
  have hwm : ¬ WriteM c := fun h => hR (Or.inl h)
  have hdd : (x.dma 0).isSome = (x.dma 1).isSome := by
    by_contra h; exact hR (Or.inr (Or.inl h))
  have hy0 : (y.dma 0).isSome = (x.dma 0).isSome := by rw [(hdma 0).1.zero]; cases y.dma 0 <;> rfl
  have hodd : ¬ CerOdd c.ppu := fun h => hwm (Or.inl h)
  -- The netlist's first two dots.
  obtain ⟨o0, l1, o1, l2, h0, h1⟩ := iterate_two hn
  -- Ceres's read where it is FF and leaves the PPU: its write lock on, or
  -- the DMA on with it off.
  have hm : c.ppu.core.model = .DmgB := by
    cases k
    case off => exact off_model hrk.2.2.1
    case first => exact frame_model (first_at_frame hrk.2.2.2.1)
    case start => exact in_frame_model (m3_in_frame hrk.2.2.2)
    case mode3 => exact in_frame_model (m3_in_frame hrk.2.2.2)
    all_goals exact frame_model (rl_frame hrk.2 (by simp))
  have hff : (locksOf c.ppu).oam_write_blocked = true ∨ (y.dma 0).isSome = true →
      cerRead c y a = ok (255#u8, c) := by
    intro h
    unfold cerRead
    cases hwb : (locksOf c.ppu).oam_write_blocked
    · have hds : (y.dma 0).isSome = true := by simpa [hwb] using h
      rw [hds, ceres_core.oam_read.read_dma hwb]
      simp only [bind_ok]
      rfl
    · have hrow : (rowOf c.ppu) = 255#u8 ∨
          (rowOf c.ppu).val < 8 := by
        by_cases e : (rowOf c.ppu) = 255#u8
        · exact Or.inl e
        · right
          by_contra hc8
          exact hodd (Or.inr ⟨hwb, e, by omega⟩)
      rw [ceres_core.oam_read.read_write_locked hm hwb hrow]
      simp only [bind_ok]
      rfl
  -- The OAM DMA on in the second dot: both FF.
  by_cases hd1 : (x.dma 1).isSome = true
  · refine ⟨255#u8, c, ?_, hff (Or.inr (by rw [hy0, hdd, hd1])), ⟨⟨k, hrk⟩, hal⟩⟩
    simp [netRead, h0, hd1]
  have hd1' : x.dma 1 = none := by simpa using hd1
  have hd0' : x.dma 0 = none := by
    have : (x.dma 0).isSome = false := by rw [hdd]; simpa using hd1
    simpa using this
  have hy0' : y.dma 0 = none := by
    have h := (hdma 0).1.zero
    rw [hd0'] at h
    exact Option.map_eq_none_iff.1 h.symm
  -- With ceres's locks off, a read below FEA0 (the unusable area's is a
  -- known difference there).
  have hun : (locksOf c.ppu).oam_read_blocked = false →
      (locksOf c.ppu).oam_write_blocked = false → a.val < 65184 := fun hrb hwb => by
    by_contra h
    exact hR (Or.inr (Or.inr ⟨by omega, hrb, hwb, hd0'⟩))
  -- Ceres's read where its locks are off: OAM's byte, the netlist's, the
  -- word latched.
  have hopen : (locksOf c.ppu).oam_read_blocked = false →
      (locksOf c.ppu).oam_write_blocked = false →
      (k = .off ∨ k = .first ∨ k = .hblank ∨ k = .vblank) →
      ∃ c0, cerRead c y a = ok (netOamByte l.blocks (a.val - 65024), c0) ∧ RMk l c0 := by
    intro hrb hwb hk
    have hcopy := (oamCopy_iff.1 (rlcd_copy hrk)).1 (a.val - 65024)
      (by have := hun hrb hwb; omega)
    obtain ⟨y', x', hl, hp⟩ :=
      ceres_core.oam_read.read_plain (p := c.ppu) hlo (hun hrb hwb) hm hwb hrb
    refine ⟨{ c with ppu := latched c.ppu y' x' }, ?_,
      ⟨k, rlcd_read hk hrk⟩, hal⟩
    unfold cerRead
    rw [hy0']
    simp only [Option.isSome_none]
    rw [hp, hcopy]
    simp only [bind_ok]
    try simp only [Aeneas.Std.uncurry_apply_pair]
    try rfl
  have hl1 : netLcdDot l (l.on, x.dots 0) = ok (o0, l1) :=
    netDDotR_plain (x := (x.dma 0, (x.write, (l.on, x.dots 0)))) hd0' hw h0
  have hl2 : netLcdDot l1 (l.on, x.dots 1) = ok (o1, l2) :=
    netDDotR_plain (x := (x.dma 1, (none, (l.on, x.dots 1)))) hd1' rfl h1
  have hcp : netOamByte l1.blocks (a.val - 65024) = netOamByte l.blocks (a.val - 65024) :=
    netOamByte_congr (netLcdDot_copy hl1) _
  -- Free as G and H end, the byte; held, FF.
  have hfree : a.val < 65184 → netFrees l1 (l.on, x.dots 1) = ok (true, true) →
      netRead l x a = ok (netOamByte l.blocks (a.val - 65024)) := by
    intro hu hf
    simp [netRead, h0, hd1, hf, hcp, hu]
  have hheld : ∀ f2, netFrees l1 (l.on, x.dots 1) = ok (false, f2) → netRead l x a = ok 255#u8 := by
    intro f2 hf
    simp [netRead, h0, hd1, hf]
  cases k
  case off =>
    obtain ⟨hoff, -, hat, -, -⟩ := hrk
    obtain ⟨hrb, hwb⟩ := off_open hat
    obtain ⟨c0, hc0r, hr0⟩ := hopen hrb hwb (by simp)
    refine ⟨_, c0, hfree (hun hrb hwb) ?_, hc0r, hr0⟩
    have hl1on : l1.on = false := by rw [(netLcdDot_h hl1).1, hoff]
    simp [netFrees, hoff]
  case first =>
    obtain ⟨hon', hfn, hfc⟩ := hrk
    have hfc' := hfc
    obtain ⟨-, -, ⟨d, hdo, hdv, -⟩, -, -⟩ := hfc'
    have hd0 : 0 ≤ d.val := by have h1 := hfn.1; omega
    have hst : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock := by
      rcases first_dot_state hdo hd0 with e | e | e | e | e
      · exact Or.inl e
      · exact Or.inr e
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inl e)))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl e))))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr e))))) hwm
    have hd77 := first_dot_le hdo hst
    obtain ⟨hrb, hwb⟩ := first_open hfc hst
    obtain ⟨n', hdn, hfn', hn'h, -⟩ := first_dot_line kc.firstEdge (i := x.dots 0) hfn (by omega)
    obtain ⟨n'', hdn'', hLI⟩ := latched_first_line kc.firstEdge hfn (by omega) hdn
    have hfn'' : FirstN n'' := by unfold LatchesIdx at hLI; rw [hLI]; exact hfn'
    have hn''h : n''.h = n'.h := by unfold LatchesIdx at hLI; rw [hLI]
    have hl1' : netLcdDot l (l.on, x.dots 0) = ok (false, ⟨n'', true⟩) := by
      simp [netLcdDot, hon', hdn'']
    rw [hl1] at hl1'
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1')
    obtain ⟨c0, hc0r, hr0⟩ := hopen hrb hwb (by simp)
    refine ⟨_, c0, hfree (hun hrb hwb) ?_, hc0r, hr0⟩
    simp [netFrees, hon', first_frees kc.firstEdge (i := x.dots 1) hfn'' (by rw [hn''h]; omega)]
  case scan =>
    have hE := hal hrk.1
    exact absurd (Or.inr (Or.inl (scan_write_state hrk.2 hE))) hwm
  case start =>
    exact absurd (hal hrk.1) (start_not_E hrk.2)
  case mode3 =>
    obtain ⟨hon', hrl⟩ := hrk
    have hm3 := hrl.2.2
    have hb1 : c.ppu.pace.state ≠ .HBlankStart := fun e => hwm (Or.inr (Or.inr (Or.inl e)))
    have hb2 : (ceres_core.mode3.slept c.loop).state ≠ .HBlankStart := m3_undrawn hm3 hb1
    have hcer := hff (Or.inl (mode3_locked hm3 hb1))
    refine ⟨255#u8, c, ?_, hcer, ⟨⟨.mode3, hon', hrl⟩, hal⟩⟩
    have hK := hK _ _ hcer
    -- The first dot: mode 3's, ending nothing, into mode 3's relation.
    have hK0 : ¬ KDot l.blocks c (x.dots 0) (y.dots 0) := fun h => hK (by
      unfold KM; rw [hon]
      exact Or.inl (KDDot.first (Or.inl ⟨.mode3, hon', hrl⟩)
        ⟨fun _ => Or.inr ⟨hd0', Or.inl (Or.inl (Or.inl ⟨by rw [hon'], hon', h⟩))⟩,
          fun hs => absurd hs (m3_not_dscan hrl)⟩))
    obtain ⟨n0, c1, hdn, hdc, hrl0⟩ := mode3_stay kc hrl (hd 0) hK0 hb2
    obtain ⟨hen, hlon, hhin⟩ := rl_ended (Or.inr (Or.inr (Or.inl rfl))) hrl
    rw [← lineDotD_off _ _ (by omega)] at hdn
    obtain ⟨n1, hdn', hLI⟩ := lineDotDL_idle l.blocks (x.dots 0) false (by omega)
      (notScanning_ended kc.scanEnded hen hlon hhin) hdn
    have hrl1 : RL .mode3 n1 c1 := rl_latchesIdx (by simp) hLI hrl0
    have hl1' : netLcdDot l (l.on, x.dots 0) = ok (false, ⟨n1, true⟩) := by
      simp [netLcdDot, hon', hdn']
    rw [hl1] at hl1'
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1')
    have hc0 : cerDDot c (y.dma 0, (y.write, (lcdOn c.ppu, y.dots 0))) = ok (false, c1) := by
      rw [cerDDot_plain hy0' (by simp only; rw [← hwy, hw])]
      simp [cerLcdDot, hon, hon', rl_not_first kc.firstExcl hrl, hdc]
    -- The second dot: OAM held as G ends.
    have hK1 : ¬ ceres_core.mode3.FedK c1.lag (fedOf n1) c1.loop (fedIn n1 (x.dots 1)) (inC c1 (y.dots 1)) :=
      fun h => hK (by
        unfold KM; rw [hon]
        exact Or.inr ⟨false, ⟨n1, true⟩, false, c1, h0,
          by rw [← hon]; exact (cerLDot_none _ _).trans hc0,
          Or.inl (KDDot.first (Or.inl ⟨.mode3, rfl, hrl1⟩) ⟨fun _ => Or.inr ⟨hd1',
              Or.inl (Or.inl (Or.inl ⟨by rw [hon'], rfl, kdot_m3 hrl1 h⟩))⟩,
            fun hs => absurd hs (m3_not_dscan (n := ⟨n1, true⟩) hrl1)⟩)⟩)
    have hl2' : lineDotDL n1 (x.dots 1) false = ok (o1, l2.blocks) := by
      simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl2
      obtain ⟨⟨o', n2⟩, hn2, hl2⟩ := bind_eq_ok hl2
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl2)
      exact hn2
    have hcut : n1.h.val ≤ 901 := by
      obtain ⟨-, -, -, -, -, -, -, -, -, -, h873, -⟩ := hrl1.2.2
      omega
    obtain ⟨f2, hf⟩ := mode3_first_held kc.mode3Dot kc.scanEnded hrl1.1 hrl1.2.1 hcut hK1 hl2'
    exact hheld f2 (by simp [netFrees, hon', hf])
  case hblank =>
    obtain ⟨hon', hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ := hrk
    have hE := hal hon'
    obtain ⟨hrb, hwb⟩ := hblank_open ⟨hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ hE
    simp only [idleOf] at he hodd' hlo' hhi' hp
    have hl1b : lineDotDL l.blocks (x.dots 0) false = ok (o0, l1.blocks) := by
      simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl1
      obtain ⟨⟨o', n1⟩, hn1, hl1⟩ := bind_eq_ok hl1
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1)
      exact hn1
    have hl1on : l1.on = true := by rw [(netLcdDot_h hl1).1, hon']
    obtain ⟨c0, hc0r, hr0⟩ := hopen hrb hwb (by simp)
    refine ⟨_, c0, hfree (hun hrb hwb) ?_, hc0r, hr0⟩
    simp [netFrees, hon', hl1on, idle_read_frees kc.scanEnded kc.restEnd kc.restHBlank (i1 :=
        x.dots 1) he hodd' (Or.inl hlo')
      (by omega) hp hl1b]
  case vblank =>
    obtain ⟨hon', hp, hvi, hg⟩ := hrk
    have hE := hal hon'
    obtain ⟨hrb, hwb⟩ := vblank_open ⟨hp, hvi, hg⟩ hE
    have hea := hvi.ended_at
    obtain ⟨he, hodd', hhi', -⟩ := hvi
    simp only [idleOf] at he hodd' hhi' hp hea
    have hl1b : lineDotDL l.blocks (x.dots 0) false = ok (o0, l1.blocks) := by
      simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl1
      obtain ⟨⟨o', n1⟩, hn1, hl1⟩ := bind_eq_ok hl1
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1)
      exact hn1
    have hl1on : l1.on = true := by rw [(netLcdDot_h hl1).1, hon']
    obtain ⟨c0, hc0r, hr0⟩ := hopen hrb hwb (by simp)
    refine ⟨_, c0, hfree (hun hrb hwb) ?_, hc0r, hr0⟩
    simp [netFrees, hon', hl1on, idle_read_frees kc.scanEnded kc.restEnd kc.restHBlank (i1 :=
        x.dots 1) he hodd' hea
      (by omega) hp hl1b]

/-! ### The line's M-cycle with the read -/

/-- The netlist's line's M-cycle, with the CPU's OAM read if the access is
one: whether mode 3 ended in each dot, and the byte read. -/
def netMR (l : NetLcdLine) (x : McIn × Option U16) :
    Result ((List Bool × Option U8) × NetLcdLine) := do
  let (os, l') ← netM l x.1
  match x.2 with
  | none => ok ((os, none), l')
  | some a => do
    let b ← netRead l x.1 a
    ok ((os, some b), l')

/-- Ceres's: the read at the first dot's start, then the dots. -/
noncomputable def cerMR (c : CerFull) (y : CerMcIn × Option U16) :
    Result ((List Bool × Option U8) × CerFull) :=
  match y.2 with
  | none => do
    let (os, c') ← cerM c y.1
    ok ((os, none), c')
  | some a => do
    let (b, c0) ← cerRead c y.1 a
    let (os, c') ← cerM c0 y.1
    ok ((os, some b), c')

/-- Related inputs: the M-cycle's, the same read, of OAM, in an access that
writes nothing. -/
def RMcR (x : McIn × Option U16) (y : CerMcIn × Option U16) : Prop :=
  RMc x.1 y.1 ∧ x.2 = y.2 ∧
    ∀ a, x.2 = some a → 65024 ≤ a.val ∧ a.val < 65280 ∧ x.1.write = none

/-- The known differences: the M-cycle's (`KM`), from ceres's state as its
read left it, and the read's (`ReadK`). -/
-- @difference-unshown
def KMR (l : NetLcdLine) (c : CerFull) (x : McIn × Option U16) (y : CerMcIn × Option U16) (S : StartDiff := FedStartK) :
    Prop :=
  (x.2 = none ∧ KM l c x.1 y.1 S) ∨
    ∃ a, x.2 = some a ∧
      (¬ (∃ k, RLcd k l c) ∨ ReadK c x.1 a ∨
        ∃ b c0, cerRead c y.1 a = ok (b, c0) ∧ KM l c0 x.1 y.1 S)

/-- The line's M-cycle steps with the CPU's OAM reads: the same byte read
on both sides, but the known differences. -/
-- @assumes mapping-oam-read
theorem mr_steps (hP : ∀ k, StepsInto netWDot cerWDot RDIW (fun o p => o = p) KW (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    (hD : DmaStep) (hDS : DScanStep) (kc : LineKani) :
    ∀ l c, RM l c → ∀ x y, RMcR x y → KMR l c x y ∨
      ∃ o l' p c', netMR l x = ok (o, l') ∧ cerMR c y = ok (p, c') ∧ o = p ∧
        RML (clearIn l.on y.1) l' c' := by
  rintro l c hr x y ⟨hm, hrd, hadr⟩
  cases hx : x.2 with
  | none =>
    have hy : y.2 = none := by rw [← hrd, hx]
    by_cases hK : KM l c x.1 y.1
    · exact Or.inl (Or.inl ⟨hx, hK⟩)
    rcases m_steps kc.scanEnded kc.fetchAborted kc.clearLands hP hD hDS l c hr x.1 y.1 hm with hk | ⟨os, l', ps, c', hn, hc, ho,
        hr'⟩
    · exact absurd hk hK
    have hos : os = ps := ceres_core.sketch.forall2_eq_list ho
    subst hos
    right
    refine ⟨(os, none), l', (os, none), c', ?_, ?_, rfl, hr'⟩
    · simp [netMR, hn, hx]
    · simp [cerMR, hy, hc]
  | some a =>
    have hy : y.2 = some a := by rw [← hrd, hx]
    by_cases hph : ∃ k, RLcd k l c
    case neg => exact Or.inl (Or.inr ⟨a, hx, Or.inl hph⟩)
    have hrk : RMk l c := ⟨hph, hr.2⟩
    by_cases hR : ReadK c x.1 a
    · exact Or.inl (Or.inr ⟨a, hx, Or.inr (Or.inl hR)⟩)
    obtain ⟨hlo, -, hw⟩ := hadr a hx
    by_cases hK : ∃ b c0, cerRead c y.1 a = ok (b, c0) ∧ KM l c0 x.1 y.1
    · exact Or.inl (Or.inr ⟨a, hx, Or.inr (Or.inr hK)⟩)
    obtain ⟨b, c0, hcb, hr0, -⟩ := cer_read_rel kc.firstExcl kc.firstEdge hrk hm hlo hR
    rcases m_steps kc.scanEnded kc.fetchAborted kc.clearLands hP hD hDS l c0 hr0.rm x.1 y.1 hm with hk | ⟨os, l', ps, c', hn, hc,
        ho, hr'⟩
    · exact absurd ⟨b, c0, hcb, hk⟩ hK
    obtain ⟨b', c1, hnb, hcb', -⟩ :=
      read_agrees kc hrk hm hw hlo hn
        (fun b2 c2 h hk => hK ⟨b2, c2, h, hk⟩) hR
    rw [hcb] at hcb'
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hcb')
    have hos : os = ps := ceres_core.sketch.forall2_eq_list ho
    subst hos
    right
    refine ⟨(os, some b), l', (os, some b), c', ?_, ?_, rfl, hr'⟩
    · simp [netMR, hn, hx, hnb]
    · simp [cerMR, hy, hcb, hc]

/-! ### The registers the CPU's next access writes

Ceres's LCDC write lands 2 half dots before its access (`mapping-lcdc-write`)
and its SCX write reaches the mixer from the dot at `h = 7` (mod 8)
(`mapping-scx-write`): in the last dot of the M-cycle before the access's.
The line's M-cycle takes them apart from its own access's part (`Ahead`),
and the mixer's SCX, a level between writes, is a register beside the
line. -/

/-- What the CPU's next access writes of the line's registers: LCDC's bit 7,
the mixer's SCX, SCY or a palette (`none`: not written). -/
structure Ahead where
  lcd : Option Bool
  scx : Option U8
  regWrite : Option (U16 × U8)

/-- Nothing written. -/
def Ahead.hold : Ahead := ⟨none, none, none⟩

/-- The line's part of the M-cycle's own access, on the netlist's side: the
OAM DMA in each dot, if it is on, with the byte it writes; the CPU's OAM
write, or its OAM read (the address); and each dot's inputs render takes
that the scan does not drive. -/
structure LineAcc where
  dma : Fin 4 → Option (Option OamWr)
  write : Option OamWr
  read : Option U16
  regRead : Option U16
  free : Fin 4 → ceres_core.ppu.display.background.relation.rest.Free ×
    ceres_core.ppu.display.background.relation.rest.Free

/-- The mixer's SCX in the M-cycle's dots: the register's, the last dot's as
the write to come leaves it. -/
def scxAt (s : U8) (a : Ahead) (d : Fin 4) : U8 := if d = 3 then a.scx.getD s else s

/-- OAM's bus at a dot's two edges as the CPU's read drives it, in the
line's M-cycle from E: the read strobe high at E to H and at no other phase
(`rd`), the clocks' `clk_t4` in G and H, the second dot
(`mapping-oam-read`). The read's address is `Free`'s, and the DMA's source is
left off: beside a DMA the line's dot does not settle OAM's latches. -/
def readBus (read : Option U16) (d : Fin 4) :
    ceres_core.ppu.display.objects.relation.OamBus ×
      ceres_core.ppu.display.objects.relation.OamBus :=
  let b : ceres_core.ppu.display.objects.relation.OamBus :=
    { quietBus with rd := read.isSome && d.val < 2, clk_t4 := d.val == 1 }
  (b, b)

/-- The line's M-cycle as the netlist's line takes the access. -/
def mcN (x : LineAcc) (a : Ahead) (s : U8) : McIn :=
  ⟨x.dma, x.write, a.lcd, fun d => (readBus x.read d, (x.free d, scxAt s a d))⟩

/-- The netlist's line before its M-cycle: with the LCD off, the next access's
register write, which nothing reads until the LCD is on and which the write
turning it on carries into its first dot; with it on, as it is. -/
def netPre (l : NetLcdLine) (w : Option (U16 × U8)) : NetLcdLine :=
  if l.on then l else netRegW l w

/-- After it, from the line `l` it started from: with the LCD on, the write,
in the M-cycle's last dot (`mapping-lcdc-write`); with it off, nothing more. -/
def netPost (l l' : NetLcdLine) (w : Option (U16 × U8)) : NetLcdLine :=
  if l.on then netRegW l' w else l'

/-- The netlist's line's M-cycle, with the mixer's SCX beside it: whether
mode 3 ended in each dot, and the byte the CPU's read of OAM, SCY or a
palette takes; and the next access's write of LCDC (but bit 7), SCY, a
palette, WY or WX, before the M-cycle with the LCD off, after it with the LCD
on. -/
def netS (l : NetLcdLine × U8) (x : LineAcc × Ahead) :
    Result ((List Bool × Option U8) × (NetLcdLine × U8)) := do
  let (o, l') ← netMR (netPre l.1 x.2.regWrite) (mcN x.1 x.2 l.2, x.1.read)
  ok ((o.1, (x.1.regRead.map (regVal l.1.blocks.regs)).or o.2),
    (netPost l.1 l' x.2.regWrite, x.2.scx.getD l.2))

/-- Ceres's part of the access: the DMA as the PPU sees it in each dot, with
the byte it writes, and the CPU's OAM write or read, or its read of SCY or
a palette. -/
structure CerLineAcc where
  dma : Fin 4 → Option (DmaSeen × Option OamWr)
  write : Option OamWr
  read : Option U16
  regRead : Option U16

/-- LCDC's byte as the next access writes it, if it does. -/
def lcdcNext : Option (U16 × U8) → Option U8
  | none => none
  | some (r, v) => if r = 65344#u16 then some v else none

/-- The line's M-cycle as ceres's line takes the access. -/
def mcC (y : CerLineAcc) (a : Ahead) (s : U8) : CerMcIn :=
  ⟨y.dma, y.write, a.lcd, scxAt s a, lcdcNext a.regWrite⟩

/-- Ceres's PPU before its M-cycle, as `netPre`. -/
noncomputable def cerPre (c : CerFull) (w : Option (U16 × U8)) : Result CerFull :=
  if lcdOn c.ppu then ok c else cerRegW c w

/-- After it, as `netPost`. -/
noncomputable def cerPost (c c' : CerFull) (w : Option (U16 × U8)) : Result CerFull :=
  if lcdOn c.ppu then cerRegW c' w else ok c'

/-- Ceres's, the mixer's SCX taken after the dots where they do not take it
(`cerMixer`). -/
noncomputable def cerS (c : CerFull × U8) (y : CerLineAcc × Ahead) :
    Result ((List Bool × Option U8) × (CerFull × U8)) := do
  let c0 ← cerPre c.1 y.2.regWrite
  let (o, c') ← cerMR c0 (mcC y.1 y.2 c.2, y.1.read)
  let c'' ← cerPost c.1 c' y.2.regWrite
  ok ((o.1, (y.1.regRead.map (cerRegVal c.1.ppu)).or o.2), (cerMixer c'' (y.2.scx.getD c.2), y.2.scx.getD c.2))

/-- Related accesses: the same OAM write, to OAM, the same OAM read, of OAM
below FEA0, in an access that writes nothing, the DMA on alike in each dot
with the same write, to OAM. -/
def RAccS (x : LineAcc) (y : CerLineAcc) : Prop :=
  x.write = y.write ∧ (∀ w, x.write = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
    x.read = y.read ∧ x.regRead = y.regRead ∧ (∀ a, x.read = some a → 65024 ≤ a.val ∧ a.val < 65280 ∧ x.write = none) ∧
    ∀ d, DmaAlikeAt d (x.dma d) (y.dma d) ∧
      ∀ w, x.dma d = some (some w) → 65024 ≤ w.1.val ∧ w.1.val < 65184

/-- Related inputs: the accesses', and the same registers written. -/
def RSc (x : LineAcc × Ahead) (y : CerLineAcc × Ahead) : Prop := RAccS x.1 y.1 ∧ x.2 = y.2

/-- The line's relation with the register: the same SCX. -/
def RS (l : NetLcdLine × U8) (c : CerFull × U8) : Prop := RM l.1 c.1 ∧ l.2 = c.2

/-- The next access turns the objects on or off (LCDC's bit 1) in mode 3 with
an object at hand: the LCD on, ceres's PPU in one of mode 3's states where the
M-cycle ends (`c'`), as the write is taken, and the two lines not `Clear`
there; or in one where it starts (`c`) and not where it ends. Ceres lands the
write up to two dots before the M-cycle's end (`mapping-lcdc-write`): with no
object at hand at its end its loop comes out the same (the test
`objects_turned_with_none_at_hand`). A clear that aborts an object's fetch in
ceres's is no such write: it has landed by the M-cycle's end (`LandRel`), and
`KLand` names those the line leaves out. So this is a set near an object,
which the two sides read a dot or two apart, a clear with one near and none
fetched, and one an earlier abort's fetch still runs past. Outside mode 3
nothing reads the bit (`rm_with`). -/
-- @difference
def KObj (l' : NetLcdLine) (c c' : CerFull) (w : Option (U16 × U8)) : Prop :=
  lcdOn c.ppu = true ∧ ObjW c'.ppu.core w ∧
    ((m3State c'.ppu.pace.state = true ∧ ¬ Clear l' c') ∨
      (m3State c.ppu.pace.state = true ∧ m3State c'.ppu.pace.state = false))

/-- The next access changes one of the window's registers (LCDC's bit 5, WY or WX)
in mode 3, the LCD on: ceres's PPU in one of its states where the M-cycle ends
(`c'`), or where it starts (`c`) and not where it ends. The window's start reads
them in each of its dots, and the two sides land the write at different ones. But
those both take (`WinTaken`): WX, where the window cannot start on the line, or
waits clear of both the old and the new, as neither side starts it by either, in
the two dots before the M-cycle's end where ceres lands the write
(`netlist_mode3_wx_unread`) nor in the next one, where the netlist's latch takes
it; and WY with the window off, or matched in the frame. Outside mode 3 nothing but the line held ready for it
reads them (`rm_rest`), and WY's match in the frame. -/
-- @difference
def KWin (l' : NetLcdLine) (c c' : CerFull) (w : Option (U16 × U8)) : Prop :=
  lcdOn c.ppu = true ∧ WinW c'.ppu.core w ∧
    ((m3State c'.ppu.pace.state = true ∧ ¬ WinTaken l' c' w) ∨
      (m3State c.ppu.pace.state = true ∧ m3State c'.ppu.pace.state = false))

/-- Its known differences: the line's M-cycle's, with the read, from the
states the write before it leaves; and, in mode 3, the objects turned on or off
with one at hand (`KObj`) and the window's registers changed (`KWin`). -/
-- @composes
def KS (l : NetLcdLine × U8) (c : CerFull × U8) (x : LineAcc × Ahead) (y : CerLineAcc × Ahead) (S : StartDiff := FedStartK) :
    Prop :=
  ∃ c0, cerPre c.1 y.2.regWrite = ok c0 ∧
    (KMR (netPre l.1 x.2.regWrite) c0 (mcN x.1 x.2 l.2, x.1.read) (mcC y.1 y.2 c.2, y.1.read) S ∨
      ∃ o l' p c', netMR (netPre l.1 x.2.regWrite) (mcN x.1 x.2 l.2, x.1.read) = ok (o, l') ∧
        cerMR c0 (mcC y.1 y.2 c.2, y.1.read) = ok (p, c') ∧
        (KObj (seenBy l' c') c.1 c' y.2.regWrite ∨ KWin (seenBy l' c') c.1 c' y.2.regWrite))

/-- The write before the M-cycle, with the LCD off, keeps the line's relation. -/
theorem rm_pre (kT : ceres_core.mode3.KaniObjectsTurned) (kW : ceres_core.mode3.KaniWxMoved)
    {l : NetLcdLine} {c : CerFull}
    (h : RM l c) (w : Option (U16 × U8)) :
    ∃ c0, cerPre c w = ok c0 ∧ RM (netPre l w) c0 := by
  have hon := rm_on h
  unfold cerPre netPre
  cases hl : l.on
  · rw [hl] at hon
    simp only [hon, Bool.false_eq_true, ↓reduceIte]
    exact rm_regW kT kW h w (fun h' => absurd (hon.symm.trans h') Bool.false_ne_true)
      (fun h' => absurd (hon.symm.trans h') Bool.false_ne_true)
  · rw [hl] at hon
    simp only [hon, ↓reduceIte]
    exact ⟨c, rfl, h⟩

theorem netPre_on (l : NetLcdLine) (w : Option (U16 × U8)) : (netPre l w).on = l.on := by
  unfold netPre
  split
  · rfl
  · unfold netRegW netHeld netRegs
    rcases w with _ | ⟨a, v⟩
    · rfl
    · simp only
      split_ifs <;> rfl

/-- The write after it, landed already on ceres's line or not, is the write of
the netlist's line as ceres's has it. -/
theorem netRegW_seen {l : NetLcdLine} {c : CerFull} {w : Option (U16 × U8)}
    (h : seenBy l c = l ∨ Clears (lcdcNext w) l) :
    netRegW (seenBy l c) w = netRegW l w := by
  rcases h with h | ⟨v, hv, h2, h36, hok⟩
  · rw [h]
  unfold seenBy
  split
  case isFalse => rfl
  rcases w with _ | ⟨r, x⟩
  · cases hv
  simp only [lcdcNext] at hv
  split at hv
  case isFalse => cases hv
  rename_i hr
  obtain rfl := Option.some.inj hv
  subst hr
  have e4 : x &&& 4#u8 = l.blocks.regs.lcdc &&& 4#u8 := by
    have := congrArg (· &&& 4#u8) h36
    simpa only [u8_and_assoc, show (36#u8 : U8) &&& 4#u8 = 4#u8 by decide] using this
  have e4' : (l.blocks.regs.lcdc &&& ~~~2#u8) &&& 4#u8 = l.blocks.regs.lcdc &&& 4#u8 := by
    rw [u8_and_assoc]; rfl
  have hx : offOk x l.blocks.regs.wx = true := by
    unfold offOk at hok ⊢
    have e32 : x &&& 32#u8 = l.blocks.regs.lcdc &&& 32#u8 := by
      have := congrArg (· &&& 32#u8) h36
      simpa only [u8_and_assoc, show (36#u8 : U8) &&& 32#u8 = 32#u8 by decide] using this
    rw [e32]
    exact hok
  have t : ∀ on, takes on l.blocks.regs.lcdc l.blocks.regs.wx 65344#u16 x = true := fun on => by
    simp [takes, hx, e4]
  have t' : ∀ on, takes on (l.blocks.regs.lcdc &&& ~~~2#u8) l.blocks.regs.wx 65344#u16 x =
      true := fun on => by
    simp only [takes, ↓reduceIte, hx, e4', e4, beq_self_eq_true, Bool.or_true, Bool.and_self]
  unfold netRegW
  show (if takes l.on (l.blocks.regs.lcdc &&& ~~~2#u8) l.blocks.regs.wx 65344#u16 x then _
    else _) = _
  simp only [t, t', ↓reduceIte]
  rfl

/-- And the write after it, from related lines it started from, but `KObj` and
`KWin`. -/
theorem rm_post (kT : ceres_core.mode3.KaniObjectsTurned) (kW : ceres_core.mode3.KaniWxMoved)
    {l l' : NetLcdLine} {c c' : CerFull}
    (h : RM l c) {w : Option (U16 × U8)}
    (h' : RML (if l.on then lcdcNext w else none) l' c')
    (hK : ¬ KObj (seenBy l' c') c c' w) (hX : ¬ KWin (seenBy l' c') c c' w) :
    ∃ c'', cerPost c c' w = ok c'' ∧ RM (netPost l l' w) c'' := by
  have hon := rm_on h
  obtain ⟨⟨hr, hs⟩, hal⟩ := h'
  have hr' : RM (seenBy l' c') c' :=
    ⟨hr, fun hb => by rw [seenBy_h]; exact hal (by rw [← seenBy_on l' c']; exact hb)⟩
  unfold cerPost netPost
  cases hl : l.on
  · -- The LCD off, no write lands: the line is its own.
    rw [hl] at hon
    simp only [hon, Bool.false_eq_true, ↓reduceIte]
    have e : seenBy l' c' = l' := hs.resolve_right fun ⟨v, hv, _⟩ => by simp [hl] at hv
    rw [e] at hr'
    exact ⟨c', rfl, hr'⟩
  · rw [hl] at hon
    simp only [hon, ↓reduceIte]
    rw [hl] at hs
    rw [← netRegW_seen hs]
    exact rm_regW kT kW hr' w (fun _ h3 hw =>
      Classical.byContradiction fun hc => hK ⟨hon, hw, Or.inl ⟨h3, hc⟩⟩)
      fun _ h3 hw => Classical.byContradiction fun hc => hX ⟨hon, hw, Or.inl ⟨h3, hc⟩⟩

/-- The line's M-cycle steps with the registers the next access writes. -/
-- @assumes mapping-oam-read
-- @assumes mapping-render-registers
-- @assumes mapping-scx-write
theorem s_steps (hP : ∀ k, StepsInto netWDot cerWDot RDIW (fun o p => o = p) KW (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    (hD : DmaStep) (hDS : DScanStep) (kc : LineKani) :
    Steps netS cerS RSc (fun o p => o = p) (KS · · · ·) RS := by
  rintro ⟨l, s⟩ ⟨c, t⟩ ⟨hr, hst⟩ ⟨x, a⟩ ⟨y, a'⟩ ⟨⟨hw, hadr, hrd, hrr, hradr, hdma⟩, ha⟩
  simp only at hst ha
  subst hst ha
  obtain ⟨c0, hc0, hr0⟩ := rm_pre kc.objectsTurned kc.wxMoved hr a.regWrite
  rcases mr_steps hP hD hDS kc (netPre l a.regWrite) c0 hr0
      (mcN x a s, x.read) (mcC y a s, y.read)
      ⟨⟨hw, hadr, rfl, fun _ => rfl, hdma⟩, hrd, hradr⟩ with hk | ⟨o, l', p, c', hn, hc, ho, hr'⟩
  · exact Or.inl ⟨c0, hc0, Or.inl hk⟩
  · have hos : o = p := ho
    subst hos
    by_cases hKX : KWin (seenBy l' c') c c' a.regWrite
    · exact Or.inl ⟨c0, hc0, Or.inr ⟨o, l', o, c', hn, hc, Or.inr hKX⟩⟩
    by_cases hKO : KObj (seenBy l' c') c c' a.regWrite
    · exact Or.inl ⟨c0, hc0, Or.inr ⟨o, l', o, c', hn, hc, Or.inl hKO⟩⟩
    rw [show clearIn (netPre l a.regWrite).on (mcC y a s) =
      if l.on then lcdcNext a.regWrite else none by rw [netPre_on]; rfl] at hr'
    obtain ⟨c'', hw', hr''⟩ := rm_post kc.objectsTurned kc.wxMoved hr hr' hKO hKX
    have hv : y.regRead.map (cerRegVal c.ppu) = x.regRead.map (regVal l.blocks.regs) := by
      rw [← hrr]
      exact congrArg (Option.map · x.regRead) (funext fun r => (rm_regVal hr r).symm)
    exact Or.inr ⟨(o.1, (x.regRead.map (regVal l.blocks.regs)).or o.2),
      (netPost l l' a.regWrite, a.scx.getD s),
      (o.1, (x.regRead.map (regVal l.blocks.regs)).or o.2),
      (cerMixer c'' (a.scx.getD s), a.scx.getD s),
      by simp [netS, hn], by simp [cerS, hc0, hc, hw', hv], rfl,
      rm_mixer hr'' _, rfl⟩

end ceres_core.sketch.dmg.line
