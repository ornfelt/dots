<#
Dumps a config's state headless (tests/dump_state.lua) into a dir on Windows, as tests/dump.sh
does on Linux: the revamp's baseline and parity reference. Nothing of the user's state is
touched: every run gets scratch data / state / cache dirs (the config's plugin dir joined in by a
junction), its own copy of the settings file and of the fixtures.

Usage examples:
  # the runnable backup of the old config, into the notes' Windows baseline (once):
  tests\dump.ps1 -AppName nvim_bkp_2026-12-19 $env:my_notes_path\scripts\vim\nvim_mds\baseline\windows

  # the live config into scratch, without the per-setting dumps and the startup timing:
  tests\dump.ps1 -Out $env:TEMP\state -NoVariants -NoStartupTime

  # only the startup timing, into an existing dump dir:
  tests\dump.ps1 -AppName nvim_bkp_2026-12-19 -NoDump -NoVariants $env:TEMP\state

  # only print the commands a run would execute:
  tests\dump.ps1 -AppName nvim_bkp_2026-12-19 -DebugCmd $env:TEMP\state

Output files: state.txt (the full dump, the base settings, LSP servers attached), variants.txt
(per setting value what changes), startuptime.txt (median of the starts and the slowest
entries), README.txt (how and when it was made). Compare two dumps with tests\parity.sh (Git
Bash) or a diff tool.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)] [string] $Out = '',
    [Alias('a')] [string] $AppName = 'nvim',
    [Alias('s')] [string] $Settings = '',
    [int] $LspWait = 10000,
    [switch] $NoDump,
    [switch] $NoVariants,
    [switch] $NoStartupTime,
    [Alias('d')] [switch] $DebugCmd
)

function Write-Step([string] $m) { Write-Host "`n==> $m" -ForegroundColor Blue }
function Write-Ok([string] $m) { Write-Host "[ok] $m" -ForegroundColor Green }
function Write-Warn([string] $m) { Write-Host "[warn] $m" -ForegroundColor Yellow }
function Write-Err([string] $m) { Write-Host "[err] $m" -ForegroundColor Red }
function Write-Info([string] $m) { Write-Host "[i] $m" -ForegroundColor DarkGray }
function Write-Cmd([string] $m) { Write-Host $m -ForegroundColor Cyan }

$TestsDir = $PSScriptRoot
$SettingsFile = 'nvim_config.txt'
$StartupRuns = 5
$SlowestEntries = 15
$DumpTimeoutS = 900
$DataSuffix = '-data'

if (-not $Out) { Write-Err 'no output dir (positional or -Out; see Get-Help)'; exit 1 }
$configDir = Join-Path $env:LOCALAPPDATA $AppName
$realData = Join-Path $env:LOCALAPPDATA ($AppName + $DataSuffix)
if (-not (Test-Path $configDir)) { Write-Err "no config dir $configDir"; exit 1 }
if (-not (Test-Path (Join-Path $realData 'site'))) { Write-Err "no plugin dir $realData\site: start the config once first"; exit 1 }
if (-not $Settings) { $Settings = Join-Path $realData $SettingsFile }
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('nvim_dump.' + [IO.Path]::GetRandomFileName())

function New-Root([string] $root) {
    if ($DebugCmd) { return }
    $data = Join-Path $root "data\$AppName$DataSuffix"
    New-Item -ItemType Directory -Force -Path $data, (Join-Path $root 'state'), (Join-Path $root 'cache'), (Join-Path $root 'fixtures') | Out-Null
    New-Item -ItemType Junction -Path (Join-Path $data 'site') -Target (Join-Path $realData 'site') | Out-Null
    if (Test-Path $Settings) { Copy-Item $Settings (Join-Path $data $SettingsFile) }
    Copy-Item -Recurse (Join-Path $TestsDir 'fixtures\*') (Join-Path $root 'fixtures')
}

function Get-RootEnv([string] $root) {
    [ordered]@{
        NVIM_APPNAME      = $AppName
        XDG_DATA_HOME     = Join-Path $root 'data'
        XDG_STATE_HOME    = Join-Path $root 'state'
        XDG_CACHE_HOME    = Join-Path $root 'cache'
        NVIM_CONFIG_STORE = Join-Path $root "data\$AppName$DataSuffix\$SettingsFile"
        NVIM_TS_CHECK     = '0'
    }
}

