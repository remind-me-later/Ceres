; SPDX-License-Identifier: MIT
;
; LCDC's objects' enable (bit 1) written in mode 3, against objects at the X
; of background/cosim.rs's objects_enable_written_in_mode3 (step 2 of
; doc/mode3-writes.md), on the whole machine: each line ends mode 3 where
; the write leaves it, which the lockstep run compares
; (ceres-core/src/lockstep.rs).
;
; The visible lines are 18 bands of 8, each with its objects (8 by 8, the
; table below): one, two alike or two adjacent, at X 0 to 24, 80, 159 and
; 160 to 167. A HALT wakes on each line's mode 2 interrupt and a NOP sled
; puts the write an M-cycle later on each line of a band than on the one
; before; a second sled puts LCDC back in HBlank, at the same dot on every
; line. The frames go through each SCX (0 to 7), then the write each way
; (cleared in mode 3, then set), then the band's 8 M-cycles 8 later, 7
; times: 112 frames take the write from before mode 3 (ceres's dot 79 of
; the line) to past its end (dot 299), at each dot of an M-cycle.
;
;   make -C hdl build/obj_en_mode3.gb
;
; Run at 115 frames (the LCD's first and the 112), its lines apart are in
; doc/mode3-writes.md ("Step 2 on the whole machines").

DEF DMAX EQU 70                   ; the two sleds' NOPs, together
DEF FIRST EQU 15                  ; the first sled's NOPs on band line 0, frame 0
DEF FRAMES EQU 112
IF !DEF(START)
DEF START EQU 0                   ; the first frame (rgbasm -D START=n)
ENDC

DEF hFrame EQU $FF80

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
	ld a, $93
	ldh [$FF40], a            ; the LCD on, objects on
.first:
	ldh a, [$FF44]
	cp 144
	jr nz, .first
	jp VBlank

; The objects of each band, X a byte, $FF ending the band.
Objects:
	db 0, $FF
	db 1, $FF
	db 0, 0, $FF
	db 0, 1, $FF
	db 1, 2, $FF
	db 7, $FF
	db 8, $FF
	db 8, 9, $FF
	db 15, 16, $FF
	db 24, $FF
	db 80, $FF
	db 159, $FF
	db 160, $FF
	db 160, 161, $FF
	db 166, $FF
	db 167, $FF
	db 166, 167, $FF
	db 167, 167, $FF

; VBlank: the next frame's SCX, way and delays, then line 0. Through the
; lines: b is LY, c the first sled's entry on a band's line 0, d the value
; put back, e the value written.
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
	ld e, $91                 ; frames 0 to 7 of 16: cleared in mode 3
	bit 3, h
	jr z, .way
	ld e, $93                 ; frames 8 to 15: set
.way:
	ld a, e
	xor 2
	ld d, a
	ldh [$FF40], a            ; the scan's value, as each line starts
	ld a, h
	swap a
	and 7
	add a
	add a
	add a
	add FIRST                 ; band line 0's first sled
	ld l, a
	ld a, $80
	sub l
	ld c, a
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
	ldh [$FF40], a            ; the write, in mode 3
	ld a, LOW($100 - DMAX)
	sub l                     ; the rest of DMAX
	ld l, a
	inc h
	ld a, d
	jp hl

; The second: the rest of DMAX, entered at $1100 + l, then LCDC put back
; and the next line's entry, LY & 7 NOPs more than its band's line 0's.
SECTION "sled2", ROM0[$1100]
	ds 128, $00
	ldh [$FF40], a            ; put back, in HBlank
NextLine:
	inc b
	ld a, b
	cp 144
	jp z, VBlank
	and 7
	ld l, a
	ld a, c
	sub l
	ld l, a
	ld h, HIGH(Sled1)
	xor a
	ldh [$FF0F], a
	ld a, e
	halt
	jp hl
