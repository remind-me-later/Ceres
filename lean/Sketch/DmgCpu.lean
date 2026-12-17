import Sketch.DmgDmaWired
import Ceres.Bisim.Sm83
import Ceres.Bisim.Sm83Ahead
open Aeneas Aeneas.Std Result
open ceres_core ceres_core.bisim ceres_core.timer_if ceres_core.dma ceres_core.lcd

/-!
# The whole DMG with its CPU

`dmg_agrees_blocks` closes the bus around any CPU that gives related
accesses and takes related outputs to related states, but for its known
differences. The SM83's step (`ceres_core.cpu.cpu_steps`) is such a CPU, an
M-cycle at a time:

- Its access, made before the byte it reads, is its M-cycle on an input of
  zeros (`cpuOutN`, `cpuOutC`): both sides make the same one, but for
  `KCpu` there. That the access made on the real input is the same is
  `reads_ahead_free` for ceres's instructions, which the agreement does not
  need and the machine meant does (`next-access-from-reads`).
- Its input is the byte the bus answers with, from the block its own access
  names (`readN`, `readC` of the access and the bus outputs; alike where
  they are, `hRead`; `readOfN`, `readOfC` by the address map, `read_alike`)
  and IF's lines, as H ends and as the M-cycle ends, which the IF block gives
  out (`ifOfN`, `ifOfC`), alike by its claim.
- Its access is the access and the acknowledge (`CpuOut`), alike on both
  sides; the blocks take their parts of it by `perAccN` and `perAccC`
  (`hPart`), which name IF's part and the acknowledge among them.

The theorem's known differences are the blocks', and the CPU's on the
zeros' M-cycle and on the real one (`KCpu`).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.sketch ceres_core.glue ceres_core.linedot ceres_core.cpu
open ceres_core.ppu.display.glue.dma (DmaSeen)

/-- What an M-cycle's run gave, taken out of its result (any value where it
gave none, which the claims rule out where they hold). -/
noncomputable def outOf {S O : Type} [Inhabited O] (r : Result (O × S)) : O :=
  open Classical in if h : ∃ o s, r = ok (o, s) then h.choose else default

theorem outOf_ok {S O : Type} [Inhabited O] {r : Result (O × S)} {o : O} {s : S}
    (h : r = ok (o, s)) : outOf r = o := by
  have he : ∃ o s, r = ok (o, s) := ⟨o, s, h⟩
  unfold outOf
  simp only [he, ↓reduceDIte]
  obtain ⟨s', hs'⟩ := he.choose_spec
  have e := hs'.symm.trans h
  exact (Prod.mk.inj (Result.ok_injective e)).1

/-- The CPU's access: the access and the acknowledge. -/
abbrev CpuOut := Option Acc × U8

/-- An M-cycle's input of zeros. -/
def zeroIn : CpuIn := ⟨0#u8, 0#u8, 0#u8⟩

/-- The netlist's core's access, from its state. -/
noncomputable def cpuOutN {X : Type} (n : Net) (_ : X) : CpuOut := outOf (netCpuA n zeroIn)

/-- Ceres's. -/
noncomputable def cpuOutC {X : Type} (c : CerCpu) (_ : X) : CpuOut := outOf (cerCpuA c zeroIn)

abbrev BusOutN (Lk MON JON AON : Type) :=
  ((((Lk × (DmaNOut × MON) × List (List Bool × Option U8)) × periph.PerOutN) ×
    Unit) × JON) × AON

abbrev BusOutC (Lk MOC JOC AOC : Type) :=
  ((((Lk × (DmaCOut × MOC) × List (List Bool × Option U8)) × periph.PerOutC) ×
    Unit) × JOC) × AOC

/-- IF's lines as H ends and as the M-cycle ends, from the IF block's output. -/
def ifOfN {Lk MON JON AON : Type} (o : BusOutN Lk MON JON AON) : U8 × U8 := o.1.1.1.2.1.2.2.2

def ifOfC {Lk MOC JOC AOC : Type} (p : BusOutC Lk MOC JOC AOC) : U8 × U8 := p.1.1.1.2.1.2.2.2

/-- The CPU's input from the bus's outputs. -/
def cpuInN {Lk MON JON AON : Type} (readN : BusOutN Lk MON JON AON → U8)
    (o : BusOutN Lk MON JON AON) : CpuIn :=
  ⟨readN o, (ifOfN o).2, (ifOfN o).1⟩

def cpuInC {Lk MOC JOC AOC : Type} (readC : BusOutC Lk MOC JOC AOC → U8)
    (p : BusOutC Lk MOC JOC AOC) : CpuIn :=
  ⟨readC p, (ifOfC p).2, (ifOfC p).1⟩

