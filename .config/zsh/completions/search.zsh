# search.sh (.search, {my_notes_path}/scripts/search): grep / ripgrep / git grep with one set of
# options; search_conf.sh (.search_conf): a key of the local config file; search_env.sh
# (.search_env): an env var.
#
#   search.sh TODO -t <Tab>         the tools
#   search_conf.sh <Tab>            the keys of the config file (never their values)

_search() {
    _arguments \
        '(-t --tool)'{-t,--tool}'[the search tool]:tool:((grep\:"the default" rg\:ripgrep gitgrep\:"git grep"))' \
        '--no-recursive[this dir only]' \
        '--no-line-numbers[no line numbers]' \
        '--case-sensitive[case sensitive]' \
        '(-F --literal)'{-F,--literal}'[plain text, no regex]' \
        '(-W --word)'{-W,--word}'[whole words only]' \
        '--invert[the lines that do not match]' \
        '(-e --ext)'{-e,--ext}'[only these extensions, comma separated]:extensions:_sequence compadd - .c .cpp .cs .go .h .java .js .json .lua .md .ps1 .py .rs .sh .ts .txt .zsh' \
        '(-f --files)'{-f,--files}'[only these file names, comma separated]:files:_sequence _files' \
        '(-x --exclude)'{-x,--exclude}'[not these file patterns, comma separated]:patterns:' \
        '(-X --exclude-dirs)'{-X,--exclude-dirs}'[not these dirs, comma separated]:dirs:_sequence compadd - .git bin build node_modules obj out target' \
        '--max-depth[how many dirs deep]:depth:(1 2 3)' \
        '(-C --context)'{-C,--context}'[lines around a match]:lines:(2 5 10)' \
        '(-A --after)'{-A,--after}'[lines after a match]:lines:(2 5 10)' \
        '(-B --before)'{-B,--before}'[lines before a match]:lines:(2 5 10)' \
        '(-L --files-without-match)'{-l,--files-only}'[the names of the matching files]' \
        '(-l --files-only)'{-L,--files-without-match}'[the names of the other files]' \
        '--count[the matches per file]' \
        '(-m --max-count)'{-m,--max-count}'[at most this many matches per file]:count:(1 3 10)' \
        '(-o --out-file)'{-o,--out-file}'[write the output to a file]:output:_files' \
        '--hidden[rg\: hidden files too]' \
        '--no-ignore[rg\: ignored files too]' \
        '--multiline[rg\: matches over several lines]' \
        '--replace[rg\: show the matches replaced]:text:' \
        '--pcre2[rg\: the PCRE2 regex engine]' \
        '--stats[rg\: statistics]' \
        '--json[rg\: json output]' \
        '--trim[rg\: trim the lines]' \
        '--ctx-search[a second pattern, searched in the context of the first]:pattern:' \
        '--ctx-pipe[the two searches through a pipe]' \
        '--ctx-lines[the context of the first search]:lines:(2 5 10)' \
        '(-p --print-cmd)'{-p,--print-cmd}'[print the command only]' \
        '(-d --dry-run)'{-d,--dry-run}'[the tool and the command only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:pattern:' \
        '2:dir:_files -/'
}

# The "key: value" lines of the file the script reads (its configPath=): only the keys
_search_conf_keys_read() {
    local line
    reply=()
    for line in "${(@f)$(<$1)}"; do
        line=${${line%%[:=]*}## #}
        [[ $line == [A-Za-z_][A-Za-z0-9_.-]# ]] && reply+=($line)
    done
    reply=(${(u)reply})
}

_search_conf() {
    if [[ ${(L)words[CURRENT-1]} == (-|--)search ]]; then
        _message 'text in a key or value'
        return
    fi
    if [[ $PREFIX == -* ]]; then
        local -a options=('-Search:search in the keys and values' '-List:list every key and value' '-h:print the help')
        _describe -o options options
        return
    fi
    local -a reply
    local file=${(M)${(f)"$(<$words[1])"}:#configPath=*}
    file=${(Q)file#configPath=}
    [[ -r $file ]] || { _message 'key'; return 1 }
    custom_completion_cached "config keys $file" $file -- _search_conf_keys_read $file
    _wanted keys expl 'key' compadd -- $reply
}

_search_env() {
    if [[ ${(L)words[CURRENT-1]} == (-|--)search ]]; then
        _message 'text in a name or value'
    elif [[ $PREFIX == -* ]]; then
        local -a options=('-Search:search in the names and values' '-List:list every variable' '-h:print the help')
        _describe -o options options
    else
        _parameters -g '*export*'
    fi
}

custom_completion_script _search my_scripts/2025/search.sh search/search.sh
custom_completion_script _search_conf my_scripts/2025/search_conf.sh
custom_completion_script _search_env my_scripts/2025/search_env.sh
