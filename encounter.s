; Link-only encounter bookkeeping. Native primary slot 2, with room and ID
; checks before every write. No projectile is injected into the other game.
; 680 actor, 684 last HP, 688 local total, 68c remote total, 690 TX turn.
; Totals survive serial timeouts. A door, not a handshake, resets the fight.
encounter_tick:
    stmfd sp!,{r5-r9,lr}
    add r5,r4,#0x680
    ldr r6,=0x030001b0
    cmp r7,#9
    moveq r8,#118
    moveq r9,#4
    movne r8,#58
    movne r9,#150
    ldrb r0,[r6,#29]
    cmp r0,r8
    bne enemy_done
    ldrh r0,[r6]
    tst r0,#1
    beq enemy_done
    ldrh r1,[r6,#20]
    cmp r1,r9
    bhi enemy_done
    ldr r0,[r5]
    cmp r0,#0
    bne enemy_check
    ; The transformation briefly reuses the previous one-HP pickup.
    cmp r1,r9
    bne enemy_done
    str r8,[r5]
    str r9,[r5,#4]
enemy_check:
.if DESKTOP
    cmp r1,#0
    beq desktop_no_position
    ldr r0,[r4,#0xf4]
    ldr r2,[r4,#0x6d0]
    orr r2,r8,r2,lsl #16
    cmp r0,r2
    bne desktop_no_position
    ldr r0,[r4,#8]
    cmp r0,#17
    bne desktop_no_position
    ldr r0,[r4,#0xf0]
    strh r0,[r6,#4]
    mov r0,r0,lsr #16
    strh r0,[r6,#2]
    ldr r0,[r4,#0xf8]
    add r0,r0,#1
    str r0,[r4,#0xf8]
desktop_no_position:
    ; Same monotonic merge as enemy_receive. A repeated cable total is harmless.
    ldr r0,[r4,#0x69c]
    mov r2,r0,lsr #16
    ldr r3,[r4,#0x6d0]
    mov r3,r3,lsl #16
    mov r3,r3,lsr #16
    cmp r2,r3
    bne desktop_damage_done
    mov r2,r0,lsr #8
    and r2,r2,#255
    cmp r2,r8
    bne desktop_damage_done
    and r0,r0,#255
    cmp r0,r9
    bhi desktop_damage_done
    ldr r2,[r5,#12]
    cmp r0,r2
    strhi r0,[r5,#12]
desktop_damage_done:
.endif
    ldr r2,[r5,#4]
    cmp r2,#0
    beq enemy_done
    cmp r1,r2
    bhi enemy_done
    sub r2,r2,r1
    ldr r3,[r5,#8]
    add r3,r3,r2
    str r3,[r5,#8]
    ldr r2,[r5,#12]
    add r3,r3,r2
    subs r9,r9,r3
    movlo r9,#0
    str r9,[r5,#4]
    cmp r9,r1
    bhs enemy_done
    strh r9,[r6,#20]
    cmp r9,#0
    moveq r0,#87
    strbeq r0,[r6,#36]
enemy_done:
    ldmfd sp!,{r5-r9,lr}
    bx lr

; Schedule after each room report. Leave at least one turn for projectiles.
enemy_send:
    add r5,r4,#0x680
    ldr r0,[r5]
    cmp r0,#0
    beq combat_find
    ldr r1,[r4,#0xd0]
    cmp r1,#0
    beq combat_find
    ldr r2,[r4,#0xcc]
    cmp r2,#0
    beq combat_find
    cmp r2,#2
    beq enemy_damage
    ldr r1,[r4,#8]
    cmp r1,#1
    bne combat_find
    ldr r1,[r5,#4]
    cmp r1,#0
    beq enemy_damage
    ldr r6,=0x030001b0
    ldrb r1,[r6,#29]
    cmp r0,r1
    bne combat_find
    ldr r1,[r5,#16]
    eor r1,r1,#1
    str r1,[r5,#16]
    cmp r1,#0
    beq enemy_y
    ldrh r1,[r6,#4]
    cmp r0,#58
    subeq r1,r1,#2048
    mov r1,r1,lsr #3
    and r1,r1,#255
    orr r1,r1,#256
    b enemy_pack
enemy_y:
    ldrh r1,[r6,#2]
    mov r1,r1,lsr #3
    and r1,r1,#255
    orr r1,r1,#512
    b enemy_pack
enemy_damage:
    ldr r1,[r5,#8]
enemy_pack:
    cmp r0,#58
    orreq r1,r1,#1024
    mov r2,r1
    bl combat_fold
    orr r1,r1,r2,lsl #11
    orr r1,r1,#0x4000
    strh r1,[r4,#28]
    mov r0,#4
    b combat_scheduled

enemy_receive:
    ldr r0,[r4,#0xd0]
    cmp r0,#0
    beq combat_return
    bic r2,r8,#0xf000
    bl combat_fold
    cmp r2,#0
    bne combat_return
    add r5,r4,#0x680
    ldr r6,=0x030001b0
    tst r8,#1024
    moveq r0,#118
    moveq r1,#71
    movne r0,#58
    movne r1,#38
    ldr r2,=0x0300002d
    ldrb r2,[r2]
    cmp r1,r2
    ldreq r2,[r5]
    cmpeq r0,r2
    bne combat_return
    and r3,r8,#255
    and r2,r8,#768
    cmp r2,#0
    bne enemy_position
    cmp r0,#58
    moveq r1,#150
    movne r1,#4
    cmp r3,r1
    bhi combat_return
    ldr r1,[r5,#12]
    cmp r3,r1
    strhi r3,[r5,#12]
    b combat_return
enemy_position:
.if DESKTOP
    ; Do not let a delayed single-axis cable report undo the paired update.
    ldr r1,[r4,#0xf4]
    cmp r1,#0
    bne combat_return
.endif
    ldr r1,[r4,#8]
    cmp r1,#17
    ldrbeq r1,[r6,#29]
    cmpeq r1,r0
    bne combat_return
    ldrh r1,[r6]
    tst r1,#1
    beq combat_return
    ldrh r1,[r6,#20]
    cmp r1,#0
    beq combat_return
    mov r3,r3,lsl #3
    cmp r2,#256
    bne enemy_height
    cmp r0,#58
    addeq r3,r3,#2048
    cmp r0,#58
    beq boss_x
    cmp r3,#256
    blo combat_return
    cmp r3,#1792
    bhi combat_return
    b enemy_write_x
boss_x:
    cmp r3,#2944
    blo combat_return
    cmp r3,#3904
    bhi combat_return
enemy_write_x:
    strh r3,[r6,#4]
    b combat_return
enemy_height:
    cmp r2,#512
    bne combat_return
    cmp r0,#58
    moveq r1,#1984
    movne r1,#640
    subs r1,r1,r3
    cmp r1,#384
    strhls r3,[r6,#2]
    b combat_return
.ltorg
