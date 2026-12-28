#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dir="$PWD/.build/benchmarks"
driver="$dir/Window Fixture.app/Contents/MacOS/WindowFixture"
test -x "$driver"
export RAKTILE_BENCH_HOST="$dir/Raktile Benchmark.app"
export RAKTILE_BENCH_OUTPUT="${1:-$dir/current.json}"
export RAKTILE_BENCH_ROOT
RAKTILE_BENCH_ROOT=$(mktemp -d /tmp/raktile-bench.XXXXXXXX)
trap 'rm -rf "$RAKTILE_BENCH_ROOT"' EXIT
"$driver"
