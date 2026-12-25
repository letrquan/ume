#!/bin/sh
# default-apps.sh: what opens what, for Settings → Default apps
# (services/DefaultApps.qml).
#
#   default-apps.sh query <type>...
#     "D<TAB>type<TAB>entry" for each MIME type: the app `xdg-mime query
#     default` names ("" = none).
#     "A<TAB>entry<TAB>types<TAB>name<TAB>icon<TAB>categories<TAB>flags" for
#     every app (its [Desktop Entry]: MimeType, Name, Icon, Categories; flags
#     "h" Hidden=true, "n" NoDisplay=true), from $XDG_DATA_HOME and each
#     $XDG_DATA_DIRS in that order, so the first file of a name is the one
#     that counts, as the Desktop Entry spec says (a file in a subfolder,
#     kde/foo.desktop, is kde-foo.desktop).
#     "T<TAB>list<TAB>entry" for the terminal: the list xdg-terminal-exec
#     reads first that is there ($XDG_CONFIG_HOME/<desktop>-xdg-terminals.list
#     for each desktop in $XDG_CURRENT_DESKTOP, then xdg-terminals.list) and
#     the terminal it picks. No such list: no T line.
#   default-apps.sh set <entry> <type>...
#     The app for those types: xdg-mime default (it writes
#     $XDG_CONFIG_HOME/mimeapps.list). The first time, mimeapps.list is
#     copied to mimeapps.list.before-mine (never again after that).
#     xdg-mime says it worked even when it couldn't write, so the first type
#     is asked again: another answer is an error (exit 3, why on stderr).
#   default-apps.sh terminal <list> <entry>
#     That terminal first in the list, the others kept below it. Copied to
#     <list>.before-mine the first time.
#
# XDG_MIME, XDG_TERMINAL_EXEC: other commands (tests).
XDG_MIME=${XDG_MIME:-xdg-mime}
XDG_TERMINAL_EXEC=${XDG_TERMINAL_EXEC:-xdg-terminal-exec}
config=${XDG_CONFIG_HOME:-$HOME/.config}

# Only things that look like an app's file name and a MIME type go on.
entry_ok() {
    case $1 in
        */* | .* | *[!A-Za-z0-9._+-]*) return 1 ;;
        *.desktop) return 0 ;;
    esac
    return 1
}
type_ok() {
    case $1 in
        */*/* | *[!A-Za-z0-9./+_-]*) return 1 ;;
        [a-z]*/[A-Za-z0-9]*) return 0 ;;
    esac
    return 1
}

# Copied once: a backup already there (or anything at its name) is left alone.
backup() {
    [ -e "$1" ] || return 0
    [ -e "$1.before-mine" ] || [ -L "$1.before-mine" ] || cp -p -- "$1" "$1.before-mine"
}

case $1 in
query)
    shift
    for t in "$@"; do
        type_ok "$t" || continue
        printf 'D\t%s\t%s\n' "$t" "$("$XDG_MIME" query default "$t" 2>/dev/null | head -n 1)"
    done
    dirs="${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    old=$IFS
    IFS=:
    for d in $dirs; do
        IFS=$old
        [ -n "$d" ] && [ -d "$d/applications" ] || continue
        ( cd "$d/applications" && find . -name '*.desktop' -type f -print0 2>/dev/null | xargs -0 -r awk '
            function out() {
                if (id != "")
                    print "A\t" id "\t" mime "\t" name "\t" icon "\t" cats "\t" flags
            }
            FNR == 1 {
                out()
                id = substr(FILENAME, 3); gsub("/", "-", id); gsub("\t", " ", id)
                group = ""; mime = ""; name = ""; icon = ""; cats = ""; flags = ""
            }
            /^\[/ { group = $0; next }
            group != "[Desktop Entry]" { next }
            { gsub("\t", " ") }
            /^MimeType=/ { mime = substr($0, 10) }
            /^Name=/ && name == "" { name = substr($0, 6) }
            /^Icon=/ { icon = substr($0, 6) }
            /^Categories=/ { cats = substr($0, 12) }
            /^Hidden=true/ { flags = flags "h" }
            /^NoDisplay=true/ { flags = flags "n" }
            END { out() }' )
    done
    IFS=$old
    list=""
    desktops=$(printf '%s' "${XDG_CURRENT_DESKTOP-}" | tr '[:upper:]' '[:lower:]')
    IFS=:
    for de in $desktops; do
        [ -z "$list" ] && [ -n "$de" ] && [ -f "$config/$de-xdg-terminals.list" ] && list="$config/$de-xdg-terminals.list"
    done
    IFS=$old
    [ -z "$list" ] && [ -f "$config/xdg-terminals.list" ] && list="$config/xdg-terminals.list"
    if [ -n "$list" ]; then
        current=$("$XDG_TERMINAL_EXEC" --print-id 2>/dev/null | head -n 1)
        # No xdg-terminal-exec: the list's first line that names one.
        [ -n "$current" ] || current=$(grep -v -E '^[[:space:]]*(#|$|[+/-])' -- "$list" | head -n 1)
        printf 'T\t%s\t%s\n' "$list" "$current"
    fi
    ;;
set)
    entry=$2
    shift 2
    entry_ok "$entry" || { echo "not an app: $entry" >&2; exit 2; }
    [ $# -gt 0 ] || exit 2
    for t in "$@"; do
        type_ok "$t" || { echo "not a type: $t" >&2; exit 2; }
    done
    mkdir -p -- "$config"
    backup "$config/mimeapps.list" || { echo "Couldn't copy mimeapps.list first" >&2; exit 1; }
    "$XDG_MIME" default "$entry" "$@" || exit 1
    got=$("$XDG_MIME" query default "$1" 2>/dev/null | head -n 1)
    [ "$got" = "$entry" ] || { echo "Not changed: $1 still opens in ${got:-nothing} (is mimeapps.list writable?)" >&2; exit 3; }
    ;;
terminal)
    list=$2
    entry=$3
    entry_ok "$entry" || { echo "not an app: $entry" >&2; exit 2; }
    [ -f "$list" ] || { echo "no list: $list" >&2; exit 1; }
    backup "$list" || exit 1
    # Written next to the real file (a link stays a link) and moved over it.
    real=$(readlink -f -- "$list") || exit 1
    tmp=$(mktemp -- "$real.XXXXXX") || exit 1
    cp -p -- "$real" "$tmp" || { rm -f -- "$tmp"; exit 1; }
    { printf '%s\n' "$entry"; grep -v -x -F -e "$entry" -- "$real" || true; } > "$tmp" &&
        mv -f -- "$tmp" "$real" || { rm -f -- "$tmp"; exit 1; }
    ;;
*)
    echo "usage: default-apps.sh query <type>... | set <entry> <type>... | terminal <list> <entry>" >&2
    exit 2
    ;;
esac
