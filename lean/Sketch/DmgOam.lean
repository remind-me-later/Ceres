import Sketch.DmgLcd
import Ceres.Bisim.OamWrite
open Aeneas Aeneas.Std Result

/-!
# The CPU's OAM writes in the line

The CPU's write to OAM (below FEA0, no OAM DMA) reaches the line in the dot
that starts at the netlist's E (its access at D, `mapping-oam-write`), as
part of the dot's input, the same on both sides. Ceres's OAM is in its
PPU; the netlist's line holds OAM's X and Y (`NetLine`'s `oamX`, `oamY`,
which the scan and the store read), as ceres's (`OamXY`); OAM's tiles and
attributes, which only the pixels read, are not held yet.

- Ceres's: the write is its own (`Ppu::cpu_write_oam_area`), at the dot's
  start, under its locks as its state has them (`glue::oam_locks_at`).
- The netlist's: the write lands if OAM is free (the scan's BESU and
  render's mode 3 latch XYMU low, `oamFree`) as E, F or G ends: E and F are
  the dot's two edges (`netFrees`), G the next dot's first. Free as E or F
  ends, it is taken at the dot's start; free only as G ends, it waits
  (`NetW`'s `pend`) and is taken at the next dot's start. Nothing reads
  OAM in a dot where it is free.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-- OAM is free after an edge: the scan's BESU and render's XYMU low. -/
def oamFree (s : ceres_netlist.oam_scan.NetScan) (p : ceres_netlist.render_edge.NetPipeline) :
    Bool :=
  !s.scanning && !p.mode3

/-- Whether OAM is free after each of the line's dot's two edges, as
`lineDot` runs them. -/
def lineFrees (n : NetLine) (i : LineIn) : Result (Bool × Bool) := do
  let n1 ← ppu.display.objects.relation.net_edge n.side n.h n.line (ysOf n).1
  let e1 ← ceres_core.rest.outInputs n1.scan n.h i.2.1.1
  let p1 ← ceres_netlist.render_edge.NetPipeline.edge n.pipe e1
  let x1 ← ppu.display.objects.relation.x_of n.oamX n1.scan.index
  let r1 ← ppu.display.objects.relation.store_edge p1.xs n.odd n1 n.h n.line x1
  let a ← n.h + 1#i32
  let n2 ← ppu.display.objects.relation.net_edge n1 a n.line (ysOf n).2
  let e2 ← ceres_core.rest.outInputs n2.scan a i.2.1.2
  let p2 ← ceres_netlist.render_edge.NetPipeline.edge { p1 with xs := r1.1 } e2
  ok (oamFree n1.scan p1, oamFree n2.scan p2)

/-- Whether OAM is free after the dot's two edges with the LCD's switch:
the line's with the LCD on; under the LCD's reset, which holds the scan and
mode 3 off, free. -/
def netFrees (n : NetLcdLine) (i : LcdIn) : Result (Bool × Bool) :=
  if i.1 && n.on then lineFrees n.blocks i.2 else ok (true, true)

/-- A CPU write to OAM: its address (FE00 to FE9F) and byte. -/
abbrev OamWr := U16 × U8

/-- The netlist's line with OAM's X and Y (which the line holds, and the
scan and the store read), and a write waiting for OAM to be free as G
ends. OAM's tiles and attributes, which only the pixels read, are not held
yet. -/
structure NetW where
  l : NetLcdLine
  pend : Option OamWr

/-- OAM's Ys with sprite `k`'s set to `v`. -/
def setY (b : NetLine) (k : Nat) (v : U8) : NetLine :=
  { b with oamY := .from (b.oamY.val.set k v) (by simp) }

/-- OAM's Xs with sprite `k`'s set to `v`. -/
def setX (b : NetLine) (k : Nat) (v : U8) : NetLine :=
  { b with oamX := .from (b.oamX.val.set k v) (by simp) }

/-- The netlist's line with OAM's byte `addr - FE00` set: a Y or an X; a
tile or attributes byte, which the line does not hold, leaves it. -/
def netWriteB (b : NetLine) (w : OamWr) : NetLine :=
  if (w.1.val - 65024) % 4 = 0 then setY b ((w.1.val - 65024) / 4) w.2
  else if (w.1.val - 65024) % 4 = 1 then setX b ((w.1.val - 65024) / 4) w.2
  else b

/-- The line with the LCD's switch, its line written. -/
def netWrite (l : NetLcdLine) (w : OamWr) : NetLcdLine := { l with blocks := netWriteB l.blocks w }

theorem netWrite_blocks (l : NetLcdLine) (w : OamWr) : (netWrite l w).blocks = netWriteB l.blocks w := by
  cases l; simp only [netWrite]

theorem netWrite_on (l : NetLcdLine) (w : OamWr) : (netWrite l w).on = l.on := by
  cases l; simp only [netWrite]

/-- The line with its waiting write taken. -/
def NetW.applied (n : NetW) : NetLcdLine :=
  match n.pend with
  | some w => netWrite n.l w
  | none => n.l

/-- The line's dot inputs with the CPU's OAM write. -/
abbrev WIn := Option OamWr × LcdIn
abbrev CerWIn := Option OamWr × CerLcdIn

/-- The waiting write, taken where OAM is free as the dot's first edge ends
(G), else dropped. -/
def takePend (l : NetLcdLine) (pend : Option OamWr) (f1 : Bool) : NetLcdLine :=
  match pend with
  | some w => if f1 then netWrite l w else l
  | none => l

/-- The dot's write, taken where OAM is free as one of its edges ends (E,
F), else waiting. -/
def takeWrite (l : NetLcdLine) (w : Option OamWr) (f : Bool) : NetLcdLine × Option OamWr :=
  match w with
  | some x => if f then (netWrite l x, none) else (l, some x)
  | none => (l, none)

