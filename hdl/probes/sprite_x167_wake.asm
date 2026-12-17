; SPDX-License-Identifier: MIT
;
; When a sprite at X 167 raises the mode 0 interrupt (the fact
; sprite-at-167-mode-0-pulse), as the CPU sees it: a HALT on each line wakes
; on it. A sprite at X 167 sits on every visible line; SCX is 0 in the first
; frame and one more in each after it, to 7, so that the interrupt falls at
; each dot of an M-cycle; from the ninth frame the sprites are at X 166, where
; mode 3 ends but once, and SCX goes round again. With IME clear the CPU
; wakes to the instruction after the HALT, and reads IF to tell VBlank's wake
; from the others. Run it on both machines in lockstep
; (ceres-core/src/lockstep.rs, verify/lockstep/calibration.tsv):
;
;   make -C hdl build/sprite_x167_wake.gb
;
;   rgbasm -o sprite_x167_wake.o sprite_x167_wake.asm && rgblink -o sprite_x167_wake.gb sprite_x167_wake.o && rgbfix -v -p 0 sprite_x167_wake.gb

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
	ld c, 16                  ; Y: line 0, then every 8 lines
	ld d, 18
.sprites:
	ld a, c
	ld [hl+], a
	ld a, 167
	ld [hl+], a               ; X 167
	xor a
	ld [hl+], a               ; tile 0
	ld [hl+], a               ; attributes 0
	ld a, c
	add 8
	ld c, a
	dec d
	jr nz, .sprites
	xor a
	ldh [$FF43], a            ; SCX 0
	ld e, a                   ; the frames since the LCD came on
	ld a, $08
	ldh [$FF41], a            ; STAT: mode 0's source
	ld a, $03
	ldh [$FFFF], a            ; IE: VBlank and STAT
	xor a
	ldh [$FF0F], a
	ld a, $93
	ldh [$FF40], a            ; the LCD on, sprites on
.wait:
	xor a
	ldh [$FF0F], a
	halt
	nop
	ldh a, [$FF0F]
	rra                       ; VBlank's flag
	jr nc, .wait
	inc e                     ; VBlank: the next frame's SCX
	ld a, e
	and 7
	ldh [$FF43], a
	ld a, e
	cp 8
	jr nz, .wait
	ld hl, $FE01              ; the ninth frame: the sprites to X 166
	ld b, 18
.x166:
	ld a, 166
	ld [hl+], a
	inc l
	inc l
	inc l
	dec b
	jr nz, .x166
	jr .wait
