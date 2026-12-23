#!/usr/bin/env bash
# Marks / unmarks the wezterm pane this GitHub Copilot CLI session is running
# in. The Copilot twin of ~/.claude/hooks/wezterm-claude-status.sh: same state
# directory, same marker and trail format, so ~/.config/wezterm/lua/wezconf/agents (tab icon +
# status line message), send_hotkey.py and wez_bg_tasks.py (phone push) pick
# up Copilot exactly like Claude Code. Markers and trail lines carry
# "agent=copilot" / a trailing "copilot" column so they can be told apart.
#
# Wired up from ~/.copilot/hooks/wezterm-copilot-status.json:
#   agentStop           -> wezterm-copilot-status.sh done
#   errorOccurred       -> wezterm-copilot-status.sh failed
#   userPromptSubmitted -> wezterm-copilot-status.sh clear
#
# Copilot passes the event as JSON on stdin; WEZTERM_PANE, WEZTERM_UNIX_SOCKET,
# TMUX and TMUX_PANE are inherited from the shell copilot was started in.
# Windows equivalent: wezterm-copilot-status.ps1 (same state directory and file
# layout).
#
# Every wezterm-gui process numbers its panes from 0, so with two wezterm
# instances open a pane id alone matches a pane in each of them. Markers are
# therefore named "<instance>-<pane>", where the instance is the pid of the gui
# process -- the tail of WEZTERM_UNIX_SOCKET (".../gui-sock-<pid>"), which every
# pane of that instance inherits. "0" when it can't be told.
#
# Inside tmux the same events also go to the tmux status script: an icon on the
# tmux window and a status line message (does nothing while @claude-status is
# off in ~/.tmux.conf). That works without wezterm too. A tmux-copilot-status.sh
# next to this script wins, otherwise Claude Code's tmux-claude-status.sh (next
# to this script, or in ~/.claude/hooks) is used.

set -u

action="${1:-done}"
agent="copilot"

script_dir="$(dirname "$0")"
tmux_status=""
for candidate in "$script_dir/tmux-copilot-status.sh" "$script_dir/tmux-claude-status.sh" \
    "${HOME}/.claude/hooks/tmux-claude-status.sh"; do
  if [ -f "$candidate" ]; then
    tmux_status="$candidate"
    break
  fi
done
in_tmux=""
if [ -n "${TMUX:-}" ] && [ -n "${TMUX_PANE:-}" ] && [ -n "$tmux_status" ]; then
  in_tmux=1
fi

# Not running inside wezterm or tmux: nothing to mark
[ -n "${WEZTERM_PANE:-}" ] || [ -n "$in_tmux" ] || exit 0

UNKNOWN_INSTANCE="0"
instance="${WEZTERM_UNIX_SOCKET:-}"
instance="${instance##*gui-sock-}"
case "$instance" in ''|*[!0-9]*) instance="$UNKNOWN_INSTANCE";; esac

# Shared with the Claude Code hook; markers.lua only knows this one directory
state_dir="${HOME}/.wezterm/claude-status"
marker_name="${instance}-${WEZTERM_PANE:-}"
marker="${state_dir}/${marker_name}.done"
# Same, while the last turn of this pane ended on an error
failed_marker="${state_dir}/${marker_name}.failed"

if [ "$action" = "clear" ]; then
  [ -z "$in_tmux" ] || bash "$tmux_status" clear
  [ -z "${WEZTERM_PANE:-}" ] || rm -f "$marker" "$failed_marker"
  exit 0
fi

# Copilot passes the hook payload as JSON on stdin; cwd is the project dir
payload="$(cat 2>/dev/null || true)"
# The value of a top level string key (the payload is a single line of json)
json_string() {
  printf '%s' "$payload" | sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
}
cwd="$(json_string cwd)"
[ -n "$cwd" ] || cwd="${COPILOT_PROJECT_DIR:-$PWD}"

# errorOccurred fires for every error, also the ones Copilot retries or that a
# turn carries on after (a failing tool). Only an error that ends the turn is a
# "failed" response, like Claude Code's StopFailure. The error type is one of
# the words Claude Code's StopFailure uses where it can be told, otherwise the
# error's own name (whitespace squeezed out, so it can't break the tab
# separated trail line below).
error_type=""
if [ "$action" = "failed" ]; then
  if printf '%s' "$payload" | grep -Eq '"recoverable"[[:space:]]*:[[:space:]]*true'; then
    exit 0
  fi
  error_context="$(json_string errorContext)"
  case "$error_context" in tool_execution|user_input) exit 0;; esac

  error_name="$(json_string name)"
  error_message="$(json_string message)"
  error_text="$(printf '%s %s' "$error_name" "$error_message" | tr '[:upper:]' '[:lower:]')"
  if printf '%s' "$error_text" | grep -Eq 'rate.?limit|too many requests|(^|[^0-9])429([^0-9]|$)'; then
    error_type="rate_limit"
  elif printf '%s' "$error_text" | grep -Eq 'quota|billing|credits|budget|payment|(^|[^0-9])402([^0-9]|$)'; then
    error_type="billing_error"
  elif printf '%s' "$error_text" | grep -Eq 'unauthori[sz]ed|forbidden|authenticat|not logged in|(^|[^0-9])40[13]([^0-9]|$)'; then
    error_type="authentication_failed"
  elif printf '%s' "$error_text" | grep -Eq 'overloaded|unavailable|timed? ?out|server error|(^|[^0-9])50[0234]([^0-9]|$)'; then
    error_type="server_error"
  elif [ -n "$error_name" ] && [ "$error_name" != "Error" ]; then
    error_type="$error_name"
  elif [ -n "$error_context" ]; then
    error_type="$error_context"
  else
    error_type="unknown"
  fi
  error_type="$(printf '%s' "$error_type" | tr -s '[:space:]' '_')"
