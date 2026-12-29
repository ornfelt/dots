# The C# tools of my_wow ({code_root_dir}/dev/wow/my_wow/c#): wow_transmog, wow_autoplay,
# wow_char_setup, wc_server and its test client - their exes, dotnet run, and their scripts.
#
#   dotnet run --project src/WowTransmog -- --apply <Tab>      the presets of presets/*.json
#   dotnet run --project src/WowAutoplay -- --activity <Tab>   the battlegrounds, arenas and instances
#   dotnet run --project src/WowCharSetup -- --char <Tab>      the characters of goals/*.json
#   WcServer --nav-selftest <Tab>     WcServer.TestClient --cast <Tab>
#   tools/db_roundtrip.sh <Tab>       tools/gui.sh <Tab>       python tested_status.py --pc <Tab>
#
# The options mirror each project's Cli/Options.cs (wc_server: CommandLine.cs, TestClientOptions.cs).

typeset -g _wow_cs_dir='dev/wow/my_wow/c#'

# _wow_cs_root <project> <marker>: REPLY = the project's dir, from the typed exe, the paths on the
# line or the cwd, else under $code_root_dir
_wow_cs_root() { custom_completion_root "$_wow_cs_dir/$1" $2 }

typeset -ga _wow_cs_shell_specs=(
    '--debug[print the equivalent shell commands only]'
    '--shell[the shell of --debug (default this OS'"'"'s)]:shell:(bash ps)'
    '(- *)'{-h,--help}'[print the help]'
)

# --- wow_transmog --------------------------------------------------------------------------------

