#!/bin/sh
# A valid signature alone does not imply that the old macOS approval
# recognizes this build. Ask Security.framework via codesign in both directions.
set -eu
previous=$1
candidate=$2
requirement() {
    codesign -d -r- "$1" 2>/dev/null | sed -n 's/^designated => //p'
}
old=$(requirement "$previous")
new=$(requirement "$candidate")
if [ -n "$old" ] && [ -n "$new" ] &&
    codesign --verify --strict "-R=$old" "$candidate" >/dev/null 2>&1 &&
    codesign --verify --strict "-R=$new" "$previous" >/dev/null 2>&1; then
    exit 0
fi

# Ad hoc signatures identify one build. Upgrading to a persistent identity
# requires one fresh approval regardless of which previous build was allowed.
if ! codesign -dv "$previous" 2>&1 | grep -q '^Signature=adhoc$' &&
    [ "${REKTILE_ALLOW_SIGNING_CHANGE:-0}" != 1 ]; then
    echo 'The update would change the installed signing identity. The existing app was left in place.' >&2
    echo 'Use the original signing identity or explicitly set REKTILE_ALLOW_SIGNING_CHANGE=1 for a one-time migration.' >&2
    exit 1
fi
echo 'Rektile’s code signature changed. macOS may still list a previous approval.' >&2
case $(sw_vers -productVersion) in
    27 | 27.[0-2] | 27.[0-2].*) pane='Device Control and Data Access' ;;
    1?.* | 2[0-6] | 2[0-6].*) pane='Accessibility' ;;
    *) pane='System & App Protection Override' ;;
esac
echo "In Privacy & Security → $pane, remove the previous Rektile entry and add the installed copy." >&2
