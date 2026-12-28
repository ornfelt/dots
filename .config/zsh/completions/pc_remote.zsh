# The scripts in {my_notes_path}/scripts/bg around pc_remote.py (the listener that takes commands from
# the phone or another PC), pc_remote_lan.py (the listener for a PC with neither tailscale nor ntfy,
# reached through a bridge), pc_remote_versions.py (does every PC's listener run the latest code),
# geoquiz_remote.py (the /geoquiz routes' module, run alone it shows what they answer),
# apps_remote.py (the phone apps' build stamps against my_java; run alone, over adb),
# test_apps_remote.py (its message on a harness listener) and
# wezterm's background worker; pc_datasync.py has its own file. The
# actions, keys and tasks are read from the sources and the task table, never from a running listener,
# and no helper reads a token or topic.
#
#   pc_remote_send.py <Tab>                 the actions and queries
#   pc_remote_send.py key <Tab>             the keys (KEYS in pc_remote.py)
#   pc_remote_send.py mouse <Tab>           the moves and clicks (MOUSE_WORDS in pc_remote.py)
#   pc_remote_send.py notes_pull -t <Tab>   the PCs of pc_labels.txt
#   pc_remote_lan.py --bind <Tab>           this PC's LAN addresses
#   pc_remote_versions.py <Tab>             the PCs of pc_labels.txt
#   geoquiz_remote.py <Tab>                 info / stats (what the /geoquiz routes answer), a dir
#   apps_remote.py --package <Tab>          the applicationIds of the apps in my_java/2026
#   apps_remote.py --serial <Tab>           the devices of a running adb (android_tools.zsh's helper)
#   pc_tasks.py claim <Tab>                 the forks and ports, as task keys

_pc_remote_file=scripts/bg/pc_remote.py

