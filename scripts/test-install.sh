#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d .build/install-test.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
export APPLICATIONS_DIR="$PWD/$tmp/Test Applications"
./scripts/install-local.sh
./scripts/install-local.sh
./scripts/check-bundle.sh "$APPLICATIONS_DIR/Rektile.app"
mv "$APPLICATIONS_DIR/Rektile.app" "$tmp/first.app"
printf 'do not replace' > "$APPLICATIONS_DIR/Rektile.app"
if ./scripts/install-local.sh 2>/dev/null; then
    echo "Unexpected overwrite of non-app path." >&2
    exit 1
fi
test "$(cat "$APPLICATIONS_DIR/Rektile.app")" = 'do not replace'
printf 'Verified first install, repeat install and occupied target.\n'
