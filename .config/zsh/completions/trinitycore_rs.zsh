# trinitycore-rs ({code_root_dir}/dev/rs/trinitycore-rs), the Rust port of TrinityCore 3.3.5 with
# NPCBots: a cargo workspace. Its servers and tools have common names (the C++ builds and the other
# ports have an authserver too), so they complete only inside its tree (the typed exe or the cwd):
#
#   ./target/release/authserver -c <Tab>
#   ./target/release/mapextractor -e <Tab>
#   ./target/release/vmap4assembler <Tab>
#   ./target/release/mmaps_generator --skipLiquid <Tab>      true, false
#   cargo run --release -p <Tab>              the workspace's packages
#   cargo build -p authserver --features <Tab>   the features of the package on the line (else worldserver's)
#   cargo run -p authserver -- --<Tab>
#   cargo run -p map_extractor -- -<Tab>
#   cargo run-nobots -- --<Tab>               worldserver without NPCBots (.cargo/config.toml)
#
# -s / --service exists on Windows only, so it is in trinitycore_rs.ps1 and not here. The server
# args are in _trinitycore.zsh.
#
# The C++ tree it comes from ({code_root_dir}/dev/cpp/TrinityCore-3.3.5-with-NPCBots) has the same
# exes with the same args, the servers and the tools:
#
#   build/bin/worldserver --<Tab>
#   vmap4extractor -<Tab>
#   mmaps_generator --skipLiquid <Tab>      true, false
#   mapextractor -e <Tab>

typeset -gA _trinitycore_projects=(
    dev/rs/trinitycore-rs 'crates/authserver/Cargo.toml crates/shared/src/realm/client_build_info.rs'
)
typeset -gA _trinitycore_cpp_projects=(
    dev/cpp/TrinityCore-3.3.5-with-NPCBots 'src/server/worldserver/Main.cpp src/tools/mmaps_generator/PathGenerator.cpp'
)

_trinitycore_map_extractor() {
    _arguments \
        '-i[the client dir (default the cwd)]:client dir:_files -/' \
        '-o[the output dir (default the cwd)]:output dir:_files -/' \
        '-e[what to extract, a sum of 1 maps, 2 dbc, 4 cameras]:what:((7\:"all (the default)" 1\:"maps" 2\:"dbc" 4\:"cameras" 3\:"maps and dbc" 5\:"maps and cameras" 6\:"dbc and cameras"))' \
        '-f[store heights as integers]:ints:((1\:"smaller maps, some accuracy lost (the default)" 0\:"floats"))' \
        '(- *)-h[print the usage]'
}

_trinitycore_vmap4_extractor() {
    _arguments \
        '(-l)-s[small size, ~500MB less vmap data (the default)]' \
        '(-s)-l[large size, ~500MB more vmap data]' \
        '-d[the client Data dir]:Data dir:_files -/' \
        '(- *)-?[print the usage]'
}

_trinitycore_vmap4_assembler() {
    _arguments \
        '1:raw data dir (default Buildings, vmap4extractor'\''s output):_files -/' \
        '2:vmap dest dir (default vmaps):_files -/'
}

# every true / false option takes the word
_trinitycore_mmaps_generator() {
    local bool='((true false))'
    _arguments \
        '1:map id (default every map): _wow_maps wotlk' \
        '--maxAngle[the steepest walkable slope, 0 to 90 degrees]:degrees:(45 50 55 60 70)' \
        '--maxAngleNotSteep[the steepest slope that is not steep, 0 to 90 degrees]:degrees:(45 50 55 60)' \
        '--threads[the number of tiles built at once]:threads:(1 2 4 8 16)' \
        '--file[build the tiles of this file]:file:_files' \
        '--tile[build only this tile of the map given, x,y from 0,0 to 63,63]:x,y:' \
        "--skipLiquid[leave the liquids out]:skip:$bool" \
        "--skipContinents[skip the maps 0, 1, 530 and 571]:skip:$bool" \
        "--skipJunkMaps[skip the unused and test maps (default true)]:skip:$bool" \
        "--skipBattlegrounds[skip the battlegrounds]:skip:$bool" \
        "--debugOutput[write debug files for RecastDemo into meshes]:debug:$bool" \
        "--bigBaseUnit[a bigger base unit, for a smaller mesh]:big:$bool" \
        '--silent[no questions and no closing message]' \
        '--offMeshInput[the off mesh connections file]:file:_files' \
        '--allowDebug[run a Debug build anyway (hours)]' \
        '(- *)'{--help,-\?}'[print the readme]'
}

# <exe>=<its function>, in both trees
typeset -ga _trinitycore_exes=(
    worldserver=_trinitycore_worldserver
    authserver=_trinitycore_server
    mapextractor=_trinitycore_map_extractor
    vmap4extractor=_trinitycore_vmap4_extractor
    vmap4assembler=_trinitycore_vmap4_assembler
    mmaps_generator=_trinitycore_mmaps_generator
)

custom_completion_project_exes _trinitycore_projects $_trinitycore_exes
custom_completion_project_exes _trinitycore_cpp_projects $_trinitycore_exes

# worldserver is what cargo runs without -p
_trinitycore_rs_launch() {
    local REPLY
    custom_completion_project _trinitycore_projects || return 1
    _runner_cargo_workspace $REPLY worldserver \
        worldserver=_trinitycore_worldserver authserver=_trinitycore_server \
        map_extractor:mapextractor=_trinitycore_map_extractor \
        vmap4_extractor:vmap4extractor=_trinitycore_vmap4_extractor \
        vmap4_assembler:vmap4assembler=_trinitycore_vmap4_assembler \
        mmaps_generator=_trinitycore_mmaps_generator
}

custom_completion_launcher _trinitycore_rs_launch cargo
