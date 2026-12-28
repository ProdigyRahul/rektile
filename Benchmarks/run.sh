#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dir="$PWD/.build/benchmarks"
driver="$dir/Window Fixture.app/Contents/MacOS/WindowFixture"
test -x "$driver"
export REKTILE_BENCH_HOST="$dir/Rektile Benchmark.app"
export REKTILE_BENCH_OUTPUT="${1:-$dir/current.json}"
export REKTILE_BENCH_ROOT
REKTILE_BENCH_ROOT=$(mktemp -d /tmp/rektile-bench.XXXXXXXX)
trap 'rm -rf "$REKTILE_BENCH_ROOT"' EXIT
"$driver"
