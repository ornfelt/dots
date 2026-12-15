# The scripts around the build helpers' pattern files in {my_notes_path}/scripts: add_build_project.py
# (build_patterns.ini), add_cmake_pattern.py (cmake_patterns.json), cmake_tests.py (the cmake helpers
# against real projects) and files/arg_tests/cmake_option_tests.py (every option of a client port).
#
#   add_build_project.py --after <Tab>     the sections of build_patterns.ini
#   cmake_tests.py <Tab>                   the projects it knows

_build_pattern_headers_read() {
    reply=(${${(M)${(f)"$(<$1)"}:#\[*\]}//(#m)[\[\]]/})
}

# The sections of --config's file, else of the one in my_notes
_build_pattern_headers() {
    local file=${(Q)opt_args[--config]:-$my_notes_path/scripts/build_patterns.ini}
    local -a reply
    [[ -r $file ]] || return 1
    custom_completion_cached "build headers $file" $file -- _build_pattern_headers_read $file
    _wanted -V headers expl 'section' compadd -- $reply
}

# A source file relative to the root in --env's variable (default code_root_dir)
_build_pattern_file() {
    local name=${(Q)opt_args[--env]:-code_root_dir}
    _files -W "${(P)name}"
}

_add_build_project() {
    _arguments \
        '--config=[another build_patterns.ini]:file:_files -g "*.ini(-.)"' \
        '--header=[the title of the new section]:title:' \
        '--patterns=[keywords of the dir, in order]:comma separated keywords:' \
        '--env=[the variable with the root (default code_root_dir)]:variable:(code_root_dir my_notes_path ps_profile_path)' \
        '(--files)*--file=[a source file, relative to the root]:file:_build_pattern_file' \
        '(--file)--files=[the source files, comma separated]:files:_sequence _build_pattern_file' \
        '(--after)--before=[put it before this section]:section:_build_pattern_headers' \
        '(--before)--after=[put it after this section]:section:_build_pattern_headers' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        $_py_help_spec
}

_add_cmake_pattern() {
    local REPLY
    if _list_option --instructions; then
        _message 'a line of the instructions'
        return
    fi
    _arguments \
        '--context-name=[the name in the messages]:name:' \
        '(--keywords-group)--keywords=[keywords of the dir, in order]:comma separated keywords:' \
        '(--keywords)*--keywords-group=[one of several groups, any may match]:comma separated keywords:' \
        '*--base-flag=[a flag of every variant]:KEY=VALUE:(CMAKE_EXPORT_COMPILE_COMMANDS=ON)' \
        '*--variant=[a variant]:LABEL\:K1=V1,K2=V2:' \
        '--custom-command=[the whole command (@BuildType, {NPROC})]:command:' \
        '--instructions[only these lines, no cmake command]:line:' \
        '--vcpkg-support[also print the vcpkg toolchain variant]' \
        '--linux-only[only on linux]' \
        '--patterns-file=[another cmake_patterns.json]:file:_files -g "*.json(-.)"' \
        '--dry-run[print the entry only]' \
        '--prepend[put it at the top of the list]' \
        $_py_help_spec
}

_cmake_tests_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^    Project\("([^"]+)"' ]] && reply+=($match[1])
    done
}

_cmake_tests_names() {
    local -a reply
    local script=${~words[1]}
    [[ -r $script ]] || return 1
    custom_completion_cached "cmake tests $script" $script -- _cmake_tests_read $script
    _wanted projects expl 'project (part of a name is enough)' compadd -- $reply
}

_cmake_tests() {
    _arguments \
        '(- *)--list[list the projects and whether their dirs exist]' \
        '--output-dir=[the dir of the logs]:dir:_files -/' \
        '--keep-build[keep the build_test dirs]' \
        '--timeout=[per script]:seconds:(30 60 120)' \
        '--lenient[ignore blank lines and labels]' \
        $_py_help_spec '*:project:_cmake_tests_names'
}

_cmake_option_tests() {
    _arguments \
        '(-d --dir 1)'{-d+,--dir=}'[the project dir, as the positional]:project dir:_files -/' \
        '--lang=[the port (default\: from the dir name)]:language:(auto c)' \
        '(--all --full)'{--all,--full}'[every combination, the full client matrix]' \
        '*'{-c+,--category=}'[only this category]:category:(default single combo matrix)' \
        '*'{-k+,--filter=}'[only configurations that match this glob]:glob:' \
        '--no-prune[keep combinations that compile the same]' \
        '(- *)--list[print the plan]' \
        '(-r --release --debug-config)--config=[the build type]:build type:(Debug Release RelWithDebInfo MinSizeRel)' \
        '(--config --debug-config -r --release)'{-r,--release}'[Release]' \
        '(--config -r --release)--debug-config[Debug]' \
        '(-B --build-dir)'{-B+,--build-dir=}'[the build dir (default build)]:dir:_files -/' \
        '--target=[the target (default ALL_BUILD)]:target:(ALL_BUILD all client)' \
        '--from=[run cmake and make from]:dir:(root build)' \
        '(--use-cmake)--use-make[make, from the root too]' \
        '(--use-make)--use-cmake[always cmake --build]' \
        '(-j --jobs --parallel --serial --no-parallel)'{-j+,--jobs=}'[parallel jobs]:jobs:(1 2 4 8 16)' \
        '(-j --jobs --serial --no-parallel)--parallel[parallel, the build tool decides]' \
        '(-j --jobs --parallel --serial --no-parallel)'{--serial,--no-parallel}'[one job]' \
        '--force-jobs[allow more jobs than CPUs]' \
        '(-G --generator)'{-G+,--generator=}'[the cmake generator]:generator:(Ninja "Ninja Multi-Config" "Unix Makefiles")' \
        '*'{-D+,--define=}'[an extra cmake define]:NAME=VALUE:' \
        '--clean-mode=[wipe the build dir]:when:(first each never)' \
        '--build-timeout=[for one build]:seconds:(600 1800)' \
        '--configure-timeout=[for one configure]:seconds:(120 600)' \
        '--skip-tests[only build]' \
        '--arg-tests=[another client_arg_tests.py]:script:_files -g "*.py(-.)"' \
        '*--test-arg=[an extra argument for the client tests]:argument:' \
        '--test-args=[extra arguments, as one string]:arguments:' \
        '--test-output=[where the output of the client tests goes]:output:(both terminal log none)' \
        '--log-dir=[the dir of the logs]:dir:_files -/' \
        '--tail=[output lines shown of a failed step]:lines:(15 30 60)' \
        '--stream[print the build output as it comes]' \
        '--stop-on-fail[stop at the first failure]' \
        '(-v --verbose)'{-v,--verbose}'[more progress]' \
        '(--debug --dry-run)'{--debug,--dry-run}'[print the commands only]' \
        '--no-color[no ANSI colors]' \
        $_py_help_spec '(-d --dir)1:project dir (default the cwd):_files -/'
}

custom_completion_script _add_build_project scripts/add_build_project.py
custom_completion_script _add_cmake_pattern scripts/add_cmake_pattern.py
custom_completion_script _cmake_tests scripts/cmake_tests.py
custom_completion_script _cmake_option_tests arg_tests/cmake_option_tests.py
