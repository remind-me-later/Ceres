# The address map in the whole-DMG theorem

A design note, written before the work: how the CPU's accesses reach the
blocks of `dmg_agrees_cpu_map` (`lean/Sketch/DmgCpu.lean`) and how the byte
it reads comes back, on both sides, and what would hold each to its machine.
DMG only.

## What the theorem has now

- **Writes and I/O reads go out by a split written in Lean**
  (`decodeN`, `decodeC`, `sideOf`, `aheadOf`):
  - the timer at FF04 to FF07, IF at FF0F, the line timing at FF40, FF41,
    FF44 and FF45, the OAM DMA at FF46;
  - the acknowledge to IF;
  - every access to the bus side, which answers at its own addresses (HRAM,
    the boot ROM, FF50, the undecoded I/O);
  - LCDC's bit 7 and SCX to the line, from the access's write.

  Both sides split the same access the same way, so the parts are alike by
  construction. Nothing yet says the split is either machine's.

- **The byte read is a hypothesis.** `hRead` says both sides read the byte
  from the same block (`cpu-reads-the-bus`, open), but nothing says which
  block that is.

- **The memory is a hypothesis too.** `hMem` covers VRAM, WRAM, OAM, the
  cartridge, echo RAM and the unusable area, and `hLine` covers the OAM
  write and the DMA's byte.

- **The joypad, the serial port and the APU are abstract** (`hJoySerial`,
  `hApu`). Their interrupt requests are not wired to IF: none rise.

## The two machines' decoders

- **Ceres** dispatches each address in `Gb::read_mem` and `Gb::write_mem`
  (`ceres-core/src/memory/mod.rs`): a match on ranges, then on the I/O
  register. Some routes depend on state:
  - 0000 to 00FF goes to the boot ROM while FF50 has it mapped;
  - an OAM read while the DMA holds OAM gives FF;
  - `cpu_read_mem` redirects a read during an OAM DMA (`dma_read_redirect`).

- **The netlist's chip** has no single decoder. Each block drives the
  precharged data bus at the addresses it decodes (`NetChip::drivers`,
  `step_read`). A read is the AND of what drives the bus from E to H, and FF
  where nothing does.

  Within a phase `first_of` takes the first driver. That equals the AND only
  where at most one block drives each address.

- **What exists already:**
  - `memory::tests::dmg_map_is_the_netlists` holds ceres's routing of the
    undecoded I/O, FF50 and the boot ROM's mapping to the netlist's.
  - `memory::bisim` proves HRAM and the boot ROM.

## The model

One function names the block that answers each address: `region(addr,
boot_mapped)`. It returns the cartridge ROM, the boot ROM, VRAM, the
cartridge's RAM, WRAM, echo RAM, OAM, the unusable area, each I/O register by
block, HRAM, or IE. It is written in Rust as Aeneas takes it, so Lean gets it
from the translation.

Everything in the theorem that routes is defined from it:

- **Each block's part of the access** (`decodeN`, `decodeC`, `sideOf`): the
  access where the region is the block's, none elsewhere. This replaces the
  Lean split above.

- **The byte read** (`readOf`): the read of the block the region names,
  taken from that block's output, which `BusOut` already relates block by
  block. `hRead` then becomes a lemma. Only the blocks that are still
  abstract (the memory, the joypad and serial port, the APU) contribute a
  hypothesis each: that their read is a function of their output, alike
  where the outputs are. Their own claims would discharge those later.

  `readOf` needs the access's address, so the CPU's next step takes its own
  access as well as the bus's outputs. The address is in the CPU's state,
  through `cpuOutN`.

- **IE (FFFF) is the CPU's on both sides.** The core drives the bus itself,
  and the claims' memory answers from IE. So the region names the CPU, and no
  block answers there.

## What holds it to each machine

The map is `memory::region` (`ceres-core/src/memory/region.rs`), which the
translation takes to Lean (`memory.region.region`).

1. **Ceres** (`memory::tests::dmg_regions_are_ceres_s`): for every address,
   with the boot ROM mapped and not, at power-on and after one and forty
   frames, a read through `Gb::read_mem` gives what the region's block
   reads, and a write through `Gb::write_mem` changes no memory (WRAM, VRAM,
   the cartridge's RAM, OAM, HRAM, IE) but the region's own. A test, not
   Kani, which can't hold a whole `Gb`.
2. **The netlist** (Kani's `netlist_drives_by_region`, proved): for every
   address, in each phase of a read, only the region's block drives the data
   bus (`NetChip::drives`, the seven blocks but VRAM and OAM), so the first
   that drives (`first_of`) is the AND the bus takes; in H the region's block
   does drive, but for the APU's registers that read nothing.
   - The bus side is free but for what a read starts from. The other blocks
     drive by the address alone and are at power-on, but the APU, whose read
     takes its inputs and its wave channel's wire that decodes wave RAM.
   - VRAM's and OAM's drivers are left to the memory's claim: their selects
     are wires of render's and OAM's settle (`cpu_vram`, `cpu_access`),
     which the harness can't reach without them. OAM's decodes the whole
     FExx page (`fexx`), as the region does.
3. **The CPU's own reads:** the SM83 claims' memory (`Recorder`) answers IE
   itself, and answers every other address from the bytes given. The plug's
   input byte must therefore be `readOf` at every address but FFFF. That's a
   lemma on the translated `region`.

## Cases that need a decision

- **The boot ROM's mapping is state.** The region takes `boot_mapped`, the
  bus side's flag. Its relation already holds it alike on both sides, so the
  bus side gives it out as a Moore output, as IF gives its lines.
- **OAM while the DMA holds it, and reads during a DMA.** Ceres gives FF or
  redirects the read. The netlist's DMA drives the address and data buses.
  This belongs to the memory's claim (`hMem`'s slice 3 in the lean-loop
  plan), not to the region. The region names OAM, and the memory block's
  read already includes the DMA's effect.
- **The unusable area** (FEA0 to FEFF) is OAM's on both sides: the
  netlist's OAM decodes the whole FExx page, and ceres reads it through the
  PPU's OAM (`peek_unusable`). What it reads is the memory's claim.
- **The joypad's and the serial port's requests.** Wiring them into IF's
  rises is separate from the map; it comes with those blocks' claims.

## Order

1. `region` in Rust, translated (done); `decodeN`, `decodeC`, `sideOf` and
   `readOf` from it in Lean, and `dmg_agrees_cpu_map` with `hRead` reduced
   to the abstract blocks' reads.
2. The ceres test over every address (done; its knowledge entry comes with
   the theorem that rests on it).
3. The netlist's, with uniqueness of the driver, by Kani
   (`netlist-drives-by-region`, done).
4. The boot ROM's mapping as the bus side's output.

Steps 2 and 3 ran before the rest of step 1, so the map is checked before the
theorem depends on it.
