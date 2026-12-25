#!/usr/bin/env bash
# Dumps what a wezterm config sets up and does (see dump.lua), once per build and per platform
# variant (the other OS and the host rules are faked), or compares it with an older dump.
# Runs in a scratch HOME with an empty environment: nothing of the user's is read or written.
# On Windows it runs in Git Bash, and only the Windows variants unless one is asked for.
#
# Usage examples:
#   ./dump.sh                                      this config, dumps in a temp dir
#   ./dump.sh ../../wezterm_bkp_2026-12-22/run.lua -o ~/baseline      another config
#   ./dump.sh --config ../wezterm.lua -c ~/baseline      diff this config against a dump
#   ./dump.sh -c ~/baseline -s options -s mouse    only the sections that start with these words
#   ./dump.sh -b wecterm -v windows -o /tmp/d      one build, one variant
#   ./dump.sh -t                                   only the times: load, cold and warm tick
#   ./dump.sh -n -v linux                          print the commands instead of running them
#   KEEP_WORK=1 ./dump.sh -v linux                 keep the temp dir with the logs
#
# -c leaves out the differences that are meant: the lines in <dump dir>/accepted.txt, each written
# exactly as in a dump (old or new side), under a comment that says why.
set -u

RESET='\033[0m'; RED='\033[31m'; GREEN='\033[32m'; YELLOW='\033[33m'; CYAN='\033[36m'
ok()   { printf '%b%s%b\n' "$GREEN" "$*" "$RESET"; }
info() { printf '%b%s%b\n' "$CYAN" "$*" "$RESET"; }
warn() { printf '%b%s%b\n' "$YELLOW" "$*" "$RESET"; }
die()  { printf '%b%s%b\n' "$RED" "$*" "$RESET" >&2; exit 1; }
usage() { sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

case $(uname -s) in MINGW*|MSYS*) on_windows=1 ;; *) on_windows='' ;; esac
# A path as a wezterm of this OS takes it: C:/dir, not Git Bash's /c/dir
native() { if [ -n "$on_windows" ]; then cygpath -m "$1"; else echo "$1"; fi; }

HERE=$(native "$(dirname "$(readlink -f "$0")")")
VARIANTS=(linux linux-servers linux-fork windows windows-lenovo2 windows-jonasus windows-work)
[ -z "$on_windows" ] || DEFAULT_VARIANTS=(windows windows-lenovo2 windows-jonasus windows-work)
DEFAULT_VARIANTS=("${DEFAULT_VARIANTS[@]:-${VARIANTS[@]}}")
TIME_RUNS=5
RUN_TIMEOUT=30
WINDOWS_TRIPLE=x86_64-pc-windows-msvc
LINUX_TRIPLE=x86_64-unknown-linux-gnu

code_root=${code_root_dir:-$HOME}
declare -A BUILDS=(
    [installed]=/usr/bin/wezterm
    [fork]=$code_root/dev/rs/wezterm/target/release/wezterm
    [wecterm]=$code_root/dev/c/WecTerm/build-rel/bin/wecterm
)
system_env=() # what a program needs to start at all
if [ -n "$on_windows" ]; then
    BUILDS[installed]=$(cygpath -m "$PROGRAMFILES")/WezTerm/wezterm.exe
    BUILDS[fork]+=.exe
    BUILDS[wecterm]=$code_root/dev/c/WecTerm/build-rel/bin/Release/wecterm.exe
    [ -x "${BUILDS[wecterm]}" ] || BUILDS[wecterm]=$code_root/dev/c/WecTerm/build-rel/bin/wecterm.exe
    for name in SYSTEMROOT SYSTEMDRIVE COMSPEC PATHEXT TEMP TMP PROGRAMFILES; do system_env+=("$name=${!name-}"); done
    export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' MSYS2_ENV_CONV_EXCL='*' # the paths are native already
fi

config= out= compare= only_build= only_variant= times= show_cmd= sections=()
ACCEPTED_FILE=accepted.txt
while [ $# -gt 0 ]; do
    case $1 in
        -h|--help) usage; exit 0 ;;
        -f|--config) config=$2; shift ;;
        -o|--out) out=$2; shift ;;
        -c|--compare) compare=$2; shift ;;
        -b|--build) only_build=${2,,}; shift ;;
        -v|--variant) only_variant=${2,,}; shift ;;
        -s|--section) sections+=("$2"); shift ;;
        -t|--times) times=1 ;;
        -n|--show-cmd) show_cmd=1 ;;
        -*) die "Unknown option: $1 (see --help)" ;;
        *) config=$1 ;;
    esac
    shift
done
config=$(native "$(readlink -f "${config:-$HERE/../wezterm.lua}")")
[ -f "$config" ] || die "No such config: $config"
work=$(native "$(mktemp -d "${TMPDIR:-/tmp}/wezconf_dump.XXXXXX")")
# Kept with -n (the printed commands need it) and with KEEP_WORK=1 (the logs of a failed run)
[ -n "${KEEP_WORK:-}$show_cmd" ] || trap 'rm -rf "$work"' EXIT
out=${out:-$work/out}
mkdir -p "$out"

