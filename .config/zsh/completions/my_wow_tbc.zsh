# The tbc client of my_wow ({code_root_dir}/dev/wow/my_wow/<language>/tbc) in C#, C++, Go, Java, Python
# and Rust, the older C++ ones it grew from (c++/my_wow, c++/wowmapview), and what runs them from source.
#
#   dotnet run -- --map <Tab>                    cargo run -- --gameplay-mode <Tab>
#   go run . --exp <Tab>                         python main.py --use-<Tab>
#   ./build/wowmapview -m ab --player-model <Tab>
#   ./build.sh r <Tab>                           (C#: release, then anything logs to test.txt)
#
# The options are the same in every port (ArgsParser); the C++ one also has wowmapview's old ones.
# The build.sh of C# and Java pass no args on to the app. The usage text's bare <map> is not taken by
# any port (its code is commented out), so it is not offered. c++/tbc/run_with_args.sh is in
# wow_scripts.zsh.

_my_wow_tbc_maps() {
    local -a maps=(
        'azeroth:0' 'kalimdor:1' 'alteracvalley:30, av' 'azshara:37, the Azshara Crater'
        'warsonggulch:489, wsg' 'arathibasin:529, ab' 'nagrandarena:559' 'bladesedgearena:562'
        'eye:566, the Eye of the Storm' 'stormwind:sw' 'orgrimmar:org' 'stranglethorn:stv' 'tanaris:Tanaris'
        'hellfire:Hellfire Peninsula' 'shattrath:Shattrath' 'nagrand:Nagrand' 'azuremyst:draenei'
        'eversong:belf' 'blacktemple:bt' 'hillsbrad:Hillsbrad of the past' 'zulaman:Zul'"'"'Aman'
    )
    _describe -V -t maps 'map (name or id)' maps
}

# the models of my_wow/model_textures.json, as the paths in the MPQs
_my_wow_models_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^ *"([^"]+)": *\[' ]] && reply+=("${match[1]//\//\\}.mdx")
    done
}

_my_wow_models() {
    local REPLY file
    local -a reply
    custom_completion_root dev/wow/my_wow model_textures.json || return 1
    file=$REPLY/model_textures.json
    [[ -r $file ]] || return 1
    custom_completion_cached "my_wow models $file" $file -- _my_wow_models_read $file
    _wanted models expl 'model path in the MPQs' compadd -M 'm:{a-zA-Z}={A-Za-z}' -- $reply
}

# --x, --no-x and --x=on|off
_my_wow_tbc_bool() {
    reply+=(
        "(--$1 --no-$1)--${1}=-[$2]::state:(on off)"
        "(--$1 --no-$1)--no-${1}[not: $2]"
    )
}

_my_wow_tbc_app() {
    local -a reply=()
    _my_wow_tbc_bool use-dt 'the delta-time stopwatch'
    _my_wow_tbc_bool binary-mpq 'the extracted files instead of StormLib'
    _my_wow_tbc_bool use-binary 'the same as --binary-mpq'
    _my_wow_tbc_bool use-navcache 'the navigation cache'
    _my_wow_tbc_bool use-reverse-hits 'reverse hits of the navigation cache'
    _my_wow_tbc_bool use-unique-file-per-run 'a log file of its own per run'
    _my_wow_tbc_bool use-random-textures 'random creature textures'
    _my_wow_tbc_bool use-melee-player 'a melee player'
    _arguments $reply "$@" \
        '(-m --m --map)'{-m=,--m=,--map=}'[the map to start on]:map:_my_wow_tbc_maps' \
        '(-e --exp --expansion)'{-e=,--exp=,--expansion=}'[the expansion (default tbc)]:expansion:_wow_expansions' \
        '(-g --gm --mode --game-mode)'{-g=,--gm=,--mode=,--game-mode=}'[the game mode]:game mode:((simple\:"the simple viewer" menu\:"the main menu" map_viewer\:"a map"))' \
        '(-p --pm --play --gameplay --gameplay-mode)'{-p=,--pm=,--play=,--gameplay=,--gameplay-mode=}'[the gameplay mode]:gameplay mode:_wow_gameplay_modes' \
        '(-n --bots --amount-of-bots)'{-n=,--bots=,--amount-of-bots=}'[the number of bots (1 - 25), random ones]:bots:(1 5 10 25)' \
        '(--menu --menu-model)'{--menu=,--menu-model=}'[the model behind the menu (game mode menu)]:model:_my_wow_models' \
        '(--player --player-model)'{--player=,--player-model=}'[the model of the player]:model:_my_wow_models' \
        '(- *)'{-h,--help}'[print the help with the maps]'
}

