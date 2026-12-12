import Sketch.DmgVram
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim ceres_core.sketch.dmg.line
namespace ceres_core.sketch.dmg.line
def sv (p : ppu.Ppu) (v : ppu.vram.Vram) : ppu.Ppu := { p with core := { p.core with vram := v } }
example (p v) : line_of (sv p v) = line_of p := rfl
example (p v) : hblank_at (sv p v) = hblank_at p := rfl
example (p v) : ppu.display.glue.vblank.vblank_at (sv p v) = ppu.display.glue.vblank.vblank_at p := rfl
example (p v) : ceres_core.glue.lineClock (sv p v) = ceres_core.glue.lineClock p := rfl
example (p v) : ppu.display.glue.loop_of (sv p v) = ppu.display.glue.loop_of p := rfl
example (p v) : ppu.display.glue.registers (sv p v) = ppu.display.glue.registers p := rfl
example (p v) : ppu.display.glue.first_dot (sv p v) = ppu.display.glue.first_dot p := rfl
example (p v) : ppu.display.glue.dot_done (sv p v) = ppu.display.glue.dot_done p := rfl
example (p v) : ppu.display.glue.scan.frame_ok (sv p v) = ppu.display.glue.scan.frame_ok p := rfl
example (p v) : ppu.display.glue.oam_locks_at (sv p v) = ppu.display.glue.oam_locks_at p := rfl
example (c : CerFull) (v) : ScanPpu {c with ppu := sv c.ppu v} ↔ ScanPpu c := Iff.rfl
example (c : CerFull) (v) : GhostS {c with ppu := sv c.ppu v} ↔ GhostS c := Iff.rfl
example (p v) (n : NetLine) : OamCopy (sv p v) n ↔ OamCopy p n := Iff.rfl
end ceres_core.sketch.dmg.line
