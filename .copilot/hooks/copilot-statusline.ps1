# Custom status line for the GitHub Copilot CLI: model, effort and context use,
# e.g. "claude-opus-5.5 · xhigh · ctx 40k/200k (20%)".
# Linux equivalent: copilot-statusline.sh (same output).
#
# Not wired up by default. To use it, add to ~/.copilot/settings.json:
#   "statusLine": {
#     "type": "command",
#     "command": "powershell -NoProfile -File ${USERPROFILE}/.copilot/hooks/copilot-statusline.ps1"
#   }
# and toggle it with /statusline (the "custom" item) or
# /settings footer.showCustom on|off; while it is off the script does not run.
# Write the path with ${USERPROFILE}, which Copilot expands: a ~ in the middle
# of the command reaches powershell as it is, and the status line stays blank.
# The custom line is a row of its own under the built-in footer, so turn off
# the footer items it repeats (footer.showModelEffort, footer.showContextWindow).
#
# Copilot passes the session status as JSON on stdin. Fields used:
#   model.id, model.display_name   "<model id> · <effort>" when an effort is set
#   context_window.current_context_tokens, displayed_context_limit and
#   current_context_used_percentage: the numbers behind the footer's "(20%)"

# Windows PowerShell reads stdin in the OEM code page and would garble the
# "·" in display_name; read and write UTF-8 instead
$utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::InputEncoding = $utf8
[Console]::OutputEncoding = $utf8
$SEPARATOR = " $([char]0x00B7) "

$status = [Console]::In.ReadToEnd() | ConvertFrom-Json
if (-not $status) { exit 0 }

$INVARIANT = [Globalization.CultureInfo]::InvariantCulture

# 39839 -> "40k", 1500000 -> "1.5M"
function Format-Tokens([double]$count) {
    if ($count -ge 1000000) { return [string]::Format($INVARIANT, '{0:0.#}M', $count / 1000000) }
    if ($count -ge 1000) { return [string]::Format($INVARIANT, '{0:0}k', $count / 1000) }
    return [string]::Format($INVARIANT, '{0:0}', $count)
}

$modelId = [string]$status.model.id
$displayName = [string]$status.model.display_name
$model = if ($modelId) { $modelId } else { $displayName }
$effort = ''
if ($modelId -and $displayName.StartsWith($modelId) -and $displayName.Length -gt $modelId.Length) {
    $effort = $displayName.Substring($modelId.Length) -replace '^[^A-Za-z0-9]+', ''
}

$parts = @($model)
if ($effort) { $parts += $effort }

$context = $status.context_window
if ($context) {
    $tokens = $context.current_context_tokens
    $limit = $context.displayed_context_limit
    if ($null -eq $limit) { $limit = $context.context_window_size }
    $percent = $context.current_context_used_percentage
    if ($null -eq $percent -and $tokens -and $limit) { $percent = 100 * $tokens / $limit }
    if ($null -ne $tokens -and $limit) {
        $parts += [string]::Format($INVARIANT, 'ctx {0}/{1} ({2:0}%)', (Format-Tokens $tokens), (Format-Tokens $limit), $percent)
    }
}

[Console]::Out.WriteLine($parts -join $SEPARATOR)
