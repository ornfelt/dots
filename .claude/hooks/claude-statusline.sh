#!/usr/bin/env bash
# Status line for Claude Code: model, effort and context use, e.g.
# "claude-opus-5-6 · xhigh · 40k/200k (20%)" ("ctx 40k/200k (20%)" with
# SHOW_CTX_PREFIX on). Same look as ~/.copilot/hooks/copilot-statusline.sh.
# Windows equivalent: claude-statusline.ps1 (same output).
#
# Turned on in ~/.claude/settings.json (remove it there to turn it off):
#   "statusLine": {
#     "type": "command",
#     "command": "bash \"$HOME/.claude/hooks/claude-statusline.sh\""
#   }
#
# Claude Code passes the session status as JSON on stdin. Fields used:
#   model.id       a "[1m]" at its end (the 1M context variant) is left out, as the
#                  context part already shows the window size
#   effort.level   missing when the model has no effort setting
#   context_window.total_input_tokens, context_window_size
# The percentage is worked out from those two: used_percentage is relative to the
# auto-compact window, so it wouldn't match the numbers next to it.
# Needs jq, or python3 when jq is missing; prints nothing without either.
#
# Try it:
#   echo '{"model":{"id":"claude-opus-5-6"},"effort":{"level":"xhigh"},"context_window":{"total_input_tokens":40000,"context_window_size":200000}}' | bash ~/.claude/hooks/claude-statusline.sh

set -u

# Put "ctx " before the context numbers
SHOW_CTX_PREFIX=false

SEPARATOR=" · "
# Between the extracted fields; not whitespace, so empty fields survive `read`
FIELD_SEP=$'\x1f'

status="$(cat)"

if command -v jq >/dev/null 2>&1; then
  fields="$(printf '%s' "$status" | jq -r '
    [ (.model.id // .model.display_name // ""),
      (.effort.level // ""),
      (.context_window.total_input_tokens // "" | tostring),
      (.context_window.context_window_size // "" | tostring) ]
    | join("\u001f")' 2>/dev/null)" || exit 0
elif command -v python3 >/dev/null 2>&1; then
  fields="$(printf '%s' "$status" | python3 -c '
import json, sys
s = json.loads(sys.stdin.buffer.read().decode("utf-8"))
m = s.get("model") or {}
c = s.get("context_window") or {}
values = [m.get("id") or m.get("display_name"), (s.get("effort") or {}).get("level"),
          c.get("total_input_tokens"), c.get("context_window_size")]
line = "\x1f".join("" if v is None else str(v) for v in values)
sys.stdout.buffer.write(line.encode("utf-8"))
' 2>/dev/null)" || exit 0
else
  exit 0
fi

IFS="$FIELD_SEP" read -r model effort tokens limit <<< "$fields"

# 39839 -> "40k", 1500000 -> "1.5M"
format_tokens() {
  local count="$1"
  # From 999500 on, as that would round to "1000k"
  if [ "$count" -ge 999500 ]; then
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

line="${model%"[1m]"}"
[ -z "$effort" ] || line="${line:+$line$SEPARATOR}$effort"

if [[ "$tokens" =~ ^[0-9]+$ && "$limit" =~ ^[1-9][0-9]*$ ]]; then
  prefix=""
  [ "$SHOW_CTX_PREFIX" != true ] || prefix="ctx "
  percent=$(( (200 * tokens + limit) / (2 * limit) ))
  line="${line:+$line$SEPARATOR}${prefix}$(format_tokens "$tokens")/$(format_tokens "$limit") ($percent%)"
fi

printf '%s\n' "$line"
