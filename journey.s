; Main Deck route. Index 1 ship, 2 approach, 3 shaft, 4 upper corridor.
; +c0 boot stage, c4 peer report, c8 report age, cc send delay,
; d0 same room, d4 host destination, d8 departure delay, dc arrival grace.
; 5 central shaft, 6 Navigation Room, 7 west shaft, 8 access,
; 9 Quarantine Bay, 10 optional boss practice.
; v14 adds 11 lower lift, 12 upper lift, 13 east station.
; +e4 local briefing stage (0 initial, 1 at console, 2 finished).
route_room:
    ldr r1,=0x0300002d
    ldrb r1,[r1]
    mov r0,#0
    cmp r1,#0
    moveq r0,#1
    cmp r1,#3
    moveq r0,#2
    cmp r1,#6
    moveq r0,#3
    cmp r1,#7
    moveq r0,#4
    cmp r1,#18
    moveq r0,#5
    cmp r1,#16
    moveq r0,#6
    cmp r1,#20
    moveq r0,#7
    cmp r1,#23
    moveq r0,#8
    cmp r1,#71
    moveq r0,#9
    cmp r1,#38
    moveq r0,#10
.if V14
    cmp r1,#11
    moveq r0,#13
    cmp r1,#76
    moveq r0,#12
    cmp r1,#75
    moveq r0,#11
.endif
    bx lr

