<#
Runs the config's headless tests on Windows, as tests/run.sh does on Linux: a clean start
(plain and with a file of each main filetype, no error or warning allowed), then every spec in
tests/spec (or the ones named). Nothing of the user's state is touched: each nvim gets scratch
data / state / cache dirs (the plugin dir joined in by a junction), a copy of the settings file
and scratch paths for the keymap export and the load log.

Usage examples:
  # everything:
  tests\run.ps1

  # only the specs whose name contains "paths" or "settings" (case-insensitive):
  tests\run.ps1 paths settings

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
$SpecTimeoutS = 900 # the language server checks wait for slow servers (roslyn, jdtls, rust-analyzer)
$DataSuffix = '-data' # nvim on Windows: <XDG_DATA_HOME>\<appname>-data
$StartupFixtures = @('sample.lua', 'sample.py', 'sample.c', 'sample.cs', 'sample.go', 'sample.rs', 'sample.sh', 'sample.ps1', 'sample.sql', 'sample.md', 'sample.ts', 'sample.json')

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

# runs nvim with the env set, stdin empty; returns @{ Code; Output }, or prints the command
function Invoke-Nvim([string] $root, [string[]] $nvimArgs, [int] $timeoutS) {
    $envVars = Get-TestEnv $root
    if ($DebugCmd) {
        $sets = ($envVars.GetEnumerator() | ForEach-Object { "`$env:$($_.Key) = '$($_.Value)'" }) -join '; '
        $quoted = ($nvimArgs | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ' '
        Write-Cmd "$sets; Push-Location '$root'; `$null | nvim $quoted; Pop-Location"
        return @{ Code = 0; Output = '' }
    }
    $saved = @{}
    foreach ($kv in $envVars.GetEnumerator()) {
        $saved[$kv.Key] = [Environment]::GetEnvironmentVariable($kv.Key)
        [Environment]::SetEnvironmentVariable($kv.Key, $kv.Value)
    }
    try {
        $job = Start-Job -ScriptBlock {
            param($dir, $a)
            Set-Location $dir
            $out = $null | & nvim @a 2>&1 | Out-String
            @{ Code = $LASTEXITCODE; Output = $out.TrimEnd() }
        } -ArgumentList $root, $nvimArgs
        if (Wait-Job $job -Timeout $timeoutS) {
            $res = Receive-Job $job
        } else {
            Stop-Job $job
            $res = @{ Code = 124; Output = "timeout after $timeoutS s" }
        }
        Remove-Job $job -Force
        return $res
    } finally {
        foreach ($kv in $saved.GetEnumerator()) { [Environment]::SetEnvironmentVariable($kv.Key, $kv.Value) }
    }
}

$failures = 0
try {
    if (-not $NoStartup) {
        Write-Step "Startup ($configDir)"
        foreach ($f in @('') + $StartupFixtures) {
            $root = Join-Path $scratch ('start_' + ($(if ($f) { $f } else { 'plain' }) -replace '\.', '_'))
            New-Root $root
            $a = @('--headless')
            if ($f) { $a += (Join-Path $root "fixtures\$f") }
            $a += @('-c', 'lua vim.defer_fn(function() vim.cmd("qa!") end, 1500)')
            $res = Invoke-Nvim $root $a $StartupTimeoutS
            if ($DebugCmd) { continue }
            $label = $(if ($f) { $f } else { '(no file)' })
            if ($res.Code -ne 0 -or $res.Output) {
                Write-Err "start ${label}: exit $($res.Code)"
                if ($res.Output) { ($res.Output -split "`n" | Select-Object -First 20) | ForEach-Object { Write-Host $_ } }
                $failures++
            } else {
                Write-Ok "start $label"
            }
        }
    }

    if (-not $NoSpecs) {
        Write-Step "Specs ($($Spec.Count))"
        foreach ($f in $Spec) {
            $root = Join-Path $scratch ('spec_' + [IO.Path]::GetFileNameWithoutExtension($f))
            New-Root $root
            $lua = "lua dofile('$(($TestsDir -replace '\\', '/'))/helpers.lua').run('$(($f -replace '\\', '/'))')"
            $res = Invoke-Nvim $root @('--headless', '-c', $lua) $SpecTimeoutS
            if ($DebugCmd) { continue }
            foreach ($line in ($res.Output -split "`r?`n")) {
                if ($line -match '  FAIL  ') { Write-Host $line -ForegroundColor Red }
                elseif ($line -match '  ok  ') { Write-Host $line -ForegroundColor DarkGray }
                elseif ($line -match '  skip  ') { Write-Host $line -ForegroundColor Yellow }
                else { Write-Host $line }
            }
            if ($res.Code -ne 0) { Write-Err "$([IO.Path]::GetFileName($f)): exit $($res.Code)"; $failures++ }
        }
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
