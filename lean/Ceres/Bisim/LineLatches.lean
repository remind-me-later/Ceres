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

theorem ll1_index_loop_step (m : Std.U16) (slots : Std.Array (Option Std.U8) 10#usize)
    (lines : Std.U8) (found : Bool) (slot : Std.U8) :
    lowest_slot_loop m slots lines found slot =
      Std.bind (lowest_slot_loop.body m slots lines found slot) fun r =>
        match r with
        | .cont (lines1, found1, slot1) => lowest_slot_loop m slots lines1 found1 slot1
        | .done y => ok y := by
  unfold lowest_slot_loop
  rw [loop]
  congr 1
  funext r
  rcases r with ⟨lines1, found1, slot1⟩ | y <;> rfl

/-- The store's index loop, from any slot up to the last, goes through the slots. -/
theorem ll1_index_loop_spec (m : Std.U16) (slots : Std.Array (Option Std.U8) 10#usize)
    (lines : Std.U8) (found : Bool) (slot : Std.U8) (hs : slot.val ≤ 10) :
    lowest_slot_loop m slots lines found slot ⦃ _ => True ⦄ := by
  rw [ll1_index_loop_step]
  unfold lowest_slot_loop.body
  by_cases hj : slot < ceres_netlist.oam_scan.SLOTS
  · simp only [hj, ↓reduceIte]
    have hj' : slot.val < 10 := by simpa [ceres_netlist.oam_scan.SLOTS] using hj
    step
    simp only [lift, bind_ok]
    split
    · obtain ⟨o, ho⟩ := ll1_slots_ok slots slot hj'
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
    simp only [hm, bind_ok, lowest_slot]
    obtain ⟨x, hx, -⟩ := ceres_core.scan.spec_ok_exists
      (ll1_index_loop_spec m net.slots ix false 0#u8 (by scalar_tac))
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

/-! ### With the scan ended, `lineDotDL` is `lineDotD` but for the latches

The scan's and the store's edges read OAM's latches only for a save, which
an ended scan does not make: the dot is the same but for the latches, the
index lines and the CPU's read (`lineDotDL_idle`). -/

section idle
open ceres_core.scan (spec_ok_exists)

/-- Two line states the same but for OAM's latches, the store's index
lines and the CPU's read (what `line_latches` and `index_lines` set). -/
def LatchesIdx (m m' : NetLine) : Prop :=
  m' = { m with
    side := { m.side with latches := m'.side.latches }
    odd := m'.odd
    index := m'.index
    reading := m'.reading }


/-! ### The edge beside the DMA, with the scan ended, from sides alike but for the latches -/

/-- With the scan not ceno, an edge beside the DMA from a side with the same scan,
scanned and slots as `S` exists, and gives the same scan, scanned and slots as `S`'s. -/
theorem net_edge_dma_latch {S S' D : NetSide} {h : I32} {line : Line} {y : U8} {r : Bool}
    (hh : h.val ≤ 10000) (hc : S.scan.ceno = false) (hS : S'.scan = S.scan)
    (hsc : S'.scanned = S.scanned) (hsl : S'.slots = S.slots)
    (hd : net_edge_dma S h line y r = ok D) (hDc : D.scan.ceno = false) :
    ∃ D', net_edge_dma S' h line y r = ok D' ∧ D'.scan = D.scan ∧ D'.scanned = D.scanned ∧
      D'.slots = D.slots := by
  unfold ppu.display.objects.relation.net_edge_dma at hd
  obtain ⟨i, hi, hd⟩ := bind_eq_ok hd
  obtain ⟨i1, hi1, hd⟩ := bind_eq_ok hd
  obtain ⟨b, hb, hd⟩ := bind_eq_ok hd
  obtain ⟨b1, hb1, hd⟩ := bind_eq_ok hd
  obtain ⟨b2, hb2, hd⟩ := bind_eq_ok hd
  obtain ⟨ns, hns, hd⟩ := bind_eq_ok hd
  obtain ⟨i2, hi2, hd⟩ := bind_eq_ok hd
  obtain ⟨b3, hb3, hd⟩ := bind_eq_ok hd
  obtain ⟨b4, hb4, hd⟩ := bind_eq_ok hd
  obtain ⟨nol, hnol, hd⟩ := bind_eq_ok hd
  obtain ⟨o, ho, hdF⟩ := bind_eq_ok hd
  have hDs := save_tail hdF
  have hnsc : ns.ceno = false := by rw [← hDs.1]; exact hDc
  have ho0 : o = none := by
    rw [save_off hnsc] at ho
    simp only [Result.ok.injEq] at ho
    exact ho.symm
  subst ho0
  have hDsl : D.slots = S.slots := by
    have h' := hdF
    simp only [Result.ok.injEq] at h'
    subst h'
    rfl
  obtain ⟨nol', hnol'⟩ := settle_ok S'.latches
    { scanning := ns.scanning, run := r, dma_phi := b3, wuvu := b1, wosu := b4,
      fetch_read := false, fetch_hold := false } y
  refine ⟨{ S' with scan := ns, latches := nol', scanned := i2 }, ?_, ?_, ?_, ?_⟩
  · unfold ppu.display.objects.relation.net_edge_dma
    simp only [hi, hi1, hb, hb1, hb2, bind_ok]
    rw [hS, hsc, edge_y_free hc _ S'.latches.second S.latches.second, hns]
    simp only [hi2, hb3, hb4, hnol', bind_ok, save_off hnsc]
  · exact hDs.1.symm
  · exact hDs.2.symm
  · show S'.slots = D.slots
    rw [hDsl, hsl]

/-- Two lines alike but for the frame's `h`, `line`, pipe, scan, scanned, slots and
the OAM copies, end alike but for the latches, the odd latches, the index and the read. -/
theorem latchesIdx_of {m m' : NetLine} (hh : m'.h = m.h) (hl : m'.line = m.line)
    (hp : m'.pipe = m.pipe) (hsc : m'.side.scan = m.side.scan)
    (hsd : m'.side.scanned = m.side.scanned) (hsl : m'.side.slots = m.side.slots)
    (hx : m'.oamX = m.oamX) (hy : m'.oamY = m.oamY) (ht : m'.oamT = m.oamT)
    (ha : (m'.oamA = m.oamA ∧ m'.regs = m.regs)) (hv : m'.vram = m.vram) : LatchesIdx m m' := by
  unfold LatchesIdx
  obtain ⟨ha, hrg⟩ := ha
  rcases m with ⟨⟨s, l, sd, sl⟩, h, p, o, ln, x, y, t, a, vr, i, r, g⟩
  rcases m' with ⟨⟨s', l', sd', sl'⟩, h', p', o', ln', x', y', t', a', vr', i', r', g'⟩
  simp only at hh hl hp hsc hsd hsl hx hy ht ha hrg hv
  subst hh hl hp hsc hsd hsl hx hy ht ha hrg hv
  rfl

theorem endLine_latchesIdx {X Y : NetLine} (hh : X.h = Y.h) (hl : X.line = Y.line)
    (hp : X.pipe = Y.pipe) (hsc : X.side.scan = Y.side.scan)
    (hsd : X.side.scanned = Y.side.scanned) (hsl : X.side.slots = Y.side.slots)
    (hx : X.oamX = Y.oamX) (hy : X.oamY = Y.oamY) (ht : X.oamT = Y.oamT) (ha : (X.oamA = Y.oamA ∧ X.regs = Y.regs)) (hv : X.vram = Y.vram) :
    LatchesIdx (endLine X) (endLine Y) := by
  have hY : Y.h = 905#i32 ↔ X.h = 905#i32 := by rw [hh]
  apply latchesIdx_of
  all_goals
    unfold endLine
    by_cases hX : X.h = 905#i32
    · simp [hX, hY.2 hX, hl, hp, hsc, hsd, hsl, hx, hy, ht, ha, hv, hh]
    · have hY' : ¬ Y.h = 905#i32 := fun e => hX (hY.1 e)
      simp [hX, hY', hl, hp, hsc, hsd, hsl, hx, hy, ht, ha, hv, hh]

/-- With the scan ended, the dot with OAM's latches settled outside the
scan (`lineDotDL`) is `lineDotD`'s, but for the latches, the index lines and
the CPU's read. -/
theorem lineDotDL_idle (n : NetLine) (i : LineIn) (r : Bool) (hb : n.h.val ≤ 9000)
    (hs : NotScanning n) {o m} (hd : lineDotD n i r = ok (o, m)) :
    ∃ m', lineDotDL n i r = ok (o, m') ∧ LatchesIdx m m' := by
  obtain ⟨hs0, hs2⟩ := hs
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
  have hd1 := hs2 n.side.latches r n1 hn1
  have hn1c : n1.scan.ceno = false := ended_ceno hd1.1
  have hn2' := hd1.2 a n1.latches n2 ha hn2
  have hn2c : n2.scan.ceno = false := ended_ceno hn2'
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
    | (simp [hq2l, hDsl]; done)

end idle

/-! ### A quiet dot: `lineDotDL` is `lineDotD`

With the CPU off FExx, no read of it pending and no sprite fetch, OAM's
latches settle as the scan's and the store's edges leave them: the dot is
`lineDotD`'s but for the index lines (`lineDotDL_quiet`). -/

/-- A dot OAM's latches take quietly: the CPU's address off FExx at both
edges, its read not pending from the dot before, and the pipeline out of
mode 3 after both edges (no sprite fetch). -/
def QuietDot (n : NetLine) (i : LineIn) : Prop :=
  i.2.1.1.addr.val / 256 ≠ 254 ∧ i.2.1.2.addr.val / 256 ≠ 254 ∧ n.reading = false ∧
  ∀ e p, NetPipeline.edge n.pipe e = ok p → p.mode3 = false ∧
    ∀ (xs : Std.Array U8 10#usize) e' p', NetPipeline.edge { p with xs := xs } e' = ok p' →
      p'.mode3 = false

/-- OAM's latches with the scan not scanning and no fetch: `settle` closes them
as `closedAt` (precharged where `run` is off or the DMA's clock is up). -/
theorem lq_settle_closed (l : ceres_netlist.oam.NetOamLatches) (inp : ceres_netlist.oam.OamInputs)
    (y : U8) (hs : inp.scanning = false) (hf : inp.fetch_read = false)
    (hh : inp.fetch_hold = false) :
    ceres_netlist.oam.NetOamLatches.settle l inp y = ok (closedAt l inp.run inp.dma_phi) := by
  unfold ceres_netlist.oam.NetOamLatches.settle ceres_netlist.oam.OamInputs.latch_open
    ceres_netlist.oam.OamInputs.mode2 ceres_netlist.oam.OamInputs.precharge
  simp [ceres_netlist.oam.OamInputs.mode2, hs, hf, hh, closedAt, bind_ok]
  split <;> simp_all

/-- An edge beside the DMA that ends not scanning closes OAM's Y latches as `closedAt`. -/
theorem lq_net_closed {S D : NetSide} {h : I32} {line : Line} {y : U8} {r phi : Bool}
    (hphi : dma_phi h = ok phi) (hd : net_edge_dma S h line y r = ok D)
    (hs : D.scan.scanning = false) : D.latches = closedAt S.latches r phi := by
  unfold net_edge_dma at hd
  obtain ⟨i, hi, hd⟩ := bind_eq_ok hd
  obtain ⟨i1, hi1, hd⟩ := bind_eq_ok hd
  obtain ⟨b, hb, hd⟩ := bind_eq_ok hd
  obtain ⟨b1, hb1, hd⟩ := bind_eq_ok hd
  obtain ⟨b2, hb2, hd⟩ := bind_eq_ok hd
  obtain ⟨ns, hns, hd⟩ := bind_eq_ok hd
  obtain ⟨i2, hi2, hd⟩ := bind_eq_ok hd
  obtain ⟨b3, hb3, hd⟩ := bind_eq_ok hd
  obtain ⟨b4, hb4, hd⟩ := bind_eq_ok hd
  obtain ⟨nol, hnol, hd⟩ := bind_eq_ok hd
  obtain ⟨o, ho, hT⟩ := bind_eq_ok hd
  obtain ⟨hsc', hlat⟩ := save_tail3 hT
  have e3 : b3 = phi := Result.ok_injective (hb3.symm.trans hphi)
  subst e3
  rw [hsc'] at hs
  have e := lq_settle_closed S.latches
    { scanning := ns.scanning, run := r, dma_phi := b3, wuvu := b1, wosu := b4,
      fetch_read := false, fetch_hold := false } y hs rfl rfl
  rw [e, Result.ok.injEq] at hnol
  exact hlat.trans hnol.symm

/-- A store's edge beside the DMA that ends not scanning closes OAM's odd latches. -/
theorem lq_store_closed {xs : Array U8 10#usize} {odd : ceres_netlist.oam.NetOamLatches}
    {net : NetSide} {h : I32} {line : Line} {x : U8} {r phi : Bool}
    {res : (Array U8 10#usize) × ceres_netlist.oam.NetOamLatches}
    (hphi : dma_phi h = ok phi) (hs : net.scan.scanning = false)
    (hd : store_edge_dma xs odd net h line x r = ok res) : res.2 = closedAt odd r phi := by
  have h1 := store_edge_dma_odd hd
  obtain ⟨oi, hoi, h2⟩ := bind_eq_ok h1
  unfold scan_oam_inputs_dma at hoi
  obtain ⟨b, hb, hoi⟩ := bind_eq_ok hoi
  obtain ⟨b1, hb1, hoi⟩ := bind_eq_ok hoi
  obtain ⟨b2, hb2, hoi⟩ := bind_eq_ok hoi
  simp only [Result.ok.injEq] at hoi
  subst hoi
  have e3 : b = phi := Result.ok_injective (hb.symm.trans hphi)
  have e := lq_settle_closed odd
    { scanning := net.scan.scanning, run := r, dma_phi := b, wuvu := b1, wosu := b2,
      fetch_read := false, fetch_hold := false } x hs rfl rfl
  rw [e, Result.ok.injEq, e3] at h2
  exact h2.symm

/-- `line_latches` on a dot outside the scan (or with the scan running on the
line's own state) leaves the net and the odd latches, and reads nothing off
FExx. -/
theorem lq_line_latches (net : NetSide) (odd eb ob : ceres_netlist.oam.NetOamLatches)
    (reading : Bool) (p : NetPipeline) (ix : U8) (h : I32) (addr : U16) (r phi : Bool)
    (bus : OamBus) (oam : OamArrays) (hphi : dma_phi h = ok phi)
    (hfx : addr.val / 256 ≠ 254) (hm : p.mode3 = false)
    (hg : reading = false ∨ r = false ∨ bus.source = none)
    (hd : net.scan.scanning = true ∨ (net.scan.scanning = false ∧
      net.latches = closedAt eb r phi ∧ odd = closedAt ob r phi)) :
    line_latches net odd eb ob reading p ix h addr r bus oam = ok (false, net, odd) := by
  rcases hd with h1 | ⟨hs, he, ho⟩
  · obtain ⟨i, hi, hiv⟩ := shr8_ok addr
    have hi' : i ≠ 254#u16 := by
      intro e
      apply hfx
      rw [← hiv, e]
      rfl
    unfold line_latches
    rw [hi]
    simp [h1, hi']
  · exact line_latches_quiet net odd eb ob reading p ix h addr r bus oam phi hphi hs hm hfx hg he ho

theorem endLine_index_read (X : NetLine) (ix : U8) (rd : Bool) :
    endLine { X with index := ix, reading := rd } = { endLine X with index := ix, reading := rd } := by
  unfold endLine
  split <;> rfl

/-- A quiet dot with OAM's latches settled (`lineDotDL`) is `lineDotD`'s,
but for the store's index lines and the CPU's read (none). -/
theorem lineDotDL_quiet (n : NetLine) (i : LineIn) (r : Bool) (hb : n.h.val ≤ 9000)
    (hq : QuietDot n i) {o m} (hd : lineDotD n i r = ok (o, m)) :
    ∃ ix, lineDotDL n i r = ok (o, { m with index := ix, reading := false }) := by
  unfold QuietDot at hq
  obtain ⟨hf1, hf2, hrd, hpipe⟩ := hq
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
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simpa using this
  have ha10 : a.val ≤ 10000 := by omega
  obtain ⟨phi1, hphi1⟩ := dma_phi_ok n.h hh10
  obtain ⟨phi2, hphi2⟩ := dma_phi_ok a ha10
  have hpm1 : p1.mode3 = false := (hpipe _ _ hp1).1
  have hpm2 : p2.mode3 = false := (hpipe _ _ hp1).2 _ _ _ hp2
  -- the first edge: its line_latches leave the net and the odd latches
  have hd1 : n1.scan.scanning = true ∨ (n1.scan.scanning = false ∧
      n1.latches = closedAt n.side.latches r phi1 ∧ r1.2 = closedAt n.odd r phi1) := by
    by_cases hsc : n1.scan.scanning = true
    · exact Or.inl hsc
    · have hs : n1.scan.scanning = false := by simpa using hsc
      exact Or.inr ⟨hs, lq_net_closed hphi1 hn1 hs, lq_store_closed hphi1 hs hr1⟩
  have hq1 : line_latches n1 r1.2 n.side.latches n.odd n.reading ({ p1 with xs := r1.1 })
      n.index n.h i.2.1.1.addr r i.1.1 (arraysOf n) = ok (false, n1, r1.2) :=
    lq_line_latches n1 r1.2 n.side.latches n.odd n.reading ({ p1 with xs := r1.1 }) n.index
      n.h i.2.1.1.addr r phi1 i.1.1 (arraysOf n) hphi1 hf1 hpm1 (Or.inl hrd) hd1
  obtain ⟨ix1, hix1⟩ := index_lines_ok n.index { p1 with xs := r1.1 } n1
  -- the second edge
  have hd2 : n2.scan.scanning = true ∨ (n2.scan.scanning = false ∧
      n2.latches = closedAt n1.latches r phi2 ∧ r2.2 = closedAt r1.2 r phi2) := by
    by_cases hsc : n2.scan.scanning = true
    · exact Or.inl hsc
    · have hs : n2.scan.scanning = false := by simpa using hsc
      exact Or.inr ⟨hs, lq_net_closed hphi2 hn2 hs, lq_store_closed hphi2 hs hr2⟩
  have hq2 : line_latches n2 r2.2 n1.latches r1.2 false ({ p2 with xs := r2.1 }) ix1 a
      i.2.1.2.addr r i.1.2 (arraysOf n) = ok (false, n2, r2.2) :=
    lq_line_latches n2 r2.2 n1.latches r1.2 false ({ p2 with xs := r2.1 }) ix1 a
      i.2.1.2.addr r phi2 i.1.2 (arraysOf n) hphi2 hf2 hpm2 (Or.inl rfl) hd2
  obtain ⟨ix2, hix2⟩ := index_lines_ok ix1 { p2 with xs := r2.1 } n2
  have hL : lineDotDL n i r = ok (p1.mode3 && !s1 && s2, endLine { n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2, index := ix2, reading := false }) := by
    unfold lineDotDL
    simp only [hn1, he1, hp1, hs1, hx1, hr1, hq1, hix1, ha, hn2, he2, hp2, hs2', hx2, hr2, hq2,
      hix2, hbb, bind_ok]
  refine ⟨ix2, ?_⟩
  rw [hL]
  exact congrArg (fun m' => (ok (p1.mode3 && !s1 && s2, m') : Result (Bool × NetLine)))
    (endLine_index_read { n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2 } ix2 false)

/-! ### With the scan running: `lineDotDL` is `lineDotD` but for the latches

While the scan runs `line_latches` leaves the latches to it, so the scan's
edges see `lineDotD`'s; once it has ended the latches settle apart
(`lineDotDL_scanning`, with `lineDotDL_idle` the line's dots after the
scan's first edge). -/

/-- With the scan running, `line_latches` returns the side, the odd latches
and the Bool it computes first, and leaves the side and the latches as they are. -/
theorem line_latches_scanning_ok (net : NetSide) (odd eb ob : ceres_netlist.oam.NetOamLatches)
    (reading : Bool) (p : NetPipeline) (ix : U8) (h : I32) (addr : U16)
    (r : Bool) (bus : OamBus) (oam : OamArrays) (hsc : net.scan.scanning = true) :
    ∃ b, line_latches net odd eb ob reading p ix h addr r bus oam = ok (b, net, odd) := by
  obtain ⟨i, hi⟩ := ll1_ushr_ok addr 8#i32 (by scalar_tac) (by scalar_tac)
  unfold line_latches
  simp only [hi, bind_ok, hsc, ite_true]
  exact ⟨_, rfl⟩

/-- With the scan running after the dot's first edge, `line_latches` leaves
that edge's latches (the scan's own), the second edge runs as `lineDotD`'s,
and what `line_latches` does after it shows in the latches alone: the dot
is `lineDotD`'s but for the latches, the index lines and the CPU's read. -/
theorem lineDotDL_scanning (n : NetLine) (i : LineIn) (r : Bool) (hb : n.h.val ≤ 9000)
    (hs : ∀ n1, net_edge_dma n.side n.h n.line (ysOf n).1 r = ok n1 → n1.scan.scanning = true)
    {o m} (hd : lineDotD n i r = ok (o, m)) :
    ∃ m', lineDotDL n i r = ok (o, m') ∧ LatchesIdx m m' := by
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
  have hsc1 : n1.scan.scanning = true := hs n1 hn1
  have hh10 : n.h.val ≤ 10000 := by omega
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simpa using this
  have ha10 : a.val ≤ 10000 := by omega
  -- the first edge's `line_latches` is the scan's: the side and the odd latches stay
  obtain ⟨b1, hq1⟩ := line_latches_scanning_ok n1 r1.2 n.side.latches n.odd n.reading
    {p1 with xs := r1.1} n.index n.h i.2.1.1.addr r i.1.1 (arraysOf n) hsc1
  obtain ⟨ix1, hix1⟩ := index_lines_ok n.index {p1 with xs := r1.1} n1
  -- the second edge's `line_latches`, from the second edge's latches
  obtain ⟨q2, hq2, hq2P⟩ := line_latches_ok n2 r2.2 n1.latches r1.2 b1 {p2 with xs := r2.1}
    ix1 a ha10 i.2.1.2.addr r i.1.2 (arraysOf n)
  obtain ⟨ix2, hix2⟩ := index_lines_ok ix1 {p2 with xs := r2.1} q2.2.1
  have hq2s : q2.2.1.scan = n2.scan := by
    have := congrArg (fun s : NetSide => s.scan) hq2P
    exact this
  have hq2c : q2.2.1.scanned = n2.scanned := by
    have := congrArg (fun s : NetSide => s.scanned) hq2P
    exact this
  have hq2l : q2.2.1.slots = n2.slots := by
    have := congrArg (fun s : NetSide => s.slots) hq2P
    exact this
  have hL : lineDotDL n i r = ok (p1.mode3 && !s1 && s2, endLine { n with side := q2.2.1, h := b, pipe := { p2 with xs := r2.1 }, odd := q2.2.2, index := ix2, reading := q2.1 }) := by
    unfold lineDotDL
    simp only [hn1, he1, hp1, hs1, hx1, hr1, hq1, hix1, ha, hn2, he2, hp2, hs2', hx2, hr2, hq2,
      hix2, hbb, bind_ok]
  refine ⟨_, hL, ?_⟩
  apply endLine_latchesIdx
  all_goals first
    | rfl
    | (simp [hq2s]; done)
    | (simp [hq2c]; done)
    | simp [hq2l]

/-! ### The line's first dot

Its first edge comes before the scan starts, so `line_latches` may leave
the latches anything there; the scan's first edge then runs from them as
from the latches the first edge left (`hFD`), and the dot is `lineDotD`'s
but for the latches (`lineDotDL_first`). -/

/-- The line's first dot (`-7`), the DMA off: with OAM's latches settled
(`lineDotDL`) it is `lineDotD`'s but for the latches, the index lines and
the CPU's read, where the scan's first edge, from whatever latches the
first edge leaves, saves nothing and keeps the pipeline's X (`hFD`,
`first_dot_alike`); its side is the scan's from the latches
`line_latches` left after the first edge (`l`). -/
theorem lineDotDL_first (n : NetLine) (i : LineIn) (hh : n.h = (-7)#i32)
    (hFD : ∀ n1 a l (xs : Std.Array U8 10#usize) odd odd_mid x ra,
      net_edge n.side (-7)#i32 n.line (ysOf n).1 = ok n1 →
      net_edge n1 (-6)#i32 n.line (ysOf n).2 = ok a →
      store_edge xs odd a (-6)#i32 n.line x = ok ra →
      ∃ b rb, net_edge { n1 with latches := l } (-6)#i32 n.line (ysOf n).2 = ok b ∧
        store_edge xs odd_mid b (-6)#i32 n.line x = ok rb ∧
        b = { a with latches := b.latches } ∧ rb.1 = ra.1)
    (hs6 : ∀ n1 l b, net_edge n.side (-7)#i32 n.line (ysOf n).1 = ok n1 →
      net_edge { n1 with latches := l } (-6)#i32 n.line (ysOf n).2 = ok b → b.scan.scanning = true)
    {o m} (hd : lineDotD n i false = ok (o, m)) :
    ∃ m' l n1, lineDotDL n i false = ok (o, m') ∧ LatchesIdx m m' ∧
      net_edge n.side (-7)#i32 n.line (ysOf n).1 = ok n1 ∧
      net_edge { n1 with latches := l } (-6)#i32 n.line (ysOf n).2 = ok m'.side := by
  have hh10 : n.h.val ≤ 10000 := by rw [hh]; decide
  have ha : n.h + 1#i32 = ok (-6)#i32 := by rw [hh]; rfl
  have hb2 : n.h + 2#i32 = ok (-5)#i32 := by rw [hh]; rfl
  have ha10 : ((-6)#i32 : I32).val ≤ 10000 := by decide
  have hne : ∀ X : NetLine, X.h = (-5)#i32 → (endLine X).side = X.side := by
    intro X hX
    rw [endLine_of_ne (n := X) (by rw [hX]; decide)]
  unfold lineDotD at hd
  obtain ⟨n1, hn1, hd⟩ := bind_eq_ok hd
  obtain ⟨e1, he1, hd⟩ := bind_eq_ok hd
  obtain ⟨p1, hp1, hd⟩ := bind_eq_ok hd
  obtain ⟨s1, hs1, hd⟩ := bind_eq_ok hd
  obtain ⟨x1, hx1, hd⟩ := bind_eq_ok hd
  obtain ⟨r1, hr1, hd⟩ := bind_eq_ok hd
  obtain ⟨a, ha', hd⟩ := bind_eq_ok hd
  rw [ha] at ha'
  simp only [Result.ok.injEq] at ha'
  subst ha'
  obtain ⟨n2, hn2, hd⟩ := bind_eq_ok hd
  obtain ⟨e2, he2, hd⟩ := bind_eq_ok hd
  obtain ⟨p2, hp2, hd⟩ := bind_eq_ok hd
  obtain ⟨s2, hs2, hd⟩ := bind_eq_ok hd
  obtain ⟨x2, hx2, hd⟩ := bind_eq_ok hd
  obtain ⟨r2, hr2, hd⟩ := bind_eq_ok hd
  obtain ⟨b, hbb, hd⟩ := bind_eq_ok hd
  simp only [Result.ok.injEq, Prod.mk.injEq] at hd
  obtain ⟨ho, hm⟩ := hd
  subst ho hm
  rw [hb2] at hbb
  simp only [Result.ok.injEq] at hbb
  subst hbb
  -- the plain edges and stores of `lineDotD`
  have hn1p : net_edge n.side (-7)#i32 n.line (ysOf n).1 = ok n1 := by
    rw [← hh, ← net_edge_dma_off n.side n.h n.line (ysOf n).1 hh10]; exact hn1
  have hn2p : net_edge n1 (-6)#i32 n.line (ysOf n).2 = ok n2 := by
    rw [← net_edge_dma_off n1 (-6)#i32 n.line (ysOf n).2 ha10]; exact hn2
  have hr2p : store_edge p2.xs r1.2 n2 (-6)#i32 n.line x2 = ok r2 := by
    rw [← store_edge_dma_off p2.xs r1.2 n2 (-6)#i32 n.line x2 ha10]; exact hr2
  -- the DL's first edge's latches
  obtain ⟨q1, hq1, hq1P⟩ := line_latches_ok n1 r1.2 n.side.latches n.odd n.reading
    { p1 with xs := r1.1 } n.index n.h hh10 i.2.1.1.addr false i.1.1 (arraysOf n)
  obtain ⟨ix1, hix1⟩ := index_lines_ok n.index { p1 with xs := r1.1 } q1.2.1
  -- the DL's second edge and store
  obtain ⟨nbD, rb, hnbF, hrbF, hbeq, hrbeq⟩ :=
    hFD n1 n2 q1.2.1.latches p2.xs r1.2 q1.2.2 x2 r2 hn1p hn2p hr2p
  have hnbD : net_edge_dma q1.2.1 (-6)#i32 n.line (ysOf n).2 false = ok nbD := by
    rw [net_edge_dma_off _ _ _ _ ha10, hq1P]; exact hnbF
  have hsc6 : nbD.scan.scanning = true := hs6 n1 q1.2.1.latches nbD hn1p hnbF
  have hsc : nbD.scan = n2.scan := by rw [hbeq]
  have hsd : nbD.scanned = n2.scanned := by rw [hbeq]
  have hsl : nbD.slots = n2.slots := by rw [hbeq]
  have he2D : ceres_core.rest.outInputs nbD.scan (-6)#i32 i.2.1.2 = ok e2 := by
    rw [hsc]; exact he2
  have hxD : x_of n.oamX nbD.scan.index = ok x2 := by
    rw [hsc]; exact hx2
  have hrbD : store_edge_dma p2.xs q1.2.2 nbD (-6)#i32 n.line x2 false = ok rb := by
    rw [store_edge_dma_off _ _ _ _ _ _ ha10]; exact hrbF
  obtain ⟨bb, hq2⟩ := line_latches_scanning_ok nbD rb.2 q1.2.1.latches q1.2.2 q1.1
    { p2 with xs := rb.1 } ix1 (-6)#i32 i.2.1.2.addr false i.1.2 (arraysOf n) hsc6
  obtain ⟨ix2, hix2⟩ := index_lines_ok ix1 { p2 with xs := rb.1 } nbD
  have hL : lineDotDL n i false = ok (p1.mode3 && !s1 && s2, endLine { n with
      side := nbD, h := (-5)#i32, pipe := { p2 with xs := rb.1 }, odd := rb.2,
      index := ix2, reading := bb }) := by
    unfold lineDotDL
    simp only [hn1, he1, hp1, hs1, hx1, hr1, hq1, hix1, ha, hnbD, he2D, hp2, hs2, hxD,
      hrbD, hq2, hix2, hb2, bind_ok]
  refine ⟨_, q1.2.1.latches, n1, hL, ?_, hn1p, ?_⟩
  · apply endLine_latchesIdx
    · rfl
    · rfl
    · simp only [hrbeq]
    · exact hsc.symm
    · exact hsd.symm
    · exact hsl.symm
    · rfl
    · rfl
    · rfl
    · exact ⟨rfl, rfl⟩
    · rfl
  · rw [hne _ rfl]
    exact hnbF

/-! ### With the scan running at both edges: the latches are the scan's -/

/-- With the scan running after both of the dot's edges, `line_latches`
leaves the latches, odd and even, to it: the dot is `lineDotD`'s but for
the index lines and the CPU's read. -/
theorem lineDotDL_scanning2 (n : NetLine) (i : LineIn) (r : Bool)
    (hs : ∀ n1, net_edge_dma n.side n.h n.line (ysOf n).1 r = ok n1 → n1.scan.scanning = true ∧
      ∀ a n2, n.h + 1#i32 = ok a → net_edge_dma n1 a n.line (ysOf n).2 r = ok n2 →
        n2.scan.scanning = true)
    {o m} (hd : lineDotD n i r = ok (o, m)) :
    ∃ ix rd, lineDotDL n i r = ok (o, { m with index := ix, reading := rd }) := by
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
  obtain ⟨hsc1, hs2⟩ := hs n1 hn1
  have hsc2 : n2.scan.scanning = true := hs2 a n2 ha hn2
  -- both edges' `line_latches` leave the side and the odd latches to the scan
  obtain ⟨b1, hq1⟩ := line_latches_scanning_ok n1 r1.2 n.side.latches n.odd n.reading
    {p1 with xs := r1.1} n.index n.h i.2.1.1.addr r i.1.1 (arraysOf n) hsc1
  obtain ⟨ix1, hix1⟩ := index_lines_ok n.index {p1 with xs := r1.1} n1
  obtain ⟨bb, hq2⟩ := line_latches_scanning_ok n2 r2.2 n1.latches r1.2 b1 {p2 with xs := r2.1}
    ix1 a i.2.1.2.addr r i.1.2 (arraysOf n) hsc2
  obtain ⟨ix2, hix2⟩ := index_lines_ok ix1 {p2 with xs := r2.1} n2
  have hL : lineDotDL n i r = ok (p1.mode3 && !s1 && s2, endLine { n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2, index := ix2, reading := bb }) := by
    unfold lineDotDL
    simp only [hn1, he1, hp1, hs1, hx1, hr1, hq1, hix1, ha, hn2, he2, hp2, hs2', hx2, hr2, hq2,
      hix2, hbb, bind_ok]
  refine ⟨ix2, bb, ?_⟩
  rw [hL]
  exact congrArg (fun m' => (ok (p1.mode3 && !s1 && s2, m') : Result (Bool × NetLine)))
    (endLine_index_read { n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2 } ix2 bb)

/-! ### A quiet dot by the fetch's flags

With the DMA off, the CPU off FExx and the dot's pipelines fetching no
sprite, OAM's latches settle as the scan's and the store's edges leave
them, whether the scan runs or not and whatever the pipeline's mode
(`lineDotDL_quietAt`; past the scan the pipeline is in mode 3 already,
its sprite fetch at rest). -/

/-- A dot OAM's latches take quietly, the DMA off: the CPU's address off
FExx at both edges, and the pipelines the dot's edges make not fetching a
sprite (`fetch_read`, `fetch_hold` false). The CPU's read pending from the
dot before matters only beside the DMA. -/
def QuietAt (n : NetLine) (i : LineIn) (r : Bool) : Prop :=
  i.2.1.1.addr.val / 256 ≠ 254 ∧ i.2.1.2.addr.val / 256 ≠ 254 ∧
  ∀ n1 e1 p1, net_edge_dma n.side n.h n.line (ysOf n).1 r = ok n1 →
    ceres_core.rest.outInputs n1.scan n.h i.2.1.1 = ok e1 → NetPipeline.edge n.pipe e1 = ok p1 →
    fetch_read p1 = ok false ∧ fetch_hold p1 = ok false ∧
    ∀ x1 r1 a n2 e2 p2, x_of n.oamX n1.scan.index = ok x1 →
      store_edge_dma p1.xs n.odd n1 n.h n.line x1 r = ok r1 → n.h + 1#i32 = ok a →
      net_edge_dma n1 a n.line (ysOf n).2 r = ok n2 →
      ceres_core.rest.outInputs n2.scan a i.2.1.2 = ok e2 →
      NetPipeline.edge { p1 with xs := r1.1 } e2 = ok p2 →
      fetch_read p2 = ok false ∧ fetch_hold p2 = ok false

/-- The fetch's flags read only the mode and the sprite, not the store's
sequence `xs`: the same for any `xs`. -/
theorem fetch_read_xs (p : NetPipeline) (x : Std.Array U8 10#usize) :
    fetch_read { p with xs := x } = fetch_read p := by
  unfold fetch_read; rfl

theorem fetch_hold_xs (p : NetPipeline) (x : Std.Array U8 10#usize) :
    fetch_hold { p with xs := x } = fetch_hold p := by
  unfold fetch_hold; rfl

/-- With the scan running, `line_latches` leaves the latches and returns `false`
off FExx, whatever the pipeline. -/
theorem lqa_scan (net : NetSide) (odd eb ob : ceres_netlist.oam.NetOamLatches)
    (reading : Bool) (p : NetPipeline) (ix : U8) (h : I32) (addr : U16) (r : Bool) (bus : OamBus)
    (oam : OamArrays) (hsc : net.scan.scanning = true) (hfx : addr.val / 256 ≠ 254) :
    line_latches net odd eb ob reading p ix h addr r bus oam = ok (false, net, odd) := by
  obtain ⟨i, hi, hiv⟩ := shr8_ok addr
  have hi' : i ≠ 254#u16 := by
    intro e
    apply hfx
    rw [← hiv, e]
    rfl
  unfold line_latches
  rw [hi]
  simp [hsc, hi']

/-- `line_latches_quiet` with the fetch's flags off in place of mode 3. -/
theorem line_latches_quiet_f (net : NetSide) (odd eb ob : ceres_netlist.oam.NetOamLatches)
    (reading : Bool) (p : NetPipeline) (ix : U8) (h : I32) (addr : U16) (r : Bool) (bus : OamBus)
    (oam : OamArrays) (phi : Bool) (hphi : dma_phi h = ok phi)
    (hs : net.scan.scanning = false) (hfr : fetch_read p = ok false)
    (hfh : fetch_hold p = ok false) (hfx : addr.val / 256 ≠ 254)
    (hg : reading = false ∨ r = false ∨ bus.source = none)
    (he : net.latches = closedAt eb r phi) (ho : odd = closedAt ob r phi) :
    line_latches net odd eb ob reading p ix h addr r bus oam = ok (false, net, odd) := by
  obtain ⟨i, hi, hiv⟩ := shr8_ok addr
  have hi254 : i ≠ 254#u16 := by
    intro h
    apply hfx
    rw [← hiv, h]
    rfl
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
  simp only [bind_ok, hs, hfr, hw, hphi, hfh, Bool.false_eq_true, ↓reduceIte]
  simp only [hi254, decide_false, Bool.false_and, Bool.false_or, Bool.or_false]
  rcases hg with hg | hg | hg
  all_goals simp only [hg, Bool.false_and, Bool.and_false, Bool.false_eq_true, ↓reduceIte,
    core.option.Option.is_some, bind_ok]
  all_goals (rw [ho]; conv_rhs => rw [he'])
  all_goals (cases r <;> cases phi <;> (try (simp at hg; done)) <;> simp [closedAt, settle_out])

/-- A quiet dot with OAM's latches settled (`lineDotDL`), the DMA's run `r`
in it, none read just before where it runs, is
`lineDotD`'s, but for the store's index lines and the CPU's read (none). -/
theorem lineDotDL_quietAt (n : NetLine) (i : LineIn) (hb : n.h.val ≤ 9000)
    {r : Bool} (hq : QuietAt n i r)
    (hrd : n.reading = false ∨ r = false) {o m} (hd : lineDotD n i r = ok (o, m)) :
    ∃ ix, lineDotDL n i r = ok (o, { m with index := ix, reading := false }) := by
  obtain ⟨hf1, hf2, hpipe⟩ := hq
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
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simpa using this
  have ha10 : a.val ≤ 10000 := by omega
  obtain ⟨phi1, hphi1⟩ := dma_phi_ok n.h hh10
  obtain ⟨phi2, hphi2⟩ := dma_phi_ok a ha10
  obtain ⟨hfr1, hfh1, hrest⟩ := hpipe _ _ _ hn1 he1 hp1
  obtain ⟨hfr2, hfh2⟩ := hrest _ _ _ _ _ _ hx1 hr1 ha hn2 he2 hp2
  have hfr1' : fetch_read { p1 with xs := r1.1 } = ok false := by
    rw [fetch_read_xs]; exact hfr1
  have hfh1' : fetch_hold { p1 with xs := r1.1 } = ok false := by
    rw [fetch_hold_xs]; exact hfh1
  have hfr2' : fetch_read { p2 with xs := r2.1 } = ok false := by
    rw [fetch_read_xs]; exact hfr2
  have hfh2' : fetch_hold { p2 with xs := r2.1 } = ok false := by
    rw [fetch_hold_xs]; exact hfh2
  -- the first edge: its line_latches leave the net and the odd latches
  have hd1 : n1.scan.scanning = true ∨ (n1.scan.scanning = false ∧
      n1.latches = closedAt n.side.latches r phi1 ∧ r1.2 = closedAt n.odd r phi1) := by
    by_cases hsc : n1.scan.scanning = true
    · exact Or.inl hsc
    · have hs : n1.scan.scanning = false := by simpa using hsc
      exact Or.inr ⟨hs, lq_net_closed hphi1 hn1 hs, lq_store_closed hphi1 hs hr1⟩
  have hq1 : line_latches n1 r1.2 n.side.latches n.odd n.reading ({ p1 with xs := r1.1 })
      n.index n.h i.2.1.1.addr r i.1.1 (arraysOf n) = ok (false, n1, r1.2) := by
    rcases hd1 with hsc | ⟨hs, he, ho⟩
    · exact lqa_scan n1 r1.2 n.side.latches n.odd n.reading ({ p1 with xs := r1.1 }) n.index
        n.h i.2.1.1.addr r i.1.1 (arraysOf n) hsc hf1
    · exact line_latches_quiet_f n1 r1.2 n.side.latches n.odd n.reading ({ p1 with xs := r1.1 })
        n.index n.h i.2.1.1.addr r i.1.1 (arraysOf n) phi1 hphi1 hs hfr1' hfh1' hf1
        (hrd.imp id Or.inl) he ho
  obtain ⟨ix1, hix1⟩ := index_lines_ok n.index { p1 with xs := r1.1 } n1
  -- the second edge
  have hd2 : n2.scan.scanning = true ∨ (n2.scan.scanning = false ∧
      n2.latches = closedAt n1.latches r phi2 ∧ r2.2 = closedAt r1.2 r phi2) := by
    by_cases hsc : n2.scan.scanning = true
    · exact Or.inl hsc
    · have hs : n2.scan.scanning = false := by simpa using hsc
      exact Or.inr ⟨hs, lq_net_closed hphi2 hn2 hs, lq_store_closed hphi2 hs hr2⟩
  have hq2 : line_latches n2 r2.2 n1.latches r1.2 false ({ p2 with xs := r2.1 }) ix1 a
      i.2.1.2.addr r i.1.2 (arraysOf n) = ok (false, n2, r2.2) := by
    rcases hd2 with hsc | ⟨hs, he, ho⟩
    · exact lqa_scan n2 r2.2 n1.latches r1.2 false ({ p2 with xs := r2.1 }) ix1 a
        i.2.1.2.addr r i.1.2 (arraysOf n) hsc hf2
    · exact line_latches_quiet_f n2 r2.2 n1.latches r1.2 false ({ p2 with xs := r2.1 }) ix1 a
        i.2.1.2.addr r i.1.2 (arraysOf n) phi2 hphi2 hs hfr2' hfh2' hf2
        (Or.inl rfl) he ho
  obtain ⟨ix2, hix2⟩ := index_lines_ok ix1 { p2 with xs := r2.1 } n2
  have hL : lineDotDL n i r = ok (p1.mode3 && !s1 && s2, endLine { n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2, index := ix2, reading := false }) := by
    unfold lineDotDL
    simp only [hn1, he1, hp1, hs1, hx1, hr1, hq1, hix1, ha, hn2, he2, hp2, hs2', hx2, hr2, hq2,
      hix2, hbb, bind_ok]
  refine ⟨ix2, ?_⟩
  rw [hL]
  exact congrArg (fun m' => (ok (p1.mode3 && !s1 && s2, m') : Result (Bool × NetLine)))
    (endLine_index_read { n with side := n2, h := b, pipe := { p2 with xs := r2.1 }, odd := r2.2 } ix2 false)

end ceres_core.linedot
