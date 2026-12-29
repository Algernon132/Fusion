; Link room only. Append one 8x8 OBJ after native drawing. Tile 1023,
; palette 15 entries 1..2. Do not overwrite affine words or other objects.
link_badge:
    ldr r0,=0x030011ee
    ldrb r1,[r0]
    cmp r1,#128
    bxhs lr
    ldr r2,=0x03000de8
    add r2,r2,r1,lsl #3
    add r1,r1,#1
    strb r1,[r0]
    mov r0,#5
    mov r1,#116
    ldr r3,[r4,#0x34]
    cmp r3,#5
    beq badge_error
.if V12
    ldr r3,[r4,#0xd0]
    cmp r3,#0
    beq badge_wait
.endif
    ldr r3,[r4,#0x40]
.if DESKTOP
    ; The serial pose latch may be empty after a direct room crossing.
    cmp r3,#0
    ldreq r3,[r4,#0xec]
    andeq r3,r3,#0x10000000
.endif
    cmp r3,#0
    beq badge_wait
    ldr r3,[r4,#12]
    cmp r3,#0
    beq badge_wait
    ldr r3,[r4,#0x50]
    ldr ip,=0x03001228
    ldrh ip,[ip]
    sub r3,r3,ip
    cmp r3,#0
    blt badge_left
    cmp r3,#960
    bge badge_right
    mov r3,#1
    b badge_store
badge_left:
    ldr r1,=0x1004
    b badge_edge
badge_right:
    mov r1,#228
badge_edge:
    mov r0,#76
    mov r3,#2
    b badge_store
badge_wait:
    mov r3,#0
    b badge_store
badge_error:
    mov r3,#3
badge_store:
    str r3,[r4,#0x60]
    strh r0,[r2]
    strh r1,[r2,#2]
    ldr r3,=0xf3ff
    strh r3,[r2,#4]
    bx lr
.ltorg
badge_upload:
    ldr r0,[r4,#0x60]
    and r0,r0,#3
    adr r1,badge_colors
    add r1,r1,r0,lsl #1
    ldrh r2,[r1]
    ldr r3,=0x050003e2
    strh r2,[r3]
    mov r2,#0
    strh r2,[r3,#2]
    adr r1,badge_tiles
    add r1,r1,r0,lsl #5
    ldr r2,=0x06017fe0
    mov r3,#8
badge_row:
    ldr r0,[r1],#4
    str r0,[r2],#4
    subs r3,r3,#1
    bne badge_row
    bx lr
.align 2
badge_colors:
    .short 0x031f,0x43e8,0x03ff,0x18ff
badge_tiles:
    .word 0,0,0x22222222,0x11211211,0x11211211,0x22222222,0,0
    .word 0,0x22000000,0x21200000,0x21120220,0x02112212,0x00211120,0x00021200,0x00002000
    .word 0x00002000,0x00021200,0x00211222,0x02111111,0x02111111,0x00211222,0x00021200,0x00002000
    .word 0x22000022,0x21200212,0x02122120,0x00211200,0x00211200,0x02122120,0x21200212,0x22000022
.ltorg
