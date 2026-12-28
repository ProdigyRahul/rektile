#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
version=$(awk -F'"' '/^    version:/ {print $2}' package.blood)
out="dist/releases/$version"
name="Rektile-$version-macOS-arm64"
mkdir -p "$out"
scratch=$(mktemp -d .build/archive.XXXXXX)
trap 'rm -rf "$scratch"' EXIT
ditto -c -k --sequesterRsrc --keepParent dist/Rektile.app "$scratch/$name.zip"
ditto -x -k "$scratch/$name.zip" "$scratch/expanded"
./scripts/check-bundle.sh "$scratch/expanded/Rektile.app"
mv "$scratch/$name.zip" "$out/$name.zip"
if [ "${1:-}" = --dmg ]; then
    mkdir "$scratch/image"
    ditto "$scratch/expanded/Rektile.app" "$scratch/image/Rektile.app"
    ln -s /Applications "$scratch/image/Applications"
    hdiutil create -quiet -volname "Rektile $version" -srcfolder "$scratch/image" \
        -fs HFS+ -format UDZO "$scratch/$name.dmg"
    hdiutil verify -quiet "$scratch/$name.dmg"
    mv "$scratch/$name.dmg" "$out/$name.dmg"
fi
(
    cd "$out"
    shasum -a 256 "$name".* > SHA256SUMS
    shasum -a 256 -c SHA256SUMS
)
printf 'Archives are ready in %s\n' "$out"
