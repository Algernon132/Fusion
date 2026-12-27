; Overdrive Arena v5, independent PvP experiment, ARM state.
; Entry points are reached through small Thumb BL veneers.
; CALL is expanded by coop_build.py (native functions are Thumb).
; Private IWRAM scratch 0x03006000..0x030067ff (above native globals).
; 00 magic, 04 menu label, 08 role, 0c connection timeout.
; 10/14 tx/rx indices, 18..1f tx, 20..27 rx, 28..2f remote.
; 30 render ready, 100..30b local backup, 340..37b remote gfx,
; 380..3bf remote palette, 400..463 local palette backup.
; Arena state: 34 valid render position, 38/3c render x/y,
; 40 outgoing damage total (4 HP units modulo 64), 44 peer damage total,
; 48 event alternation, 4c scan cursor, 50 outgoing hit cooldown,
; 54 KO immunity, 58 defeats, 5c hit flash, 60 visual frame count,
; 64/68 valid pose/projectile packet counters, 6c damage units applied.
; 70 interpolation frames remaining, 74 last pose receive frame, 80 rendered pose,
; 84 frozen transmit payload prepared.
; 480..57f local projectile trackers, 580..67f remote projectile trackers.
; Tile 3f0..3f3 / OBJ palette 15 reserved for original arena effects.
; All arena additions are gated by active() and keep v4 source unchanged.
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
    ldr r1, =0x03001310
    mov r0,#199
    strh r0,[r1]
    strh r0,[r1,#2]
    mov r0,#30
    strh r0,[r1,#4]
    strh r0,[r1,#6]
    mov r0,#1
    strb r0,[r1,#13]
    ldr r1, =0x03001244
    mov r0,#0x10
    strh r0,[r1,#0x12]
    mov r4,#5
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
    ; Spawn in the verified central arena above the native floor.
    ldr r0, =0x400
    strh r0,[r1,#0x16]
    ldr r0, =0x500
    strh r0,[r1,#0x18]
    mov r0,#4
    strb r0,[r1,#1]
    mov r0,#2
    strb r0,[r1,#0x20]
    mov r0,#0
    strb r0,[r1,#0x21]
    strb r0,[r1,#0x22]
    ldr r1, =0x03000000
    mov r0,#1
    strb r0,[r1,#0x2a]
    strb r0,[r1,#0x2b]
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
    ldr r0, =0x03000140
    mov r1,#0
    mov r2,#0x540
    bl zero_words
sprite_load_done:
    ldmfd sp!, {r4,lr}
    bx lr

; Early, lightweight link poll once per gameplay frame.
early_tick:
    stmfd sp!, {r4,lr}
    call 0x0800df59
    ldr r1,=0x03001310
    ldrb r0,[r1,#10]
    orr r0,r0,#1
    strb r0,[r1,#10]
    bl active
    cmp r0,#0
    beq early_done
    ldr r0, =0x03000be0
    ldrh r0,[r0]
    cmp r0,#2
    bne early_done
    ldr r0, =0x030011e8
    ldrh r0,[r0]
    and r0,r0,#12
    cmp r0,#12
    bne early_poll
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
    ldr r0, =0x03000000
    mov r1,#1
    strb r1,[r0,#0x2a]
    strb r1,[r0,#0x2b]
    bl link_poll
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
; Four-word atomic pose/projectile packets with CRC8 and cumulative damage.
; Sender freezes the payload for all four transfers. V5 swaps wire middle tags.
; 10 tx index, 14 rx index, 18..1f tx, 20..27 staging,
; 28..2f committed remote, 30 graphics-ready flag.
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
    str r0,[r4,#0x84]
    mov r0,#0x80
    strh r0,[r5,#0xe2]
    b serial_send
serial_configured:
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
    cmp r1,#0
    streq r1,[r4,#0x84]
    ; V5 swaps the middle wire tags. An old v4 receiver cannot accept
    ; this framing (and vice versa), even if checksums coincidentally match.
    mov r1,r8,lsr #14
    cmp r1,#1
    beq rx_swap_tag
    cmp r1,#2
    bne rx_tag_ready
rx_swap_tag:
    eor r1,r1,#3
    eor r8,r8,#0xc000
rx_tag_ready:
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
    ; V5 CRC8, plus a rolling cumulative PvP damage counter.
    add r0,r4,#32
    mov r1,r8,lsr #8
    and r1,r1,#63
    bl arena_crc
    and r1,r8,#255
    cmp r0,r1
    bne serial_send
    ldrh r0,[r4,#32]
    ldrh r1,[r4,#34]
    ldrh r2,[r4,#36]
    and r3,r2,#63
    cmp r3,#48
    bhs serial_event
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
    ldr r0,[r4,#0x64]
    add r0,r0,#1
    str r0,[r4,#0x64]
    mov r0,r8,lsr #8
    and r0,r0,#63
    bl arena_rx_damage
    bl arena_new_pose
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
    b serial_send
serial_event:
    ; Projectile packets cannot establish a connection by themselves.
    ldr r3,[r4,#12]
    cmp r3,#0
    beq serial_send
    bl arena_rx_projectile
    cmp r0,#0
    beq serial_send
    ldr r0,[r4,#0x68]
    add r0,r0,#1
    str r0,[r4,#0x68]
    mov r0,r8,lsr #8
    and r0,r0,#63
    bl arena_rx_damage
    mov r0,#120
    str r0,[r4,#12]
    b serial_send
serial_bad:
    mov r0,#0
    str r0,[r4,#16]
    str r0,[r4,#0x84]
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
    ldr r0,[r4,#0x84]
    cmp r0,#0
    bne serial_word
    mov r0,#1
    str r0,[r4,#0x84]
    ldr r0,[r4,#0x48]
    cmp r0,#0
    beq serial_pose_send
    bl arena_tx_projectile
    cmp r0,#0
    bne serial_checksum
serial_pose_send:
    mov r0,#1
    str r0,[r4,#0x48]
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
serial_checksum:
    ldr r1,[r4,#0x40]
    and r1,r1,#63
    add r0,r4,#24
    bl arena_crc
    ldr r1,[r4,#0x40]
    and r1,r1,#63
    orr r0,r0,r1,lsl #8
    orr r0,r0,#0xc000
    strh r0,[r4,#30]
    mov r7,#0
serial_word:
    add r1,r4,#24
    add r1,r1,r7,lsl #1
    ldrh r1,[r1]
    cmp r7,#1
    beq tx_swap_tag
    cmp r7,#2
    bne tx_tag_ready
tx_swap_tag:
    eor r1,r1,#0xc000
tx_tag_ready:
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

projectile_tick_hook:
    stmfd sp!,{r4,lr}
    call 0x080812f1
    bl active
    cmp r0,#0
    beq projectile_tick_done
    bl link_poll
projectile_tick_done:
    ldmfd sp!,{r4,lr}
    bx lr
.ltorg

draw_hook:
    stmfd sp!, {r4-r11,lr}
    call 0x0800c595
    bl active
    cmp r0,#0
    beq draw_done
    ldr r4,=0x03006000
    bl arena_frame
    mov r0,#0
    str r0,[r4,#48]
    ldr r0,[r4,#12]
    cmp r0,#0
    beq draw_poll
    ; Do not draw wrapped OAM when partner is outside the camera.
    ldr r5,=0x03001244
    ldrh r6,[r4,#40]
    ldrh r7,[r4,#42]
    ldrh r8,[r4,#0x80]
    ; Replace position only: the pose/aim bits remain native sampled values.
    mov r6,r6,lsr #12
    mov r6,r6,lsl #12
    ldr r0,[r4,#0x38]
    orr r6,r6,r0
    mov r7,r7,lsr #11
    mov r7,r7,lsl #11
    ldr r0,[r4,#0x3c]
    orr r7,r7,r0
    mov r0,r6,lsl #20
    mov r0,r0,lsr #20
    ldr r1,=0x03001228
    ldrh r2,[r1]
    sub r0,r0,r2
    add r0,r0,#128
    cmp r0,#1216
    bhi draw_poll
    mov r0,r7,lsl #21
    mov r0,r0,lsr #21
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
    mov r0,r7,lsr #11
    and r0,r0,#7
    strb r0,[r5,#7]
    mov r0,r6,lsl #20
    mov r0,r0,lsr #20
    strh r0,[r5,#0x16]
    mov r0,r7,lsl #21
    mov r0,r0,lsr #21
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
    add r2,r2,#0x200
    eor r2,r2,#0x8000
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
    bl arena_draw_projectiles
    bl link_poll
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
    ldr r0,=arena_tiles
    ldr r1,=0x06017e00
    mov r2,#128
    bl copy_words
    ldr r0,=arena_palette
    ldr r1,=0x050003e0
    mov r2,#16
    bl copy_words
    ldr r0,[r4,#48]
    cmp r0,#0
    beq vblank_done
    add r4,r4,#0x340
    ldr r5,=0x06014000
    ldr r6,=gfx_ranges
    mov r7,#6
gfx_loop:
    ldrh r0,[r6],#2
    ldrh r1,[r6],#2
    add r1,r5,r1,lsl #5
    add r0,r4,r0
    ldrh r2,[r0,#4]
    ldr r0,[r0]
    cmp r2,#0
    beq gfx_next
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
    ldr r1,=0x05000300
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

; CRC-8/ATM over six little-endian payload bytes and the damage counter.
; Protocol seed distinguishes this experimental stream from v4.
; r0 payload pointer, r1 counter; returns r0 CRC.
arena_crc:
    stmfd sp!,{r4-r6,lr}
    mov r4,r0
    mov r5,r1
    mov r0,#0xa5
    mov r6,#6
crc_byte:
    ldrb r1,[r4],#1
    bl crc_mix
    subs r6,r6,#1
    bne crc_byte
    mov r1,r5
    bl crc_mix
    ldmfd sp!,{r4-r6,lr}
    bx lr
crc_mix:
    eor r0,r0,r1
    mov r2,#8
crc_bit:
    tst r0,#0x80
    mov r0,r0,lsl #1
    eorne r0,r0,#7
    and r0,r0,#255
    subs r2,r2,#1
    bne crc_bit
    bx lr
.ltorg

; One gameplay-frame update; separate physical frame time from polls.
arena_frame:
    stmfd sp!,{r4-r8,lr}
    ldr r4,=0x03006000
    ldr r0,[r4,#0x60]
    add r0,r0,#1
    str r0,[r4,#0x60]
    ldr r0,[r4,#0x50]
    cmp r0,#0
    subne r0,r0,#1
    str r0,[r4,#0x50]
    ldr r0,[r4,#0x54]
    cmp r0,#0
    subne r0,r0,#1
    str r0,[r4,#0x54]
    ldr r0,[r4,#0x5c]
    cmp r0,#0
    subne r0,r0,#1
    str r0,[r4,#0x5c]
    ldr r0,[r4,#12]
    cmp r0,#0
    beq frame_disconnected
    subs r0,r0,#1
    str r0,[r4,#12]
    beq frame_disconnected
    ldrh r5,[r4,#40]
    mov r5,r5,lsl #20
    mov r5,r5,lsr #20
    ldrh r6,[r4,#42]
    mov r6,r6,lsl #21
    mov r6,r6,lsr #21
    ldr r0,[r4,#0x34]
    cmp r0,#0
    beq smooth_snap
    ldr r7,[r4,#0x70]
    cmp r7,#0
    beq smooth_snap
    ldr r0,[r4,#0x38]
    mov r1,r5
    mov r2,r7
    bl smooth_axis
    mov r5,r0
    ldr r0,[r4,#0x3c]
    mov r1,r6
    mov r2,r7
    bl smooth_axis
    mov r6,r0
    ; Animation interpolation only between known valid frames of the SAME
    ; pose. Never extrapolate/wrap an unchecked native animation index.
    ldrh r0,[r4,#0x80]
    ldrh r1,[r4,#44]
    eor r2,r0,r1
    tst r2,#63
    bne smooth_pose_snap
    mov r0,r0,lsr #6
    and r0,r0,#127
    mov r1,r1,lsr #6
    and r1,r1,#127
    cmp r1,r0
    blo smooth_pose_snap
    mov r2,r7
    bl smooth_axis
    ldrh r1,[r4,#44]
    ldr r2,=0x1fc0
    bic r1,r1,r2
    orr r1,r1,r0,lsl #6
    strh r1,[r4,#0x80]
    b smooth_pose_done
smooth_pose_snap:
    ldrh r0,[r4,#44]
    strh r0,[r4,#0x80]
smooth_pose_done:
    subs r7,r7,#1
    str r7,[r4,#0x70]
    b smooth_save
smooth_snap:
    ldrh r0,[r4,#44]
    strh r0,[r4,#0x80]
smooth_save:
    str r5,[r4,#0x38]
    str r6,[r4,#0x3c]
    mov r0,#1
    str r0,[r4,#0x34]
    ; Extrapolate projectile visuals between actual native position samples.
    add r5,r4,#0x580
    mov r6,#16
frame_shots:
    ldrb r0,[r5,#12]
    cmp r0,#0
    beq frame_shot_next
    subs r0,r0,#1
    strb r0,[r5,#12]
    beq frame_shot_next
    ldr r0,[r5]
    ldrsh r1,[r5,#8]
    add r0,r0,r1
    cmp r0,#0
    bmi frame_shot_expire
    cmp r0,#0xc40
    bhs frame_shot_expire
    str r0,[r5]
    ldr r0,[r5,#4]
    ldrsh r1,[r5,#10]
    add r0,r0,r1
    cmp r0,#0
    bmi frame_shot_expire
    cmp r0,#0x600
    bhs frame_shot_expire
    str r0,[r5,#4]
    b frame_shot_next
frame_shot_expire:
    mov r0,#0
    strb r0,[r5,#12]
frame_shot_next:
    add r5,r5,#16
    subs r6,r6,#1
    bne frame_shots
    b frame_scan
frame_disconnected:
    mov r0,#0
    str r0,[r4,#0x34]
    str r0,[r4,#0x50]
    add r0,r4,#0x580
    mov r1,#0
    mov r2,#0x100
    bl zero_words
frame_scan:
    bl arena_scan
    ldmfd sp!,{r4-r8,lr}
    bx lr

; On pose receipt choose a linear interpolation window from the measured
; time between snapshots (2..12 render frames). No position extrapolation
; outside the latest valid snapshot: a lost packet cannot wander through walls.
arena_new_pose:
    ldr r0,[r4,#0x60]
    ldr r1,[r4,#0x74]
    str r0,[r4,#0x74]
    sub r0,r0,r1
    cmp r0,#2
    movlo r0,#2
    cmp r0,#12
    movhi r0,#12
    str r0,[r4,#0x70]
    bx lr

; r0 current, r1 target, r2 remaining frames. Signed division by a tiny
; positive divisor, rounded toward zero with a minimum unit of motion.
smooth_axis:
    sub r1,r1,r0
    cmp r1,#256
    bgt smooth_axis_snap
    cmn r1,#256
    blt smooth_axis_snap
    cmp r1,#0
    bxeq lr
    mov ip,#0
    rsbmi r1,r1,#0
    movmi ip,#1
    mov r3,#0
smooth_div:
    cmp r1,r2
    blo smooth_div_done
    sub r1,r1,r2
    add r3,r3,#1
    b smooth_div
smooth_div_done:
    cmp r3,#0
    moveq r3,#1
    cmp ip,#0
    rsbne r3,r3,#0
    add r0,r0,r3
    bx lr
smooth_axis_snap:
    add r0,r0,r1
    bx lr
.ltorg

; Record actual native primary projectile coordinates, one tracker per slot.
; Do not modify native projectile physics or spawn/collision routines.
; Tracker +0 x/y, +4 kind, +5 aim/facing, +6 active/remove, +7 hit latch,
; +8 ever sent, +9 last age. All other bytes reserved.
arena_scan:
    stmfd sp!,{r4-r11,lr}
    ldr r4,=0x03006000
    ldr r5,=0x03000960
    add r6,r4,#0x480
    mov r7,#16
scan_loop:
    ldrb r0,[r5]
    tst r0,#1
    beq scan_inactive
    ldrb r8,[r5,#15]
    cmp r8,#1
    bls scan_beam
    cmp r8,#5
    beq scan_charge
    cmp r8,#6
    beq scan_charge
    cmp r8,#10
    beq scan_missile
    cmp r8,#16
    beq scan_bomb
    b scan_inactive
scan_beam:
    mov r8,#1
    b scan_beam_primary
scan_charge:
    mov r8,#2
scan_beam_primary:
    ldrb r0,[r5,#19]
    cmp r0,#0
    bne scan_inactive
    b scan_kind
scan_missile:
    mov r8,#3
    b scan_kind
scan_bomb:
    mov r8,#4
scan_kind:
    ldrh r9,[r5,#10]
    ldrh r10,[r5,#8]
    cmp r9,#0xc40
    bhs scan_inactive
    cmp r10,#0x600
    bhs scan_inactive
    ldrb r0,[r6,#6]
    cmp r0,#1
    bne scan_new
    ldrb r0,[r6,#4]
    cmp r0,r8
    bne scan_new
    ldrb r0,[r6,#9]
    ldrb r1,[r5,#30]
    cmp r8,#4
    beq scan_bomb_age
    cmp r1,r0
    blo scan_new
    b scan_update
scan_bomb_age:
    ; Bomb fuse normally counts downward; a rising fuse means a new bomb.
    cmp r1,r0
    bls scan_update
scan_new:
    mov r0,#0
    strb r0,[r6,#7]
    strb r0,[r6,#8]
scan_update:
    strh r9,[r6]
    strh r10,[r6,#2]
    strb r8,[r6,#4]
    ldrb r0,[r5,#16]
    cmp r0,#5
    movhi r0,#0
    ldrb r1,[r5]
    tst r1,#0x40
    orrne r0,r0,#8
    strb r0,[r6,#5]
    mov r0,#1
    strb r0,[r6,#6]
    ldrb r0,[r5,#30]
    strb r0,[r6,#9]
    bl arena_hitcheck
    b scan_next
scan_inactive:
    ldrb r0,[r6,#6]
    cmp r0,#1
    bne scan_next
    ldrb r0,[r6,#8]
    cmp r0,#0
    moveq r0,#0
    movne r0,#2
    strb r0,[r6,#6]
scan_next:
    add r5,r5,#32
    add r6,r6,#16
    subs r7,r7,#1
    bne scan_loop
    ldmfd sp!,{r4-r11,lr}
    bx lr

; Shooter-authoritative damage: only actual live native shots can score hits.
; Approximate rectangular partner hitbox (quarter-pixel coordinates).
; One hit per projectile; a brief shared cooldown limits overlapping salvos.
; r4 state, r5 native shot, r6 tracker, r8 kind, r9 x, r10 y.
arena_hitcheck:
    ldr r0,[r4,#12]
    cmp r0,#0
    bxeq lr
    ldr r0,[r4,#0x34]
    cmp r0,#0
    bxeq lr
    ldr r0,[r4,#0x50]
    cmp r0,#0
    bxne lr
    ldrb r0,[r6,#7]
    cmp r0,#0
    bxne lr
    mov r2,#44
    mov r3,#16
    cmp r8,#4
    bne hit_bounds
    ldrb r0,[r5]
    tst r0,#4
    bxeq lr
    mov r2,#100
    mov r3,#100
hit_bounds:
    ldr r0,[r4,#0x38]
    sub r0,r9,r0
    cmp r0,#0
    rsbmi r0,r0,#0
    cmp r0,r2
    bxhi lr
    ldr r0,[r4,#0x3c]
    sub r0,r10,r0
    cmp r0,r3
    bxgt lr
    mov r2,#128
    cmp r8,#4
    beq hit_vertical
    ldrh r1,[r4,#44]
    and r1,r1,#63
    cmp r1,#12
    moveq r2,#64
    cmp r1,#13
    moveq r2,#64
hit_vertical:
    cmn r0,r2
    bxlt lr
    ; Damage unit = 4 HP. Beam 12, charge 32, missile 24, bomb 16.
    cmp r8,#1
    moveq r0,#3
    cmp r8,#2
    moveq r0,#8
    cmp r8,#3
    moveq r0,#6
    cmp r8,#4
    moveq r0,#4
    ldr r1,[r4,#0x40]
    add r1,r1,r0
    and r1,r1,#63
    str r1,[r4,#0x40]
    mov r0,#1
    strb r0,[r6,#7]
    mov r0,#12
    str r0,[r4,#0x50]
    bx lr
.ltorg

; The CRC-protected running total is repeated on every packet. Lost packets
; do not lose damage and a duplicate contributes zero. Half-range protects
; against a reset/backward nonmatching counter; reconnect establishes baseline.
; r0 new total, r4 state.
arena_rx_damage:
    stmfd sp!,{r5-r7,lr}
    ldr r1,[r4,#12]
    cmp r1,#0
    beq damage_baseline
    ldr r1,[r4,#0x44]
    sub r2,r0,r1
    and r2,r2,#63
    str r0,[r4,#0x44]
    cmp r2,#0
    beq damage_done
    cmp r2,#32
    bhi damage_done
    ldr r1,[r4,#0x54]
    cmp r1,#0
    bne damage_done
    ldr r1,[r4,#0x6c]
    add r1,r1,r2
    str r1,[r4,#0x6c]
    mov r1,#14
    str r1,[r4,#0x5c]
    ldr r5,=0x03001310
    ldrh r1,[r5]
    cmp r1,r2,lsl #2
    bls arena_ko
    sub r1,r1,r2,lsl #2
    strh r1,[r5]
    b damage_done
arena_ko:
    ; Endless sparring: refill energy/ammo and return to a role-specific
    ; starting point instead of entering the story death/save path.
    ldr r1,[r4,#0x58]
    add r1,r1,#1
    str r1,[r4,#0x58]
    mov r1,#75
    str r1,[r4,#0x54]
    ldrh r0,[r5,#2]
    strh r0,[r5]
    ldrh r0,[r5,#6]
    strh r0,[r5,#4]
    ldr r5,=0x03001244
    ldr r0,[r4,#8]
    tst r0,#0x10
    moveq r0,#0x400
    movne r0,#0x300
    strh r0,[r5,#0x16]
    mov r0,#0x500
    strh r0,[r5,#0x18]
    mov r0,#0
    strh r0,[r5,#0x1a]
    strh r0,[r5,#0x1c]
    mov r0,#45
    str r0,[r4,#0x5c]
    b damage_done
damage_baseline:
    str r0,[r4,#0x44]
    mov r0,#0
    str r0,[r4,#0x34]
damage_done:
    ldmfd sp!,{r5-r7,lr}
    bx lr
.ltorg

; Alternate position packets with projectile packets when a tracked shot
; exists. Round-robin active and removal states to bound starvation.
; word0 = x12 | slot low2; word1 = y11 | slot high2 | facing.
; word2 = 0x8000 | kind<<6 | (48+aim). Kind 5 is despawn.
; r4 state, return r0=1 if built a projectile payload.
arena_tx_projectile:
    stmfd sp!,{r4-r8,lr}
    ldr r5,[r4,#0x4c]
    mov r6,#16
    mov r3,#1
tx_search:
    and r5,r5,#15
    add r7,r4,#0x480
    add r7,r7,r5,lsl #4
    ldrb r8,[r7,#6]
    cmp r8,#0
    beq tx_next
    cmp r3,#0
    beq tx_found
    cmp r8,#2
    beq tx_found
    ldrb r0,[r7,#8]
    cmp r0,#0
    beq tx_found
tx_next:
    add r5,r5,#1
    subs r6,r6,#1
    bne tx_search
    cmp r3,#0
    beq tx_none
    mov r3,#0
    mov r6,#16
    b tx_search
tx_none:
    mov r0,#0
    b tx_return
tx_found:
    ldrh r0,[r7]
    and r1,r5,#3
    orr r0,r0,r1,lsl #12
    strh r0,[r4,#24]
    ldrh r0,[r7,#2]
    mov r1,r5,lsr #2
    orr r0,r0,r1,lsl #11
    ldrb r1,[r7,#5]
    tst r1,#8
    orrne r0,r0,#0x2000
    orr r0,r0,#0x4000
    strh r0,[r4,#26]
    and r1,r1,#7
    add r1,r1,#48
    cmp r8,#2
    moveq r0,#5
    ldrbne r0,[r7,#4]
    orr r1,r1,r0,lsl #6
    orr r1,r1,#0x8000
    strh r1,[r4,#28]
    cmp r8,#2
    moveq r0,#0
    strbeq r0,[r7,#6]
    moveq r0,#0
    strbeq r0,[r7,#8]
    movne r0,#1
    strbne r0,[r7,#8]
    add r5,r5,#1
    and r5,r5,#15
    str r5,[r4,#0x4c]
    mov r0,#0
    str r0,[r4,#0x48]
    mov r0,#1
tx_return:
    ldmfd sp!,{r4-r8,lr}
    bx lr
.ltorg

; Apply a validated projectile snapshot; never call a native projectile
; handler using network-controlled pointers or untrusted animation data.
; For moving projectiles use bounded dead reckoning between snapshots.
; r0/r1/r2 tagged words, r4 state. Return r0 bool.
arena_rx_projectile:
    stmfd sp!,{r4-r9,lr}
    mov r5,r0,lsl #20
    mov r5,r5,lsr #20
    cmp r5,#0xc40
    bhs projectile_invalid
    mov r6,r1,lsl #21
    mov r6,r6,lsr #21
    cmp r6,#0x600
    bhs projectile_invalid
    and r7,r2,#63
    sub r7,r7,#48
    cmp r7,#5
    bhi projectile_invalid
    mov r8,r2,lsr #6
    and r8,r8,#7
    cmp r8,#1
    blo projectile_invalid
    cmp r8,#5
    bhi projectile_invalid
    ; Remaining payload bits are reserved and must be zero.
    tst r2,#0x3e00
    bne projectile_invalid
    mov r0,r0,lsr #12
    and r0,r0,#3
    mov r2,r1,lsr #11
    and r2,r2,#3
    orr r0,r0,r2,lsl #2
    add r9,r4,#0x580
    add r9,r9,r0,lsl #4
    cmp r8,#5
    beq projectile_removed
    str r5,[r9]
    str r6,[r9,#4]
    strb r8,[r9,#13]
    mov r0,#24
    cmp r8,#4
    moveq r0,#70
    strb r0,[r9,#12]
    mov r5,#24
    cmp r8,#3
    moveq r5,#16
    cmp r8,#4
    moveq r5,#0
    mov r6,#0
    cmp r7,#2
    beq projectile_updiag
    cmp r7,#3
    beq projectile_downdiag
    cmp r7,#4
    beq projectile_up
    cmp r7,#5
    beq projectile_down
    b projectile_facing
projectile_updiag:
    mov r5,r5,lsr #1
    rsb r6,r5,#0
    b projectile_facing
projectile_downdiag:
    mov r5,r5,lsr #1
    mov r6,r5
    b projectile_facing
projectile_up:
    rsb r6,r5,#0
    mov r5,#0
    b projectile_facing
projectile_down:
    mov r6,r5
    mov r5,#0
projectile_facing:
    tst r1,#0x2000
    rsbeq r5,r5,#0
    strh r5,[r9,#8]
    strh r6,[r9,#10]
    b projectile_valid
projectile_removed:
    mov r0,#0
    strb r0,[r9,#12]
projectile_valid:
    mov r0,#1
    b projectile_rx_return
projectile_invalid:
    mov r0,#0
projectile_rx_return:
    ldmfd sp!,{r4-r9,lr}
    bx lr
.ltorg

; Display original 8x8 effect sprites in a reserved portion of OBJ VRAM.
; Coordinates are independent of either player's camera.
arena_draw_projectiles:
    stmfd sp!,{r4-r10,lr}
    ldr r4,=0x03006000
    ldr r0,[r4,#12]
    cmp r0,#0
    beq projectiles_draw_done
    add r5,r4,#0x580
    mov r6,#16
    ldr r7,=0x03001228
    ldrh r8,[r7]
    ldrh r9,[r7,#2]
projectiles_draw_loop:
    ldrb r0,[r5,#12]
    cmp r0,#0
    beq projectiles_draw_next
    ldr r0,[r5]
    ldr r1,[r5,#4]
    ldrb r2,[r5,#13]
    sub r0,r0,r8
    sub r1,r1,r9
    mov r0,r0,asr #2
    mov r1,r1,asr #2
    sub r0,r0,#4
    sub r1,r1,#4
    bl draw_fx_obj
projectiles_draw_next:
    add r5,r5,#16
    subs r6,r6,#1
    bne projectiles_draw_loop
    ; Outgoing hit marker at the sampled partner, and a local impact flash.
    ldr r0,[r4,#0x50]
    cmp r0,#0
    beq local_impact
    tst r0,#2
    beq local_impact
    ldr r0,[r4,#0x38]
    ldr r1,[r4,#0x3c]
    sub r0,r0,r8
    sub r1,r1,r9
    mov r0,r0,asr #2
    mov r1,r1,asr #2
    sub r0,r0,#4
    sub r1,r1,#20
    mov r2,#2
    bl draw_fx_obj
local_impact:
    ldr r0,[r4,#0x5c]
    cmp r0,#0
    beq projectiles_draw_done
    tst r0,#2
    beq projectiles_draw_done
    ldr r0,=0x03001244
    ldrh r1,[r0,#0x18]
    ldrh r0,[r0,#0x16]
    sub r0,r0,r8
    sub r1,r1,r9
    mov r0,r0,asr #2
    mov r1,r1,asr #2
    sub r0,r0,#4
    sub r1,r1,#20
    mov r2,#2
    bl draw_fx_obj
projectiles_draw_done:
    ldmfd sp!,{r4-r10,lr}
    bx lr

; r0 signed screen x, r1 signed screen y, r2 tile kind 1..4.
draw_fx_obj:
    cmn r0,#7
    bxlt lr
    cmp r0,#240
    bxge lr
    cmn r1,#7
    bxlt lr
    cmp r1,#160
    bxge lr
    cmp r2,#1
    bxlo lr
    cmp r2,#4
    bxhi lr
    ldr r3,=0x030011ee
    ldrb ip,[r3]
    cmp ip,#120
    bxhs lr
    stmfd sp!,{r4,lr}
    ldr r4,=0x03000de8
    add r4,r4,ip,lsl #3
    add ip,ip,#1
    strb ip,[r3]
    and r1,r1,#255
    strh r1,[r4]
    mov r0,r0,lsl #23
    mov r0,r0,lsr #23
    strh r0,[r4,#2]
    ldr r0,=0xf7ef
    add r0,r0,r2
    strh r0,[r4,#4]
    ldmfd sp!,{r4,lr}
    bx lr
.ltorg
.align 4
; Fresh, simple luminous effect artwork, not extracted from the ROM.
arena_tiles:
    ; Beam: centered short streak.
    .word 0,0,0x00222200,0x02111120,0x02111120,0x00222200,0,0
    ; Charged beam: bright larger orb.
    .word 0x00033000,0x00322300,0x03211230,0x32111123,0x32111123,0x03211230,0x00322300,0x00033000
    ; Missile: core with orange/red exhaust tips.
    .word 0,0x00044000,0x00411400,0x44111144,0x44111144,0x00411400,0x00044000,0
    ; Bomb: blinking-looking round body.
    .word 0,0x00444400,0x04222240,0x04211240,0x04211240,0x04222240,0x00444400,0
arena_palette:
    .short 0,0x7fff,0x7fe0,0x7c1f,0x02df,0,0,0
.ltorg
