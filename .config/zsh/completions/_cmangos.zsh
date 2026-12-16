# The programs of the CMaNGOS ports (mangos-classic-cs, mangos-classic-rs, mangos-tbc-cs,
# mangos-tbc-rs; their files register the launchers): the servers and the contrib tools take the
# same args in all of them, the C++'s. The C++ servers and the ports of other cores have exes of the
# same names with other args, so an exe completes only inside one of the projects below (or with a
# path into it on the line).
#
#   _cmangos_apps        exe / package name -> its function
#   _cmangos_project     REPLY = the root of the CMaNGOS port of the line, _cmangos_found = its path
#                        under code_root_dir; returns 1 outside them
#
# --s takes run / stop here, run / install / uninstall on Windows.

# path under code_root_dir -> the markers of its root
typeset -gA _cmangos_projects=(
    dev/cs/mangos-classic-cs 'mangos-classic-cs.slnx src/Mangosd/mangosd.csproj'
    dev/cs/mangos-tbc-cs 'mangos-tbc-cs.csproj Mangosd/Main.cs'
    dev/rs/mangos-classic-rs 'contrib/mmap/Cargo.toml crates/mangosd/src/mangos_soap.rs'
    dev/rs/mangos-tbc-rs 'contrib/mmap/Cargo.toml crates/mangosd/src/ma_ngo_ssoap.rs'
)

typeset -g _cmangos_found

_cmangos_project() {
    for _cmangos_found in ${(k)_cmangos_projects}; do
        custom_completion_root -m $_cmangos_found ${=_cmangos_projects[$_cmangos_found]} && return 0
    done
    _cmangos_found=
    return 1
}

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

# The maps of the client worth a Tab (several may be given): the TBC ones only in a TBC project
_cmangos_maps() {
    local -a values=(
        '0:Eastern Kingdoms' '1:Kalimdor' '30:Alterac Valley' '489:Warsong Gulch' '529:Arathi Basin'
        '33:Shadowfang Keep' '34:The Stockade' '36:The Deadmines' '43:Wailing Caverns'
        '47:Razorfen Kraul' '48:Blackfathom Deeps' '70:Uldaman' '90:Gnomeregan'
        '109:The Sunken Temple' '129:Razorfen Downs' '189:Scarlet Monastery' "209:Zul'Farrak"
        '229:Blackrock Spire' '230:Blackrock Depths' '289:Scholomance' '329:Stratholme'
        '349:Maraudon' '389:Ragefire Chasm' '429:Dire Maul' "249:Onyxia's Lair" "309:Zul'Gurub"
        '409:Molten Core' '469:Blackwing Lair' "509:Ruins of Ahn'Qiraj" "531:Temple of Ahn'Qiraj"
        '533:Naxxramas' '369:Deeprun Tram'
    )
    local -a tbc_values=(
        '530:Outland' '269:The Black Morass' '560:Old Hillsbrad Foothills' '543:Hellfire Ramparts'
        '542:The Blood Furnace' '540:The Shattered Halls' '547:The Slave Pens' '546:The Underbog'
        '545:The Steamvault' '557:Mana-Tombs' '558:Auchenai Crypts' '556:Sethekk Halls'
        '555:Shadow Labyrinth' '554:The Mechanar' '553:The Botanica' '552:The Arcatraz'
        "585:Magisters' Terrace" '532:Karazhan' "565:Gruul's Lair" "544:Magtheridon's Lair"
        '548:Serpentshrine Cavern' '550:Tempest Keep' '534:Hyjal Summit' '564:Black Temple'
        "568:Zul'Aman" '580:Sunwell Plateau' '566:Eye of the Storm' '559:Nagrand Arena'
        "562:Blade's Edge Arena" '572:Ruins of Lordaeron'
    )
    local REPLY
    _cmangos_project && [[ $_cmangos_found == *-tbc-* ]] && values+=($tbc_values)
    _describe -t maps 'map id' values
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

typeset -gA _cmangos_apps=(
    mangosd _cmangos_mangosd
    realmd _cmangos_realmd
    ad _cmangos_ad
    vmap_extractor _cmangos_vmap_extractor
    vmap_assembler _cmangos_vmap_assembler
    MoveMapGen _cmangos_movemapgen
)

# An exe: its own function inside a project, the plain completion elsewhere
_cmangos_exe() {
    local REPLY name=${${words[1]:t}%.exe}
    _cmangos_project || { _default "$@"; return }
    ${_cmangos_apps[$name]}
}

() {
    local name
    for name in ${(k)_cmangos_apps}; do
        custom_completion_register _cmangos_exe $name $name.exe
    done
}
