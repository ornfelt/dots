#!/usr/bin/env bash
# space_all.sh - space_disks.sh, space_repos.sh and space_home.sh in a row: the disks with their
# size and free space, then the top 5 dirs in git_check.sh's repos, then the top 5 dirs in $HOME
# (any dir, in a repo or not).
#
# $HOME is du'ed once and the tree handed to the two dir scripts (SPACE_TREE_FILE), so the repos
# under it aren't read twice.
#
#   space_all.sh [-n N] [-a] [-r] [-c] [DIR] [-p DIR]
#
#   -n, --top N     how many dirs each dir list shows (default 5, or $SPACE_ALL_TOP)
#   -a, --nested    plain biggest first in both dir lists (see space_repos.sh / space_home.sh)
#   -r, --root      the last list covers the whole main disk (/) instead of $HOME
#   DIR, -p, --path the dir the last list covers instead of $HOME
#   -c, --show-cmd  print the shell commands of all three instead of running
#   -h, --help      show this help
#
# Usage examples:
# disks, top 5 repo dirs, top 5 dirs in ~:
#   space_all.sh
# top 10 in both lists:
#   space_all.sh -n 10
# the whole main disk for the last list:
#   space_all.sh -r
# all the commands it boils down to:
#   space_all.sh -c
#
# One-liners for the same info: see space_disks.sh, space_repos.sh and space_home.sh, in short
#   df -hT -x tmpfs -x devtmpfs -x efivarfs -x squashfs -x overlay
#   git_check.sh -l | grep '^/' | xargs -d '\n' du -x -B1 2>/dev/null | sort -u | sort -nr | head -n 5 | numfmt --to=iec --field=1
#   du -xh ~ 2>/dev/null | sort -rh | head -n 5

here=$(dirname "$(readlink -f "$0")")
source "$here/space_lib.sh"

usage() { sed -n '3,/^$/s/^# \{0,1\}//p' "$0"; }

SPACE_ALL_TOP_DEFAULT=5

top=${SPACE_ALL_TOP:-$SPACE_ALL_TOP_DEFAULT}
dir_args=()
pass=()
show_cmd=false
dirs=()
while (($# > 0)); do
    case ${1,,} in
        -h|--help|help) usage; exit 0 ;;
        -n|--top) [ $# -ge 2 ] || { write_err "$1 needs a count"; exit 2; }; top=$2; shift ;;
        -a|--nested) dir_args+=(-a) ;;
        -c|--show-cmd) show_cmd=true; pass+=(-c) ;;
        -r|--root) dirs+=(/) ;;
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

start=$SECONDS
"$here/space_disks.sh" "${pass[@]}"
echo

if ! $show_cmd; then
    tmp=$(mktemp -d) || exit 1
    trap 'rm -rf "$tmp"' EXIT
    write_dim "Reading the dir sizes of $(for r in "${roots[@]}"; do tilde "$r"; printf ' '; done)..."
    space_tree "${roots[@]}" > "$tmp/tree"
    export SPACE_TREE_FILE=$tmp/tree
    SPACE_TREE_ROOTS=$(printf '%s\n' "${roots[@]}")
    export SPACE_TREE_ROOTS
    echo
fi

"$here/space_repos.sh" -n "$top" "${dir_args[@]}" "${pass[@]}"
echo
"$here/space_home.sh" -n "$top" "${dir_args[@]}" "${pass[@]}" "${roots[@]}"
$show_cmd || write_dim "\nAll done in $((SECONDS - start))s."
