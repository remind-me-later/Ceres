import Sketch.DmgBlocks
import Ceres.Bisim.Periph
import Sketch.Instance
open Aeneas Aeneas.Std Result
open ceres_core ceres_core.bisim ceres_core.timer_if ceres_core.dma ceres_core.lcd

/-!
# The OAM DMA wired in front of the memory and the line

`dmg_agrees_parts` takes the DMA beside the line's dots as an input of the
access. The DMA's M-cycle takes nothing
but its register's access, so it can step first: what it writes to OAM (its
source and where) reaches the memory, which reads the source's byte, and the
line gets the write and the run from there (`dmaDotsN`, `dmaDotsC`), alike on
both sides by the DMA's own claim (`DmaOut`). Where the source is VRAM's the
line takes the byte from its own VRAM instead (`vramSrc`, `DmgDmaVram.lean`),
so the memory's bytes need be alike for the other sources only (`hByte`). `dmg_agrees_blocks` is
`dmg_agrees_parts` so wired, with the real M-cycle blocks.

The M-cycle's dots have the DMA on as the netlist's run is: before its A edge
(dots 0 and 1) and after it (2 and 3). The byte is written in the first,
where the netlist's write ends (G); ceres copied it at its step in the
M-cycle before (`mapping-dma-step-at-a`), which no dot of VBlank sees, and
the claim takes it with the netlist's (`written` is the byte the netlist
writes in this M-cycle).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.sketch ceres_core.glue ceres_core.linedot
open ceres_core.ppu.display.glue.dma (DmaSeen)

/-! ### The DMA's M-cycle, and the line's dots beside it -/

abbrev DmaNOut := Option Std.U8 × Option (Std.U16 × Std.U8) × Bool × Bool
abbrev DmaCOut := memory.dma.relation.CeresOut

