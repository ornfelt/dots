#!/usr/bin/env bash
# Writes, prints and checks the revision stamps of the dirs this PC shares with the dotfiles repo: a small
# .dots-revision file at the top of each installed dir, naming the repo commit the dir was last deployed
# from (setup.sh) or synced into (the dots-sync skill, once it committed this PC's copy). The dots-sync
# skill reads them as guidance, never as proof: the diffs decide. The Windows twin is
# my_scripts/dots_stamp.ps1 in windows_dots.
#
#   item     installed dir        repo path         what --check compares
#   claude   ~/.claude            .claude           the files and dirs the repo path has at its top
#   copilot  ~/.copilot           .copilot          the same
#   wezterm  ~/.config/wezterm    .config/wezterm   the same (copy_config's lists)
#   nvim     ~/.config/nvim       .config/nvim      the whole dir
#   lf       ~/.config/lf         .config/lf        the whole dir
#   yazi     ~/.config/yazi       .config/yazi      the whole dir
# alacritty has none: setup.sh keeps this PC's font size in the installed copy and update_dots.sh
# resets the repo's, so the two differ by design. A windows_dots clone (update.sh installs its claude,
# copilot, wezterm and nvim on Linux) is known too: its paths are .claude, .copilot, wezterm and nvim.
#
# The stamp: a legend line, then repo, dir (the repo path), commit (HEAD), dir_commit (the last commit of
# the repo path), how (deploy / collect), dirty (yes: the repo path had uncommitted changes), date and pc.
# It is only written into a dir that is there, and only when a field other than date changes. The repo
# is the clone this script is in, else ~/Downloads/dotfiles, or --repo.
#
# --check compares the installed files with HEAD as git add would see them and leaves out what the repo
# ignores. A stamp from this repo whose commit is an ancestor of HEAD is usable: it then lists the
# commits of the repo path this PC never got and says who changed each file since the stamp:
#   repo changed, new in repo, deleted in repo   the repo did, this PC still has the stamp's version
#   pc changed, new on pc, deleted on pc         this PC did, the repo still has the stamp's version
#   both changed                                 both did (a 3-way merge with the stamp's version as base)
# Without a usable stamp a file only differs, is only on the PC or only in the repo.
#
# Usage examples:
# the stamps of this PC:
#   dots_stamp.sh
#   dots_stamp.sh --show
#
# stamp nvim after a deploy (setup.sh does), a dir after dots-sync committed it:
#   dots_stamp.sh nvim --how deploy
#   dots_stamp.sh --item claude --how collect
#   dots_stamp.sh all --how collect
#
# per dir: the stamp, the commits this PC never got and the files that differ from HEAD:
#   dots_stamp.sh --check
#   dots_stamp.sh wezterm --check --limit 0
#
# against another clone (positional or named), windows_dots' dirs after update.sh:
#   dots_stamp.sh nvim ~/Downloads/dotfiles --check
#   dots_stamp.sh --check --repo "$code_root_dir/dev/x/windows_dots"
#
# print the bash commands of a run instead of running it:
#   dots_stamp.sh nvim --how deploy -n
#   dots_stamp.sh --check --show-cmd

RESET='\033[0m'
RED='\033[31m'
GREEN='\033[32m'
YELLOW='\033[33m'
CYAN='\033[36m'
MAGENTA='\033[35m'
DARKGRAY='\033[90m'

write_ok()       { printf '%b%s%b\n' "$GREEN" "$1" "$RESET"; }
write_err()      { printf '%b%s%b\n' "$RED" "$1" "$RESET" >&2; }
write_warn()     { printf '%b%s%b\n' "$YELLOW" "$1" "$RESET"; }
write_info()     { printf '%b%s%b\n' "$CYAN" "$1" "$RESET"; }
write_info_alt() { printf '%b%s%b\n' "$MAGENTA" "$1" "$RESET"; }
write_dim()      { printf '%b%s%b\n' "$DARKGRAY" "$1" "$RESET"; }
die()            { write_err "$1"; exit "$EXIT_ERROR"; }
usage()          { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; }

STAMP_FILE=.dots-revision
LEGEND='# dots-revision: the dotfiles repo commit this dir was last deployed from or synced into. Guidance for the dots-sync skill, not proof: diffs decide.'
DOTFILES_NAME=dotfiles
WINDOWS_DOTS_NAME=windows_dots
# what a clone has at its top
DOTFILES_MARKERS=(setup.sh update_dots.sh)
WINDOWS_DOTS_MARKERS=(update.ps1 Microsoft.PowerShell_profile.ps1)
DOTFILES_DIR="$HOME/Downloads/dotfiles"
ALL_ITEMS=all
HOWS=(deploy collect)
DATE_KEY=date
DATE_FORMAT='+%Y-%m-%dT%H:%M:%S%:z'
YES=yes
NO=no
UNKNOWN='?'
SHORT_LENGTH=9
DEFAULT_LIMIT=20
EXIT_ERROR=1

# What --check compares of an installed dir: every file in it, or only those inside the entries the repo
# path has at its top (the files and dirs the sync scripts copy by name). A comma separated list of
# entries instead of a scope: only those, on both sides (what a deploy script installs of the item)
SCOPE_WHOLE=whole
SCOPE_TOP=top
ENTRY_SEPARATOR=,

# item, repo path, installed dir below $HOME, scope
DOTFILES_ITEMS=(
    "claude .claude .claude $SCOPE_TOP"
    "copilot .copilot .copilot $SCOPE_TOP"
    "wezterm .config/wezterm .config/wezterm $SCOPE_TOP"
    "nvim .config/nvim .config/nvim $SCOPE_WHOLE"
    "lf .config/lf .config/lf $SCOPE_WHOLE"
    "yazi .config/yazi .config/yazi $SCOPE_WHOLE"
)
WINDOWS_DOTS_ITEMS=(
    "claude .claude .claude hooks${ENTRY_SEPARATOR}keybindings.json"
    "copilot .copilot .copilot $SCOPE_TOP"
    "wezterm wezterm .config/wezterm $SCOPE_TOP"
    "nvim nvim .config/nvim $SCOPE_WHOLE"
)

# --check's words for a file that differs (see the header)
LABEL_DIFFERS='differs'
LABEL_PC_ONLY='only on pc'
LABEL_REPO_ONLY='only in repo'
LABEL_REPO_CHANGED='repo changed'
LABEL_REPO_NEW='new in repo'
LABEL_REPO_DELETED='deleted in repo'
LABEL_PC_CHANGED='pc changed'
LABEL_PC_NEW='new on pc'
LABEL_PC_DELETED='deleted on pc'
LABEL_BOTH_CHANGED='both changed'

# --- helpers -------------------------------------------------------------------------------------

git_repo() { git -C "$repo_dir" -c core.quotePath=false "$@"; }

short() { printf '%s' "${1:0:$SHORT_LENGTH}"; }

quote() { printf "'%s'" "${1//\'/\'\\\'\'}"; }

# true when the dir is a clone with all the given markers at its top
has_markers() {
    local dir=$1 marker
    shift
    for marker in "$@"; do [ -e "$dir/$marker" ] || return 1; done
}

# the stamp's lines, in their order
stamp_lines() { # <repo path>
    local dir_commit dirty=$NO
    dir_commit=$(git_repo log -1 --format=%H -- "$1")
    [ -n "$(git_repo status --porcelain -- "$1")" ] && dirty=$YES
    printf '%s\n' "$LEGEND" "repo=$repo_name" "dir=$1" "commit=$head_commit" "dir_commit=${dir_commit:-$UNKNOWN}" \
        "how=$how" "dirty=$dirty" "$DATE_KEY=$(date "$DATE_FORMAT")" "pc=$(uname -n)"
}

# the lines of a stamp that count for a rewrite: every one but the date
stamp_body() { tr -d '\r' | grep -v "^$DATE_KEY="; }

# REPLY = a field of a stamp file
stamp_field() { # <file> <key>
    REPLY=$(tr -d '\r' < "$1" | sed -n "s/^$2=//p" | head -n 1)
}

