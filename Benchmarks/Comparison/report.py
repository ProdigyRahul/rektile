#!/usr/bin/env python3
"""Validate completed sessions and summarize actual, settled fixture geometry."""
import argparse
from collections import defaultdict
import csv
import json
from itertools import combinations
import math
from pathlib import Path
from statistics import fmean, median, pstdev

CASES = {
    "split": ["rows", "columns"],
    "apps": ["rows", "columns"],
    "snap": ["left-half", "right-half", "top-half", "bottom-half", "top-left", "bottom-right",
             "top-right", "bottom-left", "first-third", "center-third", "last-third", "maximize"],
    "workspace": ["send", "switch", "follow-home", "follow-away", "back-home", "back-away", "follow-return"],
}
PRODUCTS = ("AeroSpace", "Rectangle", "Spaceman", "Spaceman Blood", "Rektile")
MISSING = {"snap": ("AeroSpace", "Spaceman", "Spaceman Blood"), "workspace": ("Rectangle",)}
# Separate from the runner to catch missing test cases and changed plans.
PLAN = {("split", 2): 30, ("split", 6): 24, ("split", 12): 24, ("snap", 1): 6, ("workspace", 2): 8,
        ("apps", 6): 24}
MIB = 1024 ** 2


def hosts(case, products=PRODUCTS):
    return tuple(p for p in products if p not in MISSING.get(case, ()))


def tested(folder):
    """Earlier reports compare three or four products."""
    return tuple(p for p in PRODUCTS if "Spaceman" not in p or any(folder.glob(f"*-{p}.json")))


def plan(folder):
    """Reports before 0.6.0 have no case with several apps."""
    return {key: rounds for key, rounds in PLAN.items() if key[0] != "apps" or any(folder.glob("*-apps-*.json"))}


def quantile(values, fraction):
    ordered = sorted(values)
    if not ordered:
        return None
    pos = (len(ordered) - 1) * fraction
    i = math.floor(pos)
    return ordered[i] + (ordered[math.ceil(pos)] - ordered[i]) * (pos - i)


def check(condition, name):
    if not condition:
        raise ValueError(name)


def validate(d, case, count, app):
    check((case, count) in PLAN and app in hosts(case), "Unsupported comparison")
    check((d["mode"], d["windows"], d["product"]) == (case, count, app), "Mislabeled host")
    rounds = PLAN[case, count]
    check(d["rounds"] == rounds, "Round count changed")
    check(0.75 <= d["cpuIdle"] <= 1 and d["pressure"] == d["endPressure"] == 1, "Load gate failed")
    check(0 <= d["thermal"] <= 1 and 0 <= d["endThermal"] <= 1, "Thermal pressure")
    check(d["startupNs"] > 0 and len(d["idle"]) == 12, "Incomplete readiness or idle interval")
    check(all(i["ns"] >= 490_000_000 for i in d["idle"]), "Short idle interval")
    for row in d["idle"] + d["trials"]:
        check(row["missing"] == 0, "Missing usage")
        for key in ["ns", "footprint", "rss", "threads"]:
            check(type(row[key]) is int and row[key] > 0, "Missing process counter")
        for key in ["cpuNs", "read", "written", "pageins", "wakeups"]:
            check(type(row[key]) is int and row[key] >= 0, "Invalid process counter")
    steps = len(CASES[case])
    check(len(d["trials"]) == steps * rounds, "Incomplete trials")
    for seq, row in enumerate(d["trials"]):
        check((row["round"], row["index"]) == divmod(seq, steps), "Trial missing or out of order")
        check(150_000_000 <= row["ns"] <= 2_000_000_000, "Invalid observation duration")
        check(type(row["ok"]) is bool and math.isfinite(row["error"]) and row["error"] >= 0, "Invalid outcome")
        if row["ok"]:
            check(0 < row["matchNs"] <= row["ns"] and row["error"] <= 1, "Invalid geometry success")
            check(0 < row["firstNs"] <= row["lastNs"] <= row["ns"] and row["events"] > 0, "Missing frame event")


def load(folder, blocks=3):
    check(blocks > 0, "Need at least one block")
    received = set(folder.glob("*.json"))
    runs = []
    everyone = tested(folder)
    for (case, count) in plan(folder):
        products = hosts(case, everyone)
        # Every product runs equally often in every position.
        for block in range(math.ceil(blocks / len(products)) * len(products)):
            start = block % len(products)
            for order, app in enumerate(products[start:] + products[:start]):
                path = folder / f"{block}-{case}-{count}-{app}.json"
                check(path in received, f"Missing session {path.name}")
                received.remove(path)
                d = json.loads(path.read_text())
                validate(d, case, count, app)
                d.update(block=block, order=order, file=path.name)
                runs.append(d)
    check(not received, "Unexpected sessions")
    check(len({(*d["area"], d["scale"]) for d in runs}) == 1, "Display geometry changed")
    return runs