# reply = id:name of the "presets" and "profiles" of the files (one awk for the 8000 lines)
_wow_transmog_presets_read() {
    reply=("${(@f)$(awk -F'"' '
        /^  "/ { on = $2 == "presets" || $2 == "profiles"; kind = $2 == "profiles" ? "profile: " : "" }
        on && /^ +"id": / { id = $4 }
        on && id != "" && /^ +"name": / {
            name = $0; sub(/^ +"name": "/, "", name); sub(/",? *$/, "", name)
            gsub(/\\"/, "\"", name); gsub(/:/, "\\:", name)
            print id ":" kind name; id = ""
        }' "$@" 2>/dev/null)}")
}

# _wow_transmog_presets [all]: the presets and profiles, and all for --reset
_wow_transmog_presets() {
    local REPLY
    local -a reply files presets
    _wow_cs_root wow_transmog presets/presets.json || return 1
    files=($REPLY/presets/{presets,user_presets}.json(N))
    (( $#files )) || return 1
    custom_completion_cached "wow_transmog presets $REPLY" $files -- _wow_transmog_presets_read $files
    presets=($reply)
    [[ $1 == all ]] && presets=('all:every row the tool changed' $presets)
    _describe -V -t presets 'preset or profile' presets
}

# the saved ones only (--delete-preset)
_wow_transmog_user_presets() {
    local REPLY
    local -a reply presets
    _wow_cs_root wow_transmog presets/presets.json || return 1
    local file=$REPLY/presets/user_presets.json
    [[ -r $file ]] || { _message 'no saved presets (presets/user_presets.json)'; return 1 }
    custom_completion_cached "wow_transmog user presets $file" $file -- _wow_transmog_presets_read $file
    presets=($reply)
    _describe -V -t presets 'saved preset' presets
}

typeset -ga _wow_transmog_races=(human orc dwarf night-elf undead tauren gnome troll blood-elf draenei)
typeset -ga _wow_transmog_slots=(head shoulders back chest shirt tabard wrists hands waist legs feet mainhand offhand ranged)

# the options that open the window (tools/*_sweep.sh and gui.sh start pass them on)
typeset -ga _wow_transmog_window_specs=(
    "--race[the race of the preview (default undead)]:race:(($_wow_transmog_races))"
    '--gender[the gender of the preview]:gender:(male female)'
    '--view[the preview\: now, after the apply or both]:view:(now after both)'
    '--server[the server (default settings.json'"'"'s, else azerothcore)]:server:_wow_servers'
    '--settings[the settings file]:settings file:_files -g "*.json"'
    '--log[the log file]:log file:_files'
)

typeset -ga _wow_transmog_commands=(--list --sql --apply --reset --status --clear-cache --search --delete-preset)

_wow_transmog_app() {
    local others="$_wow_transmog_commands"
    _arguments $_wow_transmog_window_specs $_wow_cs_shell_specs \
        "($others)--list[the presets and profiles of the server]" \
        "($others)--sql[print the apply and revert queries]::preset:_wow_transmog_presets" \
        "($others)--apply[apply a preset or profile (asks first)]::preset:_wow_transmog_presets" \
        "($others)--reset[put the looks back]::preset: _wow_transmog_presets all" \
        "($others)--status[every tracked row\: original, current, applied]" \
        "($others)--clear-cache[delete the client's item cache (asks first)]" \
        "($others)--search[the server's items by name or entry]:text:" \
        "($others)--delete-preset[delete a saved preset (asks first)]:preset:_wow_transmog_user_presets" \
        "(--for --any-type)--slot[with --search\: the items of a slot]:slot:(($_wow_transmog_slots))" \
        '(--slot)--for[with --search\: what fits this target]:item entry:' \
        '(--slot)--any-type[with --for\: every weapon type of the slot]' \
        '*--pair[free-form pairs instead of a preset]:target\:source[,...], item entries:' \
        '--save[save the --pair pairs as a preset]:name:' \
        '--select[the preset the window opens with]:preset:_wow_transmog_presets' \
        '--smart[with --sql\: the notes'"'"' UPDATE ... AS dest form]' \
        '(-y --yes)'{-y,--yes}'[do not ask before a write]' \
        '--no-gui[never open the window]' \
        '1:preset or profile:_wow_transmog_presets'
}

_wow_transmog_roundtrip() {
    _arguments \
        '(1 -s --server)'{-s,--server}'[the server]:server:_wow_servers' \
        '(--preset)'{-p,--pair}'[free-form pairs]:target\:source[,...], item entries:' \
        '(-p --pair)--preset[a preset or profile]:preset:_wow_transmog_presets' \
        '--keep[leave the look applied]' \
        '--debug[print the commands only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-s --server)1:server:_wow_servers'
}

_wow_transmog_gui() {
    local -a commands=(
        'start:open the window, with any wow_transmog options' 'shot:a screenshot of the window'
        'click:a left click' 'drag:a left-button drag' 'wheel:wheel notches at a point' 'key:a key'
        'type:text into the focused field' 'clip:print the clipboard' 'stop:close it'
    )
    local -a given=("${(@)words[2,CURRENT-1]:#--debug}")
    case $given[1] in
        '')
            _describe -V -t commands 'command' commands
            [[ $PREFIX == -* ]] && _arguments '--debug[print the commands only]' ;;
        start)
            words=("$words[1]" "${(@)words[${words[(i)start]}+1,-1]}")
            (( CURRENT = $#words ))
            _wow_transmog_app ;;
        shot) (( $#given == 1 )) && _files -g '*.png' ;;
        click) _message -e values "window ${${(s: :):-x y}[$#given]}" ;;
        drag) _message -e values "window ${${(s: :):-x1 y1 x2 y2}[$#given]}" ;;
        wheel) _message -e values "${${(s:|:):-window x|window y|notches, + up, - down}[$#given]}" ;;
        key) (( $#given == 1 )) && _wanted keys expl 'key (xdotool)' compadd ctrl+q Return Escape Tab Up Down ctrl+a BackSpace ;;
        type) _message -e values text ;;
    esac
}

# the sweeps: every other option goes to wow_transmog
_wow_transmog_sweep_specs() {
    reply=(
        '--out[the output dir]:dir:_files -/'
        '--crop[the preview column, window coordinates]:"x y w h":'
        '--debug[print the commands only]'
        '(- *)'{-h,--help}'[print the help]'
    )
}

# one quoted word with spaces ("undead tauren"): the part after the last space is completed
_wow_transmog_quoted_list() {
    compset -P '* '
    _wanted values expl $1 compadd -- "${(@)@[2,-1]}"
}

_wow_transmog_quoted_presets() {
    compset -P '* '
    _wow_transmog_presets
}

_wow_transmog_preset_sweep() {
    local -a reply
    _wow_transmog_sweep_specs
    _arguments $reply ${(@)_wow_transmog_window_specs:#*--view*} \
        '(--match)--presets[only these, one quoted word]:"preset ids":_wow_transmog_quoted_presets' \
        '(--presets)--match[the presets whose id contains this]:text:(mage shaman paladin warrior rogue hunter priest warlock druid)' \
        '--view[the preview\: now, after the apply or both]:view:(now after both)'
}

_wow_transmog_preview_sweep() {
    local -a reply
    _wow_transmog_sweep_specs
    _arguments $reply ${(@)${(@)_wow_transmog_window_specs:#*--race*}:#*--gender*} \
        '--races[the races, one quoted word]:"races": _wow_transmog_quoted_list race $_wow_transmog_races' \
        '--genders[the genders, one quoted word]:"genders": _wow_transmog_quoted_list gender male female'
}

_wow_transmog_presets_file() {
    _arguments '--presets[the presets file]:presets file:_files -g "*.json"' "$@" \
        '--debug[print the command only]' '1:presets file:_files -g "*.json"'
}

_wow_transmog_gen_presets() { _wow_transmog_presets_file '--write[write the file (default\: a review only)]' }

_wow_transmog_coverage() {
    _wow_transmog_presets_file \
        '--accounts[the accounts, comma separated]:account,...:' \
        '--servers[only these servers, comma separated]: : _runner_comma_list servers server vmangos\: mangoszero\: mangos-classic\: mangos-tbc\: azerothcore\: trinitycore\:' \
        '--all[every item, the covered ones too]'
}

# ItemSet.dbc of an expansion's extracted client data
_wow_transmog_itemsets() {
    _arguments "1:env var of the extracted data:(${(k)parameters[(I)wow_*_mpq_dir]})" '2:set name (regex):'
}

# --- wow_autoplay --------------------------------------------------------------------------------

# routes/<expansion>/<map>_<name>.json: reply = name:map and the expansions that have it
_wow_autoplay_activities_read() {
    local file name
    local -A expansions=()
    for file in $1/*/*.json(N); do
        name=${file:t:r}
        expansions[$name]+="${expansions[$name]:+, }${file:h:t}"
    done
    reply=()
    for name in ${(onk)expansions}; do
        reply+=("${name#*_}:map ${name%%_*} ($expansions[$name])")
    done
}

_wow_autoplay_activities() {
    local REPLY
    local -a reply activities
    _wow_cs_root wow_autoplay tested_revisions.json || return 1
    custom_completion_cached "wow_autoplay activities $REPLY" $REPLY/routes/*(N/) -- _wow_autoplay_activities_read $REPLY/routes
    activities=($reply)
    _describe -V -t activities 'battleground, arena or instance' activities
}

_wow_autoplay_probes() {
    local REPLY
    _wow_cs_root wow_autoplay tested_revisions.json || { _files; return }
    local -a probes=($REPLY/probes/*.txt(N))
    [[ $REPLY/ == ${PWD%/}/* ]] && probes=(${probes#${PWD%/}/})
    _wanted -V probes expl 'probe script' compadd -M 'r:|/=* r:|=*' -- $probes
    _files
}

# {my_notes_path}/env/pc_labels.txt: hash -> label, under the OS
_wow_autoplay_pcs_read() {
    local line os= match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == (windows|linux): ]]; then
            os=${line%:}
        elif [[ $line =~ '^([0-9a-f]{10}) -> (.+)$' ]]; then
            reply+=("$match[1]:${match[2]//:/\\:}, $os")
        fi
    done
}

_wow_autoplay_pcs() {
    local -a reply pcs
    local file=$my_notes_path/env/pc_labels.txt
    [[ -r $file ]] || return 1
    custom_completion_cached "pc labels $file" $file -- _wow_autoplay_pcs_read $file
    pcs=($reply)
    _describe -V -t pcs 'PC' pcs
}

# options that take more than one word
typeset -ga _wow_autoplay_points=(--nav-path --nav-via)

_wow_autoplay_app() {
    local -i at
    for (( at = CURRENT - 1; at > 1; at-- )); do
        [[ $words[at] == --* ]] && break
    done
    if (( at > 1 && ${_wow_autoplay_points[(Ie)${(L)words[at]}]} )) && [[ $PREFIX != --* ]]; then
        if (( CURRENT == at + 1 )); then _wow_map_ids; else _message -e points 'x,y,z'; fi
        return
    fi
    _arguments $_wow_cs_shell_specs \
        '(1)--client-dir[the WoW client dir (default settings.json'"'"'s)]:client dir:_files -/' \
        '--check[detect and list, play nothing]' \
        '--char[this character (at max level)]:character:_wow_char_setup_characters' \
        '--mode[what to play (default random)]:mode:((pvp\:"70 % arena, 30 % battleground" bg\:battlegrounds arena\:arenas dungeon\:dungeons raid\:raids))' \
        '--activity[a battleground, arena or instance]:activity:_wow_autoplay_activities' \
        '--bracket[the arena bracket]:bracket:(2v2 3v3 5v5)' \
        '--server[without the detection]:server:_wow_servers' \
        '--client[the client]:client:((real\:"Wow.exe (the default)" benilla\:"the bevy client" cenilla\:"the C vanilla client" wow\:"my_wow/c/wow"))' \
        '--client-exe[a custom client'"'"'s binary]:client binary:_files' \
        '(-w --window)'{-w,--window}'[a custom client'"'"'s gfx window]:window:_gfx_windows' \
        '(-x --device)'{-x,--device}'[a custom client'"'"'s gfx device]:device: _gfx_devices jkg' \
        '--control[how to play]:mode:((lua\:"a helper addon, typed Lua and keys (the default)" memory\:"the object manager and injection"))' \
        '--nav[the nav library]:library:((cpp\:"<Exp>Nav (the default)" cs\:"<Exp>NavCs"))' \
        '--loops[stop after this many activities]:count:(1 2 5 10)' \
        '--duration[stop after this long]:time:(45s 90m 1h30m 2h)' \
        '--seed[the seed of the random picks]:seed:' \
        '--speed[every delay times this]:factor:(0.5 1 2)' \
        '--position-test[measure the position sources at test spots]' \
        '--combat-test[fight --loops enemies in the open world]' \
        '--npc-test[the NPC test]' \
        '--spot[the creature of the combat test]:creature name:' \
        '--death-test[the combat test dies once and runs back too]' \
        '--memory-test[attach the memory mode and check it (Windows, 2.4.3)]' \
        '--memory-stage[stop the memory test after this stage]:stage:((1\:"attach, reads, Lua" 2\:SetFacing 3\:SetControlBit 4\:"targets and the rest"))' \
        '--keep-client[leave the client running at the end]' \
        '--probe[log in and run this probe script]:probe script:_wow_autoplay_probes' \
        '--nav-path[a nav path\: map id, then two or more points]:map id:_wow_map_ids' \
        '--nav-via[via points for each leg\: map id, then two or more points]:map id:_wow_map_ids' \
        '--nav-selftest[the nav library and data of an expansion]:expansion:_wow_expansions::map id:_wow_map_ids' \
        '--tested[the revisions each content was tested at]::filter:_wow_autoplay_activities' \
        '--regression[the regression report of every target]' \
        '--os[the OS of the report]:os:(linux windows)' \
        '--pc[the PC of the report]:pc hash:_wow_autoplay_pcs' \
        '--no-record[leave tested_revisions.json alone]' \
        '--log[the log file]:log file:_files' \
        '--settings[the settings file]:settings file:_files -g "*.json"' \
        '(--client-dir)1:client dir:_files -/'
}

_wow_autoplay_tested_status() {
    _py_argparse '--pc=_wow_autoplay_pcs' '--filter=(classic tbc wotlk vmangos mangoszero mangos-classic mangos-tbc azerothcore)'
}

_wow_autoplay_fps_summary() {
    _py_argparse 'journal=_files -g "*.csv"' '--path=_files -g "*.csv"' '--runs=(last all 1 2 3)' \
        '--target=(60 144 240)'
}

# --- wow_char_setup ------------------------------------------------------------------------------

# goals/*.json: the characters ("name", "heading") and the named steps ("kind", ..., "name"), each
# as c|name:help / s|name:help
_wow_char_setup_goals_read() {
    local file line match mbegin mend
    local -A characters=() steps=()
    for file in "$@"; do
        for line in ${(M)${(f)"$(<$file)"}:#*\"(heading|kind)\"*}; do
            if [[ $line =~ '"name": "([^"]+)", "heading": "([^"]+)"' ]]; then
                characters[$match[1]]+="${characters[$match[1]]:+, }${file:t:r}"
            elif [[ $line =~ '"kind": "([^"]+)"' ]]; then
                local kind=$match[1]
                [[ $line =~ '^ *\{ *"kind": "[^"]+", "name": "([^"]+)"' ]] && steps[$match[1]]=$kind
            fi
        done
    done
    local name
    reply=()
    for name in ${(ok)characters}; do reply+=("c|$name:$characters[$name]"); done
    for name in ${(ok)steps}; do reply+=("s|$name:$steps[$name]"); done
}

_wow_char_setup_goals() {
    local REPLY
    local -a files
    _wow_cs_root wow_char_setup goals/tbc.json || return 1
    files=($REPLY/goals/*.json(N))
    custom_completion_cached "wow_char_setup goals $REPLY" $files -- _wow_char_setup_goals_read $files
}

_wow_char_setup_characters() {
    local -a reply names
    _wow_char_setup_goals || return 1
    names=(${${(M)reply:#c\|*}#c\|})
    _describe -t characters 'character' names
}

_wow_char_setup_steps() {
    local -a reply names
    _wow_char_setup_goals || return 1
    names=(${${(M)reply:#s\|*}#s\|})
    _describe -t steps 'step' names
}

_wow_char_setup_app() {
    _arguments $_wow_cs_shell_specs \
        '(1)--client-dir[the WoW client dir (default settings.json'"'"'s)]:client dir:_files -/' \
        '--check[report the differences only]' \
        '*--char[only this character]:character:_wow_char_setup_characters' \
        '--server[without the detection]:server:_wow_servers' \
        '--client-exe[a custom client'"'"'s binary]:client binary:_files' \
        '(-w --window)'{-w,--window}'[the custom client'"'"'s gfx window]:window:_gfx_windows' \
        '(-x --device)'{-x,--device}'[the custom client'"'"'s gfx device]:device: _gfx_devices jkg' \
        '--launch-check[only check that the custom client comes up]' \
        '--speed[every delay times this]:factor:(0.5 1 2)' \
        '*--force-step[run this step even when it cannot be verified]:step:_wow_char_setup_steps' \
        '--keep-client[leave the client running at the end]' \
        '(--type)--paste[paste the chat lines (the default on Linux)]' \
        '(--paste)--type[type the chat lines (the default on Windows)]' \
        '(--npc-click)--npc-target[3.3.5\: /targetexact and the interact key first (the default)]' \
        '(--npc-target)--npc-click[always find the NPCs with the mouse]' \
        '(--no-dedicated-tag)--dedicated-tag[the client on a tag of its own (the default)]' \
        '(--dedicated-tag --tag)--no-dedicated-tag[the client where the window manager puts it]' \
        '(--no-dedicated-tag)--tag[the tag / workspace]:tag:({1..9})' \
        '--client-check[log in and read the addon back, change nothing]' \
        '*--say[type this chat line in world]:chat line:' \
        '*--eval[evaluate this Lua in world]:lua:' \
        '*--wait-chat[wait until the client takes chat again (after a loading screen)]' \
        '--shot[a screenshot of the client at the end]' \
        '--delete-characters[delete the goal characters (asks first)]' \
        '--log[the log file]:log file:_files' \
        '--settings[the settings file]:settings file:_files -g "*.json"' \
        '(--client-dir)1:client dir:_files -/'
}

# --- wc_server -----------------------------------------------------------------------------------

_wc_server_expansion_list() {
    _runner_comma_list expansions 'expansion' classic:1.12.1 tbc:2.4.3 wotlk:3.3.5a
}

_wc_server_app() {
    _arguments \
        '(1)--config[the config (default server.json)]:config:_files -g "*.json"' \
        '--expansion[the expansion]:expansion:_wow_expansions' \
        '--map[the map id]:map id:_wow_map_ids' \
        '--bots[the bot count]:bots:(0 5 10 25)' \
        '--seed[the random seed]:seed:' \
        '--tcp-protobuf-port[the TCP + protobuf port]:port:(7878)' \
        '(--no-json)--tcp-json-port[the TCP + JSON port]:port:(7879)' \
        '(--no-litenet)--litenet-port[the LiteNetLib port]:port:(7880)' \
        '(--litenet-port)--no-litenet[without LiteNetLib]' \
        '(--tcp-json-port)--no-json[without the JSON endpoint]' \
        '--log-level[the log level]:level:(debug info warn error)' \
        '--world-db[the DB of the wander nodes]:profile:((acore\:"AzerothCore (the default)" trinity\:TrinityCore))' \
        '--show-cmd[print the command only]' \
        '--nav-selftest[a path on every map of these expansions]:expansions:_wc_server_expansion_list::map id:_wow_map_ids' \
        '--selftest-cs-nav[check the C# nav too]' \
        '--listing-selftest[the listings of these expansions]:expansions:_wc_server_expansion_list' \
        '(- *)'{-h,--help}'[print the help]' \
        '(--config)1:config:_files -g "*.json"'
}

# TestClientOptions.cs: enum SpellName
_wc_test_client_spells_read() {
    local text=${${"$(<$1)"#*enum SpellName}%%\}*}
    reply=(${${(s:,:)${text#*\{}}//[^A-Za-z0-9]})
}

# --switch-mode <mode>@<seconds>, --cast <spell>[:<target>]@<seconds>, ...
_wc_test_client_timed() {
    local REPLY
    local -a reply values
    if compset -P '*@'; then
        _message -e values 'seconds into the run'
        return
    fi
    case $1 in
        mode) values=(FreeRoam Wander FreeForAll Deathmatch SpellMap CreatureMap) ;;
        spell)
            if compset -P '*:'; then
                values=(nearest none self)
            else
                _wow_cs_root wc_server WcServer.slnx || return 1
                local file=$REPLY/src/WcServer.TestClient/TestClientOptions.cs
                [[ -r $file ]] || return 1
                custom_completion_cached "wc_server spells $file" $file -- _wc_test_client_spells_read $file
                values=($reply)
            fi ;;
        target) values=(nearest none) ;;
        unit) values=(nearest) ;;
        drop) values=(10 30 60) ;;
    esac
    _wanted values expl "$1, then @<seconds>" compadd -S '@' -- $values
}

_wc_test_client_app() {
    _arguments \
        '(1)--config[take the port from this server.json]:config:_files -g "*.json"' \
        '--host[the server host]:host:_hosts' \
        '--port[the port (default by transport and serializer)]:port:(7878 7879 7880)' \
        '--transport[the transport]:transport:((tcp\:"the default" litenetlib\:LiteNetLib))' \
        '--serializer[the serializer]:serializer:((protobuf\:"the default" json\:"newline JSON"))' \
        '--expansion[the expansion (default tbc)]:expansion:_wow_expansions' \
        '--mode[the gameplay mode (default FreeRoam)]:mode:_wow_gameplay_modes' \
        '--map[the map id]:map id:_wow_map_ids' \
        '--bots[the bot count]:bots:(0 8 15)' \
        '--bot-kind[the bots]:kind:((players\:"player bots (the default)" creatures\:"creature bots"))' \
        '--db-spawn[start at a random wander node]' \
        '--debug-nodes[subscribe to the wander nodes]' \
        '--debug-paths[subscribe to the bots'"'"' paths]' \
        '*--switch-mode[change the mode this long into the run]:mode@seconds: _wc_test_client_timed mode' \
        '*--cast[cast a spell]:spell[\:target]@seconds: _wc_test_client_timed spell' \
        '*--target[set the target]:target@seconds: _wc_test_client_timed target' \
        '*--cycle-target[the next target]:seconds:' \
        '*--cancel-cast[cancel the cast]:seconds:' \
        '*--fall[land from this height]:drop@seconds: _wc_test_client_timed drop' \
        '*--approach[move in front of a unit]:target@seconds: _wc_test_client_timed unit' \
        '--seconds[how long in the world]:seconds:(10 20 60)' \
        '--seed[the random seed]:seed:' \
        '--log-level[the log level]:level:(debug info warn error)' \
        '--selftest[every message through both serializers]' \
        '--export-proto[write the .proto]::proto file:_files -g "*.proto"' \
        '--write-golden[write the golden files]::dir:_files -/' \
        '--show-cmd[print the command only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(--config)1:config:_files -g "*.json"'
}

_wc_shim_test() { _py_argparse '--host=_hosts' '--port=(7880)' }

# --- what runs them ------------------------------------------------------------------------------

_wow_cs_tools_launch() {
    _gfx_projects_launch \
        'dotnet|WowTransmog.csproj|/WowTransmog|_wow_transmog_app' \
        'dotnet|WowAutoplay.csproj|/WowAutoplay|_wow_autoplay_app' \
        'dotnet|WowCharSetup.csproj|/WowCharSetup|_wow_char_setup_app' \
        'dotnet|WcServer.csproj|/WcServer|_wc_server_app' \
        'dotnet|WcServer.TestClient.csproj|/WcServer.TestClient|_wc_test_client_app'
}

custom_completion_launcher _wow_cs_tools_launch dotnet
custom_completion_register _wow_transmog_app wow_transmog
custom_completion_register _wow_autoplay_app wow_autoplay
custom_completion_register _wow_char_setup_app wow_char_setup
custom_completion_register _wc_server_app WcServer
custom_completion_register _wc_test_client_app WcServer.TestClient
custom_completion_script _wow_transmog_roundtrip wow_transmog/tools/db_roundtrip.sh
custom_completion_script _wow_transmog_gui wow_transmog/tools/gui.sh
custom_completion_script _wow_transmog_preset_sweep wow_transmog/tools/preset_sweep.sh
custom_completion_script _wow_transmog_preview_sweep wow_transmog/tools/preview_sweep.sh
custom_completion_script _wow_transmog_gen_presets wow_transmog/tools/gen_presets.py
custom_completion_script _wow_transmog_itemsets wow_transmog/tools/itemsets.py
custom_completion_script _wow_transmog_coverage wow_transmog/tools/check_coverage.py
custom_completion_script _wow_autoplay_tested_status wow_autoplay/tested_status.py
custom_completion_script _wow_autoplay_fps_summary wow_autoplay/fps_summary.py
custom_completion_script _wc_shim_test WcLiteNetShim/shim_test.py
