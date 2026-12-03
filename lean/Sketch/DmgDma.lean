import Sketch.DmgOam
open Aeneas Aeneas.Std Result

/-!
# The line beside an OAM DMA

The OAM DMA reaches the line in two ways: what the PPU sees of it (fields of
its bus, which the machine sets before each dot: the PPU leaves them as they
were, `same_dma` in `vblank_agrees`), and the bytes it writes to OAM. On the
netlist the pixel pipeline reads no OAM, and the scan alone looks at the DMA.

This file takes both in a dot where OAM's bytes matter to nothing the line
does: VBlank, where most games run their transfers, and the LCD off.
Elsewhere a DMA is a known difference (`KDma`): the scan's reads beside one
(`oam-scan-during-dma`, which `netlist_scan_dma` proves of whole scans
alone), and in mode 3 ceres's fetches, which a DMA from VRAM makes write OAM
(`PpuCore::vram_read`), as the glue's hooks do not have it.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue.hblank (hblank_at)
open ceres_core.ppu.display.glue.vblank (vblank_at)
open ceres_core.ppu.display.glue.scan (line_of)
open ceres_core.ppu.display.glue.dma (DmaSeen)

/-- Related lines have the LCD on alike. -/
theorem rlcd_on {k : Phase} {l : NetLcdLine} {c : CerFull} (h : RLcd k l c) :
    lcdOn c.ppu = l.on := by
  cases k
  case off => rw [off_at_lcd h.2.2.1, h.1]
  case first => rw [(frame_lcd_off_from (first_at_frame h.2.2.2.1)).2, h.1]
  all_goals rw [rl_lcd_on h.2, h.1]

/-- The LCD off, the netlist's line is held at `h = 1`. -/
theorem rlcd_off_h {k : Phase} {l : NetLcdLine} {c : CerFull} (h : RLcd k l c)
    (hoff : l.on = false) : l.blocks.h.val = 1 := by
  cases k
  case off => simp [h.2.1.2.2.2]
  all_goals exact absurd h.1 (by simp [hoff])

/-- Ceres's dot outside the scan and mode 3, the PPU seeing the DMA `d`:
what it saw before is put back after the dot (the machine sets it again
before the next). -/
noncomputable def cerBeside (c : CerFull) (d : DmaSeen) : Result (Bool × CerFull) := do
  let (q, _) ← ppuDot (putDma c.ppu d) noInts
  let p' := putDma q (seenDma c.ppu)
  ok (false, { c with ppu := p', model := modelStart p', mh := nextHOr c.mh })

