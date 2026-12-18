# The evidence ceres rests on

*Explanation: the three kinds of evidence for what ceres does, what each
settles, and which chips each comes from.*

What ceres does rests on three kinds of evidence, and each settles different
things:

- **The netlist** of the DMG-CPU B ([dmg-schematics], traced from die photos),
  simulated by [dmg-sim] and described by the readable model in `hdl/`. It
  settles the chip's logic: what is connected to what. It does not settle
  timing: its delays are a model fitted to measurements of one chip, so where
  the outcome of a race between two signals is a matter of nanoseconds, its
  answer is a guess. dmg-sim also starts every cell at 0, models OAM and wave
  RAM as plain SRAM, and forces the OAM data lines where two drivers meet (see
  [hdl/README.md](../hdl/README.md#limits)). There is no netlist of the CGB's
  chip.
- **Test ROMs verified on real consoles** (gambatte, gbmicrotest, Mooneye,
  Mealybug Tearoom, AGE, Blargg, SameSuite). They settle what the CPU or the
  screen sees, on the unit the test was made on, at the points the test
  happens to look. Where they leave a CGB timing undecided, ceres picks a
  value that passes them all.
- **Other emulators** (SameBoy, Gambatte). Where they only agree with each other,
  that is a convention, not evidence.

Where they leave something open, the question is in
[hardware-tests.md](hardware-tests.md).

[dmg-schematics]: https://github.com/msinger/dmg-schematics
[dmg-sim]: https://github.com/msinger/dmg-sim

## Which chips the evidence comes from

The DMG had four CPU revisions: DMG-CPU, A, B and C, some of B and C as a
"blob" (the die under epoxy, no package). The [Game Boy hardware database]
shows which boards carried which: of the consoles submitted there, DMG-CPU-01
boards carry the first two, DMG-CPU-03 to -06 mostly B, and of the DMG-CPU-08
boards whose CPU is listed, 7 carry a C (blob) and 1 a B (blob).

- The netlist is a DMG-CPU B.
- gambatte's `dmg08` results and gbmicrotest were checked on a DMG-CPU-08
  board, CPU revision not recorded: probably a C.
- Mealybug Tearoom's screenshots are from a `DMG-blob`: a B or a C; two of
  its ROMs also have a screenshot from a `DMG-CPU B`.

So where the netlist and those tests disagree, a difference between the B and
the C is one explanation that has to be ruled out before calling the netlist
wrong. Each DMG entry of [hardware-tests.md](hardware-tests.md) should be run
on a B and on a C, and the revision printed on the CPU noted.

On the CGB, gambatte's tests were made on a CGB-C (CPU CGB C), Mooneye's `-C`
and AGE's `cgbE` ROMs on a CGB-D or E, and SameBoy's default is a CGB-E. Each
set fixes its own revision only at the points it reads, so each CGB entry
should be run on a C and an E.

[Game Boy hardware database]: https://gbhwdb.gekkio.fi/consoles/dmg/
