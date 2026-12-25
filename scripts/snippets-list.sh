#!/bin/sh
# The snippets for the launcher (services/Snippets.qml): every regular file
# (not a link) "<name>.txt" or "<name>.md" in the folder, up to 64 KiB,
# A to Z, as   name NUL path NUL text NUL   (NUL bytes in a file are
# dropped). Nothing printed (and exit 0) when the folder isn't there yet.
#   snippets-list.sh <folder>
dir=$1
[ -d "$dir" ] || exit 0
for f in "$dir"/*.txt "$dir"/*.md; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    [ "$(wc -c <"$f")" -le 65536 ] || continue
    name=${f##*/}
    name=${name%.*}
    [ -n "$name" ] || continue
    printf '%s\0%s\0' "$name" "$f"
    tr -d '\000' <"$f"
    printf '\0'
done