fi

# agentStop may also come after a turn that ended on an error. The failed
# marker errorOccurred just wrote (the prompt's clear removed any older one) is
# the better news, so leave it and the trail alone.
if [ "$action" = "done" ] && [ -n "${WEZTERM_PANE:-}" ] && [ -e "$failed_marker" ]; then
  exit 0
fi

# tmux first: it takes milliseconds, the wezterm cli below up to 5 seconds
[ -z "$in_tmux" ] || bash "$tmux_status" "$action" "$(basename -- "$cwd")" "$error_type"

# The rest is wezterm's
[ -n "${WEZTERM_PANE:-}" ] || exit 0

# Window and tab of this pane (1-based, in wezterm's own order), for the other
# instances: they can't look into this one's mux. `wezterm cli` talks to the
# instance named by WEZTERM_UNIX_SOCKET, i.e. this one. Needs python3 for the
# json; skipped when anything is missing. --no-auto-start keeps a dead socket
# from spawning a wezterm mux server here, and timeout anything else that hangs.
location=""
if command -v wezterm >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
  cli="wezterm"
  command -v timeout >/dev/null 2>&1 && cli="timeout 5 wezterm"
  location="$($cli cli --no-auto-start list --format json 2>/dev/null | python3 -c '
import json, sys
pane = sys.argv[1]
try:
    entries = json.load(sys.stdin)
except ValueError:
    sys.exit(0)
me = next((e for e in entries if str(e.get("pane_id")) == pane), None)
if me is None:
    sys.exit(0)
windows, tabs = [], []
for e in entries:
    if e.get("window_id") not in windows:
        windows.append(e.get("window_id"))
    if e.get("window_id") == me.get("window_id") and e.get("tab_id") not in tabs:
        tabs.append(e.get("tab_id"))
print("%d %d" % (windows.index(me.get("window_id")) + 1, tabs.index(me.get("tab_id")) + 1))
' "$WEZTERM_PANE" 2>/dev/null || true)"
fi

mkdir -p "$state_dir"
label="$(basename "$cwd")"

# Markers of instances that are gone (and old "<pane>.done" ones from before the
# instance was part of the name) would never be visited again; drop them.
for path in "$state_dir"/*.done "$state_dir"/*.failed; do
  [ -e "$path" ] || continue
  name="$(basename "$path")"
  case "$name" in
    [0-9]*-[0-9]*.*)
      pid="${name%%-*}"
      if [ "$pid" != "$UNKNOWN_INSTANCE" ] && ! kill -0 "$pid" 2>/dev/null; then
        rm -f "$path"
      fi
      ;;
    *) case "${name%.*}" in *[!0-9]*) ;; *) rm -f "$path";; esac ;;
  esac
done

# "key=value" lines; markers.lua and send_hotkey.py read label, error, instance,
# window, tab, pane and agent from it
content="label=${label}
instance=${instance}
pane=${WEZTERM_PANE}
agent=${agent}
"
if [ -n "$location" ]; then
  content="${content}window=${location% *}
tab=${location#* }
"
fi
[ -z "$error_type" ] || content="${content}error=${error_type}
"

# One marker per pane: a failure replaces a finished marker and vice versa
if [ "$action" = "failed" ]; then
  printf '%s' "$content" > "$failed_marker"
  rm -f "$marker"
else
  printf '%s' "$content" > "$marker"
  rm -f "$failed_marker"
fi

# Append-only trail of finished responses, the Claude Code hook's format plus
# the agent:
#   "<unix ms>\t<pane>\t<label>\tStop\t\t<instance>\t<tmux pane>\tcopilot"
#   "<unix ms>\t<pane>\t<label>\tStopFailure\t<error type>\t<instance>\t<tmux pane>\tcopilot"
# <tmux pane> is $TMUX_PANE ("%7"), empty outside tmux: every tmux window inside
# one wezterm pane shares that pane's id, so only this one tells them apart.
# The marker above is short lived -- markers.lua removes it again as soon as the
# tab it belongs to is the active one -- so anything that wants to *wait* for a
# response to finish (send_hotkey.py) reads this instead. markers.lua only globs
# *.done / *.failed, so the log is invisible to it. A single short line with >>
# is written atomically, so parallel sessions can't interleave.
trail="${state_dir}/history.log"
now_ms="$(date +%s%3N 2>/dev/null)"
case "$now_ms" in *N*|"") now_ms="$(( $(date +%s) * 1000 ))";; esac
event_name="Stop"
[ -z "$error_type" ] || event_name="StopFailure"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$now_ms" "$WEZTERM_PANE" "$label" "$event_name" "$error_type" "$instance" "${TMUX_PANE:-}" "$agent" >> "$trail"

# Keep it from growing forever
if [ "$(wc -c < "$trail" 2>/dev/null || echo 0)" -gt 65536 ]; then
  tail -n 200 "$trail" > "${trail}.tmp" && mv -f "${trail}.tmp" "$trail"
fi

exit 0
