#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
binary=$1
identity=${SIGN_IDENTITY:--}
mkdir -p dist
stage=$(mktemp -d dist/.bundle.XXXXXX)
trap 'rm -rf "$stage"' EXIT
contents="$stage/Raktile.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$contents/Helpers"
install -m 755 "$binary" "$contents/MacOS/Raktile"
install -m 755 .build/raktile "$contents/Helpers/raktile"
install -m 644 Resources/Info.plist "$contents/Info.plist"
install -m 644 Resources/Sunrise.png .build/Raktile.icns "$contents/Resources/"
plutil -lint "$contents/Info.plist"
codesign --force --timestamp=none --sign "$identity" "$contents/Helpers/raktile"
codesign --force --timestamp=none --options runtime --sign "$identity" "$stage/Raktile.app"
codesign --verify --deep --strict "$stage/Raktile.app"
if [ -e dist/Raktile.app ]; then
    mv dist/Raktile.app "$stage/previous.app"
fi
if ! mv "$stage/Raktile.app" dist/Raktile.app; then
    if [ -e "$stage/previous.app" ]; then mv "$stage/previous.app" dist/Raktile.app; fi
    exit 1
fi
cp dist/Raktile.app/Contents/Helpers/raktile dist/raktile
printf '%s\n' "Built dist/Raktile.app and dist/raktile"
