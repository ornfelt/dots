# Marks / unmarks the wezterm pane this GitHub Copilot CLI session is running
# in. The Copilot twin of ~/.claude/hooks/wezterm-claude-status.ps1: same state
# directory, same marker and trail format, so ~/.config/wezterm/lua/wezconf/agents (tab icon +
# status line message), send_hotkey.py and wez_bg_tasks.py (phone push) pick
# up Copilot exactly like Claude Code. Markers and trail lines carry
# "agent=copilot" / a trailing "copilot" column so they can be told apart.
#
# Wired up from ~/.copilot/hooks/wezterm-copilot-status.json:
#   agentStop           -> wezterm-copilot-status.ps1 done
#   errorOccurred       -> wezterm-copilot-status.ps1 failed
#   userPromptSubmitted -> wezterm-copilot-status.ps1 clear
#
# Copilot runs the hook with Windows PowerShell (pwsh when installed), with the
# event as JSON on stdin and WEZTERM_PANE / WEZTERM_UNIX_SOCKET inherited from
# the shell copilot was started in. Linux equivalent:
# wezterm-copilot-status.sh (same state directory and file layout).
#
# Every wezterm-gui process numbers its panes from 0, so with two wezterm
# instances open a pane id alone matches a pane in each of them. Markers are
# therefore named "<instance>-<pane>", where the instance is the pid of the gui
# process -- the tail of WEZTERM_UNIX_SOCKET (".../gui-sock-<pid>"), which every
# pane of that instance inherits. "0" when it can't be told.

param([ValidateSet('done', 'failed', 'clear')][string]$Action = 'done')

# Before any cmdlet. The hook runs without the profile, in the terminal Copilot
# draws in, so the first cmdlet that needs a module searches every PSModulePath
# folder and shows "Searching for available modules ... Searching UNC share" as
# a progress bar that flashes over Copilot's screen. No progress, and the
# module folder on the network share (Documents on work PCs) left out of the
# search, as the profile does. The hook command in wezterm-copilot-status.json
# runs no cmdlet before this script for the same reason.
$ProgressPreference = 'SilentlyContinue'
$env:PSModulePath = (@($env:PSModulePath -split ';' | Where-Object { $_ -and -not $_.StartsWith('\\') })) -join ';'

# Not running inside wezterm: nothing to mark
if (-not $env:WEZTERM_PANE) { exit 0 }

$AGENT = 'copilot'
$UNKNOWN_INSTANCE = '0'
$instance = if ($env:WEZTERM_UNIX_SOCKET -match 'gui-sock-(\d+)$') { $Matches[1] } else { $UNKNOWN_INSTANCE }

$home_dir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
# Shared with the Claude Code hook; claude.lua only knows this one directory
$stateDir = Join-Path $home_dir '.wezterm\claude-status'
$markerName = '{0}-{1}' -f $instance, $env:WEZTERM_PANE
$marker = Join-Path $stateDir "$markerName.done"
# Same, while the last turn of this pane ended on an error
$failedMarker = Join-Path $stateDir "$markerName.failed"

if ($Action -eq 'clear') {
    foreach ($path in @($marker, $failedMarker)) {
        try { Remove-Item -LiteralPath $path -Force -ErrorAction Stop } catch { }
    }
    exit 0
}

# Copilot passes the hook payload as JSON on stdin; cwd is the project dir
$label = $null
$data = $null
try {
    $payload = [Console]::In.ReadToEnd()
    if ($payload) { $data = $payload | ConvertFrom-Json; $label = $data.cwd }
} catch { }
if (-not $label) { $label = $env:COPILOT_PROJECT_DIR }
if (-not $label) { $label = (Get-Location).Path }
$label = Split-Path -Leaf $label

# errorOccurred fires for every error, also the ones Copilot retries or that a
# turn carries on after (a failing tool). Only an error that ends the turn is a
# "failed" response, like Claude Code's StopFailure.
$errorType = $null
if ($Action -eq 'failed') {
    if ($data -and $data.recoverable -eq $true) { exit 0 }
    if ($data -and @('tool_execution', 'user_input') -contains [string]$data.errorContext) { exit 0 }

    $errorName = if ($data -and $data.error) { [string]$data.error.name } else { '' }
    $errorText = if ($data -and $data.error) { "$($data.error.name) $($data.error.message)" } else { '' }
    # The same words Claude Code's StopFailure uses where they can be told,
    # otherwise the error's own name (no whitespace, so it can't break the tab
    # separated trail line below)
    $errorType = switch -Regex ($errorText) {
        'rate.?limit|too many requests|\b429\b' { 'rate_limit'; break }
        'quota|billing|credits|budget|payment|\b402\b' { 'billing_error'; break }
        'unauthori[sz]ed|forbidden|authenticat|not logged in|\b401\b|\b403\b' { 'authentication_failed'; break }
        'overloaded|unavailable|timed? ?out|server error|\b50[0234]\b' { 'server_error'; break }
        default {
            if ($errorName -and $errorName -ne 'Error') { $errorName }
            elseif ($data -and $data.errorContext) { [string]$data.errorContext }
            else { 'unknown' }
        }
    }
    $errorType = $errorType -replace '\s+', '_'
}

