#!/bin/sh
# The project you work in, in a terminal window (screen time,
# services/ScreenTime.qml), from the terminal's process: the folder of the
# program running in its shell (claude, nvim, …; the newest one), or the
# shell's own folder when nothing runs there. Named by the git repository
# it's in (a worktree by its main repository's folder, so every worktree of
# one repo counts as one), else by the folder itself; "~" is your home.
# Prints nothing when it can't tell: a terminal with more than one child
# (one process for many windows) or a process that's gone.
#
# pwsh doesn't move its own process when you cd (fish and bash do), so at a
# bare pwsh prompt this sees the folder pwsh started in, unless the profile
# sets [Environment]::CurrentDirectory at each prompt. What you run from it
# starts in the right folder either way.
#   term-project.sh <terminal pid>
pid=$1
case $pid in '' | *[!0-9]*) exit 0 ;; esac

kids() {
    cat /proc/"$1"/task/*/children 2>/dev/null
}

# shellcheck disable=SC2046
set -- $(kids "$pid")
[ $# -eq 1 ] || exit 0
shell=$1
target=$shell
# Only into a shell's children: a terminal started with a program of its
# own (foot -e claude) keeps that program's folder, not its helpers'.
case $(cat /proc/"$shell"/comm 2>/dev/null) in
pwsh | fish | bash | zsh | sh | dash | ksh | mksh | nu | xonsh | elvish | tcsh | csh)
    newest=-1
    # shellcheck disable=SC2046
    for k in $(kids "$shell"); do
        # Field 22 of stat: when it started (after the ") " that ends comm).
        t=$(sed 's/.*) //' /proc/"$k"/stat 2>/dev/null | cut -d' ' -f20)
        case $t in '' | *[!0-9]*) continue ;; esac
        if [ "$t" -gt "$newest" ]; then
            newest=$t
            target=$k
        fi
    done
    ;;
esac

dir=$(readlink /proc/"$target"/cwd 2>/dev/null) || exit 0
[ -n "$dir" ] || exit 0
home=${HOME%/}

name=
d=$dir
while [ -n "$d" ]; do
    if [ -d "$d/.git" ]; then
        name=${d##*/}
        break
    fi
    if [ -f "$d/.git" ]; then
        g=$(sed -n 's/^gitdir: *//p' "$d/.git" 2>/dev/null | head -n 1)
        case $g in
        */.git/worktrees/*)
            main=${g%/.git/worktrees/*}
            name=${main##*/}
            ;;
        esac
        [ -n "$name" ] || name=${d##*/}
        break
    fi
    [ "$d" = "$home" ] && break
    d=${d%/*}
done

if [ -z "$name" ]; then
    if [ "$dir" = "$home" ]; then
        name="~"
    elif [ "$dir" = / ]; then
        name=/
    else
        name=${dir##*/}
    fi
fi
printf '%s\n' "$name"
