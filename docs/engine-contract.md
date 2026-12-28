# F02 • v4 engine and ownership contract

Audited against main `90226a2e76cb0b2f385c2380f0ebdad965eb2edb`. The
tables describe existing writes in `coop.s`, `coop_build.py` and `build.py`.
Ownership below is proposed for review. The integration maintainer owns
hook installation, the assembly entry table and allocation changes.
Downstream owners extend a dispatch point only after review. Keep v4 frozen.

## Evidence and boundaries

- **Checked locally** on the supported clean US image. All ten original
  Thumb BL destinations match the native routines below. Only addresses
  already referenced in patch source are listed.
- **Modeled** in Unicorn. Patched Thumb calls enter the actual veneers and
  ARM wrappers, reach stubbed native routines and return to Thumb at site
  + 4 with r4–r11 and SP restored. This checks one ordinary dispatch path
  per wrapper. It cannot prove native argument liveness, side effects or
  flag equivalence. Additional checks cover the menu clear boundaries,
  save suppression and remote context restoration.
- **Linked** in two mGBA 0.10.5 cores. The [F01 procedure](../tests/README.md)
  passed on the identical v4 build including story startup, room entry,
  movement, timeout, re-entry, exit and both save comparisons.
- **Unverified** outside that run. No evidence yet for arbitrary rooms,
  later saves, hardware, worst-case stacks, IRQ latency, spare cycles,
  free ROM, VRAM or RAM. No new storage or timing budget is granted.

## Hook ledger

All numbers in address tables are hex. Sites are file offsets. Native
targets are Thumb pointers including bit 0. Order is the veneer index
starting at zero. Each site replaces exactly four bytes.

| Site | Wrapper and proposed owner | Native | Ordinary path and Link Mode difference |
| --- | --- | --- | --- |
| 09E5D4 | menu_init • F04 | 0809E751 | Clear all scratch on every menu init, then call native |
| 09E6BC | menu_input • F04 | 0809EAB1 | Forward ordinary input. The label and EXIT navigation also run before activation. Cursor 5 handles Link Mode locally, A/Start sets magic and returns 2 |
| 00E510 | init_samus • F06 | 0800C451 | Always call native. Active path first calls 08080531 and clears selected startup state |
| 064B9A | initial_abilities • F06/F09 | 0807DF05 | Forward incoming r0 in story. Active path sets chamber and equipment and passes 5 |
| 064BAE | skip_save • F12 | 08080069 | Call only outside Link Mode. Incoming r0 is consumed by active() |
| 0645CA | room_reset • F06 | 08064AED | Native first, then override active spawn and isolation flags |
| 00E588 | sprite_load • F07 | 0800F6B5 | Native first, then clear active actor storage |
| 00DD26 | early_tick • F04 | 0800DF59 | Native then grant Charge in both modes. Active gameplay checks exit, applies isolation and polls F03 |
| 00DF30 | draw_hook • F05 | 0800C595 | Draw local first. Active path may call 0800B479 and draw again in swapped context, then poll F03 |
| 00E38A | vblank_hook • F05 | 0800DF95 | Native first. Only active and render-ready performs extra DMA3 and tint |

The Link Mode predicate is a word equal to 0x434F4F50 at 03006000.
Start+Select during active gameplay state 2 clears it, disables serial
and IME, resets RCNT and branches to 080000C0. This deliberately bypasses
the normal return path. Menu initialization destroys previous session
state. Do not depend on the contents surviving it.

### Calling convention

Each Thumb BL reaches an 8-byte, word-aligned veneer using r3 and BX.
The aligned ARM entry saves LR. Native calls use ip (r12), LR and BX
to enter Thumb and return to ARM. The final BX LR restores Thumb state.
Keep r4–r11, SP and the caller's return mode intact. Treat r0–r3, ip,
LR and flags as volatile across calls. Do not introduce a fourth argument
through these veneers. Check live arguments and results at the specific
site before extending any wrapper.

Existing wrappers are not transparent trampolines. For example, active()
overwrites r0 and ip, and room_reset, sprite_load, early_tick, draw_hook
and vblank_hook need not return the original r0. The menu text path uses
a stack argument. draw_hook saves 36 bytes and pushes two more words in
the swap. Nested calls add stack usage. Do not assume 8-byte call-site
alignment or a spare stack margin. Verify alignment before calling new
compiled code and measure high-water marks including IRQ nesting.

## Reservations and limits

All ranges are half-open. ROM addresses equal file offset + 08000000.
`validate_v4_layout` checks the complete v4 record set before IPS or game
output. Any growth, overlap, missing or extra reservation fails. The
assembler checks signed Thumb reach, alignment and wrapper target bounds.
The separate F01 digest pins contents. Other releases have separate maps.

| File offsets | Existing use |
| --- | --- |
| Ten sites above | 4 bytes each, never stack another patch on a site |
| 258568–2585B8 | 10 interworking veneers, 80 bytes |
| 7A0000–7A0B50 | ARM code, literals, marker, ten entries and link_poll, 2,896 bytes |
| 087708–087710 and 79ED00–79ED38 | Separate intro branch and Thumb body, resumes via 08087711 |
| 0123D2–0123D4 | Recovery |
| 28D2AC–28D2B4 and 28D2B6–28D2B7 | Starting stats and Charge flag |

The older DD24 and 79ED40 beam patch records are removed in v4. Do not
reuse their locations. The file size ceiling is 800000, not permission
to fill the gaps. Builds for a future release need their own reviewed map.

### IWRAM

Reserve the entire existing **03006000–03006800** window for v4, including
padding. The menu clears 2,048 bytes. Offsets below are relative to that
base. No other owner may place persistent state in these gaps.

| Offset | Data | Writer and lifetime |
| --- | --- | --- |
| 000–008 | Magic and label flag | F04 menu/session |
| 008–010 | Encoded role and timeout | F03 poll, initialized by menu. Roles 1 and 0x11, timer 120 polls |
| 010–018 | TX and RX indices | F03 poll |
| 018–020, 020–028, 028–030 | Frozen TX, RX staging, committed snapshot | F03 poll. F05 reads committed data only with a live timer |
| 030–034 | Render-ready word | F05 draw publishes for VBlank |
| 100–30C | Local player backup | F05 during context swap |
| 340–37C, 380–3C0 | Remote graphics descriptors and palette | F05 draw to VBlank |
| 400–464 | Local palette backup | F05 during context swap |

No EWRAM block is reserved. No unclaimed IWRAM, stack or EWRAM space
has been verified. Budget for new bytes in each is zero until audited.
For a proposed range provide start, exclusive end, alignment, writer,
readers, reset/transition lifetime, collision checks and stack evidence.

Native IWRAM references below are offsets from **03000000**. They are
borrowed engine state, never an allocator. Meanings reflect patch usage.

| Offset or range | Observed patch use |
| --- | --- |
| 001B, 001D, 001E, 002A–002F, 0B87 | Startup, room and isolation writes including area 2. F01 observes room 18 at 002D |
| 0140–0680 | Actor clear after native sprite load. F07 must replace isolation deliberately |
| 0BE0, 0BE2, 1242, 1692 | Gameplay/intro state tests and resets |
| 0DE8–11E8, 11EE | Shadow OAM, appended count |
| 11E8, 11EC | Held and newly pressed input. Restore held keys after the swap |
| 1228, 122A | Camera reads for visibility |
| 1244–1450 | Local backup and restore including graphics at 129C, temporary clear at 12D8 and equipment at 1310 |
| 1484, 148E, 1491, 149C | Menu state, cursor and helmet search, up to 23 entries of 28 bytes |
| 4D28–4D8C | Local palette context |

### Rendering, serial and interrupts

- F05 writes the menu label through native helpers starting at 0600A9E0
  on behalf of F04. The full native text footprint is unverified.
- Remote drawing skips counts above 96. At 96 there are 32 of 128 OAM
  entries left. There is no proven maximum native append count. Only
  newly appended attributes are remapped (+0x200, XOR 0x8000).
  No extra OAM entries are allocated to future features.
- Draw saves IME at 04000208 and disables interrupts during the temporary
  context. Restore player state, palette and keys before publishing
  readiness and restoring the previous IME. No transport, allocation or
  blocking work inside the swap. IME masking does not stop DMA.
- VBlank writes 32 palette halfwords at 05000300–05000340. The six DMA3
  destinations start at 06014000 plus 0, 400, 280, 680, 800 and C00
  bytes. Reserve the potential normal envelope 06014000–06015000.
  Individual descriptor limits of 0x400 bytes allow overlap. The source
  guard checks only the start in 08000000–08800000. Odd lengths truncate
  and a length of one would encode a zero DMA count. Do not infer safety
  from the envelope. Validate even nonzero lengths, source ends, tile
  boundaries, DMA3 availability and VBlank cycles before expansion.
- F03 alone manages serial configuration and data at 04000120–0400012C,
  RCNT at 04000134, serial IE/IF bit 7 at 04000200/202, with F04's
  existing exit reset exception. Preserve unrelated interrupt bits.
  Early and draw polls can both occur in one frame. Never count polls as
  frames or block waiting for a peer. No new IRQ handler is allocated.

## Proposed next-release interfaces • unimplemented

These are logical signatures, without assigned addresses or wire encoding.
F04 owns session lifecycle and calls the integration dispatcher. F03
owns transport internals. Host owns world decisions, each peer its input.

