# F03 • Versioned link protocol proposal

This is the vNext wire-format and transport-semantics proposal, with a
ROM-independent reference implementation in `link_protocol.py`. It does
not alter or describe a replacement for the frozen v4 SIO routine.
Protocol major 1 is proposed for review; do not connect this model to game
hooks until the allocation, timing, ABI and linked-emulator evidence is
reviewed under F02/F14.

## Physical and framing model

- Each successful GBA multiplayer exchange transfers one 16-bit word from
  each endpoint. Each endpoint decodes its peer's byte stream independently.
  The reference codec pads odd-length frames with one zero byte so stream
  chunks remain halfword-aligned.
- Integers are unsigned and big-endian in the byte stream. A frame is:
  `sync:u16 (0xF03C), major:u8, minor:u8, type:u8, payload_length:u8,
  session_id:u32, room_epoch:u16, sequence:u32, payload, crc16:u16,
  optional zero pad`. CRC is CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF,
  no reflection, xorout 0x0000), over major through payload; sync, CRC and
  pad are excluded. The format's one-byte payload-length ceiling is a
  codec limit, not a recommended transfer or queue budget.
- A streaming decoder retains incomplete frames, validates CRC and padding,
  and resynchronizes at the next sync marker after malformed data. Unknown
  message types, invalid control frames and CRC failures are discarded.
- Transport framing can span multiple SIO exchanges. A partial frame never
  reaches session logic. Transfer scheduling, polling rate and timeout units
  must be measured and specified before a game-runtime implementation.

## Version and session negotiation

The only defined major is 1. `HELLO` has zero session, epoch and sequence;
its seven-byte payload is `min_minor:u8, max_minor:u8, role:u8,
required_capabilities:u16, optional_capabilities:u16`. Roles are host 0 and
guest 1. Peers must use opposite roles and have an overlapping minor range.
Required capability bits must be supported by both. The selected minor is
the greatest common minor; selected capabilities are the intersection of
both supported masks.

After both peers have exchanged valid HELLOs, the host sends `WELCOME` with
a nonzero host-selected session ID in the header, epoch and sequence zero,
and payload `selected_minor:u8, selected_capabilities:u16`. The guest
accepts it only after receiving the host HELLO and verifying the selected
values. No pose or event is accepted before both endpoints are active.
Unknown major, role collision, malformed handshake, missing required
capability, or invalid WELCOME puts that endpoint into an incompatible
state; gameplay remains inactive and story state is untouched. Recovery
requires a fresh handshake rather than guessing compatibility.

The session ID scopes all gameplay messages. A new session must use a new,
nonzero ID; an old ID is never resumed after disconnect. Fresh ID generation
and collision handling are integration decisions; the protocol provides no
authentication or protection against a peer intentionally reusing an ID.
Room epochs begin at zero, advance exactly one at an agreed transition
barrier, and never wrap. A session must be re-established before the room
epoch would wrap.

## Message and delivery semantics

- `POSE` carries a replaceable player snapshot. At the sender, only the
  newest unsent pose is retained. The receiver accepts a strictly newer
  sequence for the active session and exact room epoch; older or duplicate
  poses are ignored. Pose loss never blocks event delivery.
- `EVENT` carries one critical world event. Identity is
  `(session_id, room_epoch, sequence)`. Each direction uses stop-and-wait
  ordering: only the queue head is sent, and sequence advances strictly.
  Pose and event sequence spaces are independent per sender; event sequence
  starts at zero for a room epoch only after the prior epoch's event queue is
  drained at the transition barrier.
  `ACK` repeats the event sequence in its header and has an empty payload.
  The receiver applies exactly the next sequence once; a byte-identical
  duplicate of the last applied event is re-acknowledged without reapplying.
  A future sequence, conflicting duplicate, stale session, or stale epoch is
  rejected. Sender retries are bounded; exhausting retries fails the
  session/event channel and requires recovery, never silent overwrite.
- The runtime queue must have a reviewed finite capacity. Enqueue at capacity
  returns `full`; the producer retains/retries its critical action and must
  not overwrite an unacknowledged event. The Python model takes queue capacity
  and retry limit as test inputs; these are not approved GBA allocations or
  timeout budgets.
- The scheduler services handshake and pending critical events before poses.
  While an event is pending, a single replaceable pose slot may be refreshed;
  after event service, only its newest value is eligible. Critical retry
  limits prevent permanent priority starvation.
- Sequences are monotonic, not modular. At `0xFFFFFFFF`, no further value is
  assigned in that sequence space; establish a fresh session before sending
  another message in it. Room epoch rollover likewise requires a fresh
  session. This avoids ambiguous ordering and old-message aliasing.

## Evidence and unassigned budgets

The reference codec and two-endpoint tests exercise corruption, partial
frames, version mismatch, stale sessions/rooms, latest-wins poses, duplicate
events, reordering, queue pressure, bounded retry failure and sequence
rollover. They do not execute GBA SIO or establish production queue sizes.

The existing F01 linked-mGBA harness validates v4 movement at selected
emulated-frame checkpoints; it does not instrument individual exchanges or
measure vNext throughput/latency. No supported clean ROM is present in this
checkout, so a linked run cannot be performed here. Instrumented linked
measurements, queue/retry sizes, per-message budgets, poll/frame conversion,
stack high-water and hardware behavior remain open. No new ROM bytes,
hooks, IWRAM/EWRAM, stack, IRQ or timing allocation is granted by this
proposal.

Before runtime adoption, F03/F04/F14 must agree on interface and recovery
semantics; F02 must review ownership, allocation and ABI; and F14 must
measure application-level throughput/latency in the pinned linked mGBA
setup. Emulator measurements must not be presented as physical-hardware
validation. Keep v4 and story builds byte-for-byte unchanged.
