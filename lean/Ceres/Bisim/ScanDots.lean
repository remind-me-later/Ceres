import Ceres.Bisim.Scan
import Ceres.Bisim.OamYs
import Ceres.Bisim.Feedback
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# The OAM scan, a dot at a time

Kani proves the scan in pieces of a sprite's window, two dots
(`Scan.lean`: the lead-in, a window, the tail), and the outline's line
steps a dot at a time (`Sketch/Dmg.lean`). Here the scan is a block whose
step is a dot (`netScan`, `cerScan`): the netlist's two edges, from the
half dot its state holds, OAM giving a Y at each (`ScanIn`); ceres's read
of a sprite, at the dots that have one (`reads`: from `-3` to `153`, every
other dot).

A dot ends inside a window, where Kani relates nothing, so the pairs
between dots are those reached from a pair Kani does relate: a prefix of
the lead-in from the line's end (`LeadW`), or one or three of a window's
edges from a pair related at its boundary (`Mid1`, `Mid3`, on `Anchor`;
windows 39 and 40 are the tail's, from a pair related at 39). Kani's
claims give that these runs go through (`lead_ok`, `window_ok`, `tail_ok`)
and where they lead; `scan_dot_steps` is the dot as a block, from the line's
end (`scan_starts`) to the scan's last edge, `162` (`ScanEnd`), where the
netlist's slots hold ceres's first ten sprites (`scan_end_saves`).

The Ys a dot is given are its input, and OAM gives the same one over a
window (the CPU does not reach OAM in the scan): a dot given another is
the known difference (`ScanDotK`), as Kani's pieces take one Y a window.
The tail (`tail`) runs to edge `162` so that the scan's last dot is
whole; mode 3's first is `163` and `164`.
-/

namespace ceres_core.scan
open ceres_core.ppu.display.objects.relation

/-- An I32 sum in range, as a value. -/
theorem i32_add {x y : I32} (h1 : IScalar.min .I32 ≤ x.val + y.val)
    (h2 : x.val + y.val ≤ IScalar.max .I32) : ∃ z : I32, x + y = ok z ∧ z.val = x.val + y.val :=
  spec_ok_exists (IScalar.add_spec h1 h2)

/-- The netlist's two edges of a dot, from `h`, OAM giving `y1` then `y2`. -/
def edge2 (line : Line) (n : NetSide) (h : I32) (y1 y2 : U8) : Result NetSide := do
  let n1 ← net_edge n h line y1
  let h1 ← h + 1#i32
  net_edge n1 h1 line y2

/-- A window as its first edge, a dot's two and its last. -/
theorem net_window_split (n : NetSide) (line : Line) (j : U8) (y : U8) (hj : j.val ≤ 100)
    (h h1 h3 : I32) (hh : h.val = 4 * j.val - 2) (hh1 : h1.val = h.val + 1)
    (hh3 : h3.val = h.val + 3) :
    net_window n line j y = (do
      let n1 ← net_edge n h line y
      let n2 ← edge2 line n1 h1 y y
      net_edge n2 h3 line y) := by
  unfold net_window edge2
  obtain ⟨i, hi, hiv⟩ := spec_ok_exists
    (UScalar.hcast_inBounds_spec (tgt_ty := .I32) j (by scalar_tac))
  obtain ⟨i1, hi1, hi1v⟩ := spec_ok_exists
    (IScalar.mul_spec (x := 4#i32) (y := i) (by scalar_tac) (by scalar_tac))
  obtain ⟨h', hh', hh'v⟩ := spec_ok_exists
    (IScalar.sub_spec (x := i1) (y := 2#i32) (by scalar_tac) (by scalar_tac))
  have e0 : h' = h := IScalar.eq_of_val_eq (by scalar_tac)
  subst e0
  obtain ⟨a, ha, hav⟩ := i32_add (x := h') (y := 1#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨b, hb, hbv⟩ := i32_add (x := h') (y := 2#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨c, hc, hcv⟩ := i32_add (x := h') (y := 3#i32) (by scalar_tac) (by scalar_tac)
  obtain ⟨d, hd, hdv⟩ := i32_add (x := h1) (y := 1#i32) (by scalar_tac) (by scalar_tac)
  have e1 : a = h1 := IScalar.eq_of_val_eq (by scalar_tac)
  have e2 : d = b := IScalar.eq_of_val_eq (by scalar_tac)
  have e3 : c = h3 := IScalar.eq_of_val_eq (by scalar_tac)
  subst e1 e2 e3
  simp only [hi, hi1, hh', ha, hb, hc, hd, bind_ok]
  simp

/-- An I32 sum, given its value. -/
theorem i32_add_eq (x y z : I32) (hz : z.val = x.val + y.val)
    (h1 : IScalar.min .I32 ≤ x.val + y.val) (h2 : x.val + y.val ≤ IScalar.max .I32) :
    x + y = ok z := by
  obtain ⟨w, hw, hwv⟩ := i32_add h1 h2
  rw [hw, IScalar.eq_of_val_eq (hwv.trans hz.symm)]

/-- A dot's two edges, the second's half dot given. -/
theorem edge2_eq (line : Line) (n : NetSide) (h a : I32) (y1 y2 : U8)
    (ha : a.val = h.val + 1) (_hb : -1000 ≤ h.val ∧ h.val ≤ 1000) :
    edge2 line n h y1 y2 = (do let n1 ← net_edge n h line y1; net_edge n1 a line y2) := by
  unfold edge2
  rw [i32_add_eq h 1#i32 a (by scalar_tac) (by scalar_tac) (by scalar_tac)]
  simp

/-! ### The lead-in, a dot at a time -/

/-- The lead-in's dots, the half dot each starts at (`-7` to `3`). -/
def leadH : Nat → I32
  | 0 => (-7)#i32
  | 1 => (-5)#i32
  | 2 => (-3)#i32
  | 3 => (-1)#i32
  | 4 => 1#i32
  | _ => 3#i32

/-- The Ys OAM gives at a lead-in dot's two edges. -/
def leadYs (ys : LeadYs) : Nat → U8 × U8
  | 0 => (ys.y39, ys.y0)
  | 1 => (ys.y0, ys.y0)
  | 2 => (ys.y0, ys.y1)
  | 3 => (ys.y1, ys.y1)
  | 4 => (ys.y1, ys.y2)
  | _ => (ys.y2, ys.y2)

/-- The netlist's lead-in dot `k`: its two edges, but in the first dot
the latches hold `mid` after the line's first edge, if given (the CPU's
access to OAM opens them there, or holds off their precharge, before the
scan starts). -/
def leadStep (line : Line) (mid : Option ceres_netlist.oam.NetOamLatches) (ys : LeadYs) :
    Nat → NetSide → Result NetSide
  | 0, n => match mid with
    | some l => do
      let n1 ← net_edge n (-7)#i32 line ys.y39
      net_edge { n1 with latches := l } (-6)#i32 line ys.y0
    | none => edge2 line n (leadH 0) (leadYs ys 0).1 (leadYs ys 0).2
  | k + 1, n => edge2 line n (leadH (k + 1)) (leadYs ys (k + 1)).1 (leadYs ys (k + 1)).2

/-- The netlist over the lead-in's first `k` dots (up to 6). -/
def leadNet (line : Line) (n0 : NetSide) (mid : Option ceres_netlist.oam.NetOamLatches)
    (ys : LeadYs) : Nat → Result NetSide
  | 0 => ok n0
  | k + 1 => do
    let n ← leadNet line n0 mid ys k
    leadStep line mid ys k n

/-- A lead-in dot past the first, or the first as its edges leave it: its
two edges. -/
theorem leadStep_plain {line mid ys k n} (h : k ≠ 0 ∨ mid = none) :
    leadStep line mid ys k n = edge2 line n (leadH k) (leadYs ys k).1 (leadYs ys k).2 := by
  cases k with
  | zero => rcases h with h | rfl; · exact absurd rfl h
            rfl
  | succ k => rfl

/-- Whether ceres reads a sprite in the dot from half dot `h`: at `4k - 3`,
sprite `k`'s, from `-3` to `153` (`mapping-scan-reads`). -/
def reads (h : I32) : Bool := decide (h.val % 4 = 1 ∧ -3 ≤ h.val ∧ h.val ≤ 153)

/-- Ceres over the lead-in's first `k` dots: its reads of sprites 0 and 1,
in dots 2 and 4. -/
def leadCer (line : Line) (c0 : CeresSide) (ys : LeadYs) : Nat → Result CeresSide
  | 0 | 1 | 2 => ok c0
  | 3 | 4 => ceres_read c0 line ys.y0
  | _ => do let c ← ceres_read c0 line ys.y0; ceres_read c line ys.y1

/-- The lead-in, as its six dots, the edge `5` and ceres's three reads. -/
theorem lead_in_rest_dots (n0 n1 : NetSide) (c0 : CeresSide) (line : Line) (ys : LeadYs)
    (mid : Option ceres_netlist.oam.NetOamLatches)
    (h1 : net_edge n0 (-7)#i32 line ys.y39 = ok n1) :
    lead_in_rest { n1 with latches := mid.getD n1.latches } c0 line ys = (do
      let n ← leadNet line n0 mid ys 6
      let n' ← net_edge n 5#i32 line ys.y2
      let c ← leadCer line c0 ys 6
      let c' ← ceres_read c line ys.y2
      ok (n', c')) := by
  have a0 := i32_add_eq (-7)#i32 1#i32 (-6)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a1 := i32_add_eq (-5)#i32 1#i32 (-4)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a2 := i32_add_eq (-3)#i32 1#i32 (-2)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a3 := i32_add_eq (-1)#i32 1#i32 0#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a4 := i32_add_eq 1#i32 1#i32 2#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a5 := i32_add_eq 3#i32 1#i32 4#i32 (by simp) (by scalar_tac) (by scalar_tac)
  cases mid <;>
    simp [lead_in_rest, leadNet, leadStep, leadCer, leadH, leadYs, edge2, h1, a0, a1, a2, a3, a4,
      a5]

theorem lead_in_dots (n0 : NetSide) (c0 : CeresSide) (line : Line) (ys : LeadYs) :
    lead_in n0 c0 line ys = (do
      let n ← leadNet line n0 none ys 6
      let n' ← net_edge n 5#i32 line ys.y2
      let c ← leadCer line c0 ys 6
      let c' ← ceres_read c line ys.y2
      ok (n', c')) := by
  have a0 := i32_add_eq (-7)#i32 1#i32 (-6)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a1 := i32_add_eq (-5)#i32 1#i32 (-4)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a2 := i32_add_eq (-3)#i32 1#i32 (-2)#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a3 := i32_add_eq (-1)#i32 1#i32 0#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a4 := i32_add_eq 1#i32 1#i32 2#i32 (by simp) (by scalar_tac) (by scalar_tac)
  have a5 := i32_add_eq 3#i32 1#i32 4#i32 (by simp) (by scalar_tac) (by scalar_tac)
  simp [lead_in, lead_in_rest, leadNet, leadStep, leadCer, leadH, leadYs, edge2, a0, a1, a2, a3,
    a4, a5]

/-! ### What runs, from Kani's claims -/

/-- From the line's end, the lead-in runs, and leaves the pair related at
window 2 (`netlist_scan_lead_in`). -/
-- @assumes scan-lead-in-agrees
theorem lead_ok (kLead : KaniScanLeadIn) {count ns latches held line n0 c0}
    (mid : Option ceres_netlist.oam.NetOamLatches) (ys : LeadYs)
    (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns latches = ok n0) (hce : ceres_at_line_end held = ok c0) :
    ∃ N N' C C', leadNet line n0 mid ys 6 = ok N ∧ net_edge N 5#i32 line ys.y2 = ok N' ∧
      leadCer line c0 ys 6 = ok C ∧ ceres_read C line ys.y2 = ok C' ∧
      related N' C' line 2#u8 = ok true := by
  obtain ⟨n1, h1⟩ := lead_first_ok kLead ys hc hl hn
  obtain ⟨⟨N', C'⟩, hp, hr⟩ :=
    spec_ok_exists (lead_in_rest_related kLead (mid.getD n1.latches) hc hl hn h1 hce)
  rw [lead_in_rest_dots n0 n1 c0 line ys mid h1] at hp
  obtain ⟨N, hN, hp⟩ := bind_eq_ok hp
  obtain ⟨N1, hN1, hp⟩ := bind_eq_ok hp
  obtain ⟨C, hC, hp⟩ := bind_eq_ok hp
  obtain ⟨C1, hC1, hp⟩ := bind_eq_ok hp
  simp only [Result.ok.injEq, Prod.mk.injEq] at hp
  obtain ⟨rfl, rfl⟩ := hp
  exact ⟨N, N1, C, C1, hN, hN1, hC, hC1, hr⟩

/-- A prefix of a run that ends runs. -/
theorem leadNet_prefix {line n0 mid ys v} : ∀ {m k : Nat}, leadNet line n0 mid ys m = ok v →
    k ≤ m → ∃ u, leadNet line n0 mid ys k = ok u := by
  intro m
  induction m generalizing v with
  | zero => intro k h hk; exact ⟨v, by rw [Nat.le_zero.1 hk]; exact h⟩
  | succ m ih =>
    intro k h hk
    rcases Nat.lt_or_eq_of_le hk with hk | rfl
    · simp only [leadNet] at h
      obtain ⟨u, hu, -⟩ := bind_eq_ok h
      exact ih hu (by omega)
    · exact ⟨v, h⟩

/-- Ceres over a lead-in dot: its read, in dots 2 and 4. -/
theorem leadCer_succ (line : Line) (c0 : CeresSide) (ys : LeadYs) (k : Nat) (hk : k < 6) :
    leadCer line c0 ys (k + 1) = (do
      let c ← leadCer line c0 ys k
      if reads (leadH k) then ceres_read c line (leadYs ys k).1 else ok c) := by
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [leadCer, reads, leadH, leadYs]

/-- A window `j` from 2 to 38, from a related pair: it runs, and ceres's
read with it, into the pair related at `j + 1` (`netlist_scan_step`). -/
-- @assumes scan-step-agrees
theorem window_ok (kStep : KaniScanStep) {line j n0 c} (y : U8)
    (hr : related n0 c line j = ok true) (h2 : 2 ≤ j.val) (h38 : j.val ≤ 38) :
    ∃ n4 c', net_window n0 line j y = ok n4 ∧ ceres_read c line y = ok c' ∧
      ∀ j' : U8, j'.val = j.val + 1 → related n4 c' line j' = ok true := by
  obtain ⟨⟨n4, c'⟩, hs, hpost⟩ := spec_ok_exists (window kStep (y := y) hr h2 h38)
  unfold step at hs
  obtain ⟨n1, hn1, hs⟩ := bind_eq_ok hs
  obtain ⟨c1, hc1, hs⟩ := bind_eq_ok hs
  simp only [Result.ok.injEq, Prod.mk.injEq] at hs
  obtain ⟨rfl, rfl⟩ := hs
  exact ⟨n1, c1, hn1, hc1, hpost⟩

/-- From a pair related at window 39, the tail runs (`netlist_scan_tail`):
windows 39 and 40, then the edge `162`. -/
-- @assumes scan-tail-agrees
theorem tail_ok (kTail : KaniScanTail) {line m c} (hr : related m c line 39#u8 = ok true) :
    ∃ w39 w40 n, net_window m line 39#u8 c.latches.y = ok w39 ∧
      net_window w39 line 40#u8 c.latches.y = ok w40 ∧
      net_edge w40 162#i32 line c.latches.y = ok n := by
  obtain ⟨n, hn, -⟩ := spec_ok_exists (tail_saves kTail hr)
  unfold tail at hn
  obtain ⟨w39, h39, hn⟩ := bind_eq_ok hn
  obtain ⟨w40, h40, hn⟩ := bind_eq_ok hn
  exact ⟨w39, w40, n, h39, h40, hn⟩

/-- Ceres's latches hold the Y it read. -/
theorem read_latches {c line y c'} (h : ceres_read c line y = ok c') : c'.latches.y = y := by
  simp [ceres_read, ppu.display.objects.OamLatches.latch] at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨p, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq] at h
  rw [← h]

/-! ### The scan's dot as a block -/

/-- A dot's input: the Ys OAM gives at its two edges. -/
abbrev ScanIn := U8 × U8

/-- The netlist's dot: its two edges, from the half dot its state holds. -/
def netScan (line : Line) (s : NetSide × I32) (i : ScanIn) :
    Result (Unit × (NetSide × I32)) := do
  let n ← edge2 line s.1 s.2 i.1 i.2
  let h ← s.2 + 2#i32
  ok ((), (n, h))

/-- Ceres's dot: its read, at the dots that have one (`reads`). -/
def cerScan (line : Line) (s : CeresSide × I32) (i : ScanIn) :
    Result (Unit × (CeresSide × I32)) := do
  let c ← if reads s.2 then ceres_read s.1 line i.1 else ok s.1
  let h ← s.2 + 2#i32
  ok ((), (c, h))

/-- The netlist's dot, the half dots given. -/
theorem netScan_eq (line : Line) (n : NetSide) (h a b : I32) (i : ScanIn)
    (ha : a.val = h.val + 1) (hb : b.val = h.val + 2) (hr : -1000 ≤ h.val ∧ h.val ≤ 1000) :
    netScan line (n, h) i =
      (do let n1 ← net_edge n h line i.1; let n2 ← net_edge n1 a line i.2; ok ((), (n2, b))) := by
  unfold netScan
  rw [edge2_eq line n h a i.1 i.2 ha hr,
    i32_add_eq h 2#i32 b (by scalar_tac) (by scalar_tac) (by scalar_tac)]
  simp

/-- Ceres's dot, the half dot given. -/
theorem cerScan_eq (line : Line) (c : CeresSide) (h b : I32) (i : ScanIn)
    (hb : b.val = h.val + 2) (_hr : -1000 ≤ h.val ∧ h.val ≤ 1000) :
    cerScan line (c, h) i =
      (do let c' ← (if reads h then ceres_read c line i.1 else ok c); ok ((), (c', b))) := by
  unfold cerScan
  rw [i32_add_eq h 2#i32 b (by scalar_tac) (by scalar_tac) (by scalar_tac)]
  simp

/-- A half dot ahead, as a value. -/
theorem i32_next (h : I32) (k : Int) (hr : -1000 ≤ h.val ∧ h.val ≤ 1000) (hk : 0 ≤ k ∧ k ≤ 2) :
    ∃ a : I32, a.val = h.val + k := by
  obtain ⟨a, -, ha⟩ := i32_add (x := h) (y := IScalar.ofInt k (by scalar_tac))
    (by simp [IScalar.ofInt_val_eq]; scalar_tac) (by simp [IScalar.ofInt_val_eq]; scalar_tac)
  exact ⟨a, by simp [ha, IScalar.ofInt_val_eq]⟩

/-- Where window `j`'s pair comes from: Kani's relation at `j` (2 to 38);
at 39 too, with OAM giving sprite 39's Y again, as ceres latched it; at
40, window 39 run from there. -/
def Anchor (line : Line) (j : U8) (n0 : NetSide) (c : CeresSide) (y : U8) : Prop :=
  (2 ≤ j.val ∧ j.val ≤ 38 ∧ related n0 c line j = ok true) ∨
  (j = 39#u8 ∧ related n0 c line j = ok true ∧ y = c.latches.y) ∨
  (j = 40#u8 ∧ y = c.latches.y ∧
    ∃ m, related m c line 39#u8 = ok true ∧ net_window m line 39#u8 y = ok n0)

/-- From its anchor, window `j` runs. -/
theorem anchor_window (kStep : KaniScanStep) (kTail : KaniScanTail) {line j n0 c y}
    (ha : Anchor line j n0 c y) : ∃ n4, net_window n0 line j y = ok n4 := by
  rcases ha with ⟨h2, h38, hr⟩ | ⟨rfl, hr, rfl⟩ | ⟨rfl, rfl, m, hr, hw⟩
  · obtain ⟨n4, -, hn, -⟩ := window_ok kStep y hr h2 h38
    exact ⟨n4, hn⟩
  · obtain ⟨w39, -, -, h39, -⟩ := tail_ok kTail hr
    exact ⟨w39, h39⟩
  · obtain ⟨w39, w40, -, h39, h40, -⟩ := tail_ok kTail hr
    rw [hw, Result.ok.injEq] at h39
    subst h39
    exact ⟨w40, h40⟩

/-- Window `j`'s first edge run (at `4j - 2`), OAM giving `y`. -/
def Mid1 (line : Line) (j : U8) (n : NetSide) (c : CeresSide) (y : U8) : Prop :=
  ∃ n0 h0, Anchor line j n0 c y ∧ h0.val = 4 * (j.val : Int) - 2 ∧ net_edge n0 h0 line y = ok n

/-- Window `j`'s first three edges run (to `4j`), OAM giving `y`. -/
def Mid3 (line : Line) (j : U8) (n : NetSide) (c : CeresSide) (y : U8) : Prop :=
  ∃ n0 h0 h1, Anchor line j n0 c y ∧ h0.val = 4 * (j.val : Int) - 2 ∧
    h1.val = 4 * (j.val : Int) - 1 ∧
    (do let n1 ← net_edge n0 h0 line y; edge2 line n1 h1 y y) = ok n

/-- An anchor's window is 2 to 40. -/
theorem anchor_range {line j n0 c y} (ha : Anchor line j n0 c y) :
    2 ≤ j.val ∧ j.val ≤ 40 := by
  rcases ha with ⟨h2, h38, -⟩ | ⟨rfl, -⟩ | ⟨rfl, -⟩
  · omega
  · simp
  · simp

/-- From a window's first edge, a dot with the window's Y: its next two
edges, ceres reading nothing. -/
theorem mid1_dot (kStep : KaniScanStep) (kTail : KaniScanTail) {line j n c y} {h : I32}
    (hm : Mid1 line j n c y) (hh : h.val = 4 * (j.val : Int) - 1) :
    ∃ n' c' b, netScan line (n, h) (y, y) = ok ((), (n', b)) ∧
      cerScan line (c, h) (y, y) = ok ((), (c', b)) ∧ c' = c ∧
      b.val = 4 * (j.val : Int) + 1 ∧ Mid3 line j n' c' y := by
  obtain ⟨n0, h0, ha, hh0, hn⟩ := hm
  have hj := anchor_range ha
  obtain ⟨n4, hw⟩ := anchor_window kStep kTail ha
  obtain ⟨a, hav⟩ := i32_next h 1 (by constructor <;> omega) (by omega)
  obtain ⟨b, hbv⟩ := i32_next h 2 (by constructor <;> omega) (by omega)
  rw [net_window_split n0 line j y (by omega) h0 h b hh0 (by scalar_tac) (by scalar_tac)] at hw
  rw [hn, bind_ok] at hw
  obtain ⟨n', hn', -⟩ := bind_eq_ok hw
  have hr : reads h = false := by simp [reads, hh]
  refine ⟨n', c, b, ?_, ?_, rfl, by scalar_tac, n0, h0, h, ha, hh0, hh, by simp [hn, hn']⟩
  · rw [netScan_eq line n h a b (y, y) hav hbv (by scalar_tac)]
    rw [edge2_eq line n h a y y hav (by scalar_tac)] at hn'
    simp only at hn' ⊢
    obtain ⟨n1, hn1, hn'⟩ := bind_eq_ok hn'
    simp [hn1, hn']
  · rw [cerScan_eq line c h b (y, y) hbv (by scalar_tac), hr]
    simp

/-- A window that runs, its first edge does. -/
theorem window_first {line n0 j y n4} {h0 : I32} (hw : net_window n0 line j y = ok n4)
    (hj : j.val ≤ 100) (hh0 : h0.val = 4 * (j.val : Int) - 2) :
    ∃ n1, net_edge n0 h0 line y = ok n1 := by
  obtain ⟨h1, hh1⟩ := i32_next h0 1 (by constructor <;> omega) (by omega)
  obtain ⟨h3, hh3⟩ := i32_next h0 2 (by constructor <;> omega) (by omega)
  obtain ⟨h3', hh3'⟩ := i32_next h3 1 (by constructor <;> omega) (by omega)
  rw [net_window_split n0 line j y hj h0 h1 h3' hh0 hh1 (by omega)] at hw
  obtain ⟨n1, hn1, -⟩ := bind_eq_ok hw
  exact ⟨n1, hn1⟩

/-- A window that runs, from its first three edges: its last. -/
theorem window_last {line n0 j y n4 n} {h0 h1 h : I32} (hw : net_window n0 line j y = ok n4)
    (hj : j.val ≤ 100) (hh0 : h0.val = 4 * (j.val : Int) - 2) (hh1 : h1.val = 4 * (j.val : Int) - 1)
    (hh : h.val = 4 * (j.val : Int) + 1)
    (hn : (do let n1 ← net_edge n0 h0 line y; edge2 line n1 h1 y y) = ok n) :
    net_edge n h line y = ok n4 := by
  rw [net_window_split n0 line j y hj h0 h1 h (by omega) (by omega) (by omega)] at hw
  obtain ⟨n1, hn1, hn⟩ := bind_eq_ok hn
  simp only [hn1, bind_ok, hn] at hw
  exact hw

/-- The scan's end: windows 39 and 40 and the edge `162` run, from a pair
related at 39. -/
def Ended (line : Line) (n : NetSide) (c : CeresSide) : Prop :=
  ∃ m, related m c line 39#u8 = ok true ∧ tail m line c.latches.y = ok n

/-- From a window's third edge, a dot with the window's Y, and the next
window's (the same past 38): the window's last edge, ceres's read of its
sprite (up to 38), and the next window's first edge; or, after window 40,
the scan's last edge. -/
theorem mid3_dot (kStep : KaniScanStep) (kTail : KaniScanTail) {line j n c y} {h : I32}
    (hm : Mid3 line j n c y) (hh : h.val = 4 * (j.val : Int) + 1) (y2 : U8)
    (hf : 38 ≤ j.val → y2 = y) :
    ∃ n' c' b, netScan line (n, h) (y, y2) = ok ((), (n', b)) ∧
      cerScan line (c, h) (y, y2) = ok ((), (c', b)) ∧ b.val = 4 * (j.val : Int) + 3 ∧
      ((∃ j' : U8, j'.val = j.val + 1 ∧ Mid1 line j' n' c' y2) ∨
        (j.val = 40 ∧ Ended line n' c')) := by
  obtain ⟨n0, h0, h1, ha, hh0, hh1, hn⟩ := hm
  have hj := anchor_range ha
  obtain ⟨a, hav⟩ := i32_next h 1 (by constructor <;> omega) (by omega)
  obtain ⟨b, hbv⟩ := i32_next h 2 (by constructor <;> omega) (by omega)
  have hnet : ∀ n4 n5, net_edge n h line y = ok n4 → net_edge n4 a line y2 = ok n5 →
      netScan line (n, h) (y, y2) = ok ((), (n5, b)) := by
    intro n4 n5 h4 h5
    rw [netScan_eq line n h a b (y, y2) hav hbv (by constructor <;> omega)]
    simp [h4, h5]
  have hab : a.val = 4 * ((j.val + 1 : Nat) : Int) - 2 := by push_cast; omega
  rcases ha with ⟨h2, h38, hr⟩ | ⟨rfl, hr, hy⟩ | ⟨rfl, hy, m, hr, hw0⟩
  · -- Kani's window: ceres reads its sprite, the pair is related at `j + 1`.
    obtain ⟨n4, c', hw, hc, hr'⟩ := window_ok kStep y hr h2 h38
    have h4 := window_last hw (by omega) hh0 hh1 hh hn
    have hrd : reads h = true := by simp [reads, hh]; omega
    have hcer : cerScan line (c, h) (y, y2) = ok ((), (c', b)) := by
      rw [cerScan_eq line c h b (y, y2) hbv (by constructor <;> omega), hrd]
      simp [hc]
    obtain ⟨j', hj', hj'v⟩ := spec_ok_exists (U8.add_spec (x := j) (y := 1#u8) (by scalar_tac))
    have hj'1 : j'.val = j.val + 1 := by simpa using hj'v
    have hr1 := hr' j' hj'1
    by_cases h37 : j.val ≤ 37
    · obtain ⟨n7, -, h7, -⟩ := window_ok kStep y2 hr1 (by omega) (by omega)
      obtain ⟨n6, h6⟩ := window_first (h0 := a) h7 (by omega) (by rw [hj'1]; exact hab)
      refine ⟨n6, c', b, hnet n4 n6 h4 h6, hcer, by omega, Or.inl ⟨j', hj'1, n4, a, ?_, ?_, h6⟩⟩
      · exact Or.inl ⟨by omega, by omega, hr1⟩
      · rw [hj'1]; exact hab
    · have h39 : j' = 39#u8 := UScalar.eq_of_val_eq (by simp; omega)
      subst h39
      have hy2 := hf (by omega)
      subst hy2
      have hlat := read_latches hc
      obtain ⟨w39, w40, nf, hw39, -, -⟩ := tail_ok kTail hr1
      rw [hlat] at hw39
      obtain ⟨n6, h6⟩ := window_first (h0 := a) hw39 (by simp) (by simp; omega)
      refine ⟨n6, c', b, hnet n4 n6 h4 h6, hcer, by omega,
        Or.inl ⟨39#u8, hj'1, n4, a, Or.inr (Or.inl ⟨rfl, hr1, hlat.symm⟩), by simp; omega, h6⟩⟩
  · -- Window 39, the tail's: no read; window 40 starts.
    subst hy
    have hy2 := hf (by simp)
    subst hy2
    obtain ⟨w39, w40, nf, hw39, hw40, -⟩ := tail_ok kTail hr
    have h4 := window_last hw39 (by simp) hh0 hh1 hh hn
    obtain ⟨n6, h6⟩ := window_first (h0 := a) hw40 (by simp) (by simp at hh ⊢; omega)
    have hrd : reads h = false := by simp [reads, hh]
    refine ⟨n6, c, b, hnet w39 n6 h4 h6, ?_, by omega,
      Or.inl ⟨40#u8, by simp, w39, a, Or.inr (Or.inr ⟨rfl, rfl, n0, hr, hw39⟩),
        by simp at hh ⊢; omega,
        h6⟩⟩
    rw [cerScan_eq line c h b _ hbv (by constructor <;> omega), hrd]
    simp
  · -- Window 40: no read; the scan's last edge, `162`.
    subst hy
    have hy2 := hf (by simp)
    subst hy2
    obtain ⟨w39, w40, nf, hw39, hw40, hf162⟩ := tail_ok kTail hr
    rw [hw0, Result.ok.injEq] at hw39
    subst hw39
    have h4 := window_last hw40 (by simp) hh0 hh1 hh hn
    have ha162 : a = 162#i32 := IScalar.eq_of_val_eq (by simp at hh ⊢; omega)
    subst ha162
    have hrd : reads h = false := by simp [reads, hh]
    refine ⟨nf, c, b, hnet w40 nf h4 hf162, ?_, by omega, Or.inr ⟨by simp, m, hr, ?_⟩⟩
    · rw [cerScan_eq line c h b _ hbv (by constructor <;> omega), hrd]
      simp
    · simp [tail, hw0, hw40, hf162]

/-- The lead-in after `k` dots, from the line's end (the line before's
scan ended with any count), OAM giving `ys`, the latches after the line's
first edge any (`mid`). -/
def LeadW (line : Line) (k : Nat) (n : NetSide) (c : CeresSide) (ys : LeadYs) : Prop :=
  ∃ count ns latches mid held n0 c0, count ≤ ceres_netlist.oam_scan.SLOTS ∧ line.ly < 144#u8 ∧
    net_at_line_end count ns latches = ok n0 ∧ ceres_at_line_end held = ok c0 ∧
    leadNet line n0 mid ys k = ok n ∧ leadCer line c0 ys k = ok c

/-- The Ys the lead-in's dot `k` must be given: those of the sprites whose
window it is in (a new window's are any). -/
def leadFits (k : Nat) (ys : LeadYs) (i : ScanIn) : Prop :=
  match k with
  | 0 => True
  | 2 => i.1 = ys.y0
  | 4 => i.1 = ys.y1
  | 6 => i.1 = ys.y2
  | _ => i = leadYs ys k

/-- The lead-in's Ys with dot `k`'s new ones. -/
def ysNext (k : Nat) (ys : LeadYs) (i : ScanIn) : LeadYs :=
  match k with
  | 0 => { ys with y39 := i.1, y0 := i.2 }
  | 2 => { ys with y1 := i.2 }
  | 4 => { ys with y2 := i.2 }
  | _ => ys

theorem ysNext_fits {k ys i} (hk : k < 6) (hf : leadFits k ys i) :
    leadYs (ysNext k ys i) k = i := by
  obtain ⟨i1, i2⟩ := i
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp_all [leadFits, ysNext, leadYs]

theorem ysNext_same {line k n c ys} (i : ScanIn) (hk : k < 6) (hw : LeadW line k n c ys) :
    LeadW line k n c (ysNext k ys i) := by
  obtain ⟨count, ns, latches, mid, held, n0, c0, hc, hl, hn, hce, hN, hC⟩ := hw
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ =>
    exact ⟨count, ns, latches, mid, held, n0, c0, hc, hl, hn, hce,
      by simpa [ysNext, leadNet, leadStep, leadYs] using hN, by simpa [ysNext, leadCer] using hC⟩

theorem leadCer_prefix {line c0 ys C} (h6 : leadCer line c0 ys 6 = ok C) (k : Nat) (hk : k ≤ 6) :
    ∃ c, leadCer line c0 ys k = ok c := by
  simp only [leadCer] at h6
  obtain ⟨c1, hc1, -⟩ := bind_eq_ok h6
  match k, hk with
  | 0, _ | 1, _ | 2, _ => exact ⟨c0, rfl⟩
  | 3, _ | 4, _ => exact ⟨c1, hc1⟩
  | 5, _ | 6, _ => exact ⟨C, by simp only [leadCer]; exact h6⟩

theorem leadH_val (k : Nat) (hk : k < 6) : (leadH k).val = 2 * (k : Int) - 7 := by
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ => simp [leadH]

/-- A lead-in dot but the last, with Ys that fit: both sides step, into
the lead-in a dot on. -/
-- @assumes scan-lead-in-agrees
theorem lead_dot (kLead : KaniScanLeadIn) {line k n c ys} {h : I32} (i : ScanIn) (hk : k < 6)
    (hw : LeadW line k n c ys) (hh : h.val = 2 * (k : Int) - 7) (hf : leadFits k ys i) :
    ∃ n' c' b ys', netScan line (n, h) i = ok ((), (n', b)) ∧
      cerScan line (c, h) i = ok ((), (c', b)) ∧ b.val = 2 * ((k + 1 : Nat) : Int) - 7 ∧
      LeadW line (k + 1) n' c' ys' ∧ ys' = ysNext k ys i := by
  have hw' := ysNext_same i hk hw
  have hi := ysNext_fits hk hf
  generalize hy : ysNext k ys i = ys' at hw' hi
  obtain ⟨count, ns, latches, mid0, held, n0, c0, hc, hl, hn, hce, hN, hC⟩ := hw'
  -- The first dot runs as its edges leave the latches: before it, `mid`
  -- has not been taken.
  have hmid : ∃ mid, leadNet line n0 mid ys' k = ok n ∧ (k ≠ 0 ∨ mid = none) := by
    by_cases h0 : k = 0
    · subst h0; exact ⟨none, by simpa [leadNet] using hN, Or.inr rfl⟩
    · exact ⟨mid0, hN, Or.inl h0⟩
  clear hN
  obtain ⟨mid, hN, hpl⟩ := hmid
  obtain ⟨N, -, C, -, hN6, -, hC6, -, -⟩ := lead_ok kLead mid ys' hc hl hn hce
  obtain ⟨n', hn'⟩ := leadNet_prefix hN6 (k := k + 1) (by omega)
  obtain ⟨c', hc'⟩ := leadCer_prefix hC6 (k + 1) (by omega)
  have hH : h = leadH k := IScalar.eq_of_val_eq (by rw [leadH_val k hk]; exact hh)
  subst hH
  obtain ⟨b, hbv⟩ := i32_next (leadH k) 2 (by rw [leadH_val k hk]; constructor <;> omega) (by omega)
  rw [leadNet, hN, bind_ok, leadStep_plain hpl, hi] at hn'
  rw [leadCer_succ line c0 ys' k hk, hC, bind_ok, hi] at hc'
  refine ⟨n', c', b, ys', ?_, ?_, by rw [hbv, leadH_val k hk]; push_cast; omega,
    ⟨count, ns, latches, mid, held, n0, c0, hc, hl, hn, hce, ?_, ?_⟩, rfl⟩
  · unfold netScan
    rw [hn', bind_ok, i32_add_eq _ 2#i32 b hbv (by scalar_tac) (by scalar_tac)]
    simp
  · unfold cerScan
    rw [hc', bind_ok, i32_add_eq _ 2#i32 b hbv (by scalar_tac) (by scalar_tac)]
    simp
  · rw [leadNet, hN, bind_ok, leadStep_plain hpl, hi]; exact hn'
  · rw [leadCer_succ line c0 ys' k hk, hC, bind_ok, hi]; exact hc'

/-- The lead-in's last dot, with sprite 2's Y: its edge `5` and ceres's
read of sprite 2 end the lead-in, related at window 2; then window 2's
first edge. -/
-- @assumes scan-lead-in-agrees
-- @assumes scan-step-agrees
theorem lead_last (kLead : KaniScanLeadIn) (kStep : KaniScanStep) {line n c ys} {h : I32}
    (i : ScanIn) (hw : LeadW line 6 n c ys) (hh : h.val = 5) (hf : i.1 = ys.y2) :
    ∃ n' c' b, netScan line (n, h) i = ok ((), (n', b)) ∧
      cerScan line (c, h) i = ok ((), (c', b)) ∧ b.val = 7 ∧ Mid1 line 2#u8 n' c' i.2 := by
  obtain ⟨count, ns, latches, mid, held, n0, c0, hc, hl, hn, hce, hN, hC⟩ := hw
  obtain ⟨N, N', C, C', hN6, hN', hC6, hC', hr⟩ := lead_ok kLead mid ys hc hl hn hce
  rw [hN, Result.ok.injEq] at hN6
  rw [hC, Result.ok.injEq] at hC6
  subst hN6 hC6
  obtain ⟨n7, -, h7, -⟩ := window_ok kStep i.2 hr (by simp) (by simp)
  obtain ⟨a, hav⟩ := i32_next h 1 (by constructor <;> omega) (by omega)
  obtain ⟨b, hbv⟩ := i32_next h 2 (by constructor <;> omega) (by omega)
  obtain ⟨n6, h6⟩ := window_first (h0 := a) h7 (by simp) (by simp; omega)
  have h5 : h = 5#i32 := IScalar.eq_of_val_eq (by simp [hh])
  subst h5
  have hrd : reads 5#i32 = true := by simp [reads]
  refine ⟨n6, C', b, ?_, ?_, by omega, N', a, Or.inl ⟨by simp, by simp, hr⟩, by simp; omega, h6⟩
  · rw [netScan_eq line n 5#i32 a b i hav hbv (by simp)]
    simp [hf, hN', h6]
  · rw [cerScan_eq line c 5#i32 b i hbv (by simp), hrd]
    simp [hf, hC']

/-! ### The scan, a dot at a time -/

/-- The scan's pairs between its dots: at the same half dot, the next
edge's, in the lead-in (a prefix of it from the line's end) or in a
window (one or three of its edges run from its anchor). -/
def ScanRel (line : Line) (s : NetSide × I32) (t : CeresSide × I32) : Prop :=
  s.2 = t.2 ∧
    ((∃ (k : Nat) (ys : LeadYs), k ≤ 6 ∧ s.2.val = 2 * (k : Int) - 7 ∧ LeadW line k s.1 t.1 ys) ∨
      (∃ j y, s.2.val = 4 * (j.val : Int) - 1 ∧ Mid1 line j s.1 t.1 y) ∨
      (∃ j y, s.2.val = 4 * (j.val : Int) + 1 ∧ Mid3 line j s.1 t.1 y))

/-- The scan ended: its last edge, `162`, run, the next is mode 3's. -/
def ScanEnd (line : Line) (s : NetSide × I32) (t : CeresSide × I32) : Prop :=
  s.2 = t.2 ∧ s.2.val = 163 ∧ Ended line s.1 t.1

/-- The scan's known differences: OAM gives a dot a Y that is not the one
of the window it is in. -/
-- @difference-unshown
def ScanDotK (line : Line) (s : NetSide × I32) (t : CeresSide × I32) (i _ : ScanIn) : Prop :=
  let c := t.1
  (∃ (k : Nat) (ys : LeadYs), k ≤ 6 ∧ s.2.val = 2 * (k : Int) - 7 ∧
      LeadW line k s.1 c ys ∧ ¬ leadFits k ys i) ∨
    (∃ j y, s.2.val = 4 * (j.val : Int) - 1 ∧ Mid1 line j s.1 c y ∧ i ≠ (y, y)) ∨
    (∃ j y, s.2.val = 4 * (j.val : Int) + 1 ∧ Mid3 line j s.1 c y ∧
      ¬ (i.1 = y ∧ (38 ≤ j.val → i.2 = y)))

/-- The scan's dot as a block: from the pairs `ScanRel` relates, a dot
leaves them related, or, at the scan's end, ended. -/
-- @assumes scan-lead-in-agrees
-- @assumes scan-step-agrees
-- @assumes scan-tail-agrees
theorem scan_dot_steps (kStep : KaniScanStep) (kLead : KaniScanLeadIn) (kTail : KaniScanTail)
    (line : Line) :
    StepsInto (netScan line) (cerScan line) (fun i j => i = j) (fun _ _ => True) (ScanDotK line)
      (ScanRel line) (fun s t => ScanRel line s t ∨ ScanEnd line s t) := by
  rintro ⟨n, h⟩ ⟨c, h'⟩ ⟨hh', hr⟩ i _ rfl
  simp only at hh' hr
  subst hh'
  rcases hr with ⟨k, ys, hk, hh, hw⟩ | ⟨j, y, hh, hm⟩ | ⟨j, y, hh, hm⟩
  · by_cases hf : leadFits k ys i
    · right
      rcases Nat.lt_or_eq_of_le hk with hk6 | rfl
      · obtain ⟨n', c', b, ys', hn, hc, hb, hw', -⟩ := lead_dot kLead i hk6 hw hh hf
        exact ⟨(), (n', b), (), (c', b), hn, hc, trivial,
          Or.inl ⟨rfl, Or.inl ⟨k + 1, ys', hk6, hb, hw'⟩⟩⟩
      · obtain ⟨n', c', b, hn, hc, hb, hm'⟩ := lead_last kLead kStep i hw (by simpa using hh) hf
        exact ⟨(), (n', b), (), (c', b), hn, hc, trivial,
          Or.inl ⟨rfl, Or.inr (Or.inl ⟨2#u8, i.2, by simp [hb], hm'⟩)⟩⟩
    · exact Or.inl (Or.inl ⟨k, ys, hk, hh, hw, hf⟩)
  · by_cases hf : i = (y, y)
    · subst hf
      obtain ⟨n', c', b, hn, hc, rfl, hb, hm'⟩ := mid1_dot kStep kTail hm hh
      exact Or.inr ⟨(), (n', b), (), (c', b), hn, hc, trivial,
        Or.inl ⟨rfl, Or.inr (Or.inr ⟨j, y, hb, hm'⟩)⟩⟩
    · exact Or.inl (Or.inr (Or.inl ⟨j, y, hh, hm, hf⟩))
  · by_cases hf : i.1 = y ∧ (38 ≤ j.val → i.2 = y)
    · obtain ⟨i1, i2⟩ := i
      obtain ⟨rfl, hf2⟩ := hf
      obtain ⟨n', c', b, hn, hc, hb, hnext⟩ := mid3_dot kStep kTail hm hh i2 hf2
      refine Or.inr ⟨(), (n', b), (), (c', b), hn, hc, trivial, ?_⟩
      rcases hnext with ⟨j', hj', hm'⟩ | ⟨h40, he⟩
      · exact Or.inl ⟨rfl, Or.inr (Or.inl ⟨j', i2, by rw [hb, hj']; push_cast; ring, hm'⟩)⟩
      · exact Or.inr ⟨rfl, by rw [hb, h40]; rfl, he⟩
    · exact Or.inl (Or.inr (Or.inr ⟨j, y, hh, hm, hf⟩))

/-- The scan's start: from the line's end, at half dot `-7`. -/
theorem scan_starts {count ns latches held line n0 c0} {h : I32} (ys : LeadYs)
    (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns latches = ok n0) (hce : ceres_at_line_end held = ok c0)
    (hh : h.val = -7) : ScanRel line (n0, h) (c0, h) :=
  ⟨rfl, Or.inl ⟨0, ys, by omega, by simp [hh], count, ns, latches, none, held, n0, c0, hc, hl, hn,
    hce, rfl, rfl⟩⟩

/-- The scan's end: the netlist's slots hold ceres's first ten sprites on
the line, and its scan has stopped (`netlist_scan_tail`). -/
-- @assumes scan-tail-agrees
theorem scan_end_saves (kTail : KaniScanTail) {line s t} (he : ScanEnd line s t) :
    slots_are s.1 t.1 t.1.found = ok true ∧ ¬ s.1.scan.scanning := by
  obtain ⟨-, -, m, hr, ht⟩ := he
  have hs := tail_saves kTail hr
  rw [ht, WP.spec_ok] at hs
  exact hs

/-! ### The scan on OAM's Ys

The netlist's line gives its scan the Ys of its copy of OAM (`ysAt`), and
OAM is not written in the scan: each window is given one sprite's Y, the
lead-in the Ys of sprites 39 and 0 to 2. Pinned to them (`ScanRelY`), the
scan's dot always steps: the Ys fit each window by construction, and the
known difference (`ScanDotK`) does not arise. -/

open ceres_core.oam_ys (yAt spriteOf)

/-- OAM's Ys as the lead-in takes them: sprite 39's (OAM's address still the
last line's last index), then sprites 0 to 2's. -/
def pinYs (Y : Std.Array U8 40#usize) : LeadYs := ⟨Y.val[39]!, Y.val[0]!, Y.val[1]!, Y.val[2]!⟩

/-- Window `j`'s Y: sprite `j + 1`'s, sprite 39's from window 38 on. -/
def winY (Y : Std.Array U8 40#usize) (j : U8) : U8 := Y.val[min 39 (j.val + 1)]!

/-- The Ys OAM gives the scan's dot from `h`. -/
def ysAt (Y : Std.Array U8 40#usize) (h : I32) : ScanIn := (yAt Y h.val, yAt Y (h.val + 1))

/-- The scan's relation with OAM's Ys `Y`: `ScanRel`'s, each window given
its sprite's Y and the lead-in its sprites'. -/
def ScanRelY (Y : Std.Array U8 40#usize) (line : Line) (s : NetSide × I32)
    (t : CeresSide × I32) : Prop :=
  s.2 = t.2 ∧
    ((∃ k : Nat, k ≤ 6 ∧ s.2.val = 2 * (k : Int) - 7 ∧ LeadW line k s.1 t.1 (pinYs Y)) ∨
      (∃ j, s.2.val = 4 * (j.val : Int) - 1 ∧ Mid1 line j s.1 t.1 (winY Y j)) ∨
      (∃ j, s.2.val = 4 * (j.val : Int) + 1 ∧ Mid3 line j s.1 t.1 (winY Y j)))

theorem ScanRelY.rel {Y line s t} (h : ScanRelY Y line s t) : ScanRel line s t := by
  obtain ⟨hh, h⟩ := h
  refine ⟨hh, ?_⟩
  rcases h with ⟨k, hk, hs, hw⟩ | ⟨j, hs, hm⟩ | ⟨j, hs, hm⟩
  · exact Or.inl ⟨k, pinYs Y, hk, hs, hw⟩
  · exact Or.inr (Or.inl ⟨j, winY Y j, hs, hm⟩)
  · exact Or.inr (Or.inr ⟨j, winY Y j, hs, hm⟩)

/-- In a window `j` (its edges `4j - 2` to `4j + 1`), OAM gives sprite
`j + 1`'s Y, up to 39. -/
theorem spriteOf_win {h : Int} {j : Nat} (hlo : 4 * (j : Int) - 2 ≤ h) (hhi : h ≤ 4 * (j : Int) + 1)
    (hj : 1 ≤ j) : spriteOf h = min 39 (j + 1) := by
  unfold spriteOf
  have hq : (h + 6) / 4 = ((j + 1 : Nat) : Int) := by omega
  split
  · omega
  · rw [hq, Int.toNat_natCast]

theorem yAt_win {Y : Std.Array U8 40#usize} {h : Int} {j : U8} (hlo : 4 * (j.val : Int) - 2 ≤ h)
    (hhi : h ≤ 4 * (j.val : Int) + 1) (hj : 1 ≤ j.val) : yAt Y h = winY Y j := by
  unfold yAt winY
  rw [spriteOf_win hlo hhi hj]

/-- The lead-in's dots `k` (from `2k - 7`) are given its Ys. -/
theorem lead_pinned {Y : Std.Array U8 40#usize} {k : Nat} {h : I32} (hk : k < 6)
    (hh : h.val = 2 * (k : Int) - 7) :
    leadFits k (pinYs Y) (ysAt Y h) ∧ ysNext k (pinYs Y) (ysAt Y h) = pinYs Y := by
  unfold ysAt
  rw [hh]
  match k, hk with
  | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ =>
    refine ⟨?_, ?_⟩ <;> simp [leadFits, leadYs, ysNext, pinYs, yAt, spriteOf]

/-- The scan's dot on OAM's Ys: from the pairs `ScanRelY` relates, it leaves
them so related, or, at the scan's end, ended. -/
-- @assumes scan-lead-in-agrees
-- @assumes scan-step-agrees
-- @assumes scan-tail-agrees
theorem scan_dot_pinned (kStep : KaniScanStep) (kLead : KaniScanLeadIn) (kTail : KaniScanTail)
    (Y : Std.Array U8 40#usize) (line : Line) {n : NetSide} {c : CeresSide} {h : I32}
    (hr : ScanRelY Y line (n, h) (c, h)) :
    ∃ n' c' b, netScan line (n, h) (ysAt Y h) = ok ((), (n', b)) ∧
      cerScan line (c, h) (ysAt Y h) = ok ((), (c', b)) ∧
      (ScanRelY Y line (n', b) (c', b) ∨ ScanEnd line (n', b) (c', b)) := by
  obtain ⟨-, hr⟩ := hr
  simp only at hr
  rcases hr with ⟨k, hk, hh, hw⟩ | ⟨j, hh, hm⟩ | ⟨j, hh, hm⟩
  · rcases Nat.lt_or_eq_of_le hk with hk6 | rfl
    · obtain ⟨hf, hy⟩ := lead_pinned (Y := Y) hk6 hh
      obtain ⟨n', c', b, ys', hn, hc, hb, hw', hys⟩ := lead_dot kLead (ysAt Y h) hk6 hw hh hf
      rw [hys, hy] at hw'
      exact ⟨n', c', b, hn, hc, Or.inl ⟨rfl, Or.inl ⟨k + 1, hk6, hb, hw'⟩⟩⟩
    · have hh5 : h.val = 5 := by simpa using hh
      have hf : (ysAt Y h).1 = (pinYs Y).y2 := by
        simp [ysAt, hh5, pinYs, yAt, spriteOf]
      obtain ⟨n', c', b, hn, hc, hb, hm'⟩ := lead_last kLead kStep (ysAt Y h) hw (by simpa using hh) hf
      have h2 : (ysAt Y h).2 = winY Y 2#u8 := by
        simp [ysAt, hh5, winY, yAt, spriteOf]
      rw [h2] at hm'
      exact ⟨n', c', b, hn, hc, Or.inl ⟨rfl, Or.inr (Or.inl ⟨2#u8, by simp [hb], hm'⟩)⟩⟩
  · have hj := anchor_range hm.choose_spec.choose_spec.1
    have hi : ysAt Y h = (winY Y j, winY Y j) := by
      unfold ysAt
      rw [yAt_win (j := j) (by omega) (by omega) (by omega),
        yAt_win (j := j) (by omega) (by omega) (by omega)]
    rw [hi]
    obtain ⟨n', c', b, hn, hc, rfl, hb, hm'⟩ := mid1_dot kStep kTail hm hh
    exact ⟨n', c', b, hn, hc, Or.inl ⟨rfl, Or.inr (Or.inr ⟨j, hb, hm'⟩)⟩⟩
  · have hj := anchor_range hm.choose_spec.choose_spec.choose_spec.1
    have h1 : (ysAt Y h).1 = winY Y j := yAt_win (j := j) (by omega) (by omega) (by omega)
    have h2 : 38 ≤ j.val → (ysAt Y h).2 = winY Y j := by
      intro h38
      unfold ysAt winY yAt
      rw [show spriteOf (h.val + 1) = 39 by unfold spriteOf; split <;> omega,
        show min 39 (j.val + 1) = 39 by omega]
    have hi : ysAt Y h = (winY Y j, (ysAt Y h).2) := by rw [← h1]
    rw [hi]
    obtain ⟨n', c', b, hn, hc, hb, hnext⟩ := mid3_dot kStep kTail hm hh (ysAt Y h).2
      (fun h38 => h2 h38)
    refine ⟨n', c', b, hn, hc, ?_⟩
    rcases hnext with ⟨j'', hj'', hm'⟩ | ⟨h40, he⟩
    · have h3 : (ysAt Y h).2 = winY Y j'' := by
        have hv : h.val + 1 = 4 * (j''.val : Int) - 2 := by omega
        exact yAt_win (j := j'') (by omega) (by omega) (by omega)
      rw [h3] at hm'
      exact Or.inl ⟨rfl, Or.inr (Or.inl ⟨j'', by rw [hb, hj'']; push_cast; ring, hm'⟩)⟩
    · exact Or.inr ⟨rfl, by rw [hb, h40]; rfl, he⟩

/-- The scan's start on OAM's Ys: from the line's end, at half dot `-7`. -/
theorem scan_starts_pinned {count ns latches held line n0 c0} {h : I32} (Y : Std.Array U8 40#usize)
    (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns latches = ok n0) (hce : ceres_at_line_end held = ok c0)
    (hh : h.val = -7) : ScanRelY Y line (n0, h) (c0, h) :=
  ⟨rfl, Or.inl ⟨0, by omega, by simp [hh], count, ns, latches, none, held, n0, c0, hc, hl, hn, hce,
    rfl, rfl⟩⟩

/-! ### The scan's first edge, whatever the latches

From the line's end, whatever OAM's latches hold after the line's first
edge (the CPU's access to OAM there), the edge `-6` and the store's edge
after it leave the side as from the latches that edge left, but for the
latches, and the pipeline's X alike (`netlist_scan_first_dot_latches`). -/

/-- What Kani proves of the scan's first edge (`netlist_scan_first_dot_latches`). -/
-- @kani ppu::display::objects::bisim::netlist_scan_first_dot_latches
def KaniFirstDot : Prop :=
  ∀ count ns latches mid line y39 y0 xs odd odd_mid x,
    first_dot_latches_only count ns latches mid line y39 y0 xs odd odd_mid x = ok true

theorem same_slot_iff (o o1 : Option Std.U8) :
    same_slot o o1 = ok (decide (o = o1)) := by
  unfold same_slot
  cases o <;> cases o1 <;> simp

theorem same_scan_eq {a b : ceres_netlist.oam_scan.NetScan}
    (h : same_scan a b = ok true) : a = b := by
  unfold same_scan at h
  simp only [ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h
  cases a; cases b
  simp_all

theorem first_dot_loop_step (a a1 : Array (Option Std.U8) 10#usize)
    (xa xb : Array Std.U8 10#usize) (alike : Bool) (i : Std.Usize) :
    first_dot_latches_only_loop a a1 xa xb alike i =
      Std.bind (first_dot_latches_only_loop.body a a1 xa xb alike i) fun r =>
        match r with
        | .cont (b', s) => first_dot_latches_only_loop a a1 xa xb b' s
        | .done y => ok y := by
  unfold first_dot_latches_only_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨b', s⟩ | y <;> rfl

theorem first_dot_loop_iff (a a1 : Array (Option Std.U8) 10#usize)
    (xa xb : Array Std.U8 10#usize) (n : Nat) :
    ∀ (i : Std.Usize) (alike : Bool), 10 - i.val ≤ n → i.val ≤ 10 →
      first_dot_latches_only_loop a a1 xa xb alike i =
        ok (decide (alike = true ∧ ∀ j, i.val ≤ j → j < 10 →
          a.val[j]! = a1.val[j]! ∧ xa.val[j]! = xb.val[j]!)) := by
  induction n with
  | zero =>
    intro i alike hn hi
    have hnot : ¬ (i < 10#usize) := by
      rw [UScalar.lt_equiv]; simp; omega
    have key : ∀ j, i.val ≤ j → j < 10 →
        a.val[j]! = a1.val[j]! ∧ xa.val[j]! = xb.val[j]! :=
      fun j h1 h2 => absurd h2 (by omega)
    rw [first_dot_loop_step]
    unfold first_dot_latches_only_loop.body
    simp only [hnot, ↓reduceIte, bind_ok]
    rw [show decide (alike = true ∧ ∀ j, i.val ≤ j → j < 10 →
          a.val[j]! = a1.val[j]! ∧ xa.val[j]! = xb.val[j]!) = decide (alike = true) from
        decide_eq_decide.mpr ⟨fun h => h.1, fun h => ⟨h, key⟩⟩]
    cases alike <;> rfl
  | succ n ih =>
    intro i alike hn hi
    by_cases hlt : i.val < 10
    · have hlt' : i < 10#usize := by
        rw [UScalar.lt_equiv]; simpa using hlt
      obtain ⟨x, hx, hxv⟩ := ceres_core.scan.spec_ok_exists
        (Array.index_usize_spec a i (by simp; omega))
      obtain ⟨y, hy, hyv⟩ := ceres_core.scan.spec_ok_exists
        (Array.index_usize_spec a1 i (by simp; omega))
      obtain ⟨u, hu, huv⟩ := ceres_core.scan.spec_ok_exists
        (Array.index_usize_spec xa i (by simp; omega))
      obtain ⟨w, hw, hwv⟩ := ceres_core.scan.spec_ok_exists
        (Array.index_usize_spec xb i (by simp; omega))
      obtain ⟨k1, hk1, hk1v⟩ := ceres_core.scan.spec_ok_exists
        (UScalar.add_spec (x := i) (y := 1#usize) (by scalar_tac))
      have hv : k1.val = i.val + 1 := by simpa using hk1v
      rw [first_dot_loop_step]
      unfold first_dot_latches_only_loop.body
      simp only [hlt', ↓reduceIte, hx, hy, hu, hw, bind_ok, same_slot_iff, hk1]
      rw [ih k1 _ (by omega) (by omega)]
      congr 1
      apply decide_eq_decide.mpr
      have hbx : i.val < a.val.length := by simp; omega
      have hby : i.val < a1.val.length := by simp; omega
      have hbu : i.val < xa.val.length := by simp; omega
      have hbw : i.val < xb.val.length := by simp; omega
      have hxe : x = a.val[i.val]! := by rw [hxv, getElem!_pos a.val i.val hbx]
      have hye : y = a1.val[i.val]! := by rw [hyv, getElem!_pos a1.val i.val hby]
      have hue : u = xa.val[i.val]! := by rw [huv, getElem!_pos xa.val i.val hbu]
      have hwe : w = xb.val[i.val]! := by rw [hwv, getElem!_pos xb.val i.val hbw]
      subst hxe hye hue hwe
      rw [hv]
      simp only [Bool.and_eq_true, decide_eq_true_eq]
      constructor
      · rintro ⟨⟨h1, h2, h3⟩, h4⟩
        refine ⟨h1, fun j hj1 hj2 => ?_⟩
        rcases Nat.eq_or_lt_of_le hj1 with h | h
        · rw [← h]; exact ⟨h2, h3⟩
        · exact h4 j (by omega) hj2
      · rintro ⟨h1, h2⟩
        obtain ⟨e1, e2⟩ := h2 i.val le_rfl (by omega)
        exact ⟨⟨h1, e1, e2⟩, fun j hj1 hj2 => h2 j (by omega) hj2⟩
    · have hi10 : i.val = 10 := by omega
      have hnot : ¬ (i < 10#usize) := by
        rw [UScalar.lt_equiv]; simp; omega
      have key : ∀ j, i.val ≤ j → j < 10 →
          a.val[j]! = a1.val[j]! ∧ xa.val[j]! = xb.val[j]! :=
        fun j h1 h2 => absurd h2 (by omega)
      rw [first_dot_loop_step]
      unfold first_dot_latches_only_loop.body
      simp only [hnot, ↓reduceIte, bind_ok]
      rw [show decide (alike = true ∧ ∀ j, i.val ≤ j → j < 10 →
          a.val[j]! = a1.val[j]! ∧ xa.val[j]! = xb.val[j]!) = decide (alike = true) from
        decide_eq_decide.mpr ⟨fun h => h.1, fun h => ⟨h, key⟩⟩]
      cases alike <;> rfl

/-- From the line's end, whatever the latches hold after the line's first
edge, the edge `-6` leaves the side as from the latches that edge left, but
for the latches. -/
-- @assumes scan-first-dot-latches-only
theorem first_dot_alike (k : KaniFirstDot) {count ns latches line y39 y0 n0 n1 a b}
    (mid : ceres_netlist.oam.NetOamLatches)
    (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns latches = ok n0)
    (h1 : net_edge n0 (-7)#i32 line y39 = ok n1)
    (ha : net_edge n1 (-6)#i32 line y0 = ok a)
    (hb : net_edge { n1 with latches := mid } (-6)#i32 line y0 = ok b)
    (xs : Std.Array U8 10#usize) (odd odd_mid : ceres_netlist.oam.NetOamLatches) (x : U8)
    {ra rb} (hsa : store_edge xs odd a (-6)#i32 line x = ok ra)
    (hsb : store_edge xs odd_mid b (-6)#i32 line x = ok rb) :
    b = { a with latches := b.latches } ∧ rb.1 = ra.1 := by
  rcases ra with ⟨xs1, s1⟩
  rcases rb with ⟨xs2, s2⟩
  have k := k count ns latches mid line y39 y0 xs odd odd_mid x
  unfold first_dot_latches_only at k
  have hcond : (decide (count ≤ ceres_netlist.oam_scan.SLOTS) &&
      decide (line.ly < 144#u8)) = true := by
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨hc, hl⟩
  simp only [hcond, ↓reduceIte, hn, h1, ha, hb, hsa, hsb, bind_ok] at k
  obtain ⟨b2, hs, k⟩ := bind_eq_ok k
  rw [first_dot_loop_iff _ _ _ _ 10 0#usize _ (by simp) (by simp)] at k
  simp only [ok.injEq, decide_eq_true_eq, Bool.and_eq_true] at k
  obtain ⟨⟨hb2, hsc⟩, hslots⟩ := k
  have hscan : a.scan = b.scan := same_scan_eq (by rw [hs, hb2])
  have hslots' : a.slots = b.slots := by
    apply Aeneas.Std.Array.ext
    apply List.ext_getElem
    · simp
    · intro j h1 h2
      have hj : j < 10 := by simpa using h1
      have e1 : a.slots.val[j]! = a.slots.val[j] := getElem!_pos a.slots.val j h1
      have e2 : b.slots.val[j]! = b.slots.val[j] := getElem!_pos b.slots.val j h2
      rw [← e1, ← e2]
      exact (hslots j (Nat.zero_le _) hj).1
  have hxs : xs1 = xs2 := by
    apply Aeneas.Std.Array.ext
    apply List.ext_getElem
    · simp
    · intro j h1 h2
      have hj : j < 10 := by simpa using h1
      have e1 : xs1.val[j]! = xs1.val[j] := getElem!_pos xs1.val j h1
      have e2 : xs2.val[j]! = xs2.val[j] := getElem!_pos xs2.val j h2
      rw [← e1, ← e2]
      exact (hslots j (Nat.zero_le _) hj).2
  refine ⟨?_, hxs.symm⟩
  cases a; cases b
  simp_all

/-- The same from the line's end and the edge `-6` on the side, the `mid` edge
and its store succeed too: the Kani claim runs them. -/
-- @assumes scan-first-dot-latches-only
theorem first_dot_alike_ex (k : KaniFirstDot) {count ns latches line y39 y0 n0 n1 a}
    (mid : ceres_netlist.oam.NetOamLatches)
    (hc : count ≤ ceres_netlist.oam_scan.SLOTS) (hl : line.ly < 144#u8)
    (hn : net_at_line_end count ns latches = ok n0)
    (h1 : net_edge n0 (-7)#i32 line y39 = ok n1)
    (ha : net_edge n1 (-6)#i32 line y0 = ok a)
    (xs : Std.Array U8 10#usize) (odd odd_mid : ceres_netlist.oam.NetOamLatches) (x : U8)
    {ra} (hsa : store_edge xs odd a (-6)#i32 line x = ok ra) :
    ∃ b rb, net_edge { n1 with latches := mid } (-6)#i32 line y0 = ok b ∧
      store_edge xs odd_mid b (-6)#i32 line x = ok rb ∧
      b = { a with latches := b.latches } ∧ rb.1 = ra.1 := by
  have kk := k count ns latches mid line y39 y0 xs odd odd_mid x
  unfold first_dot_latches_only at kk
  have hcond : (decide (count ≤ ceres_netlist.oam_scan.SLOTS) &&
      decide (line.ly < 144#u8)) = true := by
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨hc, hl⟩
  rcases ra with ⟨xs1, s1⟩
  simp only [hcond, ↓reduceIte, hn, h1, ha, hsa, bind_ok] at kk
  obtain ⟨b, hb, kk⟩ := bind_eq_ok kk
  obtain ⟨rb, hsb, -⟩ := bind_eq_ok kk
  obtain ⟨hbe, hre⟩ := first_dot_alike k mid hc hl hn h1 ha hb xs odd odd_mid x hsa hsb
  exact ⟨b, rb, hb, hsb, hbe, hre⟩

end ceres_core.scan
