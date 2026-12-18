# Lean proofs

*Explanation: what the Lean proofs prove and how they rest on Kani's. It also
holds how-to (building, translating, writing proofs), to be split out.*

Proofs in [Lean](https://lean-lang.org) that ceres's blocks are bisimilar
to the netlist's, built on ceres-core's Kani proofs. Kani proves one step of
a block, from every pair of states; Lean proves by coinduction that the
step holds forever, and wires blocks together.

## What is proved

Each block's step is one Rust function in ceres-core, `step_agrees`
(`ceres-core/src/timing/relation.rs`, `ceres-core/src/interrupts/relation.rs`,
`ceres-core/src/memory/dma/relation.rs`,
`ceres-core/src/ppu/display/timing/relation.rs`): from a pair of states that
`related` matches (ceres's and the netlist's transcription, `ceres-netlist`), an
M-cycle with any input gives the same outputs on both sides and leaves the pair
related, unless it is a known difference (a fact of
`verify/knowledge/facts.toml`). The netlist's M-cycles are cut at the start of
E, where ceres's begins (the line timing's at the D edge before it, `h = 0` mod
8 of ceres's half dots). Kani proves each step true for every argument, every
field of both states free (`netlist_timer_bisimulation`,
`netlist_if_bisimulation`, `netlist_dma_bisimulation`, `netlist_lcd_access`),
and also `timer_if::relation::in_sequence` (`ceres-core/src/timer_if/relation.rs`,
`ceres_timer_and_if_in_sequence`): ceres's M-cycle of the two blocks, run
T-cycle by T-cycle as ceres runs them, is the timer's step and then IF's. Aeneas
translates the same functions to Lean (`Ceres/Gen`), where those are the
hypotheses (`KaniTimer`, `KaniIf`, `KaniDma`, `KaniLcd`, `KaniSeq`).

- `Ceres/Bisim/Compose.lean`: `Agree`, the greatest relation such that,
  for related inputs, both steps succeed with related outputs and states
  that agree again, but for a known difference (`K`, on both sides' states
  and inputs) (a coinductive predicate); `Steps`, one step from the
  states an invariant relates, as Kani proves it; `Steps.agree` (the
  coinduction), `Steps.wire` (block A's output wired into block B's input)
  and `Steps.map_cer` (ceres's side replaced by a step that does the same).
- `Ceres/Bisim/Unbind.lean`: `unbind`, a tactic that takes apart a
  translated do-block known to succeed (`bind_eq_ok_iff`).
- `Ceres/Bisim/TimerIf.lean`: the timer's and IF's steps, wired together,
  carried over to ceres's interleaved M-cycle (`ceresJoint`); from related
  states, every M-cycle gives the same timer read, IF read and interrupt
  taken (`timer_and_if_agree`).
- `Ceres/Bisim/Dma.lean`: the OAM DMA's step, wired beside the two (it
  takes only its own access, `Steps.weaken_in`), ceres's side being their
  M-cycle and then the DMA's run of it (`timer_if_dma_agree`).
- `Ceres/Bisim/BusSide.lean`: the bus side (HRAM, the boot ROM's mapping,
  FF50 and the undecoded I/O, `ceres-core/src/memory/relation.rs`) with the
  board on its pins (the cartridge and work RAM, any device `Board`, the
  same on both sides): Kani proves its M-cycle from every related pair and
  any boot ROM, with any OAM DMA on the pins (`netlist_bus_side`,
  `KaniBusSide`), the netlist's other flip-flops free, the board getting
  the same operation from both (the CPU's access where the address map
  names the board's devices, and the DMA's read, which the netlist's pins
  show); an access it does not decode leaves both sides' HRAM and mapping
  alike, its read another block's (`bus_side_steps`, `bus_side_agrees`).
  Its known difference is a CPU access of the board beside the DMA's read
  (`KDma`, `cpu-board-access-beside-dma`).
- `Ceres/Bisim/Lcd.lean`: the line timing's step (STAT, LY, LYC, LCDC's
  enable and the STAT line), wired in front of the timer and IF, its rises
  put in IF's input, and the DMA after them: from related states, every
  M-cycle gives the same reads of STAT, LY, LYC, the timer, IF and FF46,
  the same interrupt taken and the same OAM write (`blocks_agree`). It
  covers the LCD on, off, turned off and on, and line 0 after it is turned
  on, with ceres's clock ahead until the pixel pipeline resyncs it, and
  the HBlank source, with where mode 3 ends as an input (the pixel
  pipeline's, the same on both sides); it leaves out turning the LCD on
  with LYC 0, its enable on and the flag clear (Kani's `netlist_lcd_on`
  pins that case down).
- `Ceres/Bisim/Scan.lean`: the OAM scan, cut into one sprite's window
  (`ceres-core/src/ppu/display/objects/relation.rs`): Kani proves the window
  from every related pair (`netlist_scan_step`, `KaniScanStep`), the
  scan's start from the line's end (`netlist_scan_lead_in`) and its end
  (`netlist_scan_tail`), each in seconds; Lean carries the window over
  windows 2 to 38 (`scan_loop_related`, by induction, with Aeneas's `step`
  tactic) and puts the three together: a whole scan of a visible line,
  with any Ys, leaves ceres's first ten sprites in the netlist's slots, and
  the scan stopped (`scan_agrees`). The window is also a block in the
  framework's form (`scan_steps`, the netlist's window and ceres's read
  apart, a window past 38 a known difference), and `Steps.iterate` runs it
  over windows (`scan_windows`).
- `Ceres/Bisim/OamWrite.lean`: ceres's CPU write to OAM on the DMG
  (`Ppu::cpu_write_oam_area`): its lock off, the search's row not one the
  write's glitches take, it sets the byte alone (`write_plain`,
  `oam_byte_set`); its lock on, the search on no row, nothing
  (`write_blocked`); and, on Kani's `glue_oam_write_keeps_*`, it keeps what
  the glue takes of the PPU where writes land (`write_keeps_of`), of any
  VRAM though Kani's PPU has VRAM at power-on (`VramFrame.lean`).
