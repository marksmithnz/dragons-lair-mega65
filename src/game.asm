; ---------------------------------------------------------------------------
; Dragon's Lair for the MEGA65 (64tass)
;
;   64tass --cbm-prg -a src/game.asm -o build/DLGAME.PRG
;
; The rules, moves and timings are in gamedata.inc, made by tools/gamedata.py
; from DirkSimple's Dragon's Lair script by Ryan C. Gordon (zlib licence; this
; is an altered version). The video engine is the one in player.asm.
;
; Memory:  $2001-$7FFF code and tables   $8000 packet header  $8100 font copy
;          $9000 run list   $A000/$A900 two screens   $C000-$CFFF letters
;          $E000-$FCBF sound ring
;          $10000-$37FFF  tiles, half 0 (not $1F7C0-$1FFFF: colour RAM's shadow)
;          $38000-$5FFFF  tiles, half 1. The ROM at $20000 is overwritten; a
;                         reset loads it again
;          $8000000-$83FFFFF  stream ring: this clip, then the one likely to follow
;          $8400000-$87FFFFF  the start of every death in this room and the next
;
; Reading ahead: when the current clip is all in memory, the loader fetches the
; starts of the deaths in the room that comes next, then opens the clip that
; should come next and carries on filling the ring. If it guessed wrong, the ring
; is emptied and the right clip is opened, which costs a moment's pause.
;
; Time is counted in video frames. vf is the frame of the clip on screen now,
; and off is the frame at which the current sequence began.
; ---------------------------------------------------------------------------
        .cpu "4510"

SPF     = 920                   ; sound samples per frame (must match encoder)
SLOTN   = 8                     ; sound ring slots
SND     = $e000
SNDTOP  = SND+SPF*SLOTN
HDR     = $8000
RUNS    = $9000
SCR0    = $a000
SCR1    = $a900
FONT    = $c000                 ; 64 letters, as 256-colour tiles
FONTSRC = $8100
HUDOFS  = 26*80                 ; the text line's place in a screen
STEPPAL = 31375                 ; 65536*23.976/50.08
STEPNTS = 26264                 ; 65536*23.976/59.83
FREQ    = 9138                  ; 22058 Hz * 2^24 / 40.5MHz
J_UP = 1
J_DOWN = 2
J_LEFT = 4
J_RIGHT = 8
J_SWORD = 16
J_START = 32
K_HINT = 1                      ; option switches
K_AUTO = 2
K_LIVES = 4
K_RAND  = 8                     ; US arcade's shuffled rooms, instead of the disc's order
WAIT    = 18                    ; frames auto mode waits, so people can see the hint
HOLD    = 10                    ; after a death: frames the last picture stays up...
PAUSE   = 28                    ; ...and frames until the game goes on, about as long as a
                                ; laserdisc player took to find the next scene
LOOK    = 50                    ; a new room's first picture stays still for this many screen
                                ; refreshes (50 = 1 second), so people can see what's there
BLINK   = 20                    ; screen refreshes in one flash of the arrow: 3 a second at most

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
clip    .fill 1                 ; index of the clip playing
half    .fill 1                 ; 0 or $0a: added to the high byte of tile numbers
; --- game
vf      .fill 2                 ; frame of the clip on screen
off     .fill 2                 ; frame where this sequence began
tm      .fill 2                 ; vf-off: time within the sequence
ended   .fill 1                 ; 1 = no more pictures: hold the last, keep time
begun   .fill 1                 ; 1 = the clip's first picture is up
ticked  .fill 1                 ; set by the interrupt when vf changes
seq     .fill 2                 ; address of the current sequence's record
seqnum  .fill 2                 ; its number
flags   .fill 1
scene   .fill 1
act     .fill 2                 ; address of the accepted move, 0 = none
ap      .fill 2                 ; scratch: action pointer
an      .fill 1
good    .fill 1                 ; the right move at this moment, 0 = none
lastgd  .fill 1
opts    .fill 1
lives   .fill 1
score   .fill 3                 ; BCD, low byte first
dirty   .fill 1                 ; text line needs redrawing
rand    .fill 1                 ; this game's room order: 0 = disc, else shuffled
rowno   .fill 1
cycle   .fill 1
nfail   .fill 1
failed  .fill 8
rerun   .fill 1
intro   .fill 1                 ; 0 = drawbridge, 1 = yellow room next, 2 = both done
died    .fill 1                 ; how the last scene ended
chosen  .fill 13                ; one bit per room in each row
nx      .fill 2                 ; next sequence number
pt      .fill 1
quit    .fill 1
; --- input, filled in by the interrupt
joy     .fill 1                 ; held now
joyold  .fill 1
edge    .fill 1                 ; newly pressed, waiting for the stick to settle
settle  .fill 1
event   .fill 1                 ; a finished press: the new directions
eheld   .fill 1                 ; everything held when it happened
beep    .fill 1                 ; frames of beep left
scn     .fill 2                 ; text drawing
v1      .fill 1
gdtime  .fill 1                 ; frames the present hint has been up
blinkc  .fill 1
conf    .fill 1                 ; refreshes left of the white "yes!" arrow
confdir .fill 1
paused   .fill 1                 ; 0 = no, 1 = holding a death's last picture, 2 = black
pausevf .fill 1
; --- the loader
cdone   .fill 1                 ; 1 = the clip on screen is completely in memory
inhead  .fill 1                 ; 1 = it is playing from a stored death's start
lkind   .fill 1                 ; what is being read: 0 nothing, 1 to the ring, 2 a death's start
lclip   .fill 1
lscene  .fill 1                 ; room of the last clip in the ring
qn      .fill 1                 ; clips waiting in the ring after this one
qclip   .fill 4
qpos0   .fill 4                 ; where they start
qpos1   .fill 4
qpos2   .fill 4
qdone   .fill 4                 ; 1 = completely read
pendv   .fill 1                 ; 1 = pend is the next clip to open
pend    .fill 1
topen   .fill 1                 ; 1 = the rest of this death has been opened...
tpos    .fill 3                 ; ...and starts here
tail    .fill 1                 ; 1 = the file being read is one of those
hw      .fill 3                 ; where the death's start is being stored
bank    .fill 1                 ; which of the two sets of deaths
bscene  .fill 2                 ; the rooms they belong to
bcount  .fill 2                 ; how many are ready
planv   .fill 1                 ; 1 = plan holds the choice of the next room
peek    .fill 1                 ; 1 = only working out what comes next
gapt    .fill 1                 ; pauses between clips, for testing: this one...
gapmax  .fill 1
gapsum  .fill 2
gapn    .fill 1
hits    .fill 1                 ; clips that were waiting, deaths that were, and wrong guesses
heads   .fill 1
misses  .fill 1
still   .fill 1                 ; refreshes left of a room's first picture standing still
dropped .fill 1                 ; 1 = the rest of this clip was thrown away
zpend
        .cerror * > $100, "out of base page"
PSIZE   = 29                    ; a choice of room: scene, then rand to the end of chosen
        .cerror chosen+13-rand != PSIZE-1, "plan is the wrong size"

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
        lda #0                  ; on a real MEGA65, the Ethernet, disk port and serial
        sta $d6e1               ; port controllers could interrupt us too
        sta $d697
        sta $d0e0
        sta $d7f1               ; the disk port mustn't slow the CPU down
        lda #3
        sta $dd00
        lda #0
        sta $d01a
        sta $d015               ; no sprites
        sta $d020
        sta $d021
        ldx #late
-       sta 0,x                 ; clear our variables that follow
        inx
        cpx #zpend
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
        lda #$dd                ; bank 3 is for sprites: black, white, yellow
        sta $d070
        lda #0
        sta $d100
        sta $d200
        sta $d300
        sta $d307
        lda #$ff
        sta $d101
        sta $d201
        sta $d301
        sta $d107
        lda #$0e                ; (nibbles are swapped)
        sta $d207
        lda #$5d                ; bank 1 for the picture
        sta $d070
        sta palnow
        #dma 3, 0, $ff80000, 2160               ; attribute RAM = 0
        #dma 3, 0, SCR0, $1200                  ; black until the first frame
        lda $d04a               ; open the bottom border for two more text rows
        clc
        adc #32
        sta $d04a
        bcc +
        inc $d04b
+       lda #26
        sta $d07b
        lda #<$d000             ; borrow the letters from the ROM's character set
        sta gsrc
        lda #>$d000
        sta gsrc+1
        lda #2
        sta gsrc+2
        lda #0
        sta gsmb
        sta gdmb
        sta gdst
        sta gdst+2
        sta gcnt
        lda #>FONTSRC
        sta gdst+1
        lda #2
        sta gcnt+1
        jsr go
        jsr clipdir
        lda #$02                ; now use the ROM's memory for tiles
        sta $d641
        clv
        lda #<FONTSRC           ; 64 letters -> white 256-colour tiles
        sta rp
        lda #>FONTSRC
        sta rp+1
        ldy #0
        ldz #0
_byte   lda (rp),z
        sta t
        ldx #8
_bit    lda #0
        asl t
        bcc _put
        lda #254
_put    sta FONT,y
        iny
        bne _same
        inc _put+2
_same   dex
        bne _bit
        inc rp
        bne _byte
        inc rp+1
        lda rp+1
        cmp #(>FONTSRC)+2
        bne _byte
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

        lda #0                  ; hint sprites: 0 = arrow, 1 = its black edge behind
        sta $d01b
        sta $d01c
        sta $d055
        sta $d057
        sta $d05f
        sta $d06b
        sta $d074
        sta $d077
        sta $d078
        sta $d028
        lda #3
        sta $d017               ; double size
        sta $d01d
        lda #<sprptr            ; pointers in our own table (8-bit ones: Xemu
                                ; crashes on the 16-bit kind)
        sta $d06c
        lda #>sprptr
        sta $d06d
        lda #0
        sta $d06e
        lda #0
        sta $dc02               ; read both joysticks
        sta $dc03
        ldx #$18                ; beeper: SID voice 1