# ---- fixtures: a clean and a dirty repo, a notes dir, a saved session ----
fixtures=$work/fixtures
make_repo() {
    git init -q -b main "$1" && cd "$1" || exit 1
    git config core.autocrlf false
    git remote add origin git@github.com:tester/demo.git
    mkdir -p "sub dir" && echo one > "sub dir/file"
    git add . && git commit -q -m one && echo two > two && git add . && git commit -q -m two
}
export_git=(GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
    GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
    GIT_AUTHOR_DATE=2026-01-01T12:00:00Z GIT_COMMITTER_DATE=2026-01-01T12:00:00Z)
(export "${export_git[@]}"; make_repo "$fixtures/clean")
cp -r "$fixtures/clean" "$fixtures/dirty" && echo change >> "$fixtures/dirty/two"
commit=$(git -C "$fixtures/clean" rev-parse --short=8 HEAD~1)
mkdir -p "$fixtures/notes/scripts/bg" "$fixtures/home/.wezterm/claude-status"
echo '# not run' > "$fixtures/notes/scripts/bg/wez_bg_tasks.py"
mkdir "$fixtures/bin" && touch "$fixtures/bin/firefox-esr" # what os.getenv('PATH') finds
printf 'remember\n  the milk\n' > "$fixtures/notes/status_msg.txt"
session='{"name":"coding","saved_at":"2026-01-01 12:00","tabs":[
 {"is_active":false,"panes":[
  {"index":0,"is_active":false,"left":0,"top":0,"width":60,"height":40,"cwd":"file://host/srv/a b","tty":"/usr/bin/zsh","argv":["zsh"]},
  {"index":1,"is_active":true,"left":61,"top":0,"width":59,"height":20,"cwd":"file://host/srv/c#","tty":"/usr/bin/nvim","argv":["nvim"]},
  {"index":2,"is_active":false,"left":61,"top":21,"width":59,"height":19,"cwd":"file://host/srv","tty":"/usr/bin/less","argv":["less","it'"'"'s.txt"]}]},
 {"is_active":true,"panes":[
  {"index":0,"is_active":true,"left":0,"top":0,"width":120,"height":40,"cwd":"file:///C:/Users/tester","tty":"nil"}]}]}'
# The old config's session dirs (Linux, Windows) and the new one's
for dir in .config/wezterm/wezterm-session-manager .wezterm/wezterm-session-manager .wezterm/sessions; do
    mkdir -p "$fixtures/home/$dir" && echo "$session" > "$fixtures/home/$dir/wezterm_state_coding.json"
done

# ---- one process per build and variant ----
fake_env() { # <variant>: NAME=value lines for os.getenv
    local windows="HOME=
USERPROFILE=$2
USERNAME=tester
COMPUTERNAME=PC
LOCALAPPDATA=$2/AppData/Local"
    echo "PATH=$fixtures/bin"
    # On Windows wezterm puts the user's variables of the registry over its environment
    echo "my_notes_path=$fixtures/notes"
    echo code_root_dir=
    case $1 in
        linux) ;;
        linux-servers) echo WEZ_ENABLE_ON_LINUX=1 ;;
        linux-fork) echo WEZTERM_EXECUTABLE=/x/dev/rs/wezterm/target/release/wezterm-gui ;;
        windows) echo "$windows"; echo USERDOMAIN=PC ;;
        windows-lenovo2) echo "$windows"; echo USERDOMAIN=LENOVO2 ;;
        windows-jonasus) echo "$windows"; echo USERDOMAIN=JONASUS ;;
        # A work PC: the name in the prompt is the middle part of the user name
        windows-work) echo "$windows"; echo USERDOMAIN=SOMECORP; echo USERNAME=x-tester-1; echo COMPUTERNAME=DEVPC1 ;;
    esac
}

