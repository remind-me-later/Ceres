import Sketch.Dmg
import Ceres.Bisim.Mode3
import Ceres.Bisim.LineRest
import Ceres.Bisim.Length
import Ceres.Bisim.Mode3Fed
open Aeneas Aeneas.Std Result

/-!
# Mode 3 in the outline's line

`dmg_agrees` takes the PPU's line a dot at a time, phase by phase
(`hPhase`), each phase's claim a hypothesis. This file discharges two of
them from Kani's harnesses, through Aeneas's translation: mode 3's first
dot (`start`, from the scan's end: `mode3_start_steps`, on
`netlist_mode3_start`) and the rest of mode 3 (`mode3`: `mode3_dot_steps`,
on the dot harnesses). What stands for them is how the line holds mode 3's
blocks (`Mode3InLine`):

- `hN`, `hC`, `hCs`: in those phases, the netlist's dot is the pipeline's
  dot (its two edges, the same in both phases) fed by the scan's, ended
  (`Ceres/Bisim/Mode3Fed.lean`'s `netFed`: the scan's outputs and the
  inputs it does not drive make the pipeline's, as in HBlank and the scan;
  the scan, ended, stays ended, Kani's `netlist_scan_ended`), on the line's
  state taken apart (`pn`) and put back (`setN`, which `pn`
  takes out again: `hGetN`) into the rest of the line as the dot leaves
  it (`restN`: OAM's latches and the store move in every dot); ceres's
  dot gives what the mode 3 loop's dot (its first, or the loop's) gives,
  from the loop the line holds (`pc`)
  with the input ceres's line gives it (`inC`, from its state: the mixer's
  SCX and what its PPU reads, `CerIn`), into a state `after` relates to
  the loop's, or is a known difference of the line's (`KDot`: on the
  PPU, a WY match in mode 3, `window-armed-in-mode3`). The PPU's dot runs
  other units around the loop (the WY unit's counters change in every
  dot, which the loop never reads), and ends the line as the loop draws
  it (`ppu::display::glue`, Kani's `glue_*`, stated as
  `Ceres/Bisim/Glue.lean`'s `KaniGlue`, and put together into the
  PPU's dot in `Ceres/Bisim/GlueDot.lean`'s `ppu_dot`, one dot after another
  in `Ceres/Bisim/GlueNext.lean`'s `dot_chains`, and as the line
  takes them in `Ceres/Bisim/GlueLine.lean`'s `cer_line_dot` and
  `cer_line_start`). The dot gives
  whether mode 3 ended (`endN`).
- `hI`: related dot inputs give the same mixer's SCX (`FedRel`: ceres's dot
  reads no other part of the dot's input; the inputs render takes and the
  scan's Ys are the netlist's alone, ceres's reads its own).
- `hRS`, `hRL`: the phases' relations are the blocks' (at the start, ceres's
  loop at its first dot and ready for it where the registers are alike, `atS`
  and `hReady`; with the dot no known difference it is `Starting`,
  `starting_of_not_fedStartK`; `Related`) and the scan's (`ScanIdle`, at
  `163` for the first dot, `167` on line 0 after the LCD is turned on) with
  the rest of the line's (`F`), which a mode 3 dot keeps (`hFrame`, told the
  netlist's step, `netFed`, and the pair after it, the scan idle, as `hStep`
  and `hEnd` are). `after` is told ceres's output, whether
  the line was drawn before the dot: a dot into related states did not end
  mode 3 (a related pair's netlist has not stopped, Kani's `KaniRuns`, and
  the netlist's stop is ceres's output), so `hFrame` and `hStep` take only
  the dots that did not.
