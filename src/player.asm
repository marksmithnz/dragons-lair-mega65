; ---------------------------------------------------------------------------
; Dragon's Lair clip player for the MEGA65 (64tass)
;
;   64tass --cbm-prg -a src/player.asm -o build/DLPLAY.PRG
;
; Plays the C?????.DLV files one after another, each followed by its T?????.DLV
; if it has one. Each is streamed from the SD
; card into an 8MB ring in Attic RAM. For each frame the player DMAs the new
; 8x8 tiles and a new tile map into chip RAM, then an interrupt switches the
; screen to the new map. The CPU never touches a pixel.
;
; Keys:  cursor right/left = next/previous clip   down/up = 10 clips
;        SPACE = hide/show the clip number        R = play this clip again
;
; Tile memory is in two halves, used by alternate clips, so starting a clip
; never disturbs the picture still on screen.
;
; Memory:  $2001 code     $3000 packet header   $4000-$797F sound ring
;          $9000 run list $A000/$A800 two screens  $C000 digits
;          $10000-$37FFF  tiles, half 0 (not $1F7C0-$1FFFF: colour RAM's shadow)
;          $38000-$5FFFF  tiles, half 1. The ROM at $20000 is overwritten; a
;                         reset loads it again
;          $8000000-$87FFFFF  stream ring
; ---------------------------------------------------------------------------
        .cpu "4510"

SPF     = 920                   ; sound samples per frame (must match encoder)
SLOTN   = 16                    ; sound ring slots
SND     = $4000
SNDTOP  = SND+SPF*SLOTN
HDR     = $3000
RUNS    = $9000
SCR0    = $a000
SCR1    = $a800
DIGTILE  = $c000
STEPPAL = 31375                 ; 65536*23.976/50.08
STEPNTS = 26264                 ; 65536*23.976/59.83
FREQ    = 9138                  ; 22058 Hz * 2^24 / 40.5MHz

        *= $02
wr      .fill 3                 ; ring write position (23 bits)
rd      .fill 3                 ; ring read position
av      .fill 3                 ; bytes waiting
p       .fill 3                 ; position inside current packet
rp      .fill 2                 ; run list pointer
nr      .fill 2                 ; runs left
t       .fill 2
eof     .fill 1
ready   .fill 1                 ; 1 = a prepared frame waits for the interrupt
newscr  .fill 1                 ; high byte of the prepared screen
newpal  .fill 1                 ; $D070 value for the prepared frame
palnow  .fill 1
acc     .fill 2                 ; frame-rate accumulator
stp     .fill 2
due     .fill 1
playing .fill 1
slot    .fill 1                 ; sound slot to fill next
late    .fill 2                 ; frames that missed their time (for testing)
shown   .fill 2                 ; frames shown (for testing)
loops   .fill 1                 ; clips finished (for testing)
clip    .fill 1                 ; index of the current clip
want    .fill 1                 ; index of the next one
half    .fill 1                 ; 0 or $0a: added to the high byte of tile numbers
info    .fill 1                 ; 1 = show the clip number
key     .fill 1
num     .fill 5                 ; the clip number's digits

        *= $2001
        .word nextl, 10
        .byte $fe,$02           ; BANK
        .text "0:"
        .byte $9e               ; SYS
        .text format("%d", start)
        .byte 0
nextl   .word 0

start   sei
        cld
        lda #0
        tax
        tay
        taz
        map                     ; no ROM or bank mapping, just 64K of bank 0
        eom
        tab                     ; base page = zero page
        lda #$47
        sta $d02f
        lda #$53
        sta $d02f               ; MEGA65 registers
        lda #65
        sta $00                 ; 40MHz
        lda #$35
        sta $01                 ; RAM everywhere except I/O at $D000
        lda #$04
        sta $d030               ; no C65 ROM banks, all colours from palette RAM
        lda #$7f
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d
        lda #0
        sta $d01a
        sta $d015               ; no sprites
        sta $d020
        sta $d021
        ldx #late
-       sta 0,x                 ; clear our variables that follow
        inx
        cpx #num+5
        bne -
        lda #<irq
        sta $fffe
        lda #>irq
        sta $ffff
        lda #<nmi
        sta $fffa
        lda #>nmi
        sta $fffb

; ---- video mode: 40x25, 16-bit tile numbers, 256 colours per tile
        lda $d05d
        ora #$80
        sta $d05d
        lda #$1b
        sta $d011
        lda #$c8
        sta $d016
        lda $d031
        and #$57                ; 40 columns, 200 lines, no bitplanes, no attributes
        ora #$40                ; fast CPU
        sta $d031
        jsr frame               ; let the legacy registers settle...
        jsr frame
        lda $d05d
        and #$7f
        sta $d05d               ; ...then stop them overriding ours
        lda #$45                ; 40MHz, 16-bit tile numbers, full colour from 256 up
        sta $d054
        lda #80
        sta $d058               ; bytes per row
        lda #0
        sta $d059
        lda #40
        sta $d05e
        lda #0
        sta $d060
        sta $d062
        sta $d063
        sta $d064
        sta $d065
        lda #>SCR0
        sta $d061
        lda #$55                ; palette bank 1 for everything
        sta $d070
        sta palnow
        #dma 3, 0, $ff80000, 2000               ; attribute RAM = 0
        #dma 3, 0, SCR0, 4096                   ; black until the first frame
        jsr clipdir
        lda #$02                ; let us use the ROM's memory for tiles
        sta $d641
        clv
        ldx #0                  ; draw the ten digits as white 256-colour tiles
        ldy #0
_byte   lda digits,x
        sta t
_bit    lda #0
        asl t
        bcc _put
        lda #254
_put    sta DIGTILE,y
        iny
        bne _same
        inc _put+2
_same   tya
        and #7
        bne _bit
        inx
        cpx #80
        bne _byte
        lda #1
        sta info
        #dma 3, 0, $ffd3100, 768                ; black palette

; ---- audio channel 0 plays on the left, channel 2 plays the same data on the right
        lda #0
        sta $d720
        sta $d740
        lda #$80
        sta $d711
        ldx #0
        jsr channel
        ldx #$20
        jsr channel
        lda #0                  ; nothing on the opposite speakers
        sta $d71c
        sta $d71e
        lda #<STEPPAL
        ldx #>STEPPAL
        bit $d06f
        bpl +
        lda #<STEPNTS
        ldx #>STEPNTS
+       sta stp
        stx stp+1

        lda #$fd
        sta $d012               ; interrupt just below the picture
        lda #1
        sta $d019
        sta $d01a

; ===========================================================================
restart lda want
        sta clip
        inc a
        cmp #NCLIPS
        bcc +
        lda #0
+       sta want                ; unless a key says otherwise
        lda half
        eor #$0a
        sta half
        ldx clip                ; clip number -> file name and digits
        lda cliplo,x
        sta p
        lda cliphi,x
        sta p+1
        ldx #0
_dig    ldy #0
_sub    lda p
        sec
        sbc tenlo,x
        pha
        lda p+1
        sbc tenhi,x
        bcc _less
        sta p+1
        pla
        sta p
        iny
        bra _sub
_less   pla
        tya
        sta num,x
        ora #$30
        sta fname+1,x
        inx
        cpx #5
        bne _dig
        lda #0
        sta playing
        sta ready
        sta eof
        ldx #wr
-       sta 0,x
        inx
        cpx #p
        bne -
        lda #<SND               ; sound position back to the first slot
        sta $d72a
        sta $d74a
        lda #>SND
        sta $d72b
        sta $d74b
        lda #0
        sta $d72c
        sta $d74c
        cli

        lda #$43
        sta fname
        jsr openf
        jmp prefill

; ---- open the file called fname (Hyppo SD card calls)
openf   lda #>fname
        tay
        ldx #0
        lda #$2e                ; setname
        jsr hdos
        bcc nofile
        lda #$34                ; findfile
        jsr hdos
        bcc nofile
        lda #$18                ; openfile
        jsr hdos
        bcc nofile
        rts
nofile  lda #0                  ; palette entry 0 = red: file not found
        sta $d120
        lda #$0f
        sta $d100
        jmp nofile

prefill jsr sector              ; buffer 256K before starting
        lda eof
        bne +
        lda av+2
        cmp #$04
        bcc prefill
+
        ; file header: 64 bytes, then the first four sound blocks
        lda #0
        sta slot
        lda #64
        jsr skiprd
-       jsr sound
        lda slot
        cmp #4
        bne -
        lda #0
        sta acc
        sta acc+1
        lda #1
        sta due
        jsr prepare
        lda #1
        sta playing

; ---- main loop: prepare a frame if the last one was taken, else read more file
main    jsr keys
        bcs leave               ; a key wants another clip now
        lda ready
        bne read
        jsr have                ; is a whole packet in memory?
        bcc read
        jsr prepare
        bcs finish
        bra main
read    lda eof
        bne main
        lda av+2
        cmp #$7e                ; ring nearly full?
        bcs main
        jsr sector
        bra main

finish  jsr keys                ; end of clip: let the last frame show, then go on
        bcs leave
        lda ready
        bne finish
leave   lda #0
        sta playing             ; the interrupt has nothing more to show
        jsr frame
        lda #$42
        sta $d720
        sta $d740               ; sound off
        lda #$22                ; close all files
        jsr hdos
        inc loops
        jmp restart

; ---- keyboard: carry set if another clip was asked for
keys    lda $d610
        beq _no
        sta $d610               ; take it off the queue
        cmp #$20
        beq _info
        ldx clip
        cmp #$1d
        beq _go1
        cmp #$9d
        beq _back1
        cmp #$11
        beq _go10
        cmp #$91
        beq _back10
        and #$df
        cmp #$52                ; R
        bne _no
        stx want
        sec
        rts
_info   lda info
        eor #1
        sta info
_no     clc
        rts
_go10   txa
        clc
        adc #10
        bra _up
_go1    txa
        clc
        adc #1
_up     bcs _wrap               ; (carry only set by the +10)
        cmp #NCLIPS
        bcc _set
_wrap   lda #0
        bra _set
_back10 txa
        sec
        sbc #10
        bcs _set
        lda #NCLIPS-1
        bra _set
_back1  txa
        dec a
        cmp #$ff
        bne _set
        lda #NCLIPS-1
_set    sta want
        sec
        rts

; ---- the clips are in the folder DLAIR at the top level of the SD card. If there's
;      no such folder, look for them at the top level
clipdir lda #$04                ; which SD card partition is in use?
        jsr hdos
        tax
        lda #$3c                ; go to its top level
        jsr hdos
        ldx #foldend-folder-1   ; (names have to start on a page of their own)
-       lda folder,x
        sta fname,x
        dex
        bpl -
        lda #>fname
        tay
        ldx #0
        lda #$2e                ; setname
        jsr hdos
        lda #$34                ; findfile
        jsr hdos
        bcc +
        lda #$0c                ; chdir
        jsr hdos
+       ldx #foldend-folder-1   ; the buffer is for clips' names from now on
-       lda clipnam,x
        sta fname,x
        dex
        bpl -
        rts
folder  .text "dlair",0,"     "
foldend
clipnam .text "c00000.dlv",0

; ---- call Hyppo; carry set = success
hdos    sta $d640
        clv
        rts

; ---- read 512 bytes of the file into the ring
sector  lda #$1a                ; readfile
        jsr hdos
        bcc _end
        cpy #2                  ; a full 512 bytes?
        bne _end
        lda $d689               ; show the SD card's buffer at $FFD6E00, not the
        ora #$80                ; floppy's, which is what BASIC leaves there
        sta $d689
        lda wr
        sta secdst
        lda wr+1
        sta secdst+1
        lda wr+2
        and #$0f
        sta secdst+2
        lda wr+2
        lsr
        lsr
        lsr
        lsr
        ora #$80
        sta secmb
        lda #>seclist
        ldx #<seclist
        jsr dodma
        lda wr+1
        clc
        adc #2
        sta wr+1
        bcc +
        lda wr+2
        inc a
        and #$7f
        sta wr+2
+       lda av+1
        clc
        adc #2
        sta av+1
        bcc +
        inc av+2
+       rts
_end    lda #1
        sta eof
        rts

; ---- carry set if the next packet is completely in memory
have    lda eof
        bne yes
        lda av+2                ; the longest packet is about 70K, so wait for 128K
        cmp #2
        rts
yes     sec
        rts

; ---- advance the read position by A bytes / by (t) * 64 bytes
skiprd  ldx #0
        stx t+1
        lsr
        lsr
        lsr
        lsr
        lsr
        lsr
        sta t
skipt   lda #0                  ; t * 64 -> A/X/Y style 24-bit add
        sta p+2
        lda t+1
        lsr
        sta p+2
        lda t
        ror
        sta p+1
        lda #0
        ror
        sta p
        lsr p+2
        ror p+1
        ror p
        lda rd
        clc
        adc p
        sta rd
        lda rd+1
        adc p+1
        sta rd+1
        lda rd+2
        adc p+2
        and #$7f
        sta rd+2
        lda av
        sec
        sbc p
        sta av
        lda av+1
        sbc p+1
        sta av+1
        lda av+2
        sbc p+2
        sta av+2
        rts

; ---- set DMA source = rd + (t)*64
srcat   lda #0
        sta p
        lda t+1
        lsr
        sta p+2
        lda t
        ror
        sta p+1
        ror p
        lsr p+2
        ror p+1
        ror p
        lda rd
        clc
        adc p
        sta gsrc
        lda rd+1
        adc p+1
        sta gsrc+1
        lda rd+2
        adc p+2
        and #$7f
        tax
        and #$0f
        sta gsrc+2
        txa
        lsr
        lsr
        lsr
        lsr
        ora #$80
        sta gsmb
        rts

go      lda #>glist
        ldx #<glist
dodma   ldy #0
        sty $d702
        sty $d704
        sta $d701
        stx $d705
        rts

; ---- copy gcnt bytes from attic RAM at gsmb/gsrc and step past them. DMA can't
;      cross a megabyte, so a block that does is copied in two parts
goa     lda gsrc+2
        cmp #$0f
        bne _one
        lda gsrc
        clc
        adc gcnt
        sta gt
        lda gsrc+1
        adc gcnt+1
        sta gt+1
        bcc _one
        ora gt
        beq _one
        lda gcnt
        pha
        lda gcnt+1
        pha
        lda #0                  ; up to the megabyte...
        sec
        sbc gsrc
        sta gcnt
        lda #0
        sbc gsrc+1
        sta gcnt+1
        jsr _one
        lda gdst
        clc
        adc gcnt
        sta gdst
        lda gdst+1
        adc gcnt+1
        sta gdst+1
        bcc +
        inc gdst+2
+       lda gt                  ; ...then the rest
        sta gcnt
        lda gt+1
        sta gcnt+1
        jsr _one
        pla
        sta gcnt+1
        pla
        sta gcnt
        rts
_one    jsr go
        lda gsrc
        clc
        adc gcnt
        sta gsrc
        lda gsrc+1
        adc gcnt+1
        sta gsrc+1
        bcc _x
        inc gsrc+2
        lda gsrc+2
        cmp #$10
        bne _x
        lda #0
        sta gsrc+2
        lda gsmb
        inc a
        cmp #$88                ; end of the ring?
        bne +
        lda #$80
+       sta gsmb
_x      rts
gt      .word 0

; ---- copy one sound block (at rd) into the ring and step past it
sound   lda #0
        sta t
        sta t+1
        jsr srcat
        jsr sndgo
        lda #<960/64
        sta t
        lda #0
        sta t+1
        jmp skipt
sndgo   ldx slot
        lda sndlo,x
        sta gdst
        lda sndhi,x
        sta gdst+1
        lda #0
        sta gdst+2
        sta gdmb
        lda #<SPF
        sta gcnt
        lda #>SPF
        sta gcnt+1
        inx
        txa
        and #SLOTN-1
        sta slot
        jmp goa

; ---- unpack the next packet into chip RAM; carry set = end of film
prepare lda #0
        sta t
        sta t+1
        sta gdmb
        sta gdst
        sta gdst+2
        sta gcnt+1
        jsr srcat
        lda #>HDR
        sta gdst+1
        lda #64
        sta gcnt
        jsr goa
        lda HDR
        cmp #$46                ; 'F'
        beq _frame
        cmp #$54                ; 'T': carry on in the T file
        beq _tail
        sec
        rts
_tail   lda eof                 ; (read the end of this one first)
        bne +
        jsr sector
        bra _tail
+       lda wr                  ; drop what's left of it
        sta rd
        lda wr+1
        sta rd+1
        lda wr+2
        sta rd+2
        lda #0
        sta av
        sta av+1
        sta av+2
        sta eof
        lda #$22                ; close it
        jsr hdos
        lda #$54
        sta fname
        jsr openf
-       jsr have
        bcc +
        jmp prepare
+       jsr sector
        bra -

_frame  lda #1                  ; sound for four frames' time
        sta t
        jsr srcat
        jsr sndgo
        lda #16                 ; tile map -> the hidden screen
        sta t
        lda #0
        sta t+1
        jsr srcat
        lda $d061
        eor #>(SCR0^SCR1)
        sta newscr
        sta gdst+1
        lda #0
        sta gdst
        lda #<2000
        sta gcnt
        lda #>2000
        sta gcnt+1
        jsr goa
        lda half                ; tile numbers -> our half of tile memory
        beq _norel
        lda newscr
        ldx #8                  ; 8 pages: covers the map and its padding
_page   sta _r+2
        sta _w+2
        ldy #1
_r      lda SCR0,y
        clc
        adc #$0a
_w      sta SCR0,y
        iny
        iny
        cpy #1
        bne _r
        lda _r+2
        inc a
        dex
        bne _page
_norel  lda info                ; clip number, top left
        beq _noinfo
        lda newscr
        sta _n1+2
        sta _n2+2
        ldx #0
        ldy #2
_num    lda num,x
        clc
        adc #<DIGTILE/64
_n1     sta SCR0,y
        iny
        lda #>DIGTILE/64
_n2     sta SCR0,y
        iny
        inx
        cpx #5
        bne _num
_noinfo
        lda palnow
        sta newpal
        lda HDR+1               ; new colours?
        beq _nopal
        lda palnow
        eor #$ff                ; bank 1 <-> bank 2
        sta newpal
        and #$c0                ; let DMA see the hidden bank
        sta t
        lda palnow
        and #$3f
        ora t
        sta $d070
        lda HDR+6
        sta t
        lda HDR+7
        sta t+1
        jsr srcat
        lda #<$3100
        sta gdst
        lda #>$3100
        sta gdst+1
        lda #$0d
        sta gdst+2
        lda #$ff
        sta gdmb
        lda #<768
        sta gcnt
        lda #>768
        sta gcnt+1
        jsr goa
        lda #0
        sta gdmb
_nopal  lda HDR+2
        sta nr
        lda HDR+3
        sta nr+1
        ora nr
        beq _done
        asl nr                  ; copy the run list (4 bytes each) to low memory
        rol nr+1
        asl nr
        rol nr+1
        lda nr
        sta gcnt
        lda nr+1
        sta gcnt+1
        lda #48                 ; it starts 48*64 bytes in
        sta t
        lda #0
        sta t+1
        jsr srcat
        lda #<RUNS
        sta gdst
        sta rp
        lda #>RUNS
        sta gdst+1
        sta rp+1
        lda #0
        sta gdst+2
        jsr goa
        lda HDR+8               ; tiles
        sta t
        lda HDR+9
        sta t+1
        jsr srcat
        lda HDR+2
        sta nr
        lda HDR+3
        sta nr+1
_run    ldy #0                  ; destination = tile number * 64
        lda (rp),y
        sta p+1
        iny
        lda (rp),y
        clc
        adc half                ; our half of tile memory
        lsr
        ror p+1
        sta p+2
        lda #0
        ror
        lsr p+2
        ror p+1
        ror
        sta gdst
        lda p+1
        sta gdst+1
        lda p+2
        sta gdst+2
        iny                     ; length = tiles * 64
        lda (rp),y
        sta p+1
        iny
        lda (rp),y
        lsr
        ror p+1
        sta p+2
        lda #0
        ror
        lsr p+2
        ror p+1
        ror
        sta gcnt
        lda p+1
        sta gcnt+1
        jsr goa
        lda rp
        clc
        adc #4
        sta rp
        bcc +
        inc rp+1
+       lda nr
        bne +
        dec nr+1
+       dec nr
        lda nr
        ora nr+1
        bne _run
_done   lda HDR+4               ; next packet
        sta t
        lda HDR+5
        sta t+1
        jsr skipt
        lda #1
        sta ready
        clc
        rts

channel lda #<SND
        sta $d721,x
        lda #>SND
        sta $d722,x
        lda #0
        sta $d723,x
        lda #<FREQ
        sta $d724,x
        lda #>FREQ
        sta $d725,x
        lda #0
        sta $d726,x
        lda #<SNDTOP
        sta $d727,x
        lda #>SNDTOP
        sta $d728,x
        lda #$ff
        sta $d729,x
        rts

; ---- wait for the next video frame
frame   lda $d7fa
-       cmp $d7fa
        beq -
        rts

; ---- once per video frame: decide if it is time, then flip screen and colours
irq     pha
        phx
        lda #1
        sta $d019
        lda playing
        beq _x
        lda due
        bne _try
        lda acc
        clc
        adc stp
        sta acc
        lda acc+1
        adc stp+1
        sta acc+1
        bcc _x
_try    lda ready
        beq _late
        lda newscr
        sta $d061
        lda newpal
        sta $d070
        sta palnow
        lda $d720               ; (re)start the sound with the picture
        bmi +
        lda #$c2                ; on, looping, 8-bit signed
        sta $d720
        sta $d740
+       lda #0
        sta ready
        sta due
        sta $d020
        inc shown
        bne _x
        inc shown+1
        bra _x
_late   lda #1                  ; not ready: hold picture and sound, red border
        sta due
        lda #$42
        sta $d720
        sta $d740
        lda #$ff
        sta $d020
        inc late
        bne _x
        inc late+1
_x      plx
        pla
nmi     rti

dma     .macro cmd, val, dst, len
        lda #0
        sta $d702
        sta $d704
        lda #>list
        sta $d701
        lda #<list
        sta $d705
        bra end
list    .byte $0b,$80,0,$81,(\dst)>>20,0,\cmd
        .word \len
        .word \val
        .byte 0
        .word (\dst)&$ffff
        .byte ((\dst)>>16)&$0f
        .byte 0
        .word 0
end
        .endm

seclist .byte $0b,$80,$ff,$81   ; SD sector buffer $FFD6E00 -> ring
secmb   .byte $80,0,0
        .word 512
        .word $6e00
        .byte $0d
secdst  .byte 0,0,0
        .byte 0
        .word 0

glist   .byte $0b,$80
gsmb    .byte $80,$81
gdmb    .byte 0,0,0
gcnt    .word 0
gsrc    .byte 0,0,0
gdst    .byte 0,0,0
        .byte 0
        .word 0

sndlo   .byte <(SND+SPF*range(SLOTN))
sndhi   .byte >(SND+SPF*range(SLOTN))

digits  .byte $3c,$66,$6e,$76,$66,$66,$3c,0
        .byte $18,$38,$18,$18,$18,$18,$7e,0
        .byte $3c,$66,$06,$0c,$30,$60,$7e,0
        .byte $3c,$66,$06,$1c,$06,$66,$3c,0
        .byte $0c,$1c,$2c,$4c,$7e,$0c,$0c,0
        .byte $7e,$60,$7c,$06,$06,$66,$3c,0
        .byte $3c,$60,$7c,$66,$66,$66,$3c,0
        .byte $7e,$06,$0c,$18,$30,$30,$30,0
        .byte $3c,$66,$66,$3c,$66,$66,$3c,0
        .byte $3c,$66,$66,$3e,$06,$0c,$38,0
tenlo   .byte <10000,<1000,<100,10,1
tenhi   .byte >10000,>1000,>100,0,0
        .include "clips.inc"

        .align 256
fname                           ; in ASCII (lower case here becomes capitals)
        .text "c00000.dlv",0
        .cerror * > HDR, "code too long"
