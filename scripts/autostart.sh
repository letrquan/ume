#!/bin/sh
# autostart.sh: the apps in ~/.config/autostart (the XDG autostart folder,
# where an app's own "start at login" switch puts its entry too), for mango,
# which doesn't run that folder by itself, and for Settings › Startup apps
# (services/Autostart.qml).
#
#   autostart.sh run
#     Starts every entry that is on, once. mango runs this at login
#     (exec_once in ~/.config/mango/shell-mine.conf). It waits for the bar's
#     tray first (up to 15 s): an app that starts hidden with no tray to sit
#     in may show its window or quit.
#   autostart.sh list
#     One line per entry:
#     "file<TAB>state<TAB>missing<TAB>name<TAB>icon<TAB>command".
#     state: "on"; "off" (Hidden=true, or X-GNOME-Autostart-enabled=false);
#     "other" (OnlyShowIn / NotShowIn keep it out of this desktop).
#     missing: 1 when its program isn't there any more.
#   autostart.sh on|off <file>
#     Hidden=true in the entry, or out of it again (every desktop follows
#     that one). The rest of the file stays as it is.
#   autostart.sh add <entry>
#     An installed app ("foot.desktop"): its [Desktop Entry] goes into the
#     folder. One that's there already is turned on.
#   autostart.sh remove <file>
#     To the trash.
#
# Only the user's folder: what the system puts in /etc/xdg/autostart (GNOME's
# and KDE's own helpers) is left alone, as it always was under mango.
# MINE_AUTOSTART_DRYRUN=1 (tests): run says what it would start.
data=${XDG_CONFIG_HOME:-$HOME/.config}
dir=$data/autostart
desktops=${XDG_CURRENT_DESKTOP:-mango}
us=$(printf '\037')

die() {
    echo "$1" >&2
    exit "${2:-1}"
}

# A file name in the folder, not a path.
name_ok() {
    case $1 in
        '' | .* | */* | *[[:cntrl:]]*) return 1 ;;
        *.desktop) return 0 ;;
    esac
    return 1
}

# The first word of an Exec line: "/opt/My App/app" --hidden -> /opt/My App/app
program() {
    case $1 in
        \"*) p=${1#\"}; printf '%s\n' "${p%%\"*}" ;;
        *) printf '%s\n' "${1%% *}" ;;
    esac
}

# describe <path>: sets state, missing, name, icon, cmd.
describe() {
    IFS=$us read -r state name icon cmd try <<LINE
$(awk -v desktops="$desktops" -v us="$us" '
        function here(list,    a, b, i, j, n, m) {
            n = split(list, a, ";"); m = split(desktops, b, ":")
            for (i = 1; i <= n; i++) for (j = 1; j <= m; j++)
                if (a[i] != "" && a[i] == b[j]) return 1
            return 0
        }
        { sub(/\r$/, ""); gsub(/[\t\037]/, " ") }
        /^\[/ { group = $0; next }
        group !~ /^\[Desktop Entry\]/ || !/=/ { next }
        {
            key = $0; sub(/[ ]*=.*/, "", key)
            value = $0; sub(/^[^=]*=[ ]*/, "", value); sub(/[ ]+$/, "", value)
            if (!(key in v)) v[key] = value
        }
        END {
            state = "on"
            if (tolower(v["Hidden"]) == "true" || tolower(v["X-GNOME-Autostart-enabled"]) == "false") state = "off"
            if (("OnlyShowIn" in v && !here(v["OnlyShowIn"])) || here(v["NotShowIn"])) state = "other"
            print state us v["Name"] us v["Icon"] us v["Exec"] us v["TryExec"]
        }' "$1")
LINE
    missing=0
    command -v -- "$(program "$cmd")" >/dev/null 2>&1 || missing=1
    [ -z "$try" ] || command -v -- "$try" >/dev/null 2>&1 || missing=1
}

# rewrite <path> <awk program>: written next to the real file (a link stays
# a link) and moved over it.
rewrite() {
    real=$(readlink -f -- "$1") || return 1
    tmp=$(mktemp -- "$real.XXXXXX") || return 1
    cp -p -- "$real" "$tmp" && awk "$2" "$real" > "$tmp" && mv -f -- "$tmp" "$real" && return 0
    rm -f -- "$tmp"
    return 1
}

