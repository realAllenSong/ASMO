#!/usr/bin/env python3
"""stability.py must be able to fail: each kind of trouble, one at a time, is told from a run that is fine."""
import copy, unittest

from stability import GROWTH, SLOWEST_S, growth, verdict

FINE = {"stuck": "", "crashes": [], "rounds": 4, "missed": [], "changed": [], "growth": {k: 0 for k in GROWTH},
        "times": {"a line written is saved": [2.9, 3.0, 2.9, 3.1], "a note opens": [0.1, 0.4, 0.1, 0.1, 0.2, 0.1]}}


class Verdict(unittest.TestCase):
    def says(self, words, **trouble):
        bad = verdict({**copy.deepcopy(FINE), **trouble})
        self.assertEqual(len(bad), 1, bad); self.assertIn(words, bad[0])

    def test_fine(self): self.assertEqual(verdict(FINE), [])
    def test_hang(self): self.says("stopped answering", stuck="paperday:2026-12-27")
    def test_crash(self): self.says("crashed", crashes=["ASMO-2026-12-27.ips"])
    def test_nothing_ran(self): self.says("only 0 rounds", rounds=0)
    def test_not_measured(self): self.says("weren't measured", growth={})
    def test_no_effect(self): self.says("didn't happen", missed=["a line written is saved (round 2)"])
    def test_different_result(self): self.says("not the same", changed=["the days after it was killed"])
    def test_slow(self): self.says("took", times={"a note opens": [0.1, SLOWEST_S + 1, 0.1]})
    def test_slower_and_slower(self): self.says("got slower", times={"a note opens": [0.2, 0.2, 0.3, 0.5, 0.8, 1.0]})
    def test_one_slow_moment_is_not_slower(self): self.assertEqual(verdict({**FINE, "times": {"x": [0.1, 0.1, 0.1, 0.1, 0.1, 2.0]}}), [])
    def test_growth(self):
        for kind, most in GROWTH.items():
            self.says(f"{kind} grew", growth={**FINE["growth"], kind: most + 1})

    def test_growth_is_measured(self):
        leak = growth([{"memory_mb": 150 + 30 * n} for n in range(6)])
        self.assertGreater(leak["memory_mb"], 90)
        self.assertEqual(growth([{"memory_mb": n} for n in (150, 155, 400, 152, 390, 151)])["memory_mb"], 1)
        self.assertEqual(growth([{"memory_mb": 1}]), {})


if __name__ == "__main__": unittest.main()
