import Ceres.Bisim.Ghosts
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# The two ghosts through the scan beside an OAM DMA

The netlist's ghost of the X the scan's reads latched (`lineStoreD`'s,
`ghost_step`) and ceres's (`ceres_ghost_read`, as `glue::scan::ghost_dot`
has it) agree on the sprites read, from Kani's ghost claims
(`ghosts_lead_in_agree`, `ghosts_window_agree`, `ghosts_tail_agree`).

The claims run the store's edges with their own slots' X; the ghost and
OAM's odd latches do not read them, so both sides' edges are one track,
`gEdge`: the scan's flip-flops, the odd latches and the ghost.
-/

namespace ceres_core.rest
open ppu.display.objects.relation
open ceres_netlist.render_edge ceres_netlist.oam_scan ceres_netlist.oam

/-- A claim's edge (`ghost_edge`) is the track's. -/
theorem ghost_edge_gEdge {n o xs g oamX h line y r g' n' o' xs'}
    (he : ghost_edge n o xs g oamX h line y r = ok (g', n', o', xs')) :
    gEdge line oamX (n, o, g) h y r = ok (n', o', g') := by
  unfold ghost_edge at he
  obtain ⟨n1, hn1, he⟩ := bind_eq_ok he
  obtain ⟨oi, hoi, he⟩ := bind_eq_ok he
  obtain ⟨op, hop, he⟩ := bind_eq_ok he
  obtain ⟨x, hx, he⟩ := bind_eq_ok he
  obtain ⟨g1, hg1, he⟩ := bind_eq_ok he
  obtain ⟨⟨xs1, o1⟩, hs, he⟩ := bind_eq_ok he
  simp only [Aeneas.Std.uncurry_apply_pair, Result.ok.injEq, Prod.mk.injEq] at he
  obtain ⟨rfl, rfl, rfl, rfl⟩ := he
  have ho := store_edge_dma_odd hs
  simp only [gEdge, hn1, hoi, hop, hx, hg1, bind_ok] at ho ⊢
  rw [ho, bind_ok]

/-- Edges the track runs alike: one's result is the other's. -/
theorem gEdge_det {line oamX q h y r a b} (ha : gEdge line oamX q h y r = ok a)
    (hb : gEdge line oamX q h y r = ok b) : a = b := by
  rw [ha, Result.ok.injEq] at hb; exact hb

/-- What `netlist_scan_ghosts_dma` proves, on the track: window `j` (2 to
38), from a pair related at `j` and the store at its edge before, the
ghosts alike on sprites 0 to `j`, leaves them alike on 0 to `j + 1`, after
ceres's read of sprite `j + 1`, hidden by the run into the window. -/
-- @assumes scan-ghosts-dma-agree
theorem ghosts_window (kG : KaniGhostsWindow) {n0 c o0 xs0 g0 gc oamX line j y lo hi q4}
    {hm h1 h2 h3 h4 : I32} (hj2 : 2 ≤ j.val) (hj38 : j.val ≤ 38) (hrun : lo = hi ∨ j.val % 2 = 1)
    (hr : related_dma n0 c line j lo = ok true) (hmv : hm.val = 4 * (j.val : Int) - 3)
    (hs : store_at_dma n0 o0 xs0 g0 hm lo = ok true) (ha : GhostsAlike g0 gc j.val)
    (hv1 : h1.val = hm.val + 1) (hv2 : h2.val = hm.val + 2) (hv3 : h3.val = hm.val + 3)
    (hv4 : h4.val = hm.val + 4)
    (hq : gChain line oamX (n0, o0, g0) [(h1, y, lo), (h2, y, lo), (h3, y, lo), (h4, y, hi)] =
      ok q4) :
    ∃ j1 gc', j + 1#u8 = ok j1 ∧ ceres_ghost_read gc j1 lo oamX = ok gc' ∧
      GhostsAlike q4.2.2 gc' (j.val + 1) := by
  have k := kG n0 c o0 xs0 g0 gc oamX line j y lo hi
  unfold ghosts_window_agree at k
  have hodd : (decide (lo = hi) || decide (j &&& 1#u8 = 1#u8)) = true := by
    rcases hrun with e | e
    · simp [e]
    · have : j &&& 1#u8 = 1#u8 := by
        apply UScalar.eq_of_val_eq
        rw [UScalar.val_and]
        simp only [show (1#u8 : U8).val = 1 from rfl]
        rw [Nat.and_one_is_mod]
        exact e
      simp [this]
  have hc : (decide (j ≥ 2#u8) && decide (j ≤ 38#u8) &&
      (decide (lo = hi) || decide (j &&& 1#u8 = 1#u8))) = true := by
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨⟨by scalar_tac, by scalar_tac⟩, hodd⟩
  have hjv : (UScalar.hcast .I32 j).val = j.val := by
    rw [UScalar.hcast_val_eq]; simp [Int.bmod]; omega
  obtain ⟨m4, hm4, hm4v⟩ := ceres_core.scan.spec_ok_exists
    (IScalar.mul_spec (x := 4#i32) (y := UScalar.hcast .I32 j) (by scalar_tac) (by scalar_tac))
  have hsub : m4 - 3#i32 = ok hm := by
    obtain ⟨w, hw, hwv⟩ := ceres_core.scan.spec_ok_exists
      (IScalar.sub_spec (x := m4) (y := 3#i32) (by scalar_tac) (by scalar_tac))
    rw [hw, IScalar.eq_of_val_eq (show w.val = hm.val by scalar_tac)]
  have a1 : hm + 1#i32 = ok h1 := ceres_core.mode3.i32_add_eq (by scalar_tac)
  have a2 : hm + 2#i32 = ok h2 := ceres_core.mode3.i32_add_eq (by scalar_tac)
  have a3 : hm + 3#i32 = ok h3 := ceres_core.mode3.i32_add_eq (by scalar_tac)
  have a4 : hm + 4#i32 = ok h4 := ceres_core.mode3.i32_add_eq (by scalar_tac)
  have hal : ghosts_alike g0 gc j = ok true := (ghosts_alike_iff g0 gc j).2 ha
  simp only [lift, bind_ok, hc, ↓reduceIte, hm4, hsub, hr, hs, hal, Bool.and_self, a1, a2, a3,
    a4] at k
  obtain ⟨⟨ga, na, oa, xa⟩, e1, k⟩ := bind_eq_ok k
  obtain ⟨⟨gb, nb, ob, xb⟩, e2, k⟩ := bind_eq_ok k
  obtain ⟨⟨gc3, nc, oc, xc⟩, e3, k⟩ := bind_eq_ok k
  obtain ⟨⟨gd, nd, od, xd⟩, e4, k⟩ := bind_eq_ok k
  obtain ⟨j1, hj1, k⟩ := bind_eq_ok k
  obtain ⟨gc', hgc, k⟩ := bind_eq_ok k
  refine ⟨j1, gc', hj1, hgc, ?_⟩
  have hj1v : j1.val = j.val + 1 := by
    have := U8.add_spec (x := j) (y := 1#u8) (by scalar_tac)
    rw [hj1] at this
    simpa using this
  rw [← hj1v]
  refine (ghosts_alike_iff _ _ _).1 ?_
  simp only [gChain, ghost_edge_gEdge e1, ghost_edge_gEdge e2, ghost_edge_gEdge e3,
    ghost_edge_gEdge e4, bind_ok, Result.ok.injEq] at hq
  subst hq
  exact k

/-- The tail's edges, `154` to `162`, OAM giving `y`, the run `lo` up to
window 39's last edge, `hi` from it. -/
def tailEdges (y : U8) (lo hi : Bool) : List (I32 × U8 × Bool) :=
  [(154#i32, y, lo), (155#i32, y, lo), (156#i32, y, lo), (157#i32, y, hi), (158#i32, y, hi),
    (159#i32, y, hi), (160#i32, y, hi), (161#i32, y, hi), (162#i32, y, hi)]

/-- What `netlist_scan_ghosts_tail_dma` proves, on the track: from a pair
related at window 39 and the store at its edge before, the ghosts alike on
all 40 sprites, the tail leaves them so. -/
-- @assumes scan-ghosts-tail-dma-agree
theorem ghosts_tail (kT : KaniGhostsTail) {m c o0 xs0 g0 gc oamX line lo hi q}
    (hr : related_dma m c line 39#u8 lo = ok true)
    (hs : store_at_dma m o0 xs0 g0 153#i32 lo = ok true) (ha : GhostsAlike g0 gc 39)
    (hq : gChain line oamX (m, o0, g0) (tailEdges c.latches.y lo hi) = ok q) :
    GhostsAlike q.2.2 gc 39 := by
  have k := kT m c o0 xs0 g0 gc oamX line lo hi
  have hal : ghosts_alike g0 gc 39#u8 = ok true := (ghosts_alike_iff g0 gc 39#u8).2 ha
  unfold ghosts_tail_agree at k
  simp only [hr, hs, hal, bind_ok, Bool.and_self, ↓reduceIte] at k
  obtain ⟨⟨g1, n1, o1, x1⟩, e1, k⟩ := bind_eq_ok k
  obtain ⟨⟨g2, n2, o2, x2⟩, e2, k⟩ := bind_eq_ok k
  obtain ⟨⟨g3, n3, o3, x3⟩, e3, k⟩ := bind_eq_ok k
  obtain ⟨⟨g4, n4, o4, x4⟩, e4, k⟩ := bind_eq_ok k
  obtain ⟨⟨g5, n5, o5, x5⟩, e5, k⟩ := bind_eq_ok k
  obtain ⟨⟨g6, n6, o6, x6⟩, e6, k⟩ := bind_eq_ok k
  obtain ⟨⟨g7, n7, o7, x7⟩, e7, k⟩ := bind_eq_ok k
  obtain ⟨⟨g8, n8, o8, x8⟩, e8, k⟩ := bind_eq_ok k
  obtain ⟨⟨g9, n9, o9, x9⟩, e9, k⟩ := bind_eq_ok k
  obtain ⟨b3, hb3, k⟩ := bind_eq_ok k
  obtain ⟨b4, -, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Bool.and_eq_true] at k
  rw [k.1] at hb3
  simp only [tailEdges, gChain, ghost_edge_gEdge e1, ghost_edge_gEdge e2, ghost_edge_gEdge e3,
    ghost_edge_gEdge e4, ghost_edge_gEdge e5, ghost_edge_gEdge e6, ghost_edge_gEdge e7,
    ghost_edge_gEdge e8, ghost_edge_gEdge e9, bind_ok, Result.ok.injEq] at hq
  subst hq
  exact (ghosts_alike_iff _ _ 39#u8).1 hb3

/-- The lead-in's edges, `-7` to `5`, OAM giving `ys`, the runs `rs`
(`lead_in_dma`'s). -/
def leadEdges (ys : LeadYs) (rs : Bool × Bool × Bool) : List (I32 × U8 × Bool) :=
  [((-7)#i32, ys.y39, rs.1), ((-6)#i32, ys.y0, rs.1), ((-5)#i32, ys.y0, rs.1),
    ((-4)#i32, ys.y0, rs.1), ((-3)#i32, ys.y0, rs.2.1), ((-2)#i32, ys.y1, rs.2.1),
    ((-1)#i32, ys.y1, rs.2.1), (0#i32, ys.y1, rs.2.1), (1#i32, ys.y1, rs.2.1),
    (2#i32, ys.y2, rs.2.1), (3#i32, ys.y2, rs.2.1), (4#i32, ys.y2, rs.2.1),
    (5#i32, ys.y2, rs.2.2)]

/-- What `netlist_scan_ghosts_lead_in_dma` proves, on the track: from the
line's end, the store at `-8` and both ghosts all the X OAM's first odd
latch holds, the lead-in leaves them alike on sprites 0 to 2, ceres having
read 0 (hidden by the first run) and 1 and 2 (by the second). -/
-- @assumes scan-ghosts-lead-in-dma-agree
theorem ghosts_lead_in (kL : KaniGhostsLeadIn) {count ns held o0 xs0 oamX line n0 q}
    (ys : LeadYs) (rs : Bool × Bool × Bool) (hc : count ≤ ceres_netlist.oam_scan.SLOTS)
    (hl : line.ly < 144#u8) (hn : net_at_line_end count ns ⟨held, held⟩ = ok n0)
    (hs : store_at_dma n0 o0 xs0 (Std.Array.repeat 40#usize o0.first) (-8)#i32 rs.1 = ok true)
    (hq : gChain line oamX (n0, o0, Std.Array.repeat 40#usize o0.first) (leadEdges ys rs) = ok q) :
    ∃ gc1 gc2 gc3, ceres_ghost_read (Std.Array.repeat 40#usize o0.first) 0#u8 rs.1 oamX = ok gc1 ∧
      ceres_ghost_read gc1 1#u8 rs.2.1 oamX = ok gc2 ∧
      ceres_ghost_read gc2 2#u8 rs.2.1 oamX = ok gc3 ∧ GhostsAlike q.2.2 gc3 2 := by
  obtain ⟨r0, r1, r2⟩ := rs
  have k := kL count ns held o0 xs0 oamX line ys (r0, r1, r2)
  unfold ghosts_lead_in_agree at k
  have hcond : (decide (count ≤ ceres_netlist.oam_scan.SLOTS) && decide (line.ly < 144#u8)) =
      true := by
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨hc, hl⟩
  simp only at hs
  simp only [hn, bind_ok] at k
  simp only [Aeneas.Std.uncurry_apply_pair] at k
  rw [hs] at k
  simp only [bind_ok, Bool.and_true, hcond, ↓reduceIte] at k
  obtain ⟨⟨g1, n1, o1, x1⟩, e1, k⟩ := bind_eq_ok k
  obtain ⟨⟨g2, n2, o2, x2⟩, e2, k⟩ := bind_eq_ok k
  obtain ⟨⟨g3, n3, o3, x3⟩, e3, k⟩ := bind_eq_ok k
  obtain ⟨⟨g4, n4, o4, x4⟩, e4, k⟩ := bind_eq_ok k
  obtain ⟨⟨g5, n5, o5, x5⟩, e5, k⟩ := bind_eq_ok k
  obtain ⟨⟨g6, n6, o6, x6⟩, e6, k⟩ := bind_eq_ok k
  obtain ⟨⟨g7, n7, o7, x7⟩, e7, k⟩ := bind_eq_ok k
  obtain ⟨⟨g8, n8, o8, x8⟩, e8, k⟩ := bind_eq_ok k
  obtain ⟨⟨g9, n9, o9, x9⟩, e9, k⟩ := bind_eq_ok k
  obtain ⟨⟨g10, n10, o10, x10⟩, e10, k⟩ := bind_eq_ok k
  obtain ⟨⟨g11, n11, o11, x11⟩, e11, k⟩ := bind_eq_ok k
  obtain ⟨⟨g12, n12, o12, x12⟩, e12, k⟩ := bind_eq_ok k
  obtain ⟨⟨g13, n13, o13, x13⟩, e13, k⟩ := bind_eq_ok k
  obtain ⟨c1, hc1, k⟩ := bind_eq_ok k
  obtain ⟨c2, hc2, k⟩ := bind_eq_ok k
  obtain ⟨c3, hc3, k⟩ := bind_eq_ok k
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  obtain ⟨b2, -, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Bool.and_eq_true] at k
  rw [k.1] at hb1
  refine ⟨c1, c2, c3, hc1, hc2, hc3, ?_⟩
  simp only [leadEdges, gChain, ghost_edge_gEdge e1, ghost_edge_gEdge e2, ghost_edge_gEdge e3,
    ghost_edge_gEdge e4, ghost_edge_gEdge e5, ghost_edge_gEdge e6, ghost_edge_gEdge e7,
    ghost_edge_gEdge e8, ghost_edge_gEdge e9, ghost_edge_gEdge e10, ghost_edge_gEdge e11,
    ghost_edge_gEdge e12, ghost_edge_gEdge e13, bind_ok, Result.ok.injEq] at hq
  subst hq
  exact (ghosts_alike_iff _ _ 2#u8).1 hb1

/-! ### The track's netlist and ceres's reads -/

/-- The netlist's scan over a list of edges beside the DMA. -/
def netChain (line : Line) : NetSide → List (I32 × U8 × Bool) → Result NetSide
  | n, [] => ok n
  | n, e :: es => do let n' ← net_edge_dma n e.1 line e.2.1 e.2.2; netChain line n' es

/-- The track's flip-flops are the netlist's scan. -/
theorem gChain_net {line oamX q es q'} (h : gChain line oamX q es = ok q') :
    netChain line q.1 es = ok q'.1 := by
  induction es generalizing q with
  | nil => simp only [gChain, Result.ok.injEq] at h; subst h; rfl
  | cons e es ih =>
    simp only [gChain] at h
    obtain ⟨q1, h1, h⟩ := bind_eq_ok h
    have e1 : net_edge_dma q.1 e.1 line e.2.1 e.2.2 = ok q1.1 := by
      unfold gEdge at h1
      obtain ⟨n1, hn1, h1⟩ := bind_eq_ok h1
      obtain ⟨_, -, h1⟩ := bind_eq_ok h1
      obtain ⟨_, -, h1⟩ := bind_eq_ok h1
      obtain ⟨_, -, h1⟩ := bind_eq_ok h1
      obtain ⟨_, -, h1⟩ := bind_eq_ok h1
      rw [Result.ok.injEq] at h1
      subst h1
      exact hn1
    simp only [netChain, e1, bind_ok]
    exact ih h

/-- A window's four edges are `net_window_dma`'s. -/
theorem netChain_window {line n j y lo hi} {h0 h1 h2 h3 : I32} (hj : j.val ≤ 100)
    (hv0 : h0.val = 4 * (j.val : Int) - 2) (hv1 : h1.val = h0.val + 1)
    (hv2 : h2.val = h0.val + 2) (hv3 : h3.val = h0.val + 3) :
    netChain line n [(h0, y, lo), (h1, y, lo), (h2, y, lo), (h3, y, hi)] =
      net_window_dma n line j y lo hi := by
  have e := fun m => ceres_core.scan.edge2D_eq line m h1 h2 y y lo (by omega) (by omega)
  rw [ceres_core.scan.net_window_dma_split n line j y lo hi hj h0 h1 h3 hv0 hv1 hv3]
  simp [netChain, e]

/-- Ceres's read is of the sprite after the window's. -/
theorem related_dma_read {n c line j lo} (h : related_dma n c line j lo = ok true) :
    c.read = core.num.U8.wrapping_add j 1#u8 := by
  unfold related_dma at h
  split at h
  · obtain ⟨b, hb, h⟩ := bind_eq_ok h
    simp only [Result.ok.injEq, Bool.and_eq_true] at h
    rw [h.1] at hb
    unfold related_but_save at hb
    unbind hb [lift]
    obtain ⟨_, -, _, -, _, -, _, -, _, -, _, -, _, -, _, -, -, -, -, -, -, -, -, -, hb, -⟩ := hb
    simpa using hb
  · unfold related at h
    unbind h [lift]
    obtain ⟨_, -, _, -, _, -, _, -, _, -, _, -, _, -, _, -, _, -, -, -, -, -, -, -, -, -, h, -⟩ := h
    simpa using h

/-- Ceres's read moves to the next sprite. -/
theorem read_dma_read {c line y hid c'} (h : ceres_read_dma c line y hid = ok c')
    (hr : c.read.val < 255) : c'.read.val = c.read.val + 1 := by
  unfold ceres_read_dma at h
  obtain ⟨r, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨⟨seen, _⟩, ol⟩, -, h⟩ := bind_eq_ok h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨a, i⟩, -, h⟩ := bind_eq_ok h
  obtain ⟨i1, hi1, h⟩ := bind_eq_ok h
  rw [Result.ok.injEq] at h
  subst h
  have := U8.add_spec (x := c.read) (y := 1#u8) (by scalar_tac)
  rw [hi1] at this
  simpa using this

theorem netChain_append (line : Line) (n : NetSide) (es fs) :
    netChain line n (es ++ fs) = (do let n' ← netChain line n es; netChain line n' fs) := by
  induction es generalizing n with
  | nil => simp [netChain]
  | cons e es ih =>
    simp only [List.cons_append, netChain]
    cases net_edge_dma n e.1 line e.2.1 e.2.2 <;> simp [ih]

/-! ### The lead-in's edges a dot at a time -/

open ceres_core.scan

/-- The second edge of the lead-in's dot `k`. -/
def leadH1 : Nat → I32
  | 0 => (-6)#i32
  | 1 => (-4)#i32
  | 2 => (-2)#i32
  | 3 => 0#i32
  | 4 => 2#i32
  | _ => 4#i32

theorem leadH1_val (k : Nat) (hk : k < 6) : (leadH1 k).val = (leadH k).val + 1 := by
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [leadH1, leadH]

/-- The lead-in's dot `k`'s two edges. -/
def leadDot (ys : LeadYs) (rs : LeadRuns) (k : Nat) : List (I32 × U8 × Bool) :=
  [(leadH k, (leadYs ys k).1, leadRun rs k), (leadH1 k, (leadYs ys k).2, leadRun rs k)]

/-- The lead-in's first `k` dots' edges. -/
def leadSoFar (ys : LeadYs) (rs : LeadRuns) (k : Nat) : List (I32 × U8 × Bool) :=
  (List.range k).flatMap (leadDot ys rs)

theorem leadSoFar_succ (ys : LeadYs) (rs : LeadRuns) (k : Nat) :
    leadSoFar ys rs (k + 1) = leadSoFar ys rs k ++ leadDot ys rs k := by
  simp [leadSoFar, List.range_succ, List.flatMap_append]

/-- The claim's lead-in is its six dots and the edge `5`. -/
theorem leadEdges_eq (ys : LeadYs) (rs : LeadRuns) :
    leadEdges ys rs = leadSoFar ys rs 6 ++ [(5#i32, ys.y2, rs.2.2)] := by
  simp [leadEdges, leadSoFar, leadDot, List.range_succ, leadH, leadH1, leadYs, leadRun]

/-- The Ys and runs a dot brings leave the dots before it as they were. -/
theorem leadSoFar_next {k : Nat} (hk : k < 6) (ys : LeadYs) (rs : LeadRuns) (p : ScanIn)
    (i : ScanInD) : leadSoFar (ysNext k ys p) (runsNext k rs i) k = leadSoFar ys rs k := by
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ =>
    simp [leadSoFar, leadDot, List.range_succ, ysNext, runsNext, leadYs, leadRun]

/-- The netlist's lead-in is its edges'. -/
theorem leadNetD_chain (line : Line) (n0 : NetSide) (ys : LeadYs) (rs : LeadRuns) :
    ∀ k, k ≤ 6 → leadNetD line n0 ys rs k = netChain line n0 (leadSoFar ys rs k)
  | 0, _ => by simp [leadNetD, leadSoFar, netChain]
  | k + 1, hk => by
    rw [leadNetD, leadNetD_chain line n0 ys rs k (by omega), leadSoFar_succ, netChain_append]
    have e := fun m => edge2D_eq line m (leadH k) (leadH1 k) (leadYs ys k).1 (leadYs ys k).2
      (leadRun rs k) (leadH1_val k (by omega)) (by rw [leadH_val k (by omega)]; omega)
    simp [e, leadDot, netChain]

/-- Ceres's ghost over the lead-in's first `k` dots, from `g0`: its reads
of sprites 0 and 1, in dots 2 and 4, hidden by the run of the dot before. -/
def leadGC (oamX g0 : Std.Array U8 40#usize) (rs : LeadRuns) : Nat → Result (Std.Array U8 40#usize)
  | 0 | 1 | 2 => ok g0
  | 3 | 4 => ceres_ghost_read g0 0#u8 rs.1 oamX
  | _ => do let g ← ceres_ghost_read g0 0#u8 rs.1 oamX; ceres_ghost_read g 1#u8 rs.2.1 oamX

theorem leadGC_next {k : Nat} (hk : k < 6) (oamX g0 : Std.Array U8 40#usize) (rs : LeadRuns)
    (i : ScanInD) : leadGC oamX g0 (runsNext k rs i) k = leadGC oamX g0 rs k := by
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [leadGC, runsNext]

/-- Where the lead-in's dots read. -/
theorem reads_leadH {k : Nat} (hk : k < 6) : reads (leadH k) = decide (k = 2 ∨ k = 4) := by
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [reads, leadH]

/-- The sprite ceres reads next over the lead-in. -/
theorem leadCerD_read {line held c0 ys rs k c} (hce : ceres_at_line_end held = ok c0)
    (hk : k ≤ 6) (hc : leadCerD line c0 ys rs k = ok c) :
    c.read.val = if k ≤ 2 then 0 else if k ≤ 4 then 1 else 2 := by
  have h0 : c0.read.val = 0 := by
    simp only [ceres_at_line_end, Result.ok.injEq] at hce; subst hce; rfl
  match k, hk with
  | 0, _ | 1, _ | 2, _ =>
    simp only [leadCerD, Result.ok.injEq] at hc; subst hc; simpa using h0
  | 3, _ | 4, _ =>
    simp only [leadCerD] at hc
    have := read_dma_read hc (by omega)
    simp; omega
  | 5, _ | 6, _ =>
    simp only [leadCerD] at hc
    obtain ⟨c1, hc1, hc⟩ := bind_eq_ok hc
    have e1 := read_dma_read hc1 (by omega)
    have e2 := read_dma_read hc (by omega)
    simp; omega

end ceres_core.rest
