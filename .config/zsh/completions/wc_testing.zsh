# wc_testing and its ports ({code_root_dir}/dev/x/gfx/wc_testing, _go, _java, _py, _rs): four viewers of
# the game's files on gfx, the first arg picks one (none: wdl):
#
#   dotnet run -p:UseLibWowCs<Tab> -- adt -adt <Tab>     go run -tags <Tab> . m2 -m <Tab>
#   cargo run --features <Tab> -- wmo -wmo <Tab>         python main.py wdl -map <Tab>
#   ./build.sh --no-clean -- m2 -export <Tab>            ./target/debug/wc_testing_rs m2 -x <Tab>
#
# and libwow_dll's demos (cs, go, java, py, rs/libwow_demo): one arg, the game's dir.
#
# The model and WMO paths are the ones wc_testing_backend_tests.py picks from; any other path in the
# MPQs works. -vs / -fs are left out: they are compiled in only without USE_GFXS.

typeset -ga _wc_testing_modes=(
    'adt:terrain tiles'
    'm2:a model'
    'wdl:the minimap or the low-res terrain of a map (the default)'
    'wmo:a building'
)

# The .m2 / .wmo paths of the test script, one per line
_wc_testing_paths_read() {
    local text=$(<$1)
    reply=()
    while [[ $text =~ "r\"([^\"]+\\.$2)\"" ]]; do
        text=${text[MEND+1,-1]}
        (( ${reply[(Ie)$match[1]]} )) || reply+=($match[1])
    done
}

_wc_testing_paths() {
    local REPLY file
    local -a reply
    custom_completion_root -m $_gfx_projects_dir wc_testing_backend_tests.py || return 1
    file=$REPLY/wc_testing_backend_tests.py
    custom_completion_cached "wc_testing paths $1 $file" $file -- _wc_testing_paths_read $file $1
    _wanted paths expl "$2" compadd -M 'm:{a-zA-Z}={A-Za-z}' -- $reply
}

_wc_testing_maps() {
    local -a maps=(
        'Azeroth:Eastern Kingdoms' 'Kalimdor:Kalimdor' 'Expansion01:Outland' 'PvPZone01:Alterac Valley'
        'PvPZone02:Azshara Crater' 'PvPZone03:Warsong Gulch' 'PvPZone04:Arathi Basin' 'PvPZone05:Nagrand Arena'
    )
    _describe -t maps 'map' maps
}

_wc_testing_app() {
    local mode=${(L)words[2]}
    if (( CURRENT == 2 )); then
        _describe -t modes 'viewer' _wc_testing_modes
        [[ $PREFIX == -* ]] || return
        mode=wdl
    elif [[ $mode == (adt|m2|wdl|wmo) ]]; then
        # the viewer's own line
        words=("$words[1]" "${(@)words[3,-1]}")
        (( CURRENT-- ))
    else
        mode=wdl
    fi
    local -a specs=(
        '-w[the window backend]:window:_gfx_windows'
        '-x[the device backend]:device: _gfx_devices jkg'
        "-d[the game's dir (its Data dir holds the MPQs)]:game dir:_files -/"
        '-shaders[the base path of the compiled .gfx shader files]:shaders dir:_files -/'
        '-debug-shaders[shader loading debug output]'
        '(- *)'{-h,--help}'[print the help]'
    )
    case $mode in
        adt) specs+=(
            '*-adt[a tile, repeatable (default Azeroth 32 48)]:map:_wc_testing_maps:tile x (0-63):(32):tile y (0-63):(48)'
            '-range[every tile of a rectangle]:map:_wc_testing_maps:x1 (0-63): :y1 (0-63): :x2 (0-63): :y2 (0-63): '
        ) ;;
        m2) specs+=(
            '-m[the model, its path in the MPQs]:m2 path: _wc_testing_paths m2 model'
            '-export[write it as OBJ into this dir and exit]:dir:_files -/'
            '-skin[the skin profile to export (default 0)]:index:(0 1 2 3)'
        ) ;;
        wdl) specs+=(
            '-map[the map (default Azeroth)]:map:_wc_testing_maps'
            '(-minimap)-terrain[the low-res 3D terrain]'
            '(-terrain)-minimap[the 2D minimap (the default)]'
            '-tx[the tile to look at, x (0-63, default 32)]:tile x:(32)'
            '-ty[the tile to look at, y (0-63, default 32)]:tile y:(32)'
            '-tr[the tiles loaded around it (default 5)]:radius:(2 5 10)'
        ) ;;
        wmo) specs+=(
            '-wmo[the building, its path in the MPQs]:wmo path: _wc_testing_paths wmo building'
            '-g[load at most this many groups (-1\: all)]:groups:(-1 10 50)'
            '-export[write it and its groups as OBJ into this dir and exit]:dir:_files -/'
        ) ;;
    esac
    _arguments $specs
}

_libwow_demo_app() { _arguments "1:the game's dir:_files -/" }

# libwow_dll/cs builds a WowDataReader too
_wow_data_reader_exe() {
    if [[ ${${words[1]/#\~/$HOME}:a} == */libwow_dll/cs/* ]]; then _libwow_demo_app; else _wc_testing_app; fi
}

_wc_testing_launch() {
    _gfx_projects_launch \
        'dotnet|WowDataReader.csproj|/wc_testing|_wc_testing_app' \
        'dotnet|WowDataReader.csproj|/libwow_dll/cs|_libwow_demo_app' \
        'go|go.mod|/wc_testing_go|_wc_testing_app' \
        'go|go.mod|/libwow_dll/go|_libwow_demo_app' \
        'cargo|Cargo.toml|/wc_testing_rs|_wc_testing_app' \
        'cargo|Cargo.toml|/libwow_dll/rs/libwow_demo|_libwow_demo_app' \
        'build.sh|src/main/java|/wc_testing_java|_wc_testing_app' \
        'build.sh|src/main/java|/libwow_dll/java|_libwow_demo_app'
}

custom_completion_launcher _wc_testing_launch dotnet go cargo build.sh
# libwow_demo: go and rust; the go build of wc_testing is called wc_testing
custom_completion_register _wc_testing_app wc_testing wc_testing_go wc_testing_rs
custom_completion_register _libwow_demo_app libwow_demo
custom_completion_register _wow_data_reader_exe WowDataReader
custom_completion_script _wc_testing_app wc_testing_py/main.py
custom_completion_script _libwow_demo_app libwow_dll/py/main.py
