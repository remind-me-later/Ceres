import Sketch.DmgLatchLayer
import Sketch.DmgDma

/-!
# OAM's latches level, and beside an OAM DMA

HBlank's and VBlank's dots again (`DmgLatchLayer.lean`), for what the scan
beside an OAM DMA needs of the latches it starts from: both stages of each
side's, equal to ceres's (`LatchedEq`). A dot whose second edge has the CPU
off OAM's page brings the netlist's second latches level with the first
(`latch_rest_level`), and a DMA's dots keep them as they are on both sides
(`latch_rest_dma`).
-/

open Aeneas Aeneas.Std Result

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue.hblank (hblank_at)
open ceres_core.ppu.display.glue.vblank (vblank_at)
open ceres_core.ppu.display.glue.dma (DmaSeen)
open ceres_core.ppu.display.objects.relation (scan_ended fetch_hold settle_out)
open ceres_core.ppu.display.background.relation.latches
open ceres_core.mode3 (Holds OffOam)

/-- Both sides' latches alike, the netlist's second ones as `hold` has them. -/
def LatchedAt (hold : Bool) (n : NetLine) (c : CerFull) : Prop :=
  ∃ y x, ppu.display.glue.latches_of c.ppu = ok (y, x) ∧
    Holds n.side.latches y hold ∧ Holds n.odd x hold

/-- Alike in both stages: the netlist's first and second latches are
ceres's. -/
abbrev LatchedEq (n : NetLine) (c : CerFull) : Prop := LatchedAt false n c

theorem latchedH_iff (n : NetLine) (c : CerFull) : LatchedH n c ↔ ∃ hold, LatchedAt hold n c :=
  ⟨fun ⟨y, x, hold, h⟩ => ⟨hold, y, x, h⟩, fun ⟨hold, y, x, h⟩ => ⟨y, x, hold, h⟩⟩

theorem LatchedEq.both {n : NetLine} {c : CerFull} (h : LatchedEq n c) :
    ∃ y x, ppu.display.glue.latches_of c.ppu = ok (y, x) ∧
      (n.side.latches.first = y ∧ n.side.latches.second = y) ∧
      (n.odd.first = x ∧ n.odd.second = x) := by
  obtain ⟨y, x, hlt, he, ho⟩ := h
  exact ⟨y, x, hlt, ⟨he.1, he.2 rfl⟩, ho.1, ho.2 rfl⟩

/-- HBlank's and VBlank's netlist: between dots, its pipeline at rest. -/
theorem rl_rest_net {k : Phase} (hk : k = .hblank ∨ k = .vblank) {n : NetLine} {c : CerFull}
    (hr : RL k n c) : n.h.val % 2 = 1 ∧ ceres_core.rest.HRest n.pipe := by
  rcases hk with rfl | rfl
  · obtain ⟨hp, hs, -⟩ := hr
    exact ⟨hs.2.1, hp⟩
  · obtain ⟨hp, hs, -⟩ := hr
    exact ⟨hs.2.1, hp⟩

/-- At rest the sprite fetch holds nothing. -/
theorem rest_fetch_hold {p : ceres_netlist.render_edge.NetPipeline} (h : p.mode3 = false) :
    fetch_hold p = ok false := by
  simp [fetch_hold, h, lift]

theorem latches_of_dot {p p' : ppu.Ppu} {v : U8 × U8}
    (h : ppu.display.glue.latches_of p = ok v)
    (hy : p'.core.d.oam_latches.y = p.core.d.oam_latches.y)
    (hx : p'.core.d.oam_latches.x = p.core.d.oam_latches.x) :
    ppu.display.glue.latches_of p' = ok v := by
  unfold ppu.display.glue.latches_of at h ⊢
  simp only [ppu.Ppu.Insts.CoreOpsDerefDerefPpuCore.deref, bind_ok] at h ⊢
  rw [hy, hx]
  exact h

/-- A dot of HBlank or VBlank with the latches closed keeps them as they
are. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem latch_rest_at (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kHB : KaniHBlank) (kV : KaniVBlank)
    {k : Phase} (hk : k = .hblank ∨ k = .vblank)
    {n n' : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {o p hold : Bool}
    (hr : RL k n c) (hl : LatchedAt hold n c)
    (hd : lineDotDL n i false = ok (o, n')) (hcf : cerFullDot c j = ok (p, c'))
    (hq : NoRead c i) : LatchedAt hold n' c' := by
  obtain ⟨y, x, hlt, he, ho⟩ := hl
  obtain ⟨hse, hlo, hhi⟩ := rl_ended (by rcases hk with h | h <;> simp [h]) hr
  obtain ⟨hodd, hp, p', ints', -, hc', hy, hx⟩ := rest_facts kHB kV hk hr hcf
  obtain ⟨⟨a, b⟩, -⟩ := net_rest_latches kE kEnd kH hse hodd hlo hhi hp hq.1 hq.2.1 hd he ho
  exact ⟨y, x, latches_of_dot hlt (hc' ▸ hy) (hc' ▸ hx), a, b⟩

/-- A dot of HBlank or VBlank whose second edge has the CPU off OAM's page
brings the second latches level with the first. -/
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem latch_rest_level (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    (kHB : KaniHBlank) (kV : KaniVBlank)
    {k : Phase} (hk : k = .hblank ∨ k = .vblank)
    {n n' : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {o p : Bool}
    (hr : RL k n c) (hl : LatchedH n c)
    (hd : lineDotDL n i false = ok (o, n')) (hcf : cerFullDot c j = ok (p, c'))
    (hq : NoRead c i) (hoff : OffOam i.2.1.2.addr) :
    LatchedEq n' c' ∧ n'.reading = false := by
  obtain ⟨y, x, hold, hlt, he, ho⟩ := hl
  obtain ⟨hse, hlo, hhi⟩ := rl_ended (by rcases hk with h | h <;> simp [h]) hr
  obtain ⟨hodd, hp, p', ints', -, hc', hy, hx⟩ := rest_facts kHB kV hk hr hcf
  let P := fun e o (_ : Bool) => Holds e y hold ∧ Holds o x hold
  let Q := fun e o (rd : Bool) => Holds e y false ∧ Holds o x false ∧ rd = false
  obtain ⟨⟨a, b, rd⟩, -⟩ := net_rest_dot (P0 := P) (P1 := P) (P2 := Q) kE kEnd kH hse hodd
      hlo hhi hp hd (by
        intro net odd eb ob p ix h res hline hs _ hf hP
        obtain ⟨_, a, b, -⟩ := line_latches_rest hline hs hf hq.1 (Or.inl rfl)
        exact ⟨holds_settle a hP.1, holds_settle b hP.2⟩) (by
        intro net odd eb ob rd p ix h res hline hs hm hf hP
        obtain ⟨pc, a, b, hpc, hrd⟩ := line_latches_rest hline hs hf hq.2.1 (Or.inl rfl)
        obtain rfl := hpc rfl hoff (rest_fetch_hold hm)
        simp [settle_out] at a b
        rw [← a, ← b]
        exact ⟨⟨hP.1.1, fun _ => hP.1.1⟩, ⟨hP.2.1, fun _ => hP.2.1⟩, hrd hoff⟩)
      ⟨he, ho⟩
  exact ⟨⟨y, x, latches_of_dot hlt (hc' ▸ hy) (hc' ▸ hx), a, b⟩, rd⟩

/-! ### Beside an OAM DMA

The netlist's dot runs the DMA's run (`netDDotR`). Its latches would open on
the byte the DMA's source drives only as a CPU read of OAM ends, so with the
CPU off OAM's page, and none read just before (`reading`), they take nothing.
Ceres's PPU leaves its latches alone beside a DMA, which its claims have. -/

/-- The netlist's latches through a dot beside a DMA's run. -/
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem net_rest_dma (kE : ceres_core.rest.KaniScanEnded)
    (kEnd : ceres_core.rest.KaniRestEnd) (kH : ceres_core.rest.KaniRestHBlank)
    {n n' : NetLine} {i : LineIn} {o r : Bool} {y x hold}
    (hse : scan_ended n.side.scan = ok true) (hodd : n.h.val % 2 = 1)
    (hlo : ceres_core.rest.EndedAt n.line n.h) (hhi : n.h.val ≤ 903)
    (hp : ceres_core.rest.HRest n.pipe)
    (h1 : OffOam i.2.1.1.addr) (h2 : OffOam i.2.1.2.addr) (hrd : n.reading = false)
    (hd : lineDotDL n i r = ok (o, n'))
    (he : Holds n.side.latches y hold) (ho : Holds n.odd x hold) :
    (Holds n'.side.latches y hold ∧ Holds n'.odd x hold) ∧ n'.reading = false := by
  let P := fun e o (rd : Bool) => Holds e y hold ∧ Holds o x hold ∧ rd = false
  obtain ⟨⟨a, b, c⟩, -⟩ := net_rest_dot (P0 := P) (P1 := P) (P2 := P) kE kEnd kH hse hodd
      hlo hhi hp hd (by
        intro net odd eb ob p ix h res hline hs _ hf hP
        obtain ⟨_, a, b, -, hr⟩ := line_latches_rest hline hs hf (Or.inl h1) (Or.inr hP.2.2)
        exact ⟨holds_settle a hP.1, holds_settle b hP.2.1, hr h1⟩) (by
        intro net odd eb ob rd p ix h res hline hs _ hf hP
        obtain ⟨_, a, b, -, hr⟩ := line_latches_rest hline hs hf (Or.inl h2) (Or.inr hP.2.2)
        exact ⟨holds_settle a hP.1, holds_settle b hP.2.1, hr h2⟩)
      ⟨he, ho, hrd⟩
  exact ⟨⟨a, b⟩, c⟩

/-- Ceres's dot of HBlank or VBlank beside a DMA keeps its latches. -/
-- @assumes dma-seen-is-input
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
theorem cer_beside_latches (kHB : KaniHBlank) (kV : KaniVBlank) {k : Phase}
    (hk : k = .hblank ∨ k = .vblank) {n : NetLine} {c c' : CerFull} {d : DmaSeen} {p : Bool}
    {v : U8 × U8} (hr : RL k n c) (hl : ppu.display.glue.latches_of c.ppu = ok v)
    (hc : cerBeside c d = ok (p, c')) : ppu.display.glue.latches_of c'.ppu = ok v := by
  have done : ∀ q ints (p' : ppu.Ppu), ppuDot (putDma c.ppu d) noInts = ok (q, ints) →
      p' = putDma q (seenDma c.ppu) →
      p'.core.d.oam_latches.y = c.ppu.core.d.oam_latches.y →
      p'.core.d.oam_latches.x = c.ppu.core.d.oam_latches.x →
      ppu.display.glue.latches_of c'.ppu = ok v := by
    intro q ints p' hq e hy hx
    unfold cerBeside at hc
    rw [hq, bind_ok] at hc
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
    subst e
    exact latches_of_dot hl hy hx
  have hblank : hblank_at c.ppu = ok true → ppu.display.glue.latches_of c'.ppu = ok v := by
    intro hb
    obtain ⟨q, i', hq, -, p', e, -, -, hlat, -⟩ := hblank_beside kHB hb noInts d
    exact done q i' p' hq e hlat.1 hlat.2
  rcases hk with rfl | rfl
  · obtain ⟨-, -, -, hb, -⟩ := hr
    exact hblank hb
  · obtain ⟨-, -, -, hvi, -⟩ := hr
    rcases hvi with hv | ⟨-, -, hb⟩
    · obtain ⟨q, i', hq, -, p', e, -, -, hlat, -⟩ := vblank_beside kV hv noInts d
      exact done q i' p' hq e hlat.1 hlat.2
    · exact hblank hb

/-- A dot of HBlank or VBlank beside a DMA, its write taken first, keeps the
latches alike on both sides. -/
-- @assumes dma-seen-is-input
-- @assumes glue-memories-through-hooks
-- @assumes vblank-present-frame
-- @assumes scan-outputs
-- @assumes pipeline-rests
theorem latch_rest_dma (kE : ceres_core.rest.KaniScanEnded) (kEnd : ceres_core.rest.KaniRestEnd)
    (kH : ceres_core.rest.KaniRestHBlank) (kHB : KaniHBlank) (kV : KaniVBlank)
    {k : Phase} (hk : k = .hblank ∨ k = .vblank)
    {n : NetLcdLine} {c c' : CerFull} {w : Option OamWr} {d : DmaSeen} {i : LineIn} {n' : NetLine}
    {o p hold : Bool}
    (hr : RL k (netPut n w).blocks (cerPut c w)) (hl : LatchedAt hold n.blocks c)
    (h1 : OffOam i.2.1.1.addr) (h2 : OffOam i.2.1.2.addr) (hrd : n.blocks.reading = false)
    (hd : lineDotDL (netPut n w).blocks i true = ok (o, n'))
    (hc : cerBeside (cerPut c w) d = ok (p, c')) :
    LatchedAt hold n' c' ∧ n'.reading = false := by
  obtain ⟨y, x, hlt, he, ho⟩ := hl
  have hn : (netPut n w).blocks.side.latches = n.blocks.side.latches ∧
      (netPut n w).blocks.odd = n.blocks.odd ∧ (netPut n w).blocks.reading = n.blocks.reading := by
    cases w with
    | none => exact ⟨rfl, rfl, rfl⟩
    | some v =>
      simp only [netPut, netWrite_blocks, netWriteB]
      split_ifs <;> exact ⟨rfl, rfl, rfl⟩
  have hcl : ppu.display.glue.latches_of (cerPut c w).ppu = ok (y, x) := by
    cases w with
    | none => exact hlt
    | some v => exact latches_of_dot hlt rfl rfl
  obtain ⟨hse, hlo, hhi⟩ := rl_ended (by rcases hk with h | h <;> simp [h]) hr
  obtain ⟨hodd, hp⟩ := rl_rest_net hk hr
  obtain ⟨⟨a, b⟩, m⟩ := net_rest_dma kE kEnd kH hse hodd hlo hhi hp h1 h2 (hn.2.2.trans hrd) hd
    (hn.1 ▸ he) (hn.2.1 ▸ ho)
  exact ⟨⟨y, x, cer_beside_latches kHB kV hk hr hcl hc, a, b⟩, m⟩

end ceres_core.sketch.dmg.line
