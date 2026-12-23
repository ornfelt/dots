#!/usr/bin/env bash
# Copies this config, and nothing else, from one wezterm dir to another. The setup and sync scripts use
# it both ways, repo to PC and PC to repo, so this is the only list of what belongs to the config.
# What the source no longer has is deleted inside lua/, tests/ and tools/; everything else in the target
# stays. A file that is the same already isn't written: wezterm loads its config again when one is.
#
# Usage examples:
#   ./copy_config.sh ~/Downloads/dotfiles/.config/wezterm ~/.config/wezterm   install it
#   ./copy_config.sh ~/.config/wezterm ~/Downloads/dotfiles/.config/wezterm   collect it
#   ./copy_config.sh --from <dir> --to <dir>                                  the same, named
#   ./copy_config.sh -l <from> <to>                                           only list what would change
#   ./copy_config.sh -v <from> <to>                                           list the files it changes too
#   ./copy_config.sh -n <from> <to>                                           print the command, don't run it
set -u

RESET='\033[0m'; RED='\033[31m'; GREEN='\033[32m'; YELLOW='\033[33m'; GRAY='\033[90m'
ok()     { printf '%b%s%b\n' "$GREEN" "$*" "$RESET"; }
warn()   { printf '%b%s%b\n' "$YELLOW" "$*" "$RESET"; }
detail() { [ -z "$list_only$verbose" ] || printf '%b  %s%b\n' "$GRAY" "$*" "$RESET"; }
die()    { printf '%b%s%b\n' "$RED" "$*" "$RESET" >&2; exit 1; }
usage()  { sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

DIRS=(lua tests tools)
FILES=(wezterm.lua .luarc.json stylua.toml)
NEEDED=(wezterm.lua lua/wezconf/init.lua) # without these a dir isn't the config, or only half of it

same_file() { # <a> <b>
    cmp -s "$1" "$2" || return 1
    if [ -x "$1" ]; then [ -x "$2" ]; else [ ! -x "$2" ]; fi
}

config_files() { # <config dir>: every file of the config in it, relative
    local name
    for name in "${FILES[@]}"; do [ ! -f "$1/$name" ] || echo "$name"; done
    for name in "${DIRS[@]}"; do [ ! -d "$1/$name" ] || (cd "$1" && find "$name" -type f); done
}

copy_changed() {
    local file
    while IFS= read -r file; do
        same_file "$from/$file" "$to/$file" && continue
        changed=$((changed + 1))
        detail "copy $file"
        [ -z "$list_only" ] || continue
        mkdir -p "$(dirname "$to/$file")" && cp --preserve=mode "$from/$file" "$to/$file" || die "Can't write $to/$file"
    done < <(config_files "$from")
}

delete_gone() {
    local file name
    while IFS= read -r file; do
        case $file in */*) ;; *) continue ;; esac # only inside DIRS
        [ ! -e "$from/$file" ] || continue
        changed=$((changed + 1))
        detail "delete $file"
        [ -n "$list_only" ] || rm -f -- "$to/$file"
    done < <(config_files "$to")
    [ -z "$list_only" ] || return 0
    for name in "${DIRS[@]}"; do [ ! -d "$to/$name" ] || find "$to/$name" -type d -empty -delete; done
}

# In a function, called on the last line: bash has read the whole script before a copy replaces it
main() {
    local dirs=() show_cmd='' name
    from='' to='' list_only='' verbose='' changed=0
    while [ $# -gt 0 ]; do
        case $1 in
            -h|--help) usage; exit 0 ;;
            -f|--from) from=${2-}; shift ;;
            -t|--to) to=${2-}; shift ;;
            -l|--list) list_only=1 ;;
            -v|--verbose) verbose=1 ;;
            -n|--show-cmd) show_cmd=1 ;;
            -*) die "Unknown option: $1 (see --help)" ;;
            *) dirs+=("$1") ;;
        esac
        shift
    done
    [ ${#dirs[@]} -le 2 ] || die "Too many dirs: ${dirs[*]} (see --help)"
    from=${from:-${dirs[0]-}} to=${to:-${dirs[1]-}}
    [ -n "$from" ] && [ -n "$to" ] || die "Give the dir to copy from and the dir to copy to (see --help)"
    from=$(readlink -m -- "$from") to=$(readlink -m -- "$to")
    if [ -n "$show_cmd" ]; then
        printf '%q ' "$(readlink -f "$0")" --from "$from" --to "$to"
        echo "${list_only:+--list}" "${verbose:+--verbose}"
        exit 0
    fi
    [ "$from" != "$to" ] || die "Both dirs are $from"
    for name in "${NEEDED[@]}"; do
        [ -f "$from/$name" ] || die "$from has no $name, so it isn't the whole config: nothing copied"
    done
    copy_changed
    delete_gone
    if [ "$changed" = 0 ]; then ok "The wezterm config in $to is up to date"
    elif [ -n "$list_only" ]; then warn "$changed file(s) of the wezterm config differ in $to"
    else ok "Copied the wezterm config to $to ($changed changed)"; fi
    exit 0
}
main "$@"
