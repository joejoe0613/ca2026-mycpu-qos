"""Directed tests for the DMA-only model. Run from the repository root."""
import unittest
from collections import Counter
from itertools import product

from dma_model import stream, measure


class Timing(unittest.TestCase):
    def test_payload_cycles(self):
        for h, w, b in product((0, 1, 2, 4, 15), (0, 1), (1, 2, 4, 8, 16)):
            cost = h + b * (1 + w)
            r, wr = list(stream(2*cost, h, w, b, words=b))
            self.assertEqual((r.start, r.end, wr.start, wr.end), (0, cost, cost, 2*cost))
            self.assertEqual(list(r.payload(h, w)), [h+k*(1+w) for k in range(1, b+1)])
            self.assertEqual(list(wr.payload(h, w)), [cost]+[cost+h+k for k in range(1, b)])

    def test_gap_and_tail(self):
        fs = list(stream(26, 0, 0, 4, gap=3, words=10))
        self.assertEqual([f.start for f in fs], [0, 4, 8, 13, 17, 21])
        self.assertEqual([f.beats for f in fs], [4, 4, 2]*2)
        self.assertEqual([f.offset for f in fs], [0, 4, 8]*2)

    def test_copy_restart(self):
        fs = list(stream(32769, 0, 0))
        self.assertEqual((fs[-2].direction, fs[-2].offset), ("W", 16368))
        self.assertEqual((fs[-1].direction, fs[-1].offset), ("R", 0))

    def test_guard_wait(self):
        fs = list(stream(17, 2, 0, window=(16, 8, 6, 2), start=12))
        self.assertEqual([f.start for f in fs], [16])

    def test_primary(self):
        fs = list(stream(4096, 2, 0, window=(4096, 2048, 6, 0)))
        self.assertEqual(Counter(f.beats for f in fs), {4: 342, 8: 1, 16: 113})
        self.assertEqual(fs[-1].end, 4096)
        self.assertEqual(sum(f.end-f.start for f in fs), 4096)

    def test_saturation(self):
        for h, b in product((0, 1, 2, 4), (1, 2, 4, 8, 16, None)):
            size = b or 16
            cycles = 2*(16//size)*(h+size)
            self.assertEqual(measure(cycles, h, 0, b), (16, 16))


if __name__ == "__main__":
    unittest.main()
