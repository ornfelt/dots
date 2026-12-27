# trinitycore-cs ({code_root_dir}/dev/cs/trinitycore-cs), the C# port of TrinityCore 3.3.5 with
# NPCBots: its servers and tools as their exes and through dotnet run / build:
#
#   ./artifacts/bin/authserver/release/authserver -c <Tab>
#   ./artifacts/bin/worldserver/release/worldserver --<Tab>
#   ./artifacts/bin/vmap4assembler/release/vmap4assembler <Tab>   <raw data dir> <vmap dest dir>
#   ./artifacts/bin/mapextractor/release/mapextractor -e <Tab>
#   dotnet run -c Release --project src/Authserver -- --<Tab>
#   dotnet run -c Release --project src/Worldserver -- --<Tab>
#   dotnet run -c Release --project src/Tools/Vmap4Assembler -- <Tab>
#   dotnet run -c Release --project src/Tools/MapExtractor -- -<Tab>
#   dotnet run -c Release --project src/Tools/Vmap4Extractor -- -d <Tab>
#   ./artifacts/bin/mmaps_generator/release/mmaps_generator --skipLiquid <Tab>
#   dotnet run -c Release --project src/Tools/MmapsGenerator -- <Tab>        the map ids
#   dotnet build trinitycore-cs.slnx -p:ENABLE_NPCBOTS<Tab>     the build switches (CMake options)
#   dotnet build <Tab>                                         the projects and the solution
#
# The C++ builds and the other ports have an authserver and a worldserver too, so all of it
# completes only inside this tree. The server args are in _trinitycore.zsh (-s / --service is
# Windows only, so it is in trinitycore_cs.ps1 and not here); worldserver takes the same ones as
# authserver (run 107 of the port, its Main.cpp), with worldserver.conf / worldserver.conf.d as the
# defaults. vmap4assembler (the tools, group 19 of the port) takes two optional dirs, the raw data
# from vmap4extractor (default Buildings) and the output (default vmaps), as its C++
# VMapAssembler.cpp does. mapextractor takes the -i / -o / -e / -f / -h of its C++ System.cpp
# (HandleArgs, a value in the next word), as the trinitycore-rs one does. vmap4extractor takes the
# -s / -l / -d / -? of its C++ vmapexport.cpp (processArgv): each a whole word, -d's dir in the
# next one. mmaps_generator takes the --options of its C++ PathGenerator.cpp (handleArgs, a value
# in the next word) and a map id, as the trinitycore-rs one does.

typeset -gA _trinitycore_cs_projects=(
    dev/cs/trinitycore-cs 'trinitycore-cs.slnx src/Authserver/authserver.csproj'
)

# vmap4assembler [<raw data dir> [<vmap dest dir>]]
_trinitycore_cs_vmap4assembler() {
    _arguments \
        '1:raw data dir (default Buildings):_files -/' \
        '2:vmap dest dir (default vmaps):_files -/'
}

# mapextractor -i <client dir> -o <output dir> -e <what> -f <ints> -h
_trinitycore_cs_mapextractor() {
    _arguments \
        '-i[the client dir (default the cwd)]:client dir:_files -/' \
        '-o[the output dir (default the cwd)]:output dir:_files -/' \
        '-e[what to extract, a sum of 1 maps, 2 dbc, 4 cameras]:what:((7\:"all (the default)" 1\:"maps" 2\:"dbc" 4\:"cameras" 3\:"maps and dbc" 5\:"maps and cameras" 6\:"dbc and cameras"))' \
        '-f[store heights as integers]:ints:((1\:"smaller maps, some accuracy lost (the default)" 0\:"floats"))' \
        '(- *)-h[print the usage]'
}

# vmap4extractor -s -l -d <client dir> -?
_trinitycore_cs_vmap4extractor() {
    _arguments \
        '-s[small size, ~500MB less vmap data (the default)]' \
        '-l[large size, ~500MB more vmap data (might contain more details)]' \
        '-d[the client dir (the vector data source)]:client dir:_files -/' \
        '(- *)-\?[print the usage]'
}

# mmaps_generator [<map id>] --<option> <value> ... (every true / false option takes the word)
_trinitycore_cs_mmaps_generator() {
    local bool='((true false))'
    _arguments \
        '1:map id (default every map): _wow_maps wotlk' \
        '--maxAngle[the steepest walkable slope, 0 to 90 degrees]:degrees:(45 50 55 60 70)' \
        '--maxAngleNotSteep[the steepest slope that is not steep, 0 to 90 degrees]:degrees:(45 50 55 60)' \
        '--threads[the number of tiles built at once]:threads:(1 2 4 8 16)' \
        '--file[build the tile of this mesh file]:file:_files' \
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

custom_completion_project_exes _trinitycore_cs_projects authserver=_trinitycore_server worldserver=_trinitycore_worldserver vmap4assembler=_trinitycore_cs_vmap4assembler mapextractor=_trinitycore_cs_mapextractor vmap4extractor=_trinitycore_cs_vmap4extractor mmaps_generator=_trinitycore_cs_mmaps_generator

_trinitycore_cs_launch() {
    local REPLY
    custom_completion_project _trinitycore_cs_projects || return 1
    _runner_dotnet_solution $REPLY trinitycore-cs.slnx src/Directory.Build.props authserver=_trinitycore_server worldserver=_trinitycore_worldserver vmap4assembler=_trinitycore_cs_vmap4assembler mapextractor=_trinitycore_cs_mapextractor vmap4extractor=_trinitycore_cs_vmap4extractor mmaps_generator=_trinitycore_cs_mmaps_generator
}

custom_completion_launcher _trinitycore_cs_launch dotnet
