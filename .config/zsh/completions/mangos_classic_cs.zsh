# mangos-classic-cs ({code_root_dir}/dev/cs/mangos-classic-cs), the C# port of CMaNGOS Classic: its
# servers and contrib tools, each as its exe and through dotnet run:
#
#   mangosd / realmd   ./artifacts/bin/mangosd/release/mangosd -c <Tab>
#                      dotnet run -c Release --project src/Mangosd -- --<Tab>
#   ad                 ./artifacts/bin/ad/release/ad -i <Tab>
#   vmap_extractor     ./artifacts/bin/vmap_extractor/release/vmap_extractor -d <Tab>
#   vmap_assembler     ./artifacts/bin/vmap_assembler/release/vmap_assembler <Tab>
#   MoveMapGen         ./artifacts/bin/MoveMapGen/release/MoveMapGen --workdir <Tab>
#   dotnet build       dotnet build mangos-classic-cs.slnx -p:BUILD_PLAYERBOTS<Tab>
#
# The C++ servers and their other ports have exes of the same names with other args, so all of it
# completes only inside this project (or with a path into it on the line). The -p: switches and the
# projects are read from the tree. --s takes run / stop here, run / install / uninstall on Windows.

typeset -g _mangos_classic_cs_project=dev/cs/mangos-classic-cs
typeset -ga _mangos_classic_cs_markers=(mangos-classic-cs.slnx src/Mangosd/mangosd.csproj)

# --- the apps ------------------------------------------------------------------------------------

_mangos_classic_cs_mangosd() {
    _arguments \
        '(-a --ahbot)'{-a+,--ahbot=}'[the ahbot configuration file]:conf:_files -g "*.conf*"' \
        '(-c --config)'{-c+,--config=}'[the configuration file (default mangosd.conf)]:conf:_files -g "*.conf*"' \
        '(-p --aiplayerbot)'{-p+,--aiplayerbot=}'[the aiplayerbot configuration file (BUILD_PLAYERBOTS=ON)]:conf:_files -g "*.conf*"' \
        '(- *)'{-h,--help}'[print the usage]' \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '--s=[the daemon command]:command:((run\:"run as a daemon" stop\:"stop the daemon"))'
}

_mangos_classic_cs_realmd() {
    _arguments \
        '(-c --config)'{-c+,--config=}'[the configuration file (default realmd.conf)]:conf:_files -g "*.conf*"' \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '--s=[the daemon command]:command:((run\:"run as a daemon" stop\:"stop the daemon"))'
}

_mangos_classic_cs_ad() {
    _arguments \
        '-i[the client dir (default the cwd)]:client dir:_files -/' \
        '-o[the output dir (default the cwd)]:output dir:_files -/' \
        '-e[what to extract, a sum of 1 maps, 2 dbc, 4 cameras]:what:((7\:"all (the default)" 1\:"maps" 2\:"dbc" 4\:"cameras" 3\:"maps and dbc" 5\:"maps and cameras" 6\:"dbc and cameras"))' \
        '-f[store heights as integers]:ints:((1\:"smaller maps, some accuracy lost (the default)" 0\:"floats"))'
}

_mangos_classic_cs_vmap_extractor() {
    _arguments \
        '(-l)-s[small size, ~500MB less vmap data (the default)]' \
        '(-s)-l[large size, ~500MB more vmap data]' \
        '-d[the client Data dir]:Data dir:_files -/' \
        '-o[the output dir, Buildings is made in it (default the cwd)]:output dir:_files -/' \
        '(- *)-?[print the usage]'
}

_mangos_classic_cs_vmap_assembler() {
    _arguments \
        '1:raw data dir (vmap_extractor'\''s Buildings):_files -/' \
        '2:vmap dest dir:_files -/'
}

# The maps of a 1.12 client worth a Tab (several may be given)
_mangos_classic_cs_maps() {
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
    _describe -t maps 'map id' values
}

