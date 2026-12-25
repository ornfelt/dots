# Tests this config on every wezterm build present: that it loads (a build that can't load a config
# quietly uses the defaults) and the specs. Runs with a scratch home and without the WEZTERM_*
# variables of the terminal it is started from, opens no window. Checks the same as run.sh, but in many
# processes at once: every spec loads the modules anew, which takes much longer on Windows.
#
# Usage examples:
#   ./run.ps1                          everything
#   ./run.ps1 C:/x/wezterm             the config in another dir (its own tests)
#   ./run.ps1 -Build wecterm           one build
#   ./run.ps1 -Only 'paths: from_uri'  only the specs whose name contains this text
#   ./run.ps1 -Detail                  list the specs that pass too
#   ./run.ps1 -ShowCmd                 print the commands instead of running them
param(
    [Parameter(Position = 0)][Alias('Path')][string]$Dir = '',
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
$SPEC_SHARDS = 6 # processes the specs of one build are split over
$MAX_PROCESSES = [Math]::Max(2, [int]([Environment]::ProcessorCount / 2)) # leaves room for the user
$TIMEOUT_SECONDS = 100

if (-not $Dir) { $Dir = Join-Path $PSScriptRoot '..' } # empty in param() under powershell -File
$Dir = (Resolve-Path $Dir -ErrorAction Stop).ProviderPath
if (-not (Test-Path "$Dir/wezterm.lua")) { Write-Bad "No wezterm.lua in $Dir"; exit 1 }
$work = Join-Path ([IO.Path]::GetTempPath()) "wezconf_test.$PID"
New-Item -ItemType Directory -Force "$work/home" | Out-Null

# The environment of the runs; $null: unset
$testEnv = @{
    HOME = "$work/home"; USERPROFILE = "$work/home"; WEZ_NVIM_SERVERS = '0'; WEZ_BG_TASKS = '0'
    WEZTERM_CONFIG_FILE = $null; WEZTERM_CONFIG_DIR = $null; WEZTERM_UNIX_SOCKET = $null; WEZTERM_PANE = $null
    WEZTERM_EXECUTABLE = $null; XDG_CONFIG_HOME = $null
}

# Runs programs side by side, at most $MAX_PROCESSES at a time. A job is @{ Name; Program; Arguments; Env };
# it gets its Output (both streams) and ExitCode. With -ShowCmd the commands are printed instead.
function Invoke-Jobs($jobs) {
    if ($ShowCmd) {
        foreach ($job in $jobs) {
            $set = ($job.Env.GetEnumerator() | ForEach-Object { "`$env:$($_.Key) = '$($_.Value)'; " }) -join ''
            Write-Host "$set& '$($job.Program)' $(($job.Arguments | ForEach-Object { "'$_'" }) -join ' ')"
        }
        return
    }
    $waiting = [Collections.Queue]::new($jobs)
    $running = [Collections.ArrayList]::new()
    while ($waiting.Count -or $running.Count) {
        while ($waiting.Count -and $running.Count -lt $MAX_PROCESSES) {
            $job = $waiting.Dequeue()
            $start = [Diagnostics.ProcessStartInfo]::new($job.Program)
            $start.Arguments = ($job.Arguments | ForEach-Object { "`"$_`"" }) -join ' '
            $start.UseShellExecute = $false; $start.CreateNoWindow = $true
            $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
            foreach ($set in $testEnv, $job.Env) {
                foreach ($name in $set.Keys) {
                    if ($null -eq $set[$name]) { $start.EnvironmentVariables.Remove($name) }
                    else { $start.EnvironmentVariables[$name] = $set[$name] }
                }
            }
            $job.Process = [Diagnostics.Process]::Start($start)
            # Read while it runs, or it stops when a pipe is full
            $job.Out = $job.Process.StandardOutput.ReadToEndAsync()
            $job.Err = $job.Process.StandardError.ReadToEndAsync()
            $job.Deadline = (Get-Date).AddSeconds($TIMEOUT_SECONDS)
            [void]$running.Add($job)
        }
        foreach ($job in @($running)) {
            $over = (Get-Date) -gt $job.Deadline
            if ($over -and -not $job.Process.HasExited) { $job.Process.Kill(); Write-Bad "$($job.Name): stopped after $TIMEOUT_SECONDS s" }
            if (-not $job.Process.HasExited) { continue }
            $job.Process.WaitForExit()
            $job.Output = @(($job.Out.Result + "`n" + $job.Err.Result) -split "`r?`n")
            $job.ExitCode = $job.Process.ExitCode
            $running.Remove($job)
        }
        Start-Sleep -Milliseconds 20
    }
}

function Show-Load($job) {
    $name = $job.Build
    if (-not ($job.Output -match $leaderLine)) { Write-Bad "${name}: the config doesn't load"; $job.Output -match 'error' | Select-Object -First 20 }
    elseif ($job.Output -cmatch ' ERROR ') { Write-Bad "${name}: errors while loading"; $job.Output -cmatch ' ERROR ' }
    else { Write-Ok "${name}: loads" }
}

function Show-Specs([string]$name, $jobs) {
    $lines = @()
    foreach ($job in $jobs) {
        $results = $job.Env.WEZCONF_TEST_OUT
        $part = if (Test-Path $results) { @(Get-Content $results -Encoding UTF8) } else { @() }
        if ($part.Count -eq 0 -or $part[-1] -ne 'done') { Write-Bad "$($job.Name): the specs didn't run"; continue }
        $lines += $part
    }
    $passed = @($lines -cmatch '^ok ')
    $failures = @($lines -cmatch '^FAIL ')
    if ($Detail) { $passed }
    foreach ($line in $failures) { Write-Bad "${name}: $line" }
    Write-Ok "${name}: $($passed.Count) specs passed, $($failures.Count) failed"
}

Write-Info "config $Dir"
$jobs = @()
try {
    foreach ($name in $builds.Keys) {
        if ($Build -and $Build -ne $name) { continue }
        $program = $builds[$name]
        if (-not (Test-Path $program)) { Write-Warn "${name}: not built ($program)"; continue }
        if (-not $Only) {
            $jobs += @{ Kind = 'load'; Build = $name; Name = "$name load"; Program = $program; Env = @{}
                Arguments = @('--config-file', "$Dir/wezterm.lua", 'show-keys') }
            if ($name -eq 'wecterm' -and (Test-Path $checkConfig)) {
                $jobs += @{ Kind = 'check'; Build = $name; Name = "$name check"; Program = $checkConfig; Env = @{}
                    Arguments = @('--config-file', "$Dir/wezterm.lua") }
            }
        }
        foreach ($shard in 1..$SPEC_SHARDS) {
            $jobs += @{ Kind = 'specs'; Build = $name; Name = "$name specs $shard/$SPEC_SHARDS"; Program = $program
                Env = @{ WEZCONF_TEST_OUT = "$work/results.$name.$shard"; WEZCONF_TEST_ONLY = $Only; WEZCONF_TEST_SHARD = "$shard/$SPEC_SHARDS" }
                Arguments = @('--config-file', "$Dir/tests/run.lua", 'show-keys') }
        }
    }
    if ($jobs) { Invoke-Jobs $jobs }
    foreach ($name in $(if ($ShowCmd) { @() } else { @($jobs.Build | Select-Object -Unique) })) {
        $mine = @($jobs | Where-Object { $_.Build -eq $name })
        foreach ($job in $mine) {
            if ($job.Kind -eq 'load') { Show-Load $job }
            elseif ($job.Kind -eq 'check' -and $job.ExitCode -ne 0) { Write-Bad 'wecterm-check-config refuses it'; $job.Output }
        }
        Show-Specs $name @($mine | Where-Object { $_.Kind -eq 'specs' })
    }
}
finally { Remove-Item -Recurse -Force $work }
if (-not $jobs) { Write-Bad 'No build to test'; exit 1 }
if ($ShowCmd) { exit 0 }
if ($failed) { Write-Bad 'something failed'; exit 1 }
Write-Ok 'all passed'