turn() {
    if [ "$2" = off ]; then
        rewrite "$dir/$1" '
            /^\[/ { group = $0 }
            group ~ /^\[Desktop Entry\]/ && /^Hidden[ \t]*=/ { next }
            { print }
            /^\[Desktop Entry\]/ && !done { print "Hidden=true"; done = 1 }'
    else
        rewrite "$dir/$1" '
            /^\[/ { group = $0 }
            group ~ /^\[Desktop Entry\]/ && /^Hidden[ \t]*=/ { next }
            group ~ /^\[Desktop Entry\]/ && /^X-GNOME-Autostart-enabled[ \t]*=/ { print "X-GNOME-Autostart-enabled=true"; next }
            { print }'
    fi || die "Couldn't write $1"
    describe "$dir/$1"
    [ "$state" = "$2" ] || die "$1 didn't change" 3
}

# The app's entry, looked up like the menus do: the first folder that has it
# (kde/foo.desktop is kde-foo.desktop).
source_of() {
    dirs=${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}
    old=$IFS
    IFS=:
    for d in $dirs; do
        IFS=$old
        [ -n "$d" ] && [ -d "$d/applications" ] || continue
        if [ -f "$d/applications/$1" ]; then
            printf '%s\n' "$d/applications/$1"
            return 0
        fi
        f=$(cd "$d/applications" && find -L . -mindepth 2 -name '*.desktop' -type f 2>/dev/null | while IFS= read -r f; do
            f=${f#./}
            [ "$(printf '%s' "$f" | tr / -)" = "$1" ] && printf '%s\n' "$f" && break
        done)
        if [ -n "$f" ]; then
            printf '%s\n' "$d/applications/$f"
            return 0
        fi
    done
    IFS=$old
    return 1
}

case $1 in
list)
    for f in "$dir"/*.desktop; do
        [ -f "$f" ] && name_ok "${f##*/}" || continue
        describe "$f"
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "${f##*/}" "$state" "$missing" "$name" "$icon" "$cmd"
    done
    ;;
run)
    [ "$MINE_AUTOSTART_DRYRUN" = 1 ] || gdbus wait --session --timeout 15 org.kde.StatusNotifierWatcher 2>/dev/null \
        || echo "autostart: no tray after 15 s; starting anyway"
    for f in "$dir"/*.desktop; do
        [ -f "$f" ] && name_ok "${f##*/}" || continue
        describe "$f"
        [ "$state" = on ] || continue
        if [ "$missing" = 1 ]; then
            echo "autostart: ${f##*/}: its program isn't there: $cmd"
            continue
        fi
        echo "autostart: ${f##*/}"
        [ "$MINE_AUTOSTART_DRYRUN" = 1 ] || gio launch "$f" </dev/null || echo "autostart: ${f##*/} didn't start"
    done
    ;;
on | off)
    name_ok "$2" && [ -f "$dir/$2" ] || die "No such entry: $2" 2
    turn "$2" "$1"
    ;;
add)
    name_ok "$2" || die "Not an app: $2" 2
    if [ -e "$dir/$2" ]; then
        describe "$dir/$2"
        [ "$state" != other ] || die "$2 is there already, for another desktop only"
        [ "$state" = on ] || turn "$2" on
        exit 0
    fi
    from=$(source_of "$2") || die "Not installed: $2"
    mkdir -p -- "$dir" || die "Couldn't make $dir"
    tmp=$(mktemp -- "$dir/$2.XXXXXX") || die "Couldn't write in $dir"
    # Only what starting it needs: not its menu entries, its file types, or
    # what would keep it from starting here.
    awk '
        { sub(/\r$/, "") }
        /^\[/ { group = $0 }
        group !~ /^\[Desktop Entry\]/ { next }
        /^(Hidden|NoDisplay|DBusActivatable|Actions|OnlyShowIn|NotShowIn|MimeType|X-GNOME-Autostart-enabled)[ \t]*=/ { next }
        /^Keywords(\[[^]]*\])?[ \t]*=/ || /^[ \t]*(#|$)/ { next }
        { print }' "$from" > "$tmp" && chmod 644 -- "$tmp" && mv -f -- "$tmp" "$dir/$2" \
        || { rm -f -- "$tmp"; die "Couldn't write $2"; }
    ;;
remove)
    name_ok "$2" && { [ -f "$dir/$2" ] || [ -L "$dir/$2" ]; } || die "No such entry: $2" 2
    gio trash -- "$dir/$2" || die "Couldn't move $2 to the trash"
    ;;
*)
    die "usage: autostart.sh run | list | on <file> | off <file> | add <entry> | remove <file>" 2
    ;;
esac
