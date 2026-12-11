# The rest of the whole-DMG proof, a design

How to get from `dmg_agrees_cpu_map` (`lean/Sketch/DmgCpu.lean`) to a claim
about the whole DMG. `what-remains.md` lists what is missing; this orders it
and says how each part would be done. Nothing here is built yet.

## 0. What "done" means

The theorem as it should end:

> From the states both machines have at power-on (or at the boot ROM's end),
> for any program and any board, ceres and the netlist give the CPU the same
> bytes and interrupts, M-cycle by M-cycle. Every known difference is one of
> a short list: a hardware fact, an open hardware question, or a case named
> in this list.

Pixels and sound are two further claims on top, so there are three
milestones:

- **M1, the machine the CPU sees**, but the APU: parts 1 to 6.
- **M2, the pixels:** part 7.
- **M3, the APU:** part 8.

## 1. Make the claim honest (Lean and Rust tests, no Kani)

### 1a. Register writes are dropped, not excused

The line's M-cycle takes the OAM write and read, the DMA's byte, LCDC's bit
7 and SCX (`LineAcc`, `CerLineAcc`, `Ahead`). A CPU write to LCDC's bits 0
to 6, SCY, WY, WX or a palette reaches no block on either side: ceres's PPU
in the composed machine has no input for it, and the bus side takes the
access and ignores it. `regs`, which answers their reads, is the line's
output, so a read gives the old value on both sides.

The two sides agree, but the composed machine is not the DMG for such a
program, and no `K` says so. Add the `K` (`KReg`: a write to a PPU register
the line does not take), so the theorem says nothing there until part 2
takes the write in. STAT and LYC are taken by the line timing, and are not
in it.

The same check belongs to the other fixed inputs: the joypad's and serial
port's interrupt rises are zero (`decodeN`, `decodeC`), which part 5
replaces.

### 1b. Measure how far real programs get

`Agree` says nothing past the first known difference of a run, so a rare
case early in every program costs more than a common one late in a few.
Nothing measures this today.

A test that runs ceres over the test ROMs and some commercial-style ROMs and
reports, for each, the first M-cycle some `K` would excuse, by name. The
conditions are re-stated in Rust, so it is a measurement, not a proof. Its
table sets the order inside parts 2, 3 and 6.

### 1c. The starting states

No theorem exhibits two related states, so nothing yet shows the premises
`RCpu`, `RS`, the blocks' relations and `SideRelated` hold together
anywhere. `rm_off` gives the line's. Do the others for the power-on state
and state `dmg_agrees_boot`: `Agree` from those two states. It finds
relations that are too strong early, and it is cheap.

## 2. PPU registers into the line

The pattern OAM's writes followed:

1. The access carries the write (`LineAcc.reg : Option (Reg × U8)`).
2. Ceres: `Ppu`'s own write function, translated.
3. Netlist: the write drives `rest::Free`'s `addr`, `data` and
   `cpu_wr_sync`, which are already inputs of the line's dot. This also
   replaces `freeN`, half of `hLine`.
4. A claim per register and phase that the write keeps the phase's relation
   with the new value (as `oam_write::write_keeps`).
5. The dot each write lands in, measured (`mapping-lcdc-write` exists).

By phase, easiest first: LCD off and VBlank, HBlank, scan, mode 3. Most
programs write these registers in the first two. In mode 3 each register is
its own timing question; keep `K` there and take them one at a time, as SCX
was.

## 3. VRAM into the line, and the memory block gone

As `memory-block.md` steps 3 and 4:

1. Measure the CPU's VRAM access dot (`mapping-vram-access`), as
   `tests/oam_gate.rs` did for OAM.
2. The glue's `Kept` gains one VRAM byte at a symbolic address.
3. CPU reads and writes under the locks, then the DMA from VRAM (mode 3's
   stays a `K`: `dma-from-vram-fetch-address`).
4. The DMA's source byte from the bus side or the line, the CPU's OAM write
   from the access: `hMem`, `hMemRead`, `hLine` and `KMem` go.
5. The DMA on the external bus (`external-bus-without-dma`).

**Batch the predicate changes.** Any change to what the glue claims keep
reruns the 59 glue harnesses, about 5 hours of solver time
(`verify/kani/results.tsv`). Part 2's claims and step 2 here should settle
what `Kept` holds (the VRAM byte, the registers) in one change, run once.

## 4. The line timing once

`NetLcd` and the line's `h` and `ly` are the netlist's timing twice; ceres's
likewise. An invariant tying each pair, kept by every M-cycle, added to the
composed relation. The netlist's is a statement about translated code and
Lean counters, with no new claim. Ceres's may need one small Kani claim.
Independent of everything else.

## 5. The joypad and the serial port

`NetBus` already transcribes and replays both. Each needs a ceres relation
and a claim of the M-cycle (`step_agrees`, as the timer's), its reads, and
its interrupt rise wired into IF in place of the zeros. The buttons and the
link's input are inputs of the theorem. Independent of everything else.

## 6. The CPU's remaining cases

- STOP and the illegal opcodes: claims that both lock or stop the same way,
  or a `K` that stays, by choice.
- A request raised again during interrupt entry, and a halted CPU that does
  not stay (`KCpu`).
- `next-access-from-reads`: `reads_ahead_free` covers instructions; entry
  and halt need the same, then it is proved and no longer assumed.

## 7. The pixels (after part 3)

Timing is proved, so split what is left in two:

1. **The same fetches.** Mode 3's relation gains the fetcher's and the
   sprite fetch's addresses, dot by dot. With equal VRAM and OAM, equal
   addresses give equal data.
2. **The same mixing.** A claim of the data path alone: FIFOs, priority and
   palettes, from equal bytes to the same two-bit colour at each pushed
   pixel. No timing in it.

The claim's output is the stream of pixels. The first half touches the
mode 3 relation and its harnesses; plan it together with part 2's mode 3
registers.

## 8. The APU

The netlist's APU is transcribed (`NetApu`, about 2,200 lines) and replayed,
delta cycle by delta cycle, which Kani cannot step; render was the same, and
needed an edge-by-edge function first (`NetPipeline`). So:

1. Edge-by-edge functions of the control block and each channel, replayed
   against `NetApu`.
2. What the CPU reads: the registers' masks, NR52's channel bits (length,
   sweep overflow, DAC off), wave RAM while channel 3 plays. This closes
   `hApu`, and M3.
3. The channels' output values, last: a separate claim, up to the DAC.

It needs its own design note. Ceres's APU may well differ in many places, so
expect fixes in ceres as much as proofs.

## 9. What stays, and what to leave for later

- **Stays as `K`:** the OAM bug (`oam-corruption-bug`, open on hardware),
  the hardware facts where ceres follows the machine over the netlist.
- **Latches leftovers** (a DMA in mode 3, CPU reads of OAM in mode 3,
  latches along M-cycles, line 0's scan beside a DMA): small cases, each
  with real cost. Leave them unless part 1b shows programs reach them.
- **Ceres-side assumptions** that a claim or refactor could prove
  (`glue-stubs-cover-hooks`, `vblank-present-frame`,
  `lcd-off-clears-frame`, `dma-seen-is-input`): fill-in work between larger
  parts.

## Order

```
1a ─► 1b ─► 1c
              │
      ┌───────┼──────────┬─────┬─────┐
      2 + 3 (one Kani    4     5     6
      │  predicate change)
      7
      │
      8 (own design; its step 1 can start any time)
```

| Part | New Kani | Size | Good for a small agent |
|---|---|---|---|
| 1a `KReg` | no | small | the Lean threading |
| 1b reach test | no | small to medium | no |
| 1c starting states | no | small | each block's related pair |
| 2 registers | yes, plus the glue rerun | large | the per-phase transfer lemmas |
| 3 VRAM | yes, shares the rerun | large | read and write lemmas, once OAM's are the template |
| 4 timing once | maybe one | small to medium | the netlist invariant's steps |
| 5 joypad, serial | yes, small | medium | the Lean block steps |
| 6 CPU cases | yes | medium | no |
| 7 pixels | yes | large | no |
| 8 APU | yes | the largest | per-channel work, once one channel is done |

Sizes are judgements from the work done so far, not measurements.

## Decisions to take

1. **`KReg` now** (recommended): the theorem gets weaker on paper and true
   to the machine.
2. **The starting point:** power-on, or the boot ROM's end. Power-on is what
   `rm_off` already has; recommended.
3. **M1 before pixels** (recommended), or pixels as soon as VRAM is in.
4. **STOP and illegal opcodes:** prove, or keep as a named difference.
