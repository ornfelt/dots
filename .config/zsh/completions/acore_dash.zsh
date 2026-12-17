# The AzerothCore dashboard of the C++ trees ({code_root_dir}/dev/cpp/azerothcore-wotlk,
# AzerothCore-wotlk-with-NPCBots, azerothcore-wotlk-playerbots): acore.sh and the apps scripts it
# runs. The menus are read from the scripts' "command|short|description" arrays and the docker
# actions from docker-cmd.sh's usage, so new ones need no edit here. Their programs (worldserver,
# authserver, the tools) are in acore_ports.zsh.
#
#   ./acore.sh <Tab>                         init, compiler, module, service-manager, ...
#   ./acore.sh compiler <Tab>                build, clean, configure, ...
#   ./acore.sh module update <Tab>           --all, --discard-changes, the modules in modules/
#   ./acore.sh config show <Tab>             the variables of conf/dist/config.sh
#   ./acore.sh sm logs <Tab>                 the services in the service registry
#   ./acore.sh test bash -<Tab>
#   apps/startup-scripts/src/run-engine start worldserver --<Tab>

typeset -g _acore_dash_markers='apps/installer/main.sh apps/bash_shared/menu_system.sh'

# reply = <command>:<description> of the "command|short|description" items of array $2 in file $1,
# and =<short>=<command> lines for the aliases
_acore_dash_menu_read() {
    local line in_menu=0 item
    local -a reply2=()
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == ${2}=\(* ]]; then
            in_menu=1
        elif (( in_menu )) && [[ $line == [[:space:]]#\)* ]]; then
            break
        elif (( in_menu )) && [[ $line == [[:space:]]#\"*\|*\|*\"* ]]; then
            item=${${line#*\"}%\"*}
            [[ ${item%%|*} == quit ]] && continue
            reply+=("${item%%|*}:${item##*|}")
            reply2+=("=${${item#*|}%%|*}=${item%%|*}")
        fi
    done
    reply+=($reply2)
}

# _acore_dash_menu <root> <file under apps> <array>: _acore_dash_items = the commands to describe,
# _acore_dash_shorts = the short=command pairs
_acore_dash_menu() {
    local file=$1/apps/$2
    local -a reply
    custom_completion_cached "acore dash $file $3" $file -- _acore_dash_menu_read $file $3
    _acore_dash_items=(${reply:#=*})
    _acore_dash_shorts=(${${(M)reply:#=*}#=})
}

# the command a word names: a command or its short alias (the first one wins, as in the script)
_acore_dash_resolve() {
    local pair
    for pair in $_acore_dash_shorts; do
        [[ ${pair%%=*} == $1 ]] && { REPLY=${pair#*=}; return }
    done
    REPLY=$1
}

# a level of menus: _acore_dash_level <root> <file under apps> <array> <label> <handler>. The words
# are shifted here, not in a helper: zsh undoes a called function's change to words and CURRENT.
_acore_dash_level() {
    local REPLY
    local -a _acore_dash_items _acore_dash_shorts
    _acore_dash_menu $1 $2 $3
    if (( CURRENT == 2 )); then
        _describe -V -t commands "$4" _acore_dash_items
        return
    fi
    _acore_dash_resolve $words[2]
    words=("${(@)words[2,-1]}"); (( CURRENT -= 1 ))
    $5 $1 $REPLY
}

# the module dirs of $acore_root; the args are compadd's (an action of _arguments gets them first)
_acore_dash_modules() {
    local -a modules=($acore_root/modules/*/(N:t))
    compadd "$@" -a modules
}

_acore_dash_config_vars_read() {
    local line
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^[[:space:]]*(export[[:space:]]+)?([A-Z][A-Z0-9_]*)=' ]] && reply+=($match[2])
    done
}

_acore_dash_config_vars() {
    local file=$1/conf/dist/config.sh
    local -a reply
    [[ -f $file ]] || return 1
    custom_completion_cached "acore dash vars $file" $file -- _acore_dash_config_vars_read $file
    _wanted variables expl 'variable' compadd -a reply
}

# the names in the service registry of service-manager.sh
_acore_dash_services() {
    local file=${AC_SERVICE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/azerothcore/services}/service_registry.json
    local -a names=()
    [[ -f $file ]] && names=(${(f)"$(<$file)"})
    names=(${${(M)names:#*\"name\"[[:space:]]#:*}})
    names=(${${names#*\"name\"[[:space:]]#:[[:space:]]#\"}%%\"*})
    (( $#names )) || { _message 'service name (the registry is empty)'; return }
    _wanted services expl 'service' compadd -a names
}

# the options of create (create = 1) and update
_acore_dash_service_options() {
    local -a specs=(
        '--bin-path[the dir of the server binary]:dir:_files -/'
        '--server-config[the server configuration file]:conf:_files -g "*.conf*"'
        '--session-manager[run it in a session (PM2: always none)]:manager:(none tmux screen)'
        '--gdb-enabled[run it under gdb]:gdb:((0\:no 1\:yes))'
        '--restart-policy[when it restarts (default always)]:policy:((always\:"on any exit, server shutdown too" on-failure\:"only on a crash"))'
        '(--user)--system[a system service (systemd only, sudo)]'
        '(--system)--user[a user service (systemd only, the default)]'
        '--max-memory[the memory limit (PM2 only)]:memory:'
        '--max-restarts[the most restart attempts (PM2 only)]:restarts:'
    )
    (( $1 )) && specs+=(
        '--provider[the service provider (default auto)]:provider:((auto\:"systemd, else PM2" pm2 systemd))'
        '--no-start[do not start it after it is made]'
    )
    _arguments -s : $specs "${(@)argv[2,-1]}"
}

# service-manager.sh <command> ... (words[1] = the script or the command word before it)
_acore_dash_service_manager() {
    local -a commands=(
        'create:make a service (auth or world)' 'update:change a service'"'"'s run options'
        'delete:remove a service' 'list:the services (of one provider)'
        'restore:make the services of the registry that are missing' 'start:start a service'
        'stop:stop a service' 'restart:restart a service' 'status:a service'"'"'s state'
        'logs:a service'"'"'s log' 'attach:attach to a service'"'"'s console'
        'is-running:exit 0 when it runs' 'uptime-seconds:print its uptime'
        'wait-uptime:wait until it has run that long' 'send:send a console command'
        'show-config:print its service and run-engine settings' 'edit-config:edit its run-engine settings'
        'registry-normalize:make the registry paths relative to the config dir' 'help:print the usage'
    )
    if (( CURRENT == 2 )); then
        _describe -V -t commands 'service command' commands
        return
    fi
    case $words[2] in
        create)
            case $CURRENT in
                3) _wanted types expl 'service type' compadd auth world ;;
                4) _message 'service name' ;;
                *) words=("${(@)words[4,-1]}"); (( CURRENT -= 3 )); _acore_dash_service_options 1 ;;
            esac ;;
        update)
            (( CURRENT == 3 )) && { _acore_dash_services; return }
            words=("${(@)words[3,-1]}"); (( CURRENT -= 2 ))
            _acore_dash_service_options 0 ;;
        list) (( CURRENT == 3 )) && _wanted providers expl 'provider' compadd pm2 systemd ;;
        restore) _arguments '--sync-only[only sync the configs from the registry]' ;;
        logs)
            (( CURRENT == 3 )) && { _acore_dash_services; return }
            (( CURRENT == 4 )) && _wanted options expl 'option' compadd -- --follow ;;
        wait-uptime)
            case $CURRENT in
                3) _acore_dash_services ;;
                4) _message 'seconds of uptime' ;;
                5) _message 'timeout in seconds (default 120)' ;;
            esac ;;
        send)
            (( CURRENT == 3 )) && { _acore_dash_services; return }
            _message 'console command' ;;
        delete|start|stop|restart|status|attach|is-running|uptime-seconds|show-config|edit-config)
            (( CURRENT == 3 )) && _acore_dash_services ;;
    esac
}

# run-engine <start | restart> <serverbin> [options]
_acore_dash_run_engine() {
    _arguments \
        '1:mode:((start\:"once, no restart on a crash" restart\:"restart on a crash (simple-restarter)"))' \
        '2:server binary (a path or a name on PATH):_files' \
        '--config[the run-engine configuration file]:conf:_files' \
        '--server-config[the server configuration file (its -c)]:conf:_files -g "*.conf*"' \
        '--session-manager[run it in a session (default auto)]:manager:(none auto tmux screen)'
}

# starter / simple-restarter: positionals only (simple-restarter's header lags behind its code)
_acore_dash_starter() {
    _arguments \
        '1:binary dir:_files -/' \
        '2:binary name:(worldserver authserver)' \
        '3:gdb configuration file:_files' \
        '4:server configuration file:_files -g "*.conf*"' \
        '5:system log file:_files' \
        '6:system error file:_files' \
        '7:gdb enabled:((0\:no 1\:yes))' \
        '8:crashes dir:_files -/'
}

# run-bash-tests.sh [options] [test modules]
_acore_dash_bash_tests() {
    local root=$1
    local -a test_modules=($root/apps/*/test(N/:h:t))
    _arguments -s \
        '(- *)'{-h,--help}'[print the help]' \
        '(-v --verbose)'{-v,--verbose}'[verbose output]' \
        '(-t --tap -p --pretty)'{-t,--tap}'[TAP output]' \
        '(-t --tap -p --pretty)'{-p,--pretty}'[pretty output (the default)]' \
        '(-f --filter)'{-f,--filter}'[only the tests matching a pattern]:pattern:' \
        '(-c --count)'{-c,--count}'[only count the tests]' \
        '(-d --debug)'{-d,--debug}'[show the output of a failure]' \
        '(-l --list)'{-l,--list}'[list the test modules]' \
        '(-j --jobs)'{-j,--jobs}'[parallel jobs]:jobs:(1 2 4 8 16)' \
        '--dir[run the tests of this dir]:dir:_files -/' \
        '--all[every test module]' \
        "*:test module:(${test_modules})"
}

_acore_dash_docker_read() {
    local line
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^> ([a-z][a-z:-]*)[^#]*# *(.*)$' ]] && reply+=("${match[1]//:/\\:}:$match[2]")
    done
}

# docker-cmd.sh ACTION [ACTION...] [ACTION_ARG...]
_acore_dash_docker() {
    local file=$1/apps/docker/docker-cmd.sh
    local -a reply
    custom_completion_cached "acore dash docker $file" $file -- _acore_dash_docker_read $file
    _describe -V -t actions 'docker action' reply
}

_acore_dash_module() {
    local acore_root=$1
    case $2 in
        install)
            _arguments \
                '(*)'{-a,--all}'[every module of conf/modules.list]' \
                '*:module (a name, or owner/name\:branch\:commit):_acore_dash_modules' ;;
        update)
            _arguments \
                '(- *)'{-h,--help}'[print the help]' \
                '(*)'{-a,--all}'[every installed module]' \
                {-r,--reset,--discard-changes}'[drop the local changes]' \
                '*:module:_acore_dash_modules' ;;
        remove) _wanted modules expl 'installed module' _acore_dash_modules ;;
        search) _message 'search terms' ;;
    esac
}

_acore_dash_compiler() { : }

_acore_dash_config() {
    [[ $2 == show ]] && (( CURRENT == 2 )) && _acore_dash_config_vars $1
}

_acore_dash_test() {
    [[ $2 == bash ]] && _acore_dash_bash_tests $1
}

_acore_dash_top() {
    local root=$1
    case $2 in
        compiler) _acore_dash_level $root compiler/compiler.sh comp_menu_items 'compiler command' _acore_dash_compiler ;;
        module) _acore_dash_level $root installer/includes/modules-manager/modules.sh module_menu_items 'module command' _acore_dash_module ;;
        config) _acore_dash_level $root installer/includes/config/config.sh config_menu_items 'config command' _acore_dash_config ;;
        test) _acore_dash_level $root test-framework/test-main.sh menu_items 'test command' _acore_dash_test ;;
        docker) _acore_dash_docker $root ;;
        service-manager) _acore_dash_service_manager ;;
    esac
}

# words[1] is the script: its root is the tree above it (acore.sh at the top, the others in apps)
_acore_dash_root() {
    local dir=${words[1]:a:h}
    while [[ $dir != / ]]; do
        [[ -f $dir/apps/installer/main.sh ]] && { REPLY=$dir; return 0 }
        dir=${dir:h}
    done
    return 1
}

_acore_dash() {
    local REPLY
    _acore_dash_root || { _repos_sh_launch || _default; return }
    _acore_dash_level $REPLY installer/main.sh menu_items 'dashboard command' _acore_dash_top
}

# the apps scripts run on their own
_acore_dash_apps() {
    local REPLY root
    _acore_dash_root || { _repos_sh_launch || _default; return }
    root=$REPLY
    case ${words[1]:t} in
        service-manager.sh) _acore_dash_service_manager ;;
        run-engine) _acore_dash_run_engine ;;
        starter|simple-restarter) _acore_dash_starter ;;
        run-bash-tests.sh) _acore_dash_bash_tests $root ;;
        docker-cmd.sh) _acore_dash_docker $root ;;
        compiler.sh) _acore_dash_level $root compiler/compiler.sh comp_menu_items 'compiler command' _acore_dash_compiler ;;
        module-main.sh) _acore_dash_level $root installer/includes/modules-manager/modules.sh module_menu_items 'module command' _acore_dash_module ;;
        config-main.sh) _acore_dash_level $root installer/includes/config/config.sh config_menu_items 'config command' _acore_dash_config ;;
        test-main.sh) _acore_dash_level $root test-framework/test-main.sh menu_items 'test command' _acore_dash_test ;;
    esac
}

custom_completion_script _acore_dash acore.sh
custom_completion_script _acore_dash_apps \
    startup-scripts/src/{service-manager.sh,run-engine,starter,simple-restarter} \
    test-framework/{run-bash-tests,test-main}.sh docker/docker-cmd.sh compiler/compiler.sh \
    modules-manager/module-main.sh config/config-main.sh
