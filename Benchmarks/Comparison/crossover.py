#!/usr/bin/env python3
"""Run old/new 12-window release hosts in alternating order, with the same driver."""
import argparse
from pathlib import Path
import plistlib
import subprocess

from run import HOSTS, TESTS, session


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous", type=Path, help="Previous isolated Local.app bundle")
    parser.add_argument("output", type=Path)
    parser.add_argument("--resume", action="store_true")
    parser.add_argument("--case", choices=["split", "snap", "workspace"], default="split")
    args = parser.parse_args()
    products = {"previous": args.previous.resolve(), "current": HOSTS["Rektile"].parents[2]}
    for app in products.values():
        subprocess.run(["codesign", "--verify", "--strict", app], check=True)
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
        if info["CFBundleIdentifier"] != "app.rektile.comparison.local" or info["CFBundleExecutable"] != "Local":
            raise ValueError("Use only isolated comparison hosts")
    if products["previous"].samefile(products["current"]):
        raise ValueError("The two host paths are identical")
    # The split comparison targets the 12-window tail. Keep the same
    # round counts as the three-way benchmark for each workload.
    count, rounds = max((count, rounds) for case, count, rounds in TESTS if case == args.case)
    for pair in range(4):
        for name in (list(products) if pair % 2 == 0 else list(reversed(products))):
            path = args.output / f"{pair}-{name}.json"
            if args.resume and path.exists():
                continue
            HOSTS["Rektile"] = products[name] / "Contents/MacOS/Local"
            print(path.name, flush=True)
            session(path, "Rektile", args.case, count, rounds, 3)


if __name__ == "__main__":
    main()
