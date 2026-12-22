import Ceres.Bisim.Mode3
import Ceres.Bisim.LineLatches
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# OAM's latches through mode 3

Which sprite's tile and attributes each side's latches took last
(`ceres-core/src/ppu/display/background/relation/latches.rs`): the
netlist's as its sprite fetch reads, ceres's as it reads the sprite.
`KaniMode3Latches` is what Kani's `netlist_mode3_latches_*` harnesses prove
of a dot, and `KaniMode3LatchesStart` of the line's first: the two stay
related (`latch_related`), by where ceres's loop sleeps (a fetch is left
only past its attributes, `fetch_goes_on`), and name the same
sprite once the line is drawn.

`held_edge` is the netlist's side of it: at an edge of mode 3, the CPU off
OAM and no OAM DMA, `line_latches` leaves OAM's latches holding the tile and
attributes of the sprite `latch_edge` takes (`Held`), and
`index_lines_latch` that the line's index lines go on as `latch_edge`'s.
-/

namespace ceres_core.mode3

open ceres_core.ppu.display.background.relation
open ceres_core.ppu.display.background.relation.latches
open ceres_core.ppu.display.objects.relation
open ceres_netlist.render_edge
open ceres_netlist.oam

/-- What Kani's dot harnesses of the latches prove, together
(`netlist_mode3_dot_split`: their pairs are every related one). -/
def KaniMode3Latches : Prop :=
  ∀ l net g s mixer reads rising falling,
    ppu.display.background.relation.related l net g = ok true →
    latch_related l net s g = ok true →
    rising.clk = true → falling.clk = false →
    writes.quiet rising l = ok true → writes.quiet falling l = ok true →
    ∃ l' net' s' before g', latch_dot l net s mixer reads rising falling = ok (l', net', s') ∧
      ghost.Before.of l = ok before ∧ ghost.Ghost.after g before (slept l') l'.mode3.run = ok g' ∧
      latch_related l' net' s' g' = ok true ∧
      ∃ was, fetched_index l = ok was ∧ fetch_goes_on (slept l).state was l' = ok true

/-- What Kani's `netlist_mode3_latches_start` proves: the loop's first dot
leaves the two related, from the scan's end, where the store holds ceres's
objects (`ids_held`) and both sides' latches name one sprite. -/
def KaniMode3LatchesStart : Prop :=
  ∀ l net s mixer reads rising falling g0,
    ppu.display.background.relation.start_before l net = ok true →
    ghost.Ghost.at_rest l.mode3.run.bg = ok g0 →
    ids_held l net s.ids g0 = ok true → s.taken = s.read → s.lines.val < 40 → s.named = true →
    rising.clk = true → falling.clk = false →
    writes.quiet rising l = ok true → writes.quiet falling l = ok true →
    writes.writes net rising falling l.mixer_scx = ok true →
    ∃ l' net' s' before g', latch_first_dot l net s mixer reads rising falling = ok (l', net', s') ∧
      ghost.Before.of l = ok before ∧
      ghost.Ghost.after { g0 with age := 0#u8 } before (slept l') l'.mode3.run = ok g' ∧
      latch_related l' net' s' g' = ok true

/-- What Kani's `netlist_mode3_latches_scanned` proves: from the scan's end,
the store holds ceres's objects (`ids_held`, `KaniMode3LatchesStart`'s). -/
def KaniStartHoldsIds : Prop :=
  ∀ l net side odd model oam_x h,
    ppu.display.glue.scan.start_holds_ids l net side odd model oam_x h = ok true

/-! ### The netlist's latches -/

/-- A latch pair holds `b`: its first stage does, and its second, unless the
sprite fetch holds it. -/
def Holds (l : NetOamLatches) (b : U8) (hold : Bool) : Prop :=
  l.first = b ∧ (hold = false → l.second = b)

/-- OAM's even and odd latches hold the tile and attributes of sprite
`taken`, or, none fetched on the line yet (`taken` past the last), what the
scan left (`e0`, `o0`). -/
def Held (even odd : NetOamLatches) (taken : U8) (oam : OamArrays) (e0 o0 : U8) (hold : Bool) :
    Prop :=
  Holds even (if h : taken.val < 40 then oam.tile.val[taken.val]'(by simp; omega) else e0) hold ∧
    Holds odd (if h : taken.val < 40 then oam.attr.val[taken.val]'(by simp; omega) else o0) hold

/-- The sprite fetch holds the latches whenever it reads. -/
theorem fetch_read_holds {p : NetPipeline} (h : fetch_read p = ok true) :
    fetch_hold p = ok true := by
  unfold fetch_read at h
  unfold fetch_hold
  simp only [lift, bind_ok, Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at h ⊢
  obtain ⟨⟨hm, hs⟩, ht⟩ := h
  simp [hm, hs, ht]

/-- A settling pair holds the byte its data lines carry, or, closed, what it
held. -/
theorem holds_settle {l : NetOamLatches} {b d : U8} {data : Option U8} {hold0 hold : Bool}
    (hl : Holds l b hold0)
    (hd : (data = none ∧ d = b) ∨ (data = some d ∧ hold = true)) :
    ∃ l', settle_out l data (!hold) = ok l' ∧ Holds l' d hold := by
  unfold settle_out
  rcases hd with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩
  · cases hold
    · refine ⟨⟨l.first, l.first⟩, by simp, ?_⟩
      exact ⟨hl.1, fun _ => hl.1⟩
    · exact ⟨l, by simp, hl.1, by simp⟩
  · exact ⟨⟨d, l.second⟩, by simp, rfl, by simp⟩

/-- The word of sprite `k`'s tile and attributes, and the bytes OAM holds
there. -/
theorem word_of_sprite (oam : OamArrays) {k : U8} (hk : k.val < 40) :
    ∃ w, latch_word false true k 0#u16 0#u8 = ok w ∧
      word_byte oam w false = ok (some (oam.tile.val[k.val]'(by simp; omega))) ∧
      word_byte oam w true = ok (some (oam.attr.val[k.val]'(by simp; omega))) := by
  refine ⟨core.num.U8.wrapping_add (core.num.U8.wrapping_mul k 2#u8) 1#u8,
    by simp [latch_word, lift], ?_⟩
  set w := core.num.U8.wrapping_add (core.num.U8.wrapping_mul k 2#u8) 1#u8 with hw
  have hwv : w.val = 2 * k.val + 1 := by
    simp only [hw, core.num.U8.wrapping_add_val_eq, core.num.U8.wrapping_mul_val_eq,
      UScalar.size, U8.size, U8.numBits, UScalarTy.numBits, show (2#u8 : U8).val = 2 from rfl,
      show (1#u8 : U8).val = 1 from rfl]
    omega
  have h80 : ¬ w ≥ 80#u8 := by scalar_tac
  obtain ⟨i, hi, hiv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.ShiftRight_IScalar_spec w 1#i32 (by scalar_tac) (by simp [UScalarTy.numBits]))
  have hik : i.val = k.val := by
    rw [hiv.1]
    simp [hwv, Nat.shiftRight_eq_div_pow]
    omega
  obtain ⟨j, hj, hjv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.cast_inBounds_spec .Usize i (by scalar_tac))
  have hjk : j.val = k.val := by omega
  have h1 : (w &&& 1#u8) = 1#u8 := by
    apply UScalar.eq_of_val_eq
    simp [UScalar.val_and, hwv]
  constructor
  all_goals
    unfold word_byte
    simp only [h80, ↓reduceIte, hi, hj, lift, bind_ok, h1]
    simp [Array.index_usize, hjk, hik, hk]

/-- An edge of mode 3's, the CPU off OAM and no DMA: the netlist's latches
go on holding the sprite `latch_edge` takes, as long as the index lines name
a sprite when the fetch reads. -/
theorem held_edge {net : NetSide} {odd eb ob : NetOamLatches} {reading : Bool}
    {p : NetPipeline} {s : Latching} {h : I32} {addr : U16} {bus : OamBus} {oam : OamArrays}
    {e0 o0 : U8} {hold0 : Bool} {i : U16} {phi : Bool}
    (hscan : net.scan.scanning = false)
    (hi : addr >>> 8#i32 = ok i) (hoam : i ≠ 254#u16) (hphi : dma_phi h = ok phi)
    (hlines : fetch_read p = ok true → s.lines.val < 40)
    (hH : Held eb ob s.taken oam e0 o0 hold0) :
    ∃ s' net' odd' hold, latch_edge s p = ok s' ∧ fetch_hold p = ok hold ∧
      line_latches net odd eb ob reading p s.lines h addr false bus oam
        = ok (false, net', odd') ∧
      net' = { net with latches := net'.latches } ∧
      Held net'.latches odd' s'.taken oam e0 o0 hold := by
  obtain ⟨fr, hfr⟩ := ceres_core.linedot.ll1_fetch_read_ok p
  obtain ⟨hold, hh⟩ := ceres_core.linedot.ll1_fetch_hold_ok p
  obtain ⟨m, hmm⟩ := ceres_core.linedot.ll1_matches_ok p p.inputs
  obtain ⟨ix, hix⟩ : ∃ ix, lowest_slot s.lines m s.ids = ok ix := by
    unfold lowest_slot
    obtain ⟨x, hx, -⟩ := ceres_core.scan.spec_ok_exists
      (ceres_core.linedot.ll1_index_loop_spec m s.ids s.lines false 0#u8 (by scalar_tac))
    exact ⟨x, hx⟩
  set s' : Latching := { (if fr then { s with taken := s.lines } else s) with
    lines := ix, named := s.named && (ix < ceres_core.ppu.oam.Oam.OBJECTS) } with hs'
  have he : latch_edge s p = ok s' := by
    unfold latch_edge
    rw [hfr, bind_ok]
    cases fr <;> simp [hmm, hix, hs']
  have htaken : s'.taken = if fr then s.lines else s.taken := by
    cases fr <;> simp [hs']
  have hfrh : fr = true → hold = true := by
    intro hf
    subst hf
    have := fetch_read_holds hfr
    rw [hh] at this
    exact Result.ok_injective this
  -- the bytes the data lines carry, and what each pair then holds
  have hrun : fr = true → p.mode3 = true := by
    intro hf
    subst hf
    unfold fetch_read at hfr
    simp only [lift, bind_ok, Result.ok.injEq, Bool.and_eq_true] at hfr
    exact hfr.1.1
  obtain ⟨w0, hw0⟩ : ∃ w, latch_word false p.mode3 s.lines addr bus.dma_index = ok w := by
    unfold latch_word
    simp only [Bool.false_eq_true, ↓reduceIte]
    cases p.mode3
    · simp only [Bool.false_eq_true, ↓reduceIte, lift, bind_ok]
      obtain ⟨w, hw, -⟩ := ceres_core.scan.spec_ok_exists
        (UScalar.ShiftRight_IScalar_spec (UScalar.cast .U8 addr) (1#i32) (by scalar_tac)
          (by first | scalar_tac | simp [UScalarTy.numBits] | decide))
      exact ⟨w, hw⟩
    · simp [lift]
  have hdata : ∀ (odd_side : Bool), ∃ d,
      (if fr then data_byte oam w0 false bus.source odd_side else ok none) = ok d ∧
      ((d = none ∧ fr = false) ∨ (fr = true ∧ ∃ hk : s.lines.val < 40,
        d = some (if odd_side then oam.attr.val[s.lines.val]'(by simp; omega)
          else oam.tile.val[s.lines.val]'(by simp; omega)))) := by
    intro side
    cases hf : fr
    · exact ⟨_, by simp, Or.inl ⟨rfl, rfl⟩⟩
    · have hk := hlines (hf ▸ hfr)
      obtain ⟨w, hw', hb0, hb1⟩ := word_of_sprite oam hk
      have ew : w = w0 := by
        rw [hrun hf] at hw0
        simp [latch_word, lift] at hw' hw0
        exact hw'.symm.trans hw0
      subst ew
      refine ⟨some (if side then oam.attr.val[s.lines.val]'(by simp; omega)
        else oam.tile.val[s.lines.val]'(by simp; omega)), ?_, Or.inr ⟨rfl, hk, rfl⟩⟩
      have : data_byte oam w false bus.source side = word_byte oam w side := by
        unfold data_byte
        cases bus.source <;> simp
      simp only [↓reduceIte, this]
      cases side <;> simp [hb0, hb1]
  obtain ⟨de, hde, hce⟩ := hdata false
  obtain ⟨dodd, hdo, hco⟩ := hdata true
  have step : ∀ (l : NetOamLatches) (b0 : U8) (d : Option U8) (bytes : Std.Array U8 40#usize)
      (side0 : U8), b0 = (if h : s.taken.val < 40 then bytes.val[s.taken.val]'(by simp; omega)
        else side0) → Holds l b0 hold0 →
      ((d = none ∧ fr = false) ∨ (fr = true ∧ ∃ hk : s.lines.val < 40,
        d = some (bytes.val[s.lines.val]'(by simp; omega)))) →
      ∃ l', settle_out l d (!hold) = ok l' ∧
        Holds l' (if h : s'.taken.val < 40 then bytes.val[s'.taken.val]'(by simp; omega)
          else side0) hold := by
    intro l b0 d bytes side0 hb0 hl hc
    rcases hc with ⟨rfl, hf⟩ | ⟨hf, hk, rfl⟩
    · have e : s'.taken = s.taken := by rw [htaken, hf]; rfl
      simp only [e]
      exact holds_settle hl (Or.inl ⟨rfl, hb0.symm⟩)
    · have e : s'.taken = s.lines := by rw [htaken, hf]; rfl
      simp only [e, hk, ↓reduceDIte]
      exact holds_settle hl (Or.inr ⟨rfl, hfrh hf⟩)
  obtain ⟨even', hse, hHe⟩ := step eb _ de oam.tile e0 rfl hH.1 (by simpa using hce)
  obtain ⟨odd', hso, hHo⟩ := step ob _ dodd oam.attr o0 rfl hH.2 (by simpa using hco)
  refine ⟨s', { net with latches := even' }, odd', hold, he, hh, ?_, rfl, hHe, hHo⟩
  have hbool : (i = 254#u16) = False := by simp [hoam]
  unfold line_latches
  simp only [hi, bind_ok, hscan, Bool.false_eq_true, ↓reduceIte, hfr, hw0, hphi, hh, hbool,
    decide_false, Bool.false_and, Bool.or_false, Bool.and_false, Bool.not_false,
    Bool.true_or, Bool.true_and, Bool.false_or]
  cases hf : fr
  · rw [hf] at hde hdo
    simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hde hdo ⊢
    subst hde hdo
    simp [hse, hso]
  · rw [hf] at hde hdo
    simp only [↓reduceIte] at hde hdo ⊢
    simp [hde, hdo, hse, hso]

/-- The line's index lines after a mode 3 edge are the ones `latch_edge`
keeps, while the store's slots are the sprites it names: the next edge's
`held_edge` reads the lines this one left. -/
theorem index_lines_latch {net : NetSide} {p : NetPipeline} {s s' : Latching} {ix : U8}
    (hm : p.mode3 = true) (hc : p.inputs.ceno = false) (he : latch_edge s p = ok s')
    (hslots : net.slots = s.ids) (hix : ix = s.lines) :
    index_lines ix p net = ok s'.lines := by
  unfold latch_edge at he
  obtain ⟨fr, -, he⟩ := bind_eq_ok he
  obtain ⟨s1, hs1, he⟩ := bind_eq_ok he
  obtain ⟨m, hmm, he⟩ := bind_eq_ok he
  obtain ⟨l, hl, he⟩ := bind_eq_ok he
  have h1 : s1.lines = s.lines ∧ s1.ids = s.ids := by
    cases fr <;> simp only [Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at hs1 <;>
      subst hs1 <;> exact ⟨rfl, rfl⟩
  simp only [Result.ok.injEq] at he
  subst he
  unfold index_lines
  simp only [hm, hc, Bool.not_false, Bool.and_self, ↓reduceIte, hmm, bind_ok, hslots, hix]
  rw [← h1.1, ← h1.2]
  exact hl

end ceres_core.mode3
