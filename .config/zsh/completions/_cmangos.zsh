# The programs of the CMaNGOS ports (mangos-classic-cs, mangos-classic-rs, mangos-classic-go,
# mangos-tbc-cs, mangos-tbc-rs; their files register the launchers): the servers and the contrib tools take the
# same args in all of them, the C++'s. The C++ servers and the ports of other cores have exes of the
# same names with other args, so an exe completes only inside one of the projects below (or with a
# path into it on the line).
#
#   _cmangos_apps        <exe or package>=<its function>
#   _cmangos_projects    the table for custom_completion_project (_lib.zsh)
#
# --s takes run / stop here, run / install / uninstall on Windows. The C++ trees themselves
# (dev/cpp/mangos-classic, mangos-tbc) are in the table too; their contrib scripts are in
# cmangos_cpp.zsh.

# path under code_root_dir -> the markers of its root
typeset -gA _cmangos_projects=(
    dev/cs/mangos-classic-cs 'mangos-classic-cs.slnx src/Mangosd/mangosd.csproj'
    dev/cs/mangos-tbc-cs 'mangos-tbc-cs.csproj Mangosd/Main.cs'
    dev/rs/mangos-classic-rs 'contrib/mmap/Cargo.toml crates/mangosd/src/mangos_soap.rs'
    dev/rs/mangos-tbc-rs 'contrib/mmap/Cargo.toml crates/mangosd/src/ma_ngo_ssoap.rs'
    dev/go/mangos-classic-go 'cmd/MoveMapGen/main.go internal/buildopt/refused.go'
    dev/cpp/mangos-classic 'contrib/extractor_scripts/ExtractResources.sh src/mangosd/Main.cpp'
    dev/cpp/mangos-tbc 'contrib/extractor_scripts/ExtractResources.sh src/mangosd/Main.cpp'
)

_cmangos_mangosd() {
    _arguments \
        '(-a --ahbot)'{-a+,--ahbot=}'[the ahbot configuration file]:conf:_files -g "*.conf*"' \
        '(-c --config)'{-c+,--config=}'[the configuration file (default mangosd.conf)]:conf:_files -g "*.conf*"' \
        '(-p --aiplayerbot)'{-p+,--aiplayerbot=}'[the aiplayerbot configuration file (BUILD_PLAYERBOTS=ON)]:conf:_files -g "*.conf*"' \
        '(- *)'{-h,--help}'[print the usage]' \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '--s=[the daemon command]:command:((run\:"run as a daemon" stop\:"stop the daemon"))'
}

_cmangos_realmd() {
    _arguments \
        '(-c --config)'{-c+,--config=}'[the configuration file (default realmd.conf)]:conf:_files -g "*.conf*"' \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '--s=[the daemon command]:command:((run\:"run as a daemon" stop\:"stop the daemon"))'
}

_cmangos_ad() {
    _arguments \
        '-i[the client dir (default the cwd)]:client dir:_files -/' \
        '-o[the output dir (default the cwd)]:output dir:_files -/' \
        '-e[what to extract, a sum of 1 maps, 2 dbc, 4 cameras]:what:((7\:"all (the default)" 1\:"maps" 2\:"dbc" 4\:"cameras" 3\:"maps and dbc" 5\:"maps and cameras" 6\:"dbc and cameras"))' \
        '-f[store heights as integers]:ints:((1\:"smaller maps, some accuracy lost (the default)" 0\:"floats"))'
}

_cmangos_vmap_extractor() {
    _arguments \
        '(-l)-s[small size, ~500MB less vmap data (the default)]' \
        '(-s)-l[large size, ~500MB more vmap data]' \
        '-d[the client Data dir]:Data dir:_files -/' \
        '-o[the output dir, Buildings is made in it (default the cwd)]:output dir:_files -/' \
        '(- *)-?[print the usage]'
}

_cmangos_vmap_assembler() {
    _arguments \
        '1:raw data dir (vmap_extractor'\''s Buildings):_files -/' \
        '2:vmap dest dir:_files -/'
}

# The maps of the client (several may be given): the TBC ones only in a TBC project
_cmangos_maps() {
    local REPLY expansion=classic
    custom_completion_project _cmangos_projects && [[ $custom_completion_found == *-tbc* ]] && expansion=tbc
    _wow_maps $expansion
}

_cmangos_movemapgen() {
    _arguments \
        '*:map id (default every map):_cmangos_maps' \
        '--tile[build only this tile of the one map given, x,y from 0,0 to 63,63]:x,y:' \
        '--skipLiquid[leave the liquids out]' \
        '--skipContinents[skip the maps 0 and 1]' \
        '--skipJunkMaps[skip the unused and test maps]' \
        '--skipBattlegrounds[skip the battlegrounds]' \
        '--debug[write debug files for RecastDemo into meshes]' \
        '--silent[no questions and no closing message]' \
        '--offMeshInput[the off mesh connections file (default offmesh.txt)]:file:_files' \
        '--configInputPath[the json configuration file (default config.json)]:file:_files -g "*.json"' \
        '--buildGameObjects[build the transport models too]' \
        '--threads[the number of tiles built at once (default every core)]:threads:(1 2 4 8 16)' \
        '--workdir[the dir of maps, vmaps and mmaps (default the cwd)]:dir:_files -/' \
        '(- *)'{-\?,-h}'[print the usage]'
}

typeset -ga _cmangos_apps=(
    mangosd=_cmangos_mangosd
    realmd=_cmangos_realmd
    ad=_cmangos_ad
    vmap_extractor=_cmangos_vmap_extractor
    vmap_assembler=_cmangos_vmap_assembler
    MoveMapGen=_cmangos_movemapgen
)
custom_completion_project_exes _cmangos_projects $_cmangos_apps

