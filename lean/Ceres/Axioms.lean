import Ceres.Bisim.Lcd
import Ceres.Bisim.BusSide
import Ceres.Bisim.Scan
import Ceres.Bisim.Line
import Ceres.Bisim.Close
import Ceres.Bisim.Feedback
import Ceres.Bisim.Mode3
import Ceres.Bisim.ScanDots
import Ceres.Bisim.Rest
import Ceres.Bisim.LineRest
import Ceres.Bisim.Store
import Ceres.Bisim.GlueLine
import Ceres.Bisim.HBlankGlue
import Ceres.Bisim.VBlankGlue
import Ceres.Bisim.LcdGlue
import Ceres.Bisim.FirstLine
import Ceres.Bisim.Mode3Fed
import Ceres.Bisim.LineDot
import Ceres.Bisim.OamWrite
import Ceres.Bisim.OamRead
import Ceres.Bisim.Sm83
import Ceres.Bisim.Sm83Ahead

/-! The theorems rest on Lean's own axioms only: the build fails if one
comes to need another (`sorry`, or the compiler's, through `native_decide`
or `bv_decide`). Kani's results are the theorems' hypotheses, not axioms. -/

/--
info: 'ceres_core.timer_if.timer_and_if_agree' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.timer_if.timer_and_if_agree

/--
info: 'ceres_core.dma.timer_if_dma_agree' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.dma.timer_if_dma_agree

/--
info: 'ceres_core.bus_side.bus_side_agrees' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.bus_side.bus_side_agrees

/--
info: 'ceres_core.lcd.blocks_agree' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.lcd.blocks_agree

/--
info: 'ceres_core.scan.scan_agrees' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.scan.scan_agrees

/--
info: 'ceres_core.scan.scan_then_mode3' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.scan.scan_then_mode3

/--
info: 'ceres_core.bisim.Steps.close' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.bisim.Steps.close

/--
info: 'ceres_core.bisim.Steps.feedback' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.bisim.Steps.feedback

/--
info: 'ceres_core.bisim.StepsInto.embed' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.bisim.StepsInto.embed

/--
info: 'ceres_core.bisim.StepsInto.embedRel' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.bisim.StepsInto.embedRel

/--
info: 'ceres_core.mode3.mode3_dot_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.mode3_dot_steps

/--
info: 'ceres_core.mode3.mode3_start' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.mode3_start

/--
info: 'ceres_core.mode3.mode3_start_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.mode3_start_steps

/--
info: 'ceres_core.scan.scan_into_mode3' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.scan.scan_into_mode3

/--
info: 'ceres_core.scan.scan_dot_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.scan.scan_dot_steps

/--
info: 'ceres_core.scan.scan_dot_pinned' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.scan.scan_dot_pinned

/--
info: 'ceres_core.scan.scan_starts_pinned' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.scan.scan_starts_pinned

/--
info: 'ceres_core.scan.scan_end_saves' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.scan.scan_end_saves

/--
info: 'ceres_core.rest.end_edges' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.end_edges

/--
info: 'ceres_core.rest.pipe_scan_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.pipe_scan_dot

/--
info: 'ceres_core.rest.pipe_idle_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.pipe_idle_dot

/--
info: 'ceres_core.rest.pipe_hblank_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.pipe_hblank_dot

/--
info: 'ceres_core.rest.line_scan_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.line_scan_dot

/--
info: 'ceres_core.rest.line_idle_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.line_idle_dot

/--
info: 'ceres_core.rest.scan_block_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.scan_block_dot

/--
info: 'ceres_core.rest.store_line_edge' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.store_line_edge

/--
info: 'ceres_core.rest.line_store_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.line_store_dot

/--
info: 'ceres_core.glue.ppu_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.ppu_dot

/--
info: 'ceres_core.glue.dot_chains' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.dot_chains

/--
info: 'ceres_core.mode3.budget_cfl' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.budget_cfl

/--
info: 'ceres_core.glue.next_within' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.next_within

/--
info: 'ceres_core.mode3.dot_budget' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.dot_budget

/--
info: 'ceres_core.glue.drawn_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.drawn_dot

/--
info: 'ceres_core.glue.drawn_from_of' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.drawn_from_of

/--
info: 'ceres_core.glue.cer_line_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.cer_line_dot

/--
info: 'ceres_core.glue.cer_line_start' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.cer_line_start

/--
info: 'ceres_core.glue.scan_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.scan_dot

/--
info: 'ceres_core.glue.scan_next' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.scan_next

/--
info: 'ceres_core.glue.model_dot_scan' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.model_dot_scan

/--
info: 'ceres_core.glue.tail_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.tail_dot

/--
info: 'ceres_core.glue.mode3_start_inv' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.mode3_start_inv

/--
info: 'ceres_core.glue.hblank_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.hblank_dot

/--
info: 'ceres_core.glue.drawn_flags' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.drawn_flags

/--
info: 'ceres_core.mode3.mode3_fed_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.mode3_fed_steps

/--
info: 'ceres_core.mode3.mode3_start_fed_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.mode3_start_fed_steps

/--
info: 'ceres_core.linedot.scan_edge_y_free' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.scan_edge_y_free

/--
info: 'ceres_core.linedot.lineStore_idle' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.lineStore_idle

/--
info: 'ceres_core.linedot.fed_idle' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.fed_idle

/--
info: 'ceres_core.linedot.lineDot_store' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.lineDot_store

