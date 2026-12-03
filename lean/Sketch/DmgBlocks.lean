import Sketch.DmgReal
import Sketch.DmgOam
open Aeneas Aeneas.Std Result
open ceres_core ceres_core.bisim ceres_core.timer_if ceres_core.dma ceres_core.lcd

/-!
# The whole DMG with every real block there is

`dmg_agrees_oam` (the real PPU line, with the LCD's switch and the CPU's OAM
writes) with the M-cycle blocks (`hPer_real`: LCD timing, timer, IF, OAM DMA)
and the bus side (`hBusSide_real`: HRAM, the boot ROM, FF50, the undecoded
I/O) in for `hPer` and `hBusSide`. The CPU's access is any type that names
each block's part (`perAccN`, `perAccC`; `sideN`, `sideC`), alike where the
accesses are related (`hPart`); a line's dot gives whether mode 3 ended in
it, which is what the M-cycle blocks take of it. The known differences are
the blocks' own: `KW`, `BlocksKReal`, `BusK`, and those the open blocks
bring.

The closing section says what the parts leave between them.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.sketch ceres_core.glue ceres_core.linedot

section

variable {Lk : Type} {locksN : NetLcdLine → Lk} {locksC : CerFull → Lk}
variable {Mn Mc AccN AccC MON MOC : Type}
variable {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
variable {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop} {RM : Mn → Mc → Prop}
variable {dotsN : AccN × MON → List WIn} {dotsC : AccC × MOC → List CerWIn}
variable {Jn Jc JON JOC X : Type}
variable {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
variable {RJO : JON → JOC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop} {RJ : Jn → Jc → Prop}
variable {An Ac AON AOC : Type}
variable {apuN : An → AccN → Result (AON × An)} {apuC : Ac → AccC → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → AccN → AccC → Prop} {RA : An → Ac → Prop}
variable {Cn Cc : Type}
variable {outN : Cn → X → AccN} {outC : Cc → X → AccC}
variable {RC : Cn → Cc → Prop}

/-- The M-cycle blocks' step on their part of the CPU's access. -/
def perOfN (perAccN : AccN → NetIn) (s : Pn) (x : AccN × List Bool) : Result (SeenN × Pn) :=
  perNetReal s (perAccN x.1, x.2)

/-- The same on ceres's side. -/
def perOfC (perAccC : AccC → CeresIn) (s : Pc) (y : AccC × List Bool) : Result (SeenC × Pc) :=
  perCerReal s (perAccC y.1, y.2)

/-- Their known differences on it. -/
def perOfK (perAccN : AccN → NetIn) (perAccC : AccC → CeresIn) (s : Pn) (t : Pc)
    (x : AccN × List Bool) (y : AccC × List Bool) : Prop :=
  BlocksKReal s t (perAccN x.1, x.2) (perAccC y.1, y.2)

/-- `dmg_agrees_oam` with the real M-cycle blocks and the real bus side. -/
-- @assumes mapping-mode3-start
-- @assumes mapping-lcd-switch-dot
-- @assumes mapping-oam-write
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
    (kW : ceres_core.oam_write.KaniWriteKeeps)
    (hLocks : ∀ n c, (∃ k, RLcd k n c) → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RM)
    (hDots : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → List.Forall₂ RDIW (dotsN a) (dotsC b))
    (kl : KaniLcd) (kt : KaniTimer) (ki : KaniIf) (ks : KaniSeq) (kd : KaniDma)
    (kb : bus_side.KaniBusSide) (image : bus_side.Image)
    (perAccN : AccN → NetIn) (perAccC : AccC → CeresIn)
    (sideN : AccN → bus_side.Access) (sideC : AccC → bus_side.Access)
    (hPart : ∀ i j, RAcc i j → RAccReal (perAccN i) (perAccC j) ∧ sideN i = sideC j)
    (hJoySerial : Steps joyN joyC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RJO KJoy RJ)
    (hApu : Steps apuN apuC RAcc RAO KApu RA)
    {nextN : Cn → X →
      ((((Lk × MON × List Bool) × SeenN) × Option Std.U8) × JON) × AON → Result Cn}
    {nextC : Cc → X →
      ((((Lk × MOC × List Bool) × SeenC) × Option Std.U8) × JOC) × AOC → Result Cc}
    (hOut : ∀ dn dc x y, RC dn dc → x = y → RAcc (outN dn x) (outC dc y))
    (hNext : ∀ dn dc (x y : X) o p, RC dn dc → x = y →
      BusOut RMO BlocksOut (fun o p => o = p) RJO RAO o p →
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc y p = ok dc' ∧ RC dn' dc') :
    ∀ n c, RC n.1 c.1 →
      ((((((∃ k, RLcd k n.2.1.1.1.1.1 c.2.1.1.1.1.1) ∧ RM n.2.1.1.1.1.2 c.2.1.1.1.1.2) ∧
        BlocksRelated n.2.1.1.1.2 c.2.1.1.1.2) ∧ bus_side.BusRelated n.2.1.1.2 c.2.1.1.2) ∧
        RJ n.2.1.2 c.2.1.2) ∧ RA n.2.2 c.2.2) →
      Agree
        (close (fun d x => (outN d x, x)) nextN
          (bus locksN netWDot dotsN memN id (perOfN perAccN)
            (fun s i => bus_side.netBus image s (sideN i)) joyN apuN))
        (close (fun d x => (outC d x, x)) nextC
          (bus locksC cerWDot dotsC memC id (perOfC perAccC)
            (fun s j => bus_side.ceresBus image s (sideC j)) joyC apuC))
        (fun x y => x = y) (BusOut RMO BlocksOut (fun o p => o = p) RJO RAO)
        (dmgK outN outC
          (busK locksN locksC netWDot cerWDot dotsN dotsC memN memC id
            (perOfN perAccN) (perOfC perAccC)
            (fun s i => bus_side.netBus image s (sideN i))
            (fun s j => bus_side.ceresBus image s (sideC j)) joyN joyC
            KW KMem (perOfK perAccN perAccC)
            (fun s t i j => bus_side.BusK s t (sideN i) (sideC j)) KJoy KApu)) n c :=
  dmg_agrees_oam kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD kHB
    kSG kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide hFirstStart kW
    hLocks hMem hDots
    ((hPer_real kl kt ki ks kd).comap (fun x : AccN × List Bool => (perAccN x.1, x.2))
      (fun y : AccC × List Bool => (perAccC y.1, y.2))
      (fun _ _ h => ⟨(hPart _ _ h.1).1, h.2⟩))
    (hBusSide_real kb image sideN sideC (fun _ _ h => (hPart _ _ h).2))
    hJoySerial hApu hOut hNext

/-- With the boot ROM unmapped, the bus side does not decode the RST and
interrupt vectors: a read of one that reaches it is its known difference. -/
theorem busK_vector (n : bus_side.NetBus) (c : bus_side.CeresBus) (hc : c.mapped = false)
    (b : bus_side.Access) : bus_side.BusK n c (.Read 64#u16) b := by
  unfold bus_side.BusK
  rw [hc]
  intro h
  have h7 : (64#u16 >>> 7#i32 : Result U16) = ok 0#u16 := by rfl
  have h8 : (64#u16 >>> 8#i32 : Result U16) = ok 0#u16 := by rfl
  simp [memory.relation.in_scope, memory.relation.bus_side, memory.undecoded, h7, h8] at h
  have h' : (ok false : Result Bool) = ok true := h
  simp at h'

end

/-! ## What the parts leave between them

`dmg_agrees_blocks` takes the parts' claims together as they are. The
M-cycle fits: the line's dots, the M-cycle blocks and the OAM write all
count it from E, and mode 3's end, the line's at a dot's second edge, is at
an even half dot, where `mode3_may_end` has it (`endOf`). What does not yet:

- The bus side's access. Which addresses it decodes depends on its state:
  0000 to 00FF are the boot ROM's while it is mapped, the cartridge's after.
  The access's part (`sideN`, `sideC`) is made from the access alone, so a
  read of a vector after the boot is `BusK` (`busK_vector`) if it names it,
  and the boot ROM's own reads are lost if it does not. The part must take
  the mapping too (a Moore output, as the locks).
- The dots' inputs from the access (`hDots`). `dotsN` and `dotsC` see the
  M-cycle's access and what the memory gives, not the line's state, so the
  LCD's bit and the mixer's SCX, levels that hold between writes, must come
  from registers the memory part holds. And ceres's LCDC write lands 2 half
  dots before its access (`mapping-lcdc-write`), its SCX write reaches the
  mixer from the dot at `h = 7` (mod 8) (`mapping-scx-write`): both in the
  last dot of the M-cycle before the one that takes the access, which these
  dots cannot give; OAM's write, in the dot from E, they can.
- The line's half dot and the M-cycle. Nothing here says the M-cycle's first
  dot is at `h = 1` (mod 8): an OAM write elsewhere is excused (`WriteK`),
  so the relation must hold the alignment before the claim says much of
  OAM's writes.
- The line timing, twice. The M-cycle blocks hold the line timing
  (`NetLcd`, `CeresLcd`) and the line holds it again (`NetLine`'s `h` and
  `ly`, the timing in ceres's PPU). Each pair is related, but nothing says
  that the two copies on a side are one. The same goes for LCDC's enable.
- The DMA's OAM write and its blocking come out of the M-cycle blocks,
  after the line's dots, and do not reach the line's OAM.
-/

end ceres_core.sketch.dmg.line
