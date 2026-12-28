#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dir="$PWD/.build/benchmarks"
host="$dir/Raktile Benchmark.app"
fixture="$dir/Window Fixture.app"
mkdir -p "$dir"
make app
./scripts/swift-native.sh release build --scratch-path "$dir/build" -c release -Xswiftc -DRAKTILE_BENCHMARK
bin=$(swift build --show-bin-path -c release --scratch-path "$dir/build")
stage=$(mktemp -d "$dir/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/host.app"
ditto dist/Raktile.app "$app"
install -m 755 "$bin/Raktile" "$app/Contents/MacOS/Raktile"
plist="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string app.raktile.benchmark.host "$plist"
plutil -replace CFBundleURLTypes.0.CFBundleURLSchemes.0 -string raktile-benchmark "$plist"
plutil -replace CFBundleDisplayName -string 'Raktile Benchmark' "$plist"
plutil -replace CFBundleName -string 'Raktile Benchmark' "$plist"
codesign --force --timestamp=none --options runtime --sign - "$app"
codesign --verify --deep --strict "$app"
if [ -d "$host" ]; then mv "$host" "$stage/old.app"; fi
mv "$app" "$host"

driver="$stage/driver.app"
mkdir -p "$driver/Contents/MacOS"
cp Benchmarks/Fixture.plist "$driver/Contents/Info.plist"
xcrun clang -std=c17 -Wall -Wextra -Werror -O2 -c Benchmarks/Usage.c -o "$dir/Usage.o"
xcrun swiftc -swift-version 6 -warnings-as-errors -parse-as-library -O -import-objc-header Benchmarks/Usage.h \
    Benchmarks/Driver.swift Benchmarks/Metrics.swift "$dir/Usage.o" -o "$driver/Contents/MacOS/WindowFixture"
codesign --force --timestamp=none --sign - "$driver"
codesign --verify --deep --strict "$driver"
if [ -d "$fixture" ]; then mv "$fixture" "$stage/old-driver.app"; fi
mv "$driver" "$fixture"
printf 'Fixture and release benchmark host are ready.\n'
