# The stats and upstream scripts: git_stats.py (GitHub), git_push_stats.py and push_log/record_push.py
# (the push log), git_fork_status.py, git_port_status.py, git_upstream_commits.py and
# git_recent_changes.py in {my_notes_path}/scripts/git_stats, ado_stats.py and ado_untracked.py in
# scripts/ado_stats. The charts, forks and ports are read from the sources.
#
#   git_stats.py show --chart <Tab>     the charts
#   git_fork_status.py <Tab>            the forks
#   git_port_status.py -d <Tab>         the ports

# The options git_stats.py, git_push_stats.py and ado_stats.py share. Those that take a list are
# completed by _chart_stats_list.
typeset -ga _chart_stats_options=(
    '(-b --backend)'{-b+,--backend=}'[the chart library]:backend:(plotext termplotlib matplotlib)'
    '(-t --theme)'{-t+,--theme=}'[the colors]:theme:(dark light)'
    '--width=[the plot width (0 = the terminal)]:characters:(0 80 120 160)'
    '--height=[the plot height (0 = what is left)]:characters:(0 25 40)'
    '--ranges[the time ranges]:range:'
    '(--charts)--chart-mask=[the charts as a bit mask]:mask:'
    '(--chart-mask)--charts[the charts, in this order]:chart:'
    '--top=[lines per chart]:count:(5 10 20)'
    '--chart=[show\: the chart]:chart: _py_values chart CHARTS $words[1]'
    '--range=[show\: the range]:range:_chart_stats_ranges'
    '--show-seconds=[how long a chart is shown]:seconds:(5 15 30 60)'
    '--refreshes=[redraws per shown chart]:count:(1 2 5)'
    '--paused-refresh=[paused\: reload every]:seconds:(10 30 60)'
    '(-d --duration)'{-d+,--duration=}'[quit after this long (0 = no end)]:seconds:(0 60 300)'
)
typeset -ga _chart_stats_filters=(
    '--include-merges[count merge commits too]'
    '--case-sensitive[match names case sensitively]'
    '--no-exclude[count lockfiles, generated files and vendored dirs too]'
    '--exclude[leave out these file globs]:glob:'
    '--exclude-ext[leave out these extensions]:extension:'
    '--exclude-dir[leave out these dirs]:dir:'
    '--author[only authors with one of these in the name or email]:author:'
)

_chart_stats_ranges() {
    local -a ranges=(1h 12h 24h 7d 2w 30d 90d)
    [[ ${words[1]:t} == ado_stats.py ]] && ranges+=(all)
    _wanted -V ranges expl 'range' compadd -- $ranges
}

# Completes the word when it belongs to an option that takes a list
_chart_stats_list() {
    local REPLY
    local -a options=(--ranges --charts --exclude --exclude-ext --exclude-dir --author --types --signals)
    # ado_*.py take one --project and one --repo
    [[ ${words[1]:t} == ado_* ]] || options+=(--server --project --repo)
    _list_option $options || return 1
    case $REPLY in
        --ranges) _chart_stats_ranges ;;
        --charts) _py_values chart CHARTS $words[1] ;;
        --exclude) _message 'glob (*.min.js)' ;;
        --exclude-ext) _wanted extensions expl 'extension' compadd -- diff patch json lock csv svg ;;
        --exclude-dir) _wanted dirs expl 'dir' compadd -- vendor node_modules build dist third_party ;;
        --author) _wanted authors expl 'author' compadd -- ${(f)"$(git config user.name 2>/dev/null)"} ;;
        --types)
            _wanted types expl 'work item type' compadd -- 'Product Backlog Item' Bug Task Feature Epic
            ;;
        --signals)
            local -a signals=(
                'assigned:assigned to you now' 'was_assigned:assigned to you at some point'
                'my_pr:a linked pull request of yours' 'review_assigned:assigned to you in review only'
                'moved:you moved it in an in-progress state' 'created:you created it'
                'edited:you made a non-trivial edit' 'default:the first three' 'all:every signal'
            )
            _describe -V -t signals 'signal' signals
            ;;
        *) _message "part of the ${REPLY#--} name" ;;
    esac
    return 0
}

