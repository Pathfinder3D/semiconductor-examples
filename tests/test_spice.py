# SPDX-License-Identifier: Apache-2.0
"""Compare the analog decks against first-order closed-form solutions."""

import math
from pathlib import Path
import re
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[1]


def measure(deck: str) -> dict[str, float]:
    result = subprocess.run(
        ["ngspice", "-b", str(ROOT / deck)],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=30,
    )
    values = re.findall(r"^\s*(v_\w+)\s*=\s*([-+.\deE]+)", result.stdout, re.MULTILINE)
    if result.returncode or not values:
        raise AssertionError(result.stdout)
    return {name: float(value) for name, value in values}


class AnalogExamples(unittest.TestCase):
    def test_divider(self):
        self.assertAlmostEqual(measure("voltage-divider/divider.cir")["v_mid"], 0.9, places=5)

    def test_filter(self):
        values = measure("rc-filter/filter.cir")
        # R * C = 2 ns. The input stays high for four time constants.
        peak = 1.8 * (1 - math.exp(-4))
        self.assertAlmostEqual(values["v_after_tau"], 1.8 * (1 - math.exp(-1)), delta=0.002)
        self.assertAlmostEqual(values["v_before_fall"], peak, delta=0.002)
        self.assertAlmostEqual(values["v_decay"], peak * math.exp(-1), delta=0.002)


if __name__ == "__main__":
    unittest.main(verbosity=2)
