#!/usr/bin/env bash
# Moves the wezterm config that this one replaced out of the way. wezterm reads ~/.wezterm.lua before
# ~/.config/wezterm/wezterm.lua, so as long as the old file is there, it wins. Every script that installs
# the config runs this, so a leftover that comes back is caught too. Nothing is deleted or overwritten:
#   - ~/.wezterm.lua, its modules in ~/.config/wezterm and a stray ~/.wezterm/wezterm.lua move to
#     ~/.wezterm/old_config_<date>/, at the same place below it as below the home dir
#   - saved sessions are copied to ~/.wezterm/sessions, except those it has already
# To go back: move them to where they were, and run no install script.
#
# Usage examples:
#   ./migrate_old_layout.sh                  this user's home dir
#   ./migrate_old_layout.sh /tmp/some_home   another one, also as --home <dir>
#   ./migrate_old_layout.sh -l               only list what would move
#   ./migrate_old_layout.sh -n               print the command, don't run it
set -u

RESET='\033[0m'; RED='\033[31m'; GREEN='\033[32m'; YELLOW='\033[33m'; GRAY='\033[90m'
ok()     { printf '%b%s%b\n' "$GREEN" "$*" "$RESET"; }
warn()   { printf '%b%s%b\n' "$YELLOW" "$*" "$RESET"; }
detail() { printf '%b  %s%b\n' "$GRAY" "$*" "$RESET"; }
die()    { printf '%b%s%b\n' "$RED" "$*" "$RESET" >&2; exit 1; }
usage()  { sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

CONFIG_DIR=.config/wezterm
STATE_DIR=.wezterm
OLD_MAIN=.wezterm.lua
OLD_SESSIONS=$CONFIG_DIR/wezterm-session-manager
SESSION_FILES='wezterm_state_*.json'
# The main file first: cut off halfway, the new config is in charge already
OLD_FILES=(
    "$OLD_MAIN"
    "$CONFIG_DIR"/{status,bg_status,claude,claude_usage,nvim_server}.lua
    "$OLD_SESSIONS"
    "$STATE_DIR/wezterm.lua"
)
NEEDED=(wezterm.lua lua/wezconf/init.lua) # without these there is no config to switch to

home='' list_only='' show_cmd=''
while [ $# -gt 0 ]; do
    case $1 in
        -h|--help) usage; exit 0 ;;
        -H|--home) home=${2-}; shift ;;
        -l|--list) list_only=1 ;;
        -n|--show-cmd) show_cmd=1 ;;
        -*) die "Unknown option: $1 (see --help)" ;;
        *) home=$1 ;;
    esac
    shift
done
home=${home:-$HOME}
if [ -n "$show_cmd" ]; then
    printf '%q ' "$(readlink -f "$0")" --home "$home"
    echo "${list_only:+--list}"
    exit 0
fi

found=()
for file in "${OLD_FILES[@]}"; do
    if [ -e "$home/$file" ] || [ -L "$home/$file" ]; then found+=("$file"); fi
done
if [ ${#found[@]} = 0 ]; then
    ok "No old wezterm config in $home"
    exit 0
fi
for file in "${NEEDED[@]}"; do
    [ -f "$home/$CONFIG_DIR/$file" ] || die "$home/$CONFIG_DIR has no $file: the old wezterm config stays in charge"
done

copy_sessions() {
    local file target
    for file in "$home/$OLD_SESSIONS"/$SESSION_FILES; do
        [ -f "$file" ] || continue
        target=$home/$STATE_DIR/sessions/$(basename "$file")
        if [ -e "$target" ]; then detail "$(basename "$file"): in $STATE_DIR/sessions already"; continue; fi
        detail "copy $OLD_SESSIONS/$(basename "$file") to $STATE_DIR/sessions"
        [ -z "$list_only" ] || continue
        mkdir -p "$(dirname "$target")" && cp -p "$file" "$target" || die "Can't write $target: nothing moved"
    done
}

# A tmux server started in a pane of the old config hands WEZTERM_CONFIG_FILE on to every new pane, and
# a wezterm started there would look for the old file only
clear_tmux() {
    local value
    value=$(tmux show-environment -g WEZTERM_CONFIG_FILE 2>/dev/null) || return 0
    [ "$value" = "WEZTERM_CONFIG_FILE=$home/$OLD_MAIN" ] || return 0
    tmux set-environment -gu WEZTERM_CONFIG_FILE
    tmux set-environment -gu WEZTERM_CONFIG_DIR
    detail "tmux: no WEZTERM_CONFIG_FILE any more in new panes"
}

base=$STATE_DIR/old_config_$(date +%F)
old_dir=$base
for ((n = 2; ; n++)); do
    [ -e "$home/$old_dir" ] || break
    old_dir=${base}_$n
done
copy_sessions
for file in "${found[@]}"; do
    detail "move $file to $old_dir"
    [ -z "$list_only" ] || continue
    mkdir -p "$(dirname "$home/$old_dir/$file")" && mv -n -- "$home/$file" "$home/$old_dir/$file" || die "Can't move $home/$file"
done
if [ -n "$list_only" ]; then
    warn "${#found[@]} old file(s) or dir(s) would move to $home/$old_dir"
    exit 0
fi
[ -z "$(command -v tmux)" ] || clear_tmux
ok "The old wezterm config is in $home/$old_dir now"
warn "Restart wezterm: open windows keep the old config, and show an error when they load it again"
