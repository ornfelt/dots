# somewm ({code_root_dir}/code/c/somewm, trip-zip's AwesomeWM-compatible Wayland compositor):
# somewm's getopt_long options, and somewm-client's commands, read from the Lua side that
# registers them (lua/awful/ipc.lua: ipc.register("tag.view", function(tag_num)), so new commands
# need no edit here. The Lua comes from the checkout the line is in, else the installed one next to
# the exe (<prefix>/share/somewm/lua), else the clone. Descriptions come from somewm-client.c's
# usage text when the clone is there. Client and screen ids are only known to the running
# compositor: they are not offered (the client is never run at Tab time).
#
#   somewm -<Tab>                        the options; --check-level <Tab>: critical, warning, info
#   somewm-client <Tab>                  the commands (tag, client, screen, ...), --json, --subscribe
#   somewm-client client <Tab>           its subcommands; client floating focused <Tab>: true, false
#   somewm-client layout set <Tab>       the layouts of lua/awful/layout/suit
#   somewm-client input <Tab>            the input settings; input scroll_method <Tab>: its values
#   somewm-client test start --<Tab>     the nested compositor's options; test stop -n <Tab>: the
#                                        instances in $XDG_RUNTIME_DIR/somewm-test

typeset -g _somewm_markers='somewm.c somewm-client.c lua/awful/ipc.lua'

_somewm() {
    _arguments -s -S \
        '(- *)'{-h,--help}'[print the usage]' \
        '(-v --version)'{-v,--version}'[the version and diagnostic info]' \
        '(-d --debug)--verbose[info-level logging]' \
        '(-d --debug --verbose)'{-d,--debug}'[debug logging (the most output)]' \
        '(-c --config)'{-c+,--config=}'[the config file (AwesomeWM compatible), NONE: the bundled default]:config:{_files -g "*.lua(-.)"; compadd NONE}' \
        '*'{-L+,--search=}'[add a dir to the Lua module search path]:dir:_files -/' \
        '(-s --startup)'{-s+,--startup=}'[run a command after startup]:command:_command_names -e' \
        '(-k --check)'{-k+,--check=}'[check a config for Wayland compatibility issues, then exit]:config:_files -g "*.lua(-.)"' \
        '--check-level=[the lowest severity that fails --check (default warning)]:level:((critical warning info))'
}
custom_completion_register _somewm somewm

