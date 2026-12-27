import unittest

from link_protocol import (
    Frame, FrameDecoder, HandshakeState, MessageType, OutboundScheduler,
    PROTOCOL_MAJOR, ProtocolError, ReliableEventReceiver, ReliableEventSender,
    RolloverRequired, Role, SessionHandshake, SnapshotMailbox,
)


def handshake_pair(*, host_major=PROTOCOL_MAJOR, guest_major=PROTOCOL_MAJOR):
    host = SessionHandshake(Role.HOST, 0x12345678, major=host_major)
    guest = SessionHandshake(Role.GUEST, 1, major=guest_major)
    host_hello = host.hello()
    guest_hello = guest.hello()
    host_welcome = host.receive(guest_hello)
    guest.receive(host_hello)
    if host_welcome is not None:
        guest.receive(host_welcome)
    return host, guest


class CodecTests(unittest.TestCase):
    def test_round_trip_crc_and_even_word_padding(self):
        for payload in (b"", b"x", b"xy", bytes(range(255))):
            with self.subTest(length=len(payload)):
                frame = Frame(1, 0, MessageType.EVENT, 7, 3, 0xFFFF, payload)
                encoded = frame.encode()
                self.assertEqual(len(encoded) % 2, 0)
                decoder = FrameDecoder()
                self.assertEqual(decoder.feed(encoded), [frame])

    def test_incremental_partial_frame_and_corruption_resynchronization(self):
        frame = Frame(1, 0, MessageType.POSE, 5, 2, 9, b"pose")
        encoded = frame.encode()
        decoder = FrameDecoder()
        self.assertEqual(decoder.feed(encoded[:7]), [])
        self.assertEqual(decoder.feed(encoded[7:]), [frame])

        corrupt = bytearray(encoded)
        corrupt[-3] ^= 0x40
        decoder = FrameDecoder()
        self.assertEqual(decoder.feed(bytes(corrupt) + encoded), [frame])

    def test_rejects_bad_frame_fields(self):
        with self.assertRaises(ProtocolError):
            Frame(1, 0, MessageType.EVENT, 1, 0, 0, b"x" * 256).encode()


class HandshakeTests(unittest.TestCase):
    def test_compatible_peers_negotiate_session(self):
        host, guest = handshake_pair()
        self.assertIs(host.state, HandshakeState.ACTIVE)
        self.assertIs(guest.state, HandshakeState.ACTIVE)
        self.assertEqual(host.session_id, guest.session_id)
        self.assertTrue(host.accepts(Frame(1, 0, MessageType.POSE, host.session_id, 0, 1)))

    def test_major_mismatch_fails_closed(self):
        host, guest = handshake_pair(guest_major=2)
        self.assertIs(host.state, HandshakeState.INCOMPATIBLE)
        self.assertIs(guest.state, HandshakeState.INCOMPATIBLE)
        self.assertFalse(host.accepts(Frame(1, 0, MessageType.POSE, host.session_id, 0, 0)))

    def test_disconnect_requires_new_session_and_rejects_old_event(self):
        old_sender = ReliableEventSender(5, 0, capacity=1)
        old_receiver = ReliableEventReceiver(5, 0)
        old_sender.enqueue(b"old-session")
        old_frame = old_sender.transmit()

        new_receiver = ReliableEventReceiver(6, 0)
        self.assertIsNone(new_receiver.receive(old_frame))
        new_sender = ReliableEventSender(6, 0, capacity=1)
        new_sender.enqueue(b"reconnected")
        new_frame = new_sender.transmit()
        self.assertIsNotNone(new_receiver.receive(new_frame))
        self.assertEqual(new_receiver.applied, [b"reconnected"])
        self.assertEqual(old_receiver.applied, [])

    def test_stale_session_and_room_epoch_are_ignored(self):
        host, guest = handshake_pair()
        self.assertFalse(guest.accepts(Frame(1, 0, MessageType.EVENT, 99, 0, 0)))
        self.assertFalse(guest.accepts(Frame(1, 0, MessageType.EVENT, guest.session_id, 1, 0)))
        host.advance_room(1)
        self.assertTrue(host.accepts(Frame(1, 0, MessageType.EVENT, host.session_id, 1, 0)))
        with self.assertRaises(ProtocolError):
            host.advance_room(3)

    def test_roles_must_be_distinct(self):
        host = SessionHandshake(Role.HOST, 7)
        peer = SessionHandshake(Role.HOST, 8)
        host.hello()
        peer_hello = peer.hello()
        host.receive(peer_hello)
        self.assertIs(host.state, HandshakeState.INCOMPATIBLE)

    def test_minor_and_required_capabilities_are_negotiated(self):
        host = SessionHandshake(
            Role.HOST, 0x1234, min_minor=0, max_minor=2,
            required_capabilities=1, optional_capabilities=2,
        )
        guest = SessionHandshake(
            Role.GUEST, 1, min_minor=1, max_minor=3,
            required_capabilities=1, optional_capabilities=4,
        )
        host_hello = host.hello()
        guest_hello = guest.hello()
        welcome = host.receive(guest_hello)
        guest.receive(host_hello)
        guest.receive(welcome)
        self.assertIs(host.state, HandshakeState.ACTIVE)
        self.assertIs(guest.state, HandshakeState.ACTIVE)
        self.assertEqual((host.negotiated_minor, guest.negotiated_minor), (2, 2))
        self.assertEqual((host.capabilities, guest.capabilities), (1, 1))
        self.assertTrue(host.accepts(Frame(1, 2, MessageType.POSE, host.session_id, 0, 0)))


