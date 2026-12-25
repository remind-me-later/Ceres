import Sketch.DmgStart
open Aeneas Aeneas.Std Result
open ceres_core
open ceres_core.bisim (bind_eq_ok)
open ceres_core.glue
open ceres_core.sketch.dmg ceres_core.sketch.dmg.line

/-!
# Ceres's match of WY over an M-cycle

The netlist checks WY against the line once an M-cycle, and what its latch holds
at the next is `latchedN` (`DmgWy.lean`). Ceres's match follows it: from an M-cycle
that starts with the latch's match (`wy_follows`, no half dots run), each dot
follows it (`dot_left`, `DmgStart.lean`), landings of LCDC's write among them, and
the LCD turned off drops it as the reset does the latch's. After its four dots
the next M-cycle starts with the latch's again (`next_begins`, proved in Kani).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.ppu.display.glue.wy (wy_follows Began)
open ceres_core.oam_write (setOam)
open ceres_core.ppu.display.glue.lcd (lcd_on_from lcd_off_from)
open ceres_core.bisim ceres_core.linedot ceres_core.mode3
open ceres_core.ppu.display.objects.relation (Line)

/-- Before the M-cycle's dot `j`, the match `b` as it began, the LCD `on` then:
ceres's follows it while the LCD is on, and there is none from its turning off, or
with it off, up to its turning on in the last. -/
def Follow (on b : Bool) (j : Nat) (n : NetLcdLine) (c : CerFull) : Prop :=
  (on = true ∧ n.on = true ∧ ∀ r : U8, r.val = 2 * j → wy_follows c.ppu ⟨b, r⟩ = ok true) ∨
    ((on = false ∨ n.on = false) ∧ wy_follows c.ppu unmatchedB = ok true ∧
      (n.on = true → j = 4 ∧ n.blocks.h.val = 1))

