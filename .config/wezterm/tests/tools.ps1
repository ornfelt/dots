# Tests tools/copy_config.ps1 and tools/migrate_old_layout.ps1 on scratch homes: tools.sh for Windows.
# Takes a few seconds.
#
# Usage examples:
#   ./tools.ps1                 every case
#   ./tools.ps1 -Only migrate   only the cases whose name contains this text
#   ./tools.ps1 -Detail         show what the tools print
#   ./tools.ps1 -ShowCmd        print the command, don't run it
param(
    [Parameter(Position = 0)][string]$Only = '',
    [switch]$Detail,
    [switch]$ShowCmd,
    [switch]$Help
)

function Write-Ok($text) { Write-Host $text -ForegroundColor Green }
function Write-Gray($text) { Write-Host $text -ForegroundColor DarkGray }
function Write-Bad($text) { Write-Host $text -ForegroundColor Red; $script:failed = $true }

if ($Help) {
    Get-Content -LiteralPath $PSCommandPath | Where-Object { $_ -match '^#' } | ForEach-Object { $_ -replace '^# ?', '' }
    exit 0
}
if ($ShowCmd) {
    Write-Host "& '$PSCommandPath'$(if ($Only) { " -Only '$($Only.Replace("'", "''"))'" })$(if ($Detail) { ' -Detail' })"
    exit 0
}

$tools = Join-Path (Split-Path $PSScriptRoot) 'tools'
$today = Get-Date -Format 'yyyy-MM-dd'
$work = Join-Path ([IO.Path]::GetTempPath()) "wezconf_tools.$PID"
$failed = $false
$COPY, $MIGRATE = 'copy_config.ps1', 'migrate_old_layout.ps1'
$NEW_FILES = 'wezterm.lua', 'stylua.toml', '.luarc.json', 'lua/wezconf/init.lua', 'lua/wezconf/keys/panes.lua', 'tests/run.sh', 'tools/a.sh'
$OLD_MODULES = 'status', 'bg_status', 'claude', 'claude_usage', 'nvim_server', 'wezterm-session-manager/session-manager'
$OLD_STATE = 'wezterm-session-manager/wezterm_state_'

function Invoke-Tool($tool, [hashtable]$named = @{}, [string[]]$dirs = @()) { # exit code in $code, output in $out
    $script:out = (& (Join-Path $tools $tool) @dirs @named *>&1 | Out-String)
    $script:code = $LASTEXITCODE
    if ($Detail) { Write-Gray $script:out }
}
function Expect($what, $condition) {
    if ($condition) { return }
    Write-Bad "${name}: $what"
    Write-Gray $script:out
}
function Test-Text($file, $text) { [IO.File]::Exists($file) -and [IO.File]::ReadAllText($file) -ceq $text }
function Test-Gone($path) { -not (Test-Path -LiteralPath $path) }
function Get-Listing($dir) { # every file below a dir, with its content
    if (-not (Test-Path -LiteralPath $dir)) { return '' }
    (Get-ChildItem -LiteralPath $dir -Recurse -File -Force | Sort-Object FullName |
        ForEach-Object { $_.FullName.Substring($dir.Length) + '=' + [IO.File]::ReadAllText($_.FullName) }) -join '|'
}
function Set-File($file, $text = 'x') {
    [IO.Directory]::CreateDirectory((Split-Path $file)) | Out-Null
    [IO.File]::WriteAllText($file, $text)
}
function New-Config($dir) { foreach ($file in $NEW_FILES) { Set-File "$dir/$file" $file } }
function New-OldConfig($dir) {
    Set-File "$dir/.wezterm.lua" 'main'
    foreach ($file in $OLD_MODULES) { Set-File "$dir/.wezterm/$file.lua" $file }
    Set-File "$dir/.wezterm/${OLD_STATE}coding.json" 'coding'
    Set-File "$dir/.wezterm/${OLD_STATE}my work.json" 'work'
    Set-File "$dir/.wezterm/bg-status.json" 'state'
}