class SnapshotTests(unittest.TestCase):
    def test_latest_pending_pose_replaces_older_and_stale_pose_is_ignored(self):
        sender = SnapshotMailbox(3, 2)
        receiver = SnapshotMailbox(3, 2)
        sender.publish(b"old")
        sender.publish(b"new")
        latest = sender.take()
        self.assertEqual(latest.payload, b"new")
        self.assertEqual(latest.sequence, 1)
        self.assertTrue(receiver.receive(latest))
        self.assertFalse(receiver.receive(Frame(1, 0, MessageType.POSE, 3, 2, 0, b"stale")))
        self.assertEqual(receiver.latest_received.payload, b"new")

    def test_sequence_requires_new_session_instead_of_wrapping(self):
        sender = SnapshotMailbox(3, 2, first_sequence=0xFFFFFFFF)
        sender.publish(b"last")
        with self.assertRaises(RolloverRequired):
            sender.publish(b"wrap")


class ReliableEventTests(unittest.TestCase):
    def test_ack_loss_duplicate_delivery_applies_once(self):
        sender = ReliableEventSender(5, 1, capacity=2, retry_limit=2)
        receiver = ReliableEventReceiver(5, 1)
        self.assertTrue(sender.enqueue(b"door-open"))
        premature_ack = Frame(1, 0, MessageType.ACK, 5, 1, 0)
        self.assertFalse(sender.acknowledge(premature_ack))
        first = sender.transmit()
        ack = receiver.receive(first)
        self.assertEqual(receiver.applied, [b"door-open"])
        retry = sender.transmit()
        duplicate_ack = receiver.receive(retry)
        self.assertEqual(duplicate_ack, ack)
        self.assertEqual(receiver.applied, [b"door-open"])
        conflicting_duplicate = Frame(
            1, 0, MessageType.EVENT, 5, 1, first.sequence, b"different",
        )
        self.assertIsNone(receiver.receive(conflicting_duplicate))
        self.assertTrue(sender.acknowledge(duplicate_ack))
        self.assertFalse(sender.acknowledge(ack))

    def test_reorder_queue_pressure_and_explicit_retry_failure(self):
        sender = ReliableEventSender(5, 1, capacity=2, retry_limit=1)
        receiver = ReliableEventReceiver(5, 1)
        self.assertTrue(sender.enqueue(b"first"))
        self.assertTrue(sender.enqueue(b"second"))
        self.assertFalse(sender.enqueue(b"overflow"))
        first = sender.transmit()
        future = sender.queue[1]
        out_of_order = Frame(1, 0, MessageType.EVENT, 5, 1, future.sequence, future.payload)
        self.assertIsNone(receiver.receive(out_of_order))
        self.assertEqual(receiver.applied, [])
        self.assertEqual(receiver.receive(first).sequence, first.sequence)
        self.assertTrue(sender.acknowledge(receiver.receive(first)))
        second = sender.transmit()
        self.assertEqual(receiver.receive(second).sequence, second.sequence)
        self.assertTrue(sender.acknowledge(receiver.receive(second)))
        self.assertEqual(receiver.applied, [b"first", b"second"])

        retrying = ReliableEventSender(5, 1, capacity=1, retry_limit=1)
        retrying.enqueue(b"bounded")
        self.assertIsNotNone(retrying.transmit())
        self.assertIsNotNone(retrying.transmit())
        self.assertIsNone(retrying.transmit())
        self.assertTrue(retrying.failed)
        self.assertIsNone(retrying.transmit())

    def test_old_room_event_is_not_applied_and_sequence_does_not_wrap(self):
        receiver = ReliableEventReceiver(5, 2)
        stale = Frame(1, 0, MessageType.EVENT, 5, 1, 0, b"old-room")
        self.assertIsNone(receiver.receive(stale))
        self.assertEqual(receiver.applied, [])

        sender = ReliableEventSender(5, 2, capacity=1, first_sequence=0xFFFFFFFF)
        receiver = ReliableEventReceiver(5, 2, first_sequence=0xFFFFFFFF)
        self.assertTrue(sender.enqueue(b"last"))
        event = sender.transmit()
        ack = receiver.receive(event)
        self.assertEqual(receiver.applied, [b"last"])
        self.assertTrue(sender.acknowledge(ack))
        self.assertTrue(sender.rollover_required)
        self.assertTrue(receiver.rollover_required)
        self.assertFalse(sender.enqueue(b"new-session-required"))

    def test_critical_event_precedes_latest_snapshot(self):
        events = ReliableEventSender(8, 0, capacity=2)
        snapshots = SnapshotMailbox(8, 0)
        scheduler = OutboundScheduler(events, snapshots)
        receiver = ReliableEventReceiver(8, 0)
        events.enqueue(b"transition")
        snapshots.publish(b"pose-a")
        snapshots.publish(b"pose-b")
        event = scheduler.next_frame()
        self.assertEqual(event.kind, MessageType.EVENT)
        self.assertTrue(events.acknowledge(receiver.receive(event)))
        self.assertEqual(scheduler.next_frame().payload, b"pose-b")


if __name__ == "__main__":
    unittest.main()
