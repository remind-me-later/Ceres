; SPDX-License-Identifier: MIT
;
; A CPU read of OAM at the end of the OAM scan, where the scan has stopped
; but its comparator still saves (CENO high, the scan's half dots 153 to
; 161): in the netlist the read loads OAM's latches with the CPU's word, and
; sprite 39's Y compare sees that word's Y rather than sprite 39's. Ceres
; compares sprite 39's own Y (`ScanTailCpu` in lean/Sketch/DmgDma.lean, left
; out under `cpu-does-not-address-oam`).
;
; Sprite 0 is on lines 40 to 47 at X 32 (tile 1, light gray). Sprite 39 is
; off the screen (Y 0) at X 80 (tile 3, black). Every line the CPU reads
; sprite 0's Y (LD A, [$FE00]) in M-cycle READ_BASE + (LY & 7) of the line
; loop, so lines 40 to 47 sweep the read over 8 M-cycles around the scan's
; end. Where the netlist's sprite 39 takes sprite 0's Y, a black sprite
; appears at X 80 on that line; where the read lands while the scan runs,
; nothing changes.
;
; A CPU access to OAM in mode 2 corrupts it (the OAM bug); sprites 1 to 39
; are all alike (Y 0, X 88, tile 3), so a corrupted row of them is the same
; row. Sprite 0 is in row 0, which the reads here, late in the scan, do not
; reach.
;
;   make oam_read_at_scan_end.gb
;   hdl/compare-ceres.sh test_roms/oam_read_at_scan_end.gb 0.06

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

	; OAM: sprite 0, then 39 alike.
	ld hl, $FE00
	ld a, 40 + 16
	ld [hl+], a
	ld a, 32 + 8
	ld [hl+], a
	ld a, 1
	ld [hl+], a
	xor a
	ld [hl+], a
.oam_rest:
	xor a
	ld [hl+], a
	ld a, 80 + 8
	ld [hl+], a
	ld a, 3
	ld [hl+], a
	xor a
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
	tile_solid 1
	tile_solid 2
	tile_solid 3
tiles_end:
