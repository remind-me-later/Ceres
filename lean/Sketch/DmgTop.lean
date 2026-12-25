import Sketch.DmgHeld
open Aeneas Aeneas.Std Result
open ceres_core ceres_core.bisim ceres_core.timer_if ceres_core.dma ceres_core.lcd

/-!
# The whole DMG

The bus's M-cycle (`dmg_blocks_steps`) closed around the SM83's step
(`cpu_driver`): `dmg_agrees_cpu_map`, the top theorem.

Beside the relation of the two machines it carries what the netlist's line and
ceres's mixer hold (`LineHeld`, `DmgHeld.lean`), which the registers' writes keep
but where the line drops one (`KReg`). With it a start of mode 3 has the
registers its latches ask for, so what is left of the start's known difference
is `StartLeft` (`DmgStart.lean`), not `FedStartK`.

An M-cycle's registers are those of the access the probe found, and what the
line holds is ready for the access the CPU then makes: the two are one as far as
the line takes them (`probe_is_next`).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.sketch ceres_core.glue ceres_core.linedot ceres_core.cpu
open ceres_core.ppu.display.glue.dma (DmaSeen)

section

variable {X : Type}
variable {An Ac AON AOC : Type}
variable {apuN : An → CpuOut → Result (AON × An)} {apuC : Ac → CpuOut → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → CpuOut → CpuOut → Prop} {RA : An → Ac → Prop}
variable {bytesC : CpuOut × (DmaCOut × bus_side.SideOut) → U8 × Option U8}

/-- The netlist's bus as the top theorem has it: the CPU's access split among the
blocks by the address map (`decodeN`, `sideOf`), its writes to OAM and VRAM the
line's from it (`oamWriteOf`, `vramWriteOf`), and the bus side in the memory's
place with the DMA's read of the board (`busMemN`). -/
noncomputable abbrev topBusN {Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (apuN : An → CpuOut → Result (AON × An)) :=
  busAhead (X := X) lineRegN netSVF
    (lineDmaF lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1)
      (fun a => freeAt a.1.1) boardByte)
    (dmaMemN decodeN (busMemN board image)) (per3N decodeN) (noSide (A := CpuOut))
    (noJoy (A := CpuOut) (X := X)) apuN

/-- Ceres's (`decodeC`, `busMemC`). -/
noncomputable abbrev topBusC {Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (bytesC : CpuOut × (DmaCOut × bus_side.SideOut) → U8 × Option U8)
    (apuC : Ac → CpuOut → Result (AOC × Ac)) :=
  busAhead (X := X) lineRegC cerSVD
    (lineDmaC lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1) boardByte bytesC)
    (dmaMemC decodeC (busMemC board image)) (per3C decodeC) (noSide (A := CpuOut))
    (noJoy (A := CpuOut) (X := X)) apuC

/-- The bus's known differences, those of mode 3's start the ones the line leaves
(`StartLeft`). -/
-- @composes
def topBusK {Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (bytesC : CpuOut × (DmaCOut × bus_side.SideOut) → U8 × Option U8)
    (KApu : An → Ac → CpuOut → CpuOut → Prop) :=
  busAheadK (X := X) lineRegN lineRegC netSVF cerSVD
    (lineDmaF lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1)
      (fun a => freeAt a.1.1) boardByte)
    (lineDmaC lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1) boardByte bytesC)
    (dmaMemN decodeN (busMemN board image)) (dmaMemC decodeC (busMemC board image))
    (per3N decodeN) (per3C decodeC) (noSide (A := CpuOut)) (noSide (A := CpuOut))
    (noJoy (A := CpuOut) (X := X)) (noJoy (A := CpuOut) (X := X))
    (KSVF · · · · StartLeft) (dmaMemK decodeN decodeC busMemK) (per3K decodeN decodeC)
    (fun _ _ _ _ => False) (fun _ _ _ _ => False) KApu

-- Else the closure's unification unfolds it to the bits it reads.
attribute [local irreducible] KReg in
/-- The whole DMG agrees: `dmg_blocks_steps` closed around the SM83's step, its
known differences `KCpu` on the zeros' M-cycle and on the real one. The byte the
CPU reads is taken from the block the address map names (`readOfN`, `readOfC`):
OAM's page and VRAM the line's (`lineReadOf` its address, `lineRead` its
byte), the bus side's own and the board's from the bus side. What stands for
the read is the blocks still abstract: the APU's read, a function of its
output, alike where those are (`hApuRead`). The line's registers (LCDC,
render's) are its own (`lineRegN`, `lineRegC`), alike on related lines
(`lineReg_alike`).

