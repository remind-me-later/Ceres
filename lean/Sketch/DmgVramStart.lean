import Sketch.DmgVramScan
open Aeneas Aeneas.Std Result

/-!
# The CPU's VRAM accesses at the scan's last E

An M-cycle from `h = 161` runs the scan's last dot (E, F) and mode 3's first
(G, H). Ceres's VRAM locks are on from mode 3's start, `Mode3Start`, as the
M-cycle starts. The netlist's mode 3 latch (XYMU) rose at `154` and Kani's
start claim (`start_agrees`) has it still set past mode 3's first dot's two
edges, where the start's guard lets them through: the dot's other known
difference, which the M-cycle's (`KM`) holds. So a read takes FF on both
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

/-- Where the start's guard lets the edges through, the guard's run (Kani's
`start_agrees`) has the netlist's mode 3 latch set past the dot's first
edge. -/
theorem start_held (kStart : ceres_core.mode3.KaniMode3Start)
    {l : ppu.display.background.relation.Mode3Loop}
    {net : ceres_netlist.render_edge.NetPipeline} {rising falling} (mixer : U8)
    (reads : ppu.display.background.relation.Reads)
    (hg : ceres_core.mode3.startGuard l net rising falling = ok true) :
    ∃ net1, ceres_netlist.render_edge.NetPipeline.edge net rising = ok net1 ∧
      net1.mode3 = true := by
  obtain ⟨l', net', k⟩ := kStart l net mixer reads rising falling
  unfold ppu.display.background.relation.start_agrees at k
  unfold ceres_core.mode3.startGuard at hg
  obtain ⟨b, hb, hg⟩ := bind_eq_ok hg
  obtain ⟨b1, hb1, hg⟩ := bind_eq_ok hg
  obtain ⟨b2, hb2, hg⟩ := bind_eq_ok hg
  obtain ⟨b3, hb3, hg⟩ := bind_eq_ok hg
  obtain ⟨b4, hb4, hg⟩ := bind_eq_ok hg
  rw [Result.ok.injEq] at hg
  simp only [hb, hb1, hb2, hb3, hb4, bind_ok, Bool.and_assoc] at k hg
  simp only [hg, ↓reduceIte] at k
  obtain ⟨snap, -, k⟩ := bind_eq_ok k
  obtain ⟨l1, -, k⟩ := bind_eq_ok k
  obtain ⟨n1, hn1, k⟩ := bind_eq_ok k
  obtain ⟨s1, -, k⟩ := bind_eq_ok k
  obtain ⟨n2, -, k⟩ := bind_eq_ok k
  obtain ⟨g0, -, k⟩ := bind_eq_ok k
  obtain ⟨s2, -, k⟩ := bind_eq_ok k
  obtain ⟨_, -, k⟩ := bind_eq_ok k
  obtain ⟨g1, -, k⟩ := bind_eq_ok k
  obtain ⟨b7, -, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Prod.mk.injEq] at k
  obtain ⟨hk, -, -⟩ := k
  simp only [Bool.and_eq_true] at hk
  exact ⟨n1, hn1, hk.1⟩

