"""ROM-independent vNext link protocol reference model.

This module specifies message semantics only; it is not used by the frozen
v4 ROM builder or its runtime transport.
"""
from collections import deque
from dataclasses import dataclass
from enum import IntEnum, Enum
import struct


MAGIC = 0xF03C
PROTOCOL_MAJOR = 1
MAX_PAYLOAD = 0xFF
MAX_SEQUENCE = 0xFFFFFFFF
_MAGIC_BYTES = struct.pack(">H", MAGIC)
_HEADER = struct.Struct(">BBBBIHI")
_HEADER_SIZE = _HEADER.size
_HEADER_CRC_SIZE = 2
_MAX_FRAME_SIZE = 2 + _HEADER_SIZE + _HEADER_CRC_SIZE + MAX_PAYLOAD + 2 + 1


class ProtocolError(ValueError):
    pass


class RolloverRequired(ProtocolError):
    pass


class MessageType(IntEnum):
    HELLO = 1
    WELCOME = 2
    POSE = 3
    EVENT = 4
    ACK = 5


class Role(IntEnum):
    HOST = 0
    GUEST = 1


class HandshakeState(Enum):
    WAITING = "waiting"
    HELLO_SENT = "hello-sent"
    ACTIVE = "active"
    INCOMPATIBLE = "incompatible"


def _crc16(data):
    crc = 0xFFFF
    for byte in data:
        crc ^= byte << 8
        for _ in range(8):
            crc = ((crc << 1) ^ 0x1021) & 0xFFFF if crc & 0x8000 else (crc << 1) & 0xFFFF
    return crc


@dataclass(frozen=True)
class Frame:
    major: int
    minor: int
    kind: MessageType
    session_id: int
    room_epoch: int
    sequence: int
    payload: bytes = b""

    def encode(self):
        if not 0 <= self.major <= 0xFF or not 0 <= self.minor <= 0xFF:
            raise ProtocolError("protocol version component out of range")
        if not 0 <= self.session_id <= 0xFFFFFFFF:
            raise ProtocolError("session id out of range")
        if not 0 <= self.room_epoch <= 0xFFFF:
            raise ProtocolError("room epoch out of range")
        if not 0 <= self.sequence <= MAX_SEQUENCE:
            raise ProtocolError("sequence out of range")
        if not isinstance(self.payload, bytes) or len(self.payload) > MAX_PAYLOAD:
            raise ProtocolError("payload must be bytes of at most 255 bytes")
        try:
            kind = MessageType(self.kind)
        except (TypeError, ValueError) as exc:
            raise ProtocolError("unknown message type") from exc
        header = _HEADER.pack(
            self.major, self.minor, kind, len(self.payload),
            self.session_id, self.room_epoch, self.sequence,
        )
        body = header + self.payload
        encoded = (
            _MAGIC_BYTES + header + struct.pack(">H", _crc16(header))
            + self.payload + struct.pack(">H", _crc16(body))
        )
        if len(encoded) & 1:
            encoded += b"\0"
        return encoded