The machines start related, and the netlist's line holding what `LineHeld` says,
for the first access. A write to a PPU register that no block takes is a known
difference (`KReg`), and so is a CPU access of the board beside the DMA's read of
it (`busMemK`). -/
-- @assumes mapping-lcd-switch-dot
-- @assumes mapping-oam-write
-- @assumes mapping-oam-read
-- @assumes mapping-dma-external-read
-- @assumes cpu-board-access-beside-dma
-- @assumes sm83-instruction-agrees
-- @assumes sm83-stages-agree
-- @assumes sm83-reads-ahead-free
theorem dmg_agrees_cpu_map (kc : KaniClaims)
    {Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (hApu : Steps apuN apuC RAccEq RAO KApu RA)
    (apuReadN : AON → U8) (apuReadC : AOC → U8)
    (hApuRead : ∀ o p, RAO o p → apuReadN o = apuReadC p) :
    ∀ n c, RCpu n.1 c.1 →
      (((((RSV n.2.1.1.1.1.1 c.2.1.1.1.1.1 ∧
        (memory.dma.relation.related n.2.1.1.1.1.2.1 c.2.1.1.1.1.2.1 = ok true ∧
          bus_side.SideRelated n.2.1.1.1.1.2.2 c.2.1.1.1.1.2.2)) ∧
        periph.PR n.2.1.1.1.2 c.2.1.1.1.2) ∧ True) ∧
        True) ∧ RA n.2.2 c.2.2) →
      LineHeld (cpuOutN n.1 ()).1 n.2.1.1.1.1.1 c.2.1.1.1.1.1 →
      Agree
        (closeAhead cpuOutN aheadOf Ahead.hold (cpuNextN (readOfN id apuReadN))
          (topBusN (X := X) board image apuN))
        (closeAhead cpuOutC aheadOf Ahead.hold (cpuNextC (readOfC id apuReadC))
          (topBusC (X := X) board image bytesC apuC))
        (fun x y => x = y)
        (BusOut (fun o p => DmaOut o.1 p.1 ∧ o.2 = p.2) periph.PerOut (fun _ _ => True)
          (fun _ _ => True) RAO)
        (fun s t x y => KReg t.2.1.1.1.1.1.1.ppu.core (cpuOutC t.1 ()) ∨
          closeAheadKD cpuOutN cpuOutC aheadOf aheadOf Ahead.hold Ahead.hold
            (cpuNextN (readOfN id apuReadN)) (cpuNextC (readOfC id apuReadC))
            (topBusN (X := X) board image apuN) (topBusC (X := X) board image bytesC apuC)
            (topBusK (X := X) board image bytesC KApu)
            (fun dn dc _ => KCpu dn dc zeroIn zeroIn)
            (KCpuIn (readOfN id apuReadN) (readOfC id apuReadC)) s t x y) n c := by
  have hLD := line_dots kc.toLineKani kc.dmaScan
  have hread := read_alike (Lk := U16 → U8) (JON := Unit) (JOC := Unit) id hApuRead
  obtain ⟨hO, hN⟩ := cpu_driver kc.instruction kc.ahead kc.entry kc.halted kc.wake kc.lockBegins
    kc.locked (X := X) (RMO := fun o p => o = p) (RAO := RAO) hread
  have hmem := bus_mem_steps (Lk := U16 → U8) kc.busSide board image
  have h1 : ∀ a b : CpuOut × bus_side.SideOut, RAccEq a.1 b.1 ∧ a.2 = b.2 →
      oamWriteOf a.1 = oamWriteOf b.1 ∧
      (∀ w, oamWriteOf a.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
      vramWriteOf a.1 = vramWriteOf b.1 ∧ (∀ ad v, vramWriteOf a.1 = some (ad, v) →
        32768 ≤ ad.val ∧ ad.val < 40960 ∧ oamWriteOf a.1 = none) := fun a b h => by
    have he : a.1 = b.1 := h.1
    exact ⟨by rw [he], (writesOf_bound a.1).1, by rw [he], (writesOf_bound a.1).2⟩
  have h2 : ∀ (o : DmaNOut) (p : DmaCOut) (m q : bus_side.SideOut), DmaOut o p →
      vramSrc o.2.1 = none → m = q → boardByte (o, m) = boardByte (p, q) :=
    fun _ _ _ _ _ _ h => by simp only [boardByte, h]
  have h3 : ∀ i j : CpuOut, RAccEq i j → lineReadOf i = lineReadOf j ∧
      ∀ r, lineReadOf i = some r → isReg r = false →
        (65024 ≤ r.val ∧ r.val < 65280) ∨ (32768 ≤ r.val ∧ r.val < 40960) :=
    fun i j h => ⟨by rw [h], fun _ hr h => lineReadOf_bound hr h⟩
  have hline := lineDma_alike (freeN := fun a => freeAt a.1.1) (bytesC := bytesC) h1 h2 h3
  have hB := dmg_blocks_steps (X := X) kc.toBlocksKani decodeN decodeC
    (fun i j h => (decode_alike i j h).1) (fun _ _ h => lineReg_alike h) hmem h1 h2 h3 hApu
    (freeN := fun a => freeAt a.1.1) (bytesC := bytesC)
  intro n c hc hb hl
  refine Steps.agree (Steps.closeAheadD_held (E := fun _ t =>
      KReg t.2.1.1.1.1.1.1.ppu.core (cpuOutC t.1 ()))
    (Inv := fun n c => KReg c.2.1.1.1.1.1.1.ppu.core (cpuOutC c.1 ()) ∨
      KCpu n.1 c.1 zeroIn zeroIn ∨
      LineHeld (cpuOutN n.1 ()).1 n.2.1.1.1.1.1 c.2.1.1.1.1.1)
    hB hO rfl (fun _ _ h => congrArg aheadOf h) hN ?_ ?_) ⟨⟨hc, hb⟩, Or.inr (Or.inr hl)⟩
  · -- Where the line holds what it should, its differences are the smaller ones.
    intro s t w v x hd hb hi hE hKD ho hw hk
    have hh := (hi.resolve_left hE).resolve_left hKD
    have hr : RSV s.2.1.1.1.1.1 t.2.1.1.1.1.1 := hb.1.1.1.1.1
    refine busAheadK_mono (dmaMem_steps kc.dma decodeN decodeC
      (fun i j h => (decode_alike i j h).1) hmem) hb.1.1.1.1.2 ho (lineReg_alike hr)
      (fun mo mo' hm hk => ?_) hk
    exact ksvf_smaller kc.wyEdge kc.toLineKani hLD hr ⟨hline _ _ ⟨ho, hm⟩, hw⟩
      (fun _ => rfl) hh.start hk
  · -- The M-cycle keeps it.
    intro s t x o0 b0 p0 c0 d e o b p c' d' e' hd hb hi hE hKD hn0 hc0 ho0 hkn0 hd0 he0 hkd ho'
      hkb hn1 hc1 ho1 hkn1 hd1 he1 hde hb'
    have hh := (hi.resolve_left hE).resolve_left hKD
    rcases probe_is_next kc hread hd x ho0 ho1
        (bus_ahead (fun a : CpuOut => a.1) hn0 hn1) hd0 hd1 he0 he1 with k | k | k | k | ⟨a1, a2⟩
    · exact absurd k hkn0
    · exact absurd k hkn1
    · exact absurd k hkd
    · exact Or.inr (Or.inl k)
    by_cases hr : KReg c'.1.1.1.1.1.1.ppu.core (cpuOutC e' ())
    · exact Or.inl hr
    refine Or.inr (Or.inr ?_)
    have hr0 : RSV s.2.1.1.1.1.1 t.2.1.1.1.1.1 := hb.1.1.1.1.1
    obtain ⟨mo, _, _, hm, hl⟩ := busAhead_line hn1
    obtain ⟨mo', _, _, hm', hl'⟩ := busAhead_line hc1
    obtain ⟨hmo, hkl⟩ := busAhead_not (dmaMem_steps kc.dma decodeN decodeC
      (fun i j h => (decode_alike i j h).1) hmem) hb.1.1.1.1.2 (hO _ _ x hd |>.resolve_left hKD)
      (lineReg_alike hr0) hkb hm hm'
    have a3 : aheadOf (cpuOutC e x) = aheadOf (cpuOutN d x) := congrArg aheadOf ho'.symm
    rw [a3] at hl' hkl
    have hxy := hline (cpuOutN s.1 x, mo) (cpuOutC t.1 x, mo') ⟨hO _ _ x hd |>.resolve_left hKD, hmo⟩
    have := hh.step hLD kc.toLineKani kc.wyEdge kc.wyReset hr0 rfl hl hl'
      hb'.1.1.1.1.1 (fun k => hr (kreg_congr (a3.symm.trans a2) k)) hxy
      (fun k => hkl (ksvf_smaller kc.wyEdge kc.toLineKani hLD hr0 ⟨hxy, rfl⟩ (fun _ => rfl)
        hh.start k))
    exact ⟨fun q => ready_congr a1 (this.bus q), this.off, this.wy, this.follow, this.hit,
      this.mixer⟩

end

end ceres_core.sketch.dmg.line
