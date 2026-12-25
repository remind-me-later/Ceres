import Sketch.DmgOamRead
import Ceres.Bisim.Vram
import Ceres.Bisim.Locks
open Aeneas Aeneas.Std Result

/-!
# The CPU's VRAM accesses in the line

VRAM joins the line as OAM did (`doc/memory-block.md`, step 3). Ceres's locks
for the CPU's VRAM come first: where its state machine has them
(`locks.rs`, which the glue's frame holds).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-! ### Ceres's VRAM locks -/

/-- The states where both of ceres's VRAM locks are off, whatever the
search's index (`locks.rs`). -/
def vramFree : ppu.display.state.State → Bool
  | .OamScanNext | .OamScanObject | .FirstLinePalettesLock | .FirstLineVramLock
  | .Mode3PalettesLock | .Mode3Start | .Mode3 | .Mode3WindowDelay | .Mode3ObjectWait
  | .Mode3ObjectFetch | .Mode3ObjectAttributes | .Mode3ObjectLow | .Mode3ObjectHigh
  | .Mode3Pixel | .Mode3Abort | .AbortedLineStart => false
  | _ => true

/-- The states where both are on: mode 3's, an aborted line's, and line 0's
from `FirstLineMode3`'s step (its palettes' lock). -/
def vramHeld : ppu.display.state.State → Bool
  | .FirstLinePalettesLock | .FirstLineVramLock
  | .Mode3PalettesLock | .Mode3Start | .Mode3 | .Mode3WindowDelay | .Mode3ObjectWait
  | .Mode3ObjectFetch | .Mode3ObjectAttributes | .Mode3ObjectLow | .Mode3ObjectHigh
  | .Mode3Pixel | .Mode3Abort | .AbortedLineStart => true
  | _ => false

/-- Ceres's VRAM locks, where its locks are as its state has them (`locks.rs`). -/
theorem vram_lock {p : ppu.Ppu} (hl : ppu.display.glue.oam_locks_at p = ok true) :
    (vramFree p.pace.state = true →
      (locksOf p).vram_read_blocked = false ∧ (locksOf p).vram_write_blocked = false) ∧
    (vramHeld p.pace.state = true →
      (locksOf p).vram_read_blocked = true ∧ (locksOf p).vram_write_blocked = true) := by
  have h := locksOf_frame hl
  cases hs : p.pace.state <;> rw [hs] at h <;>
    simp only [ppu.display.locks.locks, Bool.false_eq_true, ↓reduceIte, Result.ok.injEq] at h <;>
    simp [vramFree, vramHeld, ← h]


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

open ceres_core.bisim (VramCopy)

/-- The state a run leaves is the one it was given back as. -/
theorem vram_of_ok {x y : CerFull} {v} (h : ok x = ok y) (hx : x.vram = v) : y.vram = v :=
  Result.ok_injective h ▸ hx

theorem vram_of_ok_pair {α : Type} {a b : α} {x y : CerFull} {v} (h : ok (a, x) = ok (b, y))
    (hx : x.vram = v) : y.vram = v :=
  (Prod.mk.inj (Result.ok_injective h)).2 ▸ hx

