; SPDX-License-Identifier: MIT
;
; A CPU read of OAM at the end of the OAM scan, where the scan has stopped
; but its comparator still saves (CENO high; the netlist's half dots 153 to
; 161, `ScanTailCpu` in lean/Sketch/DmgDma.lean, left out of the proof under
; `cpu-does-not-address-oam`). The pipeline is in mode 3 there already, so
; OAM's mux selects the tile and attributes of the scan's sprite (39), and a
; CPU read opens OAM's latches on them: sprite 39's Y compare sees its tile
; number in place of its Y. Ceres compares sprite 39's Y.
;
; The 40 sprites are alike: Y 0 (off the screen), X 80, tile 60, attributes
; 88 (Y flip, OBP1). The latched word gives the save its Y and X: tile 60,
; taken for a Y, puts a sprite on lines 44 to 51, and the attributes, taken
; for an X, at X 80 (attributes 0 would save it at X 0, off the screen, which
; only shows as a longer mode 3). Every line the CPU reads
; OAM (LD A, [$FE00]) in M-cycle READ_BASE + (LY & 7) of the line loop, so
; lines 40 to 47 sweep the read over 8 M-cycles around the scan's end (mode
; 2 + 16 to + 23, as the model's STAT has it). On the model (the netlist)
; only line 44's read spans the scan's stop with CENO high (hdl/trace-blocks
; shows the comparator's Y going to 3C there), so a black sprite at X 80 on
; line 44 is the netlist's effect; ceres draws none.
;
; A CPU access to OAM in mode 2 corrupts it on ceres (the OAM bug, which the
; netlist does not describe); with every row alike, a corrupted row is the
; same row, so the bug changes nothing here.
;
;   make oam_read_at_scan_end.gb
;   BOOT=tiny hdl/compare-ceres.sh test_roms/oam_read_at_scan_end.gb 0.12

INCLUDE "common.inc"

DEF LCDC_SPRITES EQU LCDC_ON | LCDC_TILE | LCDC_OBJ | LCDC_BG

IF !DEF(READ_BASE)
DEF READ_BASE EQU 16
ENDC
IF !DEF(LCD_SYNC)
DEF LCD_SYNC EQU 108
ENDC

SECTION "entry", ROM0[$0100]
	nop
	jp main

SECTION "main", ROM0[$0150]
main:
	wait_vblank
	xor a
	ldh [rLCDC], a

	ld hl, tiles
	ld de, VRAM_TILES
	ld bc, tiles_end - tiles
	copy_bc
	ld hl, MAP0
	ld bc, $0400
	xor a
	fill_bc

	; OAM: 40 sprites alike.
	ld hl, $FE00
.oam_rest:
	xor a
	ld [hl+], a
	ld a, 80 + 8
	ld [hl+], a
	ld a, 60
	ld [hl+], a
	ld a, 80 + 8            ; attributes (Y flip, OBP1), also an X: 80
	ld [hl+], a
	ld a, l
	cp $A0
	jr nz, .oam_rest

	xor a
	ldh [rSCY], a
	ldh [rSCX], a
	ld a, $E4
	ldh [rBGP], a
	ldh [rOBP0], a
	ldh [rOBP1], a

	ld a, LCDC_SPRITES
	ldh [rLCDC], a
	; Starts the loop LCD_SYNC M-cycles later in the line (114 - 6: the
	; reads 6 M-cycles earlier), measured on the model: line 40's read 4
	; M-cycles before mode 3, line 47's 3 into it.
	REPT LCD_SYNC
		nop
	ENDR
	jp line

; The line loop, 114 M-cycles, in one page so that the jumps into its nop
; sleds need only the low byte.
SECTION "loop", ROM0, ALIGN[8]
DEF cyc = 0
line:
	m_read rLY
	and a, 7                ; e = LY & 7
	ld b, a
	DEF cyc += 3
	m_pad_to READ_BASE - 10
	; e nops, then the read: jump to sled1_end - e.
	ld a, LOW(sled1_end)
	sub a, b
	ld l, a
	ld h, HIGH(sled1_end)
	jp hl
	DEF cyc += 7
sled1:
	REPT 7
		nop
	ENDR
sled1_end:
	; Here in M-cycle READ_BASE - 3 + e; LD A, [nn] reads in its fourth.
	ld a, [$FE00]
	DEF cyc += 4
	; 7 - e nops: jump to sled2_end - 7 + e.
	ld a, LOW(sled2_end) - 7
	add a, b
	ld l, a
	ld h, HIGH(sled2_end)
	jp hl
	DEF cyc += 7
sled2:
	REPT 7
		nop
	ENDR
sled2_end:
	DEF cyc += 7
	m_line_end line

tiles:
	tile_solid 0
	REPT 60
		tile_solid 3
	ENDR
tiles_end:
