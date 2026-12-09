#!/usr/bin/env bash
# space_repos.sh - the biggest dirs inside the repos that git_check.sh checks, with their size and
# whether they're tracked, untracked, gitignored (build / target dirs ...) or git data (.git).
#
# By default big dirs are split into their big subdirs, so the list shows where the space really
# is and no dir is counted twice (see space_lib.sh); a gitignored dir or a .git dir is listed
# whole. -a lists plain biggest first, nested dirs included. Nested repos (PlayerBots in
# mangos-tbc ...) are read once and their dirs belong to the inner repo.
#
#   space_repos.sh [-n N] [-a] [-c] [CATEGORY|DIR...] [-p DIR]
#
#   -n, --top N     how many dirs (default 10, or $SPACE_TOP)
#   -a, --nested    plain biggest first: a dir and its subdirs can all be listed
#   CATEGORY        git_check.sh's categories: all (default), wow, wm, term, dots, other, config
#   DIR, -p, --path a dir to find repos in (up to 4 levels deep), like git_check.sh DIR
#   -c, --show-cmd  print shell commands giving the same info instead of running
#   -h, --help      show this help
#
# Usage examples:
# top 10 dirs in all of git_check's repos:
#   space_repos.sh
# top 25, only the wow repos:
#   space_repos.sh -n 25 wow
# repos under a dir, plain biggest first:
#   space_repos.sh -a ~/Code2/Rust
# the commands this run boils down to:
#   space_repos.sh -n 5 -c
#
# One-liners for the same info (plain biggest first, like -a):
#   # every dir in the repos, biggest first (gitignored ones included):
#   git_check.sh -l | grep '^/' | xargs -d '\n' du -x -B1 2>/dev/null | sort -u | sort -nr | head -n 20 | numfmt --to=iec --field=1
#   # just the top-level dirs of every repo:
#   git_check.sh -l | grep '^/' | while read -r r; do du -xsh "$r"/*/ "$r"/.[!.]*/ 2>/dev/null; done | sort -rh | head
#   # all gitignored dirs of the repos with their size:
#   git_check.sh -l | grep '^/' | while read -r r; do git -C "$r" ls-files -oi --exclude-standard --directory | grep '/$' | sed "s|^|$r/|"; done | xargs -d '\n' du -sh 2>/dev/null | sort -rh | head
#   # is a dir gitignored / tracked?
#   git -C "$dir" check-ignore -q "$dir" && echo ignored ; git -C "$dir" ls-files | head -1   # (a line: tracked)

source "$(dirname "$(readlink -f "$0")")/space_lib.sh"

usage() { sed -n '3,/^$/s/^# \{0,1\}//p' "$0"; }

top=${SPACE_TOP:-$SPACE_TOP_DEFAULT}
mode=split
show_cmd=false
check_args=()
while (($# > 0)); do
    case ${1,,} in
        -h|--help|help) usage; exit 0 ;;
        -n|--top) [ $# -ge 2 ] || { write_err "$1 needs a count"; exit 2; }; top=$2; shift ;;
        -a|--nested) mode=nested ;;
        -c|--show-cmd) show_cmd=true ;;
        -p|--path) [ $# -ge 2 ] || { write_err "$1 needs a dir"; exit 2; }; check_args+=("$2"); shift ;;
        -*) write_err "unknown option: $1"; usage >&2; exit 2 ;;
        *) check_args+=("$1") ;;
    esac
    shift
done
space_check_top "$top"

if $show_cmd; then
    q=$(printf ' %q' "${check_args[@]}")
    write_dim "# $(basename "$0") -n $top$( [ "$mode" = nested ] && echo ' -a')$q"
    [ "$mode" = split ] && write_dim "# (the split into big subdirs isn't a one-liner: this lists plain biggest first, like -a)"
    cat <<EOF
$GIT_CHECK -l$q 2>/dev/null | grep '^/' | while read -r r; do
    find "\$r" -mindepth 1 -maxdepth 1 -type d -print0 | xargs -0 -r du -x -B1 2>/dev/null
done | sort -u | sort -nr | head -n $top | while IFS=\$'\t' read -r size dir; do
    if git -C "\$dir" check-ignore -q "\$dir" 2>/dev/null; then status=ignored
    elif [ -n "\$(git -C "\$dir" ls-files 2>/dev/null | head -1)" ]; then status=tracked
    else status=untracked/.git; fi
    printf '%8s  %-14s %s\n' "\$(numfmt --to=iec "\$size")" "\$status" "\$dir"
done
EOF
    exit 0
fi

tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

# the repos git_check.sh checks (its skip warnings are dropped, they aren't dirs)
"$GIT_CHECK" --list "${check_args[@]}" | while IFS= read -r line; do
    [ -d "$line" ] && realpath -e -- "$line"
done | LC_ALL=C sort -u > "$tmp/listed"
[ ${PIPESTATUS[0]} -eq 2 ] && exit 2
if [ ! -s "$tmp/listed" ]; then
    write_warn "No repos found."
    exit 0
fi

# the outermost repos are the roots; a repo inside another is read with it
awk '{ r[NR] = $0 } END {
    for (i = 1; i <= NR; i++) { inner = 0
        for (j = 1; j <= NR; j++) if (j != i && index(r[i], r[j] "/") == 1) { inner = 1; break }
        if (!inner) print r[i] } }' "$tmp/listed" > "$tmp/roots"
mapfile -t roots < "$tmp/roots"

start=$SECONDS
space_tree "${roots[@]}" > "$tmp/tree"
# nested repos found in the tree (submodules, PlayerBots, ...) count as repos too
{ cat "$tmp/listed"; space_tree_repos "$tmp/tree"; } | LC_ALL=C sort -u > "$tmp/repos"
space_ignored_dirs < "$tmp/repos" > "$tmp/ignored"

space_select "$tmp/tree" "$tmp/roots" "$tmp/repos" "$tmp/ignored" "$top" "$mode" |
    space_print "Top $top dirs in git_check's repos ($(wc -l < "$tmp/listed") listed$( ((${#check_args[@]})) && printf ': %s' "${check_args[*]}"))"
write_dim "  ($((SECONDS - start))s)"
