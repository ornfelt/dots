# find_replace.sh (.fr), find_replace.py (.fr_py) and FindReplace (C#, fr_cs.sh, .fr_cs) in
# {my_notes_path}/scripts/replace: find and replace in files, encodings kept. All take the same
# args; the tests are read from the source.
#
#   fr.sh old new -e <Tab>          the extensions of the files here
#   fr.sh --test <Tab>              the tests

_find_replace_extensions() {
    local -a files=(*.*(N.:e) */*.*(N.:e))
    _wanted extensions expl 'extension' compadd -- .${(u)^files}
}

_find_replace_tests_read() {
    reply=(${(M)${(f)"$(<$1)"}:#(def |[[:space:]]#public static void |)[tT]est(_|[A-Z])*\(*})
    reply=(${${reply##*(def |void )}%%\(*})
}

_find_replace_tests() {
    local -a reply
    local script=$my_notes_path/scripts/replace/find_replace.sh
    [[ $words[1] == *.py || $words[1] == */fr_py.sh ]] && script=$my_notes_path/scripts/replace/py/find_replace.py
    [[ $words[1] == */fr_cs.sh ]] && script=$my_notes_path/scripts/replace/cs/FindReplace/Tests.cs
    [[ -r $script ]] || return 1
    custom_completion_cached "find_replace tests $script" $script -- _find_replace_tests_read $script
    _wanted tests expl 'test' compadd -- $reply
}

_find_replace() {
    # -e, -x, -X and -t take values until the next option. _arguments' own lists (:*-*:) also
    # swallow the option that ends them, so the values are completed here.
    if [[ $PREFIX != -* ]]; then
        local -i at=$(( CURRENT - 1 ))
        while (( at > 1 )) && [[ $words[at] != -* ]]; do (( at-- )); done
        case $words[at] in
            -e|--extensions) _find_replace_extensions; return ;;
            -x|--exclude-dirs|-X|--add-exclude-dirs) _files -/; return ;;
            -t|--test) _find_replace_tests; return ;;
        esac
    fi
    _arguments \
        '(-p --path)'{-p,--path}'[the file or dir (default .)]:path:_files' \
        '(-r --recursive)'{-r,--recursive}'[subdirs too]' \
        '(-i --case-insensitive)'{-i,--case-insensitive}'[ignore case]' \
        '(-e --extensions)'{-e,--extensions}'[only files with these extensions]' \
        '(-l --literal)'{-l,--literal}'[the pattern is plain text, no regex]' \
        '(-w --whole-word)'{-w,--whole-word}'[whole words only]' \
        '(-x --exclude-dirs -X --add-exclude-dirs)'{-x,--exclude-dirs}'[skip these dirs, not the default ones (alone\: skip none)]' \
        '(-x --exclude-dirs -X --add-exclude-dirs)'{-X,--add-exclude-dirs}'[skip these dirs too]' \
        '(-b --backup)'{-b,--backup}'[keep a .bak of every changed file]' \
        '(-n --dry-run)'{-n,--dry-run}'[show the changes only]' \
        '(-v --verbose)'{-v,--verbose}'[every file scanned]' \
        '(-t --test)'{-t,--test}'[run the built-in tests (all without names)]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:pattern (a regex without -l):' \
        '2:replacement:'
}

custom_completion_script _find_replace my_scripts/2025/fr.sh my_scripts/2025/fr_py.sh \
    my_scripts/2025/fr_cs.sh scripts/replace/find_replace.sh replace/py/find_replace.py