_git_stats() {
    _chart_stats_list && return
    _arguments $_chart_stats_options $_chart_stats_filters \
        '(2)--data-dir=[the json store, as the second arg]:dir:_files -/' \
        '--latest=[latest commits under the repo chart]:count:(0 3 5 10)' \
        '--fetch-interval=[fetch every (0 = on a key or hook only)]:seconds:(0 60 300 600)' \
        '--fetch-days=[how far back without stored data]:days:(7 30 90)' \
        '--overlap-hours=[list commits again this far before the newest]:hours:(0 24 48)' \
        '--no-extra-sources[my own repos only]' \
        '(--default-branch-only)--all-branches[every branch with a new head]' \
        '(--all-branches)--default-branch-only[the default branch of every repo]' \
        '--refetch[drop the stored commits, fetch the whole window again]' \
        '--workers=[parallel requests]:count:(1 4 8)' \
        '(-v --verbose)'{-v,--verbose}'[print failed fetches]' \
        '(--no-hooks)--hooks[refresh after each Claude Code hook (the default)]' \
        '(--hooks)--no-hooks[do not listen for Claude Code hooks]' \
        '--ntfy-server=[the ntfy server of the hooks]:url:' \
        '--ntfy-topic=[the ntfy topic of the hooks]:topic:' \
        '--hook-refresh-delay=[from a hook to the refresh]:seconds:(0 5 30)' \
        $_show_cmd_specs $_py_help_spec \
        '1:command:((live\:"cycle through the charts (the default)" fetch\:"update the stored data" show\:"print one chart" help\:"print the full help"))' \
        '(--data-dir)2:data dir:_files -/'
}

_git_push_stats() {
    _chart_stats_list && return
    _arguments $_chart_stats_options $_chart_stats_filters \
        '(2)--log=[the push log, as the second arg]:log:_files' \
        '--latest=[latest commits under the repo chart]:count:(0 3 5 10)' \
        '--dir-depth=[folder levels in dir_lines]:levels:(1 2 3)' \
        '--time=[which time places a commit]:time:(author commit push)' \
        '--limit=[list\: how many pushes]:count:(10 20 50 100)' \
        '--reload-interval=[reload the log every (0 = on a key only)]:seconds:(0 10 60)' \
        '--server[only remotes whose server has one of these in it]:server:' \
        '--project[only projects with one of these in the name]:project:' \
        '--repo[only repos with one of these in the name]:repo:' \
        '--no-backfill[without the backfilled commits]' \
        $_py_help_spec \
        '1:command:((live\:"cycle through the charts (the default)" show\:"print one chart" list\:"the latest pushes" help\:"print the full help"))' \
        '(--log)2:push log:_files'
}

_record_push() {
    if (( CURRENT == 2 )); then
        local -a commands=(
            'backfill:record commits already on the remotes' 'install:set the global core.hooksPath'
            'uninstall:unset it again' 'status:the setup and the log'
            'hook:record a push (what the pre-push hook runs)'
        )
        _describe -V -t commands 'command' commands
        _arguments $_py_help_spec
        return
    fi
    local command=$words[2]
    shift words
    (( CURRENT-- ))
    case $command in
        hook) _arguments $_py_help_spec '1:remote:_repo_remotes' '2:url:' ;;
        backfill)
            _arguments \
                '--days=[how far back]:days:(7 30 90 365)' \
                "--all-authors[not only the repo's user.email]" \
                '--remote=[the remote to read]:remote:(origin upstream)' \
                '--dry-run[count only, write nothing]' \
                $_py_help_spec '*:repo or dir of repos:_files -/'
            ;;
        install|uninstall)
            _arguments "--force[replace or remove another hooks path]" $_py_help_spec '*:repo or dir:_files -/'
            ;;
        status) _arguments $_py_help_spec ;;
    esac
}

