#!/usr/bin/env bash
# coi.sh - GitHub Copilot usage on one line, in the style of cci.sh:
#   <icon> business ∞ · 668 AIC · ↻ 27d
# The icon and the numbers are in Copilot purple, yellow from 75 % used of a limited
# quota, red from 90 %, grey while there is an error and no data. A " ⚑" is appended
# while an open Copilot CLI session waits for you (a permission prompt or ask_user).
# Windows counterpart: windows_dots/my_scripts/coi.ps1 (same cache file and output).
#
# The parts:
#   business      the Copilot plan
#   ∞ / 45%       premium requests: unlimited, or the share of the quota used
#   668 AIC       AI credits used this period ("668/1500 AIC" when capped)
#   chat / compl  chat and completions, only shown when they are limited
#   +3 over       premium requests billed as overage
#   ↻ 27d         time until the quotas reset
#
# Where the numbers come from, in this order:
#   1. the last result, if younger than --max-age seconds (default 300)
#   2. https://api.github.com/copilot_internal/user (skipped while backing off after a
#      429/network error), as the account copilot signs in with: COPILOT_GITHUB_TOKEN
#      if set, else your gh login (`gh auth token`; GH_TOKEN/GITHUB_TOKEN are ignored,
#      like the copilot function in ~/.zshrc does)
#   3. the last result at any age
# The result and the backoff live in ~/.cache/copilot-usage/last.json (or
# $XDG_CACHE_HOME/copilot-usage); the token is never stored. Open sessions are the
# inuse.<pid>.lock files of live processes under ~/.copilot/session-state (or
# $COPILOT_HOME). Sessions: .cos (copilot_sessions.py).
#
# Usage examples:
#   coi.sh
# always fetch (the backoff is still honoured):
#   coi.sh --max-age 0
# cache only, never call the API:
#   coi.sh --no-network
# every quota, the reset date and the open sessions, one per line:
#   coi.sh --detail
# another icon (default: the nerd font Copilot glyph in WezTerm, else a star):
#   COI_ICON='*' coi.sh
# this help (also help, -h; case insensitive; the coi.ps1 spellings -MaxAge,
# -NoNetwork, -Detail and -Help work too):
#   coi.sh --help
#
# Requires jq and curl, and gh unless COPILOT_GITHUB_TOKEN is set.

set -uo pipefail

SCRIPT_NAME="${0##*/}"

usage() {
    sed -n '2,/^# Requires/s/^# \{0,1\}//p' "$0"
}

max_age=300
network=1
detail=false
while (($#)); do
    case "${1,,}" in
        --max-age | -maxage)
            shift
            [[ "${1:-}" =~ ^[0-9]+$ ]] || { echo "$SCRIPT_NAME: --max-age needs a number of seconds" >&2; exit 2; }
            max_age="$1"
            ;;
        --no-network | -nonetwork) network=0 ;;
        -d | --detail | -detail) detail=true ;;
        help | -h | --help | -help) usage; exit 0 ;;
        *) echo "$SCRIPT_NAME: unknown argument '$1' (see --help)" >&2; exit 2 ;;
    esac
    shift
done

for cmd in jq curl; do
    command -v "$cmd" >/dev/null 2>&1 || { echo "$SCRIPT_NAME: $cmd is required" >&2; exit 1; }
done

# ------------------------------------------------------------------ config --
# Same values as coi.ps1.
VERSION="1.0.0"
USER_AGENT="coi.sh/$VERSION"
API_URL="https://api.github.com/copilot_internal/user"
TIMEOUT=15
BACKOFF=(300 600 1200 1800)
STALE_AFTER=3600
COPILOT_HOME_DIR="${COPILOT_HOME:-$HOME/.copilot}"
STATE_DIR="$COPILOT_HOME_DIR/session-state"
OPEN_STATE_PATH="$COPILOT_HOME_DIR/open-sessions-state.json"
RECENT_DIR_DAYS=7       # also look for live sessions in dirs touched this recently
TAIL_BYTES=262144       # read this much of an open session's events.jsonl
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/copilot-usage"
LAST_PATH="$CACHE_DIR/last.json"
WARN_AT=75
CRIT_AT=90

