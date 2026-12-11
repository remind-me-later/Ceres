import Sketch.DmgOamRead
import Ceres.Bisim.Vram
open Aeneas Aeneas.Std Result

/-!
# The CPU's VRAM accesses in the line

VRAM joins the line as OAM did (`doc/memory-block.md`, step 3). Ceres's locks
for the CPU's VRAM come first: where its state machine has them
(`glue::vram_locks_of`, which the glue's frame holds).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-! ### Ceres's VRAM locks -/

/-- The states where both of ceres's VRAM locks are off, whatever the
search's index (`glue::vram_locks_of`). -/
def vramFree : ppu.display.state.State → Bool
  | .OamScanNext | .OamScanObject | .FirstLinePalettesLock | .FirstLineVramLock
  | .Mode3PalettesLock | .Mode3Start | .Mode3 | .Mode3WindowDelay | .Mode3ObjectWait
  | .Mode3ObjectFetch | .Mode3ObjectAttributes | .Mode3ObjectLow | .Mode3ObjectHigh
  | .Mode3Pixel => false
  | _ => true

/-- The states where both are on: mode 3's, and line 0's from `FirstLineMode3`'s
step (its palettes' lock). -/
def vramHeld : ppu.display.state.State → Bool
  | .FirstLinePalettesLock | .FirstLineVramLock
  | .Mode3PalettesLock | .Mode3Start | .Mode3 | .Mode3WindowDelay | .Mode3ObjectWait
  | .Mode3ObjectFetch | .Mode3ObjectAttributes | .Mode3ObjectLow | .Mode3ObjectHigh
  | .Mode3Pixel => true
  | _ => false

/-- Ceres's VRAM locks, where its locks are as its state has them. -/
theorem vram_lock {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true) :
    (vramFree p.pace.state = true →
      p.core.d.cpu.vram_read_blocked = false ∧ p.core.d.cpu.vram_write_blocked = false) ∧
    (vramHeld p.pace.state = true →
      p.core.d.cpu.vram_read_blocked = true ∧ p.core.d.cpu.vram_write_blocked = true) := by
  unfold ppu.display.glue.oam_locks_at at hl
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at hl
  obtain ⟨⟨r, w⟩, -, hl⟩ := bind_eq_ok hl
  obtain ⟨⟨vr, vw⟩, hv, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  obtain ⟨_, -, hl⟩ := bind_eq_ok hl
  simp only [Result.ok.injEq, Bool.and_eq_true, decide_eq_true_eq] at hl
  have hr : p.core.d.cpu.vram_read_blocked = vr := hl.1.1.1.2
  have hw : p.core.d.cpu.vram_write_blocked = vw := hl.1.1.2
  unfold ppu.display.glue.vram_locks_of at hv
  rw [hr, hw]
  clear hl hr hw
  cases hs : p.pace.state <;> rw [hs] at hv <;> simp only [Result.ok.injEq, Prod.mk.injEq] at hv <;>
    simp [vramFree, vramHeld, ← hv.1, ← hv.2]


/-! ### Render's mode 3 latch as the netlist's dot's edges end -/

/-- Whether render's mode 3 latch (XYMU) is high after each of the line's dot's
two edges, as `lineDot` runs them (`lineFrees`' edges, without the scan). -/
def lineMode3 (n : NetLine) (i : LineIn) : Result (Bool × Bool) := do
  let n1 ← ppu.display.objects.relation.net_edge n.side n.h n.line (ysOf n).1
  let e1 ← ceres_core.rest.outInputs n1.scan n.h i.2.1.1
  let p1 ← ceres_netlist.render_edge.NetPipeline.edge n.pipe e1
  let x1 ← ppu.display.objects.relation.x_of n.oamX n1.scan.index
  let r1 ← ppu.display.objects.relation.store_edge p1.xs n.odd n1 n.h n.line x1
  let a ← n.h + 1#i32
  let n2 ← ppu.display.objects.relation.net_edge n1 a n.line (ysOf n).2
  let e2 ← ceres_core.rest.outInputs n2.scan a i.2.1.2
  let p2 ← ceres_netlist.render_edge.NetPipeline.edge { p1 with xs := r1.1 } e2
  ok (p1.mode3, p2.mode3)

/-- Where OAM is free as an edge ends, mode 3's latch is low. -/
theorem lineMode3_of_frees {n : NetLine} {i : LineIn} {f1 f2 : Bool}
    (h : lineFrees n i = ok (f1, f2)) :
    ∃ m1 m2, lineMode3 n i = ok (m1, m2) ∧ (f1 = true → m1 = false) ∧ (f2 = true → m2 = false) := by
  unfold lineFrees at h
  unfold lineMode3
  obtain ⟨n1, hn1, h⟩ := bind_eq_ok h
  obtain ⟨e1, he1, h⟩ := bind_eq_ok h
  obtain ⟨p1, hp1, h⟩ := bind_eq_ok h
  obtain ⟨x1, hx1, h⟩ := bind_eq_ok h
  obtain ⟨r1, hr1, h⟩ := bind_eq_ok h
  obtain ⟨a, ha, h⟩ := bind_eq_ok h
  obtain ⟨n2, hn2, h⟩ := bind_eq_ok h
  obtain ⟨e2, he2, h⟩ := bind_eq_ok h
  obtain ⟨p2, hp2, h⟩ := bind_eq_ok h
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  refine ⟨p1.mode3, p2.mode3, ?_, ?_, ?_⟩
  · simp only [hn1, he1, hp1, hx1, hr1, ha, hn2, he2, hp2, bind_ok]
  · intro hf; exact (by simpa [oamFree] using hf : _ ∧ _).2
  · intro hf; exact (by simpa [oamFree] using hf : _ ∧ _).2

/-! ### VRAM through the netlist's M-cycle -/

/-- The netlist's dot with the DMA's run keeps the line's VRAM. -/
theorem netLcdDotR_vram {l : NetLcdLine} {i : LcdIn} {r : Bool} {o l'}
    (h : netLcdDotR l i r = ok (o, l')) : l'.blocks.vram = l.blocks.vram := by
  unfold netLcdDotR at h
  split at h
  · obtain ⟨⟨o1, n1⟩, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    have := lineDotDL_copy hn
    simp only [copyOf, Prod.mk.injEq] at this
    exact this.2.2.2.2
  · obtain ⟨n1, hn, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    unfold offDot at hn
    obtain ⟨_, -, hn⟩ := bind_eq_ok hn
    rw [← Result.ok_injective hn]
    rfl

/-- The CPU's or the DMA's write of OAM keeps the line's VRAM. -/
theorem netPut_vram (l : NetLcdLine) (w : Option OamWr) : (netPut l w).blocks.vram = l.blocks.vram := by
  cases w with
  | none => rfl
  | some w =>
    simp only [netPut, netWrite, netWriteB]
    split_ifs <;> rfl

/-- So does the dot of the DMA's write and the line's. -/
theorem netDDotR_vram {l : NetLcdLine} {x : DIn} {o l'} (h : netDDotR l x = ok (o, l')) :
    l'.blocks.vram = l.blocks.vram := by
  unfold netDDotR at h
  split at h
  · unfold netWDot at h
    obtain ⟨r, hr, h⟩ := bind_eq_ok h
    have hr' := netLcdDot_copy hr
    simp only [copyOf, Prod.mk.injEq] at hr'
    split at h
    · obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
      exact hr'.2.2.2.2
    · obtain ⟨f, -, h⟩ := bind_eq_ok h
      split_ifs at h
      · have h2 := netLcdDot_copy h
        simp only [copyOf, Prod.mk.injEq] at h2
        rw [h2.2.2.2.2]
        exact netPut_vram l (some _)
      · rw [← (Prod.mk.inj (Result.ok_injective h)).2]
        exact hr'.2.2.2.2
  · have := netLcdDotR_vram h
    rw [this]
    exact netPut_vram l _

/-- The netlist's M-cycle keeps the line's VRAM. -/
theorem netM_vram {l : NetLcdLine} {x : McIn} {os l'} (h : netM l x = ok (os, l')) :
    l'.blocks.vram = l.blocks.vram := by
  unfold netM at h
  generalize mDotsN l.on x = is at h
  induction is generalizing l os with
  | nil =>
    unfold iterate at h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    rfl
  | cons i is ih =>
    unfold iterate at h
    obtain ⟨⟨o, s'⟩, hs, h⟩ := bind_eq_ok h
    obtain ⟨⟨os', s''⟩, hr, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    rw [ih hr]
    exact netDDotR_vram hs

/-! ### VRAM in the relation -/

open ceres_core.bisim (VramCopy KeepsVramBy vramCopy_step)

/-- What ceres's PPU leaves of VRAM (`ppu-keeps-vram`): its M-cycle's dots, a
register's write and an OAM read keep it. -/
structure KeepsVram : Prop where
  cycle : KeepsVramBy cerM (·.ppu)
  regs : ∀ (c : CerFull) (w : Option (U16 × U8)) (c' : CerFull),
    cerRegW c w = ok c' → c'.ppu.core.vram = c.ppu.core.vram
  read : ∀ (c : CerFull) (y : CerMcIn) (a : U16) (b : U8) (c' : CerFull),
    cerRead c y a = ok (b, c') → c'.ppu.core.vram = c.ppu.core.vram

/-- An M-cycle that writes no VRAM keeps the line's relation to it. -/
theorem vramCopy_cycle (K : KeepsVram) {l l' : NetLcdLine} {c c' : CerFull} {x : McIn}
    {y : CerMcIn} {os ps} (h : VramCopy c.ppu l.blocks) (hn : netM l x = ok (os, l'))
    (hc : cerM c y = ok (ps, c')) : VramCopy c'.ppu l'.blocks :=
  vramCopy_step K.cycle h hc (netM_vram hn)

/-! ### Ceres's read of VRAM -/

/-- Ceres's read of VRAM at `addr` (8000 to 9FFF) with its locks off, a DMG's,
its first bank: the byte at `addr - 8000`. -/
theorem read_vram_open {p : ppu.Ppu} {addr : U16} (hm : p.core.model = .DmgB)
    (hl : p.core.d.cpu.vram_read_blocked = false) (hv : p.core.vram.vbk = false)
    (hlo : 32768 ≤ addr.val) (hhi : addr.val < 40960) :
    ppu.vram.PpuCore.read_vram p.core addr = ok (p.core.vram.bytes.val[addr.val - 32768]!) := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hb : ppu.display.bus.PpuCore.vram_read_blocked p.core = ok false := by
    simp [ppu.display.bus.PpuCore.vram_read_blocked, ppu.display.cgb_c.PpuCore.cgb_c_vram_blocked,
      ppu.display.cgb_c.PpuCore.cgb_c_timing, hcgb, hl]
  have hmask : (addr &&& 8191#u16).val = addr.val - 32768 := by
    have : (addr &&& 8191#u16).val = addr.val &&& 8191 := by simp
    rw [this]
    have h8 : (8191 : Nat) = 2 ^ 13 - 1 := by norm_num
    rw [h8, Nat.and_two_pow_sub_one_eq_mod]
    omega
  unfold ppu.vram.PpuCore.read_vram
  rw [hb]
  simp only [bind_ok, Bool.false_eq_true, ↓reduceIte]
  unfold ppu.vram.Vram.read ppu.vram.Vram.vram_at_bank ppu.vram.Vram.index
  simp [hv, ppu.vram.Vram.SIZE_GB]
  have hz : UScalar.cast UScalarTy.U16 (UScalar.cast_fromBool UScalarTy.U8 false) = 0#u16 := by
    decide
  simp only [lift, bind_ok, hz]
  have hm0 : (0#u16 * 8192#u16 : Result U16) = ok 0#u16 := by rfl
  rw [hm0]
  simp only [bind_ok]
  obtain ⟨z, hzz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.add_spec (x := addr &&& 8191#u16) (y := 0#u16) (by have := hmask; scalar_tac))
  rw [hzz]
  simp only [bind_ok]
  have hzv' : z.val = addr.val - 32768 := by simpa [hmask] using hzv
  have hcast : (UScalar.cast UScalarTy.Usize z).val = addr.val - 32768 := by scalar_tac
  have hlen16 : p.core.vram.bytes.val.length = 16384 := by
    have := p.core.vram.bytes.property
    simpa using this
  have hlen : (UScalar.cast UScalarTy.Usize z).val < p.core.vram.bytes.length := by
    simp only [Array.length]
    omega
  obtain ⟨b, hb, hbv⟩ := ceres_core.scan.spec_ok_exists
    (Array.index_usize_spec p.core.vram.bytes (UScalar.cast UScalarTy.Usize z) hlen)
  rw [hb, hbv]
  congr 1
  have hi : addr.val - 32768 < p.core.vram.bytes.val.length := by omega
  simp only [List.getElem?_eq_getElem hi, Option.getD_some]
  simp [hcast]

/-! ### Ceres's VRAM locks, where the line's phase leaves them off -/

/-- In HBlank's relation, at the M-cycle's E, ceres's VRAM locks are off. -/
theorem hblank_vram_open {n : NetLine} {c : CerFull} (hr : RL .hblank n c)
    (hE : n.h.val % 8 = 1) :
    c.ppu.core.d.cpu.vram_read_blocked = false ∧ c.ppu.core.d.cpu.vram_write_blocked = false := by
  obtain ⟨-, ⟨-, -, -, hhi⟩, ⟨-, hat, hclk, -⟩⟩ := hr
  simp only [idleOf] at hhi
  have hf := hblank_facts hat
  refine (vram_lock (frame_locks (hblank_at_frame hat))).1 ?_
  have hle : ceres_core.glue.lineClock c.ppu ≤ 896 := by omega
  have hnot : ppu.display.glue.hblank.ends_line c.ppu.pace.state ≠ ok false := fun e => by
    have := hf.2.2.2.2.1 e; omega
  rcases hf.2.2.2.2.2.1 with e | e | e | e | e | e | e | e <;>
    simp_all [vramFree, ppu.display.glue.hblank.ends_line]

/-- In VBlank's relation, at the M-cycle's E, ceres's VRAM locks are off. -/
theorem vblank_vram_open {n : NetLine} {c : CerFull} (hr : RL .vblank n c)
    (hE : n.h.val % 8 = 1) :
    c.ppu.core.d.cpu.vram_read_blocked = false ∧ c.ppu.core.d.cpu.vram_write_blocked = false := by
  obtain ⟨-, ⟨-, -, hhi, -⟩, ⟨-, hat, -⟩⟩ := hr
  simp only [idleOf] at hhi
  rcases hat with hat | ⟨-, h899, -⟩
  · have hf := vblank_facts hat
    refine (vram_lock (frame_locks (vblank_at_frame hat))).1 ?_
    rcases hf.2.2.2.2.1 with e | e | e | e | e | e | e | e | e | e | e | e | e | e <;>
      simp_all [vramFree]
  · omega

/-- With the LCD off, ceres's VRAM locks are off. -/
theorem off_vram_open {p : ppu.Ppu} (h : ppu.display.glue.lcd.off_at p = ok true) :
    p.core.d.cpu.vram_read_blocked = false ∧ p.core.d.cpu.vram_write_blocked = false := by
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
  refine (vram_lock hb6).1 ?_
  cases hs : p.pace.state <;> simp [hs] at hsb
  subst hsb
  simp [vramFree]

/-- On line 0 after the LCD is turned on, before its OAM lock, ceres's VRAM
locks are off. -/
theorem first_vram_open {n : NetLine} {c : CerFull} (hc : FirstC n c)
    (hs : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock) :
    c.ppu.core.d.cpu.vram_read_blocked = false ∧ c.ppu.core.d.cpu.vram_write_blocked = false := by
  obtain ⟨-, hat, -⟩ := hc
  refine (vram_lock (frame_locks (first_at_frame hat))).1 ?_
  rcases hs with e | e <;> simp [e, vramFree]

/-! ### The read in an M-cycle -/

/-- Whether render's mode 3 latch is high after each of the dot's two edges,
with the LCD's switch: low under the LCD's reset. -/
def netMode3 (n : NetLcdLine) (i : LcdIn) : Result (Bool × Bool) :=
  if i.1 && n.on then lineMode3 n.blocks i.2 else ok (false, false)

theorem netMode3_of_netFrees {n : NetLcdLine} {i : LcdIn}
    (h : netFrees n i = ok (true, true)) : netMode3 n i = ok (false, false) := by
  unfold netFrees at h
  unfold netMode3
  split_ifs at h ⊢
  · obtain ⟨m1, m2, hm, h1, h2⟩ := lineMode3_of_frees h
    rw [hm, h1 rfl, h2 rfl]
  · rfl

/-- The netlist's CPU read of VRAM's byte `a - 8000` in the M-cycle `x` from E,
no OAM DMA on: its first dot run (E, F); then the byte the first dot left, if
mode 3's latch is low as the second dot's edges end (as H ends), FF otherwise. -/
def netVramRead (l : NetLcdLine) (x : McIn) (a : U16) : Result U8 := do
  let r ← netDDotR l (x.dma 0, (x.write, (l.on, x.dots 0)))
  let m ← netMode3 r.2 (l.on, x.dots 1)
  ok (if m.2 then 255#u8 else r.2.blocks.vram (a.val - 32768))

/-- Ceres's: `read_vram` at the first dot's start. -/
noncomputable def cerVramRead (c : CerFull) (a : U16) : Result U8 :=
  ppu.vram.PpuCore.read_vram c.ppu.core a

/-- Where mode 3 is low as the second dot ends and ceres's read lock is off,
the two sides read the same byte. -/
theorem vram_read_through {l l1 : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {o0 : Bool}
    (h0 : netDDotR l (x.dma 0, (x.write, (l.on, x.dots 0))) = ok (o0, l1))
    (hf : netFrees l1 (l.on, x.dots 1) = ok (true, true))
    (hm : c.ppu.core.model = .DmgB) (hlock : c.ppu.core.d.cpu.vram_read_blocked = false)
    (hv : VramCopy c.ppu l.blocks) (hlo : 32768 ≤ a.val) (hhi : a.val < 40960) :
    ∃ b, netVramRead l x a = ok b ∧ cerVramRead c a = ok b := by
  refine ⟨l.blocks.vram (a.val - 32768), ?_, ?_⟩
  · unfold netVramRead
    rw [h0]
    simp only [bind_ok]
    rw [netMode3_of_netFrees hf]
    simp only [bind_ok]
    rw [if_neg (by simp), netDDotR_vram h0]
  · unfold cerVramRead
    rw [read_vram_open hm hlock hv.1 hlo hhi]
    congr 1
    exact hv.2 _ (by omega)

/-- A read of VRAM the line leaves out, by what ceres is doing (`WriteM`: the
OAM bug, the scan, mode 3's last dot, line 0 from its OAM lock), an OAM DMA on
in the M-cycle (the DMA's read of VRAM meets the CPU's), and mode 3 (where
the lock holds: the netlist's latch at the second dot's last edge is still to
show). -/
def ReadKV (l : NetLcdLine) (c : CerFull) (x : McIn) : Prop :=
  WriteM c ∨ (x.dma 0).isSome = true ∨ (x.dma 1).isSome = true ∨ RLcd .mode3 l c

/-- Where the read is no known difference, both sides read the same byte of
VRAM: the line's phases where ceres's locks are off. -/
-- @assumes mapping-oam-read
-- @assumes pipeline-first-line
theorem vram_read_agrees (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kEdge : ceres_core.rest.KaniFirstEdge)
    {l : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {os l'}
    (hr : RMk l c) (hw : x.write = none) (hlo : 32768 ≤ a.val) (hhi : a.val < 40960)
    (hn : netM l x = ok (os, l')) (hv : VramCopy c.ppu l.blocks) (hR : ¬ ReadKV l c x) :
    ∃ b, netVramRead l x a = ok b ∧ cerVramRead c a = ok b := by
  obtain ⟨⟨k, hrk⟩, hal⟩ := hr
  have hwm : ¬ WriteM c := fun h => hR (Or.inl h)
  have hd0 : x.dma 0 = none := by
    by_contra h
    exact hR (Or.inr (Or.inl (by cases hh : x.dma 0 <;> simp_all)))
  have hd1 : x.dma 1 = none := by
    by_contra h
    exact hR (Or.inr (Or.inr (Or.inl (by cases hh : x.dma 1 <;> simp_all))))
  have hm : c.ppu.core.model = .DmgB := by
    cases k
    case off => exact off_model hrk.2.2.1
    case first => exact frame_model (first_at_frame hrk.2.2.2.1)
    case start => exact in_frame_model (m3_in_frame hrk.2.2.2)
    case mode3 => exact in_frame_model (m3_in_frame hrk.2.2.2)
    all_goals exact frame_model (rl_frame hrk.2 (by simp))
  have hon := rlcd_on hrk
  obtain ⟨o0, l1, o1, l2, h0, h1⟩ := iterate_two hn
  have hl1 : netLcdDot l (l.on, x.dots 0) = ok (o0, l1) :=
    netDDotR_plain (x := (x.dma 0, (x.write, (l.on, x.dots 0)))) hd0 hw h0
  have hl2 : netLcdDot l1 (l.on, x.dots 1) = ok (o1, l2) :=
    netDDotR_plain (x := (x.dma 1, (none, (l.on, x.dots 1)))) hd1 rfl h1
  cases k
  case off =>
    obtain ⟨hoff, -, hat, -, -⟩ := hrk
    exact vram_read_through h0 (by simp [netFrees, hoff]) hm (off_vram_open hat).1 hv hlo hhi
  case first =>
    obtain ⟨hon', hfn, hfc⟩ := hrk
    have hfc' := hfc
    obtain ⟨-, -, ⟨d, hdo, hdv, -⟩, -, -⟩ := hfc'
    have hd0' : 0 ≤ d.val := by have h1 := hfn.1; omega
    have hst : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock := by
      rcases first_dot_state hdo hd0' with e | e | e | e | e
      · exact Or.inl e
      · exact Or.inr e
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl e))))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl e)))))) hwm
      · exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr (Or.inr e)))))) hwm
    have hd77 := first_dot_le hdo hst
    obtain ⟨n', hdn, hfn', hn'h, -⟩ := first_dot_line kEdge (i := x.dots 0) hfn (by omega)
    obtain ⟨n'', hdn'', hLI⟩ := latched_first_line kEdge hfn (by omega) hdn
    have hfn'' : FirstN n'' := by unfold LatchesIdx at hLI; rw [hLI]; exact hfn'
    have hn''h : n''.h = n'.h := by unfold LatchesIdx at hLI; rw [hLI]
    have hl1' : netLcdDot l (l.on, x.dots 0) = ok (false, ⟨n'', true⟩) := by
      simp [netLcdDot, hon', hdn'']
    rw [hl1] at hl1'
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1')
    exact vram_read_through h0
      (by simp [netFrees, hon', first_frees kEdge (i := x.dots 1) hfn''
        (by rw [hn''h]; omega)]) hm (first_vram_open hfc hst).1 hv hlo hhi
  case scan =>
    have hE := hal hrk.1
    exact absurd (Or.inr (Or.inl (scan_write_state hrk.2 hE))) hwm
  case start =>
    exact absurd (hal hrk.1) (start_not_E hrk.2)
  case mode3 => exact absurd (Or.inr (Or.inr (Or.inr hrk))) hR
  case hblank =>
    obtain ⟨hon', hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ := hrk
    have hE := hal hon'
    have hrb := (hblank_vram_open ⟨hp, ⟨he, hodd', hlo', hhi'⟩, hg⟩ hE).1
    simp only [idleOf] at he hodd' hlo' hhi' hp
    have hl1b : lineDotDL l.blocks (x.dots 0) false = ok (o0, l1.blocks) := by
      simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl1
      obtain ⟨⟨o', n1⟩, hn1, hl1⟩ := bind_eq_ok hl1
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1)
      exact hn1
    have hl1on : l1.on = true := by rw [(netLcdDot_h hl1).1, hon']
    exact vram_read_through h0
      (by simp [netFrees, hon', hl1on, idle_read_frees kE kEnd kH (i1 := x.dots 1) he hodd'
        (Or.inl hlo') (by omega) hp hl1b]) hm hrb hv hlo hhi
  case vblank =>
    obtain ⟨hon', hp, hvi, hg⟩ := hrk
    have hE := hal hon'
    have hrb := (vblank_vram_open ⟨hp, hvi, hg⟩ hE).1
    have hea := hvi.ended_at
    obtain ⟨he, hodd', hhi', -⟩ := hvi
    simp only [idleOf] at he hodd' hhi' hp hea
    have hl1b : lineDotDL l.blocks (x.dots 0) false = ok (o0, l1.blocks) := by
      simp only [netLcdDot, hon', Bool.and_self, ↓reduceIte] at hl1
      obtain ⟨⟨o', n1⟩, hn1, hl1⟩ := bind_eq_ok hl1
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hl1)
      exact hn1
    have hl1on : l1.on = true := by rw [(netLcdDot_h hl1).1, hon']
    exact vram_read_through h0
      (by simp [netFrees, hon', hl1on, idle_read_frees kE kEnd kH (i1 := x.dots 1) he hodd' hea
        (by omega) hp hl1b]) hm hrb hv hlo hhi

/-! ### The line with VRAM set -/

/-- The line with VRAM's page replaced. -/
def withVram (l : NetLcdLine) (f : Nat → U8) : NetLcdLine :=
  { l with blocks := { l.blocks with vram := f } }

/-- The line's relation does not read VRAM's page. -/
theorem rm_withVram {l : NetLcdLine} {c : CerFull} (f : Nat → U8) (h : RM l c) :
    RM (withVram l f) c := by
  obtain ⟨⟨k, hk⟩ | hd, ha⟩ := h
  · exact ⟨Or.inl ⟨k, by cases k <;> exact hk⟩, ha⟩
  · exact ⟨Or.inr hd, ha⟩

theorem rmk_withVram {l : NetLcdLine} {c : CerFull} (f : Nat → U8) (h : RMk l c) :
    RMk (withVram l f) c := by
  obtain ⟨⟨k, hk⟩, ha⟩ := h
  exact ⟨⟨k, by cases k <;> exact hk⟩, ha⟩

/-- Ceres's write of VRAM at `addr` (8000 to 9FFF) with its lock off, a DMG's,
its first bank: the core with that byte set and nothing else changed. -/
theorem write_vram_open {p : ppu.Ppu} {addr : U16} {v : U8} (hm : p.core.model = .DmgB)
    (hl : p.core.d.cpu.vram_write_blocked = false) (hv : p.core.vram.vbk = false)
    (hlo : 32768 ≤ addr.val) (hhi : addr.val < 40960) :
    ∃ q, ppu.vram.PpuCore.write_vram p.core addr v = ok q ∧
      q.vram.vbk = false ∧ (∀ a, q.vram.bytes.val[a]! =
        if a = addr.val - 32768 then v else p.core.vram.bytes.val[a]!) ∧
      {q with vram := p.core.vram} = p.core := by
  have hcgb : ppu.display.PpuCore.is_cgb_hardware p.core = ok false := by
    simp [ppu.display.PpuCore.is_cgb_hardware, hm, Model.is_cgb_hardware]
  have hb : ppu.display.bus.PpuCore.vram_write_blocked p.core = ok false := by
    simp [ppu.display.bus.PpuCore.vram_write_blocked, ppu.display.cgb_c.PpuCore.cgb_c_vram_blocked,
      ppu.display.cgb_c.PpuCore.cgb_c_timing, hcgb, hl]
  have hmask : (addr &&& 8191#u16).val = addr.val - 32768 := by
    have : (addr &&& 8191#u16).val = addr.val &&& 8191 := by simp
    rw [this]
    have h8 : (8191 : Nat) = 2 ^ 13 - 1 := by norm_num
    rw [h8, Nat.and_two_pow_sub_one_eq_mod]
    omega
  unfold ppu.vram.PpuCore.write_vram
  rw [hb]
  simp only [bind_ok, Bool.false_eq_true, ↓reduceIte]
  unfold ppu.vram.Vram.write ppu.vram.Vram.index
  simp [hv, ppu.vram.Vram.SIZE_GB]
  have hz : UScalar.cast_fromBool UScalarTy.U16 false = 0#u16 := by decide
  have hm0 : (0#u16 * 8192#u16 : Result U16) = ok 0#u16 := by rfl
  simp only [lift, bind_ok, hz, hm0]
  obtain ⟨z, hzz, hzv⟩ := ceres_core.scan.spec_ok_exists
    (UScalar.add_spec (x := addr &&& 8191#u16) (y := 0#u16) (by have := hmask; scalar_tac))
  rw [hzz]
  simp only [bind_ok]
  have hzv' : z.val = addr.val - 32768 := by simpa [hmask] using hzv
  have hcast : (UScalar.cast UScalarTy.Usize z).val = addr.val - 32768 := by scalar_tac
  have hlen16 : p.core.vram.bytes.val.length = 16384 := by
    have := p.core.vram.bytes.property
    simpa using this
  have hlen : (UScalar.cast UScalarTy.Usize z).val < p.core.vram.bytes.length := by
    simp only [Array.length]
    omega
  obtain ⟨arr, hup, hupv⟩ := ceres_core.scan.spec_ok_exists
    (Array.update_spec p.core.vram.bytes (UScalar.cast UScalarTy.Usize z) v hlen)
  rw [hup]
  simp only [bind_ok]
  refine ⟨_, rfl, rfl, fun a => ?_, rfl⟩
  simp only [getElem!_def]
  show arr.val[a]?.getD default = _
  rw [hupv]
  simp only [Std.Array.set, hcast]
  rw [Std.Array.from_val]
  have hi : addr.val - 32768 < p.core.vram.bytes.val.length := by omega
  by_cases h : a = addr.val - 32768
  · simp only [h, List.getElem?_set_self hi, Option.getD_some, eq_self_iff_true, if_true]
  · simp only [List.getElem?_set_ne (Ne.symm h), h, ite_false]

/-- Where both sides set the same byte of VRAM, the copy relation holds. -/
theorem vramCopy_write {p : ppu.Ppu} {n : NetLine} {q : ppu.PpuCore} {i : Nat} {v : U8}
    (hv : VramCopy p n) (hq : q.vram.vbk = false)
    (hb : ∀ a, q.vram.bytes.val[a]! = if a = i then v else p.core.vram.bytes.val[a]!) :
    VramCopy { p with core := q } { n with vram := Function.update n.vram i v } := by
  refine ⟨hq, fun a ha => ?_⟩
  show q.vram.bytes.val[a]! = Function.update n.vram i v a
  rw [hb a]
  by_cases h : a = i
  · simp [h]
  · simp [h, Function.update_of_ne h, hv.2 a ha]

end ceres_core.sketch.dmg.line
