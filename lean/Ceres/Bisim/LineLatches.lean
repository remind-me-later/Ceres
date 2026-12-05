import Ceres.Bisim.LineDotDma
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# OAM's latches outside the scan

The scan's edge and the store's (`net_edge_dma`, `store_edge_dma`) take
OAM's latches as closed outside the scan: no sprite fetch, no CPU on OAM.
`line_latches` (`objects/relation.rs`) settles them again after each edge
as `oam.vhd` has them, from where they were before it: the sprite fetch's
read of the fetched sprite's tile and attributes (the store's index lines,
`index_lines`), the CPU's reads of FExx, the DMA's byte. The replay of the
line against the chip (`net_line_is_the_chips`) finds them the chip's at
every edge of 592 ROMs but one (a CPU's read of OAM in mode 3).

`lineDotDL` is `lineDotD` with that settling after each edge.
-/

namespace ceres_core.linedot
open ceres_core.rest
open ppu.display.objects.relation
open ceres_netlist.render_edge

/-- OAM as the line holds it. -/
def arraysOf (n : NetLine) : OamArrays := ⟨n.oamY, n.oamX, n.oamT, n.oamA⟩

/-- The netlist's dot beside the DMA's run (`lineDotD`), OAM's latches
settled after each edge outside the scan (`line_latches`, from the latches
before the edge, OAM's bus `i.1` and the CPU's address), the store's index
lines following (`index_lines`). -/
def lineDotDL (n : NetLine) (i : LineIn) (r : Bool) : Result (Bool × NetLine) := do
  let n1 ← net_edge_dma n.side n.h n.line (ysOf n).1 r
  let e1 ← ceres_core.rest.outInputs n1.scan n.h i.2.1.1
  let p1 ← NetPipeline.edge n.pipe e1
  let s1 ← NetPipeline.stop_mode3 p1
  let x1 ← x_of n.oamX n1.scan.index
  let r1 ← store_edge_dma p1.xs n.odd n1 n.h n.line x1 r
  let q1 ← line_latches n1 r1.2 n.side.latches n.odd n.reading { p1 with xs := r1.1 } n.index
    n.h i.2.1.1.addr r i.1.1 (arraysOf n)
  let ix1 ← index_lines n.index { p1 with xs := r1.1 } q1.2.1
  let a ← n.h + 1#i32
  let n2 ← net_edge_dma q1.2.1 a n.line (ysOf n).2 r
  let e2 ← ceres_core.rest.outInputs n2.scan a i.2.1.2
  let p2 ← NetPipeline.edge { p1 with xs := r1.1 } e2
  let s2 ← NetPipeline.stop_mode3 p2
  let x2 ← x_of n.oamX n2.scan.index
  let r2 ← store_edge_dma p2.xs q1.2.2 n2 a n.line x2 r
  let q2 ← line_latches n2 r2.2 q1.2.1.latches q1.2.2 q1.1 { p2 with xs := r2.1 } ix1
    a i.2.1.2.addr r i.1.2 (arraysOf n)
  let ix2 ← index_lines ix1 { p2 with xs := r2.1 } q2.2.1
  let b ← n.h + 2#i32
  ok (p1.mode3 && !s1 && s2,
    endLine { n with
      side := q2.2.1
      h := b
      pipe := { p2 with xs := r2.1 }
      odd := q2.2.2
      index := ix2
      reading := q2.1 })

/-! ### `line_latches` and `index_lines` never fail

`line_latches` changes only the side's latches (and the odd ones it
returns); outside the scan, with no sprite fetch, the CPU off FExx and no
glitch of its read, it leaves the latches as the scan's and the store's
edges left them (`line_latches_quiet`). -/

