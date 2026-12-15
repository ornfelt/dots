# my_web_wow ({code_root_dir}/dev/wow/my_wow/<language>/my_web_wow), the scene viewer in C#, C++, Go,
# Java, Python and Rust, and my_web_wow_gfx (C# on the gfx dll): the exes, and what runs them from
# source.
#
#   dotnet run -- --map <Tab>               go run -tags <Tab> . -map <Tab>
#   cargo run --features <Tab> -- -m <Tab>  python main.py --map <Tab>
#   ./build.sh r x --mode <Tab>             (C#: release, log to test.txt, then the app's args)
#   dotnet run -f net9.0 -- --mp-selftest --transport <Tab>
#
# Every port takes a map and an expansion; only the C# one has a mode, the JSON player and the
# multiplayer self-test. The map keys are read from the port's own parser.

typeset -g _my_wow_project=dev/wow/my_wow

# language -> the source with its arg parser, under my_wow/<language>
typeset -gA _my_web_wow_sources=(
    'c#' my_web_wow/my_web_wow/Program.cs
    'c++' my_web_wow/src/main.cpp
    go my_web_wow/main.go
    java my_web_wow/src/my_web_wow/Main.java
    python my_web_wow/main.py
    rust my_web_wow/src/main.rs
)

# _my_web_wow_port: port = the language of the typed exe or script (c# when its path tells none),
# source = its parser
_my_web_wow_port() {
    local lang REPLY
    _script_completion_path $words[1]
    for lang in ${(k)_my_web_wow_sources}; do
        [[ $REPLY == *"/$lang/my_web_wow/"* ]] || continue
        port=$lang
        source="${REPLY%%"/$lang/my_web_wow/"*}/$lang/$_my_web_wow_sources[$lang]"
        return
    done
    port='c#'
    source="${code_root_dir%/}/$_my_wow_project/c#/${_my_web_wow_sources[c#]}"
}