def timings(rows):
    good = [r for r in rows if r["ok"]]
    latency = [r["matchNs"] / 1e6 for r in good]
    return dict(attempts=len(rows), successes=len(good), failed=len(rows)-len(good),
                exact=sum(r["error"] == 0 for r in good),
                p50_ms=quantile(latency, .5), p95_ms=quantile(latency, .95), p99_ms=quantile(latency, .99),
                mean_ms=fmean(latency) if good else None, stdev_ms=pstdev(latency) if good else None,
                fastest_ms=min(latency, default=None), slowest_ms=max(latency, default=None),
                first_ms=quantile([r["firstNs"] / 1e6 for r in good], .5),
                last_event_ms=quantile([r["lastNs"] / 1e6 for r in good], .5),
                mean_events=fmean(r["events"] for r in rows),
                cpu_ms=fmean(r["cpuNs"] for r in rows) / 1e6,
                interval_ms=fmean(r["ns"] for r in rows) / 1e6,
                footprint_mib=median(r["footprint"] for r in rows) / MIB,
                peak_sampled_footprint_mib=max(r["footprint"] for r in rows) / MIB,
                rss_mib=median(r["rss"] for r in rows) / MIB,
                peak_sampled_rss_mib=max(r["rss"] for r in rows) / MIB,
                threads=median(r["threads"] for r in rows),
                wakeups_per_action=fmean(r["wakeups"] for r in rows),
                read_bytes_per_action=fmean(r["read"] for r in rows),
                written_bytes_per_action=fmean(r["written"] for r in rows),
                pageins_per_action=fmean(r["pageins"] for r in rows))


def describe(group):
    d = group[0]
    idle = [s for run in group for s in run["idle"]]
    ns = sum(r["ns"] for r in idle)
    p50 = [timings(run["trials"])["p50_ms"] for run in group]
    valid = [x for x in p50 if x is not None]
    return dict(case=d["mode"], windows=d["windows"], product=d["product"], runs=len(group),
                **timings([r for run in group for r in run["trials"]]),
                session_min_p50_ms=min(valid, default=None), session_max_p50_ms=max(valid, default=None),
                startup_ms=median(run["startupNs"] for run in group) / 1e6,
                idle_seconds=ns / 1e9, idle_cpu_pct=100 * sum(r["cpuNs"] for r in idle) / ns,
                idle_footprint_mib=median(r["footprint"] for r in idle) / MIB,
                idle_rss_mib=median(r["rss"] for r in idle) / MIB,
                idle_threads=median(r["threads"] for r in idle),
                idle_wakeups_s=sum(r["wakeups"] for r in idle) * 1e9 / ns,
                min_system_idle_pct=min(run["cpuIdle"] for run in group)*100)


def report(runs):
    groups = defaultdict(list)
    sessions = []
    for run in runs:
        groups[run["mode"], run["windows"], run["product"]].append(run)
        sessions.append(dict(source=run["file"], block=run["block"], position=run["order"] + 1, **describe([run])))
    totals, detail = [], []
    for (case, count, app), group in groups.items():
        totals.append(describe(group))
        for i, action in enumerate(CASES[case]):
            selected = [r for run in group for r in run["trials"] if r["index"] == i]
            detail.append(dict(case=case, windows=count, product=app, action=action, **timings(selected)))
    # Runs are repeated measurements on one machine. Show the observed
    # spread of paired block medians instead of treating individual events
    # within the same session as independent observations.
    pair_rows = []
    products = tuple(p for p in PRODUCTS if any(run["product"] == p for run in runs))
    for case, count in [key for key in PLAN if any((run["mode"], run["windows"]) == key for run in runs)]:
        for left, right in combinations(hosts(case, products), 2):
            for metric in ("p50_ms", "p95_ms", "cpu_ms", "idle_footprint_mib", "startup_ms"):
                def by_block(app):
                    return {s["block"]: s[metric] for s in sessions
                            if s["case"] == case and s["windows"] == count and s["product"] == app}
                a, b = by_block(left), by_block(right)
                check(set(a) == set(b), "Unmatched comparison block")
                deltas = [b[i] - a[i] for i in a if a[i] is not None and b[i] is not None]
                pair_rows.append(dict(case=case, windows=count, first=left, second=right, metric=metric,
                                      blocks=len(a), valid=len(deltas),
                                      second_lower=sum(x < 0 for x in deltas),
                                      ties=sum(x == 0 for x in deltas),
                                      median_second_minus_first=median(deltas) if deltas else None,
                                      min_delta=min(deltas, default=None), max_delta=max(deltas, default=None)))
    return {"summary": totals, "sessions": sessions, "actions": detail, "pairs": pair_rows}