_mangos_classic_cs_movemapgen() {
    _arguments \
        '*:map id (default every map):_mangos_classic_cs_maps' \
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

# exe / project name -> its function
typeset -gA _mangos_classic_cs_apps=(
    mangosd _mangos_classic_cs_mangosd
    realmd _mangos_classic_cs_realmd
    ad _mangos_classic_cs_ad
    vmap_extractor _mangos_classic_cs_vmap_extractor
    vmap_assembler _mangos_classic_cs_vmap_assembler
    MoveMapGen _mangos_classic_cs_movemapgen
)

# An exe: its own function inside the project, the plain completion elsewhere
_mangos_classic_cs_exe() {
    local REPLY name=${${words[1]:t}%.exe}
    custom_completion_root -m $_mangos_classic_cs_project $_mangos_classic_cs_markers || { _default "$@"; return }
    ${_mangos_classic_cs_apps[$name]}
}

() {
    local name
    for name in ${(k)_mangos_classic_cs_apps}; do
        custom_completion_register _mangos_classic_cs_exe $name $name.exe
    done
}

# --- dotnet --------------------------------------------------------------------------------------

# -p:'s switches: the <NAME Condition="'$(NAME)' == ''">default</NAME> lines of
# src/Directory.Build.props, ON / OFF as in the CMake (read once per shell)
_mangos_classic_cs_switches() {
    local props=$_mangos_classic_cs_root/src/Directory.Build.props line
    local key="mangos-classic-cs-switches:$props"
    local pattern="<([A-Za-z_]+) Condition=\"'[^']*' == ''\">(ON|OFF)</"
    local -a values=()
    if [[ -z ${_custom_completion_cache[$key]} && -f $props ]]; then
        for line in "${(@f)$(<$props)}"; do
            [[ $line =~ $pattern ]] || continue
            values+=("$match[1]=ON:default $match[2]" "$match[1]=OFF:default $match[2]")
        done
        _custom_completion_cache[$key]=${(F)values}
    fi
    values=(${(f)_custom_completion_cache[$key]})
    _describe -t properties 'build switch' values
}

# The project dirs, from the cwd when they are below it; $1: run offers only the ones with an exe (the
# specs' space before the function: _arguments then adds no args of its own before $1)
_mangos_classic_cs_projects() {
    local file dir
    local -a values=()
    for file in $_mangos_classic_cs_root/(src|contrib)/*/*.csproj(N); do
        dir=${${file:h}#$PWD/}
        if (( ${+_mangos_classic_cs_apps[${file:t:r}]} )); then
            values+=("${dir//:/\\:}:${file:t:r}")
        elif [[ $1 != run ]]; then
            values+=("${dir//:/\\:}:${file:t:r} (library)")
        fi
    done
    if [[ $1 != run ]]; then
        file=$_mangos_classic_cs_root/mangos-classic-cs.slnx
        values+=("${${file#$PWD/}//:/\\:}:every project")
    fi
    _describe -t projects 'project' values
}

# REPLY = the app dotnet run starts: the --project on the line's (a dir or a .csproj), else the cwd's
_mangos_classic_cs_run_app() {
    local project=$PWD
    local -i i
    for (( i = 3; i < $1; i++ )); do
        case $words[i] in
            --project) project=${words[i+1]/#\~/$HOME} ;;
            --project=*) project=${${words[i]#--project=}/#\~/$HOME} ;;
        esac
    done
    local -a files=($project)
    [[ $project == *.csproj ]] || files=($project/*.csproj(N))
    REPLY=${_mangos_classic_cs_apps[${files[1]:t:r}]}
    [[ -n $REPLY ]]
}

_mangos_classic_cs_launch() {
    local REPLY verb=$words[2]
    [[ $verb == (run|build) ]] && (( CURRENT > 2 )) || return 1
    custom_completion_root -m $_mangos_classic_cs_project $_mangos_classic_cs_markers || return 1
    local _mangos_classic_cs_root=$REPLY
    local -i split=${words[(i)--]}
    if [[ $verb == run ]] && (( split < CURRENT )); then
        _mangos_classic_cs_run_app $split || return 1
        _runner_app $REPLY $_mangos_classic_cs_root $split
        return 0
    fi
    shift words
    (( CURRENT-- ))
    local -a specs=(
        '(-c --configuration)'{-c,--configuration}'[the build configuration]:configuration:(Debug Release)'
        '*-p\:-[a build switch, -p Name=ON / OFF]:switch:_mangos_classic_cs_switches'
        '--no-restore[no restore before building]'
        '(-v --verbosity)'{-v,--verbosity}'[the MSBuild verbosity]:verbosity:(q m n d diag)'
    )
    if [[ $verb == run ]]; then
        specs+=(
            '--project=[the project to run (default the cwd one)]:project: _mangos_classic_cs_projects run'
            '--no-build[no build before running]'
        )
    else
        specs+=('1:project: _mangos_classic_cs_projects build')
    fi
    _arguments -S $specs
    [[ $verb == run ]] && _runner_separator
    return 0
}

custom_completion_launcher _mangos_classic_cs_launch dotnet