# agentStop may also come after a turn that ended on an error. The failed
# marker errorOccurred just wrote (the prompt's clear removed any older one) is
# the better news, so leave it and the trail alone.
if ($Action -eq 'done' -and (Test-Path -LiteralPath $failedMarker)) { exit 0 }

# Window and tab of this pane (1-based, in wezterm's own order), for the other
# instances: they can't look into this one's mux. `wezterm cli` talks to the
# instance named by WEZTERM_UNIX_SOCKET, i.e. this one. Skipped when it fails;
# --no-auto-start keeps a dead socket from spawning a wezterm mux server here.
$window = $null
$tab = $null
try {
    $panes = ((& wezterm cli --no-auto-start list --format json 2>$null) -join "`n") | ConvertFrom-Json
    $me = $panes | Where-Object { "$($_.pane_id)" -eq $env:WEZTERM_PANE } | Select-Object -First 1
    if ($me) {
        $windowIds = New-Object System.Collections.ArrayList
        $tabIds = New-Object System.Collections.ArrayList
        foreach ($entry in $panes) {
            if (-not $windowIds.Contains("$($entry.window_id)")) { [void]$windowIds.Add("$($entry.window_id)") }
            if ("$($entry.window_id)" -eq "$($me.window_id)" -and -not $tabIds.Contains("$($entry.tab_id)")) {
                [void]$tabIds.Add("$($entry.tab_id)")
            }
        }
        $window = $windowIds.IndexOf("$($me.window_id)") + 1
        $tab = $tabIds.IndexOf("$($me.tab_id)") + 1
    }
} catch { }

if (-not (Test-Path -LiteralPath $stateDir)) {
    New-Item -ItemType Directory -Force -Path $stateDir | Out-Null
}

# Markers of instances that are gone (and old "<pane>.done" ones from before the
# instance was part of the name) would never be visited again; drop them.
Get-ChildItem -LiteralPath $stateDir -File -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.Name -match '^\d+\.(done|failed)$') {
        try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop } catch { }
    } elseif ($_.Name -match '^(\d+)-\d+\.(done|failed)$' -and $Matches[1] -ne $UNKNOWN_INSTANCE) {
        $gui = Get-Process -Id ([int]$Matches[1]) -ErrorAction SilentlyContinue
        if (-not $gui -or $gui.ProcessName -notlike 'wezterm*') {
            try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop } catch { }
        }
    }
}

# "key=value" lines; claude.lua and send_hotkey.py read label, error, instance,
# window, tab, pane and agent from it. WriteAllText gives UTF-8 without a BOM.
$content = "label=$label`ninstance=$instance`npane=$($env:WEZTERM_PANE)`nagent=$AGENT`n"
if ($window) { $content += "window=$window`ntab=$tab`n" }
if ($errorType) { $content += "error=$errorType`n" }

# One marker per pane: a failure replaces a finished marker and vice versa.
if ($Action -eq 'failed') {
    [System.IO.File]::WriteAllText($failedMarker, $content)
    try { Remove-Item -LiteralPath $marker -Force -ErrorAction Stop } catch { }
} else {
    [System.IO.File]::WriteAllText($marker, $content)
    try { Remove-Item -LiteralPath $failedMarker -Force -ErrorAction Stop } catch { }
}

# Append-only trail of finished responses, the Claude Code hook's format plus
# the agent (the <tmux pane> column the linux hooks fill stays empty here):
#   "<unix ms>\t<pane>\t<label>\tStop\t\t<instance>\t\tcopilot"
#   "<unix ms>\t<pane>\t<label>\tStopFailure\t<error type>\t<instance>\t\tcopilot"
# The marker above is short lived -- claude.lua removes it again as soon as the
# tab it belongs to is the active one -- so anything that wants to *wait* for a
# response to finish (send_hotkey.py) reads this instead. claude.lua only globs
# *.done / *.failed, so the log is invisible to it.
$trail = Join-Path $stateDir 'history.log'
$eventName = if ($errorType) { 'StopFailure' } else { 'Stop' }
$line = "{0}`t{1}`t{2}`t{3}`t{4}`t{5}`t`t{6}`n" -f [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(), $env:WEZTERM_PANE, $label, $eventName, $errorType, $instance, $AGENT

# Several sessions can finish at once; retry a few times if the file is locked
foreach ($attempt in 1..5) {
    try {
        [System.IO.File]::AppendAllText($trail, $line)
        break
    } catch {
        Start-Sleep -Milliseconds 50
    }
}

# Keep it from growing forever
try {
    if ((Get-Item -LiteralPath $trail).Length -gt 64KB) {
        $keep = Get-Content -LiteralPath $trail -Tail 200
        [System.IO.File]::WriteAllLines($trail, $keep)
    }
} catch { }

exit 0