if [[ -n "${COI_ICON:-}" ]]; then
    ICON="$COI_ICON"
elif [[ "${TERM_PROGRAM:-}" == WezTerm ]]; then
    ICON=$'\uf4b8'  # nf-oct-copilot
else
    ICON="✦"
fi
COLOR_NORMAL="#A371F7"  # GitHub Copilot purple
COLOR_ICON="#A371F7"
COLOR_WARN="#D29922"
COLOR_CRIT="#F85149"
COLOR_ERROR="#8B949E"

now=$(date +%s)

# ---------------------------------------------------------------- jq library --
# Ports of the normalize and format functions of coi.ps1.
JQ_LIB='
def num: if type == "number" then . elif type == "string" then (tonumber? // null) else null end;
def clamp: if . < 0 then 0 elif . > 100 then 100 else . end;
def absval: if . < 0 then -. else . end;
# "2027-01-01T00:00:00.000Z" / "2027-01-01" (midnight UTC) -> epoch seconds
def iso8601:
  if type != "string" then null else
    (capture("^\\s*(?<y>\\d{4})-(?<mo>\\d{2})-(?<d>\\d{2})(?:[Tt ](?<h>\\d{2}):(?<mi>\\d{2})(?::(?<s>\\d{2}))?(?:[.,]\\d+)?)?(?<z>[Zz]|[+-]\\d{2}:?\\d{2})?\\s*$")? // null)
    | if . == null then null else
        (("\(.y)-\(.mo)-\(.d)T\(.h // "00"):\(.mi // "00"):\(.s // "00")Z") | fromdateiso8601? // null) as $e
        | (if .z == null or .z == "Z" or .z == "z" then 0 else
             (.z | capture("(?<sg>[+-])(?<oh>\\d{2}):?(?<om>\\d{2})")
                 | ((.oh | tonumber) * 3600 + (.om | tonumber) * 60) * (if .sg == "-" then -1 else 1 end))
           end) as $off
        | if $e == null then null else $e - $off end
      end
  end;

def quota_names: [["premium_interactions", "premium"], ["chat", "chat"], ["completions", "compl"]];
def new_quota($id; $name): {id: $id, name: $name, unlimited: false, percent: null, used: null,
  entitlement: null, remaining: null, overage: null, overage_permitted: false};

def from_api($now):
  . as $raw
  | {quotas: [], fetched_at: $now}
  | if ($raw | type) != "object" then . else
      .login = $raw.login | .plan = $raw.copilot_plan | .sku = $raw.access_type_sku
      | .token_based = ($raw.token_based_billing == true)
      | .resets_at = (($raw.quota_reset_date_utc | iso8601) // ($raw.quota_reset_date | iso8601)
          // ($raw.limited_user_reset_date | iso8601))
      | if ($raw.quota_snapshots | type) == "object" then
          .quotas = [quota_names[] as [$id, $name] | $raw.quota_snapshots[$id] | select(type == "object") | . as $s
            | new_quota($id; $name)
            | .unlimited = ($s.unlimited == true)
            | .entitlement = ($s.entitlement | num)
            | .remaining = ($s.remaining | num)
            | .used = ($s.credits_used | num)
            | if .used == null and (.unlimited | not) and (.entitlement // 0) > 0 and .remaining != null
              then .used = ([0, .entitlement - .remaining] | max) else . end
            | ($s.percent_remaining | num) as $left
            | if (.unlimited | not) and $left != null then .percent = (100 - $left | clamp) else . end
            | .overage = ($s.overage_count | num)
            | .overage_permitted = ($s.overage_permitted == true)]
        else
          # free plan: limited_user_quotas (left) out of monthly_quotas
          (if ($raw.monthly_quotas | type) == "object" then $raw.monthly_quotas else {} end) as $total
          | (if ($raw.limited_user_quotas | type) == "object" then $raw.limited_user_quotas else {} end) as $left
          | .quotas = [quota_names[] as [$id, $name] | ($total[$id] | num) as $ent | select($ent != null)
            | ($left[$id] | num) as $rem
            | new_quota($id; $name) | .entitlement = $ent | .remaining = $rem
            | if $rem != null and $ent > 0
              then .used = ([0, $ent - $rem] | max) | .percent = (100 * .used / $ent | clamp) else . end]
        end
    end;

# 668 -> "668", 1234.5 -> "1235", 12345 -> "12.3k"
def amount:
  if type != "number" then "--"
  elif absval >= 10000 then ((. / 100 | round) / 10 | tostring) + "k"
  elif absval >= 100 or . == floor then (round | tostring)
  else ((. * 10 | round) / 10 | tostring) end;
# seconds -> "27d", "1d 5h", "5h", "42m"
def span:
  if type != "number" then "--" else
    ([0, floor] | max) as $s | ($s / 86400 | floor) as $d | (($s % 86400) / 3600 | floor) as $h
    | if $d >= 3 then "\($d)d"
      elif $d >= 1 then (if $h > 0 then "\($d)d \($h)h" else "\($d)d" end)
      elif $h >= 1 then "\($h)h"
      else "\([1, ($s / 60 | floor)] | max)m" end
  end;
def local_time: if type != "number" then "--" else (floor | strflocaltime("%Y-%m-%d %H:%M")) end;

def quota($id): first((.quotas // [])[] | select(type == "object" and .id == $id)) // null;
def has_data: type == "object" and ([(.quotas // [])[] | select(. != null)] | length) > 0;
def max_percent: [(.quotas // [])[] | select(type == "object") | .percent | select(type == "number")] | max;
def pct_text: if type != "object" then "--" elif .unlimited == true then "∞"
  elif (.percent | type) == "number" then "\(.percent + 0.5 | floor)%" else "--" end;
def unit: if .token_based == false then "req" else "AIC" end;
def short_error: {unauthorized: "!auth", no_credentials: "!cred", rate_limited: "!429", network: "!net",
  parse: "!parse", no_copilot: "!seat"}[(.error.code // "") | tostring] // "!err";

def bar_text($now):
  . as $st
  | (if has_data | not then [if .error then short_error else "--" end]
     else quota("premium_interactions") as $p
       | [($p | pct_text) as $h | if (.plan // "") != "" then "\(.plan) \($h)" else $h end]
       + (if ($p.used | type) == "number" then
            [($p.used | amount)
              + (if $p.unlimited != true and ($p.entitlement | type) == "number" and $p.entitlement > 0
                 then "/" + ($p.entitlement | amount) else "" end)
              + " " + ($st | unit)]
          else [] end)
       + [("chat", "completions") as $id | $st | quota($id) | select(. != null and .unlimited != true)
          | "\(.name) \(pct_text)"]
       + (if ($p.overage | type) == "number" and $p.overage > 0 then ["+\($p.overage | amount) over"] else [] end)
       + (if (.resets_at | type) == "number" then ["↻ \(.resets_at - $now | span)"] else [] end)
     end)
  | join(" · ")
  | . + (if ($st.sessions.attention // 0) > 0 then " ⚑" else "" end)
  | sub("^\\s+"; "") | sub("\\s+$"; "");

# normal | warn | crit | error, the level that picks the text colour
def level($warn; $crit):
  if has_data | not then (if .error then "error" else "normal" end)
  else max_percent as $m
    | if $m == null then "normal" elif $m >= $crit then "crit" elif $m >= $warn then "warn" else "normal" end
  end;

def uniq_ordered: reduce .[] as $x ([]; if any(.[]; . == $x) then . else . + [$x] end);

# --detail: [label, value] pairs for the lines under the bar
def detail($now):
  . as $st
  | ([.plan, (if (.sku // "") != "" then "(\(.sku))" else null end)] | map(select(. != null and . != "")) | join(" ")) as $plan
  | (if $plan != "" then [["plan", $plan]] else [] end)
  + (if (.login // "") != "" then [["login", .login]] else [] end)
  + [(.quotas // [])[] | select(type == "object")
      | [.name,
         ([if .unlimited == true then "unlimited" else "\(pct_text) used" end]
          + (if .unlimited != true and (.entitlement | type) == "number" and .entitlement > 0 then
               (if (.used | type) == "number" then ["\(.used | amount)/\(.entitlement | amount) \($st | unit)"]
                else ["of \(.entitlement | amount) \($st | unit)"] end)
             elif (.used | type) == "number" and (.used > 0 or .id == "premium_interactions") then
               ["\(.used | amount) \(if ($st | unit) == "AIC" then "AI credits" else "requests" end) used"]
             else [] end)
          + (if (.overage | type) == "number" and .overage > 0 then ["\(.overage | amount) overage"]
             elif .overage_permitted == true then ["overage allowed"] else [] end)
          | join(", "))]]
  + (if (.resets_at | type) == "number"
     then [["resets", "\(.resets_at | local_time) (in \(.resets_at - $now | span))"]] else [] end)
  + [(.sessions // {}) as $s
      | ["sessions", "\($s.total // 0) open"
          + ([(if ($s.working // 0) > 0 then "\($s.working) working" else empty end),
              (if ($s.idle // 0) > 0 then "\($s.idle) idle" else empty end),
              (if ($s.attention // 0) > 0
               then "\($s.attention) need you (\(($s.waiting // []) | uniq_ordered | join(", ")))" else empty end)]
             | if length > 0 then ": " + join(", ") else "" end)]]
  + (if .fetched_at != null then
       [["source", (.source // "cache") + ", fetched "
          + (($now - .fetched_at) as $a | if $a < 60 then "just now" else "\($a | span) ago" end)
          + (if .stale == true then " (stale)" else "" end)]]
     else [] end)
  + (if .error then
       [["error", "\(short_error) \(.error.message // "")"
          + (if (.error.retry_at | type) == "number" then ", retry after \(.error.retry_at | local_time)" else "" end)]]
     else [] end);
'

# A permission prompt or an ask_user question without an answer yet, from the tail of
# an events.jsonl (one event per line; a session start / resume / shutdown resets it)
NEEDS_YOU_JQ='
reduce (inputs | fromjson? | select(type == "object")) as $e ({perm: {}, ask: {}};
  ($e.type // "" | tostring) as $t
  | if ($t | test("^session\\.(start|resume|resumed|shutdown)$")) then {perm: {}, ask: {}}
    elif $t == "permission.requested" or $t == "permission.completed" then
      (($e.data.requestId? // "") | tostring) as $id
      | if $id == "" then . elif $t == "permission.requested" then .perm[$id] = true else del(.perm[$id]) end
    elif $t == "tool.execution_start" then
      (($e.data.toolCallId? // "") | tostring) as $id
      | if $id != "" and any($e | .. | objects | .toolName? ; . == "ask_user") then .ask[$id] = true else . end
    elif $t == "tool.execution_complete" or $t == "human_response.recorded" then
      reduce ($e | .. | objects | .toolCallId? | strings) as $id (.; del(.ask[$id]))
    else . end)
| (.perm | length) + (.ask | length) > 0
'

# jqf FILTER [jq args...]: jq with the library and $now
jqf() { jq --argjson now "$now" "$JQ_LIB $1" "${@:2}"; }

# Valid JSON object from a file, or nothing.
read_json() { [[ -r "$1" ]] && jq -ec 'select(type == "object")' "$1" 2>/dev/null; }

# COPILOT_GITHUB_TOKEN, else the gh login from the keyring. GH_TOKEN/GITHUB_TOKEN are
# hidden from gh, which would otherwise hand them back instead of your login.
github_token() {
    local t="${COPILOT_GITHUB_TOKEN:-}"
    t="${t//[[:space:]]/}"
    if [[ -n "$t" ]]; then
        printf '%s' "$t"
        return 0
    fi
    command -v gh >/dev/null 2>&1 || return 1
    t=$(env -u GH_TOKEN -u GITHUB_TOKEN gh auth token --hostname github.com 2>/dev/null | head -n 1)
    t="${t//[[:space:]]/}"
    [[ -n "$t" ]] || return 1
    printf '%s' "$t"
}

# ------------------------------------------------------------------ fetch --
last=$(read_json "$LAST_PATH") || last='{}'
state=""
err="null"

# 1) recent result
state=$(jq -c --argjson now "$now" --argjson max "$max_age" \
    'select(.state != null and .fetched_at != null and $now - .fetched_at <= $max) | .state' <<<"$last")

# 2) API, unless backing off
if [[ -z "$state" ]] && ((network)); then
    retry_at=$(jq -r '.retry_at // empty' <<<"$last")
    if [[ -n "$retry_at" ]] && ((now < ${retry_at%.*})); then
        err=$(jq -nc --argjson now "$now" --argjson r "$retry_at" \
            '{code: "rate_limited", message: "backing off", retry_at: $r, at: $now}')
    elif ! token=$(github_token); then
        err=$(jq -nc --argjson now "$now" '{code: "no_credentials", message: "no gh login (run gh auth login)", at: $now}')
    else
        errfile=$(mktemp)
        headerfile=$(mktemp)
        # The token goes in through stdin, not the argument list.
        out=$(printf 'Authorization: token %s\n' "$token" | curl -sS --max-time "$TIMEOUT" \
            -H @- -H "Accept: application/json" -A "$USER_AGENT" -D "$headerfile" \
            -w $'\n%{http_code}' "$API_URL" 2>"$errfile")
        code=$?
        stderr=$(<"$errfile")
        rate_left=$(tr -d '\r' <"$headerfile" | sed -n 's/^[Xx]-[Rr]ate[Ll]imit-[Rr]emaining:[[:space:]]*//p' | tail -n 1)
        rm -f "$errfile" "$headerfile"
        unset token

        if ((code != 0)); then
            msg=$(sed -E 's/^[[:space:]]*curl:[[:space:]]*\([0-9]+\)[[:space:]]*//' <<<"$stderr")
            msg="${msg%"${msg##*[![:space:]]}"}"
            [[ -n "$msg" ]] || msg="curl failed (exit $code)"
            err=$(jq -nc --argjson now "$now" --arg m "$msg" '{code: "network", message: $m, at: $now}')
        else
            http="${out##*$'\n'}"
            body="${out%$'\n'*}"
            if [[ ! "$http" =~ ^[0-9]{3}$ ]]; then
                err=$(jq -nc --argjson now "$now" '{code: "parse", message: "no HTTP status in curl output", at: $now}')
            elif ((http == 200)); then
                if state=$(jqf 'select(type == "object") | from_api($now) + {source: "api"}' -c <<<"$body" 2>/dev/null) \
                        && [[ -n "$state" ]]; then
                    last=$(jq -c 'del(.retry_at) | .backoff_attempt = 0' <<<"$last")
                else
                    state=""
                    err=$(jq -nc --argjson now "$now" '{code: "parse", message: "response is not valid JSON", http: 200, at: $now}')
                fi
            else
                if ((http == 429)) || { ((http == 403)) && [[ "$rate_left" == 0 ]]; }; then
                    ecode=rate_limited
                elif ((http == 401 || http == 403)); then
                    ecode=unauthorized
                elif ((http == 404)); then
                    ecode=no_copilot
                elif ((http >= 500)); then
                    ecode=network
                else
                    ecode=parse
                fi
                err=$(jq -nc --argjson now "$now" --arg c "$ecode" --argjson h "$http" \
                    '{code: $c, message: "HTTP \($h)", http: $h, at: $now}')
            fi
        fi

        # back off after a 429 or a network error
        if jq -e '.code == "rate_limited" or .code == "network"' <<<"$err" >/dev/null 2>&1; then
            attempt=$(jq -r --argjson n "${#BACKOFF[@]}" '[(.backoff_attempt // 0) + 1, $n] | min' <<<"$last")
            retry_at=$((now + BACKOFF[attempt - 1]))
            last=$(jq -c --argjson a "$attempt" --argjson r "$retry_at" '.backoff_attempt = $a | .retry_at = $r' <<<"$last")
            err=$(jq -c --argjson r "$retry_at" '.retry_at = $r' <<<"$err")
        fi
    fi
fi

# 3) fallback: the last result at any age
[[ -z "$state" ]] && state=$(jq -c '.state // empty' <<<"$last")
[[ -z "$state" ]] && state='{"quotas": []}'

# ---------------------------------------------------------------- sessions --
needs_you() {
    local events="$1" size
    [[ -r "$events" ]] || return 1
    size=$(stat -c %s -- "$events" 2>/dev/null) || return 1
    {
        if ((size > TAIL_BYTES)); then
            # the first, partial line is dropped
            tail -c "$TAIL_BYTES" -- "$events" | sed 1d
        else
            cat -- "$events"
        fi
    } | jq -Rne "$NEEDS_YOU_JQ" >/dev/null 2>&1
}

# The project dir name from workspace.yaml, else the start of the session id
session_name() {
    local dir="$1" cwd base
    cwd=$(sed -n 's/^cwd:[[:space:]]*//p' "$dir/workspace.yaml" 2>/dev/null | head -n 1)
    cwd="${cwd%"${cwd##*[![:space:]]}"}"
    while [[ "$cwd" == [\"\']* ]]; do cwd="${cwd:1}"; done
    while [[ "$cwd" == *[\"\'] ]]; do cwd="${cwd:0:-1}"; done
    cwd="${cwd%/}"
    if [[ -n "$cwd" ]]; then
        printf '%s' "${cwd##*/}"
    else
        base="${dir##*/}"
        printf '%s' "${base:0:8}"
    fi
}

# Live sessions: ~/.copilot/session-state/<id>/inuse.<pid>.lock with a running <pid>.
# Candidates are the sessions in open-sessions-state.json plus recently touched dirs.
total=0 working=0 idle=0 attention=0
waiting=()
if [[ -d "$STATE_DIR" ]]; then
    open_state=$(read_json "$OPEN_STATE_PATH") || open_state='{}'
    declare -A seen=()
    candidates=()
    while IFS= read -r id; do
        [[ -n "$id" && -z "${seen[$id]:-}" ]] || continue
        seen[$id]=1
        candidates+=("$id")
    done < <(jq -r 'keys[]' <<<"$open_state" 2>/dev/null
        find "$STATE_DIR" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -mtime "-$RECENT_DIR_DAYS" -printf '%f\n' 2>/dev/null)

    shopt -s nullglob
    for id in "${candidates[@]}"; do
        dir="$STATE_DIR/$id"
        [[ -d "$dir" ]] || continue
        alive=false
        for lock in "$dir"/inuse.*.lock; do
            pid="${lock##*/inuse.}"
            pid="${pid%.lock}"
            if [[ "$pid" =~ ^[0-9]+$ && -e "/proc/$pid" ]]; then
                alive=true
                break
            fi
        done
        [[ "$alive" == true ]] || continue
        ((total++))
        if needs_you "$dir/events.jsonl"; then
            ((attention++))
            waiting+=("$(session_name "$dir")")
        elif jq -e --arg id "$id" '.[$id].working == true' <<<"$open_state" >/dev/null 2>&1; then
            ((working++))
        else
            ((idle++))
        fi
    done
    shopt -u nullglob
fi
if ((${#waiting[@]})); then
    waiting_json=$(printf '%s\n' "${waiting[@]}" | jq -Rsc 'split("\n") | map(select(. != ""))')
else
    waiting_json='[]'
fi

state=$(jq -c --argjson now "$now" --argjson stale "$STALE_AFTER" --argjson err "$err" \
    --argjson t "$total" --argjson w "$working" --argjson i "$idle" --argjson a "$attention" \
    --argjson waiting "$waiting_json" '
    .quotas = (.quotas // [])
    | .error = $err
    | .stale = (.fetched_at != null and ($now - .fetched_at) > $stale)
    | .sessions = {total: $t, working: $w, idle: $i, attention: $a, waiting: $waiting}' <<<"$state")

# persist for the next call (only real fetches refresh the timestamp)
last=$(jq -c --argjson now "$now" --argjson st "$state" '
    if $st.source == "api" then .state = $st | .fetched_at = ($st.fetched_at // $now) else . end' <<<"$last")
if mkdir -p "$CACHE_DIR" 2>/dev/null; then
    printf '%s\n' "$last" >"$LAST_PATH.tmp" 2>/dev/null && mv -f "$LAST_PATH.tmp" "$LAST_PATH" 2>/dev/null
fi

# ----------------------------------------------------------------- output --
{ read -r text; read -r level; } < <(jq -r --argjson now "$now" --argjson warn "$WARN_AT" --argjson crit "$CRIT_AT" \
    "$JQ_LIB bar_text(\$now), level(\$warn; \$crit)" <<<"$state")

case "$level" in
    crit) color="$COLOR_CRIT" ;;
    warn) color="$COLOR_WARN" ;;
    error) color="$COLOR_ERROR" ;;
    *) color="$COLOR_NORMAL" ;;
esac

details=()
if [[ "$detail" == true ]]; then
    mapfile -t details < <(jqf 'detail($now)[] | "\(.[0])\t\(.[1])"' -r <<<"$state")
fi

# Truecolor where the terminal says so, else the nearest 256-colour entry, else the
# basic magenta/yellow/red/grey.
colors=0
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    if [[ "${COLORTERM:-}" == truecolor || "${COLORTERM:-}" == 24bit || -n "${TERM_PROGRAM:-}" ]]; then
        colors=24
    else
        colors=$(tput colors 2>/dev/null || echo 8)
    fi
fi

paint() {
    local hex="${1#\#}"
    if ((colors == 24)); then
        printf '\033[38;2;%d;%d;%dm' "0x${hex:0:2}" "0x${hex:2:2}" "0x${hex:4:2}"
    elif ((colors >= 256)); then
        case "$1" in
            "$COLOR_CRIT") printf '\033[38;5;203m' ;;
            "$COLOR_WARN") printf '\033[38;5;178m' ;;
            "$COLOR_ERROR") printf '\033[38;5;246m' ;;
            *) printf '\033[38;5;141m' ;;
        esac
    elif ((colors > 0)); then
        case "$1" in
            "$COLOR_CRIT") printf '\033[31m' ;;
            "$COLOR_WARN") printf '\033[33m' ;;
            "$COLOR_ERROR") printf '\033[90m' ;;
            *) printf '\033[35m' ;;
        esac
    fi
}

if ((colors > 0)); then
    printf '%s%s\033[0m %s%s\033[0m\n' "$(paint "$COLOR_ICON")" "$ICON" "$(paint "$color")" "$text"
    for line in "${details[@]}"; do
        printf '  %s%-9s\033[0m %s\n' "$(paint "$COLOR_ERROR")" "${line%%$'\t'*}" "${line#*$'\t'}"
    done
else
    printf '%s %s\n' "$ICON" "$text"
    for line in "${details[@]}"; do
        printf '  %-9s %s\n' "${line%%$'\t'*}" "${line#*$'\t'}"
    done
fi
