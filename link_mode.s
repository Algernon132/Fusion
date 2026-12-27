; ARM7TDMI ARM-state bootstrap and isolated two-player test arena.
; No extracted graphics are included. ROM pointers refer to the verified US ROM.
entry:
    msr cpsr_c, #0xdf
    ldr sp, =0x03007e00
    ldr r10, =0x04000000
    mov r0, #0
    add r7, r10, #0x200
    strh r0, [r7, #8]
    strh r0, [r7]
    mov r0, #0x80
    strh r0, [r10]
    ldr r0, =0x08416e8c
    ldr r1, =0x02000000
    swi #0x110000
    ldr r0, =0x02000000
    ldr r1, =0x06000000
    mov r2, #11776
    bl copy_words
    ldr r0, =font_data
    ldr r1, =0x06003000
    mov r2, #2048
    bl copy_words
    ldr r0, =0x0846b4b4
    ldr r1, =0x05000040
    mov r2, #32
    bl copy_words
    ldr r0, =0x050001e0
    ldr r1, =0x7fff7fff
    str r1, [r0]
    ldr r0, =0x05000000
    ldr r1, =0x1083
    strh r1, [r0]
    ldr r0, =0x082c6cd6
    ldr r1, =0x06010000
    ; Nine tiles in row zero (288 bytes).
    mov r2, #288
    bl copy_half
    ldr r0, =0x082c6df6
    ldr r1, =0x06010400
    mov r2, #192
    bl copy_half
    ldr r0, =0x0828dd7c
    ldr r1, =0x05000200
    mov r2, #32
    bl copy_half
    ldr r0, =0x0828dd7c
    ldr r1, =0x05000220
    mov r2, #32
    bl copy_half
    ; Tint P2 to distinguish the two players.
    ldr r0, =0x05000220
    mov r1, #1
tint:
    add r5, r0, r1, lsl #1
    ldrh r2, [r5]
    and r3, r2, #31
    mov r3, r3, lsl #10
    and r4, r2, #0x7c00
    orr r3, r3, r4, lsr #10
    and r2, r2, #0x3e0
    orr r2, r2, r3
    strh r2, [r5]
    add r1, r1, #1
    cmp r1, #16
    bne tint
    bl hide_sprites
    ldr r0, =0x1f00
    strh r0, [r10, #8]
    ldr r0, =0x1100
    strh r0, [r10]
menu:
    bl clear_map
    ldr r0, =title_text
    mov r1, #4
    mov r2, #4
    bl print
    ldr r0, =story_text
    mov r1, #7
    mov r2, #9
    bl print
    ldr r0, =link_text
    mov r1, #7
    mov r2, #12
    bl print
    ldr r0, =menu_help
    mov r1, #4
    mov r2, #17
    bl print
    mov r8, #0
    mvn r9, #0
menu_loop:
    bl wait_vblank
    bl keys
    bic r1, r0, r9
    mov r9, r0
    tst r1, #0xc0
    eorne r8, r8, #1
    mov r0, #32
    mov r1, #5
    mov r2, #9
    bl put_char
    mov r0, #32
    mov r1, #5
    mov r2, #12
    bl put_char
    mov r0, #62
    mov r1, #5
    mov r2, #9
    add r2, r2, r8, lsl #1
    add r2, r2, r8
    bl put_char
    tst r9, #9
    beq menu_loop
    cmp r8, #0
    beq story
    bl wait_release
    b link_enter
story:
    ; Restore blank hardware and invoke the original reset routine.
    mov r0, #0x80
    strh r0, [r10]
    mov r0, #0
    add r12, r10, #0x100
    strh r0, [r12, #0x28]
    add r12, r10, #0x100
    strh r0, [r12, #0x34]
    ldr r0, =0x080000c0
    bx r0
link_enter:
    ; Work RAM state: x, elevation, jump velocity, facing, local ID,
    ; remote packet, timeout, connected, previous keys.
    ldr r11, =0x02008000
    mov r0, #0
    mov r1, #0
init_state:
    str r0, [r11, r1]
    add r1, r1, #4
    cmp r1, #36
    bne init_state
    mov r0, #48
    str r0, [r11]
    mov r0, #0
    add r12, r10, #0x100
    strh r0, [r12, #0x34]
    mov r0, #0x80
    add r12, r10, #0x200
    strh r0, [r12, #0x2]
    ldr r0, =0x6003
    add r12, r10, #0x100
    strh r0, [r12, #0x28]
    bl draw_room
    ldr r0, =waiting_text
    mov r1, #2
    mov r2, #1
    bl print
link_loop:
    bl wait_vblank
    bl keys
    tst r0, #4
    bne leave_link
    str r0, [r11, #32]
    ; Read completed transfer before writing next send word.
    add r12, r10, #0x200
    ldrh r0, [r12, #0x2]
    tst r0, #0x80
    beq no_packet
    mov r0, #0x80
    add r12, r10, #0x200
    strh r0, [r12, #0x2]
    add r12, r10, #0x100
    ldrh r0, [r12, #0x28]
    tst r0, #0x40
    bne no_packet
    mov r1, r0, lsr #4
    and r1, r1, #3
    cmp r1, #1
    bhi no_packet
    eor r2, r1, #1
    add r3, r10, #0x120
    add r3, r3, r2, lsl #1
    ldrh r4, [r3]
    tst r4, #0x8000
    beq no_packet
    and r5, r4, #255
    cmp r5, #8
    blo no_packet
    cmp r5, #216
    bhi no_packet
    mov r5, r4, lsr #8
    and r5, r5, #63
    cmp r5, #56
    bhi no_packet
    ; No third/fourth unit accepted: two-player arena.
    add r12, r10, #0x100
    ldrh r5, [r12, #0x24]
    ldr r6, =0xffff
    cmp r5, r6
    bne no_packet
    add r12, r10, #0x100
    ldrh r5, [r12, #0x26]
    cmp r5, r6
    bne no_packet
    str r4, [r11, #20]
    mov r0, #90
    str r0, [r11, #24]
    ldr r0, [r11, #28]
    cmp r0, #0
    bne already_connected
    str r1, [r11, #16]
    cmp r1, #0
    moveq r0, #48
    movne r0, #176
    str r0, [r11]
    mov r0, #1
    str r0, [r11, #28]
    ldr r0, =connected_text
    mov r1, #2
    mov r2, #1
    bl print
already_connected:
no_packet:
    ldr r0, [r11, #24]
    cmp r0, #0
    beq disconnected
    subs r0, r0, #1
    str r0, [r11, #24]
    bne have_peer
    mov r0, #0
    str r0, [r11, #28]
    ldr r0, =waiting_text
    mov r1, #2
    mov r2, #1
    bl print
disconnected:
    bl hide_sprites
    b send_packet
have_peer:
    bl move_player
    ; Local sprite: local ID controls palette. Remote uses opposite ID.
    ldr r0, [r11]
    ldr r1, [r11, #4]
    ldr r2, [r11, #12]
    ldr r3, [r11, #16]
    mov r4, #0
    bl draw_player
    ldr r5, [r11, #20]
    and r0, r5, #255
    mov r1, r5, lsr #8
    and r1, r1, #63
    mov r2, r5, lsr #14
    and r2, r2, #1
    ldr r3, [r11, #16]
    eor r3, r3, #1
    mov r4, #6
    bl draw_player
send_packet:
    add r12, r10, #0x100
    ldrh r0, [r12, #0x28]
    tst r0, #0x80
    bne link_loop
    ; The child advertises its spawn even before the first completed packet.
    ldr r1, [r11, #28]
    cmp r1, #0
    bne pack_local
    tst r0, #4
    moveq r1, #48
    movne r1, #176
    str r1, [r11]
pack_local:
    ldr r1, [r11]
    ldr r2, [r11, #4]
    orr r1, r1, r2, lsl #8
    ldr r2, [r11, #12]
    orr r1, r1, r2, lsl #14
    orr r1, r1, #0x8000
    add r12, r10, #0x100
    strh r1, [r12, #0x2a]
    tst r0, #8
    beq link_loop
    tst r0, #4
    bne link_loop
    ldr r0, =0x6083
    add r12, r10, #0x100
    strh r0, [r12, #0x28]
    b link_loop
leave_link:
    mov r0, #0
    add r12, r10, #0x100
    strh r0, [r12, #0x28]
    add r12, r10, #0x100
    strh r0, [r12, #0x34]
    bl hide_sprites
    bl wait_release
    b menu
move_player:
    ldr r0, [r11, #32]
    ldr r1, [r11]
    tst r0, #0x20
    subne r1, r1, #2
    movne r2, #1
    strne r2, [r11, #12]
    tst r0, #0x10
    addne r1, r1, #2
    movne r2, #0
    strne r2, [r11, #12]
    cmp r1, #8
    movlt r1, #8
    cmp r1, #216
    movgt r1, #216
    str r1, [r11]
    ldr r1, [r11, #4]
    ldr r2, [r11, #8]
    cmp r1, #0
    bne airborne
    tst r0, #1
    moveq r2, #0
    movne r2, #10
airborne:
    add r1, r1, r2
    subs r2, r2, #1
    cmp r1, #0
    movle r1, #0
    movle r2, #0
    cmp r1, #55
    movgt r1, #55
    str r1, [r11, #4]
    str r2, [r11, #8]
    bx lr
draw_player:
    stmfd sp!, {r4-r9, lr}
    ldr r5, =0x07000000
    add r5, r5, r4, lsl #3
    ldr r6, =sprite_parts
    rsb r1, r1, #104
    mov r7, #6
part_loop:
    ldrb r8, [r6], #1
    ldrb r9, [r6], #1
    ldrh r4, [r6], #2
    add r9, r9, r1
    orr r9, r9, r4
    strh r9, [r5]
    ldrh r9, [r6], #2
    ldrh r4, [r6], #2
    cmp r2, #0
    beq no_flip
    ldrb r12, [r6]
    rsb r8, r8, #32
    sub r8, r8, r12
    eor r9, r9, #0x1000
no_flip:
    add r6, r6, #2
    add r8, r8, r0
    orr r9, r9, r8
    strh r9, [r5, #2]
    orr r4, r4, r3, lsl #12
    strh r4, [r5, #4]
    add r5, r5, #8
    subs r7, r7, #1
    bne part_loop
    ldmfd sp!, {r4-r9, pc}
draw_room:
    stmfd sp!, {r4-r7, lr}
    ldr r4, =0x0600f800
    mov r5, #0
room_row:
    mov r6, #0
room_col:
    ; Empty wall, metal structural panels and a solid floor from ROM tiles.
    mov r7, #259
    cmp r5, #3
    moveq r7, #78
    cmp r5, #17
    moveq r7, #78
    cmp r5, #18
    movge r7, #308
    cmp r5, #19
    moveq r7, #350
    cmp r6, #0
    moveq r7, #73
    cmp r6, #29
    moveq r7, #73
    orr r7, r7, #0x2000
    strh r7, [r4], #2
    add r6, r6, #1
    cmp r6, #32
    bne room_col
    add r5, r5, #1
    cmp r5, #32
    bne room_row
    ldr r0, =room_help
    mov r1, #1
    mov r2, #19
    bl print
    ldmfd sp!, {r4-r7, pc}
clear_map:
    ldr r0, =0x0600f800
    ldr r1, =0xf180f180
    mov r2, #512
clear_loop:
    str r1, [r0], #4
    subs r2, r2, #1
    bne clear_loop
    bx lr
print:
    stmfd sp!, {r4-r6, lr}
    mov r4, r0
    mov r5, r1
    mov r6, r2
print_loop:
    ldrb r0, [r4], #1
    cmp r0, #0
    beq print_done
    mov r1, r5
    mov r2, r6
    bl put_char
    add r5, r5, #1
    b print_loop
print_done:
    ldmfd sp!, {r4-r6, pc}
put_char:
    sub r0, r0, #32
    add r0, r0, #384
    orr r0, r0, #0xf000
    ldr r3, =0x0600f800
    add r3, r3, r2, lsl #6
    add r3, r3, r1, lsl #1
    strh r0, [r3]
    bx lr
hide_sprites:
    ldr r0, =0x07000000
    mov r1, #0x200
    mov r2, #128
hide_loop:
    strh r1, [r0], #8
    subs r2, r2, #1
    bne hide_loop
    bx lr
copy_words:
    ldr r3, [r0], #4
    str r3, [r1], #4
    subs r2, r2, #4
    bne copy_words
    bx lr
copy_half:
    ldrh r3, [r0], #2
    strh r3, [r1], #2
    subs r2, r2, #2
    bne copy_half
    bx lr
keys:
    add r12, r10, #0x100
    ldrh r0, [r12, #0x30]
    mvn r0, r0
    ldr r1, =0x3ff
    and r0, r0, r1
    bx lr
wait_release:
    stmfd sp!, {lr}
release_loop:
    bl keys
    cmp r0, #0
    bne release_loop
    ldmfd sp!, {pc}
wait_vblank:
    ldrh r0, [r10, #6]
    cmp r0, #160
    bhs wait_vblank
wait_visible:
    ldrh r0, [r10, #6]
    cmp r0, #160
    blo wait_visible
    bx lr
.align 4
sprite_parts:
    ; x,y,attr0 shape, attr1 size, tile, width (10 bytes per part)
    .byte 0,0
    .short 0,0x4000,0,16
    .byte 16,0
    .short 0x8000,0,4,8
    .byte 0,32
    .short 0x4000,0,6,16
    .byte 16,32
    .short 0,0,8,8
    .byte 0,16
    .short 0,0x4000,2,16
    .byte 16,16
    .short 0x8000,0,5,8
title_text: .asciz "FUSION OVERDRIVE"
story_text: .asciz "STORY MODE"
link_text: .asciz "LINK MODE"
menu_help: .asciz "UP DOWN / A TO SELECT"
waiting_text: .asciz "WAITING FOR PLAYER 2      "
connected_text: .asciz "LINK ACTIVE - TWO PLAYERS "
room_help: .asciz "LEFT RIGHT  A JUMP  SEL EXIT"
.align 4
font_data:
