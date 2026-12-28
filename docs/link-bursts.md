# v16 experimental Link Mode transport

Build with `python build.py clean.gba --version 16` and run `sh tests/run_linked_v6.sh 16`. Use matching images. The default remains v15. Start + Select exits the session. This experiment changes communication timing and door coordination. It adds no campaign rooms.

## Why change scheduling?

Inspection of the locally supplied US Mega Man Zero 2 image (A62E) showed multiplayer mode at the same selected baud rate as Fusion Overdrive. A host timer schedules starts, and a serial interrupt handles completion. Its compact data path uses 12 payload bits, two type bits and two check bits. Its timer reload implies about 24 opportunities per display frame, before link and CPU overhead. This is a scheduling estimate. No sustained throughput was measured in that game.

Fusion's US interrupt dispatcher at file offset 0x104 includes Timer 3 but lacks a serial branch in its priority scan. The v15 early hook starts at most one transfer per gameplay frame. Simply enabling serial interrupts would leave completion handling unresolved. The original implementation in `burst.s` uses Fusion's existing gameplay encoding and contains no reference game code or tables.

## One bounded burst

The early gameplay hook arms a one-shot timer for 16,384 cycles before the first exchange to reduce overlap with guest interrupt masking. The host arms Timer 3 after each of the first three completions. The first nominal gap is 98,304 CPU cycles and subsequent gaps are 32,768 each, excluding interrupt and transfer time. The timer stops on service. There is no clock loop in a menu or while waiting for gameplay to resume.

| Order | Word | Receiver |
|---|---|---|
| 1 | 0x51 and native room byte | Diagnostic only |
| 2 | 0x52 and high token byte | Stage for pairing |
| 3 | 0x53 and low token byte | Publish matching pair |
| 4 | Session, pose, combat or route word | Single-entry mailbox consumed by gameplay |

Both endpoints follow the latched host tag. A mismatched side channel increments a rejection counter and skips the sample. The gameplay word goes last so a guest delayed by native interrupt masking has longer to consume it. The interrupt routine does no rendering, door loading or combat simulation. Separate handshake tokens identify v16.

An earlier prototype sent gameplay first. At offset 42 one run processed only 343 guest gameplay words in 400 bay frames. Another trial split the players at the lift. The follow-up uses handshake words 0x5f71–73. Rebuild both sides. The token packs visit bits 15–6, arrival bit 5 and route bits 4–0. The IRQ snapshots the sender once for both bytes. The guest requires a matching next visit and route request before invoking the loader. The host waits for a matching guest selection or arrival after the minimum delay.

Each side marks arrival only after native RoomReset and a gameplay tick in the target route. Both keep advertising the loaded token after local release. The waiting side masks controls and suppresses new route decisions. After 360 waiting gameplay ticks it exits through the existing reboot path. Start + Select remains available in gameplay. There is no wall-clock timeout inside a hung native load.

The visit wraps after 1,024 crossings. It cannot distinguish a replay across wrap or a new session. The two bytes have no end-to-end checksum. Neither safe spawn nor native entrance is validated. One side can release before the other sees its reply. This is not a reconnect protocol.

## Follow-up measurements

In linked mGBA 0.11.0 at offsets 0 and 42, each endpoint counted 400 primary and 1,200 extra words with zero rejects over frames 3200–3599. These figures apply only to that window. Both runs reached the return briefing and completed the lift round trip. Run `sh tests/run_linked_v6.sh 16 timeout` to suppress the guest reset marker on the first ship exit. Both cores stayed gated, then left Link Mode with Timer 3 stopped, serial and timer interrupts disabled and story saves unchanged. This test modifies scratch state in the harness. It does not simulate physical cable removal.

## Original #37 measurements

At startup offset 42 in linked mGBA 0.11.0, frames 3200–3599 covered guest fire in the bay. The host recorded 400 gameplay words and 1,133 matching extra words. The guest recorded 400 and 1,066. Both recorded 67 rejects. The gameplay path still processes at most one new primary word per burst. Side-channel counts exclude missed interrupts and do not measure unique state changes, frame rate or latency.

The linked run reached the second briefing, upper lift side room and central shaft return, then compared story saves after exit. Treat the timing as experimental. Next check long interrupt masking, lost echoes, mixed versions, disconnects, audio and hardware timing. Keep diagnostic bytes out of authoritative state until sequence and integrity checks exist.

With both cores starting together (offset 0), each recorded 400 gameplay words, 1,200 extra words and zero rejects during the same window. Both completed the route and passed the timer and IE checks on return to the menu. The difference between offsets makes startup phase an important compatibility test.

## Contributor handoff

The US Mega Man Zero 2 ROM is unnecessary for building, testing or extending Fusion. The observations above came from separate inspection of A62E. They describe a scheduling pattern. They do not establish how that game handles campaign progression, reconnects or safe room changes. The 12/2/2 split belongs to the reference game. Keep Fusion’s wire format independent and do not commit reference binaries or disassembly.

| Question | Where to look | What to preserve |
|---|---|---|
| Who starts transfers? | [burst.s](../burst.s), [coop_v5.s](../coop_v5.s) | Host sets the pace. Keep interrupt work bounded and leave native loads to gameplay. |
| How do I diagnose loss? | IWRAM base `0x030066a0` in Link Mode | Compare counter deltas at +0x14 (primary), +0x18 (extras) and +0x1c (errors) on **each** core over the same window. Count primary delivery separately. |
| What does the echo prove? | [campaign.s](../campaign.s), received +0x28 and local +0x30 | Selection authorizes host departure. Only the matching loaded token permits local release. Test stale visit numbers with `tests/test_visit.py`. |
| Where should recovery be tested? | [linked encounter checks](../tests/linked_encounter.h) and [architecture](coop-architecture.md) | Compare native area, room, entrance and visit on both cores. On abort check the timer, interrupt vector, interrupt enables and story saves. |

Without any ROM, start with `python -m unittest discover -s tests` and model duplicate, missing and delayed messages. With a clean US Fusion image, use the commands at the top of this page. Compare offsets 0 and 42 for timing changes. The counts above are prior measurements, not fixed pass thresholds. Record the emulator version, offset, frame range and actual arrival state. A passing Python model alone cannot establish linked gameplay behavior.
