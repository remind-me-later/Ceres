import Ceres.Bisim.ScanGhostsDma
import Ceres.Bisim.ScanGlue
import Ceres.Bisim.Mode3
open Aeneas Aeneas.Std Result ceres_core

/-!
# Mode 3's start after the scan beside an OAM DMA

The scan's dots beside a DMA leave the netlist's ghost of the X each read
latched and ceres's alike on all 40 sprites (`ScanGhostsDma.lean`,
`GEnd`). Mode 3's start takes the store and ceres's objects through the
two ghosts, not through OAM's X (`StartMapD`), since beside a DMA a read
may latch an X that is not OAM's.
-/

open ceres_core.ppu.display.objects.relation (CeresSide Line NetSide)
open ceres_core.ppu.display.glue (loop_of)
open ceres_core.ppu.display.glue.scan (mode3_start_at ghost_at)
open ceres_core.mode3 (Starting)
open ceres_core.rest (StoreAtD GhostsAlike)

/-- `StartMap` beside a DMA (`mapping-mode3-start-dma`, not yet measured):
from the scan's end, the pipeline as `before_start` has it, the store's
slots holding the X of the netlist's ghost `gx`, ceres's PPU at mode 3's
start with its own ghost `gc` (`ghost_at`), alike on all 40 sprites, the
pipeline and the loop the PPU holds are where mode 3's first dot takes them
(`Starting`). Without a DMA both ghosts are OAM's X of each sprite read, as
`StartMap` has it. -/
def StartMapD : Prop :=
  ∀ (line : Line) (s : NetSide × I32) (t : CeresSide × I32)
    (p : ceres_netlist.render_edge.NetPipeline) o (gx gc : Std.Array U8 40#usize) (rb : Bool)
    (q : ppu.Ppu) l,
    ceres_core.scan.ScanEndD line s t →
    (∃ q', ppu.display.background.relation.pipeline.before_start p = ok q' ∧
      ceres_netlist.render_edge.NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq p q' = ok true) →
    StoreAtD gx rb s p o → mode3_start_at q t.1 = ok true → loop_of q = ok l →
    ghost_at q t.1 gc = ok true → GhostsAlike gx gc 39 → Starting p l

open ceres_core.rest (NetG CerG GEnd) in
/-- At the scan's end beside a DMA (`GEnd`), ceres's PPU at mode 3's start
with its ghost the one ceres's dots carried, the pipeline and the loop are
where mode 3's first dot takes them. -/
-- @assumes mapping-mode3-start-dma
theorem gEnd_starting (hS : StartMapD) {line : Line} {s : NetG} {t : CerG} {q : ppu.Ppu} {l}
    (he : GEnd line s t) (hm : mode3_start_at q t.1.1 = ok true) (hl : loop_of q = ok l)
    (hg : ghost_at q t.1.1 t.2 = ok true) : Starting s.1.1.2 l := by
  obtain ⟨hend, hal, -, -, ⟨rb, hsa⟩, hbs⟩ := he
  exact hS line s.1.1.1 t.1 s.1.1.2 s.1.2 s.2 t.2 rb q l hend hbs hsa hm hl hg hal
