import Sketch.DmgMode3Ceres
import Sketch.DmgLine
import Ceres.Bisim.VBlankGlue
open Aeneas Aeneas.Std Result

/-!
# Ceres's line in the outline's phases

`DmgLine.lean` gives the netlist's side of the line; this file gives
ceres's: its state between two dots (`CerFull`: the PPU, mode 3's loop and
the lead-in's restarts, which `CerLine` holds, the scan's model, and the
line's half dot, which the netlist's line holds too) and its dot
(`cerFullDot`), which takes its phase from that state:

- the scan, its half dot from `-7` to `161` on a visible line (the PPU's
  line short of VBlank's): the PPU's dot, the model's
  beside it on the Y the PPU's search reads (`model_dot`), the loop the
  PPU holds after it (`loopOr`: at the scan's end, mode 3's first);
- mode 3's states past it (`m3State`): ceres's line's dot (`cerLineDot`),
  on the dot input's mixer SCX (`dotIn`: the edges are the netlist's,
  which ceres's dot does not read);
- else HBlank, to the next line's scan: the PPU's dot, the model where the
  next scan starts from (`model_start`).

The dot gives whether the line was drawn in it, in mode 3 only. Its input
is the mixer's SCX alone: ceres's PPU reads VRAM and OAM from its own
state, and the CPU's other writes do not reach it (`window-armed-in-mode3`
and the other known differences take the rest).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue
open ceres_core.ppu.display.background.relation (Mode3Loop)
open ceres_core.ppu.display.objects.relation (CeresSide)
open ceres_core.ppu.display.glue (loop_of)

