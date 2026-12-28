"""Validate the workspace timing protocol with synthetic data only."""
import copy
import json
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
    def test_published_workspace_timings(self):
        path = navigation.ROOT / "docs" / "benchmarks" / "0.4.6" / "workspaces.json"
        data = json.loads(path.read_text())
        rows = navigation.summary(data)
        self.assertEqual(len(data["trials"]), 40)
        for build in ["control", "candidate"]:
            self.assertEqual(rows[-1][build]["count"], 1400)
            self.assertEqual(rows[1][build]["count"], 600)

    def test_total_counts_and_units(self):
        rows = {row["action"]: row for row in navigation.summary(sample())}
        self.assertEqual(rows["all"]["candidate"]["count"], 140)
        self.assertEqual(rows["follow"]["control"]["count"], 60)
        self.assertEqual(rows["switch"]["candidate"]["p95_ms"], 1)
        self.assertEqual(rows["send"]["control"]["median_ms"], 1)
        self.assertEqual(rows["follow"]["paired"]["interval_ms"], [0, 0])

    def test_pairing_survives_reversed_order(self):
        data = sample()
        for trial in data["trials"]:
            if trial["build"] == "candidate":
                trial["ns"]["send"] = [500_000] * 10
        paired = navigation.paired_summary(data["trials"], "send")
        self.assertEqual(paired["faster_pairs"], 2)
        self.assertEqual(paired["median_delta_ms"], -0.5)
        self.assertEqual(paired["interval_ms"], [-0.5, -0.5])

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
