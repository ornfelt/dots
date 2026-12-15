# The cmake helpers: cmake.sh / cmake.py / cmake_old.sh (.cmake, .cmake_py, .cmake_old) configure the
# project in the cwd by cmake_patterns.json, cmake_build.sh / cmake_build.py (.cmake_build) build it.
#
#   cmake.sh <Tab>                  the build types, onlyprint
#   cmake_build.sh rd <Tab>         the targets of the build dir found here

_cmake_helper_types() {
    local -a types=(
        'onlyprint:print the commands, run nothing'
        'r:Release (release, rel)'
        'rd:RelWithDebInfo (rwd, rwdi, relwithdebinfo)'
        'd:Debug, the default (dbg, debug)'
        'help:print the help'
    )
    _describe -V -t types 'build type' types
}

_cmake_helper() {
    _arguments \
        '1:build type:_cmake_helper_types' \
        '2:any second argument:((x\:"with a build type\: print the commands, run nothing"))'
}

custom_completion_script _cmake_helper my_scripts/2025/cmake.sh my_scripts/2025/cmake_py.sh \
    my_scripts/2025/cmake_old.sh scripts/cmake.py

# REPLY = the build dir: -B's, else the first configured one the script would find
_cmake_build_dir() {
    local dir
    local -i at=${words[(I)(-B|--build-dir)]}
    REPLY=
    if (( at && at + 1 < CURRENT )); then
        REPLY=${${(Q)words[at+1]}/#\~/$HOME}
        return 0
    fi
    for dir in . build out/build cmake-build-debug cmake-build-release cmake-build-relwithdebinfo \
        _build builddir bin */(N) ..; do
        [[ -f $dir/CMakeCache.txt ]] || continue
        REPLY=${dir%/}
        return 0
    done
    return 1
}

# CMakeFiles/TargetDirectories.txt (Makefiles and Ninja): a line <dir>/CMakeFiles/<target>.dir each
_cmake_build_targets_read() {
    local line
    reply=()
    for line in "${(@f)$(<$1)}"; do
        line=${${line:t}%.dir}
        [[ $line == (edit_cache|rebuild_cache|list_install_components|install/*|*_autogen*) ]] && continue
        reply+=($line)
    done
    reply=(${(u)reply})
}

_cmake_build_targets() {
    local REPLY
    local -a reply
    _cmake_build_dir || { _message 'target (no configured build dir here)'; return 1 }
    local list=$REPLY/CMakeFiles/TargetDirectories.txt
    [[ -r $list ]] || { _message 'target'; return 1 }
    custom_completion_cached "cmake targets ${list:a}" $list -- _cmake_build_targets_read $list
    _wanted targets expl 'target' compadd -- all clean $reply
}

_cmake_build_configs() {
    local -a configs=(
        'd:Debug (dbg, debug)' 'r:Release (rel, release)'
        'rd:RelWithDebInfo (rwd, rwdi, relwithdebinfo)' 'mr:MinSizeRel (minsizerel)'
    )
    _describe -V -t configs 'config' configs
}

_cmake_build_first() {
    _cmake_build_configs
    _cmake_build_targets
}

_cmake_build() {
    _arguments \
        '(- *)'{-h,--help}'[print the help]' \
        '(-B --build-dir)'{-B+,--build-dir=}'[the build dir (default\: found here)]:build dir:_files -/' \
        '*'{-t+,--target=}'[a target to build, comma separated for several]:target:_cmake_build_targets' \
        '(-c --config --debug -r --release --rwdi --relwithdebinfo)'{-c+,--config=}'[the build config (default\: the latest build'\''s)]:config:(Debug Release RelWithDebInfo MinSizeRel)' \
        '(-c --config -r --release --rwdi --relwithdebinfo)--debug[-c Debug]' \
        '(-c --config --debug --rwdi --relwithdebinfo)'{-r,--release}'[-c Release]' \
        '(-c --config --debug -r --release)'{--rwdi,--relwithdebinfo}'[-c RelWithDebInfo]' \
        '(-j --jobs)'{-j+,--jobs=}'[parallel build jobs (default\: half of the cpus)]:jobs:(1 2 4 8 16)' \
        '(--all-cores --full-cores)--half-cores[default to half of the cpus]' \
        '(--half-cores)'{--all-cores,--full-cores}'[default to every cpu]' \
        '(-j --jobs --serial --no-parallel)--parallel[parallel, the build tool picks the number]' \
        '(-j --jobs --parallel)'{--serial,--no-parallel}'[no parallel building]' \
        '--force-jobs[allow -j above the cpu count]' \
        '--long-args[the long cmake options (--target, not -t)]' \
        '(-n --dry-run --dryrun --only-print)'{-n,--dry-run,--dryrun,--only-print}'[print the command only]' \
        '(-v --verbose)'{-v,--verbose}'[explain every flag of the command]' \
        '(-V --build-verbose)'{-V,--build-verbose}'[verbose build output]' \
        '--clean-first[clean before building]' \
        '(-k --keep-going)'{-k,--keep-going}'[go on after errors]' \
        '(--use-make)--use-cmake[always cmake --build]' \
        '(--use-cmake)--use-make[make, also outside the build dir]' \
        '*--search-dir=[another dir to look for the build dir in]:dir:_files -/' \
        '--search-depth=[how deep to look for the build dir]:depth:(1 2 3 4)' \
        '--no-validate[do not check the target names]' \
        '--list-targets[print the targets and exit]' \
        '--native=[extra args for the native build tool (after --)]:args:' \
        '--no-color[no ANSI colors]' \
        '1:config or target:_cmake_build_first' \
        '*:target:_cmake_build_targets'
}

custom_completion_script _cmake_build my_scripts/2025/cmake_build.sh scripts/building/cmake_build.py
