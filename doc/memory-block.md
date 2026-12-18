# The memory in the whole-DMG theorem, a sketch

*Explanation: a design note on the memory in the top theorem.*

A design note: what replaces `hMem`, the memory's hypothesis in
`dmg_agrees_cpu_map` (`lean/Sketch/DmgCpu.lean`). DMG only. Steps 1 to 4
are done but for the parts named under each (2026-12-15): `hMem` is gone,
the bus side in its place. The rest of this section is what it was.

## What `hMem` was

- **A block nothing instantiated.** `memN` and `memC` take the CPU's
  access, the line's locks and the OAM DMA's M-cycle output, and their
  outputs are related by `RMO`, with known differences `KMem`. The
  generic theorems keep them; `dmg_agrees_cpu_map` puts the bus side there
  (`busMemN`, `busMemC`).

- **Three things are read off its output:**
  - the CPU's OAM and VRAM writes, which go to the line (`writeN`,
    `vwriteN`, and ceres's);
  - render's inputs from the CPU's bus, such as the SCX strobe (`freeN`);
  - the byte the DMA copies (`byteN`, `byteC`).

  The byte the CPU reads comes from the board (the cartridge and work RAM,
  since step 1) or the line (OAM's page since step 2, VRAM's since step 3);
  `hMemRead` is gone.

- **What it stands for:** work RAM and its echo and the cartridge, under the
  locks, and the DMA's source byte. OAM and VRAM have moved into the line
  (the scan's Ys, the CPU's writes and reads, `dmg_agrees_oam`; VRAM's CPU
  reads and writes, `Sketch/DmgVramAcc.lean`).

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

### 1. The external bus joins the bus side (done)

The cartridge and work RAM are not the DMG-CPU's: they are chips on the
board. So the claim is not that the netlist's board model (the testbench's
`NetBoard`) is ceres's cartridge, which would compare two models of a
cartridge. The testbench's MBC5 differs from the hardware anyway: it decodes
its RAM enable at 0000 to 0FFF and its RAM bank at 4000 to 4FFF only.
Instead:

- **The chip shows the CPU's access on its pins.** The bus side's claim
  (`memory::relation::step_agrees`, Kani's `netlist_bus_side`) gives the
  board an operation from each side (`BoardOp`):
  - on the netlist, what its pins show: a read's address as F ends, the
    board addressed, and a write's address and byte as /WR rises;
  - on ceres, the CPU's access where the address map names the cartridge
    or work RAM (`board_op`).

  The two are the same, and a read of the board takes what the board
  drives, any byte. The relation's phases needed the chip select's enable
  from E to H, which they had left off.

- **The phases are the chip's** (`mapping-external-bus`, measured):
  ceres-netlist's `tests/external_bus.rs` holds `NetChip` to the same rule
  over 14 ROMs, 3.6 million reads and 119,000 writes of the board.

- **The board is one block, the same on both sides.** In Lean, the bus side
  carries any device `Board` on its pins (`netBus`, `ceresBus`), which takes
  the operation and answers the read. `readOf` takes the cartridge's and
  work RAM's reads from it. No claim about an MBC is needed: the same
  device gets the same operations.

- **The OAM DMA on the external bus (done, step 4).** The netlist's DMA
  from outside VRAM drives the pins (`dma_addr_ext`): the claim takes its
  address before and after the A edge, and its read is a board operation
  as G ends, where its write to OAM ends. A CPU access of the board in the
  same M-cycle is left out (`cpu-board-access-beside-dma`): a read there
  takes the DMA's byte, or 00 in the netlist
  (`dma-reads-external-bus-held`).

### 2. OAM: the rest of the line's slice 3

- **CPU reads (done).** The netlist's line holds the whole of OAM now
  (`OamCopy`: tiles and attributes beside X and Y). The read is the
  M-cycle's, as the write is (`mapping-oam-read`, measured on both chips):
  ceres reads at the first dot's start, under its locks; the netlist takes
  OAM's byte if OAM is free as G and H end, the second dot's edges, and FF
  otherwise. The line's M-cycle gives out the byte (`netMR`, `cerMR`,
  `Sketch/DmgOamRead.lean`), and `readOf` takes OAM's reads below FEA0
  from it. The reads left out (`ReadK`) are the writes': the OAM bug, the
  scan, mode 3's last dot (fact `oam-read-as-mode-3-ends`), line 0 from its
  OAM lock; and a DMA that starts or ends between E and G. Ceres's OAM
  bug's read glitches pick their glitch by an enum now, so that Aeneas
  translates the read.