# wowmapview's own options (the C++ ones)
typeset -ga _wowmapview_specs=(
    '-gamepath[the dir of the game]:game dir:_files -/'
    '(-w)-f[fullscreen]'
    '(-f)-w[a window]'
    '-'{1024x768,1280x1024,1280x960,1280x800,1400x1050,1600x1200,1920x1200,2048x1536}'[the window size]'
    '-np[without the patch MPQs]'
    '-fps[the most frames per second (default 60)]:fps:(30 60 120 144)'
)

# wowmapview is the exe of c++/tbc and of c++/wowmapview
_wowmapview_exe() {
    local REPLY
    _script_completion_path $words[1]
    if [[ $REPLY == */c++/tbc/* ]]; then
        _my_wow_tbc_app $_wowmapview_specs
    else
        _arguments $_wowmapview_specs '(-np)-p[with the patch MPQs]' '-tbc[the TBC data]'
    fi
}

# my_wow: the go and rust tbc ports, c++/my_wow; the others of that name take no args
_my_wow_exe() {
    local REPLY
    _script_completion_path $words[1]
    case $REPLY in
        */(go|rust)/tbc/*) _my_wow_tbc_app ;;
        */c++/my_wow/*) _arguments $_wowmapview_specs '(-np)-p[with the patch MPQs]' '-tbc[the TBC data]' ;;
        *) _default "$@" ;;
    esac
}

# the exe of c#/tbc is called tbc
_my_wow_tbc_exe() {
    local REPLY
    _script_completion_path $words[1]
    if [[ $REPLY == *'/c#/tbc/'* ]]; then _my_wow_tbc_app; else _default "$@"; fi
}

# c#/tbc's and my_web_wow_gfx's build.sh: [r|release] [anything: log]
_my_wow_cs_build() {
    if (( CURRENT == 2 )); then
        local -a keywords=('r:a release build' 'x:log to test.txt')
    elif (( CURRENT == 3 )) && [[ ${(L)words[2]} == (r|release) ]]; then
        local -a keywords=('x:log to test.txt')
    else
        return
    fi
    _describe -V -t keywords 'build keyword' keywords
}

# the java build.sh that read one keyword (my_wow, my_wow_full, tbc, the java tests)
_my_wow_java_build() { _arguments '1:keyword:((silent\:"do not print the commands"))' }

_my_wow_tbc_launch() {
    _gfx_projects_launch \
        'dotnet|tbc.csproj|/c#/tbc/tbc|_my_wow_tbc_app' \
        'go|go.mod|/go/tbc|_my_wow_tbc_app' \
        'cargo|Cargo.toml|/rust/tbc|_my_wow_tbc_app'
}

custom_completion_launcher _my_wow_tbc_launch dotnet go cargo
custom_completion_register _wowmapview_exe wowmapview
custom_completion_register _my_wow_exe my_wow
custom_completion_register _my_wow_tbc_exe tbc
custom_completion_script _my_wow_tbc_app python/tbc/main.py
custom_completion_script _my_wow_cs_build 'c#/tbc/tbc/build.sh' 'c#/my_web_wow_gfx/my_web_wow/build.sh'
custom_completion_script _my_wow_java_build java/my_wow/src/my_wow/build.sh java/my_wow_full/src/my_wow/build.sh \
    java/tbc/src/my_wow/build.sh tests/path_resolver/java/build.sh tests/sound_sdl/java/src/test_sound_sdl/build.sh
