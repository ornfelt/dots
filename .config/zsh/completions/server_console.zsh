# server_console.py of {my_notes_path}/scripts/wow/server_console: starts, watches, commands and
# cleanly stops a wow server from a script (on Linux in tmux). The options mirror the script's
# argparse, the servers are read from its TARGETS table. By hand and not through _py_argparse: the
# script adds its subcommands in a helper function, which _pyargs.zsh's reader can't follow.
#
#   python3 server_console.py <Tab>                      the actions
#   python3 server_console.py start <Tab>                the servers
#   python3 server_console.py watch <Tab>                the servers, and running: any server on the ports
#   python3 server_console.py cmd trinitycore-rs <Tab>   typical console commands
#   python3 $my_notes_path/scripts/wow/server_console/server_console.py stop <Tab>   from any dir
#
# Differs from the .ps1 twin: stop --break is Ctrl+Break on Windows and SIGTERM on Linux, start
# --show-cmd prints a PowerShell or a bash command.

_server_console_actions() {
    local -a actions=(
        'start:start the servers and wait until they are ready' 'stop:Ctrl+C and wait until they are gone'
        'status:process, update time diff and log errors' "cmd:type a command into the world server's console"
        'screen:print the end of a console' 'watch:sample the update time diff, the cpu and the memory'
    )
    _describe -V -t actions 'action' actions
}

# _server_console_servers <script> <action>
_server_console_servers() {
    local -a reply servers
    _py_table TARGETS $1
    servers=($reply)
    [[ $2 == (start|stop) ]] || servers+=('running:whatever server listens on the ports')
    _describe -V -t servers 'server' servers
}

_server_console_commands() {
    local -a commands=(
        'server info:version, players, uptime, update time diff' 'account onlinelist:who is online'
        'saveall:save every player' 'server debug:the build and its settings'
    )
    _describe -V -t commands 'console command' commands
}

_server_console() {
    local curcontext=$curcontext state state_descr line ret=1
    local script=$words[1]
    typeset -A opt_args
    _arguments -C \
        $_py_help_spec \
        '1:action:_server_console_actions' \
        '*:: :->args' && ret=0
    [[ $state == args ]] || return ret

    local seconds='(1.5 3 5 10)'
    local -a specs=($_py_help_spec "1:server: _server_console_servers ${(q)script} $words[1]")
    # the actions that take one of the two servers
    [[ $words[1] == (start|stop|status|screen) ]] && specs+=(
        '--only=[only this one of the two servers]:role:((world\:"the world server" auth\:"the auth server"))'
    )
    case $words[1] in
        start) specs+=(
            '--timeout=[seconds to wait for it]:seconds:((60 300\:"a slow start" 900\:"a debug build"))'
            '--show-cmd[print the equivalent bash command instead]'
        ) ;;
        stop) specs+=('--break[SIGTERM instead of Ctrl+C (a server that ignores Ctrl+C)]') ;;
        cmd) specs+=(
            "--wait=[seconds to wait for the answer]:seconds:$seconds"
            '2:console command:_server_console_commands'
        ) ;;
        screen) specs+=('--lines=[how many lines]:lines:(30 100 200)') ;;
        watch) specs+=(
            "--interval=[seconds between two samples]:seconds:$seconds"
            '--count=[how many samples]:samples:(6 12 60)'
        ) ;;
    esac
    _arguments $specs && ret=0
    return ret
}

custom_completion_script _server_console server_console/server_console.py
