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
  session_id:u32, room_epoch:u16, sequence:u32, header_crc16:u16, payload,
  frame_crc16:u16, optional zero pad`. Both CRCs use CRC-16/CCITT-FALSE
  (poly 0x1021, init 0xFFFF, no reflection, xorout 0x0000). Header CRC covers
  the header from major through sequence; frame CRC covers those header bytes
  plus payload, excluding sync, header CRC, frame CRC and padding. The header
  checksum lets a decoder reject a damaged length before waiting for a
  purported payload. The format's one-byte payload-length ceiling is a codec
  limit, not a recommended transfer or queue budget.
- A streaming decoder retains incomplete frames, validates CRC and padding,
  and resynchronizes at the next sync marker after malformed framing. Unknown
  message types and CRC failures are discarded. A well-framed but invalid
  handshake makes the session incompatible.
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

The HELLO header's `minor` equals its `max_minor`. After both peers have
exchanged valid HELLOs, the host sends `WELCOME` with
a nonzero host-selected session ID in the header, epoch and sequence zero,
and payload `selected_minor:u8, selected_capabilities:u16`. The guest
accepts it only after receiving the host HELLO and verifying the selected
values. No pose or event is accepted before both endpoints are active.
Unknown major, role collision, malformed handshake, missing required
capability, or invalid WELCOME puts that endpoint into an incompatible
state; gameplay remains inactive and story state is untouched. Recovery
requires a fresh handshake rather than guessing compatibility.

The session ID scopes all gameplay messages. The host supplies monotonically
increasing, nonzero IDs and must re-establish with a new ID after disconnect;
peers reject IDs not greater than the last accepted ID. The host must not wrap
the 32-bit ID space. A host restart must preserve or safely reinitialize its
counter above IDs held by connected peers; otherwise those peers fail closed
and must reset their local session state. IDs are not authentication and
provide no protection against a peer intentionally reusing or forging one.
Room epochs begin at zero, advance exactly one at an agreed transition
barrier, and never wrap. The reference model filters by epoch and requires
the caller to assert that local queues are drained before advancing. It does
not implement `ROOM_COMMIT`, synchronize the two local epoch changes, or
prove that a transition barrier completed; F07/F04 must supply that
application-level transaction before runtime adoption. A session must be
re-established before the room epoch would wrap.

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
  A future sequence, conflicting duplicate, delayed older duplicate, stale
  session, or stale epoch is rejected. Stop-and-wait makes retaining the most
  recent identity sufficient; older events can no longer be outstanding.
  Sender retries are bounded; exhausting retries fails the session/event
  channel and requires recovery, never silent overwrite.
- The runtime queue must have a reviewed finite capacity. Enqueue at capacity
  returns false (`full`); the producer retains/retries its critical action
  and must not overwrite an unacknowledged event. The Python model takes queue
  capacity and retry limit as test inputs; these are not approved GBA
  allocations or timeout budgets.
- The scheduler services handshake and pending critical events before poses.
  While an event is pending, a single replaceable pose slot may be refreshed;
  after event service, only its newest value is eligible. Critical retry
  exhaustion fails the event channel and suspends pose sends until recovery.
- Handshake HELLO retransmission returns the identical frame. If WELCOME is
  lost, a duplicate HELLO causes the host to resend the identical WELCOME.
  Retransmission opportunities are bounded by a model limit; the integration
  owner must choose their timer interval and failure policy after linked
  measurement. Model retry counts are calls to `retry_frame` or duplicate
  HELLO processing, not elapsed time. There are no frame/poll timeout values
  approved here.
- Sequences are monotonic, not modular. At `0xFFFFFFFF`, no further value is
  assigned in that sequence space; establish a fresh session before sending
  another message in it. Room epoch rollover likewise requires a fresh
  session. This avoids ambiguous ordering and old-message aliasing.

## Evidence and unassigned budgets

The reference codec and two-endpoint tests exercise corruption, partial
frames and corrupt lengths, version mismatch, stale sessions/rooms, latest-
wins poses, duplicate events and HELLO/WELCOME retry, reordering, queue
pressure, bounded retry failure and sequence rollover. They do not execute
GBA SIO, implement a two-peer room transition barrier, or establish
production queue sizes.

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
