# acore_db_setup ($my_notes_path/sql/wow/auto_create/acore_db_setup.py): creates / recreates the
# AzerothCore databases from a checkout's create_mysql.sql, imports or registers mod-playerbots' sql,
# and with --lua makes the ac_eluna database of the WITH_LUA forks' custom world boss. The options
# mirror the script's argparse, as the .ps1 twin does.
#
#   python3 acore_db_setup.py <Tab>                         the azerothcore checkouts (- the options)
#   python3 acore_db_setup.py --repo <Tab>                  the same checkouts
#   python3 acore_db_setup.py --playerbots-module <Tab>     the mod-playerbots clones
#   python3 $my_notes_path/sql/wow/auto_create/acore_db_setup.py --lua --show-cmd   from any dir
#
# The checkouts are the dirs of $code_root_dir/dev/cpp with data/sql/create/create_mysql.sql (the
# script's marker), cached until that dir changes.

typeset -g _acore_db_setup_create_sql=data/sql/create/create_mysql.sql
typeset -g _acore_db_setup_playerbots=modules/mod-playerbots

# reply = path:description of the azerothcore checkouts in $1; with $2 their dir of that name instead
_acore_db_setup_dirs_read() {
    local dir
    reply=()
    for dir in $1/*(N/); do
        [[ -f $dir/$_acore_db_setup_create_sql ]] || continue
        if [[ -z $2 ]]; then
            reply+=("${dir//:/\\:}:azerothcore checkout ${dir:t}")
        elif [[ -d $dir/$2 ]]; then
            reply+=("${dir//:/\\:}/$2:$2 of ${dir:t}")
        fi
    done
}

_acore_db_setup_dirs() {
    local -a reply
    local cpp=$code_root_dir/dev/cpp
    [[ -n $code_root_dir && -d $cpp ]] &&
        custom_completion_cached "acore_db_setup dirs $cpp $1" $cpp -- _acore_db_setup_dirs_read $cpp $1
    _describe -t checkouts 'checkout' reply
    _files -/
}

_acore_db_setup() {
    _arguments \
        '(1 --path)--repo=[azerothcore checkout holding data/sql/create (named form of the positional)]:repo: _acore_db_setup_dirs' \
        '(1 --repo)--path=[same as --repo]:repo: _acore_db_setup_dirs' \
        '--recreate[drop and recreate the databases (falls back to create when none exist)]' \
        '--playerbot-updates[manually import the mod-playerbots base sql into acore_characters / acore_world]' \
        '(--playerbot-exclude)--playerbot-include[register the mod-playerbots sql dirs in updates_include (not for the C++ playerbots worldserver)]' \
        '(--playerbot-include)--playerbot-exclude[remove the updates_include rows --playerbot-include adds]' \
        '--lua[create ac_eluna (the custom world boss'\''s scores, WITH_LUA builds) and grant the acore user on it]' \
        '--playerbots-module=[the mod-playerbots checkout (default\: probed next to the repo)]:module:{_acore_db_setup_dirs $_acore_db_setup_playerbots}' \
        '--as-root[import / register the playerbots sql as the root user instead of the acore user]' \
        '--config=[config.txt path (default\: $HOME/Documents/local/config.txt)]:file:_files' \
        '--delay=[seconds to pause between steps (default 1.0)]:seconds:((1.0\:"the default" 0\:"no pause" 3\:"a longer pause"))' \
        '(-y --yes)'{-y,--yes}'[answer every confirmation with yes]' \
        '--show-cmd[print the equivalent mysql commands instead of running them]' \
        '--cmd-shell=[the shell for --show-cmd]:shell:((bash\:"bash (the default elsewhere)" powershell\:"PowerShell (the default on Windows)"))' \
        $_py_help_spec \
        '(--repo --path)1:azerothcore checkout: _acore_db_setup_dirs'
}

custom_completion_script _acore_db_setup sql/wow/auto_create/acore_db_setup.py