# ACTION_X = 'name', and the titles of the ACTIONS table: ACTION_X: Action( <name>, 'Title', ...
_pc_remote_actions_read() {
    local line constant match mbegin mend
    local -A names titles
    reply=()
    for line in ${(M)${(f)"$(<$1)"}:#(ACTION_[A-Z_]## = *|    ACTION_[A-Z_]##: Action\(*|        \'*\',)}; do
        if [[ $line =~ "^(ACTION_[A-Z_]+) = '([a-z_]+)'" ]]; then
            names[$match[1]]=$match[2]
        elif [[ $line =~ '^    (ACTION_[A-Z_]+): Action' ]]; then
            constant=$match[1]
        elif [[ -n $constant ]]; then
            titles[$constant]=${${line## #\'}%\',}
            constant=
        fi
    done
    for constant in ${(ko)names}; do
        reply+=("$names[$constant]:${titles[$constant]:-action}")
    done
}

_pc_remote_actions() {
    local -a reply actions
    local file=$my_notes_path/$_pc_remote_file
    [[ -r $file ]] && custom_completion_cached "pc_remote actions" $file -- _pc_remote_actions_read $file
    actions=($reply)
    _describe -t actions 'action' actions
}

_pc_remote_keys() {
    _py_values key KEYS $my_notes_path/$_pc_remote_file
}

_pc_remote_mouse() {
    _py_values mouse MOUSE_WORDS $my_notes_path/$_pc_remote_file
}

_pc_remote_leader_values='((ctrl_a\:"Ctrl+A (the default\: wezterm on Windows, tmux)" ctrl_b\:"Ctrl+B (wezterm on Linux)"))'

_pc_remote() {
    _arguments \
        '(-r --run 1)'{-r+,--run=}'[run one action and exit, as the positional]:action:_pc_remote_actions' \
        '(-n --dry-run)'{-n,--dry-run}'[print the keystrokes instead of sending them]' \
        '(-d --debug)'{-d,--debug}'[print the equivalent command only]' \
        '(-l --list)'{-l,--list}'[list the actions]' \
        '(-s --status)'{-s,--status}'[what it would listen on, and whether it runs]' \
        '--logs=-[print the end of the log]::lines:(50 100 500)' \
        '--scrollback=-[print what the wezterm panes show]::lines:(50 200 1000)' \
        '--newest-instance[--scrollback\: the newest wezterm only]' \
        '(-t --text)'{-t+,--text=}'[paste this into the focused window]:text:' \
        '--no-enter[--text\: no Enter after it]' \
        '(-k --key)'{-k+,--key=}'[press this key]:key:_pc_remote_keys' \
        "--leader=[--key\: the leader of a leader key]:leader:$_pc_remote_leader_values" \
        '(-m --mouse)'{-m+,--mouse=}'[move the pointer one step, or click]:mouse:_pc_remote_mouse' \
        '--step=[--mouse\: a step as a share of the monitor (percent)]:percent:(1 2 5 10 20)' \
        '--pixels=[--mouse\: a step of exactly this many pixels]:pixels:(50 100 200)' \
        '--screenshot=-[save a screenshot]::file:_files -g "*.(png|webp|jpeg|jpg)"' \
        '--monitor=[--screenshot\: what is on it]:monitor:(all window 1 2 3)' \
        '--format=[--screenshot\: the image format]:format:(png webp jpeg jpg)' \
        '--quality=[--screenshot\: for webp and jpeg]:quality:(60 75 85 100)' \
        '--pointer[--screenshot\: the mouse pointer drawn in, and where it is]' \
        '--peers[the tailnet machines, and which run pc_remote]' \
        '(-v --verbose)'{-v,--verbose}'[print every keystroke and wait]' \
        '--no-ntfy[do not subscribe to ntfy]' \
        '--no-tailscale[no http listener]' \
        '--bind=[the address of the http listener]:address:(127.0.0.1 0.0.0.0)' \
        '--port=[the port of the http listener]:port:(8799)' \
        '--server=[the ntfy server]:url:' \
        '--topic=[the ntfy topic]:topic:' \
        '--reply-topic=[the ntfy topic of the replies]:topic:' \
        '--token=[the shared secret]:token:' \
        $_py_help_spec \
        '(-r --run)1:action:_pc_remote_actions'
}

_pc_remote_send_actions() {
    local -a queries=(
        'ping:is the listener there' 'key:press a key' 'mouse:move the pointer a step, or click'
        'text:paste a text, then Enter'
        'status:what it listens on' 'logs:the end of its log' 'scrollback:what the panes show'
        'actions:its list of actions' 'screenshot:save a screenshot of the PC' 'peers:the tailnet machines'
    )
    _pc_remote_actions
    _describe -V -t queries 'query' queries
}

_pc_remote_send_value() {
    if [[ $words[2] == key ]]; then
        _pc_remote_keys
    elif [[ $words[2] == mouse ]]; then
        _pc_remote_mouse
    elif [[ $words[2] == text ]]; then
        _message 'the text to paste'
    else
        _message 'no more arguments'
    fi
}

_pc_remote_send() {
    _arguments \
        '(-a --action 1)'{-a+,--action=}'[the action, as the positional]:action:_pc_remote_send_actions' \
        '(-t --target)'{-t+,--target=}'[which PC (with --lan\: the bridge)]:pc:_pc_datasync_pcs' \
        '--lan=[a pc_remote_lan.py PC at this LAN address (ip or ip\:port), bridged by --target]:address (pc_remote_lan.py --status prints it):' \
        '--lan-name=[--lan\: its computer name (default\: its LAN address)]:name:' \
        '--no-enter[text\: no Enter after it]' \
        '(-k --key)'{-k+,--key=}'[key\: its name]:key:_pc_remote_keys' \
        "--leader=[key\: the leader a leader_* key starts with]:leader:$_pc_remote_leader_values" \
        '--step=[mouse\: a step as a share of the monitor (percent)]:percent:(1 2 5 10 20)' \
        '--pixels=[mouse\: a step of exactly this many pixels]:pixels:(50 100 200)' \
        '--monitor=[screenshot\: what is on it]:monitor:(all window 1 2 3)' \
        '--format=[screenshot\: the image format]:format:(png webp jpeg)' \
        '--quality=[screenshot\: for webp and jpeg]:quality:(60 75 85 100)' \
        '--pointer[screenshot\: the mouse pointer drawn in, and where it is]' \
        '(-o --output)'{-o+,--output=}'[screenshot\: the file to write]:file:_files' \
        '--via=[the transport]:transport:((both\:"every configured one (the default)" tailscale\:tailscale ntfy\:ntfy))' \
        '(-w --wait)'{-w,--wait}'[wait until the action finished]' \
        '(-y --yes)'{-y,--yes}'[no question before a destructive action]' \
        '(-n --lines)'{-n+,--lines=}'[logs\: how many lines]:lines:(50 100 500)' \
        '--scrollback-lines=[scrollback\: lines per pane]:lines:(50 200 1000)' \
        '--newest-instance[scrollback\: the newest wezterm only]' \
        '--host=[the tailnet address or name of the PC]:host:' \
        '--port=[the port of the listener]:port:(8799)' \
        '--token=[the shared secret]:token:' \
        '--server=[the ntfy server]:url:' \
        '--topic=[the ntfy topic]:topic:' \
        '--reply-topic=[the ntfy topic of the replies]:topic:' \
        '--no-color[plain output]' \
        '(-d --debug)'{-d,--debug}'[print the equivalent command only]' \
        '--cmd-shell=[the shell of --debug]:shell:(bash powershell)' \
        $_py_help_spec \
        '(-a --action)1:action:_pc_remote_send_actions' \
        '2:value:_pc_remote_send_value'
}

# This PC's private IPv4 addresses (what pc_remote_lan.py can bind), and every interface
_pc_remote_lan_addresses() {
    local address
    local -a addresses
    for address in ${(f)"$(ip -4 -o addr show 2>/dev/null | awk '{ sub(/\/.*/, "", $4); print $4 }')"}; do
        [[ $address == (10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*) ]] &&
            addresses+=("$address:a LAN address of this PC")
    done
    addresses+=('0.0.0.0:every interface')
    _describe -V -t addresses 'address' addresses
}

_pc_remote_lan() {
    _arguments \
        '--bind=[the address to listen on (default\: the LAN address, looked at every minute)]:address:_pc_remote_lan_addresses' \
        '--port=[the port]:port:(8799)' \
        '--token=[the shared secret (default\: pc_remote_token)]:token:' \
        '--allow=[the clients answered, addresses or networks, comma separated]:networks:(192.168.0.0/16 10.0.0.0/8 172.16.0.0/12)' \
        '(-n --dry-run)'{-n,--dry-run}'[narrate the keystrokes and pastes, press nothing]' \
        '(-v --verbose)'{-v,--verbose}'[print every keystroke and wait]' \
        '--no-supervise[one process, not restarted when it dies]' \
        '(-s --status)'{-s,--status}'[the address, token, firewall and app settings]' \
        '--firewall[print the commands that open the port (Windows\: adds the rule)]' \
        '(-d --debug)'{-d,--debug}'[print the commands that reach this listener, run nothing]' \
        '--cmd-shell=[the shell of --debug]:shell:(bash powershell)' \
        $_py_help_spec
}

_pc_remote_versions() {
    _arguments \
        '*'{-p+,--pc=}'[only this PC, as the positional (repeatable)]:pc:_pc_datasync_pcs' \
        '--no-fetch[compare with origin/main as last fetched here]' \
        '--via=[the transport]:transport:((both\:"tailscale, then ntfy for the rest (the default)" tailscale\:tailscale ntfy\:ntfy))' \
        '*--lan=[also the pc_remote_lan.py PC at this LAN address (ip or ip\:port), through --bridge]:address (pc_remote_lan.py --status prints it):' \
        '--lan-name=[--lan\: its computer name (default\: its LAN address)]:name:' \
        '--bridge=[--lan\: the PC that forwards to it]:pc:_pc_datasync_pcs' \
        '--restart[then Pull notes + restart on every PC that needs it (asks first)]' \
        '(-y --yes)'{-y,--yes}'[--restart without asking]' \
        '(-v --verbose)'{-v,--verbose}'[every differing file, the current PCs too]' \
        '--json[the result as json]' \
        '--timeout=[seconds per request]:seconds:(8 15 30)' \
        '--ntfy-wait=[how long the ntfy answers are waited for]:seconds:(12 20 30)' \
        '--no-color[plain output]' \
        '(-d --debug)'{-d,--debug}'[print the equivalent commands and run nothing]' \
        '--cmd-shell=[the shell of --debug]:shell:(bash powershell)' \
        $_py_help_spec \
        '*:pc:_pc_datasync_pcs'
}

_restart_pc_remote() {
    _arguments \
        '(1)--script=[the listener, as the positional]:script:_files -g "*.py(-.)"' \
        '--python=[the interpreter to start it with]:python:_command_names -e' \
        '--no-kill[do not stop the running one]' \
        '--no-start[stop it only]' \
        '(-s --status)'{-s,--status}'[what is running, change nothing]' \
        '(-d --debug)'{-d,--debug}'[print the equivalent command only]' \
        '--wait=[how long to wait for /health (0 = skip)]:seconds:(0 5 10 30)' \
        '--bind=[the address to ask]:address:(127.0.0.1)' \
        '--port=[the port to ask]:port:(8799)' \
        '--console[keep a console attached]' \
        '--dry-run-listener[start it with --dry-run]' \
        '--verbose-listener[start it with --verbose]' \
        $_py_help_spec \
        '(--script)1:listener:_files -g "*.py(-.)"'
}

# geoquiz_remote.py's words: the route (its ROUTE_INFO / ROUTE_STATS) until one is given, and the geo-quiz dir
_geoquiz_remote_words() {
    local word
    local -a routes=() described=()
    local -A about=(info 'what /geoquiz/info answers (the default)' stats 'what /geoquiz/stats answers')
    [[ -r $words[1] ]] && routes=(${${${(M)${(f)"$(<$words[1])"}:#ROUTE_(INFO|STATS) = \'*\'}#*= \'}%\'})
    for word in $words[2,CURRENT-1]; do
        (( ${routes[(Ie)$word]} )) && routes=()
    done
    for word in $routes; do described+=("$word:${about[$word]}"); done
    (( $#described )) && _describe -V -t routes 'route' described
    _files -/
}

_geoquiz_remote() {
    _arguments \
        '(-c --checkout)'{-c+,--checkout=}'[the geo-quiz dir (default\: {code_root_dir}/dev/js/my_js/geo-quiz)]:dir:_files -/' \
        '--json[print the answer as json]' \
        '(-d --debug --show-cmd)'{-d,--debug,--show-cmd}'[print the equivalent shell commands, run nothing]' \
        $_py_help_spec \
        '*:route or geo-quiz dir:_geoquiz_remote_words'
}

# apps_remote.py --package: the applicationIds of the apps in {code_root_dir}/dev/java/my_java/2026
# (their gradle files), the app dir as the help
_apps_remote_packages() {
    local base=$code_root_dir/dev/java/my_java/2026 file id
    local -a described=()
    for file in $base/*/{,android/}app/build.gradle.kts(N); do
        id=${${(M)${(f)"$(<$file)"}:#*applicationId*\"*\"*}[1]#*\"}
        id=${id%%\"*}
        [[ -n $id ]] && described+=("$id:${${file#$base/}%%/*}")
    done
    (( $#described )) && _describe -V -t packages 'package' described
}

_apps_remote() {
    _arguments \
        '(-r --repo)'{-r+,--repo=}'[the checkout (as the positional)]:dir:_files -/' \
        '--adb[read the stamps of the apps on the phone over adb]' \
        '(-s --serial)'{-s+,--serial=}'[the adb device (default\: the only one)]:serial:_android_serials' \
        '*'{-p+,--package=}'[only this package (repeatable)]:package:_apps_remote_packages' \
        '--all-packages[every installed app, not only the applicationIds of the repo]' \
        '*--stamp=[compare this stamp line (repeatable, --package names it)]:stamp line:' \
        '--no-fetch[compare with the last fetch]' \
        '--files[list the changed files]' \
        '--files-max=[files named per app]:count:(40 0)' \
        '--json[print the answer as json]' \
        '(-d --debug --show-cmd)'{-d,--debug,--show-cmd}'[print the equivalent shell commands, run nothing]' \
        $_py_help_spec \
        '1:checkout:_files -/'
}

_test_apps_remote() {
    _arguments \
        '(-r --repo)'{-r+,--repo=}'[the my_java checkout (as the positional)]:dir:_files -/' \
        '--port=[the harness port]:port:(8813)' \
        '--adb[add the phone apps over adb]' \
        '(-s --serial)'{-s+,--serial=}'[the adb device]:serial:_android_serials' \
        '--no-fetch[no git fetch (compared with the last one)]' \
        '(-d --debug --show-cmd)'{-d,--debug,--show-cmd}'[print the equivalent commands, run nothing]' \
        $_py_help_spec \
        '1:checkout:_files -/'
}

_rotate_pc_remote_secrets() {
    _arguments \
        '--apply[store the values on this PC]' \
        '--restart[restart the listener with them (needs --apply)]' \
        '--push[push them to the phone (needs --apply)]' \
        '--token=[this token instead of a new one]:token:' \
        '--topic=[this topic instead of a new one]:topic:' \
        '--only=[rotate this one only]:secret:(token topic)' \
        '(- *)--show[print what is stored on this PC]' \
        '--mask[do not print the new token in full]' \
        '--env-file=[the env file to write]:file:_files' \
        '--no-color[plain output]' \
        $_py_help_spec
}

# "state" comes before "task" in every record of the table (its keys are sorted)
_pc_tasks_read() {
    local line state
    local -U live=()
    for line in ${(M)${(f)"$(<$1)"}:#*\"(state|task)\": *}; do
        line=${${line#*: \"}%%\"*}
        if [[ $line != *:* ]]; then
            state=$line
        elif [[ $state == (working|paused|needs_answer) ]]; then
            live+=("${line//:/\\:}:$state")
        fi
    done
    reply=($live)
}

# The tasks somebody holds now
_pc_tasks_live() {
    local -a reply tasks
    local file=${PC_TASKS_FILE:-$HOME/.wezterm/pc-remote-tasks.json}
    [[ -r $file ]] && custom_completion_cached "pc_tasks $file" $file -- _pc_tasks_read $file
    tasks=($reply)
    _describe -t live 'claimed task' tasks
}

# Those, then every fork and port the status scripts know
_pc_tasks_all() {
    local -a reply forks ports
    local dir=$my_notes_path/scripts/git_stats
    _pc_tasks_live
    _py_table FORKS $dir/git_fork_status.py
    forks=('fork\:'$^reply)
    _py_table PORTS $dir/git_port_status.py
    ports=('port\:'$^reply)
    _describe -t forks 'fork' forks
    _describe -t ports 'port' ports
}

_pc_tasks() {
    local -a common=('--offline[the local table only, nothing published]' $_show_cmd_specs $_py_help_spec)
    if (( CURRENT == 2 )); then
        local -a commands=(
            'list:every claim every PC knows about' "mine:this PC's live claims" 'check:is a task free'
            'claim:claim a task, or resume it' "renew:keep this PC's claim alive"
            'state:working, paused or needs_answer' 'release:end a claim'
        )
        _describe -V -t commands 'command' commands
        _arguments $_py_help_spec
        return
    fi
    local command=$words[2]
    shift words
    (( CURRENT-- ))
    case $command in
        list) _arguments '--live[live and expired claims only]' '--json[json output]' $common ;;
        mine) _arguments '--json[json output]' $common ;;
        check) _arguments $common '1:task:_pc_tasks_all' ;;
        claim)
            _arguments \
                '--title=[what it is, for people]:title:' \
                "--kind=[the kind (default\: the key's prefix)]:kind:(fork port sync other)" \
                '--note=[where it is at]:note:' \
                '--takeover[take over a claim that waits for an answer]' \
                '--settle=[seconds before everyone is read again]:seconds:(0 8 20)' \
                $common '1:task:_pc_tasks_all'
            ;;
        renew) _arguments '--note=[where it is at]:note:' $common '1:task:_pc_tasks_live' ;;
        state)
            _arguments '--note=[where it is at]:note:' $common '1:task:_pc_tasks_live' \
                '2:state:(working paused needs_answer)'
            ;;
        release)
            _arguments \
                '--state=[how it ended (default released)]:state:(done released failed)' \
                '--note=[where it is at]:note:' \
                "--force[another PC's claim]" \
                $common '1:task:_pc_tasks_live'
            ;;
    esac
}

_restart_wez_bg() {
    _arguments \
        '(-p --script --path 1)'{-p+,--script=,--path=}'[the worker, as the positional]:script:_files -g "*.py(-.)"' \
        '(-s --status)'{-s,--status}'[what is running, change nothing]' \
        '--no-kill[do not stop the running one]' \
        '--no-start[stop it only]' \
        '(-w --wait)'{-w+,--wait=}'[how long to wait for the new one (0 = skip)]:seconds:(0 5 10 30)' \
        '--python=[the interpreter to start it with]:python:_command_names -e' \
        '(-n --debug --dry-run)'{-n,--debug,--dry-run}'[print the equivalent command only]' \
        '(-q --quiet)'{-q,--quiet}'[no output, only the exit code]' \
        $_py_help_spec \
        '(-p --script --path)1:worker:_files -g "*.py(-.)"'
}

_wez_bg_tasks() {
    _arguments \
        '(-i --interval)'{-i+,--interval=}'[between ticks]:seconds:(5 10 30 60)' \
        '(-1 --once)'{-1,--once}'[one tick, then exit]' \
        '(-s --status)'{-s,--status}'[print the state file]' \
        '(-n --debug --dry-run)'{-n,--debug,--dry-run}'[print the equivalent command only]' \
        '(-v --verbose)'{-v,--verbose}'[print without a terminal too]' \
        '--no-keyboard[without the keychron / ahk job]' \
        '--no-nvim[without the nvim config job]' \
        '--no-claude[without the Claude Code hook job]' \
        '--no-pc-remote[without the pc_remote job]' \
        '--no-claude-usage[without the Claude Code usage job]' \
        '(-u --claude-usage-test)'{-u,--claude-usage-test}'[fetch the Claude Code usage once and print it]' \
        '(-t --claude-test)'{-t,--claude-test}'[push one test hook to the phone]' \
        $_py_help_spec
}

custom_completion_script _pc_remote scripts/bg/pc_remote.py
custom_completion_script _pc_remote_send scripts/bg/pc_remote_send.py
custom_completion_script _pc_remote_lan scripts/bg/pc_remote_lan.py
custom_completion_script _pc_remote_versions scripts/bg/pc_remote_versions.py
custom_completion_script _restart_pc_remote scripts/bg/restart_pc_remote.py
custom_completion_script _geoquiz_remote scripts/bg/geoquiz_remote.py
custom_completion_script _apps_remote scripts/bg/apps_remote.py
custom_completion_script _test_apps_remote scripts/bg/test_apps_remote.py
custom_completion_script _rotate_pc_remote_secrets scripts/bg/rotate_pc_remote_secrets.py
custom_completion_script _pc_tasks scripts/bg/pc_tasks.py
custom_completion_script _restart_wez_bg scripts/bg/restart_wez_bg.py
custom_completion_script _wez_bg_tasks scripts/bg/wez_bg_tasks.py
