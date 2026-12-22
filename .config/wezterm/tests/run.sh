#!/usr/bin/env bash
# Tests this config on every wezterm build present: that it loads (a build that can't load a config
# quietly uses the defaults) and the specs. Runs in a scratch HOME with an empty environment, opens
# no window. The builds run at the same time. Compare with the old config: dump.sh -c.
#
# Usage examples:
#   ./run.sh                         everything
#   ./run.sh ~/x/wezterm             the config in another dir (its own tests)
#   ./run.sh -b wecterm              one build
#   ./run.sh -o 'paths: from_uri'    only the specs whose name contains this text
#   ./run.sh -v                      list the specs that pass too
#   ./run.sh -n                      print the commands instead of running them
set -u

RESET='\033[0m'; RED='\033[31m'; GREEN='\033[32m'; YELLOW='\033[33m'; CYAN='\033[36m'
ok()   { printf '%b%s%b\n' "$GREEN" "$*" "$RESET"; }
info() { printf '%b%s%b\n' "$CYAN" "$*" "$RESET"; }
warn() { printf '%b%s%b\n' "$YELLOW" "$*" "$RESET"; }
bad()  { printf '%b%s%b\n' "$RED" "$*" "$RESET"; failed=1; }
die()  { bad "$*" >&2; exit 1; }
usage() { sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

RUN_TIMEOUT=60
LEADER_LINE='^Leader: ' # show-keys prints one only when our config loaded: the defaults have none
BUILD_NAMES=(installed fork wecterm)
declare -A BUILDS=(
    [installed]=/usr/bin/wezterm
    [fork]=${code_root_dir:-$HOME}/dev/rs/wezterm/target/release/wezterm
    [wecterm]=${code_root_dir:-$HOME}/dev/c/WecTerm/build-rel/bin/wecterm
)
CHECK_CONFIG=$(dirname "${BUILDS[wecterm]}")/wecterm-check-config

dir= only_build= only_spec= verbose= show_cmd= failed=0
while [ $# -gt 0 ]; do
    case $1 in
        -h|--help) usage; exit 0 ;;
        -d|--dir) dir=$2; shift ;;
        -b|--build) only_build=${2,,}; shift ;;
        -o|--only) only_spec=$2; shift ;;
        -v|--verbose) verbose=1 ;;
        -n|--show-cmd) show_cmd=1 ;;
        -*) die "Unknown option: $1 (see --help)" ;;
        *) dir=$1 ;;
    esac
    shift
done
dir=$(readlink -f "${dir:-$(dirname "$0")/..}")
[ -f "$dir/wezterm.lua" ] || die "No wezterm.lua in $dir"
work=$(mktemp -d "${TMPDIR:-/tmp}/wezconf_test.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/home"

clean_env() { # NAME=value... command: runs it, or prints it with -n
    local cmd=(env -i "PATH=$PATH" "HOME=$work/home" LANG=C.UTF-8 WEZ_NVIM_SERVERS=0 WEZ_BG_TASKS=0
        "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" "$@")
    if [ -n "$show_cmd" ]; then printf '%q ' "${cmd[@]}"; echo; else timeout "$RUN_TIMEOUT" "${cmd[@]}"; fi
}

test_load() { # <build>
    if [ -n "$show_cmd" ]; then clean_env "${BUILDS[$1]}" --config-file "$dir/wezterm.lua" show-keys; return; fi
    clean_env "${BUILDS[$1]}" --config-file "$dir/wezterm.lua" show-keys > "$work/$1.keys" 2> "$work/$1.log"
    if ! grep -q "$LEADER_LINE" "$work/$1.keys"; then bad "$1: the config doesn't load"; head -20 "$work/$1.log"
    elif grep -q ERROR "$work/$1.log"; then bad "$1: errors while loading"; grep -A5 ERROR "$work/$1.log"
    else ok "$1: loads"; fi
}

test_specs() { # <build>
    local results=$work/results.$1
    clean_env "WEZCONF_TEST_OUT=$results" "WEZCONF_TEST_ONLY=$only_spec" \
        "${BUILDS[$1]}" --config-file "$dir/tests/run.lua" show-keys > "$work/$1.out" 2> "$work/$1.specs.log"
    if [ -n "$show_cmd" ]; then cat "$work/$1.out"; return; fi
    if [ "$(tail -n 1 "$results" 2>/dev/null)" != done ]; then bad "$1: the specs didn't run"; head -20 "$work/$1.specs.log"; return; fi
    [ -z "$verbose" ] || grep '^ok ' "$results"
    while read -r line; do bad "$1: $line"; done < <(grep -v '^ok \|^done$' "$results")
    ok "$1: $(grep -c '^ok ' "$results") specs passed, $(grep -c '^FAIL ' "$results") failed"
}

test_build() ( # <build>, in a subshell: its own exit code
    failed=0
    [ -n "$only_spec" ] || test_load "$1"
    test_specs "$1"
    if [ "$1" = wecterm ] && [ -z "$only_spec" ] && [ -x "$CHECK_CONFIG" ]; then
        clean_env "$CHECK_CONFIG" --config-file "$dir/wezterm.lua" > "$work/check" 2>&1 ||
            { bad "wecterm-check-config refuses it"; cat "$work/check"; }
        [ -z "$show_cmd" ] || cat "$work/check"
    fi
    exit "$failed"
)

info "config $dir"
pids=()
for build in "${BUILD_NAMES[@]}"; do
    [ -z "$only_build" ] || [ "$only_build" = "$build" ] || continue
    if [ ! -x "${BUILDS[$build]}" ]; then warn "$build: not built (${BUILDS[$build]})"; continue; fi
    test_build "$build" > "$work/$build.report" 2>&1 & pids+=($!)
done
[ ${#pids[@]} -gt 0 ] || die "No build to test${only_build:+: $only_build}"
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
cat "$work"/*.report
[ -n "$show_cmd" ] || { [ "$failed" = 0 ] && ok "all passed" || bad "something failed"; }
exit "$failed"