class FrameDecoder:
    """Incremental, bounded-memory decoder for byte streams."""

    def __init__(self):
        self._buffer = bytearray()

    def feed(self, data):
        if not isinstance(data, bytes):
            raise TypeError("decoder input must be bytes")
        self._buffer.extend(data)
        frames = []
        while True:
            marker = self._buffer.find(_MAGIC_BYTES)
            if marker < 0:
                keep = 1 if self._buffer.endswith(_MAGIC_BYTES[:1]) else 0
                if keep:
                    self._buffer[:] = self._buffer[-1:]
                else:
                    self._buffer.clear()
                break
            if marker:
                del self._buffer[:marker]
            if len(self._buffer) < 2 + _HEADER_SIZE + _HEADER_CRC_SIZE:
                break
            header_start = 2
            header_end = header_start + _HEADER_SIZE
            header = bytes(self._buffer[header_start:header_end])
            header_crc = struct.unpack_from(">H", self._buffer, header_end)[0]
            if _crc16(header) != header_crc:
                del self._buffer[0]
                continue
            try:
                major, minor, raw_kind, payload_len, session_id, room_epoch, sequence = (
                    _HEADER.unpack(header)
                )
            except struct.error:
                del self._buffer[0]
                continue
            payload_start = header_end + _HEADER_CRC_SIZE
            frame_len = payload_start + payload_len + 2 + (payload_len & 1)
            if len(self._buffer) < frame_len:
                break
            payload_end = payload_start + payload_len
            body = header + bytes(self._buffer[payload_start:payload_end])
            expected_crc = struct.unpack_from(">H", self._buffer, payload_end)[0]
            padding_ok = not (payload_len & 1) or self._buffer[payload_end + 2] == 0
            if _crc16(body) != expected_crc or not padding_ok:
                del self._buffer[0]
                continue
            try:
                kind = MessageType(raw_kind)
            except ValueError:
                del self._buffer[:frame_len]
                continue
            frames.append(Frame(
                major, minor, kind, session_id, room_epoch, sequence,
                bytes(self._buffer[payload_start:payload_end]),
            ))
            del self._buffer[:frame_len]
        if len(self._buffer) > _MAX_FRAME_SIZE:
            del self._buffer[:-_MAX_FRAME_SIZE]
        return frames


def _hello_payload(min_minor, max_minor, role, required, optional):
    if not 0 <= min_minor <= max_minor <= 0xFF:
        raise ProtocolError("invalid minor version range")
    if not 0 <= required <= 0xFFFF or not 0 <= optional <= 0xFFFF:
        raise ProtocolError("capability mask out of range")
    return struct.pack(">BBBHH", min_minor, max_minor, role, required, optional)