-       sta $d400,x
        dex
        bpl -
        lda #$0c
        sta $d418
        lda #$f0
        sta $d406
        lda #$fd
        sta $d012               ; interrupt just below the picture
        lda #1
        sta $d019
        sta $d01a
        cli
        lda #$ff
        sta bscene
        sta bscene+1
        lda #K_HINT
        sta opts
        lda #S_ATTRACT
        sta scene
        jsr startalive

; ===========================================================================
; main loop: keep the pictures coming, and run the rules once per video frame
; ===========================================================================
main    jsr pump
        lda quit
        beq +
        lda #0
        sta quit
        jsr toattract
        bra main
+       lda dirty
        beq +
        jsr hud
+       lda begun
        beq main
        lda event
        bne _do
        lda ticked
        beq main
_do     lda #0
        sta ticked
        jsr rules
        bra main

; ---- prepare a frame if the last one was taken, else read more of the file
pump    lda ended
        beq +
        jsr drop                ; the picture is standing still: read on
        bra _read
+
        lda ready
        bne _read
        jsr have                ; is a whole packet in memory?
        bcc _read
        jsr prepare
        bcs _end
        rts
_end    lda #1
        sta ended
        rts
_read   jmp load

; ---- one step of the rules
rules   lda still               ; moves don't count until the room comes to life
        beq +
        lda #0
        sta event
        rts
+       lda paused
        beq +
        lda #0
        sta event
        lda vf
        sec
        sbc pausevf
        cmp #PAUSE
        bcs dead
        cmp #HOLD
        bcc _wait
        lda paused
        cmp #2
        beq _wait
        inc paused
        jsr black
