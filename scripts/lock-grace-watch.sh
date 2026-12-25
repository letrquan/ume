#!/usr/bin/env bash
# The lock screen's moment without a password (lock.qml's grace, only after
# the idle lock; Settings → Lock screen → Ask for the password after) ends
# for good when the laptop is about to sleep, the lid closes or a screen
# goes off. This watches for those while it lasts and says so on stdout:
#   ready     the screens and the lid are read and logind is listened to
#             (lock.qml gives no grace before this line)
#   then one of:
#   sleep     logind: the laptop is going to sleep (or just woke up)
#   lid       a lid that was open is closed
#   screen    a screen that was lit is off (or unplugged), or the shell
#             turned the screen off (services/Idle.qml's idle.json says so)
#   dark      no screen was lit when the lock came up
#   monitor   logind can't be listened to (gdbus missing or ended)
# and then waits to be stopped. lock.qml runs it under its own delay sleep
# inhibitor (systemd-inhibit … this script), so logind holds the sleep until
# lock.qml has ended the grace and stopped this (logind gives up after 5 s
# anyway). It also ends when lock.qml goes away (stdin closes, or the
# inhibitor above it is gone), and 10 s after its word at the latest.
# Nothing is started while it waits: the lid and the screens are files
# read every $tick s, and the wait is bash's own read.
#
# Tests: MINE_GRACE_MONITOR (a command printing gdbus-monitor-style lines),
# MINE_GRACE_LID (the lid's state files, a glob), MINE_GRACE_DRM (a folder
# instead of /sys/class/drm), MINE_GRACE_TICK (s between looks, 0.25),
# MINE_IDLE_STATE (the shell's idle.json, as for services/Idle.qml).
set -u

lid_glob=${MINE_GRACE_LID:-/proc/acpi/button/lid/*/state}
drm=${MINE_GRACE_DRM:-/sys/class/drm}
idle_state=${MINE_IDLE_STATE:-$HOME/.local/state/mine-shell/idle.json}
tick=${MINE_GRACE_TICK:-0.25}
parent=$PPID

# Not the command line of the shell's own listener (`mine stop` ends that one
# by it), nor lock-guard.sh's.
monitor() {
    if [ -n "${MINE_GRACE_MONITOR:-}" ]; then
        exec sh -c "$MINE_GRACE_MONITOR"
    fi
    exec gdbus monitor --system --object-path /org/freedesktop/login1 --dest org.freedesktop.login1
}
exec {mon}< <(monitor 2>/dev/null)
mon_pid=$!
trap 'kill "$mon_pid" 2>/dev/null' EXIT

# lock.qml gone: its end of stdin closed, or the inhibitor we run under ended.
gone() {
    kill -0 "$parent" 2>/dev/null || return 0
    if read -r -t 0 -u 0; then
        read -r -t 0.05 -u 0 _
        [ $? -eq 1 ] && return 0
    fi
    return 1
}

# The shell put the screens to sleep (idle.json has "off": true while so).
idle_off() {
    local l
    [ -r "$idle_state" ] || return 1
    while IFS= read -r l; do
        case $l in *'"off": true'* | *'"off":true'*) return 0 ;; esac
    done <"$idle_state"
    return 1
}

finish() {
    printf '%s\n' "$1" || exit 0
    local i
    for ((i = 0; i < 40; i++)); do
        gone && exit 0
        read -r -t "$tick" -u "$mon" _
    done
    exit 0
}

# ---- How things are now --------------------------------------------------------
lids=()       # the lids that are open
for f in $lid_glob; do
    [ -r "$f" ] || continue
    read -r _ state <"$f" || continue
    [ "$state" = open ] && lids+=("$f")
done

lit=()        # the screens that are on
for d in "$drm"/card*-*; do
    [ -r "$d/status" ] && [ -r "$d/dpms" ] || continue
    read -r status <"$d/status" || continue
    read -r dpms <"$d/dpms" || continue
    [ "$status" = connected ] && [ "$dpms" = On ] && lit+=("$d")
done
[ ${#lit[@]} -gt 0 ] || finish dark
idle_off && finish dark

# gdbus says whom it listens to once it has subscribed.
heard=0
for ((i = 0; i < 12; i++)); do
    if IFS= read -r -t "$tick" -u "$mon" line; then
        case $line in
            "The name "*) heard=1; break ;;
            *PrepareForSleep*) finish sleep ;;
        esac
    elif [ $? -le 128 ]; then
        finish monitor
    fi
    gone && exit 0
done
[ $heard = 1 ] || finish monitor
printf 'ready\n' || exit 0

# ---- Until one of them changes -------------------------------------------------
while :; do
    if IFS= read -r -t "$tick" -u "$mon" line; then
        case $line in
            *PrepareForSleep*) finish sleep ;;
        esac
    elif [ $? -le 128 ]; then
        finish monitor
    fi
    for f in "${lids[@]}"; do
        state=""
        read -r _ state <"$f"
        [ "$state" = open ] || finish lid
    done
    for d in "${lit[@]}"; do
        status="" dpms=""
        read -r status <"$d/status"
        read -r dpms <"$d/dpms"
        [ "$status" = connected ] && [ "$dpms" = On ] || finish screen
    done
    idle_off && finish screen
    gone && exit 0
done
