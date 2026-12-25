#!/usr/bin/env bash
# Keeps the lock screen up until you unlock it. qs-lock starts this (never
# by hand) and it starts lock.qml, then waits for it to end:
#   - it ended because you unlocked (the password, your face, or the idle
#     lock's grace): lock.qml writes this launch's id to
#     $XDG_RUNTIME_DIR/qs-lock.unlocked only after that, and exits 0. Done.
#   - it ended any other way (a crash, a kill, out of memory, a stray quit):
#     the compositor keeps the session locked (ext-session-lock: a lock
#     whose client is gone stays locked), so a new lock.qml is started at
#     once, without the grace, and takes the lock over (mango hands it to
#     the next client). The password field is back within about a second.
#   - it dies again within $fast s, $tries times in a row (or never comes
#     up): hyprlock instead, for the rest of this lock.
# Quickshell's own crash handler is off for the lock (QS_DISABLE_CRASH_HANDLER):
# it relaunches in the same process while a forked copy of the crashed one
# still holds the dead lock's Wayland connection, so mango refuses the new
# lock and the screen stays locked with nothing to type into. This is the
# only way a lock comes back.
#
# The first lock not up within 4 s (it can't lock at all): hyprlock right
# away, as qs-lock did before (the session isn't locked yet then).
# $XDG_RUNTIME_DIR/qs-lock.secure (lock.qml: the compositor confirmed the
# lock) stays while the session is locked, a crash included; it's touched
# when hyprlock takes over and removed after the unlock.
#
#   lock-keeper.sh <lock.qml> [grace id]     (qs-lock; one keeper at a time)
#
# What it did: $XDG_RUNTIME_DIR/mine-lock-keeper.log
# Tests: MINE_LOCK_FALLBACK (instead of hyprlock), MINE_KEEPER_FAST,
# MINE_KEEPER_TRIES.
set -u

lock_qml=${1:?lock.qml}
first_grace=${2:-}
run=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
marker=$run/qs-lock.secure
proof=$run/qs-lock.unlocked
stamp=$run/qs-lock.launched     # touched at each start: a newer marker = that lock is up
pidfile=$run/qs-lock.keeper     # qs-lock: a keeper is keeping a lock
logfile=$run/mine-lock-keeper.log
fallback=${MINE_LOCK_FALLBACK:-hyprlock}
fast=${MINE_KEEPER_FAST:-10}
tries=${MINE_KEEPER_TRIES:-3}

exec 9>"$run/qs-lock.keeper.lock"
flock -n 9 || exit 0
echo $$ >"$pidfile"

log() {
    echo "$(date '+%F %T.%3N') $*" >>"$logfile"
}
done_keeping() {
    rm -f "$pidfile" "$stamp" "$proof" "$run/qs-lock.keeper.lock"
    exit 0
}

# Logged out: mango and its socket are gone (or it's another mango's
# socket by now, a new login), nothing left to lock.
case ${WAYLAND_DISPLAY:-wayland-0} in
    /*) sock=$WAYLAND_DISPLAY ;;
    *) sock=$run/${WAYLAND_DISPLAY:-wayland-0} ;;
esac
sock_id=$(stat -c %i "$sock" 2>/dev/null)
compositor_gone() {
    [ ! -S "$sock" ] || [ "$(stat -c %i "$sock" 2>/dev/null)" != "$sock_id" ]
}

running_elsewhere() {
    ! qs list -p "$lock_qml" 2>&1 | grep -q 'No running instances'
}

# start_lock [grace id]: lock.qml in the foreground of this script ($pid,
# $runid), the crash handler off, the grace only when given.
start_lock() {
    rm -f "$proof"
    runid=$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')
    touch "$stamp"
    local grace=()
    [ -n "${1:-}" ] && grace=(MINE_LOCK_GRACE_ID="$1")
    env -u MINE_LOCK_GRACE_ID QS_DISABLE_CRASH_HANDLER=1 MINE_LOCK_RUN_ID="$runid" "${grace[@]}" \
        qs -n -p "$lock_qml" </dev/null >/dev/null 2>&1 9>&- &
    pid=$!
}

# Up within 4 s (its marker newer than the start), or it ended first.
wait_up() {
    local i
    for ((i = 0; i < 40; i++)); do
        [ "$marker" -nt "$stamp" ] && return 0
        kill -0 "$pid" 2>/dev/null || return 1
        sleep 0.1
    done
    [ "$marker" -nt "$stamp" ]
}

# hyprlock until it's unlocked. One that can't lock either (it ends fast,
# again and again): a lock.qml in between, then hyprlock again, slower.
# hyprlock_for_good locked: the session is known to be locked (a lock.qml
# was up), so the marker stays true; else (the first lock never came up)
# there's no marker, as before.
hyprlock_for_good() {
    log "hyprlock from now on"
    [ "${1:-}" = locked ] && touch "$marker"
    local n=0 t st
    while ! compositor_gone; do
        t=$SECONDS
        "$fallback" --grace 0 --immediate-render </dev/null >/dev/null 2>&1 9>&-
        st=$?
        if [ $st -eq 0 ]; then
            log "unlocked (hyprlock)"
            rm -f "$marker"
            # The shell's unlock morph: all back at once (no flight).
            [ -f "$run/mine-unlock-morph" ] && printf 'unlocked %s\n' "$(date +%s%3N)" >"$run/mine-unlock-morph"
            done_keeping
        fi
        log "hyprlock ended without an unlock (status $st), again"
        if [ $((SECONDS - t)) -lt "$fast" ]; then n=$((n + 1)); else n=0; fi
        if [ $n -ge 3 ]; then
            log "hyprlock can't lock either: lock.qml once more"
            start_lock
            wait_up
            wait "$pid"
            if [ $? -eq 0 ] && [ "$(cat "$proof" 2>/dev/null)" = "$runid" ]; then
                log "unlocked"
                done_keeping
            fi
            n=0
            sleep 2
        fi
        sleep 0.5
    done
    log "the compositor is gone, stopping"
    done_keeping
}

fails=0
first=1
while :; do
    if compositor_gone; then
        log "the compositor is gone, stopping"
        done_keeping
    fi
    if [ $first = 1 ]; then
        start_lock "$first_grace"
    else
        start_lock
    fi
    started=$SECONDS
    up=0
    wait_up && up=1
    if [ $up = 0 ] && kill -0 "$pid" 2>/dev/null; then
        # Not locked by it, so nothing to lose: at once, hyprlock is waiting.
        log "lock.qml (pid $pid) didn't come up within 4 s, stopping it"
        kill -KILL "$pid" 2>/dev/null
    fi
    wait "$pid"
    st=$?
    if [ $st -eq 0 ] && [ "$(cat "$proof" 2>/dev/null)" = "$runid" ]; then
        log "unlocked"
        done_keeping
    fi
    # `qs -n` with another lock.qml running ends at once: that one keeps the lock.
    if [ $up = 0 ] && [ $st -eq 0 ] && running_elsewhere; then
        log "another lock.qml is already up, leaving it to that one"
        done_keeping
    fi
    if [ $first = 1 ] && [ $up = 0 ]; then
        log "the lock didn't come up (status $st): hyprlock"
        hyprlock_for_good
    fi
    first=0
    log "lock.qml (pid $pid) ended without an unlock (status $st, $((SECONDS - started)) s up): still locked, starting it again"
    if [ $up = 1 ] && [ $((SECONDS - started)) -ge "$fast" ]; then
        fails=0
    fi
    fails=$((fails + 1))
    if [ $fails -ge "$tries" ]; then
        log "it died $fails times in a row"
        hyprlock_for_good locked
    fi
done
