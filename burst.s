; v16 Link Mode only. Reserve 030066a0..030066df. BIOS saves r0-r3,ip,lr.
; +0 previous vector, +4 outbound, +8 received, +c ready, +10 phase,
; +14 main completions, +18 telemetry completions, +1c errors,
; +20 peer room, +24 staged visit, +28 peer door token, +2c saved IE bits.
; +30 local token, +34 remaining ticks, +38 IRQ transmit snapshot, +3c native reset seen.
; Door token = visit << 6 | loaded << 5 | route. Tag 51 starts the burst, 52 and 53 follow,
; and the gameplay word is last so it stays latched across a long IRQ.
burst_init:
    ldr r0,=0x03007ffc
    ldr r1,[r0]
    ldr r2,=burst_irq
    cmp r1,r2
    bxeq lr
    ldr r3,=0x04000200
    ldrh ip,[r3]
    and ip,ip,#0xc0
    cmp ip,#0
    bxne lr
    ldr r3,=0x0400010e
    ldrh r3,[r3]
    tst r3,#128
    bxne lr
    str ip,[r4,#0x6cc]
    str r1,[r4,#0x6a0]
    str r2,[r0]
    bx lr

burst_stop:
    ldr r0,=0x030066a0
    ldr r1,[r0]
    cmp r1,#0
    bxeq lr
    ldr r2,=0x04000200
    mov r3,#0
    strh r3,[r2,#8]
    ldr ip,=0x0400010c
    str r3,[ip]
    ldrh r3,[r2]
    bic r3,r3,#0xc0
    ldr ip,[r0,#44]
    orr r3,r3,ip
    strh r3,[r2]
    mov r3,#0xc0
    strh r3,[r2,#2]
    ldr r2,=0x03007ffc
    str r1,[r2]
    bx lr

burst_read:
    ldrh r3,[r5,#0xe8]
    mov r2,#0
    strh r2,[r5,#0xe8]
    ldr r1,[r4,#0x6ac]
    ldr r8,[r4,#0x6a8]
    str r2,[r4,#0x6ac]
    strh r3,[r5,#0xe8]
    bx lr

burst_send:
    ldrh r1,[r5,#0xe8]
    mov r0,#0
    strh r0,[r5,#0xe8]
    ldrh r0,[r5,#0xe0]
    orr r0,r0,#0x80
    strh r0,[r5,#0xe0]
    str r2,[r4,#0x6a4]
    ldr r0,[r4,#0x6b0]
    cmp r0,#0
    bne burst_unlock
    ldr r0,=0x0300002d
    ldrb r0,[r0]
    orr r0,r0,#0x5100
    strh r0,[r5,#10]
    ldr r0,[r4,#0x44]
    cmp r0,#0
    beq burst_unlock
    ldrh r0,[r5,#8]
    and r0,r0,#0x8c
    cmp r0,#8
    ; Allow the guest to finish its early-frame critical section.
    bne burst_unlock
    ldrh r0,[r5,#0xe0]
    orr r0,r0,#64
    strh r0,[r5,#0xe0]
    mov r0,#1
    str r0,[r4,#0x6b0]
    ldr r0,=0x00c0c000
    str r0,[r5,#-20]
burst_unlock:
    strh r1,[r5,#0xe8]
    bx lr

burst_irq:
    ldr r0,=0x04000200
    ldr r1,[r0]
    and r1,r1,r1,lsr #16
    ldr ip,=0x030066a0
    tst r1,#0x80
    bne burst_serial
    tst r1,#0x40
    beq burst_chain
    ; One-shot timer. No free-running clocks while the game is paused.
    ldr r2,=0x0400010c
    mov r3,#0
    str r3,[r2]
    mov r1,#0x40
    strh r1,[r0,#2]
    ldrh r3,[r2,#28]
    and r3,r3,#0x8c
    cmp r3,#8
    ldreq r3,=0x6083
    strheq r3,[r2,#28]
    bne burst_idle
    bx lr
burst_chain:
    ldr pc,[ip]
burst_serial:
    mov r1,#0x80
    strh r1,[r0,#2]
    ldr r2,=0x04000120
    ldrh r3,[r2,#8]
    tst r3,#0x60
    bne burst_bad
    ldr r1,[r2,#4]
    cmn r1,#1
    bne burst_bad
    ; Both endpoints schedule from the two latched words, never SEND.
    ldrh r0,[r2]
    ldrh r1,[r2,#2]
    mov r3,r1,lsr #8
    cmp r3,#255
    beq burst_check_empty
burst_valid:
    mov r3,r0,lsr #8
    cmp r3,#0x51
    blo burst_main
    cmp r3,#0x53
    bhi burst_main
    cmp r3,r1,lsr #8
    bne burst_skip
    ldrh r2,[r2,#8]
    tst r2,#16
    movne r1,r0
    sub r0,r3,#0x50
    and r1,r1,#255
    ; A matched 52 starts a pair. Publish only once, on a matched 53.
    cmp r0,#1
    streq r1,[ip,#32]
    beq burst_invalidate
    cmp r0,#2
    orreq r1,r1,#256
    streq r1,[ip,#36]
    beq burst_count
    ldr r3,[ip,#36]
    tst r3,#256
    andne r3,r3,#255
    orrne r1,r1,r3,lsl #8
    strne r1,[ip,#40]
burst_invalidate:
    mov r3,#0
    str r3,[ip,#36]
burst_count:
    ldr r1,[ip,#24]
    add r1,r1,#1
    str r1,[ip,#24]
    ldr r2,=0x04000120
    b burst_next
burst_skip:
    mov r1,#0
    str r1,[ip,#36]
    sub r0,r3,#0x50
    ldr r1,[ip,#28]
    add r1,r1,#1
    str r1,[ip,#28]
burst_next:
    cmp r0,#3
    beq burst_final
    add r0,r0,#1
    b burst_stage
burst_check_empty:
    ldr r3,=0xffff
    cmp r1,r3
    beq burst_bad
    b burst_valid
burst_main:
    mov r3,r1,lsr #8
    cmp r3,#0x51
    blo burst_pair
    cmp r3,#0x53
    bls burst_bad
burst_pair:
    ldrh r3,[r2,#8]
    tst r3,#16
    strne r0,[ip,#8]
    streq r1,[ip,#8]
    mov r3,#1
    str r3,[ip,#12]
    ldr r3,[ip,#20]
    add r3,r3,#1
    str r3,[ip,#20]
    b burst_idle
burst_final:
    mov r0,#4
    str r0,[ip,#16]
    ldr r1,[ip,#4]
    b burst_queue
burst_stage:
    str r0,[ip,#16]
    ldr r3,=0x03000000
    cmp r0,#1
    ldrbeq r1,[r3,#0x2d]
    cmp r0,#2
.if DESKTOP
    moveq r1,#0
.else
    ldreq r1,[ip,#48]
.endif
    streq r1,[ip,#56]
    moveq r1,r1,lsr #8
    cmp r0,#3
    ldrbeq r1,[ip,#56]
    orr r1,r1,#0x5000
    orr r1,r1,r0,lsl #8
burst_queue:
    strh r1,[r2,#10]
    ldrh r1,[r2,#8]
    tst r1,#4
    bxne lr
    ldrh r1,[r2,#0xe0]
    orr r1,r1,#64
    strh r1,[r2,#0xe0]
    ldr r1,=0x0400010c
    ldr r0,[ip,#16]
    cmp r0,#2
    ldreq r0,=0x00c1fa00
    ldrne r0,=0x00c08000
    str r0,[r1]
    bx lr
burst_bad:
    ldr r1,[ip,#28]
    add r1,r1,#1
    str r1,[ip,#28]
burst_idle:
    mov r0,#0
    str r0,[ip,#36]
    str r0,[ip,#16]
    ldr r2,=0x0400012a
    ldr r1,=0x0300002d
    ldrb r1,[r1]
    orr r1,r1,#0x5100
    strh r1,[r2]
    bx lr
.ltorg
