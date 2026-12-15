# build.sh / build.py / build_old.sh, .build and .build_py: print the build commands of the project
# in the cwd. The args filter its source files by name; the names offered are the files of the
# first build_patterns.ini section whose patterns match the cwd, in order, as the script does it.
#
#   build.sh <Tab>                  the source files of the project here
#
# build.sh is a common name: only these scripts complete (custom_completion_script).

_build_helper_files_read() {
    local line key value word rest
    local -i matches=0
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == \[*\] ]]; then
            (( matches && $#reply )) && return
            matches=0
            reply=()
        elif [[ $line == patterns* ]]; then
            matches=1
            rest=${(L)PWD}
            for word in ${(s:,:)${(L)line#*=}}; do
                word=${${word## #}%% #}
                if [[ $rest == *$word* ]]; then
                    rest=${rest#*$word}
                else
                    matches=0
                    break
                fi
            done
        elif (( matches )) && [[ $line == (file[[:space:]=]*|[[:space:]]*) ]]; then
            value=${${line#file*=}## #}
            [[ -n $value && $value != \#* ]] && reply+=("${value:t}:${value:h}")
        fi
    done
    (( matches )) || reply=()
}

_build_helper_files() {
    local -a reply
    local patterns=$my_notes_path/scripts/build_patterns.ini
    [[ -r $patterns ]] || return 1
    custom_completion_cached "build files $PWD" $patterns -- _build_helper_files_read $patterns
    if (( $#reply )); then
        _describe -t files 'source file filter' reply
    else
        _message 'part of a source file name'
    fi
}

_build_helper() {
    _arguments '*:filter:_build_helper_files'
}

custom_completion_script _build_helper my_scripts/2025/build.sh my_scripts/2025/build_py.sh \
    my_scripts/2025/build_old.sh scripts/build.py
