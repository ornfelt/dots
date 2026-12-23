#!/usr/bin/env bash
# Runs the config's headless tests: a clean start (plain and with a file of each main filetype,
# no error or warning allowed), then every spec in tests/spec (or the ones named). Nothing of the
# user's state is touched: each nvim gets scratch data / state / cache dirs (the plugin dir linked
# in), a copy of the settings file and scratch paths for the keymap export and the load log.
# Several nvims run at a time (-j), each in its own dirs; the specs in ALONE_SPECS run one by one
# after the others.
#
# Usage examples:
#   # everything:
#   tests/run.sh
#
#   # only the specs whose name contains "paths" or "settings" (case-insensitive):
#   tests/run.sh paths settings
#
#   # one nvim at a time (a slow or busy PC):
#   tests/run.sh -j 1
#
#   # a spec file by path, without the startup checks:
#   tests/run.sh --no-startup --spec tests/spec/flags_spec.lua
#
#   # the runnable backup or another NVIM_APPNAME copy of the config:
#   tests/run.sh -a nvim_lazy_test
#
#   # print the commands instead of running them:
#   tests/run.sh -d
set -uo pipefail

if [[ -t 1 ]]; then
  C_STEP=$'\e[34m' C_OK=$'\e[32m' C_WARN=$'\e[33m' C_ERR=$'\e[31m' C_DIM=$'\e[90m' C_OFF=$'\e[0m'
else
  C_STEP='' C_OK='' C_WARN='' C_ERR='' C_DIM='' C_OFF=''
fi
log_step() { printf '\n%s==> %s%s\n' "$C_STEP" "$*" "$C_OFF"; }
log_ok() { printf '%s[ok] %s%s\n' "$C_OK" "$*" "$C_OFF"; }
log_err() { printf '%s[x] %s%s\n' "$C_ERR" "$*" "$C_OFF" >&2; }
log_cmd() { printf '%s%s%s\n' "$C_DIM" "$*" "$C_OFF"; }

TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SETTINGS_FILE=nvim_config.txt
STARTUP_TIMEOUT_S=120
QUIT_AFTER_MS=1500 # after the start, so what it defers prints too
SPEC_TIMEOUT_S=900 # the language server checks wait for slow servers (roslyn, jdtls, rust-analyzer)
DEFAULT_JOBS=4
INTERRUPTED=130
# specs that start many nvims or servers themselves: they run alone
ALONE_SPECS=(lsp_servers_spec.lua module_cache_spec.lua)
# the AI providers' key vars, unset for every test nvim: no test may reach a provider with the
# user's own key (the AI plugins put it on curl's command line)
API_KEY_VARS=(OPENAI_API_KEY ANTHROPIC_API_KEY GEMINI_API_KEY GOOGLE_API_KEY)
# the fixtures each startup check opens, one per main filetype
STARTUP_FIXTURES=(sample.lua sample.py sample.c sample.cs sample.go sample.rs sample.sh sample.ps1 sample.sql sample.md sample.ts sample.json)

usage() {
  sed -n '2,/^set -uo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  cat <<EOF
Options:
  [NAME ...]            run only the specs whose file name contains NAME (case-insensitive)
  -s, --spec FILE       a spec file to run (repeatable)
  -a, --appname NAME    the NVIM_APPNAME of the config (default nvim)
      --settings FILE   the settings file copied in (default the config's own)
  -j, --jobs N          how many nvims run at a time (default $DEFAULT_JOBS)
      --no-startup      skip the startup checks
      --no-specs        skip the specs
  -d, --debug           print the commands instead of running them
  -h, --help            this text
EOF
}

appname=nvim settings='' startup=1 specs=1 debug=0 jobs=$DEFAULT_JOBS
names=() spec_files=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -s | --spec) spec_files+=("$2"); shift 2 ;;
    -a | --appname) appname="$2"; shift 2 ;;
    --settings) settings="$2"; shift 2 ;;
    -j | --jobs) jobs="$2"; shift 2 ;;
    --no-startup) startup=0; shift ;;
    --no-specs) specs=0; shift ;;
    -d | --debug) debug=1; shift ;;
    -h | --help) usage; exit 0 ;;
    -*) log_err "unknown option: $1"; usage; exit 2 ;;
    *) names+=("$1"); shift ;;
  esac
