#!/usr/bin/env bash
# space_home.sh - the biggest dirs on the main disk, $HOME by default, with their size and, for
# dirs inside a git repo, whether they're tracked, untracked, gitignored or git data (.git).
#
# Stays on the filesystem of the dir it scans (du -x), so mounted drives (/media, /mnt, a disk
# mounted under $HOME, ...) are skipped. By default big dirs are split into their big subdirs, so
# the list shows where the space really is and no dir is counted twice (see space_lib.sh); a
# gitignored dir or a .git dir is listed whole. -a lists plain biggest first, nested dirs included.
#
#   space_home.sh [-n N] [-a] [-r] [-c] [DIR...] [-p DIR]
#
#   DIR, -p, --path where to look (default $HOME); several can be given
#   -r, --root      the whole main disk (/) instead of $HOME (dirs root can't read are skipped)
#   -n, --top N     how many dirs (default 10, or $SPACE_TOP)
#   -a, --nested    plain biggest first: a dir and its subdirs can all be listed
#   -c, --show-cmd  print shell commands giving the same info instead of running
#   -h, --help      show this help
#
# Usage examples:
# top 10 dirs in $HOME:
#   space_home.sh
# top 20 on the whole main disk:
#   space_home.sh -r -n 20
# a single dir, plain biggest first:
#   space_home.sh -a ~/Downloads
# the commands this run boils down to:
#   space_home.sh -n 5 -c
#
# One-liners for the same info (plain biggest first, like -a):
#   du -xh ~ 2>/dev/null | sort -rh | head -n 20                    # every dir under ~, biggest first
#   du -xh --max-depth=2 ~ 2>/dev/null | sort -rh | head -n 20      # only 2 levels down
#   sudo du -xh --max-depth=3 / 2>/dev/null | sort -rh | head       # the whole main disk
#   du -xsh ~/* ~/.[!.]* 2>/dev/null | sort -rh | head              # just the dirs and files in ~
#   # in a repo? and gitignored / tracked?
#   git -C "$dir" rev-parse --show-toplevel 2>/dev/null && { git -C "$dir" check-ignore -q "$dir" && echo ignored || git -C "$dir" ls-files | head -1; }

source "$(dirname "$(readlink -f "$0")")/space_lib.sh"

usage() { sed -n '3,/^$/s/^# \{0,1\}//p' "$0"; }

top=${SPACE_TOP:-$SPACE_TOP_DEFAULT}
mode=split
show_cmd=false
dirs=()
while (($# > 0)); do
    case ${1,,} in
        -h|--help|help) usage; exit 0 ;;
        -n|--top) [ $# -ge 2 ] || { write_err "$1 needs a count"; exit 2; }; top=$2; shift ;;
        -a|--nested) mode=nested ;;
        -r|--root) dirs+=(/) ;;
        -c|--show-cmd) show_cmd=true ;;
        -p|--path) [ $# -ge 2 ] || { write_err "$1 needs a dir"; exit 2; }; dirs+=("$2"); shift ;;
        -*) write_err "unknown option: $1"; usage >&2; exit 2 ;;
        *) dirs+=("$1") ;;
    esac
    shift
done
space_check_top "$top"
((${#dirs[@]} == 0)) && dirs=("$HOME")
roots=()
for d in "${dirs[@]}"; do
    r=$(realpath -e -- "$d" 2>/dev/null) && [ -d "$r" ] || { write_err "not a dir: $d"; exit 2; }
    roots+=("$r")
done

if $show_cmd; then
    q=$(printf ' %q' "${roots[@]}")
    write_dim "# $(basename "$0") -n $top$( [ "$mode" = nested ] && echo ' -a')$q"
    [ "$mode" = split ] && write_dim "# (the split into big subdirs isn't a one-liner: this lists plain biggest first, like -a)"
    cat <<EOF
for r in$q; do
    find "\$r" -mindepth 1 -maxdepth 1 -xdev -type d -print0 | xargs -0 -r du -x -B1 2>/dev/null
done | sort -nr | head -n $top | while IFS=\$'\t' read -r size dir; do
    if ! repo=\$(git -C "\$dir" rev-parse --show-toplevel 2>/dev/null); then status='no repo'
    elif git -C "\$dir" check-ignore -q "\$dir" 2>/dev/null; then status=ignored
    elif [ -n "\$(git -C "\$dir" ls-files 2>/dev/null | head -1)" ]; then status=tracked
    else status=untracked/.git; fi
    printf '%8s  %-14s %s\n' "\$(numfmt --to=iec "\$size")" "\$status" "\$dir"
done
EOF
    exit 0
fi

tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

start=$SECONDS
printf '%s\n' "${roots[@]}" > "$tmp/roots"
space_tree "${roots[@]}" > "$tmp/tree"
# the repos in it are found by their .git dirs, and only their gitignored dirs are asked from git
space_tree_repos "$tmp/tree" | LC_ALL=C sort -u > "$tmp/repos"
space_ignored_dirs < "$tmp/repos" > "$tmp/ignored"

names=$(for r in "${roots[@]}"; do tilde "$r"; printf ' '; done)
space_select "$tmp/tree" "$tmp/roots" "$tmp/repos" "$tmp/ignored" "$top" "$mode" |
    space_print "Top $top dirs in ${names% } (one disk, mounted drives skipped)"
write_dim "  ($((SECONDS - start))s)"
