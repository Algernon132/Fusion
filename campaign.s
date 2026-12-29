; v15 campaign dispatcher. Room and native door metadata are generated from
; campaign_route.py; this file only implements table traversal and protocol.
.equ ROUTE_EDGE_SIZE,12

route_room:
.if DESKTOP
    ldr r1,=0x0300002c
    ldrb r2,[r1]
    cmp r2,#0
    beq main_deck
    ldrb r1,[r1,#1]
    ldr r3,=area_rooms
area_lookup:
    ldrb r0,[r3]
    cmp r0,#255
    moveq r0,#0
    bxeq lr
    cmp r0,r2
    ldrbeq r0,[r3,#1]
    cmpeq r0,r1
    ldrbeq r0,[r3,#2]
    bxeq lr
    add r3,r3,#3
    b area_lookup
main_deck:
.endif
    ldr r1,=0x0300002d
    ldrb r1,[r1]
    mov r0,#0
    cmp r1,#38
    bne route_room_lookup
    ldr r2,=0x030060e8
    ldr r2,[r2]
    cmp r2,#1
    moveq r0,#24
    movne r0,#10
    bx lr
route_room_lookup:
    ldr r3,=v15_room_table
    add r3,r3,r1
    cmp r1,#ROOM_LAST
    bxhi lr
    ldrb r0,[r3]
    bx lr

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
    cmp r1,#0
    bne route_schedule_pack
.if DESKTOP == 0
    cmp r0,#29
    bne route_schedule_station
    ldr r2,=0x03000b87
    ldrb r2,[r2]
    cmp r2,#7
    movhs r1,r0
    b route_schedule_pack
.endif
route_schedule_station:
    ldr r2,[r4,#0xe4]
    mov r3,r2,lsr #8
    and r2,r2,#255
    cmp r2,r0
    bne route_schedule_pack
    cmp r3,#2
    moveq r1,r0
route_schedule_pack:
.if DESKTOP
    ; Never truncate a desktop ID into a legacy route. Keep burst cadence.
    mov r0,#0
    mov r1,#0
.endif
    bl route_pack
    b combat_scheduled

route_receive:
    mov r0,r8,lsl #20
    mov r0,r0,lsr #20
    mov r0,r0,lsl #22
    mov r0,r0,lsr #22
    mov r1,r8,lsr #10
    and r1,r1,#3
    mov r2,r0
    eor r2,r2,r0,lsr #2
    eor r2,r2,r0,lsr #4
    eor r2,r2,r0,lsr #6
    eor r2,r2,r0,lsr #8
    and r2,r2,#3
    cmp r1,r2
    bne combat_return
    and r1,r0,#31
    mov r2,r0,lsr #5
    and r2,r2,#31
    cmp r1,#1
    blo combat_return
    cmp r1,#31
    bhi combat_return
    cmp r2,#31
    bhi combat_return
    cmp r2,#0
    beq route_accept
    cmp r2,r1
    beq route_accept
    stmfd sp!,{r0-r3}
    bl route_room
    mov r7,r0
    ldmfd sp!,{r0-r3}
    cmp r1,r7
    bne combat_return
    stmfd sp!,{r0-r3}
    mov r0,r7
    mov r1,r2
    bl route_find_destination
    cmp r2,#0
    ldmfd sp!,{r0-r3}
    beq combat_return
    ldr r3,[r4,#8]
    cmp r3,#17
    bne combat_return
route_accept:
    str r0,[r4,#0xc4]
    mov r0,#36
    str r0,[r4,#0xc8]
    b combat_return

route_pack:
    orr r0,r0,r1,lsl #5
    mov r2,r0
    eor r2,r2,r0,lsr #2
    eor r2,r2,r0,lsr #4
    eor r2,r2,r0,lsr #6
    eor r2,r2,r0,lsr #8
    and r2,r2,#3
    orr r0,r0,r2,lsl #10
    orr r0,r0,#0x7000
    strh r0,[r4,#28]
    mov r0,#4
    bx lr

route_tick:
    stmfd sp!,{r4-r11,lr}
    ldr r4,=0x03006000
    ldr r5,=0x03001244
    ldr r6,=0x03000000
    mov r0,#1
    strb r0,[r6,#0x2a]
    strb r0,[r6,#0x2b]
    bl route_room
    mov r7,r0
.if V16
    ; Count gameplay ticks even if link freshness or room lookup fails.
    ldr r0,[r4,#0x6d4]
    cmp r0,#0
    beq visit_idle
    subs r0,r0,#1
    str r0,[r4,#0x6d4]
    beq visit_abort
    mov r0,#0
    ldr r1,=0x030011e8
    strh r0,[r1]
    strh r0,[r1,#4]
    ldr r1,[r4,#0xd4]
    cmp r1,#0
    bne route_departure_pending_visit
    ; First gameplay tick in the expected room follows the native fade.
    ldr r1,[r4,#0x6dc]
    cmp r1,#0
    beq route_wait
    ldr r1,[r4,#0x6d0]
.if DESKTOP
    mov r2,r1,lsr #16
    and r2,r2,#255
.else
    and r2,r1,#31
.endif
    cmp r7,r2
    bne route_wait
.if DESKTOP
    orr r1,r1,#0x1000000
.else
    orr r1,r1,#32
.endif
    str r1,[r4,#0x6d0]
.if DESKTOP
    ldr r2,[r4,#0x694]
.else
    ldr r2,[r4,#0x6c8]
.endif
    cmp r1,r2
    bne route_wait
    str r0,[r4,#0x6d4]
    b visit_idle
route_departure_pending_visit:
    mov r2,r1
    b route_departure_pending
visit_idle:
.endif
    cmp r7,#0
    beq route_wait


.if DESKTOP
    ; Land on the side platform instead of falling through an idle lift.
    cmp r7,#33
    cmpne r7,#80
    bne operations_lift
    ldr r0,[r4,#0xdc]
    cmp r0,#24
    bne journey_separate
    mov r0,#928
    strh r0,[r5,#0x16]
    cmp r7,#33
    moveq r0,#640
    movne r0,#1216
    sub r0,r0,#1
    strh r0,[r5,#0x18]
    b journey_separate
operations_lift:
    ; Operations has its doors on the left. Avoid the central lift shaft.
    cmp r7,#19
    cmpne r7,#20
    bne other_lift
    ldr r0,[r4,#0xdc]
    cmp r0,#24
    bne journey_separate
    mov r0,#288
    strh r0,[r5,#0x16]
    cmp r7,#19
    moveq r0,#1216
    movne r0,#576
    sub r0,r0,#1
    strh r0,[r5,#0x18]
    b journey_separate
other_lift:
.endif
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
    ; Separate both arrivals on the first controllable frame.
    ldr r0,[r4,#0xdc]
    cmp r0,#24
    ldreq r1,[r4,#0xe0]
    cmpeq r1,#17
    bne route_navigation
    ldrh r1,[r5,#0x16]
    cmp r1,#512
    addlo r1,r1,#112
    subhs r1,r1,#112
    strh r1,[r5,#0x16]

route_navigation:
.if DESKTOP
    cmp r7,#81
    beq route_station
.endif
    cmp r7,#6
    beq route_station
    cmp r7,#17
    beq route_station
    cmp r7,#31
    bne route_campaign_mark
route_station:
    ldr r0,[r4,#0xe4]
    and r1,r0,#255
    cmp r1,r7
    bne route_station_new
    cmp r0,#256
    bhs route_station_stage
route_station_new:
    mov r0,r7
    str r0,[r4,#0xe4]
    mov r1,#608
    strh r1,[r5,#0x16]
    ldr r1,=639
    strh r1,[r5,#0x18]
route_station_stage:
    ldrb r0,[r5,#1]
    cmp r0,#54
    beq route_station_enter
    cmp r0,#58
    bne route_campaign_mark
    mov r1,r7
    orr r0,r1,#0x200
    b route_station_store
route_station_enter:
    mov r0,r7
    orr r0,r0,#0x100
route_station_store:
    str r0,[r4,#0xe4]

route_campaign_mark:
    cmp r7,#29
    bne route_encounter
.if DESKTOP
    ; A download sets event 7 before the message is dismissed. Reuse the
    ; station handshake and wait for each player to step off the terminal.
    mov r0,#29
    str r0,[r4,#0xe4]
.endif
    ldr r0,=0x03000b87
    ldrb r0,[r0]
    cmp r0,#7
    movhs r0,#1
    strhs r0,[r4,#0xe8]
.if DESKTOP
    blo route_encounter
    ldrb r0,[r5,#1]
    cmp r0,#55
    cmpne r0,#57
    beq route_encounter
    ldr r0,=0x0300131b
    ldrb r0,[r0]
    tst r0,#1
    movne r0,#29
    orrne r0,r0,#0x200
    strne r0,[r4,#0xe4]
.endif

route_encounter:
    cmp r7,#9
    beq route_enemy
.if DESKTOP
    cmp r7,#24
    beq boss_landing
.endif
    cmp r7,#10
    bne check_boss
boss_landing:
    ldr r1,[r4,#0xdc]
    cmp r1,#24
    bne route_enemy
    ; Start below the one-way wall so both cameras trigger the same reveal.
    mov r1,#3072
    strh r1,[r5,#0x16]
    mov r1,#1600
.if DESKTOP
    ; Use the reveal landing in campaign, keeping native HP and equipment.
    cmp r7,#24
    bne practice_supplies
    ldr r2,[r4,#8]
    cmp r2,#17
    addeq r1,r1,#48
    strh r1,[r5,#0x18]
    b route_enemy
practice_supplies:
.endif
    ldr r2,=0x03001310
    mov r3,#1
    strb r3,[r2,#11]
    ; A practice attempt starts at the current capacity, never above it.
    ldrh r3,[r2,#2]
    strh r3,[r2]
    strh r1,[r5,#0x18]
    b route_enemy
check_boss:
    cmp r7,#24
    bne route_freshness
route_enemy:
    bl encounter_tick

route_freshness:
    ldr r0,[r4,#0xdc]
    cmp r0,#0
    subne r0,r0,#1
    strne r0,[r4,#0xdc]
    bne route_wait
.if DESKTOP
    ldr r0,[r4,#0xec]
    tst r0,#0x80000000
    beq route_wait
    tst r0,#0x40000000
    beq route_wait
    and r0,r0,#255
    mov r1,r7
.else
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
route_have_peer:
    and r1,r0,#31
.endif
    ; A guest can finish loading while the host is counting down.
    ldr r2,[r4,#0xd4]
    cmp r2,#0
    bne route_departure_pending
    cmp r7,r1
    bne route_wait
    mov r11,r0
    ldr r2,[r4,#8]
    cmp r2,#17
    beq route_guest
    cmp r2,#1
    bne route_wait
    mov r0,#1
    str r0,[r4,#0xd0]

.if DESKTOP
    cmp r7,#81
    beq route_host_readiness
    cmp r7,#24
    bne desktop_check_exit
    cmp r11,#24
    bne route_done
    b route_host_pending
desktop_check_exit:
.endif
    cmp r7,#6
    beq route_host_readiness
    cmp r7,#17
    beq route_host_readiness
    cmp r7,#31
    beq route_host_readiness
    cmp r7,#29
    bne route_host_pending
.if DESKTOP == 0
    ldr r2,=0x03000b87
    ldrb r2,[r2]
    cmp r2,#7
    blo route_wait
    mov r0,r11,lsr #5
    and r0,r0,#31
    cmp r0,r7
    bne route_wait
    b route_host_pending
.endif
route_host_readiness:
    ldr r2,[r4,#0xe4]
    mov r3,r2,lsr #8
    cmp r3,#2
    blo route_wait
.if DESKTOP
    mov r0,r11
.else
    mov r0,r11,lsr #5
    and r0,r0,#31
.endif
    cmp r0,r7
    bne route_wait

route_host_pending:
    ldr r2,[r4,#0xd4]
    cmp r2,#0
    bne route_departure_pending
    bl route_target
    cmp r2,#0
    beq route_done
    str r2,[r4,#0xd4]
.if V16
    bl visit_next
    str r0,[r4,#0x6d0]
    mov r0,#360
    str r0,[r4,#0x6d4]
.endif
    mov r0,#0
    str r0,[r4,#0xcc]
    mov r0,#12
    str r0,[r4,#0xd8]
    b route_done
route_departure_pending:
.if V16
    ; Keep advertising until the guest commits to the selected exit.
    ldr r0,[r4,#0xd8]
    cmp r0,#1
.if DESKTOP
    ldreq r0,[r4,#0x694]
.else
    ldreq r0,[r4,#0x6c8]
.endif
.if DESKTOP
    biceq r0,r0,#0x1000000
.else
    biceq r0,r0,#32
.endif
    ldreq r1,[r4,#0x6d0]
    cmpeq r0,r1
    beq route_go
    ldr r0,[r4,#0xd8]
    cmp r0,#1
    beq route_done
.endif
    ldr r0,[r4,#0xd8]
    subs r0,r0,#1
    str r0,[r4,#0xd8]
    bne route_done
    b route_go

route_guest:
.if DESKTOP
    mov r2,r11
.else
    mov r2,r11,lsr #5
    and r2,r2,#31
.endif
    cmp r2,#0
    moveq r2,r1
    cmp r2,r1
    bne route_go
    mov r0,#1
    str r0,[r4,#0xd0]
    b route_done

route_wait:
    mov r0,#0
    str r0,[r4,#0xd0]
route_done:
.if V16
    mov r0,#0
    b visit_return
visit_next:
.if DESKTOP
    ; Low halfword stays compatible with pose and damage visit stamps.
    ldr r0,[r4,#0x6d0]
    add r0,r0,#1
    mov r0,r0,lsl #16
    mov r0,r0,lsr #16
    orr r0,r0,r2,lsl #16
.else
    ; 10-bit visit number, 5-bit reviewed route, bit 5 reserved for arrival.
    ldr r0,[r4,#0x6d0]
    add r0,r0,#64
    mov r0,r0,lsl #16
    mov r0,r0,lsr #16
    bic r0,r0,#63
    orr r0,r0,r2
.endif
    bx lr
visit_abort:
    mov r0,#1
visit_return:
.endif
    ldmfd sp!,{r4-r11,lr}
    bx lr

route_target:
    mov r2,#0
    ldr r3,=v15_edge_table
    ldr r8,=0x030011e8
    ldrh r8,[r8]
    ldrh r9,[r5,#0x16]
    mov r9,r9,lsr #6
    ldrh r10,[r5,#0x18]
    mov r10,r10,lsr #6
    ldr r11,=0x03000b87
    ldrb r11,[r11]
route_target_loop:
    ldrb r0,[r3]
    cmp r0,#255
    bxeq lr
    cmp r0,r7
    blo route_target_next
    bhi route_target_stop
    ldrb r0,[r3,#3]
    tst r0,#1
    beq route_target_normal
    tst r8,#4
    beq route_target_next
    cmp r7,#9
    bne route_target_key
    tst r8,#512
    beq route_target_next
route_target_key:
    ldrb r0,[r3,#2]
    tst r8,r0
    beq route_target_next
    ldrb r0,[r3,#10]
    cmp r11,r0
    blo route_target_next
    ldrb r0,[r3,#11]
    cmp r11,r0
    bhi route_target_next
    ldrb r0,[r3,#3]
    tst r0,#1
    bne route_target_found
    ldrb r0,[r3,#4]
    cmp r9,r0
    blo route_target_next
    ldrb r0,[r3,#5]
    cmp r9,r0
    bhi route_target_next
    ldrb r0,[r3,#6]
    cmp r10,r0
    blo route_target_next
    ldrb r0,[r3,#7]
    cmp r10,r0
    bhi route_target_next
route_target_found:
    ; Keep the narrow v14 walking thresholds in quarter pixels.
    ldrb r0,[r3,#3]
    cmp r0,#0
    bne route_selected
    ldrb r0,[r3,#8]
    ldrh r1,[r5,#0x16]
    cmp r0,#2
    bne route_selected
    cmp r7,#13
    beq route_selected
    cmp r1,#196
    bhi route_target_next
route_selected:
    ldrb r2,[r3,#1]
    bx lr
route_target_normal:
    b route_target_key
route_target_next:
    add r3,r3,#ROUTE_EDGE_SIZE
    b route_target_loop
route_target_stop:
    bx lr

route_find_destination:
    stmfd sp!,{r4,r5,lr}
    ldr r3,=v15_edge_table
    mov r2,#0
route_find_loop:
    ldrb r4,[r3]
    cmp r4,#255
    beq route_find_done
    cmp r4,r0
    blo route_find_next
    bhi route_find_done
    ldrb r4,[r3,#1]
    cmp r4,r1
    bne route_find_next
    mov r2,r3
    b route_find_done
route_find_next:
    add r3,r3,#ROUTE_EDGE_SIZE
    b route_find_loop
route_find_done:
    ldmfd sp!,{r4,r5,lr}
    bx lr

route_go:
    mov r0,r7
    mov r1,r2
    bl route_find_destination
    cmp r2,#0
    beq route_done
    mov r11,r2
.if V16
    ldr r0,[r4,#8]
    cmp r0,#17
    bne visit_host
    ldrb r2,[r11,#1]
    bl visit_next
.if DESKTOP
    ldr r1,[r4,#0x694]
.else
    ldr r1,[r4,#0x6c8]
.endif
    cmp r1,r0
    bne route_wait
.if DESKTOP
    ldr r1,[r4,#0xec]
    tst r1,#0x80000000
    ldrne r1,[r4,#0xfc]
    addne r1,r1,#1
    strne r1,[r4,#0xfc]
.endif
    str r0,[r4,#0x6d0]
    mov r0,#360
    str r0,[r4,#0x6d4]
visit_host:
    mov r0,#0
    str r0,[r4,#0x6dc]
.endif
    cmp r7,#9
    bne route_load
    ldrb r0,[r11,#1]
    cmp r0,#10
    bne return_bay
    mov r0,#10
    strb r0,[r6,#0x2d]
    mov r0,#9
    ldr r1,=0x03000b87
    strb r0,[r1]
    b route_load
return_bay:
    ldr r0,=0x03000b87
    ldrb r0,[r0]
    cmp r0,#2
    moveq r0,#0
    streq r0,[r4,#0xe4]
route_load:
    ldrb r0,[r11,#9]
    ldrb r1,[r11,#8]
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
.if DESKTOP
    ; Type 0x51 uses the cross-area elevator loader, including door zero.
    ldrb r3,[r11,#1]
    cmp r7,#33
    cmpeq r3,#80
    beq cross_area
    cmp r7,#80
    cmpeq r3,#33
    bne normal_door
cross_area:
    ldr ip,=0x0806937d
normal_door:
.endif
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
