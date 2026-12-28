#!/bin/sh
# SwiftPM may retain clients of a system module when an imported C record
# changes size. Tag every Swift compilation unit, including tests, with the
# interface and archive that will actually be linked in this configuration.
set -eu
cd "$(dirname "$0")/.."
configuration=$1
shift
header=.build/native/Rektile.h
case "$configuration" in
    release) archive=.build/native/libRektileBlood.a ;;
    debug) archive=.build/native/debug/libRektileBlood.a ;;
    *) echo 'Expected debug or release.' >&2; exit 2 ;;
esac
test -s "$header"
test -s "$archive"
api=$(shasum -a 256 "$header" | cut -c 1-24)
implementation=$(shasum -a 256 "$archive" | cut -c 1-24)
test -n "$api" && test -n "$implementation"
exec swift "$@" -Xswiftc -warnings-as-errors -Xswiftc "-DREKTILE_BLOOD_${api}_${implementation}" \
    -Xcc "-DREKTILE_BLOOD_ABI_${api}"
