; SPDX-License-Identifier: MIT
;
; The window's enable (LCDC bit 5) and WX written in mode 3, WY matched as the
; frame starts, against the lines where background/cosim.rs's
; window_written_in_mode3 has ceres and the netlist part, and some where it
; does not (doc/mode3-writes.md), on the whole machine: each line ends mode 3
; where the write leaves it, which the lockstep run compares
; (ceres-core/src/lockstep.rs).
;
; The visible lines are 18 bands of 8, each with its registers, its write and
; its objects (the tables below). A HALT wakes on each line's mode 2 interrupt
; and a NOP sled puts the write an M-cycle later on each line of a band than on
; the one before; a second sled ends at the same dot on every line, in HBlank,
; and the next line's registers are set there. The frames go through each SCX
; (0 to 7), then the band's 8 M-cycles 8 later, 4 times: 32 frames take the
; write from before mode 3 on, at each dot of an M-cycle as SCX moves the line.
;
;   make -C hdl build/win_mode3.gb

DEF FIRST EQU 15                  ; the first sled's NOPs on band line 0, frame 0
DEF DMAX EQU FIRST + 32           ; the two sleds' NOPs, together
DEF FRAMES EQU 32
IF !DEF(START)
DEF START EQU 0                   ; the first frame (rgbasm -D START=n)
ENDC

DEF ON EQU $B3                    ; LCDC with the window on, and off
DEF OFF EQU $93

DEF hFrame EQU $FF80
DEF hEntry EQU $FF81              ; the first sled's entry on a band's line 0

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
	ldh [$FF4A], a            ; WY 0
	ld hl, $FE00
	ld b, 160
.clear:
	ld [hl+], a
	dec b
	jr nz, .clear
	ld hl, $FE00
	ld de, Objects
	ld c, 16                  ; Y: band 0's first line
.band:
	ld a, [de]
	inc de
	cp $FF
	jr z, .next
	ld [hl], c                ; Y
	inc l
	ld [hl+], a               ; X
	xor a
	ld [hl+], a               ; tile 0
	ld [hl+], a               ; attributes 0
	jr .band
.next:
	ld a, c
	add 8
	ld c, a
	cp 16 + 8 * 18
	jr nz, .band
	ld a, LOW(START - 1)
	ldh [hFrame], a           ; VBlank makes it frame START
	ld a, $20
	ldh [$FF41], a            ; STAT: mode 2's source
	ld a, $02
	ldh [$FFFF], a            ; IE: STAT
	ld a, OFF
	ldh [$FF40], a            ; the LCD on
.first:
	ldh a, [$FF44]
	cp 144
	jr nz, .first
	jp VBlank

; The objects of each band, X a byte, $FF ending the band.
Objects:
	db 20, $FF
	db 20, $FF
	db $FF
	db 20, $FF
	db 20, $FF
	db 20, $FF
	db $FF
	db 20, $FF
	db 60, 61, $FF
	db 60, 61, $FF
	db 20, $FF
	db 60, 61, $FF
	db $FF
	db 20, $FF
	db 20, $FF
	db 60, 61, $FF
	db 20, $FF
	db 20, $FF

; Each band's WX and LCDC, the register written in mode 3 (its low byte) and
; the byte.
SECTION "bands", ROM0[$0300]
Bands:
	db 7, ON, $40, OFF, 0, 0, 0, 0
	db 0, ON, $40, OFF, 0, 0, 0, 0
	db 0, OFF, $40, ON, 0, 0, 0, 0
	db 0, OFF, $40, ON, 0, 0, 0, 0
	db 0, ON, $4B, 100, 0, 0, 0, 0
	db 6, ON, $4B, 0, 0, 0, 0, 0
	db 6, ON, $4B, 0, 0, 0, 0, 0
	db 7, ON, $4B, 15, 0, 0, 0, 0
	db 40, ON, $4B, 0, 0, 0, 0, 0
	db 15, ON, $4B, 12, 0, 0, 0, 0
	db 0, ON, $4B, 1, 0, 0, 0, 0
	db 8, ON, $4B, 40, 0, 0, 0, 0
	db 0, ON, $40, OFF, 0, 0, 0, 0
	db 40, ON, $4B, 7, 0, 0, 0, 0
	db 7, OFF, $40, ON, 0, 0, 0, 0
	db 0, OFF, $40, ON, 0, 0, 0, 0
	db 100, ON, $4B, 0, 0, 0, 0, 0
	db 12, ON, $4B, 6, 0, 0, 0, 0

SECTION "vblank", ROM0[$0400]
; VBlank: the next frame's SCX and delays, then line 0. Through the lines b is
; LY.
VBlank:
	ldh a, [hFrame]
	inc a
	cp FRAMES
	jr c, .frame
	xor a
.frame:
	ldh [hFrame], a
	ld h, a
	and 7
	ldh [$FF43], a            ; SCX
	ld a, h
	and $18
	add FIRST                 ; band line 0's first sled
	ld l, a
	ld a, $80
	sub l
	ldh [hEntry], a
.line0:
	ldh a, [$FF44]
	and a
	jr nz, .line0             ; LY reads 0 from line 153
	ld b, $FF
	jp NextLine

; The first sled: its NOPs before the write, entered at $1000 + l.
SECTION "sled1", ROM0[$1000]
Sled1:
	ds 128, $00
	ldh [c], a                ; the write, in mode 3
	ld a, LOW($100 - DMAX)
	sub l                     ; the rest of DMAX
	ld l, a
	inc h
	jp hl

; The second: the rest of DMAX, entered at $1100 + l, then the next line's
; registers and its entry, LY & 7 NOPs more than its band's line 0's.
SECTION "sled2", ROM0[$1100]
	ds 128, $00
NextLine:
	inc b
	ld a, b
	cp 144
	jp z, VBlank
	and $F8                   ; the band's 8 bytes
	ld e, a
	ld d, HIGH(Bands)
	ld a, [de]
	ldh [$FF4B], a
	inc e
	ld a, [de]
	ldh [$FF40], a
	inc e
	ld a, [de]
	ld c, a
	inc e
	ld a, b
	and 7
	ld l, a
	ldh a, [hEntry]
	sub l
	ld l, a
	ld h, HIGH(Sled1)
	xor a
	ldh [$FF0F], a
	ld a, [de]
	halt
	jp hl