- `Session = {phase, role, protocol, session_id, room_epoch, frame, players[2], world}`.
  Each player holds intent, pose, health and ammo. World holds current
  room, transition state, shared flags and checkpoint identity. F06 owns
  room commits, F07 actors, F08 damage, F09 progression and F12 persistence.
- `poll(frame) -> link_status` services F03 from both existing points.
  Use one frame stamp for timers and retries. F04 consumes status once
  per main-loop frame. No gameplay mutation from VBlank.
- `publish_pose(player, pose) -> status` replaces an unsent snapshot.
  `read_pose(peer, epoch) -> optional_pose` returns a validated copy.
  F05 draws only a fresh same-session, same-room pose.
- `enqueue_event(session_id, epoch, kind, payload) -> queued | full | invalid`
  copies a bounded event. On full, hold critical transitions and retry
  from the owner. Never overwrite an unacknowledged critical event.
  `take_event() -> optional_event` delivers validated, deduplicated
  messages in the main loop. Reject stale sessions and rooms.
- `reset_session(reason) -> void` invalidates pending traffic and remote
  rendering before returning to menu. Do not write story storage.
  Version negotiation, queue capacities, reconnect identity and epoch
  wrap remain F03/F04 decisions. Do not enable queues before measuring
  traffic and obtaining a reviewed allocation.

## Recheck

Run from the checkout root after installing the pinned requirements.

```sh
python -m unittest discover -s tests -v
# The following commands require a private supported input
PYTHONPATH=. python tests/check_v4_calls.py /path/to/clean.gba
python build.py /path/to/clean.gba --version 4
sh tests/run_linked_v4.sh
```

Compare digests with the F01 guide. Record changed ranges, evidence and
remaining assumptions on #2 before any shared interface change. Keep
game inputs, logs, captures, saves and binaries local.

## v15 addendum — Link Mode state

The preceding audit describes v4. These additional live ranges are relative to 0x03006000, with exclusive ends. They document current usage within the reserved window. They do not establish that adjacent bytes are free.

| Offset | Owner | Contents and lifetime |
|---|---|---|
| 0C0–0E4 | Session and campaign dispatcher | Boot state, peer report and age, scheduling, room agreement, pending destination, delay, arrival grace and role |
| 0E4–0E8 | campaign.s | Navigation route in the low byte and local reader stage above it. Re-arm on the return from the bay. |
| 0E8–0EC | campaign.s | Session marker set at the Data Room event threshold. Distinguishes campaign room 38 from practice. |
| 0480–0580 | combat.s | Local projectile records |
| 0580–0680 | combat.s | Received projectile records |
| 0680–0694 | encounter.s and campaign.s | Five words for actor, previous HP, local damage, peer damage and transmit turn. Survive serial timeout and clear on room transfer. |

For v16, document field width, writer, reset conditions and lifetime before assigning new storage. Check overlaps against the historical render backups and session clears. Session generation and a durable campaign revision are still unassigned. See [co-op architecture](coop-architecture.md).

## v16 experimental interrupt ownership

Only the explicit v16 build links [burst.s](../burst.s). Reserve offsets 06A0–06E0 in the existing Link Mode scratch window. The routine header lists fields. Mainline publishes the gameplay word, consumes a one-entry mailbox with IME masked, and publishes its local visit token. Interrupts own phase, received samples and counters. The menu clear resets the reservation.

Link initialization checks that Timer 3 is stopped and the Timer 3 and serial IE bits are clear before installing a wrapper at 03007FFC. A conflict prevents installation. The wrapper uses BIOS-saved registers, chains unrelated interrupts to the saved vector and leaves downstream game logic to the existing hooks. The normal Link Mode exit masks interrupts, stops Timer 3, clears its and serial pending flags, restores IE ownership and the previous vector, then reboots. This is a runtime check at acquisition. It cannot detect a later native timer user. Audit further before enabling by default.

### v16 visit fields

All offsets below are 32-bit slots relative to 03006000, cleared on menu initialization. The low 16 bits carry the token. See [wire layout](link-bursts.md).

| Offset | Writer and lifetime |
|---|---|
| 06C4 | Serial IRQ stages the high byte with valid bit 8. Discard on mismatch, new room sample, consumption or burst end. |
| 06C8 | IRQ publishes paired peer token. Session reset invalidates it. |
| 06D0 | Campaign writes visit, target and arrival. Hold until next departure, including through transient link resets. |
| 06D4 | Campaign starts 360 gameplay ticks on selection and clears on agreement. Expiry returns 1 from route_tick to early_tick for normal Link Mode teardown. |
| 06D8 | IRQ snapshots local token before staging tag 52 and reuses it at tag 53. |
| 06DC | Campaign clears before native dispatch. Active room_reset sets after the native call returns. |

After checking Start + Select, the waiting gameplay hook zeros held and newly pressed halfwords at 030011E8 and 030011EC. This masks input, not physics or the native fade. The watchdog advances only when the gameplay hook runs.
