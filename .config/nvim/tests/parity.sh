#!/usr/bin/env bash
# Compares two state dumps (tests/dump.sh's state.txt) for the revamp's parity check: what the
# new config maps, defines and sets differently from the baseline.
#
# A map's location column says which file called vim.keymap.set: the old myconfig.map wrapper
# (lua/myconfig.lua:69) or the new one (lua/nvconf/core/keymap.lua), so both are written as
# <map helper> before the diff; the same for the command and autocmd helpers, and script ids
# (<SNR>137_) are written <SNR>N_ (they shift when another file is sourced). Everything else is
# compared as is.
#
# Usage examples:
#   # the live config's dump against the Linux baseline:
#   tests/parity.sh $my_notes_path/scripts/vim/nvim_mds/baseline/linux/state.txt /tmp/state/state.txt
#
#   # dump dirs work too (their state.txt is used):
#   tests/parity.sh --baseline $my_notes_path/scripts/vim/nvim_mds/baseline/linux --new /tmp/state
#
#   # only the section of the maps, changed lines only:
#   tests/parity.sh -s maps base.txt new.txt
#
#   # print the commands instead of running them:
#   tests/parity.sh -d base.txt new.txt
set -euo pipefail

if [[ -t 1 ]]; then
  C_INFO=$'\e[34m' C_OK=$'\e[32m' C_WARN=$'\e[33m' C_ERR=$'\e[31m' C_DIM=$'\e[90m' C_OFF=$'\e[0m'
else
  C_INFO='' C_OK='' C_WARN='' C_ERR='' C_DIM='' C_OFF=''
fi
info() { printf '%s==> %s%s\n' "$C_INFO" "$*" "$C_OFF"; }
ok() { printf '%s[ok] %s%s\n' "$C_OK" "$*" "$C_OFF"; }
warn() { printf '%s[!] %s%s\n' "$C_WARN" "$*" "$C_OFF"; }
err() { printf '%s[x] %s%s\n' "$C_ERR" "$*" "$C_OFF" >&2; }
dim() { printf '%s%s%s\n' "$C_DIM" "$*" "$C_OFF"; }

STATE_FILE=state.txt
HELPER_MAP='<map helper>'
HELPER_CMD='<command helper>'
HELPER_AU='<autocmd helper>'

usage() {
  sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  cat <<EOF
Options:
  -b, --baseline PATH   the baseline dump (file or dir; or the first positional arg)
  -n, --new PATH        the new dump (file or dir; or the second positional arg)
  -s, --section NAME    only this section (case-insensitive prefix of a "## " heading: maps, options, ...)
  -d, --debug           print the commands instead of running them
  -h, --help            this text
EOF
}

baseline='' new='' section='' debug=0
positional=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -b | --baseline) baseline="$2"; shift 2 ;;
    -n | --new) new="$2"; shift 2 ;;
    -s | --section) section="$2"; shift 2 ;;
    -d | --debug) debug=1; shift ;;
    -h | --help) usage; exit 0 ;;
    -*) err "unknown option: $1"; usage; exit 2 ;;
    *) positional+=("$1"); shift ;;
  esac
done
[[ -z "$baseline" && ${#positional[@]} -gt 0 ]] && baseline="${positional[0]}" && positional=("${positional[@]:1}")
[[ -z "$new" && ${#positional[@]} -gt 0 ]] && new="${positional[0]}"
if [[ -z "$baseline" || -z "$new" ]]; then
  err 'a baseline and a new dump are needed'
  usage
  exit 2
fi
[[ -d "$baseline" ]] && baseline="$baseline/$STATE_FILE"
[[ -d "$new" ]] && new="$new/$STATE_FILE"

# the sed program writing every helper location the same way
normalize_prog="s#<SNR>[0-9]*_#<SNR>N_#g; s#<config>/lua/myconfig\.lua:69\$#$HELPER_MAP#; s#<config>/lua/nvconf/core/keymap\.lua:[0-9]*\$#$HELPER_MAP#; s#<config>/lua/nvconf/core/command\.lua:[0-9]*\$#$HELPER_CMD#; s#<config>/lua/nvconf/core/autocmd\.lua:[0-9]*\$#$HELPER_AU#"
# keeps only the lines of one section (from its heading to the next one)
section_prog='BEGIN { want = tolower(sec); on = (want == "") } /^## / { h = tolower(substr($0, 4)); on = (want == "" || index(h, want) == 1) } on'

if [[ $debug -eq 1 ]]; then
  printf "diff <(awk -v sec=%q '%s' %q | sed '%s') <(awk -v sec=%q '%s' %q | sed '%s')\n" \
    "$section" "$section_prog" "$baseline" "$normalize_prog" "$section" "$section_prog" "$new" "$normalize_prog"
  exit 0
fi

for f in "$baseline" "$new"; do
  [[ -f "$f" ]] || { err "no such dump: $f"; exit 2; }
done

info "parity: $baseline -> $new${section:+ (section $section)}"
set +e
out=$(diff <(awk -v sec="$section" "$section_prog" "$baseline" | sed "$normalize_prog") \
  <(awk -v sec="$section" "$section_prog" "$new" | sed "$normalize_prog"))
status=$?
set -e
if [[ $status -eq 0 ]]; then
  ok 'no difference'
  exit 0
fi
printf '%s\n' "$out" | while IFS= read -r line; do
  case "$line" in
    '<'*) printf '%s%s%s\n' "$C_ERR" "$line" "$C_OFF" ;;
    '>'*) printf '%s%s%s\n' "$C_OK" "$line" "$C_OFF" ;;
    *) dim "$line" ;;
  esac
done
removed=$(printf '%s\n' "$out" | grep -c '^<' || true)
added=$(printf '%s\n' "$out" | grep -c '^>' || true)
warn "$removed line(s) only in the baseline, $added only in the new dump"
exit 1
