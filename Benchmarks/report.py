#!/usr/bin/env python3
"""Validate and summarize paired, title-free AppKit benchmark reports."""

import argparse
import collections
import csv
import json
import math
import random
import statistics
import sys
from pathlib import Path

MIB = 1024 * 1024
MEAN = statistics.fmean
MEDIAN = statistics.median
PRODUCTS = ("Rektile", "Raycast")


def percentile(values, q):
    """Linear interpolation at q*(N-1), equivalent to R type 7."""
    ordered = sorted(values)
    if not ordered:
        return math.nan
    pos = (len(ordered) - 1) * q
    before = math.floor(pos)
    return ordered[before] + (ordered[math.ceil(pos)] - ordered[before]) * (pos - before)


def successful(data, product, name=None):
    return [row for row in data["trials"]
            if row["round"] >= 0 and row["app"] == product
            and (name is None or row["name"] == name)
            and row["status"] == "ok"]


def samples(data, product, name=None, key="matchedNs"):
    return [row[key] / 1e6 for row in successful(data, product, name)]


def usage(data, product, idle, scope, phase=None):
    rows = data["idle"] if idle else data["trials"]
    filtered = [row["usage"] for row in rows if row["app"] == product
                and (idle or row["round"] >= 0)
                and (phase is None or row["phase"] == phase)]
    if not filtered:
        raise ValueError(f"No data for {product} {scope}")
    stats = [r[scope] for r in filtered]
    duration = sum(r["durationNs"] for r in filtered)
    total_cpu = sum(r["cpuUserNs"] + r["cpuKernelNs"] for r in stats)
    if any(r["unavailable"] or r["cpuUserNs"] < 0 or r["cpuKernelNs"] < 0 or not r["processes"] for r in stats):
        raise ValueError(f"Unavailable or reset resource counters for {product} {scope}")
    return {
        "processes": MEDIAN(r["processes"] for r in stats),
        "threads": MEDIAN(r["threads"] for r in stats),
        "cpu_pct": total_cpu * 100 / duration,
        "cpu_ms": total_cpu / len(stats) / 1e6,
        "user_ms": MEAN(r["cpuUserNs"] / 1e6 for r in stats),
        "kernel_ms": MEAN(r["cpuKernelNs"] / 1e6 for r in stats),
        "wakeups_s": sum(r["wakeups"] for r in stats) / (duration / 1e9),
        "pageins": sum(r["pageins"] for r in stats),
        "footprint": MEDIAN(r["footprintBytes"] / MIB for r in stats),
        "peak": max(r["footprintBytes"] / MIB for r in stats),
        "rss": MEDIAN(r["residentBytes"] / MIB for r in stats),
        "peak_rss": max(r["residentBytes"] / MIB for r in stats),
        "disk_read": sum(r["readBytes"] for r in stats),
        "disk_write": sum(r["writtenBytes"] for r in stats),
        "instructions": MEAN(r["instructions"] / 1e6 for r in stats),
        "cycles": MEAN(r["cycles"] / 1e6 for r in stats),
        "power_mw": sum(r["energyNj"] for r in stats) * 1e3 / duration,
        "interval_ms": duration / len(stats) / 1e6,
        "elapsed_s": duration / 1e9,
    }


def paired_deltas(data):
    pairs = collections.defaultdict(dict)
    for row in data["trials"]:
        if row["round"] >= 0 and row["status"] == "ok":
            pairs[row["round"], row["name"]][row["app"]] = row["matchedNs"] / 1e6
    blocks = collections.defaultdict(list)
    for (num, _), pair in pairs.items():
        if all(p in pair for p in PRODUCTS):
            blocks[num].append(pair["Rektile"] - pair["Raycast"])
    return list(blocks.values())


