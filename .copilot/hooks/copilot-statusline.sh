#!/usr/bin/env bash
# Custom status line for the GitHub Copilot CLI: model, effort and context use,
# e.g. "claude-opus-5.5 · xhigh · 40k/200k (20%)" ("ctx 40k/200k (20%)" with
# SHOW_CTX_PREFIX on).
# Windows equivalent: copilot-statusline.ps1 (same output).
#
# Not wired up by default. To use it, add to ~/.copilot/settings.json:
#   "statusLine": {
#     "type": "command",
#     "command": "bash ${HOME}/.copilot/hooks/copilot-statusline.sh"
#   }
# and toggle it with /statusline (the "custom" item) or
# /settings footer.showCustom on|off; while it is off the script does not run.
# The custom line is a row of its own under the built-in footer, so turn off
# the footer items it repeats (footer.showModelEffort, footer.showContextWindow).
#
# Copilot passes the session status as JSON on stdin. Fields used:
#   model.id, model.display_name   "<model id> · <effort>" when an effort is set,
#     plus " · 1M context" on the long context tier (left out here, as the
#     context part already shows the window size)
#   context_window.current_context_tokens, displayed_context_limit and
#   current_context_used_percentage: the numbers behind the footer's "(20%)"
# Needs jq, or python3 when jq is missing; prints nothing without either.

set -u
# A dot for decimals in printf whatever the user's locale; sed below then sees
# the "·" as two non-alphanumeric bytes, which is all it needs
export LC_ALL=C

# Put "ctx " before the context numbers
SHOW_CTX_PREFIX=false

MIDDLE_DOT="·"
SEPARATOR=" $MIDDLE_DOT "
# Between the extracted fields; not whitespace, so empty fields survive `read`
FIELD_SEP=$'\x1f'

status="$(cat)"

if command -v jq >/dev/null 2>&1; then
  fields="$(printf '%s' "$status" | jq -r '
    (.context_window // {}) as $c
    | [ (.model.id // ""),
        (.model.display_name // ""),
        ($c.current_context_tokens // "" | tostring),
        ($c.displayed_context_limit // $c.context_window_size // "" | tostring),
        ($c.current_context_used_percentage // "" | tostring) ]
    | join("\u001f")' 2>/dev/null)" || exit 0
elif command -v python3 >/dev/null 2>&1; then
  fields="$(printf '%s' "$status" | python3 -c '
import json, sys
s = json.loads(sys.stdin.buffer.read().decode("utf-8"))
m = s.get("model") or {}
c = s.get("context_window") or {}
limit = c.get("displayed_context_limit")
if limit is None:
    limit = c.get("context_window_size")
values = [m.get("id"), m.get("display_name"), c.get("current_context_tokens"),
          limit, c.get("current_context_used_percentage")]
line = "\x1f".join("" if v is None else str(v) for v in values)
sys.stdout.buffer.write(line.encode("utf-8"))
' 2>/dev/null)" || exit 0
else
  exit 0
fi

IFS="$FIELD_SEP" read -r model_id display_name tokens limit percent <<< "$fields"

# Whole numbers only (the percentage can come as 19.9)
round() { printf '%.0f' "$1" 2>/dev/null; }

# 39839 -> "40k", 1500000 -> "1.5M"
format_tokens() {
  local count
  count="$(round "$1")"
  if [ "$count" -ge 1000000 ]; then
    local tenths=$(( (count + 50000) / 100000 ))
    if [ $(( tenths % 10 )) -eq 0 ]; then
      printf '%dM' $(( tenths / 10 ))
    else
      printf '%d.%dM' $(( tenths / 10 )) $(( tenths % 10 ))
    fi
  elif [ "$count" -ge 1000 ]; then
    printf '%dk' $(( (count + 500) / 1000 ))
  else
    printf '%d' "$count"
  fi
}

model="${model_id:-$display_name}"
line="$model"
suffix="${display_name#"$model_id"}"
if [ -n "$model_id" ] && [ "$suffix" != "$display_name" ] && [ -n "$suffix" ]; then
  IFS="$FIELD_SEP" read -r -a suffix_parts <<< "${suffix//"$MIDDLE_DOT"/$FIELD_SEP}"
  for part in "${suffix_parts[@]}"; do
    part="$(printf '%s' "$part" | sed 's/^[^[:alnum:]]*//; s/[[:space:]]*$//')"
    case "$part" in
      ''|*[Cc]ontext) ;;
      *) line="${line}${SEPARATOR}${part}" ;;
    esac
  done
fi

if [ -n "$tokens" ] && [ -n "$limit" ] && [ "$(round "$limit")" -gt 0 ]; then
  if [ -z "$percent" ]; then
    percent=$(( (200 * $(round "$tokens") + $(round "$limit")) / (2 * $(round "$limit")) ))
  fi
  prefix=""
  [ "$SHOW_CTX_PREFIX" != true ] || prefix="ctx "
  line="${line}${SEPARATOR}${prefix}$(format_tokens "$tokens")/$(format_tokens "$limit") ($(round "$percent")%)"
fi

printf '%s\n' "$line"
