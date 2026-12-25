import Sketch.Chip
import Sketch.DmgNotK
import Sketch.DmgScx
import Sketch.DmgLatchRegs
import Sketch.DmgWy
import Sketch.DmgProbe
import Sketch.DmgStart
import Sketch.DmgHeld
import Sketch.DmgTop
import Sketch.Dmg
import Sketch.DmgReal
import Sketch.DmgMode3
import Sketch.DmgMode3Ceres
import Sketch.DmgScan
import Sketch.DmgHBlank
import Sketch.DmgVBlank
import Sketch.DmgLine
import Sketch.DmgLineCeres
import Sketch.DmgLineInst
import Sketch.DmgLcd
import Sketch.DmgOam
import Sketch.DmgBlocks
import Sketch.DmgDmaWired
import Sketch.DmgCpu
import Sketch.DmgOamRead
import Sketch.DmgLatchLayer
import Sketch.DmgLatchLcd
import Sketch.DmgLatchDma
import Sketch.DmgLatchRun
import Sketch.DmgScanDma
import Sketch.DmgScanPin
import Sketch.DmgScanLcd

/-! The outline's theorems rest on Lean's own axioms and on their
hypotheses (the blocks' claims) only: the build of `Sketch` fails if one
comes to need another (`sorry`). -/

/--
info: 'ceres_core.sketch.chip_agrees' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.chip_agrees

/--
info: 'ceres_core.sketch.dmg.dmg_agrees' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.dmg_agrees

/--
info: 'ceres_core.sketch.dmg.dmg_agrees_real' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.dmg_agrees_real

/--
info: 'ceres_core.sketch.dmg.dmg_agrees_mode3' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.dmg_agrees_mode3

/--
info: 'ceres_core.sketch.dmg.dmg_agrees_scan' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.dmg_agrees_scan

/--
info: 'ceres_core.sketch.dmg.dmg_agrees_hblank' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.dmg_agrees_hblank

/--
info: 'ceres_core.sketch.dmg.hC_ceres' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.hC_ceres

/--
info: 'ceres_core.sketch.dmg.hCs_ceres' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.hCs_ceres

/--
info: 'ceres_core.sketch.dmg.line.lineRest_eq' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.lineRest_eq

/--
info: 'ceres_core.sketch.dmg.line.lineStore_h' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.lineStore_h

/--
info: 'ceres_core.sketch.dmg.line.scan_dot_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.scan_dot_line

/--
info: 'ceres_core.sketch.dmg.line.mode3_start_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.mode3_start_line

/--
info: 'ceres_core.sketch.dmg.line.mode3_dot_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.mode3_dot_line

/--
info: 'ceres_core.sketch.dmg.line.hblank_dot_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.hblank_dot_line

/--
info: 'ceres_core.sketch.dmg.line.idleOf_setIdle' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.idleOf_setIdle

/--
info: 'ceres_core.sketch.dmg.line.nextHOr_eq' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.nextHOr_eq

/--
info: 'ceres_core.sketch.dmg.line.nextHOr_val' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.nextHOr_val

/--
info: 'ceres_core.sketch.dmg.line.loopOr_eq' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.loopOr_eq

/--
info: 'ceres_core.sketch.dmg.line.model_start_eq' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.model_start_eq

/--
info: 'ceres_core.sketch.dmg.line.hblank_not_m3' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.hblank_not_m3

/--
info: 'ceres_core.sketch.dmg.line.cer_hblank' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.cer_hblank

/--
info: 'ceres_core.sketch.dmg.line.ppuDot_unit_start' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.ppuDot_unit_start

/--
info: 'ceres_core.sketch.dmg.line.model_dot_lead' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.model_dot_lead

/--
info: 'ceres_core.sketch.dmg.line.cer_scan_lead' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.cer_scan_lead

/--
info: 'ceres_core.sketch.dmg.line.nextHOr_of' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.nextHOr_of

/--
info: 'ceres_core.sketch.dmg.line.cer_scan_mid' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.cer_scan_mid

/--
info: 'ceres_core.sketch.dmg.line.cer_scan_tail' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.cer_scan_tail

/--
info: 'ceres_core.sketch.dmg.line.scanInLine' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.scanInLine

/--
info: 'ceres_core.sketch.dmg.line.mode3InLine' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.mode3InLine

/--
info: 'ceres_core.sketch.dmg.line.hblankInLine' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.hblankInLine

/--
info: 'ceres_core.sketch.dmg.line.line_phases' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.line_phases

/--
info: 'ceres_core.sketch.dmg.line.scan_yk_reads' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.scan_yk_reads

/--
info: 'ceres_core.sketch.dmg.line.cer_model_reads' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.cer_model_reads

/--
info: 'ceres_core.sketch.dmg.line.scan_model_eq' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.scan_model_eq

/--
info: 'ceres_core.sketch.dmg.line.dmg_agrees_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dmg_agrees_line

/--
info: 'ceres_core.sketch.dmg.vblank_phase' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.vblank_phase

/--
info: 'ceres_core.sketch.dmg.phases_with_vblank' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.phases_with_vblank

/--
info: 'ceres_core.sketch.dmg.line.vblankInLine' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.vblankInLine

/--
info: 'ceres_core.sketch.dmg.line.rl_lcd_on' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rl_lcd_on

/--
info: 'ceres_core.sketch.dmg.line.off_dot_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.off_dot_line

/--
info: 'ceres_core.sketch.dmg.line.lcd_phases' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.lcd_phases

/--
info: 'ceres_core.sketch.dmg.line.dmg_agrees_lcd' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dmg_agrees_lcd

/--
info: 'ceres_core.sketch.dmg.line.first_dot_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.first_dot_line

/--
info: 'ceres_core.sketch.dmg.line.rl_not_first' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rl_not_first

/--
info: 'ceres_core.sketch.dmg.line.start_before_at' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.start_before_at

/--
info: 'ceres_core.sketch.dmg.line.vram_lock_not_first' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.vram_lock_not_first

/--
info: 'ceres_core.sketch.dmg.line.oamCopy_write' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.oamCopy_write

/--
info: 'ceres_core.sketch.dmg.line.read_agrees' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.read_agrees

/--
info: 'ceres_core.sketch.dmg.line.mr_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.mr_steps

/--
info: 'ceres_core.sketch.dmg.line.rlcd_write' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rlcd_write

/--
info: 'ceres_core.sketch.dmg.line.frame_locks' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.frame_locks

/--
info: 'ceres_core.sketch.dmg.line.lineFrees_of_lineDot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.lineFrees_of_lineDot

/--
info: 'ceres_core.sketch.dmg.line.idle_first_free' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.idle_first_free

/--
info: 'ceres_core.sketch.dmg.line.mode3_frees' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.mode3_frees

/--
info: 'ceres_core.sketch.dmg.line.first_first_free' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.first_first_free

/--
info: 'ceres_core.sketch.dmg.line.write_lock' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.write_lock

/--
info: 'ceres_core.sketch.dmg.line.hblank_unlocked' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.hblank_unlocked

/--
info: 'ceres_core.sketch.dmg.line.vblank_unlocked' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.vblank_unlocked

/--
info: 'ceres_core.sketch.dmg.line.off_unlocked' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.off_unlocked

/--
info: 'ceres_core.sketch.dmg.line.first_unlocked' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.first_unlocked

/--
info: 'ceres_core.sketch.dmg.line.mode3_locked' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.mode3_locked

/--
info: 'ceres_core.sketch.dmg.line.scan_write_state' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.scan_write_state

/--
info: 'ceres_core.sketch.dmg.line.plain_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.plain_step

/--
info: 'ceres_core.sketch.dmg.line.held_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.held_step

/--
info: 'ceres_core.sketch.dmg.line.oam_phases' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.oam_phases

/--
info: 'ceres_core.sketch.dmg.line.dmg_agrees_oam' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dmg_agrees_oam

/--
info: 'ceres_core.sketch.dmg.dmgK_none' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.dmgK_none

/--
info: 'ceres_core.sketch.dmg.line.dmg_blocks_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dmg_blocks_steps

/--
info: 'ceres_core.sketch.dmg.line.m_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.m_steps

/--
info: 'ceres_core.sketch.dmg.line.rm_off' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rm_off

/--
info: 'ceres_core.sketch.dmg.line.s_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.s_steps

/--
info: 'ceres_core.sketch.dmg.line.vb_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.vb_beside

/--
info: 'ceres_core.sketch.dmg.line.hb_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.hb_beside

/--
info: 'ceres_core.sketch.dmg.line.dma_write_eq' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dma_write_eq

/--
info: 'ceres_core.sketch.dmg.line.dma_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dma_dot

/--
info: 'ceres_core.sketch.dmg.line.dmg_parts_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dmg_parts_steps

/--
info: 'ceres_core.sketch.dmg.line.dmaDots_rel' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dmaDots_rel

/--
info: 'ceres_core.sketch.dmg.line.cpu_driver' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.cpu_driver

/--
info: 'ceres_core.sketch.dmg.line.probe_ahead_cpu' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.probe_ahead_cpu

/--
info: 'ceres_core.sketch.dmg.line.dmg_agrees_cpu_map' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dmg_agrees_cpu_map

/--
info: 'ceres_core.sketch.dmg.line.bus_mem_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.bus_mem_steps

/--
info: 'ceres_core.sketch.dmg.line.decode_alike' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.decode_alike

/--
info: 'ceres_core.sketch.dmg.line.read_alike' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.read_alike

/--
info: 'ceres_core.sketch.dmg.line.m3_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.m3_beside

/--
info: 'ceres_core.sketch.dmg.line.start_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.start_beside

/--
info: 'ceres_core.sketch.dmg.line.rl_mode3_set' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rl_mode3_set

/--
info: 'ceres_core.sketch.dmg.line.latch_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_step

/--
info: 'ceres_core.sketch.dmg.line.latch_rest_read' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_rest_read

/--
info: 'ceres_core.sketch.dmg.line.latch_lcd' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_lcd

/--
info: 'ceres_core.sketch.dmg.line.latch_rest_level' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_rest_level

/--
info: 'ceres_core.sketch.dmg.line.latch_rest_dma' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_rest_dma

/--
info: 'ceres_core.sketch.dmg.line.gscan_of_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.gscan_of_line

/--
info: 'ceres_core.sketch.dmg.line.gscan_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.gscan_dot

/--
info: 'ceres_core.sketch.dmg.line.gscan_end' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.gscan_end

/--
info: 'ceres_core.sketch.dmg.line.gscan_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.gscan_step

/--
info: 'ceres_core.sketch.dmg.line.GPin.of_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.GPin.of_line

/--
info: 'ceres_core.sketch.dmg.line.gpin_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.gpin_step

/--
info: 'ceres_core.sketch.dmg.line.GPin.gscan' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.GPin.gscan

/--
info: 'ceres_core.sketch.dmg.line.DScan.of_line' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.DScan.of_line

/--
info: 'ceres_core.sketch.dmg.line.dscan_dma_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dscan_dma_dot

/--
info: 'ceres_core.sketch.dmg.line.dscan_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dscan_dot

/--
info: 'ceres_core.sketch.dmg.line.dscan_m_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dscan_m_dot

/--
info: 'ceres_core.sketch.dmg.line.dscan_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dscan_step

/--
info: 'ceres_core.sketch.dmg.line.latch_run_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_run_step

/--
info: 'ceres_core.sketch.dmg.line.latch_line_start' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_line_start

/--
info: 'ceres_core.sketch.dmg.line.lcd_phases_latched_first' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.lcd_phases_latched_first

/--
info: 'ceres_core.sketch.dmg.line.latch_dma_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_dma_dot

/--
info: 'ceres_core.sketch.dmg.line.latch_line_start_dma' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.latch_line_start_dma

/--
info: 'ceres_core.sketch.dmg.line.rest_not_kddot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rest_not_kddot

/--
info: 'ceres_core.sketch.dmg.line.rest_not_cerKV' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rest_not_cerKV

/--
info: 'ceres_core.sketch.dmg.line.rest_not_kObj' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rest_not_kObj

/--
info: 'ceres_core.sketch.dmg.line.rest_not_kWin' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rest_not_kWin

/--
info: 'ceres_core.sketch.dmg.line.land_in' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.land_in

/--
info: 'ceres_core.sketch.dmg.line.seenBy_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.seenBy_dot

/--
info: 'ceres_core.sketch.dmg.line.settled_not_kLand' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.settled_not_kLand

/--
info: 'ceres_core.sketch.dmg.line.edge_latch' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.edge_latch

/--
info: 'ceres_core.sketch.dmg.line.netSVF_ready' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.netSVF_ready

/--
info: 'ceres_core.sketch.dmg.line.going_fits' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.going_fits

/--
info: 'ceres_core.sketch.dmg.line.ready_fits' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.ready_fits

/--
info: 'ceres_core.sketch.dmg.line.mode3_not_kdot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.mode3_not_kdot

/--
info: 'ceres_core.sketch.dmg.line.start_not_kdot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.start_not_kdot

/--
info: 'ceres_core.sketch.dmg.line.loopStep_mixer' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.loopStep_mixer

/--
info: 'ceres_core.sketch.dmg.line.rm_mixer' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.rm_mixer

/--
info: 'ceres_core.sketch.dmg.line.HeldRegs.step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.HeldRegs.step

/--
info: 'ceres_core.sketch.dmg.line.netSVF_wy' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.netSVF_wy

/--
info: 'ceres_core.sketch.dmg.line.bus_ahead' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.bus_ahead

/--
info: 'ceres_core.sketch.dmg.line.start_left' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.start_left

/--
info: 'ceres_core.sketch.dmg.line.dot_left' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.dot_left

/--
info: 'ceres_core.sketch.dmg.line.ksvf_smaller' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.ksvf_smaller

/--
info: 'ceres_core.sketch.dmg.line.LineHeld.step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.LineHeld.step

/--
info: 'ceres_core.sketch.dmg.line.probe_is_next' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.sketch.dmg.line.probe_is_next