- `hStep`: a dot that left the loop related leaves the line holding the
  loop (`pc` of the state after is the loop's), or in a phase after it:
  the PPU ends the line in the dot the loop draws it, and HBlank's
  relation takes the netlist's last dot of mode 3 (`RL hblank`; on line
  143, whose HBlank runs into VBlank, VBlank's).
- `hCut`: mode 3's states are short of the line's last dot (`903`),
  `dmg-lines-not-cut` (Kani's, the lead-in restarted at most seven
  times: `lead-in-restarts-few`, measured).
- `hEnd`: once ceres has drawn the line and the netlist's mode 3 stopped
  (`Ended`; ceres's output, `p`, is then that it had drawn the line before
  the dot, `DotOut`), the line is in HBlank, as `RL hblank` has it (Kani's
  `mode3-end-background` for the pipeline; HBlank's relation is
  `DmgHBlank.lean`'s), or, on line 143, in VBlank's.
- `hK`, `hKs`: the line's known difference takes mode 3's (`FedK`,
  `FedStartK`: the guard turns away the edges the scan feeds).

The scan's side of the join, that the scan's last dot leaves the line in
`start`'s relation, is the scan's phase's claim (`scan_then_mode3` gives
it for the whole scan with `R3 := Starting`; a dot's cut of the scan is
open). The dot's output is only whether mode 3 ended: the pixels it draws
are not compared yet.
-/

namespace ceres_core.sketch.dmg
open ceres_core.bisim ceres_core.mode3
open ceres_core.ppu.display.background.relation ceres_netlist.render_edge

/-- How the line holds mode 3's blocks, the netlist's pipeline and ceres's
loop, in the phases they run (`start`, `mode3`). -/
structure Mode3InLine {Ln Lc DIn DIc DO : Type}
    (dotN : Ln → DIn → Result (DO × Ln)) (dotC : Lc → DIc → Result (DO × Lc))
    (RDI : DIn → DIc → Prop) (KDot : Ln → Lc → DIn → DIc → Prop) (RL : Phase → Ln → Lc → Prop) where
  pn : Ln → NetPipeline × (ppu.display.objects.relation.Line × (ceres_netlist.oam_scan.NetScan × I32))
  pc : Lc → Mode3Loop
  setN : Ln → NetPipeline × (ppu.display.objects.relation.Line ×
    (ceres_netlist.oam_scan.NetScan × I32)) → Ln
  restN : Ln → DIn → Ln
  after : Lc → Bool → Mode3Loop → Lc → Prop
  inN : Ln → DIn → FedIn
  inC : Lc → DIc → CerIn
  endN : Bool → DO
  outN : Bool × Bool → DO
  F : Ln → Lc → Prop
  atS : Ln → Lc → Prop
  lag : Lc → ℕ
  hGetN : ∀ n s, pn (setN n s) = s
  hI : ∀ n c i j, RDI i j → FedRel (inN n i) (inC c j)
  hRS : ∀ n c, RL .start n c ↔ atS n c ∧
    (ceres_core.rest.ScanIdle (pn n).2 ∧ (pn n).2.2.2.val ≤ 167) ∧ F n c
  hReady : ∀ n c, atS n c → Ready (pn n).1 (pc c)
  hRL : ∀ n c, RL .mode3 n c ↔ Related (lag c) (pn n).1 (pc c) ∧ ceres_core.rest.ScanIdle (pn n).2 ∧ F n c
  hLagS : ∀ n c p t c', RL .start n c → after c p t c' → lag c' = 0
  hLag : ∀ n c p t c', RL .mode3 n c → after c p t c' → lag c' = lag c - 1
  hFrame : ∀ n c i o s k t c', F n c → netFed (pn n) (inN n i) = ok (o, s) → after c false t c' →
    Related k s.1 t → ceres_core.rest.ScanIdle s.2 → F (setN (restN n i) s) c'
  hNs : ∀ n c i j o s p t, RL .start n c → ¬ FedStartK (pn n) (pc c) (inN n i) (inC c j) →
    netFed (pn n) (inN n i) = ok (o, s) → cerStart (pc c) (inC c j) = ok (p, t) → DotOut o p →
    dotN n i = ok (outN o, setN (restN n i) s)
  hN : ∀ n c i j o s p t, RL .mode3 n c → ¬ FedK (lag c) (pn n) (pc c) (inN n i) (inC c j) →
    netFed (pn n) (inN n i) = ok (o, s) → cerStep (pc c) (inC c j) = ok (p, t) → DotOut o p →
    dotN n i = ok (outN o, setN (restN n i) s)
  hOut : ∀ o p, DotOut o p → outN o = endN p
  hCs : ∀ n c j p t, RL .start n c → Starting (pn n).1 (pc c) →
    cerStart (pc c) (inC c j) = ok (p, t) →
    (∀ i, KDot n c i j) ∨ ∃ c', dotC c j = ok (endN p, c') ∧ after c p t c'
  hC : ∀ n c j p t, RL .mode3 n c → cerStep (pc c) (inC c j) = ok (p, t) →
    (∀ i, KDot n c i j) ∨ ∃ c', dotC c j = ok (endN p, c') ∧ after c p t c'
  hStep : ∀ n c i o s k t c', F n c → netFed (pn n) (inN n i) = ok (o, s) → after c false t c' →
    Related k s.1 t → ceres_core.rest.ScanIdle s.2 → pc c' = t ∨ ∃ k, RL k (setN (restN n i) s) c'
  hEnd : ∀ n c i o s t c' p, F n c → netFed (pn n) (inN n i) = ok (o, s) → after c p t c' →
    Ended s.1 t → ceres_core.rest.ScanIdle s.2 → p = true →
    ∃ k, RL k (setN (restN n i) s) c'
  hCut : ∀ n c, RL .mode3 n c → (pn n).2.2.2.val ≤ 901
  hKs : ∀ n c i j, RL .start n c → FedStartK (pn n) (pc c) (inN n i) (inC c j) → KDot n c i j
  hK : ∀ n c i j, RL .mode3 n c → FedK (lag c) (pn n) (pc c) (inN n i) (inC c j) → KDot n c i j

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