def bootstrap(data, iterations=4000):
    """Resample complete rounds to retain within-round serial correlation."""
    rng = random.Random(42004)
    blocks = paired_deltas(data)
    if len(blocks) < 2:
        return None
    diffs = [n for block in blocks for n in block]
    estimates = []
    for _ in range(iterations):
        selected = rng.choices(blocks, k=len(blocks))
        estimates.append(MEDIAN(x for block in selected for x in block))
    return MEDIAN(diffs), percentile(estimates, 0.025), percentile(estimates, 0.975), len(diffs)


def verify(path):
    data = json.loads(path.read_text())
    if data["schema"] != 1 or not data["finished"]:
        raise ValueError(f"Incomplete measurement in {path}")
    if any(app not in data["versions"] for app in PRODUCTS):
        raise ValueError(f"Paired reports require both apps in {path}")
    if data["pressure"] != 1 or data["thermal"] > 1 or data["hostIdleFraction"] < 0.75:
        raise ValueError(f"Load gate failed in {path}")
    if any(row["pressure"] != 1 for row in data["idle"]):
        raise ValueError(f"Memory pressure changed while idle in {path}")
    cases = collections.defaultdict(list)
    rounds = collections.Counter()
    for row in data["trials"]:
        if row["round"] < 0:
            continue
        pair = row["round"], row["name"]
        cases[pair].append(row)
        rounds[row["round"]] += 1
        if len(row["expected"]) != 4 or len(row["actual"]) != 4:
            raise ValueError(f"Unexpected frame format in {path}, {pair}")
        error = max(abs(a - b) for a, b in zip(row["expected"], row["actual"]))
        if error != row["maxPointError"] or not math.isfinite(error):
            raise ValueError(f"Inconsistent geometry data in {path}, {pair}")
        if row["status"] == "ok":
            if not 0 < row["firstChangeNs"] <= row["matchedNs"] <= row["usage"]["durationNs"]:
                raise ValueError(f"Invalid timing in {path}, {pair}")
            if row["maxPointError"] > 1:
                raise ValueError(f"Geometry exceeds tolerance in {path}, {pair}")
    if set(rounds) != set(range(len(rounds))) or any(count != 24 for count in rounds.values()):
        raise ValueError(f"Incomplete or nonconsecutive trial rounds in {path}")
    first = collections.defaultdict(collections.Counter)
    for (_, name), values in cases.items():
        if len(values) != 2 or {v["app"] for v in values} != set(PRODUCTS):
            raise ValueError(f"Unpaired observations in {path}, see raw failure records")
        if values[0]["expected"] != values[1]["expected"]:
            raise ValueError(f"Different targets in {path}")
        first[name][values[0]["app"]] += 1
    if len(first) != 12 or any(abs(c["Raycast"] - c["Rektile"]) > 1 for c in first.values()):
        raise ValueError(f"Missing scenarios or unbalanced ordering in {path}")
    return data


def latencies(data, product):
    results = samples(data, product)
    rows = [r for r in data["trials"] if r["round"] >= 0 and r["app"] == product]
    errors = [r["maxPointError"] for r in rows]
    return {
        "successes": len(results), "failures": len(rows) - len(results),
        "exact": sum(err == 0 for err in errors), "max_error": max(errors),
        "first_ms": MEDIAN(samples(data, product, key="firstChangeNs")),
        "p50_ms": MEDIAN(results), "p95_ms": percentile(results, .95),
        "p99_ms": percentile(results, .99), "min_ms": min(results),
        "max_ms": max(results), "mean_ms": MEAN(results),
        "stdev_ms": statistics.pstdev(results),
        "last_ms": MEDIAN(samples(data, product, key="lastChangeNs")),
    }