_wait   rts
+       sei
        lda vf
        sec
        sbc off
        sta tm
        lda vf+1
        sbc off+1
        sta tm+1
        cli
        lda act+1               ; a move already accepted? ignore the rest
        bne _taken
        jsr moves
        bra _time
_taken  lda #0
        sta event
        sta good
_time   lda good
        cmp lastgd
        beq +
        sta lastgd
        lda #1
        sta dirty
        lda #0
        sta gdtime
+       inc gdtime
        lda tm                  ; time up?
        sta t
        lda tm+1
        sta t+1
        lda flags               ; (deaths stop on their last picture, not after it)
        bpl _cmp
        inc t
        bne _cmp
        inc t+1
_cmp    ldy #2
        lda t
        cmp (seq),y
        iny
        lda t+1
        sbc (seq),y
        bcs done
        lda act+1               ; a move that jumps, or starts the game, happens now
        beq _no
        ldy #6
        lda (act),y
        sta nx
        iny
        lda (act),y
        sta nx+1
        cmp #$ff
        beq done
        jsr recofnx
        ldy #0
        lda (ap),y
        cmp #$ff
        bne done
_no     rts

; ---- black picture, keeping the text line
black   lda #<blklist
        ldx #0
        stx $d702
        stx $d704
        ldy $d061
        cpy #>SCR0
        beq +
        ldy #>SCR0
        bra _set
+       ldy #>SCR1
_set    sty blkdst
        ldx #>blklist
        stx $d701
        sta $d705
        jsr frame
        sty $d061
        rts
blklist .byte $0b,$80,0,$81,0,0,3
        .word 2000,0
        .byte 0,0
blkdst  .byte 0,0,0
        .word 0

; ---- the sequence is over: score it and go where it leads
done    lda act+1
        beq _tmo
        ldy #1
        lda (act),y
        sta pt
        ldy #6
        lda (act),y
        sta nx
        iny
        lda (act),y
        sta nx+1
        cmp #$ff
        bne _score
        jmp startgame           ; the only move that leads nowhere is START
_tmo    ldy #6
        lda (seq),y
        sta pt
        ldy #4
        lda (seq),y
        sta nx
        iny
        lda (seq),y
        sta nx+1
_score  ldx pt
        beq +                   ; entry 0 is no points
        sed
        lda score
        clc
        adc ptslo,x
        sta score
        lda score+1
        adc ptshi,x
        sta score+1
        lda score+2
        adc #0
        sta score+2
        cld
        lda #1
        sta dirty
+       lda flags
        and #$20                ; end of a GAME OVER clip
        bne toattrdead
        lda nx+1
        cmp #$ff
        bne begin
        lda flags               ; end of the scene
        bpl +
        sei                     ; Dirk is dead: stop here for a moment
        lda #1
        sta paused
        sta ended
        lda #0
        sta ready
        lda vf
        sta pausevf
        cli
        rts
+
        lda #0
        jmp choose

dead    lda #0
        sta paused
        lda opts
        and #K_LIVES
        bne +
        dec lives
+       lda #1
        sta dirty
        lda lives
        beq _over
        lda #1
        jmp choose
_over   ldx scene
        lda overlo,x
        sta nx
        lda overhi,x
        sta nx+1
        bra begin

toattrdead                      ; after a lost game: the title picture, then the film
        lda #0
        sta planv
        lda #S_ATTRACT
        sta scene
        bra startdead
toattract
        lda #0
        sta planv
        lda #S_ATTRACT
        sta scene
startalive
        ldx scene
        lda alivelo,x
        sta nx
        lda alivehi,x
        sta nx+1
        bra begin
startdead
        ldx scene
        lda deadlo,x
        sta nx
        lda deadhi,x
        sta nx+1

; ---- begin sequence nx
begin   jsr recofnx
        lda ap
        sta seq
        lda ap+1
        sta seq+1
        lda nx
        sta seqnum
        lda nx+1
        sta seqnum+1
        lda #0
        sta act
        sta act+1
        sta event
        sta good
        sta paused
        sta lastgd
        sta gdtime
        lda #1
        sta dirty
        ldy #1
        lda (seq),y
        sta flags
        dey
        lda (seq),y
        cmp #$ff
        bne _seek
        lda off                 ; no jump: carry on from this moment
        clc
        adc tm
        sta off
        lda off+1
        adc tm+1
        sta off+1
        bra _zero
_seek   sta clip
        lda #0
        sta off
        sta off+1
        jsr play
_zero   lda #0
        sta tm
        sta tm+1
        ldy #2                  ; a sequence of no length leads straight on
        lda (seq),y
        iny
        ora (seq),y
        bne +
        jmp done
+       rts

; ---- ap = address of sequence number nx (10 bytes each)
recofnx lda nx
        asl
        sta ap
        lda nx+1
        rol
        sta ap+1                ; *2
        lda ap
        sta t
        lda ap+1
        sta t+1
        asl ap
        rol ap+1
        asl ap
        rol ap+1                ; *8
        lda ap
        clc
        adc t
        sta ap
        lda ap+1
        adc t+1
        sta ap+1
        lda ap
        clc
        adc #<seqtab
        sta ap
        lda ap+1
        adc #>seqtab
        sta ap+1
        rts

; ---- look for a move that fits this moment and the player's input
moves   ldy #7
        lda (seq),y
        sta an
        iny
        lda (seq),y
        sta ap
        iny
        lda (seq),y
        sta ap+1
        lda #0
        sta good
        sta v1                  ; v1: 0 = nothing yet, else high byte of best match
        lda an
        beq _none
