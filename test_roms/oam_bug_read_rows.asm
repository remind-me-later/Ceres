; SPDX-License-Identifier: MIT
;
; The OAM bug of a CPU read, row by row: OAM holds distinct bytes (byte i
; is i + 1), the CPU reads $FE00
; once, READ_DELAY M-cycles after the LYC interrupt's wake-up on line 39
; (109 + k puts the read in M-cycle k of line 40's mode 2, as the model's
; STAT has it), and then reads all of OAM in VBlank, so the bus traces show
; which bytes the read corrupted.
;
; rgbasm -D READ_DELAY=n builds it for another M-cycle; the default is one
; read near the scan's row 0x80 (sprites 32 and 33), where ceres, like
; SameBoy, copies the row over row 0.
;
;   make oam_bug_read_rows.gb
;   BOOT=tiny hdl/compare-ceres.sh test_roms/oam_bug_read_rows.gb 0.07

INCLUDE "common.inc"

DEF rLYC EQU $FF45
DEF rIF  EQU $FF0F
DEF rIE  EQU $FFFF

IF !DEF(READ_DELAY)
DEF READ_DELAY EQU 109 + 16
ENDC

SECTION "entry", ROM0[$0100]
	nop
	jp main

SECTION "main", ROM0[$0150]
main:
	di
	wait_vblank
	xor a
	ldh [rLCDC], a

	; OAM: byte i is i + 1 (Y from 1: no sprite on the lines read).
	ld hl, $FE00
	ld a, 1
.fill:
	ld [hl+], a
	inc a
	cp 161
	jr nz, .fill

	ld a, 39
	ldh [rLYC], a
	ld a, %01000000         ; the LYC interrupt
	ldh [rSTAT], a
	ld a, %00000010         ; STAT
	ldh [rIE], a
	xor a
	ldh [rIF], a

	ld a, LCDC_ON | LCDC_OBJ | LCDC_BG
	ldh [rLCDC], a

	; Line 0 matches nothing; wait for line 39's match.
	halt
	nop
	REPT READ_DELAY
		nop
	ENDR
	ld a, [$FE00]

	wait_vblank
	ld hl, $FE00
	REPT 160
		ld a, [hl+]
	ENDR
.stop:
	jr .stop
