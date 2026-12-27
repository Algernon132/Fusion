import hashlib
import unittest
from build import BASE_SIZE, apply_records, make_ips, patch_records

class BuildTests(unittest.TestCase):
    def test_v2_patch_matches_release(self):
        digest = hashlib.sha256(make_ips(patch_records(2))).hexdigest()
        self.assertEqual(digest, "1108da5838986de9ea6d8e94206317b683bb18db34c5bd63425c4ee82b1154ce")

    def test_records_are_disjoint_and_in_bounds(self):
        for version in (1, 2):
            used = set()
            for offset, data in patch_records(version):
                self.assertGreaterEqual(offset, 0)
                self.assertLessEqual(offset + len(data), BASE_SIZE)
                addresses = set(range(offset, offset + len(data)))
                self.assertFalse(used & addresses)
                used.update(addresses)

    def test_reject_wrong_rom(self):
        with self.assertRaises(ValueError):
            apply_records(bytes(BASE_SIZE), patch_records(2))

if __name__ == "__main__":
    unittest.main()