/-- The netlist's DMA's M-cycle on its part of the access. -/
def dmaN (n : NetDma) (i : NetIn) : Result (DmaNOut × NetDma) :=
  netDma n (i, ((none, false), (none, 0#u8, 0#u8)))

/-- Ceres's. -/
def dmaC (c : CeresDma) (j : CeresIn) : Result (DmaCOut × CeresDma) :=
  ceresDma c (j, (none, none, 0#u8, 0#u8))

/-- The DMA's write to OAM, the byte `v` at its place (below 160: the
transfer's bytes are, and a place past them would write none of OAM). -/
def dmaWrite (w : Option (Std.U16 × Std.U8)) (v : U8) : Option OamWr :=
  match w with
  | none => none
  | some (_, dest) =>
    if dest.val < 160 then some (⟨BitVec.ofNat 16 (65024 + dest.val)⟩, v) else none

theorem dmaWrite_oam {w : Option (Std.U16 × Std.U8)} {v : U8} {e : OamWr}
    (h : dmaWrite w v = some e) : 65024 ≤ e.1.val ∧ e.1.val < 65184 := by
  unfold dmaWrite at h
  split at h
  · cases h
  · rename_i s dest
    split at h
    · rename_i hd
      obtain rfl := Option.some.inj h
      have hv : (⟨BitVec.ofNat 16 (65024 + dest.val)⟩ : U16).val = 65024 + dest.val := by
        show (BitVec.ofNat 16 (65024 + dest.val)).toNat = _
        rw [BitVec.toNat_ofNat]
        exact Nat.mod_eq_of_lt (by omega)
      simp only [hv]
      omega
    · cases h

/-- Whether the DMA runs in the M-cycle's dot `d`: before its A edge, or
after. -/
def runsAt (before after : Bool) (d : Fin 4) : Bool := if d.val < 2 then before else after

/-- What ceres's PPU counts down of the M-cycle's four T-cycles at its dot
`d` (`Gb::advance` sets four, each T-cycle takes one). -/
def chunkOf : Fin 4 → I32
  | 0 => 4#i32
  | 1 => 3#i32
  | 2 => 2#i32
  | 3 => 1#i32

/-- What the machine sets ceres's PPU to see of the OAM DMA at the M-cycle's
dot `d`: the transfer after the CPU's access (`Gb::write_dma`, or the last
`Gb::run_dma`'s), and after the M-cycle's step (the lookahead
`Gb::advance` sets before the PPU's T-cycles), as ceres's DMA gives them
(`DmaCOut`); the bytes the transfer copied, the last and in this M-cycle
(`b`), which the memory reads, given. -/
def seenOf (p : DmaCOut) (b : U8 × Option U8) (d : Fin 4) : DmaSeen :=
  { phase := p.phase_after_access, runs := p.runs_after_access, byte := b.1,
    phase_next := p.phase, runs_next := p.runs, byte_next := b.2, chunk_left := chunkOf d,
    src := p.src_after_access, modulo := p.modulo_after_access }

/-- On a DMG, the object search sees its reads hidden in every dot of the
M-cycle as the netlist's DMA ran before the A edge: the run of the dot
before the read, for the reads at dots 0 and 2 (`mapping-scan-dma-order`);
and what it sees is within OAM, as the glue's claims take it. -/
theorem seenOf_hides {o : DmaNOut} {p : DmaCOut} (h : DmaOut o p) (b : U8 × Option U8)
    (d : Fin 4) {q : ppu.Ppu} (hdmg : ppu.display.PpuCore.is_cgb_hardware q.core = ok false) :
    ppu.display.objects.PpuCore.dma_hides_object_search (putDma q (seenOf p b d)).core =
        ok o.2.2.1 ∧
      (d.val = 0 → o.2.2.1 = runsAt o.2.2.1 o.2.2.2 d) ∧
      (d.val = 2 → o.2.2.1 = runsAt o.2.2.1 o.2.2.2 1) ∧
      ppu.display.glue.dma.in_oam (seenOf p b d) = ok true := by
  obtain ⟨-, -, ha, -, -, hin⟩ := h
  refine ⟨?_, fun hd => by simp [runsAt, hd], fun _ => by simp [runsAt], ?_⟩
  · rw [hides_put _ hdmg]
    simp [seenOf, ha]
  · unfold ppu.display.glue.dma.in_oam
    unfold memory.dma.relation.phase_in_oam at hin
    simpa [seenOf] using hin

/-- The DMA in each dot of the M-cycle: on where it runs, its write in the
first. -/
def dmaDotsN (o : DmaNOut) (v : U8) (d : Fin 4) : Option (Option OamWr) :=
  if runsAt o.2.2.1 o.2.2.2 d then some (if d = 0 then dmaWrite o.2.1 v else none) else none

/-- The same on ceres, the PPU seeing the DMA as `seen` has it: where the
DMA runs, and where its PPU sees it run, through the M-cycle the transfer
ran in before its A edge (`seenOf`: the run after the access). -/
def dmaDotsC (p : DmaCOut) (v : U8) (seen : Fin 4 → DmaSeen) (d : Fin 4) :
    Option (DmaSeen × Option OamWr) :=
  if runsAt p.runs_after_access p.runs d || p.runs_after_access then
    some (seen d, if d = 0 then dmaWrite p.written v else none) else none

/-- Alike where the DMA's M-cycles are, and the source's byte is. -/
theorem dmaDots_rel {o : DmaNOut} {p : DmaCOut} {v : U8} {seen : Fin 4 → DmaSeen}
    (h : DmaOut o p) (d : Fin 4) :
    DmaAlikeAt d (dmaDotsN o v d) (dmaDotsC p v seen d) ∧
      ∀ w, dmaDotsN o v d = some (some w) → 65024 ≤ w.1.val ∧ w.1.val < 65184 := by
  obtain ⟨-, hw, hb, ha, -⟩ := h
  constructor
  · unfold dmaDotsN dmaDotsC
    rw [hw, hb, ha]
    by_cases hr : runsAt o.2.2.1 o.2.2.2 d = true
    · left
      simp [hr]
    · by_cases hbef : o.2.2.1 = true
      · right
        have hd : d ≠ 0 := by
          rintro rfl
          simp [runsAt, hbef] at hr
        have hr' : runsAt true o.2.2.2 d = false := by simpa [hbef] using hr
        exact ⟨hd, by simp [hr', hbef, hd]⟩
      · left
        simp at hr hbef
        simp [hr, hbef]
  · intro w hd
    unfold dmaDotsN at hd
    split at hd
    · have hd' := Option.some.inj hd
      split at hd'
      · exact dmaWrite_oam hd'
      · cases hd'
    · cases hd

section

variable {Lk : Type} {locksN : NetLcdLine × U8 → Lk} {locksC : CerFull × U8 → Lk}
variable {Mn Mc AccN AccC MON MOC : Type}
variable {memN : Mn → (AccN × Lk) × DmaNOut → Result (MON × Mn)}
variable {memC : Mc → (AccC × Lk) × DmaCOut → Result (MOC × Mc)}
variable {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → (AccN × Lk) × DmaNOut → (AccC × Lk) × DmaCOut → Prop}
variable {RMem : Mn → Mc → Prop}
variable {readN : AccN → Option U16} {readC : AccC → Option U16}
variable {writeN : AccN × MON → Option OamWr} {writeC : AccC × MOC → Option OamWr}
variable {vwriteN : AccN × MON → Option (U16 × U8)} {vwriteC : AccC × MOC → Option (U16 × U8)}
variable {freeN : AccN × MON → Fin 4 → ceres_core.ppu.display.background.relation.rest.Free ×
  ceres_core.ppu.display.background.relation.rest.Free}
variable {byteN : DmaNOut × MON → U8} {byteC : DmaCOut × MOC → U8}
variable {bytesC : AccC × (DmaCOut × MOC) → U8 × Option U8}
variable {aheadN : AccN → Ahead} {aheadC : AccC → Ahead}
variable {Jn Jc JON JOC X : Type}
variable {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
variable {RJO : JON → JOC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop} {RJ : Jn → Jc → Prop}
variable {An Ac AON AOC : Type}
variable {apuN : An → AccN → Result (AON × An)} {apuC : Ac → AccC → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → AccN → AccC → Prop} {RA : An → Ac → Prop}
variable {Cn Cc : Type}
variable {outN : Cn → X → AccN} {outC : Cc → X → AccC}
variable {RC : Cn → Cc → Prop}

/-- The DMA's M-cycle, then the memory, with what it gives. -/
def dmaMemN (perAccN : AccN → periph.PInN) (memN : Mn → (AccN × Lk) × DmaNOut → Result (MON × Mn)) :=
  wire (fun s (x : AccN × Lk) => dmaN s (perAccN x.1).1) memN

/-- Ceres's. -/
def dmaMemC (perAccC : AccC → periph.PInC) (memC : Mc → (AccC × Lk) × DmaCOut → Result (MOC × Mc)) :=
  wire (fun s (y : AccC × Lk) => dmaC s (perAccC y.1).1) memC

/-- Their known differences: the memory's, on what the DMA gave. -/
def dmaMemK (perAccN : AccN → periph.PInN) (perAccC : AccC → periph.PInC)
    (KMem : Mn → Mc → (AccN × Lk) × DmaNOut → (AccC × Lk) × DmaCOut → Prop) :
    NetDma × Mn → CeresDma × Mc → AccN × Lk → AccC × Lk → Prop :=
  wireK (fun s (x : AccN × Lk) => dmaN s (perAccN x.1).1)
    (fun s (y : AccC × Lk) => dmaC s (perAccC y.1).1) (fun _ _ _ _ => False) KMem

/-- Whether an address is VRAM's (8000 to 9FFF). -/
def isVramA (a : U16) : Bool := decide (32768 ≤ a.val ∧ a.val < 40960)

/-- The line's access with the DMA's byte `v`: the CPU's OAM read (`readN`,
the address) or write and render's other inputs, and the DMA's dots from its
own M-cycle; and its VRAM read (the same `readN`) or write (`vwriteN`). An
access that reads writes nothing. -/
def lineAtN (readN : AccN → Option U16) (writeN : AccN × MON → Option OamWr)
    (vwriteN : AccN × MON → Option (U16 × U8))
    (freeN : AccN × MON → Fin 4 → ceres_core.ppu.display.background.relation.rest.Free ×
      ceres_core.ppu.display.background.relation.rest.Free)
    (x : AccN × (DmaNOut × MON)) (v : U8) : LineAcc × VAcc :=
  (⟨dmaDotsN x.2.1 v, (readN x.1).elim (writeN (x.1, x.2.2)) (fun _ => none),
    (readN x.1).filter (fun a => !isReg a && !isVramA a), (readN x.1).filter isReg,
    freeN (x.1, x.2.2)⟩,
    ⟨(readN x.1).filter isVramA, (readN x.1).elim (vwriteN (x.1, x.2.2)) (fun _ => none)⟩)

/-- Ceres's. -/
def lineAtC (readC : AccC → Option U16) (writeC : AccC × MOC → Option OamWr)
    (vwriteC : AccC × MOC → Option (U16 × U8))
    (bytesC : AccC × (DmaCOut × MOC) → U8 × Option U8) (y : AccC × (DmaCOut × MOC)) (v : U8) :
    CerLineAcc × VAcc :=
  (⟨dmaDotsC y.2.1 v (seenOf y.2.1 (bytesC y)),
    (readC y.1).elim (writeC (y.1, y.2.2)) (fun _ => none),
    (readC y.1).filter (fun a => !isReg a && !isVramA a), (readC y.1).filter isReg⟩,
    ⟨(readC y.1).filter isVramA, (readC y.1).elim (vwriteC (y.1, y.2.2)) (fun _ => none)⟩)

/-- The line's access with the byte the memory read for the DMA, and the
DMA's source where it is VRAM's, whose byte the line takes itself
(`dmaVramN`). -/
def lineDmaN (readN : AccN → Option U16) (writeN : AccN × MON → Option OamWr)
    (vwriteN : AccN × MON → Option (U16 × U8))
    (freeN : AccN × MON → Fin 4 → ceres_core.ppu.display.background.relation.rest.Free ×
      ceres_core.ppu.display.background.relation.rest.Free) (byteN : DmaNOut × MON → U8)
    (x : AccN × (DmaNOut × MON)) : (LineAcc × VAcc) × Option U16 :=
  (lineAtN readN writeN vwriteN freeN x (byteN x.2), vramSrc x.2.1.2.1)

/-- Ceres's. -/
def lineDmaC (readC : AccC → Option U16) (writeC : AccC × MOC → Option OamWr)
    (vwriteC : AccC × MOC → Option (U16 × U8)) (byteC : DmaCOut × MOC → U8)
    (bytesC : AccC × (DmaCOut × MOC) → U8 × Option U8) (y : AccC × (DmaCOut × MOC)) :
    (CerLineAcc × VAcc) × Option U16 :=
  (lineAtC readC writeC vwriteC bytesC y (byteC y.2), vramSrc y.2.1.written)

/-- The memory's byte put in for the DMA's from VRAM: its dots with that
byte. -/
theorem withByteN_lineAt {readN : AccN → Option U16} {writeN : AccN × MON → Option OamWr}
    {vwriteN : AccN × MON → Option (U16 × U8)}
    {freeN : AccN × MON → Fin 4 → ceres_core.ppu.display.background.relation.rest.Free ×
      ceres_core.ppu.display.background.relation.rest.Free}
    (x : AccN × (DmaNOut × MON)) (b v : U8) :
    (withByteN (lineAtN readN writeN vwriteN freeN x b).1 v, (lineAtN readN writeN vwriteN freeN x b).2) =
      lineAtN readN writeN vwriteN freeN x v := by
  simp only [lineAtN, withByteN, Prod.mk.injEq, and_true]
  congr 1
  funext d
  unfold dmaDotsN dmaWrite
  split_ifs <;> (try rfl)
  all_goals (cases x.2.1.2.1 with
    | none => rfl
    | some w => simp only; split_ifs <;> rfl)

/-- Ceres's. -/
theorem withByteC_lineAt {readC : AccC → Option U16} {writeC : AccC × MOC → Option OamWr}
    {vwriteC : AccC × MOC → Option (U16 × U8)}
    {bytesC : AccC × (DmaCOut × MOC) → U8 × Option U8} (y : AccC × (DmaCOut × MOC)) (b v : U8) :
    (withByteC (lineAtC readC writeC vwriteC bytesC y b).1 v, (lineAtC readC writeC vwriteC bytesC y b).2) =
      lineAtC readC writeC vwriteC bytesC y v := by
  simp only [lineAtC, withByteC, Prod.mk.injEq, and_true]
  congr 1
  funext d
  unfold dmaDotsC dmaWrite
  split_ifs <;> (try rfl)
  all_goals (cases y.2.1.written with
    | none => rfl
    | some w => simp only; split_ifs <;> rfl)

/-- The M-cycle blocks but the DMA (the line timing, the timer, the serial
port, the joypad and IF), on their part of the CPU's access and on the line's
M-cycle's mode-3 ends. -/
def per3N (perAccN : AccN → periph.PInN) (s : periph.S_N)
    (x : AccN × List (List Bool)) := periph.perN s (withEndP (perAccN x.1, x.2.flatten))

/-- Ceres's. -/
def per3C (perAccC : AccC → periph.PInC) (s : periph.S_C)
    (y : AccC × List (List Bool)) := periph.perC s (withEndPC (perAccC y.1, y.2.flatten))

/-- Their known differences. -/
def per3K (perAccN : AccN → periph.PInN) (perAccC : AccC → periph.PInC) (s : periph.S_N)
    (t : periph.S_C) (x : AccN × List (List Bool))
    (y : AccC × List (List Bool)) : Prop :=
  periph.PK s t (withEndP (perAccN x.1, x.2.flatten)) (withEndPC (perAccC y.1, y.2.flatten))

/-- The joypad and the serial port are in the M-cycle blocks: this slot has
nothing to do. -/
def noJoy {A X : Type} (_ : Unit) (_ : A × X) : Result (Unit × Unit) := ok ((), ())

theorem noJoy_steps {A B X : Type} {RI : A × X → B × X → Prop} :
    Steps (noJoy (A := A) (X := X)) (noJoy (A := B) (X := X)) RI (fun _ _ => True)
      (fun _ _ _ _ => False) (fun _ _ => True) :=
  fun _ _ _ _ _ _ => Or.inr ⟨(), (), (), (), rfl, rfl, trivial, trivial⟩

/-- The whole DMG with the real line over whole M-cycles, the real M-cycle
blocks, the OAM DMA's M-cycle before the line's, and the real bus side. -/
-- @assumes mapping-mode3-start
-- @assumes mapping-lcd-switch-dot
-- @assumes mapping-oam-write
-- @assumes mapping-oam-read
theorem dmg_agrees_blocks (kStep : ceres_core.scan.KaniScanStep)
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
    (kRL : ceres_core.oam_read.KaniReadKeeps) (kDS : KaniDmaScan) (kV' : KeepsVram)
    (kl : KaniLcd) (kt : KaniTimer) (ki : KaniIf) (ks : KaniSeq) (kd : KaniDma)
    (kse : serial_block.KaniSerial) (kjo : joy_block.KaniJoypad)
    (kb : bus_side.KaniBusSide)
    {Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (perAccN : AccN → periph.PInN) (perAccC : AccC → periph.PInC)
    (sideN : AccN → bus_side.Access) (sideC : AccC → bus_side.Access)
    (hPart : ∀ i j, RAcc i j → RAccP (perAccN i) (perAccC j) ∧ sideN i = sideC j)
    (hLocks : ∀ n c, RSV n c → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => (RAcc i.1.1 j.1.1 ∧ i.1.2 = j.1.2) ∧ DmaOut i.2 j.2)
      RMO KMem RMem)
    (hLine : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → writeN a = writeC b ∧
      (∀ w, writeN a = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
      vwriteN a = vwriteC b ∧
      (∀ ad v, vwriteN a = some (ad, v) →
        32768 ≤ ad.val ∧ ad.val < 40960 ∧ writeN a = none))
    (hByte : ∀ o p m q, DmaOut o p → vramSrc o.2.1 = none → RMO m q →
      byteN (o, m) = byteC (p, q))
    (hRead : ∀ i j, RAcc i j → readN i = readC j ∧
      ∀ r, readN i = some r → isReg r = false →
        (65024 ≤ r.val ∧ r.val < 65280) ∨ (32768 ≤ r.val ∧ r.val < 40960))
    (hAhead : ∀ i j, RAcc i j → aheadN i = aheadC j)
    (hApu : Steps apuN apuC RAcc RAO KApu RA)
    {nextN : Cn → X → ((((Lk × (DmaNOut × MON) × List (List Bool × Option U8)) ×
      periph.PerOutN) × ((Option Std.U8 × Bool) × Std.U8)) × Unit) × AON → Result Cn}
    {nextC : Cc → X → ((((Lk × (DmaCOut × MOC) × List (List Bool × Option U8)) ×
      periph.PerOutC) × ((Option Std.U8 × Bool) × Std.U8)) × Unit) × AOC → Result Cc}
    {KD : Cn → Cc → X → Prop}
    {KN : Cn → Cc → X → ((((Lk × (DmaNOut × MON) × List (List Bool × Option U8)) ×
      periph.PerOutN) × ((Option Std.U8 × Bool) × Std.U8)) × Unit) × AON →
      ((((Lk × (DmaCOut × MOC) × List (List Bool × Option U8)) ×
      periph.PerOutC) × ((Option Std.U8 × Bool) × Std.U8)) × Unit) × AOC → Prop}
    (hOut : ∀ dn dc x, RC dn dc → KD dn dc x ∨ RAcc (outN dn x) (outC dc x))
    (hNext : ∀ dn dc (x : X) o p, RC dn dc →
      BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut (fun o p => o = p) (fun _ _ => True) RAO o p →
      KN dn dc x o p ∨ ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc x p = ok dc' ∧ RC dn' dc') :
    ∀ n c, RC n.1 c.1 →
      (((((RSV n.2.1.1.1.1.1 c.2.1.1.1.1.1 ∧
        (memory.dma.relation.related n.2.1.1.1.1.2.1 c.2.1.1.1.1.2.1 = ok true ∧
          RMem n.2.1.1.1.1.2.2 c.2.1.1.1.1.2.2)) ∧
        periph.PR n.2.1.1.1.2 c.2.1.1.1.2) ∧ bus_side.SideRelated n.2.1.1.2 c.2.1.1.2) ∧
        True) ∧ RA n.2.2 c.2.2) →
      Agree
        (closeAhead outN aheadN Ahead.hold nextN
          (busAhead locksN netSVD (lineDmaN readN writeN vwriteN freeN byteN) (dmaMemN perAccN memN)
            (per3N perAccN) (fun s i => bus_side.netBus board image s (sideN i)) (noJoy (A := AccN) (X := X)) apuN))
        (closeAhead outC aheadC Ahead.hold nextC
          (busAhead locksC cerSVD (lineDmaC readC writeC vwriteC byteC bytesC) (dmaMemC perAccC memC)
            (per3C perAccC) (fun s j => bus_side.ceresBus board image s (sideC j)) (noJoy (A := AccC) (X := X)) apuC))
        (fun x y => x = y)
        (BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut (fun o p => o = p) (fun _ _ => True) RAO)
        (closeAheadKD outN outC aheadN aheadC Ahead.hold Ahead.hold nextN nextC
          (busAhead locksN netSVD (lineDmaN readN writeN vwriteN freeN byteN) (dmaMemN perAccN memN)
            (per3N perAccN) (fun s i => bus_side.netBus board image s (sideN i)) (noJoy (A := AccN) (X := X)) apuN)
          (busAhead locksC cerSVD (lineDmaC readC writeC vwriteC byteC bytesC) (dmaMemC perAccC memC)
            (per3C perAccC) (fun s j => bus_side.ceresBus board image s (sideC j)) (noJoy (A := AccC) (X := X)) apuC)
          (busAheadK locksN locksC netSVD cerSVD (lineDmaN readN writeN vwriteN freeN byteN)
            (lineDmaC readC writeC vwriteC byteC bytesC) (dmaMemN perAccN memN) (dmaMemC perAccC memC)
            (per3N perAccN) (per3C perAccC)
            (fun s i => bus_side.netBus board image s (sideN i))
            (fun s j => bus_side.ceresBus board image s (sideC j)) (noJoy (A := AccN) (X := X)) (noJoy (A := AccC) (X := X))
            KSVD (dmaMemK perAccN perAccC KMem) (per3K perAccN perAccC) (fun _ _ _ _ => False)
            (fun _ _ _ _ => False) KApu) KD KN) n c := by
  have hD : Steps (fun s (x : AccN × Lk) => dmaN s (perAccN x.1).1)
      (fun s (y : AccC × Lk) => dmaC s (perAccC y.1).1)
      (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) DmaOut (fun _ _ _ _ => False)
      (fun n c => memory.dma.relation.related n c = ok true) :=
    (dma_steps kd).comap (fun x : AccN × Lk => ((perAccN x.1).1, ((none, false), (none, 0#u8, 0#u8))))
      (fun y : AccC × Lk => ((perAccC y.1).1, (none, none, 0#u8, 0#u8)))
      (fun _ _ h => (hPart _ _ h.1).1.1.2.2.1)
  have hP : Steps (per3N perAccN) (per3C perAccC)
      (fun i j => RAcc i.1 j.1 ∧ List.Forall₂ (fun o p => o = p) i.2 j.2)
      periph.PerOut (per3K perAccN perAccC) periph.PR :=
    (periph.per_steps kl kt ki ks kse kjo).comap
      (fun x : AccN × List (List Bool) => withEndP (perAccN x.1, x.2.flatten))
      (fun y : AccC × List (List Bool) => withEndPC (perAccC y.1, y.2.flatten))
      (by
        rintro ⟨x, fx⟩ ⟨y, fy⟩ ⟨ha, hf⟩
        obtain ⟨⟨h1, h2, h3, h4, h5, h6, h7, h8⟩, h9, h10, h11⟩ := (hPart _ _ ha).1
        have hfe : fx = fy := forall2_eq_list hf
        subst hfe
        exact ⟨⟨h1, h2, h3, h4, h5, h6, h7, ⟨rfl, h8⟩⟩, h9, h10, h11⟩)
  exact dmg_agrees_parts kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD
    kHB kSG kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide hFirstStart kW
    kFD kRL kDS kV'
    hLocks (hD.wire hMem)
    (fun a b h => by
      obtain ⟨h1, h2, h4, h5⟩ := hLine (a.1, a.2.2) (b.1, b.2.2) ⟨h.1, h.2.2⟩
      obtain ⟨hr1, hr2⟩ := hRead a.1 b.1 h.1
      have hvr : ∀ r, readN a.1 = some r → isVramA r = true → 32768 ≤ r.val ∧ r.val < 40960 := by
        intro r _ hv; simpa [isVramA] using hv
      have hAt : ∀ v, RAccV (lineAtN readN writeN vwriteN freeN a v)
          (lineAtC readC writeC vwriteC bytesC b v) := by
        intro v
        refine ⟨⟨?_, ?_, by simp only [lineAtN, lineAtC, hr1],
          by simp only [lineAtN, lineAtC, hr1], ?_, fun d => ?_⟩, ?_, ?_, ?_⟩
        · simp only [lineAtN, lineAtC, hr1, h1]
        · intro w hw
          simp only [lineAtN] at hw
          cases hra : readN a.1 with
          | none => rw [hra] at hw; exact h2 w hw
          | some r => rw [hra] at hw; cases hw
        · intro r hra
          obtain ⟨hra', hnr⟩ := Option.filter_eq_some_iff.1 hra
          have hb := hr2 r hra' (by simpa using (by simpa using hnr : isReg r = false ∧ _).1)
          have hnv : isVramA r = false := by simpa using (by simpa using hnr : isReg r = false ∧ _).2
          have hb' : 65024 ≤ r.val ∧ r.val < 65280 := by
            rcases hb with hb | hb
            · exact hb
            · exfalso; simp [isVramA, hb.1, hb.2] at hnv
          refine ⟨hb'.1, hb'.2, ?_⟩
          simp [lineAtN, hra']
        · simp only [lineAtN, lineAtC]
          exact dmaDots_rel h.2.1 d
        · simp only [lineAtN, lineAtC, hr1, h4]
        · intro r hra
          obtain ⟨hra', hnr⟩ := Option.filter_eq_some_iff.1 hra
          refine ⟨(hvr r hra' hnr).1, (hvr r hra' hnr).2, ?_, ?_, ?_⟩
          · simp [lineAtN, hra', hnr]
          · simp [lineAtN, hra']
          · simp [lineAtN, hra']
        · intro ad v hw
          simp only [lineAtN] at hw
          cases hra : readN a.1 with
          | none =>
            rw [hra] at hw
            refine ⟨(h5 ad v hw).1, (h5 ad v hw).2.1, ?_, ?_, ?_⟩ <;>
              simp [lineAtN, hra, (h5 ad v hw).2.2]
          | some r => rw [hra] at hw; cases hw
      have hsrc : vramSrc a.2.1.2.1 = vramSrc b.2.1.written := by rw [h.2.1.2.1]
      refine ⟨hsrc, fun _ ha => vramSrc_bound ha, fun hn => ?_, fun _ v _ => ?_⟩
      · simp only [lineDmaN, lineDmaC]
        rw [hByte _ _ _ _ h.2.1 hn h.2.2]
        exact hAt _
      · simp only [lineDmaN, lineDmaC]
        rw [withByteN_lineAt, withByteC_lineAt]
        exact hAt v)
    hAhead hP kb board image sideN sideC (fun _ _ h => (hPart _ _ h).2) noJoy_steps hApu hOut hNext

end

end ceres_core.sketch.dmg.line
