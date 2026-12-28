#!/bin/sh
# Recheck two already built fixture-only versions in matched A/B/B/A
# order using the same driver, path, display, load gate and case order.
set -eu
if [ "$#" != 3 ]; then
    echo "Usage: Benchmarks/crossover.sh OLD_HOST.app NEW_HOST.app RESULTS_FOLDER" >&2
    exit 2
fi
old=$1
new=$2
out=$3
dir=$(cd "$(dirname "$0")/../.build/benchmarks" && pwd)
driver="$dir/Window Fixture.app/Contents/MacOS/WindowFixture"
test -x "$driver"
for host in "$old" "$new"; do
    test "$(plutil -extract CFBundleIdentifier raw "$host/Contents/Info.plist")" = app.rektile.benchmark.host
    codesign --verify --deep --strict "$host"
done
mkdir -p "$out"
mount=$(mktemp -d "$dir/pair.XXXXXXXX")
parent=$(mktemp -d /tmp/rektile-bench.XXXXXXXX)
trap 'rm -rf "$mount" "$parent"' EXIT
export REKTILE_COMPARE=1 REKTILE_ROUNDS="${REKTILE_ROUNDS:-8}" REKTILE_IDLE="${REKTILE_IDLE:-10}"
export REKTILE_BENCH_HOST="$mount/Rektile Benchmark.app"
n=0
for host in "$old" "$new" "$new" "$old"; do
    n=$((n + 1))
    version=$(plutil -extract CFBundleShortVersionString raw "$host/Contents/Info.plist")
    file="$out/$n-$version.json"
    if [ -f "$file" ]; then
        echo "A result already exists for this run. Choose a fresh output folder." >&2
        exit 1
    fi
    ditto "$host" "$REKTILE_BENCH_HOST"
    for attempt in 1 2 3; do
        export REKTILE_BENCH_ROOT="$parent/$n-$attempt"
        mkdir -m 700 "$REKTILE_BENCH_ROOT"
        export REKTILE_BENCH_OUTPUT="$REKTILE_BENCH_ROOT/report.json"
        if "$driver"; then
            mv "$REKTILE_BENCH_OUTPUT" "$file"
            break
        fi
        if [ "$attempt" -ge 3 ] || ! grep -q '"machineBusy"' "$REKTILE_BENCH_OUTPUT"; then
            if [ -s "$REKTILE_BENCH_OUTPUT" ]; then cp "$REKTILE_BENCH_OUTPUT" "$file.incomplete"; fi
            exit 1
        fi
    done
    mv "$REKTILE_BENCH_HOST" "$mount/test-$n.app"
done
