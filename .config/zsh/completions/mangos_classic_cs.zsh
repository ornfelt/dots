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
# The exes' args are in _cmangos.zsh, shared with the other CMaNGOS ports. All of it completes only
# inside this project (or with a path into it on the line). The -p: switches and the projects are
# read from the tree.

typeset -g _mangos_classic_cs_project=dev/cs/mangos-classic-cs
typeset -ga _mangos_classic_cs_markers=(mangos-classic-cs.slnx src/Mangosd/mangosd.csproj)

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
        if (( ${+_cmangos_apps[${file:t:r}]} )); then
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
    REPLY=${_cmangos_apps[${files[1]:t:r}]}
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