_loop   ldy #2                  ; tm >= first frame?
        lda tm
        cmp (ap),y
        iny
        lda tm+1
        sbc (ap),y
        bcc _skip
        iny                     ; last frame >= tm?
        lda (ap),y
        cmp tm
        iny
        lda (ap),y
        sbc tm+1
        bcc _skip
        jsr isgood
        lda event
        beq _skip
        ldy #0
        lda (ap),y
        tax
        and multi,x             ; two directions at once?
        beq _single
        txa
        and eheld
        sta t
        cpx t
        bne _skip
        lda ap                  ; a diagonal that fits beats a single direction
        sta act
        lda ap+1
        sta act+1
        bra _got
_single txa
        and event
        beq _skip
        lda v1
        bne _skip               ; the first match counts
        lda ap
        sta act
        lda ap+1
        sta v1
_skip   lda ap
        clc
        adc #8
        sta ap
        bcc +
        inc ap+1
+       dec an
        bne _loop
        lda v1
        beq _none
        sta act+1
_got    lda #0
        sta event
        lda scene
        cmp #S_ATTRACT
        beq +
        jsr confirm
        ldx #0
        jsr dobeep
+       rts
_none   lda #0
        sta act
        lda event
        beq _auto
        lda #0
        sta event
        lda scene
        cmp #S_ATTRACT
        beq _auto
        ldx #1                  ; wrong time or wrong way: buzz
        jsr dobeep
_auto   lda opts                ; the machine plays itself?
        and #K_AUTO
        beq +
        lda good
        beq +
        lda good                ; a new hint starts the clock again
        cmp lastgd
        beq _same
        lda #0
        sta gdtime
_same   lda gdtime              ; let it be seen first...
        cmp #WAIT
        bcs _now
        lda ap2                 ; ...unless the chance is about to pass
        sta ap
        lda ap2+1
        sta ap+1
        lda tm
        clc
        adc #3
        sta t
        lda tm+1
        adc #0
        sta t+1
        ldy #4
        lda t
        cmp (ap),y
        iny
        lda t+1
        sbc (ap),y
        bcs _now
        ldy #2
        lda t
        cmp (seq),y
        iny
        lda t+1
        sbc (seq),y
        bcc +
_now    lda ap2
        sta act
        lda ap2+1
        sta act+1
        jsr confirm
        ldx #0
        jsr dobeep
+       rts

; ---- the right move was made: turn the arrow white for a moment
confirm ldy #0
        lda (act),y
        cmp good
        bne +
        sta confdir
        lda opts
        and #K_HINT
        beq +
        lda #22
        sta conf
+       rts

; ---- is the move at ap one that doesn't kill? the first such is the hint
        ; (a plain direction is a better hint than a diagonal)
isgood  ldx good
        beq _look
        lda multi,x
        beq _x
        ldy #0
        lda (ap),y
        tax
        lda multi,x
        bne _x
_look   ldy #7
        lda (ap),y
        cmp #$ff
        beq _x
        sta nx+1
        dey
        lda (ap),y
        sta nx
        lda ap
        pha
        lda ap+1
        pha
        jsr recofnx
        ldy #1
        lda (ap),y
        tax
        pla
        sta ap+1
        pla
        sta ap
        txa
        bmi _x
        lda ap
        sta ap2
        lda ap+1
        sta ap2+1
        ldy #0
        lda (ap),y
        sta good
_x      rts
ap2     .word 0
        ; nonzero if the move is a diagonal
multi   .byte 0,0,0,0,0,5,6,0,0,9,10,0,0,0,0,0,0
        .fill 16,0

; ---- a new game
startgame
        ldx #lives
        lda #0
-       sta 0,x
        inx
        cpx #nx
        bne -
        lda #0
        sta planv
        lda opts
        and #K_RAND
        sta rand
        lda #5
        sta lives
        sta dirty
        lda #S_ATTRACT
        sta scene
        lda #0                  ; fall into choose: the introduction comes first

; ---- which room next? A = 1 if Dirk just died
choose  sta died
        lda planv               ; worked out already?
        beq _new
        ldx #0
        stx planv
        lda plan+PSIZE          ; for the same outcome?
        cmp died
        bne _new
        jsr useplan
        lda scene
        jmp _go
_new
        lda scene
        cmp #S_ATTRACT
        beq _pick
        cmp #S_LAIR
        beq _lair
        cmp #S_INTRO
        bne _room
        lda died                ; the drawbridge has to be crossed
        bne _pick
        lda #1
        sta intro
        bra _pick
_lair   lda died                ; the last room repeats until it's beaten
        bne _go2
        lda #S_ATTRACT          ; the game is won
        jmp _go
_go2    lda scene
        jmp _go
_room   lda rerun
        beq _first
        lda died                ; second chances: beaten rooms leave the list
        bne _pick
        ldx #0
-       lda failed+1,x
        sta failed,x
        inx
        cpx #7
        bne -
        dec nfail
        bne _pick
        lda #0
        sta rerun
        bra _pick
_first  lda died
        beq _adv
        lda rand
        bne _later
        lda scene               ; in disc order, try the same room again
        bra _go
_later
        ldx nfail               ; remember up to eight failed rooms
        cpx #8
        bcs _adv
        lda scene
        sta failed,x
        inc nfail
_adv    lda intro               ; the yellow room behind the gates comes before row one
        cmp #2
        bcs _next
        lda #2
        sta intro
        bra _pick
_next   inc rowno               ; (in disc order: just the next room in the list)
        lda rand
        beq _pick
        lda rowno
        cmp #13
        bcc _pick
        lda #0
        sta rowno
        lda cycle
        cmp #2
        bcs _pick
        inc cycle
_pick   lda intro
        bne +
        lda #S_INTRO
        bra _go
+       cmp #1                  ; just through the gates? the disc shows Dirk entering
        bne _known              ; the yellow room, so that's where he goes
        lda #S_VEST
        bra _go
