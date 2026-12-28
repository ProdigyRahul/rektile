#!/usr/bin/env python3
"""Measure one installed live Rektile process without recording window data."""
import argparse
import json
from pathlib import Path
import statistics
import subprocess as sp
import tempfile
import time

APP = Path.home() / "Applications/Rektile.app"
CLI = APP / "Contents/Helpers/rektile"
SOURCE = Path(__file__).resolve().parent.parent


def read(*args):
    return sp.check_output(args, text=True, timeout=12)


def state():
    status = json.loads(read(CLI, "status"))
    if status["mode"] != "live" or not status["accessibility"]:
        raise RuntimeError("The installed app must already be live")
    return status["version"], int(read(CLI, "list-windows", "--all", "--count"))


def process():
    pids = read("pgrep", "-x", "Rektile").split()
    if len(pids) != 1 or read("ps", "-p", pids[0], "-o", "comm=").strip() != str(APP / "Contents/MacOS/Rektile"):
        raise RuntimeError("Expected a single installed release")
    return pids[0]


def sample(folder):
    usage, gate = folder / "usage", folder / "idle"
    sp.run(["xcrun", "clang", "-DREKTILE_VALIDATE_USAGE", "-O2", SOURCE / "Usage.c", "-o", usage], check=True)
    sp.run(["xcrun", "clang", "-O2", SOURCE / "Idle.c", SOURCE / "Usage.c", "-o", gate], check=True)
    version, count = state()
    pid = process()
    load = float(sp.check_output([gate], text=True, timeout=110))
    samples = []
    start = time.monotonic()
    for index in range(31):
        if index:
            time.sleep(1)
        line = read(usage, pid).splitlines()[0]
        row = {key: float(value) for key, value in (pair.split("=") for pair in line.split())}
        if row["unavailable"] or row["processes"] != 1:
            raise RuntimeError("Missing process counters")
        samples.append(dict(elapsed=time.monotonic()-start, cpu=row["cpu"], rss=row["rss"],
                            footprint=row["footprint"], threads=row["threads"]))
    end_version, end_count = state()
    if process() != pid or end_version != version:
        raise RuntimeError("App restarted during sampling")
    baseline = samples[0]["cpu"]
    for item in samples:
        item["cpu"] -= baseline
    return dict(version=version, startWindows=count, endWindows=end_count, startIdleFraction=load,
                samples=samples, cpuPercent=100*samples[-1]["cpu"]/(samples[-1]["elapsed"]-samples[0]["elapsed"]),
                footprintMiB=statistics.median(s["footprint"] for s in samples)/1048576,
                rssMiB=statistics.median(s["rss"] for s in samples)/1048576)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.output.exists():
        raise FileExistsError(args.output)
    with tempfile.TemporaryDirectory() as work:
        result = sample(Path(work))
    args.output.write_text(json.dumps(result, indent=1) + "\n")
    print({key: value for key, value in result.items() if key != "samples"})