- `Ceres/Bisim/VramFrame.lean`: what leaves VRAM out of ceres's PPU (`sv`,
  the PPU with another `Vram`): the glue's states read none of it, and the
  CPU's write to OAM neither reads it nor changes it
  (`sv_cpu_write_oam_area`, through the OAM bug and the write's loops).
- `Ceres/Bisim/OamRead.lean`: ceres's CPU read of OAM on the DMG
  (`Ppu::cpu_read_oam_area`): its locks off and no OAM DMA, OAM's byte, OAM's
  latches taking the word read (`read_plain`; on Kani's `glue_oam_read_keeps`
  that keeps what the line's glue takes of the PPU, `read_keeps_of`);
  FF and the PPU kept with its read lock alone on
  and the search off rows 0 and 0xA0 (`read_locked`), with its write lock on
  and the search on no row (`read_write_locked`), or with an OAM DMA on
  (`read_dma`).
- `Ceres/Bisim/OamYs.lean`: which sprite's Y the scan reads at a half dot
  (`spriteOf`: window `j` reads sprite `j + 1`'s, the lead-in sprite 39's
  and the first three), and the Y a copy of OAM's Ys gives there (`yAt`).
- `Ceres/Bisim/ScanDots.lean`: the scan a dot at a time, the outline's
  step: the netlist's two edges with OAM's Y at each, ceres's read at the
  dots that have one (`netScan`, `cerScan`). A dot ends inside a window,
  where Kani relates nothing, so the pairs between dots are those reached
  from a pair Kani relates (a prefix of the lead-in from the line's end, or
  one or three of a window's edges from its boundary); Kani's three claims
  give that those runs go through and where they lead: `scan_dot_steps`,
  from the line's end to the scan's last edge (`162`), where the netlist's
  slots hold ceres's first ten sprites (`scan_end_saves`). OAM giving a dot
  a Y other than its window's is the known difference. With the Ys pinned
  to a copy of OAM's (`ScanRelY`: each window's Y the one OAM holds for
  its sprite, `yAt`, `Ceres/Bisim/OamYs.lean`), it does not arise
  (`scan_dot_pinned`, `scan_starts_pinned`).
- `Ceres/Bisim/ScanDotsDma.lean`: the same beside an OAM DMA, from Kani's
  claims of the scan beside one (`netlist_scan_step_dma`,
  `netlist_scan_lead_in_dma`, `netlist_scan_tail_dma`): a dot's input
  carries the DMA's run, one for both edges (it changes at A edges only, a
  dot's first), and whether ceres's read is hidden (`netScanD`,
  `cerScanD`); the boundary's relation is `related_dma`, with the run into
  the window. `scan_dot_steps_dma` is the dot as a block; the known
  difference (`ScanDotKD`) adds a run changing off an A edge and a read
  hidden other than by the run of the dot before (`mapping-scan-dma-order`).
- `Ceres/Bisim/Mode3Latches.lean`: OAM's latches through mode 3.
  `KaniMode3Latches` states what Kani's `netlist_mode3_latches_*` prove of a
  dot (both sides' latches name one sprite, `latch_related`), and
  `held_edge` that at the netlist's edge `line_latches` holds the tile and
  attributes of that sprite (`Held`), the CPU off OAM and no DMA. It also
  states the claims of the first dot (`KaniMode3LatchesStart`) and of the
  store at the scan's end (`KaniStartHoldsIds`). These are transcriptions of
  the harnesses by hand.
- `Ceres/Bisim/NetLatches.lean`, `Ceres/Bisim/CerLatches.lean` and
  `Ceres/Bisim/StartLatches.lean`: the two sides of the latches over a dot.
  The netlist's latches follow its line's two edges (`net_dot_latches`, on
  the edges the fed dot feeds the pipeline, `fed_chain`); ceres's follow its
  state machine's step (`cer_dot_latches`, its first dot's
  `cer_start_latches`, past the line `cer_drawn_latches`); and the scan's
  end leaves the netlist's even latches on the last Y (`scan_end_latches`).
- `Ceres/Bisim/LineDotDma.lean`: the line's dot beside the DMA's run. With
  the DMA off the scan's and the store's edges are the plain ones
  (`net_edge_dma_off`, `store_edge_dma_off`); with it, the scan's
  flip-flops are still the plain edge's (`net_edge_dma_scan`), and the
  store is carried on the netlist's ghost of the X the scan latched, from
  Kani's `netlist_store_edge_dma` (`store_line_edge_dma`).
- `Ceres/Bisim/Ghosts.lean`: the netlist's ghost of the X the scan's reads
  latched and ceres's, which Kani's claims beside a DMA compare
  (`ghosts_window_agree`, `ghosts_lead_in_agree`, `ghosts_tail_agree`):
  `ghosts_alike_iff`, alike entry by entry on the sprites read
  (`GhostsAlike`).
- `Ceres/Bisim/ScanGhostsDma.lean`: the scan beside the DMA with the
  store and both ghosts, a dot at a time (`scan_ghost_steps_dma`). Both
  sides' store edges run one track (`gEdge`: the scan's flip-flops, OAM's
  odd latches, the ghost; the claims' slots' X do not reach it), on which
  the three ghost claims are stated (`ghosts_window`, `ghosts_lead_in`,
  `ghosts_tail`). The pairs between dots (`GRel`) keep the lead-in's
  start (`GLead`) or a window's anchor (`AnchorG`, `GWin`) with the
  ghosts alike on the sprites read; at the scan's end they are alike on
  all 40 (`GEnd`).
  It ends with the scan on a frozen copy of OAM's X, which the DMA
  writes during the scan (`scan_ghost_steps_dmaX`, `KGX`, `NetFresh`,
  `AgreeAt`).
- `Ceres/Bisim/StartDma.lean`: mode 3's start after the scan beside an
  OAM DMA (`StartMapD`, `mapping-mode3-start-dma`, open until measured):
  the store and ceres's objects joined through the two ghosts, alike on
  all 40 sprites at the scan's end (`gEnd_starting`), not through OAM's X.
- `Ceres/Bisim/Rest.lean`: the netlist's pixel pipeline outside mode 3,
  where it rests rather than following ceres (`background::relation::rest`):
  from a pair related where ceres has drawn the line, mode 3's stop and
  the rise after it leave it at rest (`netlist_rest_end`,
  `netlist_rest_end_window`, `end_edges`); every HBlank or VBlank edge keeps
  it there (`netlist_rest_hblank`, `pipe_idle_dot`); and from the line's end
  each edge of the scan, with the scan's outputs at that edge (which
  `netlist_scan_*_outputs` and `netlist_scan_ended` show the scan gives),
  takes it through an exact shape to `before_start` at `h = 162`, the
  pipeline mode 3's first dot starts from (`netlist_rest_scan`,
  `pipe_scan_dot`, a dot at a time beside `netScan`).
- `Ceres/Bisim/LineRest.lean`: the scan and the pipeline together, as the
  chip wires them (render takes the scan's outputs after each edge):
  Kani proves the scan's flip-flops edge by edge (`netlist_scan_flags`,
  `flags_at`), so from the scan's states the pipeline fed the scan's
  outputs is the pipeline fed `scan_inputs` (`line_scan_dot`); after the
  scan, ended, the scan stays ended through mode 3 and HBlank and feeds the
  pipeline nothing (`netlist_scan_ended`: `scan_block_dot`,
  `line_idle_dot`). `StepsInto.beside` (`Feedback.lean`) puts such a
  netlist-only block beside mode 3's.
- `Ceres/Bisim/Store.lean`: the sprite store's X in the scan: as the scan
  saves a sprite, the store latches the X OAM's odd latches hold (they
  follow the even ones, the Y's); Kani proves the store edge by edge
  (`netlist_store_edge`, `store_at`: each slot holds the X OAM gave for
  its sprite; `netlist_store_start`) and that the pipeline keeps its shapes
  and the X in the scan (`netlist_rest_scan_xs`), so that the netlist's dot
  with the store (`lineStore`) carries the three on (`line_store_dot`).
- `Ceres/Bisim/Iterate.lean`: `Steps.iterate`, a block that steps one input
  at a time steps over a list of them (the scan over a line's windows; in
  the outline, mode 3's pipeline over an M-cycle's dots).