# What ado_data.py's add_source_args adds to both ado scripts (--scope only to ado_stats.py)
typeset -ga _ado_source_options=(
    '--days=[look back this far]:days:(7 30 90 365)'
    '--by=[the date --days is about]:date:((created\:created changed\:"last updated"))'
    '--types[the work item types]:type:'
    '--signals[what counts as worked on]:signal:'
    '--offline[the cached data only]'
    '--no-time[without the 7pace worklogs]'
    '--worklog-days=[worklogs of this many days]:days:(30 90 365)'
    '--team=[the team]:team:'
    '--project=[the project (default\: from the git remote)]:project:'
    '--repo=[an Azure DevOps git repo to take the endpoint from]:repo:_files -/'
    '--data-dir=[the cache dir]:dir:_files -/'
)

_ado_stats() {
    _chart_stats_list && return
    _arguments $_chart_stats_options $_ado_source_options \
        '--scope=[which items]:scope:((team\:"the area paths of the team" project\:"the whole project" mine\:"yours, or linked to your PRs"))' \
        '--show-empty[live\: the charts without data too]' \
        '--limit=[list\: how many items]:count:(10 20 50 100)' \
        '--mine[list\: only what you worked on]' \
        '--fetch-interval=[fetch every (0 = on a key only)]:seconds:(0 60 300 600)' \
        $_py_help_spec \
        '1:command:((live\:"cycle through the charts (the default)" show\:"print one chart" list\:"the items" fetch\:"update the cached data" help\:"print the full help"))'
}

_ado_untracked() {
    _chart_stats_list && return
    _arguments $_ado_source_options '--all[the items with time reported too]' \
        '--oldest-first[the order time reporting fills them in]' \
        '--json[print the items as JSON]' $_py_help_spec \
        '1:help:((help\:"print the full help"))'
}

# The forks of git_fork_status.py's FORKS: owner/repo, with the upstream as the description
_git_stats_forks() {
    _py_values fork FORKS $my_notes_path/scripts/git_stats/git_fork_status.py
    [[ $PREFIX == (.|/|\~)* ]] && _files -/
}

