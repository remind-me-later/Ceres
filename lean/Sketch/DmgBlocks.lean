import Sketch.DmgReal
import Sketch.DmgOamRead
import Sketch.DmgDmaVram
open Aeneas Aeneas.Std Result
open ceres_core ceres_core.bisim ceres_core.timer_if ceres_core.dma ceres_core.lcd

/-!
# The whole DMG from its parts

The real PPU line over whole M-cycles (`DmgMcycle.lean`'s `netS`, `cerS`,
with the CPU's OAM writes and the registers its next access writes, the
LCD's switch and the mixer's SCX) with any M-cycle blocks (`hPer`)
and the real bus side (`hBusSide_real`: HRAM, the boot ROM, FF50, the
undecoded I/O): `dmg_agrees_parts`, which `DmgDmaWired.lean` instantiates with
the real M-cycle blocks (`dmg_agrees_blocks`). The CPU's access is any type
that names the bus side's part (`sideN`, `sideC`), alike where the accesses
are related (`hSide`); the line's M-cycle gives whether mode
3 ended in each dot, which is what the M-cycle blocks take of it. The known
differences are the blocks' own: `KS` and the M-cycle blocks' (the bus side
has none), and those the open blocks bring.

The closing section says what the parts leave between them.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.sketch ceres_core.glue ceres_core.linedot

section

