# Writing a hardware test

*How-to guide: writing a test ROM that settles an open question of
hardware-tests.md on a real Game Boy.*

The questions are in [hardware-tests.md](hardware-tests.md).

Most entries need the same kind of ROM, in the style of gambatte's hwtests:

1. Turn the LCD off, set up STAT/LYC, turn it on (on a CGB, optionally in
   double speed, `KEY1` then `STOP`).
2. Wait a fixed number of cycles from a known event (the LCD turning on, or
   an interrupt), so the read lands on a chosen dot.
3. Read STAT, LY or IF (or let the interrupt fire and record when).
4. Print the value on screen or store it where a flash cart can be dumped.

Then sweep the wait one cycle at a time across the edge in question: the
cycle at which the value changes is the answer. gambatte's ROMs
(`external/test-roms/gambatte`) are good templates: each comes in `_1`/`_2`
pairs one cycle apart. The drafts in [test_roms](../test_roms/README.md)
are a start for some of the DMG's entries.