/-- Ceres's line between two dots: the PPU, mode 3's loop and the lead-in's
restarts (`CerLine`'s), the scan's model, and the line's half dot (the
netlist's line's `h`); and the dots the netlist's latch of LCDC still lags a
write ceres has taken (`LagAt`, a ghost: none of ceres's steps reads it). -/
structure CerFull where
  ppu : ppu.Ppu
  loop : Mode3Loop
  restarts : U8
  model : CeresSide
  mh : I32
  vram : ceres_core.ppu.vram.Vram
  lag : ℕ

/-- The line's next half dot: two on, past the line's end (`905`) the next
line's first (`-7`). -/
def nextH (h : I32) : Result I32 := do
  let a ← h + 2#i32
  ok (if a = 905#i32 then (-7)#i32 else a)

/-- `nextH` as a function (or, should it fail, the half dot as it was). -/
noncomputable def nextHOr (h : I32) : I32 :=
  haveI := Classical.propDecidable
  if hh : ∃ a, nextH h = ok a then hh.choose else h

theorem nextHOr_eq {h a : I32} (hh : nextH h = ok a) : nextHOr h = a := by
  have he : ∃ a, nextH h = ok a := ⟨a, hh⟩
  unfold nextHOr
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact Result.ok_injective (he.choose_spec.symm.trans hh)

/-- Short of the line's end, the next half dot is two on. -/
theorem nextHOr_val {h : I32} (h0 : -7 ≤ h.val) (h1 : h.val ≤ 901) :
    (nextHOr h).val = h.val + 2 := by
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hne : a ≠ 905#i32 := fun e => by rw [e] at hav; simp at hav; omega
  rw [nextHOr_eq (a := a) (by simp [nextH, ha, hne])]
  simpa using hav

/-- Mode 3's states: its first dot's, the loop's between two dots, and the
drawn line's (`HBlankStart`). -/
def m3State : ppu.display.state.State → Bool
  | .Mode3Start | .Mode3 | .Mode3Pixel | .Mode3ObjectWait | .Mode3ObjectFetch | .Mode3ObjectHigh
  | .Mode3WindowDelay | .Mode3ObjectAttributes | .Mode3ObjectLow | .HBlankStart
  | .FirstLineVramLock => true
  | _ => false

/-- The line's half dot in the scan, from its first edge to its last dot. -/
def inScan (h : I32) : Bool := decide (-7 ≤ h.val ∧ h.val ≤ 161)

/-- The loop the PPU holds (or, should it hold none, `l`). -/
noncomputable def loopOr (p : ppu.Ppu) (l : Mode3Loop) : Mode3Loop :=
  haveI := Classical.propDecidable
  if h : ∃ l', loop_of p = ok l' then h.choose else l

theorem loopOr_eq {p : ppu.Ppu} {l l' : Mode3Loop} (h : loop_of p = ok l') : loopOr p l = l' := by
  have he : ∃ l', loop_of p = ok l' := ⟨l', h⟩
  unfold loopOr
  rw [dite_eq_left_of_eq_true (eq_true he)]
  exact Result.ok_injective (he.choose_spec.symm.trans h)

/-- Ceres's line in mode 3. -/
def toLine (c : CerFull) : CerLine := ⟨c.ppu, c.loop, c.restarts, c.vram⟩

/-- Mode 3's dot input from the line's: the mixer's SCX (the edges any: the
netlist's, which ceres's dot does not read). -/
def dotIn (j : U8) : ceres_core.mode3.DotIn := (j, ceres_core.linedot.idleRise,
  ceres_core.linedot.idleRise)

/-- The scan's model's dot in ceres's: on the Y the PPU's search reads,
through the scan after the dot's first unit (as the scan's glue has it),
in the tail before it (as the tail's does). -/
def cerModel (c : CerFull) : Result CeresSide :=
  if c.mh.val ≤ 151 then do
    let (_, p1, _) ← ppu.display.Ppu.unit_start c.ppu noInts
    ppu.display.glue.scan.model_dot p1 c.model c.mh
  else ppu.display.glue.scan.model_dot c.ppu c.model c.mh

/-- The dots the netlist's latch lags after a dot of mode 3: one fewer, and
none after its first, which no write is under way in. -/
def nextLag (c : CerFull) : ℕ :=
  match (ceres_core.mode3.slept c.loop).state with
  | .Mode3Start | .FirstLineVramLock => 0
  | _ => c.lag - 1

/-- Ceres's dot over the whole line, its phase from the line's state. -/
noncomputable def cerFullDot (c : CerFull) (j : U8) : Result (Bool × CerFull) :=
  if inScan c.mh && decide (c.ppu.core.d.current_line.val < 144) then do
    let m ← cerModel c
    let (p', _) ← ppuDot c.vram c.ppu noInts
    let c' : CerFull := ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh, c.vram, 0⟩
    ok (false, c')
  else if m3State c.ppu.pace.state then do
    let (d, l) ← cerLineDot (toLine c) (dotIn j)
    ok (d, { c with ppu := l.ppu, loop := l.loop, restarts := l.restarts, mh := nextHOr c.mh,
                    vram := l.vram, lag := nextLag c })
  else do
    let (p', _) ← ppuDot c.vram c.ppu noInts
    let m ← ppu.display.glue.hblank.model_start p'
    ok (false, { c with ppu := p', model := m, mh := nextHOr c.mh })

/-- Ceres's line in mode 3 is the line's state's: past the scan, in mode
3's states, the line's dot is ceres's line's. -/
noncomputable def cerMode3 : CerMode3 cerFullDot where
  cl := toLine
  put c l := { c with ppu := l.ppu, loop := l.loop, restarts := l.restarts, mh := nextHOr c.mh,
                      vram := l.vram, lag := nextLag c }
  inD := dotIn
  dm c _ := ceres_core.glue.seenDma c.ppu
  M3 c := inScan c.mh = false ∧ m3State c.ppu.pace.state = true
  hGet _ l := by cases l; rfl
  hDot c j hm _ := by
    unfold cerFullDot
    simp only [hm.1, hm.2, Bool.false_and, Bool.false_eq_true, ↓reduceIte]
    rfl

/-- Ceres's dot in mode 3 beside the OAM DMA `jd.2`, its mixer's SCX `jd.1`:
ceres's line's, the PPU seeing the DMA and what it saw before put back. -/
noncomputable def cerM3Beside (c : CerFull) (jd : U8 × ppu.display.glue.dma.DmaSeen) :
    Result (Bool × CerFull) := do
  let (d, l) ← cerLineDotD (toLine c) (dotIn jd.1) jd.2
  ok (d, { c with ppu := l.ppu, loop := l.loop, restarts := l.restarts, mh := nextHOr c.mh,
                  vram := l.vram, lag := nextLag c })

/-- Ceres's line in mode 3 beside a DMA: as `cerMode3`, its dot `cerM3Beside`. -/
noncomputable def cerMode3D : CerMode3 cerM3Beside where
  cl := toLine
  put c l := { c with ppu := l.ppu, loop := l.loop, restarts := l.restarts, mh := nextHOr c.mh,
                      vram := l.vram, lag := nextLag c }
  inD jd := dotIn jd.1
  dm _ jd := jd.2
  M3 c := inScan c.mh = false ∧ m3State c.ppu.pace.state = true
  hGet _ l := by cases l; rfl
  hDot _ _ _ _ := rfl

/-! ### Ceres's dot in HBlank -/

open ceres_core.ppu.display.glue.hblank (hblank_at model_start)

/-- The scan's model where the next scan starts from (`model_start`). -/
def modelStart (p : ppu.Ppu) : CeresSide :=
  { latches := { p.core.d.oam_latches with x := 0#u8 }, read := 0#u8,
    first := Std.Array.make 10#usize [none, none, none, none, none, none, none, none, none, none],
    found := 0#usize }

theorem model_start_eq (p : ppu.Ppu) : model_start p = ok (modelStart p) := by
  simp [model_start, modelStart, ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref]

/-- HBlank's states are none of mode 3's. -/
theorem hblank_not_m3 {p : ppu.Ppu} (h : hblank_at p = ok true) :
    m3State p.pace.state = false := by
  obtain ⟨-, -, -, -, -, hst⟩ := hblank_facts h
  rcases hst with h | h | h | h | h | h | h | h <;> simp [m3State, h]

/-- Ceres's dot in HBlank, past the scan, from an HBlank dot's start: the
PPU's dot (`hblank_dot`), the model where the next scan starts from. -/
-- @assumes glue-memories-through-hooks
theorem cer_hblank (k : KaniHBlank) {c : CerFull} (j : U8) (hs : inScan c.mh = false)
    (hb : hblank_at c.ppu = ok true) :
    ∃ p' ints', ppuDot c.vram c.ppu noInts = ok (p', ints') ∧
      cerFullDot c j = ok (false, { c with ppu := p', model := modelStart p', mh := nextHOr c.mh }) ∧
      ((c.ppu.pace.state = .OamScanObject ∧ ppu.display.glue.scan.scan_at p' (modelStart p')
          (-3)#i32 = ok true) ∨
        (c.ppu.pace.state ≠ .OamScanObject ∧ hblank_at p' = ok true)) ∧
      (0 ≤ ceres_core.glue.lineClock c.ppu → ceres_core.glue.lineClock c.ppu ≤ 909 →
        ceres_core.glue.lineClock p' = ceres_core.glue.lineClock c.ppu + 2) ∧
      p'.core.d.oam_latches.y = c.ppu.core.d.oam_latches.y ∧
      OamKept c.ppu p' ∧
      ∃ L L' e e', ppu.display.glue.scan.line_of c.ppu = ok L ∧
        ppu.display.glue.scan.line_of p' = ok L' ∧
        ppu.display.glue.hblank.ends_line c.ppu.pace.state = ok e ∧
        ppu.display.glue.hblank.ends_line p'.pace.state = ok e' ∧ L'.tall = L.tall ∧
        L'.ly.val = L.ly.val + (if e && !e' then 1 else 0) := by
  obtain ⟨p', ints', hd, hcase, htk, hlat, hok, hline⟩ := hblank_dot (vram := c.vram) k hb noInts
  have hm3 := hblank_not_m3 hb
  refine ⟨p', ints', hd, ?_, ?_, htk, hlat.1, hok, hline⟩
  · unfold cerFullDot
    simp [hs, hm3, hd, model_start_eq]
  · rcases hcase with ⟨hst, m, hm, hsa⟩ | hn
    · rw [model_start_eq] at hm
      obtain rfl := Result.ok_injective hm
      exact Or.inl ⟨hst, hsa⟩
    · exact Or.inr hn

/-! ### Ceres's dot in the scan -/

open ceres_core.ppu.display.glue.scan (scan_at tail_at tail_from model_dot mode3_start_at)

/-- A PPU dot that goes through has run its first unit. -/
theorem ppuDot_unit_start {vram} {p p' : ppu.Ppu} {ints ints'}
    (h : ppuDot vram p ints = ok (p', ints')) :
    ∃ r p1 i1, ppu.display.Ppu.unit_start p ints = ok (r, p1, i1) := by
  unfold ppuDot ppu.display.Ppu.run_display at h
  obtain ⟨⟨q, iq⟩, hq, -⟩ := bind_eq_ok h
  obtain ⟨⟨r, p1, i1⟩, hu, -⟩ := bind_eq_ok hq
  exact ⟨r, p1, i1, hu⟩

/-- At the line's first two dots (`-7`, `-5`) the model reads nothing. -/
theorem model_dot_lead {p : ppu.Ppu} {c : CeresSide} {h : I32} (hh : h.val = -7 ∨ h.val = -5) :
    model_dot p c h = ok c := by
  unfold model_dot
  obtain ⟨i, hi, hiv⟩ := ceres_core.scan.i32_add (x := h) (y := 4#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨z, hz, hzv⟩ := ceres_core.scan.spec_ok_exists (IScalar.rem_spec i (y := 4#i32) (by simp))
  have hz1 : z ≠ 1#i32 := by
    intro e
    rw [e] at hzv
    simp at hiv hzv
    rcases hh with hh | hh <;> rw [hh] at hiv <;> rw [hiv] at hzv <;> simp at hzv
  simp [hi, hz, hz1]

/-- Ceres's dot at the line's first two dots: still HBlank's glue on the
PPU (`hblank_dot`), the model, which reads nothing, as it was. -/
-- @assumes glue-memories-through-hooks
theorem cer_scan_lead (k : KaniHBlank) {c : CerFull} (j : U8) (hh : c.mh.val = -7 ∨ c.mh.val = -5)
    (hb : hblank_at c.ppu = ok true) :
    ∃ p' ints', ppuDot c.vram c.ppu noInts = ok (p', ints') ∧
      cerModel c = ok c.model ∧
      cerFullDot c j = ok (false, ⟨p', loopOr p' c.loop, 0#u8, c.model, nextHOr c.mh, c.vram, 0⟩) ∧
      ((c.ppu.pace.state = .OamScanObject ∧ ppu.display.glue.scan.scan_at p' (modelStart p')
          (-3)#i32 = ok true) ∨
        (c.ppu.pace.state ≠ .OamScanObject ∧ hblank_at p' = ok true)) ∧
      (0 ≤ ceres_core.glue.lineClock c.ppu → ceres_core.glue.lineClock c.ppu ≤ 909 →
        ceres_core.glue.lineClock p' = ceres_core.glue.lineClock c.ppu + 2) ∧
      p'.core.d.oam_latches.y = c.ppu.core.d.oam_latches.y ∧
      OamKept c.ppu p' ∧
      ∃ L L' e e', ppu.display.glue.scan.line_of c.ppu = ok L ∧
        ppu.display.glue.scan.line_of p' = ok L' ∧
        ppu.display.glue.hblank.ends_line c.ppu.pace.state = ok e ∧
        ppu.display.glue.hblank.ends_line p'.pace.state = ok e' ∧ L'.tall = L.tall ∧
        L'.ly.val = L.ly.val + (if e && !e' then 1 else 0) := by
  obtain ⟨p', ints', hd, hcase, htk, hlat, hok, hline⟩ := hblank_dot (vram := c.vram) k hb noInts
  obtain ⟨r, p1, i1, hu⟩ := ppuDot_unit_start hd
  have hs : inScan c.mh = true := by
    simp only [inScan, decide_eq_true_eq]
    omega
  have hmodel : cerModel c = ok c.model := by
    unfold cerModel
    have : c.mh.val ≤ 151 := by omega
    simp only [this, ↓reduceIte, hu, bind_ok]
    exact model_dot_lead hh
  have hvis := (hblank_line hb).1
  refine ⟨p', ints', hd, hmodel, ?_, ?_, htk, hlat.1, hok, hline⟩
  · unfold cerFullDot
    simp [hs, hvis, hmodel, hd]
  · rcases hcase with ⟨hst, m, hm, hsa⟩ | hn
    · rw [model_start_eq] at hm
      obtain rfl := Result.ok_injective hm
      exact Or.inl ⟨hst, hsa⟩
    · exact Or.inr hn

/-- Two half dots on, short of the line's end, by `h + 2`. -/
theorem nextHOr_of {h h2 : I32} (hh : h + 2#i32 = ok h2) (hne : h2.val ≠ 905) : nextHOr h = h2 := by
  have : h2 ≠ 905#i32 := fun e => hne (by rw [e]; rfl)
  exact nextHOr_eq (by simp [nextH, hh, this])

/-- Ceres's dot through the scan's reads: the PPU's (`scan_dot`), the
model's beside it on the Y the PPU's search reads after the dot's first
unit, into the next dot's start, the line drawn and OAM as they were. -/
-- @assumes glue-memories-through-hooks
theorem cer_scan_mid (k : KaniScanGlue) {c : CerFull} (j : U8)
    (hh : -3 ≤ c.mh.val ∧ c.mh.val ≤ 151) (hsa : scan_at c.ppu c.model c.mh = ok true) :
    ∃ m p' ints', cerModel c = ok m ∧ ppuDot c.vram c.ppu noInts = ok (p', ints') ∧
      cerFullDot c j = ok (false, ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh, c.vram, 0⟩) ∧
      scan_at p' m (nextHOr c.mh) = ok true ∧
      ppu.display.glue.scan.line_of p' = ppu.display.glue.scan.line_of c.ppu ∧
      OamKept c.ppu p' ∧
      ∃ p1 i1, ppu.display.Ppu.unit_start c.ppu noInts = ok (true, p1, i1) ∧
        model_dot p1 c.model c.mh = ok m ∧
        ppu.display.glue.scan.line_of p1 = ppu.display.glue.scan.line_of c.ppu ∧
        OamKept c.ppu p1 ∧
        ∀ gx, ppu.display.glue.scan.ghost_at c.ppu c.model gx = ok true →
          ∃ gx', ppu.display.glue.scan.ghost_dot p1 c.model gx c.mh = ok gx' ∧
            ppu.display.glue.scan.ghost_at p' m gx' = ok true := by
  obtain ⟨p1, i1, m, h2, p', ints', -, hu, hm, -, hh2, hd, hsa', hl1, hl', hok1, hok', -⟩ :=
    scan_dot (vram := c.vram) k (scan_next hsa hh.2) noInts (Std.Array.repeat 40#usize 0#u8)
  have hv := ceres_core.mode3.i32_add_val hh2
  have hn : nextHOr c.mh = h2 := nextHOr_of hh2 (by simp at hv; omega)
  have hs : inScan c.mh = true := by
    simp only [inScan, decide_eq_true_eq]
    omega
  have hmodel : cerModel c = ok m := by
    unfold cerModel
    simp [hh.2, hu, hm]
  have hvis := scan_at_line hsa
  refine ⟨m, p', ints', hmodel, hd, ?_, hn ▸ hsa', hl', hok', p1, i1, hu, hm, hl1, hok1, ?_⟩
  · unfold cerFullDot
    simp [hs, hvis, hmodel, hd]
  · intro gx hg
    obtain ⟨q1, j1, m', h2', q', j', gx', hu', hm', hg', -, hd', -, -, -, -, -, hgh⟩ :=
      scan_dot (vram := c.vram) k (scan_next hsa hh.2) noInts gx
    rw [hu] at hu'
    obtain ⟨rfl, rfl⟩ : p1 = q1 ∧ i1 = j1 := by simp_all
    rw [hm] at hm'
    obtain rfl := Result.ok_injective hm'
    rw [hd] at hd'
    obtain ⟨rfl, rfl⟩ : p' = q' ∧ ints' = j' := by simp_all
    exact ⟨gx', hg', hgh hg⟩

/-- Ceres's dot through the scan's tail, from its last read: the PPU's
(`tail_dot`), the model's beside it on the PPU at the dot's start, into the
tail's next dot or mode 3's start, the line drawn and OAM as they were. -/
-- @assumes glue-memories-through-hooks
theorem cer_scan_tail (k : KaniScanTail) {c : CerFull} (j : U8)
    (hh : 153 ≤ c.mh.val ∧ c.mh.val ≤ 161) (ht : tail_from c.ppu c.model c.mh = ok true) :
    ∃ m p' ints', cerModel c = ok m ∧ model_dot c.ppu c.model c.mh = ok m ∧
      ppuDot c.vram c.ppu noInts = ok (p', ints') ∧
      cerFullDot c j = ok (false, ⟨p', loopOr p' c.loop, 0#u8, m, nextHOr c.mh, c.vram, 0⟩) ∧
      ((c.mh = 161#i32 ∧ mode3_start_at p' m = ok true) ∨
        (c.mh ≠ 161#i32 ∧ tail_at p' m (nextHOr c.mh) = ok true)) ∧
      ppu.display.glue.scan.line_of p' = ppu.display.glue.scan.line_of c.ppu ∧
      OamKept c.ppu p' ∧
      ∀ gx, ppu.display.glue.scan.ghost_at c.ppu c.model gx = ok true →
        ∃ gx', ppu.display.glue.scan.ghost_dot c.ppu c.model gx c.mh = ok gx' ∧
          ppu.display.glue.scan.ghost_at p' m gx' = ok true := by
  obtain ⟨m, p', ints', -, hm, -, hd, hcase, hl', hok', -⟩ :=
    ceres_core.glue.tail_dot (vram := c.vram) k ht noInts (Std.Array.repeat 40#usize 0#u8)
  have hs : inScan c.mh = true := by
    simp only [inScan, decide_eq_true_eq]
    omega
  have hmodel : cerModel c = ok m := by
    unfold cerModel
    have : ¬ c.mh.val ≤ 151 := by omega
    simp [this, hm]
  have hvis := tail_from_line ht
  refine ⟨m, p', ints', hmodel, hm, hd, ?_, ?_, hl', hok', ?_⟩
  rotate_right
  · intro gx hg
    obtain ⟨m', q', j', gx', hm', hg', hd', -, -, -, hgh⟩ := ceres_core.glue.tail_dot
      (vram := c.vram) k ht noInts gx
    rw [hm] at hm'
    obtain rfl := Result.ok_injective hm'
    rw [hd] at hd'
    obtain ⟨rfl, rfl⟩ : p' = q' ∧ ints' = j' := by simp_all
    exact ⟨gx', hg', hgh hg⟩
  · unfold cerFullDot
    simp [hs, hvis, hmodel, hd]
  · rcases hcase with h161 | ⟨hne, h2, hh2, hta⟩
    · exact Or.inl h161
    · have hv := ceres_core.mode3.i32_add_val hh2
      exact Or.inr ⟨hne, by rw [nextHOr_of hh2 (by simp at hv; omega)]; exact hta⟩


/-! ### Ceres's dot in VBlank -/

/-- VBlank's states, and line 143's end's, are none of mode 3's. -/
theorem vblank_not_m3 {p : ppu.Ppu} (h : ppu.display.glue.vblank.vblank_at p = ok true) :
    m3State p.pace.state = false := by
  obtain ⟨-, -, -, -, hst, -⟩ := vblank_facts h
  rcases hst with h | h | h | h | h | h | h | h | h | h | h | h | h | h <;> simp [m3State, h]

/-- Ceres's dot from the last visible line's end to line 0's start, its
scan branch not taken: the PPU's dot (`vblank_dot`), the model where the
next scan starts from. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem cer_vblank (k : KaniVBlank) {c : CerFull} (j : U8)
    (hs : (inScan c.mh && decide (c.ppu.core.d.current_line.val < 144)) = false)
    (hv : ppu.display.glue.vblank.vblank_at c.ppu = ok true) :
    ∃ p' ints', ppuDot c.vram c.ppu noInts = ok (p', ints') ∧
      cerFullDot c j =
        ok (false, { c with ppu := p', model := modelStart p', mh := nextHOr c.mh }) ∧
      ((c.ppu.pace.state = .FrameEnd ∧ c.ppu.pace.wait = 1#i32 ∧ hblank_at p' = ok true) ∨
        (¬ (c.ppu.pace.state = .FrameEnd ∧ c.ppu.pace.wait = 1#i32) ∧
          ppu.display.glue.vblank.vblank_at p' = ok true)) ∧
      ceres_core.glue.lineClock p' = (ceres_core.glue.lineClock c.ppu + 2) % 912 ∧
      OamKept c.ppu p' ∧
      ∃ L L', ppu.display.glue.scan.line_of c.ppu = ok L ∧
        ppu.display.glue.scan.line_of p' = ok L' ∧ L'.tall = L.tall ∧
        L'.ly.val = (if ceres_core.glue.lineClock c.ppu = 896 then
          (if L.ly.val < 153 then L.ly.val + 1 else 0) else L.ly.val) := by
  obtain ⟨p', ints', hd, hcase, htk, -, hok, hline⟩ := vblank_dot (vram := c.vram) k hv noInts
  have hm3 := vblank_not_m3 hv
  refine ⟨p', ints', hd, ?_, hcase, htk, hok, hline⟩
  unfold cerFullDot
  simp [hs, hm3, hd, model_start_eq]

end ceres_core.sketch.dmg.line