# the first name of every map in the parser's switch, the MapKey as the help
_my_web_wow_maps_read() {
    local line key= match mbegin mend
    local -i inside=0
    local -a seen=()
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if (( ! inside )); then
            [[ ${(L)line} == *parse(_|)map(_|)key\(*raw* ]] && inside=1
            continue
        fi
        [[ ${(L)line} == *'unknown map key'* ]] && break
        [[ -z $key && $line =~ '"([a-z0-9]+)"' ]] && key=$match[1]
        # on the same line, or (go) on the next one
        [[ -n $key && $line =~ '(MapKey[.:]+|return +)(MapKey[.:]+)?([A-Za-z0-9_]+)' ]] || continue
        (( ${seen[(Ie)$match[3]]} )) || { seen+=($match[3]); reply+=("$key:$match[3]") }
        key=
    done
}

_my_web_wow_maps() {
    local port source
    local -a reply maps
    _my_web_wow_port
    [[ -r $source ]] || return 1
    custom_completion_cached "my_web_wow maps $source" $source -- _my_web_wow_maps_read $source
    maps=($reply)
    _describe -V -t maps 'map' maps
}

# the JSON packets of the player: GetPlayerJsonDir()'s files, and the ones GlobalSettings.cs names
_my_web_wow_jsons_read() {
    local line match mbegin mend
    reply=(${code_root_dir%/}/dev/wow/WebWowViewer/src/application/*.json(N:t))
    for line in ${(M)${(f)"$(<$1)"}:#*PlayerJsonFileName*}; do
        [[ $line =~ '"([A-Za-z0-9_]+\.json)"' ]] && reply+=($match[1])
    done
    reply=(${(u)reply})
}

_my_web_wow_jsons() {
    local port source
    local -a reply
    _my_web_wow_port
    source=${source:h}/GlobalSettings.cs
    [[ -r $source ]] || return 1
    custom_completion_cached "my_web_wow jsons $source" $source -- _my_web_wow_jsons_read $source
    _wanted files expl 'player json' compadd -- $reply
}

# Multiplayer/WcSelfTest.cs
_my_web_wow_selftest() {
    _arguments \
        '--mp-selftest[the multiplayer mode without a window]' \
        '--host[the wc_server host (default 127.0.0.1)]:host:_hosts' \
        '--port[its port (default by the transport)]:port:(7878 7879 7880)' \
        '--transport[the transport, or each in turn]:transport:((tcp_protobuf\:"port 7878 (the default)" tcp_json\:"port 7879" litenetlib\:"port 7880" all\:"each in turn"))' \
        '--mode[the gameplay mode (default FreeForAll)]:mode:_wow_gameplay_modes' \
        '--expansion[the expansion (default tbc)]:expansion:_wow_expansions' \
        '--map[the map id (default 529)]:map id:_wow_map_ids' \
        '--pos[where the player stands]:x,y,z:(-9000,-100,85 1180,1180,-56)' \
        '--bots[the bot count (default 8)]:bots:(0 8 15)' \
        '--creatures[creature bots]' \
        '--db-spawn[a random wander node as the start]' \
        '--seconds[how long in the world (default 10)]:seconds:(10 20 60)' \
        '--fps[the frame rate (default 60)]:fps:(30 60 144)' \
        '--no-input[without the scripted player]' \
        '--no-debug[without the debug subscription]' \
        '--log-dir[the log dir (default logs/mp-selftest)]:dir:_files -/' \
        '(-v --verbose)'{-v,--verbose}'[every log line on the console too]' \
        '--show-cmd[print the dotnet run command only]' \
        '(- *)'{-h,--help}'[print the help]'
}

_my_web_wow_app() {
    local port source
    _my_web_wow_port
    case $port in
        python)
            _py_argparse '--map=_my_web_wow_maps' '--expansion=_wow_expansions'
            return ;;
        go)
            # the flag package: one dash or two, the value after = or as the next word
            _arguments \
                '(-m -map --map)'{-m=,-map=,--map=}'[the map to load]:map:_my_web_wow_maps' \
                '(-e -exp -expansion --exp --expansion)'{-e=,-exp=,-expansion=,--exp=,--expansion=}'[the expansion (default the local server'"'"'s)]:expansion:_wow_expansions' \
                '(- *)'{-h,--help}'[print the help]'
            return ;;
    esac
    local -a specs=(
        '(-m --map)'{-m,--map}'[the map to load]:map:_my_web_wow_maps'
        '(-e --exp --expansion)'{-e,--exp,--expansion}"[the expansion (default the local server's)]:expansion:_wow_expansions"
    )
    if [[ $port == 'c#' ]]; then
        if (( ${words[(I)(#i)--mp-selftest]} && ${words[(I)(#i)--mp-selftest]} != CURRENT )); then
            _my_web_wow_selftest
            return
        fi
        specs+=(
            '(-g --mode)'{-g,--mode}'[the gameplay mode]:mode:((freeroam\:"walk around (free)" wander\:"creatures that wander" creaturemap\:"the creature models (creature)" spellmap\:"the spell models (spell)"))'
            '(-j --json)'{-j,--json}'[the JSON packet of the player]:player json:_my_web_wow_jsons'
            '--mp-selftest[check the multiplayer mode against a running wc_server, no window]'
        )
    fi
    _arguments $specs
}

# c#/my_web_wow_gfx: the gfx backends only
_my_web_wow_gfx_app() {
    _arguments \
        '-x[the gfx device]:device: _gfx_devices jkg' \
        '-w[the gfx window]:window:_gfx_windows' \
        '(- *)'{-h,--help}'[print the help]'
}

# the C# ports and the Go and Rust ones all build a my_web_wow
_my_web_wow_exe() {
    local REPLY
    _script_completion_path $words[1]
    if [[ $REPLY == *'/my_web_wow_gfx/'* ]]; then _my_web_wow_gfx_app; else _my_web_wow_app; fi
}

# c#/my_web_wow's build.sh: [r|release] [x|log|logging], then the app's args
_my_web_wow_cs_build() {
    local -i at=2
    local -a keywords=()
    (( at < CURRENT )) && [[ ${(L)words[at]} == (r|release) ]] && (( at++ ))
    (( at == 2 )) && keywords+=('r:a release build')
    if (( at < CURRENT )) && [[ ${(L)words[at]} == (x|log|logging) ]]; then
        (( at++ ))
        keywords=()
    else
        keywords+=('x:log to test.txt')
    fi
    (( CURRENT == at && $#keywords )) && _describe -V -t keywords 'build keyword' keywords
    words=("$words[1]" "${(@)words[at,-1]}")
    (( CURRENT -= at - 2 ))
    _my_web_wow_app
}

# java/my_web_wow's build.sh: silent anywhere, every other arg goes to the app
_my_web_wow_java_build() {
    local -a keywords=('silent:do not print the commands')
    (( CURRENT == 2 )) && _describe -t keywords 'build keyword' keywords
    words=("${(@)words:#silent}")
    (( CURRENT > $#words )) && CURRENT=$#words
    _my_web_wow_app
}

_my_web_wow_launch() {
    _gfx_projects_launch \
        'dotnet|my_web_wow.csproj|/c#/my_web_wow/my_web_wow|_my_web_wow_app' \
        'dotnet|my_web_wow.csproj|/c#/my_web_wow_gfx/my_web_wow|_my_web_wow_gfx_app' \
        'go|go.mod|/go/my_web_wow|_my_web_wow_app' \
        'cargo|Cargo.toml|/rust/my_web_wow|_my_web_wow_app'
}

custom_completion_launcher _my_web_wow_launch dotnet go cargo
custom_completion_register _my_web_wow_exe my_web_wow mywebwow
custom_completion_script _my_web_wow_app python/my_web_wow/main.py go/my_web_wow/build.sh
custom_completion_script _my_web_wow_cs_build 'c#/my_web_wow/my_web_wow/build.sh'
custom_completion_script _my_web_wow_java_build java/my_web_wow/src/my_web_wow/build.sh
