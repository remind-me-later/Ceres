; SPDX-License-Identifier: MIT
;
; WY's match made in mode 3, and the window turned on again as the line ends
; (WX 165), on the whole machine: what win_mode3.asm's bands cannot do, as WY
; matches once a frame. Each frame writes one register in mode 3 of line 40,
; with an object at X 20 there, as its row of the table says: the lines where
; background/cosim.rs's window_written_in_mode3 has ceres and the netlist part
; (doc/mode3-writes.md), which the lockstep run compares
; (ceres-core/src/lockstep.rs).
;
;   make -C hdl build/win_match_mode3.gb

DEF LINE EQU 40
DEF ON EQU $B3                    ; LCDC with the window on, and off
DEF OFF EQU $93
DEF hRow EQU $FF80

SECTION "entry", ROM0[$0100]
	nop
	jp main

SECTION "main", ROM0[$0150]
main:
	di
	ld sp, $FFFE
.vblank:
	ldh a, [$FF44]
	cp 144
	jr nz, .vblank
	xor a
	ldh [$FF40], a            ; the LCD off, in VBlank
	ldh [hRow], a
	ld hl, $FE00
	ld b, 160
.clear:
	ld [hl+], a
	dec b
	jr nz, .clear
	ld hl, $FE00
	ld a, LINE + 16
	ld [hl+], a
	ld [hl], 20               ; the object, tile 0
	ld a, $20
	ldh [$FF41], a            ; STAT: mode 2's source
	ld a, $02
	ldh [$FFFF], a            ; IE: STAT
	ld a, OFF
	ldh [$FF40], a            ; the LCD on
; A frame: its registers in VBlank, line 40's LCDC in line 39's HBlank, and the
; write a sled's NOPs after line 40's mode 2 interrupt.
Frame:
	ldh a, [$FF44]
	cp 144
	jr nz, Frame
	ldh a, [hRow]
	ld e, a
	ld d, HIGH(Rows)
	add 8
	cp LOW(Rows.end)
	jr nz, .row
	xor a
.row:
	ldh [hRow], a
	ld a, [de]
	inc e
	ldh [$FF43], a            ; SCX
	ld a, [de]
	inc e
	ldh [$FF4B], a            ; WX
	ld a, [de]
	inc e
	ldh [$FF4A], a            ; WY
	ld a, ON
	ldh [$FF40], a            ; the window on up to line 39
.before:
	ldh a, [$FF44]
	cp LINE - 1
	jr nz, .before
.drawing:
	ldh a, [$FF41]
	and 3
	cp 3
	jr nz, .drawing
.drawn:
	ldh a, [$FF41]
	and 3
	jr nz, .drawn
	ld a, [de]
	inc e
	ldh [$FF40], a
	ld a, [de]
	inc e
	ld c, a                   ; the register written
	ld a, [de]
	inc e
	ld b, a
	ld a, [de]
	ld l, a
	ld h, HIGH(Sled)
	xor a
	ldh [$FF0F], a
	ld a, b
	halt
	jp hl

; SCX, WX, WY, line 40's LCDC, the register written there (its low byte), the
; byte, and the sled's entry.
SECTION "rows", ROM0[$0300]
Rows:
	db 0, 7, 200, ON, $4A, 40, $80 - 20, 0 ; the loop's dot 8
	db 4, 7, 200, ON, $4A, 40, $80 - 21, 0 ; the loop's dot 12
	db 0, 7, 200, ON, $4A, 40, $80 - 21, 0 ; the loop's dot 12
	db 1, 6, 200, ON, $4A, 40, $80 - 20, 0 ; the loop's dot 8
	db 5, 6, 200, ON, $4A, 40, $80 - 21, 0 ; the loop's dot 12
	db 0, 3, 200, ON, $4A, 40, $80 - 19, 0 ; the loop's dot 4
	db 4, 3, 200, ON, $4A, 40, $80 - 20, 0 ; the loop's dot 8
	db 2, 1, 200, ON, $4A, 40, $80 - 19, 0 ; the loop's dot 4
	db 6, 1, 200, ON, $4A, 40, $80 - 20, 0 ; the loop's dot 8
	db 3, 8, 200, ON, $4A, 40, $80 - 21, 0 ; the loop's dot 12
	db 0, 15, 200, ON, $4A, 40, $80 - 22, 0 ; the loop's dot 16
	db 4, 15, 200, ON, $4A, 40, $80 - 23, 0 ; the loop's dot 20
	db 3, 0, 200, ON, $4A, 40, $80 - 19, 0 ; the loop's dot 4
	db 7, 0, 200, ON, $4A, 40, $80 - 20, 0 ; the loop's dot 8
	db 0, 7, 40, OFF, $40, ON, $80 - 20, 0 ; the loop's dot 8
	db 4, 3, 40, OFF, $40, ON, $80 - 20, 0 ; the loop's dot 8
	db 0, 165, 0, OFF, $40, ON, $80 - 62, 0 ; the loop's dot 176
	db 4, 165, 0, OFF, $40, ON, $80 - 64, 0 ; the loop's dot 184
	db 0, 165, 0, OFF, $40, ON, $80 - 61, 0 ; the loop's dot 172
.end:

SECTION "sled", ROM0[$1000]
Sled:
	ds 128, $00
	ldh [c], a
	jp Frame