theorem ll1_word_byte_ok (oam : OamArrays) (w : Std.U8) (o : Bool) :
    ∃ r, word_byte oam w o = ok r := by
  unfold word_byte
  split
  · exact ⟨none, rfl⟩
  · obtain ⟨i, hi, hiv, -⟩ := ceres_core.scan.spec_ok_exists
      (UScalar.ShiftRight_IScalar_spec w (1#i32) (by scalar_tac)
        (by first | scalar_tac | simp [UScalarTy.numBits] | decide))
    have h1 : (1#i32).toNat = 1 := by first | rfl | decide | simp
    have hdiv : i.val = w.val / 2 := by
      simp [hiv, h1, Nat.shiftRight_eq_div_pow]
    have hk : (UScalar.cast UScalarTy.Usize i).val < 40 := by
      have := UScalar.cast_val_mod_pow_greater_numBits_eq UScalarTy.Usize i (by simp [UScalarTy.numBits])
      scalar_tac
    obtain ⟨y, hy, -⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec oam.y (UScalar.cast UScalarTy.Usize i) (by
        simp only [Std.Array.length]; scalar_tac))
    obtain ⟨x, hx, -⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec oam.x (UScalar.cast UScalarTy.Usize i) (by
        simp only [Std.Array.length]; scalar_tac))
    obtain ⟨t, ht, -⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec oam.tile (UScalar.cast UScalarTy.Usize i) (by
        simp only [Std.Array.length]; scalar_tac))
    obtain ⟨a, ha, -⟩ := ceres_core.scan.spec_ok_exists
      (Std.Array.index_usize_spec oam.attr (UScalar.cast UScalarTy.Usize i) (by
        simp only [Std.Array.length]; scalar_tac))
    simp only [hi, lift, bind_ok]
    split <;> cases o <;> simp [hy, hx, ht, ha]

theorem ll1_data_byte_ok (oam : OamArrays) (w : Std.U8) (r : Bool) (s : Option Std.U8) (o : Bool) :
    ∃ d, data_byte oam w r s o = ok d := by
  unfold data_byte
  cases s with
  | none => exact ll1_word_byte_ok oam w o
  | some b =>
    cases r
    · exact ll1_word_byte_ok oam w o
    · exact ⟨_, rfl⟩

theorem ll1_settle_out_ok (l : ceres_netlist.oam.NetOamLatches) (d : Option Std.U8) (pc : Bool) :
    ∃ l', settle_out l d pc = ok l' := by
  cases d <;> cases pc <;> simp [settle_out]

theorem ll1_fetch_read_ok (pipe : NetPipeline) : ∃ b, fetch_read pipe = ok b := by
  unfold fetch_read; simp only [lift, bind_ok]; exact ⟨_, rfl⟩

theorem ll1_fetch_hold_ok (pipe : NetPipeline) : ∃ b, fetch_hold pipe = ok b := by
  unfold fetch_hold; simp only [lift, bind_ok]; exact ⟨_, rfl⟩

@[step] theorem ll1_fetch_read_spec (pipe : NetPipeline) : fetch_read pipe ⦃ _ => True ⦄ := by
  obtain ⟨b, hb⟩ := ll1_fetch_read_ok pipe
  rw [hb]; exact (WP.spec_ok _).2 trivial

@[step] theorem ll1_fetch_hold_spec (pipe : NetPipeline) : fetch_hold pipe ⦃ _ => True ⦄ := by
  obtain ⟨b, hb⟩ := ll1_fetch_hold_ok pipe
  rw [hb]; exact (WP.spec_ok _).2 trivial

theorem ll1_slot_or_ok (o : Option Std.U8) (lines : Std.U8) : ∃ l, slot_or o lines = ok l := by
  cases o with
  | none => exact ⟨lines, rfl⟩
  | some k => exact ⟨k, rfl⟩

@[step] theorem ll1_slot_or_spec (o : Option Std.U8) (lines : Std.U8) :
    slot_or o lines ⦃ _ => True ⦄ := by
  obtain ⟨l, hl⟩ := ll1_slot_or_ok o lines
  rw [hl]; exact (WP.spec_ok _).2 trivial

