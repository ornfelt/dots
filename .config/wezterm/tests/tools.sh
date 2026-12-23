#!/usr/bin/env bash
# Tests tools/copy_config.sh and tools/migrate_old_layout.sh on scratch homes and a tmux server of its
# own. Takes about a second.
#
# Usage examples:
#   ./tools.sh                     every case
#   ./tools.sh -o migrate          only the cases whose name contains this text
#   ./tools.sh -v                  show what the tools print
#   ./tools.sh -n                  print the command, don't run it
set -u

RESET='\033[0m'; RED='\033[31m'; GREEN='\033[32m'; GRAY='\033[90m'
ok()  { printf '%b%s%b\n' "$GREEN" "$*" "$RESET"; }
bad() { printf '%b%s%b\n' "$RED" "$*" "$RESET"; failed=1; }
die() { bad "$*" >&2; exit 1; }
usage() { sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

only='' verbose='' show_cmd='' failed=0
while [ $# -gt 0 ]; do
    case $1 in
        -h|--help) usage; exit 0 ;;
        -o|--only) only=${2-}; shift ;;
        -v|--verbose) verbose=1 ;;
        -n|--show-cmd) show_cmd=1 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done
if [ -n "$show_cmd" ]; then
    printf '%q ' "$(readlink -f "$0")" ${only:+--only "$only"} ${verbose:+--verbose}; echo
    exit 0
fi

tools=$(readlink -f "$(dirname "$0")/../tools")
today=$(date +%F)
work=$(mktemp -d "${TMPDIR:-/tmp}/wezconf_tools.XXXXXX")
export TMUX_TMPDIR=$work # never the user's server
unset TMUX
trap 'tmux kill-server 2>/dev/null; rm -rf "$work"' EXIT

run() { # <tool> args...: its exit code in $code, its output in $out
    out=$("$tools/$1" "${@:2}" 2>&1); code=$?
    [ -z "$verbose" ] || printf '%b%s%b\n' "$GRAY" "$out" "$RESET"
}
expect() { # <what> <test command...>
    local what=$1; shift
    "$@" || { bad "$name: $what"; printf '%b%s%b\n' "$GRAY" "$out" "$RESET"; }
}
is_text() { [ "$(cat "$1" 2>/dev/null)" = "$2" ]; } # <file> <content>
gone() { [ ! -e "$1" ]; }
listing() { (cd "$1" && find . -type f -exec sha1sum {} + | sort); } # every file below a dir
same_listing() { [ "$(listing "$1")" = "$2" ]; } # <dir> <listing>

put() { mkdir -p "$(dirname "$1")" && printf '%s' "${2-$1}" > "$1"; } # <file> [content]
new_config() { # <dir>
    local file
    for file in wezterm.lua stylua.toml .luarc.json lua/wezconf/init.lua lua/wezconf/keys/panes.lua tests/run.sh tools/a.sh; do
        put "$1/$file" "$file"
    done
    chmod +x "$1/tools/a.sh"
}
old_config() { # <home>
    local file
    put "$1/.wezterm.lua" main
    for file in status bg_status claude claude_usage nvim_server wezterm-session-manager/session-manager; do
        put "$1/.config/wezterm/$file.lua" "$file"
    done
    put "$1/.config/wezterm/wezterm-session-manager/wezterm_state_coding.json" coding
    put "$1/.config/wezterm/wezterm-session-manager/wezterm_state_my work.json" work
}

declare -A CASES
CASES[copy: a new dir gets the config only]=copy_new
copy_new() {
    new_config "$home/a"; put "$home/a/status.lua"; put "$home/a/other/x"
    run copy_config.sh "$home/a" "$home/b/c"
    expect "exit code $code" [ "$code" = 0 ]
    rm -r "$home/a/status.lua" "$home/a/other"
    expect "not the same files" same_listing "$home/b/c" "$(listing "$home/a")"
    expect "lost the x bit" [ -x "$home/b/c/tools/a.sh" ]
}
CASES[copy: deletes inside lua, tests, tools only]=copy_delete
copy_delete() {
    new_config "$home/a"; new_config "$home/b"
    put "$home/b/lua/wezconf/old/x.lua"; put "$home/b/status.lua" keep; put "$home/b/wezterm-session-manager/s.json" keep
    rm "$home/a/stylua.toml"
    run copy_config.sh --from "$home/a" --to "$home/b"
    expect "lua/wezconf/old is still there" gone "$home/b/lua/wezconf/old"
    expect "deleted a file beside the config" is_text "$home/b/status.lua" keep
    expect "deleted a dir beside the config" is_text "$home/b/wezterm-session-manager/s.json" keep
    expect "deleted a file at the top" [ -f "$home/b/stylua.toml" ]
}
CASES[copy: writes changed files only]=copy_changed_only
copy_changed_only() {
    new_config "$home/a"; new_config "$home/b"
    put "$home/a/lua/wezconf/keys/panes.lua" new
    find "$home/b" -type f -exec touch -d 2020-01-01 {} +
    run copy_config.sh "$home/a" "$home/b"
    expect "the change isn't copied" is_text "$home/b/lua/wezconf/keys/panes.lua" new
    expect "wrote a file that was the same" [ "$(find "$home/b" -type f -newermt 2021-01-01 | wc -l)" = 1 ]
}
CASES[copy: half a config is refused]=copy_half
copy_half() {
    put "$home/a/wezterm.lua"; new_config "$home/b"
    local before; before=$(listing "$home/b")
    run copy_config.sh "$home/a" "$home/b"
    expect "exit code $code" [ "$code" = 1 ]
    expect "changed the target" same_listing "$home/b" "$before"
}
CASES[copy: --list and --show-cmd change nothing]=copy_list
copy_list() {
    new_config "$home/a"; mkdir "$home/b"
    run copy_config.sh -l "$home/a" "$home/b"
    expect "--list wrote" same_listing "$home/b" ''
    run copy_config.sh -n "$home/a" "$home/b"
    expect "--show-cmd wrote" same_listing "$home/b" ''
}

