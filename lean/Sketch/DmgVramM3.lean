import Sketch.DmgVramWrite
open Aeneas Aeneas.Std Result

/-!
# The CPU's VRAM accesses in mode 3

In mode 3 ceres's VRAM locks are on and the netlist's mode 3 latch (XYMU) is
set through the M-cycle's four edges E to H, the dot that stops mode 3 not
clearing it before the next dot's edge (VOGA). So a read takes FF on both
sides and a write lands on neither.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-- The line's dot's second mode 3 bit is the pipeline's latch after the
dot. -/
theorem lineMode3_of_lineDot {n : NetLine} {i : LineIn} {r} (h : lineDot n i = ok r) :
    ∃ n1 e1 p1, ppu.display.objects.relation.net_edge n.side n.h n.line (ysOf n).1 = ok n1 ∧
      ceres_core.rest.outInputs n1.scan n.h i.2.1.1 = ok e1 ∧
      ceres_netlist.render_edge.NetPipeline.edge n.pipe e1 = ok p1 ∧
      lineMode3 n i = ok (p1.mode3, r.2.pipe.mode3) := by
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
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  refine ⟨n1, e1, p1, hn1, he1, hp1, ?_⟩
  unfold lineMode3
  simp only [hn1, he1, hp1, hx1, hr1, ha, hn2, he2, hp2, bind_ok]
  rw [← Result.ok_injective h]
  unfold endLine
  split <;> rfl

/-- In mode 3, related, with the scan ended short of the line's end, where
the guard lets the dot's edges through, the netlist's mode 3 latch is set as
both of the line's dot's edges end. -/
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem mode3_held_both (kani : ceres_core.mode3.KaniMode3Dot)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    {n : NetLine} {l : ppu.display.background.relation.Mode3Loop} {i : LineIn}
    {j : ceres_core.mode3.CerIn}
    (hr : ceres_core.mode3.Related n.pipe l) (hs : ceres_core.rest.ScanIdle (fedOf n).2)
    (hcut : n.h.val ≤ 901) (hij : ceres_core.mode3.FedRel (fedIn n i) j)
    (hk : ¬ ceres_core.mode3.FedK (fedOf n) l (fedIn n i) j) :
    lineMode3 n i = ok (true, true) := by
  obtain ⟨g, hg⟩ := hr
  rcases ceres_core.mode3.mode3_fed_steps kani kE (fedOf n) l ⟨⟨g, hg⟩, hs, hcut⟩
      (fedIn n i) j hij with hk' | ⟨o, s, p, t, hn, hc, ho, -, -⟩
  · exact absurd hk' hk
  have hd := mode3_dot_line kE kEnd kani (n := n) (i := i) hg hs.1 hs.2.2.1 hcut hk hn hc ho
  have hm := ceres_core.mode3.mode3_fed_held kani (x := fedOf n) hg hk hn
  obtain ⟨n1, e1, p1, hn1, he1, hp1, hm1⟩ := lineMode3_of_lineDot hd
  simp only [setFed] at hm1
  rw [hm] at hm1
  -- The first edge's latch: `mode3_dot` runs the same edge.
  obtain ⟨he, hodd, hlo, hhi⟩ := hs
  simp only [fedOf] at he hodd hlo hhi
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
  obtain ⟨l', net', k⟩ := kani l n.pipe g i.2.2 j.2 e1 e2 hg
  obtain ⟨gb, hgb⟩ := ceres_core.mode3.guard_ok k
  cases gb with
  | false => exact absurd ⟨(e1, e2), (s2, b), hfe, hgb⟩ hk
  | true =>
    obtain ⟨-, -, -, -, -, -, -, -, m1, hm1', hm1v, -⟩ :=
      ceres_core.mode3.mode3_dot kani (reads := j.2) hg hgb
    rw [hp1] at hm1'
    obtain rfl := Result.ok_injective hm1'
    rw [hm1v] at hm1
    exact hm1

/-- In mode 3's relation, short of mode 3's last dot (`HBlankStart`), ceres's
VRAM locks are on. -/
theorem mode3_vram_locks {n : NetLine} {c : CerFull} (hf : M3F n c)
    (hs : c.ppu.pace.state ≠ .HBlankStart) :
    c.ppu.core.d.cpu.vram_read_blocked = true ∧ c.ppu.core.d.cpu.vram_write_blocked = true := by
  obtain ⟨-, hm, -, -, -, hst, hinv, -⟩ := hf
  have hdd : ppu.display.glue.dot_done c.ppu = ok true := by
    by_cases ha : AtStart c.loop.pace.state
    · exact (hst ha).1
    · exact (hinv ha).1
  refine (vram_lock (in_frame_locks (dot_done_parts hdd).1)).2 ?_
  revert hm hs
  cases c.ppu.pace.state <;> simp [m3State, vramHeld]