_known  lda rerun
        bne _again
        lda rand
        bne _shuf
        ldx rowno               ; the European arcade's way: rooms as they lie on the disc
        lda discseq,x
        bra _go
_shuf
        lda rowno
        asl
        adc rowno                 ; (carry is clear)
        sta v1                  ; first of the row's three rooms
        lda rowno
        cmp #12
        bne _random
        lda cycle               ; last row: fixed order, and no lair before
        cmp #2                  ; every failed room is beaten
        bne _fixed
        lda nfail
        beq _fixed
        lda #1
        sta rerun
_again  lda failed
        bra _go
_fixed  lda v1
        clc
        adc cycle
        tax
        lda rows,x
        bra _go
_random lda $d012               ; any of the row's rooms not played yet
        eor $d7fa
        eor $dc04
        and #3
        cmp #3
        beq _random
        tax
        ldy rowno
        lda chosen,y
        and bits,x
        bne _random
        lda chosen,y
        ora bits,x
        sta chosen,y
        txa
        clc
        adc v1
        tax
        lda rows,x
        cmp #S_VEST             ; it was played at the start, so this row is skipped once
        beq _next
_go     sta scene
        lda peek
        beq +
        rts
+       lda died
        bne +
        jmp startalive
+       jmp startdead
bits    .byte 1,2,4

; ---- work out the next room without going there. A = 1 if Dirk is dying
lookahead
        sta plan+PSIZE
        ldx #PSIZE-2            ; keep things as they are now
-       lda rand,x
        sta save+1,x
        dex
        bpl -
        lda scene
        sta save
        lda #0
        sta planv
        lda #1
        sta peek
        lda plan+PSIZE
        jsr choose
        lda #0
        sta peek
        ldx #PSIZE-2
-       lda rand,x
        sta plan+1,x
        lda save+1,x
        sta rand,x
        dex
        bpl -
        lda scene
        sta plan
        lda save
        sta scene
        lda #1
        sta planv
        rts
useplan ldx #PSIZE-2
-       lda plan+1,x
        sta rand,x
        dex
        bpl -
        lda plan
        sta scene
        rts
plan    .fill PSIZE+1
save    .fill PSIZE

; ---- short tones: X = 0 accepted, 1 refused
dobeep  lda bfreq,x
        sta $d401
        lda #0
        sta $d404
        lda bwave,x
        sta $d404
        lda blen,x
        sta beep
        rts
bfreq   .byte $30,$05
bwave   .byte $11,$21
blen    .byte 4,7

; ---- the text line, drawn on both screens
hud     lda #0
        sta dirty
        ldx #39                 ; build it in a buffer first
        lda #$20
-       sta line,x
        dex
        bpl -
        lda scene
        cmp #S_ATTRACT
        bne _play
        ldy #msg_start-msgs
        ldx #1
        jsr puts
        ldy #msg_disc-msgs
        lda opts
        and #K_RAND
        beq +
        ldy #msg_rand-msgs
+       ldx #13
        jsr puts
        bra _score
_play   ldy #msg_lives-msgs
        ldx #1
        jsr puts
        lda opts
        and #K_LIVES
        bne _inf
        lda lives
        ora #$30
        sta line+7
        bra _mid
_inf    lda #$2a                ; * = never run out
        sta line+7
_mid    lda opts
        and #K_AUTO
        beq +
        ldy #msg_auto-msgs
        ldx #10
        jsr puts
+       lda opts
        and #K_HINT
        beq _score
        ldx good
        ldy hintof,x
        ldx #17
        jsr puts
_score  ldy #msg_score-msgs
        ldx #26
        jsr puts
        ldx #32
        lda score+2
        jsr hex
        lda score+1
        jsr hex
        lda score
        jsr hex
        ldy #0                  ; letters -> tile numbers
        ldx #0
-       lda line,x
        clc
        adc #<FONT/64
        sta SCR0+HUDOFS,y
        sta SCR1+HUDOFS,y
        iny
        lda #>FONT/64
        sta SCR0+HUDOFS,y
        sta SCR1+HUDOFS,y
        iny
        inx
        cpx #40
        bne -
        rts
        .cerror (<(FONT/64)) > $c0, "font tiles cross a page"
puts    lda msgs,y
        beq +
        and #$3f
        sta line,x
        inx
        iny
        bra puts
+       rts
hex     pha
        lsr
        lsr
        lsr
        lsr
        ora #$30
        sta line,x
        inx
        pla
        and #$0f
        ora #$30
        sta line,x
        inx
        rts
line    .fill 40
msgs
msg_none  .byte 0
msg_lives .text "LIVES ",0
msg_score .text "SCORE ",0
msg_start .text "PRESS FIRE",0
msg_disc  .text "ORDER DISC",0
msg_rand  .text "ORDER RANDOM",0
msg_auto  .text "AUTO",0
msg_up    .text "UP",0
msg_down  .text "DOWN",0
msg_left  .text "LEFT",0
msg_right .text "RIGHT",0
msg_sword .text "SWORD",0
hintof  .byte 0,msg_up-msgs,msg_down-msgs,0,msg_left-msgs,msg_left-msgs,msg_left-msgs,0
        .byte msg_right-msgs,msg_right-msgs,msg_right-msgs,0,0,0,0,0,msg_sword-msgs
        .fill 16,0

; ---- start clip number (clip): open its file and get the first frame ready
play    lda #0
        sta playing             ; the interrupt leaves the old picture up
        sta begun
        sta ended
        sta ready
        sta eof
        sta ticked
        jsr frame
        lda #$42                ; sound off
        sta $d720
        sta $d740
        lda $d7fa
        sta gapt
        lda half
        eor #$0a
        sta half
        lda #0
        sta cdone
        sta inhead
        sta dropped
        lda qn                  ; is it the clip waiting in the ring?
        beq _notq
        lda qclip
        cmp clip
        bne _notq
        lda qpos0
        sta rd
        lda qpos1
        sta rd+1
        lda qpos2
        sta rd+2
        lda qdone
        sta cdone
        jsr setav
        dec qn
        ldx #0                  ; move the others up
