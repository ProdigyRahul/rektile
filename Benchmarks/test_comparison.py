"""Offline regression tests for the Mac comparison protocol."""
import copy
import csv
import json
import unittest
from pathlib import Path

from Comparison import changes, chart, report

BENCHMARKS = Path(__file__).resolve().parent.parent / "docs/benchmarks"


def synthetic():
    common = dict(cpuNs=500_000, rss=2**24, footprint=2**23, threads=4,
                  wakeups=0, pageins=0, read=0, written=0, missing=0)
    return dict(mode="split", windows=2, product="Rectangle", rounds=30,
                pressure=1, endPressure=1, thermal=0, endThermal=0, cpuIdle=0.8,
                startupNs=200_000_000, idle=[dict(common, ns=500_000_000) for _ in range(12)],
                trials=[dict(common, round=i // 2, index=i % 2, ns=151_000_000, ok=True,
                             matchNs=2_000_000, firstNs=1_000_000, lastNs=2_000_000,
                             events=4, error=i % 2) for i in range(60)])


class ComparisonTests(unittest.TestCase):
    def test_counts_units_and_failed_attempts(self):
        run = synthetic()
        run["trials"][0].update(ok=False, matchNs=0, error=80, ns=1_000_000_000)
        report.validate(run, "split", 2, "Rectangle")
        summary = report.describe([run])
        self.assertEqual(summary["p50_ms"], 2)
        self.assertEqual(summary["successes"], 59)
        self.assertEqual(summary["failed"], 1)
        self.assertEqual(summary["exact"], 29)
        self.assertEqual(summary["cpu_ms"], .5)
        self.assertEqual(summary["footprint_mib"], 8)
        self.assertEqual(summary["idle_cpu_pct"], .1)
        self.assertAlmostEqual(report.quantile([1, 2, 7, 10], .95), 9.55)

    def test_reject_invalid_inputs(self):
        edits = [
            lambda d: d.update(product="AeroSpace"),
            lambda d: d.update(cpuIdle=0.72),
            lambda d: d.update(endPressure=2),
            lambda d: d.update(thermal=2),
            lambda d: d["trials"].pop(),
            lambda d: d["trials"][10].update(index=1),
            lambda d: d["trials"][2].update(matchNs=0),
            lambda d: d["trials"][5].update(error=2),
            lambda d: d["trials"][5].update(error=float("nan")),
            lambda d: d["idle"][0].update(missing=1),
            lambda d: d["idle"].pop(),
        ]
        base = synthetic()
        for edit in edits:
            run = copy.deepcopy(base)
            edit(run)
            with self.assertRaises(ValueError):
                report.validate(run, "split", 2, "Rectangle")

    def test_complete_report(self):
        for version in ("three-way", "0.4.10", "0.4.11", "0.4.12", "aerospace-0.23", "0.5.0", "0.6.0", "0.7.0"):
            with self.subTest(version=version):
                self.verify_report(BENCHMARKS / version)

    def test_readme_chart_matches_the_published_summary(self):
        with (BENCHMARKS / "0.7.0/summary.csv").open(newline="") as file:
            rows = list(csv.DictReader(file))
        for theme in chart.THEMES:
            saved = BENCHMARKS.parent / f"previews/latency-{theme}.svg"
            self.assertEqual(saved.read_text(), chart.chart(rows, theme))

    def test_crossover(self):
        self.assertAlmostEqual(changes.percent(100, 75), -25)
        self.assertIsNone(changes.percent(0, 1))
        for version, earlier in (("0.4.10", "three-way"), ("0.4.11", "0.4.10"), ("0.4.12", "0.4.11")):
            with self.subTest(version=version):
                directory = BENCHMARKS / version
                sessions, deltas = changes.crossover(directory / "cross")
                self.assertEqual([s["build"] for s in sessions],
                                 ["previous", "current", "current", "previous"] * 2)
                self.assertEqual(sum(s["attempts"] for s in sessions), 384)
                self.assertEqual(len(deltas), len(changes.METRICS))
                self.verify_tables(directory, {
                    "crossover": deltas, "crossover-sessions": sessions,
                    "historical": changes.historical(BENCHMARKS / earlier / "raw", directory / "raw"),
                })

    def test_snap_and_workspace_regression_checks(self):
        for version in ("0.4.10", "0.4.11", "0.4.12"):
            directory = BENCHMARKS / version
            for case, attempts in (("snap", 576), ("workspace", 448)):
                with self.subTest(version=version, case=case):
                    sessions, deltas = changes.crossover(directory / case, case)
                    self.assertEqual(len(sessions), 8)
                    self.assertEqual(sum(s["attempts"] for s in sessions), attempts)
                    self.assertEqual(len(deltas), len(changes.METRICS))
                    self.verify_tables(directory, {case + "-sessions": sessions, case: deltas})

    def test_exploratory_layout_checks(self):
        folder = BENCHMARKS / "0.4.10/passes"
        for stage in ("base", "p1", "p2b", "p3"):
            with self.subTest(stage=stage):
                run = json.loads((folder / (stage + ".json")).read_text())
                self.assertEqual(run["product"], "Rektile")
                self.assertEqual((run["mode"], run["windows"]), ("split", 12))
                self.assertEqual(run["rounds"], 24)
                self.assertEqual(len(run["trials"]), 48)
                self.assertTrue(all(r["ok"] and r["error"] <= 1 for r in run["trials"]))

    def verify_report(self, directory):
        results = report.report(report.load(directory / "raw"))
        products = report.tested(directory / "raw")
        size = {case: len(report.hosts(case, products)) for case in report.CASES}
        blocks = {2: 4, 3: 3, 4: 4, 5: 5}
        sessions, attempts, summaries, actions, pairs = 0, 0, 0, 0, 0
        for (case, _), rounds in report.plan(directory / "raw").items():
            n, steps = size[case], len(report.CASES[case])
            sessions += n * blocks[n]
            attempts += n * blocks[n] * steps * rounds
            summaries += n
            actions += n * steps
            pairs += 5 * n * (n - 1) // 2
        self.assertEqual([len(results[k]) for k in ("sessions", "summary", "actions", "pairs")],
                         [sessions, summaries, actions, pairs])
        if len(products) == 3:
            self.assertEqual((sessions, attempts), (43, 2428))
        for row in results["pairs"]:
            self.assertEqual(row["blocks"], blocks[size[row["case"]]])
            self.assertLessEqual(row["second_lower"], row["valid"])
        for case in report.CASES:
            for product in report.hosts(case, products):
                subset = [s for s in results["sessions"] if s["case"] == case and s["product"] == product]
                for window_count in {s["windows"] for s in subset}:
                    positions = [s["position"] for s in subset if s["windows"] == window_count]
                    self.assertEqual(sorted(positions), sorted([*range(1, size[case] + 1)] * (blocks[size[case]] // size[case])))
        self.assertEqual(sum(row["attempts"] for row in results["summary"]), attempts)
        self.assertEqual(sum(row["attempts"] for row in results["actions"]), attempts)
        for row in results["summary"]:
            self.assertEqual(row["attempts"], row["successes"] + row["failed"])
            self.assertLessEqual(row["p50_ms"], row["p95_ms"])
            self.assertLessEqual(row["p95_ms"], row["p99_ms"])
        self.verify_tables(directory, results)
        self.assertEqual((directory / "details.md").read_text(), report.markdown(results))
        packages = json.loads((directory / "packages.json").read_text())
        # Both versions of Spaceman are built from source here, without a shipped package.
        self.assertEqual(set(packages), {p for p in products if "Spaceman" not in p})
        for item in packages.values():
            self.assertIn("arm64", item["main_architectures"])
            self.assertGreater(item["bundle_bytes"], item["main_bytes"])

    def verify_tables(self, directory, results):
        for table, rows in results.items():
            with (directory / (table + ".csv")).open(newline="") as file:
                saved = list(csv.DictReader(file))
            self.assertEqual(len(saved), len(rows))
            for parsed, calculated in zip(saved, rows):
                self.assertEqual(parsed.keys(), calculated.keys())
                for key, value in calculated.items():
                    if isinstance(value, float):
                        self.assertAlmostEqual(float(parsed[key]), value, delta=0.000001)
                    else:
                        self.assertEqual(parsed[key], "" if value is None else str(value))
