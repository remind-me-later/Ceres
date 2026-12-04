# The memory in the whole-DMG theorem, a sketch

A design note, before any work: what would replace `hMem`, the memory's
hypothesis in `dmg_agrees_cpu_map` (`lean/Sketch/DmgCpu.lean`). DMG only.

## What `hMem` is now

- **A block nothing instantiates.** `memN` and `memC` take the CPU's
  access, the line's locks and the OAM DMA's M-cycle output, and their
  outputs are related by `RMO`, with known differences `KMem`.
- **Four things are read off its output:**
  - the CPU's OAM write, which goes to the line (`writeN`, `writeC`);
  - render's inputs from the CPU's bus, such as the SCX strobe (`freeN`);
  - the byte the DMA copies (`byteN`, `byteC`);
  - the byte the CPU reads from the cartridge, VRAM, WRAM or OAM
    (`memReadN`, `memReadC`, through `readOf`).
- **What it stands for:** VRAM, work RAM and its echo, and the cartridge,
  under the locks. OAM has already moved into the line: slice 1 (the scan's
  Ys) and slice 2 (the CPU's writes, `dmg_agrees_oam`).

## The idea: no memory block

The netlist's chip has no memory block. `netlist_drives_by_region` shows who
drives the bus for each region:

| Region | Netlist driver | Ceres |
|---|---|---|
| Cartridge, WRAM and its echo | the bus side, through the pins and the board (`NetBoard`) | `Cartridge`, `Wram` in `Gb` |
| VRAM | render (`read_vram`, `cpu_vram`) | the PPU's `Vram` |
| OAM, FE00 to FEFF | OAM, inside render | the PPU's `Oam` |

So `hMem` splits along those lines, and each part joins a block that
already has a claim. The memory block then disappears: `memN` becomes a
block with no state, and each projection above comes from the block that
owns the region.

### 1. The external bus joins the bus side

Today the bus side's claim (`memory::relation::step_agrees`) runs the
netlist's `NetBus` on an empty board. That way the cartridge and WRAM
addresses read nothing, and another block answers them.

- **State.** The netlist side becomes `NetBus` and `NetBoard`. Ceres's side
  becomes `CeresBus` with the cartridge and WRAM.

- **Relation.** It adds:
  - the same WRAM;
  - the same cartridge RAM;
  - the MBC's registers, related;
  - the same ROM image, a parameter like the boot ROM's.

  The netlist transcribes no MBC, MBC1 and MBC5, so the claim covers those
  three; the others stay outside it.

- **Output.** The read already in the bus side's output covers the
  cartridge and WRAM too. `readOf`'s `Cartridge` and `WorkRam` regions move
  from `memRead` to it.

- **The OAM DMA on the external bus.** The netlist's DMA drives the pins
  (`dma_addr_ext`), and a CPU read gets the DMA's byte (ceres's
  `dma_read_redirect`, fact `dma-reads-external-bus-held`). The bus side
  takes the DMA's run and address from the DMA's M-cycle. The DMA can step
  first, as it already does in front of the memory (`dmaMemN`).

- **The DMA's byte.** The bus side gives out the byte the DMA reads from the
  board (`byteN` when the source is external). So the bus side has to step
  before the line in `busAhead`. That's possible, since it takes nothing
  from the line.

- **Kani.** Compare the 8 KiB arrays at one free index, as a relation "the
  same at index `i`" proved for every `i`. Keep the ROM small and free, and
  rely on the netlist's wrap (`rom[offset % len]`).

- **Known differences.** The cartridge bus's edges within an M-cycle
  (`cartridge-bus-edges`, the latch glitches) and the bus with two drivers
  (`bus-with-two-drivers`). Each is either a fact the claim leaves out or a
  `K`.

### 2. OAM: the rest of the line's slice 3

- **CPU reads.** A read enters the dot that starts at E, as the writes do
  (`mapping-oam-write`). The rule is: the read takes OAM's latches if OAM is
  free as G and H end, and FF otherwise. The one exception is fact
  `oam-read-as-mode-3-ends`. The line's output gains the byte read, from
  the dot where H falls (the M-cycle's second dot).
- **The unusable area FEA0 to FEFF** is OAM's on both sides (the netlist
  decodes the whole FExx page). What each reads there still needs
  measuring: ceres's `peek_unusable` against the netlist's latches.
- **The DMA on a visible line**, where it meets the scan (the
  `oam-scan-during-dma` facts).
- **The OAM bug** (`oam-corruption-bug`) is a known difference.

### 3. VRAM moves into the line

This follows what OAM did. VRAM becomes part of the line's state on both
sides: the netlist's line gets the board's VRAM, which render borrows
today, and ceres's PPU already holds it.

- **The CPU's VRAM access** enters a dot, which needs measuring first, the
  way `tests/oam_gate.rs` measured OAM's (a new `mapping-vram-access`). It
  happens under the lock:
  - on the netlist, `cpu_vram` is the address decoded, the cartridge-select
    enable and not mode 3;
  - on ceres, it's `read_vram` and `write_vram` with the PPU's VRAM locks;
  - a locked read gives FF.

  The line's output gives the read byte, as for OAM.

- **Render's own fetches** read the same VRAM. Today the line takes "any
  tiles". With VRAM in the line, the pixels become comparable later.

- **The DMA from VRAM** (`vram_to_oam`, sources 80 to 9F) reads the line's
  VRAM, and fact `dma-from-vram-fetch-address` applies.

- **Cost.** The glue claims would have to keep VRAM, as they keep OAM's
  bytes (`keeps`, Lean's `OamKept`). That changes the predicates the glue
  harnesses share: about 56 harnesses, three to four hours of Kani.

### 4. What is left

- **The CPU's OAM write and render's inputs** come from the access alone.
  `writeN` and `freeN` become functions of `CpuOut`.
- **The DMA's byte** comes from the bus side (cartridge and WRAM sources) or
  the line (VRAM sources).
- **The CPU's read** comes from the bus side (cartridge and WRAM) or the
  line (VRAM and OAM). `readOf` picks the one by region.
- `hMem`, `hMemRead` and `KMem` go away. `hLine` keeps only the part about
  the line's own inputs.

## Order

1. **The external bus in the bus side.** It's self-contained, needs no PPU
   glue, and removes `hMem` for the cartridge and WRAM: the Rust claim, the
   Kani harness, the Lean, and `readOf`'s two regions moved.
2. **OAM's slice 3:** the CPU's reads of OAM in the line.
3. **VRAM in the line:** measure the CPU's VRAM access dot first, then the
   glue's `keeps`, then the reads and writes.
4. **The DMA's byte** from its source, and the DMA on a visible line.

Steps 1 and 2 are independent of each other. Step 3 is the costly one,
because of the glue harnesses.