/-- The landing of the write to come keeps it. -/
theorem land_follow (kC : ceres_core.mode3.KaniFetchAborted) (kL : KaniClearLands)
    {n : NetLcdLine} {c d : CerFull} {y : LandIn} (hc : cerLandIn c y = ok d)
    (hK : ¬ KLand n c y) (b : Began) (hb : b.run.val < 8) (h : wy_follows c.ppu b = ok true) :
    wy_follows d.ppu b = ok true := by
  cases y with
  | none => obtain rfl := Result.ok_injective hc; exact h
  | some e =>
    obtain ⟨early, w⟩ := e
    by_cases hL : Lands c w
    · have hok : LandOk n c early := Classical.byContradiction fun hn =>
        hK ⟨early, w, rfl, hL, hn⟩
      obtain ⟨c', hc', -, -, hw⟩ := land_steps kC kL hL hok
      obtain rfl := Result.ok_injective (hc.symm.trans hc')
      exact hw b hb h
    · have : cerLand c early w = ok c := by unfold cerLand; rw [if_neg hL]
      obtain rfl := Result.ok_injective (hc.symm.trans this)
      exact h

/-- Beside no DMA and no write, the LCD's switch is the line's dot. -/
theorem switch_dot {n : NetLcdLine} {c c' : CerFull} {x : DIn} {y : CerDIn} {p}
    (hi : RDID x y) (hx : x.2.2.1 ≠ n.on) (hw : x.2.1 = none) (hK : ¬ KPhaseDot n c x y)
    (hc : cerDDot c y = ok (p, c')) :
    cerLcdDot c y.2.2 = ok (p, c') ∧ x.2.2.1 = y.2.2.1 ∧ ¬ KLcd n c x.2.2 y.2.2 := by
  obtain ⟨hdma, -, hij, hb, -⟩ := hi
  have hy : y.1 = none := by
    by_contra h
    exact hK (Or.inl ⟨Or.inr h, Or.inr (Or.inl hx)⟩)
  have hx1 : x.1 = none := by
    by_contra h
    exact hK (Or.inl ⟨Or.inl h, Or.inr (Or.inl hx)⟩)
  refine ⟨?_, hb, fun h => hK (Or.inr ⟨hx1, Or.inl h⟩)⟩
  simpa [cerDDot, hy, cerWDot, ← hij, hw] using hc

/-- The dot that turns the LCD off drops the match. -/
theorem off_follow (kc : LineKani) {n : NetLcdLine} {c c' : CerFull} {x : DIn} {y : CerDIn} {p}
    (hi : RDID x y) (hn : n.on = true) (hx : x.2.2.1 = false)
    (hw : x.2.1 = none) (hK : ¬ KDDot n c x y) (hc : cerDDot c y = ok (p, c')) :
    wy_follows c'.ppu unmatchedB = ok true := by
  obtain ⟨⟨k, hr⟩, hkp⟩ : (∃ k, RLcd k n c) ∧ ¬ KPhaseDot n c x y := by
    by_contra h
    rw [not_and_not_right] at h
    exact hK ⟨h, fun _ => Or.inl hx⟩
  obtain ⟨hcf, hb, hkl⟩ := switch_dot hi (by simp [hn, hx]) hw hkp hc
  have hlcd : lcdOn c.ppu = true := (rlcd_on hr).trans hn
  have off : lcd_off_from c.ppu = ok true → wy_follows c'.ppu unmatchedB = ok true := by
    intro hfrom
    obtain ⟨p', i', hwr, -, ⟨-, hu⟩, -⟩ := lcd_off_write kc.lcdOff hfrom
    unfold cerLcdDot at hcf
    simp only [hlcd, ← hb, hx, Bool.false_eq_true, ↓reduceIte, hwr, bind_ok] at hcf
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
    exact hu
  have kd : ¬ (n.blocks.pipe.mode3 = true ∨ Stops n.blocks.pipe ∨ cerMode3.M3 c) :=
    fun h => hkl (Or.inl (Or.inr ⟨hx, hn, h⟩))
  have frame : ppu.display.glue.scan.frame_ok c.ppu = ok true := by
    cases k with
    | off => exact absurd hr.1 (by simp [hn])
    | first => exact first_at_frame hr.2.2.2.1
    | start => exact absurd (Or.inr (Or.inr (rl_m3 hr.2 (Or.inl rfl)))) kd
    | mode3 => exact absurd (Or.inr (Or.inr (rl_m3 hr.2 (Or.inr rfl)))) kd
    | scan => exact rl_frame hr.2 (by simp)
    | hblank => exact rl_frame hr.2 (by simp)
    | vblank => exact rl_frame hr.2 (by simp)
  exact off (by simp [lcd_off_from, frame])

/-- With the LCD off there is none, nor as it is turned on. -/
theorem dark_follow (kc : LineKani) {n : NetLcdLine} {c c' : CerFull} {x : DIn} {y : CerDIn} {p}
    (hr : LineRel n c) (hi : RDID x y) (hn : n.on = false)
    (hw : ∀ w, x.2.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184)
    (hon : x.2.2.1 = true → x.2.1 = none)
    (hK : ¬ KDDot n c x y) (hc : cerDDot c y = ok (p, c'))
    (h : wy_follows c.ppu unmatchedB = ok true) : wy_follows c'.ppu unmatchedB = ok true := by
  obtain ⟨k, hr⟩ : ∃ k, RLcd k n c := hr.resolve_right fun h => absurd h.1 (by simp [hn])
  obtain rfl : k = .off := by
    cases k <;> first | rfl | exact absurd hr.1 (by simp [hn])
  have hkp : ¬ KPhaseDot n c x y := fun hk => hK ⟨fun _ => hk, fun hs => absurd hs.1 (by simp [hn])⟩
  have hat := hr.2.2.1
  cases hx : x.2.2.1 with
  | true =>
    obtain ⟨hcf, hb, -⟩ := switch_dot hi (by simp [hn, hx]) (hon hx) hkp hc
    obtain ⟨p1, i1, p2, i2, hwr, hdot, -, -, ⟨-, hu⟩, -⟩ :=
      lcd_on_dot (p := c.ppu) (vram := c.vram) kc.lcdOn (by simp [lcd_on_from, hat])
    unfold cerLcdDot at hcf
    simp only [off_at_lcd hat, ← hb, hx, Bool.false_eq_true, ↓reduceIte, hwr, bind_ok,
      Aeneas.Std.uncurry_apply_pair, hdot] at hcf
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
    exact hu h
  | false =>
    obtain ⟨hdma, -, hij, hb, -⟩ := hi
    have stay : ∀ d : CerFull, lcdOn d.ppu = false → cerLcdDot d y.2.2 = ok (p, c') → c' = d := by
      intro d hd hcf
      unfold cerLcdDot at hcf
      simp only [hd, ← hb, hx, Bool.false_eq_true, ↓reduceIte] at hcf
      exact ((Prod.mk.inj (Result.ok_injective hcf)).2).symm
    cases hy : y.1 with
    | some e =>
      obtain ⟨d, w⟩ := e
      simp only [cerDDot, hy, off_at_lcd hat, Bool.false_eq_true, ↓reduceIte] at hc
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
      rw [cerPut_follows]; exact h
    | none =>
      cases hxw : x.2.1 with
      | none =>
        have hcf : cerLcdDot c y.2.2 = ok (p, c') := by
          simpa [cerDDot, hy, cerWDot, ← hij, hxw] using hc
        rw [stay c (off_at_lcd hat) hcf]; exact h
      | some w =>
        obtain ⟨hlo, hhi⟩ := hw w hxw
        have hx1 : x.1 = none := by
          by_contra hne
          exact hkp (Or.inl ⟨Or.inl hne, Or.inl (by simp [hxw])⟩)
        have hWK : ¬ WriteM c := fun hk => hkp (Or.inr ⟨hx1, Or.inr ⟨w, hxw, Or.inl hk⟩⟩)
        simp only [WriteM, not_or] at hWK
        have hunl := off_unlocked hat
        have hwr := ceres_core.oam_write.write_plain (v := w.2) hlo hhi (off_model hat) hunl
          (fun e => hWK.1 (Or.inl ⟨hunl, Or.inl e⟩)) (fun e => hWK.1 (Or.inl ⟨hunl, Or.inr e⟩))
        have hcf : cerLcdDot { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } y.2.2 =
            ok (p, c') := by
          simpa [cerDDot, hy, cerWDot, ← hij, hxw, hwr] using hc
        have hd : lcdOn (setOam c.ppu (w.1.val - 65024) w.2) = false := off_at_lcd (p := c.ppu) hat
        rw [stay { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } hd hcf]
        exact (setOam_follows _ _ _ _).trans h

/-- A dot of the M-cycle keeps the match followed. -/
theorem follow_dot (kc : LineKani) {l : NetLcdLine} {y : CerMcIn} {b : Bool} {j : Nat}
    {n n' : NetLcdLine} {c c' : CerFull} {i : DIn} {i' : LandIn × CerDIn} {o p}
    (hR : InDot l y j n c) (hI : DotIn l y j i i') (hK : ¬ KLDot n c i i')
    (hn : netDDotR n i = ok (o, n')) (hc : cerLDot c i' = ok (p, c')) (h : Follow l.on b j n c) :
    Follow l.on b (j + 1) n' c' := by
  obtain ⟨hrel, hon, hh⟩ := hR
  obtain ⟨hi, hnone, hbit, hadr, hj3, hland⟩ := hI
  have hKL : ¬ KLand n c i'.1 := fun hk => hK (Or.inl hk)
  obtain ⟨d, hd, hr1⟩ := land_in kc.fetchAborted kc.clearLands hrel hland hKL
  have hKD : ¬ KDDot (seenBy n d) d i i'.2 := fun hk => hK (Or.inr ⟨d, hd, hk⟩)
  have hcd : cerDDot d i'.2 = ok (p, c') := by
    unfold cerLDot at hc; rwa [hd, bind_ok] at hc
  have land := fun b hb h => land_follow kc.fetchAborted kc.clearLands (n := n) (y := i'.1) hd hKL b hb h
  have hon' : n'.on = i.2.2.1 := (netDDotR_h hn).1
  have hw0 : ∀ w, i.2.1 = some w → j = 0 := fun w hw => by
    by_contra h0
    rw [hnone h0] at hw; cases hw
  rcases h with ⟨hl, hno, hf⟩ | ⟨-, hu, h4⟩
  · cases hx : i.2.2.1 with
    | true =>
      left
      refine ⟨hl, hon'.trans hx, fun r hr => ?_⟩
      have hr0 : ∃ r0 : U8, r0.val = 2 * j := ⟨⟨BitVec.ofNat 8 (2 * j)⟩, by
        show (BitVec.ofNat 8 (2 * j)).toNat = _
        rw [BitVec.toNat_ofNat]; omega⟩
      obtain ⟨r0, hr0⟩ := hr0
      have := dot_left kc (n := seenBy n d) hi (fun w hw => by
          obtain rfl := hw0 w hw
          rw [seenBy_h]
          exact ⟨(hadr w hw).1, (hadr w hw).2, by simpa using hh hno⟩)
        (by rw [seenBy_on]; exact hno) hx hKD hcd
      exact this.1.2 ⟨b, r0⟩ ⟨b, r⟩ (by show r0.val < 8; omega)
        (dot_on_eq (b := ⟨b, r0⟩) (by show r.val = r0.val + 2; omega))
        (land _ (by show r0.val < 8; omega) (hf r0 hr0))
    | false =>
      right
      have hj : ¬ j < 3 := fun hlt => by
        have := hbit hlt
        rw [hx, ← hon hj3, hno] at this; cases this
      exact ⟨Or.inr (hon'.trans hx), off_follow kc hi (by rw [seenBy_on]; exact hno) hx (hnone (by omega)) hKD hcd,
        fun h => by rw [hon', hx] at h; cases h⟩
  · have hno : n.on = false := by
      cases hb : n.on
      · rfl
      · have := (h4 hb).1; omega
    right
    refine ⟨Or.inl ((hon hj3).symm.trans hno), dark_follow kc hr1.1 hi
      (by rw [seenBy_on]; exact hno) hadr (fun hx => ?_) hKD hcd
      (land _ (by show (0#u8 : U8).val < 8; decide) hu), fun h => ?_⟩
    all_goals
      have hj : ¬ j < 3 := fun hlt => by
        have := hbit hlt
        rw [← hon hj3, hno] at this
        simp_all
    · exact hnone (by omega)
    · exact ⟨by omega, (netDDotR_h hn).2.2 hno⟩

/-- The M-cycle's dots follow it. -/
theorem follow_m (hL : LineDot) (kc : LineKani)
    {l l' : NetLcdLine} {c c' : CerFull} {x : McIn} {y : CerMcIn} {os ps} {b : Bool}
    (hr : RM l c) (hxy : RMc x y) (hK : ¬ KM l c x y) (hn : netM l x = ok (os, l'))
    (hc : cerM c y = ok (ps, c')) (h : wy_follows c.ppu ⟨b, 0#u8⟩ = ok true)
    (hb : l.on = false → b = false) :
    (l.on = true ∧ l'.on = true ∧ wy_follows c'.ppu ⟨b, 8#u8⟩ = ok true) ∨
      ((l.on = false ∨ l'.on = false) ∧ wy_follows c'.ppu unmatchedB = ok true ∧
        (l'.on = true → l'.blocks.h.val = 1)) := by
  have hon := rm_on hr
  have h0 : Follow l.on b 0 l c := by
    cases hl : l.on
    · right; rw [hb hl] at h; exact ⟨Or.inl rfl, h, by simp [hl]⟩
    · left
      refine ⟨rfl, hl, fun r hr => ?_⟩
      obtain rfl : r = 0#u8 := UScalar.eq_of_val_eq hr
      exact h
  have key := iterate_inv (dot_steps hL kc.fetchAborted kc.clearLands l y)
    (P := Follow l.on b) (fun j n c x y o n' p c' h1 h2 h3 h4 h5 h6 => follow_dot kc h1 h2 h3 h4 h5 h6)
    _ _ 0 (dots_in hxy l) l c ⟨hr.1.land, fun _ => rfl, fun hb => by simpa using hr.2 hb⟩ h0
    (by unfold KM at hK; rwa [hon] at hK) _ _ _ _ hn (by unfold cerM at hc; rwa [hon] at hc)
  rcases key with ⟨h1, h2, h3⟩ | ⟨h1, h2, h3⟩
  · exact Or.inl ⟨h1, h2, h3 8#u8 (by simp [mDotsN])⟩
  · exact Or.inr ⟨h1, h2, fun h => (h3 h).2⟩

/-! ### The next M-cycle's start -/

/-- The frame's match is over the line's own: what a scan's, HBlank's or VBlank's
PPU, mode 3's and line 0's are, a DMG-B's with the LCD on. -/
theorem rm_taken {l : NetLcdLine} {c : CerFull} (h : RM l c) (hon : l.on = true) :
    Taken c.ppu := by
  rcases h.1 with ⟨k, hk⟩ | ⟨-, ⟨-, hs, hmh, -, h161, -⟩, -⟩
  · cases k
    case off => exact absurd hk.1 (by simp [hon])
    case first => exact frame_taken (first_at_frame hk.2.2.2.1)
    case start => exact in_frame_taken (m3_in_frame hk.2.2.2)
    case mode3 => exact in_frame_taken (m3_in_frame hk.2.2.2)
    case scan => exact frame_taken (rl_frame hk.2 (by simp))
    case hblank => exact frame_taken (rl_frame hk.2 (by simp))
    case vblank => exact frame_taken (rl_frame hk.2 (by simp))
  · exact frame_taken (scan_frame_ok (scanPpu_frame hs (by omega)))

/-- A scan's PPU as an M-cycle ends: at the line's first edge still in HBlank's
glue, then in the scan's, sleeping into mode 3's start in its last. -/
theorem scan_placed {c : CerFull} (hp : ScanPpu c) (h8 : c.mh.val % 8 = 1)
    (h161 : c.mh.val ≤ 161) :
    (∃ place, ∀ x, ppu.display.glue.wy.placed c.ppu c.mh place = ok x → x = true) ∧
      (m3State c.ppu.pace.state = true → 161 ≤ c.mh.val) := by
  have scan : ppu.display.glue.scan.scan_at c.ppu c.model c.mh = ok true → 1 ≤ c.mh.val →
      (∃ place, ∀ x, ppu.display.glue.wy.placed c.ppu c.mh place = ok x → x = true) ∧
        (m3State c.ppu.pace.state = true → 161 ≤ c.mh.val) := by
    intro h h1
    have hs := scan_at_state h
    exact ⟨⟨.Scan, placed_scan (by rw [hs]; rfl) (scan_at_timing h) h1 (by omega)⟩,
      fun hm => by rw [hs] at hm; cases hm⟩
  rcases hp with ⟨h, ha, hk, -⟩ | ⟨h, -⟩ | ⟨h1, -, h⟩ | ⟨h1, -, h⟩ | ⟨h, -⟩
  · refine ⟨⟨.HBlank, placed_rest (Or.inl ⟨rfl, ha⟩) (Or.inl ⟨h, hk⟩)⟩, fun hm => ?_⟩
    obtain ⟨-, -, -, -, -, hs, -⟩ := hblank_facts ha
    rcases hs with hs | hs | hs | hs | hs | hs | hs | hs <;> rw [hs] at hm <;> cases hm
  · omega
  · exact scan h (by omega)
  · unfold ppu.display.glue.scan.tail_from at h
    split at h
    · exact scan h (by omega)
    split at h
    · have hb := tail_at_start h
      refine ⟨⟨.Scan, placed_scan ?_ (tail_at_timing h) (by omega) (by omega)⟩, fun hm => ?_⟩
      · rcases tail_at_state h with hs | hs <;> rw [hs] <;> rfl
      · rcases tail_at_state h with hs | hs
        · exact hb.mp hs
        · rw [hs] at hm; cases hm
    · simp at h
  · omega

/-- As an M-cycle ends (`h` 1 mod 8) the line's relation has ceres's PPU in one of
the glue's places, drawing the netlist's line, and in mode 3's states past the
line's scan. -/
theorem placed_of {l : NetLcdLine} {c : CerFull} (h : RM l c) (hon : l.on = true) (hw : WyL l) :
    (∃ place, ∀ x, ppu.display.glue.wy.placed c.ppu l.blocks.h place = ok x → x = true) ∧
      c.ppu.core.d.current_line = l.blocks.line.ly := by
  have h8 := h.2 hon
  simp only [WyL, hon, ↓reduceIte] at hw
  obtain ⟨hlo, hhi, -, hly, -⟩ := hw
  have hm3 : ∀ {n : NetLine}, M3F n c → n.h.val % 8 = 1 → n.h.val < 904 →
      (∃ place, ∀ x, ppu.display.glue.wy.placed c.ppu n.h place = ok x → x = true) ∧
        c.ppu.core.d.current_line = n.line.ly := by
    intro n hf h8 hhi
    obtain ⟨-, hs, hl, -, -, -, -, -, -, h163, -⟩ := hf
    refine ⟨⟨.Mode3, placed_mode3 ?_ (by omega) (by omega)⟩, (line_of_ly hl).symm⟩
    revert hs
    cases c.ppu.pace.state <;> simp [m3State, ppu.display.glue.wy.in_mode3]
  rcases h.1 with ⟨k, hk⟩ | ⟨-, ⟨-, hs, hmh, -, h161, -, hl, -⟩, -⟩
  · cases k
    case off => exact absurd hk.1 (by simp [hon])
    case first =>
      obtain ⟨-, ⟨h1, h2, -⟩, -, ha, ⟨d, hd, hh, -⟩, hl, -⟩ := hk
      exact ⟨⟨.First, placed_first ha hd hh h1 (by omega)⟩, (line_of_ly hl).symm⟩
    case start => exact hm3 hk.2.2.2 h8 hhi
    case mode3 => exact hm3 hk.2.2.2 h8 hhi
    case scan =>
      have hmh := scan_mh hk.2
      have hle := scan_mh_le hk.2
      obtain ⟨hl, -, ⟨hp, -⟩, -⟩ := hk.2.2.2.2.2
      rw [hmh] at h8 ⊢
      exact ⟨(scan_placed hp h8 hle).1, (line_of_ly hl).symm⟩
    case hblank =>
      obtain ⟨-, ha, hc, -, ⟨L, hL, -, hly'⟩, -⟩ := hk.2.2.2
      have h0 := (hblank_facts ha).1
      refine ⟨⟨.HBlank, placed_rest (Or.inl ⟨rfl, ha⟩) (Or.inr ⟨by omega, by omega, hc⟩)⟩, ?_⟩
      rw [if_neg (by omega)] at hly'
      exact (line_of_ly hL).symm.trans (UScalar.eq_of_val_eq hly')
    case vblank =>
      obtain ⟨-, ha, hc, ⟨L, hL, -, hly'⟩, -⟩ := hk.2.2.2
      have ha := ha.resolve_right fun h => by omega
      rw [if_neg (by omega)] at hly'
      exact ⟨⟨.VBlank, placed_rest (Or.inr ⟨rfl, ha⟩) (by omega)⟩, (line_of_ly hL).symm.trans hly'⟩
  · rw [IScalar.eq_of_val_eq hmh.symm] at h8 ⊢
    exact ⟨(scan_placed hs h8 (by omega)).1, (line_of_ly hl).symm⟩

/-- In mode 3's states the line is past its scan. -/
theorem m3_place {l : NetLcdLine} {c : CerFull} (h : RM l c)
    (h3 : m3State c.ppu.pace.state = true) :
    l.on = true ∧ 161 ≤ l.blocks.h.val ∧ l.blocks.line.ly.val < 144 := by
  rcases h.1 with ⟨k, hk⟩ | ⟨hon, ⟨⟨gx, gc, ⟨ox, hg⟩, -⟩, hs, hmh, -, h161, -⟩, -⟩
  · cases k
    case off => rw [(off_at_parts hk.2.2.1).1] at h3; cases h3
    case first =>
      obtain ⟨hon, ⟨h1, -, -, -, h0⟩, -, ha, ⟨d, hd, hh, -⟩, -⟩ := hk
      have := first_vram_lock (first_at_m3 ha h3) hd (by omega)
      exact ⟨hon, by omega, by rw [h0]; decide⟩
    case start =>
      obtain ⟨-, -, -, hly, -, -, -, -, -, h163, -⟩ := hk.2.2.2
      exact ⟨hk.1, by omega, by scalar_tac⟩
    case mode3 =>
      obtain ⟨-, -, -, hly, -, -, -, -, -, h163, -⟩ := hk.2.2.2
      exact ⟨hk.1, by omega, by scalar_tac⟩
    case scan =>
      have hmh := scan_mh hk.2
      have hle := scan_mh_le hk.2
      have h8 := h.2 hk.1
      obtain ⟨-, hly, ⟨hp, -⟩, -⟩ := hk.2.2.2.2.2
      rw [hmh] at h8 ⊢
      exact ⟨hk.1, (scan_placed hp h8 hle).2 h3, by scalar_tac⟩
    case hblank =>
      obtain ⟨-, -, -, -, -, hs, -⟩ := hblank_facts hk.2.2.2.2.1
      rcases hs with hs | hs | hs | hs | hs | hs | hs | hs <;> rw [hs] at h3 <;> cases h3
    case vblank =>
      rcases hk.2.2.2.2.1 with ha | ⟨-, -, ha⟩
      · obtain ⟨-, -, -, -, hs, -⟩ := vblank_facts ha
        rcases hs with hs | hs | hs | hs | hs | hs | hs | hs | hs | hs | hs | hs | hs | hs <;>
          rw [hs] at h3 <;> cases h3
      · obtain ⟨-, -, -, -, -, hs, -⟩ := hblank_facts ha
        rcases hs with hs | hs | hs | hs | hs | hs | hs | hs <;> rw [hs] at h3 <;> cases h3
  · have h8 := h.2 hon
    refine ⟨hon, ?_, by have := hg.2.1; scalar_tac⟩
    rw [← hmh] at h8 ⊢
    exact (scan_placed hs h8 (by omega)).2 h3

/-- Past an M-cycle's four dots with the LCD on, the next starts with the latch's. -/
theorem next_follow (kc : LineKani) {l : NetLcdLine} {c : CerFull} {b : Bool}
    (h : RM l c) (hon : l.on = true) (hw : WyL l)
    (hf : wy_follows c.ppu ⟨b, 8#u8⟩ = ok true) :
    wy_follows c.ppu ⟨latchedN (winOn l.blocks.regs.lcdc) l.blocks.regs.wy l b, 0#u8⟩ =
      ok true := by
  obtain ⟨⟨place, hp⟩, hly⟩ := placed_of h hon hw
  refine wy_next kc.wyNext (rm_taken h hon) hf hp fun x hx => ?_
  have h32 := line_bits h.1 32#u8 (by decide)
  have hg := Result.ok_injective ((cpu_registers_of_eq _).symm.trans (line_regs h.1))
  have hwy : c.ppu.core.wy = l.blocks.regs.wy := by rw [← hg]; rfl
  simp only [WyL, hon, ↓reduceIte] at hw
  unfold ppu.display.glue.wy.latched at hx
  simp only [ppu.LCDC_WIN_EN_B, ppu.display.LINES, ppu.PX_HEIGHT, ← h32, hwy, hly] at hx
  unfold latchedN lineHit winOn
  by_cases h7 : l.blocks.h.val = -7
  · have h7' : l.blocks.h = (-7)#i32 := IScalar.eq_of_val_eq h7
    simp only [h7', decide_true, ↓reduceIte, lift, bind_ok, Bool.true_and, Bool.not_true,
      Bool.false_and, Bool.or_false] at hx
    rw [if_pos h7, ← Result.ok_injective hx]
    have h1 : (l.blocks.line.ly != 0#u8 && decide (l.blocks.line.ly ≤ 144#u8)) =
        decide (1 ≤ l.blocks.line.ly.val ∧ l.blocks.line.ly.val ≤ 144) := by
      rw [Bool.eq_iff_iff]
      simp only [Bool.and_eq_true, bne_iff_ne, ne_eq, decide_eq_true_eq]
      constructor <;> intro h <;> scalar_tac
    rw [h1]
    by_cases h0 : 1 ≤ l.blocks.line.ly.val
    · have : decide (l.blocks.regs.wy = core.num.U8.wrapping_sub l.blocks.line.ly 1#u8) =
          decide (l.blocks.regs.wy.val + 1 = l.blocks.line.ly.val) := by
        rw [decide_eq_decide, UScalar.eq_equiv, core.num.U8.wrapping_sub_val_eq]
        have h1 : (1#u8 : U8).val = 1 := rfl
        have h2 : UScalar.size .U8 = 256 := by scalar_tac
        have h3 := l.blocks.line.ly.hBounds
        have h4 := l.blocks.regs.wy.hBounds
        simp only [h1] at *
        scalar_tac
      rw [this]
      simp
    · simp [show ¬ (1 ≤ l.blocks.line.ly.val ∧ l.blocks.line.ly.val ≤ 144) by omega]
  · have h7' : l.blocks.h ≠ (-7)#i32 := fun e => h7 (by rw [e]; rfl)
    simp only [h7', decide_false, Bool.false_eq_true, ↓reduceIte, lift, bind_ok, Bool.false_and,
      Bool.not_false, Bool.true_and, Bool.false_or] at hx
    rw [if_neg h7, ← Result.ok_injective hx]
    have h1 : decide (l.blocks.line.ly < 144#u8) = decide (l.blocks.line.ly.val < 144) := by
      rw [decide_eq_decide]; constructor <;> intro h <;> scalar_tac
    rw [h1]
    simp

/-! ### The CPU's writes -/

/-- With no object at hand its loop does not read the objects' bit. -/
theorem Clear.unread {l : NetLcdLine} {c : CerFull} (h : Clear l c)
    (hs : c.ppu.pace.state = .Mode3) : Unread c.ppu := by
  obtain ⟨⟨-, -, -, hf⟩, g, hr, hlg, hcl⟩ := h
  exact clear_unread (m3_inv ⟨g, hr, hlg⟩ hf) hcl hs

open ppu.display.glue.wy in
theorem hits_off {p : ppu.Ppu} {r : U8} {x : Bool} (h : hits p r = ok x) (w : Held) (wy wx : U8) :
    ∃ y, hits (ppuOff p w wy wx) r = ok y ∧
      (wy = p.core.wy ∧ w.lcdc = p.core.lcdc → y = x) := by
  unfold hits at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  obtain ⟨c, hc, h⟩ := bind_eq_ok h
  refine ⟨(w.lcdc &&& 32#u8 != 0#u8) && decide (wy = c),
    by unfold hits; exact bind_of hb (bind_of hc (by simp only [lift, bind_ok, ppu.LCDC_WIN_EN_B]; rfl)), fun ⟨h1, h2⟩ => ?_⟩
  simp only [lift, bind_ok, ppu.LCDC_WIN_EN_B] at h
  rw [← Result.ok_injective h, h1, h2]

/-- The check to come is one still where the write changes none of what it reads, or
has scheduled it. -/
theorem checked_off {p : ppu.Ppu} {w : Held} {wy wx : U8} {b : Bool}
    (hs : w.sched = true ∨ wy = p.core.wy ∧ w.lcdc = p.core.lcdc)
    (h : ppu.display.glue.wy.checked p b 0#u8 = ok true) :
    ppu.display.glue.wy.checked (ppuOff p w wy wx) b 0#u8 = ok true := by
  unfold ppu.display.glue.wy.checked at h ⊢
  obtain ⟨x, hx, h⟩ := bind_eq_ok h
  obtain ⟨y, hy, hxy⟩ := hits_off hx w wy wx
  rw [hy, bind_ok]
  obtain ⟨st, hst, h⟩ := bind_eq_ok h
  refine bind_of hst ?_
  simp only [↓reduceIte, ppuOff, ppuWith] at h ⊢
  rcases hs with hs | hs
  · simp_all
  · rw [hxy hs]
    revert h
    cases w.sched <;> simp <;> intro h1 h2 <;>
      first | exact ⟨decide_eq_true h1, h2⟩ | exact decide_eq_true h1

/-- What a write leaves of ceres's PPU at an M-cycle's start: the match as the one
before it, where it changes neither WY nor LCDC or has scheduled the check. -/
theorem ppuOff_follows {p : ppu.Ppu} {w : Held} {wy wx : U8} {b : Bool}
    (h7 : w.lcdc &&& 128#u8 = p.core.lcdc &&& 128#u8)
    (hs : w.sched = true ∨ wy = p.core.wy ∧ w.lcdc = p.core.lcdc)
    (h : wy_follows p ⟨b, 0#u8⟩ = ok true) : wy_follows (ppuOff p w wy wx) ⟨b, 0#u8⟩ = ok true := by
  obtain ⟨hg, hv, hn⟩ := wy_parts_congr (p := p) (q := ppuOff p w wy wx) rfl rfl rfl rfl rfl rfl rfl
  have hf : ppu.display.glue.wy.frame_starts (ppuOff p w wy wx) =
    ppu.display.glue.wy.frame_starts p := rfl
  unfold wy_follows at h ⊢
  simp only [lift, bind_ok, ppu.LCDC_ON_B, hg, hv] at h ⊢
  rw [show (ppuOff p w wy wx).core.lcdc = w.lcdc from rfl, h7]
  split at h
  · rename_i h0; rw [if_pos h0]; exact h
  rename_i h0; rw [if_neg h0]
  obtain ⟨sd, h1, h⟩ := bind_eq_ok h
  refine bind_of h1 ?_
  split at h
  · simp at h
  rename_i h2; rw [if_neg h2]
  obtain ⟨g, h3, h⟩ := bind_eq_ok h
  refine bind_of h3 ?_
  cases g
  · simp at h
  simp only [↓reduceIte] at h ⊢
  split at h
  · rename_i h4
    exact (if_pos h4).trans h
  rename_i h4
  refine (if_neg h4).trans ?_
  split at h
  · rename_i h5
    refine (if_pos h5).trans ?_
    rw [hf, hn]
    exact h
  rename_i h5
  refine (if_neg h5).trans ?_
  obtain ⟨⟨st, b2⟩, hst, h⟩ := bind_eq_ok h
  refine bind_of hst ?_
  simp only [Aeneas.Std.uncurry_apply_pair] at h ⊢
  cases b2
  · simp only [Bool.false_eq_true, ↓reduceIte] at h ⊢
    obtain ⟨b3, e3, h⟩ := bind_eq_ok h
    obtain ⟨b4, e4, h⟩ := bind_eq_ok h
    obtain ⟨b5, e5, h⟩ := bind_eq_ok h
    obtain ⟨b6, e6, h⟩ := bind_eq_ok h
    have h6 : b6 = true := by
      simp only [Result.ok.injEq, Bool.and_eq_true] at h
      exact h.2
    subst h6
    exact bind_of e3 (bind_of e4 (bind_of e5 (bind_of
      (checked_off (p := { p with pace := { p.pace with state := st } }) hs e6) h)))
  · simp only [↓reduceIte, ppuOff, ppuWith, Result.ok.injEq, Bool.and_eq_true, Bool.or_eq_true]
      at h ⊢
    exact ⟨⟨h.1.1, Or.inl h.1.2⟩, h.2⟩

/-- A write leaves the state machine where it is, and the match followed: one of WY
or LCDC schedules the check that takes it. -/
theorem write_follow {c c' : CerFull} {w : Option (U16 × U8)} {b : Bool}
    (hm : c.ppu.core.model = .DmgB)
    (hu : ∀ v, w = some (65344#u16, v) → c.ppu.pace.state = .Mode3 →
      v &&& 2#u8 = c.ppu.core.lcdc &&& 2#u8 ∨ Unread c.ppu)
    (hc : cerRegW c w = ok c') (h : wy_follows c.ppu ⟨b, 0#u8⟩ = ok true) :
    wy_follows c'.ppu ⟨b, 0#u8⟩ = ok true ∧ c'.ppu.pace.state = c.ppu.pace.state := by
  rcases w with _ | ⟨a, v⟩
  · obtain rfl := Result.ok_injective hc; exact ⟨h, rfl⟩
  unfold cerRegW at hc
  simp only at hc
  by_cases ht : takes (lcdOn c.ppu) c.ppu.core.lcdc c.ppu.core.wx a v = true
  · rw [if_pos ht] at hc
    obtain ⟨w', wy, wx, hwr, hw', hsc, -⟩ := cer_write c.ppu a v hm
      (fun ha hs => hu v (by rw [ha]) hs)
    rw [hwr, bind_ok] at hc
    obtain rfl := Result.ok_injective hc
    refine ⟨ppuOff_follows ?_ hsc h, rfl⟩
    rw [hw']
    split_ifs
    · apply U8.bv_eq_imp_eq
      simp only [UScalar.bv_and, UScalar.bv_or]
      exact bits_on _ _
    · rfl
  · rw [if_neg ht] at hc
    obtain rfl := Result.ok_injective hc; exact ⟨h, rfl⟩

/-- A write that changes none of the window's registers but WX leaves whether the line's LY
is WY. -/
theorem lineHit_same {l : NetLcdLine} {p : ppu.Ppu} {w : Option (U16 × U8)}
    (hy : l.blocks.regs.wy = p.core.wy)
    (hb : l.blocks.regs.lcdc &&& 32#u8 = p.core.lcdc &&& 32#u8)
    (hx : WinW p.core w → ∃ v, w = some (65355#u16, v)) (ly : U8) :
    lineHit (winOn (netRegW l w).blocks.regs.lcdc) (netRegW l w).blocks.regs.wy ly =
      lineHit (winOn l.blocks.regs.lcdc) l.blocks.regs.wy ly := by
  rcases w with _ | ⟨a, v⟩
  · rfl
  have key : winOn (regsW l.blocks.regs a v).lcdc = winOn l.blocks.regs.lcdc ∧
      (regsW l.blocks.regs a v).wy = l.blocks.regs.wy := by
    by_cases h40 : a = 65344#u16
    · have e : v &&& 32#u8 = p.core.lcdc &&& 32#u8 :=
        Classical.byContradiction fun hc => by
          obtain ⟨_, hv⟩ := hx ⟨a, v, rfl, Or.inl ⟨h40, hc⟩⟩
          cases hv; exact absurd h40 (by decide)
      have e' : (v &&& 127#u8) &&& 32#u8 = v &&& 32#u8 :=
        of_byte (f := fun z => (z &&& 127#8) &&& 32#8) (g := fun z => z &&& 32#8) (by decide) v
      subst h40
      exact ⟨by simp only [regsW, ↓reduceIte, winOn, e', e, hb], by simp [regsW]⟩
    by_cases h4a : a = 65354#u16
    · have e : v = p.core.wy :=
        Classical.byContradiction fun hc => by
          obtain ⟨_, hv⟩ := hx ⟨a, v, rfl, Or.inr (Or.inl ⟨h4a, hc⟩)⟩
          cases hv; exact absurd h4a (by decide)
      subst h4a
      exact ⟨by simp [regsW], by simp [regsW, e, hy]⟩
    · unfold regsW
      split_ifs <;> first | exact ⟨rfl, rfl⟩ | (exfalso; simp_all)
  unfold netRegW
  simp only
  split_ifs
  · show lineHit (winOn (regsW l.blocks.regs a v).lcdc) (regsW l.blocks.regs a v).wy ly = _
    rw [key.1, key.2]
  · show lineHit (winOn (regsW l.blocks.regs a v).lcdc) (regsW l.blocks.regs a v).wy ly = _
    rw [key.1, key.2]
  · rfl

theorem WyL.of_regW {l : NetLcdLine} {w} (h : WyL (netRegW l w)) :
    WyL l := by
  obtain ⟨a, b, c, d, e, f⟩ := netRegW_wy l w
  unfold WyL at h ⊢
  rw [a, b, c, d, e] at h
  split_ifs at h ⊢
  · obtain ⟨h1, h2, h3, h4, h5⟩ := h
    exact ⟨h1, h2, h3, h4, ⟨f ▸ h5.hard, fun hr => by
      have := h5.reset (by rw [f]; exact hr); rwa [d, e] at this, f ▸ h5.hclk, f ▸ h5.mode1,
      f ▸ h5.lyIn, by have := h5.latch; rwa [d, e] at this⟩⟩
  · exact h

/-! ### Up the line's layers -/

/-- What an M-cycle leaves of the frame's match: ceres's at the next's start the
latch's (`wy_follows`), none left out in mode 3 (`HitHeld`). -/
def Followed (l' : NetLcdLine) (c' : CerFull) : Prop :=
  wy_follows c'.ppu ⟨l'.blocks.pipe.wy_latch, 0#u8⟩ = ok true ∧ HitHeld l' c'

/-- With the CPU's read of OAM and the next access's write. -/
theorem follow_s (hL : LineDot) (kc : LineKani) {l l' : NetLcdLine × U8} {c c' : CerFull × U8}
    {x : LineAcc × Ahead} {y : CerLineAcc × Ahead} {o p} (hr : RS l c) (hx : RSc x y)
    (hK : ¬ KS l c x y) (hn : netS l x = ok (o, l')) (hc : cerS c y = ok (p, c'))
    (hw : WyL l.1) (hw' : WyL l'.1)
    (h : wy_follows c.1.ppu ⟨l.1.blocks.pipe.wy_latch, 0#u8⟩ = ok true)
    (hl : l'.1.on = true → l'.1.blocks.pipe.wy_latch =
      if l.1.on = true then latchedN (winOn l.1.blocks.regs.lcdc) l.1.blocks.regs.wy l'.1
        l.1.blocks.pipe.wy_latch else false) (hr' : RS l' c') : Followed l'.1 c'.1 := by
  obtain ⟨l, s⟩ := l
  obtain ⟨c, t⟩ := c
  obtain ⟨x, a⟩ := x
  obtain ⟨y, a'⟩ := y
  obtain ⟨hr, hst⟩ := hr
  obtain ⟨⟨hwr, hadr, hrd, hrr, hradr, hdma⟩, ha⟩ := hx
  simp only at hst ha hw h hl
  subst hst ha
  obtain ⟨c0, hc0, hr0⟩ := rm_pre kc.objectsTurned kc.wxMoved hr a.regWrite
  unfold cerS at hc
  obtain ⟨c0', hc0', hc⟩ := bind_eq_ok hc
  obtain rfl := Result.ok_injective (hc0'.symm.trans hc0)
  obtain ⟨⟨p1, c2⟩, hc2, hc⟩ := bind_eq_ok hc
  obtain ⟨c3, hc3, hc⟩ := bind_eq_ok hc
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
  unfold netS at hn
  obtain ⟨⟨o2, l2⟩, hn2, hn⟩ := bind_eq_ok hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  simp only at hc2 hc3 hn2 hw' hl hr' ⊢
  have hKR : ¬ KMR (netPre l a.regWrite) c0' (mcN x a s, x.read) (mcC y a s, y.read) :=
    fun hk => hK ⟨c0', hc0, Or.inl hk⟩
  have hKW : ¬ (KObj (seenBy l2 c2) c c2 a.regWrite ∨ KWin (seenBy l2 c2) c c2 a.regWrite) :=
    fun hk => hK ⟨c0', hc0, Or.inr ⟨_, _, _, _, hn2, hc2, hk⟩⟩
  have hxy : RMc (mcN x a s) (mcC y a s) := ⟨hwr, hadr, rfl, fun _ => rfl, hdma⟩
  -- The match as the M-cycle begins.
  have hon := rm_on hr
  have hpre : (netPre l a.regWrite).on = l.on ∧
      (netPre l a.regWrite).blocks.pipe.wy_latch = l.blocks.pipe.wy_latch := by
    unfold netPre
    split_ifs
    · exact ⟨rfl, rfl⟩
    · obtain ⟨e1, -, -, -, e5, -⟩ := netRegW_wy l a.regWrite
      exact ⟨e1, e5⟩
  have hf0 : wy_follows c0'.ppu ⟨l.blocks.pipe.wy_latch, 0#u8⟩ = ok true := by
    unfold cerPre at hc0
    split_ifs at hc0 with ho
    · obtain rfl := Result.ok_injective hc0; exact h
    · refine (write_follow (rm_model hr) (fun v _ hs => ?_) hc0 h).1
      have hoff : l.on = false := by rw [← hon]; simpa using ho
      rw [(off_at_parts (rm_off_phase hr hoff).2.2.1).1] at hs; cases hs
  -- Past the CPU's read of OAM.
  obtain ⟨c1, os, ps, hr1, hKM, hnm, hcm, hf1⟩ : ∃ c1 os ps, RM (netPre l a.regWrite) c1 ∧
      ¬ KM (netPre l a.regWrite) c1 (mcN x a s) (mcC y a s) ∧
      netM (netPre l a.regWrite) (mcN x a s) = ok (os, l2) ∧ cerM c1 (mcC y a s) = ok (ps, c2) ∧
      wy_follows c1.ppu ⟨l.blocks.pipe.wy_latch, 0#u8⟩ = ok true := by
    unfold netMR at hn2
    obtain ⟨⟨os, l3⟩, h3, hn2⟩ := bind_eq_ok hn2
    have hl3 : l3 = l2 := by
      simp only at hn2
      split at hn2
      · exact (Prod.mk.inj (Result.ok_injective hn2)).2
      · obtain ⟨_, -, hn2⟩ := bind_eq_ok hn2
        exact (Prod.mk.inj (Result.ok_injective hn2)).2
    subst hl3
    unfold cerMR at hc2
    cases hread : y.read with
    | none =>
      simp only [hread] at hc2
      obtain ⟨⟨ps, c3⟩, h4, hc2⟩ := bind_eq_ok hc2
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc2)
      exact ⟨c0', os, ps, hr0, fun hk => hKR (Or.inl ⟨hrd.trans hread, hk⟩), h3, h4, hf0⟩
    | some ad =>
      simp only [hread] at hc2
      obtain ⟨⟨b, c1⟩, h5, hc2⟩ := bind_eq_ok hc2
      obtain ⟨⟨ps, c3⟩, h4, hc2⟩ := bind_eq_ok hc2
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc2)
      have hxr : x.read = some ad := hrd.trans hread
      have hKR' := fun hk => hKR (Or.inr ⟨ad, hxr, hk⟩)
      have hph : ∃ k, RLcd k (netPre l a.regWrite) c0' :=
        Classical.byContradiction fun hc => hKR' (Or.inl hc)
      have hR : ¬ ReadK c0' (mcN x a s) ad := fun hk => hKR' (Or.inr (Or.inl hk))
      obtain ⟨b', c1', hb', hr1, hk1⟩ := cer_read_rel kc.firstExcl kc.firstEdge ⟨hph, hr0.2⟩ hxy
        (hradr ad hxr).1 hR
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hb'.symm.trans h5))
      exact ⟨c1', os, ps, hr1.rm, fun hk => hKR' (Or.inr (Or.inr ⟨b, c1', h5, hk⟩)), h3, h4,
        (hk1.2.1 _).trans hf0⟩
  -- The lines as the dots leave them.
  obtain ⟨hs2, hs2'⟩ : RM (seenBy l2 c2) c2 ∧ (seenBy l2 c2).blocks.regs.wy = l2.blocks.regs.wy ∧
      (seenBy l2 c2).blocks.regs.lcdc &&& 32#u8 = l2.blocks.regs.lcdc &&& 32#u8 := by
    refine ⟨?_, ?_⟩
    · rcases m_steps_of hL kc.fetchAborted kc.clearLands _ _ hr1 _ _ hxy with
        hk | ⟨os', l3, ps', c3', hn', hc', -, ⟨hr3, -⟩, hal⟩
      · exact absurd hk hKM
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hnm.symm.trans hn'))
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hcm.symm.trans hc'))
      exact ⟨hr3, fun hb => by rw [seenBy_h]; exact hal (by rw [← seenBy_on l2 c2]; exact hb)⟩
    · unfold seenBy
      split_ifs
      · refine ⟨rfl, ?_⟩
        show (l2.blocks.regs.lcdc &&& ~~~2#u8) &&& 32#u8 = _
        rw [u8_and_assoc]; rfl
      · exact ⟨rfl, rfl⟩
  have hreg : l2.blocks.regs = (netPre l a.regWrite).blocks.regs := netM_regs hnm
  -- The write that comes, and the mixer.
  have hun : lcdOn c.ppu = true → ∀ v, a.regWrite = some (65344#u16, v) →
      c2.ppu.pace.state = .Mode3 → v &&& 2#u8 = c2.ppu.core.lcdc &&& 2#u8 ∨ Unread c2.ppu := by
    intro ho v hv hs
    by_cases hne : v &&& 2#u8 = c2.ppu.core.lcdc &&& 2#u8
    · exact Or.inl hne
    · refine Or.inr (Clear.unread (l := seenBy l2 c2) (Classical.byContradiction fun hc => ?_) hs)
      exact hKW (Or.inl ⟨ho, ⟨v, hv, hne⟩, Or.inl ⟨by rw [hs]; rfl, hc⟩⟩)
  have post : ∀ b, wy_follows c2.ppu ⟨b, 0#u8⟩ = ok true →
      wy_follows c3.ppu ⟨b, 0#u8⟩ = ok true ∧ c3.ppu.pace.state = c2.ppu.pace.state := by
    intro b hb
    unfold cerPost at hc3
    split_ifs at hc3 with ho
    · exact write_follow (rm_model hs2) (hun ho) hc3 hb
    · obtain rfl := Result.ok_injective hc3; exact ⟨hb, rfl⟩
  have mixer : ∀ b, wy_follows (cerMixer c3 (a.scx.getD s)).ppu b = wy_follows c3.ppu b := by
    intro b
    unfold cerMixer
    split_ifs
    · rfl
    · exact wy_follows_congr (p := c3.ppu) (q := withMixer c3.ppu (a.scx.getD s)) rfl rfl
        rfl rfl rfl rfl rfl rfl rfl b
  have mpace : (cerMixer c3 (a.scx.getD s)).ppu.pace = c3.ppu.pace := by
    unfold cerMixer; split_ifs <;> rfl
  obtain ⟨q1, q2, q3, -, q5, -⟩ : (netPost l l2 a.regWrite).on = l2.on ∧
      (netPost l l2 a.regWrite).blocks.h = l2.blocks.h ∧
      (netPost l l2 a.regWrite).blocks.line.ly = l2.blocks.line.ly ∧ True ∧
      (netPost l l2 a.regWrite).blocks.pipe.wy_latch = l2.blocks.pipe.wy_latch ∧ True := by
    unfold netPost
    split_ifs
    · obtain ⟨e1, e2, e3, -, e5, -⟩ := netRegW_wy l2 a.regWrite
      exact ⟨e1, e2, e3, trivial, e5, trivial⟩
    · exact ⟨rfl, rfl, rfl, trivial, rfl, trivial⟩
  rcases follow_m hL kc hr1 hxy hKM hnm hcm hf1 (fun hoff => by
      have := hw
      rw [hpre.1] at hoff
      simp only [WyL, hoff, Bool.false_eq_true, ↓reduceIte] at this
      exact this.2) with ⟨h1, h2, h3⟩ | ⟨h1, h2, h3⟩
  · -- The LCD on throughout.
    rw [hpre.1] at h1
    have ep : netPre l a.regWrite = l := by simp [netPre, h1]
    have eq : netPost l l2 a.regWrite = netRegW l2 a.regWrite := by simp [netPost, h1]
    rw [ep] at hreg
    have hlt := hl (q1.trans h2)
    rw [ite_eq_left h1] at hlt
    have hwm : WyL (seenBy l2 c2) := by
      have hw2 : WyL l2 := by
        have := hw'
        rw [eq] at this
        exact this.of_regW
      unfold seenBy
      split_ifs <;> exact hw2
    have en : ∀ b, latchedN (winOn (seenBy l2 c2).blocks.regs.lcdc) (seenBy l2 c2).blocks.regs.wy
        (seenBy l2 c2) b = latchedN (winOn l.blocks.regs.lcdc) l.blocks.regs.wy
        (netPost l l2 a.regWrite) b := by
      intro b
      have e1 : winOn (seenBy l2 c2).blocks.regs.lcdc = winOn l.blocks.regs.lcdc := by
        unfold winOn; rw [hs2'.2, hreg]
      have e2 : (seenBy l2 c2).blocks.line.ly = l2.blocks.line.ly := by
        unfold seenBy; split_ifs <;> rfl
      unfold latchedN
      rw [e1, hs2'.1, hreg, seenBy_h, e2, q2, q3]
    have hnx := next_follow kc hs2 ((seenBy_on _ _).trans h2) hwm h3
    rw [en, ← hlt] at hnx
    obtain ⟨g1, g2⟩ := post _ hnx
    refine ⟨(mixer _).trans g1, fun h3 hh => ?_⟩
    have h3' : m3State c2.ppu.pace.state = true := by rw [← g2, ← mpace]; exact h3
    obtain ⟨-, i1, i2⟩ := m3_place hs2 h3'
    rw [seenBy_h] at i1
    have hT : WinW c2.ppu.core a.regWrite → WinTaken (seenBy l2 c2) c2 a.regWrite := fun hk =>
      Classical.byContradiction fun hc => hKW (Or.inr ⟨hon.trans h1, hk, Or.inl ⟨h3', hc⟩⟩)
    -- WY written: with the match made already it holds, and with the window off none is.
    by_cases hU : ∃ v, a.regWrite = some (65354#u16, v) ∧ UnreadWy (seenBy l2 c2) c2
    · obtain ⟨v, hv, -, hoff | hmade⟩ := hU
      · exfalso
        have hg := rm_regs hs2
        rw [cpu_registers_of_eq] at hg
        have hg := Result.ok_injective hg
        have e0 : l2.blocks.regs.lcdc &&& 32#u8 = 0#u8 := by
          rw [← hs2'.2, ← hg, ← hoff]
          simp only [cerRegs, ppu.LCDC_ON_B]
          exact of_byte (f := fun z => (z &&& ~~~128#8) &&& 32#8) (g := fun z => z &&& 32#8)
            (by decide) _
        have e1 : (netRegW l2 a.regWrite).blocks.regs.lcdc = l2.blocks.regs.lcdc := by
          rw [hv]
          unfold netRegW netHeld netRegs regsW
          simp only
          split_ifs <;> first | rfl | simp_all
        rw [eq, e1] at hh
        simp [lineHit, winOn, e0] at hh
      · rw [q5]
        rw [← hmade]
        unfold seenBy; split_ifs <;> rfl
    have hX : WinW c2.ppu.core a.regWrite → ∃ v, a.regWrite = some (65355#u16, v) := fun hk => by
      obtain ⟨v, ⟨hv, -⟩ | ⟨hv, hu⟩⟩ := hT hk
      · exact ⟨v, hv⟩
      · exact absurd ⟨v, hv, hu⟩ hU
    have hg := rm_regs hs2
    rw [cpu_registers_of_eq] at hg
    have hg := Result.ok_injective hg
    rw [eq, lineHit_same (l := l2) (p := c2.ppu) (by rw [← hs2'.1, ← hg]; rfl)
      (by
        rw [← hs2'.2, ← hg]
        simp only [cerRegs, ppu.LCDC_ON_B]
        exact of_byte (f := fun z => (z &&& ~~~128#8) &&& 32#8) (g := fun z => z &&& 32#8)
          (by decide) _) hX, ← eq, q3, hreg] at hh
    rw [hlt]
    have e2 : (seenBy l2 c2).blocks.line.ly = l2.blocks.line.ly := by
      unfold seenBy; split_ifs <;> rfl
    rw [e2] at i2
    unfold latchedN
    rw [q2, q3, ite_eq_right (by omega), hh]
    simp [i2]
  · -- Off as it starts, or turned off: no match.
    have hlt : (netPost l l2 a.regWrite).blocks.pipe.wy_latch = false := by
      cases hb : (netPost l l2 a.regWrite).on
      · have := hw'
        simp only [WyL, hb, Bool.false_eq_true, ↓reduceIte] at this
        exact this.2
      · have := hl hb
        rw [q1] at hb
        rw [hpre.1, hb] at h1
        have h1' : l.on = false := by simpa using h1
        simpa [h1'] using this
    obtain ⟨g1, g2⟩ := post _ h2
    refine ⟨(mixer _).trans (by rw [hlt]; exact g1), fun h4 _ => ?_⟩
    have h4' : m3State c2.ppu.pace.state = true := by rw [← g2, ← mpace]; exact h4
    obtain ⟨i0, i1, -⟩ := m3_place hs2 h4'
    rw [seenBy_h] at i1
    rw [seenBy_on] at i0
    have := h3 i0
    omega

/-- With the CPU's access of VRAM and the DMA's read of it, on the access the state
gives. -/
theorem follow_svf (hL : LineDot) (kc : LineKani) {l l' : NetLcdLine × U8}
    {c c' : CerFull × U8} {x : AccF × Ahead} {y : ((CerLineAcc × VAcc) × Option U16) × Ahead}
    {o p} (hr : RSV l c) (hx : RSVFc x y) (hK : ¬ KSVF l c x y)
    (hn : netSVF l x = ok (o, l')) (hc : cerSVD c y = ok (p, c'))
    (hw : WyL l.1) (hw' : WyL l'.1)
    (h : wy_follows c.1.ppu ⟨l.1.blocks.pipe.wy_latch, 0#u8⟩ = ok true)
    (hl : l'.1.on = true → l'.1.blocks.pipe.wy_latch =
      if l.1.on = true then latchedN (winOn l.1.blocks.regs.lcdc) l.1.blocks.regs.wy l'.1
        l.1.blocks.pipe.wy_latch else false) (hr' : RSV l' c') : Followed l'.1 c'.1 := by
  obtain ⟨y1, hy1, hc⟩ := bind_eq_ok hc
  obtain ⟨y2, hy2, hr1⟩ := rsvc_dmaVram (x := (x.1 l.1 x.2, x.2)) (y := y) hr.2
    ⟨hx.1 l.1 x.2, hx.2⟩
  obtain rfl := Result.ok_injective (hy2.symm.trans hy1)
  have hK : ¬ KSV l c (dmaVramN l.1 (x.1 l.1 x.2), x.2) (y2, y.2) :=
    fun hk => hK ⟨y2, hy1, hk⟩
  unfold netSVF netSVD netSV at hn
  simp only at hn
  generalize dmaVramN l.1 (x.1 l.1 x.2) = z at hn hr1 hK
  obtain ⟨l0, h0, hn⟩ := bind_eq_ok hn
  obtain ⟨⟨o1, l1⟩, h1, hn⟩ := bind_eq_ok hn
  obtain ⟨_, -, hn⟩ := bind_eq_ok hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  unfold cerSV at hc
  obtain ⟨c0, hc0, hc⟩ := bind_eq_ok hc
  obtain ⟨⟨p1, c1⟩, hc1, hc⟩ := bind_eq_ok hc
  obtain ⟨_, -, hc⟩ := bind_eq_ok hc
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
  obtain ⟨p1, p2, p3⟩ := netVW_pipe h0
  obtain ⟨p4, p5⟩ := netVW_place h0
  have hc : ∃ v2, c0 = { c.1 with vram := v2 } := by
    simp only at hc0
    cases hv : y2.2.write with
    | none =>
      rw [hv] at hc0
      obtain rfl := Result.ok_injective hc0
      exact ⟨_, rfl⟩
    | some w =>
      rw [hv] at hc0
      unfold cerVW cerVramWriteS at hc0
      obtain ⟨m, -, hc0⟩ := bind_eq_ok hc0
      exact ⟨m, (Result.ok_injective hc0).symm⟩
  obtain ⟨v2, rfl⟩ := hc
  have hrm : RM l0 { c.1 with vram := v2 } := by
    cases hv : z.2.write with
    | none =>
      have hv2 : y2.2.write = none := by rw [← hv]; exact congrArg VAcc.write hr1.1.2.1.symm
      rw [hv] at h0
      rw [hv2] at hc0
      obtain rfl := Result.ok_injective h0
      rw [← Result.ok_injective hc0]
      exact hr.1.1
    | some w =>
      rw [hv] at h0
      unfold netVW netVramWriteS at h0
      obtain ⟨b, -, h0⟩ := bind_eq_ok h0
      obtain rfl := Result.ok_injective h0
      cases b
      · exact rm_withVrams v2 l.1.blocks.vram hr.1.1
      · exact rm_withVrams _ _ hr.1.1
  have hKS : ¬ KS (l0, l.2) ({ c.1 with vram := v2 }, c.2) (z.1, x.2) (y2.1, y.2) := by
    intro hk
    cases hv : z.2.write with
    | none =>
      have hv2 : y2.2.write = none := by rw [← hv]; exact congrArg VAcc.write hr1.1.2.1.symm
      rw [hv] at h0
      rw [hv2] at hc0
      obtain rfl := Result.ok_injective h0
      rw [← Result.ok_injective hc0] at hk
      exact hK (Or.inl hk)
    | some w =>
      have hv2 : y2.2.write = some w := by rw [← hv]; exact congrArg VAcc.write hr1.1.2.1.symm
      rw [hv] at h0
      rw [hv2] at hc0
      exact hK (Or.inr (Or.inr ⟨w.1, w.2, hv, Or.inr (Or.inr ⟨l0, _, h0, hc0, hk⟩)⟩))
  refine follow_s hL kc (l := (l0, l.2)) (c := ({ c.1 with vram := v2 }, c.2)) ⟨hrm, hr.1.2⟩
    ⟨hr1.1.1, hr1.2⟩ hKS h1 hc1 ?_ hw' (by show wy_follows c.1.ppu _ = _; rw [p1]; exact h) ?_ hr'.1
  · simpa only [WyL, p1, p2, p3, p4, p5] using hw
  · show l1.1.on = true → l1.1.blocks.pipe.wy_latch = if l0.on = true then
      latchedN (winOn l0.blocks.regs.lcdc) l0.blocks.regs.wy l1.1 l0.blocks.pipe.wy_latch else false
    rw [p1, p2, p3]; exact hl

end ceres_core.sketch.dmg.line
