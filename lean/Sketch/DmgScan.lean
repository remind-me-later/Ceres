import Sketch.DmgMode3
import Ceres.Bisim.ScanDots
import Ceres.Bisim.LineRest
import Ceres.Bisim.Store
open Aeneas Aeneas.Std Result

/-!
# The OAM scan in the outline's line

`DmgMode3.lean` discharges mode 3's phases (`start`, `mode3`); this file
discharges the scan's (`scan`) from `scan_dot_steps` (Kani's three scan
claims, a dot at a time: `Ceres/Bisim/ScanDots.lean`), leaving how the line
holds the scan's blocks (`ScanInLine`):

- `hN`, `hC`: in the scan, the line's dot is the scan's (the netlist's two
  edges, ceres's read at the dots that have one), the netlist's pixel
  pipeline's, each edge after the scan's and fed its outputs (`pp`,
  `setP`; LCDC, LY, hclk, VBlank and the CPU's bus free, `freeN`), and
  the sprite store's after both, OAM's odd latches taking the X of the
  sprite at the scan's index (`lineStore`, `po`, `setO`; OAM's X, `oamX`),
  for the line being scanned (`lineN`, `lineC`: LY and LCDC bit 2, the
  same on both sides, `hLine`), on the line's state taken apart (`pn`,
  `pc`) and, the netlist's, put back (`setN`: `hGetN`, which keeps the
  line, `hKeepN`); ceres's dot is the model's on the netlist's Ys
  (`inN`), into a state `after` relates to the model's (`hAfter`: its
  model and its line), or a known difference of the line's (`KDot`; the
  instance has none in the scan: ceres's model reads the Y the line's
  copy of OAM holds); the rest left alone
  (`hFrame`); the dot draws
  nothing and mode 3 does not end in it (`out`): where `lineStore` goes
  through and leaves the pipeline as `pipe_at` has it (its pixel counter
  cleared, so the stop does not rise: `LineDot.lean`'s `lineDot_scan`).
- `hRS`: the scan phase's relation is the scan's (`ScanRel`, and its
  flip-flops as `flags_at` has them, `FlagsAt`, which make its outputs
  `scan_inputs`'s: Kani's `netlist_scan_flags`; a visible line) and the
  pipeline's (`PipeAt`, Kani's `pipe_at` a half dot behind the scan's next
  edge) and the store's (`StoreAt`, Kani's `store_at`: each slot holds
  the X OAM gave for its sprite) with the rest of the line's (`F`).
- `hEnd`: once the scan's last edge has run (`ScanEnd`: the netlist's slots
  hold ceres's first ten sprites, `scan_end_saves`, and the pipeline is as
  `before_start` has it, and the scan ended, and the store's slots hold
  the X of the sprites in them: `line_store_dot`), the line is at mode 3's
  start, as `RL start` has it: the store's mapping onto mode 3's loop,
  ceres's objects (`scan_into_mode3`'s `hStart`).
- `oamY`, `hIn`: the line holds a copy of OAM's Ys, and the scan's dot
  input is the Ys it holds for the dot's sprites (`ysAt`), so the scan's
  relation is the pinned one (`ScanRelY`, `scan_dot_pinned`) and OAM
  never gives a dot a Y other than its window's (the scan's known
  difference, `ScanDotK`, does not arise).

