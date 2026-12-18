# Building and running the draft test ROMs

*How-to guide: assembling the draft test ROMs and comparing ceres with the
readable model on them.*

What each ROM tests is in [README.md](README.md).

```bash
make                 # all the ROMs, with rgbasm, rgblink and rgbfix
../hdl/compare-ceres.sh test_roms/win_off_during_tile_fetch.gb 0.12
```

The ROMs clear and load all the VRAM they use, so the fastboot of `hdl/` (the
default of `compare-ceres.sh`) does. The picture of each is steady after the
first frames; `compare-ceres.sh` compares the pictures of ceres and of the
model frame by frame. Mealybug's ROMs, and these, are tests of a picture, not
of a register, so nothing in them reports a result: a test in
`ceres-test-runner/tests` takes the screenshot after a few frames and
compares it (see `mealybug_tests.rs`).
