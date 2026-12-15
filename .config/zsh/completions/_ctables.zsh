# Values that a C program keeps in a table of its source, for the completion files of C projects.
# Read from the file and kept until it changes, so a new chapter, preset or parameter is offered
# without an edit here.
#
#   _c_table <NAME> <file>               reply = the entries of the array NAME[...] = { ... }, as
#                                        _describe takes them: the first string of an entry, and the
#                                        string right after it as the description. A one-line array of
#                                        strings gives its strings
#   _c_values <description> <NAME> <file>     completes those entries
#   _c_comma_values <description> <NAME> <file>    the same, as a comma separated list
#   _c_table_prefixed <NAME> <file> <regex>   reply = "<entry>=<match>" for the entries with a line
#                                        that matches the regex (its first group): a param's choices
#
# Comments in a table are skipped when they are lines of their own.

_c_table_read() {
    setopt local_options extended_glob
    local line bare match mbegin mend
    local -a lines=("${(@f)$(<$2)}")
    local -i at=${lines[(i)(|*[^A-Za-z0-9_])$1\[*\][[:space:]]#=*]} depth=0 want=0 i
    reply=()
    (( at <= $#lines )) || return
    lines=("${lines[at]#*=}" "${(@)lines[at+1,-1]}")
    if [[ $lines[1] == [[:space:]]#\{*\}[[:space:]]#\;* ]]; then
        line=$lines[1]
        while [[ $line =~ '"([^"]*)"(.*)' ]]; do
            reply+=("${match[1]//:/\\:}")
            line=$match[2]
        done
        return
    fi
    for line in "${(@)lines}"; do
        [[ $line == [[:space:]]#(/\*|\*|//)* ]] && continue
        bare=${line//\"(\\?|[^\"\\])#\"/}
        (( depth == 1 )) && [[ $bare == *\{* ]] && want=1
        if (( want )) && [[ $line =~ '"([^"]+)"(,[[:space:]]*"([^"]*)")?' ]]; then
            want=0
            reply+=("${match[1]//:/\\:}${match[3]:+:$match[3]}")
        fi
        (( depth += ${#bare//[^\{]} - ${#bare//[^\}]} ))
        (( depth <= 0 )) && [[ $bare == *\}* ]] && break
    done
}

_c_table() {
    reply=()
    [[ -r $2 ]] && custom_completion_cached "c table $1 $2" $2 -- _c_table_read $1 $2
}

_c_values() {
    local -a reply entries
    _c_table $2 $3
    entries=($reply)
    _describe -V -t values $1 entries
}

_c_comma_values() {
    local -a reply entries
    _c_table $2 $3
    entries=($reply)
    _runner_comma_list values $1 $entries
}

_c_table_prefixed_read() {
    setopt local_options extended_glob
    local line bare entry match mbegin mend
    local -a lines=("${(@f)$(<$2)}")
    local -i at=${lines[(i)(|*[^A-Za-z0-9_])$1\[*\][[:space:]]#=*]} depth=0 want=0
    reply=()
    (( at <= $#lines )) || return
    lines=("${lines[at]#*=}" "${(@)lines[at+1,-1]}")
    for line in "${(@)lines}"; do
        bare=${line//\"(\\?|[^\"\\])#\"/}
        (( depth == 1 )) && [[ $bare == *\{* ]] && want=1
        if (( want )) && [[ $line =~ '"([^"]+)"' ]]; then
            want=0
            entry=$match[1]
        fi
        [[ -n $entry && $bare =~ $3 ]] && reply+=("$entry=$match[1]")
        (( depth += ${#bare//[^\{]} - ${#bare//[^\}]} ))
        (( depth <= 0 )) && [[ $bare == *\}* ]] && break
    done
}

_c_table_prefixed() {
    reply=()
    [[ -r $2 ]] && custom_completion_cached "c table $1 $2 $3" $2 -- _c_table_prefixed_read $1 $2 $3
}
