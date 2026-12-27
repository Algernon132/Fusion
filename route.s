; Main Deck route. Index 1 ship, 2 approach, 3 shaft, 4 upper corridor.
; +c0 boot stage, c4 peer report, c8 report age, cc send delay,
; d0 same room, d4 host destination, d8 departure delay, dc arrival grace.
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
    bx lr

; Between pose pairs send 0111, complement, desired index and actual index.
route_schedule:
    ldr r0,[r4,#0xcc]
    cmp r0,#0
    subne r0,r0,#1
    strne r0,[r4,#0xcc]
    bne combat_find
    mov r0,#3
    str r0,[r4,#0xcc]
    bl route_room
    ldr r1,[r4,#0xd4]
    orr r0,r0,r1,lsl #3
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
    and r1,r0,#7
    sub r1,r1,#1
    cmp r1,#3
    bhi combat_return
    cmp r0,#40
    bhs combat_return
    ; Only the host can announce a departure, to an adjacent room.
    mov r2,r0,lsr #3
    cmp r2,#0
    beq route_accept
    ldr r3,[r4,#8]
    cmp r3,#17
    bne combat_return
    sub r2,r2,r1
    cmp r2,#0
    cmpne r2,#2
    bne combat_return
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
    mov r8,#1824
    cmp r7,#3
    moveq r8,#864

    ldrh r9,[r5,#0x16]
    cmp r9,#224
    movlo r9,#224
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
    and r1,r0,#7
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
    cmp r7,#3
    beq route_shaft
    cmp r9,#272
    bhi route_right
    tst r0,#32
    beq route_done
    cmp r7,#4
    beq route_done
    add r2,r7,#1
    b route_request
route_right:
    cmp r7,#2
    cmpne r7,#4
    bne route_done
    cmp r9,#1776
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
    cmp r9,#340
    bhi route_done
    tst r0,#32
    beq route_done
    mov r2,#4
    b route_request
route_lower:
    cmp r9,#816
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
    mov r2,r0,lsr #3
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
    moveq r0,#8
    movne r0,#38
    moveq r1,#2
    movne r1,#16
route_door:
    ldr r3,[r4,#8]
    str r3,[r4,#0xe0]
    ; The fade uses the source camera row even when a partner is far away.
    ldr r3,=0x0300122a
    cmp r0,#38
    moveq ip,#2048
    movne ip,#128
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
    strh r3,[r5,#0x16]
    moveq r3,#32
    movne r3,#16
    strh r3,[r5,#0x12]
    ldr ip,=0x08069185
    mov lr,pc
    bx ip
    mov r0,#0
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