Where the scan starts, the line's end (`scan_starts`; the store as
`store_at` has it there, `netlist_store_start`), is HBlank's or VBlank's
phase to reach (`DmgHBlank.lean`'s `hEnd`).
-/

namespace ceres_core.sketch.dmg
open ceres_core.bisim ceres_core.scan
open ceres_core.ppu.display.objects.relation

/-- How the line holds the scan's blocks, the netlist's scan and OAM
latches and ceres's search, in the scan phase. -/
structure ScanInLine {Ln Lc DIn DIc DO : Type}
    (dotN : Ln → DIn → Result (DO × Ln)) (dotC : Lc → DIc → Result (DO × Lc))
    (RDI : DIn → DIc → Prop) (KDot : Ln → Lc → DIn → DIc → Prop) (RL : Phase → Ln → Lc → Prop) where
  lineN : Ln → Line
  lineC : Lc → Line
  pn : Ln → NetSide × I32
  pc : Lc → CeresSide × I32
  setN : Ln → NetSide × I32 → Ln
  after : Lc → CeresSide × I32 → Lc → Prop
  inN : Ln → DIn → ScanIn
  out : DO
  pp : Ln → ceres_netlist.render_edge.NetPipeline
  setP : Ln → ceres_netlist.render_edge.NetPipeline → Ln
  freeN : DIn → ceres_core.ppu.display.background.relation.rest.Free ×
    ceres_core.ppu.display.background.relation.rest.Free
  po : Ln → ceres_netlist.oam.NetOamLatches
  setO : Ln → ceres_netlist.oam.NetOamLatches → Ln
  oamX : Ln → Std.Array U8 40#usize
  oamY : Ln → Std.Array U8 40#usize
  F : Ln → Lc → Prop
  hGetN : ∀ n s, pn (setN n s) = s
  hGetP : ∀ n p, pp (setP n p) = p
  hPN : ∀ n p, pn (setP n p) = pn n
  hLP : ∀ n p, lineN (setP n p) = lineN n
  hFrameP : ∀ n c p, F n c → F (setP n p) c
  hGetO : ∀ n o, po (setO n o) = o
  hON : ∀ n o, pn (setO n o) = pn n
  hOP : ∀ n o, pp (setO n o) = pp n
  hLO : ∀ n o, lineN (setO n o) = lineN n
  hFrameO : ∀ n c o, F n c → F (setO n o) c
  hXN : ∀ n s, oamX (setN n s) = oamX n
  hXP : ∀ n p, oamX (setP n p) = oamX n
  hXO : ∀ n o, oamX (setO n o) = oamX n
  hYN : ∀ n s, oamY (setN n s) = oamY n
  hYP : ∀ n p, oamY (setP n p) = oamY n
  hYO : ∀ n o, oamY (setO n o) = oamY n
  hIn : ∀ n i, inN n i = ysAt (oamY n) (pn n).2
  hAfter : ∀ c t c', after c t c' → pc c' = t ∧ lineC c' = lineC c
  hKeepN : ∀ n s, lineN (setN n s) = lineN n
  hLine : ∀ n c, F n c → lineN n = lineC c
  hRS : ∀ n c, RL .scan n c ↔
    ScanRelY (oamY n) (lineN n) (pn n) (pc c) ∧ (ceres_core.rest.FlagsAt (pn n) ∧ (lineN n).ly < 144#u8) ∧
      ceres_core.rest.PipeAt (pp n, (pn n).2) ∧
      ceres_core.rest.StoreAt (oamX n) (pn n) (pp n) (po n) ∧ F n c
  hFrame : ∀ n c s t c', F n c → after c t c' → F (setN n s) c'
  hN : ∀ n c i r, RL .scan n c →
    ceres_core.rest.lineStore (lineN n) (oamX n) ((pn n, pp n), po n) (inN n i, freeN i) =
      ok ((), r) → ceres_core.rest.PipeAt (r.1.2, r.1.1.2) →
    dotN n i = ok (out, setO (setP (setN n r.1.1) r.1.2) r.2)
  hC : ∀ n c i j t, RL .scan n c → cerScan (lineC c) (pc c) (inN n i) = ok ((), t) →
    KDot n c i j ∨ ∃ c', dotC c j = ok (out, c') ∧ after c t c'
  hEnd : ∀ n c s t p o c', F n c → after c t c' → ScanEnd (lineN n) s t →
    ppu.display.objects.relation.scan_ended s.1.scan = ok true →
    (∃ q, ceres_core.ppu.display.background.relation.pipeline.before_start p = ok q ∧
      ceres_netlist.render_edge.NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq p q = ok true) →
    ceres_core.rest.StoreAt (oamX n) s p o →
    RL .start (setO (setP (setN n s) p) o) c'

section

variable {Ln Lc DIn DIc DO : Type}
variable {dotN : Ln → DIn → Result (DO × Ln)} {dotC : Lc → DIc → Result (DO × Lc)}
variable {RDI : DIn → DIc → Prop} {KDot : Ln → Lc → DIn → DIc → Prop}
variable {RL : Phase → Ln → Lc → Prop}

/-! ### The CPU's locks on VRAM and OAM, from the PPU's state. -/

variable {Lk : Type} {locksN : Ln → Lk} {locksC : Lc → Lk}

/-! ### The memory: VRAM, OAM, work RAM, the cartridge. -/

variable {Mn Mc AccN AccC MON MOC : Type}
variable {memN : Mn → AccN × Lk → Result (MON × Mn)} {memC : Mc → AccC × Lk → Result (MOC × Mc)}
variable {RAcc : AccN → AccC → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → AccN × Lk → AccC × Lk → Prop} {RM : Mn → Mc → Prop}

/-! ### The M-cycle's dots, from the access and what the memory gives. -/

variable {dotsN : AccN × MON → List DIn} {dotsC : AccC × MOC → List DIc}
variable {ended : DO → Bool}

/-! ### The M-cycle blocks: LCD timing, timer, IF, OAM DMA. -/

variable {Pn Pc SeenN SeenC : Type}
variable {perN : Pn → AccN × List Bool → Result (SeenN × Pn)}
variable {perC : Pc → AccC × List Bool → Result (SeenC × Pc)}
variable {RSeen : SeenN → SeenC → Prop} {KP : Pn → Pc → AccN × List Bool → AccC × List Bool → Prop}
variable {RP : Pn → Pc → Prop}

/-! ### The rest of the bus: HRAM, boot ROM and undecoded I/O; the joypad
and the serial port; the APU. One step an M-cycle each, taking the access. -/

variable {Bn Bc BON BOC : Type}
variable {busN : Bn → AccN → Result (BON × Bn)} {busC : Bc → AccC → Result (BOC × Bc)}
variable {RBO : BON → BOC → Prop} {KBus : Bn → Bc → AccN → AccC → Prop} {RB : Bn → Bc → Prop}
variable {Jn Jc JON JOC X : Type}
variable {joyN : Jn → AccN × X → Result (JON × Jn)} {joyC : Jc → AccC × X → Result (JOC × Jc)}
variable {RJO : JON → JOC → Prop} {KJoy : Jn → Jc → AccN × X → AccC × X → Prop} {RJ : Jn → Jc → Prop}
variable {An Ac AON AOC : Type}
variable {apuN : An → AccN → Result (AON × An)} {apuC : Ac → AccC → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → AccN → AccC → Prop} {RA : An → Ac → Prop}

/-! ### The CPU. It takes the outside input `X` (the joypad's buttons, the
serial line), gives its access, and takes back everything the bus gave. -/