CASES[migrate: the old layout]=migrate_old
migrate_old() {
    old_config "$home"; new_config "$home/.config/wezterm"; put "$home/.wezterm/wezterm.lua" stray
    run migrate_old_layout.sh --home "$home"
    local old=$home/.wezterm/old_config_$today
    expect "exit code $code" [ "$code" = 0 ]
    expect "~/.wezterm.lua is still there" gone "$home/.wezterm.lua"
    expect "a module is still there" gone "$home/.config/wezterm/status.lua"
    expect "the session manager is still there" gone "$home/.config/wezterm/wezterm-session-manager"
    expect "the main file isn't kept" is_text "$old/.wezterm.lua" main
    expect "a module isn't kept" is_text "$old/.config/wezterm/nvim_server.lua" nvim_server
    expect "the stray file isn't kept" is_text "$old/.wezterm/wezterm.lua" stray
    expect "the session isn't kept" is_text "$old/.config/wezterm/wezterm-session-manager/wezterm_state_coding.json" coding
    expect "no session copied" is_text "$home/.wezterm/sessions/wezterm_state_coding.json" coding
    expect "no session with a space copied" is_text "$home/.wezterm/sessions/wezterm_state_my work.json" work
    expect "the new config is changed" is_text "$home/.config/wezterm/wezterm.lua" wezterm.lua
    expect "says nothing about a restart" [ "${out#*Restart wezterm}" != "$out" ]
}
CASES[migrate: twice, then a leftover comes back]=migrate_again
migrate_again() {
    old_config "$home"; new_config "$home/.config/wezterm"
    run migrate_old_layout.sh "$home"
    local before; before=$(listing "$home")
    run migrate_old_layout.sh "$home"
    expect "the second run changed something" same_listing "$home" "$before"
    expect "asks for a restart without a reason" [ "${out#*Restart wezterm}" = "$out" ]
    put "$home/.wezterm.lua" again
    put "$home/.config/wezterm/wezterm-session-manager/wezterm_state_coding.json" older
    run migrate_old_layout.sh "$home"
    expect "the first copy is gone" is_text "$home/.wezterm/old_config_$today/.wezterm.lua" main
    expect "the second isn't kept" is_text "$home/.wezterm/old_config_${today}_2/.wezterm.lua" again
    expect "a saved session is overwritten" is_text "$home/.wezterm/sessions/wezterm_state_coding.json" coding
}
CASES[migrate: half moved]=migrate_half
migrate_half() {
    new_config "$home/.config/wezterm"; put "$home/.config/wezterm/claude.lua" claude
    run migrate_old_layout.sh "$home"
    expect "not moved" is_text "$home/.wezterm/old_config_$today/.config/wezterm/claude.lua" claude
}
CASES[migrate: nothing to do]=migrate_nothing
migrate_nothing() {
    new_config "$home/.config/wezterm"
    run migrate_old_layout.sh "$home"
    expect "exit code $code" [ "$code" = 0 ]
    expect "made ~/.wezterm" gone "$home/.wezterm"
}
CASES[migrate: refused without the new config]=migrate_no_config
migrate_no_config() {
    old_config "$home"; put "$home/.config/wezterm/wezterm.lua"
    local before; before=$(listing "$home")
    run migrate_old_layout.sh "$home"
    expect "exit code $code" [ "$code" = 1 ]
    expect "moved something" same_listing "$home" "$before"
}
CASES[migrate: --list and --show-cmd change nothing]=migrate_list
migrate_list() {
    old_config "$home"; new_config "$home/.config/wezterm"
    local before; before=$(listing "$home")
    run migrate_old_layout.sh -l "$home"
    run migrate_old_layout.sh -n "$home"
    expect "moved something" same_listing "$home" "$before"
}
CASES[migrate: tmux forgets the old file]=migrate_tmux
migrate_tmux() {
    old_config "$home"; new_config "$home/.config/wezterm"
    WEZTERM_CONFIG_FILE=$home/.wezterm.lua WEZTERM_CONFIG_DIR=$home tmux -f /dev/null new-session -d
    run migrate_old_layout.sh "$home"
    expect "WEZTERM_CONFIG_FILE is still set" [ -z "$(tmux show-environment -g WEZTERM_CONFIG_FILE 2>/dev/null)" ]
    tmux set-environment -g WEZTERM_CONFIG_FILE /elsewhere.lua
    put "$home/.wezterm.lua" again
    run migrate_old_layout.sh "$home"
    expect "another config's variable is gone" [ -n "$(tmux show-environment -g WEZTERM_CONFIG_FILE 2>/dev/null)" ]
}

count=0
for name in "${!CASES[@]}"; do
    case $name in *"$only"*) ;; *) continue ;; esac
    count=$((count + 1))
    home="$work/home $count"; mkdir "$home" # with a space
    out='' code=''
    "${CASES[$name]}"
done
[ "$count" -gt 0 ] || die "No case has '$only' in its name"
[ "$failed" = 0 ] && ok "$count cases passed"
exit "$failed"
