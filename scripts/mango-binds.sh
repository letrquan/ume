#!/bin/sh
# mango-binds.sh <mango config.conf>
# Prints mango's config with every `source=` file put in its place (paths
# are relative to the file that sources them), for the shortcut cheat sheet
# (services/binds.js). A line "\001file <path>" marks where each file starts;
# "\001file <path>\t<n>" where it goes on again after a source= on its line
# n, so a comment never runs on into the next file and every line can be
# told by file and number (Settings › Keyboard shortcuts opens it there).
# <path> is the real file (shell.conf is a link to shell-mine.conf).
expand() {
    local file="$1" depth="$2" dir line f real n=0
    [ "$depth" -gt 5 ] && return
    [ -r "$file" ] || return
    dir=${file%/*}
    real=$(readlink -f -- "$file" 2>/dev/null) || real=$file
    printf '\001file %s\n' "$real"
    while IFS= read -r line || [ -n "$line" ]; do
        n=$((n + 1))
        case $line in
            source*=*)
                f=${line#*=}
                f=${f#"${f%%[![:space:]]*}"}
                f=${f%"${f##*[![:space:]]}"}
                case $f in
                    /*) ;;
                    "~/"*) f=$HOME/${f#"~/"} ;;
                    *) f=$dir/$f ;;
                esac
                expand "$f" $((depth + 1))
                printf '\001file %s\t%s\n' "$real" "$n"
                ;;
            *) printf '%s\n' "$line" ;;
        esac
    done < "$file"
}
expand "$1" 0
