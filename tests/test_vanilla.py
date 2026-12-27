"""v11 patch boundaries and render-only Power Beam checks."""
import hashlib
import unittest

from build import make_ips, patch_records
from test_coop_v5 import Cable, Endpoint, STATE, SAMUS, runtime
from test_combat import NATIVE, REMOTE, draw
from test_route import V10, step

V11 = runtime(11)


class VanillaTests(unittest.TestCase):
    def test_legacy_patch_and_clean_story(self):
        self.assertEqual(hashlib.sha256(make_ips(patch_records(10))).hexdigest(),
                         "05c73598f326db1c1ba306e9ea1e2ced1fead9197ff9773d10762c538da71362")
        for offset in (0x87708, 0x79ED00):
            self.assertEqual(dict(patch_records(10))[offset], dict(patch_records(11))[offset])
        for start, data in patch_records(11):
            for a, b in [(0x123D2, 0x123D4), (0x28D2AC, 0x28D2BC)]:
                self.assertTrue(start >= b or start + len(data) <= a)

    def test_v10_refused(self):
        link = Cable(V11)
        link.guest = Endpoint(1, V10)
        for _ in range(60):
            link.tick()
        self.assertEqual((link.host.session_state, link.guest.session_state), (5, 5))

    def test_beam_directions_and_speed(self):
        for pose, status, direction, dx, dy, tile, attributes in [
                (0, 0x13, 1, -24, 0, 0x80, 0),
                (3, 0x53, 1, 36, 0, 0x80, 0x1000),
                (0, 0x13, 4, 0, -24, 0x82, 0),
                (0, 0x13, 2, -18, -18, 0x83, 0x4000),
                (0, 0x53, 3, 18, 18, 0x83, 0x7000)]:
            with self.subTest(pose=pose, status=status, direction=direction):
                cable = Cable(V11)
                h, g = cable.host, cable.guest
                for _ in range(30):
                    cable.tick()
                step(h)
                step(g)
                h.set16(SAMUS + 1, pose)
                h.set16(NATIVE, status)
                h.set16(NATIVE + 16, direction)
                h.set16(NATIVE + 10, 512)
                h.set16(NATIVE + 8, 392)
                draw(h)
                for _ in range(16):
                    cable.tick()
                    if g.get16(REMOTE + 12):
                        break
                self.assertEqual(g.get16(REMOTE + 8), dx & 65535)
                self.assertEqual(g.get16(REMOTE + 10), dy & 65535)
                draw(g)
                self.assertEqual(g.get16(NATIVE), 0)
                self.assertEqual(g.get16(0x03000DF2) & 0xF000, attributes)
                self.assertEqual(g.get16(0x03000DF4), 0x2800 + tile + (32 if direction == 1 else 8))
                g.set32(STATE + 0xD0, 0)
                draw(g)
                self.assertEqual(g.get16(0x030011EE), 1)