$cases = [ordered]@{
    'copy: a new dir gets the config only' = {
        New-Config "$root/a"; Set-File "$root/a/status.lua"; Set-File "$root/a/other/x"
        Invoke-Tool $COPY -dirs "$root/a", "$root/b/c"
        Expect "exit code $code" ($code -eq 0)
        Remove-Item -Recurse -LiteralPath "$root/a/status.lua", "$root/a/other"
        Expect 'not the same files' ((Get-Listing "$root/b/c") -ceq (Get-Listing "$root/a"))
    }
    'copy: deletes inside lua, tests, tools only' = {
        New-Config "$root/a"; New-Config "$root/b"
        Set-File "$root/b/lua/wezconf/old/x.lua"; Set-File "$root/b/status.lua" 'keep'; Set-File "$root/b/wezterm-session-manager/s.json" 'keep'
        Remove-Item "$root/a/stylua.toml"
        Invoke-Tool $COPY @{ From = "$root/a"; To = "$root/b" }
        Expect 'lua/wezconf/old is still there' (Test-Gone "$root/b/lua/wezconf/old")
        Expect 'deleted a file beside the config' (Test-Text "$root/b/status.lua" 'keep')
        Expect 'deleted a dir beside the config' (Test-Text "$root/b/wezterm-session-manager/s.json" 'keep')
        Expect 'deleted a file at the top' (Test-Path "$root/b/stylua.toml")
    }
    'copy: writes changed files only' = {
        New-Config "$root/a"; New-Config "$root/b"
        Set-File "$root/a/lua/wezconf/keys/panes.lua" 'new'
        Get-ChildItem -Recurse -File -LiteralPath "$root/b" | ForEach-Object { $_.IsReadOnly = $true }
        Invoke-Tool $COPY -dirs "$root/a", "$root/b"
        Expect "the change isn't copied" (Test-Text "$root/b/lua/wezconf/keys/panes.lua" 'new')
        Expect "$out isn't about one file" ($out -match '\(1 changed\)')
        Get-ChildItem -Recurse -File -LiteralPath "$root/b" | ForEach-Object { $_.IsReadOnly = $false }
        $before = (Get-Item "$root/b/lua/wezconf/keys/panes.lua").LastWriteTimeUtc
        Invoke-Tool $COPY -dirs "$root/a", "$root/b"
        Expect 'wrote a file that was the same' ((Get-Item "$root/b/lua/wezconf/keys/panes.lua").LastWriteTimeUtc -eq $before)
        Expect 'a second copy finds changes' ($out -match 'up to date')
    }
    'copy: half a config is refused' = {
        Set-File "$root/a/wezterm.lua"; New-Config "$root/b"
        $before = Get-Listing "$root/b"
        Invoke-Tool $COPY -dirs "$root/a", "$root/b"
        Expect "exit code $code" ($code -eq 1)
        Expect 'changed the target' ((Get-Listing "$root/b") -ceq $before)
    }
    'copy: -List and -ShowCmd change nothing' = {
        New-Config "$root/a"
        Invoke-Tool $COPY @{ List = $true } "$root/a", "$root/b"
        Expect '-List wrote' (Test-Gone "$root/b")
        Invoke-Tool $COPY @{ ShowCmd = $true } "$root/a", "$root/b"
        Expect '-ShowCmd wrote' (Test-Gone "$root/b")
    }
    'migrate: the old layout' = {
        New-OldConfig $root; New-Config "$root/.config/wezterm"; Set-File "$root/.wezterm/wezterm.lua" 'stray'
        Invoke-Tool $MIGRATE @{ HomeDir = $root }
        $old = "$root/.wezterm/old_config_$today"
        Expect "exit code $code" ($code -eq 0)
        Expect '~/.wezterm.lua is still there' (Test-Gone "$root/.wezterm.lua")
        Expect 'a module is still there' (Test-Gone "$root/.wezterm/status.lua")
        Expect 'the session manager is still there' (Test-Gone "$root/.wezterm/wezterm-session-manager")
        Expect "the main file isn't kept" (Test-Text "$old/.wezterm.lua" 'main')
        Expect "a module isn't kept" (Test-Text "$old/.wezterm/nvim_server.lua" 'nvim_server')
        Expect "the stray file isn't kept" (Test-Text "$old/.wezterm/wezterm.lua" 'stray')
        Expect "the session isn't kept" (Test-Text "$old/.wezterm/${OLD_STATE}coding.json" 'coding')
        Expect 'no session copied' (Test-Text "$root/.wezterm/sessions/wezterm_state_coding.json" 'coding')
        Expect 'no session with a space copied' (Test-Text "$root/.wezterm/sessions/wezterm_state_my work.json" 'work')
        Expect 'the state is changed' (Test-Text "$root/.wezterm/bg-status.json" 'state')
        Expect 'the new config is changed' (Test-Text "$root/.config/wezterm/wezterm.lua" 'wezterm.lua')
        Expect 'says nothing about a restart' ($out -match 'Restart wezterm')
    }
    'migrate: twice, then a leftover comes back' = {
        New-OldConfig $root; New-Config "$root/.config/wezterm"
        Invoke-Tool $MIGRATE -dirs $root
        $before = Get-Listing $root
        Invoke-Tool $MIGRATE -dirs $root
        Expect 'the second run changed something' ((Get-Listing $root) -ceq $before)
        Expect 'asks for a restart without a reason' ($out -notmatch 'Restart wezterm')
        Set-File "$root/.wezterm.lua" 'again'
        Set-File "$root/.wezterm/${OLD_STATE}coding.json" 'older'
        Invoke-Tool $MIGRATE -dirs $root
        Expect 'the first copy is gone' (Test-Text "$root/.wezterm/old_config_$today/.wezterm.lua" 'main')
        Expect "the second isn't kept" (Test-Text "$root/.wezterm/old_config_${today}_2/.wezterm.lua" 'again')
        Expect 'a saved session is overwritten' (Test-Text "$root/.wezterm/sessions/wezterm_state_coding.json" 'coding')
    }
    'migrate: half moved' = {
        New-Config "$root/.config/wezterm"; Set-File "$root/.wezterm/claude.lua" 'claude'
        Invoke-Tool $MIGRATE -dirs $root
        Expect 'not moved' (Test-Text "$root/.wezterm/old_config_$today/.wezterm/claude.lua" 'claude')
    }
    'migrate: nothing to do' = {
        New-Config "$root/.config/wezterm"
        Invoke-Tool $MIGRATE -dirs $root
        Expect "exit code $code" ($code -eq 0)
        Expect 'made ~/.wezterm' (Test-Gone "$root/.wezterm")
    }
    'migrate: refused without the new config' = {
        New-OldConfig $root; Set-File "$root/.config/wezterm/wezterm.lua"
        $before = Get-Listing $root
        Invoke-Tool $MIGRATE -dirs $root
        Expect "exit code $code" ($code -eq 1)
        Expect 'moved something' ((Get-Listing $root) -ceq $before)
    }
    'migrate: -List and -ShowCmd change nothing' = {
        New-OldConfig $root; New-Config "$root/.config/wezterm"
        $before = Get-Listing $root
        Invoke-Tool $MIGRATE @{ List = $true } $root
        Invoke-Tool $MIGRATE @{ ShowCmd = $true } $root
        Expect 'moved something' ((Get-Listing $root) -ceq $before)
    }
}

$count = 0
try {
    foreach ($name in $cases.Keys) {
        if ($name.IndexOf($Only, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $count++
        $root = "$work\home $count" # with a space
        [IO.Directory]::CreateDirectory($root) | Out-Null
        $out = ''; $code = $null
        . $cases[$name]
    }
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -Recurse -Force -LiteralPath $work }
}
if ($count -eq 0) { Write-Bad "No case has '$Only' in its name" }
if ($failed) { exit 1 }
Write-Ok "$count cases passed"
exit 0
