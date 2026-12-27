; Experimental v5 serial/session runtime.
; IWRAM additions: 34 session state, 38 TX sequence, 3c RX sequence,
; 40 RX sequence-valid, 44 may start, 48 pose accepted, 4c prior state,
; 50/54 smoothed render coordinates,
; 58 smoothing-initialized flag.
; States: 1 HELLO, 2 READY, 3 WELCOME, 4 ACTIVE, 5 INCOMPATIBLE.
link_poll_v5:
    stmfd sp!,{r4-r8,lr}
    ldr r4,=0x03006000
    str r3,[r4,#0x44]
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
    str r0,[r4,#12]
    str r0,[r4,#16]
    str r0,[r4,#20]
    str r0,[r4,#0x38]
    str r0,[r4,#0x40]
    str r0,[r4,#0x48]
    str r0,[r4,#0x58]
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
    ldrh r1,[r5,#0xe2]
    tst r1,#0x80
    beq v5_send
    mov r1,#0x80
    strh r1,[r5,#0xe2]
    tst r0,#0x40
    bne v5_serial_error
    and r7,r0,#0x30
    cmp r7,#0x10
    bhi v5_serial_error
    ldr r2,=0xffff
    ldrh r8,[r5,#4]
    cmp r8,r2
    bne v5_serial_error
    ldrh r8,[r5,#6]
    cmp r8,r2
    bne v5_serial_error
    cmp r7,#0
    ldrheq r8,[r5,#2]
    ldrhne r8,[r5,#0]
    cmp r8,r2
    beq v5_serial_error
    ldr r3,[r4,#0x34]
    str r3,[r4,#0x4c]
    cmp r8,#0x5000
    blo v5_peer_data
    cmp r8,#0x6000
    blo v5_peer_protocol
v5_peer_data:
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
    ldr r2,=0x5a01
    cmp r8,r2
    beq v5_peer_hello
    ldr r2,=0x5a02
    cmp r8,r2
    beq v5_peer_ready
    ldr r2,=0x5a03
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
    str r0,[r4,#16]
    str r0,[r4,#20]
v5_send:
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
    ldreq r2,=0x5a01
    cmp r1,#2
    ldreq r2,=0x5a02
    cmp r1,#3
    ldreq r2,=0x5a03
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
    mov r1,r1,lsr #3
    and r1,r1,#0xff
    ldrb r2,[r6,#7]
    and r2,r2,#7
    orr r1,r1,r2,lsl #8
    ; Y bits 11..12 carry native poses 0..3. Fall back to standing
    ; for other poses. Sending only pose bit 5 could select invalid pose 32.
    ldrb r2,[r6,#1]
    cmp r2,#3
    orrls r1,r1,r2,lsl #11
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
    add r2,r4,#24
    add r2,r2,r7,lsl #1
    ldrh r2,[r2]
v5_send_word:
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
v5_done:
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
    cmp r0,#0x400
    subeq r0,r0,#0x100
    strheq r0,[r6,#0x16]
    bx lr

v5_reset_session:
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
    cmp r2,#0xc40
    bhs v5_receive_bad
    and r3,r8,#0xff
    mov r3,r3,lsl #3
    cmp r3,#0x600
    bhs v5_receive_bad
    mov r3,r8,lsr #8
    and r3,r3,#7
    cmp r3,#5
    bhi v5_receive_bad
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
    ; Convert Y/aim to the existing draw hook layout. Keep r8 intact
    ; until pose extraction. Frame zero is valid for every compact pose.
    and r3,r8,#0xff
    mov r3,r3,lsl #3
    and r0,r8,#0x700
    orr r3,r3,r0,lsl #3
    strh r3,[r4,#42]
    mov r3,r8,lsr #11
    and r3,r3,#3
    strh r3,[r4,#44]
    mov r3,#60
    str r3,[r4,#12]
    bx lr
v5_receive_bad:
    mov r0,#0
    str r0,[r4,#20]
    bx lr