# path below the repo path -> blob, of a commit, into the named associative array
tree_blobs() { # <array name> <rev> <repo path>
    local -n blobs=$1
    local meta rel mode type sha
    while IFS=$'\t' read -r meta rel; do
        read -r mode type sha <<< "$meta"
        [ "$type" = blob ] && [[ $rel == "$3"/* ]] && blobs[${rel#"$3"/}]=$sha
    done < <(git_repo ls-tree -r --full-tree "$2" -- "$3")
}

# every file below an installed dir, relative: not the stamp, .git dirs or linked dirs (the sync
# scripts skip those), and with tops only inside those top entries
installed_files() { # <dir> [<top>...]
    local dir=$1 file rel
    shift
    local -A tops=()
    local top
    for top in "$@"; do tops[$top]=1; done
    while IFS= read -r file; do
        rel=${file#"$dir"/}
        [ "$rel" = "$STAMP_FILE" ] && continue
        [ $# -eq 0 ] || [ -n "${tops[${rel%%/*}]-}" ] || continue
        printf '%s\n' "$rel"
    done < <(find "$dir" -mindepth 1 \( -name .git -type d -prune \) -o -type f -print)
}

print_limited() { # <what> <line>...
    local what=$1 shown=0 line
    shift
    for line in "$@"; do
        if [ "$limit" -gt 0 ] && [ "$shown" -ge "$limit" ]; then
            write_dim "    ... $(( $# - shown )) more $what (--limit 0 lists all)"
            return
        fi
        printf '    %s\n' "$line"
        shown=$((shown + 1))
    done
}

# --- the actions ---------------------------------------------------------------------------------

write_stamp() { # <item> <repo path> <installed dir>
    local file="$3/$STAMP_FILE" new
    new=$(stamp_lines "$2")
    local commit dirty
    commit=$(sed -n 's/^commit=//p' <<< "$new")
    dirty=$(sed -n 's/^dirty=//p' <<< "$new")
    if [ -f "$file" ] && [ "$(stamp_body < "$file")" = "$(stamp_body <<< "$new")" ]; then
        write_dim "$1: stamp unchanged, $(short "$commit") ($how, dirty=$dirty)"
        return
    fi
    printf '%s\n' "$new" > "$file" || { write_err "$1: can't write $file"; return 1; }
    write_ok "$1: stamped $(short "$commit") ($how, dirty=$dirty) in $3"
}

show_stamp() { # <item> <installed dir>
    local file="$2/$STAMP_FILE" line
    if [ ! -f "$file" ]; then
        write_warn "$1: no stamp in $2"
        return
    fi
    write_info "$1: $file"
    while IFS= read -r line; do
        [[ $line == \#* ]] || printf '  %s\n' "$line"
    done < <(tr -d '\r' < "$file")
}

check_item() { # <item> <repo path> <installed dir> <scope>
    local name=$1 path=$2 installed=$3 scope=$4
    # Git for Windows (a run in Git Bash) reads the paths given on stdin as C:/..., never /c/...
    if command -v cygpath > /dev/null; then installed=$(cygpath -m "$installed"); fi
    local file="$installed/$STAMP_FILE" usable='' why='' commit='' stamp_dirty='' REPLY
    if [ ! -f "$file" ]; then
        why='no stamp'
    else
        local stamp_repo stamp_dir stamp_how stamp_date stamp_pc
        stamp_field "$file" repo; stamp_repo=$REPLY
        stamp_field "$file" dir; stamp_dir=$REPLY
        stamp_field "$file" commit; commit=$REPLY
        stamp_field "$file" how; stamp_how=$REPLY
        stamp_field "$file" dirty; stamp_dirty=$REPLY
        stamp_field "$file" "$DATE_KEY"; stamp_date=$REPLY
        stamp_field "$file" pc; stamp_pc=$REPLY
        printf '  stamp   %s (%s %s on %s, dirty=%s)\n' "$(short "$commit")" "$stamp_how" "$stamp_date" "$stamp_pc" "$stamp_dirty"
        if [ "$stamp_repo" != "$repo_name" ]; then
            why="stamped from $stamp_repo, not $repo_name"
        elif [ "$stamp_dir" != "$path" ]; then
            why="a stamp of $stamp_dir, not $path"
        elif ! git_repo cat-file -e "$commit^{commit}" 2>/dev/null; then
            why="$commit is not in this clone (not fetched yet?)"
        elif ! git_repo merge-base --is-ancestor "$commit" HEAD; then
            why="$(short "$commit") is not an ancestor of HEAD (rebased or dropped)"
        else
            usable=1
        fi
    fi

    local head_dir
    head_dir=$(git_repo log -1 --format=%H -- "$path")
    printf '  HEAD    %s (%s last changed in %s)\n' "$(short "$head_commit")" "$path" "$(short "${head_dir:-$UNKNOWN}")"
    [ -z "$(git_repo status --porcelain -- "$path")" ] ||
        write_warn "  $path has uncommitted changes in the repo (compared with HEAD)"

    local -A head_blobs=() base_blobs=()
    if [ -n "$usable" ]; then
        local -a missed
        mapfile -t missed < <(git_repo log --oneline "$commit..HEAD" -- "$path")
        if [ ${#missed[@]} -gt 0 ]; then
            write_warn "  behind  ${#missed[@]} commit(s) of $path this PC never got:"
            print_limited 'commit(s)' "${missed[@]}"
        else
            write_ok "  usable  no commit of $path since the stamp"
        fi
        [ "$stamp_dirty" != "$YES" ] ||
            write_warn "  the stamp was written with uncommitted changes in $path: who changed what may be off"
        tree_blobs base_blobs "$commit" "$path"
    else
        write_warn "  no usable stamp, only the diffs below: $why"
    fi

    tree_blobs head_blobs HEAD "$path"
    local -a tops=()
    local rel
    if [ "$scope" = "$SCOPE_TOP" ]; then
        local -A seen_tops=()
        for rel in "${!head_blobs[@]}"; do seen_tops[${rel%%/*}]=1; done
        tops=("${!seen_tops[@]}")
    elif [ "$scope" != "$SCOPE_WHOLE" ]; then
        IFS=$ENTRY_SEPARATOR read -r -a tops <<< "$scope"
        local -A listed=()
        for rel in "${tops[@]}"; do listed[$rel]=1; done
        for rel in "${!head_blobs[@]}"; do [ -n "${listed[${rel%%/*}]-}" ] || unset 'head_blobs[$rel]'; done
        for rel in "${!base_blobs[@]}"; do [ -n "${listed[${rel%%/*}]-}" ] || unset 'base_blobs[$rel]'; done
    fi
    if [ "$scope" != "$SCOPE_WHOLE" ]; then
        if [ ${#tops[@]} -eq 0 ]; then
            write_warn "  the repo has no $path at HEAD: nothing to compare"
            return
        fi
    fi
    local -a on_pc pc_only=() hashed=()
    mapfile -t on_pc < <(installed_files "$installed" "${tops[@]}")
    local -A pc_seen=()
    for rel in "${on_pc[@]}"; do
        pc_seen[$rel]=1
        if [ -n "${head_blobs[$rel]+x}" ]; then hashed+=("$rel"); else pc_only+=("$rel"); fi
    done

    # the PC's own files that the repo ignores are no difference
    if [ ${#pc_only[@]} -gt 0 ]; then
        local -A ignored=()
        local found
        while IFS= read -r found; do ignored[${found#"$path"/}]=1; done < <(for rel in "${pc_only[@]}"; do printf '%s/%s\n' "$path" "$rel"; done | git_repo check-ignore --stdin)
        for rel in "${pc_only[@]}"; do [ -n "${ignored[$rel]-}" ] || hashed+=("$rel"); done
    fi

    # a PC file's blobs, both ways: it is a blob when either one is
    local -a full=() filtered=() raw=()
    for rel in "${hashed[@]}"; do full+=("$installed/$rel"); done
    if [ ${#full[@]} -gt 0 ]; then
        mapfile -t filtered < <(printf '%s\n' "${full[@]}" | git_repo hash-object --stdin-paths)
        mapfile -t raw < <(printf '%s\n' "${full[@]}" | git_repo hash-object --no-filters --stdin-paths)
        if [ ${#filtered[@]} -ne ${#full[@]} ] || [ ${#raw[@]} -ne ${#full[@]} ]; then
            write_err "  git hash-object could not read every file of $installed"
            return
        fi
    fi

    local -a lines=()
    local i label in_head head_blob base_blob pc_same repo_same
    for i in "${!hashed[@]}"; do
        rel=${hashed[$i]}
        head_blob=${head_blobs[$rel]-}
        base_blob=${base_blobs[$rel]-}
        in_head=${head_blobs[$rel]+x}
        if [ -n "$in_head" ] && { [ "${filtered[$i]}" = "$head_blob" ] || [ "${raw[$i]}" = "$head_blob" ]; }; then continue; fi
        if [ -z "$usable" ]; then
            label=$LABEL_PC_ONLY
            [ -n "$in_head" ] && label=$LABEL_DIFFERS
        elif [ -z "${base_blobs[$rel]+x}" ]; then
            label=$LABEL_PC_NEW
            [ -n "$in_head" ] && label=$LABEL_BOTH_CHANGED
        else
            pc_same='' repo_same=''
            { [ "${filtered[$i]}" = "$base_blob" ] || [ "${raw[$i]}" = "$base_blob" ]; } && pc_same=1
            [ -n "$in_head" ] && [ "$head_blob" = "$base_blob" ] && repo_same=1
            if [ -n "$repo_same" ]; then label=$LABEL_PC_CHANGED
            elif [ -n "$pc_same" ] && [ -n "$in_head" ]; then label=$LABEL_REPO_CHANGED
            elif [ -n "$pc_same" ]; then label=$LABEL_REPO_DELETED
            else label=$LABEL_BOTH_CHANGED; fi
        fi
        lines+=("$(printf '%-16s %s' "$label" "$rel")")
    done
    for rel in "${!head_blobs[@]}"; do
        [ -n "${pc_seen[$rel]-}" ] && continue
        if [ -z "$usable" ]; then
            label=$LABEL_REPO_ONLY
        elif [ -z "${base_blobs[$rel]+x}" ]; then
            label=$LABEL_REPO_NEW
        elif [ "${head_blobs[$rel]}" = "${base_blobs[$rel]}" ]; then
            label=$LABEL_PC_DELETED
        else
            label=$LABEL_BOTH_CHANGED
        fi
        lines+=("$(printf '%-16s %s' "$label" "$rel")")
    done

    if [ ${#lines[@]} -gt 0 ]; then
        write_warn "  differ  ${#lines[@]} file(s) from HEAD:"
        mapfile -t lines < <(printf '%s\n' "${lines[@]}" | LC_ALL=C sort)
        print_limited 'file(s)' "${lines[@]}"
    else
        write_ok "  same    as HEAD"
    fi
}

# --- --show-cmd ----------------------------------------------------------------------------------

show_commands() { # <item spec>...
    local spec name path dir scope installed file q_path q_file top
    printf '# %s\n' "$invocation"
    printf 'repo=%s\n' "$(quote "$repo_dir")"
    for spec in "$@"; do
        read -r name path dir scope <<< "$spec"
        installed="$HOME/$dir"
        if [ ! -d "$installed" ]; then
            printf '# %s: not on this PC\n' "$name"
            continue
        fi
        q_path=$(quote "$path")
        file="$installed/$STAMP_FILE"
        q_file=$(quote "$file")
        printf '# %s: %s\n' "$name" "$installed"
        if [ -n "$how" ]; then
            printf 'dir_commit=$(git -C "$repo" log -1 --format=%%H -- %s); dir_commit=${dir_commit:-%s}\n' "$q_path" "$UNKNOWN"
            printf 'if [ -n "$(git -C "$repo" status --porcelain -- %s)" ]; then dirty=%s; else dirty=%s; fi\n' "$q_path" "$YES" "$NO"
            printf 'new=$(printf '"'%%s\\\\n'"' %s %s %s "commit=$(git -C "$repo" rev-parse HEAD)" "dir_commit=$dir_commit" %s "dirty=$dirty" "%s=$(date %s)" "pc=$(uname -n)")\n' \
                "$(quote "$LEGEND")" "$(quote "repo=$repo_name")" "$(quote "dir=$path")" "$(quote "how=$how")" "$DATE_KEY" "$(quote "$DATE_FORMAT")"
            printf '[ "$(grep -v '"'^%s='"' %s 2>/dev/null)" = "$(grep -v '"'^%s='"' <<< "$new")" ] || printf '"'%%s\\\\n'"' "$new" > %s\n' \
                "$DATE_KEY" "$q_file" "$DATE_KEY" "$q_file"
        elif [ -n "$check" ]; then
            printf 'cat %s\n' "$q_file"
            printf 'commit=$(sed -n '"'s/^commit=//p'"' %s)\n' "$q_file"
            printf 'git -C "$repo" rev-parse HEAD; git -C "$repo" status --porcelain -- %s\n' "$q_path"
            printf 'git -C "$repo" merge-base --is-ancestor "$commit" HEAD && echo "an ancestor of HEAD" || echo "not an ancestor of HEAD"\n'
            printf 'git -C "$repo" log --oneline%s "$commit..HEAD" -- %s\n' "$([ "$limit" -gt 0 ] && printf ' -n %s' "$limit")" "$q_path"
            printf 'git -C "$repo" diff --name-status "$commit" HEAD -- %s   # what the repo changed since the stamp\n' "$q_path"
            printf 'tmp=$(mktemp -d); git -C "$repo" archive HEAD %s | tar -x -C "$tmp"\n' "$q_path"
            if [ "$scope" != "$SCOPE_WHOLE" ]; then
                local -a entries
                if [ "$scope" = "$SCOPE_TOP" ]; then
                    mapfile -t entries < <(git_repo ls-tree --name-only HEAD "$path/")
                    entries=("${entries[@]#"$path"/}")
                else
                    IFS=$ENTRY_SEPARATOR read -r -a entries <<< "$scope"
                fi
                for top in "${entries[@]}"; do
                    printf 'git diff --no-index --name-status "$tmp"/%s %s   # the stamp and what the repo ignores are left out by the script\n' \
                        "$(quote "$path/$top")" "$(quote "$installed/$top")"
                done
            else
                printf 'git diff --no-index --name-status "$tmp"/%s %s   # the stamp and what the repo ignores are left out by the script\n' \
                    "$q_path" "$(quote "$installed")"
            fi
        else
            printf 'cat %s\n' "$q_file"
        fi
    done
}

# --- main ----------------------------------------------------------------------------------------

item=$ALL_ITEMS repo='' how='' show='' check='' limit=$DEFAULT_LIMIT show_cmd=''
invocation="dots_stamp.sh $*"
known_items=" $ALL_ITEMS "
for spec in "${DOTFILES_ITEMS[@]}"; do known_items+="${spec%% *} "; done
while [ $# -gt 0 ]; do
    case $1 in
        -i|--item) item=${2-}; shift ;;
        -r|--repo) repo=${2-}; shift ;;
        --how) how=${2-}; shift ;;
        -s|--show) show=1 ;;
        -c|--check) check=1 ;;
        -l|--limit) limit=${2-}; shift ;;
        -n|--show-cmd) show_cmd=1 ;;
        -h|--help) usage; exit 0 ;;
        -*) die "Unknown option: $1 (see --help)" ;;
        *)
            # an item's name, else the repo dir
            if [[ $known_items == *" ${1,,} "* ]]; then item=$1; else repo=$1; fi ;;
    esac
    shift
done
item=${item,,} how=${how,,}

[[ $limit =~ ^[0-9]+$ ]] || die "--limit takes a number (0 = all), not $limit"
if [ -n "$how" ] && [[ " ${HOWS[*]} " != *" $how "* ]]; then die "--how is ${HOWS[*]// / or }, not $how"; fi
actions=0
for action in "$how" "$show" "$check"; do [ -z "$action" ] || actions=$((actions + 1)); done
[ "$actions" -le 1 ] || die "Give one of --how, --show and --check (see --help)"
[ "$actions" -eq 1 ] || show=1

if [ -z "$repo" ]; then
    script_repo=$(git -C "$(dirname "$(readlink -f "$0")")" rev-parse --show-toplevel 2>/dev/null)
    if [ -n "$script_repo" ] && has_markers "$script_repo" "${DOTFILES_MARKERS[@]}"; then repo=$script_repo; else repo=$DOTFILES_DIR; fi
fi
repo_dir=$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null) || die "$repo is not a git repo"
if has_markers "$repo_dir" "${DOTFILES_MARKERS[@]}"; then
    repo_name=$DOTFILES_NAME
    items=("${DOTFILES_ITEMS[@]}")
elif has_markers "$repo_dir" "${WINDOWS_DOTS_MARKERS[@]}"; then
    repo_name=$WINDOWS_DOTS_NAME
    items=("${WINDOWS_DOTS_ITEMS[@]}")
else
    die "$repo_dir has neither ${DOTFILES_MARKERS[*]} nor ${WINDOWS_DOTS_MARKERS[*]}: not a clone of $DOTFILES_NAME or $WINDOWS_DOTS_NAME"
fi

selected=()
for spec in "${items[@]}"; do
    [ "$item" = "$ALL_ITEMS" ] || [ "${spec%% *}" = "$item" ] && selected+=("$spec")
done
[ ${#selected[@]} -gt 0 ] || die "$repo_name has no $item here (items: $ALL_ITEMS $(printf '%s ' "${items[@]%% *}"))"

if [ -n "$show_cmd" ]; then
    show_commands "${selected[@]}"
    exit 0
fi

head_commit=$(git_repo rev-parse HEAD 2>/dev/null) || die "$repo_dir has no HEAD"
status=0
for spec in "${selected[@]}"; do
    read -r name path dir scope <<< "$spec"
    installed="$HOME/$dir"
    if [ ! -d "$installed" ]; then
        write_dim "$name: not on this PC ($installed)"
        continue
    fi
    if [ -n "$how" ]; then
        write_stamp "$name" "$path" "$installed" || status=$EXIT_ERROR
    elif [ -n "$check" ]; then
        write_info_alt "$name: $installed <-> $path in $repo_dir"
        check_item "$name" "$path" "$installed" "$scope"
    else
        show_stamp "$name" "$installed"
    fi
done
exit "$status"