variable {Lk : Type} {locksN : NetLcdLine × U8 → Lk} {locksC : CerFull × U8 → Lk}
variable {Mn Mc AccN AccC MON MOC : Type}
variable {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
variable {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop} {RMem : Mn → Mc → Prop}
variable {lineN : AccN × MON → (LineAcc × VAcc) × Option U16}
  {lineC : AccC × MOC → (CerLineAcc × VAcc) × Option U16}
variable {aheadN : AccN → Ahead} {aheadC : AccC → Ahead}
variable {Pn Pc SeenN SeenC : Type}
variable {perN : Pn → AccN × List (List Bool) → Result (SeenN × Pn)}
variable {perC : Pc → AccC × List (List Bool) → Result (SeenC × Pc)}
variable {RSeen : SeenN → SeenC → Prop}
variable {KP : Pn → Pc → AccN × List (List Bool) → AccC × List (List Bool) → Prop}
variable {RP : Pn → Pc → Prop}
variable {Jn Jc JON JOC X : Type}
variable {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
variable {RJO : JON → JOC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop} {RJ : Jn → Jc → Prop}
variable {An Ac AON AOC : Type}
variable {apuN : An → AccN → Result (AON × An)} {apuC : Ac → AccC → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → AccN → AccC → Prop} {RA : An → Ac → Prop}
variable {Cn Cc : Type}
variable {outN : Cn → X → AccN} {outC : Cc → X → AccC}
variable {RC : Cn → Cc → Prop}

/-- The outline's bus with the line's registers the next access writes
(`Ahead`) beside the CPU's access: the line's M-cycle alone takes them. -/
def busAhead {Ls Ms Ps Bs Js As Lk Acc MO DI Seen BO JO AO X : Type}
    (locks : Ls → Lk) (line : Ls → DI × Ahead → Result ((List Bool × Option U8) × Ls)) (lineAcc : Acc × MO → DI)
    (mem : Ms → Acc × Lk → Result (MO × Ms))
    (per : Ps → Acc × List (List Bool) → Result (Seen × Ps))
    (side : Bs → Acc → Result (BO × Bs)) (joy : Js → Acc × X → Result (JO × Js))
    (apu : As → Acc → Result (AO × As)) :=
  bus (X := X) locks line (fun x : (Acc × Ahead) × MO => [(lineAcc (x.1.1, x.2), x.1.2)])
    (fun s x => mem s (x.1.1, x.2)) Prod.fst (fun s x => per s (x.1.1, x.2)) (fun s i => side s i.1)
    (fun s i => joy s (i.1.1, i.2)) (fun s i => apu s i.1)

/-- Its known differences, the blocks' (`busK`). -/
def busAheadK {Ln Lc Mn Mc Pn Pc Bn Bc Jn Jc An Ac Lk AccN AccC MON MOC DIn DIc SeenN SeenC
      BON BOC JON JOC X : Type}
    (locksN : Ln → Lk) (locksC : Lc → Lk)
    (lineN : Ln → DIn × Ahead → Result ((List Bool × Option U8) × Ln))
    (lineC : Lc → DIc × Ahead → Result ((List Bool × Option U8) × Lc))
    (accN : AccN × MON → DIn) (accC : AccC × MOC → DIc)
    (memN : Mn → AccN × Lk → Result (MON × Mn)) (memC : Mc → AccC × Lk → Result (MOC × Mc))
    (perN : Pn → AccN × List (List Bool) → Result (SeenN × Pn))
    (perC : Pc → AccC × List (List Bool) → Result (SeenC × Pc))
    (sideN : Bn → AccN → Result (BON × Bn)) (sideC : Bc → AccC → Result (BOC × Bc))
    (joyN : Jn → AccN × X → Result (JON × Jn)) (joyC : Jc → AccC × X → Result (JOC × Jc))
    (KLine : Ln → Lc → DIn × Ahead → DIc × Ahead → Prop)
    (KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop)
    (KP : Pn → Pc → AccN × List (List Bool) → AccC × List (List Bool) → Prop)
    (KBus : Bn → Bc → AccN → AccC → Prop) (KJoy : Jn → Jc → AccN × X → AccC × X → Prop)
    (KApu : An → Ac → AccN → AccC → Prop) :
    ((((Ln × Mn) × Pn) × Bn) × Jn) × An → ((((Lc × Mc) × Pc) × Bc) × Jc) × Ac →
      (AccN × Ahead) × X → (AccC × Ahead) × X → Prop :=
  busK locksN locksC lineN lineC (fun x : (AccN × Ahead) × MON => [(accN (x.1.1, x.2), x.1.2)])
    (fun x : (AccC × Ahead) × MOC => [(accC (x.1.1, x.2), x.1.2)])
    (fun s x => memN s (x.1.1, x.2)) (fun s x => memC s (x.1.1, x.2)) Prod.fst
    (fun s x => perN s (x.1.1, x.2)) (fun s x => perC s (x.1.1, x.2))
    (fun s i => sideN s i.1) (fun s i => sideC s i.1)
    (fun s i => joyN s (i.1.1, i.2)) (fun s i => joyC s (i.1.1, i.2)) KLine
    (fun s t x y => KMem s t (x.1.1, x.2) (y.1.1, y.2))
    (fun s t x y => KP s t (x.1.1, x.2) (y.1.1, y.2)) (fun s t x y => KBus s t x.1 y.1)
    (fun s t x y => KJoy s t (x.1.1, x.2) (y.1.1, y.2)) (fun s t x y => KApu s t x.1 y.1)

/-- `dmg_agrees` with the real line over whole M-cycles (`netS`, `cerS`,
`s_steps` on `oam_phases` and `lcd_phases`), the next access's register
writes found by a probe (`closeAhead`), any M-cycle blocks and the real bus
side. -/
-- @assumes mapping-mode3-start
-- @assumes mapping-lcd-switch-dot
-- @assumes mapping-oam-write
-- @assumes mapping-oam-read
theorem dmg_agrees_parts (kStep : ceres_core.scan.KaniScanStep)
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
    (hLocks : ∀ n c, RSV n c → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RMem)
    (hLine : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → RAccD (lineN a) (lineC b))
    (hAhead : ∀ i j, RAcc i j → aheadN i = aheadC j)
    (hPer : Steps perN perC (fun i j => RAcc i.1 j.1 ∧ List.Forall₂ (fun o p => o = p) i.2 j.2)
      RSeen KP RP)
    (kb : bus_side.KaniBusSide)
    {Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (sideN : AccN → bus_side.Access) (sideC : AccC → bus_side.Access)
    (hSide : ∀ i j, RAcc i j → sideN i = sideC j)
    (hJoySerial : Steps joyN joyC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RJO KJoy RJ)
    (hApu : Steps apuN apuC RAcc RAO KApu RA)
    {nextN : Cn → X →
      ((((Lk × MON × List (List Bool × Option U8)) × SeenN) × ((Option Std.U8 × Bool) × Std.U8)) × JON) × AON → Result Cn}
    {nextC : Cc → X →
      ((((Lk × MOC × List (List Bool × Option U8)) × SeenC) × ((Option Std.U8 × Bool) × Std.U8)) × JOC) × AOC → Result Cc}
    {KD : Cn → Cc → X → Prop}
    {KN : Cn → Cc → X → ((((Lk × MON × List (List Bool × Option U8)) × SeenN) × ((Option Std.U8 × Bool) × Std.U8)) × JON) × AON →
      ((((Lk × MOC × List (List Bool × Option U8)) × SeenC) × ((Option Std.U8 × Bool) × Std.U8)) × JOC) × AOC → Prop}
    (hOut : ∀ dn dc x, RC dn dc → KD dn dc x ∨ RAcc (outN dn x) (outC dc x))
    (hNext : ∀ dn dc (x : X) o p, RC dn dc →
      BusOut RMO RSeen (fun o p => o = p) RJO RAO o p → KN dn dc x o p ∨
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc x p = ok dc' ∧ RC dn' dc') :
    ∀ n c, RC n.1 c.1 →
      (((((RSV n.2.1.1.1.1.1 c.2.1.1.1.1.1 ∧ RMem n.2.1.1.1.1.2 c.2.1.1.1.1.2) ∧
        RP n.2.1.1.1.2 c.2.1.1.1.2) ∧ bus_side.SideRelated n.2.1.1.2 c.2.1.1.2) ∧
        RJ n.2.1.2 c.2.1.2) ∧ RA n.2.2 c.2.2) →
      Agree
        (closeAhead outN aheadN Ahead.hold nextN
          (busAhead locksN netSVD lineN memN perN
            (fun s i => bus_side.netBus board image s (sideN i)) joyN apuN))
        (closeAhead outC aheadC Ahead.hold nextC
          (busAhead locksC cerSVD lineC memC perC
            (fun s j => bus_side.ceresBus board image s (sideC j)) joyC apuC))
        (fun x y => x = y) (BusOut RMO RSeen (fun o p => o = p) RJO RAO)
        (closeAheadKD outN outC aheadN aheadC Ahead.hold Ahead.hold nextN nextC
          (busAhead locksN netSVD lineN memN perN
            (fun s i => bus_side.netBus board image s (sideN i)) joyN apuN)
          (busAhead locksC cerSVD lineC memC perC
            (fun s j => bus_side.ceresBus board image s (sideC j)) joyC apuC)
          (busAheadK locksN locksC netSVD cerSVD lineN lineC memN memC
            perN perC
            (fun s i => bus_side.netBus board image s (sideN i))
            (fun s j => bus_side.ceresBus board image s (sideC j)) joyN joyC
            KSVD KMem KP (fun _ _ _ _ => False) KJoy KApu) KD KN) n c := by
  have hL := lcd_phases kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD
      kHB kSG kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide hFirstStart
  have hLL := lcd_phases_latched kFD kF kRest kX kS kE kEdge
    (lcd_phases_first kStep kLead kTail kRest kF kX kS kE kEnd kH kani kStart kR kG kD kL kFL kRD
      kHB kSG kMR kST kSS kV hStart kOff kLcd kOn kFirst kEdge kExcl kEnter kSide hFirstStart)
  have hP := svd_steps <| sv_steps (s_steps (oam_phases hLL hL kW kani kR kE kEnd kH kEdge)
    (fun _ _ _ _ _ _ hr hi hx hK =>
      ⟨dma_dot kW kE kEnd kH kV kHB kSS kani kStart kG kD kL kFL kRD kR hL hr hi hx hK,
        dma_dot_run kW kE kEnd kH kV kHB kSS kani kStart kG kD kL kFL kRD kR hL hr hi hx hK⟩)
    (dscan_step kDS kF kRest kX kHB kMR kSG kST)
    kani kE kEnd kH kG kD kL kRD kEdge kExcl kRL) kV' kani kG kD kL kRD kExcl kE kEnd kH kEdge
  have hPer := hPer.comap
    (fun x : (AccN × Ahead) × List (List Bool) => (x.1.1, x.2))
    (fun y : (AccC × Ahead) × List (List Bool) => (y.1.1, y.2))
    (RI' := fun x y => (RAcc x.1.1 y.1.1 ∧ x.1.2 = y.1.2) ∧ List.Forall₂ (fun o p => o = p) x.2 y.2)
    (fun _ _ h => ⟨h.1.1, h.2⟩)
  have hB := bus_steps (X := X) (RL := fun _ => RSV) (RDI := RSVDc) (ended := Prod.fst)
    (RAcc := fun (i : AccN × Ahead) (j : AccC × Ahead) => RAcc i.1 j.1 ∧ i.2 = j.2)
    (dotsN := fun x : (AccN × Ahead) × MON => [(lineN (x.1.1, x.2), x.1.2)])
    (dotsC := fun x : (AccC × Ahead) × MOC => [(lineC (x.1.1, x.2), x.1.2)])
    (fun _ l d hr i j hij =>
      match hP l d hr i j hij with
      | Or.inl hk => Or.inl hk
      | Or.inr ⟨o, l', p, d', hn, hd, ho, hr'⟩ => Or.inr ⟨o, l', p, d', hn, hd, ho, .scan, hr'⟩)
    (fun l d h => hLocks l d h.choose_spec)
    (hMem.comap (fun x : (AccN × Ahead) × Lk => (x.1.1, x.2))
      (fun y : (AccC × Ahead) × Lk => (y.1.1, y.2)) (fun _ _ h => ⟨h.1.1, h.2⟩))
    (fun a b h => List.Forall₂.cons ⟨hLine (a.1.1, a.2) (b.1.1, b.2) ⟨h.1.1, h.2⟩, h.1.2⟩
      List.Forall₂.nil)
    hPer
    ((hBusSide_real kb board image sideN sideC (RAcc := RAcc) hSide).comap
      (Prod.fst : AccN × Ahead → AccN) (Prod.fst : AccC × Ahead → AccC) (fun _ _ h => h.1))
    (hJoySerial.comap (fun x : (AccN × Ahead) × X => (x.1.1, x.2))
      (fun y : (AccC × Ahead) × X => (y.1.1, y.2)) (fun _ _ h => ⟨h.1.1, h.2⟩))
    (hApu.comap (Prod.fst : AccN × Ahead → AccN) (Prod.fst : AccC × Ahead → AccC)
      (fun _ _ h => h.1))
  intro n c hc hb
  refine Steps.agree (Steps.closeAheadD hB hOut rfl hAhead hNext)
    ⟨hc, ⟨⟨⟨⟨⟨.scan, hb.1.1.1.1.1⟩, hb.1.1.1.1.2⟩, hb.1.1.1.2⟩, hb.1.1.2⟩, hb.1.2⟩, hb.2⟩

end

/-! ## What the parts leave between them

`dmg_agrees_parts` takes the parts' claims together as they are. The
M-cycle fits: the line's dots, the M-cycle blocks and the OAM write all
count it from E, where the line's relation holds it (`Aligned`), and mode
3's end, the line's at a dot's second edge, is at an even half dot, where
`mode3_may_end` has it (`endOf`). What does not yet:

- The line's input from the access (`hLine`). `lineN` gives the dots'
  inputs render takes that the scan does not drive, the CPU's bus among
  them (the SCX strobe), from the access and the memory alone; that they
  are those render has is not stated. The registers the next access writes
  (`Ahead`: LCDC's bit 7, the mixer's SCX) are found by a probe
  (`closeAhead`), which is the machine meant if the CPU decides its next
  access by what it has read before the M-cycle's last dot
  (`next-access-from-reads`). The probe's known differences are excused
  too (`closeAheadKD`): a difference of the M-cycle as it would be with
  nothing written, where the real one writes. So are the driver's own
  (`KD` on the access it gives, `KN` on what it takes back), which a CPU
  with cases its claims leave out has.
- Render's registers. With the LCD on, no block takes a write of LCDC's
  bits 1, 2 or 5, WY or WX; the top theorem names them (`KReg`,
  `DmgCpu.lean`).
- The line timing, twice. The M-cycle blocks hold the line timing
  (`NetLcd`, `CeresLcd`) and the line holds it again (`NetLine`'s `h` and
  `ly`, the timing in ceres's PPU). Each pair is related, but nothing says
  that the two copies on a side are one. The same goes for LCDC's enable.
- The OAM DMA beside the line. The line takes one in HBlank, VBlank,
  mode 3 and with the LCD off (`dma_dot`, `dma_dot_run`; elsewhere `KDma`), its run and its writes from the
  DMA's own M-cycle (`DmgDmaWired.lean`). What ceres's PPU sees of it in
  each dot is what the machine sets, from ceres's DMA (`seenOf`), but for
  the bytes it copied, which the memory reads (`bytesC`, any); the byte
  each side's memory read for it is the memory's to agree on (`hMem`,
  `hLine`).
-/

end ceres_core.sketch.dmg.line
