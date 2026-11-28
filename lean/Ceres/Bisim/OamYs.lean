import Ceres.Gen.Funs
open Aeneas Aeneas.Std

/-!
# The Ys OAM gives the OAM scan

The netlist's line holds a copy of OAM's Ys (`NetLine.oamY`), as it holds
its Xs, and its scan reads them from there (`LineDot.lean`'s `ysOf`); the
scan's block takes the same Ys (`ScanDots.lean`'s `ysAt`, `ScanRelY`).
-/

namespace ceres_core.oam_ys

/-- The sprite whose Y OAM gives the scan's edge `h`: at `-7` the last
line's last, 39 (OAM's address still the scan's index there); else the
scan's index after the edge, `(h + 6) / 4` (window `j` is sprite `j + 1`'s),
up to 39, which the tail's windows are given again and which, past the
scan, stands for OAM's latches as the sprite fetch has them (no relation
reads them there). -/
def spriteOf (h : Int) : Nat := if h + 6 < 0 then 39 else min 39 ((h + 6) / 4).toNat

/-- OAM's Y the scan's edge `h` reads, from a copy of OAM's Ys. -/
def yAt (ys : Std.Array U8 40#usize) (h : Int) : U8 := ys.val[spriteOf h]!

end ceres_core.oam_ys
