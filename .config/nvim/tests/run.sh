#!/usr/bin/env bash
# Runs the config's headless tests: a clean start (plain and with a file of each main filetype,
# no error or warning allowed), then every spec in tests/spec (or the ones named). Nothing of the
# user's state is touched: each nvim gets scratch data / state / cache dirs (the plugin dir linked
# in), a copy of the settings file and scratch paths for the keymap export and the load log.
#
# Usage examples:
#   # everything:
#   tests/run.sh
#
#   # only the specs whose name contains "paths" or "settings" (case-insensitive):
#   tests/run.sh paths settings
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
log_warn() { printf '%s[!] %s%s\n' "$C_WARN" "$*" "$C_OFF"; }
log_err() { printf '%s[x] %s%s\n' "$C_ERR" "$*" "$C_OFF" >&2; }
log_cmd() { printf '%s%s%s\n' "$C_DIM" "$*" "$C_OFF"; }

TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SETTINGS_FILE=nvim_config.txt
STARTUP_TIMEOUT_S=120
SPEC_TIMEOUT_S=900 # the language server checks wait for slow servers (roslyn, jdtls, rust-analyzer)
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
      --no-startup      skip the startup checks
      --no-specs        skip the specs
  -d, --debug           print the commands instead of running them
  -h, --help            this text
EOF
}

appname=nvim settings='' startup=1 specs=1 debug=0
names=() spec_files=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -s | --spec) spec_files+=("$2"); shift 2 ;;
    -a | --appname) appname="$2"; shift 2 ;;
    --settings) settings="$2"; shift 2 ;;
    --no-startup) startup=0; shift ;;
    --no-specs) specs=0; shift ;;
    -d | --debug) debug=1; shift ;;
    -h | --help) usage; exit 0 ;;
    -*) log_err "unknown option: $1"; usage; exit 2 ;;
    *) names+=("$1"); shift ;;
  esac
done

real_data=${XDG_DATA_HOME:-$HOME/.local/share}/$appname
config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/$appname
[[ -d "$config_dir" ]] || { log_err "no config dir $config_dir"; exit 2; }
[[ -d "$real_data/site" ]] || { log_err "no plugin dir $real_data/site: start the config once first"; exit 2; }
[[ -n "$settings" ]] || settings=$real_data/$SETTINGS_FILE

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
  trap 'rm -rf "$scratch"' EXIT
fi

# a fresh root: make_root <dir>
make_root() {
  local root=$1
  [[ $debug -eq 1 ]] && return 0
  mkdir -p "$root/data/$appname" "$root/state" "$root/cache"
  ln -s "$real_data/site" "$root/data/$appname/site"
  [[ -f "$settings" ]] && cp "$settings" "$root/data/$appname/$SETTINGS_FILE"
  cp -r "$TESTS_DIR/fixtures" "$root/fixtures"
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

# start_check <name> [file]: a headless start that must print nothing
start_check() {
  local name=$1 file=${2:-} root="$scratch/start_$1"
  make_root "$root"
  mapfile -t cmd < <(nvim_env "$root")
  cmd+=(--headless)
  [[ -n "$file" ]] && cmd+=("$root/fixtures/$file")
  cmd+=(-c 'lua vim.defer_fn(function() vim.cmd("qa!") end, 1500)')
  if [[ $debug -eq 1 ]]; then log_cmd "$(printf '%q ' "${cmd[@]}") < /dev/null"; return; fi
  local output
  output=$(cd "$root" && timeout "$STARTUP_TIMEOUT_S" "${cmd[@]}" < /dev/null 2>&1)
  local code=$?
  if [[ $code -ne 0 || -n "$output" ]]; then
    log_err "start ${file:-(no file)}: exit $code"
    [[ -n "$output" ]] && printf '%s\n' "$output" | head -20
    failures=$((failures + 1))
  else
    log_ok "start ${file:-(no file)}"
  fi
}

if [[ $startup -eq 1 ]]; then
  log_step "Startup ($config_dir)"
  start_check plain
  for f in "${STARTUP_FIXTURES[@]}"; do start_check "${f//./_}" "$f"; done
fi

if [[ $specs -eq 1 ]]; then
  log_step "Specs (${#spec_files[@]})"
  for f in "${spec_files[@]}"; do
    root="$scratch/spec_$(basename "$f" .lua)"
    make_root "$root"
    mapfile -t cmd < <(nvim_env "$root")
    cmd+=(--headless -c "lua dofile('$TESTS_DIR/helpers.lua').run('$f')")
    if [[ $debug -eq 1 ]]; then log_cmd "$(printf '%q ' "${cmd[@]}") < /dev/null"; continue; fi
    output=$(cd "$root" && timeout "$SPEC_TIMEOUT_S" "${cmd[@]}" < /dev/null 2>&1)
    code=$?
    while IFS= read -r line; do
      case "$line" in
        *'  FAIL  '*) printf '%s%s%s\n' "$C_ERR" "$line" "$C_OFF" ;;
        *'  ok  '*) printf '%s%s%s\n' "$C_DIM" "$line" "$C_OFF" ;;
        *'  skip  '*) printf '%s%s%s\n' "$C_WARN" "$line" "$C_OFF" ;;
        *) printf '%s\n' "$line" ;;
      esac
    done <<< "$output"
    if [[ $code -ne 0 ]]; then
      log_err "$(basename "$f"): exit $code"
      failures=$((failures + 1))
    fi
  done
fi

[[ $debug -eq 1 ]] && exit 0
echo
if [[ $failures -eq 0 ]]; then log_ok 'all passed'; else log_err "$failures failure(s)"; fi
exit $((failures > 0))
