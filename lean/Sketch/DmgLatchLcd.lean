import Sketch.DmgLatchLayer

/-!
OAM's latches through the LCD's switch: off, turned on, and line 0 up to
mode 3's start, where the netlist's scan does not run (`latch_step` takes
the line's other phases).
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_netlist.render_edge (NetPipeline)
open ceres_core.ppu.display.objects.relation (Line NetSide)
open ceres_core.ppu.display.glue (loop_of oam_byte dot_done)
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.background.relation.latches (ids_at_rest ids_held)
open ceres_core.ppu.display.objects.relation (fetch_read line_latches settle_out x_of
  first_side_at)
open ceres_core.ppu.display.background.relation.rest (first_pipe_at xs_empty)
open ceres_core.ppu.display.glue.lcd (off_at first_at first_from lcd_on_from lcd_off_from)
open ceres_core.mode3

/-- Line 0's pipeline never reads OAM for a sprite, nor holds its latches. -/
theorem first_pipe_fetch {p : NetPipeline} {h : I32} (hp : first_pipe_at p h = ok true) :
    fetch_read p = ok false ∧ ppu.display.objects.relation.fetch_hold p = ok false := by
  have off : p.mode3 = false → fetch_read p = ok false ∧
      ppu.display.objects.relation.fetch_hold p = ok false := by
    intro m
    unfold ppu.display.objects.relation.fetch_read ppu.display.objects.relation.fetch_hold
    simp [m, lift]
  have rest : ∀ b, ppu.display.background.relation.rest.out_of_mode3 p = ok b → b = true →
      p.mode3 = false := by
    intro b h e
    unfold ppu.display.background.relation.rest.out_of_mode3 at h
    have h' := Result.ok_injective h
    rw [e] at h'
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h'
    cases m : p.mode3
    · rfl
    · simp [m] at h'
  unfold first_pipe_at at hp
  split at hp
  · unfold ppu.display.background.relation.rest.reset_rest at hp
    obtain ⟨b, hb, hp⟩ := bind_eq_ok hp
    obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    refine off (rest b hb ?_)
    cases b
    · simp at hp
    · rfl
  split at hp
  · obtain ⟨b, hb, hp⟩ := bind_eq_ok hp
    iterate 5 obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    refine off (rest b hb ?_)
    cases b
    · simp at hp
    · rfl
  · iterate 6 obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    have h' := Result.ok_injective hp
    rw [Bool.and_eq_true] at h'
    obtain ⟨h', tyfo⟩ := h'
    iterate 4 (rw [Bool.and_eq_true] at h'; replace h' := h'.1)
    rw [Bool.and_eq_true] at h'
    have step : p.sprite.step = ppu.display.background.relation.SPRITE_DONE := by simpa using h'.2
    have s6 : p.sprite.step &&& 6#u8 = 4#u8 := by
      simp only [ppu.display.background.relation.SPRITE_DONE, global_simps] at step
      rw [step]
      rfl
    unfold ppu.display.objects.relation.fetch_read ppu.display.objects.relation.fetch_hold
    simp [s6, lift]

/-- `xs_empty` from a slot on: those slots hold no X. -/
theorem xs_empty_from {xs : Std.Array U8 10#usize} : ∀ (m : Nat) (slot : Usize) (e : Bool),
    10 - slot.val = m → ppu.display.background.relation.rest.xs_empty_loop xs e slot = ok true →
    e = true ∧ ∀ j, slot.val ≤ j → j < 10 → xs.val[j]! = ceres_netlist.render_edge.NO_X := by
  intro m
  induction m with
  | zero =>
    intro slot e hm h
    unfold ppu.display.background.relation.rest.xs_empty_loop at h
    rw [loop.eq_def] at h
    simp only [ppu.display.background.relation.rest.xs_empty_loop.body] at h
    have : ¬ slot < ceres_netlist.render_edge.SLOTS := by
      simp only [ceres_netlist.render_edge.SLOTS]
      scalar_tac
    simp only [this, ↓reduceIte, bind_ok, Result.ok.injEq] at h
    exact ⟨h, fun j h1 h2 => by omega⟩
  | succ m ih =>
    intro slot e hm h
    unfold ppu.display.background.relation.rest.xs_empty_loop at h
    rw [loop.eq_def] at h
    simp only [ppu.display.background.relation.rest.xs_empty_loop.body] at h
    have : slot < ceres_netlist.render_edge.SLOTS := by
      simp only [ceres_netlist.render_edge.SLOTS]
      scalar_tac
    simp only [this, ↓reduceIte] at h
    obtain ⟨r, hr, h⟩ := bind_eq_ok h
    obtain ⟨i, hi, hr⟩ := bind_eq_ok hr
    obtain ⟨slot1, h1, hr⟩ := bind_eq_ok hr
    cases Result.ok_injective hr
    have h1v : slot1.val = slot.val + 1 := by
      obtain ⟨z, hz, hv⟩ := ceres_core.scan.spec_ok_exists
        (Std.Usize.add_spec (x := slot) (y := 1#usize) (by scalar_tac))
      obtain rfl := Result.ok_injective (hz.symm.trans h1)
      simpa using hv
    obtain ⟨he, hj⟩ := ih slot1 _ (by omega) h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at he
    refine ⟨he.1, fun j h2 h3 => ?_⟩
    by_cases hjs : j = slot.val
    · obtain ⟨v, hv, ev⟩ := ceres_core.scan.spec_ok_exists
        (Std.Array.index_usize_spec xs slot (by simp only [Std.Array.length_eq]; scalar_tac))
      obtain rfl := Result.ok_injective (hv.symm.trans hi)
      rw [hjs, ← he.2, ev, getElem!_pos xs.val slot.val (by
        simp only [Std.Array.length_eq]; scalar_tac)]
    · exact hj j (by omega) h3

/-- A dot of line 0 before mode 3's loop does what each edge's settle does to
OAM's latches, with the sprite fetch idle. -/
-- @assumes pipeline-first-line
theorem net_first_dot (kE : ceres_core.rest.KaniFirstEdge) {n n' : NetLine} {i : LineIn}
    {o : Bool} {P0 P1 P2 : ceres_netlist.oam.NetOamLatches → ceres_netlist.oam.NetOamLatches → Prop}
    (hf : FirstN n) (h165 : n.h.val ≤ 165) (hd : lineDotDL n i false = ok (o, n'))
    (h1e : ∀ {net odd eb ob rd p ix h r},
      line_latches net odd eb ob rd p ix h i.2.1.1.addr false i.1.1 (arraysOf n) = ok r →
      net.scan.scanning = false → fetch_read p = ok false →
      ppu.display.objects.relation.fetch_hold p = ok false → P0 eb ob → P1 r.2.1.latches r.2.2)
    (h2e : ∀ {net odd eb ob rd p ix h r},
      line_latches net odd eb ob rd p ix h i.2.1.2.addr false i.1.2 (arraysOf n) = ok r →
      net.scan.scanning = false → fetch_read p = ok false →
      ppu.display.objects.relation.fetch_hold p = ok false → P1 eb ob → P2 r.2.1.latches r.2.2)
    (h0 : P0 n.side.latches n.odd) :
    P2 n'.side.latches n'.odd := by
  have hns := s4_notScanning_line0 kE (i := i) hf h165
  obtain ⟨hlo, -, -, ⟨hp, hpv, hs, hpa⟩, -⟩ := hf
  obtain ⟨-, -, hns2⟩ := hns
  have hb10 : n.h.val ≤ 10000 := by omega
  unfold lineDotDL at hd
  obtain ⟨n1, hn1, hd⟩ := bind_eq_ok hd
  obtain ⟨e1, he1, hd⟩ := bind_eq_ok hd
  obtain ⟨p1, hp1, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨x1, hx1, hd⟩ := bind_eq_ok hd
  obtain ⟨r1, hr1, hd⟩ := bind_eq_ok hd
  obtain ⟨q1, hq1, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨a, ha, hd⟩ := bind_eq_ok hd
  obtain ⟨n2, hn2, hd⟩ := bind_eq_ok hd
  obtain ⟨e2, he2, hd⟩ := bind_eq_ok hd
  obtain ⟨p2, hp2, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨x2, hx2, hd⟩ := bind_eq_ok hd
  obtain ⟨r2, hr2, hd⟩ := bind_eq_ok hd
  obtain ⟨q2, hq2, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  obtain ⟨_, -, hd⟩ := bind_eq_ok hd
  simp only [Result.ok.injEq, Prod.mk.injEq] at hd
  obtain ⟨-, rfl⟩ := hd
  obtain ⟨s1, f1⟩ := hns2 n.side.latches n1 (by
    show ppu.display.objects.relation.net_edge_dma n.side _ _ _ _ = _
    exact hn1)
  have side1 : ({ n1 with latches := q1.2.1.latches } : NetSide) = q1.2.1 := by
    obtain ⟨c1, c2, c3⟩ := line_latches_store hq1
    cases h : q1.2.1
    rw [h] at c1 c2 c3
    simp_all
  have s2 := (f1 a q1.2.1.latches n2 ha (by rw [side1]; exact hn2)).1
  -- the two edges' pipelines, line 0's
  obtain ⟨h1, n1', e1', p1', x1', r1', hh1, hn1', he1', hp1', -, hx1', hr1', hf1, hpa1, -⟩ :=
    ceres_core.rest.first_line_edge kE (o := n.odd) (line := n.line) n.oamX (ysOf n).1 i.2.1.1
      (by omega) (by omega) hs hpa
  have hv1 : h1 = n.h := IScalar.eq_of_val_eq (by
    have := ceres_core.mode3.i32_add_val hh1; simp at this; omega)
  subst hv1
  rw [net_edge_dma_off _ _ _ _ hb10] at hn1
  obtain rfl := Result.ok_injective (hn1'.symm.trans hn1)
  obtain rfl := Result.ok_injective (he1'.symm.trans he1)
  obtain rfl := Result.ok_injective (hp1'.symm.trans hp1)
  obtain rfl := Result.ok_injective (hx1'.symm.trans hx1)
  rw [store_edge_dma_off _ _ _ _ _ _ hb10] at hr1
  obtain rfl := Result.ok_injective (hr1'.symm.trans hr1)
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha; simpa using this
  have hs2' : first_side_at q1.2.1 n.h = ok true := by
    rw [← side1]
    exact hf1
  obtain ⟨h2, n2', e2', p2', x2', r2', hh2, hn2', he2', hp2', -, hx2', hr2', -, hpa2, -⟩ :=
    ceres_core.rest.first_line_edge kE (o := q1.2.2) (line := n.line) n.oamX (ysOf n).2 i.2.1.2
      (by omega) h165 hs2' hpa1
  have hv2 : h2 = a := Result.ok_injective (hh2.symm.trans ha)
  subst hv2
  rw [net_edge_dma_off _ _ _ _ (by omega)] at hn2
  obtain rfl := Result.ok_injective (hn2'.symm.trans hn2)
  obtain rfl := Result.ok_injective (he2'.symm.trans he2)
  obtain rfl := Result.ok_injective (hp2'.symm.trans hp2)
  obtain rfl := Result.ok_injective (hx2'.symm.trans hx2)
  rw [store_edge_dma_off _ _ _ _ _ _ (by omega)] at hr2
  obtain rfl := Result.ok_injective (hr2'.symm.trans hr2)
  obtain ⟨a1, b1⟩ := first_pipe_fetch hpa1
  obtain ⟨a2, b2⟩ := first_pipe_fetch hpa2
  have res : P2 q2.2.1.latches q2.2.2 := h2e hq2 s2 a2 b2 (h1e hq1 s1.1 a1 b1 h0)
  unfold endLine
  split <;> exact res

/-! ### The sprite IDs at line 0's mode 3 start -/

/-- Line 0's pipeline holds no X in the store. -/
theorem first_pipe_xs {p : NetPipeline} {h : I32} (hp : first_pipe_at p h = ok true) :
    xs_empty p.xs = ok true := by
  have get : ∀ b, xs_empty p.xs = ok b → b = true → xs_empty p.xs = ok true := by
    intro b h e
    rw [h, e]
  unfold first_pipe_at at hp
  split at hp
  · unfold ppu.display.background.relation.rest.reset_rest at hp
    obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    obtain ⟨b, hb, hp⟩ := bind_eq_ok hp
    refine get b hb ?_
    cases b
    · simp at hp
    · rfl
  split at hp
  · obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    obtain ⟨b, hb, hp⟩ := bind_eq_ok hp
    refine get b hb ?_
    cases b
    · repeat obtain ⟨_, -, hp⟩ := bind_eq_ok hp
      have h' := Result.ok_injective hp
      simp only [Bool.and_false, Bool.false_and, Bool.false_eq_true] at h'
    · rfl
  · obtain ⟨_, -, hp⟩ := bind_eq_ok hp
    obtain ⟨b, hb, hp⟩ := bind_eq_ok hp
    refine get b hb ?_
    cases b
    · repeat obtain ⟨_, -, hp⟩ := bind_eq_ok hp
      have h' := Result.ok_injective hp
      simp only [Bool.and_false, Bool.false_and, Bool.false_eq_true] at h'
    · rfl

/-- `no_slots` from a slot on: those slots are empty. -/
theorem no_slots_from {slots : Std.Array (Option U8) 10#usize} :
    ∀ (m : Nat) (slot : Usize) (e : Bool), 10 - slot.val = m →
    ppu.display.objects.relation.no_slots_loop slots e slot = ok true →
    e = true ∧ ∀ j, slot.val ≤ j → j < 10 → slots.val[j]! = none := by
  intro m
  induction m with
  | zero =>
    intro slot e hm h
    unfold ppu.display.objects.relation.no_slots_loop at h
    rw [loop.eq_def] at h
    simp only [ppu.display.objects.relation.no_slots_loop.body] at h
    have : ¬ slot < 10#usize := by scalar_tac
    simp only [this, ↓reduceIte, bind_ok, Result.ok.injEq] at h
    exact ⟨h, fun j h1 h2 => by omega⟩
  | succ m ih =>
    intro slot e hm h
    unfold ppu.display.objects.relation.no_slots_loop at h
    rw [loop.eq_def] at h
    simp only [ppu.display.objects.relation.no_slots_loop.body] at h
    have : slot < 10#usize := by scalar_tac
    simp only [this, ↓reduceIte] at h
    obtain ⟨r, hr, h⟩ := bind_eq_ok h
    obtain ⟨o, ho, hr⟩ := bind_eq_ok hr
    obtain ⟨slot1, h1, hr⟩ := bind_eq_ok hr
    cases Result.ok_injective hr
    have h1v : slot1.val = slot.val + 1 := by
      obtain ⟨z, hz, hv⟩ := ceres_core.scan.spec_ok_exists
        (Std.Usize.add_spec (x := slot) (y := 1#usize) (by scalar_tac))
      obtain rfl := Result.ok_injective (hz.symm.trans h1)
      simpa using hv
    obtain ⟨he, hj⟩ := ih slot1 _ (by omega) h
    simp only [Bool.and_eq_true] at he
    refine ⟨he.1, fun j h2 h3 => ?_⟩
    by_cases hjs : j = slot.val
    · obtain ⟨v, hv, ev⟩ := ceres_core.scan.spec_ok_exists
        (Std.Array.index_usize_spec slots slot (by simp only [Std.Array.length_eq]; scalar_tac))
      obtain rfl := Result.ok_injective (hv.symm.trans ho)
      have hn := Option.isNone_iff_eq_none.1 he.2
      rw [hjs, getElem!_pos slots.val slot.val (by
        simp only [Std.Array.length_eq]; scalar_tac), ← hn, ev]
    · exact hj j (by omega) h3

/-- With no object left and nothing in the store, the netlist's IDs are
ceres's. -/
theorem ids_at_rest_empty {l : Mode3Loop} {net : NetPipeline}
    {ids : Std.Array (Option U8) 10#usize} {g}
    (hg : ppu.display.background.relation.ghost.Ghost.at_rest l.pace.bg = ok g)
    (hc : l.pace.objs.count = 0#usize)
    (hs : ∀ j, j < 10 → ids.val[j]! = none)
    (hx : ∀ j, j < 10 → net.xs.val[j]! = ceres_netlist.render_edge.NO_X) :
    ids_at_rest l net ids = ok true := by
  have hsp : g.since_push = 2#u8 := by
    unfold ppu.display.background.relation.ghost.Ghost.at_rest at hg
    obtain ⟨_, -, hg⟩ := bind_eq_ok hg
    obtain ⟨_, -, hg⟩ := bind_eq_ok hg
    cases Result.ok_injective hg
    rfl
  have succ : ∀ i : Usize, i.val < 10 → ∃ k : Usize, i + 1#usize = ok k ∧ k.val = i.val + 1 := by
    intro i hi
    obtain ⟨z, hz, hv⟩ := ceres_core.scan.spec_ok_exists
      (Std.Usize.add_spec (x := i) (y := 1#usize) (by scalar_tac))
    exact ⟨z, hz, by simpa using hv⟩
  have loop0 : ∀ (m : Nat) (i : Usize), 10 - i.val = m →
      ppu.display.background.relation.latches.ids_held_loop0 l.pace.objs.entries net ids 0#usize
        true i = ok (net, true) := by
    intro m
    induction m with
    | zero =>
      intro i hm
      have : ¬ i < ppu.display.background.relation.MAX_OBJECTS := by
        simp only [ppu.display.background.relation.MAX_OBJECTS, global_simps]
        scalar_tac
      unfold ppu.display.background.relation.latches.ids_held_loop0
      rw [loop.eq_def]
      simp only [ppu.display.background.relation.latches.ids_held_loop0.body, this, ↓reduceIte,
        bind_ok]
    | succ m ih =>
      intro i hm
      have h1 : i < ppu.display.background.relation.MAX_OBJECTS := by
        simp only [ppu.display.background.relation.MAX_OBJECTS, global_simps]
        scalar_tac
      have h2 : ¬ i < 0#usize := by scalar_tac
      obtain ⟨k, hk, hkv⟩ := succ i (by omega)
      have := ih k (by omega)
      unfold ppu.display.background.relation.latches.ids_held_loop0 at this ⊢
      rw [loop.eq_def]
      simp only [ppu.display.background.relation.latches.ids_held_loop0.body, h1, h2, ↓reduceIte,
        hk, bind_ok]
      exact this
  have loop1 : ∀ (m : Nat) (i : Usize) (last : I32), 10 - i.val = m →
      ppu.display.background.relation.latches.ids_held_loop1 net ids true last i = ok true := by
    intro m
    induction m with
    | zero =>
      intro i last hm
      have : ¬ i < ceres_netlist.render_edge.SLOTS := by
        simp only [ceres_netlist.render_edge.SLOTS]
        scalar_tac
      unfold ppu.display.background.relation.latches.ids_held_loop1
      rw [loop.eq_def]
      simp only [ppu.display.background.relation.latches.ids_held_loop1.body, this, ↓reduceIte,
        bind_ok]
    | succ m ih =>
      intro i last hm
      have h1 : i < ceres_netlist.render_edge.SLOTS := by
        simp only [ceres_netlist.render_edge.SLOTS]
        scalar_tac
      obtain ⟨k, hk, hkv⟩ := succ i (by omega)
      obtain ⟨o, ho, eo⟩ := ceres_core.scan.spec_ok_exists
        (Std.Array.index_usize_spec ids i (by simp only [Std.Array.length_eq]; scalar_tac))
      obtain ⟨x, hxx, ex⟩ := ceres_core.scan.spec_ok_exists
        (Std.Array.index_usize_spec net.xs i (by simp only [Std.Array.length_eq]; scalar_tac))
      have en : o = none := by
        have := hs i.val (by omega)
        rw [getElem!_pos ids.val i.val (by simp only [Std.Array.length_eq]; scalar_tac)] at this
        rw [eo]
        exact this
      have exx : x = ceres_netlist.render_edge.NO_X := by
        have := hx i.val (by omega)
        rw [getElem!_pos net.xs.val i.val (by simp only [Std.Array.length_eq]; scalar_tac)] at this
        rw [ex]
        exact this
      have step : ppu.display.background.relation.latches.ids_held_loop1.body net ids true last i
          = ok (ControlFlow.cont (true, last, k)) := by
        simp only [ppu.display.background.relation.latches.ids_held_loop1.body, h1, ↓reduceIte,
          ho, hxx, en, exx, ppu.display.background.relation.latches.in_order, hk, bind_ok,
          decide_true]
        rfl
      have := ih k last (by omega)
      unfold ppu.display.background.relation.latches.ids_held_loop1 at this ⊢
      rw [loop.eq_def]
      simp only [step, bind_ok]
      exact this
  unfold ids_at_rest ids_held
  rw [hg, bind_ok]
  have h20 : ¬ (2#u8 = 0#u8) := by decide
  have hm : 0#usize ≤ ppu.display.background.relation.MAX_OBJECTS := by
    simp only [ppu.display.background.relation.MAX_OBJECTS, global_simps]
    scalar_tac
  simp only [hsp, h20, hc, hm, ↓reduceIte, bind_ok, decide_false, Bool.false_and,
    Bool.false_eq_true, decide_true, Bool.and_self]
  show (do
    let (net2, ok2) ← ppu.display.background.relation.latches.ids_held_loop0 l.pace.objs.entries
      net ids 0#usize true 0#usize
    ppu.display.background.relation.latches.ids_held_loop1 net2 ids ok2 (-1)#i32 0#usize) = ok true
  rw [loop0 _ 0#usize rfl, bind_ok]
  exact loop1 _ 0#usize _ rfl

/-! ### The LCD's switch -/

/-- At line 0's last state before mode 3's loop, no object is found. -/
theorem first_at_count {p : ppu.Ppu} (h : ppu.display.glue.lcd.first_at p = ok true)
    (hs : p.pace.state = .FirstLineVramLock) : p.pace.objs.count = 0#usize := by
  unfold ppu.display.glue.lcd.first_at at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  obtain ⟨⟨run, most⟩, -, h⟩ := bind_eq_ok h
  change (if (decide (run < 0#i32) || decide (p.pace.wait < 1#i32) ||
    decide (p.pace.wait > most)) = true then ok false else _) = ok true at h
  split at h
  · cases Result.ok_injective h
  obtain ⟨pc, -, h⟩ := bind_eq_ok h
  obtain ⟨i, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨st, b1⟩, hm, h⟩ := bind_eq_ok h
  rw [hs] at hm
  cases Result.ok_injective hm
  iterate 4 obtain ⟨_, -, h⟩ := bind_eq_ok h
  by_contra hc
  simp [hc] at h

/-- A PPU of line 0 before mode 3's loop in one of mode 3's states is at its
last. -/
theorem first_at_m3 {p : ppu.Ppu} (h : ppu.display.glue.lcd.first_at p = ok true)
    (hm : m3State p.pace.state = true) : p.pace.state = .FirstLineVramLock := by
  unfold ppu.display.glue.lcd.first_at at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  obtain ⟨⟨run, most⟩, hrun, h⟩ := bind_eq_ok h
  cases hs : p.pace.state <;> rw [hs] at hm hrun <;> simp [m3State] at hm
  all_goals
    simp only [ppu.display.glue.lcd.first_run, Result.ok.injEq, Prod.mk.injEq] at hrun
    obtain ⟨rfl, rfl⟩ := hrun
    simp at h

/-- The loop of the PPU's dot holds the objects it found. -/
theorem loopOr_count {p : ppu.Ppu} {l l0 : Mode3Loop} (h : loop_of p = ok l0) :
    (loopOr p l).pace.objs.count = p.pace.objs.count := by
  rw [loopOr_eq h]
  unfold loop_of at h
  obtain ⟨pace, hp, h⟩ := bind_eq_ok h
  iterate 6 obtain ⟨_, -, h⟩ := bind_eq_ok h
  cases Result.ok_injective h
  unfold ppu.display.glue.copy_pace at hp
  obtain ⟨_, -, hp⟩ := bind_eq_ok hp
  obtain ⟨_, -, hp⟩ := bind_eq_ok hp
  cases Result.ok_injective hp
  rfl

/-- Mode 3's first state: the netlist's loop starts, so its ghost exists. -/
theorem starting_ghost {net : NetPipeline} {l : Mode3Loop} (h : Starting net l) :
    ∃ g, ppu.display.background.relation.ghost.Ghost.at_rest l.pace.bg = ok g := by
  unfold Starting ppu.display.background.relation.start_before at h
  obtain ⟨b, -, h⟩ := bind_eq_ok h
  obtain ⟨b1, -, h⟩ := bind_eq_ok h
  split at h
  · obtain ⟨⟨s, b2⟩, -, h⟩ := bind_eq_ok h
    iterate 6 obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨g, hg, -⟩ := bind_eq_ok h
    exact ⟨g, hg⟩
  · simp at h

/-- Mode 3's ceres facts hold its dot done. -/
theorem m3f_dot_done {n : NetLine} {c : CerFull} (h : M3F n c) : dot_done c.ppu = ok true := by
  obtain ⟨-, -, -, -, -, h1, h2, -⟩ := h
  by_cases hs : AtStart c.loop.pace.state
  · exact (h1 hs).1
  · exact (h2 hs).1

/-- The latches' invariant with the LCD's switch: both sides alike while the
LCD is off and on line 0 after it is turned on, else the line's. -/
def LatchLcd : Phase → NetLcdLine → CerFull → Prop
  | .off, n, c => LatchedH n.blocks c
  | .first, n, c => LatchedH n.blocks c
  | k, n, c => LatchOk k n.blocks c

/-- The reset's dot keeps the netlist's latches and sprite indices. -/
theorem offDot_keeps {n l : NetLine} {i : LineIn} (h : offDot n i = ok l) :
    l.side.latches = n.side.latches ∧ l.odd = n.odd ∧ (IndexOk n → IndexOk l) := by
  unfold offDot at h
  obtain ⟨⟨s, p⟩, ho, h⟩ := bind_eq_ok h
  cases Result.ok_injective h
  unfold ppu.display.objects.relation.off_dot at ho
  obtain ⟨_, -, ho⟩ := bind_eq_ok ho
  obtain ⟨ns, hns, ho⟩ := bind_eq_ok ho
  obtain ⟨_, -, ho⟩ := bind_eq_ok ho
  obtain ⟨_, -, ho⟩ := bind_eq_ok ho
  obtain ⟨ns1, hns1, ho⟩ := bind_eq_ok ho
  obtain ⟨_, -, ho⟩ := bind_eq_ok ho
  obtain ⟨_, -, ho⟩ := bind_eq_ok ho
  cases Result.ok_injective ho
  refine ⟨rfl, rfl, fun hix => ?_⟩
  obtain ⟨h1, h2, -, -⟩ := hix
  refine ⟨h1, h2, ?_, ?_⟩
  · unfold ceres_netlist.oam_scan.NetScan.reset at hns1
    cases Result.ok_injective hns1
    show (0#u8).val < 40
    decide
  · intro v hv
    simp [offLine, ppu.display.objects.relation.NO_SPRITES] at hv

/-- Any quiet dot with the LCD's switch keeps the latches' invariant into the
phase it reaches. The scan's start is the one dot of the scan the LCD may be
turned off at. -/
-- @assumes glue-memories-through-hooks
-- @assumes mode3-hooks-keep-pace
-- @assumes mapping-mode3-start
-- @assumes mapping-first-line-start
-- @assumes mapping-lcd-switch-dot
-- @assumes lcd-off-clears-frame
-- @assumes scan-first-dot-latches-only
-- @assumes vblank-present-frame
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes pipeline-first-line
-- @assumes store-saves-x
theorem latch_lcd (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kSt : ceres_core.rest.KaniStoreEdge)
    (kFD : ceres_core.scan.KaniFirstDot) (kHB : KaniHBlank) (kSG : KaniScanGlue)
    (kMR : KaniModelReads) (kST : ceres_core.glue.KaniScanTail) (hStart : StartMap)
    (kS : KaniStartHoldsIds) (kStart : KaniMode3Start) (kL3S : KaniMode3LatchesStart)
    (kani : KaniMode3Dot) (kL3 : KaniMode3Latches) (kRuns : KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) (kG : KaniGlue) (kD : KaniDrawn) (kLen : KaniLength)
    (kR : KaniDrawnRests) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kFL : KaniFirstLength)
    (kEdge : ceres_core.rest.KaniFirstEdge) (kFirst : KaniFirst)
    (kOn : KaniLcdOn) (kOff : KaniLcdOff)
    (kExcl : KaniFirstExcl)
    {k k' : Phase} {n n' : NetLcdLine} {c c' : CerFull} {i : LcdIn} {j : CerLcdIn} {o : Bool}
    (hr : RLcd k n c) (hl : LatchLcd k n c) (hix : IndexOk n.blocks) (hij : RDILcd i j)
    (hk : ¬ KLcdP n c i j)
    (hs : k = .scan → i.1 = false → n.blocks.h.val = -7)
    (hq : i.1 = true → n.on = true → QuietIn k c i.2)
    (hT : k = .scan → i.1 = true → n.on = true → ¬ ScanTailCpu n.blocks i.2)
    (hd : netLcdDot n i = ok (o, n')) (hcf : cerLcdDot c j = ok (o, c'))
    (hr' : RLcd k' n' c')
    (hoff : k = .off → k' = .off ∨ k' = .first)
    (hfirst : k' = .first → k = .off ∨ k = .first) :
    LatchLcd k' n' c' ∧ IndexOk n'.blocks := by
  obtain ⟨hb, hrdi⟩ := hij
  have same : ∀ (m : NetLine) (c2 : CerFull), LatchedH n.blocks c →
      m.side.latches = n.blocks.side.latches → m.odd = n.blocks.odd →
      ppu.display.glue.latches_of c2.ppu = ppu.display.glue.latches_of c.ppu → LatchedH m c2 := by
    intro m c2 ⟨y, x, hold, hlt, he, ho⟩ e1 e2 e3
    exact ⟨y, x, hold, e3 ▸ hlt, e1 ▸ he, e2 ▸ ho⟩
  by_cases hon : (i.1 && n.on) = true
  case neg =>
    -- the reset's dot
    unfold netLcdDot at hd
    simp only [hon, Bool.false_eq_true, ↓reduceIte] at hd
    obtain ⟨l, hl0, hd⟩ := bind_eq_ok hd
    simp only [Result.ok.injEq, Prod.mk.injEq] at hd
    obtain ⟨-, rfl⟩ := hd
    obtain ⟨e1, e2, hix'⟩ := offDot_keeps hl0
    refine ⟨?_, hix' hix⟩
    by_cases hk0 : k = .off
    · subst hk0
      obtain ⟨hnon, -, hat, -, -⟩ := hr
      have hlat : ppu.display.glue.latches_of c'.ppu = ppu.display.glue.latches_of c.ppu := by
        unfold cerLcdDot at hcf
        simp only [off_at_lcd hat, Bool.false_eq_true, ↓reduceIte] at hcf
        split at hcf
        · have hfrom : lcd_on_from c.ppu = ok true := by simp [lcd_on_from, hat]
          obtain ⟨p1, i1, p2, i2, hw, hdot, -, -, -, hlat, -⟩ := lcd_on_dot kOn hfrom
          rw [hw, bind_ok] at hcf
          change (do let (p', _) ← ppuDot p1 i1; ok (false, { c with ppu := p', mh := firstH })) = ok (_, c') at hcf
          rw [hdot, bind_ok] at hcf
          obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
          exact hlat
        · obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
          rfl
      have res : LatchedH l c' := same l c' hl e1 e2 hlat
      rcases hoff rfl with rfl | rfl <;> exact res
    · have hnon : n.on = true := by
        cases k <;> first | exact hr.1 | exact absurd rfl hk0
      have hi : i.1 = false := by simpa [hnon] using hon
      have hj : j.1 = false := hb ▸ hi
      have hk' : k' = .off := by
        cases k' <;> first | rfl | (have := hr'.1; simp [hi] at this)
      subst hk'
      show LatchedH l c'
      -- ceres's write keeps the latches
      have off : ppu.display.glue.lcd.lcd_off_from c.ppu = ok true → lcdOn c.ppu →
          ppu.display.glue.latches_of c'.ppu = ppu.display.glue.latches_of c.ppu := by
        intro hfrom hlcd
        obtain ⟨p', i', hw, -, -, hlat, -⟩ := lcd_off_write kOff hfrom
        unfold cerLcdDot at hcf
        simp only [hlcd, hj, Bool.false_eq_true, ↓reduceIte, hw, bind_ok] at hcf
        obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
        exact hlat
      have kd : ¬ (n.blocks.pipe.mode3 = true ∨ Stops n.blocks.pipe ∨ cerMode3.M3 c) :=
        fun h => hk (Or.inr ⟨hi, hnon, h⟩)
      by_cases hkf : k = .first
      · subst hkf
        obtain ⟨-, -, -, hfa, -⟩ := hr
        have hframe := first_at_frame hfa
        exact same l c' hl e1 e2 (off (by simp [lcd_off_from, hframe])
          (frame_lcd_off_from hframe).2)
      have hrl : RL k n.blocks c := by
        cases k <;> first | exact hr.2 | exact absurd rfl hk0 | exact absurd rfl hkf
      have hk3 : k = .scan ∨ k = .hblank ∨ k = .vblank := by
        cases k
        · exact Or.inl rfl
        · exact absurd (rl_m3 hrl (Or.inl rfl)) (fun h => kd (Or.inr (Or.inr h)))
        · exact absurd (rl_m3 hrl (Or.inr rfl)) (fun h => kd (Or.inr (Or.inr h)))
        · exact Or.inr (Or.inl rfl)
        · exact Or.inr (Or.inr rfl)
        · exact absurd rfl hk0
        · exact absurd rfl hkf
      have before : LatchedH n.blocks c := by
        rcases hk3 with rfl | rfl | rfl
        · exact hl (hs rfl hi)
        · exact hl
        · exact hl
      exact same l c' before e1 e2 (off (by simp [lcd_off_from, rl_frame hrl hk3])
        (rl_lcd_on hrl))
  case pos =>
    -- the line's dot
    rw [Bool.and_eq_true] at hon
    obtain ⟨hi, hnon⟩ := hon
    have hj : j.1 = true := hb ▸ hi
    have hq' := hq hi hnon
    unfold netLcdDot at hd
    simp only [hi, hnon, Bool.and_self, ↓reduceIte] at hd
    obtain ⟨⟨o2, l⟩, hdl, hd⟩ := bind_eq_ok hd
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hd)
    refine ⟨?_, lineDotDL_index hdl hix⟩
    have hk0 : k ≠ .off := by
      rintro rfl
      rw [hr.1] at hnon
      simp at hnon
    have hk'0 : k' ≠ .off := by
      rintro rfl
      have := hr'.1
      simp at this
    by_cases hkf : k = .first
    · subst hkf
      obtain ⟨-, hfn, hfc⟩ := hr
      obtain ⟨hmh, hfa, ⟨d, hdo, hdv, hd83⟩, hline, hxs⟩ := hfc
      have h165 : n.blocks.h.val ≤ 165 := by omega
      have hff : first_from c.ppu = ok true := first_from_of hfa hdo (by omega)
      obtain ⟨p', i', hdot, hfa', hdo', -, hlat, -⟩ := first_dot_step kFirst hff
      have hlcd := (frame_lcd_off_from (first_at_frame hfa)).2
      have hcer : cerLcdDot c j =
          ok (false, ⟨p', loopOr p' c.loop, firstRestarts, c.model, nextHOr c.mh⟩) := by
        simp [cerLcdDot, hlcd, hj, hff, hdot]
      rw [hcer] at hcf
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
      -- the netlist's latches
      obtain ⟨y, x, hold, hlt, he, ho⟩ := hl
      let P := fun (e o : ceres_netlist.oam.NetOamLatches) => e.first = y ∧ o.first = x
      let Q := fun (e o : ceres_netlist.oam.NetOamLatches) =>
        (e.first = y ∧ e.second = y) ∧ o.first = x ∧ o.second = x
      have res : Q l.side.latches l.odd := by
        refine net_first_dot (P0 := P) (P1 := P) (P2 := Q) kEdge hfn h165 hdl ?_ ?_
          ⟨he.1, ho.1⟩
        · intro net odd eb ob rd p ix h r hline' hsc hf _ hP
          obtain ⟨pc, a, b, -⟩ := line_latches_rest hline' hsc hf (Or.inl hq'.1) (Or.inl rfl)
          cases pc <;> simp [settle_out] at a b <;> rw [← a, ← b] <;> exact hP
        · intro net odd eb ob rd p ix h r hline' hsc hf hfh hP
          obtain ⟨pc, a, b, hpc⟩ := line_latches_rest hline' hsc hf (Or.inl hq'.2.1) (Or.inl rfl)
          obtain rfl := hpc.1 rfl hq'.2.1 hfh
          simp [settle_out] at a b
          rw [← a, ← b]
          exact ⟨⟨hP.1, hP.1⟩, hP.2, hP.2⟩
      have hlt' : ppu.display.glue.latches_of p' = ok (y, x) := hlat.trans hlt
      have alike : ∀ c2 : CerFull, c2.ppu = p' → LatchedH l c2 := fun c2 e =>
        ⟨y, x, false, e ▸ hlt', ⟨res.1.1, fun _ => res.1.2⟩, res.2.1, fun _ => res.2.2⟩
      cases k' with
      | off => exact absurd rfl hk'0
      | first => exact alike _ rfl
      | scan => exact fun _ => alike _ rfl
      | hblank => exact alike _ rfl
      | vblank => exact alike _ rfl
      | start =>
        obtain ⟨-, hst, hsi, hf⟩ := hr'
        have hm3 : m3State p'.pace.state = true := (rl_m3_phase (Or.inl rfl)
          (show RL .start l _ from ⟨hst, hsi, hf⟩)).1
        have hvl : p'.pace.state = .FirstLineVramLock := first_at_m3 hfa' hm3
        have hcount := first_at_count hfa' hvl
        obtain ⟨l0, hl0⟩ := dot_done_loop (m3f_dot_done hf)
        have hct : (loopOr p' c.loop).pace.objs.count = 0#usize :=
          (loopOr_count hl0).trans hcount
        refine ⟨⟨y, x, hlt', res.1, res.2⟩, ?_⟩
        -- the netlist's store, line 0's
        obtain ⟨m, hm, hfm, -⟩ := first_dot_line kEdge (i := i.2) hfn h165
        obtain ⟨m', hm', hidx⟩ := latched_first_line kEdge hfn h165 hm
        obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hm'.symm.trans hdl))
        obtain ⟨-, -, -, ⟨hp, -, hside, hpipe⟩, -⟩ := hfm
        have epipe : m'.pipe = m.pipe := by rw [hidx]
        have eslots : m'.side.slots = m.side.slots := by rw [hidx]
        rw [epipe, eslots]
        unfold ppu.display.objects.relation.first_side_at at hside
        obtain ⟨_, -, hside⟩ := bind_eq_ok hside
        obtain ⟨_, -, hside⟩ := bind_eq_ok hside
        obtain ⟨b1, hb1, hside⟩ := bind_eq_ok hside
        have hb1t : b1 = true := by
          have h' := Result.ok_injective hside
          rw [Bool.and_eq_true, Bool.and_eq_true] at h'
          exact h'.1.2
        subst hb1t
        have hslots := (no_slots_from _ 0#usize true rfl hb1).2
        have hxs0 := (xs_empty_from _ 0#usize true rfl (first_pipe_xs hpipe)).2
        have hgh : ∃ g, ppu.display.background.relation.ghost.Ghost.at_rest
            (loopOr p' c.loop).pace.bg = ok g := starting_ghost hst
        obtain ⟨g, hg⟩ := hgh
        refine ids_at_rest_empty hg ?_ (fun j hj => hslots j (by simp) hj)
          (fun j hj => hxs0 j (by simp) hj)
        exact hct
      | mode3 =>
        obtain ⟨-, hrel, -, hf⟩ := hr'
        obtain ⟨g, hg⟩ := hrel
        have hm3 : m3State p'.pace.state = true := hf.2.1
        have hvl : p'.pace.state = .FirstLineVramLock := first_at_m3 hfa' hm3
        have hnot := between_not_start (related_between hg)
        obtain ⟨l0, hl0⟩ := dot_done_loop (m3f_dot_done hf)
        have e : (loopOr p' c.loop).pace.state = .FirstLineVramLock := by
          rw [loopOr_eq hl0, (loop_of_sleep hl0).1, hvl]
        rw [e] at hnot
        simp at hnot
    · -- the line's own dot
      have hrl : RL k n.blocks c := by
        cases k <;> first | exact hr.2 | exact absurd rfl hk0 | exact absurd rfl hkf
      have hk'f : k' ≠ .first := by
        intro h
        rcases hfirst h with h | h
        exacts [hk0 h, hkf h]
      have hlcd := rl_lcd_on hrl
      have hnf := rl_not_first kExcl hrl
      have hcer : cerLcdDot c j = cerFullDot c j.2 := by simp [cerLcdDot, hlcd, hj, hnf]
      rw [hcer] at hcf
      have hrl' : RL k' l c' := rl_of_rlcd hk'f (by
        have e : (⟨l, true⟩ : NetLcdLine) = ⟨l, true⟩ := rfl
        exact hr')
      have hlk : LatchOk k n.blocks c := by
        cases k <;> first | exact hl | exact absurd rfl hk0 | exact absurd rfl hkf
      have hkd : ¬ KDot n.blocks c i.2 j.2 := fun h => hk (Or.inl ⟨hi, hnon, h⟩)
      have res := (latch_step kStep kLead kTail kRest kF kX kSt kFD kHB kSG kMR kST hStart kS
        kStart kL3S kani kL3 kRuns kE kG kD kLen kR kEnd kFL kH kV hrl hlk hix hrdi hkd hq' (fun h => hT h hi hnon)
        hdl hcf hrl').1
      cases k' <;> first | exact res | exact absurd rfl hk'0 | exact absurd rfl hk'f

end ceres_core.sketch.dmg.line