/-- At mode 3's start, the scan ended short of `167`, where the start's guard
lets the dot's edges through, the netlist's mode 3 latch is set as both of the
line's dot's edges end. -/
-- @assumes scan-outputs
theorem start_held_both (kStart : ceres_core.mode3.KaniMode3Start)
    (kR : ceres_core.mode3.KaniRuns) (kE : ceres_core.rest.KaniScanEnded)
    {n : NetLine} {l : ppu.display.background.relation.Mode3Loop} {i : LineIn}
    {j : ceres_core.mode3.CerIn}
    (hs : ceres_core.rest.ScanIdle (fedOf n).2) (h167 : n.h.val ≤ 167)
    (hij : ceres_core.mode3.FedRel (fedIn n i) j)
    (hw : ceres_core.mode3.Ready n.pipe l)
    (hk : ¬ ceres_core.mode3.FedStartK (fedOf n) l (fedIn n i) j) :
    lineMode3 n i = ok (true, true) := by
  obtain ⟨he, hodd, hlo, hhi⟩ := hs
  simp only [fedOf] at he hodd hlo hhi
  obtain ⟨s1, e1, hs1, hend1, hoi, -, -⟩ :=
    ceres_core.rest.ended_edge (line := n.line) kE (ysOf n).1 he (Or.inl hlo) (by omega) i.2.1.1
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := n.h) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨s2, e2, hs2, he2, ho2, -, -⟩ := ceres_core.rest.ended_edge (line := n.line) (h := a) kE
    (ysOf n).2 hend1 (Or.inl (by simp at hav; omega)) (by simp at hav; omega) i.2.1.2
  obtain ⟨b, hb, -⟩ := ceres_core.scan.i32_add (x := n.h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hfe : ceres_core.mode3.fedEdges (fedOf n).2 (fedIn n i) = ok ((e1, e2), (s2, b)) := by
    simp [ceres_core.mode3.fedEdges, fedOf, fedIn, hs1, hoi, ha, hs2, ho2, hb]
  -- The start's guard lets the edges through: the scan's end, as Kani takes it.
  have hgb : ceres_core.mode3.startGuard l n.pipe e1 e2 = ok true :=
    ceres_core.mode3.startGuard_of_not_startK (i := ((fedIn n i).1, e1, e2)) (j := j) hw
      fun h => hk ⟨(e1, e2), (s2, b), hfe, h⟩
  have hst := ceres_core.mode3.startGuard_starting hgb
  rcases ceres_core.mode3.mode3_start_fed_steps kStart kE (fedOf n) l
      ⟨hst, ⟨he, hodd, hlo, hhi⟩, h167⟩ (fedIn n i) j hij with hk' | ⟨o, s, p, t, hn, hc, ho, hR⟩
  · exact absurd hk' hk
  have hd := mode3_start_line kE (n := n) (i := i) he hlo h167 hn hc ho
  obtain ⟨n1, e1', p1, hn1, he1, hp1, hm1⟩ := lineMode3_of_lineDot hd
  simp only [setFed] at hm1
  obtain ⟨g, hg, hlg⟩ := hR.1
  rw [ceres_core.mode3.related_mode3 kR hg] at hm1
  -- The first edge's latch: the start's run takes the same edge.
  obtain ⟨nol, i2, hn1', -⟩ := net_edge_idle (y := (ysOf n).1) (ended_ceno he)
    ⟨by omega, by omega⟩ hs1 (ended_ceno hend1)
  rw [hn1] at hn1'
  obtain rfl := Result.ok_injective hn1'
  rw [he1] at hoi
  obtain rfl := Result.ok_injective hoi
  obtain ⟨m1, hm1', hm1v⟩ := start_held kStart (fedIn n i).1 j.2 hgb
  rw [hp1] at hm1'
  obtain rfl := Result.ok_injective hm1'
  rw [hm1v] at hm1
  exact hm1

/-- The scan's blocks, saying as well that a dot stays in the scan or ends at
mode 3's start. -/
noncomputable def scanOnly (kc : LineKani) :
    ScanInLine lineDot cerFullDot RDI KDot fun k n c => RL k n c ∧ (k = .scan ∨ k = .start) :=
  let m := scanInLine kc.hblank kc.scanGlue kc.modelReads kc.glueScanTail kc.startLoopReady
    kc.startReady kc.scanTail
  { m with
    hRS := fun n c => ⟨fun h => (m.hRS n c).1 h.1, fun h => ⟨(m.hRS n c).2 h, Or.inl rfl⟩⟩
    hN := fun n c i r hr => m.hN n c i r hr.1
    hC := fun n c i j t hr => m.hC n c i j t hr.1
    hEnd := fun n c s t p o c' hf ha he hse hbs hpp hst =>
      ⟨m.hEnd n c s t p o c' hf ha he hse hbs hpp hst, Or.inr rfl⟩ }

/-- The scan's last dot, `161`, the CPU off OAM, leaves mode 3's start. -/
theorem scan_last_start (kc : LineKani) {n n1 : NetLine} {c c1 : CerFull} {i : LineIn} {j : U8}
    {o p : Bool} (hr : RL .scan n c) (h161 : n.h.val = 161) (h163 : n1.h.val = 163)
    (hT : ¬ ScanTailCpu n i) (hij : RDI i j) (hn : lineDotDL n i false = ok (o, n1))
    (hc : cerFullDot c j = ok (p, c1)) : RL .start n1 c1 := by
  have hmh := scan_mh hr
  have hs : ¬ cerMode3.M3 c := fun h => by
    have h1 := h.1
    rw [← hmh] at h1
    simp only [inScan, decide_eq_false_iff_not] at h1
    omega
  rcases ceres_core.sketch.dmg.scan_phase kc.scanStep kc.scanLeadIn kc.scanTail kc.restScan
      kc.scanFlags kc.scanKeepsXs kc.storeEdge (scanOnly kc) n c ⟨hr, Or.inl rfl⟩ i j hij with
    (⟨h, -⟩ | ⟨h, -⟩ | ⟨h, -⟩) | ⟨o', n', p', c', hn', hc', -, k, hk, hk'⟩
  · exact absurd h hs
  · exact absurd h hs
  · exact absurd h hs
  obtain ⟨n2, hn2, -, hk⟩ := latched_scan kc hr hT hn' hk
  rw [hn] at hn2
  rw [hc] at hc'
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn2)
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc')
  rcases hk' with rfl | rfl
  · have := (rl_scan_h hk).2.1
    omega
  · exact hk

/-- From the scan's last E (`161`), no OAM DMA on and no known difference in the
M-cycle's dots: mode 3's latch is set as E, F, G and H end. The scan's last dot
sets it as it does from `154`; mode 3's first, its guard letting the edges
through, holds it (`start_held_both`). -/
-- @assumes scan-outputs
-- @assumes glue-memories-through-hooks
theorem scan_last_held (kc : LineKani) {l : NetLcdLine} {c : CerFull} {x : McIn} {y : CerMcIn}
    {os l'} (hrk : RLcd .scan l c) (h161 : l.blocks.h.val = 161) (hxy : RMc x y)
    (hw : x.write = none) (hd0' : x.dma 0 = none) (hd1' : x.dma 1 = none) (hy0' : y.dma 0 = none)
    (hn : netM l x = ok (os, l')) (hK : ¬ KM l c x y) :
    ∃ o0 n1, netDDotR l (x.dma 0, (x.write, (l.on, x.dots 0))) = ok (o0, ⟨n1, true⟩) ∧
      lineMode3 l.blocks (x.dots 0) = ok (true, true) ∧ lineMode3 n1 (x.dots 1) = ok (true, true) := by
  obtain ⟨hwy, -, -, hd, -⟩ := hxy
  have hon := rlcd_on hrk
  obtain ⟨o0, l1, o1, l2, h0, h1⟩ := iterate_two hn
  have hl1 : netLcdDot l (l.on, x.dots 0) = ok (o0, l1) :=
    netDDotR_plain (x := (x.dma 0, (x.write, (l.on, x.dots 0)))) hd0' hw h0
  obtain ⟨hon', hrl⟩ := hrk
  have hmh := scan_mh hrl
  obtain ⟨hlo', -, -⟩ := rl_scan_h hrl
  have hnf := rl_not_first kc.firstExcl hrl
  have hrl0 := hrl
  obtain ⟨-, ⟨hfl, hly⟩, hpa, -, hsf⟩ := hrl
  -- The scan's last dot: mode 3's latch set at both edges, the scan ended.
  have hl1b : lineDotDL l.blocks (x.dots 0) false = ok (o0, l1.blocks) := by
    simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl1
    obtain ⟨⟨o', n1⟩, hn1, hl1⟩ := bind_eq_ok hl1
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1)
    exact hn1
  have hl1on : l1.on = true := by rw [(netLcdDot_h hl1).1, hon']
  obtain ⟨hm0, hh1, hline1, hfl1, -⟩ :=
    scan_dot_mode3 kc.scanFlags kc.restScan hfl hpa hly hlo' (by omega) hl1b
  rw [h161] at hm0 hh1
  simp only [show decide ((154 : Int) ≤ 161) = true from rfl,
    show decide ((153 : Int) ≤ 161) = true from rfl] at hm0
  obtain ⟨n1, b1⟩ := l1
  simp only at hl1on hh1 hline1 hfl1
  subst hl1on
  have hidle : ceres_core.rest.ScanIdle (fedOf n1).2 := by
    obtain ⟨hq, hqv, hqf⟩ := hfl1
    simp only at hqv hqf
    refine ⟨ceres_core.rest.flags_ended hqf (by omega), ?_, ?_, ?_⟩ <;> simp only [fedOf] <;> omega
  -- Ceres's: the scan's tail into mode 3's start.
  obtain ⟨-, -, ⟨hpp, -⟩, -⟩ := hsf
  have hmh' : c.mh.val = 161 := by rw [← hmh]; exact h161
  have htf : ppu.display.glue.scan.tail_from c.ppu c.model c.mh = ok true := by
    rcases hpp with ⟨h, -⟩ | ⟨h, -⟩ | ⟨-, h, -⟩ | ⟨-, -, h⟩ | ⟨h, -⟩
    · omega
    · omega
    · omega
    · exact h
    · omega
  obtain ⟨m, p', -, -, -, -, hfd, hph, -⟩ := cer_scan_tail kc.glueScanTail (y.dots 0) ⟨by omega, by
      omega⟩ htf
  have hc0 : cerDDot c (y.dma 0, (y.write, (lcdOn c.ppu, y.dots 0))) =
      ok (false, ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh, c.vram, 0⟩) := by
    rw [cerDDot_plain hy0' (by simp only; rw [← hwy, hw])]
    simp [cerLcdDot, hon, hon', hnf, hfd]
  have hst : cerMode3.M3 ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh, c.vram, 0⟩ ∧
      AtStart (ceres_core.mode3.slept (loopOr p' c.loop)).state := by
    have hm3 : ppu.display.glue.scan.mode3_start_at p' m = ok true := by
      rcases hph with ⟨-, h⟩ | ⟨h, -⟩
      · exact h
      · exact absurd (IScalar.eq_of_val_eq (by rw [hmh']; rfl)) h
    obtain ⟨l0, hl0, -, -, hf, -⟩ := mode3_start_inv (vram := c.vram) hm3
    have hs := first_dot_start hf
    refine ⟨⟨?_, ?_⟩, ?_⟩
    · have hv := nextHOr_val (h := c.mh) (by omega) (by omega)
      simp only [inScan, decide_eq_false_iff_not]
      omega
    · show m3State p'.pace.state = true
      rcases hs with h | h <;> rw [h] <;> rfl
    · have hst := (loop_of_sleep hl0).1
      have hn : l0.pace.state ≠ .Mode3 := by
        rw [hst]
        intro e
        rcases hs with h | h <;> rw [h] at e <;> cases e
      rw [loopOr_eq hl0, ceres_core.mode3.slept_pace hn, hst]
      exact hs
  -- Mode 3's first dot: its guard lets the edges through, or the M-cycle is a
  -- known difference.
  have hK1 : ¬ ceres_core.mode3.FedStartK (fedOf n1) (loopOr p' c.loop) (fedIn n1 (x.dots 1))
      (inC ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh, c.vram, 0⟩ (y.dots 1)) := fun h => hK (by
    unfold KM; rw [hon]
    exact Or.inr ⟨o0, ⟨n1, true⟩, false, ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh, c.vram, 0⟩, h0,
      by rw [← hon]; exact (cerLDot_none _ _).trans hc0,
      -- Whatever the register's bit: the dot does not read it.
      Or.inl (Or.inr ⟨_, rfl, by
        unfold seenBy; split <;> exact ⟨fun _ => Or.inr ⟨hd1',
          Or.inl (Or.inl (Or.inl ⟨by rw [hon'], rfl, Or.inl ⟨hst.1, hst.2, h⟩⟩))⟩,
        fun hs => by
          obtain ⟨-, hg, -⟩ := hs
          obtain ⟨-, -, -, -, h161', -⟩ := hg
          replace h161' : n1.h.val ≤ 161 := h161'
          omega⟩⟩)⟩)
  -- The CPU is off OAM: the first dot is no known difference.
  have hT : ¬ ScanTailCpu l.blocks (x.dots 0) := fun hT => hK (by
    unfold KM; rw [hon]
    refine Or.inl (KDDot.first (Or.inl ⟨.scan, hon', hrl0⟩) ⟨fun _ => Or.inr ⟨hd0', Or.inl ?_⟩,
      fun _ => ?_⟩)
    · exact Or.inr ⟨hon', hon', hT⟩
    · rcases hT.2.2.2 with h | h
      · exact Or.inr (Or.inr (Or.inl h))
      · exact Or.inr (Or.inr (Or.inr (Or.inl h))))
  have hready := (scan_last_start kc hrl0 h161 (by simp only; omega) hT (hd 0) hl1b hfd).1.2
  exact ⟨o0, n1, h0, hm0, start_held_both kc.mode3Start kc.runs kc.scanEnded (i := x.dots 1)
    (j := inC ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh, c.vram, 0⟩ (y.dots 1)) hidle (by omega)
      (hd 1) hready hK1⟩

end ceres_core.sketch.dmg.line
