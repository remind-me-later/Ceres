import Ceres.Bisim.LineLatches

/-!
# The store's sprite indices stay OAM's

The netlist's scan counter stops at the last sprite, so the sprite beside it,
the slots' sprites and the one the index lines name are all of OAM's, after
any dot of the line, whatever the line's state.
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.linedot

open ceres_core.bisim
open ceres_netlist.render_edge (NetPipeline)
open ceres_netlist.oam_scan (NetScan Clocks)
open ceres_core.ppu.display.objects.relation

/-- Every sprite a slot holds is one of OAM's. -/
def SlotsLt (s : Array (Option U8) 10#usize) : Prop :=
  ∀ k, some k ∈ s.val → k.val < 40

/-- The netlist's sprite indices, all of OAM's. -/
def IndexOk (n : NetLine) : Prop :=
  n.index.val < 40 ∧ n.side.scanned.val < 40 ∧ n.side.scan.index.val < 40 ∧ SlotsLt n.side.slots

/-- The scan's counter stops at the last sprite. -/
theorem scan_edge_index {s s' : NetScan} {c : Clocks} {y : U8} {tall : Bool}
    (h : NetScan.edge s c y tall = ok s') (hi : s.index.val < 40) : s'.index.val < 40 := by
  unfold NetScan.edge at h
  obtain ⟨⟨b, b1, b2, i, b3, b4, b5, i1⟩, hfst, h⟩ := bind_eq_ok h
  have hi' : i.val < 40 := by
    split at hfst
    · simp only [Result.ok.injEq, Prod.mk.injEq] at hfst
      obtain ⟨-, -, -, rfl, -⟩ := hfst
      exact hi
    · obtain ⟨saving, -, hfst⟩ := bind_eq_ok hfst
      obtain ⟨_, -, hfst⟩ := bind_eq_ok hfst
      obtain ⟨_, -, hfst⟩ := bind_eq_ok hfst
      obtain ⟨_, -, hfst⟩ := bind_eq_ok hfst
      obtain ⟨⟨b6, b7, i4, b8⟩, hw, hfst⟩ := bind_eq_ok hfst
      obtain ⟨_, -, hfst⟩ := bind_eq_ok hfst
      simp only [Result.ok.injEq, Prod.mk.injEq] at hfst
      obtain ⟨-, -, -, rfl, -⟩ := hfst
      split at hw
      · obtain ⟨_, -, hw⟩ := bind_eq_ok hw
        obtain ⟨i6, h6, hw⟩ := bind_eq_ok hw
        simp only [Result.ok.injEq, Prod.mk.injEq] at hw
        obtain ⟨-, -, rfl, -⟩ := hw
        split at h6
        · simp only [Result.ok.injEq] at h6
          rw [← h6]
          exact hi
        · rename_i hne
          have h39 : s.index.val ≠ 39 := fun e =>
            hne (UScalar.eq_of_val_eq (by rw [e]; simp [ceres_netlist.oam_scan.LAST]))
          have := UScalar.add_equiv s.index 1#u8
          rw [h6] at this
          simp at this
          omega
      · simp only [Result.ok.injEq, Prod.mk.injEq] at hw
        obtain ⟨-, -, rfl, -⟩ := hw
        exact hi
  obtain ⟨b6, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨i2, b7, b8, i3⟩, h2, h⟩ := bind_eq_ok h
  have hi2 : i2.val < 40 := by
    split at h2 <;> simp only [Result.ok.injEq, Prod.mk.injEq] at h2
    · obtain ⟨rfl, -⟩ := h2
      decide
    · obtain ⟨rfl, -⟩ := h2
      exact hi'
  obtain ⟨b9, -, h⟩ := bind_eq_ok h
  split at h
  · cases Result.ok_injective h
    exact hi2
  · split at h <;> cases Result.ok_injective h <;> exact hi2

/-- An edge of the scan and the store keeps the sprites OAM's. -/
theorem net_edge_dma_index {net n1 : NetSide} {h : I32} {line : Line} {y : U8} {r : Bool}
    (he : net_edge_dma net h line y r = ok n1) (h1 : net.scanned.val < 40)
    (h2 : net.scan.index.val < 40) (h3 : SlotsLt net.slots) :
    n1.scanned.val < 40 ∧ n1.scan.index.val < 40 ∧ SlotsLt n1.slots := by
  unfold net_edge_dma at he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨b, -, he⟩ := bind_eq_ok he
  obtain ⟨b1, -, he⟩ := bind_eq_ok he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨ns, hns, he⟩ := bind_eq_ok he
  have hns' := scan_edge_index hns h2
  obtain ⟨i2, hi2, he⟩ := bind_eq_ok he
  have hi2' : i2.val < 40 := by
    split at hi2 <;> cases Result.ok_injective hi2
    · exact h2
    · exact h1
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  obtain ⟨nol, -, he⟩ := bind_eq_ok he
  obtain ⟨o, -, he⟩ := bind_eq_ok he
  cases o with
  | none =>
    cases Result.ok_injective he
    exact ⟨hi2', hns', h3⟩
  | some slot =>
    obtain ⟨i3, -, he⟩ := bind_eq_ok he
    obtain ⟨a, ha, he⟩ := bind_eq_ok he
    cases Result.ok_injective he
    refine ⟨hi2', hns', fun k hk => ?_⟩
    unfold Array.update at ha
    split at ha
    · simp at ha
    · cases Result.ok_injective ha
      simp only [Array.from_val] at hk
      rcases List.mem_or_eq_of_mem_set hk with hm | e
      · exact h3 k hm
      · cases e
        exact hi2'

/-- The lowest matching slot's sprite, or the one before. -/
theorem lowest_slot_lt {index r : U8} {m : U16} {slots : Array (Option U8) 10#usize}
    (h : lowest_slot index m slots = ok r) (hi : index.val < 40) (hs : SlotsLt slots) :
    r.val < 40 := by
  have key : ∀ (k : Nat) (lines : U8) (found : Bool) (slot : U8), 10 - slot.val = k →
      lines.val < 40 → lowest_slot_loop m slots lines found slot = ok r → r.val < 40 := by
    intro k
    induction k with
    | zero =>
      intro lines found slot hk hl h
      unfold lowest_slot_loop at h
      rw [loop.eq_def] at h
      unfold lowest_slot_loop.body at h
      have : ¬ slot < ceres_netlist.oam_scan.SLOTS := by
        have e : ceres_netlist.oam_scan.SLOTS.val = 10 := by
          simp [ceres_netlist.oam_scan.SLOTS]
        scalar_tac
      simp only [this, ↓reduceIte, bind_ok] at h
      cases Result.ok_injective h
      exact hl
    | succ k ih =>
      intro lines found slot hk hl h
      unfold lowest_slot_loop at h
      rw [loop.eq_def] at h
      have hlt : slot < ceres_netlist.oam_scan.SLOTS := by
        have e : ceres_netlist.oam_scan.SLOTS.val = 10 := by
          simp [ceres_netlist.oam_scan.SLOTS]
        scalar_tac
      obtain ⟨cf, hb, h⟩ := bind_eq_ok h
      unfold lowest_slot_loop.body at hb
      simp only [hlt, ↓reduceIte] at hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨_, -, hb⟩ := bind_eq_ok hb
      obtain ⟨⟨l1, f1⟩, h1, hb⟩ := bind_eq_ok hb
      obtain ⟨s1, hs1, hb⟩ := bind_eq_ok hb
      cases Result.ok_injective hb
      simp only at h
      have hl1 : l1.val < 40 := by
        split at h1
        · obtain ⟨i2, -, h1⟩ := bind_eq_ok h1
          obtain ⟨o, ho, h1⟩ := bind_eq_ok h1
          obtain ⟨l2, h2, h1⟩ := bind_eq_ok h1
          cases Result.ok_injective h1
          unfold slot_or at h2
          cases o with
          | none =>
            cases Result.ok_injective h2
            exact hl
          | some v =>
            cases Result.ok_injective h2
            refine hs _ ?_
            unfold Array.index_usize at ho
            split at ho
            · simp at ho
            · rename_i x hx
              cases Result.ok_injective ho
              exact List.mem_of_getElem? hx
        · cases Result.ok_injective h1
          exact hl
      have hsv : s1.val = slot.val + 1 := by
        have e : ceres_netlist.oam_scan.SLOTS.val = 10 := by
          simp [ceres_netlist.oam_scan.SLOTS]
        have := UScalar.add_equiv slot 1#u8
        rw [hs1] at this
        simp at this
        omega
      exact ih l1 f1 s1 (by omega) hl1 h
  exact key _ index false 0#u8 rfl hi h

theorem index_lines_lt {index r : U8} {p : NetPipeline} {net : NetSide}
    (h : index_lines index p net = ok r) (hi : index.val < 40) (hs : net.scanned.val < 40)
    (hsl : SlotsLt net.slots) : r.val < 40 := by
  unfold index_lines at h
  split at h
  · obtain ⟨_, -, h⟩ := bind_eq_ok h
    exact lowest_slot_lt h hi hsl
  · cases Result.ok_injective h
    exact hs

/-- The latches' step leaves the scan and the store as they were. -/
theorem line_latches_store {net : NetSide} {odd eb ob rd p ix h addr run bus oam r}
    (he : line_latches net odd eb ob rd p ix h addr run bus oam = ok r) :
    r.2.1.scan = net.scan ∧ r.2.1.scanned = net.scanned ∧ r.2.1.slots = net.slots := by
  unfold line_latches at he
  obtain ⟨_, -, he⟩ := bind_eq_ok he
  split at he
  · cases Result.ok_injective he
    exact ⟨rfl, rfl, rfl⟩
  · iterate 8 obtain ⟨_, -, he⟩ := bind_eq_ok he
    cases Result.ok_injective he
    exact ⟨rfl, rfl, rfl⟩

/-- A dot of the line keeps the netlist's sprite indices OAM's. -/
theorem lineDotDL_index {n n' : NetLine} {i : LineIn} {r o : Bool}
    (hd : lineDotDL n i r = ok (o, n')) (hn : IndexOk n) : IndexOk n' := by
  obtain ⟨hix, hsc, hsi, hsl⟩ := hn
  unfold lineDotDL at hd
  obtain ⟨n1, h1, hd⟩ := bind_eq_ok hd
  obtain ⟨a1, a2, a3⟩ := net_edge_dma_index h1 hsc hsi hsl
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨p1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨r1, -, hd⟩ := bind_eq_ok hd
  obtain ⟨q1, hq1, hd⟩ := bind_eq_ok hd
  obtain ⟨c1, c2, c3⟩ := line_latches_store hq1
  obtain ⟨ix1, hx1, hd⟩ := bind_eq_ok hd
  have hix1 := index_lines_lt hx1 hix (c2 ▸ a1) (c3 ▸ a3)
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨n2, h2, hd⟩ := bind_eq_ok hd
  obtain ⟨b1, b2, b3⟩ := net_edge_dma_index h2 (c2 ▸ a1) (c1 ▸ a2) (c3 ▸ a3)
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨p2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨r2, -, hd⟩ := bind_eq_ok hd
  obtain ⟨q2, hq2, hd⟩ := bind_eq_ok hd
  obtain ⟨d1, d2, d3⟩ := line_latches_store hq2
  obtain ⟨ix2, hx2, hd⟩ := bind_eq_ok hd
  have hix2 := index_lines_lt hx2 hix1 (d2 ▸ b1) (d3 ▸ b3)
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  simp only [Result.ok.injEq, Prod.mk.injEq] at hd
  obtain ⟨-, rfl⟩ := hd
  unfold endLine
  split
  · refine ⟨hix2, d2 ▸ b1, d1 ▸ b2, fun k hk => ?_⟩
    simp [NO_SPRITES] at hk
  · exact ⟨hix2, d2 ▸ b1, d1 ▸ b2, d3 ▸ b3⟩

end ceres_core.linedot
