#!/bin/sh
# Per-user installation. Preserve the previous bundle, including its
# signature, until the replacement has passed every validation step.
set -eu
cd "$(dirname "$0")/.."
./scripts/check-bundle.sh dist/Raktile.app
folder=${APPLICATIONS_DIR:-"$HOME/Applications"}
destination="$folder/Raktile.app"
mkdir -p "$folder"
stage=$(mktemp -d "$folder/.raktile-install.XXXXXX")
cleanup() {
    if [ -d "$stage/previous.app" ] && [ ! -e "$destination" ]; then
        if ! mv "$stage/previous.app" "$destination"; then
            printf 'Previous app retained at %s/previous.app\n' "$stage" >&2
            return
        fi
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
ditto dist/Raktile.app "$stage/Raktile.app"
./scripts/check-bundle.sh "$stage/Raktile.app"

if [ -e "$destination" ] || [ -L "$destination" ]; then
    if [ -L "$destination" ] || [ ! -d "$destination" ] ||
        [ "$(plutil -extract CFBundleIdentifier raw "$destination/Contents/Info.plist" 2>/dev/null || true)" != app.raktile.mac ]; then
        printf 'Leaving an unrelated item at %s untouched.\n' "$destination" >&2
        exit 1
    fi
    if diff -qr "$stage/Raktile.app" "$destination" >/dev/null; then
        printf 'Already installed at %s\n' "$destination"
        exit 0
    fi
    if pgrep -x Raktile >/dev/null; then
        printf 'Quit Raktile before replacing it so it can restore your windows.\n' >&2
        exit 1
    fi
    mv "$destination" "$stage/previous.app"
fi

if ! mv "$stage/Raktile.app" "$destination"; then
    if [ -e "$stage/previous.app" ]; then mv "$stage/previous.app" "$destination"; fi
    exit 1
fi
printf 'Installed %s\n' "$destination"