-       lda qclip+1,x
        sta qclip,x
        lda qpos0+1,x
        sta qpos0,x
        lda qpos1+1,x
        sta qpos1,x
        lda qpos2+1,x
        sta qpos2,x
        lda qdone+1,x
        sta qdone,x
        inx
        cpx #3
        bne -
        inc hits
        jmp prefill

_notq   lda lkind               ; no: stop reading, and empty the ring
        beq +
        jsr closef
+       lda #0
        sta lkind
        sta qn
        sta pendv
        sta planv
        sta topen
        sta tail
        sta wr
        sta wr+1
        sta wr+2
        sta rd
        sta rd+1
        sta rd+2
        jsr setav
        lda scene
        sta lscene
        jsr findhead            ; a death whose start we have?
        bcc _open
        lda #0
        sta rd
        sta rd+1
        stx rd+2                ; X = its place
        lda #1
        sta inhead
        inc heads
        jsr opentail
        jmp prefill
_open   inc misses
        lda clip
        ldx #$43                ; 'C'
        jsr openf
        lda #1
        sta lkind

prefill lda inhead              ; have at least 256K before starting
        bne +
        lda cdone
        bne +
        lda av+2
        cmp #$04
        bcs +
        jsr load
        bra prefill
+
        lda #<SND               ; sound position back to the first slot
        sta $d72a
        sta $d74a
        lda #>SND
        sta $d72b
        sta $d74b
        lda #0
        sta $d72c
        sta $d74c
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
        sta vf                  ; the first frame shown makes this 0
        lda #$ff
        sta vf
        sta vf+1
        jsr prepare
        lda $d7fa               ; how long did that take? (for testing)
        sec
        sbc gapt
        cmp gapmax
        bcc +
        sta gapmax
+       clc
        adc gapsum
        sta gapsum
        bcc +
        inc gapsum+1
+       inc gapn
        lda flags
        and #$40
        beq +
        lda #1                  ; a still picture: nothing after this frame
        sta ended
+       lda #0                  ; a room's first clip? Let people look before it starts
        sta still
        ldx scene
        cpx #S_ATTRACT
        beq +
        cpx #S_INTRO            ; (the drawbridge fades in, so it doesn't need it)
        beq +
        lda alivec,x
        cmp clip
        bne +
        lda #LOOK
        sta still
+       lda #1
        sta playing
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

; ---- av = bytes in the ring from rd on
setav   lda wr
        sec
        sbc rd
        sta av
        lda wr+1
        sbc rd+1
        sta av+1
        lda wr+2
        sbc rd+2
        and #$3f
        sta av+2
        rts

; ---- no more pictures are wanted from this clip: make room
drop    lda dropped
        bne _x
        inc dropped
        lda qn
        bne _next
        lda lkind
        cmp #1
        bne +
        jsr closef
        lda #0
        sta lkind
+       lda #1
        sta cdone
        lda wr
        sta rd
        lda wr+1
        sta rd+1
        lda wr+2
        sta rd+2
        bra _av
_next   lda qpos0
        sta rd
        lda qpos1
        sta rd+1
        lda qpos2
        sta rd+2
_av     lda #0
        sta inhead
        jmp setav
_x      rts

closef  lda #$22                ; close all files
        jmp hdos

; ---- open clip A's file; X = first letter of its name
openf   stx fname
        sta lclip
        tax
        lda cliplo,x            ; clip number -> file name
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
        ora #$30
        sta fname+1,x
        inx
        cpx #5
        bne _dig
        lda #>fname             ; (Hyppo SD card calls)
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

; ---- the rest of a death goes into the ring
opentail
        lda wr
        sta tpos
        lda wr+1
        sta tpos+1
        lda wr+2
        sta tpos+2
        lda clip
        ldx #$54                ; 'T'
        jsr openf
        lda #1
        sta topen
        sta tail
        sta lkind
        rts

; ---- is the start of the clip in memory? carry set: yes, X = its place
findhead
        ldx clip
        lda quickc,x
        beq _no
        ldy #1
_bank   lda bscene,y
        cmp scene
        bne _next
        lda bcount,y
        beq _next
        sta t
        ldx scene
        lda quickat,x
        tax
        lda #0
        sta t+1
_look   lda quicks,x
        cmp clip
        beq _yes
        inx
        inc t+1
        lda t+1
        cmp t
        bne _look
_next   dey
        bpl _bank
_no     clc
        rts
_yes    lda t+1
        jsr place
        sec
        rts
; X = high byte of the address of start number A in set Y: 256K each, from 4MB up
place   asl
        asl
        cpy #0
        beq +
        ora #$20
+       ora #$40
        tax
        rts

; ---- one step of reading: a sector, or finding something to read
load    lda lkind
        beq pick
        cmp #2
        beq _head
        lda av+2
        cmp #$3e                ; ring nearly full?
        bcs _x
        ldx #wr
        jsr sector
        bcs _end
        lda wr+2
        and #$3f
        sta wr+2
        lda av+1
        adc #2                  ; (carry is clear)
        sta av+1
        bcc _x
        inc av+2
_x      rts
_end    jsr closef
        lda #0
        sta lkind
        lda qn
        bne _queued
        ldx lclip               ; the clip on screen. A death comes in two files
        lda quickc,x
        beq _all
        lda tail
        bne _all
        jmp opentail
_all    lda #1
        sta cdone
        rts
_queued tax
        lda #1
        sta qdone-1,x
        rts
_head   ldx #hw
        jsr sector
        bcc _x
        jsr closef
        lda #0
        sta lkind
        ldx bank
        inc bcount,x
        rts

