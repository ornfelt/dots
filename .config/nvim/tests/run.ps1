<#
Runs the config's headless tests on Windows, as tests/run.sh does on Linux: a clean start
(plain and with a file of each main filetype, no error or warning allowed), then every spec in
tests/spec (or the ones named). Nothing of the user's state is touched: each nvim gets scratch
data / state / cache dirs (the plugin dir joined in by a junction), a copy of the settings file
and scratch paths for the keymap export and the load log. Several nvims run at a time (-Jobs),
each in its own dirs; the specs in $AloneSpecs run one by one after the others.

Usage examples:
  # everything:
  tests\run.ps1

  # only the specs whose name contains "paths" or "settings" (case-insensitive):
  tests\run.ps1 paths settings

  # one nvim at a time (a slow or busy PC):
  tests\run.ps1 -Jobs 1

  # a spec file by path, without the startup checks:
  tests\run.ps1 -NoStartup -Spec tests\spec\flags_spec.lua

  # the runnable backup or another NVIM_APPNAME copy of the config:
  tests\run.ps1 -AppName nvim_lazy_test

  # print the commands instead of running them:
  tests\run.ps1 -DebugCmd
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)] [string[]] $Names = @(),
    [string[]] $Spec = @(),
    [string] $AppName = 'nvim',
    [string] $Settings = '',
    [ValidateRange(1, 32)] [int] $Jobs = 4,
    [switch] $NoStartup,
    [switch] $NoSpecs,
    [Alias('d')] [switch] $DebugCmd
)

function Write-Step([string] $m) { Write-Host "`n==> $m" -ForegroundColor Blue }
function Write-Ok([string] $m) { Write-Host "[ok] $m" -ForegroundColor Green }
function Write-Warn([string] $m) { Write-Host "[!] $m" -ForegroundColor Yellow }
function Write-Err([string] $m) { Write-Host "[x] $m" -ForegroundColor Red }
function Write-Cmd([string] $m) { Write-Host $m -ForegroundColor DarkGray }

$TestsDir = $PSScriptRoot
$SettingsFile = 'nvim_config.txt'
$StartupTimeoutS = 120
$QuitAfterMs = 1500 # after the start, so what it defers prints too
$SpecTimeoutS = 900 # the language server checks wait for slow servers (roslyn, jdtls, rust-analyzer)
$DataSuffix = '-data' # nvim on Windows: <XDG_DATA_HOME>\<appname>-data
$TimeoutCode = 124
$PollMs = 50
# how long a run's output is waited for once nvim has quit, and the size of one read
$DrainMs = 2000
$ReadSize = 4096
# specs that start many nvims or servers themselves: they run alone
$AloneSpecs = @('lsp_servers_spec.lua', 'module_cache_spec.lua')
$StartupFixtures = @('sample.lua', 'sample.py', 'sample.c', 'sample.cs', 'sample.go', 'sample.rs', 'sample.sh', 'sample.ps1', 'sample.sql', 'sample.md', 'sample.ts', 'sample.json')

$NvimExe = (Get-Command nvim -ErrorAction Stop).Source
$configDir = Join-Path $env:LOCALAPPDATA $AppName
$realData = Join-Path $env:LOCALAPPDATA ($AppName + $DataSuffix)
if (-not (Test-Path $configDir)) { Write-Err "no config dir $configDir"; exit 2 }
if (-not (Test-Path (Join-Path $realData 'site'))) { Write-Err "no plugin dir $realData\site: start the config once first"; exit 2 }
if (-not $Settings) { $Settings = Join-Path $realData $SettingsFile }

if ($Spec.Count -eq 0) {
    foreach ($f in Get-ChildItem (Join-Path $TestsDir 'spec') -Filter '*_spec.lua') {
        if ($Names.Count -eq 0 -or ($Names | Where-Object { $f.Name -like "*$_*" })) { $Spec += $f.FullName }
    }
}

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('nvim_tests.' + [IO.Path]::GetRandomFileName())

function New-Root([string] $root) {
    if ($DebugCmd) { return }
    $data = Join-Path $root "data\$AppName$DataSuffix"
    New-Item -ItemType Directory -Force -Path $data, (Join-Path $root 'state'), (Join-Path $root 'cache') | Out-Null
    New-Item -ItemType Junction -Path (Join-Path $data 'site') -Target (Join-Path $realData 'site') | Out-Null
    if (Test-Path $Settings) { Copy-Item $Settings (Join-Path $data $SettingsFile) }
    Copy-Item -Recurse (Join-Path $TestsDir 'fixtures') (Join-Path $root 'fixtures')
}

