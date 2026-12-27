"""Synthetic v8 diagnostic faults. No game file or emulator required."""
import io
import unittest

from stress_v8 import Monitor, Sample, reduce_trace


def sample(i, t):
    blank = Sample(*([0] * len(Sample._fields)))
    return blank._replace(magic=0x4f50, state=4, valid=1, timer=50, role=1+16*i,
                          x=768+256*i, rx=1024-256*i, y=1343, ry=1336, hp=8,
                          enabled=1, sentinel=1, energy=199, ready=1, pixels=40,
                          sp=0x03007e00, frame=t+391)


class StressTests(unittest.TestCase):
    def setUp(self):
        self.monitor = Monitor(14400)

    def run_steps(self, count, **fault):
        for _ in range(count):
            t = self.monitor.n
            self.monitor.step(t, -1, -1, 10, (sample(0, t)._replace(**fault), sample(1, t)))

    def test_transient_mismatch_recovers(self):
        self.run_steps(10, hp=5, rx=512, pixels=0)
        self.run_steps(1)
        self.run_steps(10, hp=5, rx=512, pixels=0)
        self.assertFalse(self.monitor.events)
        self.assertEqual(self.monitor.peaks["enemy_hp"], 10)

    def test_persistent_mismatch_and_invisible_partner(self):
        self.run_steps(3)
        self.run_steps(60, hp=6, rx=1200, pixels=0)
        for name in ("enemy_hp", "p1.position", "p1.missing_suit"):
            self.assertEqual(self.monitor.events[name]["first_step"], 3)

    def test_offscreen_partner_exempt(self):
        self.run_steps(45, pixels=-1, ready=0)
        self.assertFalse(self.monitor.events)

    def test_last_projectile_slot_grace(self):
        self.monitor.last[1][15] = 0
        self.run_steps(97, remote=0x8000)
        self.assertFalse(self.monitor.events)
        self.run_steps(1, remote=0x8000)
        self.assertIn("p1.stale_effect", self.monitor.events)

    def test_memory_and_sprite_limits(self):
        self.run_steps(1, dirty=1, sp=0x030067fc, oam=129, invalid=1)
        for name in ("scratch_tail", "stack", "oam", "invalid_slot"):
            self.assertIn("p1."+name, self.monitor.events)

    def test_recovery_requires_timeout_and_rejoin(self):
        self.monitor.n = 4800
        for age in range(480):
            t = self.monitor.n
            host, guest = sample(0, t), sample(1, t)
            if age < 300:
                host = host._replace(timer=0, valid=0, remote=0, hp=0, enabled=0)
                guest = guest._replace(magic=0)
            self.monitor.step(t, age, 1, 10, (host, guest))
        self.assertEqual(self.monitor.recovery[1], {"timeout": 0, "rejoined": 300})
        self.assertNotIn("unexpected_disconnect", self.monitor.events)
        self.assertIn("p1.recovery", self.monitor.finish()["failures"])

    def test_disconnect_outside_window(self):
        self.run_steps(1, timer=0)
        self.assertIn("unexpected_disconnect", self.monitor.events)

    def test_truncated_run_fails_even_with_save_marker(self):
        report = reduce_trace(io.StringIO("SAVES_OK\n"), 14400, 0)
        self.assertFalse(report["passed"])
        self.assertIn("runner", report["failures"])

    def test_missing_frame_rejected(self):
        with self.assertRaises(ValueError):
            self.monitor.step(1, -1, -1, 0, (sample(0, 1), sample(1, 1)))

    def test_detach_reports_automatic_and_manual_recovery_separately(self):
        monitor = Monitor(14400, detach=True)
        monitor.n = 7200
        for age in range(810):
            t = monitor.n
            pair = [sample(i, t) for i in range(2)]
            if age < 640:
                pair = [p._replace(timer=0, valid=0, hp=0, enabled=0) for p in pair]
            if 330 <= age < 630:
                pair[1] = pair[1]._replace(magic=0)
            monitor.step(t, -1, -1, 10, pair)
        report = monitor.finish()
        self.assertIn("cable.automatic", report["failures"])
        self.assertEqual(report["cable"]["after_guest_reentry"], 640)
        self.assertNotIn("unexpected_disconnect", report["failures"])
