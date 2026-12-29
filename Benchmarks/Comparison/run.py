#!/usr/bin/env python3
"""Each session runs one manager against the driver's own disposable windows."""
import argparse
import math
import os
import re
from pathlib import Path
import subprocess as sp
import tempfile
import time

WORK = Path(__file__).resolve().parents[2] / ".build/compare"
HOSTS = {"AeroSpace": WORK / "Aero.app/Contents/MacOS/Aero",
         "Rectangle": WORK / "derived/Build/Products/Release/Rectangle.app/Contents/MacOS/Rectangle",
         "Spaceman": WORK / "Spaceman.app/Contents/MacOS/Spaceman",
         "Spaceman Blood": WORK / "SpacemanBlood.app/Contents/MacOS/SpacemanBlood",
         "Rektile": WORK / "Local.app/Contents/MacOS/Local"}
DRIVER = WORK / "Fixture.app/Contents/MacOS/Fixture"
TESTS = [("split", 2, 30), ("snap", 1, 6), ("workspace", 2, 8), ("split", 6, 24), ("split", 12, 24), ("apps", 6, 24)]


def wait_until_unused(seconds):
    """Typing or clicking takes the focus away and slows every product."""
    while seconds:
        text = sp.run(["ioreg", "-c", "IOHIDSystem", "-d", "4", "-r"], stdout=sp.PIPE, text=True).stdout
        idle = re.search(r'"HIDIdleTime" = (\d+)', text)
        if not idle or int(idle[1]) / 1e9 >= seconds:
            return
        time.sleep(5)


def session(out, product, test, count, rounds, idle):
    out = out.resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.exists():
        raise FileExistsError(out)
    lost = 0
    for attempt in range(40):
        with tempfile.TemporaryDirectory(dir="/tmp", prefix="rektile-compare.") as tmp:
            env = dict(os.environ, BENCH_CASE=test, BENCH_COUNT=str(count), BENCH_FILE=str(out),
                       BENCH_HOST=str(HOSTS[product]), BENCH_PRODUCT=product, BENCH_ROUNDS=str(rounds),
                       BENCH_IDLE=str(idle), BENCH_HOME=tmp)
            r = sp.run([DRIVER], env=env, stdout=sp.PIPE, stderr=sp.STDOUT, text=True, timeout=180)
        if "Fixture failed load" in r.stdout:
            time.sleep(2)
            continue
        # Another app came forward. Nothing was written, so start the whole
        # session again, and keep a record of it for the report.
        if "Fixture failed focus" in r.stdout and not out.exists() and lost < 6:
            lost += 1
            with open(out.parent / "interruptions.txt", "a") as log:
                log.write(f"{out.stem}\n")
            print("Lost focus. Starting this session again.", flush=True)
            time.sleep(20)
            continue
        print(r.stdout[-1300:], flush=True)
        if r.returncode or not out.exists():
            raise RuntimeError(f"Stopped {product} {test} {count}")
        return
    raise RuntimeError("Load gate did not pass")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--blocks", type=int, default=3)
    parser.add_argument("--pilot", action="store_true")
    parser.add_argument("--only", choices=list(HOSTS))
    parser.add_argument("--unused", type=int, default=60, metavar="SECONDS",
                        help="Wait before each session until nobody used the Mac for this long")
    parser.add_argument("--resume", action="store_true", help="Keep completed sessions in this directory")
    args = parser.parse_args()
    if args.blocks < 1:
        parser.error("Need at least one block")
    for block in range(1 if args.pilot else 2 * args.blocks + 2):
        for case, count, rounds in TESTS:
            hosts = [n for n in HOSTS if not (n == "Rectangle" and case == "workspace")
                     and not (n not in ("Rectangle", "Rektile") and case == "snap")]
            # Every product runs equally often in every position.
            if block >= math.ceil(args.blocks / len(hosts)) * len(hosts):
                continue
            offset = block % len(hosts)
            for product in hosts[offset:] + hosts[:offset]:
                if args.only and product != args.only:
                    continue
                path = args.directory / f"{block}-{case}-{count}-{product}.json"
                if args.resume and path.exists():
                    continue
                print(path.name, flush=True)
                wait_until_unused(args.unused)
                session(path, product, case, count, 1 if args.pilot else rounds, 0 if args.pilot else 3)


if __name__ == "__main__":
    main()