done

[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { log_err "--jobs takes a number from 1, not '$jobs'"; exit 2; }

real_data=${XDG_DATA_HOME:-$HOME/.local/share}/$appname
config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/$appname
[[ -d "$config_dir" ]] || { log_err "no config dir $config_dir"; exit 2; }
[[ -d "$real_data/site" ]] || { log_err "no plugin dir $real_data/site: start the config once first"; exit 2; }
[[ -n "$settings" ]] || settings=$real_data/$SETTINGS_FILE

for i in "${!spec_files[@]}"; do # each spec runs from its scratch dir
  path=$(realpath -e -- "${spec_files[i]}" 2> /dev/null) || { log_err "no spec file ${spec_files[i]}"; exit 2; }
  spec_files[i]=$path
done
if [[ ${#spec_files[@]} -eq 0 ]]; then
  for f in "$TESTS_DIR"/spec/*_spec.lua; do
    base=$(basename "$f")
    if [[ ${#names[@]} -eq 0 ]]; then
      spec_files+=("$f")
    else
      for n in "${names[@]}"; do
        if [[ "${base,,}" == *"${n,,}"* ]]; then spec_files+=("$f"); break; fi
      done
    fi
  done
fi

if [[ $debug -eq 1 ]]; then
  scratch="${TMPDIR:-/tmp}/nvim_tests.XXXXXX" # only printed
else
  scratch=$(mktemp -d "${TMPDIR:-/tmp}/nvim_tests.XXXXXX")
  clean_up() {
    local pids
    mapfile -t pids < <(jobs -p)
    # timeout hands the signal on to its nvim
    [[ ${#pids[@]} -gt 0 ]] && kill "${pids[@]}" 2> /dev/null && wait
    rm -rf "$scratch"
  }
  trap clean_up EXIT
  trap 'exit $INTERRUPTED' INT TERM
fi

# a fresh root: make_root <dir>
make_root() {
  local root=$1
  [[ $debug -eq 1 ]] && return 0
  mkdir -p "$root/data/$appname" "$root/state" "$root/cache"
  ln -s "$real_data/site" "$root/data/$appname/site"
  [[ -f "$settings" ]] && cp "$settings" "$root/data/$appname/$SETTINGS_FILE"
  cp -R "$TESTS_DIR/fixtures" "$root/fixtures"
}

# the env of a test nvim in a root
nvim_env() {
  local root=$1 var
  printf '%s\n' env
  for var in "${API_KEY_VARS[@]}"; do printf '%s\n' -u "$var"; done
  printf '%s\n' NVIM_APPNAME="$appname" XDG_DATA_HOME="$root/data" XDG_STATE_HOME="$root/state" \
    XDG_CACHE_HOME="$root/cache" NVIM_CONFIG_STORE="$root/data/$appname/$SETTINGS_FILE" \
    NVIM_KEYMAP_EXPORT="$root/keymap_export.txt" NVIM_LOAD_LOG="$root/load.log" NVIM_TS_CHECK=0 \
    NVCONF_TESTS="$TESTS_DIR" NVCONF_TEST_ROOT="$root" NVIM_VARIANT=system nvim
}

failures=0

# run_nvim <root> <timeout s> <nvim args ...>: becomes a test nvim in a fresh root, or prints its command
run_nvim() {
  local root=$1 timeout_s=$2 cmd
  shift 2
  make_root "$root"
  mapfile -t cmd < <(nvim_env "$root")
  cmd+=("$@")
  if [[ $debug -eq 1 ]]; then log_cmd "$(printf '%q ' "${cmd[@]}") < /dev/null"; return; fi
  cd "$root" && exec timeout "$timeout_s" "${cmd[@]}" < /dev/null
}

# run_all <limit> <run> <report> <item ...>: `run item` for each item in the background, limit at a
# time; `report item code output` in the items' order, as soon as it and those before it are done
run_all() {
  local limit=$1 run=$2 report=$3 next=0 reported=0 item i pid code
  shift 3
  local items=("$@") codes=()
  local -A running=() # pid -> the item's index
  if [[ $debug -eq 1 ]]; then
    for item in "${items[@]}"; do "$run" "$item"; done
    return
  fi
  while [[ $reported -lt ${#items[@]} ]]; do
    while [[ $next -lt ${#items[@]} && ${#running[@]} -lt $limit ]]; do
      "$run" "${items[next]}" > "$scratch/$run.$next.txt" 2>&1 &
      running[$!]=$next
      next=$((next + 1))
    done
    pid=''
    wait -n -p pid "${!running[@]}"
    code=$?
    if [[ -n "$pid" ]]; then
      i=${running[$pid]}
      codes[i]=$code
      unset "running[$pid]"
    fi
    # `wait -n` misses a job that ended before it was called; `wait <pid>` still knows its code
    for pid in "${!running[@]}"; do
      kill -0 "$pid" 2> /dev/null && continue
      i=${running[$pid]}
      wait "$pid"
      codes[i]=$?
      unset "running[$pid]"
    done
    while [[ -n "${codes[reported]:-}" ]]; do
      "$report" "${items[reported]}" "${codes[reported]}" "$(< "$scratch/$run.$reported.txt")"
      reported=$((reported + 1))
    done
  done
}

# a headless start (of a fixture, or '' for none) that must print nothing
start_run() {
  local file=$1 name=${1:-plain}
  local root="$scratch/start_${name//./_}"
  run_nvim "$root" "$STARTUP_TIMEOUT_S" --headless ${file:+"$root/fixtures/$file"} \
    -c "lua vim.defer_fn(function() vim.cmd('qa!') end, $QUIT_AFTER_MS)"
}

start_report() {
  local name=${1:-(no file)} code=$2 output=$3
  if [[ $code -ne 0 || -n "$output" ]]; then
    log_err "start $name: exit $code"
    [[ -n "$output" ]] && printf '%s\n' "$output" | head -20
    failures=$((failures + 1))
  else
    log_ok "start $name"
  fi
}

spec_run() {
  local root
  root="$scratch/spec_$(basename "$1" .lua)"
  run_nvim "$root" "$SPEC_TIMEOUT_S" --headless -c "lua dofile('$TESTS_DIR/helpers.lua').run('$1')"
}

spec_report() {
  local name=${1##*/} code=$2 output=$3 line
  while IFS= read -r line; do
    case "$line" in
      *'  FAIL  '*) printf '%s%s%s\n' "$C_ERR" "$line" "$C_OFF" ;;
      *'  ok  '*) printf '%s%s%s\n' "$C_DIM" "$line" "$C_OFF" ;;
      *'  skip  '*) printf '%s%s%s\n' "$C_WARN" "$line" "$C_OFF" ;;
      *) printf '%s\n' "$line" ;;
    esac
  done <<< "$output"
  if [[ $code -ne 0 ]]; then
    log_err "$name: exit $code"
    failures=$((failures + 1))
  elif [[ ! "$output" =~ [0-9]+\ passed ]]; then
    log_err "$name: no summary"
    failures=$((failures + 1))
  fi
}

if [[ $startup -eq 1 ]]; then
  log_step "Startup ($config_dir)"
  run_all "$jobs" start_run start_report '' "${STARTUP_FIXTURES[@]}"
fi

if [[ $specs -eq 1 ]]; then
  log_step "Specs (${#spec_files[@]})"
  together=() alone=()
  for f in "${spec_files[@]}"; do
    if [[ " ${ALONE_SPECS[*]} " == *" ${f##*/} "* ]]; then alone+=("$f"); else together+=("$f"); fi
  done
  [[ ${#together[@]} -gt 0 ]] && run_all "$jobs" spec_run spec_report "${together[@]}"
  [[ ${#alone[@]} -gt 0 ]] && run_all 1 spec_run spec_report "${alone[@]}"
fi

[[ $debug -eq 1 ]] && exit 0
echo
if [[ $failures -eq 0 ]]; then log_ok 'all passed'; else log_err "$failures failure(s)"; fi
exit $((failures > 0))