/-- The core's M-cycle on what the bus gave: the byte of the block its own
access names (`readN`, of the access it made, `cpuOutN`). -/
noncomputable def cpuNextN {Lk MON JON AON X : Type} (readN : CpuOut → BusOutN Lk MON JON AON → U8)
    (n : Net) (x : X) (o : BusOutN Lk MON JON AON) : Result Net := do
  let (_, n') ← netCpuA n (cpuInN (readN (cpuOutN n x)) o)
  ok n'

/-- Ceres's. -/
noncomputable def cpuNextC {Lk MOC JOC AOC X : Type} (readC : CpuOut → BusOutC Lk MOC JOC AOC → U8)
    (c : CerCpu) (x : X) (p : BusOutC Lk MOC JOC AOC) : Result CerCpu := do
  let (_, c') ← cerCpuA c (cpuInC (readC (cpuOutC c x)) p)
  ok c'

/-- The bus's outputs alike give the CPU the same lines. -/
theorem if_alike {Lk MON MOC JON JOC AON AOC : Type} {RMO : MON → MOC → Prop}
    {RAO : AON → AOC → Prop}
    {o : BusOutN Lk MON JON AON} {p : BusOutC Lk MOC JOC AOC}
    (h : BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut (fun _ _ => True) (fun _ _ => True) RAO o p) :
    ifOfN o = ifOfC p :=
  h.1.1.1.2.1.2.2.2

/-- The CPU's known differences in an M-cycle: on the zeros' M-cycle, which
made its access, or on the real one. -/
-- @composes
def KCpuIn {Lk MON MOC JON JOC AON AOC X : Type} (readN : CpuOut → BusOutN Lk MON JON AON → U8)
    (readC : CpuOut → BusOutC Lk MOC JOC AOC → U8) (dn : Net) (dc : CerCpu) (x : X)
    (o : BusOutN Lk MON JON AON) (p : BusOutC Lk MOC JOC AOC) : Prop :=
  KCpu dn dc zeroIn zeroIn ∨ KCpu dn dc (cpuInN (readN (cpuOutN dn x)) o) (cpuInC (readC (cpuOutC dc x)) p)

/-- The CPU closed around the bus steps: its access alike but for `KCpu` on the
zeros' M-cycle, and what the bus gives it taken to related states but for
`KCpu` on either M-cycle. The byte it takes is the one the block of its access
gives (`readN`, `readC`), alike for alike accesses and outputs (`hRead`). -/
theorem cpu_driver (k : KaniInstruction) (kA : KaniAhead) (kE : KaniEntry) (kH : KaniHalted)
    (kW : KaniWake) (kL : KaniLockBegins) (kLk : KaniLocked) {Lk MON MOC JON JOC AON AOC X : Type} {RMO : MON → MOC → Prop}
    {RAO : AON → AOC → Prop}
    {readN : CpuOut → BusOutN Lk MON JON AON → U8} {readC : CpuOut → BusOutC Lk MOC JOC AOC → U8}
    (hRead : ∀ a o p, BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut (fun _ _ => True)
      (fun _ _ => True) RAO o p → readN a o = readC a p) :
    (∀ (dn : Net) (dc : CerCpu) (x : X), RCpu dn dc →
      KCpu dn dc zeroIn zeroIn ∨ cpuOutN dn x = cpuOutC dc x) ∧
    (∀ (dn : Net) (dc : CerCpu) (x : X) o p, RCpu dn dc →
      BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut (fun _ _ => True) (fun _ _ => True) RAO o p →
      KCpuIn readN readC dn dc x o p ∨
      ∃ dn' dc', cpuNextN readN dn x o = ok dn' ∧ cpuNextC readC dc x p = ok dc' ∧ RCpu dn' dc') := by
  have hs := cpu_steps k kA kE kH kW kL kLk
  have hO : ∀ (dn : Net) (dc : CerCpu) (x : X), RCpu dn dc →
      KCpu dn dc zeroIn zeroIn ∨ cpuOutN dn x = cpuOutC dc x := fun dn dc x hr => by
    rcases hs dn dc hr zeroIn zeroIn rfl with kk | ⟨o, n', p, c', hn, hc, rfl, -⟩
    · exact Or.inl kk
    · exact Or.inr (by rw [cpuOutN, cpuOutC, outOf_ok hn, outOf_ok hc])
  refine ⟨hO, fun dn dc x o p hr hb => ?_⟩
  rcases hO dn dc x hr with kz | he
  · exact Or.inl (Or.inl kz)
  rcases cpu_takes k kA kE kH kW kL kLk (cpuInN (readN (cpuOutN dn x))) (cpuInC (readC (cpuOutC dc x)))
      (fun o p hb => by unfold cpuInN cpuInC; rw [he, hRead _ o p hb, if_alike hb]) dn dc o p hr hb with
    kk | ⟨a, n', c', hn, hc, hr'⟩
  · exact Or.inl (Or.inr kk)
  · exact Or.inr ⟨n', c', by simp [cpuNextN, hn], by simp [cpuNextC, hc], hr'⟩

/-! ### The byte read, from the address map

The block that answers a read is the one the address map names
(`memory.region.region`, which Kani holds to the netlist's chip and a test over
every address to ceres's), by the boot ROM's mapping the bus side gives out.
Each block gives its read in its output: the bus side's (HRAM, the boot ROM,
FF50, the undecoded I/O), the board's on its pins (the cartridge, work RAM),
the line timing's (STAT, LY, LYC), the timer's, IF's, the DMA's (FF46). The
line's registers (LCDC, render's) are read from the line's Moore output
(`regs` of `Lk`, the same on both sides). The blocks still abstract give
theirs by a projection of their output (the memory's, VRAM and OAM; the
joypad's and serial port's; the APU's), alike where their outputs are. IE is
the CPU's own, which its claims answer themselves: any byte there. -/

/-- The region of `a`: `memory.region.region`, which gives one for every
address. -/
noncomputable def regionOf (a : U16) (mapped : Bool) : memory.region.Region :=
  open Classical in
  if h : ∃ r, memory.region.region a mapped = ok r then h.choose else .Undecoded

/-- The byte the CPU's OAM read takes from the line's M-cycle (`netS`,
`cerS`: one an M-cycle). -/
def lineRead (os : List (List Bool × Option U8)) : U8 := (os.headD ([], none)).2.getD 255#u8

/-- The CPU's read of OAM's page (FE00 to FEFF, the unusable area too), SCY or
a palette, if its access is one: its address, which the line takes (`LineAcc`'s
`read` and `regRead`). -/
def lineReadOf (o : CpuOut) : Option U16 :=
  match o.1 with
  | some (.Read a _) =>
    if (65024 ≤ a.val ∧ a.val < 65280) ∨ (32768 ≤ a.val ∧ a.val < 40960) ∨ isReg a = true then
      some a
    else none
  | _ => none

theorem lineReadOf_bound {o : CpuOut} {r : U16} (h : lineReadOf o = some r)
    (hr : isReg r = false) :
    (65024 ≤ r.val ∧ r.val < 65280) ∨ (32768 ≤ r.val ∧ r.val < 40960) := by
  unfold lineReadOf at h
  split at h
  · split_ifs at h with hb
    cases h
    rcases hb with hb | hb | hb
    · exact Or.inl hb
    · exact Or.inr hb
    · simp [hr] at hb
  · cases h

/-- The CPU's write to OAM below the unusable area (FE00 to FE9F), if its access
is one: the address and the byte, which the line takes in the M-cycle's first
dot (`LineAcc`'s `write`, `mapping-oam-write`). Beside an OAM DMA neither
line takes it (`netDDotR`, `cerDDot`: the dot with the DMA drops it, as
ceres's `cpu_write_oam_area` does with the DMA blocking OAM). -/
def oamWriteOf (o : CpuOut) : Option OamWr :=
  match o.1 with
  | some (.Write a v) => if 65024 ≤ a.val ∧ a.val < 65184 then some (a, v) else none
  | _ => none

/-- The CPU's write to VRAM (8000 to 9FFF), if its access is one, which the
line takes before its M-cycle (`VAcc`'s `write`, `mapping-vram-access`). -/
def vramWriteOf (o : CpuOut) : Option (U16 × U8) :=
  match o.1 with
  | some (.Write a v) => if 32768 ≤ a.val ∧ a.val < 40960 then some (a, v) else none
  | _ => none

/-- The two writes are to OAM's page and to VRAM, and not both. -/
theorem writesOf_bound (o : CpuOut) :
    (∀ w, oamWriteOf o = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
      (∀ ad v, vramWriteOf o = some (ad, v) →
        32768 ≤ ad.val ∧ ad.val < 40960 ∧ oamWriteOf o = none) := by
  unfold oamWriteOf vramWriteOf
  split
  · constructor
    · intro w h
      split_ifs at h with hb
      cases h
      exact hb
    · intro ad v h
      split_ifs at h with hb
      cases h
      refine ⟨hb.1, hb.2, ?_⟩
      rw [if_neg (by omega)]
  · exact ⟨fun _ h => by simp at h, fun _ _ h => by simp at h⟩

/-- The byte a read of the netlist's bus takes. -/
noncomputable def readOfN {Lk JON AON : Type} (regs : Lk → U16 → U8)
    (apuRead : AON → U8) (a : CpuOut) (o : BusOutN Lk bus_side.SideOut JON AON) : U8 :=
  match a.1 with
  | some (.Read addr _) =>
    if isReg addr then lineRead o.1.1.1.1.2.2 else match regionOf addr o.1.1.1.1.2.1.2.1.2 with
    | .BootRom | .BootBank | .Hram | .Undecoded => o.1.1.1.1.2.1.2.1.1.getD 255#u8
    | .Cartridge | .WorkRam => o.1.1.1.1.2.1.2.2
    | .Vram | .Oam => lineRead o.1.1.1.1.2.2
    | .Joypad => o.1.1.1.2.2.1.getD 255#u8
    | .Serial => o.1.1.1.2.2.2.getD 255#u8
    | .Apu => apuRead o.2
    | .Timer => o.1.1.1.2.1.2.1.1.getD 255#u8
    | .If => o.1.1.1.2.1.2.2.1.getD 255#u8
    | .Lcdc | .Render => regs o.1.1.1.1.1 addr
    | .Lcd => o.1.1.1.2.1.1.1.getD 255#u8
    | .Dma => o.1.1.1.1.2.1.1.1.getD 255#u8
    | .Ie => 255#u8
  | _ => 255#u8

/-- Ceres's. -/
noncomputable def readOfC {Lk JOC AOC : Type} (regs : Lk → U16 → U8)
    (apuRead : AOC → U8) (a : CpuOut) (p : BusOutC Lk bus_side.SideOut JOC AOC) : U8 :=
  match a.1 with
  | some (.Read addr _) =>
    if isReg addr then lineRead p.1.1.1.1.2.2 else match regionOf addr p.1.1.1.1.2.1.2.1.2 with
    | .BootRom | .BootBank | .Hram | .Undecoded => p.1.1.1.1.2.1.2.1.1.getD 255#u8
    | .Cartridge | .WorkRam => p.1.1.1.1.2.1.2.2
    | .Vram | .Oam => lineRead p.1.1.1.1.2.2
    | .Joypad => p.1.1.1.2.2.1.getD 255#u8
    | .Serial => p.1.1.1.2.2.2.getD 255#u8
    | .Apu => apuRead p.2
    | .Timer => p.1.1.1.2.1.2.1.getD 255#u8
    | .If => p.1.1.1.2.1.2.2.1.getD 255#u8
    | .Lcdc | .Render => regs p.1.1.1.1.1 addr
    | .Lcd => p.1.1.1.2.1.1.1.getD 255#u8
    | .Dma => p.1.1.1.1.2.1.1.read.getD 255#u8
    | .Ie => 255#u8
  | _ => 255#u8

/-- Alike outputs give alike bytes, where the abstract blocks' reads are alike
for alike outputs: `hRead` of `cpu_driver`. -/
theorem read_alike {Lk JON JOC AON AOC : Type}
    {RAO : AON → AOC → Prop} (regs : Lk → U16 → U8)
    {apuN : AON → U8} {apuC : AOC → U8}
    (hApu : ∀ o p, RAO o p → apuN o = apuC p) (a : CpuOut)
    (o : BusOutN Lk bus_side.SideOut JON AON) (p : BusOutC Lk bus_side.SideOut JOC AOC)
    (h : BusOut (fun o p => DmaOut o.1 p.1 ∧ o.2 = p.2) periph.PerOut (fun _ _ => True)
      (fun _ _ => True) RAO o p) :
    readOfN regs apuN a o = readOfC regs apuC a p := by
  obtain ⟨⟨⟨⟨⟨hLk, ⟨hDma, hM⟩, hL⟩, ⟨⟨hLcd, hJoint⟩, hRd⟩⟩, -⟩, hJ⟩, hA⟩ := h
  have hL' := ceres_core.sketch.forall2_eq_list hL
  obtain ⟨hJt, hJi, -⟩ := hJoint
  have hRj := congrArg Prod.fst hRd
  have hRs := congrArg Prod.snd hRd
  unfold readOfN readOfC
  rcases a with ⟨_ | (_ | ⟨addr, _⟩ | ⟨_, _⟩), _⟩ <;> try rfl
  simp only
  rw [hM, hL']
  split_ifs
  · rfl
  cases regionOf addr p.1.1.1.1.2.1.2.1.2 <;> simp only
  all_goals first
    | rw [hRj]
    | rw [hRs]
    | exact hApu _ _ hA
    | rw [hJt]
    | rw [hJi]
    | rw [hLk]
    | rw [hLcd.1]
    | rw [hDma.1]

/-! ### The CPU's access, split among the blocks

The address map's I/O part (`memory.region.region`), as the blocks of the theorem
have it: the timer's registers (FF04 to FF07), IF (FF0F), the line timing's
(STAT FF41, LY FF44, LYC FF45, and the writes of LCDC FF40), the OAM DMA's
(FF46); within a block, its register by its address; the bus side takes every access and
answers at its own addresses (HRAM, the boot ROM, FF50, the undecoded I/O). The
acknowledge is IF's. The same split on both sides, so alike accesses give
alike parts (`decode_alike`). The other sources' rises (the joypad's, the
serial port's) are not wired to IF: none rise. -/

/-- The timer's register at `a`. -/
def timerReg (a : U16) : Option ceres_netlist.timer.Reg :=
  if a = 65284#u16 then some .Div
  else if a = 65285#u16 then some .Tima
  else if a = 65286#u16 then some .Tma
  else if a = 65287#u16 then some .Tac
  else none

/-- The region of an address of the I/O page, FF00 to FFFF, which the boot
ROM's mapping (of 0000 to 00FF) does not change. -/
noncomputable def ioRegion (a : U16) : memory.region.Region := regionOf a false

/-- The timer's part: the access if the map names the timer. -/
noncomputable def timerOf : Option Acc → ceres_netlist.timer.Access
  | some (.Read a _) =>
    match ioRegion a, timerReg a with | .Timer, some r => .Read r | _, _ => .None
  | some (.Write a v) =>
    match ioRegion a, timerReg a with | .Timer, some r => .Write r v | _, _ => .None
  | _ => .None

/-- IF's. -/
noncomputable def ifOf : Option Acc → ceres_netlist.interrupts.Access
  | some (.Read a _) => match ioRegion a with | .If => .ReadIf | _ => .None
  | some (.Write a v) => match ioRegion a with | .If => .WriteIf v | _ => .None
  | _ => .None

/-- The OAM DMA's. -/
noncomputable def dmaOf : Option Acc → memory.dma.relation.Access
  | some (.Read a _) => match ioRegion a with | .Dma => .Read | _ => .None
  | some (.Write a v) => match ioRegion a with | .Dma => .Write v | _ => .None
  | _ => .None

/-- The line timing's: its registers' (STAT, LY, LYC), and the writes of
LCDC, whose bit 7 holds it in reset. -/
noncomputable def lcdOf : Option Acc → ppu.display.timing.relation.Access
  | some (.Read a _) =>
    match ioRegion a with
    | .Lcd =>
      if a = 65345#u16 then .ReadStat
      else if a = 65348#u16 then .ReadLy
      else if a = 65349#u16 then .ReadLyc
      else .None
    | _ => .None
  | some (.Write a v) =>
    match ioRegion a with
    | .Lcdc => .WriteLcdc v
    | .Lcd =>
      if a = 65345#u16 then .WriteStat v
      else if a = 65349#u16 then .WriteLyc v
      else .None
    | _ => .None
  | _ => .None

/-- The bus side's: the whole access. -/
def sideOf (o : CpuOut) : bus_side.Access :=
  match o.1 with
  | some (.Read a _) => .Read a
  | some (.Write a v) => .Write a v
  | _ => .None

/-- What the access writes of LCDC's bit 7, of SCX (FF43), and of LCDC's
other bits, SCY, the palettes, WY and WX (FF4A, FF4B). -/
def aheadOf (o : CpuOut) : Ahead :=
  match o.1 with
  | some (.Write a v) =>
    ⟨if a = 65344#u16 then some (v &&& 128#u8 != 0#u8) else none,
      if a = 65347#u16 then some v else none,
      if isReg a || a = 65344#u16 || a = 65354#u16 || a = 65355#u16 then some (a, v)
      else none⟩
  | _ => Ahead.hold

/-- Ceres's step with its acknowledge is its step. -/
theorem cerCpuA_ok {c : CerCpu} {i : CpuIn} {p : CpuOut} {d : CerCpu} (h : cerCpuA c i = ok (p, d)) :
    cerCpu c i = ok (p.1, d) := by
  unfold cerCpuA at h
  obtain ⟨⟨a, c'⟩, h1, h⟩ := bind_eq_ok h
  obtain ⟨k, -, h⟩ := bind_eq_ok h
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  exact h1

/-- What the next access writes of LCDC's bit 7 and SCX is a function of what
it writes. -/
theorem aheadOf_writeOf {o p : CpuOut} (h : writeOf o.1 = writeOf p.1) : aheadOf o = aheadOf p := by
  obtain ⟨a, _⟩ := o
  obtain ⟨b, _⟩ := p
  rcases a with _ | (_ | ⟨_, _⟩ | ⟨x, v⟩) <;> rcases b with _ | (_ | ⟨_, _⟩ | ⟨y, w⟩) <;>
    simp_all [writeOf, aheadOf]

/-- The CPU's half of `closeAhead`'s probe being the machine meant: from
related states, on two inputs alike in the byte and in IF's lines from E to H
(as the probe's step and the real one give them, if the blocks read before the
M-cycle's last dot), the access each CPU makes next writes the same LCDC bit 7
and SCX on either input, but where a known difference of the CPU's excuses a
step. The inputs may differ in IF's lines as the M-cycle ends. -/
-- @assumes sm83-instruction-agrees
-- @assumes sm83-stages-agree
-- @assumes sm83-reads-ahead-free
-- @assumes sm83-writes-lines-free
theorem probe_ahead_cpu (k : KaniInstruction) (kA : KaniAhead) (kE : KaniEntry) (kH : KaniHalted)
    (kW : KaniWake) (kL : KaniLockBegins) (kLk : KaniLocked) (kWr : KaniWritesLines)
    (kLl : KaniLastLine) {X : Type} {n : Net} {c : CerCpu} (hr : RCpu n c) {i i' : CpuIn}
    (hb : i'.byte = i.byte) (hm : i'.mid = i.mid) (x : X) :
    KCpu n c i i ∨ KCpu n c i' i' ∨
      ∃ n1 n1' d d', (∃ a, netCpuA n i = ok (a, n1)) ∧ (∃ a, cerCpuA c i = ok (a, d)) ∧
        (∃ a, netCpuA n i' = ok (a, n1')) ∧ (∃ a, cerCpuA c i' = ok (a, d')) ∧
        (KCpu n1 d zeroIn zeroIn ∨ KCpu n1' d' zeroIn zeroIn ∨
          (aheadOf (cpuOutN n1 x) = aheadOf (cpuOutN n1' x) ∧
            aheadOf (cpuOutC d x) = aheadOf (cpuOutC d' x))) := by
  have hs := cpu_steps k kA kE kH kW kL kLk
  by_cases hk : KCpu n c i i
  · exact Or.inl hk
  rcases hs n c hr i i rfl with kk | ⟨o, n1, _, d, hn, hc, rfl, hr1⟩
  · exact absurd kk hk
  rcases hs n c hr i' i' rfl with kk | ⟨o', n1', _, d', hn', hc', rfl, hr1'⟩
  · exact Or.inr (Or.inl kk)
  refine Or.inr (Or.inr ⟨n1, n1', d, d', ⟨_, hn⟩, ⟨_, hc⟩, ⟨_, hn'⟩, ⟨_, hc'⟩, ?_⟩)
  rcases hs n1 d hr1 zeroIn zeroIn rfl with kk | ⟨q, e1, _, e, hq, hqc, rfl, -⟩
  · exact Or.inl kk
  rcases hs n1' d' hr1' zeroIn zeroIn rfl with kk | ⟨q', e1', _, e', hq', hqc', rfl, -⟩
  · exact Or.inr (Or.inl kk)
  have hw := next_write_from_reads kWr kLl hr hk hb hm (cerCpuA_ok hc) (cerCpuA_ok hc') zeroIn
    (cerCpuA_ok hqc) (cerCpuA_ok hqc')
  have ha := aheadOf_writeOf hw
  refine Or.inr (Or.inr ⟨?_, ?_⟩)
  · rw [cpuOutN, cpuOutN, outOf_ok hq, outOf_ok hq']
    exact ha
  · rw [cpuOutC, cpuOutC, outOf_ok hqc, outOf_ok hqc']
    exact ha

/-- The serial port's: SB (FF01) and SC (FF02). -/
noncomputable def serialOf : Option Acc → ceres_netlist.serial.Access
  | some (.Read a _) =>
    match ioRegion a with
    | .Serial =>
      if a = 65281#u16 then .ReadSb else if a = 65282#u16 then .ReadSc else .None
    | _ => .None
  | some (.Write a v) =>
    match ioRegion a with
    | .Serial =>
      if a = 65281#u16 then .WriteSb v else if a = 65282#u16 then .WriteSc v else .None
    | _ => .None
  | _ => .None

/-- The joypad's: P1 (FF00). -/
noncomputable def joyOf : Option Acc → ceres_netlist.joypad.Access
  | some (.Read a _) =>
    match ioRegion a with
    | .Joypad => if a = 65280#u16 then .ReadP1 else .None
    | _ => .None
  | some (.Write a v) =>
    match ioRegion a with
    | .Joypad => if a = 65280#u16 then .WriteP1 v else .None
    | _ => .None
  | _ => .None

/-- The M-cycle blocks' parts of the netlist's access: the line timing's, the
timer's and IF's with no other rises, the serial port's and the joypad's
accesses, and no button held. -/
noncomputable def decodeN (o : CpuOut) : periph.PInN :=
  let t : NetIn :=
    { timer := timerOf o.1, ifAccess := ifOf o.1, ack := o.2, dma := dmaOf o.1,
      rises := Array.repeat 8#usize 0#u8, lcd := lcdOf o.1, stat := Array.repeat 8#usize false,
      serial := Array.repeat 8#usize false, mode3End := none }
  (t, (serialOf o.1, (joyOf o.1, 0#u8)))

/-- Ceres's, with the serial port's DIV mask. -/
noncomputable def decodeC (o : CpuOut) : periph.PInC :=
  let t : CeresIn :=
    { timer := timerOf o.1, mask := 128#u16, ifAccess := ifOf o.1, ack := o.2, dma := dmaOf o.1,
      rises := Array.repeat 8#usize 0#u8, lcd := lcdOf o.1, stat := Array.repeat 4#usize false,
      serial := Array.repeat 4#usize false, mode3End := none }
  (t, (serialOf o.1, (joyOf o.1, 0#u8)))

theorem timerReg_div {a : U16} (h : timerReg a = some ceres_netlist.timer.Reg.Div) :
    a = 65284#u16 := by
  unfold timerReg at h
  split_ifs at h with h1 h2 h3 h4
  · exact h1
  all_goals simp at h

theorem decode_excl (o : CpuOut) : timer_serial.Excl ((decodeN o).1, (decodeN o).2.1) := by
  intro v hv w
  obtain ⟨acc, ack⟩ := o
  simp only [decodeN] at hv ⊢
  rcases acc with _ | (_ | ⟨a, d⟩ | ⟨a, d⟩)
  · simp [timerOf] at hv
  · simp [timerOf] at hv
  · simp only [timerOf] at hv
    split at hv <;> simp at hv
  · simp only [timerOf] at hv
    split at hv
    · rename_i r hr heq
      have hd : r = ceres_netlist.timer.Reg.Div := by injection hv
      subst hd
      have ha := timerReg_div heq
      subst ha
      simp [serialOf]
      split <;> simp
    · simp at hv

theorem decode_alike (i j : CpuOut) (h : i = j) :
    RAccP (decodeN i) (decodeC j) ∧ sideOf i = sideOf j := by
  subst h
  have r8 : ∀ k : Usize, k.val < 8 → Array.index_usize (Array.repeat 8#usize false) k = ok false :=
    fun k hk => by
      unfold Array.index_usize
      simp [Array.getElem?_Usize_eq, hk]
      generalize (k : Nat) = m at hk ⊢
      match m, hk with
      | 0, _ | 1, _ | 2, _ | 3, _ | 4, _ | 5, _ | 6, _ | 7, _ => rfl
  have r4 : ∀ k : Usize, k.val < 4 → Array.index_usize (Array.repeat 4#usize false) k = ok false :=
    fun k hk => by
      unfold Array.index_usize
      simp [Array.getElem?_Usize_eq, hk]
      generalize (k : Nat) = m at hk ⊢
      match m, hk with
      | 0, _ | 1, _ | 2, _ | 3, _ => rfl
  refine ⟨⟨⟨rfl, rfl, rfl, rfl, rfl, ?_, rfl, ?_⟩, rfl, rfl, decode_excl _⟩, rfl⟩
  · unfold interrupts.relation.same_stat
    simp [decodeN, decodeC, r8, r4]
  · unfold serial.relation.same_rises
    simp [decodeN, decodeC, r8, r4]

section

variable {Lk : Type} {locksN : NetLcdLine × U8 → Lk} {locksC : CerFull × U8 → Lk}
variable {Mn Mc MON MOC : Type}
variable {memN : Mn → (CpuOut × Lk) × DmaNOut → Result (MON × Mn)}
variable {memC : Mc → (CpuOut × Lk) × DmaCOut → Result (MOC × Mc)}
variable {RAcc : CpuOut → CpuOut → Prop} {RMO : MON → MOC → Prop}
variable {KMem : Mn → Mc → (CpuOut × Lk) × DmaNOut → (CpuOut × Lk) × DmaCOut → Prop}
variable {RMem : Mn → Mc → Prop}
variable {writeN : CpuOut × MON → Option OamWr} {writeC : CpuOut × MOC → Option OamWr}
variable {vwriteN : CpuOut × MON → Option (U16 × U8)} {vwriteC : CpuOut × MOC → Option (U16 × U8)}
variable {freeN : CpuOut × MON → NetLcdLine → Ahead → Fin 4 → ceres_core.ppu.display.background.relation.rest.Free ×
  ceres_core.ppu.display.background.relation.rest.Free}
variable {byteN : DmaNOut × MON → U8} {byteC : DmaCOut × MOC → U8}
variable {bytesC : CpuOut × (DmaCOut × MOC) → U8 × Option U8}
variable {aheadN : CpuOut → Ahead} {aheadC : CpuOut → Ahead}
variable {X : Type}
variable {An Ac AON AOC : Type}
variable {apuN : An → CpuOut → Result (AON × An)} {apuC : Ac → CpuOut → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → CpuOut → CpuOut → Prop} {RA : An → Ac → Prop}

/-- All the Kani claims the whole DMG takes: the blocks' (`BlocksKani`), the
bus side's, the SM83's (an instruction, the reads ahead, an entry, HALT and
its wake, the bus locks). -/
structure KaniClaims : Prop extends BlocksKani where
  busSide : bus_side.KaniBusSide
  instruction : KaniInstruction
  ahead : KaniAhead
  entry : KaniEntry
  halted : KaniHalted
  wake : KaniWake
  lockBegins : KaniLockBegins
  locked : KaniLocked

/-- The whole DMG with its CPU: `dmg_agrees_blocks` with the SM83's step as the
driver (`cpu_driver`), its known differences `KCpu` on the zeros' M-cycle and on
the real one. -/
-- @assumes mapping-mode3-start
-- @assumes mapping-lcd-switch-dot
-- @assumes mapping-oam-write
-- @assumes mapping-oam-read
-- @assumes sm83-instruction-agrees
-- @assumes sm83-stages-agree
-- @assumes sm83-reads-ahead-free
theorem dmg_agrees_cpu (kc : KaniClaims) (hStart : StartMap) (hFirstStart : FirstStartMap)
    (hKeepsVram : KeepsVram) (perAccN : CpuOut → periph.PInN) (perAccC : CpuOut → periph.PInC)
    (hPart : ∀ i j, RAcc i j → RAccP (perAccN i) (perAccC j))
    (hLocks : ∀ n c, RSV n c → locksN n = locksC c)
    (hMem : Steps memN memC (fun i j => (RAcc i.1.1 j.1.1 ∧ i.1.2 = j.1.2) ∧ DmaOut i.2 j.2)
      RMO KMem RMem)
    (hLine : ∀ a b, RAcc a.1 b.1 ∧ RMO a.2 b.2 → writeN a = writeC b ∧
      (∀ w, writeN a = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184) ∧
      vwriteN a = vwriteC b ∧ (∀ ad v, vwriteN a = some (ad, v) →
        32768 ≤ ad.val ∧ ad.val < 40960 ∧ writeN a = none))
    (hByte : ∀ o p m q, DmaOut o p → vramSrc o.2.1 = none → RMO m q →
      byteN (o, m) = byteC (p, q))
    (hAhead : ∀ i j, RAcc i j → aheadN i = aheadC j) (hApu : Steps apuN apuC RAcc RAO KApu RA)
    (readN : CpuOut → BusOutN Lk MON Unit AON → U8)
    (readC : CpuOut → BusOutC Lk MOC Unit AOC → U8)
    (hRead : ∀ a o p, BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut (fun _ _ => True)
      (fun _ _ => True) RAO o p → readN a o = readC a p)
    (hRefl : ∀ a, RAcc a a) (hOamRd : ∀ i j, RAcc i j → lineReadOf i = lineReadOf j) :
    ∀ n c, RCpu n.1 c.1 →
      (((((RSV n.2.1.1.1.1.1 c.2.1.1.1.1.1 ∧
        (memory.dma.relation.related n.2.1.1.1.1.2.1 c.2.1.1.1.1.2.1 = ok true ∧
          RMem n.2.1.1.1.1.2.2 c.2.1.1.1.1.2.2)) ∧
        periph.PR n.2.1.1.1.2 c.2.1.1.1.2) ∧ True) ∧
        True) ∧ RA n.2.2 c.2.2) →
      Agree
        (closeAhead cpuOutN aheadN Ahead.hold (cpuNextN readN)
          (busAhead locksN netSVF (lineDmaF lineReadOf writeN vwriteN freeN byteN) (dmaMemN perAccN memN)
            (per3N perAccN) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) apuN))
        (closeAhead cpuOutC aheadC Ahead.hold (cpuNextC readC)
          (busAhead locksC cerSVD (lineDmaC lineReadOf writeC vwriteC byteC bytesC) (dmaMemC perAccC memC)
            (per3C perAccC) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) apuC))
        (fun x y => x = y)
        (BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut (fun _ _ => True) (fun _ _ => True) RAO)
        (closeAheadKD cpuOutN cpuOutC aheadN aheadC Ahead.hold Ahead.hold (cpuNextN readN)
          (cpuNextC readC)
          (busAhead locksN netSVF (lineDmaF lineReadOf writeN vwriteN freeN byteN) (dmaMemN perAccN memN)
            (per3N perAccN) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) apuN)
          (busAhead locksC cerSVD (lineDmaC lineReadOf writeC vwriteC byteC bytesC) (dmaMemC perAccC memC)
            (per3C perAccC) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) apuC)
          (busAheadK locksN locksC netSVF cerSVD (lineDmaF lineReadOf writeN vwriteN freeN byteN)
            (lineDmaC lineReadOf writeC vwriteC byteC bytesC) (dmaMemN perAccN memN) (dmaMemC perAccC memC)
            (per3N perAccN) (per3C perAccC)
            (noSide (A := CpuOut))
            (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) (noJoy (A := CpuOut) (X := X))
            KSVF (dmaMemK perAccN perAccC KMem) (per3K perAccN perAccC) (fun _ _ _ _ => False)
            (fun _ _ _ _ => False) KApu) (fun dn dc _ => KCpu dn dc zeroIn zeroIn)
          (KCpuIn readN readC)) n c := by
  obtain ⟨hO, hN⟩ := cpu_driver kc.instruction kc.ahead kc.entry kc.halted kc.wake kc.lockBegins
    kc.locked (X := X) (RMO := RMO) (RAO := RAO)
    hRead
  exact dmg_agrees_blocks (outN := cpuOutN) (outC := cpuOutC) (RC := RCpu) (nextN := cpuNextN
      readN) (nextC := cpuNextC readC) (KD := fun dn dc _ => KCpu dn dc zeroIn zeroIn) (KN :=
      KCpuIn readN readC) kc.toBlocksKani hStart hFirstStart hKeepsVram perAccN perAccC hPart hLocks hMem
      hLine hByte
    (fun i j h => ⟨hOamRd i j h, fun _ hr h => lineReadOf_bound hr h⟩) hAhead hApu
    (fun dn dc x hr => (hO dn dc x hr).imp id (fun (h : cpuOutN dn x = cpuOutC dc x) => h ▸ hRefl _))
    hN


/-! ### Register writes the line does not take

The line takes LCDC's bit 7, the mixer's SCX, SCY, BGP, OBP0, OBP1 and LCDC's
bits 0, 3, 4 and 6 of the next access (`Ahead`), and the line timing takes
STAT, LY and LYC. With the LCD off, or turned off by the write, the line takes
LCDC's bits 1, 2 and 5 (the objects, their size, the window), WY and WX too
(`netRegW`), but WX left at 166, or above 165 with the window on, which
ceres's LCD off state does not take (`ended_ready`). With the LCD on, no
block takes those: both machines drop such a write and read back the old
value, so they agree, but on a machine that is not the DMG. `KReg` names
the writes dropped, where they would change what ceres's PPU holds. A write
of WY's own value with the LCD on has ceres check WY again, which the line
does not do either; `KReg` takes it as nothing. -/

/-- A write to a PPU register that no block takes, of another value than
ceres's PPU holds: with the LCD on and left on, LCDC's bits 1, 2 or 5, WY or
WX; with it off or turned off, LCDC or WX leaving WX where the LCD off's
state does not take it (`offOk`). -/
-- @difference-unshown
def KReg (p : ppu.PpuCore) (o : CpuOut) : Prop :=
  match o.1 with
  | some (.Write a v) =>
    let off := p.lcdc &&& 128#u8 = 0#u8 ∨ (a = 65344#u16 ∧ v &&& 128#u8 = 0#u8)
    (¬ off ∧ ((a = 65344#u16 ∧ v &&& 38#u8 ≠ p.lcdc &&& 38#u8) ∨ (a = 65354#u16 ∧ v ≠ p.wy) ∨
      (a = 65355#u16 ∧ v ≠ p.wx))) ∨
    (off ∧ (a = 65344#u16 ∨ a = 65355#u16) ∧
      offOk (if a = 65344#u16 then v else p.lcdc) (if a = 65355#u16 then v else p.wx) = false)
  | _ => False

/-- A claim with more known differences is a weaker one. -/
theorem agree_mono {Sn Sc In Ic On Oc : Type} {net : Sn → In → Result (On × Sn)}
    {cer : Sc → Ic → Result (Oc × Sc)} {RI : In → Ic → Prop} {RO : On → Oc → Prop}
    {K K' : Sn → Sc → In → Ic → Prop} (hK : ∀ n c i j, K n c i j → K' n c i j) {n : Sn} {c : Sc}
    (h : Agree net cer RI RO K n c) : Agree net cer RI RO K' n c := by
  refine Agree.coinduct _ _ _ _ _ (Agree net cer RI RO K) (fun n c h i j hij => ?_) n c h
  cases h with
  | step _ _ h => exact (h i j hij).imp (hK _ _ _ _) id

/-- Two accesses of the CPU alike: the same. -/
abbrev RAccEq (a b : CpuOut) : Prop := a = b

end

/-! ### The bus side in the memory's place

The bus side (`bus_side.netBus`, `bus_side.ceresBus`: HRAM, the boot ROM's
mapping, FF50, the undecoded I/O, and the board on the pins) takes the CPU's
access and the OAM DMA's read of the board in the M-cycle, where the DMA
copies from outside VRAM (`boardSrc`). The DMA's M-cycle steps first, so the
bus side sits where the memory is, before the line (`busMemN`, `busMemC`),
and the byte the DMA copies from the board is the board's answer
(`boardByte`), which the line takes. Its known difference is a CPU access of
the board beside the DMA's read of it (`busMemK`). -/

/-- The DMA's read of the board in the M-cycle: the source it copies from,
where it is not VRAM's. -/
def boardSrc (w : Option (U16 × U8)) : Option U16 :=
  w.bind fun w => if 32768 ≤ w.1.val ∧ w.1.val < 40960 then none else some w.1

/-- The board's answer in the bus side's output: the byte the DMA copies
where it reads the board. -/
def boardByte {D : Type} (x : D × bus_side.SideOut) : U8 := x.2.2

/-- The netlist's bus side in the memory's place: the CPU's access as the
address map's bus side takes it (`sideOf`), and the DMA's read of the board. -/
def busMemN {Lk Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (s : bus_side.NetBus × Bd) (x : (CpuOut × Lk) × DmaNOut) :
    Result (bus_side.SideOut × (bus_side.NetBus × Bd)) :=
  bus_side.netBus board image s (sideOf x.1.1, boardSrc x.2.2.1)

/-- Ceres's. -/
def busMemC {Lk Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (s : bus_side.CeresBus × Bd) (y : (CpuOut × Lk) × DmaCOut) :
    Result (bus_side.SideOut × (bus_side.CeresBus × Bd)) :=
  bus_side.ceresBus board image s (sideOf y.1.1, boardSrc y.2.written)

/-- Its known difference: a CPU access of the board beside the DMA's read of
it (`bus_side.KDma`). -/
-- @composes
def busMemK {Lk Bd : Type} (s : bus_side.NetBus × Bd) (t : bus_side.CeresBus × Bd)
    (x : (CpuOut × Lk) × DmaNOut) (y : (CpuOut × Lk) × DmaCOut) : Prop :=
  bus_side.KDma s t (sideOf x.1.1, boardSrc x.2.2.1) (sideOf y.1.1, boardSrc y.2.written)

/-- The bus side in the memory's place steps as the memory must: on the
same access and the DMA's alike outputs, the same output. -/
theorem bus_mem_steps (kb : bus_side.KaniBusSide) {Lk Bd : Type} (board : bus_side.Board Bd)
    (image : bus_side.Image) :
    Steps (busMemN (Lk := Lk) board image) (busMemC (Lk := Lk) board image)
      (fun i j => (RAccEq i.1.1 j.1.1 ∧ i.1.2 = j.1.2) ∧ DmaOut i.2 j.2) (fun o p => o = p)
      busMemK bus_side.SideRelated :=
  (bus_side.bus_side_steps kb board image).comap
    (fun x : (CpuOut × Lk) × DmaNOut => (sideOf x.1.1, boardSrc x.2.2.1))
    (fun y : (CpuOut × Lk) × DmaCOut => (sideOf y.1.1, boardSrc y.2.written))
    (fun i j h => by
      show (sideOf i.1.1, boardSrc i.2.2.1) = (sideOf j.1.1, boardSrc j.2.written)
      rw [h.1.1, h.2.2.1])

/-! ### The line's registers

What the CPU reads of LCDC, SCX, WY and WX, from each side's line before the
M-cycle: the netlist's from the registers its line holds and its LCD's switch
(LCDC's bit 7), ceres's from its PPU. SCX is the one kept beside the line
(`RS`), as the CPU last wrote it. SCY and the palettes the line answers
itself (`isReg`). -/

/-- The byte the netlist's line has for the register at `a`. -/
def lineRegN (l : NetLcdLine × U8) (a : U16) : U8 :=
  if a = 65344#u16 then (if l.1.on then l.1.blocks.regs.lcdc ||| 128#u8 else l.1.blocks.regs.lcdc)
  else if a = 65347#u16 then l.2
  else if a = 65354#u16 then l.1.blocks.regs.wy else l.1.blocks.regs.wx

/-- Ceres's. -/
def lineRegC (c : CerFull × U8) (a : U16) : U8 :=
  if a = 65344#u16 then c.1.ppu.core.lcdc
  else if a = 65347#u16 then c.2
  else if a = 65354#u16 then c.1.ppu.core.wy else c.1.ppu.core.wx

/-- LCDC from its other bits and its bit 7 as the LCD's switch. -/
theorem lcdc_split (p : ppu.Ppu) :
    (if lcdOn p then (p.core.lcdc &&& ~~~ ppu.LCDC_ON_B) ||| 128#u8
      else p.core.lcdc &&& ~~~ ppu.LCDC_ON_B) = p.core.lcdc := by
  generalize hx : p.core.lcdc = x
  have key : ∀ b : BitVec 8, (b &&& 128#8 = 0#8 → b &&& ~~~128#8 = b) ∧
      (b &&& 128#8 ≠ 0#8 → (b &&& ~~~128#8) ||| 128#8 = b) := by decide
  split_ifs with h
  all_goals rw [lcdOn, hx] at h
  · apply U8.bv_eq_imp_eq
    simp only [ppu.LCDC_ON_B, UScalar.bv_and, UScalar.bv_not, UScalar.bv_or]
    exact (key x.bv).2 fun e => (bne_iff_ne.mp h)
      (by apply U8.bv_eq_imp_eq; simp only [UScalar.bv_and]; exact e)
  · apply U8.bv_eq_imp_eq
    simp only [ppu.LCDC_ON_B, UScalar.bv_and, UScalar.bv_not]
    have h : x &&& 128#u8 = 0#u8 := not_not.mp fun e => h (bne_iff_ne.mpr e)
    refine (key x.bv).1 ?_
    have := congrArg UScalar.bv h
    simp only [UScalar.bv_and] at this
    exact this

/-- Related lines read alike. -/
theorem lineReg_alike {l : NetLcdLine × U8} {c : CerFull × U8} (h : RSV l c) :
    lineRegN l = lineRegC c := by
  obtain ⟨⟨hm, hs⟩, -⟩ := h
  have hr := rm_regs hm
  rw [cpu_registers_of_eq] at hr
  have hr := Result.ok_injective hr
  have hon := rm_on hm
  funext a
  unfold lineRegN lineRegC
  rw [← hr, hs, ← hon]
  simp only [cerRegs, lcdc_split]

/-- In a visible line with the LCD on, render's inputs are as mode 3's guard
asks of them (`writes::quiet`) unless the CPU writes WX: LCDC is ceres's, so
its object and window bits are the loop's; VBlank is low; no strobe is on
WX. So pinning them (`freeAt`) leaves no M-cycle out for them but WX's
writes. -/
theorem freeEdge_quiet {l : NetLcdLine} {c : CerFull} (hr : RM l c) (hon : l.on = true)
    {o : Option Acc} (hw : ∀ v, o ≠ some (.Write 65355#u16 v)) (a : Ahead) (e : Nat)
    (hly : l.blocks.line.ly.val < 144) (hlo : -4 ≤ l.blocks.h.val + (e : Int)) :
    (freeEdge o l a e).lcdc = c.ppu.core.lcdc ∧ (freeEdge o l a e).mode1 = false ∧
      ¬ ((freeEdge o l a e).cpu_wr_sync = true ∧ (freeEdge o l a e).addr = 65355#u16) := by
  have hg := rm_regs hr
  rw [cpu_registers_of_eq] at hg
  have hg := Result.ok_injective hg
  refine ⟨?_, ?_, ?_⟩
  · have := lcdc_split c.ppu
    rw [rm_on hr, hon] at this
    simp only [freeEdge, hon, ← hg, cerRegs]
    exact this
  · simp only [freeEdge, mode1At, hon, Bool.true_and]
    rw [if_neg (by omega)]
    exact decide_eq_false (by omega)
  · rintro ⟨hs, ha⟩
    simp only [freeEdge, busAt] at hs ha
    rcases o with _ | (_ | ⟨r, _⟩ | ⟨r, v⟩) <;> simp only at hs ha <;> split_ifs at hs ha
    all_goals first
      | exact absurd hs Bool.false_ne_true
      | exact hw v (congrArg (fun x => some (sm83.relation.Access.Write x v)) ha)

section

variable {X : Type}
variable {An Ac AON AOC : Type}
variable {apuN : An → CpuOut → Result (AON × An)} {apuC : Ac → CpuOut → Result (AOC × Ac)}
variable {RAO : AON → AOC → Prop} {KApu : An → Ac → CpuOut → CpuOut → Prop} {RA : An → Ac → Prop}
variable {bytesC : CpuOut × (DmaCOut × bus_side.SideOut) → U8 × Option U8}

/-- `dmg_agrees_cpu` with the CPU's access split among the blocks by the
address map's I/O part (`decodeN`, `decodeC`, `sideOf`), the registers its
next access writes taken from it (`aheadOf`), its writes to OAM and VRAM the
line's from it too (`oamWriteOf`, `vramWriteOf`), the bus side in the
memory's place with the DMA's read of the board (`busMemN`, `busMemC`), and
the byte it reads taken from the block the map names (`readOfN`, `readOfC`):
OAM's page and VRAM the line's (`lineReadOf` its address, `lineRead` its
byte), the bus side's own and the board's from the bus side. What stands for
the read is the blocks still abstract: the APU's read, a function of its
output, alike where those are (`hApuRead`). The line's registers (LCDC,
render's) are its own (`lineRegN`, `lineRegC`), alike on related lines
(`lineReg_alike`).

A write to a PPU register that no block takes is a known difference
(`KReg`), and so is a CPU access of the board beside the DMA's read of it
(`busMemK`). -/
-- @assumes mapping-mode3-start
-- @assumes mapping-lcd-switch-dot
-- @assumes mapping-oam-write
-- @assumes mapping-oam-read
-- @assumes mapping-dma-external-read
-- @assumes cpu-board-access-beside-dma
-- @assumes sm83-instruction-agrees
-- @assumes sm83-stages-agree
-- @assumes sm83-reads-ahead-free
theorem dmg_agrees_cpu_map (kc : KaniClaims) (hStart : StartMap) (hFirstStart : FirstStartMap)
    (hKeepsVram : KeepsVram) {Bd : Type} (board : bus_side.Board Bd) (image : bus_side.Image)
    (hApu : Steps apuN apuC RAccEq RAO KApu RA)
    (apuReadN : AON → U8) (apuReadC : AOC → U8)
    (hApuRead : ∀ o p, RAO o p → apuReadN o = apuReadC p) :
    ∀ n c, RCpu n.1 c.1 →
      (((((RSV n.2.1.1.1.1.1 c.2.1.1.1.1.1 ∧
        (memory.dma.relation.related n.2.1.1.1.1.2.1 c.2.1.1.1.1.2.1 = ok true ∧
          bus_side.SideRelated n.2.1.1.1.1.2.2 c.2.1.1.1.1.2.2)) ∧
        periph.PR n.2.1.1.1.2 c.2.1.1.1.2) ∧ True) ∧
        True) ∧ RA n.2.2 c.2.2) →
      Agree
        (closeAhead cpuOutN aheadOf Ahead.hold (cpuNextN (readOfN id apuReadN))
          (busAhead lineRegN netSVF (lineDmaF lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1) (fun a => freeAt a.1.1) boardByte)
            (dmaMemN decodeN (busMemN board image))
            (per3N decodeN) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) apuN))
        (closeAhead cpuOutC aheadOf Ahead.hold (cpuNextC (readOfC id apuReadC))
          (busAhead lineRegC cerSVD (lineDmaC lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1) boardByte bytesC)
            (dmaMemC decodeC (busMemC board image))
            (per3C decodeC) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) apuC))
        (fun x y => x = y)
        (BusOut (fun o p => DmaOut o.1 p.1 ∧ o.2 = p.2) periph.PerOut (fun _ _ => True) (fun _ _ => True) RAO)
        (fun s t x y => KReg t.2.1.1.1.1.1.1.ppu.core (cpuOutC t.1 y) ∨
          closeAheadKD cpuOutN cpuOutC aheadOf aheadOf Ahead.hold Ahead.hold (cpuNextN (readOfN id apuReadN))
          (cpuNextC (readOfC id apuReadC))
          (busAhead lineRegN netSVF (lineDmaF lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1) (fun a => freeAt a.1.1) boardByte)
            (dmaMemN decodeN (busMemN board image))
            (per3N decodeN) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) apuN)
          (busAhead lineRegC cerSVD (lineDmaC lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1) boardByte bytesC)
            (dmaMemC decodeC (busMemC board image))
            (per3C decodeC) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) apuC)
          (busAheadK lineRegN lineRegC netSVF cerSVD (lineDmaF lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1) (fun a => freeAt a.1.1) boardByte)
            (lineDmaC lineReadOf (fun a => oamWriteOf a.1) (fun a => vramWriteOf a.1) boardByte bytesC)
            (dmaMemN decodeN (busMemN board image)) (dmaMemC decodeC (busMemC board image))
            (per3N decodeN) (per3C decodeC)
            (noSide (A := CpuOut)) (noSide (A := CpuOut)) (noJoy (A := CpuOut) (X := X)) (noJoy (A := CpuOut) (X := X))
            KSVF (dmaMemK decodeN decodeC busMemK) (per3K decodeN decodeC) (fun _ _ _ _ => False)
            (fun _ _ _ _ => False) KApu) (fun dn dc _ => KCpu dn dc zeroIn zeroIn)
          (KCpuIn (readOfN id apuReadN)
            (readOfC id apuReadC)) s t x y) n c := by
  intro n c hc hb
  refine agree_mono (fun _ _ _ _ h => Or.inr h) ?_
  revert n c
  exact dmg_agrees_cpu (RAcc := RAccEq) (aheadN := aheadOf) (aheadC := aheadOf) (RMO := fun o p =>
      o = p) (KMem := busMemK) (RMem := bus_side.SideRelated) (writeN := fun a => oamWriteOf a.1)
      (writeC := fun a => oamWriteOf a.1) (vwriteN := fun a => vramWriteOf a.1) (vwriteC := fun a
      => vramWriteOf a.1) kc hStart hFirstStart hKeepsVram decodeN decodeC (fun i j h => (decode_alike i j
      h).1) (fun _ _ h => lineReg_alike h) (bus_mem_steps kc.busSide board image) (fun a b h => by
      have he : a.1 = b.1 := h.1
      exact ⟨by rw [he], (writesOf_bound a.1).1, by rw [he], (writesOf_bound a.1).2⟩) (fun _ _ _ _ _ _ h => by simp only [boardByte, h]) (fun _ _ h => by rw [h]) hApu (readOfN id apuReadN)
    (readOfC id apuReadC) (read_alike id hApuRead)
    (fun _ => rfl) (fun _ _ h => by rw [h])

end

end ceres_core.sketch.dmg.line