; Between pose pairs send 0111, complement, desired index and actual index.
route_schedule:
    ldr r0,[r4,#0xcc]
    cmp r0,#0
    subne r0,r0,#1
    strne r0,[r4,#0xcc]
    bne enemy_send
    mov r0,#3
    str r0,[r4,#0xcc]
    bl route_room
    ldr r1,[r4,#0xd4]
    ; A self-target in room 6 acknowledges the local computer sequence.
    cmp r0,#6
    cmpeq r1,#0
    ldreq r2,[r4,#0xe4]
    cmpeq r2,#2
    moveq r1,#6
.if V14
    ; Branch from the central shaft. Action 3 is room-specific.
    cmp r0,#5
    cmpeq r1,#11
    moveq r1,#3
    beq journey_pack
.endif
    ; Four-bit room and two-bit action: idle, previous, next, ready.
    cmp r1,#0
    beq journey_pack
    cmp r1,r0
    movlo r1,#1
    movhi r1,#2
    moveq r1,#3
journey_pack:
    orr r0,r0,r1,lsl #4
    eor r1,r0,#63
    orr r0,r0,r1,lsl #6
    orr r0,r0,#0x7000
    strh r0,[r4,#28]
    mov r0,#4
    b combat_scheduled
route_receive:
    and r0,r8,#63
    mov r1,r8,lsr #6
    and r1,r1,#63
    eor r1,r1,r0
    cmp r1,#63
    bne combat_return
    and r1,r0,#15
    cmp r1,#1
    blo combat_return
.if V14
    cmp r1,#13
.else
    cmp r1,#10
.endif
    bhi combat_return
    mov r2,r0,lsr #4
    cmp r2,#0
    beq route_accept
    cmp r0,#54
    beq route_accept
.if V14
    ldr r3,[r4,#8]
    cmp r3,#17
    bne combat_return
    ; Wire low nibble = source, high pair = action. Decode to
    ; destination in the upper nibble, preserving the source.
    cmp r0,#53
    moveq r0,#181
    beq route_accept
    cmp r0,#27
    moveq r0,#91
    beq route_accept
    cmp r0,#43
    moveq r0,#203
    beq route_accept
    cmp r0,#44
    moveq r0,#220
    beq route_accept
    cmp r0,#29
    moveq r0,#205
    beq route_accept
    cmp r0,#28
    moveq r0,#188
    beq route_accept
    cmp r1,#11
    bhs combat_return
.endif
    cmp r2,#3
    beq combat_return
    cmp r1,#10
    beq combat_return
    ldr r3,[r4,#8]
    cmp r3,#17
    bne combat_return
    cmp r2,#1
    subeq r2,r1,#1
    addne r2,r1,#1
    cmp r2,#1
    blo combat_return
    cmp r2,#10
    bhi combat_return
    orr r0,r1,r2,lsl #4
route_accept:
    str r0,[r4,#0xc4]
    mov r0,#36
    str r0,[r4,#0xc8]
    b combat_return

route_tick:
    stmfd sp!,{r4-r9,lr}
    ldr r4,=0x03006000
    ldr r5,=0x03001244
    ldr r6,=0x03000000
    ; Handle the reviewed doors here, suppress independent local triggers.
    mov r0,#1
    strb r0,[r6,#0x2a]
    strb r0,[r6,#0x2b]
    bl route_room
    mov r7,r0
    cmp r7,#0
    beq route_wait
    cmp r7,#9
    blo journey_arrival
.if V14
    cmp r7,#10
    bhi journey_arrival
.endif
    bl encounter_tick
journey_arrival:
.if V14
    ; The native lift tile opens into a pit. Place both players on the
    ; right landing before applying normal partner separation.
    cmp r7,#11
    cmpne r7,#12
    ldreq r0,[r4,#0xdc]
    cmpeq r0,#24
    bne journey_separate
    mov r0,#864
    strh r0,[r5,#0x16]
    cmp r7,#11
    moveq r0,#1136
    movne r0,#480
    strh r0,[r5,#0x18]
journey_separate:
.endif
    ; Separate both arrivals on the first controllable frame.
    ldr r0,[r4,#0xdc]
    cmp r0,#24
    ldreq r1,[r4,#0xe0]
    cmpeq r1,#17
    bne route_bounds
    ldrh r1,[r5,#0x16]
    cmp r1,#512
    addlo r1,r1,#112
    subhs r1,r1,#112
    strh r1,[r5,#0x16]
route_bounds:
    ; Keep an opened hatch from letting a waiting player leave the map.
    mov r8,#1904
    cmp r7,#3
    cmpne r7,#5
    cmpne r7,#6
    cmpne r7,#7
    moveq r8,#944
.if V14
    cmp r7,#11
    movhs r8,#944
.endif
    cmp r7,#10
    moveq r8,#3920

    cmp r7,#6
    bne route_position
    ldrb r0,[r5,#1]
    cmp r0,#54
    moveq r1,#1
    streq r1,[r4,#0xe4]
    ldr r1,[r4,#0xe4]
    cmp r1,#1
    cmpeq r0,#58
    moveq r1,#2
    streq r1,[r4,#0xe4]
    ; Dock both players at the computer on the first visit. The native
    ; station handles the briefing, text speed, prompts and map.
    cmp r1,#0
    bne route_position
    mov r1,#608
    strh r1,[r5,#0x16]
    ldr r1,=639
    strh r1,[r5,#0x18]
route_position:
    cmp r7,#10
    bne journey_position
    ldr r1,[r4,#0xdc]
    cmp r1,#24
    bne journey_position
    ; Start below the one-way wall so both cameras trigger the same reveal.
    mov r1,#3072
    strh r1,[r5,#0x16]
    mov r1,#1600
    ldr r2,=0x03001310
    mov r3,#1
    strb r3,[r2,#11]
    ; A practice attempt starts at the current capacity, never above it.
    ldrh r3,[r2,#2]
    strh r3,[r2]
    strh r1,[r5,#0x18]
journey_position:
    ldrh r9,[r5,#0x16]
    cmp r9,#160
    movlo r9,#160
    cmp r9,r8
    movhi r9,r8
    strh r9,[r5,#0x16]
    ldr r0,[r4,#0xdc]
    cmp r0,#0
    subne r0,r0,#1
    strne r0,[r4,#0xdc]
    bne route_wait
    ldr r0,[r4,#0xc8]
    cmp r0,#0
    beq route_wait
    sub r0,r0,#1
    str r0,[r4,#0xc8]
    ldr r0,[r4,#0x40]
    cmp r0,#0
    beq route_wait
    ldr r0,[r4,#12]
    cmp r0,#40
    blo route_wait
    ldr r0,[r4,#0xc4]
    and r1,r0,#15
    cmp r7,#6
    bne route_roles
    ldr r2,[r4,#0xe4]
    cmp r2,#2
    bne route_wait
    ; Host must see the guest's acknowledgement before opening either exit.
    cmp r0,#6
    beq route_wait
route_roles:
    ldr r2,[r4,#8]
    cmp r2,#17
    beq route_guest
    cmp r2,#1
    bne route_wait
    ldr r2,[r4,#0xd4]
    cmp r2,#0
    bne route_pending
    cmp r7,r1
    bne route_wait
    mov r0,#1
    str r0,[r4,#0xd0]
    ldr r0,=0x030011e8
    ldrh r0,[r0]
    ldrh r1,[r5,#0x18]
    cmp r7,#10
    beq route_done
.if V14
    cmp r7,#11
    blo journey_main
    cmp r7,#13
    bne journey_lift
    cmp r9,#288
    bhi route_done
    tst r0,#32
    movne r2,#12
    bne route_request
    b route_done
journey_lift:
    cmp r7,#11
    and r3,r0,#196
    cmpeq r3,#68
    moveq r2,#12
    beq route_request
    cmp r7,#12
    bne journey_lobby
    cmp r9,#896
    blo lift_down
    tst r0,#16
    movne r2,#13
    bne route_request
lift_down:
    cmp r3,#132
    moveq r2,#11
    beq route_request
    b route_done
journey_lobby:
    cmp r9,#896
    blo route_done
    tst r0,#16
    movne r2,#5
    bne route_request
    b route_done
journey_main:
.endif
    cmp r7,#8
    bhs journey_bay
    cmp r7,#3
    beq route_shaft
    cmp r7,#5
    cmpne r7,#6
    cmpne r7,#7
    beq route_central
    cmp r9,#196
    bhi route_right
    tst r0,#32
    beq route_done
    add r2,r7,#1
    b route_request
route_right:
    cmp r7,#2
    cmpne r7,#4
    bne route_done
    cmp r9,#1856
    blo route_done
    tst r0,#16
    beq route_done
    sub r2,r7,#1
    b route_request
journey_bay:
    and r3,r0,#132
    cmp r3,#132
    cmpeq r7,#8
    moveq r2,#9
    beq route_request
    cmp r7,#9
    beq journey_quarantine
    and r3,r0,#68
    cmp r3,#68
    moveq r2,#7
    beq route_request
    cmp r1,#640
    bls journey_bay_right
    cmp r1,#1152
    blo route_done
    cmp r9,#1152
    bhi route_done
    cmp r9,#1024
    blo route_done
    tst r0,#32
    beq route_done
    mov r2,#9
    b route_request
journey_quarantine:
    ; Optional practice only. Never advance to Arachnus by walking.
    tst r0,#512
    beq journey_bay_right
    and r3,r0,#68
    cmp r3,#68
    moveq r2,#10
    beq route_request
journey_bay_right:
    cmp r9,#1856
    blo route_done
    tst r0,#16
    beq route_done
    sub r2,r7,#1
    b route_request
route_central:
    cmp r7,#6
    beq route_station
    cmp r7,#7
    bne route_east_floor
    and r3,r0,#68
    cmp r3,#68
    moveq r2,#8
    beq route_request
    and r3,r0,#132
    cmp r3,#132
    moveq r2,#6
    beq route_request
    cmp r1,#640
    bls route_station
    cmp r1,#1728
    blo route_done
    b route_nav_exit
route_east_floor:
.if V14
    ldr r3,=0x03000b87
    ldrb r3,[r3]
    cmp r3,#3
    blo journey_lower
    and r3,r0,#68
    cmp r3,#68
    moveq r2,#11
    beq route_request
    cmp r1,#640
    bhi journey_lower
    cmp r9,#196
    bhi route_done
    tst r0,#32
    movne r2,#11
    bne route_request
    b route_done
journey_lower:
.endif
    cmp r1,#2304
    blo route_done
route_station:
    cmp r9,#196
    bhi route_nav_exit
    tst r0,#32
    beq route_done
    add r2,r7,#1
    b route_request
route_nav_exit:
    cmp r9,#896
    blo route_done
    tst r0,#16
    beq route_done
    sub r2,r7,#1
    b route_request
route_shaft:
    ; Optional co-op shortcut to either landing. Walking still works.
    tst r0,#4
    beq route_walk
    tst r0,#64
    movne r2,#4
    bne route_request
    tst r0,#128
    movne r2,#2
    bne route_request
route_walk:
    cmp r1,#640
    bhi route_lower
    cmp r9,#196
    bhi route_done
    tst r0,#32
    beq route_done
    mov r2,#4
    b route_request
route_lower:
    cmp r9,#896
    blo route_done
    tst r0,#16
    beq route_done
    cmp r1,#2304
    movhs r2,#2
    blo route_done
route_request:
    str r2,[r4,#0xd4]
    mov r0,#0
    str r0,[r4,#0xcc]
    mov r0,#12
    str r0,[r4,#0xd8]
    b route_done
route_pending:
    ldr r0,[r4,#0xd8]
    subs r0,r0,#1
    str r0,[r4,#0xd8]
    bne route_done
    b route_go
route_guest:
    mov r2,r0,lsr #4
    cmp r0,#54
    moveq r2,#6
    cmp r2,#0
    moveq r2,r1
    cmp r7,r2
    bne route_go
    cmp r7,r1
    bne route_wait
    mov r0,#1
    str r0,[r4,#0xd0]
    b route_done
route_wait:
    mov r0,#0
    str r0,[r4,#0xd0]
route_done:
    ldmfd sp!,{r4-r9,lr}
    bx lr

; Resolve only adjacent steps, even if the peer has rejoined at the ship.
route_go:
    cmp r7,#1
    beq route_ship
    cmp r7,#2
    beq route_hall
    cmp r7,#3
    beq route_vertical
.if V14
    cmp r7,#11
    blo journey_below
    cmp r7,#13
    moveq r0,#8
    moveq r1,#2
    beq route_door
    cmp r2,#13
    moveq r0,#8
    moveq r1,#16
    beq route_door
    cmp r7,#12
    moveq r0,#21
    moveq r1,#8
    beq route_door
    cmp r2,#12
    moveq r0,#2
    moveq r1,#8
    beq route_door
    mov r0,#18
    mov r1,#16
    b route_door
journey_below:
.endif
    cmp r7,#10
    beq route_wait
    cmp r7,#9
    bne journey_eight
    cmp r2,#10
    bne journey_return
    ; Practice uses the native boss entrance from room 10. Event 9 and
    ; the missile launcher apply only to this session. Start+Select exits.
    mov r0,#10
    strb r0,[r6,#0x2d]
    mov r0,#9
    ldr r1,=0x03000b87
    strb r0,[r1]
    mov r0,#18
    mov r1,#31
    b route_door
journey_return:
.if V14
    ; Re-arm the console once after the native quarantine event.
    ldr r0,=0x03000b87
    ldrb r0,[r0]
    cmp r0,#2
    moveq r0,#0
    streq r0,[r4,#0xe4]
.endif
    mov r0,#9
    mov r1,#31
    b route_door
journey_eight:
    cmp r7,#8
    bne journey_seven
    cmp r2,#9
    movhs r0,#19
    movhs r1,#17
    movlo r0,#8
    movlo r1,#31
    b route_door
journey_seven:
    cmp r7,#7
    bne journey_nav
    cmp r2,#8
    movhs r0,#8
    movhs r1,#2
    movlo r0,#28
    movlo r1,#16
    b route_door
journey_nav:
    cmp r7,#6
    bne route_east
    mov r0,#8
    cmp r2,#7
    movhs r1,#2
    movlo r1,#16
    b route_door
route_east:
    cmp r7,#5
    bne route_upper
.if V14
    cmp r2,#11
    moveq r0,#8
    moveq r1,#2
    beq route_door
.endif
    mov r0,#38
    cmp r2,#6
    movhs r1,#2
    movlo r1,#16
    b route_door
route_upper:
    cmp r2,#4
    movhi r0,#8
    movhi r1,#2
    bhi route_door
    mov r0,#8
    mov r1,#31
    b route_door
route_ship:
    mov r0,#10
    mov r1,#2
    b route_door
route_hall:
    cmp r2,#1
    moveq r0,#10
    moveq r1,#31
    movne r0,#8
    movne r1,#2
    b route_door
route_vertical:
    cmp r2,#4
    movhs r2,#4
    cmp r2,#4
    moveq r0,#8
    movne r0,#38
    moveq r1,#2
    movne r1,#16
route_door:
    ; Leave the console stance before dragging an idle partner through a hatch.
    ldrb r3,[r5,#1]
    cmp r3,#58
    moveq r3,#0
    strbeq r3,[r5,#1]
    ldr r3,[r4,#8]
    str r3,[r4,#0xe0]
    ; The fade uses the source camera row even when a partner is far away.
    ldr r3,=0x0300122a
    cmp r0,#38
    moveq ip,#2048
    movne ip,#128
    cmp r0,#28
    moveq ip,#1408
    cmp r0,#19
    moveq ip,#768
    cmp r0,#18
    moveq ip,#768
    strh ip,[r3]
    ; Align the guest to the local exit before the native fade and room load.
    add r3,r0,#1
    mov r3,r3,lsl #6
    sub r3,r3,#1
    strh r3,[r5,#0x18]
    cmp r1,#2
    moveq r3,#200
    movne r3,r1,lsl #6
    subne r3,r3,#8
    cmp r1,#17
    moveq r3,#1152
    strh r3,[r5,#0x16]
    cmp r1,#2
    cmpne r1,#17
    moveq r3,#32
    movne r3,#16
    strh r3,[r5,#0x12]
    ldr ip,=0x08069185
    mov lr,pc
    bx ip
    mov r0,#0
    add r1,r4,#0x680
    str r0,[r1]
    str r0,[r1,#4]
    str r0,[r1,#8]
    str r0,[r1,#12]
    str r0,[r1,#16]
    str r0,[r4,#0xd4]
    str r0,[r4,#0x84]
    str r0,[r4,#0x58]
    str r0,[r4,#0x40]
    str r0,[r4,#48]
    mov r0,#24
    str r0,[r4,#0xdc]
    bl combat_clear
    b route_done
.ltorg
