# proc.sh (.proc): list, kill, chart and watch processes.
#
#   proc.sh <Tab>                   the actions
#   proc.sh kill <Tab>              the names of the running processes

_proc_actions() {
    local -a actions=(
        'list:every process (the default)' 'search:processes by name' 'kill:kill by name or -i pid'
        'info:one process' 'top:the heaviest processes' 'count:how many of a name'
        'export:to a .csv or .json file' 'stats:a chart of now' 'monitor:chart named processes over time'
        'tree:a resource tree' 'live:a live bar chart' 'livetop:a live timeline of the heaviest'
        'help:print the help'
    )
    _describe -V -t actions 'action' actions
}

_proc_names() {
    local -a names=(${(u)${(f)"$(ps -eo comm= 2>/dev/null)"}})
    _wanted processes expl 'process name' compadd -- $names
}

_proc_name_arg() {
    [[ $words[2] == (search|kill|info|count|monitor) ]] && _proc_names
}

_proc_sh() {
    _arguments \
        '(-v --verbose)'{-v,--verbose}'[more columns]' \
        '(-f --force)'{-f,--force}'[no confirmation]' \
        '(-a --all)'{-a,--all}'[kill\: every match]' \
        '(-s --sort)'{-s+,--sort=}'[the order]:sort:(cpu mem name pid)' \
        '*'{-i+,--id=}'[a pid]:pid:_pids' \
        '(-n --top)'{-n+,--top=}'[how many]:count:(5 10 20 50)' \
        '(-o --output)'{-o+,--output=}'[export\: the .csv or .json file]:file:_files -g "*.(csv|json)"' \
        '(-N --name)'{-N+,--name=}'[export\: only these names]:name:_proc_names' \
        '(-9)--signal=[kill\: the signal (default TERM)]:signal:_signals -s' \
        '(--signal)-9[kill\: SIGKILL]' \
        '(-b --backend)'{-b+,--backend=}'[the chart library]:backend:(plotext termplotlib matplotlib)' \
        '(-t --theme)'{-t+,--theme=}'[the chart colors]:theme:(dark light)' \
        '(-m --metric)'{-m+,--metric=}'[what is charted]:metric:(cpu memory io threads fds)' \
        '(-C --chart)'{-C+,--chart=}'[stats\: the chart]:chart:(pie top tree)' \
        '--interval=[seconds between samples]:seconds:(1 2 5 10)' \
        '--duration=[seconds in all (0 = no end)]:seconds:(0 60 300)' \
        '--width=[the chart width]:characters:(80 100 120)' \
        '--height=[the chart height]:characters:(25 30 40)' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:action:_proc_actions' \
        '*:name:_proc_name_arg'
}

custom_completion_script _proc_sh my_scripts/2025/proc.sh
