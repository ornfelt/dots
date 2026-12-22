# Tests this config on every wezterm build present: that it loads (a build that can't load a config
# quietly uses the defaults) and the specs. Runs with a scratch home and without the WEZTERM_*
# variables of the terminal it is started from, opens no window. The same as run.sh.
#
# Usage examples:
#   ./run.ps1                          everything
#   ./run.ps1 C:/x/wezterm             the config in another dir (its own tests)
#   ./run.ps1 -Build wecterm           one build
#   ./run.ps1 -Only 'paths: from_uri'  only the specs whose name contains this text
#   ./run.ps1 -Detail                  list the specs that pass too
#   ./run.ps1 -ShowCmd                 print the commands instead of running them
param(
    [Parameter(Position = 0)][Alias('Path')][string]$Dir = (Join-Path $PSScriptRoot '..'),
    [ValidateSet('', 'installed', 'fork', 'wecterm')][string]$Build = '',
    [string]$Only = '',
    [switch]$Detail,
    [switch]$ShowCmd,
    [switch]$Help
)

function Write-Ok($text) { Write-Host $text -ForegroundColor Green }
function Write-Info($text) { Write-Host $text -ForegroundColor Cyan }
function Write-Warn($text) { Write-Host $text -ForegroundColor Yellow }
function Write-Bad($text) { Write-Host $text -ForegroundColor Red; $script:failed = $true }

if ($Help) {
    Get-Content $PSCommandPath | Where-Object { $_ -match '^#' } | ForEach-Object { $_ -replace '^# ?', '' }
    exit 0
}

$onWindows = $env:OS -eq 'Windows_NT'
$codeRoot = if ($env:code_root_dir) { $env:code_root_dir } else { $HOME }
$exe = if ($onWindows) { '.exe' } else { '' }
$installed = if ($onWindows) { "$env:ProgramFiles/WezTerm/wezterm.exe" } else { '/usr/bin/wezterm' }
$weCTermBin = "$codeRoot/dev/c/WecTerm/build-rel/bin"
if (Test-Path "$weCTermBin/Release/wecterm.exe") { $weCTermBin = "$weCTermBin/Release" }
$builds = [ordered]@{
    installed = $installed
    fork      = "$codeRoot/dev/rs/wezterm/target/release/wezterm$exe"
    wecterm   = "$weCTermBin/wecterm$exe"
}
$checkConfig = "$weCTermBin/wecterm-check-config$exe"
$leaderLine = '^Leader: ' # show-keys prints one only when our config loaded: the defaults have none
$failed = $false

$Dir = (Resolve-Path $Dir -ErrorAction Stop).ProviderPath
if (-not (Test-Path "$Dir/wezterm.lua")) { Write-Bad "No wezterm.lua in $Dir"; exit 1 }
$work = Join-Path ([IO.Path]::GetTempPath()) "wezconf_test.$PID"
New-Item -ItemType Directory -Force "$work/home" | Out-Null

# The environment of the runs; $null: unset. Put back at the end.
$testEnv = @{
    HOME = "$work/home"; USERPROFILE = "$work/home"; WEZ_NVIM_SERVERS = '0'; WEZ_BG_TASKS = '0'
    WEZTERM_CONFIG_FILE = $null; WEZTERM_CONFIG_DIR = $null; WEZTERM_UNIX_SOCKET = $null; WEZTERM_PANE = $null
    WEZTERM_EXECUTABLE = $null; XDG_CONFIG_HOME = $null; WEZCONF_TEST_ONLY = $Only; WEZCONF_TEST_OUT = $null
}
$savedEnv = @{}
foreach ($name in $testEnv.Keys) { $savedEnv[$name] = [Environment]::GetEnvironmentVariable($name) }

# Runs a program: its output in $script:output (both streams), or prints the command with -ShowCmd
function Invoke-Program([string]$program, [string[]]$arguments) {
    if ($ShowCmd) { Write-Host "& '$program' $(($arguments | ForEach-Object { "'$_'" }) -join ' ')"; return }
    $script:output = & $program @arguments 2>&1 | ForEach-Object { "$_" }
}

function Test-Load([string]$name) {
    Invoke-Program $builds[$name] @('--config-file', "$Dir/wezterm.lua", 'show-keys')
    if ($ShowCmd) { return }
    if (-not ($output -match $leaderLine)) { Write-Bad "${name}: the config doesn't load"; $output -match 'error' | Select-Object -First 20 }
    elseif ($output -cmatch ' ERROR ') { Write-Bad "${name}: errors while loading"; $output -cmatch ' ERROR ' }
    else { Write-Ok "${name}: loads" }
}

function Test-Specs([string]$name) {
    $results = "$work/results.$name"
    $env:WEZCONF_TEST_OUT = $results
    if ($ShowCmd) { Write-Host "`$env:WEZCONF_TEST_OUT = '$results'; `$env:WEZCONF_TEST_ONLY = '$Only'" }
    Invoke-Program $builds[$name] @('--config-file', "$Dir/tests/run.lua", 'show-keys')
    if ($ShowCmd) { return }
    $lines = if (Test-Path $results) { @(Get-Content $results -Encoding UTF8) } else { @() }
    if ($lines.Count -eq 0 -or $lines[-1] -ne 'done') { Write-Bad "${name}: the specs didn't run"; return }
    $passed = @($lines -cmatch '^ok ')
    $failures = @($lines -cmatch '^FAIL ')
    if ($Detail) { $passed }
    foreach ($line in $failures) { Write-Bad "${name}: $line" }
    Write-Ok "${name}: $($passed.Count) specs passed, $($failures.Count) failed"
}

Write-Info "config $Dir"
$ran = 0
try {
    foreach ($name in $testEnv.Keys) { [Environment]::SetEnvironmentVariable($name, $testEnv[$name]) }
    foreach ($name in $builds.Keys) {
        if ($Build -and $Build -ne $name) { continue }
        if (-not (Test-Path $builds[$name])) { Write-Warn "${name}: not built ($($builds[$name]))"; continue }
        $ran++
        if (-not $Only) { Test-Load $name }
        Test-Specs $name
        if ($name -eq 'wecterm' -and -not $Only -and (Test-Path $checkConfig)) {
            Invoke-Program $checkConfig @('--config-file', "$Dir/wezterm.lua")
            if (-not $ShowCmd -and $LASTEXITCODE -ne 0) { Write-Bad 'wecterm-check-config refuses it'; $output }
        }
    }
}
finally {
    foreach ($name in $savedEnv.Keys) { [Environment]::SetEnvironmentVariable($name, $savedEnv[$name]) }
    Remove-Item -Recurse -Force $work
}
if ($ran -eq 0) { Write-Bad 'No build to test'; exit 1 }
if ($ShowCmd) { exit 0 }
if ($failed) { Write-Bad 'something failed'; exit 1 }
Write-Ok 'all passed'
