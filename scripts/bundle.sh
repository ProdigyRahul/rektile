#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

configuration=$1
binary=$2
version=$(awk -F'"' '/^    version:/ {print $2}' package.blood)
build=${BUILD_NUMBER:-$(plutil -extract CFBundleVersion raw Resources/Info.plist)}
identity=${SIGN_IDENTITY:--}
case "$configuration" in
    release) name=Rektile; identifier=app.rektile.mac; cli=rektile ;;
    debug) name="Rektile Debug"; identifier=app.rektile.mac.debug; cli=rektile-debug ;;
    *) echo "Expected release or debug." >&2; exit 2 ;;
esac
case "$build" in
    ''|0*|*[!0-9]*) echo 'BUILD_NUMBER must be a positive integer.' >&2; exit 2 ;;
esac
if [ "$(".build/$cli" --version)" != "rektile $version" ]; then
    echo "The compiled CLI and package.blood versions differ." >&2
    exit 1
fi

mkdir -p dist
stage=$(mktemp -d dist/.bundle.XXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/$name.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$contents/Helpers"
install -m 755 "$binary" "$contents/MacOS/Rektile"
install -m 755 ".build/$cli" "$contents/Helpers/rektile"
install -m 644 Resources/Info.plist "$contents/Info.plist"
mkdir -p "$contents/Resources/Licenses"
install -m 644 Resources/Licenses/*.txt "$contents/Resources/Licenses/"
install -m 644 Resources/AeroSpace-default.toml Resources/Omarchy.toml Resources/Sunrise.png Resources/Sunrise-soft.jpg .build/Rektile.icns "$contents/Resources/"
plutil -replace CFBundleShortVersionString -string "$version" "$contents/Info.plist"
plutil -replace CFBundleVersion -string "$build" "$contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$identifier" "$contents/Info.plist"
plutil -replace CFBundleDisplayName -string "$name" "$contents/Info.plist"
plutil -replace CFBundleName -string "$name" "$contents/Info.plist"
plutil -replace CFBundleURLTypes.0.CFBundleURLSchemes.0 -string "$cli" "$contents/Info.plist"
plutil -lint "$contents/Info.plist"
codesign --force --timestamp=none --sign "$identity" "$contents/Helpers/rektile"
codesign --force --timestamp=none --options runtime --sign "$identity" "$app"
codesign --verify --deep --strict "$app"

if [ -e "dist/$name.app" ]; then
    mv "dist/$name.app" "$stage/previous.app"
fi
if ! mv "$app" "dist/$name.app"; then
    if [ -e "$stage/previous.app" ]; then mv "$stage/previous.app" "dist/$name.app"; fi
    exit 1
fi
install -m 755 "dist/$name.app/Contents/Helpers/rektile" "dist/$cli"
printf 'Built %s %s (%s) at dist/%s.app\n' "$name" "$version" "$build" "$name"
