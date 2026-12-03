import Sketch.DmgReal
import Sketch.DmgMcycle
open Aeneas Aeneas.Std Result
open ceres_core ceres_core.bisim ceres_core.timer_if ceres_core.dma ceres_core.lcd

/-!
# The whole DMG with every real block there is

The real PPU line over whole M-cycles (`DmgMcycle.lean`, with the LCD's
switch and the CPU's OAM writes) with the M-cycle blocks (`hPer_real`: LCD timing, timer, IF, OAM DMA)
and the bus side (`hBusSide_real`: HRAM, the boot ROM, FF50, the undecoded
I/O) in for `hPer` and `hBusSide`. The CPU's access is any type that names
each block's part (`perAccN`, `perAccC`; `sideN`, `sideC`), alike where the
accesses are related (`hPart`); the line's M-cycle gives whether mode
3 ended in each dot, which is what the M-cycle blocks take of it. The known
differences are the blocks' own: `KM` and `BlocksKReal` (the bus side has
none), and those the open blocks bring.

The closing section says what the parts leave between them.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.sketch ceres_core.glue ceres_core.linedot

section

variable {Lk : Type} {locksN : NetLcdLine → Lk} {locksC : CerFull → Lk}
variable {Mn Mc AccN AccC MON MOC : Type}
variable {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
variable {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop} {RMem : Mn → Mc → Prop}
variable {lineN : AccN × MON → McIn} {lineC : AccC × MOC → CerMcIn}
variable {Jn Jc JON JOC X : Type}
variable {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
variable {RJO : JON → JOC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop} {RJ : Jn → Jc → Prop}
variable {An Ac AON AOC : Type}
variable {apuN : An → AccN → Result (AON × An)} {apuC : Ac → AccC → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → AccN → AccC → Prop} {RA : An → Ac → Prop}
variable {Cn Cc : Type}
variable {outN : Cn → X → AccN} {outC : Cc → X → AccC}
variable {RC : Cn → Cc → Prop}

/-- The M-cycle blocks' step on their part of the CPU's access and on the
line's M-cycle (one `netM`, its dots' mode-3 ends). -/
def perOfN (perAccN : AccN → NetIn) (s : Pn) (x : AccN × List (List Bool)) :
    Result (SeenN × Pn) :=
  perNetReal s (perAccN x.1, x.2.flatten)

/-- The same on ceres's side. -/
def perOfC (perAccC : AccC → CeresIn) (s : Pc) (y : AccC × List (List Bool)) :
    Result (SeenC × Pc) :=
  perCerReal s (perAccC y.1, y.2.flatten)

/-- Their known differences on it. -/
def perOfK (perAccN : AccN → NetIn) (perAccC : AccC → CeresIn) (s : Pn) (t : Pc)
    (x : AccN × List (List Bool)) (y : AccC × List (List Bool)) : Prop :=
  BlocksKReal s t (perAccN x.1, x.2.flatten) (perAccC y.1, y.2.flatten)

/-- `dmg_agrees` with the real line over whole M-cycles (`netM`, `cerM`,
`m_steps` on `oam_phases` and `lcd_phases`), the real M-cycle blocks and the
real bus side. -/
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
    (hLocks : ∀ n c, RM n c → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RMem)
    (hLine : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → RMc (lineN a) (lineC b))
    (kl : KaniLcd) (kt : KaniTimer) (ki : KaniIf) (ks : KaniSeq) (kd : KaniDma)
    (kb : bus_side.KaniBusSide) (image : bus_side.Image)
    (perAccN : AccN → NetIn) (perAccC : AccC → CeresIn)
    (sideN : AccN → bus_side.Access) (sideC : AccC → bus_side.Access)
    (hPart : ∀ i j, RAcc i j → RAccReal (perAccN i) (perAccC j) ∧ sideN i = sideC j)
    (hJoySerial : Steps joyN joyC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RJO KJoy RJ)
    (hApu : Steps apuN apuC RAcc RAO KApu RA)
    {nextN : Cn → X →
      ((((Lk × MON × List (List Bool)) × SeenN) × Option Std.U8) × JON) × AON → Result Cn}
    {nextC : Cc → X →
      ((((Lk × MOC × List (List Bool)) × SeenC) × Option Std.U8) × JOC) × AOC → Result Cc}
    (hOut : ∀ dn dc x y, RC dn dc → x = y → RAcc (outN dn x) (outC dc y))
    (hNext : ∀ dn dc (x y : X) o p, RC dn dc → x = y →
      BusOut RMO BlocksOut (fun o p => o = p) RJO RAO o p →
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc y p = ok dc' ∧ RC dn' dc') :
    ∀ n c, RC n.1 c.1 →
      (((((RM n.2.1.1.1.1.1 c.2.1.1.1.1.1 ∧ RMem n.2.1.1.1.1.2 c.2.1.1.1.1.2) ∧
        BlocksRelated n.2.1.1.1.2 c.2.1.1.1.2) ∧ bus_side.BusRelated n.2.1.1.2 c.2.1.1.2) ∧
        RJ n.2.1.2 c.2.1.2) ∧ RA n.2.2 c.2.2) →
      Agree
        (close (fun d x => (outN d x, x)) nextN
          (bus locksN netM (fun x => [lineN x]) memN id (perOfN perAccN)
            (fun s i => bus_side.netBus image s (sideN i)) joyN apuN))
        (close (fun d x => (outC d x, x)) nextC
          (bus locksC cerM (fun y => [lineC y]) memC id (perOfC perAccC)
            (fun s j => bus_side.ceresBus image s (sideC j)) joyC apuC))
        (fun x y => x = y) (BusOut RMO BlocksOut (fun o p => o = p) RJO RAO)
        (dmgK outN outC
          (busK locksN locksC netM cerM (fun x => [lineN x])
            (fun y => [lineC y]) memN memC id
            (perOfN perAccN) (perOfC perAccC)
            (fun s i => bus_side.netBus image s (sideN i))
            (fun s j => bus_side.ceresBus image s (sideC j)) joyN joyC
            KM KMem (perOfK perAccN perAccC)
            (fun _ _ _ _ => False) KJoy KApu)) n c :=
  fun n c hc hb =>
  dmg_agrees (RL := fun _ => RM) (RDI := RMc) (ended := id)
    (fun _ l d hr i j hij =>
      match m_steps (oam_phases
        (lcd_phases kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD
          kHB kSG kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide hFirstStart)
        kW kani kR kE kEnd kH kEdge) l d hr i j hij with
      | Or.inl hk => Or.inl hk
      | Or.inr ⟨o, l', p, d', hn, hd, ho, hr'⟩ =>
        Or.inr ⟨o, l', p, d', hn, hd, forall2_eq_list ho, .scan, hr'⟩)
    (fun l d h => hLocks l d h.choose_spec) hMem
    (fun a b h => List.Forall₂.cons (hLine a b h) List.Forall₂.nil)
    ((hPer_real kl kt ki ks kd).comap
      (fun x : AccN × List (List Bool) => (perAccN x.1, x.2.flatten))
      (fun y : AccC × List (List Bool) => (perAccC y.1, y.2.flatten))
      (fun x y h => ⟨(hPart _ _ h.1).1, by
        rw [forall2_eq_list h.2]
        exact List.forall₂_same.2 fun _ _ => rfl⟩))
    (hBusSide_real kb image sideN sideC (fun _ _ h => (hPart _ _ h).2))
    hJoySerial hApu hOut hNext n c hc
    ⟨⟨⟨⟨⟨⟨.scan, hb.1.1.1.1.1⟩, hb.1.1.1.1.2⟩, hb.1.1.1.2⟩, hb.1.1.2⟩, hb.1.2⟩, hb.2⟩

end

/-! ## What the parts leave between them

`dmg_agrees_blocks` takes the parts' claims together as they are. The
M-cycle fits: the line's dots, the M-cycle blocks and the OAM write all
count it from E, where the line's relation holds it (`Aligned`), and mode
3's end, the line's at a dot's second edge, is at an even half dot, where
`mode3_may_end` has it (`endOf`). What does not yet:

- The line's input from the access (`hLine`). `lineN` and `lineC` see the
  M-cycle's access and what the memory gives. Ceres's LCDC write lands 2
  half dots before its access (`mapping-lcdc-write`), its SCX write reaches
  the mixer from the dot at `h = 7` (mod 8) (`mapping-scx-write`): both in
  the last dot of the M-cycle before the one that takes the access. The
  line's M-cycle has them there (`McIn.lcd`, its dots' SCX), but the CPU
  gives its access at the M-cycle's start: the write to come may depend on
  the byte this M-cycle reads. And the mixer's SCX, a level that holds
  between writes, must come from a register the memory part holds (the
  LCD's bit comes from the line's own state).
- The line timing, twice. The M-cycle blocks hold the line timing
  (`NetLcd`, `CeresLcd`) and the line holds it again (`NetLine`'s `h` and
  `ly`, the timing in ceres's PPU). Each pair is related, but nothing says
  that the two copies on a side are one. The same goes for LCDC's enable.
- The DMA's OAM write and its blocking come out of the M-cycle blocks,
  after the line's dots, and do not reach the line's OAM.
-/

end ceres_core.sketch.dmg.line
