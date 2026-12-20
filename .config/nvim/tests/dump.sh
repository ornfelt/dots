#!/usr/bin/env bash
# Dumps a config's state headless (tests/dump_state.lua) into a dir: the revamp's baseline and
# parity reference. Nothing of the user's state is touched: every run gets scratch data / state /
# cache dirs (the config's plugin dir linked in), its own copy of the settings file and of the
# fixtures.
#
# Usage examples:
#   # the runnable backup of the old config, into the notes' baseline (setup, once):
#   tests/dump.sh -a nvim_bkp_2026-12-19 $my_notes_path/scripts/vim/nvim_mds/baseline/linux
#
#   # the live config into scratch, without the per-setting dumps and the startup timing:
#   tests/dump.sh --out /tmp/state --no-variants --no-startuptime
#
#   # only the startup timing, into an existing dump dir:
#   tests/dump.sh -a nvim_bkp_2026-12-19 --no-dump --no-variants /tmp/state
#
#   # only print the commands a run would execute:
#   tests/dump.sh -a nvim_bkp_2026-12-19 --debug /tmp/state
#
# Output files: state.txt (the full dump, the base settings, LSP servers attached),
# variants.txt (per setting value what changes), startuptime.txt (median of the starts and the
# slowest entries), README.txt (how and when it was made).

set -uo pipefail

RESET='\033[0m' RED='\033[31m' GREEN='\033[32m' YELLOW='\033[33m' BLUE='\033[34m' CYAN='\033[36m' DARKGRAY='\033[90m'
log_ok()   { printf "%b[ok] %b%b\n" "$GREEN" "$*" "$RESET"; }
log_warn() { printf "%b[warn] %b%b\n" "$YELLOW" "$*" "$RESET"; }
log_err()  { printf "%b[err] %b%b\n" "$RED" "$*" "$RESET" >&2; }
log_info() { printf "%b[i] %b%b\n" "$DARKGRAY" "$*" "$RESET"; }
log_step() { printf "\n%b==> %b%b\n" "$BLUE" "$*" "$RESET"; }
log_cmd()  { printf "%b%s%b\n" "$CYAN" "$*" "$RESET"; }
die()      { log_err "$*"; exit 1; }

TESTS_DIR=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
SETTINGS_FILE=nvim_config.txt
STARTUP_RUNS=5
SLOWEST_ENTRIES=15
DEFAULT_LSP_WAIT_MS=10000

usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; }

appname=nvim out="" settings="" dump=1 variants=1 startuptime=1 debug=0 lsp_wait=$DEFAULT_LSP_WAIT_MS
while [ $# -gt 0 ]; do
    case "${1,,}" in
        -a|--appname) appname=$2; shift ;;
        -o|--out) out=$2; shift ;;
        -s|--settings) settings=$2; shift ;;
        --lsp-wait) lsp_wait=$2; shift ;;
        --no-dump) dump=0 ;;
        --no-variants) variants=0 ;;
        --no-startuptime) startuptime=0 ;;
        -d|--debug) debug=1 ;;
        -h|--help|help) usage; exit 0 ;;
        -*) die "unknown option: $1 (see --help)" ;;
        *) [ -z "$out" ] || die "one output dir only: $1"; out=$1 ;;
    esac
    shift
done
[ -n "$out" ] || die "no output dir (positional or --out; see --help)"

nvim_bin=(env NVIM_VARIANT=system nvim)
real_data=${XDG_DATA_HOME:-$HOME/.local/share}/$appname
config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/$appname
[ -d "$config_dir" ] || die "no config dir $config_dir"
[ -d "$real_data/site" ] || die "no plugin dir $real_data/site: start the config once first"
[ -n "$settings" ] || settings=$real_data/$SETTINGS_FILE

if [ $debug -eq 1 ]; then
    scratch="${TMPDIR:-/tmp}/nvim_dump.XXXXXX" # only printed
else
    scratch=$(mktemp -d "${TMPDIR:-/tmp}/nvim_dump.XXXXXX")
    trap 'rm -rf "$scratch"' EXIT
fi