theorem mode3_vram_locked {n : NetLine} {c : CerFull} (hf : M3F n c)
    (hs : c.ppu.pace.state ≠ .HBlankStart) : c.ppu.core.d.cpu.vram_read_blocked = true :=
  (mode3_vram_locks hf hs).1

/-- Ceres's read of VRAM with its lock on, a DMG's: FF. -/
theorem read_vram_locked {p : ppu.Ppu} {addr : U16} (hm : p.core.model = .DmgB)
    (hl : p.core.d.cpu.vram_read_blocked = true) :
    ppu.vram.PpuCore.read_vram p.core addr = ok 255#u8 := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hb : ppu.display.bus.PpuCore.vram_read_blocked p.core = ok true := by
    simp [ppu.display.bus.PpuCore.vram_read_blocked, ppu.display.cgb_c.PpuCore.cgb_c_vram_blocked,
      ppu.display.cgb_c.PpuCore.cgb_c_timing, hcgb, hl]
  unfold ppu.vram.PpuCore.read_vram
  rw [hb]
  simp

/-- Ceres's write of VRAM with its lock on, a DMG's: nothing. -/
theorem write_vram_locked {p : ppu.Ppu} {addr : U16} {v : U8} (hm : p.core.model = .DmgB)
    (hl : p.core.d.cpu.vram_write_blocked = true) :
    ppu.vram.PpuCore.write_vram p.core addr v = ok p.core := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hb : ppu.display.bus.PpuCore.vram_write_blocked p.core = ok true := by
    simp [ppu.display.bus.PpuCore.vram_write_blocked, ppu.display.cgb_c.PpuCore.cgb_c_vram_blocked,
      ppu.display.cgb_c.PpuCore.cgb_c_timing, hcgb, hl]
  unfold ppu.vram.PpuCore.write_vram
  rw [hb]
  simp

/-- An access of VRAM the line leaves out wherever it is: by what ceres is doing
(`WriteM`) or an OAM DMA on in the M-cycle. Mode 3's accesses are no known
difference but where the M-cycle's dots are. -/
def AccK0 (c : CerFull) (x : McIn) : Prop :=
  WriteM c ∨ (x.dma 0).isSome = true ∨ (x.dma 1).isSome = true

theorem readKV_of {l : NetLcdLine} {c : CerFull} {x : McIn} (h : ¬ AccK0 c x)
    (h3 : ¬ RLcd .mode3 l c) : ¬ ReadKV l c x := by
  unfold ReadKV; unfold AccK0 at h
  tauto

theorem writeKV_of {l : NetLcdLine} {c : CerFull} {x : McIn} (h : ¬ AccK0 c x)
    (h3 : ¬ RLcd .mode3 l c) : ¬ WriteKV l c x := by
  unfold WriteKV; unfold AccK0 at h
  tauto

theorem not_accK0 {c : CerFull} {x : McIn} (h : ¬ AccK0 c x) :
    ¬ WriteM c ∧ x.dma 0 = none ∧ x.dma 1 = none := by
  unfold AccK0 at h
  refine ⟨fun e => h (Or.inl e), ?_, ?_⟩
  · by_contra e; exact h (Or.inr (Or.inl (by cases hh : x.dma 0 <;> simp_all)))
  · by_contra e; exact h (Or.inr (Or.inr (by cases hh : x.dma 1 <;> simp_all)))