/-- In VBlank, the line's relation reads of ceres's state its PPU's state,
clock, line and OAM alone. -/
theorem rl_vblank_swap {n : NetLine} {c c' : CerFull} (hr : RL .vblank n c)
    (hmh : c'.mh = c.mh)
    (hat : vblank_at c'.ppu = ok true ∨
      (n.line.ly.val = 153 ∧ 899 ≤ n.h.val ∧ hblank_at c'.ppu = ok true))
    (hclk : lineClock c'.ppu = lineClock c.ppu) (hline : line_of c'.ppu = line_of c.ppu)
    (hoam : ∀ k, ppu.display.glue.oam_byte c'.ppu k = ppu.display.glue.oam_byte c.ppu k) :
    RL .vblank n c' := by
  obtain ⟨hp, hv, h1, -, h3, ⟨L, hL, hLt, hLy⟩, hxy, hsc⟩ := hr
  exact ⟨hp, hv, hmh.trans h1, hat, hclk.trans h3, ⟨L, hline.trans hL, hLt, hLy⟩,
    hxy.kept hoam, hsc⟩

/-- From VBlank's states short of `FrameEnd`'s run, a dot leaves the line in
VBlank: neither the scan nor mode 3 nor HBlank follows on those lines. -/
theorem vb_next {k : Phase} {n n' : NetLine} {c c1 : CerFull} {i : LineIn} {o}
    (hr : RL .vblank n c) (hv : vblank_at c.ppu = ok true)
    (hn : lineDot n i = ok (o, n')) (hmh : c1.mh = nextHOr c.mh)
    (hst : vblank_at c1.ppu = ok true ∨ hblank_at c1.ppu = ok true) (hr1 : RL k n' c1) :
    k = .vblank := by
  obtain ⟨-, ⟨-, hodd, hhi, hly⟩, h1, -, -, ⟨L, hL, -, hLy⟩, -, -⟩ := hr
  simp only [idleOf] at hodd hhi hly
  obtain ⟨m, rfl, hl, hline, -⟩ := lineDot_store hn
  have hm : m.h.val = n.h.val + 2 := lineStore_h hl
  -- LY of the line the dot leaves is a line of VBlank's, or 143's past the scan.
  have hm3 : m3State c1.ppu.pace.state = false := by
    rcases hst with h | h
    · exact vblank_not_m3 h
    · exact hblank_not_m3 h
  have hlyn : (143 = (endLine m).line.ly.val ∧ m.h.val ≠ 905) ∨ 144 ≤ (endLine m).line.ly.val := by
    by_cases he : m.h.val = 905
    · right
      have he' : m.h = 905#i32 := IScalar.eq_of_val_eq (by simpa using he)
      have : (endLine m).line.ly = nextLy n.line.ly := by simp [endLine, he', hline]
      rw [this, nextLy_val']
      have h899 : 899 ≤ n.h.val := by omega
      rw [ite_eq_left h899] at hLy
      obtain ⟨-, -, h143, -⟩ := vblank_facts hv
      rw [← line_of_ly hL, hLy, nextLy_val'] at h143
      exact by split_ifs at h143 ⊢ <;> rcases hly with h | h <;> omega
    · rw [endLine_of_ne he, hline]
      rcases hly with h | h
      · exact Or.inl ⟨h.1.symm, he⟩
      · exact Or.inr h.1
  cases k
  case vblank => rfl
  case scan =>
    exfalso
    obtain ⟨-, -, -, -, -, hlt, hp, -⟩ := hr1
    have hlt' : (endLine m).line.ly.val < 144 := by simpa using hlt
    rcases hlyn with ⟨h143, hne⟩ | h144
    · have h163 : 163 ≤ n.h.val := by
        rw [endLine_of_ne hne, hline] at h143
        rcases hly with h | h
        · exact h.2
        · omega
      have hmv : c1.mh.val = n.h.val + 2 := by
        rw [hmh, nextHOr_val (by rw [h1]; omega) (by rw [h1]; omega), h1]
      rcases hp with h | h | h | h | h
      · omega
      · omega
      · omega
      · omega
      · omega
    · omega
  case start => exact absurd hr1.2.2.2.1 (by simp [hm3])
  case mode3 => exact absurd hr1.2.2.2.1 (by simp [hm3])
  case hblank =>
    exfalso
    obtain ⟨-, -, -, -, -, hlt, -⟩ := hr1
    have hlt' : (endLine m).line.ly.val < 143 := by simpa using hlt
    omega
  case off => exact hr1.elim
  case first => exact hr1.elim

/-- A dot of VBlank beside an OAM DMA, on the line: the netlist's is the
line's, which the DMA does not reach, and ceres's leaves the relation. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem vb_beside (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kHB : KaniHBlank)
    (kS : ceres_core.rest.KaniStoreStart) {n : NetLine} {c : CerFull} (i : LineIn) (d : DmaSeen)
    (hr : RL .vblank n c) (hv : vblank_at c.ppu = ok true) :
    ∃ n' c', lineDot n i = ok (false, n') ∧ cerBeside c d = ok (false, c') ∧ RL .vblank n' c' := by
  have hr0 := hr
  obtain ⟨-, hvi, hmh, -, htm, ⟨L, hL, -, hLy⟩, -⟩ := hr
  have hg := vb_guard hvi hmh hL hLy
  rcases vblank_phase (KDot := fun _ _ _ _ => False) kE kEnd kH
      (vblankInLine kE kEnd kH kV kHB kS) n c hr0 i i.2.2 rfl with
    h | ⟨o, n', p, c1, hn, hc, ho, k', hr1⟩
  · exact h.elim
  obtain ⟨p1, i1, -, hdot, hcase1, hclk1, hok1, L1, L1', hL1, hL1', ht1, hl1⟩ :=
    cer_vblank kV i.2.2 hg hv
  rw [hdot] at hc
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
  subst ho
  have hk : k' = .vblank := vb_next hr0 hv hn rfl
    (by rcases hcase1 with ⟨-, -, h⟩ | ⟨-, h⟩
        · exact Or.inr h
        · exact Or.inl h) hr1
  subst hk
  obtain ⟨q, i2, hq, -, p2, hp2, hcase2, hclk2, hok2, L2, L2', hL2, hL2', ht2, hl2⟩ :=
    vblank_beside kV hv noInts d
  refine ⟨n', { c with ppu := p2, model := modelStart p2, mh := nextHOr c.mh }, hn,
    by simp [cerBeside, hq, hp2], rl_vblank_swap hr1 rfl ?_ (hclk2.trans hclk1.symm) ?_
      fun k => (hok2 k).trans (hok1 k).symm⟩
  · rcases hcase2 with ⟨hs, hw, h2⟩ | ⟨-, h2⟩
    · -- `FrameEnd` ran: line 153, its dot from `897`.
      obtain ⟨h896, h153⟩ := (vblank_facts hv).2.2.2.2.2 hs hw
      obtain ⟨-, hodd, hhi, hly⟩ := hvi
      simp only [idleOf] at hodd hhi hly
      have h897 : n.h.val = 897 := by rw [h896] at htm; omega
      have hly153 : n.line.ly.val = 153 := by
        rw [ite_eq_right (by omega)] at hLy
        rw [← hLy, line_of_ly hL, h153]
      obtain ⟨m, rfl, hl, hline, -⟩ := lineDot_store hn
      have hm : m.h.val = n.h.val + 2 := lineStore_h hl
      rw [endLine_of_ne (by omega), hline]
      exact Or.inr ⟨hly153, by omega, h2⟩
    · exact Or.inl h2
  · rw [hL1] at hL2
    obtain rfl := Result.ok_injective hL2
    show line_of p2 = line_of p1
    rw [hL1', hL2']
    exact congrArg ok (line_eq_of (by rw [ht1, ht2]) (by rw [hl1, hl2]))

/-! ### The DMA's write to OAM -/

open ceres_core.oam_write (setOam setBytes) in
/-- Ceres's DMA write to OAM sets its byte, and what the PPU sees the DMA
copied (`dma_byte`, which `putDma` holds): OAM's `setOam`. -/
theorem dma_write_eq {p : ppu.Ppu} {addr : U16} {v : U8} (hlo : 65024 ≤ addr.val)
    (hhi : addr.val < 65184) :
    ppu.oam.PpuCore.write_oam_by_dma p.core addr v =
      ok (putDma (setOam p (addr.val - 65024) v) { seenDma p with byte := v }).core := by
  have hlow : (addr &&& 255#u16).val = addr.val - 65024 := by
    rw [UScalar.val_and]
    simp only [show (255#u16 : U16).val = 255 from rfl]
    rw [Nat.and_two_pow_sub_one_eq_mod _ 8]
    omega
  have hidx : (UScalar.cast .Usize (addr &&& 255#u16)).val = addr.val - 65024 := by
    rw [UScalar.cast_val_eq, hlow]
    apply Nat.mod_eq_of_lt
    have := addr.hBounds
    scalar_tac
  have hlen : p.core.oam.bytes.val.length = 160 := by simp
  have hup : Array.update p.core.oam.bytes (UScalar.cast .Usize (addr &&& 255#u16)) v =
      ok (.from (p.core.oam.bytes.val.set (addr.val - 65024) v) (by simp)) := by
    have hlt : addr.val - 65024 < p.core.oam.bytes.val.length := by rw [hlen]; omega
    have hget := List.getElem?_eq_getElem hlt
    unfold Array.update
    simp only [hidx, Array.getElem?_Usize_eq, hget]
  simp [ppu.oam.PpuCore.write_oam_by_dma, ppu.oam.Oam.write, lift, hup,
    ppu.display.bus.PpuCore.set_dma_byte, putDma, setOam, setBytes, seenDma]

/-- The states where the search is on no row of OAM. -/
def noRow : ppu.display.state.State → Bool
  | .LineOamWriteLock | .LineLy | .OamScanStart | .OamScanNext | .OamScanObject => false
  | _ => true

/-- There, the row ceres's search accessed is none. -/
theorem row_none {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true)
    (hs : noRow p.pace.state = true) : p.pace.objs.accessed_oam_row = 255#u8 := by
  unfold ppu.display.glue.oam_locks_at at hl
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  obtain ⟨a, ha, hl⟩ := bind_eq_ok hl
  obtain ⟨row, hrow, hl⟩ := bind_eq_ok hl
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hl
  have hr : a = row := hl.2
  unfold ppu.display.glue.oam_row_of at hrow
  have hrow' : row = core.convert.num.FromU16U8.from ppu.oam_bug.NO_ROW := by
    clear hl hr ha
    revert hrow hs
    generalize p.pace.state = s
    intro h1 h2
    cases s <;> first
      | exact (Result.ok_injective h2).symm
      | exact absurd h1 Bool.false_ne_true
  subst hr
  have ha' := Result.ok_injective ha
  rw [← ha'] at hrow'
  apply UScalar.eq_of_val_eq
  have := congrArg UScalar.val hrow'
  simpa [ppu.oam_bug.NO_ROW] using this

/-- With the LCD off, ceres's state machine is at `LcdOn`, OAM's locks as
the state has them. -/
theorem off_parts {p : ppu.Ppu} (h : ppu.display.glue.lcd.off_at p = ok true) :
    p.pace.state = .LcdOn ∧ ppu.display.glue.oam_locks_at p = ok true := by
  unfold ppu.display.glue.lcd.off_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨s, b1⟩, hsb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b6, hb6, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hb1 : b1 = true := by tauto
  have hb6t : b6 = true := h.2
  subst hb1 hb6t
  have hs : p.pace.state = .LcdOn := by
    cases hs : p.pace.state <;> simp [hs] at hsb
    rfl
  refine ⟨hs, ?_⟩
  have hs' : s = p.pace.state := by
    rw [hs] at hsb ⊢
    simpa using (Prod.mk.inj (Result.ok_injective hsb)).1.symm
  subst hs'
  exact hb6

/-- In VBlank and with the LCD off, the DMA's write on both sides keeps the
relation (the CPU's write there sets the byte alone, `write_plain`). -/
-- @assumes glue-memories-through-hooks
theorem dma_write_rel (kW : ceres_core.oam_write.KaniWriteKeeps) {k : Phase} {l : NetLcdLine} {c : CerFull} {w : OamWr}
    (hk : (k = .vblank ∧ vblank_at c.ppu = ok true) ∨ k = .off) (hr : RLcd k l c)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184) :
    RLcd k (netWrite l w)
      { c with ppu := ceres_core.oam_write.setOam c.ppu (w.1.val - 65024) w.2 } := by
  have hw : c.ppu.core.model = .DmgB ∧ c.ppu.core.d.cpu.oam_write_blocked = false ∧
      c.ppu.pace.objs.accessed_oam_row = 255#u8 := by
    rcases hk with ⟨rfl, hv⟩ | rfl
    · have hf := vblank_at_frame hv
      have hst := (vblank_facts hv).2.2.2.2.1
      refine ⟨frame_model hf, (write_lock (frame_locks hf)).1 ?_, row_none (frame_locks hf) ?_⟩ <;>
        rcases hst with e | e | e | e | e | e | e | e | e | e | e | e | e | e <;>
          rw [e] <;> rfl
    · have hat := hr.2.2.1
      obtain ⟨hs, hl⟩ := off_parts hat
      exact ⟨off_model hat, off_unlocked hat, row_none hl (by simp [hs, noRow])⟩
  exact rlcd_write kW (by tauto) hr hlo hhi
    (ceres_core.oam_write.write_plain hlo hhi hw.1 hw.2.1 (by rw [hw.2.2]; decide)
      (by rw [hw.2.2]; decide))

/-! ### A dot with the DMA -/

/-- The line's dot's input with the OAM DMA's: none, or a DMA on (`some`),
with the byte it writes in the dot, if it does. -/
abbrev DIn := Option (Option OamWr) × WIn

/-- The same on ceres, with what the PPU sees of the DMA. -/
abbrev CerDIn := Option (DmaSeen × Option OamWr) × CerWIn

/-- OAM with the DMA's byte, if it writes one. -/
def netPut (l : NetLcdLine) : Option OamWr → NetLcdLine
  | none => l
  | some w => netWrite l w

/-- The same on ceres. -/
def cerPut (c : CerFull) : Option OamWr → CerFull
  | none => c
  | some w => { c with ppu := ceres_core.oam_write.setOam c.ppu (w.1.val - 65024) w.2 }

/-- The netlist's dot with the DMA: its write (OAM is its own, whatever the
CPU's access), taken at the dot's start, then the line's dot, which reads no
OAM where this is claimed. -/
def netDDot (l : NetLcdLine) (x : DIn) : Result (Bool × NetLcdLine) :=
  match x.1 with
  | none => netWDot l x.2
  | some w => netLcdDot (netPut l w) x.2.2

/-- Ceres's: the DMA's write, then the PPU's dot as it sees the DMA
(`cerBeside`), or, the LCD off, nothing. -/
noncomputable def cerDDot (c : CerFull) (y : CerDIn) : Result (Bool × CerFull) :=
  match y.1 with
  | none => cerWDot c y.2
  | some (d, w) => if lcdOn c.ppu then cerBeside (cerPut c w) d else ok (false, cerPut c w)

/-- Related inputs: the DMA on alike, with the same write, to OAM; the dot's
other inputs related. -/
def RDID (x : DIn) (y : CerDIn) : Prop :=
  x.1 = y.1.map Prod.snd ∧ (∀ w, x.1 = some (some w) → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
    RDIW x.2 y.2

/-- A DMA the line leaves out: beside a CPU's write to OAM or the LCD's
switch; on a visible line (its scan, its mode 3 or its HBlank); at the end
of line 153, where ceres's PPU is at line 0's start (from `899`). -/
def KDma (n : NetLcdLine) (x : DIn) : Prop :=
  x.2.1 ≠ none ∨ x.2.2.1 ≠ n.on ∨
    (n.on = true ∧ (n.blocks.line.ly.val < 144 ∨
      (n.blocks.line.ly.val = 153 ∧ 899 ≤ n.blocks.h.val)))

/-- A dot with the DMA on keeps the line's relation, but for `KDma`. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem dma_dot (kW : ceres_core.oam_write.KaniWriteKeeps) (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kV : KaniVBlank) (kHB : KaniHBlank)
    (kS : ceres_core.rest.KaniStoreStart)
    (hL : ∀ k, StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p) KLcd (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    {k : Phase} {n : NetLcdLine} {c : CerFull} {x : DIn} {y : CerDIn} {w : Option OamWr}
    (hr : RLcd k n c) (hi : RDID x y) (hx : x.1 = some w) (hK : ¬ KDma n x) :
    ∃ o n' c', netDDot n x = ok (o, n') ∧ cerDDot c y = ok (o, c') ∧ ∃ k', RLcd k' n' c' := by
  obtain ⟨hxy, hadr, hw, hlcd⟩ := hi
  simp only [KDma, not_or, not_and, not_not, not_lt, not_le] at hK
  obtain ⟨-, hbit, hline⟩ := hK
  obtain ⟨⟨d, w'⟩, hy, hdw⟩ : ∃ e, y.1 = some e ∧ e.2 = w := by
    rw [hx] at hxy
    cases h : y.1 with
    | none => rw [h] at hxy; cases hxy
    | some e => rw [h] at hxy; exact ⟨e, rfl, (Option.some.inj hxy).symm⟩
  simp only at hdw
  subst hdw
  have hput : ∀ {k : Phase}, (k = .vblank ∧ vblank_at c.ppu = ok true) ∨ k = .off →
      RLcd k n c → RLcd k (netPut n w') (cerPut c w') := by
    intro k hk h
    cases w' with
    | none => exact h
    | some v => exact dma_write_rel kW hk h (hadr v hx).1 (hadr v hx).2
  have hon := rlcd_on hr
  cases hb : n.on
  · -- The LCD off.
    have hk : k = .off := by cases k <;> first | rfl | exact absurd hr.1 (by simp [hb])
    subst hk
    have hr' := hput (Or.inr rfl) hr
    have hb' : (netPut n w').on = false := hr'.1
    rcases hL .off _ _ hr' x.2.2 y.2.2 hlcd with hk | ⟨o, n', p, c', hn, hc, ho, hr2⟩
    · exact absurd hk (by simp [KLcd, hb'])
    · have hxb : x.2.2.1 = false := by rw [hbit, hb]
      have hyb : y.2.2.1 = false := by rw [← hlcd.1, hxb]
      have hoff : lcdOn (cerPut c w').ppu = false := by rw [rlcd_on hr', hb']
      have hc' : cerLcdDot (cerPut c w') y.2.2 = ok (false, cerPut c w') := by
        simp [cerLcdDot, hoff, hyb]
      rw [hc'] at hc
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
      subst ho
      exact ⟨false, n', _, by simp [netDDot, hx, hn], by simp [cerDDot, hy, hon, hb], hr2⟩
  · -- VBlank.
    obtain ⟨h144, h153⟩ := hline hb
    have hk : k = .vblank := by
      cases k
      case vblank => rfl
      case scan => have := hr.2.2.2.2.2.2.1; have h' : n.blocks.line.ly.val < 144 := by simpa using this
                   omega
      case start => have := hr.2.2.2.2.2.2.1; have h' : n.blocks.line.ly.val < 144 := by simpa using this
                    omega
      case mode3 => have := hr.2.2.2.2.2.2.1; have h' : n.blocks.line.ly.val < 144 := by simpa using this
                    omega
      case hblank => have := hr.2.2.2.2.2.2.1; have h' : n.blocks.line.ly.val < 143 := by simpa using this
                     omega
      case off => exact absurd hr.1 (by simp [hb])
      case first => have h' : n.blocks.line.ly = 0#u8 := hr.2.1.2.2.2.2
                    rw [h'] at h144; simp at h144
    subst hk
    have hvat : ∀ {m : NetLcdLine} {e : CerFull}, RLcd .vblank m e → m.blocks.line = n.blocks.line →
        m.blocks.h = n.blocks.h → vblank_at e.ppu = ok true := by
      intro m e h hl hh
      rcases h.2.2.2.2.1 with h | ⟨a, b, -⟩
      · exact h
      · rw [hl] at a; rw [hh] at b
        have := h153 a
        omega
    have hv := hvat hr rfl rfl
    have hr' := hput (Or.inl ⟨rfl, hv⟩) hr
    have hflds : (netPut n w').blocks.line = n.blocks.line ∧ (netPut n w').blocks.h = n.blocks.h := by
      cases w' with
      | none => exact ⟨rfl, rfl⟩
      | some v =>
        have hf := netWriteB_fields n.blocks v
        simp only [netPut, netWrite_blocks]
        exact ⟨hf.2.2.2.2, hf.2.1⟩
    have hv' := hvat hr' hflds.1 hflds.2
    obtain ⟨n', c', hn, hc, hr2⟩ := vb_beside kE kEnd kH kV kHB kS x.2.2.2 d hr'.2 hv'
    have hxb : x.2.2.1 = true := by rw [hbit, hb]
    refine ⟨false, ⟨n', true⟩, c', ?_, ?_, .vblank, rfl, hr2⟩
    · simp [netDDot, hx, netLcdDot, hxb, hr'.1, hn]
    · simp [cerDDot, hy, hon, hb, hc]

end ceres_core.sketch.dmg.line
