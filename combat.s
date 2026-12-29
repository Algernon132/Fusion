; v7 Link Mode extension. r4 is 03006000. State offsets (hex):
; 64 pending X, 68 slot cursor, 6c poses to next target report,
; 70 HP, 74 round, 78 guest contribution, 7c flash, 80 target enabled.
; 480..57f local and 580..67f received shots, 16 records of 16 bytes.
; Session resets preserve the native player, render backups and serial latch.
combat_clear:
.if V10
    mov r0,#0
    str r0,[r4,#0xc4]
    str r0,[r4,#0xc8]
    str r0,[r4,#0xcc]
    str r0,[r4,#0xd0]
    str r0,[r4,#0xd4]
    str r0,[r4,#0xd8]
.endif
.if V9
    stmfd sp!,{lr}
    bl wave_leave
    ldmfd sp!,{lr}
.endif
.if V8
    mov r0,#0
    str r0,[r4,#0x88]
    str r0,[r4,#0x8c]
    str r0,[r4,#0x90]
    str r0,[r4,#0x94]
    str r0,[r4,#0x98]
    str r0,[r4,#0x9c]
.endif
    add r0,r4,#0x64
    mov r1,#0
    mov r2,#8
combat_clear_header:
    str r1,[r0],#4
    subs r2,r2,#1
    bne combat_clear_header
    add r0,r4,#0x480
    mov r2,#128
combat_clear_slots:
    str r1,[r0],#4
    subs r2,r2,#1
    bne combat_clear_slots
    bx lr

; Tail call after Y completes. Prefer a due score, then a dirty local slot.
; With no changes, immediately resume 2-word movement updates.
combat_schedule:
    stmfd sp!,{r5-r8,lr}
    ldr r0,[r4,#0x38]
    add r0,r0,#1
    and r0,r0,#3
    str r0,[r4,#0x38]
.if V10
    b route_schedule
.endif
    ldr r0,[r4,#0x80]
    cmp r0,#0
    beq combat_find
    ldr r0,[r4,#0x6c]
    cmp r0,#0
    subne r0,r0,#1
    strne r0,[r4,#0x6c]
    bne combat_find
    mov r0,#8
    str r0,[r4,#0x6c]
    ldr r0,[r4,#8]
    cmp r0,#1
    ldreq r1,[r4,#0x70]
    ldrne r1,[r4,#0x78]
    ldr r2,[r4,#0x74]
    orr r1,r1,r2,lsl #4
.if V9
    ; Include mode and downed state on every absolute report.
    ldr r2,[r4,#0x88]
    orr r1,r1,r2,lsl #6
    ldr r2,[r4,#0xa0]
    orr r1,r1,r2,lsl #9
    bl sentinel_check
    orr r1,r1,r2,lsl #10
.else
    eor r2,r1,#63
.if V8
    ; Repeat the six bits for sentinel HP, complement for practice and guest.
    cmp r0,#1
    ldreq r3,[r4,#0x88]
    cmpeq r3,#1
    moveq r2,r1
.endif
    orr r1,r1,r2,lsl #6
.endif
    orr r1,r1,#0x7000
    strh r1,[r4,#28]
    mov r0,#4
    b combat_scheduled
combat_find:
.if V8
    bl sentinel_schedule
    cmp r0,#4
    beq combat_scheduled
.endif
    ldr r5,[r4,#0x68]
    add r6,r4,#0x480
    mov r7,#16
combat_find_loop:
    add r8,r6,r5,lsl #4
    ldrb r0,[r8,#6]
    cmp r0,#0
    bne combat_pack
    add r5,r5,#1
    and r5,r5,#15
    subs r7,r7,#1
    bne combat_find_loop
    mov r0,#0
    b combat_scheduled
combat_pack:
    mov r0,#0
    strb r0,[r8,#6]
    ldrb r2,[r8,#4]
    cmp r2,#0
    beq combat_remove
    ldrh r0,[r8]
.if V13
    mov r0,r0,lsr #4
.else
    mov r0,r0,lsr #3
.endif
.if V11
    ; Four-room route fits in eight X bits. Bit 8 carries running speed.
    ; Keep 511 reserved for removal even at the far edge.
    ldrb r3,[r8,#10]
    cmp r3,#0
    cmpne r0,#255
    orrlo r0,r0,#256
.endif
    ldrh r1,[r8,#2]
.if V10
    mov r1,r1,lsr #5
    ldrb r3,[r8,#5]
.else
    mov r1,r1,lsr #4
    ldrb r3,[r8,#5]
.endif
    orr r1,r1,r3,lsl #7
    sub r2,r2,#1
    orr r1,r1,r2,lsl #10
    b combat_parity
combat_remove:
    ldr r0,=511
    mov r1,#0
combat_parity:
    orr r0,r0,r5,lsl #9
    add r5,r5,#1
    and r5,r5,#15
    str r5,[r4,#0x68]
    eor r2,r0,r1
    bl combat_fold
    orr r0,r0,r2,lsl #13
    orr r1,r1,#0x6000
    strh r0,[r4,#28]
    strh r1,[r4,#30]
    mov r0,#2
combat_scheduled:
    str r0,[r4,#16]
    ldmfd sp!,{r5-r8,lr}
    bx lr
combat_fold:
    eor r2,r2,r2,lsr #8
    eor r2,r2,r2,lsr #4
    eor r2,r2,r2,lsr #2
    eor r2,r2,r2,lsr #1
    and r2,r2,#1
    bx lr
.ltorg

; An auxiliary word never activates a session or keeps a stale partner alive.
combat_receive:
    stmfd sp!,{r5-r8,lr}
    mov r0,#0
    str r0,[r4,#20]
    ldr r5,[r4,#0x64]
    str r0,[r4,#0x64]
    mov r0,r8,lsr #12
.if V8
    cmp r0,#4
.if V13
    beq enemy_receive
.else
    beq sentinel_receive
.endif
.endif
    cmp r0,#7
.if V10
    beq route_receive
.else
    beq combat_report
.endif
    cmp r0,#6
    beq combat_second
    cmp r8,#0x4000
    orrlo r8,r8,#0x10000
    strlo r8,[r4,#0x64]
    b combat_return
combat_second:
    tst r5,#0x10000
    beq combat_return
    bic r5,r5,#0x10000
    bic r8,r8,#0x6000
    eor r2,r5,r8
    bl combat_fold
    cmp r2,#0
    bne combat_return
    mov r0,r5,lsr #9
    and r0,r0,#15
    add r6,r4,#0x580
    add r6,r6,r0,lsl #4
    mov r0,r5,lsl #23
    mov r0,r0,lsr #23
    ldr r1,=511
    cmp r0,r1
    moveq r1,#0
    streq r1,[r6,#12]
    beq combat_return
.if V11
    and r0,r0,#255
.endif
.if V13
    mov r0,r0,lsl #4
    cmp r0,#4096
.else
    mov r0,r0,lsl #3
    cmp r0,#0xc40
.endif
    bhs combat_return
    and r1,r8,#127
.if V10
    mov r1,r1,lsl #5
    cmp r1,#0xb00
.else
    mov r1,r1,lsl #4
    cmp r1,#0x600
.endif
    bhs combat_return
    add r0,r0,#4
.if V10
.if V11
    add r1,r1,#8
.else
    add r1,r1,#16
.endif
    str r0,[r6]
.else
    add r1,r1,#8
    str r0,[r6]
.endif
    str r1,[r6,#4]
    mov r7,r8,lsr #10
    add r7,r7,#1
    strb r7,[r6,#13]
    ; Bombs use direction 7 for the native blast phase.
    mov r0,r8,lsr #7
    and r0,r0,#7
    strb r0,[r6,#14]
    mov r0,#22
    cmp r7,#4
    moveq r0,#70
    strb r0,[r6,#12]
    mov r0,r8,lsr #7
    and r0,r0,#7
    mov r1,#24
.if V11
    tst r5,#256
    movne r1,#36
.endif
    cmp r7,#3
    moveq r1,#15
    cmp r7,#4
    moveq r1,#0
    mov r2,#0
    cmp r0,#2
    blo combat_sign
    cmp r0,#6
    bhs combat_vertical
    sub r1,r1,r1,lsr #2
    cmp r0,#4
    rsblo r2,r1,#0
    movhs r2,r1
    b combat_sign
combat_vertical:
    cmp r0,#6
    rsbeq r2,r1,#0
    movne r2,r1
    mov r1,#0
combat_sign:
    tst r0,#1
    rsbne r1,r1,#0
    strh r1,[r6,#8]
    strh r2,[r6,#10]
    b combat_return

; 0111 + inverted six-bit payload + two-bit round + absolute four-bit value.
; The host owns HP. Guest repeats cumulative damage rather than individual hits.
combat_report:
.if V9
    bic r1,r8,#0xf000
    bl sentinel_check
    cmp r2,#0
    bne combat_return
    and r1,r8,#15
    mov r2,r8,lsr #4
    and r2,r2,#3
    mov r6,r8,lsr #6
    and r6,r6,#7
    cmp r6,#4
    bhi combat_return
    mov r0,#8
    cmp r6,#3
    addhs r0,r6,r6
    addhs r0,r0,#4
    cmp r1,r0
    bhi combat_return
.else
    and r0,r8,#63
    mov r1,r8,lsr #6
    and r1,r1,#63
    eor r1,r1,r0
.if V8
    mov r6,#0
    cmp r1,#0
    bne sentinel_check_normal
    ldr r5,[r4,#8]
    cmp r5,#0x11
    bne combat_return
    mov r6,#1
    b sentinel_checked
sentinel_check_normal:
.endif
    cmp r1,#63
    bne combat_return
.if V8
sentinel_checked:
.endif
    and r1,r0,#15
    cmp r1,#8
    bhi combat_return
    mov r2,r0,lsr #4
.endif
    ldr r3,[r4,#0x74]
    ldr r5,[r4,#8]
    cmp r5,#1
    beq combat_guest_report
    ldr r0,[r4,#0x80]
    cmp r0,#0
    beq combat_new_round
    cmp r3,r2
    bne combat_new_round
.if V8
    ldr r0,[r4,#0x88]
    cmp r0,r6
    bne combat_return
.endif
.if V9
    bl wave_peer
.endif
    ldr r0,[r4,#0x70]
    cmp r0,r1
    bls combat_return
    sub r0,r0,r1
    bl combat_damage
    b combat_return
combat_new_round:
.if V9
    bl wave_enter
    bl wave_peer
.endif
.if V8
    str r6,[r4,#0x88]
    bl sentinel_init
.endif
    str r2,[r4,#0x74]
    str r1,[r4,#0x70]
    mov r0,#0
    str r0,[r4,#0x78]
    str r0,[r4,#0x7c]
    mov r0,#1
    str r0,[r4,#0x80]
    b combat_return
combat_guest_report:
    cmp r3,r2
    bne combat_return
.if V9
    ldr r0,[r4,#0x88]
    cmp r0,r6
    bne combat_return
    bl wave_peer
.endif
    ldr r0,[r4,#0x78]
    cmp r1,r0
    bls combat_return
    str r1,[r4,#0x78]
    sub r0,r1,r0
    bl combat_damage
combat_return:
    ldmfd sp!,{r5-r8,lr}
    bx lr
combat_damage:
    ldr r1,[r4,#0x70]
    cmp r1,#0
    bxeq lr
    subs r1,r1,r0
    movlo r1,#0
    str r1,[r4,#0x70]
    mov r0,#8
    str r0,[r4,#0x7c]
    mov r0,#0
    str r0,[r4,#0x6c]
    bx lr
.ltorg

; Draw is called after the real player has been restored. Never inject
; remote visuals into the native projectile array or treat them as hits.
combat_draw:
    stmfd sp!,{r4-r11,lr}
    bl link_badge
.if V10
    ldr r0,[r4,#0xd0]
    cmp r0,#0
    beq combat_draw_done
.endif
    ldr r0,[r4,#0x40]
.if DESKTOP
    ; The serial pose latch may be empty after a direct room crossing.
    cmp r0,#0
    ldreq r0,[r4,#0xec]
    andeq r0,r0,#0x10000000
.endif
    cmp r0,#0
    beq combat_draw_done
    ldr r0,[r4,#0x34]
    cmp r0,#4
    bne combat_draw_done
    ldr r0,[r4,#8]
    cmp r0,#1
    bne combat_scan
.if V10
    b combat_scan
.else
    ldr r0,=0x030011ec
.endif
    ldrh r0,[r0]
    and r0,r0,#12
    cmp r0,#4
    bne combat_scan
    ; Select starts a new eight-point practice round. Start+Select still exits.
.if V8
    ; L + Select chooses the sentinel.
    ldr r0,=0x030011e8
    ldrh r0,[r0]
    mov r0,r0,lsr #9
    and r0,r0,#1
.if V9
    ldr r1,=0x030011e8
    ldrh r1,[r1]
    tst r1,#256
    movne r0,#2
    mov r6,r0
    bl wave_enter
    mov r0,r6
.endif
    str r0,[r4,#0x88]
    bl sentinel_init
.endif
    ldr r0,[r4,#0x74]
    add r0,r0,#1
    and r0,r0,#3
    str r0,[r4,#0x74]
    mov r0,#1
    str r0,[r4,#0x80]
    mov r0,#8
    str r0,[r4,#0x70]
    mov r0,#0
    str r0,[r4,#0x78]
    str r0,[r4,#0x7c]
    str r0,[r4,#0x6c]
combat_scan:
.if V9
    bl wave_tick
.endif
.if V8
    bl sentinel_tick
.endif
    ; Read the primary native slot only, excluding spread children and trails.
    ; Local record: x,y, kind, direction, dirty, hit, refresh countdown, age.
    ldr r5,=0x03000960
    add r6,r4,#0x480
    mov r7,#16
combat_scan_loop:
    ldrb r0,[r5]
    tst r0,#1
    beq combat_absent
    ldrb r8,[r5,#15]
    cmp r8,#10
    moveq r8,#3
    beq combat_live
    cmp r8,#16
    moveq r8,#4
    beq combat_live
    ldrb r0,[r5,#19]
    cmp r0,#0
    bne combat_absent
    cmp r8,#1
    movls r8,#1
    bls combat_live
    sub r8,r8,#5
    cmp r8,#1
    bhi combat_absent
    mov r8,#2
combat_live:
    ldrh r9,[r5,#10]
    ldrh r10,[r5,#8]
.if V11
.if V13
    cmp r9,#4096
.else
    cmp r9,#2048
.endif
.else
    cmp r9,#0xc40
.endif
    bhs combat_absent
.if V10
    cmp r10,#0xb00
.else
    cmp r10,#0x600
.endif
    bhs combat_absent
    ldrb r0,[r6,#4]
    cmp r0,r8
    bne combat_spawn
    cmp r8,#4
    beq combat_refresh
    ldrb r0,[r6,#9]
    ldrb r1,[r5,#30]
    cmp r1,r0
    blo combat_spawn
combat_refresh:
    ldrb r0,[r6,#8]
    subs r0,r0,#1
    strbne r0,[r6,#8]
    bne combat_store
    b combat_dirty
combat_spawn:
.if V11
    ; Horizontal Power Beam inherits run speed at launch.
    mov r0,#0
    cmp r8,#1
    ldrbeq r1,[r5,#16]
    cmpeq r1,#1
    ldreq r1,=0x03001245
    ldrbeq r1,[r1]
    cmpeq r1,#3
    moveq r0,#1
    strb r0,[r6,#10]
.endif
    mov r0,#0
    strb r0,[r6,#7]
combat_dirty:
    mov r0,#1
    strb r0,[r6,#6]
    mov r0,#10
    cmp r8,#4
    moveq r0,#30
    strb r0,[r6,#8]
combat_store:
    strh r9,[r6]
    strh r10,[r6,#2]
    strb r8,[r6,#4]
    ldrb r0,[r5,#30]
    strb r0,[r6,#9]
    ldrb r0,[r5,#16]
    ldrb r1,[r5]
    tst r1,#0x40
    moveq r1,#1
    movne r1,#0
    cmp r0,#2
    addeq r1,r1,#2
    cmp r0,#3
    addeq r1,r1,#4
    cmp r0,#4
    moveq r1,#6
    cmp r0,#5
    moveq r1,#7
    cmp r8,#4
    bne combat_set_direction
    ldrb r0,[r5]
    tst r0,#4
    moveq r1,#0
    movne r1,#7
    ldrb r0,[r6,#5]
    cmp r0,r1
    movne r0,#1
    strbne r0,[r6,#6]
combat_set_direction:
    strb r1,[r6,#5]
    bl combat_hit
    b combat_scan_next
combat_absent:
    ldrb r0,[r6,#4]
    cmp r0,#0
    movne r0,#1
    strbne r0,[r6,#6]
    mov r0,#0
    strb r0,[r6,#4]
combat_scan_next:
    add r5,r5,#32
    add r6,r6,#16
    subs r7,r7,#1
    bne combat_scan_loop

    add r5,r4,#0x580
.if DESKTOP
    ; A complete render-only batch replaces all predictions, including clears.
    ldr r0,[r4,#0x698]
    cmp r0,#0
    beq desktop_fx_ready
    ; Discard superseded predictions so switching back cannot revive an old shot.
    mov r6,#16
    mov r0,#0
desktop_drop_prediction:
    strb r0,[r5,#12]
    add r5,r5,#16
    subs r6,r6,#1
    bne desktop_drop_prediction
    add r5,r4,#0x700
    mov r0,#0
    str r0,[r4,#0x698]
desktop_fx_ready:
.endif
    mov r6,#16
combat_fx_loop:
    ldrb r0,[r5,#12]
    cmp r0,#0
    beq combat_fx_next
    sub r0,r0,#1
    strb r0,[r5,#12]
    ldr r0,[r5]
    ldr r1,[r5,#4]
    ldrb r2,[r5,#13]
    cmp r2,#4
    beq combat_bomb
.if V11
    cmp r2,#1
    bne combat_other_fx
    bl native_power_obj
    b combat_move
combat_other_fx:
.endif
    bl combat_obj
    ; Add a directional trail on the last sampled trajectory.
    ldr r0,[r5]
    ldr r1,[r5,#4]
    ldrsh r2,[r5,#8]
    sub r0,r0,r2
    ldrsh r2,[r5,#10]
    sub r1,r1,r2
    ldrb r2,[r5,#13]
    add r2,r2,#9
    bl combat_obj
    b combat_move
combat_bomb:
    sub r1,r1,#14
    ldrb r3,[r5,#14]
    cmp r3,#7
    bne combat_bomb_draw
    mov r2,#6
    bl combat_obj
    mov r7,#4
combat_blast:
    ldr r0,[r5]
    ldr r1,[r5,#4]
    sub r1,r1,#14
    tst r7,#1
    addne r0,r0,#36
    subeq r0,r0,#36
    tst r7,#2
    addne r1,r1,#36
    subeq r1,r1,#36
    mov r2,#3
    bl combat_obj
    subs r7,r7,#1
    bne combat_blast
    b combat_fx_next
combat_bomb_draw:
    bl combat_obj
combat_move:
    ldr r0,[r5]
    ldrsh r1,[r5,#8]
    add r0,r0,r1
    str r0,[r5]
    ldr r0,[r5,#4]
    ldrsh r1,[r5,#10]
    add r0,r0,r1
    str r0,[r5,#4]
combat_fx_next:
    add r5,r5,#16
    subs r6,r6,#1
    bne combat_fx_loop
.if V9
    bl wave_hud
.endif

    ldr r5,[r4,#0x70]
    ldr r6,[r4,#0x7c]
    cmp r6,#0
    subne r6,r6,#1
    strne r6,[r4,#0x7c]
    cmp r5,#0
    bne combat_target
    cmp r6,#0
    beq combat_draw_done
    ; Break into four sparks on a knockout.
    rsb r7,r6,#8
    mov r7,r7,lsl #3
    mov r8,#4
combat_spark:
.if V8
    ldr r0,[r4,#0x90]
    mov r1,#1280
    sub r1,r1,#20
    tst r8,#1
.else
    mov r0,#896
    mov r1,#1280
    sub r1,r1,#20
    tst r8,#1
.endif
    addne r0,r0,r7
    subeq r0,r0,r7
    tst r8,#2
    addne r1,r1,r7
    subeq r1,r1,r7
    mov r2,#1
    bl combat_obj
    subs r8,r8,#1
    bne combat_spark
    b combat_draw_done
combat_target:
.if V8
    ldr r0,[r4,#0x88]
    cmp r0,#0
    beq practice_target
    bl sentinel_draw
    b combat_meter
practice_target:
.endif
    mov r0,#896
    mov r1,#1280
    sub r1,r1,#20
    cmp r6,#0
    moveq r2,#5
    movne r2,#6
    bl combat_obj
combat_meter:
.if V9
    ; Four, five or six segments for 8, 10 or 12 points.
    ldr r7,[r4,#0x88]
    cmp r7,#2
    movlo r7,#2
    add r7,r7,#2
.endif
    ; Each segment shows two HP, half-filled for odd values.
    mov r6,#0
combat_bar:
.if V8
    ldr r0,[r4,#0x90]
.if V9
    sub r0,r0,r7,lsl #4
    add r0,r0,#16
.else
    sub r0,r0,#48
.endif
.else
    mov r0,#848
.endif
    add r0,r0,r6,lsl #5
    mov r1,#1168
    cmp r5,#2
    movge r2,#7
    movlt r2,#9
    cmp r5,#1
    moveq r2,#8
    bl combat_obj
    sub r5,r5,#2
    add r6,r6,#1
.if V9
    cmp r6,r7
.else
    cmp r6,#4
.endif
    blo combat_bar
combat_draw_done:
    ldmfd sp!,{r4-r11,lr}
    bx lr
.ltorg

; World-space target at the mid-point of the two spawn positions.
; Only the shooter's live native primary slot can score. One hit per slot life.
combat_hit:
.if V9
    ldr r0,[r4,#0xa0]
    cmp r0,#0
    bxne lr
.endif
    ldr r0,[r4,#0x70]
    cmp r0,#0
    bxeq lr
    ldrb r0,[r6,#7]
    cmp r0,#0
    bxne lr
    mov r2,#28
    cmp r8,#4
    bne combat_bounds
    ldrb r0,[r5]
    tst r0,#4
    bxeq lr
    mov r2,#100
combat_bounds:
.if V8
    ldr r0,[r4,#0x90]
    sub r0,r9,r0
.if V9
    stmfd sp!,{lr}
    bl wave_nearest
    ldmfd sp!,{lr}
.endif
.else
    sub r0,r9,#896
.endif
    cmp r0,#0
    rsbmi r0,r0,#0
    cmp r0,r2
    bxhi lr
    sub r0,r10,#1280
    add r0,r0,#20
    cmp r0,#0
    rsbmi r0,r0,#0
    cmp r0,r2
    bxhi lr
    mov r0,#1
    strb r0,[r6,#7]
    cmp r8,#2
    moveq r0,#3
    movhi r0,#2
    ldr r1,[r4,#8]
    cmp r1,#1
    beq combat_damage
    ldr r1,[r4,#0x78]
    add r1,r1,r0
.if V9
    ldr r2,[r4,#0x88]
    cmp r2,#2
    movlo r2,#2
    add r2,r2,r2
    add r2,r2,#4
    cmp r1,r2
    movhi r1,r2
.else
    cmp r1,#8
    movhi r1,#8
.endif
    str r1,[r4,#0x78]
    mov r1,#0
    str r1,[r4,#0x6c]
    bx lr

; World coordinates in quarter pixels. Clip before masking hardware positions.
combat_obj:
    ldr r3,=0x03001228
    ldrh ip,[r3]
    sub r0,r0,ip
    ldrh ip,[r3,#2]
    sub r1,r1,ip
    mov r0,r0,asr #2
    mov r1,r1,asr #2
    sub r0,r0,#4
    sub r1,r1,#4
    cmn r0,#7
    bxlt lr
    cmp r0,#240
    bxge lr
    cmn r1,#7
    bxlt lr
    cmp r1,#160
    bxge lr
    ldr r3,=0x030011ee
    ldrb ip,[r3]
    cmp ip,#120
    bxhs lr
    stmfd sp!,{r4,lr}
    ldr r4,=0x03000de8
    add r4,r4,ip,lsl #3
    add ip,ip,#1
    strb ip,[r3]
    and r1,r1,#255
    strh r1,[r4]
    mov r0,r0,lsl #23
    mov r0,r0,lsr #23
.if V8
    ; Mirror the left wing for the right side.
    cmp r2,#16
    orreq r0,r0,#0x1000
    moveq r2,#13
.endif
    strh r0,[r4,#2]
    ldr r0,=0xe3ef
    add r0,r0,r2
    strh r0,[r4,#4]
    ldmfd sp!,{r4,lr}
    bx lr
.ltorg

; Isolated chamber OBJ tiles 1008..1019 (through 1022 in v8), OBJ palette 14. Once per room.
combat_upload:
    stmfd sp!,{r4,lr}
    bl badge_upload
.if V9
    bl wave_upload
.endif
    ldmfd sp!,{r4,lr}
    ldr r0,[r4,#0x84]
    cmp r0,#0
    bxne lr
    mov r0,#1
    str r0,[r4,#0x84]
    adr r0,combat_tiles
    ldr r1,=0x06017e00
.if V8
    mov r2,#120
.else
    mov r2,#96
.endif
combat_tile_loop:
    ldr r3,[r0],#4
    str r3,[r1],#4
    subs r2,r2,#1
    bne combat_tile_loop
    ldmia r0,{r0-r3}
    stmfd sp!,{r4,lr}
    ldr r4,=0x050003c0
    stmia r4,{r0-r3}
.if V8
    ldr r0,=0x7b5b656d
    ldr r1,=0x109f2810
    str r0,[r4,#16]
    str r1,[r4,#20]
.endif
    ldmfd sp!,{r4,lr}
    bx lr
.align 2
combat_tiles:
    ; Beam, charged beam, missile, bomb
    .word 0,0,0x00222200,0x02111120,0x02111120,0x00222200,0,0
    .word 0x00033000,0x00322300,0x03211230,0x32111123,0x32111123,0x03211230,0x00322300,0x00033000
    .word 0,0x00044000,0x00411400,0x44111144,0x44111144,0x00411400,0x00044000,0
    .word 0,0x00444400,0x04222240,0x04211240,0x04211240,0x04222240,0x00444400,0
    ; Practice core, impact flash and health segments
    .word 0x00666600,0x06444460,0x64555546,0x64511546,0x64511546,0x64555546,0x06444460,0x00666600
    .word 0x00111100,0x01444410,0x14111141,0x14111141,0x14111141,0x14111141,0x01444410,0x00111100
    .word 0,0,0x66666666,0x67776777,0x67776777,0x66666666,0,0
    .word 0,0,0x66666666,0x65556777,0x65556777,0x66666666,0,0
    .word 0,0,0x66666666,0x65556555,0x65556555,0x66666666,0,0
    ; Beam, charge and missile trails
    .word 0,0,0x00022000,0x00211200,0x00211200,0x00022000,0,0
    .word 0,0x00033000,0x00322300,0x03211230,0x03211230,0x00322300,0x00033000,0
    .word 0,0,0x00044000,0x00411400,0x00411400,0x00044000,0,0
.if V8
    ; 1020..1022: wing, armored core, plasma. Tile 1023 is the badge.
    .word 0x00000660,0x00666986,0x66988986,0x89811960,0x99988600,0x66839600,0x00636000,0x00060000
    .word 0x00666600,0x06988960,0x69833896,0x68311386,0x68311386,0x69833896,0x06988960,0x00666600
    .word 0x000aa000,0x00abba00,0x0ab44ba0,0xab4114ba,0xab4114ba,0x0ab44ba0,0x00abba00,0x000aa000
.endif
    .short 0,0x7fff,0x7fe0,0x7c1f,0x02df,0x2513,0x0c42,0x43ec
.ltorg

.if V11
; Use the game's resident beam graphics and OBJ palette 2. This is a
; render-only object in the receiving camera, never a native damage slot.
native_power_obj:
    stmfd sp!,{r4-r8,lr}
    ldr r3,=0x03001228
    ldrh ip,[r3]
    sub r0,r0,ip
    ldrh ip,[r3,#2]
    sub r1,r1,ip
    mov r0,r0,asr #2
    mov r1,r1,asr #2
    ldrb r6,[r5,#14]
    mov r7,#0
    mov r8,#0
    ldr r2,=0x2880
    ldrb r3,[r5,#12]
    cmp r6,#2
    bhs power_not_horizontal
    mov r7,#0x4000
    cmp r6,#0
    moveq r8,#0x1000
    sub r0,r0,#8
    sub r1,r1,#4
    tst r3,#4
    addne r2,r2,#32
    b power_screen
power_not_horizontal:
    cmp r6,#6
    blo power_diagonal
    mov r7,#0x8000
    cmp r6,#7
    moveq r8,#0x2000
    sub r0,r0,#4
    sub r1,r1,#8
    add r2,r2,#2
    b power_animation
power_diagonal:
    mov r8,#0x4000
    tst r6,#1
    orreq r8,r8,#0x1000
    cmp r6,#4
    orrhs r8,r8,#0x2000
    sub r0,r0,#8
    sub r1,r1,#8
    add r2,r2,#3
power_animation:
    tst r3,#4
    addne r2,r2,#8
power_screen:
    cmn r0,#15
    blt power_done
    cmp r0,#240
    bge power_done
    cmn r1,#15
    blt power_done
    cmp r1,#160
    bge power_done
    ldr r3,=0x030011ee
    ldrb ip,[r3]
    cmp ip,#120
    bhs power_done
    ldr r4,=0x03000de8
    add r4,r4,ip,lsl #3
    add ip,ip,#1
    strb ip,[r3]
    and r1,r1,#255
    orr r1,r1,r7
    strh r1,[r4]
    mov r0,r0,lsl #23
    orr r0,r8,r0,lsr #23
    strh r0,[r4,#2]
    strh r2,[r4,#4]
power_done:
    ldmfd sp!,{r4-r8,lr}
    bx lr
.ltorg
.endif
