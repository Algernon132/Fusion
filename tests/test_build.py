import hashlib
import unittest
from build import BASE_SIZE, apply_records, make_ips, patch_records
from coop_build import V5_EXT_CAPACITY, V5_EXT_OFFSET, validate_v5_layout

class BuildTests(unittest.TestCase):
    def test_v2_patch_matches_release(self):
        digest = hashlib.sha256(make_ips(patch_records(2))).hexdigest()
        self.assertEqual(digest, "1108da5838986de9ea6d8e94206317b683bb18db34c5bd63425c4ee82b1154ce")

    def test_v3_patch_matches_release(self):
        digest = hashlib.sha256(make_ips(patch_records(3))).hexdigest()
        self.assertEqual(digest, "47b282bc1aee82d4f8f6709bae42f3bfb729453a3fa88bcbd19df3394b777e1d")
        records = dict(patch_records(3))
        self.assertEqual(records[0x28D2B6], b"\x01")
        self.assertIn(bytes.fromhex("0122"), records[0x79ED40])

    def test_records_are_disjoint_and_in_bounds(self):
        for version in (1, 2, 3, 4, 5, 6, 7, 8):
            used = set()
            for offset, data in patch_records(version):
                self.assertGreaterEqual(offset, 0)
                self.assertLessEqual(offset + len(data), BASE_SIZE)
                addresses = set(range(offset, offset + len(data)))
                self.assertFalse(used & addresses)
                used.update(addresses)

    def test_v5_patch_matches_merged_release(self):
        digest = hashlib.sha256(make_ips(patch_records(5))).hexdigest()
        self.assertEqual(digest, "0bea93d935336b48adc260eab438b085a945836f5d1aea90894c60a8050fb603")

    def test_v6_patch_matches_merged_release(self):
        digest = hashlib.sha256(make_ips(patch_records(6))).hexdigest()
        self.assertEqual(digest, "cea28b071ef161634d380e6f214f39642f111d1fbf3c5895da1b18b7446906d8")

    def test_v7_patch_matches_merged_release(self):
        digest = hashlib.sha256(make_ips(patch_records(7))).hexdigest()
        self.assertEqual(digest, "f24986de49799dbcf6f3e8454eb5056083be6ef00a8c6f05a111d92b1b3bdba9")

    def test_v5_patch_fits_its_runtime_extension(self):
        records = patch_records(5)
        validate_v5_layout(records, BASE_SIZE)
        extensions = [data for offset, data in records if offset == V5_EXT_OFFSET]
        self.assertEqual(len(extensions), 1)
        self.assertGreater(len(extensions[0]), 0)
        self.assertLessEqual(len(extensions[0]), V5_EXT_CAPACITY)

    def test_reject_wrong_rom(self):
        with self.assertRaises(ValueError):
            apply_records(bytes(BASE_SIZE), patch_records(2))

if __name__ == "__main__":
    unittest.main()
