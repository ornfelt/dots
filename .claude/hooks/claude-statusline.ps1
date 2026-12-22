# Status line for Claude Code: model, effort and context use, e.g.
# "claude-opus-5-6 - xhigh - 40k/200k (20%)", with middle dots for the dashes
# ("ctx 40k/200k (20%)" with $SHOW_CTX_PREFIX on). Same look as
# ~/.copilot/hooks/copilot-statusline.ps1.
# Linux equivalent: claude-statusline.sh (same output).
#
# Turned on in ~/.claude/settings.json (remove it there to turn it off):
#   "statusLine": {
#     "type": "command",
#     "command": "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"C:/Users/<user>/.claude/hooks/claude-statusline.ps1\""
#   }
# Forward slashes: Claude Code runs the command through Git Bash when it is
# installed, which would drop backslashes.
#
# Claude Code passes the session status as JSON on stdin. Fields used:
#   model.id       a "[1m]" at its end (the 1M context variant) is left out, as the
#                  context part already shows the window size
#   effort.level   missing when the model has no effort setting
#   context_window.total_input_tokens, context_window_size
# The percentage is worked out from those two: used_percentage is relative to the
# auto-compact window, so it wouldn't match the numbers next to it.
#
# Try it:
#   '{"model":{"id":"claude-opus-5-6"},"effort":{"level":"xhigh"},"context_window":{"total_input_tokens":40000,"context_window_size":200000}}' | powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME/.claude/hooks/claude-statusline.ps1"

# Put "ctx " before the context numbers
$SHOW_CTX_PREFIX = $false

# This file stays ASCII: Windows PowerShell reads a .ps1 without a BOM as ANSI
$SEPARATOR = " $([char]0x00B7) "
$INVARIANT = [Globalization.CultureInfo]::InvariantCulture
# stdin and stdout are read and written as UTF-8 bytes: Windows PowerShell would use the
# OEM code page, and changing [Console]'s encodings would change them for the terminal too
$UTF8 = New-Object System.Text.UTF8Encoding($false)

$reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), $UTF8)
try {
    $status = $reader.ReadToEnd() | ConvertFrom-Json -ErrorAction Stop
} catch {
    exit 0
}
if (-not $status) { exit 0 }

# 39839 -> "40k", 1500000 -> "1.5M"
function Format-Tokens([long]$count) {
    # From 999500 on, as that would round to "1000k"
    if ($count -ge 999500) {
        return [string]::Format($INVARIANT, '{0:0.#}M', [Math]::Floor(($count + 50000) / 100000) / 10)
    }
    if ($count -ge 1000) {
        return [string]::Format($INVARIANT, '{0:0}k', [Math]::Floor(($count + 500) / 1000))
    }
    return [string]::Format($INVARIANT, '{0}', $count)
}

$parts = @()

$model = if ($status.model.id) { [string]$status.model.id } else { [string]$status.model.display_name }
$model = $model -replace '\[1m\]$', ''
if ($model) { $parts += $model }

if ($status.effort.level) { $parts += [string]$status.effort.level }

$tokens = $status.context_window.total_input_tokens
$limit = $status.context_window.context_window_size
if ($null -ne $tokens -and $limit -gt 0) {
    $prefix = if ($SHOW_CTX_PREFIX) { 'ctx ' } else { '' }
    $percent = [Math]::Floor((200 * [long]$tokens + $limit) / (2 * $limit))
    $parts += [string]::Format($INVARIANT, '{0}{1}/{2} ({3:0}%)', $prefix, (Format-Tokens $tokens), (Format-Tokens $limit), $percent)
}

$bytes = $UTF8.GetBytes(($parts -join $SEPARATOR) + "`n")
$stdout = [Console]::OpenStandardOutput()
$stdout.Write($bytes, 0, $bytes.Length)
$stdout.Flush()
