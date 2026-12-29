#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
bundle=$1
identifier=${2:-app.rektile.mac}
plist="$bundle/Contents/Info.plist"
version=$(awk -F'"' '/^    version:/ {print $2}' package.blood)
build=${BUILD_NUMBER:-$(plutil -extract CFBundleVersion raw Resources/Info.plist)}
codesign --verify --deep --strict "$bundle"
test "$(plutil -extract CFBundleIdentifier raw "$plist")" = "$identifier"
test "$(plutil -extract CFBundleShortVersionString raw "$plist")" = "$version"
test "$(plutil -extract CFBundleVersion raw "$plist")" = "$build"
test "$(plutil -extract LSUIElement raw "$plist")" = true
test "$(plutil -extract LSEnvironment.MallocSpaceEfficient raw "$plist")" = 1
scheme=rektile
if [ "$identifier" = app.rektile.mac.debug ]; then scheme=rektile-debug; fi
test "$(plutil -extract CFBundleURLTypes.0.CFBundleURLSchemes.0 raw "$plist")" = "$scheme"
test -s "$bundle/Contents/Resources/Rektile.icns"
test -s "$bundle/Contents/Resources/Sunrise.png"
test -s "$bundle/Contents/Resources/Sunrise-soft.jpg"
for file in AeroSpace-default.toml Omarchy.toml Licenses/Blood.txt Licenses/Rectangle.txt Licenses/AeroSpace.txt; do
    test -s "$bundle/Contents/Resources/$file"
done
test -x "$bundle/Contents/MacOS/Rektile"
test "$(lipo -archs "$bundle/Contents/MacOS/Rektile")" = arm64
helper="$bundle/Contents/Helpers/rektile"
test "$("$helper" --version)" = "rektile $version"
"$helper" check-config examples/config.json
"$helper" check-aerospace "$bundle/Contents/Resources/Omarchy.toml" | grep -Fq '119 shortcuts'

"$helper" check-aerospace "$bundle/Contents/Resources/AeroSpace-default.toml" | grep -Fq '85 shortcuts'

"$helper" preview tall 3 | grep -Fq '"x":809,"y":455,"w":619,"h":433'
printf 'Verified %s %s (%s)\n' "$identifier" "$version" "$build"