class SessionHandshake:
    """Fail-closed version negotiation and session/room envelope checks."""

    def __init__(
        self, role, session_id, *, major=PROTOCOL_MAJOR, min_minor=0,
        max_minor=0, required_capabilities=0, optional_capabilities=0,
        retry_limit=3,
    ):
        self.role = Role(role)
        if not 1 <= session_id <= 0xFFFFFFFF:
            raise ProtocolError("session id must be nonzero")
        self.session_id = session_id
        self.major = major
        self.min_minor = min_minor
        self.max_minor = max_minor
        self.required = required_capabilities
        self.optional = optional_capabilities
        if retry_limit < 0:
            raise ProtocolError("invalid handshake retry limit")
        self.retry_limit = retry_limit
        self.state = HandshakeState.WAITING
        self.room_epoch = 0
        self.negotiated_minor = None
        self.capabilities = 0
        self._peer_hello = None
        self._hello_frame = None
        self._peer_hello_frame = None
        self._welcome_frame = None
        self._accepted_welcome = None
        self._retry_count = 0
        self._last_session_id = None
        self._outbound_frames = deque()

    def take_outbound(self):
        """Return the next queued handshake response, if one is pending."""
        return self._outbound_frames.popleft() if self._outbound_frames else None

    def hello(self, session_id=None):
        if self.state is HandshakeState.HELLO_SENT:
            if session_id is not None and session_id != self.session_id:
                raise ProtocolError("cannot change session during handshake retries")
            return self._hello_frame
        if self.role is Role.HOST:
            if self.state in (HandshakeState.ACTIVE, HandshakeState.INCOMPATIBLE):
                if (session_id is None or session_id == self.session_id
                        or (self._last_session_id is not None
                            and session_id <= self._last_session_id)):
                    raise ProtocolError("a fresh host session id is required")
                if not 1 <= session_id <= 0xFFFFFFFF:
                    raise ProtocolError("session id must be nonzero")
                self.session_id = session_id
            elif session_id is not None:
                if not 1 <= session_id <= 0xFFFFFFFF:
                    raise ProtocolError("session id must be nonzero")
                self.session_id = session_id
        elif session_id is not None:
            raise ProtocolError("only the host selects a session id")
        self.room_epoch = 0
        self.negotiated_minor = None
        self.capabilities = 0
        self._peer_hello = None
        self._peer_hello_frame = None
        self._welcome_frame = None
        self._accepted_welcome = None
        self._retry_count = 0
        self._outbound_frames.clear()
        if self.role is Role.GUEST:
            self.session_id = 0
        self.state = HandshakeState.HELLO_SENT
        self._hello_frame = Frame(
            self.major, self.max_minor, MessageType.HELLO, 0, 0, 0,
            _hello_payload(
                self.min_minor, self.max_minor, self.role,
                self.required, self.optional,
            ),
        )
        return self._hello_frame

    def retry_frame(self):
        if self.state is not HandshakeState.HELLO_SENT:
            return None
        if self._retry_count >= self.retry_limit:
            self.state = HandshakeState.INCOMPATIBLE
            return None
        self._retry_count += 1
        return self._hello_frame

    def receive(self, frame):
        if self.state is HandshakeState.INCOMPATIBLE:
            return None
        if frame.major != self.major:
            self.state = HandshakeState.INCOMPATIBLE
            return None
        if frame.kind is MessageType.HELLO:
            return self._receive_hello(frame)
        if frame.kind is MessageType.WELCOME:
            self._receive_welcome(frame)
        return None

    def _receive_hello(self, frame):
        if frame == self._peer_hello_frame:
            if self.state is HandshakeState.ACTIVE and self.role is Role.HOST:
                if self._retry_count >= self.retry_limit:
                    self.state = HandshakeState.INCOMPATIBLE
                    return None
                self._retry_count += 1
                return self._welcome_frame
            if self.state is HandshakeState.ACTIVE:
                return None
            if self.state is HandshakeState.HELLO_SENT:
                return None
        elif self._peer_hello_frame is not None:
            self.state = HandshakeState.INCOMPATIBLE
            return None
        if (self.state is not HandshakeState.HELLO_SENT
                or frame.session_id != 0 or frame.room_epoch != 0
                or frame.sequence != 0 or len(frame.payload) != 7):
            self.state = HandshakeState.INCOMPATIBLE
            return None
        min_minor, max_minor, role, required, optional = struct.unpack(">BBBHH", frame.payload)
        if frame.minor != max_minor:
            self.state = HandshakeState.INCOMPATIBLE
            return None
        try:
            peer_role = Role(role)
        except ValueError:
            self.state = HandshakeState.INCOMPATIBLE
            return None
        lower = max(self.min_minor, min_minor)
        upper = min(self.max_minor, max_minor)
        peer_caps = required | optional
        local_caps = self.required | self.optional
        if (peer_role is self.role or lower > upper
                or self.required & ~peer_caps
                or required & ~local_caps):
            self.state = HandshakeState.INCOMPATIBLE
            return None
        self._peer_hello = (peer_role, min_minor, max_minor, required, optional)
        self._peer_hello_frame = frame
        self.negotiated_minor = upper
        self.capabilities = local_caps & peer_caps
        if self.role is Role.GUEST:
            return None
        self.state = HandshakeState.ACTIVE
        self._welcome_frame = Frame(
            self.major, self.negotiated_minor, MessageType.WELCOME,
            self.session_id, 0, 0,
            struct.pack(">BH", self.negotiated_minor, self.capabilities),
        )
        self._last_session_id = self.session_id
        # A HELLO can be lost independently of the guest's HELLO. Repeat the
        # host HELLO before WELCOME so the guest can validate either ordering.
        self._outbound_frames.append(self._welcome_frame)
        return self._hello_frame

    def _receive_welcome(self, frame):
        if (self.state is HandshakeState.ACTIVE
                and self.role is Role.GUEST
                and frame == self._accepted_welcome):
            return
        if (self.role is not Role.GUEST or self.state is not HandshakeState.HELLO_SENT
                or self._peer_hello is None or self._peer_hello[0] is not Role.HOST
                or frame.session_id == 0 or frame.room_epoch != 0
                or frame.sequence != 0 or len(frame.payload) != 3):
            self.state = HandshakeState.INCOMPATIBLE
            return
        minor, capabilities = struct.unpack(">BH", frame.payload)
        _, peer_min, peer_max, peer_required, peer_optional = self._peer_hello
        common = (self.required | self.optional) & (peer_required | peer_optional)
        highest_common_minor = min(self.max_minor, peer_max)
        if (frame.minor != minor
                or not self.min_minor <= minor <= self.max_minor
                or not peer_min <= minor <= peer_max
                or minor != highest_common_minor
                or (self._last_session_id is not None
                    and frame.session_id <= self._last_session_id)
                or capabilities != common
                or self.required & ~capabilities
                or peer_required & ~capabilities):
            self.state = HandshakeState.INCOMPATIBLE
            return
        self.session_id = frame.session_id
        self.room_epoch = frame.room_epoch
        self.negotiated_minor = minor
        self.capabilities = capabilities
        self._accepted_welcome = frame
        self._last_session_id = frame.session_id
        self.state = HandshakeState.ACTIVE

    def accepts(self, frame):
        return (
            self.state is HandshakeState.ACTIVE
            and frame.major == self.major
            and frame.minor == self.negotiated_minor
            and frame.session_id == self.session_id
            and frame.room_epoch == self.room_epoch
            and frame.kind in (MessageType.POSE, MessageType.EVENT, MessageType.ACK)
        )

    def advance_room(self, new_epoch, *, queues_drained):
        if self.state is not HandshakeState.ACTIVE:
            raise ProtocolError("cannot advance room before handshake")
        if not queues_drained:
            raise ProtocolError("room barrier requires drained old-epoch event queues")
        if not 0 <= new_epoch <= 0xFFFF or new_epoch != self.room_epoch + 1:
            raise ProtocolError("room epochs must advance exactly once without wrapping")
        self.room_epoch = new_epoch


