"""Offline protocol checks. Only use synthetic measurements and committed reports."""
import json
import tempfile
import unittest
from pathlib import Path

import report


class ProtocolTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = Path(__file__).resolve().parent.parent / "docs" / "benchmarks"
        cls.control = cls.folder / "raw" / "0.4.0.json"

    def test_percentile_interpolation(self):
        self.assertAlmostEqual(report.percentile([7, 1, 4, 2], 0.5), 3)
        self.assertAlmostEqual(report.percentile([0, 10], 0.95), 9.5)

    def test_raw_pairs_and_counts(self):
        files = list(self.folder.glob("raw/0.4.*.json")) + list(self.folder.glob("repeat*/*.json"))
        current = self.folder / "0.4.6"
        repeats = list(current.glob("repeats/*.json"))
        self.assertEqual(len(repeats), 4)
        files.extend([current / "0.4.6.json", *repeats])
        self.assertGreaterEqual(len(files), 11)
        for path in files:
            with self.subTest(path=path.name):
                data = report.verify(path)
                figures = report.summary(data)
                self.assertEqual(len(figures), 4)
                self.assertEqual(figures[0]["successes"] + figures[0]["failures"], (len(data["trials"]) - 2) // 2)
                self.assertEqual(figures[2]["successes"] + figures[2]["failures"], (len(data["trials"]) - 2) // 2)
                for figure in figures:
                    self.assertLessEqual(figure["p50_ms"], figure["p95_ms"])
                    self.assertLessEqual(figure["p95_ms"], figure["p99_ms"])
                    self.assertGreater(figure["idle_footprint"], 0)

    def test_damaged_samples_are_rejected(self):
        source = self.control.read_text()
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "sample.json"
            for alteration in ["skipped", "geometry", "unpaired", "pressure", "unfinished"]:
                trial = json.loads(source)
                if alteration == "skipped":
                    trial["trials"].pop()
                elif alteration == "geometry":
                    trial["trials"][-1]["actual"][0] += 500
                elif alteration == "unpaired":
                    trial["trials"][-1]["app"] = trial["trials"][-2]["app"]
                elif alteration == "pressure":
                    trial["pressure"] = 2
                else:
                    trial["finished"] = False
                path.write_text(json.dumps(trial))
                with self.subTest(change=alteration), self.assertRaises(ValueError):
                    report.verify(path)


if __name__ == "__main__":
    unittest.main()
