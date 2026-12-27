; Arena only. +88 mode, +8c clock, +90 X in quarter pixels,
; +94 host send delay / guest freshness, +98 volley latch, +9c hurt flash.
sentinel_init:
    mov r0, #0
    str r0, [r4, #0x8c]
    str r0, [r4, #0x94]
    str r0, [r4, #0x98]
    str r0, [r4, #0x9c]
    mov r0, #0x380
    str r0, [r4, #0x90]
    bx lr

; Host sends 0100 cc rr pppppppp between complete pose and shot pairs.
sentinel_schedule:
    mov r0, #0
    ldr r1, [r4, #8]
    cmp r1, #1
    bxne lr
    ldr r1, [r4, #0x88]
    cmp r1, #0
    bxeq lr
    ldr r1, [r4, #0x70]
    cmp r1, #0
    bxeq lr
    ldr r1, [r4, #0x94]
    cmp r1, #0
    subne r1, r1, #1
    strne r1, [r4, #0x94]
    bxne lr
    mov r1, #3
    str r1, [r4, #0x94]
    ldr r1, [r4, #0x8c]
    ldr r2, [r4, #0x74]
    orr r1, r1, r2, lsl #8
    stmdb sp!, {lr}
    bl sentinel_check
    ldm sp!, {lr}
    orr r1, r1, r2, lsl #10
    orr r1, r1, #0x4000
    strh r1, [r4, #0x1c]
    mov r0, #4
    bx lr

; Fold the round and phase into two check bits.
sentinel_check:
    eor r2, r1, r1, lsr #8
    eor r2, r2, r2, lsr #4
    eor r2, r2, r2, lsr #2
    and r2, r2, #3
    bx lr

sentinel_receive:
    ldr r0, [r4, #8]
    cmp r0, #0x11
    bne combat_return
    ldr r0, [r4, #0x88]
    cmp r0, #0
    beq combat_return
    ldr r0, [r4, #0x70]
    cmp r0, #0
    beq combat_return
    bic r1, r8, #0xf000
    bl sentinel_check
    cmp r2, #0
    bne combat_return
    lsr r0, r8, #8
    and r0, r0, #3
    ldr r1, [r4, #0x74]
    cmp r0, r1
    bne combat_return
; Allow one frame in transit. Reject jumps over six ticks while locked.
    add r0, r8, #1
    and r0, r0, #255
    ldr r1, [r4, #0x94]
    cmp r1, #0
    beq sentinel_lock
    ldr r1, [r4, #0x8c]
    sub r1, r0, r1
    add r1, r1, #6
    and r1, r1, #255
    cmp r1, #0xc
    bhi combat_return

sentinel_lock:
    str r0, [r4, #0x8c]
    mov r0, #0x28
    str r0, [r4, #0x94]
    b combat_return

sentinel_tick:
    ldr r0, [r4, #0x88]
    cmp r0, #0
    bxeq lr
    ldr r0, [r4, #0x70]
    cmp r0, #0
    bxeq lr
    ldr r0, [r4, #0x9c]
    cmp r0, #0
    subne r0, r0, #1
    strne r0, [r4, #0x9c]
    ldr r0, [r4, #8]
    cmp r0, #0x11
    bne sentinel_move
    ldr r0, [r4, #0x94]
    cmp r0, #0
    subne r0, r0, #1
    strne r0, [r4, #0x94]

; Patrol for 64 frames, charge for 32, fire for 32. Reverse each pass.
sentinel_move:
    ldr r0, [r4, #0x8c]
    add r0, r0, #1
    and r0, r0, #255
    str r0, [r4, #0x8c]
    and r1, r0, #0x7f
    cmp r1, #64
    movhi r1, #64
    tst r0, #0x80
    rsbne r1, r1, #64
    mov r2, #0x340
    add r2, r2, r1, lsl #1
    str r2, [r4, #0x90]
    and r0, r0, #0x7f
    cmp r0, #64
    movlo r1, #0
    strlo r1, [r4, #0x98]
    cmp r0, #96
    bxlo lr
; Require a recent pose and (on guest) a live host clock.
    ldr r1, [r4, #0xc]
    cmp r1, #0x28
    bxlo lr
    ldr r1, [r4, #8]
    cmp r1, #0x11
    ldreq r1, [r4, #0x94]
    cmpeq r1, #0
    bxeq lr
    ldr r1, [r4, #0x98]
    cmp r1, #0
    bxne lr
; Allow Morph Ball and jumping above the plasma.
    ldr r3, =0x3001244
    ldrb r1, [r3, #1]
    cmp r1, #0xd
    cmpne r1, #0xe
    bxeq lr
    ldrh r1, [r3, #0x18]
    sub r1, r1, #0x4e0
    cmp r1, #0x90
    bxhi lr
; Test both bolts using absolute distance from the core.
.if V9
    stmfd sp!,{lr}
    bl wave_collision
    ldmfd sp!,{lr}
    cmp r0,#0
    bxeq lr
.else
    ldrh r1, [r3, #0x16]
    subs r1, r1, r2
    rsbmi r1, r1, #0
    sub r0, r0, #96
    add r0, r0, r0, lsl #1
    subs r1, r1, r0, lsl #3
    rsbmi r1, r1, #0
    cmp r1, #0x28
    bxhi lr
.endif
    mov r0, #1
    str r0, [r4, #0x98]
    mov r0, #0xa
    str r0, [r4, #0x9c]
; Local arena energy only. Leave at least one energy and never revive.
    ldr r1, =0x3001310
    ldrh r0, [r1]
    cmp r0, #1
    bxls lr
    subs r0, r0, #0xc
    movls r0, #1
    strh r0, [r1]
.if V9
    b wave_hurt
.endif
    bx lr

sentinel_draw:
    push {r4-r11, lr}
    ldr r7, [r4, #0x90]
.if V9
    mov r5,#0
sentinel_member:
.endif
    ldr r8, [r4, #0x8c]
    and r8, r8, #0x7f
    ldr r9, =0x4ec
    mov r10, r9
    tst r8, #4
    subne r10, r10, #8
    sub r0, r7, #0x20
    mov r1, r10
    mov r2, #0xd
    bl combat_obj
    add r0, r7, #0x20
    mov r1, r10
    mov r2, #0x10
    bl combat_obj
    mov r0, r7
    mov r1, r9
    mov r2, #0xe
    cmp r6, #0
    movne r2, #6
    bl combat_obj
    cmp r8, #64
.if V9
    blo sentinel_next
.else
    blo sentinel_done
.endif
; Pulse the warning at both wings, then travel six pixels per frame.
    cmp r8, #96
    subhs r10, r8, #96
    addhs r10, r10, r10, lsl #1
    lslhs r10, r10, #3
    movlo r10, #0x3c
    mov r11, #0xf
    cmp r8, #96
    bhs sentinel_bolts
    tst r8, #4
    movne r11, #6

sentinel_bolts:
    sub r0, r7, r10
    mov r1, r9
    mov r2, r11
    bl combat_obj
    add r0, r7, r10
    mov r1, r9
    mov r2, r11
    bl combat_obj
    ldr r0, [r4, #0x9c]
.if V9
sentinel_next:
    add r5,r5,#1
    ldr r1,[r4,#0x88]
    sub r1,r1,#1
    cmp r5,r1
    bhs sentinel_members_done
    ldr r7,[r4,#0x90]
    cmp r5,#1
    subeq r7,r7,#224
    addne r7,r7,#224
    b sentinel_member
sentinel_members_done:
    ldr r0,[r4,#0x9c]
.endif
    tst r0, #2
    beq sentinel_done
    ldr r3, =0x3001244
    ldrh r0, [r3, #0x16]
    ldrh r1, [r3, #0x18]
    sub r1, r1, #0x50
    mov r2, #6
    bl combat_obj

sentinel_done:
    pop {r4-r11, lr}
    bx lr
.ltorg
