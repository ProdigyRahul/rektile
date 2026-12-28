#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
version=$(awk -F'"' '/toolchain:/ {print $2}' package.blood)
case "$(uname -sm)" in
    "Darwin arm64") xcrun --find swiftc >/dev/null ;;
    "Linux x86_64"|"Linux aarch64") ;;
    *) printf '%s\n' "Use an Apple Silicon Mac for the app or a supported Linux machine for the engine." >&2; exit 1 ;;
esac

if [ -x "$HOME/.blood/toolchains/v$version/blood" ]; then
    "$HOME/.blood/toolchains/v$version/blood" --version
    exit 0
fi
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
url="https://raw.githubusercontent.com/anomalyco/blood/v$version/tools/install/install.sh"
curl -qfsSL --proto '=https' --retry 3 "$url" -o "$dir/install.sh"
(
    cd "$dir"
    printf '%s  install.sh\n' 274a4dcb8b763c0f565110f77aa764f26b1d46dd071cbed569ecf195ede8adb3 | shasum -a 256 -c -
)
# Blood verifies release checksums and the archive before installing.
if [ -x "$HOME/.blood/bin/blood" ]; then
    sh "$dir/install.sh" --version "$version" --no-default
else
    sh "$dir/install.sh" --version "$version"
fi
