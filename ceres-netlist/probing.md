# Probing the transcriptions

*How-to guide: asking a transcription, or ceres beside NetChip, a question
that the replays and the tests do not answer yet.*

The transcriptions and how each is checked are in [README.md](README.md).

A question the replays and the tests do not answer yet can be asked with a
temporary probe, removed before committing:

- What a block does at a phase: trace the ROM with `hdl/trace-blocks.sh`,
  and add an ignored test to `tests/replay.rs` that prints the fields
  wanted (its parsed `ScanLine`, say: the Y, the match, the save strobe,
  the scan's flip-flops) at each phase in the window of interest.
- Where ceres and the netlist part on a run: record the same event on both
  and compare. For the OAM latches at each scan start, ceres pushed its
  latches into a static `Vec` in `add_object_from_index(0)` (ceres-core's
  `ppu/display/objects`), and `NetChip`'s run took its second latches
  (`oam`) just before the scan's `scanning` rose. Over a few hundred ROMs
  `NetChip` takes about 12 minutes on 8 threads.