; ---- nothing to read: what will be wanted next?
pick    lda pendv
        beq +
        jmp _pend
+       lda qn
        beq _now
        cmp #3
        bcs _x                  ; that's enough
        tax
        lda qclip-1,x
        bra _then
_now    lda flags               ; is Dirk dying, or is the game over?
        bmi _dying
        and #$20
        bne _over
        lda clip
_then   tax
        lda nextc,x
        cmp #254
        bcc _clip
        beq _alive
        lda planv               ; the end of the room. One room ahead is enough
        bne _x
        lda #0
        jsr lookahead
        lda plan
        sta lscene
_alive  ldx lscene
        lda alivec,x
        bra _clip
_dying  lda opts
        and #K_LIVES
        bne +
        lda lives
        cmp #1
        bne +
        ldx scene               ; his last life
        stx lscene
        lda overc,x
        bra _clip
+       lda #1
        jsr lookahead
        ldx plan
        bra _dead
_over   ldx #S_ATTRACT
_dead   stx lscene
        lda deadc,x
_clip   cmp #NCLIPS
        bcs _x                  ; nothing known
        sta pend
        lda #1
        sta pendv
_x      rts

; first the starts of that room's deaths, unless we have them
_pend   ldx lscene
        cpx #S_ATTRACT          ; the title film leads to the drawbridge
        bne +
        ldx #S_INTRO
+       stx t
        ldy #1
-       lda bscene,y
        cmp t
        beq _have
        dey
        bpl -
        ldy #0                  ; use the set that isn't this room's
        lda bscene
        cmp scene
        bne +
        iny
+       lda t
        sta bscene,y
        lda #0
        sta bcount,y
_have   lda bcount,y
        cmp quickn,x
        bcs _ring
        sty bank
        pha
        jsr place
        stx hw+2
        lda #0
        sta hw
        sta hw+1
        pla
        ldx t
        clc
        adc quickat,x
        tax
        lda quicks,x
        ldx #$43
        jsr openf
        lda #2
        sta lkind
        rts

; then the clip itself, after the last one in the ring
_ring   ldx qn
        lda pend
        sta qclip,x
        lda wr
        sta qpos0,x
        lda wr+1
        sta qpos1,x
        lda wr+2
        sta qpos2,x
        lda #0
        sta qdone,x
        sta pendv
        sta tail
        inc qn
        lda pend
        ldx #$43
        jsr openf
        lda #1
        sta lkind
        rts

; ---- read 512 bytes to attic RAM at the pointer X points to, and step it.
;      Carry set = end of the file
sector  phx
        lda #$1a                ; readfile
        jsr hdos
        plx
        bcc _end
        cpy #2                  ; a full 512 bytes?
        bne _end
        lda $d689               ; show the SD card's buffer at $FFD6E00, not the
        ora #$80                ; floppy's, which is what BASIC leaves there
        sta $d689
        lda 0,x
        sta secdst
        lda 1,x
        sta secdst+1
        lda 2,x
        and #$0f
        sta secdst+2
        lda 2,x
        lsr
        lsr
        lsr
        lsr
        ora #$80
        sta secmb
        phx
        lda #>seclist
        ldx #<seclist
        jsr dodma
        plx
        lda 1,x
        clc
        adc #2
        sta 1,x
        bcc +
        inc 2,x
        clc
+       rts
_end    sec
        rts

; ---- carry set if the next packet is completely in memory
have    lda inhead
        ora cdone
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
        ldx inhead
        bne _inhead             ; (av only counts the ring)
        and #$3f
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
_inhead sta rd+2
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
        ldx inhead
        bne +
        and #$3f
+       tax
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
        cmp #$84                ; end of the ring?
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
        cmp #$54                ; 'T': the rest is in the ring
        beq _tail
        sec
        rts
_tail   lda topen
        bne +
        jsr load                ; (not opened yet)
        bra _tail
+       lda #0
        sta inhead
        lda tpos
        sta rd
        lda tpos+1
        sta rd+1
        lda tpos+2
        sta rd+2
        jsr setav
-       jsr have
        bcc +
        jmp prepare
+       jsr load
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
        eor #(>SCR0)^(>SCR1)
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
        ldx #8                  ; 2000 bytes: 7 pages and 208
_page   sta _r+2
        sta _w+2
        ldy #1
_r      lda SCR0,y
        clc
        adc #$0a
_w      sta SCR0,y
        iny
        iny
        cpx #1
        bne _full
        cpy #209
        beq _norel
_full   cpy #1
        bne _r
        lda _r+2
        inc a
        dex
        bne _page
_norel
        lda palnow
        sta newpal
        lda HDR+1               ; new colours?
        beq _nopal
        lda palnow
        eor #$f3                ; bank 1 <-> bank 2, sprites stay on 3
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
        phy
        cld
        lda #1
        sta $d019
        lda playing
        beq _in
        lda begun
        beq _go
        lda still
        beq _go
        dec still               ; time stands still too
        bra _in
_go     lda due
        bne _try
        lda acc
        clc
        adc stp
        sta acc
        lda acc+1
        adc stp+1
        sta acc+1
        bcc _in
_try    lda ready
        bne _flip
        lda ended               ; no more pictures? keep counting time
        beq _late
        lda #$42
        sta $d720
        sta $d740
        bra _count
_flip   lda newscr
        sta $d061
        lda newpal
        sta $d070
        sta palnow
        lda $d720               ; (re)start the sound with the picture
        bmi +
        lda #$c2                ; on, looping, 8-bit signed
        sta $d720
        sta $d740
+       lda still
        beq +
        lda #$42                ; no sound until it moves
        sta $d720
        sta $d740
+       lda #0
        sta ready
        inc shown
        bne _count
        inc shown+1
_count  lda #0
        sta due
        sta $d020
        inc vf
        bne +
        inc vf+1
