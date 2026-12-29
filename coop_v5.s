; Experimental v5 serial/session runtime.
; IWRAM additions: 34 session state, 38 TX sequence, 3c RX sequence,
; 40 RX sequence-valid, 44 may start, 48 pose accepted, 4c prior state,
; 50/54 smoothed render coordinates,
; 58 smoothing-initialized flag.
; States: 1 HELLO, 2 READY, 3 WELCOME, 4 ACTIVE, 5 INCOMPATIBLE.
; Distinct negotiation tokens prevent decoding an old aim as animation.
.if V7
.if V8
.if V9
.equ HELLO,0x5e01
.equ READY,0x5e02
.equ WELCOME,0x5e03
.else
.if V10
.if V11
.if V12
.if V13
.if V14_BASE
.if V15
.if V16
.equ HELLO,0x5f71
.equ READY,0x5f72
.equ WELCOME,0x5f73
.else
.equ HELLO,0x5f51
.equ READY,0x5f52
.equ WELCOME,0x5f53
.endif
.else
.equ HELLO,0x5f41
.equ READY,0x5f42
.equ WELCOME,0x5f43
.endif
.else
.equ HELLO,0x5f31
.equ READY,0x5f32
.equ WELCOME,0x5f33
.endif
.else
.equ HELLO,0x5f21
.equ READY,0x5f22
.equ WELCOME,0x5f23
.endif
.else
.equ HELLO,0x5f11
.equ READY,0x5f12
.equ WELCOME,0x5f13
.endif
.else
.equ HELLO,0x5f01
.equ READY,0x5f02
.equ WELCOME,0x5f03
.endif
.else
.equ HELLO,0x5d01
.equ READY,0x5d02
.equ WELCOME,0x5d03
.endif
.endif
.else
.equ HELLO,0x5c01
.equ READY,0x5c02
.equ WELCOME,0x5c03
.endif
    b link_poll_v5
    b combat_draw
    b combat_upload
.if V10
    b route_tick
.if V16
    b burst_stop