- `Ceres/Bisim/Close.lean`: `Steps.close`, a block closed with a driver that
  gives its input from its own state and takes its output back (the CPU and
  the blocks on its bus, the loop cut at the CPU's state).
- `Ceres/Bisim/Feedback.lean`: `Steps.feedback`, a block whose output comes from
  its state alone (a Moore output) fed to a block before it, which feeds it
  back (the PPU's VRAM and OAM locks for the memory, whose bytes the PPU's
  dots then read); `Steps.phases`, a block in phases, each proved to step
  into one of them (the PPU's line: scan, mode 3, HBlank, VBlank);
  `StepsInto.embed`, a phase's block run on the parts of the line's state
  it holds, and `StepsInto.embedRel`, the same with the line's state after
  ceres's dot only related to the block's (the real PPU's dot against
  mode 3's loop), and the dots ceres's side leaves out as a known
  difference.
- `Ceres/Bisim/Mode3.lean`: mode 3, a dot at a time
  (`ceres-core/src/ppu/display/background/relation`): Kani's dot harnesses
  together (`KaniMode3Dot`) give `mode3_dot_steps`, the dot as a block, the
  netlist's two edges against ceres's dot, from related states into related
  ones or the line's end (ceres drawn, the netlist's mode 3 stopped at the
  dot's second edge); `netlist_mode3_start` (`KaniMode3Start`) gives
  `mode3_start_steps`, the loop's first dot as a block (the same netlist
  dot against ceres's first, `cerStart`), from the scan's end as
  `start_before` has it (`Starting`) into related states, mode 3 going on in
  the netlist. The harnesses are split by ceres's sleep and the window;
  `netlist_mode3_dot_split` checks that together they take every related
  pair and every input the guard lets through. The block's known difference
  is the guard (quiet inputs, WX held, the lead-in matched) failing on the
  pair: the framework's known differences read both sides' states and
  inputs. Through every dot the netlist's mode 3 latch (XYMU) is still set
  past the first edge (`mode3_dot`), so OAM stays mode 3's there.
- `Ceres/Bisim/Mode3Fed.lean`: mode 3 as the line runs it, the pipeline's
  edges fed by the scan's, ended (`netFed`), as in HBlank and the scan, and
  ceres's dot related by the mixer's SCX alone (`FedRel`):
  `mode3_fed_steps` and `mode3_start_fed_steps`, from Kani's harnesses,
  which take any edges the guard lets through.
- `Ceres/Bisim/LineDot.lean`: towards one netlist dot for the whole line,
  the scan phase's (`lineStore`): an ended scan's edge takes no Y (CENO
  low, its comparator saves nothing: `scan_edge_y_free`), so outside the
  scan the Y the line's OAM latches give it is any. From an ended scan the
  line's dot is HBlank's (`lineStore_idle`: the idle scan feeding the
  pipeline, `lineIdle`; the slots kept, the store's X kept), and mode 3's
  fed dot is that too (`fed_idle`). The netlist's line (`NetLine`: the
  scan's side, the pipeline, OAM's odd latches, the line, and OAM's X and
  Y, from which the scan reads its Ys, `ysOf`) and its
  dot (`lineDot`: `lineStore`'s, `lineDot_store`, with whether mode 3's
  stop rose at its second edge, the mode 3 latch still set past the first)
  are, in mode 3, the fed dot's (`lineDot_fed`), and end mode 3 where it
  stops (`fed_latch`: the latch is set past the drawn line's dot's first
  edge, Kani's `end_agrees`); HBlank's stop pulses for a sprite at X 167,
  the latch fallen, end nothing. The pipeline's stop check always decides
  (`stop_mode3_ok`), so the line's dot goes through where `lineStore` does
  (`lineDot_of_store`), and ends nothing in HBlank (`lineDot_hblank`: the
  latch low past the first edge) or in the scan (`lineDot_scan`: the pixel
  counter cleared).
- `Ceres/Bisim/Length.lean`: the line's length through mode 3
  (`relation::length`): Kani's length harnesses together (`KaniLength`)
  give that the loop's first dot leaves the line within its budget
  (`within_budget`), that each dot from a related pair keeps it there (a
  restart of the lead-in more where the dot restarted it), and that a
  related pair within the budget has its line at most 387 dots long and 8
  a restart (`budget_bounds`). With at most seven restarts
  (`lead-in-restarts-few`) the line is short of mode 3's longest, 443 dots
  (`budget_cfl`, `longest_line`), and a dot of the loop keeps the line
  within its budget, a restart more at most (`dot_budget`). The same harnesses
  check that a related pair's netlist has not stopped mode 3 (`KaniRuns`,
  `related_stop`).
- `Ceres/Bisim/Glue.lean`: the PPU's dot against the mode 3 loop's
  (`ceres-core/src/ppu/display/glue`): Kani's glue harnesses together
  (`KaniGlue`) give the dot's three parts, as `run_display` runs them,
  from any DMG's PPU in the loop: the first unit up to the state machine
  and the dot's rest leave the loop and the registers it reads as they
  were, and the state machine's step leaves what the loop's dot leaves,
  with the PPU's reads (the line's end with what `mode3_done` adds); a WY
  match in a unit is the known difference. The harnesses take the PPU's
  memories at power-on and mode 3's hooks stubbed
  (`glue-memories-through-hooks`, `glue-stubs-cover-hooks`); it is what
  `Sketch/DmgMode3.lean`'s `Mode3InLine` takes of ceres's dot. The
  glue's frames (`frame_ok`, `in_frame`, `off_at`) also hold ceres's OAM
  locks and the row its search accessed as its state and the search's index
  have them (`oam_locks_at`), so every glue claim proves them kept.
- `Ceres/Bisim/GlueEq.lean`: the glue's comparisons (`same`, `same_registers`,
  and the derived `PartialEq`s under them, arrays and enums included) hold
  only of equal values, so what Kani's claims compare is equality.
- `Ceres/Bisim/GlueDot.lean`: `KaniGlue`'s parts put together into the PPU's
  dot, `run_display` twice (`ppuDot`): each part holds only where it leaves
  the next part's start, so from a dot's start (`unit_start_from`) the dot
  either matches WY (`WyMatched`, the known difference) or leaves the loop
  the PPU holds as `loop_dot` leaves it, on the reads the PPU made
  (`DotReads`), with the registers the loop reads as they were (`ppu_dot`).
  This is ceres's side of `Mode3InLine`'s `hC` and `hCs`. Each part does so
  beside any OAM DMA the PPU sees, which it leaves as it was (the state
  machine's step one not from VRAM): the dot of `putDma c d`, what the PPU
  saw put back after it, does the same (`ppu_dot_beside`), and `ppu_dot` is
  that dot with the PPU's own DMA, none in the loop's frame
  (`in_frame_idle`).
- `Ceres/Bisim/GlueNext.lean`: one dot after another. The dot leaves the PPU
  as the next dot takes it but for the loop's place in the line
  (`dot_done`, which Kani checks of the dot's rest); mode 3's relation
  holds the loop between two of its dots (`related_between`), so wherever
  the loop after the dot is related to the netlist's pipeline, the line not
  drawn and short of mode 3's longest (`LONGEST_LINE`), the next dot
  starts again from `unit_start_from` (`dot_chains`). The line within its
  budget, the lead-in restarted at most seven times, is short of it
  (`next_within`, on `Length.lean`). Once the loop has drawn the line, the
  PPU's dot (`HBlankStart`'s, `drawn_dot`, on Kani's `KaniDrawn`) leaves
  HBlank's next dot as the HBlank glue takes it (`hblank_at`), or, on the
  last visible line, VBlank's (`vblank_at`); it starts from what a dot
  leaves with no blank pixel nor window tile in flight (`drawn_from_of`),
  which mode 3's relation holds of a drawn line (`KaniDrawnRests`,
  `drawn_flags`, in `GlueLine.lean`). The mode 3 glue follows the LCD
  timing's clock (`clock_at`) for it. Both beside a DMA as well
  (`drawn_dot_beside`).
- `Ceres/Bisim/GlueLine.lean`: ceres's line in mode 3 (`CerLine`: the PPU,
  the loop the relation relates as a ghost, the lead-in's restarts), and
  its dot (`cerLineDot`: the PPU's, the mixer's SCX the dot input's, the
  CPU's other register writes left out). From the scan's end
  (`CerStartInv`) and between two dots of mode 3 (`CerInv`, the loop related
  to the netlist's pipeline), the line's dot gives what the loop's dot
  gives and leaves the line as the next dot takes it, or is left out
  (`CerK`: WY matched, or an eighth restart of the lead-in):
  `cer_line_start` and `cer_line_dot`, ceres's side of `Mode3InLine`'s
  `hCs` and `hC` (`Sketch/DmgLineInst.lean` wires them in). The line's
  dot beside a DMA (`cerLineDotD`, `cerInD`, `CerKD`) does the same
  (`cer_line_start_beside`, `cer_line_dot_beside`); `cerLineDot` is it
  with the PPU's own DMA.
- `Ceres/Bisim/ScanGlue.lean`: the PPU's dot in the OAM scan against the
  scan's model (`ceres-core/src/ppu/display/glue/scan.rs`): Kani's
  `glue_scan_*` harnesses together (`KaniScanGlue`) give that, from a dot's
  start in the scan (the model at its half dot, the search's index, sleep,
  count, latch and sorted list as the model's, the LCD timing's clock at
  the half dot: `scan_at`), the PPU's dot is the model's, on the Y the
  PPU's search reads (`ScanDots.lean`'s `cerScan`: `model_dot_scan`), and
  leaves the next dot's start (`scan_dot`, `scan_next`), from the first
  read to the last but one. The scan's end (`KaniScanTail`, `tail_dot`):
  its last read and the tail's four dots lead to mode 3's start, where
  ceres's line is as mode 3's first dot takes it (`mode3_start_inv`,
  `CerStartInv`). Beside an OAM DMA the PPU sees, the same dots, each
  part seeing it and putting back what the PPU held (`scan_dot_at_dma`,
  `tail_dot_at_dma`). What the line holds ready for mode 3 the scan keeps
  (`line_ready`); the scan's first two dots are HBlank's glue's. At each
  dot that reads, the model reads OAM's Y of the search's sprite as OAM held
  it at the dot's start (`glue_scan_model_reads`, `KaniModelReads`), and
  the X with it, which ceres's ghost of the latched X takes, so the ghost
  is OAM's X for each sprite read (`GhostOam`, from
  `glue_scan_ghost_starts` at `-3`; `StartMap` takes it).
- `Ceres/Bisim/DmaSeen.lean`: the OAM DMA as the PPU sees it, a get and a
  put of its bus's fields (`seenDma`, `putDma`), and the claims' `same_dma`
  as equality.
- `Ceres/Bisim/HBlankGlue.lean`: the PPU from mode 3's end to the scan's
  first read (`ceres-core/src/ppu/display/glue/hblank.rs`): Kani's
  `glue_hblank_*` harnesses together (`KaniHBlank`) give that, from a dot's
  start there (`hblank_at`: HBlank's states, the line's end and the next
  line's start, the LCD timing's clock where the next run and its sleep put
  it), the dot leaves the next such start or, from the search's first
  wait, the scan's first read with the model at its start (`hblank_dot`);
  and the same beside any OAM DMA the PPU sees (`hblank_beside`).
  The dot ending mode 3 leaves `hblank_at`, or on line 143 `vblank_at`
  (`GlueNext.lean`'s `drawn_dot`), so ceres's side runs from mode 3's end
  to the scan (through VBlank after line 143), the scan into mode 3, and
  mode 3 to its end. Lines with WX 166 are left out, and so is an OAM DMA
  in the glue's states (`frame_ok`): the dots beside one put it in.
- `Ceres/Bisim/VBlankGlue.lean`: the PPU from the last visible line's end
  to line 0's start (`ceres-core/src/ppu/display/glue/vblank.rs`): Kani's
  `glue_vblank_*`, `glue_line153_*` and `glue_frame_end` together
  (`KaniVBlank`) give that, from a dot's start there (`vblank_at`: line
  143's end as HBlank's glue has it, VBlank's and line 153's states, the
  clock around the line's end), the dot leaves the next such start or,
  from `FrameEnd`'s run, line 0's start as HBlank's glue has it
  (`vblank_dot`), the line stepped at `896`; and the same beside any OAM
  DMA the PPU sees (`vblank_beside`).
- `Ceres/Bisim/Sm83.lean`: the SM83, an M-cycle at a time
  (`doc/sm83-driver.md`): ceres's `exec` and `begin` against the core's
  M-cycle, on Kani's `netlist_sm83_*` (`KaniInstruction`,
  `ceres-core/src/sm83/claim.rs`). Ceres's CPU between M-cycles is where the
  instruction began and what its M-cycles gave since, its next access found by
  running `exec` on those (`cerCpu`); `cpu_steps`, through every
  instruction but STOP and the opcodes that are none, HALT, the wake from it
  and interrupts' entries. It is not in the whole DMG's
  theorem yet.
- `Ceres/Bisim/LcdGlue.lean`: the LCD turned off, both sides' halves.
  Ceres's (`ceres-core/src/ppu/display/glue/lcd.rs`, Kani's
  `glue_lcd_off`, `KaniLcdOff`): from the frame the glue takes, the CPU's
  LCDC write clearing bit 7 leaves the PPU at `LcdOn` (`off_at`), OAM as
  it was (`lcd_off_write`). The netlist's
  (`ceres-core/src/ppu/display/background/relation/rest.rs`, Kani's
  `netlist_rest_reset`, `KaniOff`): from the pipeline out of mode 3 in the
  scan's, HBlank's, VBlank's or the reset's shape, the line's dot under the
  reset leaves the scan reset and the pipeline as the reset holds it
  (`off_dot_rest`). Where the line's relation holds ceres's PPU, it is in
  the glue's frame, the LCD on (`frame_lcd_off_from`, `in_frame_lcd`).
  Turning it on (`glue_lcd_on`, `KaniLcdOn`): the write and the dot after it
  leave line 0's first dot's start (`lcd_on_dot`), whose states then sleep to
  mode 3's loop, a dot each (`glue_first_*`, `KaniFirst`, `first_dot_step`);
  no other phase's glue takes those dots (`glue_first_excludes`,
  `first_excl`). Mode 3's loop's first dot on line 0 (dot 84) is the mode 3
  glue's first dot's start (`glue_first_enters`, `KaniFirstEnter`,
  `first_enter`): the glue's clock checks take the line's clock
  (`line_clock`, `lineClock`), which line 0's clock leads by two half dots up
  to its line end's resync (`clock_lead`, `leadOf`, while the PPU's line
  clock is not valid), and its first dot also from line 0's last lock
  (`starts_loop`, `glue_machine_first_line_*`).