# a fresh data / state / cache root with the plugins linked in and the given settings file
make_root() {
    local root=$1 settings_src=$2
    [ $debug -eq 1 ] && return 0
    mkdir -p "$root/data/$appname" "$root/state" "$root/cache" "$root/fixtures"
    ln -s "$real_data/site" "$root/data/$appname/site"
    if [ -f "$settings_src" ]; then cp "$settings_src" "$root/data/$appname/$SETTINGS_FILE"; fi
    cp -r "$TESTS_DIR/fixtures/." "$root/fixtures/"
}

# run the dump in a root: dump_in <root> <out file> <lsp wait ms>
dump_in() {
    local root=$1 file=$2 wait=$3
    local lua="lua dofile('$TESTS_DIR/dump_state.lua').on_enter({ out = '$file', fixtures = '$root/fixtures', lsp_wait_ms = $wait })"
    local cmd=(env NVIM_APPNAME="$appname" XDG_DATA_HOME="$root/data" XDG_STATE_HOME="$root/state"
        XDG_CACHE_HOME="$root/cache" NVIM_CONFIG_STORE="$root/data/$appname/$SETTINGS_FILE" NVIM_TS_CHECK=0
        "${nvim_bin[@]}" --headless --cmd "set verbose=1 verbosefile=$root/verbose.log" -c "$lua")
    if [ $debug -eq 1 ]; then
        log_cmd "$(printf '%q ' "${cmd[@]}") < /dev/null"
        return 0
    fi
    timeout 900 "${cmd[@]}" < /dev/null > "$root/stdout.log" 2>&1
    local code=$?
    if [ ! -s "$file" ]; then
        log_err "no dump written ($root, exit $code):"; tail -20 "$root/stdout.log" >&2
        return 1
    fi
    if grep -q "dump_state:" "$root/stdout.log"; then log_warn "$(grep "dump_state:" "$root/stdout.log")"; fi
}

if [ $debug -eq 0 ]; then mkdir -p "$out" || die "cannot create $out"; fi
log_info "config $config_dir, plugins $real_data/site, settings $settings"

if [ $dump -eq 1 ]; then
    log_step "Full dump (base settings, LSP wait ${lsp_wait} ms)"
    make_root "$scratch/base" "$settings"
    dump_in "$scratch/base" "$out/state.txt" "$lsp_wait" || die "the base dump failed"
    [ $debug -eq 1 ] || log_ok "$out/state.txt ($(wc -l < "$out/state.txt") lines)"
fi

