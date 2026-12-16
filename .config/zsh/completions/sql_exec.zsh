# The SQL runners of {code_root_dir}/dev/sql/my_sql: SqlExec (C#) and its ports in sql_exec/ (C++, Go,
# Java, Python, Rust, TypeScript), from source too. All take the same args:
#
#   SqlExec <file> [<start line> [<end line>]]
#
#   SqlExec join_test.sql <Tab>     the lines where a statement starts, with their text. Without an
#                                   end line it runs the statement there, with one all of the span
#
# The engine and the environment come from the file's first three lines (-- engine: mysql,
# -- env: world_local). Without args an example query runs.
#
# The repo's argparse scripts are completed by _repos.zsh.

# reply = the lines where a statement starts: the first one after a blank or comment line, or after
# a line that ends in ;
_sql_exec_statements_read() {
    local line
    local -i number=0 fresh=1
    reply=()
    for line in "${(@f)$(<$1)}"; do
        (( ++number ))
        line=${line%$'\r'}
        if [[ -z ${line//[[:space:]]} || $line == [[:space:]]#--* ]]; then
            fresh=1
            continue
        fi
        (( fresh )) && reply+=("$number:${${line##[[:space:]]#}[1,80]//:/\\:}")
        fresh=0
        [[ ${line%%[[:space:]]#} == *\; ]] && fresh=1
    done
}

# $1: only the lines from this one on
_sql_exec_lines() {
    setopt local_options extended_glob
    local REPLY entry
    local -a reply lines=()
    _script_completion_path "$words[2]" 1
    [[ -f $REPLY && -r $REPLY ]] || return 1
    custom_completion_cached "sql statements $REPLY" $REPLY -- _sql_exec_statements_read $REPLY
    for entry in $reply; do
        (( ${entry%%:*} >= ${1:-1} )) && lines+=($entry)
    done
    _describe -V -t lines 'statement at line' lines
}

_sql_exec_end_lines() {
    local start=${(Q)words[3]}
    [[ $start == <-> ]] || start=1
    _sql_exec_lines $start
}

_sql_exec() {
    _arguments \
        '1:sql file:_files -g "*.(#i)sql"' \
        '2:start line (default 1): _sql_exec_lines' \
        '3:end line (default the statement only): _sql_exec_end_lines'
}

custom_completion_register _sql_exec SqlExec sql_exec
custom_completion_script _sql_exec sql_exec/py/main.py sql_exec/java/Main.java sql_exec/java/Main \
    sql_exec/ts/src/Main.ts sql_exec/ts/dist/Main.js

# npm's `build` is tsc, the others run the program
_sql_exec_npm() { [[ $_runner_npm_script == build ]] || _sql_exec }

_sql_exec_launch() {
    _gfx_projects_launch \
        'dotnet|SqlExec.csproj|/SqlExec|_sql_exec' \
        'go|redis_processor.go|/sql_exec/go|_sql_exec' \
        'cargo|src/oracle_odbc_processor.rs|/rust/sql_exec|_sql_exec' \
        'npm|src/Main.ts|/sql_exec/ts|_sql_exec_npm'
}
custom_completion_launcher _sql_exec_launch dotnet go cargo npm

# build.sh [silent] <the program's args>
_sql_exec_java_build() {
    local -a keywords=('silent:reduce logging')
    local -i ret=1
    if (( CURRENT == 2 )); then
        _describe -t keywords keyword keywords && ret=0
    elif [[ ${(L)words[2]} == silent ]]; then
        shift words
        (( CURRENT-- ))
    fi
    _sql_exec && ret=0
    return ret
}
custom_completion_script _sql_exec_java_build sql_exec/java/build.sh