- `Ceres/Bisim/FirstLine.lean`: the netlist's line 0 after the LCD is turned
  on, edge by edge (Kani's `netlist_first_line_edge`, `KaniFirstEdge`,
  `first_line_edge`): from the reset's shapes at `h = 0`, its scan does not
  scan, mode 3 rises at `158` and the pipeline is as `before_start` has it
  at `166`, four half dots after a visible line's.
- `Ceres/Bisim/Line.lean`: a line's start, the OAM scan before mode 3. The
  scan is the proved one (`scan_agrees`), and mode 3's start a hypothesis
  (`hStart`: from the scan's end, ceres's first ten sprites in the
  netlist's slots, mode 3's states are related; Kani's
  `netlist_mode3_start` for the pipeline): `scan_then_mode3`; with
  `hStart` landing in `Starting`, `scan_into_mode3` runs the scan and then
  mode 3's first dot into related states. The outline's `chip_agrees` does
  not route a line's dots between the two blocks yet: its `hM3` still
  stands for the scan's dots too.
- `Ceres/Axioms.lean`: the build fails if a theorem comes to rest on more
  than Lean's own axioms (`sorry`, or the compiler's through
  `native_decide`). Since 2026-12-17 `verify/knowledge/knowledge.sh check`
  checks every declaration of `Ceres` and `Sketch` (`lean-axioms-off`), so
  a new theorem needs no pin here or in `Sketch/Axioms.lean`.

## The chip in outline

`Sketch/` is the whole chip's proof in outline, kept apart from `Ceres/`
(it is not a default target): how the blocks would compose, with each
block's claim as a hypothesis rather than a proof. Its first files take the
blocks abstractly; from `DmgLine.lean` on, the PPU's line is the real
one, ceres's PPU and the netlist's transcriptions, on Kani's claims.

- `Sketch/Chip.lean`: mode 3's dots wired in front of the M-cycle blocks, the
  CPU closed around both (`Steps.close`), and `chip_agrees`: the two closed
  machines agree from every related pair of states, until a run leaves the
  blocks' scope. Its hypotheses are what is open: mode 3's step (`hM3`, Kani's
  within its scope), the M-cycle blocks' (`hPer`, `blocks_steps` once it is
  plugged in), how an M-cycle's access looks to mode 3 dot by dot (`hDots`), and
  the SM83's two (`hOut`, `hNext`).
- `Sketch/Instance.lean`: the outline's M-cycle blocks are the real ones.
  `hPer_real` is `hPer` for `netBlocks` and `ceresBlocks`, from
  `blocks_steps` and Kani's five claims, with mode 3's flags put into the
  real input's `mode3End` (`endOf`). It shows what the outline still takes
  for granted of the clock: an M-cycle has four dots, a dot is the edges
  `2d` and `2d + 1` and mode 3 ends at the second (the real input names a
  half dot, and an end at an even one is a known difference there), and
  mode 3 ends at most once in an M-cycle (the real input holds one).
- `Sketch/Dmg.lean`: the whole DMG, speculatively: the CPU closed around
  every block its bus or the LCD reaches (the PPU's line a dot at a time in
  phases, around the memory and its locks; the M-cycle blocks; HRAM's side,
  the joypad and serial port, the APU), proved from one hypothesis a block,
  `dmg_agrees`. Its known differences are named (`dmgK`, `busK`), made of
  the blocks' alone (`dmgK_none`: where no block's hold, the whole's do
  not): a claim for some `K` would hold of any two machines, `K` excusing
  every step. Its closing section lists each hypothesis with what stands
  for it today: a proof to plug in, Kani's not yet translated, or nothing.
- `Sketch/DmgReal.lean`: `dmg_agrees_real`, the same with the real M-cycle
  blocks (`hPer_real`), on Kani's five claims.
- `Sketch/DmgMode3.lean`: `dmg_agrees_mode3`, the same with the line's
  mode 3 phases taken from Kani's harnesses (`start_phase`, mode 3's
  first dot, on `mode3_start_steps`; `mode3_phase`, on `mode3_dot_steps`;
  both through `StepsInto.embedRelOut`, which tells the line's states
  whether the dot ended mode 3: a related pair's netlist runs,
  `KaniRuns`): what stands for them is how the line holds mode 3's
  blocks (`Mode3InLine`: the netlist's dot is the pipeline's on its
  state taken apart and put back; ceres's dot, the real PPU's, leaves a
  state related to the loop's after its dot (`after`), equal but for the
  WY unit's counters, as Kani's `ppu::display::glue` checks, and the
  line's last dot goes straight into HBlank's relation; a WY match in
  mode 3 is left out), that related dot inputs make the same mode 3
  input, that the line's end is in HBlank's relation, and that its known
  difference takes mode 3's.
- `Sketch/DmgMode3Ceres.lean`: ceres's side of `Mode3InLine`'s `hC` and
  `hCs` for any line whose state holds ceres's line in mode 3 and whose dot
  is `cerLineDot` there (`CerMode3`): `hC_ceres` and `hCs_ceres`, from
  `Ceres/Bisim/GlueLine.lean`'s `cer_line_dot` and `cer_line_start`, the
  state after a dot as `afterC` has it and the dots left out the guard's
  (`DotK`) and the line's (`CerK`).
- `Sketch/DmgScan.lean`: `dmg_agrees_scan`, the same with the scan's phase
  too (`scan_phase`, on `scan_dot_steps`, the netlist's pipeline stepping
  beside the scan on `pipe_scan_dot`): what stands for it is how the line
  holds the scan's blocks and the pipeline (`ScanInLine`: for the line
  being scanned, its state taken apart and put back; the pipeline fed the
  scan's outputs as `scan_inputs` has them) and, at the scan's end, the
  store's mapping onto mode 3's start (`hEnd`, which is given the
  pipeline as `before_start` has it). The line's dot input gives the scan
  the Ys of the line's copy of OAM (`oamY`, `hIn`), so the scan's relation
  is the pinned one (`ScanRelY`) and the scan has no known difference.
- `Sketch/DmgHBlank.lean`: `dmg_agrees_hblank`, the same with HBlank's
  phase too (`hblank_phase`, the pipeline from mode 3's stop at rest, on
  `pipe_hblank_dot`): what stands for it is how the line holds the
  pipeline, the scan beside it, and the rest in HBlank (`HBlankInLine`:
  the rest of the line's dot left open, as ceres's HBlank), and the line's
  end into the scan's start (`hEnd`). With these files the netlist's line
  steps both its scan and its pipeline in the scan, mode 3 and HBlank.
- `Sketch/DmgVBlank.lean`: VBlank's phase (`vblank_phase`, from line 143's
  mode 3 end to line 153's end, the pipeline at rest beside the scan,
  ended, which LY keeps from starting on VBlank's lines), and
  `phases_with_vblank`, the line's phases with it: what stands for it is
  how the line holds the pipeline, the scan and the rest in VBlank
  (`VBlankInLine`), and the line's end into VBlank's next line or line 0's
  scan (`hEnd`).
