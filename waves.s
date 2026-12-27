; v9. Modes 0/1 retain practice and single sentinel, 2..4 are waves.
; IWRAM +a0 local down, a4 peer down, a8 rescue frames, ac rest frames,
; b0 saved arena energy, b4 latest peer status lifetime, b8 invulnerability.
wave_leave:
    ldr r0,[r4,#0xb0]
    cmp r0,#0
    ldrne r3,=0x03001310
    strhne r0,[r3]
    mov r0,#0
    str r0,[r4,#0xb0]
    str r0,[r4,#0xa0]
    str r0,[r4,#0xa4]
    str r0,[r4,#0xa8]
    str r0,[r4,#0xac]
    str r0,[r4,#0xb4]
    str r0,[r4,#0xb8]
    bx lr

; Enter from host selection or a checked new host epoch. Preserve r1,r2.
wave_enter:
    cmp r6,#2
    blo wave_leave
    mov r0,#0
    str r0,[r4,#0xac]
    str r0,[r4,#0xb4]
    ldr r3,=0x03001310
    ldr ip,[r4,#0xb0]
    cmp ip,#0
    bne wave_existing
    ldrh ip,[r3]
    str ip,[r4,#0xb0]
    b wave_reset
wave_existing:
    cmp r6,#2
    beq wave_reset
    ldr ip,[r4,#0xa0]
    cmp ip,#0
    bxne lr
    ldrh ip,[r3]
    add ip,ip,#12
    cmp ip,#36
    movhi ip,#36
    strh ip,[r3]
    bx lr
wave_reset:
    str r0,[r4,#0xa0]
    str r0,[r4,#0xa4]
    str r0,[r4,#0xa8]
    str r0,[r4,#0xb8]
    mov r0,#36
    strh r0,[r3]
    bx lr

wave_peer:
    cmp r6,#2
    bxlo lr
    mov r0,r8,lsr #9
    and r0,r0,#1
    str r0,[r4,#0xa4]
    mov r0,#52
    str r0,[r4,#0xb4]
    bx lr

; Downed players can still use the arena reset, mode and exit chords.
wave_controls:
    ldr r0,[r4,#0xa0]
    cmp r0,#0
    bxeq lr
    ldr r0,=0x030011e8
    ldr r1,=0x30c
    ldrh r2,[r0]
    and r2,r2,r1
    strh r2,[r0]
    ldrh r2,[r0,#4]
    and r2,r2,r1
    strh r2,[r0,#4]
    bx lr

wave_hurt:
    cmp r0,#1
    bxne lr
    ldr r0,[r4,#0x88]
    cmp r0,#2
    bxlo lr
    mov r0,#1
    str r0,[r4,#0xa0]
    mov r0,#0
    str r0,[r4,#0x6c]
    str r0,[r4,#0xb4]
    bx lr

wave_tick:
    ldr r0,[r4,#0x88]
    cmp r0,#2
    bxlo lr
    stmfd sp!,{r5-r8,lr}
    ldr r1,[r4,#0xb8]
    cmp r1,#0
    subne r1,r1,#1
    strne r1,[r4,#0xb8]
    ldr r1,[r4,#0xb4]
    cmp r1,#0
    subne r1,r1,#1
    strne r1,[r4,#0xb4]
    beq wave_cancel
    ldr r1,[r4,#12]
    cmp r1,#40
    blo wave_cancel
    ldr r5,[r4,#0xa0]
    ldr r6,[r4,#0xa4]
    add r7,r5,r6
    cmp r7,#1
    bne wave_cancel
    ; Compare the latest accepted pose, excluding facing and aim flags.
    bl wave_partner
    ldr r3,=0x03001244
    ldrh r2,[r3,#0x16]
    sub r0,r0,r2
    add r0,r0,#96
    cmp r0,#192
    bhi wave_cancel
    ldrh r2,[r3,#0x18]
    sub r1,r1,r2
    add r1,r1,#64
    cmp r1,#128
    bhi wave_cancel
    ldr r0,[r4,#0xa8]
    cmp r0,#45
    addlo r0,r0,#1
    str r0,[r4,#0xa8]
    cmp r0,#45
    blo wave_progress
    cmp r5,#0
    beq wave_progress
    ldr r1,=0x03001310
    mov r0,#24
    strh r0,[r1]
    mov r0,#90
    str r0,[r4,#0xb8]
    mov r0,#0
    str r0,[r4,#0xa0]
    str r0,[r4,#0x6c]
wave_cancel:
    mov r0,#0
    str r0,[r4,#0xa8]
wave_progress:
    ; Advance only after the host sees a clear and a living team.
    ldr r0,[r4,#8]
    cmp r0,#1
    bne wave_return
    ldr r0,[r4,#0x88]
    cmp r0,#4
    bhs wave_return
    ldr r1,[r4,#0x70]
    ldr r2,[r4,#0xa0]
    orr r1,r1,r2
    ldr r2,[r4,#0xa4]
    orrs r1,r1,r2
    bne wave_return
    ldr r1,[r4,#0xb4]
    cmp r1,#0
    beq wave_return
    ldr r1,[r4,#0xac]
    add r1,r1,#1
    str r1,[r4,#0xac]
    cmp r1,#72
    blo wave_return
    add r6,r0,#1
    bl wave_enter
    str r6,[r4,#0x88]
    bl sentinel_init
    ldr r0,[r4,#0x74]
    add r0,r0,#1
    and r0,r0,#3
    str r0,[r4,#0x74]
    add r0,r6,r6
    add r0,r0,#4
    str r0,[r4,#0x70]
    mov r0,#0
    str r0,[r4,#0x78]
    str r0,[r4,#0x6c]
wave_return:
    ldmfd sp!,{r5-r8,lr}
    bx lr

wave_partner:
    ldrh r0,[r4,#40]
    bic r0,r0,#0xf000
    ldrh r1,[r4,#42]
    bic r1,r1,#0xf800
    bx lr

; A primary shot can damage the shared shield through any one member.
wave_nearest:
    ldr r1,[r4,#0x88]
    cmp r1,#3
    bxlo lr
    cmn r0,#112
    addlt r0,r0,#224
    cmp r1,#4
    bxlo lr
    cmp r0,#112
    subgt r0,r0,#224
    bx lr

; Test both bolts from each emitter. The common latch limits burst damage.
wave_collision:
    stmfd sp!,{r5-r8,lr}
    ldr r1,[r4,#0xb8]
    cmp r1,#0
    bne wave_miss
    ldrh r5,[r3,#0x16]
    sub r5,r5,r2
    sub r0,r0,#96
    add r0,r0,r0,lsl #1
    mov r6,r0,lsl #3
    ldr r7,[r4,#0x88]
    mov r8,#2
    mov r1,r5
wave_bolt:
    cmp r1,#0
    rsbmi r1,r1,#0
    sub r1,r1,r6
    add r1,r1,#40
    cmp r1,#80
    movls r0,#1
    bls wave_result
    cmp r8,r7
    bhs wave_miss
    cmp r8,#2
    addeq r1,r5,#224
    subne r1,r5,#224
    add r8,r8,#1
    b wave_bolt
wave_miss:
    mov r0,#0
wave_result:
    ldmfd sp!,{r5-r8,lr}
    bx lr
.ltorg

; UI tiles 987..1007 share the combat palette. Signed indices relative to
; tile 1007 let combat_obj retain its clipping and OAM limits.
wave_upload:
    ldr r0,[r4,#0x84]
    cmp r0,#0
    bxne lr
    adr r0,wave_tiles
    ldr r1,=0x06017b60
    mov r2,#168
wave_copy:
    ldr r3,[r0],#4
    str r3,[r1],#4
    subs r2,r2,#1
    bne wave_copy
    bx lr

wave_hud:
    ldr r0,[r4,#0x88]
    cmp r0,#2
    bxlo lr
    stmfd sp!,{r5-r11,lr}
    mov r5,r0
    ldr r6,=0x03001228
    ldrh r7,[r6]
    ldrh r8,[r6,#2]
    add r7,r7,#416
    add r8,r8,#96
    ldr r9,[r4,#0xa0]
    ldr r10,[r4,#0xa4]
    add r0,r9,r10
    cmp r0,#2
    adreq r11,wave_ko
    beq wave_word
    cmp r0,#1
    bne wave_label
    bl wave_partner
    cmp r9,#0
    ldrne r3,=0x03001244
    ldrhne r0,[r3,#0x16]
    ldrhne r1,[r3,#0x18]
    mov r9,r0
    sub r10,r1,#176
    mov r1,r10
    mov r2,#0
    bl combat_obj
    ldr r3,[r4,#0xa8]
    cmp r3,#0
    beq wave_help
    mov r0,r9
    sub r1,r10,#28
    mov r2,#8
    cmp r3,#23
    movhs r2,#7
    bl combat_obj
wave_help:
    adr r11,wave_sos
    b wave_word
wave_label:
    ldr r0,[r4,#0x70]
    cmp r0,#0
    bne wave_live
    cmp r5,#4
    adreq r11,wave_win
    adrne r11,wave_clear
    b wave_word
wave_live:
    adr r11,wave_number
wave_word:
    ldrsb r2,[r11],#1
    cmp r2,#127
    beq wave_hud_done
    cmp r2,#126
    subeq r2,r5,#16
    mov r0,r7
    mov r1,r8
    bl combat_obj
    add r7,r7,#32
    b wave_word
wave_hud_done:
    ldmfd sp!,{r5-r11,lr}
    bx lr
wave_number:
    .byte -15,126,-11,-12,127
wave_clear:
    .byte -10,-9,-8,-7,-6,127
wave_sos:
    .byte -5,-17,-16,-4,127
wave_ko:
    .byte -1,-3,127
wave_win:
    .byte -20,-19,-18,127
.align 2
.ltorg
wave_tiles:
    .word 0x4666460,0x4666460,0x4666460,0x4646460,0x4646460,0x4646460,0x6464660,0x6666660 ; W
    .word 0x4444460,0x6646660,0x6646660,0x6646660,0x6646660,0x6646660,0x4444460,0x6666660 ; I
    .word 0x4666460,0x4664460,0x4664460,0x4646460,0x4466460,0x4466460,0x4666460,0x6666660 ; N
    .word 0xbbbbb60,0x6666b60,0x6666b60,0x6bbbb60,0x6666b60,0x6666b60,0xbbbbb60,0x6666660 ; E
    .word 0x6666b60,0x6666b60,0x6666b60,0x6666b60,0x6666b60,0x6666b60,0xbbbbb60,0x6666660 ; L
    .word 0x2666260,0x2666260,0x2666260,0x2626260,0x2626260,0x2626260,0x6262660,0x6666660 ; W
    .word 0x6616660,0x6611660,0x6616660,0x6616660,0x6616660,0x6616660,0x6111660,0x6666660 ; 1
    .word 0x6111660,0x1666160,0x1666660,0x6116660,0x6661660,0x6666160,0x1111160,0x6666660 ; 2
    .word 0x6111160,0x1666660,0x1666660,0x6111660,0x1666660,0x1666660,0x6111160,0x6666660 ; 3
    .word 0x1666660,0x1666660,0x6166660,0x6616660,0x6661660,0x6666160,0x6666160,0x6666660 ; /
    .word 0x7777660,0x6666760,0x6666760,0x6666760,0x6666760,0x6666760,0x7777660,0x6666660 ; C
    .word 0x6666760,0x6666760,0x6666760,0x6666760,0x6666760,0x6666760,0x7777760,0x6666660 ; L
    .word 0x7777760,0x6666760,0x6666760,0x6777760,0x6666760,0x6666760,0x7777760,0x6666660 ; E
    .word 0x6777660,0x7666760,0x7666760,0x7777760,0x7666760,0x7666760,0x7666760,0x6666660 ; A
    .word 0x6777760,0x7666760,0x7666760,0x6777760,0x6676760,0x6766760,0x7666760,0x6666660 ; R
    .word 0xb666b60,0xb666b60,0xb666b60,0xbbbbb60,0xb666b60,0xb666b60,0xb666b60,0x6666660 ; H
    .word 0x6bbbb60,0xb666b60,0xb666b60,0x6bbbb60,0x6666b60,0x6666b60,0x6666b60,0x6666660 ; P
    .word 0x6bbb660,0xb666b60,0xb666b60,0xb666b60,0xb666b60,0xb666b60,0x6bbb660,0x6666660 ; O
    .word 0x66b6660,0x66b6660,0x66b6660,0x66b6660,0x66b6660,0x6666660,0x66b6660,0x6666660 ; !
    .word 0xb666b60,0x6b66b60,0x66b6b60,0x666bb60,0x66b6b60,0x6b66b60,0xb666b60,0x6666660 ; K
    .word 0x6666660,0x66bb660,0x66bb660,0xbbbbbb0,0xbbbbbb0,0x66bb660,0x66bb660,0x6666660 ; +