def markdown(data):
    """Render the same validated rows as the CSVs. One section per measurement boundary."""
    sections = ["# Detailed results", "", "[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)", ""]

    def fmt(value, places=2):
        return "—" if value is None else f"{value:.{places}f}"

    def table(title, names, rows):
        sections.extend(["## " + title, "", "| " + " | ".join(names) + " |",
                         "| --- | --- |" + " ---: |" * (len(names) - 2)])
        sections.extend("| " + " | ".join(map(str, row)) + " |" for row in rows)
        sections.append("")

    def task(row):
        return {"split": f"{row['windows']} windows", "apps": f"{row['windows']} apps", "snap": "Snaps", "workspace": "Workspaces"}[row["case"]]

    summary = data["summary"]
    products = tuple(p for p in PRODUCTS if any(r["product"] == p for r in summary))
    table("Completion and latency in milliseconds",
          ["Task", "Manager", "Passed", "Exact", "Median", "p95", "p99", "First change"],
          [[task(r), r["product"], f"{r['successes']}/{r['attempts']}", r["exact"],
            *[fmt(r[k]) for k in ["p50_ms", "p95_ms", "p99_ms", "first_ms"]]] for r in summary])
    sections.extend(["The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.", ""])
    table("Sensitivity to run order",
          ["Task", "Manager", "Sessions", "Lowest median (ms)", "Highest median (ms)", "Lowest CPU idle"],
          [[task(r), r["product"], r["runs"], fmt(r["session_min_p50_ms"]), fmt(r["session_max_p50_ms"]),
            fmt(r["min_system_idle_pct"], 1) + "%"] for r in summary])
    sections.extend(["Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.", ""])
    table("Active process cost",
          ["Task", "Manager", "CPU ms/action", "Footprint MiB", "Peak MiB", "RSS MiB", "Frame events/action"],
          [[task(r), r["product"], *[fmt(r[k]) for k in ["cpu_ms","footprint_mib","peak_sampled_footprint_mib",
                                                         "rss_mib","mean_events"]]] for r in summary])
    sections.extend(["Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.", ""])
    table("Readiness and idle resources",
          ["Task", "Manager", "Ready ms", "Idle seconds", "One core", "Footprint MiB", "RSS MiB", "Threads", "Wakeups/s"],
          [[task(r), r["product"], fmt(r["startup_ms"]), fmt(r["idle_seconds"], 1),
            fmt(r["idle_cpu_pct"], 3) + "%", fmt(r["idle_footprint_mib"]), fmt(r["idle_rss_mib"]),
            r["idle_threads"], fmt(r["idle_wakeups_s"])] for r in summary])
    sections.extend(["Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.", ""])
    for case, count in PLAN:
        rows = [r for r in data["actions"] if r["case"] == case and r["windows"] == count]
        if not rows:
            continue
        matrix = {(r["action"], r["product"]): r for r in rows}
        values = []
        for action in CASES[case]:
            entries = [matrix[action, product] for product in hosts(case, products)]
            values.append([action, str(entries[0]["attempts"]), *[
                fmt(r["p50_ms"]) + " / " + fmt(r["p95_ms"]) for r in entries]])
        table(task(rows[0]) + " by action, median / p95 in milliseconds",
              ["Action", "Per manager", *hosts(case, products)], values)
    return "\n".join(sections).rstrip() + "\n"


def write(data, out):
    out.mkdir(parents=True, exist_ok=True)
    (out / "details.md").write_text(markdown(data))
    for key, rows in data.items():
        with (out / (key + ".csv")).open("w", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=rows[0].keys(), lineterminator="\n")
            writer.writeheader()
            for row in rows:
                writer.writerow({k: round(v, 6) if isinstance(v, float) else v for k, v in row.items()})


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--blocks", type=int, default=3)
    args = parser.parse_args()
    data = report(load(args.folder, args.blocks))
    if args.out:
        write(data, args.out)
    for s in data["summary"]:
        print(s["case"], s["windows"], s["product"], f"{s['successes']}/{s['attempts']}",
              "median", s["p50_ms"], "p95", s["p95_ms"], "CPU ms", round(s["cpu_ms"], 3))
