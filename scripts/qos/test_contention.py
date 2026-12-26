"""Directed checks for synthetic contention, independent of Task 3 traces."""
import unittest

from contention import Access, simulate
from dma_model import stream


class SharedPort(unittest.TestCase):
    def test_cpu_response_relative(self):
        cpu, _ = simulate("v1", 40, [1, 7])
        self.assertEqual(cpu, [Access(1, 18, 21, True), Access(28, 39, 42, True)])

    def test_first_valid_classifies_window(self):
        cpu, _ = simulate("v1", 30, [7], length=8)
        self.assertEqual(cpu[0], Access(7, 18, 21, True))

    def test_round_robin(self):
        cpu, dma = simulate("v0", 42, [0]*20)
        self.assertEqual([a.grant for a in cpu], [0, 21])
        self.assertEqual([d.start for d in dma], [3, 24])

    def test_cpu_priority_and_fairness(self):
        for config in ("v1", "v2-4", "v2q-4", "v3"):
            with self.subTest(config=config):
                self.assertFalse(simulate(config, 30, [0]*20)[1])
                self.assertEqual(simulate(config, 30, [0]*20, length=0)[1][0].start, 24)
                self.assertEqual(simulate(config, 40, [0]*20, length=0,
                                          launch=6)[1][0].start, 30)

    def test_strict_quota_tail(self):
        for config, expected in (("v2q-4", [4, 4]), ("v3", [4, 4, 2])):
            dma = simulate(config, 256, [], quota=10)[1]
            self.assertEqual([d.beats for d in dma], expected)

    def test_directions_and_reload(self):
        for config in ("v2q-4", "v3"):
            dma = simulate(config, 257, [], period=256, length=128, quota=16)[1]
            self.assertEqual([(d.direction, d.start) for d in dma],
                             [("R", 6*i) for i in range(4)] +
                             [("W", 6*i) for i in range(4, 8)] + [("R", 256)])

    def test_charge_to_address_period(self):
        dma = simulate("v2q-4", 300, [], period=256, length=128, launch=255, quota=4)[1]
        self.assertEqual([d.start for d in dma], [255, 261])

    def test_guard_and_wait(self):
        dma = simulate("v3", 257, [], period=256, length=128, guard=2, launch=250)[1]
        self.assertEqual([(d.start, d.beats) for d in dma], [(250, 2), (256, 4)])

    def test_dma_only_regression(self):
        for mode, fixed in (("v2-4", 4), ("v3", None)):
            for w in (0, 1):
                dma = simulate(mode, 9000, [], w=w, gap=16)[1]
                self.assertEqual(dma, list(stream(9000, 2, w, fixed, (4096, 2048, 6, 0), 16)))

    def test_prevent_unsupported_predictions(self):
        for mode in ("v2s", "v2-4"):
            with self.assertRaises(ValueError):
                simulate(mode, 100, [], quota=8)


if __name__ == "__main__":
    unittest.main()
