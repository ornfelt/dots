# Copies this config, and nothing else, from one wezterm dir to another: copy_config.sh for Windows. The
# setup and sync scripts use it both ways, repo to PC and PC to repo, so these two are the only lists of
# what belongs to the config. What the source no longer has is deleted inside lua/, tests/ and tools/;
# everything else in the target stays. A file that is the same already isn't written: wezterm loads its
# config again when one is.
#
# Usage examples:
#   ./copy_config.ps1 "$env:ps_profile_path/wezterm" ~/.config/wezterm   install it
#   ./copy_config.ps1 ~/.config/wezterm "$env:ps_profile_path/wezterm"   collect it
#   ./copy_config.ps1 -From <dir> -To <dir>                              the same, named
#   ./copy_config.ps1 <from> <to> -List                                  only list what would change
#   ./copy_config.ps1 <from> <to> -Detail                                list the files it changes too
#   ./copy_config.ps1 <from> <to> -ShowCmd                               print the command, don't run it
param(
    [Parameter(Position = 0)][string]$From = '',
    [Parameter(Position = 1)][string]$To = '',
    [switch]$List,
    [switch]$Detail,
    [switch]$ShowCmd,
    [switch]$Help
)

$DIRS = 'lua', 'tests', 'tools'
$FILES = 'wezterm.lua', '.luarc.json', 'stylua.toml'
$NEEDED = 'wezterm.lua', 'lua/wezconf/init.lua' # without these a dir isn't the config, or only half of it

function Write-Ok($text) { Write-Host $text -ForegroundColor Green }
function Write-Warn($text) { Write-Host $text -ForegroundColor Yellow }
function Write-Detail($text) { if ($List -or $Detail) { Write-Host "  $text" -ForegroundColor DarkGray } }
function Stop-Copy($text) { Write-Host $text -ForegroundColor Red; exit 1 }

if ($Help) {
    Get-Content -LiteralPath $PSCommandPath | Where-Object { $_ -match '^#' } | ForEach-Object { $_ -replace '^# ?', '' }
    exit 0
}

function Get-FullPath($path) { # of a dir that needn't be there, ~ included
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($path).TrimEnd('\', '/')
}

function Test-SameFile($a, $b) {
    if (-not [IO.File]::Exists($b)) { return $false }
    if ((New-Object IO.FileInfo $a).Length -ne (New-Object IO.FileInfo $b).Length) { return $false }
    [Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes($a), [IO.File]::ReadAllBytes($b))
}

function Get-ConfigFiles($dir) { # every file of the config in it, relative
    foreach ($name in $FILES) { if ([IO.File]::Exists("$dir\$name")) { $name } }
    foreach ($name in $DIRS) {
        if (-not [IO.Directory]::Exists("$dir\$name")) { continue }
        foreach ($file in [IO.Directory]::GetFiles("$dir\$name", '*', 'AllDirectories')) { $file.Substring($dir.Length + 1) }
    }
}

if (-not $From -or -not $To) { Stop-Copy 'Give the dir to copy from and the dir to copy to (see -Help)' }
$From = Get-FullPath $From
$To = Get-FullPath $To
if ($ShowCmd) {
    $quoted = $PSCommandPath, $From, $To | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }
    $switches = $(if ($List) { ' -List' }) + $(if ($Detail) { ' -Detail' })
    Write-Host "& $($quoted[0]) -From $($quoted[1]) -To $($quoted[2])$switches"
    exit 0
}
if ($From -eq $To) { Stop-Copy "Both dirs are $From" }
foreach ($name in $NEEDED) {
    if (-not [IO.File]::Exists("$From\$name")) { Stop-Copy "$From has no $name, so it isn't the whole config: nothing copied" }
}

$changed = 0
try {
    foreach ($file in Get-ConfigFiles $From) {
        if (Test-SameFile "$From\$file" "$To\$file") { continue }
        $changed++
        Write-Detail "copy $file"
        if ($List) { continue }
        [IO.Directory]::CreateDirectory((Split-Path "$To\$file")) | Out-Null
        Copy-Item -LiteralPath "$From\$file" -Destination "$To\$file" -Force -ErrorAction Stop
    }
    foreach ($file in @(Get-ConfigFiles $To)) {
        if ($file -notmatch '[\\/]' -or [IO.File]::Exists("$From\$file")) { continue } # only inside $DIRS
        $changed++
        Write-Detail "delete $file"
        if ($List) { continue }
        Remove-Item -LiteralPath "$To\$file" -Force -ErrorAction Stop
        $parent = Split-Path "$To\$file"
        while ($parent.Length -gt $To.Length -and -not [IO.Directory]::GetFileSystemEntries($parent)) {
            [IO.Directory]::Delete($parent)
            $parent = Split-Path $parent
        }
    }
} catch {
    Stop-Copy "Can't write to ${To}: $_"
}
if ($changed -eq 0) { Write-Ok "The wezterm config in $To is up to date" }
elseif ($List) { Write-Warn "$changed file(s) of the wezterm config differ in $To" }
else { Write-Ok "Copied the wezterm config to $To ($changed changed)" }
exit 0
