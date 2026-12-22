# Custom status line for the GitHub Copilot CLI: model, effort and context use,
# e.g. "claude-opus-5.5 · xhigh · 40k/200k (20%)" ("ctx 40k/200k (20%)" with
# $SHOW_CTX_PREFIX on).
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
#   model.id, model.display_name   "<model id> · <effort>" when an effort is set,
#     plus " · 1M context" on the long context tier (left out here, as the
#     context part already shows the window size)
#   context_window.current_context_tokens, displayed_context_limit and
#   current_context_used_percentage: the numbers behind the footer's "(20%)"

# Before any cmdlet. Copilot runs this every few seconds in the terminal it
# draws in, and without the profile the first cmdlet that needs a module
# (New-Object here) searches every PSModulePath folder, showing "Searching for
# available modules ... Searching UNC share" and "Preparing modules for first
# use" as a progress bar that flashed over Copilot's screen. No progress, and
# the module folder on the network share (Documents on work PCs) left out of
# the search, as the profile does.
$ProgressPreference = 'SilentlyContinue'
$env:PSModulePath = (@($env:PSModulePath -split ';' | Where-Object { $_ -and -not $_.StartsWith('\\') })) -join ';'

# Put "ctx " before the context numbers
$SHOW_CTX_PREFIX = $false

# Windows PowerShell reads stdin in the OEM code page and would garble the
# "·" in display_name; read and write UTF-8 instead
$utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::InputEncoding = $utf8
[Console]::OutputEncoding = $utf8
$MIDDLE_DOT = [char]0x00B7
$SEPARATOR = " $MIDDLE_DOT "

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
$parts = @($model)
if ($modelId -and $displayName.StartsWith($modelId)) {
    foreach ($part in $displayName.Substring($modelId.Length).Split($MIDDLE_DOT)) {
        $part = ($part -replace '^[^A-Za-z0-9]+', '').Trim()
        if ($part -and $part -notmatch 'context$') { $parts += $part }
    }
}

$context = $status.context_window
if ($context) {
    $tokens = $context.current_context_tokens
    $limit = $context.displayed_context_limit
    if ($null -eq $limit) { $limit = $context.context_window_size }
    $percent = $context.current_context_used_percentage
    if ($null -eq $percent -and $tokens -and $limit) { $percent = 100 * $tokens / $limit }
    if ($null -ne $tokens -and $limit) {
        $prefix = if ($SHOW_CTX_PREFIX) { 'ctx ' } else { '' }
        $parts += [string]::Format($INVARIANT, '{0}{1}/{2} ({3:0}%)', $prefix, (Format-Tokens $tokens), (Format-Tokens $limit), $percent)
    }
}

[Console]::Out.WriteLine($parts -join $SEPARATOR)