- `Sketch/DmgLine.lean`: the netlist's side of how the line holds each
  phase's blocks, on `NetLine`: the views each phase takes it apart with
  and puts it back by, the rest of the line after its dot (`lineRest`, by
  choice of what `lineDot` leaves), and each phase's dot as the line's
  (`scan_dot_line`, `mode3_start_line`, `mode3_dot_line`,
  `hblank_dot_line`).
- `Sketch/DmgLineCeres.lean`: ceres's side of the line: its state between
  two dots (`CerFull`: the PPU, mode 3's loop and restarts, the scan's
  model, the line's half dot) and its dot (`cerFullDot`), which takes its
  phase from that state (the scan by the half dot, mode 3 by the PPU's
  state, else HBlank), and mode 3's part of it as `CerMode3` has it
  (`cerMode3`).
- `Sketch/DmgLineInst.lean`: the line, the netlist's against ceres's:
  the relation by phase (`RL`: the scan's, mode 3's and HBlank's, with
  ceres's PPU at the glue's states, its clock a half dot behind the
  netlist's, its line and the whole of OAM the netlist's line's, `OamCopy`;
  VBlank's from line 143's mode 3 end to line 153's end; none with the
  LCD off, which `DmgLcd.lean` adds, or on line 0 after the LCD is turned
  on), the known differences (`KDot`: mode 3's; ceres's model reads the
  Y the line's OAM holds, `cer_model_reads` on Kani's
  `glue_scan_model_reads`, `scan_model_eq`), and the four phases'
  structures built on them (`scanInLine`, `mode3InLine`, `hblankInLine`,
  `vblankInLine`). `line_phases` puts them together: the line's `hPhase`
  for the whole frame, from the Kani claims and one measured claim taken
  as it is, the store's mapping onto mode 3's loop at its start
  (`StartMap`, `mapping-mode3-start`); `dmg_agrees_line` is `dmg_agrees`
  on those two lines, `hPhase` discharged.
- `Sketch/DmgClaims.lean`: the line's Kani claims together (`LineKani`),
  one field a claim; the blocks' extend them (`BlocksKani`, in
  `DmgDmaWired.lean`) and so do the CPU's and the bus side's (`KaniClaims`, in
  `DmgCpu.lean`), so the top theorem takes its 51 claims as `kc : KaniClaims`.
  A theorem from here up that takes five or more of the line's claims takes
  `LineKani` (`kc`) and names each claim it uses (`kc.mode3Start`); one taking
  fewer takes them one by one. The claims outside the bundles stay apart: the
  latch layer's (`KaniMode3Latches` and the like), which the top theorem does
  not take, and the scan's beside a DMA, one by one below `KaniDmaScan`. So
  do the measured mappings and the typed assumptions (`StartMap`,
  `FirstStartMap`, `hKeepsVram`), each a hypothesis of its own, so a
  theorem's open assumptions show in its statement.
- `Sketch/DmgLcd.lean`: the line with the LCD's switch, a bit of each
  dot's input on both sides (`mapping-lcd-switch-dot`). The netlist's line
  holds whether its LCD is on (`NetLcdLine`), its plain dot (`netLcdDotP`)
  the line's or, the bit clear, the dot under the reset (`offDot`); ceres's is
  the line's, or the CPU's LCDC write, or nothing while the LCD is off (`cerLcdDot`).
  The LCD off's relation (`RLcd .off`: the netlist's scan's side as line 0
  starts, its pipeline as the reset holds it, LY 0, the line held at
  `h = 1`; ceres's PPU at `LcdOn`, the line drawn the netlist's; OAM's X
  and Y as in the scan), and the known differences (`KLcdP`: the line's, the
  LCD turned off in mode 3, `lcd-off-in-mode3`). Line 0 after the LCD is
  turned on (`RLcd .first`: the netlist's line from `h = 1`, its reset a
  dot behind ceres's write, beside ceres's line 0 states) to its dot 83;
  from there mode 3's start, the line's own (`RL .start` at `h = 167`:
  ceres's loop from line 0's last lock, the line 91 dots long, its two dots
  more counted as a restart of the lead-in; the start's mapping
  `FirstStartMap`, `mapping-first-line-start`, measured as
  `mapping-mode3-start` is). `lcd_phases` is the line's `hPhase` with the
  switch: `line_phases` with the LCD on, the LCD turned off from the scan,
  HBlank, VBlank and line 0 and held off, and turned on into line 0 and its
  mode 3; `dmg_agrees_lcd` is `dmg_agrees` on those lines.
- `Sketch/DmgLatched.lean`: the LCD's dot with OAM's latches as the
  netlist settles them after each edge (`netLcdDot`, on `lineDotDL`), the
  dot the layers above step with. It is the plain dot but for the latches,
  the store's odd ones, the index lines and the CPU's read, which the
  line's relation reads only at the scan's first dot (`rl_latchesIdx`,
  `rl_scan_first`). `lcd_phases_latched` steps the LCD's phases with it
  from `lcd_phases_first`'s steps of the plain dot: the scan dot by dot
  (`latched_first`, `latched_mid`, `latched_tail`), line 0's first line
  (`latched_first_line`) and the rest, the scan ended (`latched_transfer`).
  Its known differences (`KLcd`) add the CPU on OAM at the scan's last
  dots (`ScanTailCpu`, `cpu-read-as-scan-stops`). Past the scan the plain
  dot's step is the latched one's (`latched_of_plain`).
