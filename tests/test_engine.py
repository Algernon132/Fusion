"""F02 release layout and interworking checks. No local game input required."""
import struct
import unittest
from unittest.mock import patch

from unicorn import Uc, UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB
from unicorn import arm_const as arm

import coop_build
from build import BASE_SIZE, patch_records
from coop_build import HOOKS, V4_REGIONS, validate_v4_layout

ROM = 0x08000000
RAM = 0x03000000
SCRATCH = RAM + 0x6000
STACK = RAM + 0x7E00
# Expected Thumb calls from coop.s, including the state bit.
NATIVE = {
    "menu_init": 0x0809E751,
    "menu_input": 0x0809EAB1,
    "init_samus": 0x0800C451,
    "initial_abilities": 0x0807DF05,
    "skip_save": 0x08080069,
    "room_reset": 0x08064AED,
    "sprite_load": 0x0800F6B5,
    "early_tick": 0x0800DF59,
    "draw_hook": 0x0800C595,
    "vblank_hook": 0x0800DF95,
}


class LayoutTests(unittest.TestCase):
    def test_reject_missing_duplicate_extra_shifted_and_resized(self):
        records = patch_records(4)
        start, data = records[-1]
        for tail in ([], [records[-1]] * 2, [records[-1], (0, b"x")],
                     [(start + 4, data)], [(start, data[:-1])], [(start, data + b"x")]):
            with self.assertRaises(ValueError):
                validate_v4_layout(records[:-1] + tail, BASE_SIZE)

    def test_build_rejects_overlapping_and_out_of_bounds_reservations(self):
        for region in ((0x258566, 0x258569), (BASE_SIZE, BASE_SIZE + 1), (-1, 0)):
            with patch.object(coop_build, "V4_REGIONS", V4_REGIONS + (region,)):
                with self.assertRaisesRegex(ValueError, "Overlapping or out-of-bounds"):
                    patch_records(4)

    def test_bad_veneer_rejected_without_asserts(self):
        for cave in (0x25856A, 0x700000):
            with patch.object(coop_build, "CAVE", cave):
                with self.assertRaisesRegex(ValueError, "Invalid Thumb"):
                    coop_build.assemble()


CONTEXT = (
    (RAM + 0x1244, bytes(range(251)) * 2 + bytes(range(22))),
    (RAM + 0x4D28, bytes(range(100))),
    (RAM + 0x11E8, b"\x30\x00"),
)


class HookTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.records = patch_records(4)

    def invoke(self, name, active=False):
        """Execute real patched BL and wrapper, replacing only native code with BX LR."""
        u = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
        u.mem_map(ROM, BASE_SIZE)
        u.mem_map(RAM, 0x8000)
        for offset, data in self.records:
            u.mem_write(ROM + offset, data)
        entry = ROM + next(offset for offset, label in HOOKS if label == name)
        target = NATIVE[name] & ~1
        u.mem_write(target, struct.pack("<H", 0x4770))
        u.mem_write(SCRATCH - 4, b"left" + bytes(0x800) + b"stop")
        if active:
            u.mem_write(SCRATCH, struct.pack("<I", 0x434F4F50))
        if name == "menu_init":
            u.mem_write(SCRATCH, b"x" * 0x800)
        if name == "draw_hook" and active:
            u.mem_map(0x04000000, 0x1000)
            u.mem_write(0x04000208, b"\x01\x00")
            u.mem_write(SCRATCH + 12, b"\x01")
            u.mem_write(0x0800B478, struct.pack("<H", 0x4770))
            for address, data in CONTEXT:
                u.mem_write(address, data)
        if name == "menu_input":
            u.mem_write(RAM + 0x148E, b"\x01")  # ordinary menu dispatch
        u.reg_write(arm.UC_ARM_REG_R0, 7)
        u.reg_write(arm.UC_ARM_REG_SP, STACK)
        saved = [getattr(arm, f"UC_ARM_REG_R{i}") for i in range(4, 12)]
        for reg in saved:
            u.reg_write(reg, 0x1000 + reg)
        calls = []

        def native(cpu, address, size, _):
            if name == "draw_hook" and active and calls:
                self.assertEqual(cpu.mem_read(0x04000208, 2), bytes(2))
                self.assertNotEqual(cpu.mem_read(RAM + 0x1244, 44), CONTEXT[0][1][:44])
                cpu.mem_write(RAM + 0x4D28, b"x" * 100)
            calls.append((address, size, cpu.reg_read(arm.UC_ARM_REG_R0)))
            cpu.reg_write(arm.UC_ARM_REG_R0, 0xAB)

        u.hook_add(UC_HOOK_CODE, native, begin=target, end=target)
        u.emu_start(entry | 1, entry + 4, count=10000)
        self.assertEqual(u.reg_read(arm.UC_ARM_REG_PC), entry + 4)
        self.assertTrue(u.reg_read(arm.UC_ARM_REG_CPSR) & 0x20)
        self.assertEqual(u.reg_read(arm.UC_ARM_REG_SP), STACK)
        for reg in saved:
            self.assertEqual(u.reg_read(reg), 0x1000 + reg)
        self.assertEqual(u.mem_read(SCRATCH - 4, 4), b"left")
        self.assertEqual(u.mem_read(SCRATCH + 0x800, 4), b"stop")
        return u, calls

    def test_story_calls_and_returns(self):
        self.assertCountEqual([name for _, name in HOOKS], NATIVE)
        for name, target in NATIVE.items():
            with self.subTest(hook=name):
                u, calls = self.invoke(name)
                self.assertEqual([(a, size) for a, size, _ in calls], [(target & ~1, 2)])
                if name == "initial_abilities":
                    self.assertEqual(calls[0][2], 7)
                if name == "menu_init":
                    self.assertEqual(u.mem_read(SCRATCH, 0x800), bytes(0x800))
                if name == "early_tick":
                    self.assertEqual(u.mem_read(RAM + 0x131A, 1), b"\x01")

    def test_link_skips_native_save(self):
        _, calls = self.invoke("skip_save", active=True)
        self.assertEqual(calls, [])

    def test_visible_remote_restores_context_and_interrupt_enable(self):
        u, calls = self.invoke("draw_hook", active=True)
        self.assertEqual(len(calls), 2)
        for address, data in CONTEXT:
            self.assertEqual(u.mem_read(address, len(data)), data)
        self.assertEqual(u.mem_read(0x04000208, 2), b"\x01\x00")
        self.assertEqual(u.mem_read(SCRATCH + 48, 4), struct.pack("<I", 1))