/--
info: 'ceres_core.linedot.lineDot_fed' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.lineDot_fed

/--
info: 'ceres_core.mode3.related_mode3' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.related_mode3

/--
info: 'ceres_core.linedot.fed_latch' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.fed_latch

/--
info: 'ceres_core.linedot.matches_loop_spec' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.matches_loop_spec

/--
info: 'ceres_core.linedot.stop_mode3_ok' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.stop_mode3_ok

/--
info: 'ceres_core.linedot.lineDot_of_store' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.lineDot_of_store

/--
info: 'ceres_core.linedot.rest_latch_low' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.rest_latch_low

/--
info: 'ceres_core.linedot.hrest_first_edge' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.hrest_first_edge

/--
info: 'ceres_core.linedot.lineDot_hblank' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.lineDot_hblank

/--
info: 'ceres_core.linedot.pipe_at_px' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.pipe_at_px

/--
info: 'ceres_core.linedot.lineDot_scan' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.lineDot_scan

/--
info: 'ceres_core.linedot.nextLy_val' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.nextLy_val

/--
info: 'ceres_core.linedot.endLine_of_ne' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.linedot.endLine_of_ne

/--
info: 'ceres_core.glue.on_line_eq' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.on_line_eq

/--
info: 'ceres_core.glue.ticked_eq' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.ticked_eq

/--
info: 'ceres_core.mode3.i32_sub_val' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.i32_sub_val

/--
info: 'ceres_core.glue.line_of_mixer' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.line_of_mixer

/--
info: 'ceres_core.glue.first_dot_wait' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.first_dot_wait

/--
info: 'ceres_core.glue.hblank_clock' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.hblank_clock

/--
info: 'ceres_core.glue.line_h' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.line_h

/--
info: 'ceres_core.glue.run_at_le' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.run_at_le

/--
info: 'ceres_core.glue.hblank_facts' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.hblank_facts

/--
info: 'ceres_core.glue.vblank_facts' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.vblank_facts

/--
info: 'ceres_core.glue.vblank_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.vblank_dot

/--
info: 'ceres_core.glue.frame_lcd_off_from' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.frame_lcd_off_from

/--
info: 'ceres_core.glue.in_frame_lcd' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.in_frame_lcd

/--
info: 'ceres_core.glue.lcd_off_write' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.lcd_off_write

/--
info: 'ceres_core.glue.off_dot_rest' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.off_dot_rest

/--
info: 'ceres_core.glue.lcd_on_dot' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.lcd_on_dot

/--
info: 'ceres_core.glue.first_dot_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.first_dot_step

/--
info: 'ceres_core.glue.first_excl' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.first_excl

/--
info: 'ceres_core.glue.scan_glue_state' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.scan_glue_state

/--
info: 'ceres_core.glue.odd_rem' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.odd_rem

/--
info: 'ceres_core.rest.first_line_edge' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.first_line_edge

/--
info: 'ceres_core.glue.first_enter' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.first_enter

/--
info: 'ceres_core.glue.line_clock_val' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.line_clock_val

/--
info: 'ceres_core.glue.lead_valid' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.lead_valid

/--
info: 'ceres_core.glue.tail_at_state' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.tail_at_state

/--
info: 'ceres_core.rest.first_side_ended' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.rest.first_side_ended

/--
info: 'ceres_core.mode3.first_start_budget' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.mode3.first_start_budget

/--
info: 'ceres_core.oam_write.write_plain' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.oam_write.write_plain

/--
info: 'ceres_core.oam_read.read_plain' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.oam_read.read_plain

/--
info: 'ceres_core.oam_write.write_blocked' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.oam_write.write_blocked

/--
info: 'ceres_core.oam_write.oam_byte_set' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.oam_write.oam_byte_set

/--
info: 'ceres_core.oam_write.write_keeps_of' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.oam_write.write_keeps_of

/--
info: 'ceres_core.bisim.Steps.closeAhead' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.bisim.Steps.closeAhead

/--
info: 'ceres_core.glue.vblank_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.vblank_beside

/--
info: 'ceres_core.glue.hblank_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.hblank_beside

/--
info: 'ceres_core.lcd.blocks3_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.lcd.blocks3_steps

/--
info: 'ceres_core.cpu.cpu_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.cpu_steps

/--
info: 'ceres_core.cpu.claim_parts' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.claim_parts

/--
info: 'ceres_core.cpu.going_snoc' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.going_snoc

/--
info: 'ceres_core.cpu.takes_call' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.takes_call

/--
info: 'ceres_core.cpu.entry_full' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.entry_full

/--
info: 'ceres_core.cpu.next_write_from_reads' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.next_write_from_reads

/--
info: 'ceres_core.cpu.halted_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.halted_step

/--
info: 'ceres_core.cpu.wake_step' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.wake_step

/--
info: 'ceres_core.cpu.entry_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.entry_steps

/--
info: 'ceres_core.bisim.Steps.closeAheadD' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.bisim.Steps.closeAheadD

/--
info: 'ceres_core.cpu.cpu_takes' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.cpu.cpu_takes

/--
info: 'ceres_core.glue.ppu_dot_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.ppu_dot_beside

/--
info: 'ceres_core.glue.drawn_dot_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.drawn_dot_beside

/--
info: 'ceres_core.glue.cer_line_dot_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.cer_line_dot_beside

/--
info: 'ceres_core.glue.cer_line_start_beside' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in
#print axioms ceres_core.glue.cer_line_start_beside