# runs nvim in a root with its env; prints the command instead with -DebugCmd
function Invoke-InRoot([string] $root, [string[]] $nvimArgs, [string] $logFile) {
    $envVars = Get-RootEnv $root
    if ($DebugCmd) {
        $sets = ($envVars.GetEnumerator() | ForEach-Object { "`$env:$($_.Key) = '$($_.Value)'" }) -join '; '
        $quoted = ($nvimArgs | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ' '
        Write-Cmd "$sets; `$null | nvim $quoted"
        return 0
    }
    $saved = @{}
    foreach ($kv in $envVars.GetEnumerator()) {
        $saved[$kv.Key] = [Environment]::GetEnvironmentVariable($kv.Key)
        [Environment]::SetEnvironmentVariable($kv.Key, $kv.Value)
    }
    try {
        $job = Start-Job -ScriptBlock { param($a, $log) $null | & nvim @a *> $log; $LASTEXITCODE } -ArgumentList $nvimArgs, $logFile
        if (-not (Wait-Job $job -Timeout $DumpTimeoutS)) { Stop-Job $job; Remove-Job $job -Force; return 124 }
        $code = Receive-Job $job
        Remove-Job $job -Force
        return $code
    } finally {
        foreach ($kv in $saved.GetEnumerator()) { [Environment]::SetEnvironmentVariable($kv.Key, $kv.Value) }
    }
}

function Invoke-Dump([string] $root, [string] $file, [int] $wait) {
    $fx = (Join-Path $root 'fixtures') -replace '\\', '/'
    $lua = "lua dofile('$(($TestsDir -replace '\\', '/'))/dump_state.lua').on_enter({ out = '$(($file -replace '\\', '/'))', fixtures = '$fx', lsp_wait_ms = $wait })"
    $verbose = (Join-Path $root 'verbose.log') -replace '\\', '/'
    $code = Invoke-InRoot $root @('--headless', '--cmd', "set verbose=1 verbosefile=$verbose", '-c', $lua) (Join-Path $root 'stdout.log')
    if ($DebugCmd) { return $true }
    if (-not (Test-Path $file) -or (Get-Item $file).Length -eq 0) {
        Write-Err "no dump written ($root, exit $code):"
        Get-Content (Join-Path $root 'stdout.log') -Tail 20 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host $_ }
        return $false
    }
    $warnings = Select-String -Path (Join-Path $root 'stdout.log') -Pattern 'dump_state:' -ErrorAction SilentlyContinue
    if ($warnings) { Write-Warn ($warnings.Line -join "`n") }
    return $true
}

