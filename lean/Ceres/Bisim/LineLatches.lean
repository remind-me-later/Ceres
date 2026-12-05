import Ceres.Bisim.LineDotDma
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# OAM's latches outside the scan

The scan's edge and the store's (`net_edge_dma`, `store_edge_dma`) take
OAM's latches as closed outside the scan: no sprite fetch, no CPU on OAM.
`line_latches` (`objects/relation.rs`) settles them again after each edge
as `oam.vhd` has them, from where they were before it: the sprite fetch's
read of the fetched sprite's tile and attributes (the store's index lines,
`index_lines`), the CPU's reads of FExx, the DMA's byte. The replay of the
line against the chip (`net_line_is_the_chips`) finds them the chip's at
every edge of 592 ROMs but one (a CPU's read of OAM in mode 3).

`lineDotDL` is `lineDotD` with that settling after each edge.
-/

namespace ceres_core.linedot
open ceres_core.rest
open ppu.display.objects.relation
open ceres_netlist.render_edge

/-- OAM as the line holds it. -/
def arraysOf (n : NetLine) : OamArrays := ⟨n.oamY, n.oamX, n.oamT, n.oamA⟩

/-- The netlist's dot beside the DMA's run (`lineDotD`), OAM's latches
settled after each edge outside the scan (`line_latches`, from the latches
before the edge, OAM's bus `i.1` and the CPU's address), the store's index
lines following (`index_lines`). -/
def lineDotDL (n : NetLine) (i : LineIn) (r : Bool) : Result (Bool × NetLine) := do
  let n1 ← net_edge_dma n.side n.h n.line (ysOf n).1 r
  let e1 ← ceres_core.rest.outInputs n1.scan n.h i.2.1.1
  let p1 ← NetPipeline.edge n.pipe e1
  let s1 ← NetPipeline.stop_mode3 p1
  let x1 ← x_of n.oamX n1.scan.index
  let r1 ← store_edge_dma p1.xs n.odd n1 n.h n.line x1 r
  let q1 ← line_latches n1 r1.2 (n.side.latches, n.odd) n.reading { p1 with xs := r1.1 } n.index
    n.h i.2.1.1.addr r i.1.1 (arraysOf n)
  let ix1 ← index_lines n.index { p1 with xs := r1.1 } q1.2.1
  let a ← n.h + 1#i32
  let n2 ← net_edge_dma q1.2.1 a n.line (ysOf n).2 r
  let e2 ← ceres_core.rest.outInputs n2.scan a i.2.1.2
  let p2 ← NetPipeline.edge { p1 with xs := r1.1 } e2
  let s2 ← NetPipeline.stop_mode3 p2
  let x2 ← x_of n.oamX n2.scan.index
  let r2 ← store_edge_dma p2.xs q1.2.2 n2 a n.line x2 r
  let q2 ← line_latches n2 r2.2 (q1.2.1.latches, q1.2.2) q1.1 { p2 with xs := r2.1 } ix1
    a i.2.1.2.addr r i.1.2 (arraysOf n)
  let ix2 ← index_lines ix1 { p2 with xs := r2.1 } q2.2.1
  let b ← n.h + 2#i32
  ok (p1.mode3 && !s1 && s2,
    endLine { n with
      side := q2.2.1
      h := b
      pipe := { p2 with xs := r2.1 }
      odd := q2.2.2
      index := ix2
      reading := q2.1 })

end ceres_core.linedot