/-- The slot's entry of the store's slots is there, for a slot in range. -/
theorem ll1_slots_ok (a : Std.Array (Option Std.U8) 10#usize) (slot : Std.U8)
    (hs : slot.val < 10) : ∃ o, Std.Array.index_usize a (UScalar.cast UScalarTy.Usize slot) = ok o := by
  obtain ⟨o, ho, -⟩ := ceres_core.scan.spec_ok_exists
    (Std.Array.index_usize_spec a (UScalar.cast UScalarTy.Usize slot) (by
      have := UScalar.cast_val_mod_pow_greater_numBits_eq UScalarTy.Usize slot
        (by simp [UScalarTy.numBits])
      simp only [Std.Array.length] at *
      scalar_tac))
  exact ⟨o, ho⟩

/-- The match loop of the pipeline always decides. -/
theorem ll1_matches_ok (p : NetPipeline) (i : EdgeInputs) :
    ∃ m, NetPipeline.matches p i = ok m := by
  obtain ⟨m, hm, -⟩ := ceres_core.scan.spec_ok_exists
    (matches_loop_spec p.px p.xs
      ((p.mode3 && !i.ceno) && (i.lcdc &&& ceres_netlist.render_edge.LCDC_OBJ_EN != 0#u8))
      0#u16 0#usize (by simp))
  exact ⟨m, by simp [NetPipeline.matches, lift, hm]⟩

theorem ll1_index_loop_step (net : NetSide) (m : Std.U16) (lines : Std.U8) (found : Bool)
    (slot : Std.U8) :
    index_lines_loop net m lines found slot =
      Std.bind (index_lines_loop.body m net lines found slot) fun r =>
        match r with
        | .cont (net1, lines1, found1, slot1) => index_lines_loop net1 m lines1 found1 slot1
        | .done y => ok y := by
  unfold index_lines_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨net1, lines1, found1, slot1⟩ | y <;> rfl

/-- The store's index loop, from any slot up to the last, goes through the slots. -/
theorem ll1_index_loop_spec (net : NetSide) (m : Std.U16) (lines : Std.U8) (found : Bool)
    (slot : Std.U8) (hs : slot.val ≤ 10) :
    index_lines_loop net m lines found slot ⦃ _ => True ⦄ := by
  rw [ll1_index_loop_step]
  unfold index_lines_loop.body
  by_cases hj : slot < ceres_netlist.oam_scan.SLOTS
  · simp only [hj, ↓reduceIte]
    have hj' : slot.val < 10 := by simpa [ceres_netlist.oam_scan.SLOTS] using hj
    step
    simp only [lift, bind_ok]
    split
    · obtain ⟨o, ho⟩ := ll1_slots_ok net.slots slot hj'
      simp only [lift, ho, bind_ok]
      step
      step
      try simp only [bind_ok]
      exact ll1_index_loop_spec _ _ _ _ _ (by scalar_tac)
    · step
      try simp only [bind_ok]
      exact ll1_index_loop_spec _ _ _ _ _ (by scalar_tac)
  · simp [hj]
termination_by 10 - slot.val
decreasing_by all_goals scalar_tac

/-- A shift of a word or byte by a constant never fails. -/
theorem ll1_ushr_ok {ty : UScalarTy} (x : UScalar ty) (k : IScalar .I32) (hk0 : 0 ≤ k.val)
    (hk1 : k.val < ty.numBits) : ∃ y, x >>> k = ok y := by
  obtain ⟨y, hy, -⟩ := ceres_core.scan.spec_ok_exists (UScalar.ShiftRight_IScalar_spec x k hk0 hk1)
  exact ⟨y, hy⟩

/-- `line_latches` never fails at an edge of the line, and changes only the
side's latches. -/
theorem line_latches_ok (net : NetSide) (odd eb ob : ceres_netlist.oam.NetOamLatches)
    (reading : Bool) (p : NetPipeline) (ix : U8) (h : I32) (hb : h.val ≤ 10000) (addr : U16)
    (r : Bool) (bus : OamBus) (oam : OamArrays) :
    ∃ res, line_latches net odd eb ob reading p ix h addr r bus oam = ok res ∧
      res.2.1 = { net with latches := res.2.1.latches } := by
  obtain ⟨i, hi⟩ := ll1_ushr_ok addr 8#i32 (by scalar_tac)
    (by first | scalar_tac | simp [UScalarTy.numBits] | decide)
  obtain ⟨b2, hb2⟩ := dma_phi_ok h hb
  obtain ⟨rd, hrd⟩ := ll1_fetch_read_ok p
  obtain ⟨hd, hhd⟩ := ll1_fetch_hold_ok p
  have hw : ∃ w, latch_word r p.mode3 ix addr bus.dma_index = ok w := by
    unfold latch_word
    split
    · exact ll1_ushr_ok _ 1#i32 (by scalar_tac) (by first | scalar_tac | simp [UScalarTy.numBits] | decide)
    · split
      · simp only [lift, bind_ok]; exact ⟨_, rfl⟩
      · simp only [lift, bind_ok]
        exact ll1_ushr_ok _ 1#i32 (by scalar_tac) (by first | scalar_tac | simp [UScalarTy.numBits] | decide)
  obtain ⟨w, hw⟩ := hw
  unfold line_latches
  simp only [hi, bind_ok]
  split
  · exact ⟨_, rfl, rfl⟩
  · simp only [hrd, hw, hb2, hhd, bind_ok]
    obtain ⟨de, hde⟩ := ll1_data_byte_ok oam w r bus.source false
    obtain ⟨dd, hdd⟩ := ll1_data_byte_ok oam w r bus.source true
    split
    · simp only [hde, hdd, bind_ok]
      obtain ⟨l1, hl1⟩ := ll1_settle_out_ok eb de
        (((¬ ((i = 254#u16) || r)) || b2) && (¬ hd))
      obtain ⟨l2, hl2⟩ := ll1_settle_out_ok ob dd
        (((¬ ((i = 254#u16) || r)) || b2) && (¬ hd))
      simp only [hl1, hl2, bind_ok]
      exact ⟨_, rfl, rfl⟩
    · obtain ⟨l1, hl1⟩ := ll1_settle_out_ok eb none
        (((¬ ((i = 254#u16) || r)) || b2) && (¬ hd))
      obtain ⟨l2, hl2⟩ := ll1_settle_out_ok ob none
        (((¬ ((i = 254#u16) || r)) || b2) && (¬ hd))
      simp only [hl1, hl2, bind_ok]
      exact ⟨_, rfl, rfl⟩

/-- `index_lines` never fails. -/
theorem index_lines_ok (ix : U8) (p : NetPipeline) (net : NetSide) :
    ∃ ix', index_lines ix p net = ok ix' := by
  unfold index_lines
  split
  · obtain ⟨m, hm⟩ := ll1_matches_ok p p.inputs
    simp only [hm, bind_ok]
    obtain ⟨x, hx, -⟩ := ceres_core.scan.spec_ok_exists
      (ll1_index_loop_spec net m ix false 0#u8 (by scalar_tac))
    exact ⟨x, hx⟩
  · exact ⟨net.scanned, rfl⟩

/-- OAM's latches as the scan's and the store's edges leave them outside
the scan: closed, precharged unless the DMA runs between its clock's
pulses. -/
def closedAt (l : ceres_netlist.oam.NetOamLatches) (r phi : Bool) : ceres_netlist.oam.NetOamLatches :=
  if (!r || phi) then { l with second := l.first } else l

/-- The CPU's address shifted right by 8 is its high byte. -/
theorem shr8_ok (addr : U16) :
    ∃ i : U16, (addr >>> 8#i32) = ok i ∧ i.val = addr.val / 256 := by
  obtain ⟨z, hz, hv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.ShiftRight_IScalar_spec addr (8#i32) (by scalar_tac) (by scalar_tac))
  refine ⟨z, hz, ?_⟩
  rw [hv.1, show (8#i32 : I32).toNat = 8 from rfl, Nat.shiftRight_eq_div_pow]

/-- Outside the scan, with no sprite fetch (mode 3 off), the CPU's address
off FExx and no glitch of a CPU's read, `line_latches` leaves the latches
as the scan's and the store's edges left them. -/
theorem line_latches_quiet (net : NetSide) (odd eb ob : ceres_netlist.oam.NetOamLatches)
    (reading : Bool) (p : NetPipeline) (ix : U8) (h : I32) (addr : U16) (r : Bool) (bus : OamBus)
    (oam : OamArrays) (phi : Bool) (hphi : dma_phi h = ok phi)
    (hs : net.scan.scanning = false) (hm : p.mode3 = false) (hfx : addr.val / 256 ≠ 254)
    (hg : reading = false ∨ r = false ∨ bus.source = none)
    (he : net.latches = closedAt eb r phi) (ho : odd = closedAt ob r phi) :
    line_latches net odd eb ob reading p ix h addr r bus oam = ok (false, net, odd) := by
  obtain ⟨i, hi, hiv⟩ := shr8_ok addr
  have hi254 : i ≠ 254#u16 := by
    intro h
    apply hfx
    rw [← hiv, h]
    rfl
  have hr : ppu.display.objects.relation.fetch_read p = ok false := by
    simp [ppu.display.objects.relation.fetch_read, hm, lift]
  have hh : ppu.display.objects.relation.fetch_hold p = ok false := by
    simp [ppu.display.objects.relation.fetch_hold, hm, lift]
  have hw : ∃ w, latch_word r p.mode3 ix addr bus.dma_index = ok w := by
    unfold latch_word
    split
    · obtain ⟨z, hz, -⟩ := ceres_core.scan.spec_ok_exists
        (UScalar.ShiftRight_IScalar_spec bus.dma_index (1#i32) (by scalar_tac) (by scalar_tac))
      exact ⟨z, hz⟩
    · split
      · simp only [lift, bind_ok]; exact ⟨_, rfl⟩
      · simp only [lift, bind_ok]
        obtain ⟨z, hz, -⟩ := ceres_core.scan.spec_ok_exists
          (UScalar.ShiftRight_IScalar_spec (UScalar.cast UScalarTy.U8 addr) (1#i32) (by scalar_tac)
            (by scalar_tac))
        exact ⟨z, hz⟩
  obtain ⟨w, hw⟩ := hw
  have hopen : ((false || (decide (i = 254#u16) && bus.rd && !bus.clk_t4)) ||
      (reading && !(decide (i = 254#u16) && bus.rd) && r &&
        core.option.Option.is_some bus.source)) = false := by
    rcases hg with hg | hg | hg <;> simp [hg, hi254, core.option.Option.is_some]
  have he' : net = { net with latches := closedAt eb r phi } := by rw [← he]
  unfold line_latches
  rw [hi]
  simp only [bind_ok, hs, hr, hw, hphi, hh, Bool.false_eq_true, ↓reduceIte]
  simp only [hi254, decide_false, Bool.false_and, Bool.false_or, Bool.and_false, Bool.or_false]
  rcases hg with hg | hg | hg
  all_goals simp only [hg, Bool.false_and, Bool.and_false, Bool.false_eq_true, ↓reduceIte,
    core.option.Option.is_some, bind_ok, Bool.or_false, Bool.not_false, Bool.true_and,
    Bool.and_true, Bool.not_true]
  all_goals (rw [ho]; conv_rhs => rw [he'])
  all_goals (cases r <;> cases phi <;> (try (simp at hg; done)) <;> simp [closedAt, settle_out])

end ceres_core.linedot
