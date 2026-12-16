# Scripts ($HOME/.local/bin/my_scripts, $my_notes_path/scripts, a repo's own scripts), for the
# completion files of single scripts:
#
#   custom_completion_script <function> <path tail>...
#       <function> completes the args of the scripts whose path ends with one of the tails:
#           custom_completion_script _gb my_scripts/2025/gb.sh scripts/git_branches/gb.sh
#       A tail is a file name with as many dirs before it as make it unique: names like build.sh,
#       search.sh or cmake.py exist many times, and a script of the same name somewhere else keeps
#       the completion it had (another file's, else the files). Several files can have the same
#       name with other tails. A wrapper that passes its args on ("$@") is one more tail of the
#       script it runs
#
# The script can be the command (./gb.sh, an alias, _source_or_run's line, a name in $PATH) or the
# argument of an interpreter (python x.py, bash x.sh, source x.sh, lua x.lua, node x.js, java X.java,
# ts-node x.ts, go run x.go, npx ts-node x.ts). Its path may start with ~, $HOME or any other variable
# ($my_notes_path/scripts/x.py). In <function> words[1] is the full path of the script. A compiled
# java class is run by its name (java -cp . Main): its tail is the path without .java (foo/java/Main).
#
#   custom_completion_stamp <file or dir>...   REPLY = the names and modification times: values
#                                              read from files are kept in _custom_completion_cache
#                                              until it changes
#   custom_completion_cached <key> <file or dir>... -- <function> [<arg>...]
#       reply = the lines <function> puts in reply, kept until one of the files or dirs changes

zmodload -F zsh/stat b:zstat 2>/dev/null

# tail -> function, and file name -> its tails
typeset -gA _script_completion_funcs
typeset -gA _script_completion_tails
typeset -ga _script_completion_interpreters=(
    python python3 py bash sh zsh source . lua lua5.4 node java ts-node tsx
)
# the ones that take a verb before the script
typeset -gA _script_completion_verbs=(go run npx '(ts-node|tsx)')
# the interpreters' options whose value is the next word
typeset -g _script_completion_value_options='-([XWc]|cp|classpath|tags|ldflags|gcflags|mod)'

custom_completion_script() {
    local fn=$1 tail name
    shift
    for tail in "$@"; do
        name=${tail:t}
        _script_completion_funcs[$tail]=$fn
        # the launcher only once per name: it looks through all the tails of the name
        [[ -n ${_script_completion_tails[$name]} ]] ||
            custom_completion_launcher _script_completion_launch $name
        _script_completion_tails[$name]+=" $tail"
    done
}

# REPLY = the full path of a typed script: unquoted, a leading ~ or $variable replaced (nothing
# else is expanded, so a half typed line never runs anything). With a second argument the word is an
# interpreter's script: a file in the cwd goes before one of that name in $PATH
_script_completion_path() {
    local typed=${(Q)1}
    if [[ $typed =~ '^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?(/.*)$' ]]; then
        typed=${(P)match[1]}$match[2]
    fi
    typed=${typed/#\~\//$HOME/}
    [[ $typed == */* || ( -n $2 && -e $typed ) ]] || typed=${commands[$typed]:-$typed}
    REPLY=${typed:a}
}

_script_completion_launch() {
    local REPLY tail match mbegin mend
    local -i at=1 first=0
    local verbs=${_script_completion_verbs[${words[1]:t}]}
    if (( ${_script_completion_interpreters[(Ie)${words[1]:t}]} )); then
        first=2
    elif [[ -n $verbs ]]; then
        [[ $words[2] == ${~verbs} ]] || return 1
        first=3
    fi
    if (( first )); then
        # the script is the first bare word
        for (( at = first; at < CURRENT; at++ )); do
            if [[ $words[at] == ${~_script_completion_value_options} ]]; then
                (( at++ ))
            elif [[ $words[at] != -* ]]; then
                break
            fi
        done
    fi
    (( at < CURRENT )) || return 1
    local name=${${(Q)words[at]}:t}
    [[ -n ${_script_completion_tails[$name]} ]] || return 1
    _script_completion_path $words[at] ${first:#0}
    for tail in ${=_script_completion_tails[$name]}; do
        [[ $REPLY == */$tail ]] || continue
        words=("$REPLY" "${(@)words[at+1,-1]}")
        (( CURRENT -= at - 1 ))
        ${_script_completion_funcs[$tail]}
        return 0
    done
    return 1
}
custom_completion_launcher _script_completion_launch $_script_completion_interpreters ${(k)_script_completion_verbs}

custom_completion_stamp() {
    local -a times=()
    zstat -A times +mtime -- $@ 2>/dev/null
    REPLY="$*|${(j:,:)times}"
}

custom_completion_cached() {
    local key=$1 REPLY
    shift
    local -i split=${@[(i)--]}
    custom_completion_stamp "${(@)@[1,split-1]}"
    local stamp=$REPLY stamp_key="$key stamp"
    reply=()
    if [[ ${_custom_completion_cache[$stamp_key]} != $stamp ]]; then
        "${(@)@[split+1,-1]}"
        _custom_completion_cache[$key]=${(pj:\n:)reply}
        _custom_completion_cache[$stamp_key]=$stamp
    fi
    reply=(${(f)_custom_completion_cache[$key]})
}
