"""Validate the workspace timing protocol with synthetic data only."""
import copy
import unittest

import navigation


def sample():
    return {
        "control": navigation.BASE,
        "trials": [
            {
                "build": build,
                "pair": index // 2,
                "idle": 0.80,
                "pressure": 1,
                "ns": {key: [1_000_000] * n for key, n in navigation.COUNTS.items()},
            }
            for index, build in enumerate(["control", "candidate", "candidate", "control"])
        ],
    }


class NavigationTimingTests(unittest.TestCase):
    def test_total_counts_and_units(self):
        rows = {row["action"]: row for row in navigation.summary(sample())}
        self.assertEqual(rows["all"]["candidate"]["count"], 140)
        self.assertEqual(rows["follow"]["control"]["count"], 60)
        self.assertEqual(rows["switch"]["candidate"]["p95_ms"], 1)
        self.assertEqual(rows["send"]["control"]["median_ms"], 1)

    def test_reject_bad_run_or_sample(self):
        good = sample()
        for edit in [
            lambda t: t.pop(),
            lambda t: t[0].update(build="candidate"),
            lambda t: t[2].update(idle=0.74),
            lambda t: t[3].update(pressure=2),
            lambda t: t[2].update(pair=3),
            lambda t: t[1]["ns"]["follow"].pop(),
            lambda t: t[0]["ns"]["back"].__setitem__(1, 0),
        ]:
            modified = copy.deepcopy(good)
            edit(modified["trials"])
            with self.assertRaises(ValueError):
                navigation.summary(modified)