/-- The outputs `DotOut` relates end mode 3 together: the netlist's mode 3
stops at the dot's second edge where ceres had drawn the line. -/
theorem dotOut_ended {s : Bool × Bool} {d : Bool} (h : DotOut s d) : s.2 = d := by
  rcases h with ⟨rfl, -, h⟩ | ⟨rfl, -, h⟩ <;> exact h

/-- A dot that leaves the pipeline related to the loop did not end mode 3
in it: the netlist's mode 3 runs on in related states (`KaniRuns`), and
ceres's output is the netlist's stop. -/
theorem related_out_false (kR : ceres_core.mode3.KaniRuns) {x i o s p t k}
    (hn : netFed x i = ok (o, s)) (ho : DotOut o p) (hr : Related k s.1 t) : p = false := by
  have hs := netFed_stop hn
  obtain ⟨g, hg, -⟩ := hr
  rw [ceres_core.mode3.related_stop kR hg] at hs
  rw [← dotOut_ended ho]
  exact (Result.ok_injective hs).symm

/-- Ceres's state after a dot of mode 3 that left the loop related: in mode
3's relation, or in HBlank's (`hStep`). -/
theorem after_related (m : Mode3InLine dotN dotC RDI KDot RL) {n c i o s t c'} (hf : m.F n c)
    (hn : netFed (m.pn n) (m.inN n i) = ok (o, s))
    (ha : m.after c false t c') (hr : Related (m.lag c') s.1 t) (hs : ceres_core.rest.ScanIdle s.2) :
    ∃ k', RL k' (m.setN (m.restN n i) s) c' := by
  rcases m.hStep n c i o s _ t c' hf hn ha hr hs with hpc | hh
  · exact ⟨.mode3, (m.hRL _ _).2
      ⟨by rw [m.hGetN, hpc]; exact hr, by rw [m.hGetN]; exact hs,
        m.hFrame n c i o s _ t c' hf hn ha hr hs⟩⟩
  · exact hh