class SnapshotMailbox:
    """Single-slot latest-wins snapshot sender and monotonic receiver."""

    def __init__(self, session_id, room_epoch, first_sequence=0, minor=0):
        _validate_scope(session_id, room_epoch, first_sequence)
        if not 0 <= minor <= 0xFF:
            raise ProtocolError("minor version out of range")
        self.session_id = session_id
        self.room_epoch = room_epoch
        self.minor = minor
        self._next_sequence = first_sequence
        self._pending = None
        self._last_received = -1
        self.latest_received = None

    def publish(self, payload):
        if self._next_sequence > MAX_SEQUENCE:
            raise RolloverRequired("start a new session before snapshot sequence wraps")
        if not isinstance(payload, bytes) or len(payload) > MAX_PAYLOAD:
            raise ProtocolError("pose payload must be bytes of at most 255 bytes")
        frame = Frame(
            PROTOCOL_MAJOR, self.minor, MessageType.POSE, self.session_id,
            self.room_epoch, self._next_sequence, payload,
        )
        self._next_sequence += 1
        self._pending = frame

    def take(self):
        frame, self._pending = self._pending, None
        return frame

    def receive(self, frame):
        if (frame.kind is not MessageType.POSE
                or frame.major != PROTOCOL_MAJOR
                or frame.minor != self.minor
                or frame.session_id != self.session_id
                or frame.room_epoch != self.room_epoch
                or not 0 <= frame.sequence <= MAX_SEQUENCE
                or frame.sequence <= self._last_received):
            return False
        self._last_received = frame.sequence
        self.latest_received = frame
        return True


@dataclass
class _QueuedEvent:
    sequence: int
    payload: bytes
    attempts: int = 0


def _validate_scope(session_id, room_epoch, first_sequence):
    if not 1 <= session_id <= 0xFFFFFFFF:
        raise ProtocolError("session id must be nonzero")
    if not 0 <= room_epoch <= 0xFFFF:
        raise ProtocolError("room epoch out of range")
    if not 0 <= first_sequence <= MAX_SEQUENCE:
        raise ProtocolError("initial sequence out of range")


