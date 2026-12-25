#!/bin/sh
# displays-info.sh <mango config.conf>
# Everything Settings › Displays (services/Displays.qml, displays.js) reads,
# in parts:
#   @mmsg          mango's screens (`mmsg get all-monitors`)
#   @config        mango's config with its source= files in place (mango-binds.sh)
#   @randr         `wlr-randr --json` if it's installed (every mode, the rotation)
#   @drm <name>    each connected screen's sizes (@modes) and EDID (@edid, hex)
# Reads only. MINE_DISPLAYS_RANDR (tests): a command instead of wlr-randr;
# MINE_DISPLAYS_SYSFS: another /sys/class/drm.
dir=${0%/*}
echo "@mmsg"
mmsg get all-monitors 2>/dev/null | tr -d '\n'
echo
echo "@config"
sh "$dir/mango-binds.sh" "$1" 2>/dev/null
echo "@randr"
if [ -n "${MINE_DISPLAYS_RANDR:-}" ]; then
    sh -c "$MINE_DISPLAYS_RANDR" 2>/dev/null
elif command -v wlr-randr >/dev/null 2>&1; then
    timeout 3 wlr-randr --json 2>/dev/null
fi
echo
sys=${MINE_DISPLAYS_SYSFS:-/sys/class/drm}
for c in "$sys"/card*-*; do
    [ -r "$c/status" ] || continue
    [ "$(cat "$c/status" 2>/dev/null)" = connected ] || continue
    name=${c##*/}
    echo "@drm ${name#card*-}"
    echo "@modes"
    cat "$c/modes" 2>/dev/null
    echo "@edid"
    od -An -v -tx1 "$c/edid" 2>/dev/null | tr -d ' \n'
    echo
done
