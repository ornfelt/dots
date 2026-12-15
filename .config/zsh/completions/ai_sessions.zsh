# claude_sessions.py (.ccs) and copilot_sessions.py (.cos), {my_notes_path}/scripts/ai: pick a
# Claude Code / Copilot CLI session and resume it; cci.sh (.cci) and coi.sh (.coi): their usage on
# one line. The two pickers take the same options but for a few. Their --preview* and --live-*
# options are the fzf window's own.
#
#   ccs.sh --sort <Tab>             mtime, started, size, ...
#   ccs.sh -p <Tab>                 the projects that have sessions

# The project names: the last part of the dir names in ~/.claude/projects (the cwd with - for /)
_ai_sessions_projects() {
    local dir=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects
    local -a names=($dir/*(N/:t))
    names=(${(u)names##*-})
    _wanted projects expl 'part of a project dir' compadd -- $names
}

_ai_sessions_specs() {
    reply=(
        '*'{-e+,--regex=}'[only sessions that match this regex]:regex:'
        '--any[any of the keywords, not all]'
        '(-s --case-sensitive -i --ignore-case)'{-s,--case-sensitive}'[case sensitive search]'
        '(-s --case-sensitive -i --ignore-case)'{-i,--ignore-case}'[ignore case (the default)]'
        '--scope=[what is searched]:scope:((raw\:"the whole session (the default)" text\:"message text, no tool output" meta\:"titles and prompts (fast)"))'
        '(-H --here)'{-H,--here}'[only sessions of the cwd]'
        '(-d --dir --cwd)'{-d+,--dir=,--cwd=}'[only sessions of this dir]:dir:_files -/'
        '--days=[only sessions of the last days]:days:(1 7 30)'
        '--since=[only sessions since this date]:date (yyyy-mm-dd):'
        '--min-prompts=[only sessions with this many prompts]:count:(1 2 5 10)'
        '--reverse[the other way around]'
        '--limit=[at most this many sessions (0 = all)]:count:(0 10 30 100)'
        '--max-files=[read the newest files only (0 = all)]:count:(0 200 1000)'
        '--picker=[the picker]:picker:((fzf\:"fzf (the default)" python\:"the built-in one" auto\:"fzf when installed"))'
        '--no-preview[no preview window]'
        '(--no-live)--live[the fzf search box searches the conversations (the default)]'
        '(--live)--no-live[the fzf search box matches the list rows only]'
        '(-Q --query)'{-Q+,--query=}'[the initial search of the picker]:query:'
        '--last[the newest session, no picker]'
        '--id=[resume this session (a part of its id will do)]:id:'
        '(-l --list)'{-l,--list}'[print the list]'
        '--json[print the list as json]'
        '--path[print the path of the picked session file]'
        '--no-cd[do not go to the dir of the session first]'
        '--refresh[rebuild the metadata cache]'
        '--no-cache[neither read nor write the cache]'
        '(-n --debug --dry-run)'{-n,--debug,--dry-run}'[print the command only]'
        '(-q --quiet)'{-q,--quiet}'[no descriptions]'
        '--no-color[no ANSI colors]'
        '(- *)--version[print the version]'
        '(- *)'{-h,--help}'[print the help]'
        '*:keyword or session id:'
    )
}

_claude_sessions() {
    local -a reply
    _ai_sessions_specs
    _arguments -S $reply \
        '(-p --project)'{-p+,--project=}'[only projects with this in their dir]:project:_ai_sessions_projects' \
        '--sort=[the order]:order:(mtime started size msgs prompts active hits project title)' \
        '(-f --fork)'{-f,--fork}'[resume into a new session id]' \
        '--model=[resume with this model]:model:(opus sonnet haiku fable)' \
        '*'{-x+,--claude-arg=}'[an extra argument for claude (-x=--verbose)]:claude argument:' \
        '(--clear-api-key)--keep-api-key[keep ANTHROPIC_API_KEY set]' \
        '(--keep-api-key)--clear-api-key[unset ANTHROPIC_API_KEY first (the default)]'
}

_copilot_sessions() {
    local -a reply
    _ai_sessions_specs
    _arguments -S $reply \
        '(-p --project)'{-p+,--project=}'[only sessions with this in their dir]:part of a dir:' \
        '--sort=[the order]:order:(mtime started size msgs prompts active credits hits project title)' \
        '--model=[resume with this model]:model:' \
        '(--effort --reasoning-effort)'{--effort=,--reasoning-effort=}'[the reasoning effort]:effort:(low medium high)' \
        '*'{-x+,--copilot-arg=}'[an extra argument for copilot (-x=--allow-all)]:copilot argument:' \
        '(--clear-token)--keep-token[keep GH_TOKEN / GITHUB_TOKEN set]' \
        '(--keep-token)--clear-token[unset them first (the default)]'
}

_cci() {
    _arguments \
        '--max-age[use the last result when it is younger than this]:seconds:((0\:"always fetch" 300\:"the default" 3600\:"an hour"))' \
        '--no-network[the cache files only]' \
        '(-w --wezterm)'{-w,--wezterm}'[as the wezterm status line prints it]' \
        '(- *)'{-h,--help}'[print the help]'
}

_coi() {
    _arguments \
        '--max-age[use the last result when it is younger than this]:seconds:((0\:"always fetch" 300\:"the default" 3600\:"an hour"))' \
        '--no-network[the cache only]' \
        '(-d --detail)'{-d,--detail}'[every quota, the reset date and the open sessions]' \
        '(- *)'{-h,--help}'[print the help]'
}

custom_completion_script _claude_sessions my_scripts/2025/ccs.sh scripts/ai/claude_sessions.py
custom_completion_script _copilot_sessions my_scripts/2025/cos.sh scripts/ai/copilot_sessions.py
custom_completion_script _cci my_scripts/2025/cci.sh
custom_completion_script _coi my_scripts/2025/coi.sh
