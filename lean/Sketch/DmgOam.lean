import Sketch.DmgLatched
import Ceres.Bisim.OamWrite
open Aeneas Aeneas.Std Result

/-!
# The CPU's OAM writes in the line

The CPU's write to OAM (below FEA0, no OAM DMA) reaches the line in the dot
that starts at the netlist's E (its access at D, `mapping-oam-write`), as
part of the dot's input, the same on both sides. Ceres's OAM is in its
PPU; the netlist's line holds a copy of OAM (`NetLine`'s `oamX`, `oamY`,
which the scan and the store read, and `oamT`, `oamA`, its tiles and
attributes, which its dots leave), as ceres's (`OamCopy`), byte by byte
(`netOamByte`, `oamCopy_iff`).

- Ceres's: the write is its own (`Ppu::cpu_write_oam_area`), at the dot's
  start, under its locks as its state has them (`glue::oam_locks_at`).
- The netlist's: the write lands if OAM is free (the scan's BESU and
  render's mode 3 latch XYMU low, `oamFree`) as E, F or G ends: E and F are
  the dot's two edges (`netFrees`), G the next dot's first, where the
  latch falls if the dot ends mode 3 (its stop risen as F ends drops it
  through VOGA at G's rise). Free as one of them ends, the write is taken
  at the dot's start (`netWDot`): nothing reads OAM where it is free.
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


/-- One of the line's copies of OAM's bytes with sprite `k`'s set to `v`. -/
def setAt (a : Std.Array U8 40#usize) (k : Nat) (v : U8) : Std.Array U8 40#usize :=
  .from (a.val.set k v) (by simp)

/-- The line's copy of OAM's bytes `r` of each sprite: Y, X, tile,
attributes. -/
def oamOf (b : NetLine) : Nat → Std.Array U8 40#usize
  | 0 => b.oamY
  | 1 => b.oamX
  | 2 => b.oamT
  | _ => b.oamA

/-- OAM's byte `a` (of its 160) as the netlist's line holds it. -/
def netOamByte (b : NetLine) (a : Nat) : U8 := (oamOf b (a % 4)).val[a / 4]!

/-- The netlist's line with OAM's byte `addr - FE00` set. -/
def netWriteB (b : NetLine) (w : OamWr) : NetLine :=
  if (w.1.val - 65024) % 4 = 0 then { b with oamY := setAt b.oamY ((w.1.val - 65024) / 4) w.2 }
  else if (w.1.val - 65024) % 4 = 1 then
    { b with oamX := setAt b.oamX ((w.1.val - 65024) / 4) w.2 }
  else if (w.1.val - 65024) % 4 = 2 then
    { b with oamT := setAt b.oamT ((w.1.val - 65024) / 4) w.2 }
  else { b with oamA := setAt b.oamA ((w.1.val - 65024) / 4) w.2 }

/-- The line with the LCD's switch, its line written. -/
def netWrite (l : NetLcdLine) (w : OamWr) : NetLcdLine := { l with blocks := netWriteB l.blocks w }

theorem netWrite_blocks (l : NetLcdLine) (w : OamWr) : (netWrite l w).blocks = netWriteB l.blocks w := by
  cases l; simp only [netWrite]

theorem netWrite_on (l : NetLcdLine) (w : OamWr) : (netWrite l w).on = l.on := by
  cases l; simp only [netWrite]

/-- The line's dot inputs with the CPU's OAM write. -/
abbrev WIn := Option OamWr × LcdIn
abbrev CerWIn := Option OamWr × CerLcdIn

/-- The netlist's dot with the CPU's OAM write: where OAM is free as one of
the dot's edges ends (E, F), or as the next dot's first ends (G: where the
dot ends mode 3, render's stop risen as F ends, which drops the mode 3 latch
through VOGA at G's rise), the write is taken at the dot's start, and the
dot runs on the line it leaves; elsewhere OAM is held through E to G and
the write is lost. -/
def netWDot (l : NetLcdLine) (x : WIn) : Result (Bool × NetLcdLine) := do
  let r ← netLcdDot l x.2
  match x.1 with
  | none => ok r
  | some w => do
    let f ← netFrees l x.2
    if f.1 || f.2 || r.1 then netLcdDot (netWrite l w) x.2 else ok r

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
alone); off the M-cycle's E, which the writes reach the line at
(`mapping-oam-write`); in the dot the LCD's switch changes (another
access); where ceres's write glitches or triggers the OAM bug
(`CerOdd`); in the scan (`scanState`, to its last dot, `161`), where OAM
is the scan's, and between the scan and mode 3 the write lands in a moment
the netlist's settle does not show (`oam-write-as-mode-3-starts`); at
mode 3's last dot (ceres's `HBlankStart`), where both take the write, the
netlist's mode 3 relation not yet shown kept by it; or on line 0 after
the LCD is turned on once its OAM lock is on (`FirstLineMode3` on), where
the netlist's mode 3 latch rises (`158`) in a shape its edges are not
related to OAM by yet. -/
def WriteK (n : NetLcdLine) (c : CerFull) (i : WIn) (w : OamWr) : Prop :=
  ¬ (65024 ≤ w.1.val ∧ w.1.val < 65184) ∨ n.blocks.h.val % 8 ≠ 1 ∨ i.2.1 ≠ n.on ∨
    CerOdd c.ppu ∨ (c.mh.val ≤ 161 ∧ scanState c.ppu.pace.state = true) ∨
    c.ppu.pace.state = .HBlankStart ∨ c.loop.pace.state = .HBlankStart ∨
    c.ppu.pace.state = .FirstLineMode3 ∨ c.ppu.pace.state = .FirstLinePalettesLock ∨
    c.ppu.pace.state = .FirstLineVramLock

/-- The line's known differences with the CPU's OAM writes: the LCD's
line's, on the line as it is or as the write leaves it, and the writes it
leaves out (`WriteK`). -/
def KW (n : NetLcdLine) (c : CerFull) (i : WIn) (j : CerWIn) : Prop :=
  KLcd n c i.2 j.2 ∨ ∃ w, i.1 = some w ∧ (WriteK n c i w ∨
    KLcd (netWrite n w) { c with ppu := ceres_core.oam_write.setOam c.ppu (w.1.val - 65024) w.2 }
      i.2 j.2)


/-! ### A write on both sides -/

/-- What the netlist's write leaves of its line: all but its copy of OAM. -/
theorem netWriteB_fields (b : NetLine) (w : OamWr) :
    (netWriteB b w).side = b.side ∧ (netWriteB b w).h = b.h ∧ (netWriteB b w).pipe = b.pipe ∧
      (netWriteB b w).odd = b.odd ∧ (netWriteB b w).line = b.line := by
  unfold netWriteB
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