/-- The netlist's dot with the CPU's OAM writes: the waiting write, then the
dot's (`takePend`, `takeWrite`), then the dot on the line as they leave it. -/
def netWDot (n : NetW) (x : WIn) : Result (Bool × NetW) := do
  let f ← netFrees n.l x.2
  let w := takeWrite (takePend n.l n.pend f.1) x.1 (f.1 || f.2)
  let (o, l') ← netLcdDot w.1 x.2
  ok (o, ⟨l', w.2⟩)

/-- Ceres's dot with the CPU's OAM writes: the write its own
(`cpu_write_oam_area`, no OAM DMA) at the dot's start, then the dot. -/
noncomputable def cerWDot (c : CerFull) (x : CerWIn) : Result (Bool × CerFull) := do
  let c1 ← match x.1 with
    | some w => do
      let p ← ppu.oam_bug.Ppu.cpu_write_oam_area c.ppu w.1 w.2 false
      ok { c with ppu := p }
    | none => ok c
  cerLcdDot c1 x.2

/-- Related inputs: the same write, the LCD's related inputs. -/
def RDIW (i : WIn) (j : CerWIn) : Prop := i.1 = j.1 ∧ RDILcd i.2 j.2


/-- Ceres's write does more than set a byte or nothing: its lock off, the
search on row 0 (from the line's start to its first read) or 0xA0 (the
scan's last pair), whose glitches copy rows; its lock on, the search on a
row of 8 or more, the OAM bug. -/
def CerOdd (p : ppu.Ppu) : Prop :=
  (p.core.d.cpu.oam_write_blocked = false ∧
    (p.pace.objs.accessed_oam_row = 0#u8 ∨ p.pace.objs.accessed_oam_row = 160#u8)) ∨
  (p.core.d.cpu.oam_write_blocked = true ∧ p.pace.objs.accessed_oam_row ≠ 255#u8 ∧
    8 ≤ p.pace.objs.accessed_oam_row.val)

/-- Ceres's states of a visible line's scan, its start and its tail. -/
def scanState : ppu.display.state.State → Bool
  | .LineOamWriteLock | .LineLy | .OamScanStart | .OamScanNext | .OamScanObject
  | .Mode3PalettesLock | .Mode3Start => true
  | _ => false

/-- A write the line leaves out: not to OAM (the line takes OAM's writes
alone); a dot after a write still waiting (an M-cycle holds one access);
off the M-cycle's E, which the writes reach the line at
(`mapping-oam-write`); in the dot the LCD's switch changes (another
access); where ceres's write glitches or triggers the OAM bug
(`CerOdd`); in the scan (`scanState`, to its last dot, `161`), where
OAM is the scan's, and between the scan and mode 3 the write lands in a
moment the netlist's settle does not show (`oam-write-as-mode-3-starts`);
or at mode 3's last dot (ceres's `HBlankStart`), where the netlist's write
waits for the mode 3 latch to fall as the next dot's first edge ends (G),
while ceres's lands: the netlist's dot with the write taken is not related
to it yet (OAM's latches, which take the Ys there, would differ). -/
def WriteK (n : NetW) (c : CerFull) (i : WIn) (w : OamWr) : Prop :=
  ¬ (65024 ≤ w.1.val ∧ w.1.val < 65184) ∨ n.pend ≠ none ∨ n.l.blocks.h.val % 8 ≠ 1 ∨
    i.2.1 ≠ n.l.on ∨ CerOdd c.ppu ∨ (c.mh.val ≤ 161 ∧ scanState c.ppu.pace.state = true) ∨
    c.ppu.pace.state = .HBlankStart

/-- The line's known differences with the CPU's OAM writes: the LCD's
line's (on the line as it is, or with its waiting write taken), and the
writes it leaves out (`WriteK`). -/
def KW (n : NetW) (c : CerFull) (i : WIn) (j : CerWIn) : Prop :=
  KLcd n.l c i.2 j.2 ∨ KLcd n.applied c i.2 j.2 ∨ ∃ w, i.1 = some w ∧ WriteK n c i w

/-- The line's relation with the CPU's OAM writes, by phase: the LCD's
line's, the netlist's with no write waiting, or with one waiting in mode
3, where ceres's write was blocked (the netlist's, held as E and F end,
is held as G ends too, and the next dot drops it). -/
def RW (k : Phase) (n : NetW) (c : CerFull) : Prop :=
  RLcd k n.l c ∧ (n.pend = none ∨ k = .mode3)


/-! ### A write on both sides -/

/-- What the netlist's write leaves of its line: all but OAM's X and Y. -/
theorem netWriteB_fields (b : NetLine) (w : OamWr) :
    (netWriteB b w).side = b.side ∧ (netWriteB b w).h = b.h ∧ (netWriteB b w).pipe = b.pipe ∧
      (netWriteB b w).odd = b.odd ∧ (netWriteB b w).line = b.line := by
  unfold netWriteB setY setX
  split_ifs <;> exact ⟨rfl, rfl, rfl, rfl, rfl⟩

/-- An `if` on a condition that holds. -/
theorem ite_t {α} {c : Prop} [Decidable c] {a b : α} (h : c) : (if c then a else b) = a := by
  simp [h]

/-- An `if` on a condition that does not hold. -/
theorem ite_f {α} {c : Prop} [Decidable c] {a b : α} (h : ¬ c) : (if c then a else b) = b := by
  simp [h]

/-- A list's `!` index after a set. -/
theorem getElem!_set {l : List U8} {i j : Nat} {v : U8} (hi : i < l.length) :
    (l.set i v)[j]! = if j = i then v else l[j]! := by
  by_cases h : j = i
  · subst h; simp [List.getElem!_eq_getElem?_getD, List.getElem?_set_self hi]
  · simp [h, List.getElem!_eq_getElem?_getD]

/-- OAM's Xs after the netlist's write. -/
theorem netWriteB_x (b : NetLine) (w : OamWr) (hhi : w.1.val - 65024 < 160) (j : Nat) :
    (netWriteB b w).oamX.val[j]! =
      if (w.1.val - 65024) % 4 = 1 ∧ j = (w.1.val - 65024) / 4 then w.2 else b.oamX.val[j]! := by
  unfold netWriteB setY setX
  by_cases h0 : (w.1.val - 65024) % 4 = 0
  · rw [ite_t h0, ite_f (by omega)]
  · by_cases h1 : (w.1.val - 65024) % 4 = 1
    · rw [ite_f h0, ite_t h1, Array.from_val, getElem!_set (by simp; omega)]
      by_cases e : j = (w.1.val - 65024) / 4
      · rw [ite_t e, ite_t ⟨h1, e⟩]
      · rw [ite_f e, ite_f (fun h => e h.2)]
    · rw [ite_f h0, ite_f h1, ite_f (fun h : _ ∧ _ => h1 h.1)]

/-- OAM's Ys after the netlist's write. -/
theorem netWriteB_y (b : NetLine) (w : OamWr) (hhi : w.1.val - 65024 < 160) (j : Nat) :
    (netWriteB b w).oamY.val[j]! =
      if (w.1.val - 65024) % 4 = 0 ∧ j = (w.1.val - 65024) / 4 then w.2 else b.oamY.val[j]! := by
  unfold netWriteB setY setX
  by_cases h0 : (w.1.val - 65024) % 4 = 0
  · rw [ite_t h0, Array.from_val, getElem!_set (by simp; omega)]
    by_cases e : j = (w.1.val - 65024) / 4
    · rw [ite_t e, ite_t ⟨h0, e⟩]
    · rw [ite_f e, ite_f (fun h => e h.2)]
  · by_cases h1 : (w.1.val - 65024) % 4 = 1
    · rw [ite_f h0, ite_t h1, ite_f (fun h : _ ∧ _ => h0 h.1)]
    · rw [ite_f h0, ite_f h1, ite_f (fun h : _ ∧ _ => h0 h.1)]

open ceres_core.oam_write in
/-- The same write on both sides keeps OAM's X and Y the netlist's line
holds ceres's. -/
theorem oamXY_write {p : ppu.Ppu} {b : NetLine} {w : OamWr} (h : OamXY p b.oamX b.oamY)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184) :
    OamXY (setOam p (w.1.val - 65024) w.2) (netWriteB b w).oamX (netWriteB b w).oamY := by
  have hk : w.1.val - 65024 < 160 := by omega
  have hb : ∀ j : Nat, j < 160 → (BitVec.ofNat 8 j).toNat = j := fun j hj => by
    rw [BitVec.toNat_ofNat]; exact Nat.mod_eq_of_lt (by omega)
  constructor
  · intro j hj
    rw [oam_byte_set hk, netWriteB_x b w hk]
    show (if (BitVec.ofNat 8 (4 * j + 1)).toNat % 160 = _ then _ else _) = _
    rw [hb _ (by omega), Nat.mod_eq_of_lt (by omega)]
    by_cases e : 4 * j + 1 = w.1.val - 65024
    · rw [ite_t e, ite_t ⟨by omega, by omega⟩]
    · rw [ite_f e, ite_f (by omega)]; exact h.1 j hj
  · intro j hj
    rw [oam_byte_set hk, netWriteB_y b w hk]
    show (if (BitVec.ofNat 8 (4 * j)).toNat % 160 = _ then _ else _) = _
    rw [hb _ (by omega), Nat.mod_eq_of_lt (by omega)]
    by_cases e : 4 * j = w.1.val - 65024
    · rw [ite_t e, ite_t ⟨by omega, by omega⟩]
    · rw [ite_f e, ite_f (by omega)]; exact h.2 j hj

open ceres_core.oam_write in
/-- Ceres's PPU after a write: what the line reads of it but OAM, kept. -/
theorem setOam_line (p : ppu.Ppu) (k : Nat) (v : U8) :
    ppu.display.glue.scan.line_of (setOam p k v) = ppu.display.glue.scan.line_of p ∧
      ceres_core.glue.lineClock (setOam p k v) = ceres_core.glue.lineClock p ∧
      ppu.display.glue.lcd.first_dot_of (setOam p k v) = ppu.display.glue.lcd.first_dot_of p := by
  refine ⟨?_, rfl, rfl⟩
  unfold ppu.display.glue.scan.line_of
  simp [setOam, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]

open ceres_core.oam_write in
/-- The same write on both sides, where ceres's sets the byte alone, keeps
the line's relation where writes get through: the LCD off's, line 0's,
HBlank's and VBlank's. -/
-- @assumes glue-memories-through-hooks
theorem rlcd_write (kW : KaniWriteKeeps) {k : Phase} {l : NetLcdLine} {c : CerFull} {w : OamWr}
    (hk : k = .off ∨ k = .first ∨ k = .hblank ∨ k = .vblank) (hr : RLcd k l c)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184)
    (hw : ppu.oam_bug.Ppu.cpu_write_oam_area c.ppu w.1 w.2 false =
      ok (setOam c.ppu (w.1.val - 65024) w.2)) :
    RLcd k (netWrite l w) { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } := by
  obtain ⟨hs, hh, hp, ho, hl⟩ := netWriteB_fields l.blocks w
  obtain ⟨eL, eC, eD⟩ := setOam_line c.ppu (w.1.val - 65024) w.2
  rcases hk with rfl | rfl | rfl | rfl
  · obtain ⟨hon, ⟨h1, h2, h3, h4⟩, hat, hline, hxy⟩ := hr
    have hk' := (write_keeps_of kW hlo hhi hw (Or.inr (Or.inr (Or.inl hat)))).2.2.1
    have hoff : OffN (netWriteB l.blocks w) := by
      unfold OffN; rw [hs, hp, hl, hh]; exact ⟨h1, h2, h3, h4⟩
    have hline' : ppu.display.glue.scan.line_of (setOam c.ppu (w.1.val - 65024) w.2) =
        ok (netWriteB l.blocks w).line := by rw [eL, hl]; exact hline
    have hon' : (netWrite l w).on = false := by rw [netWrite_on]; exact hon
    simp only [RLcd, hon', netWrite_blocks]
    exact ⟨trivial, hoff, by rw [hk']; exact hat, hline', oamXY_write hxy hlo hhi⟩
  · obtain ⟨hon, ⟨f1, f2, f3, ⟨hp0, hpv, hfs, hfp⟩, f5⟩, ⟨c1, hat, hdot, hline, hxy⟩⟩ := hr
    have hk' := (write_keeps_of kW hlo hhi hw (Or.inr (Or.inr (Or.inr hat)))).2.2.2
    have hfn : FirstN (netWriteB l.blocks w) := by
      unfold FirstN; rw [hs, hh, hp, hl]; exact ⟨f1, f2, f3, ⟨hp0, hpv, hfs, hfp⟩, f5⟩
    have hfc : FirstC (netWriteB l.blocks w) { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } := by
      unfold FirstC
      rw [hh, hl]
      exact ⟨c1, by rw [hk']; exact hat, by rw [eD]; exact hdot, by rw [eL]; exact hline,
        oamXY_write hxy hlo hhi⟩
    have hon' : (netWrite l w).on = true := by rw [netWrite_on]; exact hon
    simp only [RLcd, hon', netWrite_blocks]
    exact ⟨trivial, hfn, hfc⟩
  · obtain ⟨hon, hrest, hidle, ⟨c1, hat, hclk, hly, hL, hxy, hsc⟩⟩ := hr
    have hk' := (write_keeps_of kW hlo hhi hw (Or.inl hat)).1
    have hio : idleOf (netWriteB l.blocks w) = idleOf l.blocks := by
      simp only [idleOf, hs, hh, hp, hl]
    have hon' : (netWrite l w).on = true := by rw [netWrite_on]; exact hon
    simp only [RLcd, hon', netWrite_blocks]
    refine ⟨trivial, by rw [hio]; exact hrest, by rw [hio]; exact hidle, ?_⟩
    unfold HBlankG
    rw [hh, hl, hs]
    exact ⟨c1, by rw [hk']; exact hat, by rw [eC]; exact hclk, hly, by rw [eL]; exact hL,
      oamXY_write hxy hlo hhi, hsc⟩
  · obtain ⟨hon, hrest, hidle, ⟨c1, hat, hclk, hL, hxy, hsc⟩⟩ := hr
    have hio : idleOf (netWriteB l.blocks w) = idleOf l.blocks := by
      simp only [idleOf, hs, hh, hp, hl]
    have hat' : ppu.display.glue.vblank.vblank_at (setOam c.ppu (w.1.val - 65024) w.2) = ok true ∨
        (l.blocks.line.ly.val = 153 ∧ 899 ≤ l.blocks.h.val ∧
          ppu.display.glue.hblank.hblank_at (setOam c.ppu (w.1.val - 65024) w.2) = ok true) := by
      rcases hat with e | ⟨e1, e2, e⟩
      · exact Or.inl (by rw [(write_keeps_of kW hlo hhi hw (Or.inr (Or.inl e))).2.1]; exact e)
      · exact Or.inr ⟨e1, e2, by rw [(write_keeps_of kW hlo hhi hw (Or.inl e)).1]; exact e⟩
    have hon' : (netWrite l w).on = true := by rw [netWrite_on]; exact hon
    simp only [RLcd, hon', netWrite_blocks]
    refine ⟨trivial, by rw [hio]; exact hrest, by rw [hio]; exact hidle, ?_⟩
    unfold VBlankG
    rw [hh, hl, hs]
    exact ⟨c1, hat', by rw [eC]; exact hclk, by rw [eL]; exact hL, oamXY_write hxy hlo hhi, hsc⟩


/-! ### Ceres's lock -/

/-- In the frame the glue takes, OAM's locks are as the state has them. -/
theorem frame_locks {p : ppu.Ppu} (h : ppu.display.glue.scan.frame_ok p = ok true) :
    ppu.display.glue.oam_locks_at p = ok true := by
  unfold ppu.display.glue.scan.frame_ok at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b5, hb5, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  rw [hb5, h.2]


/-! ### The netlist's free bits -/

/-- Where the line's dot goes through, so do its free bits, the first after
the dot's first edge. -/
theorem lineFrees_of_lineDot {n : NetLine} {i : LineIn} {r} (h : lineDot n i = ok r) :
    ∃ n1 e1 p1 f2, ppu.display.objects.relation.net_edge n.side n.h n.line (ysOf n).1 = ok n1 ∧
      ceres_core.rest.outInputs n1.scan n.h i.2.1.1 = ok e1 ∧
      ceres_netlist.render_edge.NetPipeline.edge n.pipe e1 = ok p1 ∧
      lineFrees n i = ok (oamFree n1.scan p1, f2) := by
  unfold lineDot at h
  obtain ⟨n1, hn1, h⟩ := bind_eq_ok h
  obtain ⟨e1, he1, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨s1, -, h⟩ := bind_eq_ok h
  obtain ⟨x1, hx1, h⟩ := bind_eq_ok h
  obtain ⟨r1, hr1, h⟩ := bind_eq_ok h
  obtain ⟨a, ha, h⟩ := bind_eq_ok h
  obtain ⟨n2, hn2, h⟩ := bind_eq_ok h
  obtain ⟨e2, he2, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, -⟩ := bind_eq_ok h
  refine ⟨n1, e1, p1, oamFree n2.scan p2, hn1, he1, hp1, ?_⟩
  unfold lineFrees
  simp only [hn1, he1, hp1, hx1, hr1, ha, hn2, he2, hp2, bind_ok]


/-- An ended scan is not scanning (BESU low). -/
theorem ended_not_scanning {s : ceres_netlist.oam_scan.NetScan} (h : ppu.display.objects.relation.scan_ended s = ok true) :
    s.scanning = false := by
  unfold ppu.display.objects.relation.scan_ended at h
  simp_all

/-- In HBlank or VBlank (the scan ended, the pipeline at rest or just
stopped), OAM is free as the line's dot's first edge ends. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem idle_first_free (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) {n : NetLine} {i : LineIn} {r}
    (he : ppu.display.objects.relation.scan_ended n.side.scan = ok true)
    (hodd : n.h.val % 2 = 1) (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 903)
    (hp : ceres_core.rest.HRest n.pipe) (hd : lineDot n i = ok r) :
    ∃ f2, lineFrees n i = ok (true, f2) := by
  obtain ⟨n1, e1, p1, f2, hn1, he1, hp1, hf⟩ := lineFrees_of_lineDot hd
  have hlo8 : -8 ≤ n.h.val := by rcases hlo with h1 | h1 <;> omega
  obtain ⟨s1, e, hs1, hend1, hoi, hie, hce⟩ := ceres_core.rest.ended_edge (line := n.line) kE (ysOf n).1 he hlo
    (by omega) i.2.1.1
  obtain ⟨nol, i2, hn1', -⟩ := net_edge_idle (y := (ysOf n).1) (ended_ceno he) ⟨by omega, by omega⟩
    hs1 (ended_ceno hend1)
  rw [hn1] at hn1'
  obtain rfl := Result.ok_injective hn1'
  rw [he1] at hoi
  obtain rfl := Result.ok_injective hoi
  obtain ⟨q1, hq1, hq⟩ := hrest_first_edge kEnd kH hp (hce hodd) hie
  rw [hp1] at hq1
  obtain rfl := Result.ok_injective hq1
  refine ⟨f2, ?_⟩
  rw [hf]
  simp [oamFree, ended_not_scanning hend1, hq]

end ceres_core.sketch.dmg.line
