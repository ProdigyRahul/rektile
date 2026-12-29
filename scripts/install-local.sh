#!/bin/sh
# Per-user installation. Preserve the previous bundle, including its
# signature, until the replacement has passed every validation step.
set -eu
cd "$(dirname "$0")/.."
./scripts/check-bundle.sh dist/Rektile.app
folder=${APPLICATIONS_DIR:-"$HOME/Applications"}
destination="$folder/Rektile.app"
mkdir -p "$folder"
stage=$(mktemp -d "$folder/.rektile-install.XXXXXX")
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
ditto dist/Rektile.app "$stage/Rektile.app"

# A local development identity applies only to this staged installation.
# Never sign archives, CI test installs or other users' copies implicitly.
local_identity=${REKTILE_INSTALL_IDENTITY-}
if [ "$folder" = "$HOME/Applications" ] && [ -z "${REKTILE_INSTALL_IDENTITY+x}" ] &&
    [ -z "${SIGN_IDENTITY+x}" ] && command -v git >/dev/null 2>&1; then
    local_identity=$(git config --local --get rektile.installIdentity 2>/dev/null || true)
fi
if [ -n "$local_identity" ]; then
    if [ "$local_identity" = "-" ]; then
        echo 'REKTILE_INSTALL_IDENTITY requires a certificate. Leave it empty to use the source signature.' >&2
        exit 2
    fi
    for target in "$stage/Rektile.app/Contents/Helpers/rektile" "$stage/Rektile.app"; do
        codesign --force --timestamp=none --options runtime --sign "$local_identity" "$target"
    done
fi
./scripts/check-bundle.sh "$stage/Rektile.app"

if [ -e "$destination" ] || [ -L "$destination" ]; then
    if [ -L "$destination" ] || [ ! -d "$destination" ] ||
        [ "$(plutil -extract CFBundleIdentifier raw "$destination/Contents/Info.plist" 2>/dev/null || true)" != app.rektile.mac ]; then
        printf 'Leaving an unrelated item at %s untouched.\n' "$destination" >&2
        exit 1
    fi
    if diff -qr "$stage/Rektile.app" "$destination" >/dev/null; then
        printf 'Already installed at %s\n' "$destination"
        exit 0
    fi
    ./scripts/check-update-identity.sh "$destination" "$stage/Rektile.app"
    if pgrep -f "$destination/Contents/MacOS/Rektile" >/dev/null; then
        printf 'Quit Rektile before replacing it so it can restore your windows.\n' >&2
        exit 1
    fi
    mv "$destination" "$stage/previous.app"
fi

if ! mv "$stage/Rektile.app" "$destination"; then
    if [ -e "$stage/previous.app" ]; then mv "$stage/previous.app" "$destination"; fi
    exit 1
fi
printf 'Installed %s\n' "$destination"