+       lda #1
        sta ticked
        sta begun
        jsr steer
        bra _in
_late   lda #1                  ; not ready: hold picture and sound, red border
        sta due
        lda #$42
        sta $d720
        sta $d740
        lda #$ff
        sta $d020
        inc late
        bne _in
        inc late+1

; ---- the hint arrow
_in     ldx conf
        beq _hint
        lda act+1               ; a new hint takes over at once
        bne _yes
        lda good
        beq _yes
        lda #0
        sta conf
        bra _hint
_yes    dec conf
        ldx confdir
        lda #1                  ; white
        bra _show
_hint   lda opts
        and #K_HINT
        beq _hide
        lda begun
        beq _hide
        lda act+1
        bne _hide
        lda scene
        cmp #S_ATTRACT
        beq _hide
        ldx good
        beq _hide
        lda blinkc
        inc a
        cmp #BLINK
        bcc +
        lda #0
+       sta blinkc
        cmp #BLINK*2/3
        bcs _dark
        lda #7                  ; yellow
_show   sta $d027
        lda shapeof,x           ; 0-4, or 255 for none
        bmi _hide
        tax
        lda arrx,x
        sta $d000
        sta $d002
        lda arrmsb,x
        sta $d010
        lda arry,x
        sta $d001
        sta $d003
        txa
        asl
        clc
        adc #<shapes/64
        sta sprptr
        inc a
        sta sprptr+1
        lda #3
        sta $d015
        bra _inp
_hide   lda #BLINK-1            ; the next arrow starts lit
        sta blinkc
_dark   lda #0
        sta $d015

; ---- joysticks and keyboard
_inp    lda beep
        beq +
        dec beep
        bne +
        lda #$10
        sta $d404
+       lda $dc00
        and $dc01
        eor #$ff
        and #$1f
        sta joy
        lda joyold
        eor #$ff
        and joy                 ; newly pressed
        beq +
        ora edge
        sta edge
        lda settle              ; give the stick a moment to reach a diagonal
        bne +
        lda #3
        sta settle
+       lda joy
        sta joyold
        lda settle
        beq _keys
        dec settle
        bne _keys
        lda joy
        ora edge
        sta eheld
        lda edge
        jsr press
        lda #0
        sta edge
_keys   lda $d610
        beq _x
        sta $d610               ; take it off the queue
        ldx #nkeys-1
-       cmp keytab,x
        beq _key
        dex
        bpl -
        bra _x
_key    lda keyact,x
        bmi _opt
        sta eheld
        jsr press
        bra _x
_opt    and #$7f
        beq _quit
        eor opts
        sta opts
        lda #1
        sta dirty
        bra _x
_quit   lda #1
        sta quit
_x      ply
        plx
        pla
        rti

press   tax                     ; before a clip's first picture, moves don't count
        lda begun
        beq _no
        lda scene
        cmp #S_ATTRACT
        bne +
        txa
        and #J_SWORD|J_START
        beq _no
        ldx #J_START
        stx eheld
+       stx event
_no     rts

; keep the sound within a frame or so of the picture by nudging its speed
steer   lda $d72b
        sta v2+1
        lda $d72a
        sta v2
        lda $d72b
        cmp v2+1
        bne steer
        lda vf
        and #SLOTN-1
        tax
        lda v2
        sec
        sbc sndlo,x
        sta v2
        lda v2+1
        sbc sndhi,x
        bcs +
        sta v2+1                ; behind the ring's start: wrap
        lda v2
        adc #<SPF*SLOTN
        sta v2
        lda v2+1
        adc #>SPF*SLOTN
+       cmp #11                 ; three frames out? jump back into step
        bcc _near
        cmp #20
        bcs _near
        lda sndlo,x
        sta $d72a
        sta $d74a
        lda sndhi,x
        sta $d72b
        sta $d74b
        lda #0
_near   ldy #>FREQ
        ldx #<FREQ              ; A = how far ahead, in 256ths: 0..28
        cmp #15
        bcs _behind
        cmp #6                  ; ahead by more than a frame and a half
        bcc _set
        ldy #>FREQ-120
        ldx #<FREQ-120
        bra _set
_behind cmp #24
        bcs _set
        ldy #>FREQ+110
        ldx #<FREQ+110
_set    stx $d724
        stx $d744
        sty $d725
        sty $d745
        rts
v2      .word 0

keytab  .byte $91,$11,$9d,$1d,$20,$0d,$31,$68,$48,$61,$41,$69,$49,$6f,$4f,$1b,$03
nkeys   = *-keytab
        ;     -   up  dn  -   lf  ul  dl  -   rt  ur  dr
shapeof .byte 255,0,  1,  255,2,  2,  2,  255,3,  3,  3,255,255,255,255,255,4
arrx    .byte <160,<160,30,<290,<160
arrmsb  .byte 0,0,0,3,0
arry    .byte 56,202,129,129,202
        ; bit 7 = switch an option; $80 = end the game
keyact  .byte J_UP,J_DOWN,J_LEFT,J_RIGHT,J_SWORD,J_START,J_START
        .byte $80|K_HINT,$80|K_HINT,$80|K_AUTO,$80|K_AUTO,$80|K_LIVES,$80|K_LIVES,$80|K_RAND,$80|K_RAND,$80,$80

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

sprptr  .byte shapes/64,shapes/64+1,0,0,0,0,0,0
        .cerror (shapes+640) > $4000, "sprite shapes must be in the first 16K"
        .include "arrows.inc"
tenlo   .byte <10000,<1000,<100,10,1
tenhi   .byte >10000,>1000,>100,0,0
        .include "gamedata.inc"

        .align 256
fname                           ; in ASCII (lower case here becomes capitals)
        .text "c00000.dlv",0
        .cerror * > HDR, "code too long"