.endif
.endif
.else
.if V6
.equ HELLO,0x5b01
.equ READY,0x5b02
.equ WELCOME,0x5b03
.else
.equ HELLO,0x5a01
.equ READY,0x5a02
.equ WELCOME,0x5a03
.endif
.endif
link_poll_v5:
    stmfd sp!,{r4-r8,lr}
    ldr r4,=0x03006000
    str r3,[r4,#0x44]
.if V16
    bl burst_init
    ldr r0,[r4,#0x6a0]
    cmp r0,#0
    beq v5_done
.endif
    ldr r5,=0x04000120
    ldr r6,=0x03001244
    ldrh r0,[r5,#8]
    and r1,r0,#0x7000
    cmp r1,#0x6000
    beq v5_configured
    mov r0,#0
    strh r0,[r5,#0x14]
    ldrh r0,[r5,#0xe0]
    bic r0,r0,#0x80
    strh r0,[r5,#0xe0]
    ldr r0,=0x6003
    strh r0,[r5,#8]
    mov r0,#0
    str r0,[r4,#8]
.if V7
    bl combat_clear
    mov r0,#0
.endif
    str r0,[r4,#12]
    str r0,[r4,#16]
    str r0,[r4,#20]
    str r0,[r4,#0x38]
    str r0,[r4,#0x40]
    str r0,[r4,#0x48]
    str r0,[r4,#0x58]
.if V6
    ; 5c holds the last latched SIOMULTI0/1 pair. Seed before first poll.
    ldr r0,[r5]
    str r0,[r4,#0x5c]
.endif
    mov r0,#1
    str r0,[r4,#0x34]
    mov r0,#0x80
    strh r0,[r5,#0xe2]
    b v5_send

v5_configured:
    ldr r1,[r4,#12]
    cmp r1,#0
    subne r1,r1,#1
    str r1,[r4,#12]
.if V16
    bl burst_read
    cmp r1,#0
    beq v5_send
    b burst_received
.else
.if V6
    ; Serial IF can be acknowledged by the native IRQ handler between
    ; hooks. A changed latched pair also proves a transfer completed.
    ; Never sample a busy link or count a quiet register twice.
    tst r0,#0x80
    bne v5_send
    ldrh r1,[r5,#0xe2]
    ldr r2,[r5]
    tst r1,#0x80
    bne v5_ack
    tst r0,#8
    beq v5_send
    ldr r1,[r4,#0x5c]
    cmp r1,r2
    beq v5_send
    b v5_latched
v5_ack:
    mov r1,#0x80
    strh r1,[r5,#0xe2]
v5_latched:
    str r2,[r4,#0x5c]
.else
    ldrh r1,[r5,#0xe2]
    tst r1,#0x80
    beq v5_send
    mov r1,#0x80
    strh r1,[r5,#0xe2]
.endif

    tst r0,#0x40
    bne v5_serial_error
.endif
.if V16
burst_received:
.endif
    and r7,r0,#0x30
    cmp r7,#0x10
    bhi v5_serial_error
    ldr r2,=0xffff
.if V16
    ; burst_read latched the peer word in r8.
.else
    ldrh r8,[r5,#4]
    cmp r8,r2
    bne v5_serial_error
    ldrh r8,[r5,#6]
    cmp r8,r2
    bne v5_serial_error
    cmp r7,#0
    ldrheq r8,[r5,#2]
    ldrhne r8,[r5,#0]
.endif
    cmp r8,r2
    beq v5_serial_error
    ldr r3,[r4,#0x34]
    str r3,[r4,#0x4c]
    cmp r8,#0x5000
    blo v5_peer_data
    cmp r8,#0x6000
    blo v5_peer_protocol
v5_peer_data:
.if V7
    tst r8,#0x8000
    bne v7_pose
    cmp r3,#4
    bne v5_send
    bl combat_receive
    bl v5_advance_tx
    b v5_send
v7_pose:
    mov r0,#0
    str r0,[r4,#0x64]
.endif
    ; Only 10 (X) and 11 (Y) are data. Never activate on an untagged word.
    tst r8,#0x8000
    beq v5_serial_error
    cmp r3,#2
    bne v5_data_active_check
    bl v5_activate
v5_data_active_check:
    ldr r0,[r4,#0x34]
    cmp r0,#4
    bne v5_send
    mov r0,#0
    str r0,[r4,#0x48]
    bl v5_receive_pose
    ldr r0,[r4,#0x48]
    cmp r0,#0
    bne v5_timeout_refresh
    bl v5_advance_tx
    b v5_send

v5_peer_protocol:
    ldr r2,=HELLO
    cmp r8,r2
    beq v5_peer_hello
    ldr r2,=READY
    cmp r8,r2
    beq v5_peer_ready
    ldr r2,=WELCOME
    cmp r8,r2
    beq v5_peer_welcome
    bl v5_reset_session
    mov r0,#5
    str r0,[r4,#0x34]
    ; Keep refusing an incompatible peer until the link goes quiet.
    mov r0,#60
    str r0,[r4,#12]
    b v5_send

v5_peer_hello:
    cmp r7,#0
    bne v5_guest_hello
    cmp r3,#4
    beq v5_reset_host_session
    cmp r3,#1
    moveq r0,#3
    streq r0,[r4,#0x34]
    b v5_timeout_refresh
v5_guest_hello:
    cmp r3,#4
    beq v5_reset_guest_session
    cmp r3,#1
    moveq r0,#2
    streq r0,[r4,#0x34]
    b v5_timeout_refresh

v5_reset_host_session:
    bl v5_reset_session
    mov r0,#3
    str r0,[r4,#0x34]
    b v5_timeout_refresh
v5_reset_guest_session:
    bl v5_reset_session
    mov r0,#2
    str r0,[r4,#0x34]
    b v5_timeout_refresh

v5_peer_ready:
    cmp r7,#0
    bne v5_timeout_refresh
    cmp r3,#4
    beq v5_timeout_refresh
    cmp r3,#5
    beq v5_send
    cmp r3,#1
    moveq r0,#3
    streq r0,[r4,#0x34]
    bl v5_activate
    b v5_timeout_refresh

v5_peer_welcome:
    cmp r7,#0
    beq v5_timeout_refresh
    cmp r3,#4
    beq v5_reset_guest_welcome
    cmp r3,#1
    moveq r0,#2
    streq r0,[r4,#0x34]
    b v5_timeout_refresh
v5_reset_guest_welcome:
    bl v5_reset_session
    mov r0,#2
    str r0,[r4,#0x34]

v5_timeout_refresh:
    mov r0,#60
    str r0,[r4,#12]
    bl v5_advance_tx
    b v5_send

v5_advance_tx:
    ldr r0,[r4,#0x4c]
    cmp r0,#4
    bxne lr
    ldr r0,[r4,#0x34]
    cmp r0,#4
    bxne lr
    ldr r0,[r4,#16]
.if V7
    ; 0/1 pose, 2/3 projectile, 4 target status. Never interleave pairs.
    cmp r0,#1
    beq combat_schedule
    cmp r0,#2
    movhi r0,#0
    addeq r0,r0,#1
    movlo r0,#1
    str r0,[r4,#16]
    bx lr
.endif
    eor r0,r0,#1
    str r0,[r4,#16]
    cmp r0,#0
    bxne lr
    ldr r0,[r4,#0x38]
    add r0,r0,#1
    and r0,r0,#3
    str r0,[r4,#0x38]
    bx lr

v5_serial_error:
    mov r0,#0
.if V7
    str r0,[r4,#0x64]
.endif
    str r0,[r4,#16]
    str r0,[r4,#20]
v5_send:
.if DESKTOP
    ; The host has stepped both linked cores this frame. A busy serial
    ; stream must not tear down an established direct session mid-fight.
    ldr r0,[r4,#0xec]
    tst r0,#0x20000000
    beq desktop_age
    bic r0,r0,#0x20000000
    str r0,[r4,#0xec]
    ldr r0,[r4,#0x34]
    cmp r0,#4
    moveq r0,#60
    streq r0,[r4,#12]
desktop_age:
.endif
    ; All paths, including completed but corrupt transfers, age the session.
    ldr r0,[r4,#12]
    cmp r0,#0
    bne v5_check_busy
    ldr r0,[r4,#0x34]
    cmp r0,#1
    beq v5_check_busy
    bl v5_reset_session
    mov r0,#1
    str r0,[r4,#0x34]
v5_check_busy:
    ldrh r0,[r5,#8]
    tst r0,#0x80
    bne v5_done
    ldr r1,[r4,#0x34]
    cmp r1,#4
    beq v5_send_pose
    cmp r1,#1
    ldreq r2,=HELLO
    cmp r1,#2
    ldreq r2,=READY
    cmp r1,#3
    ldreq r2,=WELCOME
    cmp r1,#5
    ldreq r2,=0x5aff
    b v5_send_word

v5_send_pose:
    ldr r7,[r4,#16]
    cmp r7,#0
    bne v5_send_saved_word
    ldrh r0,[r6,#0x16]
    mov r0,r0,lsr #3
    mov r0,r0,lsl #23
    mov r0,r0,lsr #23
    ldrh r1,[r6,#0x12]
    tst r1,#0x20
    orrne r0,r0,#0x200
    ldrb r2,[r6,#8]
    tst r2,#1
    orrne r0,r0,#0x400
    ldr r2,[r4,#0x38]
    and r2,r2,#3
    orr r0,r0,r2,lsl #11
    ldrh r1,[r6,#0x18]
.if V10
    mov r1,r1,lsr #4
    and r1,r1,#0xff
.else
    mov r1,r1,lsr #3
    and r1,r1,#0xff
.endif
.if V6
    ; Five bits for a bounded pose/frame combination instead of separate
    ; aim and pose fields. No raw peer frame is passed to the native renderer.
    ldrb r2,[r6,#7]
    cmp r2,#5
    movhi r2,#1
    ldrb r3,[r6,#1]
    ldrb ip,[r6,#0x22]
    cmp r3,#3
    bne v6_not_run
    cmp ip,#9
    movhi ip,#0
    add r2,ip,#6
v6_not_run:
    cmp r3,#11
    andeq r2,ip,#7
    addeq r2,r2,#16
    cmp r3,#4
    moveq r2,#24
    cmp r3,#10
    moveq r2,#24
    cmp r3,#7
    moveq r2,#25
    cmp r3,#13
    moveq r2,#26
    cmp r3,#14
    andeq r2,ip,#6
    moveq r2,r2,lsr #1
    addeq r2,r2,#27
    orr r1,r1,r2,lsl #8
.else
    ldrb r2,[r6,#7]
    and r2,r2,#7
    orr r1,r1,r2,lsl #8
    ; Y bits 11..12 carry native poses 0..3. Fall back to standing
    ; for other poses. Sending only pose bit 5 could select invalid pose 32.
    ldrb r2,[r6,#1]
    cmp r2,#3
    orrls r1,r1,r2,lsl #11
.endif
    ldr r2,[r4,#0x38]
    and r2,r2,#1
    orr r1,r1,r2,lsl #13
    mov r2,r1,lsl #19
    mov r2,r2,lsr #19
    eor r2,r2,r0
    eor r2,r2,r2,lsr #8
    eor r2,r2,r2,lsr #4
    eor r2,r2,r2,lsr #2
    eor r2,r2,r2,lsr #1
    and r2,r2,#1
    orr r0,r0,r2,lsl #13
    orr r0,r0,#0x8000
    orr r1,r1,#0xc000
    strh r0,[r4,#24]
    strh r1,[r4,#26]
v5_send_saved_word:
.if V7
    cmp r7,#4
    moveq r7,#2
.endif
    add r2,r4,#24
    add r2,r2,r7,lsl #1
    ldrh r2,[r2]
v5_send_word:
.if V16
    bl burst_send
    b v5_done
.else
    strh r2,[r5,#0xa]
    ldrh r0,[r5,#8]
    ldr r1,[r4,#0x44]
    cmp r1,#0
    beq v5_done
    tst r0,#4
    bne v5_done
    tst r0,#8
    beq v5_done
    ldr r0,=0x6083
    strh r0,[r5,#8]
.endif
v5_done:
.if V9
    bl wave_controls
.endif
    ldmfd sp!,{r4-r8,lr}
    bx lr

v5_activate:
    mov r0,#4
    str r0,[r4,#0x34]
    mov r0,#0
    str r0,[r4,#16]
    str r0,[r4,#20]
    str r0,[r4,#0x40]
    str r0,[r4,#0x58]
    ldr r0,[r4,#8]
    cmp r0,#0
    bxne lr
    mov r0,#1
    orr r0,r0,r7
    str r0,[r4,#8]
    cmp r7,#0
    bxeq lr
    ldrh r0,[r6,#0x16]
.if V10
    cmp r0,#1664
    subeq r0,r0,#128
.else
    cmp r0,#0x400
    subeq r0,r0,#0x100
.endif
    strheq r0,[r6,#0x16]
    bx lr

v5_reset_session:
.if V16
    mov r0,#0
    str r0,[r4,#0x6c8]
    ; Preserve the visit and watchdog across transient handshake resets.
.endif
.if V7
    stmfd sp!,{r0,lr}
    bl combat_clear
    ldmfd sp!,{r0,lr}
.endif
    mov r0,#0
    str r0,[r4,#12]
    str r0,[r4,#16]
    str r0,[r4,#20]
    str r0,[r4,#0x38]
    str r0,[r4,#0x40]
    str r0,[r4,#0x48]
    str r0,[r4,#0x58]
    str r0,[r4,#48]
    str r0,[r4,#40]
    str r0,[r4,#44]
    bx lr

v5_receive_pose:
    tst r8,#0x4000
    bne v5_receive_y
    strh r8,[r4,#32]
    mov r0,#1
    str r0,[r4,#20]
    bx lr
v5_receive_y:
    ldr r0,[r4,#20]
    cmp r0,#1
    bne v5_receive_bad
    ldrh r0,[r4,#32]
    mov r1,r0,lsr #11
    and r1,r1,#3
    mov r2,r8,lsr #13
    and r2,r2,#1
    and r3,r1,#1
    cmp r2,r3
    bne v5_receive_bad
    mov r2,r0,lsl #19
    mov r2,r2,lsr #19
    mov r3,r8,lsl #19
    mov r3,r3,lsr #19
    eor r2,r2,r3
    eor r2,r2,r2,lsr #8
    eor r2,r2,r2,lsr #4
    eor r2,r2,r2,lsr #2
    eor r2,r2,r2,lsr #1
    and r2,r2,#1
    mov r3,r0,lsr #13
    and r3,r3,#1
    cmp r2,r3
    bne v5_receive_bad
    ldr r2,[r4,#0x40]
    cmp r2,#0
    beq v5_receive_new
    ldr r2,[r4,#0x3c]
    ; Modulo four: accept next or one missed snapshot. Delta two is
    ; ambiguous on this ordered cable. Reject duplicates and one-step replay.
    sub r2,r1,r2
    and r2,r2,#3
    cmp r2,#1
    blo v5_receive_bad
    cmp r2,#2
    bhi v5_receive_bad
v5_receive_new:
    mov r2,r0,lsl #23
    mov r2,r2,lsr #23
    mov r2,r2,lsl #3
.if V13
    cmp r2,#4096
.else
    cmp r2,#0xc40
.endif
    bhs v5_receive_bad
    and r3,r8,#0xff
    mov r3,r3,lsl #3
.if V10
    cmp r3,#0x580
.else
    cmp r3,#0x600
.endif
    bhs v5_receive_bad
.if V6
    mov r3,r8,lsr #8
    and r3,r3,#31
    cmp r3,#31
    beq v5_receive_bad
.else
    mov r3,r8,lsr #8
    and r3,r3,#7
    cmp r3,#5
    bhi v5_receive_bad
.endif
    mov r3,#0
    str r3,[r4,#20]
    mov r3,#1
    str r3,[r4,#0x40]
    str r1,[r4,#0x3c]
    str r3,[r4,#0x48]
    ldrh r3,[r4,#32]
    mov r3,r3,lsr #9
    and r3,r3,#3
    tst r3,#1
    orrne r2,r2,#0x1000
    tst r3,#2
    orrne r2,r2,#0x2000
    strh r2,[r4,#40]
.if V6
    ; Table entries pack aim into bits 13..15 above pose/frame.
    mov r3,r8,lsr #8
    and r3,r3,#31
    adr r0,v6_motion
    add r0,r0,r3,lsl #1
    ldrh r3,[r0]
    mov r0,r3,lsr #13
    bic r3,r3,#0xe000
    and r1,r8,#0xff
.if V10
    mov r1,r1,lsl #4
    orr r1,r1,r0,lsl #12
.else
    mov r1,r1,lsl #3
    orr r1,r1,r0,lsl #11
.endif
    strh r1,[r4,#42]
.else
    ; Convert Y/aim to the existing draw hook layout. Keep r8 intact
    ; until pose extraction. Frame zero is valid for every compact pose.
    and r3,r8,#0xff
    mov r3,r3,lsl #3
    and r0,r8,#0x700
    orr r3,r3,r0,lsl #3
    strh r3,[r4,#42]
    mov r3,r8,lsr #11
    and r3,r3,#3
.endif
    strh r3,[r4,#44]
    mov r3,#60
    str r3,[r4,#12]
    bx lr
v5_receive_bad:
    mov r0,#0
    str r0,[r4,#20]
    bx lr
.if V6
.align 2
v6_motion:
    ; 0..5 standing with native aim, 6..15 running, 16..23 somersault
    .short 0,0x2000,0x4000,0x6000,0x8000,0xa000
    .short 3,67,131,195,259,323,387,451,515,579
    .short 0x200b,0x204b,0x208b,0x20cb,0x210b,0x214b,0x218b,0x21cb
    ; 24 jump, 25 crouch, 26 stationary ball, 27..30 rolling ball
    .short 0x2084,0x2047,13,14,142,270,398
.align 2
.endif