# REPLY = the lua dir: the checkout the line is in, the exe's installed share dir, else the clone
_somewm_lua_dir() {
    custom_completion_root -m code/c/somewm ${=_somewm_markers} && { REPLY=$REPLY/lua; return 0 }
    local exe=${words[1]/#(\~|\$HOME)/$HOME}
    [[ $exe == */* ]] || exe=${commands[$exe]}
    if [[ -n $exe && -r ${exe:A:h:h}/share/somewm/lua/awful/ipc.lua ]]; then
        REPLY=${exe:A:h:h}/share/somewm/lua
        return 0
    fi
    custom_completion_root code/c/somewm ${=_somewm_markers} && REPLY=$REPLY/lua
}

# reply = name:args of every command of ipc.lua (tag.view:tag_num), input|<setting>|<type>|<desc>
# and placement|<function> (client.placement's list)
_somewm_ipc_read() {
    local line match mbegin mend in_placements=0
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if (( in_placements )); then
            [[ $line == *'}'* ]] && in_placements=0
            for match in ${(M)${(s: :)${line//[,{}]/ }}:#\"*\"}; do
                reply+=("placement|${(Q)match}")
            done
        elif [[ $line =~ 'ipc\.register\("([a-z_]+(\.[a-z_]+)?)",[[:space:]]*function\(([^)]*)\)' ]]; then
            reply+=("${match[1]}:${match[3]// /}")
        elif [[ $line =~ '^[[:space:]]*register_bool_prop\("([a-z_]+)"\)' ]]; then
            reply+=("client.${match[1]}:target,value")
        elif [[ $line =~ '\{[[:space:]]*name[[:space:]]*=[[:space:]]*"([a-z]+)",[[:space:]]*func[[:space:]]*=[[:space:]]*awful_titlebar\.' ]]; then
            reply+=("titlebar.${match[1]}:target,position")
        elif [[ $line =~ '^[[:space:]]*([a-z_0-9]+)[[:space:]]*=[[:space:]]*\{[[:space:]]*type[[:space:]]*=[[:space:]]*"([a-z]+)",[[:space:]]*desc[[:space:]]*=[[:space:]]*"([^"]*)"' ]]; then
            reply+=("input|$match[1]|$match[2]|$match[3]")
        elif [[ $line == *'local available = {' && ${reply[-1]} == client.placement:* ]]; then
            in_placements=1
        fi
    done
}

# reply = <command>|<description> from somewm-client.c's usage text and its zsh category list
_somewm_usage_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line =~ 'fprintf\(stderr, "  ([a-z_]+)(( [a-z_]+)?)(( [^"]*[^ ])?)  +([A-Z][^"\\]*)\\n"' ]]; then
            reply+=("$match[1]${match[2]/ /.}|$match[6]")
        elif [[ $line =~ "printf\\(\"    '([a-z]+):([^']*)'" ]]; then
            reply+=("$match[1]|$match[2]")
        fi
    done
}

# reply = the layout names of lua/awful/layout/suit
_somewm_layouts_read() {
    local file line match mbegin mend
    reply=()
    for file in "$@"; do
        for line in "${(@f)$(<$file)}"; do
            [[ $line =~ 'name[[:space:]]*=[[:space:]]*"([a-z]+)"' ]] && reply+=($match[1])
        done
    done
}

_somewm_theme_keys_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^theme\.([a-z_0-9]+)[[:space:]]*=' ]] && reply+=($match[1])
    done
}

typeset -ga _somewm_events=(
    client_manage client_unmanage client_focus client_unfocus client_title client_urgent
    client_fullscreen client_floating client_minimized tag_switch screen_add screen_remove all
)

_somewm_test_names() {
    local -a names=(${XDG_RUNTIME_DIR:-/run/user/$UID}/somewm-test/*(N/:t))
    (( $#names )) || names=(test)
    _wanted names expl 'instance (default test)' compadd -a names
}

_somewm_test() {
    local -a name=('(-n --name)'{-n,--name}'[the instance (default test)]:name:_somewm_test_names')
    if (( CURRENT == 2 )); then
        local -a verbs=(
            'start:spawn a nested somewm for safe rc.lua testing' 'stop:stop a nested instance'
            'list:list the running nested instances' 'run:spawn a process inside the nested instance'
            'eval:evaluate Lua inside the nested instance' 'reload:reload the config in the nested instance'
            'logs:view or follow the log of the nested instance'
        )
        _describe -t commands 'test command' verbs
        return
    fi
    local verb=$words[2]
    shift words
    (( CURRENT-- ))
    case $verb in
        start)
            _arguments $name \
                '(-c --config)'{-c,--config}'[the rc.lua to test]:config:_files -g "*.lua(-.)"' \
                '--host[the host backend]:host:((wayland x11 headless))' \
                '--keybinds[what the outer compositor does with the keybinds]:mode:((auto inhibit remap none))' \
                '--no-marker[no marker on the nested window]' \
                '(-f --force)'{-f,--force}'[replace a running instance of that name]' ;;
        stop|reload) _arguments $name ;;
        list) _arguments '--json[as json]' ;;
        run)
            local -i dashes=${words[(I)--]}
            if (( dashes && dashes < CURRENT )); then
                shift $dashes words
                (( CURRENT -= dashes ))
                _normal
            else
                _arguments $name '--[the command follows]'
            fi ;;
        eval) _arguments $name '1:lua code:' ;;
        logs) _arguments $name '(-f --follow)'{-f,--follow}'[follow the log]' ;;
    esac
}

# the values of one arg (its name in ipc.lua) of <command>
_somewm_arg() {
    local command=$1 arg=$2
    local -a values
    case ${command}:${arg} in
        client.focus:target) _values 'client (or its id)' 'next[the next client]' 'prev[the previous client]' up down left right ;;
        screen.focus:target) _values 'screen (or its number)' next prev ;;
        wibar.*:target) _values 'screen (or its number)' all ;;
        keybind.list:target) _values 'keybinds' 'client[the default client keybinds]' ;;
        titlebar.*:target) _values 'client id, or a position' focused top bottom left right ;;
        titlebar.*:position) _values 'position' top bottom left right ;;
        client.kill:flag) _values 'flag' '--force[SIGKILL]' ;;
        client.opacity:value) _message -e values 'opacity 0.0-1.0' ;;
        client.*:value) _values 'value (empty: print it)' true false ;;
        client.*:target|client.*:client_id|client.*:id[12]|rule.test:client_id)
            _values 'client id' 'focused[the focused client]' ;;
        *:tag_num|tag.swap:*|tag.*:identifier) _values 'tag (name or number)' {1..9} ;;
        *:layout_spec|*:layout_name)
            local -a reply suits=($lua/awful/layout/suit/*.lua(N))
            custom_completion_cached "somewm layouts $lua" $lua/awful/layout/suit -- _somewm_layouts_read $suits
            _wanted layouts expl 'layout (or its number)' compadd -a reply ;;
        client.placement:func_name)
            local -a placements=(${${(M)ipc:#placement\|*}#placement\|})
            _wanted placements expl 'placement' compadd -a placements ;;
        input:setting)
            local entry
            local -a settings=()
            for entry in ${(M)ipc:#input\|*}; do
                entry=${entry#input|}
                settings+=("${${entry%%|*}//:/\\:}:${${entry##*|}//:/\\:}")
            done
            _describe -t settings 'input setting' settings ;;
        input:value)
            local entry=${(M)ipc:#input\|${words[CURRENT-1]}\|*}
            if [[ $entry == *'|int|'* ]]; then
                _values 'value' '1[on]' '0[off]' '-1[the default]'
            elif [[ ${entry##*|} =~ '\(([a-z_]+(/[a-z_]+)+)\)' ]]; then
                _values 'value' ${(s:/:)match[1]}
            else
                _message -e values "value: ${entry##*|}"
            fi ;;
        dpms:action) _values 'action' on off status ;;
        idle:action) _values 'action' timeout status clear ;;
        theme.*:key)
            local file=$lua:h/themes/default/theme.lua
            local -a reply
            [[ -r $file ]] || { _message -e keys 'theme key'; return }
            custom_completion_cached "somewm theme $file" $file -- _somewm_theme_keys_read $file
            _wanted keys expl 'theme key' compadd -a reply ;;
        mouse.coords:*|*:x|*:y|*:w|*:h|*:d[xywh]) _message -e numbers "$arg (pixels)" ;;
        *:screen_arg|*:screen_id|clay.tree:target|screen.scale:arg1) _message -e screens 'screen number' ;;
        screen.scale:arg2) _message -e scales 'scale (1, 1.5, 2, ...)' ;;
        *:mod_str) _values 'modifiers' Mod4 Mod4+Shift Mod4+Control Mod4+Mod1 Mod1 Control Shift ;;
        *:path) _files ;;
        *:offset) _values 'offset' +1 -1 ;;
        *:max_events_str) _message -e numbers 'the most events' ;;
        *) _message -e values ${arg//_/ } ;;
    esac
}

_somewm_client() {
    local REPLY lua
    _somewm_lua_dir || { _message 'somewm lua dir not found'; return 1 }
    lua=$REPLY
    local ipc_file=$lua/awful/ipc.lua
    local -a reply ipc usage
    custom_completion_cached "somewm ipc $ipc_file" $ipc_file -- _somewm_ipc_read $ipc_file
    ipc=($reply)
    local client_c
    if custom_completion_root code/c/somewm ${=_somewm_markers} && [[ -r $REPLY/somewm-client.c ]]; then
        client_c=$REPLY/somewm-client.c
        custom_completion_cached "somewm usage $client_c" $client_c -- _somewm_usage_read $client_c
        usage=($reply)
    fi
    local -A descs
    local entry
    for entry in $usage; do
        descs[${entry%%|*}]=${entry#*|}
    done

    # --json first, then the command
    local -i first=2
    [[ $words[2] == --json ]] && first=3
    if (( CURRENT == 2 )) && [[ $PREFIX == -* ]]; then
        _values 'option' '--json[output in json]' '--subscribe[subscribe to compositor events]' \
            '--completions[print a completion script]' '--help[print the usage]'
        return
    fi
    if (( CURRENT == first )); then
        local -a commands=() names=(${(u)${${ipc:#*\|*}%%:*}%%.*} test subscribe)
        local name
        for name in ${(o)names}; do
            commands+=("$name:${descs[$name]//:/\\:}")
        done
        _describe -t commands 'command' commands
        return
    fi
    local command=$words[first]
    case $command in
        --completions) (( CURRENT == 3 )) && _values 'shell' bash zsh fish; return ;;
        --help|-h) return ;;
        --subscribe|subscribe) _wanted events expl 'event' compadd -a _somewm_events; return ;;
        test)
            shift $(( first - 1 )) words
            (( CURRENT -= first - 1 ))
            _somewm_test
            return ;;
    esac
    # tag view 2 -> tag.view; a command without a dot (exec, input, dpms) takes the words as args
    local -a subs=(${${(M)${ipc:#*\|*}:#$command.*}%%:*})
    local -i at=$(( first + 1 ))
    local full=$command
    if (( $#subs )); then
        if (( CURRENT == at )); then
            local -a described=()
            for entry in $subs; do
                described+=("${entry#*.}:${${descs[$entry]:-}//:/\\:}")
            done
            _describe -t commands "$command command" described
            return
        fi
        full=$command.$words[at]
        (( at++ ))
    fi
    local spec=${(M)ipc:#${full}:*}
    [[ -n $spec ]] || { _message "unknown command $full"; return 1 }
    local -a args=(${(s:,:)${spec#*:}})
    local -i index=$(( CURRENT - at + 1 ))
    case $full in
        exec) shift $(( at - 1 )) words; (( CURRENT -= at - 1 )); _normal; return ;;
        eval) _message -e code 'lua code'; return ;;
        rule.add) _message -e rule 'the rule as json'; return ;;
        keybind.add)
            case $index in
                1) _somewm_arg $full mod_str ;;
                2) _message -e keys 'key' ;;
                3) _message -e commands 'the command' ;;
                4) _message -e descriptions 'description' ;;
                *) _message -e groups 'group' ;;
            esac
            return ;;
        notify)
            case $words[CURRENT-1] in
                --title) _message -e titles 'title'; return ;;
                --timeout) _message -e seconds 'seconds (default 5)'; return ;;
                --urgency) _values 'urgency (default normal)' low normal critical; return ;;
            esac
            if [[ $PREFIX == -* ]]; then
                _values 'option' '--title[the title]' '--timeout[seconds (default 5)]' '--urgency[low, normal or critical]'
            else
                _message -e messages 'message'
            fi
            return ;;
        screenshot.save)
            [[ $PREFIX == -* ]] && { _values 'option' '--transparent[keep the transparency]' '-t[keep the transparency]'; return }
            _files
            return ;;
        idle)
            if (( index > 1 )); then
                case $words[at] in
                    timeout) (( index == 2 )) && _message -e names 'name' || _message -e seconds 'seconds' ;;
                    clear) (( index == 2 )) && _message -e names 'name' ;;
                esac
                return
            fi ;;
    esac
    (( index <= $#args )) || return 1
    [[ $args[index] == ... ]] && return 1
    _somewm_arg $full $args[index]
}
custom_completion_register _somewm_client somewm-client
