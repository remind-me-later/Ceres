import Sketch.DmgVramWrite
open Aeneas Aeneas.Std Result

/-!
# The CPU's VRAM accesses in a visible line's scan

Ceres takes VRAM's read lock at sprite 38's step of the scan and both locks
at the scan's end; the netlist's mode 3 latch (XYMU) rises at the edge `154`.
An M-cycle's E falls at `h = 1` (mod 8): up to `145` both sides are open
through the read's dots and the write's; at `153` the read is locked on both
(sprite 39's step on ceres, the latch risen by the second dot) and the write
lands on both (the latch still low as E ends, ceres's write lock off); at
`161` both are locked.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.background.relation.rest (pipe_at)

/-! ### The netlist's mode 3 latch in the scan -/

/-- The pipeline as `pipe_at` has it at an edge holds mode 3's latch from
`154`. -/
theorem pipe_at_mode3 {p : ceres_netlist.render_edge.NetPipeline} {h : I32}
    (hp : pipe_at p h = ok true) : p.mode3 = decide (154 ≤ h.val) := by
  unfold pipe_at at hp
  split at hp
  · have hh : ¬ 154 ≤ h.val := by scalar_tac
    unfold ppu.display.background.relation.rest.hblank_rest
      ppu.display.background.relation.rest.out_of_mode3 at hp
    simp only [bind_ok] at hp
    repeat (obtain ⟨_, -, hp⟩ := bind_eq_ok hp)
    cases hm : p.mode3 <;> simp_all
  · split at hp
    · have hh : ¬ 154 ≤ h.val := by scalar_tac
      unfold ppu.display.background.relation.rest.out_of_mode3 at hp
      simp only [bind_ok] at hp
      repeat (obtain ⟨_, -, hp⟩ := bind_eq_ok hp)
      cases hm : p.mode3 <;> simp_all
    · have hh : 154 ≤ h.val := by scalar_tac
      repeat (obtain ⟨_, -, hp⟩ := bind_eq_ok hp)
      cases hm : p.mode3 <;> simp_all

/-- `pipe_at` does not look at the store's X. -/
theorem pipe_at_xs (p : ceres_netlist.render_edge.NetPipeline) (xs : Std.Array U8 10#usize)
    (h : I32) : pipe_at { p with xs := xs } h = pipe_at p h := by
  unfold pipe_at
  rfl

/-- A dot of the scan, OAM's latches settled (the DMA off), from the scan's
flip-flops and the pipeline as `FlagsAt` and `PipeAt` have them, `h` from
`-7` to `161`: mode 3's latch is high after its edges from `154`, and the
dot leaves the flip-flops and the pipeline as they have them at `h + 2`.
The store's edge, which `lineMode3` runs too, is the dot's own. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem scan_dot_mode3 (kF : ceres_core.rest.KaniScanFlags) (kR : ceres_core.rest.KaniRestScan)
    {n : NetLine} {i : LineIn} {o : Bool} {n' : NetLine}
    (hfl : ceres_core.rest.FlagsAt (n.side, n.h)) (hp : ceres_core.rest.PipeAt (n.pipe, n.h))
    (hly : n.line.ly < 144#u8) (hlo : -7 ≤ n.h.val) (hhi : n.h.val ≤ 161)
    (hd : lineDotDL n i false = ok (o, n')) :
    lineMode3 n i = ok (decide (154 ≤ n.h.val), decide (153 ≤ n.h.val)) ∧
      n'.h.val = n.h.val + 2 ∧ n'.line = n.line ∧
      ceres_core.rest.FlagsAt (n'.side, n'.h) ∧ ceres_core.rest.PipeAt (n'.pipe, n'.h) := by
  obtain ⟨hq, hqv, hqf⟩ := hfl
  obtain ⟨hq', hqv', hqp⟩ := hp
  simp only at hqv hqf hqv' hqp
  have e : hq' = hq := IScalar.eq_of_val_eq (by omega)
  subst e
  unfold lineDotDL at hd
  obtain ⟨n1, hn1, hd⟩ := bind_eq_ok hd
  obtain ⟨e1, he1, hd⟩ := bind_eq_ok hd
  obtain ⟨p1, hp1, hd⟩ := bind_eq_ok hd
  obtain ⟨s1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨x1, hx1, hd⟩ := bind_eq_ok hd
  obtain ⟨r1, hr1, hd⟩ := bind_eq_ok hd
  obtain ⟨q1, hq1, hd⟩ := bind_eq_ok hd
  obtain ⟨ix1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨a, ha, hd⟩ := bind_eq_ok hd
  obtain ⟨n2, hn2, hd⟩ := bind_eq_ok hd
  obtain ⟨e2, he2, hd⟩ := bind_eq_ok hd
  obtain ⟨p2, hp2, hd⟩ := bind_eq_ok hd
  obtain ⟨s2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨x2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨r2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨q2, hq2, hd⟩ := bind_eq_ok hd
  obtain ⟨ix2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨b, hb, hd⟩ := bind_eq_ok hd
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hd)
  rw [net_edge_dma_off _ _ _ _ (by omega)] at hn1
  rw [store_edge_dma_off _ _ _ _ _ _ (by omega)] at hr1
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simp only [show ((1#i32 : I32)).val = 1 from rfl] at this; omega
  have hbv : b.val = n.h.val + 2 := by
    have := ceres_core.mode3.i32_add_val hb
    simp only [show ((2#i32 : I32)).val = 2 from rfl] at this; omega
  -- The first edge: the scan's flip-flops, then the pipeline.
  obtain ⟨h1, m1, hh1, hm1, ho1, hf1⟩ := ceres_core.rest.flags_edge kF (ysOf n).1 (by omega)
    (by omega) hly hqf
  have hv1 : h1.val = n.h.val := by
    have := ceres_core.mode3.i32_add_val hh1
    simp only [show ((1#i32 : I32)).val = 1 from rfl] at this; omega
  have hs1 : h1 = n.h := IScalar.eq_of_val_eq hv1
  rw [hs1] at hm1 ho1 hf1
  rw [hm1] at hn1
  obtain rfl := (Result.ok_injective hn1).symm
  obtain ⟨h1', e1', p1', hh1', he1', hp1', hpa1, -⟩ :=
    ceres_core.rest.scan_edge kR i.2.1.1 (by omega) (by omega) hqp
  rw [hh1, hs1] at hh1'
  obtain rfl := (Result.ok_injective hh1').symm
  rw [ceres_core.rest.out_inputs_eq i.2.1.1 ho1, he1'] at he1
  obtain rfl := (Result.ok_injective he1).symm
  rw [hp1'] at hp1
  obtain rfl := (Result.ok_injective hp1).symm
  -- OAM's latches leave the scan's flip-flops.
  obtain ⟨res1, hres1, hside1⟩ := line_latches_ok n1 r1.2 n.side.latches n.odd n.reading
    { p1 with xs := r1.1 } n.index n.h (by omega) i.2.1.1.addr false i.1.1 (arraysOf n)
  rw [hq1] at hres1
  obtain rfl := Result.ok_injective hres1
  have hsc1 : q1.2.1.scan = n1.scan := by rw [hside1]
  -- The second edge.
  obtain ⟨a', m2, ha', hm2, ho2, hf2⟩ := ceres_core.rest.flags_edge (net := q1.2.1) (h := n.h) kF (ysOf n).2
    (by omega) (by omega) hly (by rw [hsc1]; exact hf1)
  rw [ha] at ha'
  obtain rfl := Result.ok_injective ha'
  rw [net_edge_dma_off _ _ _ _ (by omega)] at hn2
  rw [hm2] at hn2
  obtain rfl := (Result.ok_injective hn2).symm
  obtain ⟨a'', e2', p2', ha'', he2', hp2', hpa2, -⟩ :=
    ceres_core.rest.scan_edge kR (p := { p1 with xs := r1.1 }) (h := n.h) i.2.1.2 (by omega) (by omega)
      (by rw [pipe_at_xs]; exact hpa1)
  rw [ha] at ha''
  obtain rfl := Result.ok_injective ha''
  rw [ceres_core.rest.out_inputs_eq i.2.1.2 ho2, he2'] at he2
  obtain rfl := (Result.ok_injective he2).symm
  rw [hp2'] at hp2
  obtain rfl := (Result.ok_injective hp2).symm
  obtain ⟨res2, hres2, hside2⟩ := line_latches_ok n2 r2.2 q1.2.1.latches q1.2.2 q1.1
    { p2 with xs := r2.1 } ix1 a (by omega) i.2.1.2.addr false i.1.2 (arraysOf n)
  rw [hq2] at hres2
  obtain rfl := Result.ok_injective hres2
  have hsc2 : q2.2.1.scan = n2.scan := by rw [hside2]
  have hb9 : b ≠ 905#i32 := fun e => by
    rw [e] at hbv; have : ((905#i32 : I32)).val = 905 := rfl; omega
  simp only [endLine, hb9, ite_false]
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  rotate_left
  · exact hbv
  · trivial
  · exact ⟨a, by simp only; omega, by simp only; rw [hsc2]; exact hf2⟩
  · exact ⟨a, by simp only; omega, by simp only; rw [pipe_at_xs]; exact hpa2⟩
  -- Mode 3's latch: `lineMode3` runs the dot's first edge and the scan's second.
  obtain ⟨a3, m3, ha3, hm3, ho3, -⟩ := ceres_core.rest.flags_edge (net := n1) (h := n.h) kF (ysOf n).2
    (by omega) (by omega) hly hf1
  rw [ha] at ha3
  obtain rfl := Result.ok_injective ha3
  unfold lineMode3
  simp only [hm1, ceres_core.rest.out_inputs_eq i.2.1.1 ho1, he1', hp1', hx1, hr1, ha, hm3,
    ceres_core.rest.out_inputs_eq i.2.1.2 ho3, he2', hp2', bind_ok]
  rw [pipe_at_mode3 hpa1, pipe_at_mode3 hpa2, hav]
  simp only [Result.ok.injEq, Prod.mk.injEq, decide_eq_decide]
  constructor <;> constructor <;> intro <;> omega

/-- The same at the line's dot, from the store as `StoreAt` has it too: the
store's edge from it goes through (`store_line_edge`). -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem scan_first_mode3 (kF : ceres_core.rest.KaniScanFlags) (kR : ceres_core.rest.KaniRestScan)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    {n : NetLine} {i : LineIn}
    (hfl : ceres_core.rest.FlagsAt (n.side, n.h)) (hp : ceres_core.rest.PipeAt (n.pipe, n.h))
    (hst : ceres_core.rest.StoreAt n.oamX (n.side, n.h) n.pipe n.odd)
    (hly : n.line.ly < 144#u8) (hlo : -7 ≤ n.h.val) (hhi : n.h.val ≤ 161) :
    lineMode3 n i = ok (decide (154 ≤ n.h.val), decide (153 ≤ n.h.val)) := by
  obtain ⟨hq, hqv, hqf⟩ := hfl
  obtain ⟨hq', hqv', hqp⟩ := hp
  obtain ⟨hq'', hqv'', hqs⟩ := hst
  simp only at hqv hqf hqv' hqp hqv'' hqs
  have e : hq' = hq := IScalar.eq_of_val_eq (by omega)
  have e' : hq'' = hq := IScalar.eq_of_val_eq (by omega)
  subst e e'
  obtain ⟨h1, n1, e1, p1, x1, r1, hh1, hn1, he1, hp1, hx1, hr1, -, hf1, hpa1, -, -⟩ :=
    ceres_core.rest.store_line_edge kF kR kX kS n.oamX (ysOf n).1 i.2.1.1 (by omega) (by omega)
      hly hqf hqp hqs
  have hv1 : h1.val = n.h.val := by
    have := ceres_core.mode3.i32_add_val hh1
    simp only [show ((1#i32 : I32)).val = 1 from rfl] at this; omega
  have hs1 : h1 = n.h := IScalar.eq_of_val_eq hv1
  rw [hs1] at hn1 he1 hr1 hf1 hpa1
  obtain ⟨a, n2, ha, hn2, ho2, -⟩ := ceres_core.rest.flags_edge (net := n1) (h := n.h) kF
    (ysOf n).2 (by omega) (by omega) hly hf1
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simp only [show ((1#i32 : I32)).val = 1 from rfl] at this; omega
  obtain ⟨a', e2, p2, ha', he2, hp2, hpa2, -⟩ :=
    ceres_core.rest.scan_edge kR (p := { p1 with xs := r1.1 }) (h := n.h) i.2.1.2 (by omega)
      (by omega) hpa1
  rw [ha] at ha'
  obtain rfl := Result.ok_injective ha'
  have m1 : p1.mode3 = decide (154 ≤ n.h.val) := pipe_at_mode3 hpa1
  unfold lineMode3
  simp only [hn1, he1, hp1, hx1, hr1, ha, hn2, ceres_core.rest.out_inputs_eq i.2.1.2 ho2, he2, hp2,
    bind_ok]
  rw [m1, pipe_at_mode3 hpa2, hav]
  simp only [Result.ok.injEq, Prod.mk.injEq, decide_eq_decide]
  constructor <;> constructor <;> intro <;> omega

/-! ### Ceres's VRAM locks in the scan -/

/-- In the scan's step (`OamScanObject`), ceres's read lock is on from sprite
38 and its write lock off. -/
theorem vram_lock_scan {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true)
    (hs : p.pace.state = .OamScanObject) :
    p.core.d.cpu.vram_read_blocked = decide (38 ≤ p.pace.objs.index.val) ∧
      p.core.d.cpu.vram_write_blocked = false := by
  unfold ppu.display.glue.oam_locks_at at hl
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hl
  obtain ⟨⟨r, w⟩, -, hl⟩ := bind_eq_ok hl
  obtain ⟨⟨vr, vw⟩, hv, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hl
  have hr : p.core.d.cpu.vram_read_blocked = vr := hl.1.1.1.2
  have hw : p.core.d.cpu.vram_write_blocked = vw := hl.1.1.2
  unfold ppu.display.glue.vram_locks_of at hv
  rw [hr, hw]
  clear hl hr hw
  rw [hs] at hv
  simp only [Result.ok.injEq, Prod.mk.injEq] at hv
  obtain ⟨rfl, rfl⟩ := hv
  refine ⟨?_, rfl⟩
  simp only [decide_eq_decide]
  constructor <;> intro h <;> scalar_tac

/-- At a dot of the scan from `h` (odd) the search's index is the sprite
`(h + 3) / 4` or `(h + 5) / 4`, as the dot reads or waits. -/
theorem scan_pace_index {p : ppu.Ppu} {c h}
    (hs : ppu.display.glue.scan.scan_pace p c h = ok true) :
    p.pace.objs.index.val = (h.val + 3) / 4 ∨ p.pace.objs.index.val = (h.val + 5) / 4 := by
  unfold ppu.display.glue.scan.scan_pace at hs
  split at hs
  · simp at hs
  rename_i hb
  have hge : -3 ≤ h.val := by
    simp only [Bool.or_eq_true, decide_eq_true_eq, not_or] at hb; scalar_tac
  simp only [lift, bind_ok] at hs
  obtain ⟨⟨idx, wt⟩, hiw, hs⟩ := bind_eq_ok hs
  obtain ⟨⟨_, _⟩, -, hs⟩ := bind_eq_ok hs
  obtain ⟨⟨s, b⟩, -, hs⟩ := bind_eq_ok hs
  repeat (obtain ⟨_, -, hs⟩ := bind_eq_ok hs)
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hs
  have hx : UScalar.hcast .I32 p.pace.objs.index = idx := hs.1.1.1.1.1.2
  have hxv : (UScalar.hcast .I32 p.pace.objs.index).val = (p.pace.objs.index.val : Int) := by
    have hlt : p.pace.objs.index.val < 256 := by scalar_tac
    simp only [UScalar.hcast_val_eq]
    simp
    rw [Int.bmod_eq_of_le] <;> omega
  clear hs
  split at hiw
  · obtain ⟨i1, hi1, hiw⟩ := bind_eq_ok hiw
    obtain ⟨i2, hi2, hiw⟩ := bind_eq_ok hiw
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective hiw)
    have v1 := ceres_core.mode3.i32_add_val hi1
    simp only [show ((3#i32 : I32)).val = 3 from rfl] at v1
    obtain ⟨z, hz, hzv⟩ := IScalar.div_spec (x := i1) (y := 4#i32) (by simp) (by simp)
    rw [hi2] at hz
    obtain rfl := Result.ok_injective hz
    left
    rw [← hxv, hx, hzv, v1, Int.tdiv_eq_ediv_of_nonneg (by omega)]
    rfl
  · obtain ⟨i1, hi1, hiw⟩ := bind_eq_ok hiw
    obtain ⟨i2, hi2, hiw⟩ := bind_eq_ok hiw
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective hiw)
    have v1 := ceres_core.mode3.i32_add_val hi1
    simp only [show ((5#i32 : I32)).val = 5 from rfl] at v1
    obtain ⟨z, hz, hzv⟩ := IScalar.div_spec (x := i1) (y := 4#i32) (by simp) (by simp)
    rw [hi2] at hz
    obtain rfl := Result.ok_injective hz
    right
    rw [← hxv, hx, hzv, v1, Int.tdiv_eq_ediv_of_nonneg (by omega)]
    rfl

/-- A dot's start in the scan holds the search's pace. -/
theorem scan_at_pace {p : ppu.Ppu} {c h} (hs : ppu.display.glue.scan.scan_at p c h = ok true) :
    ppu.display.glue.scan.scan_pace p c h = ok true := by
  unfold ppu.display.glue.scan.scan_at at hs
  obtain ⟨b, -, hs'⟩ := bind_eq_ok hs
  cases b
  · simp at hs'
  · simp only [↓reduceIte] at hs'
    obtain ⟨b1, hb1, hs'⟩ := bind_eq_ok hs'
    repeat (obtain ⟨_, -, hs'⟩ := bind_eq_ok hs')
    simp only [Result.ok.injEq, Bool.and_eq_true] at hs'
    have : b1 = true := by tauto
    subst this
    exact hb1

/-- In the scan's relation, at the M-cycle's E: to `145` ceres's VRAM locks
are off; at `153` (sprite 39's step) its read lock is on and its write lock
off; at `161` (mode 3's start) both are on. -/
theorem scan_vram_locks {n : NetLine} {c : CerFull} (hr : RL .scan n c) (hE : n.h.val % 8 = 1) :
    (n.h.val ≤ 145 →
      c.ppu.core.d.cpu.vram_read_blocked = false ∧ c.ppu.core.d.cpu.vram_write_blocked = false) ∧
    (n.h.val = 153 →
      c.ppu.core.d.cpu.vram_read_blocked = true ∧ c.ppu.core.d.cpu.vram_write_blocked = false) ∧
    (n.h.val = 161 →
      c.ppu.core.d.cpu.vram_read_blocked = true ∧ c.ppu.core.d.cpu.vram_write_blocked = true) := by
  obtain ⟨hs, -, -, -, -, -, ⟨hp, -⟩, -⟩ := hr
  have hmh : n.h = c.mh := hs.1
  rw [hmh] at hE ⊢
  rcases hp with ⟨h7, hb, hclk, -⟩ | ⟨h5, -⟩ | ⟨hlo, hhi, hsa⟩ | ⟨hlo, hhi, htf⟩ | ⟨h163, -⟩
  · have hf := hblank_facts hb
    have h906 : c.ppu.pace.state ≠ .OamScanObject := fun e => by
      have := hf.2.2.1.2 e; omega
    have hfree : vramFree c.ppu.pace.state = true := by
      rcases hf.2.2.2.2.2.1 with e | e | e | e | e | e | e | e <;> simp_all [vramFree]
    exact ⟨fun _ => (vram_lock (frame_locks (hblank_at_frame hb))).1 hfree,
      fun h => by omega, fun h => by omega⟩
  · omega
  · have hl := vram_lock_scan (frame_locks (scan_at_frame hsa)) (scan_at_state hsa)
    have hi := scan_pace_index (scan_at_pace hsa)
    refine ⟨fun _ => ⟨?_, hl.2⟩, fun h => by omega, fun h => by omega⟩
    rw [hl.1]
    simp only [decide_eq_false_iff_not, not_le]
    omega
  · unfold ppu.display.glue.scan.tail_from at htf
    split at htf
    · rename_i h153
      have h153v : c.mh.val = 153 := by rw [h153]; rfl
      have hl := vram_lock_scan (frame_locks (scan_at_frame htf)) (scan_at_state htf)
      have hi := scan_pace_index (scan_at_pace htf)
      refine ⟨fun h => by omega, fun _ => ⟨?_, hl.2⟩, fun h => by omega⟩
      rw [hl.1]
      simp only [decide_eq_true_eq]
      omega
    · rename_i h153
      have h153v : c.mh.val ≠ 153 := fun e => h153 (IScalar.eq_of_val_eq (by rw [e]; rfl))
      split at htf
      · have hheld : vramHeld c.ppu.pace.state = true := by
          rcases tail_at_state htf with e | e <;> simp [e, vramHeld]
        exact ⟨fun h => by omega, fun h => by omega,
          fun _ => (vram_lock (frame_locks (tail_at_frame htf))).2 hheld⟩
      · simp at htf
  · omega

/-! ### The read and the write in an M-cycle -/

/-- The scan's relation holds its dot's `h` as ceres's. -/
theorem scan_mh {n : NetLine} {c : CerFull} (hr : RL .scan n c) : n.h = c.mh := hr.1.1

/-- What ceres is doing where the line leaves the CPU's access of VRAM out:
mode 3's last dot (`HBlankStart`, ceres's or its loop's) and line 0 from its
mode 3 step (`FirstLineMode3` to `FirstLineVramLock`). -/
def CerKV (c : CerFull) : Prop :=
  c.ppu.pace.state = .HBlankStart ∨ c.loop.pace.state = .HBlankStart ∨
    c.ppu.pace.state = .FirstLineMode3 ∨ c.ppu.pace.state = .FirstLinePalettesLock ∨
    c.ppu.pace.state = .FirstLineVramLock

/-- Where the netlist's mode 3 latch is held through the M-cycle's dots (but
for their known differences): mode 3, and the scan's last E (`161`), whose
M-cycle runs mode 3's first dot. -/
def HeldV (l : NetLcdLine) (c : CerFull) : Prop :=
  RLcd .mode3 l c ∨ (RLcd .scan l c ∧ l.blocks.h.val = 161)

theorem heldV_on {l : NetLcdLine} {c : CerFull} (h : HeldV l c) : l.on = true := by
  rcases h with h | ⟨h, -⟩ <;> exact h.1

/-- In the scan's relation, at the M-cycle's E and short of its last, the dot
is at `153` or before. -/
theorem scan_E_le {n : NetLine} {c : CerFull} (hr : RL .scan n c) (hE : n.h.val % 8 = 1)
    (hk : n.h.val ≠ 161) : n.h.val ≤ 153 := by
  obtain ⟨-, hhi, -⟩ := rl_scan_h hr
  omega

/-- Where mode 3's latch is low as the second dot ends and ceres's read lock is
off, the two sides read the same byte. -/
theorem vram_read_low {l l1 : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {o0 m1 : Bool}
    (h0 : netDDotR l (x.dma 0, (x.write, (l.on, x.dots 0))) = ok (o0, l1))
    (hf : netMode3 l1 (l.on, x.dots 1) = ok (m1, false))
    (hm : c.ppu.core.model = .DmgB) (hlock : c.ppu.core.d.cpu.vram_read_blocked = false)
    (hv : VramCopy c.ppu l.blocks) (hlo : 32768 ≤ a.val) (hhi : a.val < 40960) :
    ∃ b, netVramRead l x a = ok b ∧ cerVramRead c a = ok b := by
  refine ⟨l.blocks.vram (a.val - 32768), ?_, ?_⟩
  · unfold netVramRead
    rw [h0]
    simp only [bind_ok]
    rw [hf]
    simp only [bind_ok, Bool.false_eq_true, ↓reduceIte]
    rw [netDDotR_vram h0]
  · unfold cerVramRead
    rw [read_vram_open hm hlock hv.1 hlo hhi]
    congr 1
    exact hv.2 _ (by omega)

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

/-- Where it is high and ceres's read lock is on, both read FF. -/
theorem vram_read_high {l l1 : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {o0 m1 : Bool}
    (h0 : netDDotR l (x.dma 0, (x.write, (l.on, x.dots 0))) = ok (o0, l1))
    (hf : netMode3 l1 (l.on, x.dots 1) = ok (m1, true))
    (hm : c.ppu.core.model = .DmgB) (hlock : c.ppu.core.d.cpu.vram_read_blocked = true) :
    ∃ b, netVramRead l x a = ok b ∧ cerVramRead c a = ok b := by
  refine ⟨255#u8, ?_, read_vram_locked hm hlock⟩
  unfold netVramRead
  rw [h0]
  simp only [bind_ok]
  rw [hf]
  simp

/-- A read of VRAM the line leaves out, by what ceres is doing (`CerKV`), an OAM
DMA on in the M-cycle (the DMA's read of VRAM meets the CPU's), and mode 3 or
the scan's last E (`HeldV`: the netlist's latch through the M-cycle's dots,
`vram_read_m3`, takes the relations through them). -/
def ReadKV (l : NetLcdLine) (c : CerFull) (x : McIn) : Prop :=
  CerKV c ∨ (x.dma 0).isSome = true ∨ (x.dma 1).isSome = true ∨ HeldV l c

/-- Where the read is no known difference, both sides read the same byte of
VRAM: the line's phases where ceres's locks are off, and the scan's, where
they and mode 3's latch move together. -/
-- @assumes mapping-oam-read
-- @assumes pipeline-first-line
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem vram_read_agrees (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kEdge : ceres_core.rest.KaniFirstEdge) (kF : ceres_core.rest.KaniScanFlags)
    (kR : ceres_core.rest.KaniRestScan)
    {l : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {os l'}
    (hr : RMk l c) (hw : x.write = none) (hlo : 32768 ≤ a.val) (hhi : a.val < 40960)
    (hn : netM l x = ok (os, l')) (hv : VramCopy c.ppu l.blocks) (hR : ¬ ReadKV l c x) :
    ∃ b, netVramRead l x a = ok b ∧ cerVramRead c a = ok b := by
  obtain ⟨⟨k, hrk⟩, hal⟩ := hr
  have hwm : ¬ CerKV c := fun h => hR (Or.inl h)
  have hd0 : x.dma 0 = none := by
    by_contra h
    exact hR (Or.inr (Or.inl (by cases hh : x.dma 0 <;> simp_all)))
  have hd1 : x.dma 1 = none := by
    by_contra h
    exact hR (Or.inr (Or.inr (Or.inl (by cases hh : x.dma 1 <;> simp_all))))
  have hm : c.ppu.core.model = .DmgB := by
    cases k
    case off => exact off_model hrk.2.2.1
    case first => exact frame_model (first_at_frame hrk.2.2.2.1)
    case start => exact in_frame_model (m3_in_frame hrk.2.2.2)
    case mode3 => exact in_frame_model (m3_in_frame hrk.2.2.2)
    all_goals exact frame_model (rl_frame hrk.2 (by simp))
  have hon := rlcd_on hrk
  obtain ⟨o0, l1, o1, l2, h0, h1⟩ := iterate_two hn
  have hl1 : netLcdDot l (l.on, x.dots 0) = ok (o0, l1) :=
    netDDotR_plain (x := (x.dma 0, (x.write, (l.on, x.dots 0)))) hd0 hw h0
  have hl2 : netLcdDot l1 (l.on, x.dots 1) = ok (o1, l2) :=
    netDDotR_plain (x := (x.dma 1, (none, (l.on, x.dots 1)))) hd1 rfl h1
  cases k
  case off =>
    obtain ⟨hoff, -, hat, -, -⟩ := hrk
    exact vram_read_through h0 (by simp [netFrees, hoff]) hm (off_vram_open hat).1 hv hlo hhi
  case first =>
    obtain ⟨hon', hfn, hfc⟩ := hrk
    have hfc' := hfc
    obtain ⟨-, -, ⟨d, hdo, hdv, -⟩, -, -⟩ := hfc'
    have hd0' : 0 ≤ d.val := by have h1 := hfn.1; omega
    have hst : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock := by
      rcases first_dot_state hdo hd0' with e | e | e | e | e
      · exact Or.inl e
      · exact Or.inr e
      · exact absurd (Or.inr (Or.inr (Or.inl e))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inl e)))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr e)))) hwm
    have hd77 := first_dot_le hdo hst
    obtain ⟨n', hdn, hfn', hn'h, -⟩ := first_dot_line kEdge (i := x.dots 0) hfn (by omega)
    obtain ⟨n'', hdn'', hLI⟩ := latched_first_line kEdge hfn (by omega) hdn
    have hfn'' : FirstN n'' := by unfold LatchesIdx at hLI; rw [hLI]; exact hfn'
    have hn''h : n''.h = n'.h := by unfold LatchesIdx at hLI; rw [hLI]
    have hl1' : netLcdDot l (l.on, x.dots 0) = ok (false, ⟨n'', true⟩) := by
      simp [netLcdDot, hon', hdn'']
    rw [hl1] at hl1'
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1')
    exact vram_read_through h0
      (by simp [netFrees, hon', first_frees kEdge (i := x.dots 1) hfn''
        (by rw [hn''h]; omega)]) hm (first_vram_open hfc hst).1 hv hlo hhi
  case scan =>
    obtain ⟨hon', hrl⟩ := hrk
    have hE := hal hon'
    obtain ⟨hlo', -, -⟩ := rl_scan_h hrl
    have h153 := scan_E_le hrl hE fun e => hR (Or.inr (Or.inr (Or.inr (Or.inr ⟨⟨hon', hrl⟩, e⟩))))
    have hlk := scan_vram_locks hrl hE
    obtain ⟨-, ⟨hfl, hly⟩, hpa, -, -⟩ := hrl
    have hl1b : lineDotDL l.blocks (x.dots 0) false = ok (o0, l1.blocks) := by
      simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl1
      obtain ⟨⟨o', n1⟩, hn1, hl1⟩ := bind_eq_ok hl1
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1)
      exact hn1
    have hl1on : l1.on = true := by rw [(netLcdDot_h hl1).1, hon']
    obtain ⟨-, hh1, hline1, hfl1, hpa1⟩ :=
      scan_dot_mode3 kF kR hfl hpa hly hlo' (by omega) hl1b
    have hl2b : lineDotDL l1.blocks (x.dots 1) false = ok (o1, l2.blocks) := by
      simp only [netLcdDot, hon', hl1on, Bool.and_self, ↓reduceIte] at hl2
      obtain ⟨⟨o', n1⟩, hn1, hl2⟩ := bind_eq_ok hl2
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl2)
      exact hn1
    obtain ⟨hm1, -⟩ := scan_dot_mode3 kF kR hfl1 hpa1 (by rw [hline1]; exact hly) (by omega)
      (by omega) hl2b
    have hnm : netMode3 l1 (l.on, x.dots 1) =
        ok (decide (154 ≤ l1.blocks.h.val), decide (153 ≤ l1.blocks.h.val)) := by
      simp [netMode3, hon', hl1on, hm1]
    rw [hh1] at hnm
    by_cases h145 : l.blocks.h.val ≤ 145
    · have hlow : decide (153 ≤ l.blocks.h.val + 2) = false := by simp; omega
      rw [hlow] at hnm
      exact vram_read_low h0 hnm hm (hlk.1 h145).1 hv hlo hhi
    · have h153' : l.blocks.h.val = 153 := by omega
      have hhigh : decide (153 ≤ l.blocks.h.val + 2) = true := by simp; omega
      rw [hhigh] at hnm
      exact vram_read_high h0 hnm hm (hlk.2.1 h153').1
  case start =>
    exact absurd (hal hrk.1) (start_not_E hrk.2)
  case mode3 => exact absurd (Or.inr (Or.inr (Or.inr (Or.inl hrk)))) hR
  case hblank =>
    obtain ⟨hon', hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ := hrk
    have hE := hal hon'
    have hrb := (hblank_vram_open ⟨hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ hE).1
    simp only [idleOf] at he hodd' hlo' hhi' hp
    have hl1b : lineDotDL l.blocks (x.dots 0) false = ok (o0, l1.blocks) := by
      simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl1
      obtain ⟨⟨o', n1⟩, hn1, hl1⟩ := bind_eq_ok hl1
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1)
      exact hn1
    have hl1on : l1.on = true := by rw [(netLcdDot_h hl1).1, hon']
    exact vram_read_through h0
      (by simp [netFrees, hon', hl1on, idle_read_frees kE kEnd kH (i1 := x.dots 1) he hodd'
        (Or.inl hlo') (by omega) hp hl1b]) hm hrb hv hlo hhi
  case vblank =>
    obtain ⟨hon', hp, hvi, hg⟩ := hrk
    have hE := hal hon'
    have hrb := (vblank_vram_open ⟨hp, hvi, hg⟩ hE).1
    have hea := hvi.ended_at
    obtain ⟨he, hodd', hhi', -⟩ := hvi
    simp only [idleOf] at he hodd' hhi' hp hea
    have hl1b : lineDotDL l.blocks (x.dots 0) false = ok (o0, l1.blocks) := by
      simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl1
      obtain ⟨⟨o', n1⟩, hn1, hl1⟩ := bind_eq_ok hl1
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1)
      exact hn1
    have hl1on : l1.on = true := by rw [(netLcdDot_h hl1).1, hon']
    exact vram_read_through h0
      (by simp [netFrees, hon', hl1on, idle_read_frees kE kEnd kH (i1 := x.dots 1) he hodd' hea
        (by omega) hp hl1b]) hm hrb hv hlo hhi

/-- Where a write is no known difference: the netlist's and ceres's CPU write
of VRAM. -/
def WriteKV (l : NetLcdLine) (c : CerFull) (x : McIn) : Prop :=
  CerKV c ∨ (x.dma 0).isSome = true ∨ (x.dma 1).isSome = true ∨ HeldV l c

/-- Where the write is no known difference, both sides set the same byte of
VRAM, or neither does: the line's phases where ceres's locks are off, and the
scan's, where ceres's write lock is off and mode 3's latch low as E ends. -/
-- @assumes mapping-oam-read
-- @assumes pipeline-first-line
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
theorem vram_write_agrees (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kEdge : ceres_core.rest.KaniFirstEdge) (kF : ceres_core.rest.KaniScanFlags)
    (kR : ceres_core.rest.KaniRestScan) (kX : ceres_core.rest.KaniScanKeepsXs)
    (kS : ceres_core.rest.KaniStoreEdge)
    {l : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {v : U8}
    (hr : RMk l c) (hlo : 32768 ≤ a.val) (hhi : a.val < 40960)
    (hv : VramCopy c.ppu l.blocks) (hR : ¬ WriteKV l c x) :
    ∃ l0 c0, netVramWriteS l x a v = ok l0 ∧ cerVramWriteS c a v = ok c0 ∧ RM l0 c0 ∧
      VramCopy c0.ppu l0.blocks := by
  obtain ⟨⟨k, hrk⟩, hal⟩ := hr
  have hwm : ¬ CerKV c := fun h => hR (Or.inl h)
  have hm : c.ppu.core.model = .DmgB := by
    cases k
    case off => exact off_model hrk.2.2.1
    case first => exact frame_model (first_at_frame hrk.2.2.2.1)
    case start => exact in_frame_model (m3_in_frame hrk.2.2.2)
    case mode3 => exact in_frame_model (m3_in_frame hrk.2.2.2)
    all_goals exact frame_model (rl_frame hrk.2 (by simp))
  have hrm : RM l c := RMk.rm ⟨⟨k, hrk⟩, hal⟩
  have hon := rlcd_on hrk
  cases k
  case off =>
    obtain ⟨hoff, -, hat, -, -⟩ := hrk
    exact vram_write_through hrm (netLands_of_first (m2 := false) (by simp [netMode3, hoff])) hm
      (off_vram_open hat).2 hv hlo hhi
  case first =>
    obtain ⟨hon', hfn, hfc⟩ := hrk
    have hfc' := hfc
    obtain ⟨-, -, ⟨d, hdo, hdv, -⟩, -, -⟩ := hfc'
    have hd0' : 0 ≤ d.val := by have h1 := hfn.1; omega
    have hst : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock := by
      rcases first_dot_state hdo hd0' with e | e | e | e | e
      · exact Or.inl e
      · exact Or.inr e
      · exact absurd (Or.inr (Or.inr (Or.inl e))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inl e)))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr e)))) hwm
    have hd77 := first_dot_le hdo hst
    obtain ⟨r, f2, -, hfr⟩ := first_first_free kEdge (i := x.dots 0) hfn (by omega)
    obtain ⟨m1, m2, hm3, h1, -⟩ := lineMode3_of_frees hfr
    exact vram_write_through hrm (netLands_of_first (m2 := m2)
      (by simp [netMode3, hon', hm3, h1 rfl])) hm (first_vram_open hfc hst).2 hv hlo hhi
  case scan =>
    obtain ⟨hon', hrl⟩ := hrk
    have hE := hal hon'
    obtain ⟨hlo', -, -⟩ := rl_scan_h hrl
    have h153 := scan_E_le hrl hE fun e => hR (Or.inr (Or.inr (Or.inr (Or.inr ⟨⟨hon', hrl⟩, e⟩))))
    have hlk := scan_vram_locks hrl hE
    have hwb : c.ppu.core.d.cpu.vram_write_blocked = false := by
      by_cases h145 : l.blocks.h.val ≤ 145
      · exact (hlk.1 h145).2
      · exact (hlk.2.1 (by omega)).2
    obtain ⟨-, ⟨hfl, hly⟩, hpa, hsto, -⟩ := hrl
    have hm0 := scan_first_mode3 kF kR kX kS (i := x.dots 0) hfl hpa hsto hly hlo' (by omega)
    have hlow : decide (154 ≤ l.blocks.h.val) = false := by simp; omega
    rw [hlow] at hm0
    exact vram_write_through hrm (netLands_of_first (m2 := decide (153 ≤ l.blocks.h.val))
      (by simp only [netMode3, hon', Bool.and_self, ↓reduceIte]; exact hm0)) hm hwb hv hlo hhi
  case start =>
    exact absurd (hal hrk.1) (start_not_E hrk.2)
  case mode3 => exact absurd (Or.inr (Or.inr (Or.inr (Or.inl hrk)))) hR
  case hblank =>
    obtain ⟨hon', hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ := hrk
    have hE := hal hon'
    have hrb := (hblank_vram_open ⟨hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ hE).2
    simp only [idleOf] at he hodd' hlo' hhi' hp
    obtain ⟨f2, hf⟩ := idle_first_mode3 kE kEnd kH (i := x.dots 0) he hodd' (Or.inl hlo')
      (by omega) hp
    exact vram_write_through hrm (netLands_of_first (m2 := f2)
      (by simp [netMode3, hon', hf])) hm hrb hv hlo hhi
  case vblank =>
    obtain ⟨hon', hp, hvi, hg⟩ := hrk
    have hE := hal hon'
    have hrb := (vblank_vram_open ⟨hp, hvi, hg⟩ hE).2
    have hea := hvi.ended_at
    obtain ⟨he, hodd', hhi', -⟩ := hvi
    simp only [idleOf] at he hodd' hhi' hp hea
    obtain ⟨f2, hf⟩ := idle_first_mode3 kE kEnd kH (i := x.dots 0) he hodd' hea (by omega) hp
    exact vram_write_through hrm (netLands_of_first (m2 := f2)
      (by simp [netMode3, hon', hf])) hm hrb hv hlo hhi

end ceres_core.sketch.dmg.line