- `Sketch/DmgStartLatches.lean` and `Sketch/DmgMode3Latches.lean`: OAM's
  latches alike on both sides, towards retiring
  `scan-latches-equal-at-start`. `start_latches`: at mode 3's start the
  store holds ceres's objects and both sides' latches the same Y and X.
  `latched3_start`, `latched3_step` and `latched3_end`: mode 3's first dot
  sets the invariant up (`Latched3`: the netlist's latches the bytes of the
  sprite it took last, ceres's of the one it read last or is fetching), each
  later dot keeps it, and the dot ending mode 3 leaves the netlist's holding
  ceres's (`LatchedH`). The CPU is off OAM's page and no DMA runs.
- `Sketch/DmgLatchLayer.lean`: the latches beside the line's relation
  (`LatchOk`, by phase). `latch_scan`, `latch_start`, `latch_mode3` and
  `latch_rest` take the phases a dot at a time (in HBlank and VBlank neither
  side's latches take anything), and `latch_step` composes them: a quiet dot
  (`Quiet`: neither CPU address on OAM's page, no DMA ceres's PPU sees)
  keeps the invariant into whatever phase it reaches. HBlank and VBlank ask
  less of the CPU (`NoRead`: no edge opens the latches, so writes pass), and
  `latch_rest_read` takes a dot on which it reads OAM there, ceres's latches
  already holding the word.
- `Sketch/DmgLatchLcd.lean`: `latch_lcd`, the same with the LCD's switch
  (`LatchLcd`): both sides' latches stay alike while the LCD is off, when it
  is turned on or off, and on line 0 up to mode 3's start, where the scan
  does not run. It does not cover the LCD turned off part way through the
  scan, or in mode 3. Nothing above uses it yet (`doc/what-remains.md`).
- `Sketch/DmgLatchDma.lean`: what the scan beside an OAM DMA needs of the
  latches it starts from (`LatchedEq`: both stages of each side's, equal to
  ceres's). `latch_rest_level`: an HBlank or VBlank dot with the CPU off
  OAM's page at its second edge brings the netlist's second latches level.
  `latch_rest_dma`: with the CPU off OAM's page, those dots beside a DMA
  keep the latches as they are on both sides. `gscan_of_line`
  (`Sketch/DmgScanDma.lean`): from the line's relation at the scan's first
  dot with `LatchedEq`, the pair is related as the scan beside a DMA
  relates it (`GRel`, the store and both ghosts). `gscan_dot`: every dot of
  the scan, from `-7` to `161`, keeps that relation beside a DMA (past the
  last edge `GEnd`), with the CPU off OAM's page, but where the dot does not
  fit it for any Ys it can be taken with (`KScan`: the DMA's run changing
  where the scan does not take it, or, without a DMA, the netlist's OAM Y not
  the window's). With the DMA running the Ys are free, so its writes to OAM's
  Ys are no difference. `gscan_end`: at the scan's end
  the two are related as mode 3's start takes them (`RL .start`), by the
  assumption `mapping-mode3-start-dma`. `gscan_step` puts a dot and the end
  together on the relation `GScan` (the DMA scan's on some copy of OAM's X,
  `GRelX`), which the DMA's writes keep (`gscan_set`).
- `DmgScanPin.lean`: a DMA starting mid-scan. `GScan` keeps what each read
  latched, which the pinned relation of a plain scan cannot give back after
  the fact, so a plain scan carries `GPin` beside it: `GPin.of_line` from the
  line's first dot with OAM's latches alike, `gpin_step` through each dot (no
  known difference, the CPU off OAM) into mode 3's start, and `GPin.gscan`
  into the DMA's relation at any dot.
- `DmgLatchRun.lean`: the latches' invariant along a run of quiet dots
  (`latch_run_step`), and from it a visible line's start in the DMA scan's
  relation (`latch_line_start`); HBlank's and VBlank's dots beside a DMA
  keep it too (`latch_dma_dot`, `latch_line_start_dma`).
- `DmgScanLcd.lean`: the scan's dots with a DMA starting and stopping
  anywhere, from `DScan` (`GScan` and no CPU read of OAM waiting):
  `dscan_dma_dot` with the DMA on, `dscan_dot` with it off, entered from a
  line's start with the latches alike (`DScan.of_line`). `dscan_m_dot` is the
  dot at the M-cycle's input, which `DmgMcycle.lean` takes beside the line's
  phases: its relation is `LineRel` (a phase, or `DScanL`), and a dot is a
  known difference (`KDDot`) only where neither way holds. The scan's way
  assumes `mapping-mode3-start-dma` inside the difference, so the theorem
  without it says what it said before; its Kani claims are `KaniDmaScan`.
- The netlist's sprite
  indices stay OAM's through any dot (`Ceres/Bisim/IndexLines.lean`).
- `Sketch/DmgOam.lean`: the CPU's OAM writes in the line, the locks
  compared there (`mapping-oam-write`): the write is part of the dot that
  starts at the netlist's E, on both sides. Ceres's is its own, at the
  dot's start (`cerWDot`); the netlist's lands where OAM is free
  (`oamFree`: the scan's BESU and render's XYMU low) as E, F or G ends,
  E and F the dot's edges (`lineFrees`, `netFrees`), G the next dot's
  first, where XYMU falls if the dot ends mode 3, and is taken at the
  dot's start (`netWDot`). `oam_phases` is the line's `hPhase` with the
  writes, on `lcd_phases_latched` (and `lcd_phases`, the plain dot's,
  whose free bits the latched dot keeps past the scan,
  `plain_of_latched`): where writes land (the LCD off, line 0 before
  its OAM lock, HBlank, VBlank) ceres's lock is off (`hblank_unlocked`,
  `vblank_unlocked`, `off_unlocked`, `first_unlocked`, from the locks as
  the state has them, `frame_locks`, `write_lock`) and OAM is free as the
  dot's first edge ends (`idle_first_free`, `first_first_free`), and the
  same byte set on both sides keeps the relation (`plain_step`:
  `oamCopy_write`, `rlcd_write` on Kani's `glue_oam_write_keeps_*`); in mode
  3, ceres's lock on (`mode3_locked`), the netlist's OAM held as E, F and
  G end (`mode3_frees`, on `step_agrees`'s mode 3 latch past the first
  edge), both lose it (`held_step`). The writes it leaves out (`WriteK`):
  the scan's (`scan_write_state`: the OAM bug and the moment between the
  scan and mode 3), ceres's glitches (`CerOdd`), mode 3's last dot, line 0
  from its OAM lock, and the LCD's line's known differences on the
  written pair. `dmg_agrees_oam` is `dmg_agrees` on those lines. The netlist's line
  holds all of OAM (`NetLine`'s `oamT`, `oamA` beside `oamX`, `oamY`,
  which its dots leave), which a write sets byte by byte (`netOamByte`,
  `oamCopy_iff`); the CPU's reads are next, and the OAM DMA is
  `DmgDma.lean`'s.
- `Sketch/DmgDma.lean`: the line beside an OAM DMA (`netDDot`, `cerDDot`;
  ceres's dot in a visible line's scan is the scan's model's beside it,
  `cerScanBeside`, as `cerFullDot` takes it there, `rl_noscan` elsewhere).
  The dot with the DMA on is the plain one (`netLcdDotP`): OAM's latches
  beside a running DMA are not settled yet.
  In HBlank, VBlank, mode 3 and with the LCD off, where no dot of the
  line reads OAM, the PPU's dot beside any DMA it sees leaves the line's
  relation (`hb_beside`, on `hblank_beside`, whose phase is HBlank's with
  ceres's dot `cerBeside`, `hblankBeside`; `vb_beside`, on
  `vblank_beside`; `m3_beside` and `start_beside`, mode 3's phases with
  ceres's dot `cerM3Beside`, `mode3InLineD`, on `GlueLine.lean`'s
  `cer_line_dot_beside`), and the byte the DMA writes, ceres's own write
  (`dma_write_eq`), keeps it on both sides (`dma_write_rel`,
  `rl_hblank_set`, `rl_mode3_set`: none of the glue there reads a byte of
  OAM, `setOam_*`): `dma_dot`. Elsewhere a DMA is a known difference
  (`KDma`): in a visible line's scan, which looks at it, and line 0's
  after the LCD is turned on; in mode 3 beside a DMA from VRAM, whose
  fetches write OAM (`KDotD`); at line 153's end; beside a CPU's write to
  OAM or the LCD's switch. The netlist's dot with the DMA on runs the
  DMA's run, OAM's latches settled after each edge (`netDDotR`,
  `netLcdDotR`, on `lineDotDL`): outside the scan it is the plain one but
  for the latches, which the line's relation does not read there
  (`run_transfer_latched`, on `LineDotDma.lean`'s `lineDotD_run_idle` and
  `DmgLatched.lean`'s `lineDotDL_idle`), so `dma_dot_run` follows
  `dma_dot`. The line's bus carries no byte of the DMA's source yet, and
  nothing is claimed of what the latches hold. The
  M-cycle (`DmgMcycle.lean`'s `netM`, `DmaStep`) takes both, the plain
  dot where the netlist's DMA is off but ceres's PPU sees one.
- `Sketch/DmgScanDma.lean`: the scan beside an OAM DMA, on the line. So
  far ceres's ghost step in the claims as the glue's
  (`ghost_dot_eq_read`); ceres's scan dot beside a DMA `d`
  (`cerScanBeside`), its plain dot with the DMA the PPU holds
  (`cerScanBeside_seen`), and its model's read beside `d` the claims'
  (`cer_model_reads_dma`, from `model_reads_oam`).
- `Sketch/DmgMcycle.lean`: the line over whole M-cycles (`netM`, `cerM`):
  four dots from E, the CPU's OAM write in the first, the LCD's switch in
  the last, an OAM DMA beside any of them. `m_steps`: the relation holds,
  with the LCD on, the M-cycle's start at `h = 1` (mod 8) (`Aligned`), so
  the OAM write is at E and the known differences (`KM`) leave out
  `WriteK`'s clauses on the write's address and dot (`WriteM`). On
  `iterate_at`, `Steps.iterate` with the relations by the step's place.
  The next file adds the CPU's OAM reads.
- `Sketch/DmgOamRead.lean`: the CPU's OAM read in the line's M-cycle
  (`mapping-oam-read`): ceres's at the first dot's start (`cerRead`), the
  netlist's OAM's byte where OAM is free as both of the second dot's edges
  end, FF otherwise (`netRead`). `read_agrees` takes the phases as the
  writes do: HBlank and VBlank (OAM free two dots on, `idle_read_frees`;
  ceres's locks off, `hblank_open`, `vblank_open`), the LCD off, line 0
  before its OAM lock (`first_frees`), mode 3 (the dot short of its last
  keeps the pair in mode 3's relation, `mode3_stay`, and OAM is held as the
  next dot's first edge ends, `mode3_first_held`; ceres's write lock on),
  the whole of OAM held alike (`rlcd_copy`). Where the read gets through,
  ceres's latches take its word, which keeps the line related (`rlcd_read`,
  `cer_read_rel`), and the M-cycle runs from there; the netlist's line takes
  the read strobe in the dots from E and G (`readBus`). The reads it leaves out
  (`ReadK`): the writes' (`WriteM`: the OAM bug, the scan, mode 3's last
  dot, where the netlist takes render's latched byte, line 0 from its OAM
  lock), a DMA that starts or ends between E and G, and the unusable area's
  (FEA0 to FEFF) with ceres's locks off, where ceres's DMG reads 00 and the
  netlist FF (`unusable-area-reads`). `mr_steps` is
  `m_steps` with the read; `s_steps` is it with the registers the CPU's
  next access writes (`Ahead`: LCDC's bit 7 and the mixer's SCX, in the
  last dot; SCY, the palettes and LCDC's pixel bits after the M-cycle,
  `DmgRegs.lean`; with the LCD off, LCDC's other bits, WY and WX too, before
  its dots, so the write turning the LCD on carries them into its first dot,
  `DmgRegsOff.lean`) and the mixer's SCX a register beside the line.
- `Sketch/DmgVram.lean`, `DmgVramSet.lean`, `DmgVramWrite.lean`,
  `DmgVramScan.lean`, `DmgVramStart.lean`, `DmgVramM3.lean`, `DmgVramAcc.lean`: the CPU's VRAM
  reads and writes in the
  line (`mapping-vram-access`, measured: a write lands if mode 3's latch is
  low as E, F or G ends, a read takes VRAM's byte if it is low as H ends; ceres
  reads and writes at the M-cycle's start under its locks, `vram_lock`). VRAM
  is a page of the netlist's line (`NetLine.vram`) and `VramCopy` ties it to
  ceres's. The write is a state change on both sides before the M-cycle (the
  line's edges read no VRAM), so the relation survives it (`rm_sv`, `sv_*`);
  the open-lock phases agree (`vram_read_agrees`, `vram_write_agrees`: LCD off,
  line 0 before its OAM lock, HBlank, VBlank), the scan's (ceres's read lock
  from sprite 38's step against mode 3's latch from the edge 154, at the
  M-cycle's E: `scan_vram_locks`, `scan_dot_mode3`), and mode 3's too
  (`vram_read_m3`, `vram_write_m3`: ceres's locks on, the latch set through H,
  which `step_agrees` asserts of the dot's second edge, `mode3_dot`,
  `mode3_held_both`), with the scan's last E (161) beside them (`HeldV`:
  `Sketch/DmgVramStart.lean`, the latch through mode 3's first dot from
  `start_agrees`, `start_held_both`, `scan_last_held`). `sv_steps` wraps
  `s_steps` with them (`netSV`, `cerSV`, `KeepsVram`, the assumption
  `ppu-keeps-vram`); left out (`AccK0`, ceres's part `CerKV`): mode 3's last
  dot, line 0 from its mode 3 step, an OAM DMA in the M-cycle.
- `Sketch/DmgNotK.lean`: where the line is *no* known difference: HBlank,
  VBlank and the LCD off, with no OAM write and no DMA (`rest_not_kddot`,
  `rest_not_cerKV`). A known difference that holds everywhere leaves every
  proof standing and the theorem empty, so a new one gets a lemma here.
- `Sketch/DmgDmaVram.lean`: the OAM DMA's byte from VRAM. The line's access
  carries the DMA's source where it is VRAM's (8000 to 9FFF), and the line
  puts in its own VRAM's byte there as the M-cycle starts (`dmaVramN`;
  ceres's through its translated `Vram::read`, `dmaVramC`), in place of the
  memory's. Where `VramCopy` holds the two are alike (`dma_vram_byte` in
  `Ceres/Bisim/Vram.lean`, `mapping-dma-vram-byte`, measured on the netlist:
  the DMA's address alone is on VRAM's lines, in mode 3 too), so `svd_steps`
  is `sv_steps` on the access with the byte put in (`netSVD`, `cerSVD`).
- `Sketch/DmgFree.lean`: what render takes besides the scan (LCDC, LY, hclk,
  mode 1, the CPU's bus) at each edge, from the line's state, the access and
  what the next one writes (`freeAt`), on the measured timing of
  `Ceres/Bisim/RenderIn.lean`. The access is then a function of the
  line's state (`netSVF`, `svf_steps`). `freeEdge_quiet` (`DmgCpu.lean`): they
  meet mode 3's guard on these inputs, but where the CPU writes WX.
- `Sketch/DmgMixer.lean`: ceres's line takes the mixer's SCX after an M-cycle
  outside mode 3 (`cerMixer`), as `write_scx` does; nothing the line's
  relation reads there reads it (`rm_mixer`).
- `Sketch/DmgScx.lean`: mode 3's guards let an ordinary dot through. SCX's
  latch changes by the strobe alone (`edge_scx`) and the line's M-cycle leaves
  it at the register (`netSVF_ready`); the dots' inputs fit (`ready_fits`,
  `going_fits`); a dot that fits is a known difference only by the lead-in,
  the restarts or WY (`mode3_not_kdot`, `start_not_kdot`).
- `Sketch/DmgBlocks.lean`: `dmg_agrees_parts`, the whole DMG on the line's
  M-cycle, with any memory before the line, any M-cycle blocks and any
  block after it, the CPU's access any type that names each block's part
  alike on both sides. The CPU is closed around them by `Steps.closeAhead`
  (`Ceres/Bisim/Close.lean`): what its next access writes of LCDC's bit 7
  and SCX is found by a probe, the M-cycle stepped with nothing to come. Its
  closing section says what the parts leave between them: the line's inputs
  from the access, the line timing held twice, and the DMA as the PPU sees
  it.
- `Sketch/DmgDmaWired.lean`: `dmg_agrees_blocks`, `dmg_agrees_parts` with the
  real M-cycle blocks, the OAM DMA's M-cycle first: its write reaches the
  memory, which reads the source's byte, and the line has the DMA's run and
  write from there (`dmaDots_rel`); the slot after the line is empty
  (`noSide`).
- `Sketch/DmgCpu.lean`: `dmg_agrees_cpu`, `dmg_agrees_blocks` with the SM83 as
  the CPU (`cpu_driver`): its access the M-cycle on an input of zeros, its
  input the byte the block of its access answers (`hRead`) and IF as H ends
  and as the M-cycle ends, which the IF block gives out; its known
  differences `KCpu`, on either M-cycle (`KCpuIn`). `dmg_agrees_cpu_map` splits
  the CPU's access among the blocks by the address map (`memory.region.region`,
  held to both machines: `doc/address-map.md`) and takes the byte read from
  the block the map names, by the boot ROM's mapping the bus side gives out
  (`readOfN`, `readOfC`, alike by `read_alike`): OAM's page from the
  line (`lineReadOf`, `lineRead`), VRAM's page too; LCDC, SCX,
  WY and WX from the line's registers (`lineRegN`, `lineRegC`, alike by
  `lineReg_alike`); the APU's read is a hypothesis. The CPU's writes to OAM (below FEA0) and VRAM reach the line
  from the access alone (`oamWriteOf`, `vramWriteOf`). The bus side is in
  the memory's place (`busMemN`, `busMemC`, `bus_mem_steps`): it takes the
  CPU's access and the DMA's read of the board, whose answer is the byte
  the DMA copies from the cartridge or work RAM (`boardByte`); from VRAM
  the line takes it. Its known difference is a CPU access of the board
  beside the DMA's read (`busMemK`). `doc/memory-block.md` tells how.
- `Sketch/Axioms.lean`: the outline rests on its hypotheses and Lean's own
  axioms, with no `sorry` (the pins from before 2026-12-17; the knowledge
  check now covers every declaration).

`lake build Sketch` builds it.

## The timer without Kani (a pilot)

`Pilot/` proves `KaniTimer` in Lean, to compare with Kani, which takes 2 s
for it (`netlist_timer_bisimulation`). It is not a default target, and not
under `Ceres/Axioms.lean`: its proofs use `bv_decide`, whose certificates
are checked by compiled code (one native axiom per call).

- `Pilot/Timer/Models.lean`: the timer's two sides written by hand in plain
  `BitVec` and `Bool`, the netlist's `NetTimer` and ceres's `Clock` on the
  DMG, and the check's `related`, `known_difference` and `step_agrees`.
- `Pilot/Timer/Step.lean`: the step on the hand models, by `bv_decide`, one
  goal per shape of the access.
- `Pilot/Timer/NetLink.lean`: the hand `Net` is Aeneas's translation of
  `NetTimer`, function by function (`clock_of`, `settle`, `edge_a`,
  `phase`, `read`, `m_cycle`).
- `Pilot/Timer/CeresLink.lean`: the hand `Cer` is the translation of
  `ceres_m_cycle`, on the clocks the step relates (no DIV-reset delay, not
  stopped, no APU delay, a reload countdown of at most 8): `Clock`'s
  functions, `run`'s loop over one T-cycle, the check host's hooks.
- `Pilot/Timer/Kani.lean`: `kani_timer : timer_if.KaniTimer`, from the
  links and the hand step.

`lake build Pilot` builds it, from clean in 113 s at 0.9 GB: 5 s for the
step, 43 s and 65 s for the two links. What the pilot found:

- The step itself is as fast in Lean as in Kani, once the models are
  written for `bv_decide`: every `bif` picks a value, never a whole state
  (a field-by-field `pick` does that). Written the obvious way, the build
  had not finished after an hour: unfolding one of its nine goals alone
  ran past ten minutes.
- The links are what costs, in the writing more than the checking. Each
  needs the translation taken apart by hand: checked arithmetic made
  unconditional (`if` no overflow `then ok … else fail`), comparisons and
  equalities brought to `BitVec` at numeral widths (`U8`, not
  `UScalarTy.U8.numBits`), branches between whole values pushed down to
  the fields, `Result`'s binds and Aeneas's `uncurry` rewritten (neither
  reduces by `rfl`). Aeneas's own simp set rewrites widths in a way that
  once built an ill-typed term, so the links use `simp only` with lists of
  their own.
- Kani needs none of that, and checks the Rust itself rather than a
  translation of it. Lean's proof composes: `KaniTimer` stops being a
  hypothesis of `timer_and_if_agree`.

## Building

With [elan](https://github.com/leanprover/elan) (which installs the Lean of
`lean-toolchain`):

```sh
cd lean
lake exe cache get   # Mathlib's built files, instead of building it
lake build
```

Lake fetches Aeneas's Lean library at the nightly that `lakefile.toml`
names, and downloads its built files when that release has them.

`scripts/` holds two tools on the built proofs:

- `scripts/check.sh FILE...` elaborates files with errors kept short
  (deep terms as `⋯`, proofs elided, five errors): a failed proof on the
  translation prints whole structures otherwise (107 KB for one of
  `settle`'s, 7.3 KB this way). `DEPTH` and `ERRORS` raise the limits.
- `scripts/Uses.lean`, run by `verify/knowledge/knowledge.sh`, writes the
  declarations of `Ceres` and `Sketch`, those the top theorem uses, the
  constants each theorem's statement names, and any axiom a declaration
  rests on beyond Lean's three (five seconds), for the knowledge base
  ([its README](../verify/knowledge/README.md)).

### The language server for Claude Code

`.mcp.json` at the repository's root gives Claude Code the Lean language
server as an MCP server ([lean-lsp-mcp](https://github.com/oOo0oOo/lean-lsp-mcp),
pinned, run by `uvx` in the dev shell): a proof's goal at a line, several
tactics tried at one spot, a file's messages, without rebuilding it. Its
tools that query services outside the machine (LeanSearch, Loogle, Lean
Finder, the premise hammer) are disabled. It reads the built files, so
`lake build` after a translation first. With one file of the proofs open it
takes about 5 GB (two `lean` processes and `lake`), as a Lean build does:
start it before a Kani run, or set Kani's counts lower.

## Translating the Rust

`Ceres/Gen` is generated, and committed: building the proofs needs no Rust
tools. After a change to the `relation` modules, or to what they call
(ceres-core's timer, IF, OAM DMA, bus side, line timing, OAM scan and mode 3
loop, ceres-netlist's transcriptions of them), or to ceres's PPU (its unit,
`ppu::Ppu::run_display`, and all it calls, which the line's glue takes,
its CPU write to OAM, `Ppu::cpu_write_oam_area`, and the DMA's,
`PpuCore::write_oam_by_dma`), or to its CPU (`sm83::claim`, and the `exec` and
`begin` it runs), run

```sh
CHARON=.../charon AENEAS=.../aeneas lean/translate.sh
```

and `lean/translate.sh check` to see that `Ceres/Gen` is the translation
of the sources as they are. It needs [Charon](https://github.com/AeneasVerif/charon)
at commit `5376a9cf` and [Aeneas](https://github.com/AeneasVerif/aeneas) at
`nightly-2026.11.26-69280e0` (the Aeneas whose Lean library the lakefile
requires; `charon-pin` in Aeneas names the Charon commit), each built as
its README says (Charon's `crates/minirust` is a submodule; Aeneas's opam
switch needs `ppx_deriving_hash`). Charon builds ceres-core with its own
nightly Rust, through rustup, in `target/charon`. The translation must
leave nothing as an axiom: the script fails if it does.

The Rust that Aeneas takes is written as ceres-netlist's is (its crate
documentation): booleans combine with `&` and `|`, loops are `while` over
indices, `Option`s are taken apart with `match`; a loop that carries an
`Option` is written out, as Aeneas finds no fixed point for it. Aeneas
prints a bool's `!` as Lean's `¬`, a proposition: Lean takes it back as a
bool under `&&` or `||`, but not alone in a tuple (several fields set in one
branch), so write such a value without `!`. The same goes for a lazy `||`
or `&&` whose last operand is a comparison, kept in a variable: Aeneas
makes it a branch whose last arm is the comparison, a proposition, so
write it with `|` or `&`. Aeneas has no `Option::clone`: a struct with
`Option` fields that the steps copy derives `Copy`, and an array of
`Option`s is written out rather than repeated (`[None; N]`).
A comparison as the last expression of an `if`'s arm, or alone in a
tuple, is a proposition too: mode 3's relation wraps it in `bit`
(`relation::pipeline`), whose argument Lean takes as a bool. Nor does Aeneas
take a `return` inside a loop (mode 3's loop runs while `running`),
`i16::from`, `i32::from` or `i64::from` of a byte (`wide`, `crate::widen`),
`trailing_zeros`, a range's `contains`, `mem::take`, `bool::then_some`,
`Option::map_or` or `copied`, iterators, a slice's `copy_within` or
`fill`, floats (the CGB's colour correction mixes green from a table,
`color_palette`), a let chain, a match on an array's element in place
(copy it out first), or a struct holding a `&mut` whose trait methods
change it (mode 3's hooks own a copy of the fetcher). Nor closures or function
pointers (the OAM bug's read glitches pick theirs by an enum,
`ppu::oam_bug`), `Option::and_then`, `unwrap_or_else`, `filter`, `as_ref`
or `default` (`unwrap_or` goes through), or `NonZero`. A parameter named
`core` clashes with the `core` namespace the generated Lean uses: rename it.
A `match` with dozens of literal arms translates, but `split` on it times
out in the proofs: write the Rust as tests of the bits it decides on.

To move to a newer Aeneas: change the `rev` in `lakefile.toml`, run
`lake update aeneas`, build Charon at that Aeneas's `charon-pin` and the
Aeneas itself, rerun `translate.sh`, and update the versions here and in
`translate.sh`.

## Writing proofs on the translation

What has worked on Aeneas's Lean, and what has not:

- Take the Kani claims as a bundle (`LineKani`, `BlocksKani`, `KaniClaims`
  in `Sketch`) where a theorem takes many, and name each by its field
  (`kc.runs`): positional names drifted (`kR` was `KaniRuns`,
  `KaniDrawnRests` or `KaniRestScan`, by the theorem), and threading them by
  hand cost a change to every caller for each claim added.
- A Kani claim is a `Result Bool` function; take its do-block apart with
  `unbind h [defs]` (`Unbind.lean`): one `simp only` turns each bind into
  `∃ x, g = ok x ∧ …` and the final `ok (... && ...)` into its parts,
  which one `obtain` names, with `rfl` for the equations. It took 22 lines
  of `bind_eq_ok` (`Compose.lean`), a bind at a time, in
  `drawn_dot_beside_at`, and keeps no copy of `h` per step in the goal.
  The generated code binds with `Std.bind`, not `>>=`, so a simp lemma
  meant for its binds is stated on `Std.bind`.
  The older proofs still go a bind at a time, ending with
  `simp only [Result.ok.injEq, Bool.and_eq_true]` and then `tauto`. `spec_ok_exists`
  (`Scan.lean`) turns an Aeneas spec lemma (`IScalar.rem_spec` and the
  like) into a value and its equation.
- Literal arithmetic on scalars: `i32_add_eq`, `i32_sub_eq`, `i32_mul_eq`
  and `i32_add_val` (`ScanDots.lean`, `VBlankGlue.lean`, `Length.lean`)
  give the value; `scalar_tac` and `simp` slow down to time-outs in big
  contexts, so `clear * -` what they do not need first.
- A tuple bind, `let (a, b) ← f x`, leaves `let (a, b) := (a, b); …` once
  `f x` is rewritten, and `split` and `simp` do not see the `if` behind
  it: restate the hypothesis without it (`have h' : (if … then … else …) =
  _ := h`, which holds by definition), or apply a lemma whose unification
  reduces it (`if_false_ok`, `VBlankGlue.lean`).
- Each definition's `match` is its own matcher: derive a field's value
  from the state's case (`cases hs : p.pace.state`, 41 cases, after `clear
  - -`) rather than rewrite one `match` with another's.
- `{ l with blocks := … }` on the line's structures (`NetLine`,
  `NetLcdLine`) can recurse without limit under definitional unfolding
  (`rfl`, `show`, `exact` of a projection): state the projections as
  lemmas, proved by `cases l; simp only [def]`, and rewrite with them
  (`DmgOam.lean`'s `netWrite_blocks`, `netWrite_on`). A record rebuilt
  from its own fields does the same: the kernel recursed too deep on
  `netPut ⟨n.blocks, n.on⟩ w` against `netPut n w` (`DmgDma.lean`), so
  take the record apart first (`obtain ⟨blocks, on⟩ := n`).
- To show that a translated predicate ignores a field, unfold it with
  `simp only` over its definitions (`DmgRegs.lean`'s `blind`): `rfl` does
  not see it, as the monadic binds do not reduce.
- `if_pos` and `if_neg` are deprecated in this Mathlib; `DmgOam.lean`'s
  `ite_t` and `ite_f` rewrite an `if` on a condition that holds or not.
- A structure literal over several lines does not parse in some contexts:
  use an anonymous constructor. `at` and `as` are keywords (Aeneas writes
  `«at»`; name a binder otherwise).
- To use a translated function as a total one in a definition (the state
  after a dot, an address's region), choose its result classically:
  `if h : ∃ r, f x = ok r then h.choose else …` (`lineRest`,
  `DmgCpu.lean`'s `regionOf`), with a lemma that gives the result where the
  function goes through (`lineRest_eq`). Matching on `f x` itself does not
  reduce.
- `bv_tac` closes some `BitVec` goals through compiled code, a native
  axiom that the axiom guards reject: `decide` over `BitVec 8` checks the
  same in the kernel.
- Never state a claim with its known differences as `∃ K`: it holds with
  `K := True`, whatever the machines do. Name each `K` (`dmgK`, `KM`,
  `ReadK`) and say in it what it leaves out.
  Name hypotheses apart rather than shadow them across `subst` and `rfl`
  patterns, which bring a shadowed one back.