/-- Mode 3's first dot in the line, from Kani's start harness: from the
scan's end, a dot leaves the line in mode 3. -/
theorem start_phase (kStart : KaniMode3Start) (kR : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded)
    (m : Mode3InLine dotN dotC RDI KDot RL) :
    StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL .start)
      (fun n c => ∃ k', RL k' n c) := by
  have b := mode3_start_fed_steps kStart kE
  have e := StepsInto.embedRelOut b m.pn m.pc (fun n i s => m.setN (m.restN n i) s) m.inN m.inC
    m.outN m.endN (RL .start) (fun n c => ∃ k', RL k' n c) m.after
    (fun n c j => ∀ i, KDot n c i j)
    (fun n c i j o s p t _ hf hk hn hc ho => m.hNs n c i j o s p t hf hk hn hc ho)
    (fun n c j p t hb hf hc => m.hCs n c j p t hf hb.1 hc)
    (RI' := RDI) (fun n c i j _ _ h => m.hI n c i j h) (RO' := fun o p => o = p)
    m.hOut
    (fun n c i s t c' o p hf hn ho hr ha => by
      obtain rfl := related_out_false kR hn ho hr.1
      exact after_related (i := i) m ((m.hRS n c).1 hf).2.2 hn ha
        ((m.hLagS n c _ t c' hf ha).symm ▸ hr.1) hr.2)
  intro n c hr i j hij
  obtain ⟨hat, h2, -⟩ := (m.hRS n c).1 hr
  by_cases hk : FedStartK (m.pn n) (m.pc c) (m.inN n i) (m.inC c j)
  · exact Or.inl (m.hKs n c i j hr hk)
  have h1 := starting_of_not_fedStartK kE h2.1 h2.2 (m.hReady n c hat) hk
  rcases e n c ⟨⟨h1, h2.1, h2.2⟩, hr⟩ i j hij with (k | k) | x
  · exact Or.inl (m.hKs n c i j hr k)
  · exact Or.inl (k i)
  · exact Or.inr x

/-- The mode 3 phase of the line, from Kani's dot harnesses: a dot from
mode 3's states leaves the line in mode 3 or, the line drawn, in HBlank. -/
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
-- @assumes dmg-lines-not-cut
theorem mode3_phase (kani : Mode3Dot) (kR : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded)
    (m : Mode3InLine dotN dotC RDI KDot RL) :
    StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL .mode3)
      (fun n c => ∃ k', RL k' n c) := by
  intro n0 c0 hr0
  have b := mode3_fed_steps kani kE (m.lag c0)
  have e := StepsInto.embedRelOut b m.pn m.pc (fun n i s => m.setN (m.restN n i) s) m.inN m.inC
    m.outN m.endN (fun n c => RL .mode3 n c ∧ m.lag c = m.lag c0) (fun n c => ∃ k', RL k' n c)
    m.after (fun n c j => ∀ i, KDot n c i j)
    (fun n c i j o s p t _ hf hk hn hc ho =>
      m.hN n c i j o s p t hf.1 (hf.2.symm ▸ hk) hn hc ho)
    (fun n c j p t _ hf hc => m.hC n c j p t hf.1 hc)
    (RI' := RDI) (fun n c i j _ _ h => m.hI n c i j h) (RO' := fun o p => o = p)
    m.hOut
    (by
      rintro n c i s t c' o p hf hn ho ⟨hr | he, hs⟩ ha
      · obtain rfl := related_out_false kR hn ho hr
        refine after_related (i := i) m ((m.hRL n c).1 hf.1).2.2 hn ha ?_ hs
        rw [m.hLag n c _ t c' hf.1 ha, hf.2]
        exact hr
      · have hp : p = true := by
          have hst := netFed_stop hn
          rw [he.2.1] at hst
          rw [← dotOut_ended ho]
          exact (Result.ok_injective hst).symm
        exact m.hEnd n c i o s t c' p ((m.hRL n c).1 hf.1).2.2 hn ha he hs hp)
  intro i j hij
  obtain ⟨h1, h2, -⟩ := (m.hRL n0 c0).1 hr0
  rcases e n0 c0 ⟨⟨h1, h2, m.hCut n0 c0 hr0⟩, hr0, rfl⟩ i j hij with (k | k) | x
  · exact Or.inl (m.hK n0 c0 i j hr0 k)
  · exact Or.inl (k i)
  · exact Or.inr x

/-- The outline's `hPhase` with mode 3's phases discharged: the other
phases' claims (`hOther`) and how the line holds mode 3's blocks give it
all. -/
theorem phases_with_mode3 (kani : Mode3Dot) (kStart : KaniMode3Start)
    (kR : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded)
    (m : Mode3InLine dotN dotC RDI KDot RL)
    (hOther : ∀ k, k ≠ .start → k ≠ .mode3 →
      StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL k) (fun n c => ∃ k', RL k' n c)) :
    ∀ k, StepsInto dotN dotC RDI (fun o p => o = p) KDot (RL k)
      (fun n c => ∃ k', RL k' n c) := by
  intro k
  cases k with
  | start => exact start_phase kStart kR kE m
  | mode3 => exact mode3_phase kani kR kE m
  | scan => exact hOther _ (by intro h; cases h) (by intro h; cases h)
  | hblank => exact hOther _ (by intro h; cases h) (by intro h; cases h)
  | vblank => exact hOther _ (by intro h; cases h) (by intro h; cases h)
  | off => exact hOther _ (by intro h; cases h) (by intro h; cases h)
  | first => exact hOther _ (by intro h; cases h) (by intro h; cases h)

/-- `dmg_agrees` with the line's mode 3 phases taken from Kani's harnesses
(`phases_with_mode3`): the other phases' claims and how the line holds
mode 3's blocks (`Mode3InLine`) stand for `hPhase`. -/
theorem dmg_agrees_mode3 (kani : Mode3Dot) (kStart : KaniMode3Start)
    (kR : ceres_core.mode3.KaniRuns)
    (kE : ceres_core.rest.KaniScanEnded)
    (m : Mode3InLine dotN dotC RDI KDot RL)
    (hOther : ∀ k, k ≠ .start → k ≠ .mode3 →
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
  dmg_agrees (phases_with_mode3 kani kStart kR kE m hOther) hLocks hMem hDots hPer hBusSide
    hJoySerial hApu hOut hNext

end

end ceres_core.sketch.dmg