class ReliableEventSender:
    """Bounded stop-and-wait event sender; capacity is a test/model parameter."""

    def __init__(
        self, session_id, room_epoch, *, capacity, retry_limit=3,
        first_sequence=0, minor=0,
    ):
        _validate_scope(session_id, room_epoch, first_sequence)
        if capacity < 1 or retry_limit < 0:
            raise ProtocolError("invalid queue or retry limit")
        if not 0 <= minor <= 0xFF:
            raise ProtocolError("minor version out of range")
        self.session_id = session_id
        self.room_epoch = room_epoch
        self.minor = minor
        self.capacity = capacity
        self.retry_limit = retry_limit
        self._next_sequence = first_sequence
        self.queue = deque()
        self.failed = False

    @property
    def rollover_required(self):
        return self._next_sequence > MAX_SEQUENCE

    def enqueue(self, payload):
        if self.failed or self.rollover_required or len(self.queue) >= self.capacity:
            return False
        if not isinstance(payload, bytes) or len(payload) > MAX_PAYLOAD:
            raise ProtocolError("event payload must be bytes of at most 255 bytes")
        self.queue.append(_QueuedEvent(self._next_sequence, payload))
        self._next_sequence += 1
        return True

    def transmit(self):
        if self.failed or not self.queue:
            return None
        pending = self.queue[0]
        if pending.attempts > self.retry_limit:
            self.failed = True
            return None
        pending.attempts += 1
        return Frame(
            PROTOCOL_MAJOR, self.minor, MessageType.EVENT, self.session_id,
            self.room_epoch, pending.sequence, pending.payload,
        )

    def acknowledge(self, frame):
        if (self.failed or not self.queue or frame.kind is not MessageType.ACK
                or frame.major != PROTOCOL_MAJOR
                or frame.minor != self.minor
                or frame.session_id != self.session_id
                or frame.room_epoch != self.room_epoch
                or frame.sequence != self.queue[0].sequence
                or self.queue[0].attempts == 0
                or frame.payload):
            return False
        self.queue.popleft()
        return True


class ReliableEventReceiver:
    """Applies only the next event once and re-acks an identical duplicate."""

    def __init__(self, session_id, room_epoch, first_sequence=0, minor=0):
        _validate_scope(session_id, room_epoch, first_sequence)
        if not 0 <= minor <= 0xFF:
            raise ProtocolError("minor version out of range")
        self.session_id = session_id
        self.room_epoch = room_epoch
        self.minor = minor
        self.expected_sequence = first_sequence
        self.applied = []
        self._last_applied = None

    @property
    def rollover_required(self):
        return self.expected_sequence > MAX_SEQUENCE

    def receive(self, frame):
        if (frame.kind is not MessageType.EVENT
                or frame.major != PROTOCOL_MAJOR
                or frame.minor != self.minor
                or frame.session_id != self.session_id
                or frame.room_epoch != self.room_epoch
                or not 0 <= frame.sequence <= MAX_SEQUENCE):
            return None
        if (self._last_applied is not None
                and frame.sequence == self._last_applied[0]):
            if frame.payload == self._last_applied[1]:
                return self._ack(frame.sequence)
            return None
        if frame.sequence != self.expected_sequence or self.rollover_required:
            return None
        self.applied.append(frame.payload)
        self._last_applied = (frame.sequence, frame.payload)
        self.expected_sequence += 1
        return self._ack(frame.sequence)

    def _ack(self, sequence):
        return Frame(
            PROTOCOL_MAJOR, self.minor, MessageType.ACK, self.session_id,
            self.room_epoch, sequence,
        )


class OutboundScheduler:
    """Critical events take the next slot; only the newest waiting pose remains."""

    def __init__(self, events, snapshots):
        self.events = events
        self.snapshots = snapshots

    def next_frame(self):
        if self.events.failed:
            return None
        event = self.events.transmit()
        if event is not None or self.events.failed:
            return event
        return self.snapshots.take()
