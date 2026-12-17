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
open ceres_core.ppu.display.background.relation.rest
open ceres_core.ppu.display.background.relation.pipeline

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

/-- The track's edge moves the scan as the netlist's. -/
theorem gEdge_net {line oamX q h y r q'} (h1 : gEdge line oamX q h y r = ok q') :
    net_edge_dma q.1 h line y r = ok q'.1 := by
  unfold gEdge at h1
  obtain ⟨n1, hn1, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  obtain ⟨_, -, h1⟩ := bind_eq_ok h1
  rw [Result.ok.injEq] at h1
  subst h1
  exact hn1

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

/-! ### Both ghosts through the scan's dots -/

/-- The netlist's state in the scan beside the DMA with its store and its
ghost (`lineStoreD`'s). -/
abbrev NetG := (((NetSide × I32) × NetPipeline) × NetOamLatches) × Std.Array U8 40#usize

/-- Ceres's model in the scan with its ghost. -/
abbrev CerG := (CeresSide × I32) × Std.Array U8 40#usize

/-- The netlist's track: its scan, OAM's odd latches, its ghost. -/
def trk (s : NetG) : NetSide × NetOamLatches × Std.Array U8 40#usize := (s.1.1.1.1, s.1.2, s.2)

/-- Ceres's dot beside the DMA with its ghost: where it reads, the sprite
it reads takes the X its latches take (`glue::scan::ghost_dot`). -/
def cerGD (line : Line) (oamX : Std.Array U8 40#usize) (t : CerG) (i : ScanInD) :
    Result (Unit × CerG) := do
  let g ← if reads t.1.2 then ceres_ghost_read t.2 t.1.1.read i.2.2.2 oamX else ok t.2
  let r ← cerScanD line t.1 i
  ok ((), (r.2, g))

theorem cerGD_eq {line oamX c h gc i c' b} (hc : cerScanD line (c, h) i = ok ((), (c', b))) :
    cerGD line oamX ((c, h), gc) i = (do
      let g ← if reads h then ceres_ghost_read gc c.read i.2.2.2 oamX else ok gc
      ok ((), ((c', b), g))) := by
  simp [cerGD, hc]

/-- Both ghosts at the line's start: all the X OAM's first odd latch
holds. -/
def rep (o : NetOamLatches) : Std.Array U8 40#usize := Std.Array.repeat 40#usize o.first

/-- The lead-in after `k` dots with both ghosts: from the line's end, the
store at `-8` with the ghost `rep`, the track its edges on, ceres's ghost
its reads on. -/
def GLead (line : Line) (oamX : Std.Array U8 40#usize) (k : Nat) (ys : LeadYs) (rs : LeadRuns)
    (c : CeresSide) (q : NetSide × NetOamLatches × Std.Array U8 40#usize)
    (gc : Std.Array U8 40#usize) : Prop :=
  ∃ count ns held n0 c0 o0 xs0, count ≤ ceres_netlist.oam_scan.SLOTS ∧ line.ly < 144#u8 ∧
    net_at_line_end count ns ⟨held, held⟩ = ok n0 ∧ ceres_at_line_end held = ok c0 ∧
    leadCerD line c0 ys rs k = ok c ∧ store_at_dma n0 o0 xs0 (rep o0) (-8)#i32 rs.1 = ok true ∧
    gChain line oamX (n0, o0, rep o0) (leadSoFar ys rs k) = ok q ∧
    leadGC oamX (rep o0) rs k = ok gc

theorem gLead_leadWD {line oamX k ys rs c q gc} (hk : k ≤ 6) (hg : GLead line oamX k ys rs c q gc) :
    LeadWD line k q.1 c ys rs := by
  obtain ⟨count, ns, held, n0, c0, o0, xs0, hc, hl, hn, hce, hC, -, hq, -⟩ := hg
  exact ⟨count, ns, held, n0, c0, hc, hl, hn, hce,
    by rw [leadNetD_chain line n0 ys rs k hk]; exact gChain_net hq, hC⟩

/-- At the line's end (`-8`) the store does not depend on the DMA's run:
no A edge, and the latches' terms start at `-3`. -/
theorem store_at_dma_m8_run (n : NetSide) (o : NetOamLatches) (xs : Std.Array U8 10#usize)
    (gx : Std.Array U8 40#usize) (r r' : Bool) :
    store_at_dma n o xs gx (-8)#i32 r = store_at_dma n o xs gx (-8)#i32 r' := by
  unfold store_at_dma; simp (config := {decide := true}) [store_at_dma_loop]

theorem storeAtD_m8_run {gx : Std.Array U8 40#usize} {r r' : Bool} {s : NetSide × I32}
    {p : NetPipeline} {o : NetOamLatches} (hs : s.2.val = -7) (h : StoreAtD gx r s p o) :
    StoreAtD gx r' s p o := by
  obtain ⟨hp, hv, hst⟩ := h
  have hp8 : hp = (-8)#i32 := IScalar.eq_of_val_eq (hv.trans (by rw [hs]; rfl))
  subst hp8
  refine ⟨(-8)#i32, hv, ?_⟩
  rw [← store_at_dma_m8_run s.1 o p.xs gx r r']
  exact hst

/-- After no dots, the lead-in's first run is any. -/
theorem gLead_zero_run {line oamX ys rs c q gc} (r : Bool)
    (h : GLead line oamX 0 ys rs c q gc) : GLead line oamX 0 ys (r, rs.2) c q gc := by
  obtain ⟨count, ns, held, n0, c0, o0, xs0, hc, hl, hn, hce, hC, hS, hq, hgc⟩ := h
  have hcd : leadCerD line c0 ys (r, rs.2) 0 = leadCerD line c0 ys rs 0 := rfl
  have hsf : leadSoFar ys (r, rs.2) 0 = leadSoFar ys rs 0 := rfl
  have hgc' : leadGC oamX (rep o0) (r, rs.2) 0 = leadGC oamX (rep o0) rs 0 := rfl
  refine ⟨count, ns, held, n0, c0, o0, xs0, hc, hl, hn, hce, ?_, ?_, ?_, ?_⟩
  · rw [hcd]; exact hC
  · rw [store_at_dma_m8_run n0 o0 xs0 (rep o0) rs.1 r] at hS
    exact hS
  · rw [hsf]; exact hq
  · rw [hgc']; exact hgc

/-- A window's anchor with both ghosts: the store at its edge before, the
ghosts alike on the sprites read, and the pair related as `AnchorD` has
it (up to 39). -/
def AnchorG (line : Line) (j : U8) (n0 : NetSide) (o0 : NetOamLatches)
    (g0 : Std.Array U8 40#usize) (c : CeresSide) (gc : Std.Array U8 40#usize) (y : U8)
    (lo : Bool) : Prop :=
  (∃ (xs0 : Std.Array U8 10#usize) (hm : I32), hm.val = 4 * (j.val : Int) - 3 ∧ store_at_dma n0 o0 xs0 g0 hm lo = ok true) ∧
    GhostsAlike g0 gc j.val ∧
    ((2 ≤ j.val ∧ j.val ≤ 38 ∧ related_dma n0 c line j lo = ok true) ∨
      (j = 39#u8 ∧ related_dma n0 c line j lo = ok true ∧ y = c.latches.y))

theorem anchorG_anchorD {line j n0 o0 g0 c gc y lo} (ha : AnchorG line j n0 o0 g0 c gc y lo) :
    AnchorD line j n0 c y lo := by
  rcases ha.2.2 with ⟨h2, h38, hr⟩ | ⟨rfl, hr, hy⟩
  · exact Or.inl ⟨h2, h38, hr⟩
  · exact Or.inr (Or.inl ⟨rfl, hr, hy⟩)

/-- A window's first `k` edges. -/
def winEdges (h0 h1 h2 : I32) (y : U8) (lo : Bool) (k : Nat) : List (I32 × U8 × Bool) :=
  ([(h0, y, lo), (h1, y, lo), (h2, y, lo)]).take k

/-- Window `j` with both ghosts, `k` of its edges run (1 or 3): from its
anchor (window 40's, window 39's), the track the edges on, ceres's ghost
as at the anchor. -/
def GWin (line : Line) (oamX : Std.Array U8 40#usize) (j : U8) (k : Nat)
    (q : NetSide × NetOamLatches × Std.Array U8 40#usize) (c : CeresSide)
    (gc : Std.Array U8 40#usize) (y : U8) (lo : Bool) : Prop :=
  (j.val ≤ 39 ∧ ∃ (n0 : NetSide) (o0 : NetOamLatches) (g0 : Std.Array U8 40#usize)
    (h0 h1 h2 : I32), AnchorG line j n0 o0 g0 c gc y lo ∧
    h0.val = 4 * (j.val : Int) - 2 ∧ h1.val = 4 * (j.val : Int) - 1 ∧
    h2.val = 4 * (j.val : Int) ∧ gChain line oamX (n0, o0, g0) (winEdges h0 h1 h2 y lo k) = ok q) ∨
  (j = 40#u8 ∧ ∃ n0 o0 g0 l39, AnchorG line 39#u8 n0 o0 g0 c gc y l39 ∧
    gChain line oamX (n0, o0, g0) ((tailEdges y l39 lo).take (4 + k)) = ok q)

theorem tailEdges_split (y : U8) (lo hi : Bool) (k : Nat) :
    (tailEdges y lo hi).take (4 + k) =
      [(154#i32, y, lo), (155#i32, y, lo), (156#i32, y, lo), (157#i32, y, hi)] ++
        ([(158#i32, y, hi), (159#i32, y, hi), (160#i32, y, hi), (161#i32, y, hi),
          (162#i32, y, hi)]).take k := by
  match k with
  | 0 | 1 | 2 | 3 | 4 => simp [tailEdges]
  | k + 5 => simp [tailEdges, List.take_of_length_le]

/-- Window 40's anchor: window 39 run from its own. -/
theorem anchor40 {line oamX m o0 g0 c gc y l39 lo q} {es : List (I32 × U8 × Bool)}
    (ha : AnchorG line 39#u8 m o0 g0 c gc y l39)
    (hq : gChain line oamX (m, o0, g0)
      ([(154#i32, y, l39), (155#i32, y, l39), (156#i32, y, l39), (157#i32, y, lo)] ++ es) = ok q) :
    ∃ n0, AnchorD line 40#u8 n0 c y lo ∧ netChain line n0 es = ok q.1 := by
  have hn := gChain_net hq
  rw [netChain_append] at hn
  obtain ⟨n0, h4, hn⟩ := bind_eq_ok hn
  rw [netChain_window (j := 39#u8) (by simp) (by simp) (by simp) (by simp) (by simp)] at h4
  obtain ⟨-, -, hr⟩ := ha
  rcases hr with ⟨-, h38, -⟩ | ⟨-, hr, hy⟩
  · simp at h38
  · exact ⟨n0, Or.inr (Or.inr ⟨rfl, hy, m, l39, hr, h4⟩), hn⟩

theorem gWin_mid1 {line oamX j q c gc y lo} (hw : GWin line oamX j 1 q c gc y lo) :
    Mid1D line j q.1 c y lo := by
  rcases hw with ⟨-, n0, o0, g0, h0, h1, h2, ha, hv0, -, -, hq⟩ | ⟨rfl, n0, o0, g0, l39, ha, hq⟩
  · have hn := gChain_net hq
    simp only [winEdges, List.take, netChain] at hn
    obtain ⟨n1, hn1, hn⟩ := bind_eq_ok hn
    rw [Result.ok.injEq] at hn
    subst hn
    exact ⟨n0, h0, anchorG_anchorD ha, hv0, hn1⟩
  · rw [tailEdges_split] at hq
    obtain ⟨n0', ha', hn⟩ := anchor40 ha hq
    simp only [List.take, netChain] at hn
    obtain ⟨n1, hn1, hn⟩ := bind_eq_ok hn
    rw [Result.ok.injEq] at hn
    subst hn
    exact ⟨n0', 158#i32, ha', by simp, hn1⟩

theorem gWin_mid3 {line oamX j q c gc y lo} (hw : GWin line oamX j 3 q c gc y lo) :
    Mid3D line j q.1 c y lo := by
  rcases hw with ⟨hj, n0, o0, g0, h0, h1, h2, ha, hv0, hv1, hv2, hq⟩ |
      ⟨rfl, n0, o0, g0, l39, ha, hq⟩
  · have hn := gChain_net hq
    have e := fun m => edge2D_eq line m h1 h2 y y lo (by omega) (by omega)
    simp only [winEdges, List.take, netChain] at hn
    obtain ⟨n1, hn1, hn⟩ := bind_eq_ok hn
    obtain ⟨n2, hn2, hn⟩ := bind_eq_ok hn
    obtain ⟨n3, hn3, hn⟩ := bind_eq_ok hn
    rw [Result.ok.injEq] at hn
    subst hn
    exact ⟨n0, h0, h1, anchorG_anchorD ha, hv0, hv1, by simp [e, hn1, hn2, hn3]⟩
  · rw [tailEdges_split] at hq
    obtain ⟨n0', ha', hn⟩ := anchor40 ha hq
    have e := fun m => edge2D_eq line m 159#i32 160#i32 y y lo (by simp) (by simp)
    simp only [List.take, netChain] at hn
    obtain ⟨n1, hn1, hn⟩ := bind_eq_ok hn
    obtain ⟨n2, hn2, hn⟩ := bind_eq_ok hn
    obtain ⟨n3, hn3, hn⟩ := bind_eq_ok hn
    rw [Result.ok.injEq] at hn
    subst hn
    exact ⟨n0', 158#i32, 159#i32, ha', by simp, by simp, by simp [e, hn1, hn2, hn3]⟩

/-- The scan's pairs between its dots beside the DMA with the store and
both ghosts: the scan's flags, the pipeline and the store as the store's
dot takes them (the store's run the dot before's), and the scan's place
with both ghosts (`GLead`, `GWin`). -/
def GRel (line : Line) (oamX : Std.Array U8 40#usize) (s : NetG) (t : CerG) : Prop :=
  s.1.1.1.2 = t.1.2 ∧ line.ly < 144#u8 ∧ FlagsAt s.1.1.1 ∧ PipeAt (s.1.1.2, s.1.1.1.2) ∧
    ((∃ (k : Nat) (ys : LeadYs) (rs : LeadRuns), k ≤ 6 ∧ s.1.1.1.2.val = 2 * (k : Int) - 7 ∧
        GLead line oamX k ys rs t.1.1 (trk s) t.2 ∧
        StoreAtD s.2 (leadRun rs (k - 1)) s.1.1.1 s.1.1.2 s.1.2) ∨
      (∃ (j : U8) (y : U8) (lo : Bool), s.1.1.1.2.val = 4 * (j.val : Int) - 1 ∧
        GWin line oamX j 1 (trk s) t.1.1 t.2 y lo ∧ StoreAtD s.2 lo s.1.1.1 s.1.1.2 s.1.2) ∨
      (∃ (j : U8) (y : U8) (lo : Bool), s.1.1.1.2.val = 4 * (j.val : Int) + 1 ∧
        GWin line oamX j 3 (trk s) t.1.1 t.2 y lo ∧ StoreAtD s.2 lo s.1.1.1 s.1.1.2 s.1.2))

theorem gRel_scanRel {line oamX s t} (hg : GRel line oamX s t) : ScanRelD line s.1.1.1 t.1 := by
  obtain ⟨hh, -, -, -, hr⟩ := hg
  refine ⟨hh, ?_⟩
  rcases hr with ⟨k, ys, rs, hk, hv, hl, -⟩ | ⟨j, y, lo, hv, hw, -⟩ | ⟨j, y, lo, hv, hw, -⟩
  · exact Or.inl ⟨k, ys, rs, hk, hv, gLead_leadWD hk hl⟩
  · exact Or.inr (Or.inl ⟨j, y, lo, hv, gWin_mid1 hw⟩)
  · exact Or.inr (Or.inr ⟨j, y, lo, hv, gWin_mid3 hw⟩)

/-- A window's first edge run, the next two: its first three. -/
theorem gWin_next {line oamX j q c gc y lo q1 q'} {h a : I32}
    (hw : GWin line oamX j 1 q c gc y lo) (hh : h.val = 4 * (j.val : Int) - 1)
    (ha : a.val = h.val + 1) (he1 : gEdge line oamX q h y lo = ok q1)
    (he2 : gEdge line oamX q1 a y lo = ok q') : GWin line oamX j 3 q' c gc y lo := by
  rcases hw with ⟨hj, n0, o0, g0, h0, h1, h2, han, hv0, hv1, hv2, hq⟩ |
      ⟨rfl, n0, o0, g0, l39, han, hq⟩
  · have e1 : h1 = h := IScalar.eq_of_val_eq (by omega)
    have e2 : h2 = a := IScalar.eq_of_val_eq (by omega)
    subst e1 e2
    refine Or.inl ⟨hj, n0, o0, g0, h0, h1, h2, han, hv0, hv1, hv2, ?_⟩
    have : winEdges h0 h1 h2 y lo 3 = winEdges h0 h1 h2 y lo 1 ++ [(h1, y, lo), (h2, y, lo)] := rfl
    rw [this, gChain_append, hq, bind_ok]
    simp [gChain, he1, he2]
  · have e1 : h = 159#i32 := IScalar.eq_of_val_eq (by simp at hh ⊢; omega)
    have e2 : a = 160#i32 := IScalar.eq_of_val_eq (by simp at hh ⊢; omega)
    subst e1 e2
    refine Or.inr ⟨rfl, n0, o0, g0, l39, han, ?_⟩
    have : (tailEdges y l39 lo).take (4 + 3) =
        (tailEdges y l39 lo).take (4 + 1) ++ [(159#i32, y, lo), (160#i32, y, lo)] := by
      simp [tailEdges]
    rw [this, gChain_append, hq, bind_ok]
    simp [gChain, he1, he2]

theorem gWin_range {line oamX j k q c gc y lo} (hw : GWin line oamX j k q c gc y lo) :
    2 ≤ j.val ∧ j.val ≤ 40 := by
  rcases hw with ⟨hj, _, _, _, _, _, _, ha, -⟩ | ⟨rfl, -⟩
  · have := anchorD_range (anchorG_anchorD ha); omega
  · simp

/-- `GRel` with more known of its place: `L` of the lead-in's Ys and runs,
`W` of the window, its Y and its run. The dot's steps say with it which
place they leave. -/
def GRelP (L : LeadYs → LeadRuns → Prop) (W : U8 → U8 → Bool → Prop) (line : Line)
    (oamX : Std.Array U8 40#usize) (s : NetG) (t : CerG) : Prop :=
  s.1.1.1.2 = t.1.2 ∧ line.ly < 144#u8 ∧ FlagsAt s.1.1.1 ∧ PipeAt (s.1.1.2, s.1.1.1.2) ∧
    ((∃ (k : Nat) (ys : LeadYs) (rs : LeadRuns), k ≤ 6 ∧ s.1.1.1.2.val = 2 * (k : Int) - 7 ∧
        L ys rs ∧ GLead line oamX k ys rs t.1.1 (trk s) t.2 ∧
        StoreAtD s.2 (leadRun rs (k - 1)) s.1.1.1 s.1.1.2 s.1.2) ∨
      (∃ (j : U8) (y : U8) (lo : Bool), s.1.1.1.2.val = 4 * (j.val : Int) - 1 ∧ W j y lo ∧
        GWin line oamX j 1 (trk s) t.1.1 t.2 y lo ∧ StoreAtD s.2 lo s.1.1.1 s.1.1.2 s.1.2) ∨
      (∃ (j : U8) (y : U8) (lo : Bool), s.1.1.1.2.val = 4 * (j.val : Int) + 1 ∧ W j y lo ∧
        GWin line oamX j 3 (trk s) t.1.1 t.2 y lo ∧ StoreAtD s.2 lo s.1.1.1 s.1.1.2 s.1.2))

theorem GRelP.rel {L W line oamX s t} (h : GRelP L W line oamX s t) : GRel line oamX s t := by
  obtain ⟨h1, h2, h3, h4, hr⟩ := h
  refine ⟨h1, h2, h3, h4, ?_⟩
  rcases hr with ⟨k, ys, rs, hk, hv, -, hl, hs⟩ | ⟨j, y, lo, hv, -, hw, hs⟩ |
    ⟨j, y, lo, hv, -, hw, hs⟩
  · exact Or.inl ⟨k, ys, rs, hk, hv, hl, hs⟩
  · exact Or.inr (Or.inl ⟨j, y, lo, hv, hw, hs⟩)
  · exact Or.inr (Or.inr ⟨j, y, lo, hv, hw, hs⟩)

/-- A window's middle dot with both ghosts: ceres reads nothing; the track
runs the window's next two edges. -/
-- @assumes scan-step-dma-agrees
-- @assumes scan-tail-dma-agrees
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem gmid1_step (kStep : KaniScanStepDma) (kTail : KaniScanTailDma) (k : KaniScanFlags)
    (kRest : KaniRestScan) (kX : KaniScanKeepsXs) (kS : KaniStoreEdgeDma) {line oamX}
    {s : NetG} {t : CerG} {j y lo} (hg : GRel line oamX s t)
    (hh : s.1.1.1.2.val = 4 * (j.val : Int) - 1) (hw : GWin line oamX j 1 (trk s) t.1.1 t.2 y lo)
    (hsa : StoreAtD s.2 lo s.1.1.1 s.1.1.2 s.1.2) (hid : Bool) (f : Free × Free) :
    ∃ s' t', lineStoreD line oamX s ((y, y, lo, hid), f) = ok ((), s') ∧
      cerGD line oamX t (y, y, lo, hid) = ok ((), t') ∧
      GRelP (fun _ _ => False) (fun j' y' lo' => j' = j ∧ y' = y ∧ lo' = lo) line oamX s' t' := by
  obtain ⟨⟨⟨⟨n, h⟩, p⟩, o⟩, g⟩ := s
  obtain ⟨⟨c, h'⟩, gc⟩ := t
  obtain ⟨hst, hly, hfl, hpa, -⟩ := hg
  simp only at hst hh hw hsa hfl hpa
  subst hst
  have hj := gWin_range hw
  obtain ⟨n', b, hn, hc, hb, -⟩ := mid1_dot_dma kStep kTail (gWin_mid1 hw) hh hid
  obtain ⟨p', o', g', hL, hfl', hpa', hsa', -, q1, he1, -, a, hav, he2⟩ :=
    line_store_dot_dma (oamX := oamX) (f := f) k kRest kX kS hfl hpa hsa (Or.inl rfl) hly
      (show -7 ≤ h.val by omega) (show h.val ≤ 161 by omega) hn
  have hrd : reads h = false := by simp [reads, hh]
  refine ⟨_, ((c, b), gc), hL, by rw [cerGD_eq hc, hrd]; simp, rfl, hly, hfl', hpa',
    Or.inr (Or.inr ⟨j, y, lo, by simp only; omega, ⟨rfl, rfl, rfl⟩, ?_, hsa'⟩)⟩
  exact gWin_next hw hh hav he1 he2

/-- A window's last dot with both ghosts, from window 2 to 38: its last
edge, ceres's read of the next sprite hidden by the window's run, the next
window's first edge; Kani's ghost claim leaves the ghosts alike on the
sprites read, anchoring the next window. -/
-- @assumes scan-step-dma-agrees
-- @assumes scan-tail-dma-agrees
-- @assumes scan-ghosts-dma-agree
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem gmid3_window_step (kStep : KaniScanStepDma) (kTail : KaniScanTailDma)
    (kG : KaniGhostsWindow) (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs)
    (kS : KaniStoreEdgeDma) {line oamX} {s : NetG} {t : CerG} {j y lo}
    (hst : s.1.1.1.2 = t.1.2) (hly : line.ly < 144#u8) (hfl : FlagsAt s.1.1.1)
    (hpa : PipeAt (s.1.1.2, s.1.1.1.2)) (hh : s.1.1.1.2.val = 4 * (j.val : Int) + 1)
    (hj38 : j.val ≤ 38) (hw : GWin line oamX j 3 (trk s) t.1.1 t.2 y lo)
    (hsa : StoreAtD s.2 lo s.1.1.1 s.1.1.2 s.1.2) (y2 : U8) (r : Bool)
    (hrun : lo = r ∨ j.val % 2 = 1) (hf : 38 ≤ j.val → y2 = tailY t.1.1 y lo) (f : Free × Free) :
    ∃ s' t', lineStoreD line oamX s ((y, y2, r, lo), f) = ok ((), s') ∧
      cerGD line oamX t (y, y2, r, lo) = ok ((), t') ∧
      GRelP (fun _ _ => False) (fun j' y' lo' => j'.val = j.val + 1 ∧ y' = y2 ∧ lo' = r)
        line oamX s' t' := by
  obtain ⟨⟨⟨⟨n, h⟩, p⟩, o⟩, g⟩ := s
  obtain ⟨⟨c, h'⟩, gc⟩ := t
  simp only at hst hh hw hsa hfl hpa hf
  subst hst
  have hj := gWin_range hw
  obtain ⟨n', c'', b, hn, hc, hb, -⟩ := mid3_dot_dma kStep kTail (gWin_mid3 hw) hh y2 r hrun hf
  rcases hw with ⟨-, n0, o0, g0, h0, h1, h2, ⟨⟨xs0, hm, hmv, hs0⟩, ha, hr⟩, hv0, hv1, hv2, hq⟩ |
      ⟨rfl, -⟩
  swap
  · simp at hj38
  have hr : related_dma n0 c line j lo = ok true := by
    rcases hr with ⟨-, -, hr⟩ | ⟨rfl, -⟩
    · exact hr
    · simp at hj38
  obtain ⟨n4, c', hw4, hc', hr'⟩ := window_ok_dma kStep y r hr hj.1 hj38 hrun
  have hrd : reads h = true := by simp [reads, hh]; omega
  have e'' : c'' = c' := by
    rw [cerScanD_eq line c h b _ (by omega) (by omega), hrd] at hc
    simp only [↓reduceIte, hc', bind_ok, Result.ok.injEq, Prod.mk.injEq] at hc
    exact hc.2.1.symm
  rw [e''] at hc
  have hrb : lo = r ∨ (h.val + 3) % 8 = 0 := by
    rcases hrun with e | e
    · exact Or.inl e
    · right; omega
  obtain ⟨p', o', g', hL, hfl', hpa', hsa', -, q1, he1, ⟨xs1, hs1⟩, a, hav, he2⟩ :=
    line_store_dot_dma (oamX := oamX) (f := f) k kRest kX kS hfl hpa hsa hrb hly
      (show -7 ≤ h.val by omega) (show h.val ≤ 161 by omega) hn
  simp only at he1 hs1 he2
  replace hav : a.val = h.val + 1 := hav
  have hq4 : gChain line oamX (n0, o0, g0) [(h0, y, lo), (h1, y, lo), (h2, y, lo), (h, y, r)] =
      ok q1 := by
    have : [(h0, y, lo), (h1, y, lo), (h2, y, lo), (h, y, r)] =
        winEdges h0 h1 h2 y lo 3 ++ [(h, y, r)] := rfl
    rw [this, gChain_append, hq, bind_ok]
    simp [trk, gChain, he1]
  obtain ⟨j1, gc', hj1, hgc, hal⟩ := ghosts_window kG hj.1 hj38 hrun hr hmv hs0 ha
    (by omega) (by omega) (by omega) (by omega) hq4
  have hj1v : j1.val = j.val + 1 := by
    have := U8.add_spec (x := j) (y := 1#u8) (by scalar_tac)
    rw [hj1] at this
    simpa using this
  have hread : c.read = j1 := by
    rw [related_dma_read hr]
    apply UScalar.eq_of_val_eq
    rw [core.num.U8.wrapping_add_val_eq, hj1v]
    simp only [show (1#u8 : U8).val = 1 from rfl]
    exact Nat.mod_eq_of_lt (by simp [U8.size, U8.numBits]; omega)
  have hn4 : n4 = q1.1 := by
    have h4 := gChain_net hq4
    rw [netChain_window (j := j) (by omega) hv0 (by omega) (by omega) (by omega), hw4,
      Result.ok.injEq] at h4
    exact h4
  subst hn4
  have hr1 := hr' j1 hj1v
  have hc1 : cerGD line oamX ((c, h), gc) (y, y2, r, lo) = ok ((), ((c', b), gc')) := by
    rw [cerGD_eq hc, hrd]
    simp [hread, hgc]
  obtain ⟨b1, hb1⟩ := i32_next a 1 (by constructor <;> omega) (by omega)
  obtain ⟨b2, hb2⟩ := i32_next a 2 (by constructor <;> omega) (by omega)
  refine ⟨_, _, hL, hc1, rfl, hly, hfl', hpa',
    Or.inr (Or.inl ⟨j1, y2, r, by simp only; omega, ⟨hj1v, rfl, rfl⟩, Or.inl ⟨by omega, q1.1, q1.2.1, q1.2.2, a,
      b1, b2, ⟨⟨xs1, h, by omega, hs1⟩, by rw [hj1v]; exact hal, ?_⟩, by omega, by omega,
      by omega, ?_⟩, hsa'⟩)⟩
  · by_cases h37 : j.val ≤ 37
    · exact Or.inl ⟨by omega, by omega, hr1⟩
    · have e39 : j1 = 39#u8 := UScalar.eq_of_val_eq (by simp; omega)
      subst e39
      refine Or.inr ⟨rfl, hr1, ?_⟩
      rw [hf (by omega), read_dma_latches hc']
      rfl
  · simp [winEdges, gChain, he2, trk]

/-- A tail anchor's Y is the one ceres's latches hold. -/
theorem anchor39_y {line n0 o0 g0 c gc y lo} (ha : AnchorG line 39#u8 n0 o0 g0 c gc y lo) :
    related_dma n0 c line 39#u8 lo = ok true ∧ y = c.latches.y := by
  rcases ha.2.2 with ⟨-, h38, -⟩ | ⟨-, hr, hy⟩
  · simp at h38
  · exact ⟨hr, hy⟩

/-- Window 39's last dot with both ghosts: no read; window 40's first
edge, its run the dot's. -/
-- @assumes scan-step-dma-agrees
-- @assumes scan-tail-dma-agrees
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem gmid3_39_step (kStep : KaniScanStepDma) (kTail : KaniScanTailDma) (k : KaniScanFlags)
    (kRest : KaniRestScan) (kX : KaniScanKeepsXs) (kS : KaniStoreEdgeDma) {line oamX}
    {s : NetG} {t : CerG} {y lo}
    (hst : s.1.1.1.2 = t.1.2) (hly : line.ly < 144#u8) (hfl : FlagsAt s.1.1.1)
    (hpa : PipeAt (s.1.1.2, s.1.1.1.2)) (hh : s.1.1.1.2.val = 4 * 39 + 1)
    (hw : GWin line oamX 39#u8 3 (trk s) t.1.1 t.2 y lo)
    (hsa : StoreAtD s.2 lo s.1.1.1 s.1.1.2 s.1.2) (y2 : U8) (r : Bool)
    (hf : y2 = tailY t.1.1 y lo) (f : Free × Free) :
    ∃ s' t', lineStoreD line oamX s ((y, y2, r, lo), f) = ok ((), s') ∧
      cerGD line oamX t (y, y2, r, lo) = ok ((), t') ∧
      GRelP (fun _ _ => False) (fun j' y' lo' => j' = 40#u8 ∧ y' = y ∧ lo' = r) line oamX s' t' := by
  obtain ⟨⟨⟨⟨n, h⟩, p⟩, o⟩, g⟩ := s
  obtain ⟨⟨c, h'⟩, gc⟩ := t
  simp only at hst hh hw hsa hfl hpa hf
  subst hst
  obtain ⟨n', c', b, hn, hc, hb, -⟩ :=
    mid3_dot_dma kStep kTail (h := h) (gWin_mid3 hw) (by simp; omega) y2 r (Or.inr (by simp))
      (fun _ => hf)
  simp at hb
  rcases hw with ⟨-, n0, o0, g0, h0, h1, h2, ha, hv0, hv1, hv2, hq⟩ | ⟨h40, -⟩
  swap
  · simp at h40
  have hy := (anchor39_y ha).2
  have ht : tailY c y lo = y := by rw [hy]; unfold tailY; split <;> rfl
  subst hf
  rw [ht] at hn hc ⊢
  have hrd : reads h = false := by simp [reads, hh]
  have ec : c' = c := by
    rw [cerScanD_eq line c h b _ (by omega) (by omega), hrd] at hc
    simp only [Bool.false_eq_true, ↓reduceIte, bind_ok, Result.ok.injEq, Prod.mk.injEq] at hc
    exact hc.2.1.symm
  rw [ec] at hc
  obtain ⟨p', o', g', hL, hfl', hpa', hsa', -, q1, he1, -, a, hav, he2⟩ :=
    line_store_dot_dma (oamX := oamX) (f := f) k kRest kX kS hfl hpa hsa (Or.inr (by simp; omega))
      hly (show -7 ≤ h.val by omega) (show h.val ≤ 161 by omega) hn
  simp only at he1 he2
  replace hav : a.val = h.val + 1 := hav
  have e0 : h0 = 154#i32 := IScalar.eq_of_val_eq (by simp at hv0 ⊢; omega)
  have e1 : h1 = 155#i32 := IScalar.eq_of_val_eq (by simp at hv1 ⊢; omega)
  have e2 : h2 = 156#i32 := IScalar.eq_of_val_eq (by simp at hv2 ⊢; omega)
  have e3 : h = 157#i32 := IScalar.eq_of_val_eq (by simp; omega)
  have e4 : a = 158#i32 := IScalar.eq_of_val_eq (by simp; omega)
  subst e0 e1 e2 e3 e4
  refine ⟨_, ((c, b), gc), hL, by rw [cerGD_eq hc, hrd]; simp, rfl, hly, hfl', hpa',
    Or.inr (Or.inl ⟨40#u8, y, r, by simp; omega, ⟨rfl, rfl, rfl⟩,
      Or.inr ⟨rfl, n0, o0, g0, lo, ha, ?_⟩, hsa'⟩)⟩
  have : (tailEdges y lo r).take (4 + 1) = winEdges 154#i32 155#i32 156#i32 y lo 3 ++
      [(157#i32, y, r), (158#i32, y, r)] := by simp [tailEdges, winEdges]
  rw [this, gChain_append, hq, bind_ok]
  simp [gChain, trk, he1, he2]

/-- The scan ended beside the DMA with both ghosts: the scan's end, the
store at its last edge, and the ghosts alike on all 40 sprites. -/
def GEnd (line : Line) (s : NetG) (t : CerG) : Prop :=
  ScanEndD line s.1.1.1 t.1 ∧ GhostsAlike s.2 t.2 39 ∧ FlagsAt s.1.1.1 ∧
    PipeAt (s.1.1.2, s.1.1.1.2) ∧ (∃ rb, StoreAtD s.2 rb s.1.1.1 s.1.1.2 s.1.2) ∧
    ∃ q, before_start s.1.1.2 = ok q ∧
      NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq s.1.1.2 q = ok true

/-- Window 40's last dot with both ghosts: the scan's last edge; Kani's
tail ghost claim leaves the ghosts alike on all 40 sprites. -/
-- @assumes scan-step-dma-agrees
-- @assumes scan-tail-dma-agrees
-- @assumes scan-ghosts-tail-dma-agree
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem gmid3_40_end (kStep : KaniScanStepDma) (kTail : KaniScanTailDma) (kT : KaniGhostsTail)
    (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs) (kS : KaniStoreEdgeDma)
    {line oamX} {s : NetG} {t : CerG} {y lo}
    (hst : s.1.1.1.2 = t.1.2) (hly : line.ly < 144#u8) (hfl : FlagsAt s.1.1.1)
    (hpa : PipeAt (s.1.1.2, s.1.1.1.2)) (hh : s.1.1.1.2.val = 4 * 40 + 1)
    (hw : GWin line oamX 40#u8 3 (trk s) t.1.1 t.2 y lo)
    (hsa : StoreAtD s.2 lo s.1.1.1 s.1.1.2 s.1.2) (y2 : U8)
    (hf : y2 = tailY t.1.1 y lo) (f : Free × Free) :
    ∃ s' t', lineStoreD line oamX s ((y, y2, lo, lo), f) = ok ((), s') ∧
      cerGD line oamX t (y, y2, lo, lo) = ok ((), t') ∧ GEnd line s' t' := by
  obtain ⟨⟨⟨⟨n, h⟩, p⟩, o⟩, g⟩ := s
  obtain ⟨⟨c, h'⟩, gc⟩ := t
  simp only at hst hh hw hsa hfl hpa hf
  subst hst
  obtain ⟨n', c', b, hn, hc, hb, hnext⟩ :=
    mid3_dot_dma kStep kTail (h := h) (gWin_mid3 hw) (by simp; omega) y2 lo (Or.inl rfl)
      (fun _ => hf)
  simp at hb
  rcases hw with ⟨h39, -⟩ | ⟨-, n0, o0, g0, l39, ha, hq⟩
  · simp at h39
  obtain ⟨hr, hy⟩ := anchor39_y ha
  have ht : tailY c y lo = y := by rw [hy]; unfold tailY; split <;> rfl
  subst hf
  rw [ht] at hn hc ⊢
  have hrd : reads h = false := by simp [reads, hh]
  have ec : c' = c := by
    rw [cerScanD_eq line c h b _ (by omega) (by omega), hrd] at hc
    simp only [Bool.false_eq_true, ↓reduceIte, bind_ok, Result.ok.injEq, Prod.mk.injEq] at hc
    exact hc.2.1.symm
  rw [ec] at hc hnext
  have hend : ScanEndD line (n', b) (c, b) := by
    rcases hnext with ⟨j', hj', _, _, ha', -⟩ | ⟨-, he⟩
    · have := anchorD_range ha'
      rw [hj'] at this
      simp at this
    · exact ⟨rfl, by omega, he⟩
  obtain ⟨p', o', g', hL, hfl', hpa', hsa', h163, q1, he1, -, a, hav, he2⟩ :=
    line_store_dot_dma (oamX := oamX) (f := f) (i := (y, y, lo, lo)) k kRest kX kS hfl hpa hsa
      (Or.inl rfl) hly (show -7 ≤ h.val by omega) (show h.val ≤ 161 by omega) hn
  simp only at he1 he2 h163
  replace hav : a.val = h.val + 1 := hav
  have e3 : h = 161#i32 := IScalar.eq_of_val_eq (by simp; omega)
  have e4 : a = 162#i32 := IScalar.eq_of_val_eq (by simp; omega)
  subst e3 e4
  obtain ⟨⟨xs0, hm, hmv, hs0⟩, hal, -⟩ := ha
  have e5 : hm = 153#i32 := IScalar.eq_of_val_eq (by simp at hmv ⊢; omega)
  subst e5
  have hq9 : gChain line oamX (n0, o0, g0) (tailEdges y l39 lo) = ok (n', o', g') := by
    have : tailEdges y l39 lo = (tailEdges y l39 lo).take (4 + 3) ++
        [(161#i32, y, lo), (162#i32, y, lo)] := by simp [tailEdges]
    rw [this, gChain_append, hq, bind_ok]
    simp [gChain, trk, he1, he2]
  have hgal := ghosts_tail kT hr hs0 hal (by rw [← hy]; exact hq9)
  refine ⟨_, ((c, b), gc), hL, by rw [cerGD_eq hc, hrd]; simp, hend, hgal, hfl', hpa',
    ⟨lo, hsa'⟩, h163 (by omega)⟩

/-! ### The lead-in's dots with both ghosts -/

/-- A fitting lead-in dot keeps the store's run but at an A edge. -/
theorem lead_hrun {k ys rs} {i : ScanInD} (hk : k < 6) (hf : leadFitsD k ys rs i)
    (h0 : k = 0 → i.2.2.1 = rs.1) :
    leadRun rs (k - 1) = i.2.2.1 ∨ ((2 * (k : Int) - 7) + 3) % 8 = 0 := by
  obtain ⟨-, hf⟩ := hf
  match k, hk with
  | 0, _ => exact Or.inl (by simp [leadRun, h0 rfl])
  | 1, _ => exact Or.inl (by simp_all [leadRun])
  | 2, _ => exact Or.inr (by decide)
  | 3, _ | 5, _ => exact Or.inl (by simp_all [leadRun])
  | 4, _ => exact Or.inl (by simp_all [leadRun])

theorem leadCerD_next {k : Nat} (hk : k < 6) (line : Line) (c0 : CeresSide) (ys : LeadYs)
    (rs : LeadRuns) (p : ScanIn) (i : ScanInD) :
    leadCerD line c0 (ysNext k ys p) (runsNext k rs i) k = leadCerD line c0 ys rs k := by
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [leadCerD, ysNext, runsNext]

/-- Ceres's ghost over a lead-in dot: its read of sprite 0 in dot 2, of 1
in dot 4, hidden by the run of the dot before. -/
theorem leadGC_succ {k : Nat} (hk : k < 6) (oamX g0 : Std.Array U8 40#usize) (rs : LeadRuns) :
    leadGC oamX g0 rs (k + 1) = (do
      let g ← leadGC oamX g0 rs k
      if reads (leadH k) then
        ceres_ghost_read g (if k = 2 then 0#u8 else 1#u8) (leadRun rs (k - 1)) oamX
      else ok g) := by
  rw [reads_leadH hk]
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [leadGC, leadRun]

/-- The runs a fitting dot brings keep the first, the store's at `-8`. -/
theorem runsNext_first {k ys rs} {i : ScanInD} (hk : k < 6) (hf : leadFitsD k ys rs i)
    (h0 : k = 0 → i.2.2.1 = rs.1) : (runsNext k rs i).1 = rs.1 := by
  match k, hk with
  | 0, _ => simp [runsNext, h0 rfl]
  | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [runsNext]

/-- Ceres's ghost read of a sprite 0 to 39 goes through. -/
theorem ceres_ghost_read_ok (g oamX : Std.Array U8 40#usize) (k : U8) (hid : Bool)
    (hk : k.val < 40) : ∃ g', ceres_ghost_read g k hid oamX = ok g' := by
  unfold ceres_ghost_read
  have hb : ∃ bf : U8, (if k = 0#u8 then ok 39#u8 else k - 1#u8) = ok bf ∧ bf.val < 40 := by
    split
    · exact ⟨39#u8, rfl, by simp⟩
    · rename_i hne
      have hk0 : k.val ≠ 0 := fun e => hne (UScalar.eq_of_val_eq (by simpa using e))
      obtain ⟨bf, hbf, hbv⟩ := ceres_core.scan.spec_ok_exists
        (UScalar.sub_spec (x := k) (y := 1#u8) (by simp; omega))
      exact ⟨bf, hbf, by simp at hbv; omega⟩
  obtain ⟨bf, hbf, hbv⟩ := hb
  have hx : ∃ x, (if hid then (do let i1 ← lift (UScalar.cast .Usize bf); Std.Array.index_usize g i1)
      else (do let i1 ← lift (UScalar.cast .Usize k); Std.Array.index_usize oamX i1)) = ok x := by
    split
    · obtain ⟨x, hx, -⟩ := ceres_core.scan.spec_ok_exists
        (Std.Array.index_usize_spec g (UScalar.cast .Usize bf) (by simp; scalar_tac))
      exact ⟨x, by simp [lift, hx]⟩
    · obtain ⟨x, hx, -⟩ := ceres_core.scan.spec_ok_exists
        (Std.Array.index_usize_spec oamX (UScalar.cast .Usize k) (by simp; scalar_tac))
      exact ⟨x, by simp [lift, hx]⟩
  obtain ⟨x, hx⟩ := hx
  obtain ⟨g', hg', -⟩ := ceres_core.scan.spec_ok_exists
    (Std.Array.update_spec g (UScalar.cast .Usize k) x (by simp; scalar_tac))
  exact ⟨g', by rw [hbf, bind_ok, hx, bind_ok]; simp [lift, hg']⟩

/-- A lead-in dot but the last with both ghosts, its inputs fitting (the
first dot's run the store's): both sides step, the track over the dot's
edges, ceres's ghost over its read. -/
-- @assumes scan-lead-in-dma-agrees
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem glead_step (kLead : KaniScanLeadInDma) (k : KaniScanFlags) (kRest : KaniRestScan)
    (kX : KaniScanKeepsXs) (kS : KaniStoreEdgeDma) {line oamX} {s : NetG} {t : CerG}
    {kk : Nat} {ys : LeadYs} {rs : LeadRuns}
    (hst : s.1.1.1.2 = t.1.2) (hly : line.ly < 144#u8) (hfl : FlagsAt s.1.1.1)
    (hpa : PipeAt (s.1.1.2, s.1.1.1.2)) (hk : kk < 6) (hh : s.1.1.1.2.val = 2 * (kk : Int) - 7)
    (hg : GLead line oamX kk ys rs t.1.1 (trk s) t.2)
    (hsa : StoreAtD s.2 (leadRun rs (kk - 1)) s.1.1.1 s.1.1.2 s.1.2) (i : ScanInD)
    (hf : leadFitsD kk ys rs i) (h0 : kk = 0 → i.2.2.1 = rs.1) (f : Free × Free) :
    ∃ s' t', lineStoreD line oamX s (i, f) = ok ((), s') ∧
      cerGD line oamX t i = ok ((), t') ∧
      GRelP (fun ys' rs' => ys' = ysNext kk ys (i.1, i.2.1) ∧ rs' = runsNext kk rs i)
        (fun _ _ _ => False) line oamX s' t' := by
  obtain ⟨⟨⟨⟨n, h⟩, p⟩, o⟩, g⟩ := s
  obtain ⟨⟨c, h'⟩, gc⟩ := t
  simp only [trk] at hst hh hg hsa hfl hpa
  subst hst
  have hw := gLead_leadWD (q := (n, o, g)) (by omega) hg
  obtain ⟨n', c', b, ys', rs', hn, hc, hb, -, hys, hrs⟩ := lead_dot_dma kLead i hk hw hh hf
  subst hys hrs
  have hrb := lead_hrun hk hf h0
  obtain ⟨p', o', g', hL, hfl', hpa', hsa', -, q1, he1, -, a, hav, he2⟩ :=
    line_store_dot_dma (oamX := oamX) (f := f) k kRest kX kS hfl hpa hsa
      (by rcases hrb with e | e
          · exact Or.inl e
          · right; simp only; omega)
      hly (show -7 ≤ h.val by omega) (show h.val ≤ 161 by omega) hn
  simp only at he1 he2 hsa'
  replace hav : a.val = h.val + 1 := hav
  have hH : h = leadH kk := IScalar.eq_of_val_eq (by rw [leadH_val kk hk]; exact hh)
  subst hH
  have hA : a = leadH1 kk := IScalar.eq_of_val_eq (by rw [leadH1_val kk hk]; exact hav)
  subst hA
  obtain ⟨count, ns, held, n0, c0, o0, xs0, hcnt, hl, hn0, hce, hC, hs0, hq, hgc⟩ := hg
  have hfits := ysNext_fits hk hf.1
  have hru := runsNext_fits hk hf
  have hcr := leadCerD_read hce (by omega) hC
  have hc' : (if reads (leadH kk) then ceres_read_dma c line i.1 i.2.2.2 else ok c) = ok c' := by
    rw [cerScanD_eq line c (leadH kk) b i (by rw [hb, leadH_val kk hk]; push_cast; omega)
      (by rw [leadH_val kk hk]; omega)] at hc
    obtain ⟨c2, hc2, hc⟩ := bind_eq_ok hc
    simp only [Result.ok.injEq, Prod.mk.injEq] at hc
    rw [hc2, hc.2.1]
  obtain ⟨gc', hgc'⟩ : ∃ gc',
      (if reads (leadH kk) then ceres_ghost_read gc c.read i.2.2.2 oamX else ok gc) = ok gc' := by
    split
    · exact ceres_ghost_read_ok _ _ _ _ (by rw [hcr]; split_ifs <;> omega)
    · exact ⟨gc, rfl⟩
  have hidx : reads (leadH kk) = true →
      c.read = (if kk = 2 then 0#u8 else 1#u8) ∧ i.2.2.2 = leadRun (runsNext kk rs i) (kk - 1) := by
    intro hrd
    have hk24 : kk = 2 ∨ kk = 4 := by rw [reads_leadH hk] at hrd; simpa using hrd
    refine ⟨UScalar.eq_of_val_eq ?_, leadFitsD_hidden hk hf hrd⟩
    rcases hk24 with rfl | rfl <;> simp_all
  refine ⟨_, ((c', b), gc'), hL, by rw [cerGD_eq hc]; simp [hgc'], rfl, hly, hfl', hpa',
    Or.inl ⟨kk + 1, ysNext kk ys (i.1, i.2.1), runsNext kk rs i, by omega, by simpa using hb,
      ⟨rfl, rfl⟩, ⟨count, ns, held, n0, c0, o0, xs0, hcnt, hl, hn0, hce, ?_, ?_, ?_, ?_⟩, ?_⟩⟩
  · rw [leadCerD_succ line c0 _ _ kk hk, leadCerD_next hk, hC, bind_ok, hfits]
    by_cases hrd : reads (leadH kk) = true
    · rw [(hidx hrd).2] at hc'
      exact hc'
    · simp only [Bool.not_eq_true] at hrd
      simp only [hrd, Bool.false_eq_true, ↓reduceIte] at hc' ⊢
      exact hc'
  · rw [runsNext_first hk hf h0]; exact hs0
  · rw [leadSoFar_succ, leadSoFar_next hk, gChain_append, hq, bind_ok]
    simp [leadDot, hfits, hru, gChain, he1, he2, trk]
  · rw [leadGC_succ hk, leadGC_next hk, hgc, bind_ok]
    by_cases hrd : reads (leadH kk) = true
    · obtain ⟨e1, e2⟩ := hidx hrd
      rw [e1, e2] at hgc'
      exact hgc'
    · simp only [Bool.not_eq_true] at hrd
      simp only [hrd, Bool.false_eq_true, ↓reduceIte] at hgc' ⊢
      exact hgc'
  · simp only [Nat.add_sub_cancel, hru]
    exact hsa'

/-- The lead-in's last dot with both ghosts, sprite 2's Y and the read
hidden by the run before: its edge `5` ends the lead-in, Kani's lead-in
ghost claim leaving the ghosts alike on sprites 0 to 2 after ceres's read
of sprite 2, window 2's anchor; then window 2's first edge. -/
-- @assumes scan-lead-in-dma-agrees
-- @assumes scan-step-dma-agrees
-- @assumes scan-ghosts-lead-in-dma-agree
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem glead_last (kLead : KaniScanLeadInDma) (kStep : KaniScanStepDma) (kL : KaniGhostsLeadIn)
    (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs) (kS : KaniStoreEdgeDma)
    {line oamX} {s : NetG} {t : CerG} {ys : LeadYs} {rs : LeadRuns}
    (hst : s.1.1.1.2 = t.1.2) (hly : line.ly < 144#u8) (hfl : FlagsAt s.1.1.1)
    (hpa : PipeAt (s.1.1.2, s.1.1.1.2)) (hh : s.1.1.1.2.val = 5)
    (hg : GLead line oamX 6 ys rs t.1.1 (trk s) t.2)
    (hsa : StoreAtD s.2 (leadRun rs 5) s.1.1.1 s.1.1.2 s.1.2) (i : ScanInD)
    (hf1 : i.1 = ys.y2) (hhid : i.2.2.2 = rs.2.1) (f : Free × Free) :
    ∃ s' t', lineStoreD line oamX s (i, f) = ok ((), s') ∧
      cerGD line oamX t i = ok ((), t') ∧
      GRelP (fun _ _ => False) (fun j' y' lo' => j' = 2#u8 ∧ y' = i.2.1 ∧ lo' = i.2.2.1)
        line oamX s' t' := by
  obtain ⟨⟨⟨⟨n, h⟩, p⟩, o⟩, g⟩ := s
  obtain ⟨⟨c, h'⟩, gc⟩ := t
  simp only [trk] at hst hh hg hsa hfl hpa
  subst hst
  have hw := gLead_leadWD (q := (n, o, g)) (by omega) hg
  obtain ⟨n', c', b, hn, hc, hb, -⟩ := lead_last_dma kLead kStep i hw hh hf1 hhid
  obtain ⟨p', o', g', hL, hfl', hpa', hsa', -, q1, he1, ⟨xs1, hs1⟩, a, hav, he2⟩ :=
    line_store_dot_dma (oamX := oamX) (f := f) k kRest kX kS hfl hpa hsa
      (Or.inr (by simp only; omega)) hly (show -7 ≤ h.val by omega) (show h.val ≤ 161 by omega) hn
  simp only at he1 he2 hsa' hs1
  replace hav : a.val = h.val + 1 := hav
  have h5 : h = 5#i32 := IScalar.eq_of_val_eq (by simp [hh])
  subst h5
  obtain ⟨count, ns, held, n0, c0, o0, xs0, hcnt, hl, hn0, hce, hC, hs0, hq, hgc⟩ := hg
  have hsf : leadSoFar ys (rs.1, rs.2.1, i.2.2.1) 6 = leadSoFar ys rs 6 := by
    simp [leadSoFar, leadDot, List.range_succ, leadRun]
  have hq13 : gChain line oamX (n0, o0, rep o0) (leadEdges ys (rs.1, rs.2.1, i.2.2.1)) = ok q1 := by
    rw [leadEdges_eq, hsf, gChain_append, hq, bind_ok]
    simp [gChain, ← hf1, he1]
  obtain ⟨gc1, gc2, gc3, hr1, hr2, hr3, hal⟩ :=
    ghosts_lead_in kL ys (rs.1, rs.2.1, i.2.2.1) hcnt hl hn0 (by simpa [rep] using hs0) hq13
  simp only at hr1 hr2 hr3
  have egc : gc = gc2 := by
    simp only [leadGC, rep] at hgc
    rw [hr1, bind_ok, hr2, Result.ok.injEq] at hgc
    exact hgc.symm
  subst egc
  have hread : c.read = 2#u8 := UScalar.eq_of_val_eq (by
    have := leadCerD_read hce (by omega) hC; simpa using this)
  have hrd : reads 5#i32 = true := by simp [reads]
  have hc' : ceres_read_dma c line i.1 i.2.2.2 = ok c' := by
    rw [cerScanD_eq line c 5#i32 b i (by omega) (by simp), hrd] at hc
    obtain ⟨c2, hc2, hc⟩ := bind_eq_ok hc
    simp only [↓reduceIte, Result.ok.injEq, Prod.mk.injEq] at hc hc2
    rw [hc2, hc.2.1]
  obtain ⟨N, N', C, C', hN, hN', hC6, hC', hr⟩ :=
    lead_ok_dma kLead ys (rs.1, rs.2.1, i.2.2.1) hcnt hl hn0 hce
  have eN : N = n := by
    rw [leadNetD_chain line n0 ys _ 6 (by omega), hsf, gChain_net hq, Result.ok.injEq] at hN
    exact hN.symm
  subst eN
  have eN' : N' = q1.1 := by
    have := gEdge_net he1
    simp only at this hN'
    rw [hf1, hN', Result.ok.injEq] at this
    exact this
  subst eN'
  have eC : C = c := by
    simp only [leadCerD] at hC6 hC
    rw [hC, Result.ok.injEq] at hC6
    exact hC6.symm
  subst eC
  have eC' : C' = c' := by
    rw [hf1, hhid] at hc'
    simp only at hC'
    rw [hc', Result.ok.injEq] at hC'
    exact hC'.symm
  subst eC'
  obtain ⟨b1, hb1⟩ := i32_next a 1 (by constructor <;> omega) (by omega)
  obtain ⟨b2, hb2⟩ := i32_next a 2 (by constructor <;> omega) (by omega)
  refine ⟨_, ((C', b), gc3), hL, ?_, rfl, hly, hfl', hpa',
    Or.inr (Or.inl ⟨2#u8, i.2.1, i.2.2.1, by simp only; simp; omega, ⟨rfl, rfl, rfl⟩,
      Or.inl ⟨by simp, q1.1, q1.2.1, q1.2.2, a, b1, b2,
        ⟨⟨xs1, 5#i32, by simp, hs1⟩, hal, Or.inl ⟨by simp, by simp, hr⟩⟩,
        by simp; omega, by simp; omega, by simp; omega, by simp [winEdges, gChain, he2, trk]⟩,
      hsa'⟩)⟩
  rw [cerGD_eq hc, hrd]
  simp only [hread, hhid, ↓reduceIte, hr3, bind_ok]

/-- The inputs the scan with both ghosts leaves out: `ScanDotKD`'s (a first
dot whose run is not the one the store started with is not among them: at
the line's end the store takes any run, `storeAtD_m8_run`). -/
-- @composes
def KG (line : Line) (_ : Std.Array U8 40#usize) (s : NetG) (t : CerG)
    (_ : ScanInD × (Free × Free)) (j : ScanInD) : Prop :=
  ScanDotKD line s.1.1.1 t.1 j j

/-- The scan's dot beside the DMA with the store and both ghosts as a
block: from the pairs `GRel` relates, a dot leaves them related, or, at
the scan's end, ended with the ghosts alike on all 40 sprites. -/
-- @assumes scan-lead-in-dma-agrees
-- @assumes scan-step-dma-agrees
-- @assumes scan-tail-dma-agrees
-- @assumes scan-ghosts-dma-agree
-- @assumes scan-ghosts-lead-in-dma-agree
-- @assumes scan-ghosts-tail-dma-agree
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem scan_ghost_steps_dma (kStep : KaniScanStepDma) (kLead : KaniScanLeadInDma)
    (kTail : KaniScanTailDma) (kG : KaniGhostsWindow) (kL : KaniGhostsLeadIn)
    (kT : KaniGhostsTail) (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs)
    (kS : KaniStoreEdgeDma) (line : Line) (oamX : Std.Array U8 40#usize) :
    StepsInto (lineStoreD line oamX) (cerGD line oamX) (fun i j => i.1 = j) (fun _ _ => True)
      (KG line oamX) (GRel line oamX) (fun s t => GRel line oamX s t ∨ GEnd line s t) := by
  rintro s t hg ⟨i, f⟩ j hij
  simp only at hij
  subst hij
  obtain ⟨hst, hly, hfl, hpa, hr⟩ := hg
  rcases hr with ⟨kk, ys, rs, hk, hh, hl, hsa⟩ | ⟨jj, y, lo, hh, hw, hsa⟩ |
      ⟨jj, y, lo, hh, hw, hsa⟩
  · rcases Nat.lt_or_eq_of_le hk with hk6 | rfl
    · by_cases hf : leadFitsD kk ys rs i
      · by_cases h0 : kk = 0 → i.2.2.1 = rs.1
        · obtain ⟨s', t', hL, hc, hg'⟩ :=
            glead_step kLead k kRest kX kS hst hly hfl hpa hk6 hh hl hsa i hf h0 f
          exact Or.inr ⟨(), s', (), t', hL, hc, trivial, Or.inl hg'.rel⟩
        · -- The first dot's run, not the store's: at `-8` the store takes any.
          simp only [Classical.not_imp] at h0
          obtain ⟨rfl, -⟩ := h0
          have hh7 : s.1.1.1.2.val = -7 := by simpa using hh
          obtain ⟨s', t', hL, hc, hg'⟩ :=
            glead_step (rs := (i.2.2.1, rs.2)) kLead k kRest kX kS hst hly hfl hpa hk6 hh
              (gLead_zero_run _ hl) (storeAtD_m8_run hh7 hsa) i (by simpa [leadFitsD] using hf)
              (fun _ => rfl) f
          exact Or.inr ⟨(), s', (), t', hL, hc, trivial, Or.inl hg'.rel⟩
      · exact Or.inl (Or.inl ⟨kk, ys, rs, hk, hh,
          gLead_leadWD hk hl, by simpa [hk6] using hf⟩)
    · by_cases hf : i.1 = ys.y2 ∧ i.2.2.2 = rs.2.1
      · obtain ⟨s', t', hL, hc, hg'⟩ :=
          glead_last kLead kStep kL k kRest kX kS hst hly hfl hpa (by simpa using hh) hl hsa i
            hf.1 hf.2 f
        exact Or.inr ⟨(), s', (), t', hL, hc, trivial, Or.inl hg'.rel⟩
      · exact Or.inl (Or.inl ⟨6, ys, rs, hk, hh, gLead_leadWD hk hl, by simpa using hf⟩)
  · by_cases hf : i.1 = y ∧ i.2.1 = y ∧ i.2.2.1 = lo
    · obtain ⟨i1, i2, i3, i4⟩ := i
      simp only at hf
      obtain ⟨rfl, rfl, rfl⟩ := hf
      obtain ⟨s', t', hL, hc, hg'⟩ :=
        gmid1_step kStep kTail k kRest kX kS ⟨hst, hly, hfl, hpa, Or.inr (Or.inl ⟨jj, _, _, hh,
          hw, hsa⟩)⟩ hh hw hsa i4 f
      exact Or.inr ⟨(), s', (), t', hL, hc, trivial, Or.inl hg'.rel⟩
    · exact Or.inl (Or.inr (Or.inl ⟨jj, _, _, hh, gWin_mid1 hw, hf⟩))
  · by_cases hf : i.1 = y ∧ (38 ≤ jj.val → i.2.1 = tailY t.1.1 y lo) ∧
        (lo = i.2.2.1 ∨ jj.val % 2 = 1) ∧ i.2.2.2 = lo
    · obtain ⟨i1, i2, i3, i4⟩ := i
      simp only at hf
      obtain ⟨rfl, hf2, hrun, rfl⟩ := hf
      have hj := gWin_range hw
      by_cases h38 : jj.val ≤ 38
      · obtain ⟨s', t', hL, hc, hg'⟩ :=
          gmid3_window_step kStep kTail kG k kRest kX kS hst hly hfl hpa hh h38 hw hsa i2 i3 hrun
            hf2 f
        exact Or.inr ⟨(), s', (), t', hL, hc, trivial, Or.inl hg'.rel⟩
      · by_cases h39 : jj.val = 39
        · have e : jj = 39#u8 := UScalar.eq_of_val_eq (by simpa using h39)
          subst e
          obtain ⟨s', t', hL, hc, hg'⟩ :=
            gmid3_39_step kStep kTail k kRest kX kS hst hly hfl hpa (by simpa using hh) hw hsa i2
              i3 (hf2 (by simp)) f
          exact Or.inr ⟨(), s', (), t', hL, hc, trivial, Or.inl hg'.rel⟩
        · have e : jj = 40#u8 := UScalar.eq_of_val_eq (by simp; omega)
          subst e
          have hlo : i4 = i3 := by
            rcases hrun with e | e
            · exact e
            · simp at e
          subst hlo
          obtain ⟨s', t', hL, hc, he⟩ :=
            gmid3_40_end kStep kTail kT k kRest kX kS hst hly hfl hpa (by simpa using hh) hw hsa i2
              (hf2 (by simp)) f
          exact Or.inr ⟨(), s', (), t', hL, hc, trivial, Or.inr he⟩
    · exact Or.inl (Or.inr (Or.inr ⟨jj, y, lo, hh, gWin_mid3 hw, hf⟩))

/-- The scan's start with both ghosts: from the line's end, both sides'
latches the same, the store at `-8` with the ghost all the X OAM's first
odd latch holds, its run `rb`, ceres's ghost the same. -/
theorem gscan_starts {line oamX count ns held n0 c0 h} {p : NetPipeline} {o : NetOamLatches}
    {rb : Bool} (ys : LeadYs) (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns ⟨held, held⟩ = ok n0) (hce : ceres_at_line_end held = ok c0)
    (hh : h.val = -7) (hfl : FlagsAt (n0, h)) (hpa : PipeAt (p, h))
    (hsa : StoreAtD (rep o) rb (n0, h) p o) :
    GRel line oamX ((((n0, h), p), o), rep o) ((c0, h), rep o) := by
  obtain ⟨hp, hpv, hs⟩ := hsa
  have e : hp = (-8)#i32 := IScalar.eq_of_val_eq (by simp at hpv ⊢; omega)
  subst e
  refine ⟨rfl, hl, hfl, hpa, Or.inl ⟨0, ys, (rb, rb, rb), by omega, by simp [hh],
    ⟨count, ns, held, n0, c0, o, p.xs, hc, hl, hn, hce, rfl, hs, by simp [leadSoFar, gChain, trk],
      rfl⟩, ⟨_, hpv, hs⟩⟩⟩

/-! ### Edges with the DMA running read no X

OAM's odd latches are closed while the DMA runs, so such an edge, a chain
of them, and the store's edge do not depend on OAM's X (`gEdge_run_free`,
`gChain_run_free`, `store_edge_dma_run_free`). -/

theorem bind_congr_ok {α β : Type} (m : Result α) (f g : α → Result β)
    (h : ∀ a, m = ok a → f a = g a) : (m >>= f) = (m >>= g) := by
  show Std.bind m f = Std.bind m g
  cases m with
  | ret a => rw [Std.bind_ok, Std.bind_ok]; exact h a rfl
  | vis i k =>
    cases i with
    | fail e =>
      rw [Std.bind_vis, Std.bind_vis]
      congr 1
      funext x
      exact PEmpty.elim x
  | div => rw [Std.bind_div, Std.bind_div]

theorem x_of_ok (a : Std.Array U8 40#usize) (k : U8) : ∃ v, x_of a k = ok v := by
  unfold x_of
  split
  · have hk : k.val < 40 := by scalar_tac
    have hlen : a.val.length = 40 := by have := a.property; simpa using this
    have hlt : k.val < a.val.length := by omega
    exact ⟨a.val[k.val]'hlt, by simp [Array.index_usize, lift, List.getElem?_eq_getElem hlt]⟩
  · exact ⟨0#u8, rfl⟩

theorem x_bind_indep {β : Type} (ox ox' : Std.Array U8 40#usize) (idx : U8)
    (F : U8 → Result β) (hF : ∀ v v', F v = F v') :
    (x_of ox idx >>= F) = (x_of ox' idx >>= F) := by
  obtain ⟨v, hv⟩ := x_of_ok ox idx
  obtain ⟨v', hv'⟩ := x_of_ok ox' idx
  rw [hv, hv']
  show Std.bind _ F = Std.bind _ F
  rw [Std.bind_ok, Std.bind_ok]
  exact hF v v'


theorem latch_closed (oi : OamInputs) (hr : oi.run = true) (hf : oi.fetch_read = false) :
    OamInputs.latch_open oi = ok false := by
  simp [OamInputs.latch_open, OamInputs.mode2, hr, hf]

theorem settle_indep (odd : NetOamLatches) (oi : OamInputs) (hl : OamInputs.latch_open oi = ok false)
    (x x' : U8) : NetOamLatches.settle odd oi x = NetOamLatches.settle odd oi x' := by
  simp [NetOamLatches.settle, hl]

theorem scan_run_facts (n : NetSide) (h : I32) (oi : OamInputs)
    (hs : scan_oam_inputs_dma n h true = ok oi) : oi.run = true ∧ oi.fetch_read = false := by
  unfold scan_oam_inputs_dma at hs
  revert hs
  cases ppu.display.objects.relation.dma_phi h <;>
    cases ppu.display.objects.relation.wuvu h <;>
    cases ppu.display.objects.relation.wosu h <;>
    (intro hs
     simp at hs <;> (subst hs; simp))

theorem ghost_run_indep (gx : Std.Array U8 40#usize) (idx : U8) (held v v' : U8) :
    ppu.display.objects.relation.ghost_step gx idx false true held v
      = ppu.display.objects.relation.ghost_step gx idx false true held v' := by
  unfold ppu.display.objects.relation.ghost_step
  simp

theorem settle_scan_indep (odd : NetOamLatches) (n : NetSide) (h : I32) (v v' : U8) :
    (do let oi ← scan_oam_inputs_dma n h true; NetOamLatches.settle odd oi v)
      = (do let oi ← scan_oam_inputs_dma n h true; NetOamLatches.settle odd oi v') := by
  refine bind_congr_ok _ _ _ (fun oi hoi => ?_)
  obtain ⟨hr, hf⟩ := scan_run_facts n h oi hoi
  rw [settle_indep odd oi (latch_closed oi hr hf) v v']

theorem open_of_run (n : NetSide) (h : I32) (op : Bool)
    (hop : (do let oi ← scan_oam_inputs_dma n h true; OamInputs.latch_open oi) = ok op) :
    op = false := by
  revert hop
  cases hs : scan_oam_inputs_dma n h true with
  | ret oi =>
    intro hop
    have hf := scan_run_facts n h oi hs
    simp [latch_closed oi hf.1 hf.2] at hop
    exact hop
  | vis i k =>
    intro hop
    simp [Std.bind_vis] at hop
  | div =>
    intro hop
    rw [Std.bind_div] at hop
    exact absurd hop (by simp)

/-- The store's edge with the DMA running does not depend on the X given. -/
theorem store_edge_dma_run_free (xs : Std.Array U8 10#usize) (o : NetOamLatches) (n : NetSide)
    (h : I32) (line : Line) (x x' : U8) :
    store_edge_dma xs o n h line x true = store_edge_dma xs o n h line x' true := by
  unfold store_edge_dma
  refine bind_congr_ok _ _ _ ?_
  intro oi hoi
  obtain ⟨hr, hf⟩ := scan_run_facts n h oi hoi
  rw [settle_indep o oi (latch_closed oi hr hf) x x']

theorem gEdge_run_free (line : Line) (ox ox' : Std.Array U8 40#usize)
    (q : NetSide × NetOamLatches × Std.Array U8 40#usize) (h : I32) (y : U8) :
    gEdge line ox q h y true = gEdge line ox' q h y true := by
  unfold gEdge
  refine bind_congr_ok _ _ _ (fun n1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun op hop => ?_)
  have hop' := open_of_run n1 h op hop
  subst hop'
  refine x_bind_indep ox ox' _ _ (fun v v' => ?_)
  rw [ghost_run_indep q.2.2 n1.scan.index q.2.1.first v v']
  refine bind_congr_ok _ _ _ (fun g _ => ?_)
  exact congrArg (fun m => m >>= fun o => ok (n1, o, g)) (settle_scan_indep q.2.1 n1 h v v')

theorem gChain_run_free (line : Line) (ox ox' : Std.Array U8 40#usize)
    (q : NetSide × NetOamLatches × Std.Array U8 40#usize) (es : List (I32 × U8 × Bool))
    (hr : ∀ e ∈ es, e.2.2 = true) :
    gChain line ox q es = gChain line ox' q es := by
  induction es generalizing q with
  | nil => simp [gChain]
  | cons e es ih =>
    have he : e.2.2 = true := hr e (by simp)
    have hr' : ∀ f ∈ es, f.2.2 = true := fun f hf => hr f (by simp [hf])
    simp only [gChain]
    rw [he, gEdge_run_free]
    refine bind_congr_ok _ _ _ (fun q' _ => ?_)
    exact ih q' hr'

/-! ### The scan on a frozen copy of OAM's X

The DMA writes OAM during the scan, so OAM's X as the line holds it in a
dot (`cur`) may differ from the copy `GRel` was built with. The dot is the
same on either where it runs with the DMA or reads the same X
(`lineStoreD_fresh`, `cerGD_fresh`); `scan_ghost_steps_dmaX` steps on some
frozen copy, leaving out a dot no copy works for (`KGX`). -/


/-- Sprite `k` is far from the one the scan reads at the half dot `h`
(`(h + 3) / 4`): more than two sprites away, and not sprite 39 in the
lead-in (the netlist's index is 39 as the line starts). -/
def FarFrom (h : Int) (k : Nat) : Prop :=
  ¬ (h ≤ 5 ∧ k = 39) ∧ ((k : Int) > (h + 3) / 4 + 2 ∨ (k : Int) < (h + 3) / 4 - 2)

/-- The two copies of OAM's X agree near the sprite the scan reads at `h`. -/
def AgreeAt (ox cur : Std.Array U8 40#usize) (h : Int) : Prop :=
  ∀ k, k < 40 → ox.val[k]! ≠ cur.val[k]! → FarFrom h k

/-- The netlist's dot reads the same X on either copy: at the scan's index
after each of its two edges. -/
def NetFresh (line : Line) (ox cur : Std.Array U8 40#usize) (s : NetG) (i : ScanInD) : Prop :=
  ∀ n1, net_edge_dma s.1.1.1.1 s.1.1.1.2 line i.1 i.2.2.1 = ok n1 →
    x_of ox n1.scan.index = x_of cur n1.scan.index ∧
    ∀ a n2, s.1.1.1.2 + 1#i32 = ok a → net_edge_dma n1 a line i.2.1 i.2.2.1 = ok n2 →
      x_of ox n2.scan.index = x_of cur n2.scan.index

theorem x_bind_two {β : Type} (ox cur : Std.Array U8 40#usize) (idx : U8) (F G : U8 → Result β)
    (h : ∀ v w, F v = G w) : (x_of ox idx >>= F) = (x_of cur idx >>= G) := by
  obtain ⟨v, hv⟩ := x_of_ok ox idx
  obtain ⟨w, hw⟩ := x_of_ok cur idx
  rw [hv, hw]
  show Std.bind _ F = Std.bind _ G
  rw [Std.bind_ok, Std.bind_ok]
  exact h v w

/-- P1: the netlist's dot is the same on either copy, if it runs with the
DMA or reads the same X on both. -/
theorem lineStoreD_fresh {line : Line} {ox cur : Std.Array U8 40#usize} {s : NetG}
    {i : ScanInD} {f : Free × Free} (hf : i.2.2.1 = true ∨ NetFresh line ox cur s i) :
    lineStoreD line ox s (i, f) = lineStoreD line cur s (i, f) := by
  unfold lineStoreD
  dsimp only
  refine bind_congr_ok _ _ _ (fun n1 hn1 => ?_)
  refine bind_congr_ok _ _ _ (fun e1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun p1 _ => ?_)
  rcases hf with hr | hfr
  · rw [hr]
    apply x_bind_two
    intro v w
    refine bind_congr_ok _ _ _ (fun op1 hop => ?_)
    have h1 := open_of_run n1 s.1.1.1.2 op1 hop
    subst h1
    rw [ghost_run_indep s.2 n1.scan.index s.1.2.first v w,
      store_edge_dma_run_free p1.xs s.1.2 n1 s.1.1.1.2 line v w]
    refine bind_congr_ok _ _ _ (fun g1 _ => ?_)
    refine bind_congr_ok _ _ _ (fun r1 _ => ?_)
    refine bind_congr_ok _ _ _ (fun a _ => ?_)
    refine bind_congr_ok _ _ _ (fun n2 _ => ?_)
    refine bind_congr_ok _ _ _ (fun e2 _ => ?_)
    refine bind_congr_ok _ _ _ (fun p2 _ => ?_)
    apply x_bind_two
    intro v2 w2
    refine bind_congr_ok _ _ _ (fun op2 hop2 => ?_)
    have h2 := open_of_run n2 a op2 hop2
    subst h2
    rw [ghost_run_indep g1 n2.scan.index r1.2.first v2 w2,
      store_edge_dma_run_free p2.xs r1.2 n2 a line v2 w2]
  · obtain ⟨hx1, hx2⟩ := hfr n1 hn1
    rw [hx1]
    refine bind_congr_ok _ _ _ (fun x1 _ => ?_)
    refine bind_congr_ok _ _ _ (fun op1 _ => ?_)
    refine bind_congr_ok _ _ _ (fun g1 _ => ?_)
    refine bind_congr_ok _ _ _ (fun r1 _ => ?_)
    refine bind_congr_ok _ _ _ (fun a ha => ?_)
    refine bind_congr_ok _ _ _ (fun n2 hn2 => ?_)
    rw [hx2 a n2 ha hn2]

/-- At a read dot, ceres's read is the sprite `(h + 3) / 4`. -/
theorem gRel_read {line : Line} {oamX : Std.Array U8 40#usize} {s : NetG} {t : CerG}
    (hg : GRel line oamX s t) (hr : reads t.1.2 = true) :
    (t.1.1.read.val : Int) = (t.1.2.val + 3) / 4 := by
  obtain ⟨hh, -, -, -, hr'⟩ := hg
  rw [← hh] at hr ⊢
  simp only [reads, decide_eq_true_eq] at hr
  rcases hr' with ⟨k, ys, rs, hk, hv, hl, -⟩ | ⟨j, y, lo, hv, hw, -⟩ | ⟨j, y, lo, hv, hw, -⟩
  · obtain ⟨count, ns, held, n0, c0, o0, xs0, -, -, -, hce, hc, -⟩ := hl
    rw [leadCerD_read hce hk hc]
    split_ifs <;> omega
  · omega
  · rcases hw with ⟨hj39, n0, o0, g0, h0, h1, h2, ha, -⟩ | ⟨hj40, -⟩
    · unfold AnchorG at ha
      obtain ⟨-, -, hrel⟩ := ha
      have hd : related_dma n0 t.1.1 line j lo = ok true := by
        rcases hrel with ⟨-, -, hd⟩ | ⟨-, hd, -⟩
        · exact hd
        · exact hd
      have hv1 : t.1.1.read.val = j.val + 1 := by
        rw [related_dma_read hd, core.num.U8.wrapping_add_val_eq]
        simp [U8.size, U8.numBits]
        omega
      omega
    · have : j.val = 40 := by rw [hj40]; rfl
      omega

/-- The ghost read of a hidden sprite takes no OAM X. -/
theorem ghost_read_hid (gx o o' : Std.Array U8 40#usize) (k : U8) :
    ceres_ghost_read gx k true o = ceres_ghost_read gx k true o' := by
  unfold ceres_ghost_read
  simp

/-- The ghost read of a shown sprite takes OAM X at `k`: the copies agree there. -/
theorem ghost_read_agree (gx ox cur : Std.Array U8 40#usize) (k : U8) (hk : k.val < 40)
    (he : ox.val[k.val]! = cur.val[k.val]!) :
    ceres_ghost_read gx k false ox = ceres_ghost_read gx k false cur := by
  have hlen : ox.val.length = 40 := by have := ox.property; simpa using this
  have hlen' : cur.val.length = 40 := by have := cur.property; simpa using this
  have hlt : k.val < ox.val.length := by omega
  have hlt' : k.val < cur.val.length := by omega
  have e := he
  rw [getElem!_pos ox.val k.val hlt, getElem!_pos cur.val k.val hlt'] at e
  unfold ceres_ghost_read
  simp [Std.Array.index_usize, lift, List.getElem?_eq_getElem hlt, List.getElem?_eq_getElem hlt', e]

/-- P2: ceres's dot is the same on either copy, if its read is hidden or the
copies agree near the scan (ceres reads sprite `t.1.1.read`). -/
theorem cerGD_fresh {line : Line} {ox cur : Std.Array U8 40#usize} {s : NetG} {t : CerG}
    {i : ScanInD} (hg : GRel line ox s t)
    (hf : i.2.2.2 = true ∨ AgreeAt ox cur s.1.1.1.2.val) :
    cerGD line ox t i = cerGD line cur t i := by
  have hh := hg.1
  rw [hh] at hf
  unfold cerGD
  by_cases hrd : reads t.1.2 = true
  · have hR := gRel_read hg hrd
    have hrd' := hrd
    simp only [reads, decide_eq_true_eq] at hrd'
    have hlt : t.1.1.read.val < 40 := by omega
    have hgr : ceres_ghost_read t.2 t.1.1.read i.2.2.2 ox
        = ceres_ghost_read t.2 t.1.1.read i.2.2.2 cur := by
      by_cases hid : i.2.2.2 = true
      · rw [hid]
        exact ghost_read_hid _ _ _ _
      · have hf' : i.2.2.2 = false := by simpa using hid
        rw [hf']
        rcases hf with h | hag
        · exact absurd h hid
        · have hk : ox.val[t.1.1.read.val]! = cur.val[t.1.1.read.val]! := by
            by_contra hne
            have := hag _ hlt hne
            unfold FarFrom at this
            omega
          exact ghost_read_agree _ _ _ _ hlt hk
    rw [if_pos hrd, if_pos hrd, hgr]
  · rw [if_neg hrd, if_neg hrd]


/-- P3a: a window's first state whose chunk ran with the DMA takes any copy. -/
theorem gWin_refreeze_run {line : Line} {ox cur : Std.Array U8 40#usize} {j : U8} {q c gc y}
    (hj : j.val ≤ 39) (hw : GWin line ox j 1 q c gc y true) : GWin line cur j 1 q c gc y true := by
  rcases hw with ⟨-, n0, o0, g0, h0, h1, h2, ha, hv0, hv1, hv2, hq⟩ | ⟨rfl, -⟩
  · refine Or.inl ⟨hj, n0, o0, g0, h0, h1, h2, ha, hv0, hv1, hv2, ?_⟩
    have hr : ∀ e ∈ winEdges h0 h1 h2 y true 1, e.2.2 = true := by
      intro e he
      simp [winEdges] at he
      rw [he]
    exact (gChain_run_free line cur ox (n0, o0, g0) _ hr).trans hq
  · exact absurd hj (by simp)

/-- The netlist's scan dot beside the DMA on OAM's X as the line holds it
in the dot (`x.2`). -/
def lineStoreDX (line : Line) (s : NetG)
    (x : (ScanInD × (Free × Free)) × Std.Array U8 40#usize) := lineStoreD line x.2 s x.1

/-- Ceres's, the same. -/
def cerGDX (line : Line) (t : CerG) (y : ScanInD × Std.Array U8 40#usize) := cerGD line y.2 t y.1

/-- The scan with both ghosts on some frozen copy of OAM's X. -/
def GRelX (line : Line) (s : NetG) (t : CerG) : Prop := ∃ ox, GRel line ox s t

/-- What the scan on a frozen copy leaves out: `ScanDotKD`'s, and a dot no
frozen copy the scan's relation holds reads as OAM's X is: the netlist's
edges without the DMA at an index whose X differs, or ceres's read not
hidden with OAM's X near the scan differing (an X the DMA wrote in the
chunk, read after it stopped). -/
-- @difference-unshown
def KGX (line : Line) (s : NetG) (t : CerG)
    (_ : (ScanInD × (Free × Free)) × Std.Array U8 40#usize) (y : ScanInD × Std.Array U8 40#usize) :
    Prop :=
  ScanDotKD line s.1.1.1 t.1 y.1 y.1 ∨
    ∀ ox, GRel line ox s t → ¬ ((y.1.2.2.1 = true ∨ NetFresh line ox y.2 s y.1) ∧
      (y.1.2.2.2 = true ∨ AgreeAt ox y.2 s.1.1.1.2.val))

/-- The scan's dot beside the DMA with the store and both ghosts, on OAM's X
as the line holds it in each dot: the relation on some frozen copy, the dot
the same on it where it runs with the DMA or reads the same X. -/
-- @assumes scan-lead-in-dma-agrees
-- @assumes scan-step-dma-agrees
-- @assumes scan-tail-dma-agrees
-- @assumes scan-ghosts-dma-agree
-- @assumes scan-ghosts-lead-in-dma-agree
-- @assumes scan-ghosts-tail-dma-agree
theorem scan_ghost_steps_dmaX (kStep : KaniScanStepDma) (kLead : KaniScanLeadInDma)
    (kTail : KaniScanTailDma) (kG : KaniGhostsWindow) (kL : KaniGhostsLeadIn)
    (kT : KaniGhostsTail) (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs)
    (kS : KaniStoreEdgeDma) (line : Line) :
    StepsInto (lineStoreDX line) (cerGDX line) (fun x y => x.1.1 = y.1 ∧ x.2 = y.2)
      (fun _ _ => True) (KGX line) (GRelX line)
      (fun s t => GRelX line s t ∨ GEnd line s t) := by
  rintro s t - ⟨⟨i, f⟩, cur⟩ ⟨j, cur'⟩ ⟨hij, hcur⟩
  simp only at hij hcur
  subst hij hcur
  by_cases hfr : ∃ ox, GRel line ox s t ∧ (i.2.2.1 = true ∨ NetFresh line ox cur s i) ∧
      (i.2.2.2 = true ∨ AgreeAt ox cur s.1.1.1.2.val)
  · obtain ⟨ox, hg, h1, h2⟩ := hfr
    have e1 := lineStoreD_fresh (i := i) (f := f) (s := s) h1
    have e2 := cerGD_fresh (cur := cur) (i := i) hg h2
    rcases scan_ghost_steps_dma kStep kLead kTail kG kL kT k kRest kX kS line ox s t hg (i, f) i
        rfl with hk | ⟨o, s', p, t', hL, hc, -, hr⟩
    · exact Or.inl (Or.inl hk)
    · refine Or.inr ⟨o, s', p, t', by simpa [lineStoreDX, ← e1] using hL,
        by simpa [cerGDX, ← e2] using hc, trivial, ?_⟩
      rcases hr with hr | hr
      · exact Or.inl ⟨ox, hr⟩
      · exact Or.inr hr
  · exact Or.inl (Or.inr fun ox hg h => hfr ⟨ox, hg, h⟩)

/-! ### The Ys and what ceres's read is hidden as

With the DMA running the netlist's scan dot reads none of the Ys it is
given (the latch is closed), and ceres's reads its Y only where its read
is not hidden; neither reads the other's flag. -/

/-- A bind whose two sides agree on the first action, `m`, and differ only
after it, is equal on the continuation. -/
theorem bind_congr_arg_ok {α β : Type} (m m' : Result α) (f : α → Result β) (h : m = m') :
    (m >>= f) = (m' >>= f) := by
  rw [h]

/-- The netlist's edge with the DMA running does not read the Y given: the
Y only reaches `settle`, whose latch is closed (`latch_closed`). -/
theorem netEdgeD_run_free (n : NetSide) (h : I32) (line : Line) (y y' : U8) :
    net_edge_dma n h line y true = net_edge_dma n h line y' true := by
  unfold net_edge_dma
  repeat (refine bind_congr_ok _ _ _ (fun _ _ => ?_))
  apply bind_congr_arg_ok
  exact settle_indep _ _ (latch_closed _ (by rfl) (by rfl)) y y'

theorem lineStoreD_ys_free {line : Line} {ox : Std.Array U8 40#usize} {s : NetG}
    {y1 y2 y1' y2' : U8} {hid : Bool} {f : ppu.display.background.relation.rest.Free × ppu.display.background.relation.rest.Free} :
    lineStoreD line ox s ((y1, y2, true, hid), f) = lineStoreD line ox s ((y1', y2', true, hid), f) := by
  unfold lineStoreD
  dsimp only
  rw [netEdgeD_run_free _ _ _ y1 y1']
  refine bind_congr_ok _ _ _ (fun n1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun e1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun p1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun x1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun op1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun g1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun r1 _ => ?_)
  refine bind_congr_ok _ _ _ (fun a _ => ?_)
  rw [netEdgeD_run_free _ _ _ y2 y2']

/-- Nor does it read what ceres's read is hidden as. -/
theorem lineStoreD_hid_free {line : Line} {ox : Std.Array U8 40#usize} {s : NetG}
    {y1 y2 : U8} {r hid hid' : Bool} {f : ppu.display.background.relation.rest.Free × ppu.display.background.relation.rest.Free} :
    lineStoreD line ox s ((y1, y2, r, hid), f) = lineStoreD line ox s ((y1, y2, r, hid'), f) := by
  unfold lineStoreD
  rfl

theorem cerGD_inputs {line : Line} {ox : Std.Array U8 40#usize} {t : CerG}
    {y1 y2 y2' : U8} {r r' hid : Bool} :
    cerGD line ox t (y1, y2, r, hid) = cerGD line ox t (y1, y2', r', hid) := by
  unfold cerGD cerScanD
  rfl

theorem cerGD_hidden {line : Line} {ox : Std.Array U8 40#usize} {t : CerG}
    {y1 y1' y2 : U8} {r : Bool} :
    cerGD line ox t (y1, y2, r, true) = cerGD line ox t (y1', y2, r, true) := by
  unfold cerGD cerScanD ppu.display.objects.relation.ceres_read_dma
  simp

/-! ### The scan without a DMA, on OAM's Ys

A scan no DMA runs in, from the line's end: both runs false and the Ys the
line's (`pinYs`, `winY`), so it is in `GRel` at every dot and none is left
out. A DMA starting mid-scan takes it from there. -/

open ceres_core.scan (pinYs winY ysAt)

/-- `GRel` on a line no DMA has run in: the Ys `Y`'s, every run false. -/
def GPinR (Y : Std.Array U8 40#usize) (line : Line) (oamX : Std.Array U8 40#usize) (s : NetG)
    (t : CerG) : Prop :=
  GRelP (fun ys rs => ys = pinYs Y ∧ rs = (false, false, false))
    (fun j y lo => y = winY Y j ∧ lo = false) line oamX s t

/-- A lead-in dot with no DMA fits where its Ys do. -/
theorem leadFitsD_shown {k : Nat} (hk : k < 6) {ys : LeadYs} {y1 y2 : U8}
    (hf : leadFits k ys (y1, y2)) :
    leadFitsD k ys (false, false, false) (y1, y2, false, false) := by
  refine ⟨hf, ?_⟩
  match k, hk with
  | 0, _ => exact trivial
  | 1, _ => exact rfl
  | 2, _ => exact rfl
  | 3, _ => exact rfl
  | 4, _ => exact ⟨rfl, rfl⟩
  | 5, _ => exact rfl

/-- Its runs stay false. -/
theorem runsNext_shown {k : Nat} (hk : k < 6) (y1 y2 : U8) :
    runsNext k (false, false, false) (y1, y2, false, false) = (false, false, false) := by
  match k, hk with
  | 0, _ => exact rfl
  | 1, _ => exact rfl
  | 2, _ => exact rfl
  | 3, _ => exact rfl
  | 4, _ => exact rfl
  | 5, _ => exact rfl

/-- A dot without a DMA keeps it, or ends the scan: no known difference. -/
-- @assumes scan-lead-in-dma-agrees
-- @assumes scan-step-dma-agrees
-- @assumes scan-tail-dma-agrees
-- @assumes scan-ghosts-dma-agree
-- @assumes scan-ghosts-lead-in-dma-agree
-- @assumes scan-ghosts-tail-dma-agree
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes store-saves-x
-- @assumes store-dma-agrees
theorem scan_ghost_step_pin (kStep : KaniScanStepDma) (kLead : KaniScanLeadInDma)
    (kTail : KaniScanTailDma) (kG : KaniGhostsWindow) (kL : KaniGhostsLeadIn)
    (kT : KaniGhostsTail) (k : KaniScanFlags) (kRest : KaniRestScan) (kX : KaniScanKeepsXs)
    (kS : KaniStoreEdgeDma) {Y : Std.Array U8 40#usize} {line oamX} {s : NetG} {t : CerG}
    (hg : GPinR Y line oamX s t) (f : Free × Free) {y1 y2 : U8}
    (hy : (y1, y2) = ysAt Y s.1.1.1.2) :
    ∃ s' t', lineStoreD line oamX s ((y1, y2, false, false), f) = ok ((), s') ∧
      cerGD line oamX t (y1, y2, false, false) = ok ((), t') ∧
      (GPinR Y line oamX s' t' ∨ GEnd line s' t') := by
  obtain ⟨hst, hly, hfl, hpa, hr⟩ := hg
  have h1 : y1 = (ysAt Y s.1.1.1.2).1 := congrArg Prod.fst hy
  have h2 : y2 = (ysAt Y s.1.1.1.2).2 := congrArg Prod.snd hy
  rcases hr with ⟨kk, ys, rs, hk, hh, ⟨rfl, rfl⟩, hl, hsa⟩ | ⟨jj, y, lo, hh, ⟨rfl, rfl⟩, hw, hsa⟩ |
      ⟨jj, y, lo, hh, ⟨rfl, rfl⟩, hw, hsa⟩
  · rcases Nat.lt_or_eq_of_le hk with hk6 | rfl
    · obtain ⟨hf, hyn⟩ := ceres_core.scan.lead_pinned (Y := Y) hk6 hh
      rw [← hy] at hf hyn
      have hfd := leadFitsD_shown hk6 hf
      obtain ⟨s', t', hL, hc, hg'⟩ :=
        glead_step kLead k kRest kX kS hst hly hfl hpa hk6 hh hl hsa (y1, y2, false, false) hfd
          (fun _ => rfl) f
      refine ⟨s', t', hL, hc, Or.inl ?_⟩
      obtain ⟨a, b, c, d, hr'⟩ := hg'
      refine ⟨a, b, c, d, ?_⟩
      rcases hr' with ⟨k', ys', rs', hk', hv, ⟨e1, e2⟩, hl', hs'⟩ | ⟨-, -, -, -, h, -⟩ |
        ⟨-, -, -, -, h, -⟩
      · exact Or.inl ⟨k', ys', rs', hk', hv, ⟨e1.trans hyn, e2.trans (runsNext_shown hk6 _ _)⟩,
          hl', hs'⟩
      · exact h.elim
      · exact h.elim
    · have hh5 : s.1.1.1.2.val = 5 := by simpa using hh
      have hf : y1 = (pinYs Y).y2 := by
        rw [h1]; simp [ysAt, hh5, pinYs, ceres_core.oam_ys.yAt, ceres_core.oam_ys.spriteOf]
      obtain ⟨s', t', hL, hc, hg'⟩ :=
        glead_last kLead kStep kL k kRest kX kS hst hly hfl hpa hh5 hl hsa (y1, y2, false, false)
          hf rfl f
      refine ⟨s', t', hL, hc, Or.inl ?_⟩
      obtain ⟨a, b, c, d, hr'⟩ := hg'
      refine ⟨a, b, c, d, ?_⟩
      rcases hr' with ⟨-, -, -, -, -, h, -⟩ | ⟨j', y', lo', hv, ⟨e1, e2, e3⟩, hw', hs'⟩ |
        ⟨j', y', lo', hv, ⟨e1, e2, e3⟩, hw', hs'⟩
      · exact h.elim
      all_goals
        have hyw : y' = winY Y j' := by
          rw [e2, e1]
          show y2 = _
          rw [h2]
          simp [ysAt, hh5, winY, ceres_core.oam_ys.yAt, ceres_core.oam_ys.spriteOf]
      · exact Or.inr (Or.inl ⟨j', y', lo', hv, ⟨hyw, e3⟩, hw', hs'⟩)
      · exact Or.inr (Or.inr ⟨j', y', lo', hv, ⟨hyw, e3⟩, hw', hs'⟩)
  · have hj := gWin_range hw
    have e1 : y1 = winY Y jj := by
      rw [h1]; exact ceres_core.scan.yAt_win (j := jj) (by omega) (by omega) (by omega)
    have e2 : y2 = winY Y jj := by
      rw [h2]; exact ceres_core.scan.yAt_win (j := jj) (by omega) (by omega) (by omega)
    subst e1
    rw [e2]
    obtain ⟨s', t', hL, hc, hg'⟩ :=
      gmid1_step kStep kTail k kRest kX kS ⟨hst, hly, hfl, hpa, Or.inr (Or.inl ⟨jj, _, _, hh,
        hw, hsa⟩)⟩ hh hw hsa false f
    refine ⟨s', t', hL, hc, Or.inl ?_⟩
    obtain ⟨a, b, c, d, hr'⟩ := hg'
    refine ⟨a, b, c, d, ?_⟩
    rcases hr' with ⟨-, -, -, -, -, h, -⟩ | ⟨j', y', lo', hv, ⟨u1, u2, u3⟩, hw', hs'⟩ |
      ⟨j', y', lo', hv, ⟨u1, u2, u3⟩, hw', hs'⟩
    · exact h.elim
    · exact Or.inr (Or.inl ⟨j', y', lo', hv, ⟨by rw [u2, u1], u3⟩, hw', hs'⟩)
    · exact Or.inr (Or.inr ⟨j', y', lo', hv, ⟨by rw [u2, u1], u3⟩, hw', hs'⟩)
  · have hj := gWin_range hw
    have e1 : y1 = winY Y jj := by
      rw [h1]; exact ceres_core.scan.yAt_win (j := jj) (by omega) (by omega) (by omega)
    have e38 : 38 ≤ jj.val → y2 = tailY t.1.1 (winY Y jj) false := by
      intro h38
      rw [h2]
      show _ = winY Y jj
      unfold ysAt winY ceres_core.oam_ys.yAt
      rw [show ceres_core.oam_ys.spriteOf (s.1.1.1.2.val + 1) = 39 by
          unfold ceres_core.oam_ys.spriteOf; split <;> omega,
        show min 39 (jj.val + 1) = 39 by omega]
    subst e1
    by_cases h38 : jj.val ≤ 38
    · obtain ⟨s', t', hL, hc, hg'⟩ :=
        gmid3_window_step kStep kTail kG k kRest kX kS hst hly hfl hpa hh h38 hw hsa y2 false
          (Or.inl rfl) e38 f
      refine ⟨s', t', hL, hc, Or.inl ?_⟩
      obtain ⟨a, b, c, d, hr'⟩ := hg'
      refine ⟨a, b, c, d, ?_⟩
      have next : ∀ j' : U8, j'.val = jj.val + 1 → y2 = winY Y j' := by
        intro j' hj'
        rw [h2]
        exact ceres_core.scan.yAt_win (j := j') (by omega) (by omega) (by omega)
      rcases hr' with ⟨-, -, -, -, -, h, -⟩ | ⟨j', y', lo', hv, ⟨u1, u2, u3⟩, hw', hs'⟩ |
        ⟨j', y', lo', hv, ⟨u1, u2, u3⟩, hw', hs'⟩
      · exact h.elim
      · exact Or.inr (Or.inl ⟨j', y', lo', hv, ⟨u2.trans (next j' u1), u3⟩, hw', hs'⟩)
      · exact Or.inr (Or.inr ⟨j', y', lo', hv, ⟨u2.trans (next j' u1), u3⟩, hw', hs'⟩)
    · by_cases h39 : jj.val = 39
      · have e : jj = 39#u8 := UScalar.eq_of_val_eq (by simpa using h39)
        subst e
        obtain ⟨s', t', hL, hc, hg'⟩ :=
          gmid3_39_step kStep kTail k kRest kX kS hst hly hfl hpa (by simpa using hh) hw hsa y2
            false (e38 (by simp)) f
        refine ⟨s', t', hL, hc, Or.inl ?_⟩
        obtain ⟨a, b, c, d, hr'⟩ := hg'
        refine ⟨a, b, c, d, ?_⟩
        have ew : winY Y 39#u8 = winY Y 40#u8 := by simp [winY]
        rcases hr' with ⟨-, -, -, -, -, h, -⟩ | ⟨j', y', lo', hv, ⟨u1, u2, u3⟩, hw', hs'⟩ |
          ⟨j', y', lo', hv, ⟨u1, u2, u3⟩, hw', hs'⟩
        · exact h.elim
        · exact Or.inr (Or.inl ⟨j', y', lo', hv, ⟨by rw [u2, u1]; exact ew, u3⟩, hw', hs'⟩)
        · exact Or.inr (Or.inr ⟨j', y', lo', hv, ⟨by rw [u2, u1]; exact ew, u3⟩, hw', hs'⟩)
      · have e : jj = 40#u8 := UScalar.eq_of_val_eq (by simp; omega)
        subst e
        obtain ⟨s', t', hL, hc, he⟩ :=
          gmid3_40_end kStep kTail kT k kRest kX kS hst hly hfl hpa (by simpa using hh) hw hsa y2
            (e38 (by simp)) f
        exact ⟨s', t', hL, hc, Or.inr he⟩

/-- The scan's start in `GPinR`: `gscan_starts`, the store at `-8` taking
any run. -/
theorem gpin_starts (Y : Std.Array U8 40#usize) {line oamX count ns held n0 c0 h}
    {p : NetPipeline} {o : NetOamLatches}
    (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns ⟨held, held⟩ = ok n0) (hce : ceres_at_line_end held = ok c0)
    (hh : h.val = -7) (hfl : FlagsAt (n0, h)) (hpa : PipeAt (p, h))
    (hsa : StoreAtD (rep o) false (n0, h) p o) :
    GPinR Y line oamX ((((n0, h), p), o), rep o) ((c0, h), rep o) := by
  obtain ⟨hp, hpv, hs⟩ := hsa
  have e : hp = (-8)#i32 := IScalar.eq_of_val_eq (by simp at hpv ⊢; omega)
  subst e
  refine ⟨rfl, hl, hfl, hpa, Or.inl ⟨0, pinYs Y, (false, false, false), by omega, by simp [hh],
    ⟨rfl, rfl⟩,
    ⟨count, ns, held, n0, c0, o, p.xs, hc, hl, hn, hce, rfl, hs, by simp [leadSoFar, gChain, trk],
      rfl⟩, ⟨_, hpv, hs⟩⟩⟩

end ceres_core.rest