def summary(data):
    out = []
    for app in PRODUCTS:
        for scope in ("main", "tree"):
            row = {"release": data["versions"]["Rektile"], "app": app,
                   "version": data["versions"][app], "scope": scope}
            row.update(latencies(data, app))
            for name, idle in (("idle", True), ("busy", False)):
                row.update({f"{name}_{k}": v for k, v in usage(data, app, idle, scope).items()})
            row["idle_adjusted_cpu_ms"] = row["busy_cpu_ms"] - row["idle_cpu_pct"] * row["busy_interval_ms"] / 100
            for phase in ("before", "after"):
                row[f"{phase}_footprint"] = usage(data, app, True, scope, phase)["footprint"]
            out.append(row)
    return out


def rounded(row):
    return {k: round(v, 6) if isinstance(v, float) else v for k, v in row.items()}


def write_csv(path, rows):
    with path.open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rounded(row) for row in rows)



def microbenchmarks(paths):
    """Keep engine timings and UI work distinct from the end-to-end experiment."""
    results = []
    for path in paths:
        version = path.stem
        engine = path.with_name("blood-" + version + ".txt")
        if engine.is_file():
            for line in engine.read_text().splitlines():
                if not line.startswith("rektile.bench_"):
                    continue
                case, p50, p95, peak, unit = line.split()
                results.append({"release": version, "source": engine.name, "boundary": "Blood only",
                                "case": case.removeprefix("rektile.bench_"), "median_ns": float(p50),
                                "p95_ns": float(p95), "checksum": ""})
        controls = path.with_name("interaction-" + version + ".json")
        if controls.is_file():
            for result in json.loads(controls.read_text()):
                values = result["nanoseconds"]
                results.append({"release": version, "source": controls.name, "boundary": "Swift release",
                                "case": result["case"], "median_ns": MEDIAN(values),
                                "p95_ns": percentile(values, .95), "checksum": result["checksum"]})
    return results

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("measurements", nargs="+", type=Path)
    parser.add_argument("--out", type=Path)
    options = parser.parse_args()
    totals = []
    detail = []
    for path in options.measurements:
        data = verify(path)
        version = data["versions"]["Rektile"]
        results = summary(data)
        for result in results:
            result["source"] = path.name
            result["gate_idle"] = data["hostIdleFraction"]
            result["startup_ms"] = data["launchToReadyNs"] / 1e6 if result["app"] == "Rektile" else None
        totals.extend(results)
        for row in results:
            print(f"{version} {row['app']:7} {row['scope']:4} · {row['successes']} ok, "
                  f"{row['failures']} failed, p50 {row['p50_ms']:.2f} ms, p95 {row['p95_ms']:.2f} ms, "
                  f"idle {row['idle_cpu_pct']:.3f}% CPU, {row['idle_footprint']:.1f} MiB, "
                  f"active interval {row['busy_cpu_ms']:.2f} ms CPU")
        ci = bootstrap(data)
        if ci:
            print(f"Median paired difference {ci[0]:+.3f} ms, round-bootstrap interval [{ci[1]:+.3f}, {ci[2]:+.3f}], n={ci[3]}")
        names = dict.fromkeys(r["name"] for r in data["trials"] if r["round"] >= 0)
        for name in names:
            for product in PRODUCTS:
                timings = samples(data, product, name)
                rows = [r for r in data["trials"] if r["round"] >= 0 and r["app"] == product and r["name"] == name]
                detail.append({"source": path.name, "release": version, "app": product, "name": name,
                               "successes": len(timings), "failures": len(rows)-len(timings),
                               "exact": sum(t["maxPointError"] == 0 for t in rows),
                               "max_error": max(t["maxPointError"] for t in rows),
                               "p50_ms": percentile(timings, .50), "p95_ms": percentile(timings, .95),
                               "p99_ms": percentile(timings, .99)})
    if options.out:
        options.out.mkdir(parents=True, exist_ok=True)
        write_csv(options.out / "summary.csv", totals)
        write_csv(options.out / "placements.csv", detail)
        supplemental = microbenchmarks(options.measurements)
        if supplemental:
            write_csv(options.out / "microbenchmarks.csv", supplemental)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError) as error:
        print(error, file=sys.stderr)
        raise SystemExit(1)