- **The unusable area FEA0 to FEFF (done)** is OAM's on both sides (the
  netlist decodes the whole FExx page), and its reads come from the line
  too. The netlist reads FF there whatever holds OAM: its RAM has no word
  past 80 (measured, 384 reads). Ceres's DMG reads 00 with OAM free, as
  SameBoy and Pan Docs: a fact, `unusable-area-reads`, with an open
  question, and a known difference in the line (`ReadK`). With OAM held
  both read FF.
- **The DMA on a visible line**, where it meets the scan (the
  `oam-scan-during-dma` facts). HBlank's and mode 3's are done: their
  glue claims take the dot beside any DMA, as VBlank's do (mode 3's
  state machine's step one not from VRAM, whose fetches write OAM), and
  the DMA's write keeps their glue (none of it reads a byte of OAM). The
  scan remains, in four parts:
  - **The netlist's line** takes the DMA's run at each edge. It changes
    only at A edges (h = 5 mod 8), the first edge of an M-cycle's third
    dot, so a dot's input can carry it; `dma_phi` is a function of h.

  - **The scan's windows beside a DMA** (`objects::relation`). Run
    concretely, window by window, with the DMA from any A edge to any
    later one and ceres's read hidden as `netlist_scan_dma` has it
    (`run` at the edge before the read): `related` holds at every window
    boundary but the one right after the window whose last edge starts
    the DMA. There OAM's second latches take the first's Y an edge early
    (precharged on `dma_phi`), so they no longer hold the Y that
    `related`'s pending save is checked against (`save_agrees`); the rest
    of `related` holds, and from the next window on all of it does again.
    So the claim is a step from `related`, or from that rest with the
    second latches the first's, to the same at the next window. The lead-in
    and the tail need the same.

  - **Ceres's scan glue** beside a DMA (`glue::scan`): the model's read
    hidden where the PPU's search hides it (`dma_hides_object_search`).
    Tried, and Kani (`glue_scan_machine`, `glue_scan_tail_153`) found it
    false: a hidden read keeps the sprite with the latches' Y and X, the
    last read before the DMA, where the glue (`entries_match`) holds each
    kept entry's X and Y to be OAM's, as the line does the store's X
    (`StoreAt`). The netlist's store latches its X from OAM's odd
    latches, which the DMA closes too, so both sides likely keep the same
    stale X; but the relation has to say so first: the odd latches and
    the store's X beside a DMA (`store_agrees`), and the entries' X and Y
    the latches', not OAM's, for the sprites found while the DMA runs.

    The plan (user, 2026-12-04: take it on now). Mode 3's start compares
    the objects' X alone (`starting_objects`), so a ghost of X will do:
    `gx`, the X each read latched, OAM's but where a DMA hid the read.
    1. The netlist (Kani): `store_at` already takes OAM's X as a
       parameter; it becomes `gx`. A store edge beside a DMA, whose closed
       odd latches keep the ghost's X, and a frame claim: `store_at`
       depends on `gx` only at the slots' sprites and the two latched
       indices.
    2. Ceres (Kani): `entries_match` compares no X or Y with OAM; small
       local claims say what it said: a read adds its sprite with the
       latch's X, the latch takes OAM's X unless the DMA hides the read,
       and the other parts keep both. This changes `scan_at`, so the scan's
       and HBlank's glue harnesses run again (about two hours).
       Done as ceres's own ghost (`glue::scan::ghost_at`: each entry's X
       its sprite's in it, the latches' X the last read's), which each
       claim of the scan's dot keeps, the state machine's step a read on
       (`ghost_dot`: OAM's X as the search reads it, or, hidden, the last
       read's), and which starts at `-3` with the latches' X everywhere
       (`ghost_starts`). Each claim runs beside any OAM DMA the PPU sees,
       as HBlank's do, the model's read hidden where the search's is
       (`ceres_read_dma`); those that read OAM take a DMA within OAM, as
       the DMA's relation has it (`dma::in_oam`). `model_reads_oam` reads
       the X too, and leaves out a DMA that has written a byte but does
       not hide OAM (the search reads the DMA's row then).
       Without a DMA, ceres's ghost is OAM's X of each sprite read, which
       Lean carries through the scan to `StartMap`.
    3. Lean: the scan's relation carries `∃ gx`, set at each read;
       `StartMap` joins the store and the entries through `gx`, not OAM;
       then the scan's phase beside a DMA, as mode 3's.
       Started: ceres's half without a DMA. The scan's relation holds
       `GhostOam` (`Sketch/DmgLineInst.lean`): a ghost `ghost_at` keeps,
       OAM's X for each sprite read, from `-3` (`ghost_starts_at`) through
       each dot (`ghost_step`, the model's read taking OAM's X,
       `cer_model_reads`), and `StartMap` takes it as a premise. The
       netlist's scan a dot at a time beside a DMA is done
       (`Ceres/Bisim/ScanDotsDma.lean`, `scan_dot_steps_dma`: a dot's input
       carries the run, one per dot, and whether ceres's read is hidden).
       The netlist's line dot with the run is done
       (`Ceres/Bisim/LineDotDma.lean`: `lineDotD`, the plain dot with the
       DMA off; the scan's flip-flops are the plain edge's beside it;
       `line_store_dot_dma` carries the store on the netlist's ghost,
       from `store_dma_agrees`, a dot at a time).
       Left, to put the scan in the line beside a DMA:
       - `StartMap` joining the netlist's ghost to ceres's. Kani proves
         them alike over the lead-in, each window and the tail
         (`ghosts_lead_in_agree`, `ghosts_window_agree`,
         `ghosts_tail_agree`; the lead-in takes
         `scan-x-latches-equal-at-start`, open), and Lean reads the check
         (`Ceres/Bisim/Ghosts.lean`, `ghosts_alike_iff`). Lean carries
         both ghosts through the scan's dots with the store
         (`Ceres/Bisim/ScanGhostsDma.lean`, `scan_ghost_steps_dma`): at
         the scan's end they are alike on all 40 sprites (`GEnd`); the
         first dot takes any run, the store at the line's end taking any
         (`storeAtD_m8_run`). `StartMap` beside the DMA is stated on the
         two ghosts (`Ceres/Bisim/StartDma.lean`, `StartMapD`, taken as
         `mapping-mode3-start-dma`, open until measured). Ceres's ghost
         step in the claims (`ceres_ghost_read`) is the glue's
         (`ghost_dot_eq_read`), and the PPU's scan dot beside any DMA
         `d` it sees is the glue's claims' (`scan_dot_at_dma`,
         `tail_dot_at_dma`, `Ceres/Bisim/ScanGlue.lean`). The DMA writes OAM
         during the scan, so the scan steps on a frozen copy of OAM's X
         (`scan_ghost_steps_dmaX`): a dot is the same on it where it runs
         with the DMA (the odd latches closed, `gEdge_run_free`) or reads
         the same X; a dot no copy works for is left out (`KGX`: an X the
         DMA wrote in a chunk, read after it stopped, which its order
         rules out: its first write is a Y, and no X is among its last
         two M-cycles; to discharge with `gWin_refreeze_run` and its
         `AgreeAt` twin). Ceres's scan dots beside the DMA are the
         claims' (`cer_scan_lead_dma`, `cer_scan_mid_dma`,
         `cer_scan_tail_dma`), and the netlist's dot beside the DMA now
         runs its run (`netDDotR`; outside the scan only OAM's latches
         change, which the line does not read there, `dma_dot_run`).
         Left: the scan's phase beside the DMA on the line, from these,
         then the scan out of `KDma`. Its start is done (`gscan_of_line`:
         from the line's relation with both sides' latches equal, which
         `latch_rest_level` leaves), all its dots, `-7` to `161`
         (`gscan_dot`), and its end (`gscan_end`), together as `gscan_step`,
         entered from a plain scan at any dot (`GPin`);
       - tying the two. What the machine sets the PPU to see is modelled
         (`Sketch/DmgDmaWired.lean`'s `seenOf`, from the fields ceres's
         DMA M-cycle now shows, `CeresOut`: its phase, source and modulo
         after the access, its phase after the step), and on a DMG the
         search hides its read as the netlist's run before the A edge
         (`seenOf_hides`), the run of the dot before for reads at dots 0
         and 2. The line's dot is given ceres's DMA where its PPU sees it
         run too (`dmaDotsC`): dots 2 and 3 of the M-cycle a transfer
         ends in, the netlist's off (`DmaAlike`; outside the scan those
         dots go as with the DMA on, writing nothing).

  - **Lean**: the windows, the scan's dots and its glue, the scan's phase
    with ceres's dot beside the DMA, as mode 3's was.
- **The OAM bug** (`oam-corruption-bug`) is a known difference.

### 3. VRAM moves into the line

**Done for the CPU's reads and writes** (`Sketch/DmgVram*.lean`): the locks
(`vram_lock`), the write as a state change before the M-cycle, the read from
the line (`vram_read_agrees`, `vram_read_m3`), the writes (`vram_write_agrees`,
`vram_write_m3`), wired into the top theorem (`sv_steps`). The glue's claims do
not keep VRAM's bytes: `ppu-keeps-vram` is a measured assumption, tested over
random VRAM (`KeepsVram`). The scan's accesses are done too
(`Sketch/DmgVramScan.lean`, its last M-cycle start, h = 161, in
`Sketch/DmgVramStart.lean`), and `mapping-vram-access` is recorded. Left:
render's fetches (the pixels). The design as it was:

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
  VRAM (done, `Sketch/DmgDmaVram.lean`), and fact
  `dma-from-vram-fetch-address` applies to mode 3's fetches beside it.

- **Cost.** The glue claims would have to keep VRAM, as they keep OAM's
  bytes (`keeps`, Lean's `OamKept`). That changes the predicates the glue
  harnesses share: about 56 harnesses, three to four hours of Kani.

### 4. What is left

- **The CPU's OAM and VRAM writes come from the access alone (done,
  2026-12-15).** `oamWriteOf` and `vramWriteOf` take the access's write to
  FE00 to FE9F and to 8000 to 9FFF; the line drops an OAM write beside a DMA
  on both sides, as ceres's `cpu_write_oam_area` does when the DMA blocks
  OAM. A write to the unusable area (FEA0 to FEFF) reaches neither line. On
  the netlist it goes nowhere. Ceres's DMG writes it to OAM's first row
  while `accessed_oam_row` is 0, from a visible line's start to the scan's
  first object. That falls outside `mapping-oam-write`, which covers writes
  below FEA0: it is a fact to check on hardware (`unusable-area-writes`),
  where the netlist drops the write. Render's inputs from
  the CPU's bus were any function of the access; they are the access's own
  since 2026-12-16 (`Sketch/DmgFree.lean`).
- **The DMA's byte** comes from the bus side (cartridge and WRAM sources)
  or the line (VRAM sources): both done, 2026-12-15. The line puts in its
  own VRAM's byte as the M-cycle starts, where the DMA's source is VRAM's
  (`Sketch/DmgDmaVram.lean`); ceres's side reads it through `Vram::read`, as
  `Gb::dma_read` does, and the netlist's DMA puts its address alone on VRAM's
  lines (`mapping-dma-vram-byte`). From the board, the bus side takes the
  DMA's read: it sits in the memory's place, after the DMA's M-cycle and
  before the line (`Sketch/DmgCpu.lean`'s `busMemN`, `busMemC`), and the
  line puts in the board's answer (`boardByte`). The netlist's DMA copies
  the byte its pins hold as G ends, FF where the board drives nothing, as
  the CPU's read of floating pins takes (`mapping-dma-external-read`;
  ceres-netlist's `tests/dma_byte.rs` measures both sources). Right after a
  CPU write beside the DMA the pins keep the CPU's byte, which the DMA
  copies from a board that drives nothing; the proofs claim nothing after
  that known difference. Ceres's DMA from 0000 to 00FF
  while the boot ROM is mapped reads the boot ROM, the netlist's the
  cartridge: a fact to check on hardware (`dma-reads-boot-rom`), which the
  proofs leave out. The netlist's DMA also stops while the CPU is halted
  (`dma_phi` is the data phase's complement), which the composition's DMA,
  stepping in every M-cycle, does not (`dma-one-run-per-m-cycle`).
- **The CPU's read** comes from the bus side (cartridge and WRAM) or the
  line (VRAM and OAM). `readOf` picks the one by region.
- `hMem`, `hByte` and the memory block are gone (done, 2026-12-15): the
  bus side is in the memory's place, and `KMem` is its known difference, a
  CPU access of the board beside the DMA's read (`busMemK`).

## Order

1. **The external bus in the bus side** (done).
2. **OAM's slice 3:** the CPU's reads of OAM's page in the line (done); the
   DMA on a visible line (HBlank's and mode 3's done; the scan's next) and
   the OAM bug.
3. **VRAM in the line** (done for the CPU's accesses outside the scan).
4. **The DMA's byte** from its source (done), and the DMA on a visible
   line.

Steps 1 and 2 are independent of each other. Step 3 is the costly one,
because of the glue harnesses.
