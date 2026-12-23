#!/usr/bin/env bash
# Runs this config in a real window of its own, on a screen nobody sees (Xvfb), with the probes of
# gui.lua, which also press keys, then takes a screenshot. Scratch HOME, empty environment; only the wezterm it started is
# stopped. The builds run at the same time, each on a screen of its own.
#
# Usage examples:
#   ./gui.sh                         every build present
#   ./gui.sh -b wecterm -o /tmp/shot  one build, keep the screenshots in this dir
#   ./gui.sh -n                      print the commands instead of running them
set -u

RESET='\033[0m'; RED='\033[31m'; GREEN='\033[32m'; YELLOW='\033[33m'
ok()   { printf '%b%s%b\n' "$GREEN" "$*" "$RESET"; }
warn() { printf '%b%s%b\n' "$YELLOW" "$*" "$RESET"; }
bad()  { printf '%b%s%b\n' "$RED" "$*" "$RESET"; failed=1; }
die()  { bad "$*" >&2; exit 1; }
usage() { sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

HERE=$(dirname "$(readlink -f "$0")")
WAIT_SECONDS=60
SCREEN=1200x800x24
NO_WINDOW_MANAGER='window::os::x11::connection'
BUILD_NAMES=(installed fork wecterm)
declare -A BUILDS=(
    [installed]=/usr/bin/wezterm-gui
    [fork]=${code_root_dir:-$HOME}/dev/rs/wezterm/target/release/wezterm-gui
    [wecterm]=${code_root_dir:-$HOME}/dev/c/WecTerm/build-rel/bin/wecterm-gui
)

only_build= out= show_cmd= failed=0 pids=()
while [ $# -gt 0 ]; do
    case $1 in
        -h|--help) usage; exit 0 ;;
        -b|--build) only_build=${2,,}; shift ;;
        -o|--out) out=$2; shift ;;
        -n|--show-cmd) show_cmd=1 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done
for tool in Xvfb import xdotool xclip git python3; do command -v "$tool" > /dev/null || die "$tool is not installed"; done
work=$(mktemp -d "${TMPDIR:-/tmp}/wezconf_gui.XXXXXX")
trap 'wait; rm -rf "$work"' EXIT
[ -z "$out" ] || mkdir -p "$out"

wait_for() { # <command...>: until it succeeds, at most WAIT_SECONDS
    for ((i = 0; i < WAIT_SECONDS * 10; i++)); do "$@" && return; sleep 0.1; done
    return 1
}
finished() { # <results> <log>: the probes ran, or the config failed
    grep -qs '^done$' "$1" || grep -qs 'stack traceback' "$2"
}

run_build() ( # <build>, in a subshell: its own traps and exit code
    failed=0 gui_pid= screen_pid=
    home=$work/$1 results=$work/$1.results
    trap 'kill $gui_pid $screen_pid 2>/dev/null; wait' EXIT
    mkdir -p "$home/run" "$home/.wezterm/claude-status" "$home/notes/scripts/bg" && chmod 700 "$home/run"
    git init -q -b main "$home" # the panes' dir: a branch with changes
    # Stands in for the background worker: one answer, dated ahead so it counts for the whole test
    cat > "$home/notes/scripts/bg/wez_bg_tasks.py" <<-'END'
	import json, os, time
	state = {
	    'updated': time.time() + 15,
	    'nvim': {'enabled': True, 'servers': 5, 'stale_servers': 2, 'out_of_date': True},
	    'keyboard': {'enabled': True, 'keychron': True, 'ahk': 0},
	    'claude_usage': {'enabled': True, 'five_hour': {'percent': 6}, 'seven_day': {'percent': 92}, 'attention': 1},
	}
	with open(os.path.expanduser('~/.wezterm/bg-status.json'), 'w') as handle:
	    json.dump(state, handle)
	END
    cmd=(env -i "PATH=$PATH" "HOME=$home" "XDG_RUNTIME_DIR=$home/run" LANG=C.UTF-8 LIBGL_ALWAYS_SOFTWARE=1
        WEZ_NVIM_SERVERS=0 WEZ_BG_TASKS=1 "my_notes_path=$home/notes" "WEZCONF_TEST_OUT=$results")
    gui=("${BUILDS[$1]}" --config-file "$HERE/gui.lua" start --always-new-process)
    if [ -n "$show_cmd" ]; then printf '%q ' "${cmd[@]}" 'DISPLAY=:<n>' "${gui[@]}"; echo; exit; fi

    Xvfb -displayfd 3 -screen 0 "$SCREEN" 3> "$home/display" 2> /dev/null & screen_pid=$!
    wait_for test -s "$home/display" || { bad "$1: no Xvfb"; exit 1; }
    display=:$(cat "$home/display")
    "${cmd[@]}" "DISPLAY=$display" "${gui[@]}" > "$home/log" 2>&1 & gui_pid=$!
    wait_for finished "$results" "$home/log"
    if ! grep -qs '^done$' "$results"; then bad "$1: the probes didn't finish"; tail -20 "$home/log"; exit 1; fi
    sleep 1 # the last message is drawn
    DISPLAY=$display import -window root "${out:-$work}/$1.png" 2> /dev/null
    while read -r line; do bad "$1: $line"; done < <(grep '^FAIL' "$results")
    # Xvfb has no window manager, which wezterm reports as an error
    if grep ERROR "$home/log" | grep -qv "$NO_WINDOW_MANAGER"; then
        bad "$1: errors in the log"; grep -A3 ERROR "$home/log" | grep -v "$NO_WINDOW_MANAGER" | head -20
    fi
    ok "$1: $(grep -c '^ok ' "$results") probes passed${out:+, $out/$1.png}"
    exit "$failed"
)

for build in "${BUILD_NAMES[@]}"; do
    [ -z "$only_build" ] || [ "$only_build" = "$build" ] || continue
    if [ -x "${BUILDS[$build]}" ]; then run_build "$build" > "$work/$build.out" 2>&1 & pids+=($!)
    else warn "$build: not built (${BUILDS[$build]})"; fi
done
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
cat "$work"/*.out
[ -n "$show_cmd" ] || { [ "$failed" = 0 ] && ok "all passed" || bad "something failed"; }
exit "$failed"