/-- One of the line's copies after a set. -/
theorem setAt_get {a : Std.Array U8 40#usize} {k j : Nat} {v : U8} (hk : k < 40) :
    (setAt a k v).val[j]! = if j = k then v else a.val[j]! := by
  unfold setAt
  rw [Array.from_val, getElem!_set (by simp; omega)]

/-- OAM's byte after the netlist's write: the byte written if it is the
one, else as it was. -/
theorem netOamByte_write (b : NetLine) (w : OamWr) (hhi : w.1.val - 65024 < 160) (a : Nat) :
    netOamByte (netWriteB b w) a = if a = w.1.val - 65024 then w.2 else netOamByte b a := by
  generalize ho : w.1.val - 65024 = o at hhi
  have hk : o / 4 < 40 := by omega
  have key : a = o ↔ (a % 4 = o % 4 ∧ a / 4 = o / 4) := by omega
  unfold netOamByte netWriteB
  rw [ho]
  rcases (by omega : o % 4 = 0 ∨ o % 4 = 1 ∨ o % 4 = 2 ∨ o % 4 = 3) with h | h | h | h <;>
  rcases (by omega : a % 4 = 0 ∨ a % 4 = 1 ∨ a % 4 = 2 ∨ a % 4 = 3) with g | g | g | g <;>
  simp only [h, g, oamOf, setAt_get hk, key, ↓reduceIte] <;>
  simp [setAt_get hk]

/-- The whole of OAM as the netlist's line holds it, byte by byte. -/
theorem oamCopy_iff {p : ppu.Ppu} {n : NetLine} :
    OamCopy p n ↔
      (∀ a, a < 160 → ppu.display.glue.oam_byte p ⟨BitVec.ofNat 8 a⟩ = ok (netOamByte n a)) ∧
      ppu.display.glue.cpu_registers_of p = ok n.regs := by
  constructor
  · rintro ⟨⟨hx, hy⟩, hta, hreg⟩
    refine ⟨fun a ha => ?_, hreg⟩
    have e : 4 * (a / 4) + a % 4 = a := by omega
    have hk : a / 4 < 40 := by omega
    unfold netOamByte
    rcases (by omega : a % 4 = 0 ∨ a % 4 = 1 ∨ a % 4 = 2 ∨ a % 4 = 3) with g | g | g | g <;>
      rw [g] at e ⊢ <;> simp only [oamOf]
    · have := hy _ hk; simp only [Nat.add_zero] at e; rwa [e] at this
    · have := hx _ hk; rwa [e] at this
    · have := (hta _ hk).1; rwa [e] at this
    · have := (hta _ hk).2; rwa [e] at this
  · rintro ⟨h, hreg⟩
    refine ⟨⟨fun k hk => ?_, fun k hk => ?_⟩, fun k hk => ⟨?_, ?_⟩, hreg⟩
    · have := h (4 * k + 1) (by omega)
      simpa [netOamByte, oamOf, show (4 * k + 1) % 4 = 1 by omega,
        show (4 * k + 1) / 4 = k by omega] using this
    · have := h (4 * k) (by omega)
      simpa [netOamByte, oamOf, show (4 * k) % 4 = 0 by omega,
        show (4 * k) / 4 = k by omega] using this
    · have := h (4 * k + 2) (by omega)
      simpa [netOamByte, oamOf, show (4 * k + 2) % 4 = 2 by omega,
        show (4 * k + 2) / 4 = k by omega] using this
    · have := h (4 * k + 3) (by omega)
      simpa [netOamByte, oamOf, show (4 * k + 3) % 4 = 3 by omega,
        show (4 * k + 3) / 4 = k by omega] using this

open ceres_core.oam_write in
/-- The same write on both sides keeps the copy of OAM the netlist's line
holds ceres's. -/
theorem oamCopy_write {p : ppu.Ppu} {b : NetLine} {w : OamWr} (h : OamCopy p b)
    (hlo : 65024 ≤ w.1.val) (hhi : w.1.val < 65184) :
    OamCopy (setOam p (w.1.val - 65024) w.2) (netWriteB b w) := by
  have hk : w.1.val - 65024 < 160 := by omega
  rw [oamCopy_iff] at h ⊢
  refine ⟨fun a ha => ?_, ?_⟩
  swap
  · have hg : ppu.display.glue.cpu_registers_of (setOam p (w.1.val - 65024) w.2) =
        ppu.display.glue.cpu_registers_of p := by
      simp only [ppu.display.glue.cpu_registers_of,
        ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok]
      rfl
    have hr : (netWriteB b w).regs = b.regs := by
      unfold netWriteB
      split_ifs <;> rfl
    rw [hr]
    exact hg.trans h.2
  rw [oam_byte_set hk, netOamByte_write b w hk a]
  show (if (BitVec.ofNat 8 a).toNat % 160 = _ then _ else _) = _
  rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt (by omega : a < 2 ^ 8), Nat.mod_eq_of_lt ha]
  by_cases e : a = w.1.val - 65024
  · rw [ite_t e, ite_t e]
  · rw [ite_f e, ite_f e]; exact h.1 a ha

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
    exact ⟨trivial, hoff, by rw [hk']; exact hat, hline', oamCopy_write hxy hlo hhi⟩
  · obtain ⟨hon, ⟨f1, f2, f3, ⟨hp0, hpv, hfs, hfp⟩, f5⟩, ⟨c1, hat, hdot, hline, hxy⟩⟩ := hr
    have hk' := (write_keeps_of kW hlo hhi hw (Or.inr (Or.inr (Or.inr hat)))).2.2.2
    have hfn : FirstN (netWriteB l.blocks w) := by
      unfold FirstN; rw [hs, hh, hp, hl]; exact ⟨f1, f2, f3, ⟨hp0, hpv, hfs, hfp⟩, f5⟩
    have hfc : FirstC (netWriteB l.blocks w) { c with ppu := setOam c.ppu (w.1.val - 65024) w.2 } := by
      unfold FirstC
      rw [hh, hl]
      exact ⟨c1, by rw [hk']; exact hat, by rw [eD]; exact hdot, by rw [eL]; exact hline,
        oamCopy_write hxy hlo hhi⟩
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
      oamCopy_write hxy hlo hhi, hsc⟩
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
    exact ⟨c1, hat', by rw [eC]; exact hclk, by rw [eL]; exact hL, oamCopy_write hxy hlo hhi, hsc⟩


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
      lineFrees n i = ok (oamFree n1.scan p1, f2) ∧ f2 = oamFree r.2.side.scan r.2.pipe := by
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
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  refine ⟨n1, e1, p1, oamFree n2.scan p2, hn1, he1, hp1, ?_, ?_⟩
  · unfold lineFrees
    simp only [hn1, he1, hp1, hx1, hr1, ha, hn2, he2, hp2, bind_ok]
  · rw [← Result.ok_injective h]
    unfold endLine
    split <;> rfl


/-- `lineFrees_of_lineDot` of the dot with OAM's latches settled, the scan
not running: the free bits read the scan and mode 3's latch, which the
latches leave. -/
theorem lineFrees_of_lineDotDL {n : NetLine} {i : LineIn} {r} (hb : n.h.val ≤ 9000)
    (hs : NotScanning n) (h : lineDotDL n i false = ok r) :
    ∃ n1 e1 p1 f2, ppu.display.objects.relation.net_edge n.side n.h n.line (ysOf n).1 = ok n1 ∧
      ceres_core.rest.outInputs n1.scan n.h i.2.1.1 = ok e1 ∧
      ceres_netlist.render_edge.NetPipeline.edge n.pipe e1 = ok p1 ∧
      lineFrees n i = ok (oamFree n1.scan p1, f2) ∧ f2 = oamFree r.2.side.scan r.2.pipe := by
  obtain ⟨hs0, hs2⟩ := hs
  have hh10 : n.h.val ≤ 10000 := by omega
  unfold lineDotDL at h
  obtain ⟨n1, hn1, h⟩ := bind_eq_ok h
  obtain ⟨e1, he1, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨s1, -, h⟩ := bind_eq_ok h
  obtain ⟨x1, hx1, h⟩ := bind_eq_ok h
  obtain ⟨r1, hr1, h⟩ := bind_eq_ok h
  obtain ⟨q1, hq1, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨a, ha, h⟩ := bind_eq_ok h
  obtain ⟨n2, hn2, h⟩ := bind_eq_ok h
  obtain ⟨e2, he2, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨q2, hq2, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  have hd1 := hs2 n.side.latches false n1 hn1
  have hn1c : n1.scan.ceno = false := ended_ceno hd1.1
  obtain ⟨q1', hq1', hq1P⟩ := line_latches_ok n1 r1.2 n.side.latches n.odd n.reading
    { p1 with xs := r1.1 } n.index n.h hh10 i.2.1.1.addr false i.1.1 (arraysOf n)
  rw [hq1] at hq1'
  cases Result.ok_injective hq1'
  have hn2e : ppu.display.objects.relation.net_edge_dma { n1 with latches := q1.2.1.latches } a
      n.line (ysOf n).2 false = ok n2 := by rw [← hq1P]; exact hn2
  have hn2c : n2.scan.ceno = false := ended_ceno (hd1.2 a _ n2 ha hn2e)
  have hav : a.val = n.h.val + 1 := by
    have := ceres_core.mode3.i32_add_val ha
    simpa using this
  have hq1s : q1.2.1.scan = n1.scan := by rw [hq1P]
  obtain ⟨D, hD, hDs, -, -⟩ := net_edge_dma_latch (S := q1.2.1) (S' := n1) (y := (ysOf n).2)
    (r := false) (by omega) (by rw [hq1s]; exact hn1c) hq1s.symm (by rw [hq1P]) (by rw [hq1P])
    hn2 hn2c
  rw [net_edge_dma_off _ _ _ _ (by omega)] at hn1 hD
  rw [store_edge_dma_off _ _ _ _ _ _ (by omega)] at hr1
  obtain ⟨q2', hq2', hq2P⟩ := line_latches_ok n2 _ _ _ _ _ _ a (by omega) i.2.1.2.addr false
    i.1.2 (arraysOf n)
  rw [hq2] at hq2'
  cases Result.ok_injective hq2'
  refine ⟨n1, e1, p1, oamFree n2.scan p2, hn1, he1, hp1, ?_, ?_⟩
  · unfold lineFrees
    simp only [hn1, he1, hp1, hx1, hr1, ha, hD, hDs, he2, hp2, bind_ok]
  · rw [← Result.ok_injective h]
    have hq2s : q2.2.1.scan = n2.scan := by rw [hq2P]
    unfold endLine
    split <;> simp [oamFree, hq2s]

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
  rw [hf.1]
  simp [oamFree, ended_not_scanning hend1, hq]


/-- In mode 3, related and not yet drawn, where the guard lets the dot's
edges through, OAM stays mode 3's as both of the line's dot's edges end:
its mode 3 latch set past the first (`mode3_dot`), and the pair related
again past the second; and the dot does not end mode 3, so OAM is held as
the next dot's first edge ends too. -/
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
-- @assumes scan-outputs
theorem mode3_frees (kani : ceres_core.mode3.KaniMode3Dot) (kR : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) {n : NetLine} {l : ppu.display.background.relation.Mode3Loop} {i : LineIn}
    {j : ceres_core.mode3.CerIn} {r}
    (hr : ceres_core.mode3.Related n.pipe l) (hs : ceres_core.rest.ScanIdle (fedOf n).2)
    (hcut : n.h.val ≤ 901) (hk : ¬ ceres_core.mode3.FedK (fedOf n) l (fedIn n i) j)
    (hnd : ppu.display.background.relation.drawn l.pace = ok false) (hd : lineDot n i = ok r) :
    lineFrees n i = ok (false, false) ∧ r.1 = false := by
  obtain ⟨g, hrg⟩ := hr
  obtain ⟨n1, e1, p1, f2, hn1, he1, hp1, hf, hf2⟩ := lineFrees_of_lineDot hd
  obtain ⟨he, hodd, hlo, hhi⟩ := hs
  simp only [fedOf] at he hodd hlo hhi
  obtain ⟨s1, e, hs1, hend1, hoi, -, -⟩ :=
    ceres_core.rest.ended_edge (line := n.line) kE (ysOf n).1 he (Or.inl hlo) (by omega) i.2.1.1
  obtain ⟨nol, i2, hn1', -⟩ := net_edge_idle (y := (ysOf n).1) (ended_ceno he)
    ⟨by omega, by omega⟩ hs1 (ended_ceno hend1)
  rw [hn1] at hn1'
  obtain rfl := Result.ok_injective hn1'
  rw [he1] at hoi
  obtain rfl := Result.ok_injective hoi
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := n.h) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨s2, e2, hs2, he2, ho2, -, -⟩ := ceres_core.rest.ended_edge (line := n.line) (h := a) kE
    (ysOf n).2 hend1 (Or.inl (by simp at hav; omega)) (by simp at hav; omega) i.2.1.2
  obtain ⟨b, hb, -⟩ := ceres_core.scan.i32_add (x := n.h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hfe : ceres_core.mode3.fedEdges (fedOf n).2 (fedIn n i) = ok ((e1, e2), (s2, b)) := by
    simp [ceres_core.mode3.fedEdges, fedOf, fedIn, hs1, he1, ha, hs2, ho2, hb]
  obtain ⟨l', net', k⟩ := kani l n.pipe g i.2.2 j.2 e1 e2 hrg
  obtain ⟨gb, hgb⟩ := ceres_core.mode3.guard_ok k
  cases gb with
  | false => exact absurd ⟨(e1, e2), (s2, b), hfe, hgb⟩ hk
  | true =>
    obtain ⟨t1, t2, net2, d, l2, hn, hc, hcase, m1, hm1, hm1v⟩ :=
      ceres_core.mode3.mode3_dot kani (reads := j.2) hrg hgb
    rw [hp1] at hm1
    obtain rfl := Result.ok_injective hm1
    have hd0 : d = false := by
      unfold ceres_core.mode3.cerDot at hc
      rw [hnd] at hc
      simp only [bind_ok, Bool.false_eq_true, ↓reduceIte] at hc
      obtain ⟨_, -, hc⟩ := bind_eq_ok hc
      exact (Prod.mk.inj (Result.ok_injective hc)).1.symm
    subst hd0
    obtain ⟨-, -, ht2, g', hr2⟩ := hcase.resolve_left (fun h => by simp at h)
    have hnf : ceres_core.mode3.netFed (fedOf n) (fedIn n i) =
        ok ((t1, t2), (net2, ((fedOf n).2.1, (s2, b)))) := by
      unfold ceres_core.mode3.netFed
      rw [hfe]
      simp only [bind_ok, ceres_core.mode3.netStep, fedOf]
      show (do
        let (o, p') ← ceres_core.mode3.netDot n.pipe e1 e2
        ok (o, p', n.line, (s2, b))) = _
      rw [hn]
      simp
    obtain ⟨e', q1, side', odd', -, -, hd', hsc, -⟩ := lineDot_fed kE he hlo (by omega) hnf
    rw [hd] at hd'
    obtain rfl := Result.ok_injective hd'
    refine ⟨?_, by simp [ht2]⟩
    rw [hf, hf2]
    simp [oamFree, hm1v, ceres_core.mode3.related_mode3 kR hr2]


/-- On line 0 after the LCD is turned on, the scan never runs. -/
theorem first_side_scanning {s : ppu.display.objects.relation.NetSide} {h : I32}
    (hs : ppu.display.objects.relation.first_side_at s h = ok true) : s.scan.scanning = false := by
  unfold ppu.display.objects.relation.first_side_at at hs
  obtain ⟨fs, hfs, hs⟩ := bind_eq_ok hs
  obtain ⟨b, hb, hs⟩ := bind_eq_ok hs
  have hfs0 : fs.scanning = false := by
    unfold ppu.display.objects.relation.first_scan at hfs
    obtain ⟨_, -, hfs⟩ := bind_eq_ok hfs
    split at hfs <;> cases Result.ok_injective hfs <;> rfl
  obtain ⟨b1, -, hs⟩ := bind_eq_ok hs
  have hbt : b = true := by
    simp only [Result.ok.injEq, Bool.and_eq_true] at hs
    exact hs.1.1
  subst hbt
  unfold ceres_netlist.oam_scan.NetScan.Insts.CoreCmpPartialEqNetScan.eq at hb
  by_cases e : s.scan.scanning = fs.scanning
  · rw [e, hfs0]
  · split at hb <;> (try split at hb) <;> simp_all


/-- On line 0 after the LCD is turned on, up to `157`, mode 3 is off. -/
theorem first_pipe_low {p : ceres_netlist.render_edge.NetPipeline} {h : I32}
    (hp : ppu.display.background.relation.rest.first_pipe_at p h = ok true) (h1 : 1 ≤ h.val)
    (h2 : h.val ≤ 157) : p.mode3 = false := by
  unfold ppu.display.background.relation.rest.first_pipe_at at hp
  have c1 : ¬ (h ≤ 0#i32) := by scalar_tac
  have c2 : h ≤ 157#i32 := by scalar_tac
  simp only [c1, c2, ↓reduceIte] at hp
  obtain ⟨b, hb, hp⟩ := bind_eq_ok hp
  have hbt : b = true := by
    repeat (obtain ⟨_, -, hp⟩ := bind_eq_ok hp)
    simp only [Result.ok.injEq, Bool.and_eq_true] at hp
    tauto
  subst hbt
  unfold ppu.display.background.relation.rest.out_of_mode3 at hb
  simp_all


/-- On line 0 after the LCD is turned on, up to its dot at `153`, OAM is
free as the line's dot's first edge ends: no scan, mode 3 off. -/
-- @assumes pipeline-first-line
theorem first_first_free (kE : ceres_core.rest.KaniFirstEdge) {n : NetLine} {i : LineIn}
    (hf : FirstN n) (h153 : n.h.val ≤ 153) :
    ∃ r f2, lineDot n i = ok r ∧ lineFrees n i = ok (true, f2) := by
  obtain ⟨n', hd, -⟩ := first_dot_line kE (i := i) hf (by omega)
  obtain ⟨n1, e1, p1, f2, hn1, he1, hp1, hfr, -⟩ := lineFrees_of_lineDot hd
  obtain ⟨hlo, -, hodd, ⟨hp, hpv, hs, hpa⟩, -⟩ := hf
  obtain ⟨h1, m1, e, q1, x, r, hh1, hm1, he, hq1, -, -, -, hfs1, hfp1, -⟩ :=
    ceres_core.rest.first_line_edge kE (o := n.odd) (line := n.line) n.oamX (ysOf n).1 i.2.1.1
      (by omega) (by omega) hs hpa
  have hv1 : h1.val = n.h.val := by
    have := ceres_core.mode3.i32_add_val hh1; simp at this; omega
  have e1' : h1 = n.h := IScalar.eq_of_val_eq hv1
  subst e1'
  rw [hn1] at hm1
  obtain rfl := Result.ok_injective hm1
  rw [he1] at he
  obtain rfl := Result.ok_injective he
  rw [hp1] at hq1
  obtain rfl := Result.ok_injective hq1
  have hm : p1.mode3 = false := first_pipe_low (p := { p1 with xs := r.1 }) hfp1 (by omega) (by omega)
  refine ⟨_, f2, hd, ?_⟩
  rw [hfr]
  simp [oamFree, first_side_scanning hfs1, hm]


/-- The states where ceres's OAM write lock is off, whatever the search's
index (`glue::oam_locks_of`). -/
def writeFree : ppu.display.state.State → Bool
  | .LcdOn | .FirstLine | .FirstLineOamLock | .LineOamWriteLock | .LineLy | .OamScanStart
  | .HBlankStart | .HBlankHdma | .HBlankPalettesUnlock | .LineEnd | .NextLine | .Mode3Abort
  | .LongLineEnd | .AbortedLineStart | .VBlankLine | .VBlankLy | .VBlankLyCompare
  | .VBlankLineRest | .VBlankLineEnd | .Line153 | .Line153Ly | .Line153LyZero | .Line153Compare
  | .Line153CompareZero | .Line153LycGlitch | .FrameEnd => true
  | _ => false

/-- The states where it is on: mode 3's, and line 0's from its OAM lock. -/
def writeHeld : ppu.display.state.State → Bool
  | .FirstLineMode3 | .FirstLinePalettesLock | .FirstLineVramLock | .Mode3PalettesLock
  | .Mode3Start | .Mode3 | .Mode3WindowDelay | .Mode3ObjectWait | .Mode3ObjectFetch
  | .Mode3ObjectAttributes | .Mode3ObjectLow | .Mode3ObjectHigh | .Mode3Pixel => true
  | _ => false

/-- Ceres's OAM write lock, where its locks are as its state has them. -/
theorem write_lock {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true) :
    (writeFree p.pace.state = true → p.core.d.cpu.oam_write_blocked = false) ∧
      (writeHeld p.pace.state = true → p.core.d.cpu.oam_write_blocked = true) := by
  unfold ppu.display.glue.oam_locks_at at hl
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hl
  obtain ⟨⟨r, w⟩, hrw, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hl
  have hw : p.core.d.cpu.oam_write_blocked = w := hl.1.1.1.1.2
  unfold ppu.display.glue.oam_locks_of at hrw
  rw [hw]
  clear hl hw
  cases hs : p.pace.state <;> rw [hs] at hrw <;> simp only [Result.ok.injEq, Prod.mk.injEq] at hrw <;>
    simp [writeFree, writeHeld, ← hrw.2]


/-- In mode 3's frame, OAM's locks are as the state has them. -/
theorem in_frame_locks {p : ppu.Ppu} (h : ppu.display.glue.in_frame p = ok true) :
    ppu.display.glue.oam_locks_at p = ok true := by
  unfold ppu.display.glue.in_frame at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b6, hb6, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  rw [hb6, h.2]

/-- In HBlank's relation, ceres's OAM write lock is off. -/
theorem hblank_unlocked {n : NetLine} {c : CerFull} (hr : RL .hblank n c) :
    c.ppu.core.d.cpu.oam_write_blocked = false := by
  obtain ⟨-, ⟨-, -, -, hhi⟩, ⟨-, hat, hclk, -⟩⟩ := hr
  simp only [idleOf] at hhi
  have hf := hblank_facts hat
  have hl := write_lock (frame_locks (hblank_at_frame hat))
  have h906 : c.ppu.pace.state ≠ .OamScanObject := fun e => by
    have := hf.2.2.1.2 e; omega
  apply hl.1
  rcases hf.2.2.2.2.2.1 with e | e | e | e | e | e | e | e <;> simp_all [writeFree]


/-- In VBlank's relation, at the M-cycle's E, ceres's OAM write lock is
off. -/
theorem vblank_unlocked {n : NetLine} {c : CerFull} (hr : RL .vblank n c)
    (hE : n.h.val % 8 = 1) : c.ppu.core.d.cpu.oam_write_blocked = false := by
  obtain ⟨-, ⟨-, -, hhi, -⟩, ⟨-, hat, -⟩⟩ := hr
  simp only [idleOf] at hhi
  rcases hat with hat | ⟨-, h899, -⟩
  · have hf := vblank_facts hat
    apply (write_lock (frame_locks (vblank_at_frame hat))).1
    rcases hf.2.2.2.2.1 with e | e | e | e | e | e | e | e | e | e | e | e | e | e <;>
      simp_all [writeFree]
  · omega


/-- With the LCD off, ceres's OAM write lock is off. -/
theorem off_unlocked {p : ppu.Ppu} (h : ppu.display.glue.lcd.off_at p = ok true) :
    p.core.d.cpu.oam_write_blocked = false := by
  unfold ppu.display.glue.lcd.off_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨s, b1⟩, hsb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b6, hb6, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hb1 : b1 = true := by tauto
  have hb6t : b6 = true := h.2
  subst hb1 hb6t
  apply (write_lock hb6).1
  cases hs : p.pace.state <;> simp [hs] at hsb
  subst hsb
  rfl


/-- A dot of line 0 after the LCD is turned on is one of its states'. -/
theorem first_dot_state {p : ppu.Ppu} {d : I32}
    (h : ppu.display.glue.lcd.first_dot_of p = ok d) (hd : 0 ≤ d.val) :
    p.pace.state = .FirstLine ∨ p.pace.state = .FirstLineOamLock ∨
      p.pace.state = .FirstLineMode3 ∨ p.pace.state = .FirstLinePalettesLock ∨
      p.pace.state = .FirstLineVramLock := by
  unfold ppu.display.glue.lcd.first_dot_of at h
  obtain ⟨⟨run, most⟩, hrm, h⟩ := bind_eq_ok h
  have h' : (if (decide (run < 0#i32) || decide (p.pace.wait < 1#i32) ||
      decide (p.pace.wait > most)) = true then ok (-1)#i32
      else do let i ← p.pace.wait - 1#i32; run - i) = ok d := h
  clear h
  split at h'
  · cases Result.ok_injective h'; simp at hd
  · rename_i hc
    have hr : ¬ run < 0#i32 := fun e => hc (by simp [e])
    unfold ppu.display.glue.lcd.first_run at hrm
    cases hs : p.pace.state <;> simp only [hs] at hrm <;>
      first
        | (cases Result.ok_injective hrm; simp at hr; done)
        | simp

/-- On line 0 after the LCD is turned on, before its OAM lock, ceres's OAM
write lock is off. -/
theorem first_unlocked {n : NetLine} {c : CerFull} (hn : FirstN n) (hc : FirstC n c)
    (h3 : c.ppu.pace.state ≠ .FirstLineMode3) (h4 : c.ppu.pace.state ≠ .FirstLinePalettesLock)
    (h5 : c.ppu.pace.state ≠ .FirstLineVramLock) : c.ppu.core.d.cpu.oam_write_blocked = false := by
  obtain ⟨hlo, -, -, -, -⟩ := hn
  obtain ⟨-, hat, ⟨d, hd, hdv, -⟩, -, -⟩ := hc
  apply (write_lock (frame_locks (first_at_frame hat))).1
  rcases first_dot_state hd (by omega) with e | e | e | e | e <;> simp_all [writeFree]


/-- In mode 3's relation, short of mode 3's last dot (`HBlankStart`),
ceres's OAM write lock is on. -/
theorem mode3_locked {n : NetLine} {c : CerFull} (hf : M3F n c)
    (hs : c.ppu.pace.state ≠ .HBlankStart) : c.ppu.core.d.cpu.oam_write_blocked = true := by
  obtain ⟨-, hm, -, -, -, hst, hinv, -⟩ := hf
  have hdd : ppu.display.glue.dot_done c.ppu = ok true := by
    by_cases ha : AtStart c.loop.pace.state
    · exact (hst ha).1
    · exact (hinv ha).1
  apply (write_lock (in_frame_locks (dot_done_parts hdd).1)).2
  revert hm hs
  cases c.ppu.pace.state <;> simp [m3State, writeHeld]


/-- In the scan's relation, at the M-cycle's E, ceres is in the scan's
states, to its last dot (`161`): the writes the line leaves out. -/
theorem scan_write_state {n : NetLine} {c : CerFull} (hr : RL .scan n c) (hE : n.h.val % 8 = 1) :
    c.mh.val ≤ 161 ∧ scanState c.ppu.pace.state = true := by
  obtain ⟨hs, -, -, -, -, -, ⟨hp, -⟩, -⟩ := hr
  have hmh : n.h = c.mh := hs.1
  rw [hmh] at hE
  rcases hp with ⟨h7, hb, hclk, -⟩ | ⟨h5, -⟩ | ⟨-, hhi, hsa⟩ | ⟨-, hhi, htf⟩ | ⟨h163, -⟩
  · refine ⟨by omega, ?_⟩
    have hf := hblank_facts hb
    have h906 : c.ppu.pace.state ≠ .OamScanObject := fun e => by
      have := hf.2.2.1.2 e; omega
    have hend : ppu.display.glue.hblank.ends_line c.ppu.pace.state ≠ ok true := fun e => by
      have := hf.2.2.2.1 e; omega
    rcases hf.2.2.2.2.2.1 with e | e | e | e | e | e | e | e <;>
      simp_all [scanState, ppu.display.glue.hblank.ends_line]
  · omega
  · refine ⟨by omega, ?_⟩
    rcases scan_glue_state (Or.inl hsa) with e | e | e <;> simp [e, scanState]
  · refine ⟨by omega, ?_⟩
    rcases scan_glue_state (Or.inr (Or.inl htf)) with e | e | e <;> simp [e, scanState]
  · omega


/-! ### The line's steps with the writes -/

/-- Mode 3's start is no M-cycle's E (`163` to `167`). -/
theorem start_not_E {n : NetLine} {c : CerFull} (hr : RL .start n c) : n.h.val % 8 ≠ 1 := by
  obtain ⟨-, ⟨-, h167⟩, ⟨-, -, -, -, -, -, -, -, -, h163, -⟩⟩ := hr
  simp only [fedOf] at h167
  omega

/-- Ceres's dots of line 0 before its OAM lock are at most its dot 77. -/
theorem first_dot_le {p : ppu.Ppu} {d : I32} (h : ppu.display.glue.lcd.first_dot_of p = ok d)
    (hs : p.pace.state = .FirstLine ∨ p.pace.state = .FirstLineOamLock) : d.val ≤ 77 := by
  unfold ppu.display.glue.lcd.first_dot_of at h
  obtain ⟨⟨run, most⟩, hrm, h⟩ := bind_eq_ok h
  have h' : (if (decide (run < 0#i32) || decide (p.pace.wait < 1#i32) ||
      decide (p.pace.wait > most)) = true then ok (-1)#i32
      else do let i ← p.pace.wait - 1#i32; run - i) = ok d := h
  clear h
  have hM : ppu.display.MODE2_LENGTH = 80#i32 := by unfold ppu.display.MODE2_LENGTH; rfl
  unfold ppu.display.glue.lcd.first_run at hrm
  split at h'
  · cases Result.ok_injective h'; simp
  · rename_i hc
    simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, not_lt] at hc
    obtain ⟨i, hi, h'⟩ := bind_eq_ok h'
    have vi := ceres_core.mode3.i32_sub_val hi
    have vd := ceres_core.mode3.i32_sub_val h'
    rcases hs with e | e <;> simp only [e, hM] at hrm
    · cases Result.ok_injective hrm
      simp at vi vd hc
      scalar_tac
    · obtain ⟨a, ha, hrm⟩ := bind_eq_ok hrm
      obtain ⟨b, hb, hrm⟩ := bind_eq_ok hrm
      cases Result.ok_injective hrm
      have va := ceres_core.mode3.i32_sub_val ha
      simp at va vi vd
      scalar_tac

/-- Whether ceres's loop has drawn the line is decided. -/
theorem drawn_ok (p : ppu.display.Pace) : ∃ b, ppu.display.background.relation.drawn p = ok b := by
  unfold ppu.display.background.relation.drawn
  split <;> simp

/-- The LCD's plain line's dot, the LCD on and its bit set, is the line's. -/
theorem netLcdDot_on {l : NetLcdLine} {i : LcdIn} {o l'} (hb : (i.1 && l.on) = true)
    (h : netLcdDotP l i = ok (o, l')) : lineDot l.blocks i.2 = ok (o, l'.blocks) ∧ l'.on = true := by
  unfold netLcdDotP at h
  simp only [hb, ↓reduceIte] at h
  obtain ⟨⟨o1, b1⟩, hd, h⟩ := bind_eq_ok h
  cases Result.ok_injective h
  exact ⟨hd, rfl⟩


/-- The plain dot's step, out of the latched one's known differences. -/
theorem plain_of_steps {k : Phase} {l : NetLcdLine} {c : CerFull} {i : LcdIn} {j : CerLcdIn}
    (hLP : ∀ k, StepsInto netLcdDotP cerLcdDot RDILcd (fun o p => o = p) KLcdP (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    (hr : RLcd k l c) (hij : RDILcd i j) (hK : ¬ KLcd l c i j) :
    ∃ o' lp p c', netLcdDotP l i = ok (o', lp) ∧ cerLcdDot c j = ok (p, c') ∧ o' = p ∧
      ∃ k', RLcd k' lp c' := by
  rcases hLP k l c hr i j hij with h | h
  · exact absurd (Or.inl h) hK
  · exact h

/-- Where the line's scan has ended (HBlank, VBlank, mode 3 and its start),
the LCD's dot with OAM's latches settled is the plain one's but for the
latches, the index lines and the CPU's read: the plain dot's line dot, and
its output. -/
theorem plain_of_latched (kE : ceres_core.rest.KaniScanEnded) {k : Phase}
    (hk : k = .hblank ∨ k = .vblank ∨ k = .mode3 ∨ k = .start)
    {l : NetLcdLine} {c : CerFull} {i : LcdIn} {o o' lp l'} (hr : RLcd k l c)
    (hb : (i.1 && l.on) = true) (hp : netLcdDotP l i = ok (o', lp))
    (hn : netLcdDot l i = ok (o, l')) :
    lineDot l.blocks i.2 = ok (o, lp.blocks) ∧ LatchesIdx lp.blocks l'.blocks := by
  obtain ⟨hd, -⟩ := netLcdDot_on hb hp
  have hrl : RL k l.blocks c := by
    rcases hk with rfl | rfl | rfl | rfl <;> exact hr.2
  obtain ⟨he, hlo, hhi⟩ := rl_ended hk hrl
  rw [← lineDotD_off l.blocks i.2 (by omega)] at hd
  obtain ⟨n'', hn'', hL⟩ := lineDotDL_idle l.blocks i.2 false (by omega)
    (notScanning_ended kE he hlo hhi) hd
  unfold netLcdDot at hn
  simp only [hb, ↓reduceIte] at hn
  obtain ⟨⟨o1, b1⟩, hd1, hn⟩ := bind_eq_ok hn
  cases Result.ok_injective hn
  rw [hd1] at hn''
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hn'')
  rw [lineDotD_off l.blocks i.2 (by omega)] at hd
  exact ⟨hd, hL⟩

/-- The model compared with the DMG-B's, equal. -/
theorem model_eq_dmg {m : Model} (h : Model.Insts.CoreCmpPartialEqModel.eq m .DmgB = ok true) :
    m = .DmgB := by
  cases m <;> simp_all [Model.Insts.CoreCmpPartialEqModel.eq, Model.read_discriminant]

/-- In the glue's frame, the PPU is a DMG-B's. -/
theorem frame_model {p : ppu.Ppu} (h : ppu.display.glue.scan.frame_ok p = ok true) :
    p.core.model = .DmgB := by
  unfold ppu.display.glue.scan.frame_ok at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have : b = true := by tauto
  subst this
  exact model_eq_dmg hb

/-- In mode 3's frame, the PPU is a DMG-B's. -/
theorem in_frame_model {p : ppu.Ppu} (h : ppu.display.glue.in_frame p = ok true) :
    p.core.model = .DmgB := by
  unfold ppu.display.glue.in_frame at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have : b = true := by tauto
  subst this
  exact model_eq_dmg hb

/-- With the LCD off, the PPU is a DMG-B's. -/
theorem off_model {p : ppu.Ppu} (h : ppu.display.glue.lcd.off_at p = ok true) :
    p.core.model = .DmgB := by
  unfold ppu.display.glue.lcd.off_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have : b = true := by tauto
  subst this
  unfold ppu.display.glue.lcd.dmg_frame at hb
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hb
  obtain ⟨b1, hb1, hb⟩ := bind_eq_ok hb
  obtain ⟨_, -, hb⟩ := bind_eq_ok hb
  simp only [Result.ok.injEq, Bool.and_eq_true] at hb
  have : b1 = true := by tauto
  subst this
  exact model_eq_dmg hb1


open ceres_core.oam_write in
/-- A write both take, where writes land: ceres's lock off, OAM free as the
netlist's dot's first edge ends, the same byte set on both sides, then the
LCD's line's step from the written pair. -/
-- @assumes glue-memories-through-hooks
theorem plain_step (kW : KaniWriteKeeps)
    (hL : ∀ k, StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p) KLcd (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    {k : Phase} {l : NetLcdLine} {c : CerFull} {x : OamWr} {i : LcdIn} {j : CerLcdIn} {o l'}
    (hk : k = .off ∨ k = .first ∨ k = .hblank ∨ k = .vblank) (hr : RLcd k l c)
    (hij : RDILcd i j) (hm : c.ppu.core.model = .DmgB)
    (hunl : c.ppu.core.d.cpu.oam_write_blocked = false) (hodd : ¬ CerOdd c.ppu)
    (hlo : 65024 ≤ x.1.val) (hhi : x.1.val < 65184) (hfree : ∃ f2, netFrees l i = ok (true, f2))
    (hn : netLcdDot l i = ok (o, l'))
    (hK2 : ¬ KLcd (netWrite l x) { c with ppu := setOam c.ppu (x.1.val - 65024) x.2 } i j) :
    ∃ o' n' p' c', netWDot l (some x, i) = ok (o', n') ∧ cerWDot c (some x, j) = ok (p', c') ∧
      o' = p' ∧ ∃ k', RLcd k' n' c' := by
  have hr0 : c.ppu.pace.objs.accessed_oam_row ≠ 0#u8 ∧ c.ppu.pace.objs.accessed_oam_row ≠ 160#u8 :=
    ⟨fun e => hodd (Or.inl ⟨hunl, Or.inl e⟩), fun e => hodd (Or.inl ⟨hunl, Or.inr e⟩)⟩
  have hwr := write_plain (v := x.2) hlo hhi hm hunl hr0.1 hr0.2
  have hr1 := rlcd_write kW hk hr hlo hhi hwr
  rcases hL k _ _ hr1 i j hij with h | ⟨o2, l2, p2, c2, hn2, hc2, ho2, hr2⟩
  · exact absurd h hK2
  obtain ⟨f2, hf⟩ := hfree
  refine ⟨o2, l2, p2, c2, ?_, ?_, ho2, hr2⟩
  · simp [netWDot, hn, hf, hn2]
  · simp [cerWDot, hwr, hc2]


/-- Mode 3's relation holds ceres's PPU in mode 3's frame. -/
theorem m3_in_frame {n : NetLine} {c : CerFull} (hf : M3F n c) :
    ppu.display.glue.in_frame c.ppu = ok true := by
  obtain ⟨-, -, -, -, -, hst, hinv, -⟩ := hf
  have hdd : ppu.display.glue.dot_done c.ppu = ok true := by
    by_cases ha : AtStart c.loop.pace.state
    · exact (hst ha).1
    · exact (hinv ha).1
  exact (dot_done_parts hdd).1

open ceres_core.oam_write in
/-- A write both lose, in mode 3 short of its last dot: ceres's lock on,
the search on no row, its write does nothing; the netlist's OAM held as E,
F and G end, its write lost; the LCD's line's step as it is. -/
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
-- @assumes scan-outputs
theorem held_step (kani : ceres_core.mode3.KaniMode3Dot) (kR : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded)
    {l : NetLcdLine} {c : CerFull} {x : OamWr} {i : LcdIn} {j : CerLcdIn} {o l' p c'}
    (hr : RLcd .mode3 l c) (hb1 : c.ppu.pace.state ≠ .HBlankStart)
    (hb2 : c.loop.pace.state ≠ .HBlankStart) (hodd : ¬ CerOdd c.ppu) (hon : i.1 = l.on)
    (hK1 : ¬ KLcd l c i j) {o' lp} (hp : netLcdDotP l i = ok (o', lp))
    (hn : netLcdDot l i = ok (o, l')) (hc : cerLcdDot c j = ok (p, c')) :
    netWDot l (some x, i) = ok (o, l') ∧ cerWDot c (some x, j) = ok (p, c') := by
  have hr0 := hr
  obtain ⟨hon', hrel, hidle, hm3⟩ := hr
  have hlock := mode3_locked hm3 hb1
  have hm := in_frame_model (m3_in_frame hm3)
  have hrow : c.ppu.pace.objs.accessed_oam_row = 255#u8 ∨
      c.ppu.pace.objs.accessed_oam_row.val < 8 := by
    by_cases e : c.ppu.pace.objs.accessed_oam_row = 255#u8
    · exact Or.inl e
    · right
      by_contra hc8
      exact hodd (Or.inr ⟨hlock, e, by omega⟩)
  have hwr := write_blocked (addr := x.1) (v := x.2) hm hlock hrow
  have hi1 : i.1 = true := by rw [hon, hon']
  have hb : (i.1 && l.on) = true := by rw [hi1, hon']; rfl
  obtain ⟨hld, -⟩ := plain_of_latched kE (Or.inr (Or.inr (Or.inl rfl))) hr0 hb hp hn
  have hnf : ¬ ceres_core.mode3.FedK (fedOf l.blocks) c.loop (fedIn l.blocks i.2) (inC c j.2) :=
    fun h => hK1 (Or.inl (Or.inl ⟨hi1, hon', Or.inr (Or.inl h)⟩))
  have hnd : ppu.display.background.relation.drawn c.loop.pace = ok false := by
    obtain ⟨b, hbd⟩ := drawn_ok c.loop.pace
    cases b
    · exact hbd
    · exact absurd (drawn_true hbd) hb2
  have hcut : l.blocks.h.val ≤ 901 := by
    obtain ⟨-, -, -, -, -, -, -, -, -, -, h873, -⟩ := hm3
    omega
  obtain ⟨hfr, ho⟩ := mode3_frees kani kR kE hrel hidle hcut hnf hnd hld
  have hfree : netFrees l i = ok (false, false) := by simp [netFrees, hb, hfr]
  simp only at ho
  constructor
  · simp [netWDot, hn, hfree, ho]
  · simp [cerWDot, hwr, hc]


open ceres_core.oam_write in
/-- The line with the LCD's switch and the CPU's OAM writes, a dot at a
time: from any pair the LCD's line's relation holds, a dot of each on the
same write and related inputs gives the same output into a pair it holds
again, or is a known difference (`KW`). Where both lines take the write,
the same byte is set on both; in mode 3, ceres's lock on, both lose it;
the rest the line leaves out (`WriteK`). -/
-- @assumes mapping-oam-write
-- @assumes glue-memories-through-hooks
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
-- @assumes scan-outputs
-- @assumes pipeline-rests
-- @assumes pipeline-first-line
theorem oam_phases
    (hL : ∀ k, StepsInto netLcdDot cerLcdDot RDILcd (fun o p => o = p) KLcd (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    (hLP : ∀ k, StepsInto netLcdDotP cerLcdDot RDILcd (fun o p => o = p) KLcdP (RLcd k)
      (fun n c => ∃ k', RLcd k' n c))
    (kW : KaniWriteKeeps) (kani : ceres_core.mode3.KaniMode3Dot) (kR : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kEdge : ceres_core.rest.KaniFirstEdge) :
    ∀ k, StepsInto netWDot cerWDot RDIW (fun o p => o = p) KW (RLcd k)
      (fun n c => ∃ k', RLcd k' n c) := by
  intro k l c hr ⟨w, i⟩ ⟨w', j⟩ ⟨hw, hij⟩
  simp only at hw hij
  subst hw
  by_cases hK : KW l c (w, i) (w, j)
  · exact Or.inl hK
  right
  have hK1 : ¬ KLcd l c i j := fun h => hK (Or.inl h)
  rcases hL k l c hr i j hij with h | ⟨o, l', p, c', hn, hc, ho, hr'⟩
  · exact absurd h hK1
  cases w with
  | none => exact ⟨o, l', p, c', by simp [netWDot, hn], by simp [cerWDot, hc], ho, hr'⟩
  | some x =>
    have hWK : ¬ WriteK l c (some x, i) x := fun h => hK (Or.inr ⟨x, rfl, Or.inl h⟩)
    have hK2 : ¬ KLcd (netWrite l x) { c with ppu := setOam c.ppu (x.1.val - 65024) x.2 } i j :=
      fun h => hK (Or.inr ⟨x, rfl, Or.inr h⟩)
    unfold WriteK at hWK
    have hlh : 65024 ≤ x.1.val ∧ x.1.val < 65184 := by
      by_contra h; exact hWK (Or.inl h)
    obtain ⟨hlo, hhi⟩ := hlh
    have hE : l.blocks.h.val % 8 = 1 := by by_contra h; exact hWK (Or.inr (Or.inl h))
    have hon : i.1 = l.on := by by_contra h; exact hWK (Or.inr (Or.inr (Or.inl h)))
    have hodd : ¬ CerOdd c.ppu := fun h => hWK (Or.inr (Or.inr (Or.inr (Or.inl h))))
    have hscan : ¬ (c.mh.val ≤ 161 ∧ scanState c.ppu.pace.state = true) :=
      fun h => hWK (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl h)))))
    have hb1 : c.ppu.pace.state ≠ .HBlankStart :=
      fun h => hWK (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl h))))))
    have hb2 : c.loop.pace.state ≠ .HBlankStart :=
      fun h => hWK (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl h)))))))
    have hf1 : c.ppu.pace.state ≠ .FirstLineMode3 :=
      fun h => hWK (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl h))))))))
    have hf2 : c.ppu.pace.state ≠ .FirstLinePalettesLock := fun h =>
      hWK (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl h)))))))))
    have hf3 : c.ppu.pace.state ≠ .FirstLineVramLock := fun h =>
      hWK (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr h)))))))))
    cases k with
    | scan =>
      obtain ⟨-, hrs⟩ := hr
      obtain ⟨h1, h2⟩ := scan_write_state hrs (by omega)
      exact absurd ⟨h1, h2⟩ hscan
    | start =>
      obtain ⟨-, hrs⟩ := hr
      exact absurd (by omega) (start_not_E hrs)
    | mode3 =>
      obtain ⟨o', lp, -, -, hp, -⟩ := plain_of_steps hLP hr hij hK1
      obtain ⟨h1, h2⟩ := held_step (x := x) kani kR kE hr hb1 hb2 hodd hon hK1 hp hn hc
      exact ⟨o, l', p, c', h1, h2, ho, hr'⟩
    | hblank =>
      have hr0 := hr
      obtain ⟨hon', hrest, ⟨he, hodd', hlo', hhi'⟩, ⟨-, hat, -⟩⟩ := hr0
      simp only [idleOf] at hrest he hodd' hlo' hhi'
      have hb : (i.1 && l.on) = true := by rw [hon, hon']; rfl
      obtain ⟨o', lp, -, -, hp, -⟩ := plain_of_steps hLP hr hij hK1
      obtain ⟨hld, -⟩ := plain_of_latched kE (Or.inl rfl) hr hb hp hn
      obtain ⟨f2, hf⟩ := idle_first_free kE kEnd kH he hodd' (Or.inl hlo') hhi' hrest hld
      exact plain_step kW hL (Or.inr (Or.inr (Or.inl rfl))) hr hij
        (frame_model (hblank_at_frame hat)) (hblank_unlocked hr.2) hodd hlo hhi
        ⟨f2, by simp [netFrees, hb, hf]⟩ hn hK2
    | vblank =>
      have hr0 := hr
      obtain ⟨hon', hrest, hvi, ⟨-, hat, -⟩⟩ := hr0
      have hvi' := hvi
      obtain ⟨he, hodd', hhi', -⟩ := hvi'
      simp only [idleOf] at hrest he hodd' hhi'
      have hb : (i.1 && l.on) = true := by rw [hon, hon']; rfl
      obtain ⟨o', lp, -, -, hp, -⟩ := plain_of_steps hLP hr hij hK1
      obtain ⟨hld, -⟩ := plain_of_latched kE (Or.inr (Or.inl rfl)) hr hb hp hn
      obtain ⟨f2, hf⟩ := idle_first_free kE kEnd kH he hodd' (hvi.ended_at) hhi' hrest hld
      have hm : c.ppu.core.model = .DmgB := by
        rcases hat with hat | ⟨-, -, hat⟩
        · exact frame_model (vblank_at_frame hat)
        · exact frame_model (hblank_at_frame hat)
      exact plain_step kW hL (Or.inr (Or.inr (Or.inr rfl))) hr hij hm
        (vblank_unlocked hr.2 (by omega)) hodd hlo hhi ⟨f2, by simp [netFrees, hb, hf]⟩ hn hK2
    | off =>
      have hr0 := hr
      obtain ⟨hon', -, hat, -⟩ := hr0
      exact plain_step kW hL (Or.inl rfl) hr hij (off_model hat) (off_unlocked hat) hodd hlo hhi
        ⟨true, by simp [netFrees, hon']⟩ hn hK2
    | first =>
      have hr0 := hr
      obtain ⟨hon', hfn, hfc⟩ := hr0
      have hfc' := hfc
      obtain ⟨-, hat, ⟨d, hd, hdv, -⟩, -, -⟩ := hfc'
      have hfn' := hfn
      obtain ⟨hlo1, -, -, -, -⟩ := hfn'
      have hs : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock := by
        rcases first_dot_state hd (by omega) with e | e | e | e | e
        · exact Or.inl e
        · exact Or.inr e
        · exact absurd e hf1
        · exact absurd e hf2
        · exact absurd e hf3
      have hd77 := first_dot_le hd hs
      have hb : (i.1 && l.on) = true := by rw [hon, hon']; rfl
      obtain ⟨-, f2, -, hf⟩ := first_first_free kEdge (i := i.2) hfn (by omega)
      exact plain_step kW hL (Or.inr (Or.inl rfl)) hr hij (frame_model (first_at_frame hat))
        (first_unlocked hfn hfc hf1 hf2 hf3) hodd hlo hhi ⟨f2, by simp [netFrees, hb, hf]⟩ hn hK2

section

/-! ### The whole DMG on the real lines, with the CPU's OAM writes

The outline's blocks other than the line, as `Dmg.lean` has them. -/

variable {Lk : Type} {locksN : NetLcdLine → Lk} {locksC : CerFull → Lk}
variable {Mn Mc AccN AccC MON MOC : Type}
variable {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
variable {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop} {RM : Mn → Mc → Prop}
variable {dotsN : AccN × MON → List WIn} {dotsC : AccC × MOC → List CerWIn}
variable {ended : Bool → Bool}
variable {Pn Pc SeenN SeenC : Type}
variable {perN : Pn → AccN × List Bool → Result (SeenN × Pn)}
variable {perC : Pc → AccC × List Bool → Result (SeenC × Pc)}
variable {RSeen : SeenN → SeenC → Prop} {KP : Pn → Pc → AccN × List Bool → AccC × List Bool → Prop}
variable {RP : Pn → Pc → Prop}
variable {Bn Bc BON BOC : Type}
variable {busN : Bn → AccN → Result (BON × Bn)} {busC : Bc → AccC → Result (BOC × Bc)}
variable {RBO : BON → BOC → Prop} {KBus : Bn → Bc → AccN → AccC → Prop} {RB : Bn → Bc → Prop}
variable {Jn Jc JON JOC X : Type}
variable {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
variable {RJO : JON → JOC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop} {RJ : Jn → Jc → Prop}
variable {An Ac AON AOC : Type}
variable {apuN : An → AccN → Result (AON × An)} {apuC : Ac → AccC → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → AccN → AccC → Prop} {RA : An → Ac → Prop}
variable {Cn Cc : Type}
variable {outN : Cn → X → AccN} {outC : Cc → X → AccC}
variable {RC : Cn → Cc → Prop}


/-- `dmg_agrees` on the real lines with the LCD's switch and the CPU's OAM
writes: `dmg_agrees_lcd` with the line's dots taking the write too
(`netWDot`, `cerWDot`), `hPhase` discharged (`oam_phases` on
`lcd_phases`). The M-cycle's dots give the write, in the dot that starts at
E (`hDots`, `mapping-oam-write`). -/
-- @assumes mapping-mode3-start
-- @assumes mapping-lcd-switch-dot
-- @assumes mapping-oam-write
theorem dmg_agrees_oam (kStep : ceres_core.scan.KaniScanStep)
    (kLead : ceres_core.scan.KaniScanLeadIn) (kTail : ceres_core.scan.KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kani : ceres_core.mode3.KaniMode3Dot)
    (kStart : ceres_core.mode3.KaniMode3Start) (kR : ceres_core.mode3.KaniRuns) (kG : KaniGlue)
    (kD : KaniDrawn) (kL : ceres_core.mode3.KaniLength) (kFL : ceres_core.mode3.KaniFirstLength)
    (kRD : KaniDrawnRests)
    (kHB : KaniHBlank) (kSG : KaniScanGlue) (kMR : KaniModelReads)
    (kST : ceres_core.glue.KaniScanTail)
    (kSS : ceres_core.rest.KaniStoreStart) (kV : KaniVBlank) (hStart : StartMap)
    (kOff : KaniOff) (kLcd : KaniLcdOff) (kOn : KaniLcdOn) (kFirst : KaniFirst)
    (kEdge : ceres_core.rest.KaniFirstEdge) (kExcl : KaniFirstExcl) (kEnter : KaniFirstEnter)
    (kSide : ceres_core.rest.KaniFirstSideEnds) (hFirstStart : FirstStartMap)
    (kW : ceres_core.oam_write.KaniWriteKeeps) (kFD : ceres_core.scan.KaniFirstDot)
    (hLocks : ∀ n c, (∃ k, RLcd k n c) → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RM)
    (hDots : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → List.Forall₂ RDIW (dotsN a) (dotsC b))
    (hPer : Steps perN perC
      (fun i j => RAcc i.1 j.1 ∧ List.Forall₂ (fun o p => o = p) i.2 j.2) RSeen KP RP)
    (hBusSide : Steps busN busC RAcc RBO KBus RB)
    (hJoySerial : Steps joyN joyC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RJO KJoy RJ)
    (hApu : Steps apuN apuC RAcc RAO KApu RA)
    {nextN : Cn → X → ((((Lk × MON × List Bool) × SeenN) × BON) × JON) × AON → Result Cn}
    {nextC : Cc → X → ((((Lk × MOC × List Bool) × SeenC) × BOC) × JOC) × AOC → Result Cc}
    (hOut : ∀ dn dc x y, RC dn dc → x = y → RAcc (outN dn x) (outC dc y))
    (hNext : ∀ dn dc (x y : X) o p, RC dn dc → x = y → BusOut RMO RSeen RBO RJO RAO o p →
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc y p = ok dc' ∧ RC dn' dc') :
    ∀ n c, RC n.1 c.1 →
      ((((((∃ k, RLcd k n.2.1.1.1.1.1 c.2.1.1.1.1.1) ∧ RM n.2.1.1.1.1.2 c.2.1.1.1.1.2) ∧
        RP n.2.1.1.1.2 c.2.1.1.1.2) ∧ RB n.2.1.1.2 c.2.1.1.2) ∧ RJ n.2.1.2 c.2.1.2) ∧
        RA n.2.2 c.2.2) →
      Agree
        (close (fun d x => (outN d x, x)) nextN
          (bus locksN netWDot dotsN memN ended perN busN joyN apuN))
        (close (fun d x => (outC d x, x)) nextC
          (bus locksC cerWDot dotsC memC ended perC busC joyC apuC))
        (fun x y => x = y) (BusOut RMO RSeen RBO RJO RAO)
        (dmgK outN outC
          (busK locksN locksC netWDot cerWDot dotsN dotsC memN memC ended perN perC
            busN busC joyN joyC KW KMem KP KBus KJoy KApu)) n c :=
  dmg_agrees
    (oam_phases
      (lcd_phases_latched kFD kF kRest kX kS kE kEdge
        (lcd_phases_first kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL
          kRD kHB kSG kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide
          hFirstStart))
      (lcd_phases kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD kHB
        kSG kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide hFirstStart)
      kW kani kR kE kEnd kH kEdge)
    hLocks hMem hDots hPer hBusSide hJoySerial hApu hOut hNext

end

end ceres_core.sketch.dmg.line