/-- From mode 3 (not its last dot), no OAM DMA on and no known difference in
the M-cycle's dots: mode 3's latch is set as E, F, G and H end, the first dot
leaving the netlist in mode 3's relation. -/
-- @assumes mapping-oam-read
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes glue-memories-through-hooks
-- @assumes glue-stubs-cover-hooks
theorem m3_dots_held (kani : ceres_core.mode3.KaniMode3Dot) (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kRD : KaniDrawnRests) (kX : KaniFirstExcl)
    {l : NetLcdLine} {c : CerFull} {x : McIn} {y : CerMcIn} {os l'}
    (hrk : RLcd .mode3 l c) (hxy : RMc x y) (hw : x.write = none) (hwm : ¬ WriteM c)
    (hd0' : x.dma 0 = none) (hd1' : x.dma 1 = none) (hy0' : y.dma 0 = none)
    (hn : netM l x = ok (os, l')) (hK : ¬ KM l c x y) :
    ∃ n1, netDDotR l (x.dma 0, (x.write, (l.on, x.dots 0))) = ok (false, ⟨n1, true⟩) ∧
      lineMode3 l.blocks (x.dots 0) = ok (true, true) ∧ lineMode3 n1 (x.dots 1) = ok (true, true) := by
  obtain ⟨hwy, -, -, hd, hdma⟩ := hxy
  have hon := rlcd_on hrk
  obtain ⟨o0, l1, o1, l2, h0, h1⟩ := iterate_two hn
  have hl1 : netLcdDot l (l.on, x.dots 0) = ok (o0, l1) :=
    netDDotR_plain (x := (x.dma 0, (x.write, (l.on, x.dots 0)))) hd0' hw h0
  obtain ⟨hon', hrl⟩ := hrk
  have hb2 : c.loop.pace.state ≠ .HBlankStart :=
    fun e => hwm (Or.inr (Or.inr (Or.inr (Or.inl e))))
  -- The first dot: mode 3's, ending nothing, into mode 3's relation.
  have hK0 : ¬ KDot l.blocks c (x.dots 0) (y.dots 0) := fun h => hK (by
    unfold KM; rw [hon]
    exact Or.inl ⟨fun _ => Or.inr ⟨hd0', Or.inl (Or.inl (Or.inl ⟨by rw [hon'], hon', h⟩))⟩,
      fun _ hs => absurd hs (m3_not_dscan hrl)⟩)
  obtain ⟨n0, c1, hdn, hdc, hrl0⟩ := mode3_stay kani kE kEnd kG kD kL kRD hrl (hd 0) hK0 hb2
  obtain ⟨hen, hlon, hhin⟩ := rl_ended (Or.inr (Or.inr (Or.inl rfl))) hrl
  have hcut0 : l.blocks.h.val ≤ 901 := by
    obtain ⟨-, -, -, -, -, -, -, -, -, -, h873, -⟩ := hrl.2.2
    omega
  have hnf0 : ¬ ceres_core.mode3.FedK (fedOf l.blocks) c.loop (fedIn l.blocks (x.dots 0))
      (inC c (y.dots 0)) := fun h => hK0 (Or.inr (Or.inl h))
  have hm0 := mode3_held_both kani kE kEnd (i := x.dots 0) (j := inC c (y.dots 0)) hrl.1 hrl.2.1
    hcut0 (hd 0) hnf0
  rw [← lineDotD_off _ _ (by omega)] at hdn
  obtain ⟨n1, hdn', hLI⟩ := lineDotDL_idle l.blocks (x.dots 0) false (by omega)
    (notScanning_ended kE hen hlon hhin) hdn
  have hrl1 : RL .mode3 n1 c1 := rl_latchesIdx (by simp) hLI hrl0
  have hl1' : netLcdDot l (l.on, x.dots 0) = ok (false, ⟨n1, true⟩) := by
    simp [netLcdDot, hon', hdn']
  rw [hl1] at hl1'
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1')
  have hc0 : cerDDot c (y.dma 0, (y.write, (lcdOn c.ppu, y.dots 0))) = ok (false, c1) := by
    rw [cerDDot_plain hy0' (by simp only; rw [← hwy, hw])]
    simp [cerLcdDot, hon, hon', rl_not_first kX hrl, hdc]
  -- The second dot.
  have hK1 : ¬ ceres_core.mode3.FedK (fedOf n1) c1.loop (fedIn n1 (x.dots 1)) (inC c1 (y.dots 1)) :=
    fun h => hK (by
      unfold KM; rw [hon]
      exact Or.inr ⟨false, ⟨n1, true⟩, false, c1, h0, by rw [← hon]; exact hc0,
        Or.inl ⟨fun _ => Or.inr ⟨hd1',
            Or.inl (Or.inl (Or.inl ⟨by rw [hon'], rfl, Or.inr (Or.inl h)⟩))⟩,
          fun _ hs => absurd hs (m3_not_dscan (n := ⟨n1, true⟩) hrl1)⟩⟩)
  have hcut : n1.h.val ≤ 901 := by
    obtain ⟨-, -, -, -, -, -, -, -, -, -, h873, -⟩ := hrl1.2.2
    omega
  have hm1 := mode3_held_both kani kE kEnd (i := x.dots 1) (j := inC c1 (y.dots 1)) hrl1.1 hrl1.2.1
    hcut (hd 1) hK1
  exact ⟨n1, by rw [h0], hm0, hm1⟩

/-- A CPU read of VRAM from mode 3 (not its last dot), no OAM DMA on and no known
difference in its dots: both sides read FF, ceres under its lock and the netlist
with mode 3's latch still set as H ends. -/
theorem vram_read_m3 (kani : ceres_core.mode3.KaniMode3Dot) (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kRD : KaniDrawnRests) (kX : KaniFirstExcl)
    {l : NetLcdLine} {c : CerFull} {x : McIn} {y : CerMcIn} {a : U16} {os l'}
    (hrk : RLcd .mode3 l c) (hxy : RMc x y) (hw : x.write = none) (hwm : ¬ WriteM c)
    (hd0' : x.dma 0 = none) (hd1' : x.dma 1 = none) (hy0' : y.dma 0 = none)
    (hn : netM l x = ok (os, l')) (hK : ¬ KM l c x y) :
    netVramRead l x a = ok 255#u8 ∧ cerVramRead c a = ok 255#u8 := by
  obtain ⟨n1, h0, -, hm1⟩ := m3_dots_held kani kE kEnd kG kD kL kRD kX hrk hxy hw hwm hd0' hd1' hy0' hn hK
  have hm : c.ppu.core.model = .DmgB := in_frame_model (m3_in_frame hrk.2.2.2)
  have hb1 : c.ppu.pace.state ≠ .HBlankStart := fun e => hwm (Or.inr (Or.inr (Or.inl e)))
  refine ⟨?_, read_vram_locked hm (mode3_vram_locked hrk.2.2.2 hb1)⟩
  unfold netVramRead
  rw [h0]
  simp only [bind_ok]
  have hnm : netMode3 ⟨n1, true⟩ (l.on, x.dots 1) = ok (true, true) := by
    simp [netMode3, hrk.1, hm1]
  rw [hnm]
  simp

/-- A CPU write of VRAM from mode 3 (not its last dot), no OAM DMA on and no known
difference in its dots: the netlist's mode 3 latch is set as E, F and G end, so
it does not land, and ceres's lock is on, so neither does it. -/
theorem vram_write_m3 (kani : ceres_core.mode3.KaniMode3Dot) (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kG : KaniGlue) (kD : KaniDrawn)
    (kL : ceres_core.mode3.KaniLength) (kRD : KaniDrawnRests) (kX : KaniFirstExcl)
    {l : NetLcdLine} {c : CerFull} {x : McIn} {y : CerMcIn} {a : U16} {v : U8} {os l'}
    (hrk : RLcd .mode3 l c) (hxy : RMc x y) (hw : x.write = none) (hwm : ¬ WriteM c)
    (hd0' : x.dma 0 = none) (hd1' : x.dma 1 = none) (hy0' : y.dma 0 = none)
    (hn : netM l x = ok (os, l')) (hK : ¬ KM l c x y) :
    netVramWriteS l x a v = ok l ∧ cerVramWriteS c a v = ok c := by
  obtain ⟨n1, h0, hm0, hm1⟩ := m3_dots_held kani kE kEnd kG kD kL kRD kX hrk hxy hw hwm hd0' hd1' hy0' hn hK
  have hm : c.ppu.core.model = .DmgB := in_frame_model (m3_in_frame hrk.2.2.2)
  have hb1 : c.ppu.pace.state ≠ .HBlankStart := fun e => hwm (Or.inr (Or.inr (Or.inl e)))
  constructor
  · unfold netVramWriteS netLands
    have h0' : netDDotR l (x.dma 0, (none, (l.on, x.dots 0))) = ok (false, ⟨n1, true⟩) := by
      rw [← hw]; exact h0
    have hnm0 : netMode3 l (l.on, x.dots 0) = ok (true, true) := by
      simp [netMode3, hrk.1, hm0]
    have hnm1 : netMode3 ⟨n1, true⟩ (l.on, x.dots 1) = ok (true, true) := by
      simp [netMode3, hrk.1, hm1]
    rw [hnm0]
    simp only [bind_ok, Bool.not_true, Bool.or_self, Bool.false_eq_true, ↓reduceIte]
    rw [h0']
    simp only [bind_ok]
    rw [hnm1]
    simp
  · unfold cerVramWriteS
    rw [write_vram_locked hm (mode3_vram_locks hrk.2.2.2 hb1).2]
    simp

end ceres_core.sketch.dmg.line