try {
    if (-not $DebugCmd) { New-Item -ItemType Directory -Force -Path $Out | Out-Null }
    Write-Info "config $configDir, plugins $realData\site, settings $Settings"

    if (-not $NoDump) {
        Write-Step "Full dump (base settings, LSP wait $LspWait ms)"
        New-Root "$scratch\base"
        if (-not (Invoke-Dump "$scratch\base" (Join-Path $Out 'state.txt') $LspWait)) { exit 1 }
        if (-not $DebugCmd) { Write-Ok "$(Join-Path $Out 'state.txt') ($((Get-Content (Join-Path $Out 'state.txt')).Count) lines)" }
    }

    if (-not $NoVariants) {
        Write-Step "Per-setting dumps ($TestsDir\baseline_variants.txt)"
        New-Root "$scratch\light"
        if (-not (Invoke-Dump "$scratch\light" "$scratch\light.txt" 0)) { exit 1 }
        $report = @('# What each setting value changes against the base settings (light dumps, no LSP waits)')
        $baseLines = @()
        if (-not $DebugCmd) { $baseLines = (Get-Content "$scratch\light.txt") | Select-Object -Skip ((Select-String -Path "$scratch\light.txt" -Pattern '^## options' | Select-Object -First 1).LineNumber) }
        foreach ($line in Get-Content (Join-Path $TestsDir 'baseline_variants.txt')) {
            if (-not $line -or $line.StartsWith('#')) { continue }
            $key, $values = $line -split ':', 2
            $current = ''
            if (Test-Path $Settings) {
                $m = Select-String -Path $Settings -Pattern "^$key\s*:\s*(.*?)\s*$" | Select-Object -First 1
                if ($m) { $current = $m.Matches[0].Groups[1].Value }
            }
            foreach ($value in ($values -split '\s+' | Where-Object { $_ })) {
                if ($value -ieq $current) { continue }
                $root = Join-Path $scratch ("v_${key}_" + ($value -replace '[/\\]', '_'))
                New-Root $root
                if (-not $DebugCmd) {
                    $store = Join-Path $root "data\$AppName$DataSuffix\$SettingsFile"
                    $lines = @(if (Test-Path $store) { Get-Content $store })
                    if ($lines -match "^(?i)$key\s*:") { $lines = $lines -replace "^(?i)$key\s*:.*", "${key}: $value" } else { $lines += "${key}: $value" }
                    Set-Content -Path $store -Value $lines
                }
                if (-not (Invoke-Dump $root (Join-Path $root 'state.txt') 0) -or $DebugCmd) { continue }
                $all = Get-Content (Join-Path $root 'state.txt')
                $new = $all | Select-Object -Skip ((Select-String -Path (Join-Path $root 'state.txt') -Pattern '^## options' | Select-Object -First 1).LineNumber)
                $changes = Compare-Object $baseLines $new | ForEach-Object { $(if ($_.SideIndicator -eq '<=') { '< ' } else { '> ' }) + $_.InputObject }
                $base = $(if ($current) { $current } else { 'unset' })
                if ($changes) {
                    $report += @('', "## ${key}: $value (base $base)") + $changes
                    Write-Warn "${key}: $value changes $(@($changes).Count) line(s)"
                } else {
                    $report += @('', "## ${key}: $value (base $base)", 'no change')
                    Write-Info "${key}: $value - no change"
                }
            }
        }
        if (-not $DebugCmd) { Set-Content -Path (Join-Path $Out 'variants.txt') -Value $report; Write-Ok (Join-Path $Out 'variants.txt') }
    }

    if (-not $NoStartupTime) {
        Write-Step "Startup time (median of $StartupRuns starts)"
        New-Root "$scratch\st"
        Invoke-InRoot "$scratch\st" @('--headless', '+qa') "$scratch\warmup.log" | Out-Null # fills the loader cache
        if ($DebugCmd) { Write-Cmd "# x$StartupRuns with --startuptime <file>, after the warm-up above" }
        else {
            $runs = @()
            for ($i = 1; $i -le $StartupRuns; $i++) {
                $log = "$scratch\st\run$i.log"
                Invoke-InRoot "$scratch\st" @('--headless', '--startuptime', $log, '+qa') "$scratch\st\out$i.log" | Out-Null
                $total = [double]((Select-String -Path $log -Pattern 'NVIM STARTED' | Select-Object -Last 1).Line -split '\s+')[0]
                $runs += [pscustomobject]@{ Ms = $total; Run = $i }
            }
            $sorted = $runs | Sort-Object Ms
            $median = $sorted[[int][math]::Floor(($StartupRuns - 1) / 2)]
            $entries = foreach ($l in Get-Content "$scratch\st\run$($median.Run).log") {
                if ($l -notmatch '^\d') { continue }
                $f = $l -split '\s+', 4
                if ($f[2] -match '^[\d.]+:$') { $self = $f[2].TrimEnd(':'); $what = $f[3] } else { $self = $f[1].TrimEnd(':'); $what = ($l -split '\s+', 3)[2] }
                [pscustomobject]@{ Self = [double]$self; What = $what }
            }
            $dataDir = Join-Path "$scratch\st\data" ($AppName + $DataSuffix)
            $text = @(
                "# startup time, $StartupRuns starts after a warm-up (nvim --headless --startuptime, ms)",
                "runs: $(($sorted | ForEach-Object { $_.Ms }) -join ' ')",
                "median: $($median.Ms)", '',
                "## the $SlowestEntries slowest entries of the median run (self ms, without what they source / require)"
            ) + ($entries | Sort-Object Self -Descending | Select-Object -First $SlowestEntries | ForEach-Object {
                    ('{0,8:N3} {1}' -f $_.Self, $_.What).Replace($dataDir, '<data>').Replace($env:USERPROFILE, '~')
                })
            Set-Content -Path (Join-Path $Out 'startuptime.txt') -Value $text
            Write-Ok "$(Join-Path $Out 'startuptime.txt') (median $($median.Ms) ms)"
        }
    }

    if (-not $DebugCmd) {
        Set-Content -Path (Join-Path $Out 'README.txt') -Value @(
            "Dumped $(Get-Date -Format yyyy-MM-dd) on $env:COMPUTERNAME (Windows) by tests/dump.ps1",
            "config: $($configDir.Replace($env:USERPROFILE, '~')) (NVIM_APPNAME=$AppName)",
            "nvim: $((& nvim --version | Select-Object -First 1))",
            "settings: $($Settings.Replace($env:USERPROFILE, '~'))",
            "LSP wait: $LspWait ms per fixture"
        )
        Write-Ok "done: $Out"
    }
} finally {
    if (-not $DebugCmd -and (Test-Path $scratch)) {
        Get-ChildItem $scratch -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue | ForEach-Object { $_.Delete() }
        Remove-Item -Recurse -Force $scratch -ErrorAction SilentlyContinue
    }
}