if [ $variants -eq 1 ]; then
    log_step "Per-setting dumps ($TESTS_DIR/baseline_variants.txt)"
    make_root "$scratch/light" "$settings"
    dump_in "$scratch/light" "$scratch/light.txt" 0 || die "the light base dump failed"
    report=$scratch/variants.txt
    printf '# What each setting value changes against the base settings (light dumps, no LSP waits)\n' > "$report"
    while IFS= read -r line; do
        case "$line" in ''|'#'*) continue ;; esac
        key=${line%%:*} values=${line#*:}
        current=$(grep -i "^$key:" "$settings" 2>/dev/null | head -1 | sed 's/^[^:]*:[[:space:]]*//; s/[[:space:]\r]*$//')
        for value in $values; do
            [ "${value,,}" = "${current,,}" ] && continue
            root=$scratch/v_${key}_${value//\//_}
            make_root "$root" "$settings"
            # the key's line replaced, or added when missing
            if [ $debug -eq 0 ]; then
                store=$root/data/$appname/$SETTINGS_FILE
                if grep -qi "^$key:" "$store" 2>/dev/null; then
                    sed -i "s|^$key:.*|$key: $value|I" "$store"
                else
                    printf '%s: %s\n' "$key" "$value" >> "$store"
                fi
            fi
            dump_in "$root" "$root/state.txt" 0 || continue
            [ $debug -eq 1 ] && continue
            # the settings section differs by design: compare from the options on
            changes=$(diff <(sed '1,/^## options/d' "$scratch/light.txt") <(sed '1,/^## options/d' "$root/state.txt") | grep '^[<>]')
            if [ -n "$changes" ]; then
                printf '\n## %s: %s (base %s)\n%s\n' "$key" "$value" "${current:-unset}" "$changes" >> "$report"
                log_warn "$key: $value changes $(printf '%s\n' "$changes" | wc -l) line(s)"
            else
                printf '\n## %s: %s (base %s)\nno change\n' "$key" "$value" "${current:-unset}" >> "$report"
                log_info "$key: $value - no change"
            fi
        done
    done < "$TESTS_DIR/baseline_variants.txt"
    [ $debug -eq 1 ] || { cp "$report" "$out/variants.txt"; log_ok "$out/variants.txt"; }
fi

if [ $startuptime -eq 1 ]; then
    log_step "Startup time (median of $STARTUP_RUNS starts)"
    make_root "$scratch/st" "$settings"
    st_env=(env NVIM_APPNAME="$appname" XDG_DATA_HOME="$scratch/st/data" XDG_STATE_HOME="$scratch/st/state"
        XDG_CACHE_HOME="$scratch/st/cache" NVIM_CONFIG_STORE="$scratch/st/data/$appname/$SETTINGS_FILE" NVIM_TS_CHECK=0)
    if [ $debug -eq 1 ]; then
        log_cmd "$(printf '%q ' "${st_env[@]}" "${nvim_bin[@]}") --headless --startuptime <file> +qa < /dev/null   # x$STARTUP_RUNS, after one warm-up"
    else
        # one warm-up start fills the loader's byte-code cache
        "${st_env[@]}" "${nvim_bin[@]}" --headless +qa < /dev/null > /dev/null 2>&1
        totals=()
        for i in $(seq 1 $STARTUP_RUNS); do
            "${st_env[@]}" "${nvim_bin[@]}" --headless --startuptime "$scratch/st/run$i.log" +qa < /dev/null > /dev/null 2>&1
            totals+=("$(grep 'NVIM STARTED' "$scratch/st/run$i.log" | tail -1 | awk '{print $1}') $i")
        done
        sorted=$(printf '%s\n' "${totals[@]}" | sort -n)
        median_line=$(printf '%s\n' "$sorted" | sed -n "$(( (STARTUP_RUNS + 1) / 2 ))p")
        median=${median_line% *} median_run=${median_line#* }
        {
            printf '# startup time, %s starts after a warm-up (nvim --headless --startuptime, ms)\n' "$STARTUP_RUNS"
            printf 'runs: %s\n' "$(printf '%s\n' "$sorted" | awk '{print $1}' | tr '\n' ' ')"
            printf 'median: %s\n\n' "$median"
            printf '## the %s slowest entries of the median run (self ms, without what they source / require)\n' "$SLOWEST_ENTRIES"
            # sourcing / require lines: clock self+sourced self: what; other lines: clock elapsed: what
            awk '/^[0-9]/ { if ($3 ~ /^[0-9.]+:$/) { self=$3; $1=$2=$3=""; } else { self=$2; $1=$2=""; } sub(/:$/, "", self); sub(/^ +/, ""); printf "%8.3f %s\n", self, $0 }' "$scratch/st/run$median_run.log" \
                | sort -rn | head -$SLOWEST_ENTRIES | sed "s|$scratch/st/data/$appname|<data>|g; s|$HOME|~|g"
        } > "$out/startuptime.txt"
        log_ok "$out/startuptime.txt (median $median ms)"
    fi
fi

if [ $debug -eq 0 ]; then
    {
        printf 'Dumped %s on %s (%s) by tests/dump.sh\n' "$(date +%F)" "$(hostname)" "$(uname -s)"
        printf 'config: %s (NVIM_APPNAME=%s)\n' "${config_dir/#$HOME/~}" "$appname"
        printf 'nvim: %s\n' "$("${nvim_bin[@]}" --version | head -1)"
        printf 'settings: %s\n' "${settings/#$HOME/~}"
        printf 'LSP wait: %s ms per fixture\n' "$lsp_wait"
    } > "$out/README.txt"
    log_ok "done: $out"
fi
