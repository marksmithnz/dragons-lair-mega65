; ---------------------------------------------------------------------------
; SD card speed test for Dragon's Lair on the MEGA65 (64tass)
;
;   64tass --cbm-prg -a src/speed.asm -o build/DLSPEED.PRG
;
; Reads the disk image it came on, DLAIR.D81, from the SD card five times, the
; same way as the game reads its clips, and works out how fast that was.
; ---------------------------------------------------------------------------
        .cpu "4510"
CHROUT  = $ffd2
TIMES   = 5
KB      = 800*TIMES             ; a disk image is 800K
GOOD    = 1450                  ; the game never had to wait on a card this fast in tests...
FAIR    = 1200                  ; ...and not often on one like this

        *= $2001
        .word nextl, 10
        .byte $fe,$02           ; BANK
        .text "0:"
        .byte $9e               ; SYS
        .text format("%d", start)
        .byte 0
nextl   .word 0

start   ldx #<hello
        ldy #>hello
        jsr print
        lda #$47                ; MEGA65 registers
        sta $d02f
        lda #$53
        sta $d02f
        sei
        lda $d689
        sta olds
        lda #$04                ; go to the top level of the SD card
        jsr hdos
        tax
        lda #$3c
        jsr hdos
        lda #0
        sta frames
        sta frames+1
        sta count
        sta count+1
        sta dst
        sta dst+1
        lda #$80
        sta dstmb
        lda #TIMES
        sta left
_open   lda #$22                ; close all files
        jsr hdos
        ldy #>fname
        ldx #<fname
        lda #$2e                ; setname
        jsr hdos
        bcc _none
        lda #$34                ; findfile
        jsr hdos
        bcc _none
        lda #$18                ; openfile
        jsr hdos
        bcs _go
_none   cli
        ldx #<nofile
        ldy #>nofile
        jmp print

_go     lda $d7fa               ; start on a fresh screen refresh
-       cmp $d7fa
        beq -
        lda $d7fa
        sta last
_read   lda #$1a                ; readfile
        jsr hdos
        bcc _done
        cpy #2
        bne _done
        lda $d689               ; show the SD card's buffer at $FFD6E00
        ora #$80
        sta $d689
        lda #0                  ; copy it to Attic RAM, as the game does
        sta $d702
        sta $d704
        lda #>list
        sta $d701
        lda #<list
        sta $d705
        lda dst+1
        clc
        adc #2
        sta dst+1
        bcc +
        inc dst+2
        lda dst+2
        and #$0f
        sta dst+2
+       inc count
        bne +
        inc count+1
+       lda $d7fa               ; count the refreshes
        sec
        sbc last
        clc
        adc frames
        sta frames
        bcc +
        inc frames+1
+       lda $d7fa
        sta last
        bra _read
_done   dec left
        bne _open
        lda #$22
        jsr hdos
        lda olds
        sta $d689
        cli
        lda count               ; was it all there?
        cmp #<(KB*2)
        bne _bad
        lda count+1
        cmp #>(KB*2)
        beq +
_bad        ldx #<nofile
        ldy #>nofile
        jmp print
+
; ---- speed = 4096K * refreshes a second / refreshes
        lda #<(KB*50)
        ldx #>(KB*50)
        ldy #(KB*50)>>16
        bit $d06f
        bpl +
        lda #<(KB*60)
        ldx #>(KB*60)
        ldy #(KB*60)>>16
+       sta n
        stx n+1
        sty n+2
        lda #0
        sta kbs
        sta kbs+1
_div    lda n                   ; (only a few thousand times round)
        sec
        sbc frames
        sta n
        lda n+1
        sbc frames+1
        sta n+1
        lda n+2
        sbc #0
        sta n+2
        bcc _out
        inc kbs
        bne _div
        inc kbs+1
        bra _div
_out    lda kbs
        sta kept
        lda kbs+1
        sta kept+1
        ldx #<speed
        ldy #>speed
        jsr print
        jsr number
        ldx #<unit
        ldy #>unit
        jsr print
        lda kept
        cmp #<GOOD
        lda kept+1
        sbc #>GOOD
        bcc +
        ldx #<tgood
        ldy #>tgood
        jmp print
+       lda kept
        cmp #<FAIR
        lda kept+1
        sbc #>FAIR
        bcc +
        ldx #<tfair
        ldy #>tfair
        jmp print
+       ldx #<tslow
        ldy #>tslow

; ---- print the text at X/Y, up to a zero
print   stx _p+1
        sty _p+2
_p      lda $ffff
        beq _x
        jsr CHROUT
        inc _p+1
        bne _p
        inc _p+2
        bra _p
_x      rts

number  ldx #0
        stx lead
_dig    ldy #$30
_sub    lda kbs
        sec
        sbc tenlo,x
        pha
        lda kbs+1
        sbc tenhi,x
        bcc _less
        sta tmp+1
        pla
        sta tmp
        lda tmp
        sta kbs
        lda tmp+1
        sta kbs+1
        iny
        bra _sub
_less   pla
        cpy #$30
        bne +
        cpx #4
        beq +
        lda lead
        beq _next
+       lda #1
        sta lead
        phx
        tya
        jsr CHROUT
        plx
_next   inx
        cpx #5
        bne _dig
        rts

hdos    sta $d640
        clv
        rts

list    .byte $0b,$80,$ff,$81
dstmb   .byte $80,0,0
        .word 512
        .word $6e00
        .byte $0d
dst     .byte 0,0,0
        .byte 0
        .word 0

tenlo   .byte <10000,<1000,100,10,1
tenhi   .byte >10000,>1000,0,0,0
olds    .byte 0
last    .byte 0
lead    .byte 0
left    .byte 0
frames  .word 0
count   .word 0
n       .byte 0,0,0
kbs     .word 0
tmp     .word 0
kept    .word 0
; (lower case here comes out as capitals)
hello   .byte $0d
        .text "dragon's lair sd card test",$0d,"one moment...",$0d,0
speed   .byte $0d
        .text "speed: ",0
unit    .text " kb a second",$0d,$0d,0
tgood   .text "fast enough. enjoy the game!",$0d,0
tfair   .text "just about. the busiest scenes may",$0d,"pause now and then.",$0d,0
tslow   .text "too slow: expect pauses. try a faster",$0d,"card, or smaller clips (see the readme).",$0d,0
nofile  .byte $0d
        .text "dlair.d81 wasn't found on the sd card.",$0d,"copy it to the top level of the sd card.",$0d,0
        .align 256              ; (the system wants file names at the start of a page)
fname   .text "dlair.d81",0
