import Sketch.DmgLineInst
import Ceres.Bisim.GlueWy
import Ceres.Bisim.FirstLine
import Ceres.Bisim.OamWrite
import Ceres.Bisim.OamRead
import Ceres.Bisim.ScanDots
open Aeneas Aeneas.Std Result

/-!
# The line's Kani claims, together

Each claim is a `Prop` that a Kani harness proves of the Rust (its harness is
named in the claim's doc comment). The line's theorems take them together as
`LineKani`, one field a claim, so a proof names the claim it uses
(`kc.mode3Start`), whatever the theorem.
The blocks' and the CPU's claims extend it (`BlocksKani` in `DmgDmaWired.lean`,
`KaniClaims` in `DmgProbe.lean`).
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-- The Kani claims the line takes: the scan's, mode 3's, HBlank's and
VBlank's, the glue's, the LCD's switch and line 0's, the CPU's OAM writes and
reads. -/
structure LineKani : Prop where
  scanStep : ceres_core.scan.KaniScanStep
  scanLeadIn : ceres_core.scan.KaniScanLeadIn
  scanTail : ceres_core.scan.KaniScanTail
  restScan : ceres_core.rest.KaniRestScan
  scanFlags : ceres_core.rest.KaniScanFlags
  scanKeepsXs : ceres_core.rest.KaniScanKeepsXs
  storeEdge : ceres_core.rest.KaniStoreEdge
  scanEnded : ceres_core.rest.KaniScanEnded
  restEnd : ceres_core.rest.KaniRestEnd
  restHBlank : ceres_core.rest.KaniRestHBlank
  mode3DotAt : ceres_core.mode3.KaniMode3DotAt
  mode3Start : ceres_core.mode3.KaniMode3Start
  startLoopReady : ceres_core.mode3.KaniStartLoopReady
  startReady : ceres_core.mode3.KaniStartReady
  firstStartReady : ceres_core.mode3.KaniFirstStartReady
  objectsTurned : ceres_core.mode3.KaniObjectsTurned
  wxMoved : ceres_core.mode3.KaniWxMoved
  fetchAborted : ceres_core.mode3.KaniFetchAborted
  runs : ceres_core.mode3.KaniRuns
  glue : KaniGlue
  clearLands : KaniClearLands
  drawn : KaniDrawn
  length : ceres_core.mode3.KaniLength
  firstLength : ceres_core.mode3.KaniFirstLength
  drawnRests : KaniDrawnRests
  hblank : KaniHBlank
  scanGlue : KaniScanGlue
  modelReads : KaniModelReads
  glueScanTail : ceres_core.glue.KaniScanTail
  storeStart : ceres_core.rest.KaniStoreStart
  vblank : KaniVBlank
  off : KaniOff
  lcdOff : KaniLcdOff
  lcdOn : KaniLcdOn
  first : KaniFirst
  firstEdge : ceres_core.rest.KaniFirstEdge
  firstExcl : KaniFirstExcl
  firstEnter : KaniFirstEnter
  wyNext : KaniWyNext
  firstSideEnds : ceres_core.rest.KaniFirstSideEnds
  firstDot : ceres_core.scan.KaniFirstDot

/-- A dot from every related pair, from the harnesses' at each X. -/
theorem LineKani.mode3Dot (k : LineKani) : ceres_core.mode3.Mode3Dot :=
  ceres_core.mode3.mode3_dot_of_at k.mode3DotAt

end ceres_core.sketch.dmg.line
