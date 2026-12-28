#!/usr/bin/env python3
"""Check alternating control runs and compare two complete three-way data sets."""
import argparse
import csv
import json
from pathlib import Path

if __package__:
    from . import report
else:
    import report

METRICS = ("p50_ms", "p95_ms", "p99_ms", "cpu_ms", "footprint_mib", "rss_mib", "mean_events",
           "idle_footprint_mib", "startup_ms")
ROLES = ("previous", "current")


def crossover(directory, case="split"):
    count = {"split": 12, "snap": 1, "workspace": 2}[case]
    files = set(directory.glob("*.json"))
    by_build = {role: [] for role in ROLES}
    sessions = []
    for pair in range(4):
        order = ROLES if pair % 2 == 0 else ROLES[::-1]
        for position, role in enumerate(order, 1):
            file = directory / f"{pair}-{role}.json"
            report.check(file in files, f"Missing {file.name}")
            files.remove(file)
            run = json.loads(file.read_text())
            report.validate(run, case, count, "Rektile")
            by_build[role].append(run)
            sessions.append(dict(pair=pair, position=position, build=role, **report.describe([run])))
    report.check(not files, "Unexpected crossover sessions")
    report.check(len({(*r["area"], r["scale"]) for runs in by_build.values() for r in runs}) == 1,
                 "Display geometry changed during crossover")
    pooled = {role: report.describe(data) for role, data in by_build.items()}
    metrics = []
    for key in METRICS:
        previous, current = (pooled[role][key] for role in ROLES)
        pairs = [{s["build"]: s[key] for s in sessions if s["pair"] == i} for i in range(4)]
        metrics.append(dict(metric=key, previous=previous, current=current,
                            percent_change=percent(previous, current),
                            pairs_lower=sum(p["current"] < p["previous"] for p in pairs)))
    return sessions, metrics


def percent(old, new):
    if not old or new is None:
        return None
    return (new - old) / old * 100


def historical(previous, current):
    def index(directory):
        runs = report.load(directory)
        return {(s["case"], s["windows"], s["product"]): s for s in report.report(runs)["summary"]}
    old, new = index(previous), index(current)
    report.check(old.keys() == new.keys(), "Unmatched scenario")
    results = []
    for key, latest in new.items():
        for metric in METRICS:
            before, after = old[key][metric], latest[metric]
            results.append(dict(case=key[0], windows=key[1], product=key[2], metric=metric, previous=before,
                                current=after, percent_change=percent(before, after)))
    return results


def save(path, rows):
    with path.open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows({k: round(v, 6) if isinstance(v, float) else v for k, v in r.items()} for r in rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("control", type=Path, help="Folder of previous/current 12-window sessions")
    parser.add_argument("--case", choices=["split", "snap", "workspace"], default="split")
    parser.add_argument("--earlier", type=Path)
    parser.add_argument("--current", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    sessions, results = crossover(args.control, args.case)
    for result in results:
        print(result["metric"], round(result["previous"], 3), "->", round(result["current"], 3),
              "lower in", result["pairs_lower"], "of 4 pairs")
    if args.out:
        args.out.mkdir(parents=True, exist_ok=True)
        stem = "crossover" if args.case == "split" else args.case
        save(args.out / f"{stem}-sessions.csv", sessions)
        save(args.out / f"{stem}.csv", results)
        if args.earlier and args.current:
            save(args.out / "historical.csv", historical(args.earlier, args.current))