function Get-TestEnv([string] $root) {
    [ordered]@{
        NVIM_APPNAME       = $AppName
        XDG_DATA_HOME      = Join-Path $root 'data'
        XDG_STATE_HOME     = Join-Path $root 'state'
        XDG_CACHE_HOME     = Join-Path $root 'cache'
        NVIM_CONFIG_STORE  = Join-Path $root "data\$AppName$DataSuffix\$SettingsFile"
        NVIM_KEYMAP_EXPORT = Join-Path $root 'keymap_export.txt'
        NVIM_LOAD_LOG      = Join-Path $root 'load.log'
        NVIM_TS_CHECK      = '0'
        NVCONF_TESTS       = $TestsDir -replace '\\', '/'
        NVCONF_TEST_ROOT   = $root -replace '\\', '/'
        # the AI providers' keys unset: no test may reach a provider with the user's own key
        OPENAI_API_KEY     = $null
        ANTHROPIC_API_KEY  = $null
        GEMINI_API_KEY     = $null
        GOOGLE_API_KEY     = $null
    }
}

# an argument as a Windows program reads it back (CommandLineToArgvW): PowerShell 5.1 drops the
# double quotes inside an argument it passes itself
function ConvertTo-NativeArg([string] $a) {
    if ($a -and $a -notmatch '[\s"]') { return $a }
    '"' + (($a -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}

# starts nvim in a root with its env, stdin empty; prints the command instead with -DebugCmd
function Start-Nvim([string] $root, [string[]] $nvimArgs) {
    $envVars = Get-TestEnv $root
    if ($DebugCmd) {
        $sets = ($envVars.GetEnumerator() | ForEach-Object { "`$env:$($_.Key) = '$($_.Value)'" }) -join '; '
        $quoted = ($nvimArgs | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ' '
        Write-Cmd "$sets; Push-Location '$root'; `$null | nvim $quoted; Pop-Location"
        return
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $NvimExe
    $psi.Arguments = ($nvimArgs | ForEach-Object { ConvertTo-NativeArg $_ }) -join ' '
    $psi.WorkingDirectory = $root
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $psi.RedirectStandardOutput = $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    foreach ($kv in $envVars.GetEnumerator()) {
        if ($null -eq $kv.Value) { $psi.EnvironmentVariables.Remove($kv.Key) } else { $psi.EnvironmentVariables[$kv.Key] = $kv.Value }
    }
    $proc = [System.Diagnostics.Process]::Start($psi)
    $proc.StandardInput.Close()
    # both streams read in the background: a full pipe would block nvim
    $streams = foreach ($reader in $proc.StandardOutput, $proc.StandardError) {
        $buffer = New-Object char[] $ReadSize
        @{ Reader = $reader; Buffer = $buffer; Text = New-Object Text.StringBuilder; Task = $reader.ReadAsync($buffer, 0, $ReadSize); Open = $true }
    }
    @{ Proc = $proc; Streams = $streams; Started = [DateTime]::UtcNow }
}

# takes in what a run has written so far; returns whether a stream is still open
function Read-Streams($run) {
    $open = $false
    foreach ($s in $run.Streams) {
        while ($s.Open -and $s.Task.IsCompleted) {
            $n = $s.Task.Result
            if ($n -eq 0) { $s.Open = $false; break }
            [void] $s.Text.Append($s.Buffer, 0, $n)
            $s.Task = $s.Reader.ReadAsync($s.Buffer, 0, $ReadSize)
        }
        $open = $open -or $s.Open
    }
    $open
}

# the result of a started nvim: @{ Code; Output; Seconds }
function Get-NvimResult($run, [int] $timeoutS, [bool] $timedOut) {
    # a program nvim started may outlive it a little and hold the pipes open: don't wait for that,
    # what nvim wrote is there
    $giveUp = [DateTime]::UtcNow.AddMilliseconds($DrainMs)
    while ((Read-Streams $run) -and [DateTime]::UtcNow -lt $giveUp) { Start-Sleep -Milliseconds $PollMs }
    $output = -join ($run.Streams | ForEach-Object { $_.Text.ToString() })
    $code = $run.Proc.ExitCode
    if ($timedOut) { $code = $TimeoutCode; $output += "`ntimeout after $timeoutS s" }
    @{ Code = $code; Output = $output.Trim("`r", "`n"); Seconds = ([DateTime]::UtcNow - $run.Started).TotalSeconds }
}

# runs the items ({ Name; Root; NvimArgs; TimeoutS }), $limit at a time; $report gets each item
# and its result in the items' order, as soon as it and those before it are done
function Invoke-Items([object[]] $items, [int] $limit, [scriptblock] $report) {
    $running = @{}
    $results = @{}
    $next = 0
    $reported = 0
    try {
        while ($reported -lt $items.Count) {
            while ($next -lt $items.Count -and $running.Count -lt $limit) {
                New-Root $items[$next].Root
                $run = Start-Nvim $items[$next].Root $items[$next].NvimArgs
                if ($DebugCmd) { $reported++ } else { $running[$next] = $run }
                $next++
            }
            foreach ($i in @($running.Keys)) {
                $run = $running[$i]
                [void] (Read-Streams $run)
                $late = ([DateTime]::UtcNow - $run.Started).TotalSeconds -gt $items[$i].TimeoutS
                if (-not $run.Proc.HasExited -and -not $late) { continue }
                if (-not $run.Proc.HasExited) {
                    & taskkill.exe /PID $run.Proc.Id /T /F *> $null # with what it started
                    $run.Proc.WaitForExit()
                } else { $late = $false }
                $results[$i] = Get-NvimResult $run $items[$i].TimeoutS $late
                $running.Remove($i)
            }
            while ($results.ContainsKey($reported)) {
                & $report $items[$reported] $results[$reported]
                $reported++
            }
            if ($running.Count -gt 0) { Start-Sleep -Milliseconds $PollMs }
        }
    } finally {
        foreach ($run in $running.Values) {
            if (-not $run.Proc.HasExited) { & taskkill.exe /PID $run.Proc.Id /T /F *> $null }
        }
    }
}

$failures = 0
try {
    if (-not $NoStartup) {
        Write-Step "Startup ($configDir)"
        $items = foreach ($f in @('') + $StartupFixtures) {
            $root = Join-Path $scratch ('start_' + ($(if ($f) { $f } else { 'plain' }) -replace '\.', '_'))
            $a = @('--headless')
            if ($f) { $a += (Join-Path $root "fixtures\$f") }
            $a += @('-c', "lua vim.defer_fn(function() vim.cmd('qa!') end, $QuitAfterMs)")
            @{ Name = $(if ($f) { $f } else { '(no file)' }); Root = $root; NvimArgs = $a; TimeoutS = $StartupTimeoutS }
        }
        Invoke-Items @($items) $Jobs {
            param($item, $res)
            if ($res.Code -ne 0 -or $res.Output) {
                Write-Err "start $($item.Name): exit $($res.Code)"
                if ($res.Output) { ($res.Output -split "`n" | Select-Object -First 20) | ForEach-Object { Write-Host $_ } }
                $script:failures++
            } else {
                Write-Ok "start $($item.Name)"
            }
        }
    }

    if (-not $NoSpecs) {
        Write-Step "Specs ($($Spec.Count))"
        $items = foreach ($f in $Spec) {
            $f = (Resolve-Path $f).Path
            $lua = "lua dofile('$(($TestsDir -replace '\\', '/'))/helpers.lua').run('$(($f -replace '\\', '/'))')"
            @{ Name = [IO.Path]::GetFileName($f); Root = (Join-Path $scratch ('spec_' + [IO.Path]::GetFileNameWithoutExtension($f))); NvimArgs = @('--headless', '-c', $lua); TimeoutS = $SpecTimeoutS }
        }
        $report = {
            param($item, $res)
            foreach ($line in ($res.Output -split "`r?`n")) {
                if ($line -match '  FAIL  ') { Write-Host $line -ForegroundColor Red }
                elseif ($line -match '  ok  ') { Write-Host $line -ForegroundColor DarkGray }
                elseif ($line -match '  skip  ') { Write-Host $line -ForegroundColor Yellow }
                else { Write-Host $line }
            }
            if ($res.Code -ne 0) { Write-Err "$($item.Name): exit $($res.Code)"; $script:failures++ }
            elseif ($res.Output -notmatch '\d+ passed') { Write-Err "$($item.Name): no summary"; $script:failures++ }
        }
        $together = @($items | Where-Object { $AloneSpecs -notcontains $_.Name })
        $alone = @($items | Where-Object { $AloneSpecs -contains $_.Name })
        if ($together) { Invoke-Items $together $Jobs $report }
        if ($alone) { Invoke-Items $alone 1 $report }
    }
} finally {
    if (-not $DebugCmd -and (Test-Path $scratch)) {
        # junctions first, so Remove-Item never walks into the real plugin dir
        Get-ChildItem $scratch -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue | ForEach-Object { $_.Delete() }
        Remove-Item -Recurse -Force $scratch -ErrorAction SilentlyContinue
    }
}

if ($DebugCmd) { exit 0 }
Write-Host ''
if ($failures -eq 0) { Write-Ok 'all passed' } else { Write-Err "$failures failure(s)" }
exit [int]($failures -gt 0)
