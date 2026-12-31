; Overdrive v4 native-engine cooperative room prototype, ARM state.
; Entry points are reached through small Thumb BL veneers.
; CALL is expanded by coop_build.py (native functions are Thumb).
; Private IWRAM scratch 0x03006000..0x030067ff (above native globals).
; 00 magic, 04 menu label, 08 role, 0c connection timeout.
; 10/14 tx/rx indices, 18..1f tx, 20..27 rx, 28..2f remote.
; 30 render ready, 100..30b local backup, 340..37b remote gfx,
; 380..3bf remote palette, 400..463 local palette backup.
menu_init:
    stmfd sp!, {r4,lr}
    ldr r0, =0x03006000
    mov r1, #0
    mov r2, #0x800
    bl zero_words
    call 0x0809e751
    ldmfd sp!, {r4,lr}
    bx lr

menu_input:
    stmfd sp!, {r4-r8,lr}
    ldr r4, =0x03006000
    ldr r5, =0x03001484
    ldrh r0, [r5,#10]
    cmp r0, #0
    bne menu_normal
    ldr r0, [r4,#4]
    cmp r0, #0
    bne menu_label_done
    mov r0, #1
    str r0, [r4,#4]
    ldr r0, =menu_label
    ldr r1, =0x0600a9e0
    bl draw_native_text
menu_label_done:
    ldr r6, =0x030011ec
    ldrh r7, [r6]
    ldrb r8, [r5,#13]
    cmp r8, #5
    bne menu_check_exit
    tst r7, #9
    bne menu_launch
    tst r7, #0x60
.if V6
    bne menu_return_exit
    ; Native update must still run: it builds and uploads the menu OAM.
    ; Present EXIT to the old state machine while filtering selection keys.
    mov r0,#111
    bl move_helmet
    mov r8,#5
    b menu_render
menu_return_exit:
    mov r0,#15
    bl move_helmet
    mov r8,#4
    b menu_render
menu_check_exit:
    cmp r8, #4
    bne menu_normal
    tst r7, #0x10
    beq menu_normal
    mov r0,#111
    bl move_helmet
    mov r8,#5
menu_render:
    mov r0,#4
    strb r0,[r5,#13]
    mov r0,#0
    strh r0,[r6]
    call 0x0809eab1
    strh r7,[r6]
    strb r8,[r5,#13]
    mov r0,#0
    ldmfd sp!,{r4-r8,lr}
    bx lr
.else
    beq menu_idle
    mov r0, #4
    strb r0, [r5,#13]
    mov r0, #15
    bl move_helmet
    b menu_idle
menu_check_exit:
    cmp r8, #4
    bne menu_normal
    tst r7, #0x90
    beq menu_normal
    mov r0, #5
    strb r0, [r5,#13]
    mov r0, #111
    bl move_helmet
menu_idle:
    mov r0,#0
    ldmfd sp!,{r4-r8,lr}
    bx lr
.endif
menu_normal:
    call 0x0809eab1
    ldmfd sp!, {r4-r8,lr}
    bx lr
menu_launch:
    ldr r0, =0x434f4f50
    str r0, [r4]
    mov r0, #0
    str r0, [r4,#8]
    str r0, [r4,#12]
    mov r0, #2
    ldmfd sp!, {r4-r8,lr}
    bx lr
move_helmet:
    ldr r1, =0x0300149c
    mov r2, #23
helmet_find:
    ldrb r3, [r1,#4]
    cmp r3, #1
    strheq r0, [r1]
    bxeq lr
    add r1, r1, #28
    subs r2,r2,#1
    bne helmet_find
    bx lr
draw_native_text:
    stmfd sp!, {r4-r8,lr}
    sub sp,sp,#4
    mov r4,r0
    mov r5,r1
    mov r6,#0
text_loop:
    ldrh r7,[r4],#2
    cmp r7,#0
    beq text_done
    mov r0,r7
    call 0x08079119
    mov r8,r0
    mov r0,r7
    mov r1,r5
    mov r2,r8
    mov r3,r6
    mov ip,#0
    str ip,[sp]
    call 0x0807913d
    add r6,r6,r8
    add r5,r5,r6,lsr #3
    ; each tile is 32 bytes, not 1: compensate for the preceding addition
    mov r0,r6,lsr #3
    rsb r0,r0,r0,lsl #5
    add r5,r5,r0
    and r6,r6,#7
    b text_loop
text_done:
    add sp,sp,#4
    ldmfd sp!, {r4-r8,lr}
    bx lr
.align 4
menu_label: .short 0x8c,0x89,0x8e,0x8b,0x40,0x8d,0x8f,0x84,0x85,0
.ltorg

; First room initialization, before native SamusInit. Demo reset is a
; native zeroing helper and does not write SRAM.
init_samus:
    stmfd sp!, {r4,lr}
    bl active
    cmp r0,#0
    beq init_normal
.if V10
    ldr r1,=0x030060c0
    ldr r0,[r1]
    cmp r0,#0
    bne init_normal
    mov r0,#1
    str r0,[r1]
.endif
    call 0x08080531
    ldr r1, =0x03000000
    mov r0,#0
    strb r0,[r1,#0x1e]
    ldr r1, =0x03000be0
    strh r0,[r1]
    strh r0,[r1,#2]
    ldr r1, =0x03001242
    strb r0,[r1]
init_normal:
    call 0x0800c451
    ldmfd sp!, {r4,lr}
    bx lr

; Called from RoomReset where normal fresh games select ability count.
initial_abilities:
    stmfd sp!, {r4,lr}
    mov r4,r0
    bl active
    cmp r0,#0
    beq ability_normal
    ldr r1, =0x03000000
.if V10
    mov r0,#0
    strb r0,[r1,#0x2c]
    strb r0,[r1,#0x2e]
    mov r0,#5
    strb r0,[r1,#0x1b]
    mov r0,#1
    strb r0,[r1,#0x1d]
    ldr r1, =0x03000b87
    mov r0,#1
    strb r0,[r1]
.else
    mov r0,#2
    strb r0,[r1,#0x2c]
    mov r0,#40
    strb r0,[r1,#0x2e]
    mov r0,#5
    strb r0,[r1,#0x1b]
    mov r0,#1
    strb r0,[r1,#0x1d]
    ldr r1, =0x03000b87
    mov r0,#25
    strb r0,[r1]
.endif
.if V11 == 0
    ldr r1, =0x03001310
    mov r0,#199
    strh r0,[r1]
    strh r0,[r1,#2]
    mov r0,#30
    strh r0,[r1,#4]
    strh r0,[r1,#6]
    mov r0,#1
    strb r0,[r1,#13]
.endif
    ldr r1, =0x03001244
    mov r0,#0x10
    strh r0,[r1,#0x12]
.if V11
    mov r4,#0
.else
    mov r4,#5
.endif
ability_normal:
    mov r0,r4
    call 0x0807df05
    ldmfd sp!, {r4,lr}
    bx lr

skip_save:
    stmfd sp!, {r4,lr}
    bl active
    cmp r0,#0
    bne no_save
    call 0x08080069
no_save:
    ldmfd sp!, {r4,lr}
    bx lr

room_reset:
    stmfd sp!, {r4,lr}
    call 0x08064aed
    bl active
    cmp r0,#0
    beq room_reset_done
    ldr r1, =0x03001244
.if V10
.if V16
    ldr r2,=0x030066dc
    mov r0,#1
    str r0,[r2]
.endif
    ; RoomReset runs for every door. Apply the ship spawn once.
    ldr r2,=0x030060c0
    ldr r0,[r2]
    cmp r0,#1
    bne room_reset_done
    mov r0,#2
    str r0,[r2]
    mov r0,#1664
    strh r0,[r1,#0x16]
    mov r0,#480
    strh r0,[r1,#0x18]
.else
    ; Spawn in the verified central arena above the native floor.
    ldr r0, =0x400
    strh r0,[r1,#0x16]
    ldr r0, =0x500
    strh r0,[r1,#0x18]
.endif
    mov r0,#4
    strb r0,[r1,#1]
    mov r0,#2
    strb r0,[r1,#0x20]
    mov r0,#0
    strb r0,[r1,#0x21]
    strb r0,[r1,#0x22]
.if V10 == 0
    ldr r1, =0x03000000
    mov r0,#1
    strb r0,[r1,#0x2a]
    strb r0,[r1,#0x2b]
.endif
room_reset_done:
    ldmfd sp!, {r4,lr}
    bx lr

; Load native sprite gfx/data then clear actors in isolated co-op arena.
sprite_load:
    stmfd sp!, {r4,lr}
    call 0x0800f6b5
    bl active
    cmp r0,#0
    beq sprite_load_done
.if V10 == 0
    ldr r0, =0x03000140
    mov r1,#0
    mov r2,#0x540
    bl zero_words
.endif
sprite_load_done:
    ldmfd sp!, {r4,lr}
    bx lr

; Early, lightweight link poll once per gameplay frame.
early_tick:
    stmfd sp!, {r4,lr}
    call 0x0800df59
.if V11 == 0
    ldr r1,=0x03001310
    ldrb r0,[r1,#10]
    orr r0,r0,#1
    strb r0,[r1,#10]
.endif
    bl active
    cmp r0,#0
    beq early_done
    ldr r0, =0x03000be0
    ldrh r0,[r0]
.if V13
    cmp r0,#5
    beq exit_during_ko
.endif
    cmp r0,#2
    bne early_done
.if V13
exit_during_ko:
.endif
    ldr r0, =0x030011e8
    ldrh r0,[r0]
    and r0,r0,#12
    cmp r0,#12
.if V13
    beq exit_link_now
    ldr r0,=0x03000be0
    ldrh r0,[r0]
    cmp r0,#2
    beq early_poll
    b early_done
exit_link_now:
.if V16
    ldr ip,=0x087a1010
    mov lr,pc
    bx ip
.endif
.else
    bne early_poll
.endif
    ldr r0, =0x03006000
    mov r1,#0
    str r1,[r0]
    ldr r0, =0x04000128
    strh r1,[r0]
    ; Reset through the normal cartridge boot path. Returning directly
    ; to file select leaves gameplay VBlank/fade state installed.
    ldr r0,=0x04000208
    strh r1,[r0]
    ldr r0,=0x04000134
    strh r1,[r0]
    ldr r0,=0x080000c0
    bx r0
early_poll:
.if V10 == 0
    ldr r0, =0x03000000
    mov r1,#1
    strb r1,[r0,#0x2a]
    strb r1,[r0,#0x2b]
.endif
    bl link_poll
.if V10
    call 0x087a100c
.if V16
    cmp r0,#1
    beq exit_link_now
.endif
.endif
early_done:
    ldmfd sp!, {r4,lr}
    bx lr
active:
    ldr r0, =0x03006000
    ldr r0,[r0]
    ldr ip, =0x434f4f50
    cmp r0,ip
    moveq r0,#1
    movne r0,#0
    bx lr
zero_words:
    str r1,[r0],#4
    subs r2,r2,#4
    bne zero_words
    bx lr
copy_words:
    ldr r3,[r0],#4
    str r3,[r1],#4
    subs r2,r2,#4
    bne copy_words
    bx lr
.ltorg
; Four-word atomic snapshots: x/facing/weapon, y/aim, pose/frame,
; and a checksum. Sender freezes a snapshot for all four transfers.
; 10 tx index, 14 rx index, 18..1f tx, 20..27 staging,
; 28..2f committed remote, 30 graphics-ready flag.
; V4_LINK_POLL_BEGIN
link_poll:
    stmfd sp!, {r4-r8,lr}
    ldr r4,=0x03006000
    ldr r5,=0x04000120
    ldr r6,=0x03001244
    ldrh r0,[r5,#0x8]
    and r1,r0,#0x7000
    cmp r1,#0x6000
    beq serial_configured
    mov r0,#0
    strh r0,[r5,#0x14]
    ldrh r0,[r5,#0xe0]
    bic r0,r0,#0x80
    strh r0,[r5,#0xe0]
    ldr r0,=0x6003
    strh r0,[r5,#0x8]
    mov r0,#0
    str r0,[r4,#16]
    str r0,[r4,#20]
    mov r0,#0x80
    strh r0,[r5,#0xe2]
    b serial_send
serial_configured:
    ldr r1,[r4,#12]
    cmp r1,#0
    subne r1,r1,#1
    str r1,[r4,#12]
    ldrh r1,[r5,#0xe2]
    tst r1,#0x80
    beq serial_send
    mov r1,#0x80
    strh r1,[r5,#0xe2]
    tst r0,#0x40
    bne serial_bad
    and r7,r0,#0x30
    cmp r7,#0x10
    bhi serial_bad
    ldrh r1,[r5,#0x4]
    ldr r2,=0xffff
    cmp r1,r2
    bne serial_bad
    ldrh r1,[r5,#0x6]
    cmp r1,r2
    bne serial_bad
    ; role 0 reads multiplayer slot 1, role 1 reads slot 0
    cmp r7,#0
    ldrheq r8,[r5,#0x2]
    ldrhne r8,[r5,#0x0]
    cmp r8,r2
    beq serial_bad
    ; advance tx only on completed exchanges
    ldr r1,[r4,#16]
    add r1,r1,#1
    and r1,r1,#3
    str r1,[r4,#16]
    mov r1,r8,lsr #14
    ldr r2,[r4,#20]
    cmp r1,#0
    moveq r2,#0
    cmp r1,r2
    bne serial_reset_rx
    add r3,r4,#32
    add r3,r3,r1,lsl #1
    strh r8,[r3]
    add r2,r2,#1
    and r2,r2,#3
    str r2,[r4,#20]
    cmp r1,#3
    bne serial_send
    ; checksum (14-bit) across all three tagged words
    ldrh r0,[r4,#32]
    ldrh r1,[r4,#34]
    ldrh r2,[r4,#36]
    eor r3,r0,r1
    eor r3,r3,r2
    eor r3,r3,#0x35
    mov r3,r3,lsl #18
    mov r3,r3,lsr #18
    orr r3,r3,#0xc000
    cmp r3,r8
    bne serial_send
    and r3,r2,#63
    cmp r3,#47
    bhi serial_send
    cmp r3,#23
    beq serial_send
    cmp r3,#32
    blo serial_pose_ok
    cmp r3,#38
    blo serial_send
serial_pose_ok:
    mov r3,r1,lsr #11
    and r3,r3,#7
    cmp r3,#5
    bhi serial_send
    mov r3,r0,lsl #20
    mov r3,r3,lsr #20
    cmp r3,#0xc40
    bhs serial_send
    mov r3,r1,lsl #21
    mov r3,r3,lsr #21
    cmp r3,#0x600
    bhs serial_send
    ldr r0,[r4,#32]
    ldr r1,[r4,#36]
    str r0,[r4,#40]
    str r1,[r4,#44]
    mov r0,#120
    str r0,[r4,#12]
    ; record role once, and offset the second player at first connection
    ldr r0,[r4,#8]
    cmp r0,#0
    bne serial_send
    mov r0,#1
    orr r0,r0,r7
    str r0,[r4,#8]
    cmp r7,#0
    beq serial_send
    ldrh r0,[r6,#0x16]
    cmp r0,#0x400
    subeq r0,r0,#0x100
    strheq r0,[r6,#0x16]
    b serial_send
serial_bad:
    mov r0,#0
    str r0,[r4,#16]
serial_reset_rx:
    mov r0,#0
    str r0,[r4,#20]
serial_send:
    ldrh r0,[r5,#0x8]
    tst r0,#0x80
    bne serial_done
    ldr r7,[r4,#16]
    cmp r7,#0
    bne serial_word
    ldrh r0,[r6,#0x16]
    mov r0,r0,lsl #20
    mov r0,r0,lsr #20
    ldrh r1,[r6,#0x12]
    tst r1,#0x20
    orrne r0,r0,#0x1000
    ldrb r1,[r6,#8]
    tst r1,#1
    orrne r0,r0,#0x2000
    strh r0,[r4,#24]
    ldrh r1,[r6,#0x18]
    mov r1,r1,lsl #21
    mov r1,r1,lsr #21
    ldrb r2,[r6,#7]
    and r2,r2,#7
    orr r1,r1,r2,lsl #11
    orr r1,r1,#0x4000
    strh r1,[r4,#26]
    ldrb r2,[r6,#1]
    and r2,r2,#63
    ldrb r3,[r6,#0x22]
    and r3,r3,#127
    orr r2,r2,r3,lsl #6
    ; flag for the ledge-grab reverse input
    ldr r3,=0x030011e8
    ldrh r3,[r3]
    ldrh r8,[r6,#0x12]
    eor r8,r8,#0x30
    tst r3,r8
    orrne r2,r2,#0x2000
    orr r2,r2,#0x8000
    strh r2,[r4,#28]
    eor r0,r0,r1
    eor r0,r0,r2
    eor r0,r0,#0x35
    mov r0,r0,lsl #18
    mov r0,r0,lsr #18
    orr r0,r0,#0xc000
    strh r0,[r4,#30]
serial_word:
    add r1,r4,#24
    add r1,r1,r7,lsl #1
    ldrh r1,[r1]
    strh r1,[r5,#0xa]
    ; master starts only when the cable is ready; slave never starts
    ldrh r0,[r5,#0x8]
    tst r0,#4
    bne serial_done
    tst r0,#8
    beq serial_done
    ldr r0,=0x6083
    strh r0,[r5,#0x8]
serial_done:
    ldmfd sp!,{r4-r8,lr}
    bx lr
.ltorg
; V4_LINK_POLL_END

draw_hook:
    stmfd sp!, {r4-r11,lr}
    call 0x0800c595
    bl active
    cmp r0,#0
    beq draw_done
    ldr r4,=0x03006000
    mov r0,#0
    str r0,[r4,#48]
.if DESKTOP
    ; Snapshot local data before the temporary peer swap. Publish sequence last.
    add r1,r4,#0x6e0
    ldr r2,=0x03001244
    ldrh r3,[r2,#0x16]
    strh r3,[r1]
    ldrh r3,[r2,#0x18]
    strh r3,[r1,#2]
    ldrb r3,[r2,#1]
    strb r3,[r1,#4]
    ldrb r3,[r2,#0x22]
    strb r3,[r1,#5]
    ldrb r3,[r2,#7]
    strb r3,[r1,#6]
    ldrb r3,[r2,#8]
    strb r3,[r1,#7]
    ldrh r3,[r2,#0x12]
    strh r3,[r1,#8]
    ldr r3,[r4,#0x6d0]
    strh r3,[r1,#10]
    ldr r3,[r1,#12]
    add r3,r3,#1
    str r3,[r1,#12]
    ; Native message tiles overlap the partner and link badge banks.
    ldr r0,[r4,#0xec]
    tst r0,#0x08000000
    bne draw_poll
.endif
.if V10
    ldr r1,[r4,#0xd0]
    cmp r1,#0
    beq draw_poll
.endif
    ldr r0,[r4,#12]
    cmp r0,#0
    beq draw_poll
    ; Do not draw wrapped OAM when partner is outside the camera.
    ldr r5,=0x03001244
    ldrh r6,[r4,#40]
    ldrh r7,[r4,#42]
    ldrh r8,[r4,#44]
    mov r0,r6,lsl #20
    mov r0,r0,lsr #20
    ldr r1,=0x03001228
    ldrh r2,[r1]
    sub r0,r0,r2
    add r0,r0,#128
    cmp r0,#1216
    bhi draw_poll
.if V10
    mov r0,r7,lsl #20
    mov r0,r0,lsr #20
.else
    mov r0,r7,lsl #21
    mov r0,r0,lsr #21
.endif
    ldrh r2,[r1,#2]
    sub r0,r0,r2
    add r0,r0,#192
    cmp r0,#1024
    bhi draw_poll
    ldr r9,=0x030011ee
    ldrb r10,[r9]
    cmp r10,#96
    bhi draw_poll
    ; IRQ cannot see the temporary remote Samus context.
    ldr r11,=0x04000208
    ldrh r0,[r11]
    stmfd sp!,{r0}
    mov r0,#0
    strh r0,[r11]
    mov r0,r5
    add r1,r4,#0x100
    ldr r2,=0x20c
    bl copy_words
    ldr r0,=0x03004d28
    add r1,r4,#0x400
    mov r2,#100
    bl copy_words
    ldr r0,=0x030011e8
    ldrh r1,[r0]
    stmfd sp!,{r1}
    mov r1,#0
    strh r1,[r0]
    mov r0,r5
    mov r1,#0
    mov r2,#44
    bl zero_words
    ldr r0,=0x030012d8
    mov r2,#56
    bl zero_words
    and r0,r8,#63
    strb r0,[r5,#1]
    mov r0,r8,lsr #6
    and r0,r0,#127
    strb r0,[r5,#0x22]
.if V10
    mov r0,r7,lsr #12
.else
    mov r0,r7,lsr #11
.endif
    and r0,r0,#7
    strb r0,[r5,#7]
    mov r0,r6,lsl #20
    mov r0,r0,lsr #20
    strh r0,[r5,#0x16]
.if V10
    mov r0,r7,lsl #20
    mov r0,r0,lsr #20
.else
    mov r0,r7,lsl #21
    mov r0,r0,lsr #21
.endif
    strh r0,[r5,#0x18]
    mov r0,#0
    tst r6,#0x2000
    movne r0,#1
    strb r0,[r5,#8]
    mov r0,#0x10
    tst r6,#0x1000
    movne r0,#0x20
    strh r0,[r5,#0x12]
    tst r8,#0x2000
    eorne r1,r0,#0x30
    moveq r1,#0
    ldr r2,=0x030011e8
    strh r1,[r2]
    cmp r0,#0x20
    moveq r0,#1
    movne r0,#0
    call 0x0800b479
    call 0x0800c595
    ; Save the graphics pointers and palette independently.
    ldr r0,=0x0300129c
    add r1,r4,#0x340
    mov r2,#60
    bl copy_words
    ldr r0,=0x03004d28
    add r1,r4,#0x380
    mov r2,#64
    bl copy_words
    ; Remap only the newly appended OAM entries.
    ldrb r1,[r9]
    ldr r0,=0x03000de8
    add r0,r0,r10,lsl #3
remap_loop:
    cmp r10,r1
    bhs remap_done
    ldrh r2,[r0,#4]
.if V10
    ; Avoid the gunship tiles and palettes in the old arena banks.
    add r2,r2,#0x340
    eor r2,r2,#0xc000
.else
    add r2,r2,#0x200
    eor r2,r2,#0x8000
.endif
    strh r2,[r0,#4]
    add r0,r0,#8
    add r10,r10,#1
    b remap_loop
remap_done:
    ; Restore every piece of local player state before releasing IRQs.
    add r0,r4,#0x100
    mov r1,r5
    ldr r2,=0x20c
    bl copy_words
    add r0,r4,#0x400
    ldr r1,=0x03004d28
    mov r2,#100
    bl copy_words
    ldmfd sp!,{r1}
    ldr r0,=0x030011e8
    strh r1,[r0]
    mov r0,#1
    str r0,[r4,#48]
    ldmfd sp!,{r0}
    strh r0,[r11]
draw_poll:
    bl link_poll
.if DESKTOP
    ldr r0,[r4,#0xec]
    tst r0,#0x08000000
    bne draw_done
.endif
.if V6
.if V7
    call 0x087a1004
.else
    bl link_badge
.endif
.endif
draw_done:
    ldmfd sp!,{r4-r11,lr}
    bx lr
.ltorg

vblank_hook:
    stmfd sp!, {r4-r8,lr}
    call 0x0800df95
    bl active
    cmp r0,#0
    beq vblank_done
    ldr r4,=0x03006000
.if DESKTOP
    ldr r0,[r4,#0xec]
    tst r0,#0x08000000
    bne vblank_done
.endif
.if V6
.if V7
    call 0x087a1008
.else
    bl badge_upload
.endif
.endif
    ldr r0,[r4,#48]
    cmp r0,#0
    beq vblank_done
    add r4,r4,#0x340
.if V10
    ldr r5,=0x06016800
.else
    ldr r5,=0x06014000
.endif
    ldr r6,=gfx_ranges
    mov r7,#6
gfx_loop:
    ldrh r0,[r6],#2
    ldrh r1,[r6],#2
    add r1,r5,r1,lsl #5
    add r0,r4,r0
    ldrh r2,[r0,#4]
    ldr r0,[r0]
.if V6
    cmp r2,#2
    blo gfx_next
    tst r2,#1
    bne gfx_next
    add r3,r0,r2
    cmp r3,#0x08800000
    bhi gfx_next
.else
    cmp r2,#0
    beq gfx_next
.endif
    cmp r2,#0x400
    bhi gfx_next
    cmp r0,#0x08000000
    blo gfx_next
    cmp r0,#0x08800000
    bhs gfx_next
    ; Native DMA3 uses 16-bit transfers, including odd source alignment.
    ldr r3,=0x040000d4
    str r0,[r3]
    str r1,[r3,#4]
    mov r2,r2,lsr #1
    orr r2,r2,#0x80000000
    str r2,[r3,#8]
gfx_next:
    subs r7,r7,#1
    bne gfx_loop
    ; Distinguish the remote suit with a warmer palette (same art).
    add r0,r4,#64
.if V10
    ldr r1,=0x05000380
.else
    ldr r1,=0x05000300
.endif
    mov r2,#32
tint_loop:
    ldrh r3,[r0],#2
    and r5,r3,#31
    cmp r5,#23
    addlo r5,r5,#8
    bic r3,r3,#31
    orr r3,r3,r5
    strh r3,[r1],#2
    subs r2,r2,#1
    bne tint_loop
vblank_done:
    ldmfd sp!,{r4-r8,lr}
    bx lr
.align 4
gfx_ranges: .short 4,0,12,32,20,20,28,52,44,64,52,96
.ltorg
