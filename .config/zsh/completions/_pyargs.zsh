# Parts for the completion files of python scripts (argparse), mostly $my_notes_path/scripts. Nothing
# here runs a script: the tables are read from its source and kept until the file changes.
#
#   _py_values <description> <NAME> <script>   the entries of a table at the top of the script, NAME =
#                                              (...), [...] or {...}: the first string of every entry,
#                                              the second one on its line as the description
#                                              (CHARTS, FORKS, KEYS)
#   _py_table <NAME> <script>                  reply = those entries, as _describe takes them
#   _py_words <description> <NAME> <script>    every string of a plain list (STEPS, SCOPES)
#
# In an _arguments spec they need a space before the name (':chart: _py_values chart CHARTS $file').
#
#   _list_option <option>...       REPLY = the option (nargs='+' or '*') whose values the current word
#                                  is one of, returns 1 when there is none. _arguments' own lists
#                                  (:*-*:) swallow the option that ends them, so a function asks this
#                                  first and completes the values itself
#
#   $_show_cmd_specs               --show-cmd with --cmd-shell, as many of those scripts take them
#   $_py_help_spec                 -h / --help

typeset -ga _show_cmd_specs=(
    '--show-cmd[print the equivalent shell commands only]'
    '--cmd-shell=[the shell of --show-cmd (default bash)]:shell:(bash powershell)'
)
typeset -ga _py_help_spec=('(- *)'{-h,--help}'[print the help]')

# reply = the lines of NAME's table in the file, from NAME = to the bracket that closes it
_py_block() {
    local line open close
    local -i depth=0 inside=0
    reply=()
    for line in "${(@f)$(<$2)}"; do
        if (( ! inside )); then
            [[ $line == $1' = '[\(\[\{]* ]] || continue
            inside=1
        fi
        reply+=("$line")
        open=${line//[^\(\[\{]} close=${line//[^\)\]\}]}
        (( depth += $#open - $#close ))
        (( depth > 0 )) || break
    done
}

_py_table_read() {
    local line match mbegin mend
    local -a lines entries=()
    _py_block $1 $2
    lines=("${(@)reply[2,-1]}")
    for line in "${(@)lines}"; do
        # an entry starts at the first level: ("key", "text"), Spec("key", "text"), "key": ("text"
        [[ $line =~ "^    [A-Za-z_.]*\\(?[\"']([^\"']+)[\"'](.*)" ]] || continue
        local key=$match[1] rest=$match[2]
        if [[ $rest =~ "[\"']([^\"']+)[\"']" ]]; then
            entries+=("${key//:/\\:}:$match[1]")
        else
            entries+=("${key//:/\\:}")
        fi
    done
    reply=($entries)
}

_py_table() {
    reply=()
    [[ -r $2 ]] && custom_completion_cached "py table $1 $2" $2 -- _py_table_read $1 $2
}

_py_values() {
    local -a reply entries
    _py_table $2 $3
    entries=($reply)
    _describe -V -t values $1 entries
}

_py_words_read() {
    local text
    _py_block $1 $2
    text=${(j: :)reply#*= }
    reply=(${${(M)${(s:,:)text}:#*[\"\']*}//[^A-Za-z0-9_.-]})
}

_py_words() {
    local -a reply
    [[ -r $3 ]] && custom_completion_cached "py words $2 $3" $3 -- _py_words_read $2 $3
    _wanted -V values expl $1 compadd -- $reply
}

_list_option() {
    local -i at=$(( CURRENT - 1 ))
    REPLY=
    [[ $PREFIX == -* ]] && return 1
    while (( at > 1 )) && [[ $words[at] != -* ]]; do (( at-- )); done
    (( at > 1 && ${@[(Ie)$words[at]]} )) || return 1
    REPLY=$words[at]
}
