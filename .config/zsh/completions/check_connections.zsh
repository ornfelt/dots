# check_connections ($my_notes_path/scripts/bg/check_connections.py): tests every connection string
# of config.txt / sqls_config.txt (MySQL server, login and database; sqlite files, or whether their
# path is right). The options mirror the script's argparse, as the .ps1 twin does.
#
#   python3 check_connections.py <Tab>                 the options (the positional: a config file or dir)
#   python3 check_connections.py --only <Tab>          the entries of this PC's config.txt / sqls_config.txt
#   python3 $my_notes_path/scripts/bg/check_connections.py --cmd-shell <Tab>   from any dir
#
# The entry names are config.txt's keys and sqls_config.txt's databases in ~/Documents/local (or
# $PC_DATASYNC_LOCAL_ROOT), cached until a file changes. pc_datasync's check-config uses them too.

typeset -ga _check_connections_files=(config.txt sqls_config.txt)

# reply = name:file of config.txt's keys (a mysql_ / sqlite_ / ... entry) and sqls_config.txt's databases
_check_connections_names_read() {
    local file line name match mbegin mend
    local -A seen
    reply=()
    for file in "$@"; do
        [[ -r $file ]] || continue
        for line in "${(@f)$(<$file)}"; do
            line=${line%$'\r'}
            name=
            if [[ $line =~ '^([A-Za-z][A-Za-z0-9_.-]*)"?[[:space:]]*:[[:space:]]*(Server|Data Source)=' ]]; then
                name=$match[1]
            elif [[ $line =~ '^[A-Za-z0-9_]+:[[:space:]]*[^[:space:]]*@[A-Za-z0-9_]+\([^)]*\)/([A-Za-z0-9_.-]+)' ]]; then
                name=$match[1]
            fi
            [[ -n $name && -z ${seen[$name]} ]] || continue
            seen[$name]=1
            reply+=("$name:${file:t}")
        done
    done
}

_check_connections_names() {
    local -a reply files
    local root=${PC_DATASYNC_LOCAL_ROOT:-$HOME/Documents/local}
    files=($root/$^_check_connections_files)
    custom_completion_cached "check_connections names $root" $files -- _check_connections_names_read $files
    _describe -t entries 'entry' reply
}

_check_connections() {
    _arguments \
        '(1)--path=[a config file or a dir with config.txt / sqls_config.txt (named form of the positional)]:path:_files' \
        '--remote[also log in to servers that aren'\''t this PC]' \
        '*--only=[only entries whose name, database or file name matches (glob)]:entry:_check_connections_names' \
        '(-s --case-sensitive)'{-s,--case-sensitive}'[--only matches case-sensitively]' \
        '(-p --problems)'{-p,--problems}'[list only what isn'\''t ok]' \
        '--timeout=[seconds per server / login]:seconds:((5\:"the default" 2\:quick 15\:"slow servers"))' \
        '--json[json lines (##conncheck ...) and a summary line]' \
        '--no-color[no colours]' \
        '--show-cmd[print the equivalent commands (mysql with MYSQL_PWD, the probes) instead of running]' \
        '--cmd-shell=[the shell for --show-cmd]:shell:((bash\:"bash (the default elsewhere)" powershell\:"PowerShell (the default on Windows)"))' \
        $_py_help_spec \
        '(--path)1:config file or dir:_files'
}

custom_completion_script _check_connections scripts/bg/check_connections.py