/-- Takes a step's run `h` apart, at each choice and each part, down to the state
it leaves, whose VRAM is the one before. -/
local macro "keeps_vram " h:ident : tactic =>
  `(tactic| repeat' first
    | (with_reducible replace $h:ident := bind_eq_ok $h:ident
       obtain ⟨_, -, $h:ident⟩ := $h:ident)
    | split at $h:ident
    | exact vram_of_ok_pair $h:ident rfl
    | exact vram_of_ok $h:ident rfl
    | dsimp only at $h:ident)

/-! Ceres's PPU writes no VRAM: its dots, a register's write and an OAM read
take none of it but `&Vram`, so the state each leaves holds the VRAM before. -/

theorem cerLineDotD_vram {c c' : ceres_core.glue.CerLine} {i d o}
    (h : ceres_core.glue.cerLineDotD c i d = ok (o, c')) : c'.vram = c.vram := by
  unfold ceres_core.glue.cerLineDotD at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  rfl

theorem cerM3Beside_vram {c c' : CerFull} {jd o} (h : cerM3Beside c jd = ok (o, c')) :
    c'.vram = c.vram := by
  unfold cerM3Beside at h
  obtain ⟨⟨_, l⟩, hl, h⟩ := bind_eq_ok h
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  exact cerLineDotD_vram hl

theorem cerFullDot_vram {c c' : CerFull} {j o} (h : cerFullDot c j = ok (o, c')) :
    c'.vram = c.vram := by
  unfold cerFullDot at h
  split_ifs at h
  · keeps_vram h
  · obtain ⟨⟨_, l⟩, hl, h⟩ := bind_eq_ok h
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
    exact cerLineDotD_vram hl
  · keeps_vram h

theorem cerLcdDot_vram {c c' : CerFull} {i o} (h : cerLcdDot c i = ok (o, c')) :
    c'.vram = c.vram := by
  unfold cerLcdDot at h
  split_ifs at h
  · keeps_vram h
  · exact cerFullDot_vram h
  all_goals keeps_vram h

theorem cerWDot_vram {c c' : CerFull} {x o} (h : cerWDot c x = ok (o, c')) :
    c'.vram = c.vram := by
  unfold cerWDot at h
  obtain ⟨c1, h1, h⟩ := bind_eq_ok h
  rw [cerLcdDot_vram h]
  keeps_vram h1

theorem cerPut_vram (c : CerFull) (w) : (cerPut c w).vram = c.vram := by
  cases w <;> rfl

theorem cerDDot_vram {c c' : CerFull} {y o} (h : cerDDot c y = ok (o, c')) :
    c'.vram = c.vram := by
  unfold cerDDot at h
  split at h
  · exact cerWDot_vram h
  · rename_i w _
    rw [← cerPut_vram c w]
    split_ifs at h
    · unfold cerScanBeside at h
      keeps_vram h
    · exact cerM3Beside_vram h
    · unfold cerBeside at h
      keeps_vram h
    · keeps_vram h

/-- So does the write that lands before one. -/
theorem cerLandIn_vram {c c' : CerFull} {y : LandIn} (h : cerLandIn c y = ok c') :
    c'.vram = c.vram := by
  unfold cerLandIn cerLand at h
  keeps_vram h

theorem cerLDot_vram {c c' : CerFull} {y o} (h : cerLDot c y = ok (o, c')) : c'.vram = c.vram := by
  unfold cerLDot at h
  obtain ⟨c1, h1, h⟩ := bind_eq_ok h
  exact (cerDDot_vram h).trans (cerLandIn_vram h1)

/-- An M-cycle's dots keep VRAM. -/
theorem cerM_vram {c c' : CerFull} {y os} (h : cerM c y = ok (os, c')) : c'.vram = c.vram := by
  unfold cerM at h
  generalize mDotsC (lcdOn c.ppu) y = is at h
  induction is generalizing c os with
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
    exact cerLDot_vram hs

/-- So does a register's write. -/
theorem cerRegW_vram {c c' : CerFull} {w} (h : cerRegW c w = ok c') : c'.vram = c.vram := by
  unfold cerRegW cerWx cerRegOn cerOffW at h
  keeps_vram h

/-- And an OAM read. -/
theorem cerRead_vram {c c' : CerFull} {y a b} (h : cerRead c y a = ok (b, c')) :
    c'.vram = c.vram := by
  unfold cerRead at h
  keeps_vram h

/-- An M-cycle that writes no VRAM keeps the line's relation to it. -/
theorem vramCopy_cycle {l l' : NetLcdLine} {c c' : CerFull} {x : McIn}
    {y : CerMcIn} {os ps} (h : VramCopy c.vram l.blocks) (hn : netM l x = ok (os, l'))
    (hc : cerM c y = ok (ps, c')) : VramCopy c'.vram l'.blocks := by
  unfold VramCopy at *
  rw [cerM_vram hc, netM_vram hn]
  exact h

/-! ### Ceres's read of VRAM -/

/-! ### Ceres's VRAM locks, where the line's phase leaves them off -/

/-- In HBlank's relation, at the M-cycle's E, ceres's VRAM locks are off. -/
theorem hblank_vram_open {n : NetLine} {c : CerFull} (hr : RL .hblank n c)
    (hE : n.h.val % 8 = 1) :
    (locksOf c.ppu).vram_read_blocked = false ∧ (locksOf c.ppu).vram_write_blocked = false := by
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
    (locksOf c.ppu).vram_read_blocked = false ∧ (locksOf c.ppu).vram_write_blocked = false := by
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
    (locksOf p).vram_read_blocked = false ∧ (locksOf p).vram_write_blocked = false := by
  unfold ppu.display.glue.lcd.off_at at h
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok, lift] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨s, b1⟩, hsb, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b6, hb6, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hb1 : b1 = true := by tauto
  have hb6t : b6 = true := h.2
  subst hb1 hb6t
  have hst : p.pace.state = .LcdOn ∧ s = .LcdOn := by
    cases hs : p.pace.state <;> simp [hs] at hsb <;> simp_all
  obtain ⟨hp, rfl⟩ := hst
  have hr := (vram_lock hb6).1 (by simp [vramFree])
  have e : locksOf { pace := { p.pace with state := .LcdOn }, mode3 := p.mode3, core := p.core } = locksOf p :=
    locksOf_congr (by simp [hp]) rfl rfl rfl
  rwa [e] at hr

/-- On line 0 after the LCD is turned on, before its OAM lock, ceres's VRAM
locks are off. -/
theorem first_vram_open {n : NetLine} {c : CerFull} (hc : FirstC n c)
    (hs : c.ppu.pace.state = .FirstLine ∨ c.ppu.pace.state = .FirstLineOamLock) :
    (locksOf c.ppu).vram_read_blocked = false ∧ (locksOf c.ppu).vram_write_blocked = false := by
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
  ppu.vram.Ppu.read_vram c.ppu c.vram a

/-- Where mode 3 is low as the second dot ends and ceres's read lock is off,
the two sides read the same byte. -/
theorem vram_read_through {l l1 : NetLcdLine} {c : CerFull} {x : McIn} {a : U16} {o0 : Bool}
    (h0 : netDDotR l (x.dma 0, (x.write, (l.on, x.dots 0))) = ok (o0, l1))
    (hf : netFrees l1 (l.on, x.dots 1) = ok (true, true))
    (hm : c.ppu.core.model = .DmgB) (hlock : (locksOf c.ppu).vram_read_blocked = false)
    (hv : VramCopy c.vram l.blocks) (hlo : 32768 ≤ a.val) (hhi : a.val < 40960) :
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

/-- A write of VRAM on ceres's side and any other VRAM page on the netlist's
keeps the line's relation at the M-cycle's start: none of it reads a byte of
VRAM. -/
theorem rm_withVrams {l : NetLcdLine} {c : CerFull} (m : ppu.vram.Vram) (f : Nat → U8)
    (h : RM l c) : RM (withVram l f) { c with vram := m } := by
  obtain ⟨⟨k, hk⟩ | hd, ha⟩ := h
  · exact ⟨Or.inl ⟨k, by cases k <;> exact hk⟩, ha⟩
  · exact ⟨Or.inr hd, ha⟩

/-- Where both sides set the same byte of VRAM, the copy relation holds. -/
theorem vramCopy_write {m q : ppu.vram.Vram} {n : NetLine} {i : Nat} {v : U8}
    (hv : VramCopy m n) (hq : q.vbk = false)
    (hb : ∀ a, q.bytes.val[a]! = if a = i then v else m.bytes.val[a]!) :
    VramCopy q { n with vram := Function.update n.vram i v } := by
  refine ⟨hq, fun a ha => ?_⟩
  show q.bytes.val[a]! = Function.update n.vram i v a
  rw [hb a]
  by_cases h : a = i
  · simp [h]
  · simp [h, Function.update_of_ne h, hv.2 a ha]

end ceres_core.sketch.dmg.line
