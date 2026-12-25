# Moves the wezterm config that this one replaced out of the way: migrate_old_layout.sh for Windows, where
# its modules were in ~/.wezterm. wezterm reads ~/.wezterm.lua before ~/.config/wezterm/wezterm.lua, so as
# long as the old file is there, it wins. Every script that installs the config runs this, so a leftover
# that comes back is caught too. Nothing is deleted or overwritten:
#   - ~/.wezterm.lua and its modules in ~/.wezterm move to ~/.wezterm/old_config_<date>/, at the same place
#     below it as below the home dir
#   - saved sessions are copied to ~/.wezterm/sessions, except those it has already
# To go back: move them to where they were, and run no install script.
#
# Usage examples:
#   ./migrate_old_layout.ps1                 this user's home dir
#   ./migrate_old_layout.ps1 C:/x/some_home  another one, also as -HomeDir <dir>
#   ./migrate_old_layout.ps1 -List           only list what would move
#   ./migrate_old_layout.ps1 -ShowCmd        print the command, don't run it
param(
    [Parameter(Position = 0)][string]$HomeDir = $env:USERPROFILE,
    [switch]$List,
    [switch]$ShowCmd,
    [switch]$Help
)

$CONFIG_DIR = '.config\wezterm'
$STATE_DIR = '.wezterm'
$SESSIONS = "$STATE_DIR\sessions"
$OLD_MAIN = '.wezterm.lua'
$OLD_SESSIONS = "$STATE_DIR\wezterm-session-manager"
$SESSION_FILES = 'wezterm_state_*.json'
$OLD_MODULES = 'status', 'bg_status', 'claude', 'claude_usage', 'nvim_server', 'wezterm'
# The main file first: cut off halfway, the new config is in charge already
$OLD_FILES = @($OLD_MAIN) + ($OLD_MODULES | ForEach-Object { "$STATE_DIR\$_.lua" }) + $OLD_SESSIONS
$NEEDED = 'wezterm.lua', 'lua\wezconf\init.lua' # without these there is no config to switch to

function Write-Ok($text) { Write-Host $text -ForegroundColor Green }
function Write-Warn($text) { Write-Host $text -ForegroundColor Yellow }
function Write-Detail($text) { Write-Host "  $text" -ForegroundColor DarkGray }
function Stop-Move($text) { Write-Host $text -ForegroundColor Red; exit 1 }

if ($Help) {
    Get-Content -LiteralPath $PSCommandPath | Where-Object { $_ -match '^#' } | ForEach-Object { $_ -replace '^# ?', '' }
    exit 0
}

if (-not $HomeDir) { Stop-Move 'No home dir: give one (see -Help)' }
$HomeDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($HomeDir).TrimEnd('\', '/')
if ($ShowCmd) {
    $quoted = $PSCommandPath, $HomeDir | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }
    Write-Host "& $($quoted[0]) -HomeDir $($quoted[1])$(if ($List) { ' -List' })"
    exit 0
}

$found = @($OLD_FILES | Where-Object { Test-Path -LiteralPath "$HomeDir\$_" })
if ($found.Count -eq 0) {
    Write-Ok "No old wezterm config in $HomeDir"
    exit 0
}
foreach ($file in $NEEDED) {
    if (-not (Test-Path -LiteralPath "$HomeDir\$CONFIG_DIR\$file" -PathType Leaf)) {
        Stop-Move "$HomeDir\$CONFIG_DIR has no ${file}: the old wezterm config stays in charge"
    }
}

$base = "$STATE_DIR\old_config_$(Get-Date -Format 'yyyy-MM-dd')"
$oldDir = $base
for ($n = 2; Test-Path -LiteralPath "$HomeDir\$oldDir"; $n++) { $oldDir = "${base}_$n" }

try {
    $sessionFiles = @(Get-ChildItem -LiteralPath "$HomeDir\$OLD_SESSIONS" -Filter $SESSION_FILES -File -ErrorAction SilentlyContinue)
    foreach ($file in $sessionFiles) {
        $target = "$HomeDir\$SESSIONS\$($file.Name)"
        if (Test-Path -LiteralPath $target) { Write-Detail "$($file.Name): in $SESSIONS already"; continue }
        Write-Detail "copy $OLD_SESSIONS\$($file.Name) to $SESSIONS"
        if ($List) { continue }
        [IO.Directory]::CreateDirectory("$HomeDir\$SESSIONS") | Out-Null
        Copy-Item -LiteralPath $file.FullName -Destination $target -ErrorAction Stop
    }
    foreach ($file in $found) {
        Write-Detail "move $file to $oldDir"
        if ($List) { continue }
        [IO.Directory]::CreateDirectory((Split-Path "$HomeDir\$oldDir\$file")) | Out-Null
        Move-Item -LiteralPath "$HomeDir\$file" -Destination "$HomeDir\$oldDir\$file" -ErrorAction Stop
    }
} catch {
    Stop-Move "Can't move the old wezterm config: $_"
}
if ($List) {
    Write-Warn "$($found.Count) old file(s) or dir(s) would move to $HomeDir\$oldDir"
    exit 0
}
Write-Ok "The old wezterm config is in $HomeDir\$oldDir now"
Write-Warn 'Restart wezterm: open windows keep the old config, and show an error when they load it again'
Write-Warn 'Not from one of their panes: those hand the old path (WEZTERM_CONFIG_FILE) on to what they start'
exit 0
