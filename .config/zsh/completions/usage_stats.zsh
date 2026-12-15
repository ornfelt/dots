# The terminal dashboards of {my_notes_path}/scripts that are not about git: stats/proc_stats.py and
# proc_stats_linux.py (processes), copilot_stats/copilot_stats.py and copilot_tokens.py (Copilot's
# token use), ado_board/ado_board.py (an Azure DevOps board). The options copilot_stats.py shares with
# git_stats.py come from git_stats.zsh.
#
#   proc_stats_linux.py live --metric <Tab>
#   copilot_stats.py show --chart <Tab>

_proc_stats_names() {
    _wanted names expl 'process' compadd -- ${(u)${(f)"$(ps -eo comm= 2>/dev/null)"}}
}

_proc_stats_pids() {
    local line
    local -a processes
    for line in ${(f)"$(ps -u $UID -o pid=,comm= 2>/dev/null)"}; do
        processes+=("${${=line}[1]}:${${=line}[2]}")
    done
    _describe -V -t processes 'process id' processes
}

_proc_stats() {
    local -a metrics=(cpu memory)
    [[ ${words[1]:t} == *_linux.py ]] && metrics+=(io threads fds)
    local -i at=2
    # --backend, --theme, --width and --height come before the command
    while (( at < CURRENT )) && [[ $words[at] == -* ]]; do
        [[ $words[at] == (-b|-t|--backend|--theme|--width|--height) ]] && (( at++ ))
        (( at++ ))
    done
    if (( at >= CURRENT )); then
        _arguments \
            '(-b --backend)'{-b+,--backend=}'[the chart library]:backend:(plotext termplotlib matplotlib)' \
            '(-t --theme)'{-t+,--theme=}'[the colors]:theme:(dark light)' \
            '--width=[the plot width]:characters:(80 100 160)' \
            '--height=[the plot height]:characters:(25 40)' \
            $_py_help_spec \
            '1:command:((pie\:"share of every process" top\:"the biggest processes" monitor\:"some processes over time" live\:"top, updated" tree\:"treemap" livetop\:"the biggest ones over time"))'
        return
    fi
    local script=$words[1] command=$words[at] REPLY
    words=("$script" "${(@)words[at+1,-1]}")
    (( CURRENT -= at - 1 ))
    local -a specs=('(-m --metric)'{-m+,--metric=}"[what to chart]:metric:($metrics)" $_py_help_spec)
    [[ $command == monitor ]] || specs+=('--top=[this many processes]:count:(5 10 15 20)')
    [[ $command == (monitor|live|livetop) ]] && specs+=(
        '(-i --interval)'{-i+,--interval=}'[between two samples]:seconds:(1 2 5)'
        '(-d --duration)'{-d+,--duration=}'[quit after this long (0 = no end)]:seconds:(0 60 300)'
    )
    if [[ $command == monitor ]]; then
        if _list_option --pids; then
            _proc_stats_pids
            return
        elif _list_option --names; then
            _proc_stats_names
            return
        fi
        specs+=('--pids[these process ids]:pid:' '--names[processes with one of these in the name]:name:')
    fi
    _arguments $specs
}

_copilot_filters=(
    '--model[only models with one of these in the name]:model:'
    '--repo[only sessions with one of these in the repository or dir]:repo:'
    '--session[only sessions with one of these in the id or summary]:session:'
    '--initiator[only calls made by]:initiator:'
)

_copilot_filter_list() {
    local REPLY
    _list_option --model --repo --session --initiator --by || return 1
    case $REPLY in
        --initiator) _wanted initiators expl 'initiator' compadd - user agent sub-agent compaction ;;
        --by) _wanted groups expl 'group' compadd - model repo session initiator day hour ;;
        *) _message "part of the ${REPLY#--}" ;;
    esac
    return 0
}

_copilot_stats() {
    _copilot_filter_list && return
    _chart_stats_list && return
    _arguments $_chart_stats_options $_copilot_filters \
        '--tokens=[the tokens the charts count]:tokens:((total\:"the default" input output uncached\:"not read from the cache"))' \
        '--limit=[list\: this many sessions]:count:(10 20 50)' \
        '--reload-interval=[reload the data every (0 = on a key)]:seconds:(0 10 60)' \
        $_py_help_spec \
        '1:command:((live\:"cycle through the charts (the default)" show\:"print one chart" list\:"the sessions" help\:"print the help"))'
}

_copilot_tokens() {
    _copilot_filter_list && return
    _arguments $_copilot_filters \
        '--period=[what the --by tables cover]:period:(hour today 24h week 7d month 30d year all)' \
        '--by[a table per]:group:' \
        '--top=[rows per table]:count:(5 15 50)' \
        '--exact[full numbers]' '--json[print json]' '--no-color[no colors]' \
        $_py_help_spec
}

_ado_board() {
    _arguments \
        '--team=[the team]:team:' '--board=[the backlog level]:board:("Backlog items" Features Epics)' \
        '--project=[the project]:project:' '--collection=[the collection]:collection:' \
        '--repo=[the repository whose remote gives the host]:repo:_files -/' \
        '--interval=[live\: between two fetches]:seconds:(30 60 300)' \
        '--done-days=[Done items of the last days]:days:(7 14 30)' \
        '--done-max=[newest cards per lane in Done]:count:(10 40 100)' \
        '--config-ttl=[how long the board settings stay cached]:hours:(1 12 24)' \
        '--refresh-config[fetch the board settings now]' \
        '(--refresh-config)--offline[only the cache]' \
        '--data-dir=[the cache dir]:dir:_files -/' \
        '--highlight-seconds=[live\: changed cards stay highlighted]:seconds:(60 300)' \
        '--density=[the cards]:density:((auto\:"the richest that fits" ids\:"only the ids, many per line" compact\:"one line per card" normal\:"title, assignee and tags" full\:"fields and parent too" large\:"longer titles, wider cards" huge\:"whole titles, the widest cards"))' \
        '--split=[Doing and Done side by side]:split:(auto on off)' \
        '--scroll[every card]' '--no-shrink[empty columns at full width]' \
        '--no-fill[no styling rule colors]' '--mine[only my items]' \
        '--filter=[only items with every word]:words:' \
        '--ascii[no box drawing characters]' '(--color)--no-color[no colors]' \
        '(--no-color)--color[colors in a pipe too]' \
        '--width=[once\: the width (0 = the terminal)]:cells:(0 120 200)' \
        '--height=[once\: the height (0 = the terminal)]:lines:(0 40 80)' \
        '--duration=[live\: quit after this long (0 = no end)]:seconds:(0 60 300)' \
        '--no-mouse[no drag and drop]' '--dry-run-moves[only check a move with the server]' \
        $_py_help_spec \
        '1:command:((live\:"the board, updated (the default)" once\:"print it once" fetch\:"fill the cache" config\:"the board settings" help\:"print the help"))'
}

custom_completion_script _proc_stats stats/proc_stats.py stats/proc_stats_linux.py
custom_completion_script _copilot_stats copilot_stats/copilot_stats.py
custom_completion_script _copilot_tokens copilot_stats/copilot_tokens.py
custom_completion_script _ado_board ado_board/ado_board.py
