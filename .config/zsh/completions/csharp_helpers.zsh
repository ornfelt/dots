# The GUI helpers in {code_root_dir}/dev/cs/my_csharp, through their scripts: cmake_helper.sh
# (.cmake_helper), db_helper.sh (.db_helper), script_helper.sh (.script_helper).
#
#   cmake_helper.sh --pattern <Tab> the projects in cmake_patterns.json
#   script_helper.sh --script <Tab> the scripts it knows

_cmake_helper_patterns_read() {
    reply=(${(M)${(f)"$(<$1)"}:#*\"context_name\":*})
    reply=(${(u)${${reply#*: \"}%%\"*}})
    reply=(${reply:#*.})    # the _schema's own text
}

_cmake_helper_patterns() {
    local -a reply
    local file=$my_notes_path/scripts/cmake_patterns.json
    [[ -r $file ]] || return 1
    custom_completion_cached "cmake patterns" $file -- _cmake_helper_patterns_read $file
    _wanted patterns expl 'pattern' compadd -- $reply
}

# the option() lines of the project's cmake files
_cmake_helper_flags_read() {
    local file
    local -a flags
    reply=()
    for file in "$@"; do
        flags=(${(M)${(f)"$(<$file)"}:#[[:space:]]#(#i)option[[:space:]]#\([[:space:]]#[A-Za-z]*})
        flags=(${${flags#*\(}##[[:space:]]#})
        reply+=(${flags%%[[:space:]\)]*})
    done
    reply=(${(u)reply})
}

_cmake_helper_flags() {
    local -a reply
    local -a files=(CMakeLists.txt(N) (cmake|conf)/**/*.cmake(N) *.cmake(N))
    (( $#files )) || { _message 'cmake option'; return 1 }
    custom_completion_cached "cmake flags $PWD" $files -- _cmake_helper_flags_read $files
    if compset -P 1 '*='; then
        _wanted values expl 'value' compadd -- ON OFF
    elif [[ ${words[CURRENT-1]} == *-set || $IPREFIX == *-set= ]]; then
        _wanted flags expl 'cmake option' compadd -S = -- $reply
    else
        _wanted flags expl 'cmake option' compadd -- $reply
    fi
}

_cmake_helper_gui() {
    _arguments \
        '(-g --gui)'{-g,--gui}'[the ImGui window (the default)]' \
        '(-t --tui)'{-t,--tui}'[the terminal UI]' \
        '(-a --avalonia)'{-a,--avalonia}'[the Avalonia window]' \
        '(-l --list)'{-l,--list}'[list the patterns]' \
        '--list-options[list the cmake options of the project]' \
        '(-p --print)'{-p,--print}'[print the commands]' \
        '(-c --copy)'{-c,--copy}'[copy the commands]' \
        '--run[run the commands]' \
        '--debug-cmd[print the command line of this run]' \
        '(-d --dir 1)'{-d,--dir=}'[the project dir, as the positional]:dir:_files -/' \
        '--patterns=[another patterns file]:file:_files -g "*.json"' \
        '--pattern=[this pattern, not the matching one]:pattern:_cmake_helper_patterns' \
        '(-r --release --rd --dbg --minsizerel)--build-type=[the build type]:type:(Debug Release RelWithDebInfo MinSizeRel)' \
        '(--build-type --rd --dbg --minsizerel)'{-r,--release}'[Release]' \
        '(--build-type -r --release --dbg --minsizerel)--rd[RelWithDebInfo (rwdi)]' \
        '(--build-type -r --release --rd --minsizerel)--dbg[Debug]' \
        '(--build-type -r --release --rd --dbg)--minsizerel[MinSizeRel]' \
        '--build-dir=[the build dir]:dir:_files -/' \
        '--generator=[the cmake generator]:generator:(Ninja "Unix Makefiles" "Ninja Multi-Config")' \
        '--arch=[the platform]:arch:(x64 Win32 ARM64)' \
        '--extra-args=[extra cmake args]:args:' \
        '(-j --jobs)'{-j,--jobs=}'[parallel jobs]:jobs:(1 2 4 8 16)' \
        '--variant=[a variant of the pattern]:variant:' \
        '--fresh[a fresh configure]' \
        '--vcpkg[the vcpkg toolchain]' \
        '--no-sync-build-type[do not sync the build type]' \
        '--alternatives[show the other variants]' \
        '--build[the build command too]' \
        '*--set=[set a flag]:FLAG=VALUE:_cmake_helper_flags' \
        '*--on=[turn a flag on]:flag:_cmake_helper_flags' \
        '*--off=[turn a flag off]:flag:_cmake_helper_flags' \
        '*--enable=[use a flag]:flag:_cmake_helper_flags' \
        '*--disable=[leave a flag out]:flag:_cmake_helper_flags' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-d --dir)1:project dir:_files -/'
}

_db_helper_envs() {
    _wanted environments expl 'environment' compadd -- local localhost dev test uat stage prod
}

_db_helper() {
    _arguments \
        '--list-envs[list the environments]' \
        '(-l --list)'{-l,--list}'[list the rows]' \
        '(--compare --diff)'{--compare,--diff}'[compare two environments]' \
        '--sync[sync the target with the source]' \
        '--create-db[create a local database]' \
        '(--seed --seed-sqlite)'{--seed,--seed-sqlite}'[fill a local test database]' \
        '--retarget[point routes at another environment]:PathRoot:(all)' \
        '--gui[the UI]:ui:(imgui avalonia tui)' \
        '(--avalonia --tui)--imgui[the ImGui window]' \
        '(--imgui --tui)--avalonia[the Avalonia window]' \
        '(--imgui --avalonia)--tui[the terminal UI]' \
        '--db[the database]:database:((sqlserver\:"SQL Server (mssql)" sqlite\:SQLite mysql\:"MySQL (mariadb)"))' \
        '(-s --source)'{-s,--source}'[the source environment]:environment:_db_helper_envs' \
        '(-t --target)'{-t,--target}'[the target environment]:environment:_db_helper_envs' \
        '--to[retarget\: to this environment]:environment:_db_helper_envs' \
        '--from[create-db\: from this environment]:environment:_db_helper_envs' \
        '(-c --config 1)'{-c,--config}'[the config.txt, as the positional]:config:_files -g "*.txt"' \
        '--table[the table]:table:(reverseproxy routes)' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        '--show-cmd[print the command line of this run]' \
        '--force[also when the checks object]' \
        '--no-data[create-db\: the tables only]' \
        '(-v --verbose)'{-v,--verbose}'[more output]' \
        '--all-rows[identical rows too]' \
        '(--case-insensitive)--case-sensitive[compare case sensitively]' \
        '(--case-sensitive)--case-insensitive[ignore case]' \
        '--log-file[the log file]:file:_files' \
        '--max-rows[at most this many rows]:count:(50 200 1000)' \
        '--cmd-shell[the shell of --show-cmd]:shell:(bash powershell)' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-c --config)1:config.txt:_files -g "*.txt"'
}

_script_helper_definitions() {
    REPLY=$code_root_dir/dev/cs/my_csharp/ScriptHelper/Scripts/Definitions
    [[ -d $REPLY ]]
}

_script_helper_scripts_read() {
    local file text
    reply=()
    for file in "$@"; do
        text=$(<$file)
        reply+=("${${${text#*DotCommand*\"}#.}%%\"*}:${${text#*DisplayName*\"}%%\"*}")
    done
}

_script_helper_scripts() {
    local REPLY
    local -a reply
    _script_helper_definitions || return 1
    custom_completion_cached "script helper scripts" $REPLY/*.cs -- _script_helper_scripts_read $REPLY/*.cs
    _describe -t scripts 'script' reply
}

# the Name = "..." args of the definition of script $1
_script_helper_args_read() {
    local file text
    reply=()
    for file in "${@[2,-1]}"; do
        text=$(<$file)
        [[ $text == *DotCommand[[:space:]]#"=> \".$1\""* ]] || continue
        reply=(${(M)${(f)text}:#*Name[[:space:]]#=[[:space:]]#\"*})
        reply=(--${^${${reply#*\"}%%\"*}})
        return
    done
}

_script_helper() {
    local -i at=${words[(I)(--script|-s)]}
    if (( at && at + 1 < CURRENT )); then
        local REPLY script=${words[at+1]#.}
        local -a reply
        _script_helper_definitions || return 1
        custom_completion_cached "script helper args $script" $REPLY/*.cs -- \
            _script_helper_args_read $script $REPLY/*.cs
        if [[ $PREFIX == -* ]]; then
            _wanted arguments expl "arg of $script" compadd -- $reply
            _wanted options expl 'option' compadd -- --print --copy
        else
            _files
        fi
        return
    fi
    _arguments \
        '(- *)'{-s,--script}'[run a script without the window]:script:_script_helper_scripts' \
        '(- *)'{-l,--list}'[list the scripts]' \
        '(- *)'{-t,--tui}'[the terminal UI]' \
        '(- *)--avalonia[the Avalonia window]' \
        '(- *)'{-h,--help}'[print the help]'
}

custom_completion_script _cmake_helper_gui my_scripts/2025/cmake_helper.sh
custom_completion_script _db_helper my_scripts/2025/db_helper.sh
custom_completion_script _script_helper my_scripts/2025/script_helper.sh
