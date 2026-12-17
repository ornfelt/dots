# The ports of vmangos: vmangos_cs ({code_root_dir}/dev/cs), one exe whose first arg picks the server,
# and vmangos-rs ({code_root_dir}/dev/rs), a cargo workspace with the extractors. Their programs take
# the C++'s args:
#
#   dotnet run -c Release -- <Tab>                     mangosd or realmd
#   bin/Release/net9.0/vmangos_cs realmd -c <Tab>
#   cargo run --release -p mangosd --no-default-features --features <Tab>   client_build_1_8_4, ...
#   cargo run --release -p move_map_generator -- --<Tab>
#   ./target/release/MapExtractor -i <Tab>
#
# The exes complete only inside the two projects and the C++ tree they come from (dev/cpp/core, the
# same args): the other cores have a mangosd and a realmd too.
# -s takes run / stop here, run / install / uninstall on Windows. copy_runtime_data.py is in
# copy_runtime_data.zsh.

# path under code_root_dir -> the markers of its root
typeset -gA _vmangos_projects=(
    dev/cs/vmangos_cs 'vmangos_cs.csproj'
    dev/rs/vmangos-rs 'crates/scripts/Cargo.toml contrib/extractor/Cargo.toml'
    dev/cpp/core 'src/shared/ArgparserForServer.cpp contrib/vmap_extractor/vmapextract/vmapexport.cpp'
)

# _vmangos_server <its name>
_vmangos_server() {
    _arguments \
        '(- *)'{-h,--help}'[print the usage]' \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '(-c --config)'{-c,--config}"[the configuration file (default $1.conf)]:conf:_files -g '*.conf*'" \
        '-s[the daemon command]:command:((run\:"run as a daemon" stop\:"stop the daemon"))'
}
_vmangos_mangosd() { _vmangos_server mangosd }
_vmangos_realmd() { _vmangos_server realmd }

_vmangos_map_extractor() {
    _arguments \
        '-i[the client dir (default the cwd)]:client dir:_files -/' \
        '-o[the output dir (default the cwd)]:output dir:_files -/' \
        '-e[what to extract, a sum of 1 maps, 2 dbc, 4 cameras]:what:((7\:"all (the default)" 1\:"maps" 2\:"dbc" 4\:"cameras" 3\:"maps and dbc" 5\:"maps and cameras" 6\:"dbc and cameras"))' \
        '-f[store heights as integers]:ints:((1\:"smaller maps, some accuracy lost (the default)" 0\:"floats"))' \
        '-h[limit the minimum height]:limit:((1\:"smaller maps (the default)" 0\:"no limit"))' \
        '--silent[no questions and no closing message]'
}

_vmangos_vmap_extractor() {
    _arguments \
        '(-l)-s[small size, ~500MB less vmap data (the default)]' \
        '(-s)-l[large size, ~500MB more vmap data]' \
        '-d[the client Data dir]:Data dir:_files -/' \
        '--silent[no questions and no closing message]' \
        '(- *)-?[print the usage]'
}

_vmangos_vmap_assembler() {
    _arguments \
        '--silent[no questions and no closing message]' \
        '1:raw data dir (VMapExtractor'\''s Buildings):_files -/' \
        '2:vmap dest dir:_files -/'
}

_vmangos_move_map_generator() {
    _arguments \
        '1:map id (default every map): _wow_maps classic' \
        '--tile[build only this tile of the map given, x,y from 0,0 to 63,63]:x,y:' \
        '--threads[the number of tiles built at once (default every core)]:threads:(1 2 4 8 16)' \
        '--skipLiquid[leave the liquids out]' \
        '--skipContinents[skip the maps 0 and 1]' \
        '--skipJunkMaps[skip the unused and test maps]' \
        '--skipBattlegrounds[skip the battlegrounds]' \
        '--debug[write debug files for RecastDemo into meshes]' \
        '--quick[keep the positions under the map, much faster]' \
        '--silent[no questions and no closing message]' \
        '--onlyGO[build the transport models only]' \
        '--offMeshInput[the off mesh connections file]:file:_files' \
        '--configInputPath[the json configuration file]:file:_files -g "*.json"' \
        '(- *)'{-\?,-h}'[print the usage]'
}

# exe=its function; the packages of the tools have names of their own
typeset -ga _vmangos_servers=(mangosd=_vmangos_mangosd realmd=_vmangos_realmd)
typeset -ga _vmangos_tools=(
    map_extractor:MapExtractor=_vmangos_map_extractor
    vmap_extractor:VMapExtractor=_vmangos_vmap_extractor
    vmap_assembler:VMapAssembler=_vmangos_vmap_assembler
    move_map_generator:MoveMapGenerator=_vmangos_move_map_generator
)
custom_completion_project_exes _vmangos_projects $_vmangos_servers ${_vmangos_tools#*:}

_vmangos_cs() {
    _runner_first_word _vmangos_mangosd \
        'mangosd=_vmangos_mangosd:the world server (the default)' 'realmd=_vmangos_realmd:the login server'
}
custom_completion_register _vmangos_cs vmangos_cs vmangos_cs.exe

_vmangos_launch() {
    local REPLY
    custom_completion_project _vmangos_projects || return 1
    case ${words[1]:t}:$custom_completion_found in
        dotnet:dev/cs/*) _runner_dotnet $REPLY _vmangos_cs ;;
        cargo:dev/rs/*) _runner_cargo_workspace $REPLY mangosd $_vmangos_servers $_vmangos_tools ;;
        *) return 1 ;;
    esac
}
custom_completion_launcher _vmangos_launch dotnet cargo