# The same table the other way round
_git_stats_upstreams() {
    local -a reply upstreams
    _py_table FORKS $my_notes_path/scripts/git_stats/git_fork_status.py
    upstreams=(${reply/(#b)(*):(*)/$match[2]:$match[1]})
    _describe -V -t upstreams 'upstream' upstreams
    [[ $PREFIX == (.|/|\~)* ]] && _files -/
}

_git_stats_ports() {
    _py_values port PORTS $my_notes_path/scripts/git_stats/git_port_status.py
    [[ $PREFIX == (.|/|\~)* ]] && _files -/
}

# What the status scripts share
typeset -ga _git_stats_compare_options=(
    "--no-fetch[compare with what was fetched last time]"
    "--no-add-remote[do not add a missing upstream remote]"
    '--case-sensitive[match names case sensitively]'
    '--workers=[repos at the same time]:count:(1 4 8)'
)

_git_fork_status() {
    local REPLY
    if _list_option --repo --root; then
        if [[ $REPLY == --repo ]]; then _git_stats_forks; else _files -/; fi
        return
    fi
    _arguments $_git_stats_compare_options \
        '--repo[these forks, as the positionals]:fork:' \
        '(-m --mode)'{-m+,--mode=}'[what is asked]:mode:((api\:"the GitHub API (the default)" git\:"the local clones"))' \
        '(-d --details)'{-d,--details}'[list the missing commits of every fork]' \
        '(-n --commits)'{-n+,--commits=}'[how many of them per fork]:count:(0 5 10 20)' \
        '--root[git\: where the clones are]:dir:' \
        '--max-depth=[git\: how deep below it]:levels:(0 1 2 3)' \
        '--json[json output]' \
        $_show_cmd_specs $_py_help_spec '*:fork or clone:_git_stats_forks'
}

_git_port_status() {
    local REPLY
    _list_option --port && { _git_stats_ports; return }
    _arguments $_git_stats_compare_options \
        '--port[these ports, as the positionals]:port:' \
        '--root=[the code root]:dir:_files -/' \
        '--info-file=[the file with the recorded commits]:name:(upstream_info.txt)' \
        '(-d --details)'{-d,--details}'[list the missing commits of every source]' \
        '(-n --commits)'{-n+,--commits=}'[how many of them per source]:count:(0 5 10 20)' \
        '--json[json output]' \
        $_show_cmd_specs $_py_help_spec '*:port:_git_stats_ports'
}

_git_upstream_commits() {
    local REPLY
    if _list_option --repo --root -a --author; then
        case $REPLY in
            --repo) _git_stats_upstreams ;;
            --root) _files -/ ;;
            *) _message 'GitHub login, name or email' ;;
        esac
        return
    fi
    _arguments $_git_stats_compare_options \
        '--repo[these repos, as the positionals]:upstream:' \
        '(-m --mode)'{-m+,--mode=}'[what is asked]:mode:((api\:"the GitHub API (the default)" git\:"the local clones"))' \
        '(-a --author)'{-a,--author}'[who I am there]:author:' \
        '(-b --branch)'{-b+,--branch=}'[the upstream branch]:branch:(main master development)' \
        '--since=[from this day]:YYYY-MM-DD:' \
        '--until=[up to this day]:YYYY-MM-DD:' \
        '--no-merges[without my merge commits]' \
        '(-s --summary-only)'{-s,--summary-only}'[the summary table only]' \
        '(-t --timeline)'{-t,--timeline}'[one list across the repos]' \
        '(-r --reverse)'{-r,--reverse}'[the oldest first]' \
        '--stats[lines added and deleted per commit]' \
        '(-u --urls)'{-u,--urls}'[the PR and commit urls]' \
        '--full-sha[the full commit ids]' \
        '(-o --out)'{-o+,--out=}'[write every commit to a file too]:file:_files -g "*.(csv|json)"' \
        '--no-prs[api\: do not look up the PRs]' \
        '--root[git\: where the clones are]:dir:' \
        '--max-depth=[git\: how deep below it]:levels:(0 1 2 3)' \
        '--regex[git\: the authors are regexes]' \
        $_show_cmd_specs $_py_help_spec '*:upstream or clone:_git_stats_upstreams'
}

_git_recent_changes() {
    _arguments \
        '(-n --count)'{-n+,--count=}'[how many files (0 = all)]:count:(0 10 20 50)' \
        '(-s --since)'{-s+,--since=}'[how far back from the latest commit]:time:(2w "10 days" "1 month" "3 months")' \
        '(-d --dir)'{-d+,--dir=}'[this dir only]:dir:_files -/' \
        '(-C --repo)'{-C+,--repo=}'[the repo (default .)]:repo:_files -/' \
        '--commits[the log of the window too]' \
        '--no-uncommitted[without the uncommitted changes]' \
        $_py_help_spec
}

custom_completion_script _git_stats git_stats/git_stats.py
custom_completion_script _git_push_stats git_stats/git_push_stats.py
custom_completion_script _record_push push_log/record_push.py
custom_completion_script _ado_stats ado_stats/ado_stats.py
custom_completion_script _ado_untracked ado_stats/ado_untracked.py
custom_completion_script _git_fork_status git_stats/git_fork_status.py
custom_completion_script _git_port_status git_stats/git_port_status.py
custom_completion_script _git_upstream_commits git_stats/git_upstream_commits.py
custom_completion_script _git_recent_changes git_stats/git_recent_changes.py