run_dump() { # <build> <variant> <mode> <result file>
    local home=$work/$1-$2-$3/home triple=$LINUX_TRIPLE
    [[ $2 == windows* ]] && triple=$WINDOWS_TRIPLE
    local cmd=(env -i "PATH=$PATH" "HOME=$home" USER=tester LANG=C.UTF-8 TZ=UTC "my_notes_path=$fixtures/notes"
        "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" GIT_CONFIG_GLOBAL=/dev/null "${system_env[@]}"
        "WEZCONF_DUMP_TARGET=$config" "WEZCONF_DUMP_OUT=$4" "WEZCONF_DUMP_MODE=$3" "WEZCONF_DUMP_COMMIT=$commit"
        "WEZCONF_DUMP_FIXTURES=$fixtures" "WEZCONF_DUMP_ENV=$(fake_env "$2" "$home")"
        "WEZCONF_DUMP_TRIPLE=$triple"
        timeout "$RUN_TIMEOUT" "${BUILDS[$1]}" --config-file "$HERE/dump.lua" show-keys)
    rm -rf "$home" && mkdir -p "$(dirname "$home")" && cp -r "$fixtures/home" "$home"
    if [ -n "$show_cmd" ]; then printf '%q ' "${cmd[@]}"; echo; return; fi
    "${cmd[@]}" > "$home/../log" 2>&1
    # A config error doesn't change the exit code; the result file is the proof
    [ -s "$4" ] || { warn "$1 $2: no result"; grep -m1 -A12 ERROR "$home/../log"; return 1; } >&2
    [ "$3" = dump ] || return 0
    { echo; echo "== files written"
      (cd "$home" && find . -type f ! -name bg-status.json ! -name pc-remote-status.json ! -name new_wez_dir.txt ! -name wezterm_keybinds.txt | LC_ALL=C sort | while read -r file; do
          cmp -s "$file" "$fixtures/home/$file" && continue
          echo "$file: $(tr -d '\r' < "$file" | tr '\n' '~')" # Windows writes \r\n
      done); } >> "$4"
    sed -i "s#\r\$##; s#$home#<home>#g; s#$fixtures#<fixtures>#g; s#$(basename "$work")#<work>#g" "$4"
}

builds=() variants=()
for build in installed fork wecterm; do
    [ -z "$only_build" ] || [ "$only_build" = "$build" ] || continue
    [ -x "${BUILDS[$build]}" ] && builds+=("$build") || warn "$build: not built (${BUILDS[$build]})"
done
for variant in "${VARIANTS[@]}"; do
    if [ -n "$only_variant" ]; then [ "$only_variant" = "$variant" ] || continue
    else [[ " ${DEFAULT_VARIANTS[*]} " == *" $variant "* ]] || continue; fi
    variants+=("$variant")
done
[ ${#builds[@]} -gt 0 ] || die "No build to run"
[ ${#variants[@]} -gt 0 ] || die "No such variant: $only_variant (${VARIANTS[*]})"
info "config $config, builds: ${builds[*]}"

failed=0
if [ -z "$times" ]; then
    pids=()
    for build in "${builds[@]}"; do for variant in "${variants[@]}"; do
        run_dump "$build" "$variant" dump "$out/$build-$variant.txt" & pids+=($!)
    done; done
    for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
fi

# Alone and one at a time, so the runs don't slow each other down
if [ -z "$only_variant" ] && [ -z "$compare" ] || [ -n "$times" ]; then
    median() { sort -n | sed -n "$((TIME_RUNS / 2 + 1))p"; }
    for build in "${builds[@]}"; do for variant in linux windows; do
        for ((i = 1; i <= TIME_RUNS; i++)); do run_dump "$build" "$variant" times "$work/time.$build.$variant.$i" || failed=1; done
        [ -n "$show_cmd" ] && continue
        for column in 1 2 3; do cat "$work/time.$build.$variant."* | cut -d' ' -f$column | median; done |
            { read -r load; read -r cold; read -r warm
              echo "$build $variant: load $load ms, status tick cold $cold ms, warm $warm ms"; }
    done; done | tee "$work/times"
    [ -n "$show_cmd" ] || [ -n "$times" ] || cp "$work/times" "$out/times.txt"
fi
[ -n "$show_cmd" ] && { warn "delete it when done: $work"; exit 0; }

only_sections() { # <file>: its chosen sections, all of it when none was chosen; git may have given it \r\n
    [ ${#sections[@]} -gt 0 ] || { tr -d '\r' < "$1"; return; }
    awk -v wanted="$(printf '%s\n' "${sections[@]}")" '
        BEGIN { count = split(wanted, names, "\n") }
        /^== / { on = 0; for (i = 1; i <= count; i++) if (names[i] != "" && index($0, "== " names[i]) == 1) on = 1 }
        on' <(tr -d '\r' < "$1")
}
if [ -n "$compare" ] && [ -z "$times" ]; then
    grep -v '^#' "$compare/$ACCEPTED_FILE" 2>/dev/null | tr -d '\r' | grep . > "$work/accepted"
    for file in "$out"/*.txt; do
        name=$(basename "$file")
        [ -f "$compare/$name" ] || { warn "$name: not in $compare"; continue; }
        differences=$(diff --unchanged-line-format= --old-line-format='-%L' --new-line-format='+%L' \
            <(only_sections "$compare/$name") <(only_sections "$file") |
            awk -v file="$work/accepted" '
                BEGIN { while ((getline line < file) > 0) accepted[line] = 1 }
                !(substr($0, 2) in accepted) && length($0) > 1')
        if [ -z "$differences" ]; then ok "$name: same"
        else warn "$name:"; echo "$differences"; failed=1; fi
    done
fi
[ -d "$work/out" ] && out= # deleted on the way out
[ "$failed" = 0 ] && ok "done${out:+: $out}" || warn "something failed or differs"
exit "$failed"
