#!/usr/bin/env python3
"""Compare release keyboard dispatch through AX placement on the fixture only."""
import argparse
import json
import os
from pathlib import Path
import random
import re
import statistics
import subprocess
import tempfile

from report import percentile

ROOT = Path(__file__).resolve().parent.parent
BASE = "924e6281b3ac45cbaa267c742073b3415ed6e757"  # v0.4.5
COUNTS = {"send": 10, "follow": 30, "switch": 10, "back": 20}
RUN = ["./scripts/swift-native.sh", "release", "test", "-c", "release",
       "-Xswiftc", "-DREKTILE_TEST_BUILD", "--no-parallel", "--filter", "personalWorkspaceTransfers"]


def prepare_baseline(path):
    """Build the previous release with the same fixture and timed assertions."""
    path.mkdir()
    archive = path.parent / "control.tar"
    subprocess.run(["git", "archive", BASE, "-o", str(archive)], cwd=ROOT, check=True)
    subprocess.run(["tar", "-xf", str(archive), "-C", str(path)], check=True)
    # The earlier tag predates the rename. Adapt only the test namespace
    # and environment variables, keeping the measured implementation intact.
    fixture = Path("Tests/Fixture.swift")
    (path / fixture).write_bytes((ROOT / fixture).read_bytes())
    case = Path("Tests/RektileTests/WorkspaceAccessibilityTests.swift")
    source = (ROOT / case).read_text()
    # Only 0.4.6+ has the async frontmost-window check. The old callback
    # returns synchronously. Both versions await the placement writer.
    await_check = "            while let task = app.shortcutTask { await task.value }\n"
    stop = source.index("        // Regression checks below")
    restore = source.index("        await app.shutDown()", stop)
    if source[:stop].count(await_check) != 1:
        raise ValueError("Review the baseline adapter for changes to the fixture")
    timed = source[:stop].replace(await_check, "")
    timed = timed.replace("        var emptySelections = 0\n", "")
    timed = timed.replace("            focusEmptyWorkspace: { emptySelections += 1 },\n", "")
    target = next((path / "Tests").glob("*Tests/AccessibilityTests.swift")).parent
    module = target.name.removesuffix("Tests")
    adapter = (timed + source[restore:]).replace("Rektile", module).replace("REKTILE_", module.upper() + "_")
    (target / case.name).write_text(adapter)


def measure(path, build=False):
    env = dict(os.environ, REKTILE_AX_TEST="1", REKTILE_VERIFY_NAVIGATION="1",
               REKTILE_FIXTURE=str(path / ".build/fixture"))
    tests = next((path / "Tests").glob("*Tests/AccessibilityTests.swift")).parent
    prefix = tests.name.removesuffix("Tests").upper() + "_"
    cmd = [item.replace("REKTILE_", prefix) for item in RUN]
    if prefix != "REKTILE_":
        env.update({prefix + k[8:]: v for k, v in env.items() if k in
                    {"REKTILE_AX_TEST", "REKTILE_VERIFY_NAVIGATION", "REKTILE_FIXTURE"}})
    if not build:
        cmd.append("--skip-build")
    process = subprocess.run(cmd, cwd=path, env=env, capture_output=True, text=True, timeout=300 if build else 60)
    output = process.stdout + process.stderr
    if process.returncode or "Test personalWorkspaceTransfers() passed" not in output:
        raise RuntimeError("Fixture failed or was skipped. Run make test-navigation to diagnose.")
    measurements = re.findall(r"^Fixture (\w+) nanoseconds ([\d,]+)$", output, re.M)
    if len(measurements) != len(COUNTS):
        raise ValueError("Expected one measurement per action")
    return {key: list(map(int, row.split(","))) for key, row in measurements}


def validate(data):
    rows = data["trials"]
    if data["control"] != BASE or len(rows) < 4 or len(rows) % 4 != 0:
        raise ValueError("Expected an even number of paired trials against 0.4.5")
    for i, row in enumerate(rows):
        expected = ("control", "candidate", "candidate", "control")[i % 4]
        if row["build"] != expected or row["pair"] != i // 2 or not 0.75 <= row["idle"] <= 1:
            raise ValueError("Invalid run order or idle CPU")
        if row["pressure"] != 1 or {k: len(v) for k, v in row["ns"].items()} != COUNTS:
            raise ValueError("Invalid memory pressure or action counts")
        if not all(type(n) is int and n > 0 for series in row["ns"].values() for n in series):
            raise ValueError("Invalid duration")


def paired_summary(trials, action):
    """Resample whole pairs so actions within a run stay together."""
    durations = {}
    for trial in trials:
        series = trial["ns"]
        values = series[action] if action != "all" else [v for group in series.values() for v in group]
        durations.setdefault(trial["pair"], {})[trial["build"]] = statistics.median(values) / 1e6
    deltas = [pair["candidate"] - pair["control"] for pair in durations.values()]
    rng = random.Random(42004)
    samples = [statistics.median(rng.choices(deltas, k=len(deltas))) for _ in range(4000)]
    return {
        "faster_pairs": sum(delta < 0 for delta in deltas),
        "median_delta_ms": statistics.median(deltas),
        "interval_ms": [percentile(samples, q) for q in (0.025, 0.975)],
    }


def summary(data):
    validate(data)
    result = []
    for action in [*COUNTS, "all"]:
        by_build = {}
        for build in ("control", "candidate"):
            groups = [row["ns"] for row in data["trials"] if row["build"] == build]
            samples = [value / 1e6 for group in groups for key in group
                       if key == action or action == "all" for value in group[key]]
            by_build[build] = {"count": len(samples), "median_ms": statistics.median(samples),
                               "p95_ms": percentile(samples, 0.95)}
        result.append({"action": action, **by_build, "paired": paired_summary(data["trials"], action)})
    return result


def run(pairs, output):
    if pairs < 2 or pairs % 2 != 0:
        raise ValueError("Use an even number of pairs, at least two")
    work = ROOT / ".build"
    work.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=work) as folder:
        temp = Path(folder)
        control = temp / "control"
        prepare_baseline(control)
        gate = temp / "idle"
        subprocess.run(["xcrun", "clang", "-O2", "-Wall", "-Werror", "Benchmarks/Idle.c",
                        "Benchmarks/Usage.c", "-o", str(gate)], cwd=ROOT, check=True)
        paths = {"control": control, "candidate": ROOT}
        for path in paths.values():
            subprocess.run(["make", "setup", "native", "cli", ".build/fixture"], cwd=path, check=True)
            measure(path, build=True)  # one unmeasured warm-up per build
        data = {"control": BASE, "trials": []}
        for pair in range(pairs):
            order = list(paths) if pair % 2 == 0 else list(reversed(paths))
            for build in order:
                idle = float(subprocess.check_output([str(gate)], text=True))
                samples = measure(paths[build])
                data["trials"].append({"pair": pair, "build": build, "idle": idle,
                                       "pressure": 1, "ns": samples})
                print(f"Pair {pair+1}/{pairs} {build} passed at {idle:.1%} idle CPU", flush=True)
        validate(data)
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps(data, indent=1) + "\n")
        return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pairs", type=int, default=12)
    parser.add_argument("--out", type=Path, default=ROOT / ".build" / "workspace-timings.json")
    parser.add_argument("--report", type=Path, help="Summarize a saved report without opening any windows")
    args = parser.parse_args()
    report = json.loads(args.report.read_text()) if args.report else run(args.pairs, args.out)
    print(json.dumps(summary(report), indent=2))