variable {Cn Cc : Type}
variable {outN : Cn → X → AccN} {outC : Cc → X → AccC}
variable {RC : Cn → Cc → Prop}

/-- The scan phase of the line, from Kani's scan claims a dot at a time:
a dot from the scan's states leaves the line in the scan or, its last edge
run, at mode 3's start. -/
-- @assumes scan-lead-in-agrees
-- @assumes scan-step-agrees
-- @assumes scan-tail-agrees
theorem scan_phase (kStep : KaniScanStep) (kLead : KaniScanLeadIn) (kTail : KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (m : ScanInLine dotN dotC RDI KDot RL) :
    StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL .scan)
      (fun n c => ∃ k', RL k' n c) := by
  intro n c hr i j _
  obtain ⟨hs, ⟨hfl, hly⟩, hp, hst, hf⟩ := (m.hRS n c).1 hr
  have hrange := ceres_core.rest.scan_rel_range hs.rel
  have hpc0 : m.pc c = ((m.pc c).1, (m.pn n).2) := Prod.ext rfl hs.1.symm
  have hs' : ScanRelY (m.oamY n) (m.lineN n) ((m.pn n).1, (m.pn n).2)
      ((m.pc c).1, (m.pn n).2) := by
    rw [← hpc0]
    exact hs
  obtain ⟨n1, c1, b, hn0, hc0, hr'⟩ :=
    scan_dot_pinned kStep kLead kTail (m.oamY n) (m.lineN n) hs'
  have hn : netScan (m.lineN n) (m.pn n) (m.inN n i) = ok ((), (n1, b)) := by
    rw [m.hIn n i]
    exact hn0
  have hc : cerScan (m.lineC c) (m.pc c) (m.inN n i) = ok ((), (c1, b)) := by
    rw [m.hIn n i, ← m.hLine n c hf, hpc0]
    exact hc0
  generalize hs2 : ((n1, b) : NetSide × I32) = s at hn hr'
  generalize ht2 : ((c1, b) : CeresSide × I32) = t at hc hr'
  · rcases m.hC n c i j t hr hc with k | ⟨c', hdc, ha⟩
    · exact Or.inl k
    obtain ⟨hpc, -⟩ := m.hAfter c t c' ha
    obtain ⟨q, o', hl, hfl', hqp, hst', hq163⟩ := ceres_core.rest.line_store_dot kF kRest kX kS
      (f := m.freeN i) hfl hp hst hly hrange.1 hrange.2 hn
    refine Or.inr ⟨m.out, m.setO (m.setP (m.setN n s) q) o', m.out, c', ?_, hdc, rfl, ?_⟩
    · exact m.hN n c i ((s, q), o') hr hl hqp
    · rcases hr' with hr' | he
      · refine ⟨.scan, (m.hRS _ _).2 ⟨?_, ⟨?_, ?_⟩, ?_, ?_,
          m.hFrameO _ _ _ (m.hFrameP _ _ _ (m.hFrame n c s t c' hf ha))⟩⟩
        · rw [m.hYO, m.hYP, m.hYN, m.hLO, m.hLP, m.hON, m.hPN, m.hGetN, hpc, m.hKeepN]
          exact hr'
        · rw [m.hON, m.hPN, m.hGetN]
          exact hfl'
        · rw [m.hLO, m.hLP, m.hKeepN]
          exact hly
        · rw [m.hOP, m.hGetP, m.hON, m.hPN, m.hGetN]
          exact hqp
        · rw [m.hXO, m.hXP, m.hXN, m.hON, m.hPN, m.hGetN, m.hOP, m.hGetP, m.hGetO]
          exact hst'
      · obtain ⟨hp', hpv', hpf'⟩ := hfl'
        exact ⟨.start, m.hEnd n c s t q o' c' hf ha he
          (ceres_core.rest.flags_ended hpf' (by have := he.2.1; omega)) (hq163 he.2.1) hst'⟩

/-- The outline's `hPhase` with the scan's and mode 3's phases discharged:
the other phases' claims (`hOther`: HBlank, VBlank, the LCD off, line 0)
and how the line holds the scan's and mode 3's blocks give it all. -/
theorem phases_with_scan (kStep : KaniScanStep) (kLead : KaniScanLeadIn) (kTail : KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kE : ceres_core.rest.KaniScanEnded)
    (kani : ceres_core.mode3.KaniMode3Dot) (kStart : ceres_core.mode3.KaniMode3Start)
    (kR : ceres_core.mode3.KaniRuns)
    (ms : ScanInLine dotN dotC RDI KDot RL) (m : Mode3InLine dotN dotC RDI KDot RL)
    (hOther : ∀ k, k ≠ .scan → k ≠ .start → k ≠ .mode3 →
      StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL k) (fun n c => ∃ k', RL k' n c)) :
    ∀ k, StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL k)
      (fun n c => ∃ k', RL k' n c) :=
  phases_with_mode3 kani kStart kR kE m fun k h1 h2 => by
    cases k with
    | scan => exact scan_phase kStep kLead kTail kRest kF kX kS ms
    | start => exact absurd rfl h1
    | mode3 => exact absurd rfl h2
    | hblank => exact hOther _ (by intro h; cases h) h1 h2
    | vblank => exact hOther _ (by intro h; cases h) h1 h2
    | off => exact hOther _ (by intro h; cases h) h1 h2
    | first => exact hOther _ (by intro h; cases h) h1 h2

/-- `dmg_agrees` with the line's scan and mode 3 phases taken from Kani's
harnesses (`phases_with_scan`). -/
theorem dmg_agrees_scan (kStep : KaniScanStep) (kLead : KaniScanLeadIn) (kTail : KaniScanTail)
    (kRest : ceres_core.rest.KaniRestScan) (kF : ceres_core.rest.KaniScanFlags)
    (kX : ceres_core.rest.KaniScanKeepsXs) (kS : ceres_core.rest.KaniStoreEdge)
    (kE : ceres_core.rest.KaniScanEnded)
    (kani : ceres_core.mode3.KaniMode3Dot) (kStart : ceres_core.mode3.KaniMode3Start)
    (kR : ceres_core.mode3.KaniRuns)
    (ms : ScanInLine dotN dotC RDI KDot RL) (m : Mode3InLine dotN dotC RDI KDot RL)
    (hOther : ∀ k, k ≠ .scan → k ≠ .start → k ≠ .mode3 →
      StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL k) (fun n c => ∃ k', RL k' n c))
    (hLocks : ∀ n c, (∃ k, RL k n c) → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RMO KMem RM)
    (hDots : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → List.Forall₂ RDI (dotsN a) (dotsC b))
    (hPer : Steps perN perC
      (fun i j => RAcc i.1 j.1 ∧ List.Forall₂ (fun o p => o = p) i.2 j.2) RSeen KP RP)
    (hBusSide : Steps busN busC RAcc RBO KBus RB)
    (hJoySerial : Steps joyN joyC (fun i j => RAcc i.1 j.1 ∧ i.2 = j.2) RJO KJoy RJ)
    (hApu : Steps apuN apuC RAcc RAO KApu RA)
    {nextN : Cn → X → ((((Lk × MON × List DO) × SeenN) × BON) × JON) × AON → Result Cn}
    {nextC : Cc → X → ((((Lk × MOC × List DO) × SeenC) × BOC) × JOC) × AOC → Result Cc}
    (hOut : ∀ dn dc x y, RC dn dc → x = y → RAcc (outN dn x) (outC dc y))
    (hNext : ∀ dn dc (x y : X) o p, RC dn dc → x = y → BusOut RMO RSeen RBO RJO RAO o p →
      ∃ dn' dc', nextN dn x o = ok dn' ∧ nextC dc y p = ok dc' ∧ RC dn' dc') :
    ∀ n c, RC n.1 c.1 →
      ((((((∃ k, RL k n.2.1.1.1.1.1 c.2.1.1.1.1.1) ∧ RM n.2.1.1.1.1.2 c.2.1.1.1.1.2) ∧
        RP n.2.1.1.1.2 c.2.1.1.1.2) ∧ RB n.2.1.1.2 c.2.1.1.2) ∧ RJ n.2.1.2 c.2.1.2) ∧
        RA n.2.2 c.2.2) →
      Agree
        (close (fun d x => (outN d x, x)) nextN
          (bus locksN dotN dotsN memN ended perN busN joyN apuN))
        (close (fun d x => (outC d x, x)) nextC
          (bus locksC dotC dotsC memC ended perC busC joyC apuC))
        (fun x y => x = y) (BusOut RMO RSeen RBO RJO RAO)
        (dmgK outN outC
          (busK locksN locksC dotN dotC dotsN dotsC memN memC ended perN perC
            busN busC joyN joyC KDot KMem KP KBus KJoy KApu)) n c :=
  dmg_agrees (phases_with_scan kStep kLead kTail kRest kF kX kS kE kani kStart kR ms m hOther)
    hLocks hMem hDots hPer hBusSide hJoySerial hApu hOut hNext

end

end ceres_core.sketch.dmg
