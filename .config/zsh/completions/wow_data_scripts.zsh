# The server data scripts of {my_notes_path}/scripts/wow: prepare_* and finish_* (copy the extractors
# into the client dir, move the extracted data out) of acore, tcore, vmangos, mangos-classic, mangos-tbc
# and mangoszero, extraction_stamp.py, compare_extracted_data.py, apply_migrations_*.py, update_conf.py,
# update_conf_classic.py, and acore's link_data.sh / unlink_data.sh.
#
#   finish_acore_extraction.py --<Tab>
#   update_conf_classic.py <Tab>            the servers
#   extraction_stamp.py <Tab>               show, write

# The client installs of the environment: $wow_dir, $wow_tbc_dir, $wow_classic_dir
_wow_data_client_dirs() {
    local -a dirs=($wow_dir $wow_tbc_dir $wow_classic_dir)
    _wanted clients expl 'client install' compadd -f -- $dirs
    _files -/
}

# The local data dirs (only those that hold maps; the copies on an HDD are not looked for)
_wow_data_dirs() {
    local -a dirs=($HOME/Documents/local/*/maps(N-/:h))
    _wanted data expl 'data dir' compadd -f -- $dirs
    _files -/
}

_wow_prepare_extraction() {
    _arguments \
        '(1)--wow-dir=[the client dir, as the positional]:client:_wow_data_client_dirs' \
        '--repo-dir=[the source tree with the builds]:repo:_wow_data_repos' \
        '--source-dir=[copy the extractors from this dir]:dir:_files -/' \
        '--allow-non-release[Debug and RelWithDebInfo extractors too]' \
        '--case-sensitive[match names exactly]' \
        '--no-recursive[the default build layout only]' \
        '(-n --dry-run)'{-n,--dry-run}'[report what would be copied]' \
        $_show_cmd_specs $_py_help_spec \
        '(--wow-dir)1:client dir:_wow_data_client_dirs'
}

# The C++ servers the script's extractors can come from
_wow_data_repos() {
    local -a names
    case ${words[1]:t} in
        *acore*) names=(azerothcore-wotlk AzerothCore-wotlk-with-NPCBots azerothcore-wotlk-playerbots) ;;
        *tcore*) names=(TrinityCore-3.3.5-with-NPCBots) ;;
        *vmangos*) names=(core) ;;
        *mangos_classic*) names=(mangos-classic) ;;
        *tbc*) names=(mangos-tbc) ;;
        *wow_classic*) names=(server) ;;
        *) names=(azerothcore-wotlk{,-playerbots} AzerothCore-wotlk-with-NPCBots TrinityCore-3.3.5-with-NPCBots core mangos-classic mangos-tbc server) ;;
    esac
    local -a dirs=($code_root_dir/dev/cpp/${^names}(N-/))
    _wanted repos expl 'source tree' compadd -f -- $dirs
    _files -/
}

_wow_finish_extraction() {
    _arguments \
        '(1)--wow-dir=[the client dir, as the positional]:client:_wow_data_client_dirs' \
        '--dest-dir=[the new data dir, must not exist yet]:dir:_files -/' \
        '--case-sensitive[match names exactly]' \
        '(-n --dry-run --apply --wet)'{--apply,--wet}'[really move and delete]' \
        '(--apply --wet -n --dry-run)'{-n,--dry-run}'[report only (the default)]' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        $_show_cmd_specs $_py_help_spec \
        '(--wow-dir)1:client dir:_wow_data_client_dirs'
}

_compare_extracted_data() {
    _arguments \
        '(1)--a=[the first data dir, as the positional]:dir:_wow_data_dirs' \
        '(2)--b=[the second data dir, as the positional]:dir:_wow_data_dirs' \
        '--dirs=[only these dirs, comma separated]:dirs:_sequence compadd - Cameras dbc maps mmaps vmaps Buildings' \
        '--quick[compare the sizes only]' \
        '--case-sensitive[match names exactly]' \
        '(--list-all)--examples=[files listed per kind of difference]:count:(0 5 10 50)' \
        '(--examples)--list-all[list every differing file]' \
        $_show_cmd_specs $_py_help_spec \
        '(--a)1:first data dir:_wow_data_dirs' '(--b)2:second data dir:_wow_data_dirs'
}

_extraction_stamp_sets() {
    _py_values 'data set' DATA_SETS $words[1]
}

_extraction_stamp() {
    local -i at=2
    # --show-cmd and --cmd-shell come before the command
    while (( at < CURRENT )) && [[ $words[at] == -* ]]; do
        [[ $words[at] == --cmd-shell ]] && (( at++ ))
        (( at++ ))
    done
    if (( at >= CURRENT )); then
        _arguments $_show_cmd_specs $_py_help_spec \
            '1:command:((show\:"print the stamps of the data dirs (the default)" write\:"stamp one data dir by hand"))'
        return
    fi
    local script=$words[1] command=$words[at]
    words=("$script" "${(@)words[at+1,-1]}")
    (( CURRENT -= at - 1 ))
    case $command in
        show)
            _arguments \
                '*--dir=[a root to look in, as the positionals]:dir:_files -/' \
                '(-r --recursive)'{-r,--recursive}'[look at any depth below the roots]' \
                $_py_help_spec '*:root:_files -/'
            ;;
        write)
            _arguments \
                '(1)--data-dir=[the data dir, as the positional]:dir:_wow_data_dirs' \
                '--data-set=[the name of the data set]:data set:_extraction_stamp_sets' \
                '--repo-dir=[the tree the extractors were built from]:repo:_wow_data_repos' \
                '--when=[when the extraction started]:YYYY-MM-DD HH\:MM:' \
                '--commit=[the commit of the extractors]:commit:' \
                '--pc=[the pc hash]:hash:' \
                '--os=[the OS of the extraction]:os:(linux windows)' \
                '--parts=[dirs extracted again later, comma separated]:dirs:_sequence compadd - Cameras dbc maps mmaps vmaps Buildings' \
                '--downloaded=[a prebuilt download\: what it is]:label:' \
                '--from=[copy the stamp of this dir]:dir:_wow_data_dirs' \
                '--replace[replace a stamp that exists]' \
                '(-n --dry-run)'{-n,--dry-run}'[print the stamp only]' \
                $_py_help_spec '(--data-dir)1:data dir:_wow_data_dirs'
            ;;
    esac
}

# The newest updates of the --db on the line, else of every database. $1 = mangos-tbc/sql/updates (a dir
# per database, the update is the file name) or core/sql/migrations (<id>_<database>.sql)
_apply_migrations_files() {
    local root=$code_root_dir/dev/cpp/$1 db=${(L)words[${words[(I)--db]}+1]}
    local -a files=($root/**/*.sql(.N:r))
    (( ${words[(I)--db]} )) || db=
    case $1 in
        core/*)
            [[ -n ${(M)files:#*_$db} ]] && files=(${(M)files:#*_$db})
            files=(${${files:t}%%_*})
            ;;
        *)
            [[ $db == world ]] && db=mangos
            [[ -n $db && -d $root/$db ]] && files=($root/$db/*.sql(.N:r))
            files=(${files:t})
            ;;
    esac
    files=(${(On)files})
    _wanted -V updates expl 'update' compadd -- ${files[1,60]}
}

# _apply_migrations <default prefix> <dir of the updates under dev/cpp> [<spec>...]
_apply_migrations() {
    local prefix=$1 updates=$2 REPLY
    shift 2
    if _list_option --db --ids; then
        if [[ $REPLY == --db ]]; then
            _py_values database DB_INFO $words[1]
        else
            _apply_migrations_files $updates
        fi
        return
    fi
    _arguments \
        '(1)--sql-dir=[the repo or its sql dir, as the positional]:dir:_files -/' \
        '--db[only these databases]:database:' \
        '--host=[the MySQL host]:host:(127.0.0.1 localhost)' \
        '--port=[the MySQL port]:port:(3306)' \
        '--user=[the MySQL user]:user:' \
        '--password=[the MySQL password]:password:' \
        "--db-prefix=[the prefix of the database names]:prefix:($prefix)" \
        '*--db-name=[another name for one database]:key=name:' \
        '--charset=[the character set of the mysql client]:charset:(utf8 utf8mb4 latin1)' \
        "--from=[take this one as the current one (with one --db)]:update: _apply_migrations_files $updates" \
        "--to=[stop after this one]:update: _apply_migrations_files $updates" \
        '--no-recursive[do not search the tree for the updates]' \
        '(-n --dry-run)--apply[really apply them]' \
        '(--apply -n --dry-run)'{-n,--dry-run}'[report only (the default)]' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        "$@" $_show_cmd_specs $_py_help_spec \
        '(--sql-dir)1:repo or sql dir:_files -/'
}

_apply_migrations_tbc() {
    _apply_migrations tbc mangos-tbc/sql/updates
}

_apply_migrations_vmangos() {
    _apply_migrations vmangos core/sql/migrations \
        '--ids[only these migrations]:id:' '--include-old[the old ones too, which the base dumps have]'
}

_update_conf() {
    _arguments '1:server:((acore-npcbots\:"acore + NPCBots" acore-playerbots\:"acore + playerbots (pbot)" acore-plain\:"plain acore" tcore\:"trinitycore + NPCBots" help\:"print the help"))'
}

_update_conf_classic() {
    _arguments '1:server:((vmangos\:"(v, vm)" cmangos\:"mangos-classic (c, cm, classic)" cmangos-tbc\:"mangos-tbc, the default (t, tbc)" mangoszero\:"(z, zero, mz)"))'
}

_acore_data_links() {
    local -a specs=(
        '--target-dir[the dir with the links]:dir:_files -/'
        '--dirs[only these, comma separated]:dirs:_sequence compadd - maps vmaps mmaps dbc Cameras'
        '--show-cmd[print the commands only]'
        $_py_help_spec
    )
    if [[ ${words[1]:t} == link_data.sh ]]; then
        specs+=(
            '(1)--data-dir[the shared data set, as the positional]:dir:_wow_data_dirs'
            '--force[replace real dirs without asking]' '(--data-dir)1:data set:_wow_data_dirs'
        )
    else
        specs+=('(--target-dir)1:dir with the links:_files -/')
    fi
    _arguments $specs
}

custom_completion_script _wow_prepare_extraction acore/prepare_acore_extraction.py \
    tcore/prepare_tcore_extraction.py vmangos/prepare_vmangos_extraction.py mangos-classic/prepare_mangos_classic_extraction.py \
    mangos-tbc/prepare_wow_tbc_extraction.py mangoszero/prepare_wow_classic_extraction.py
custom_completion_script _wow_finish_extraction acore/finish_acore_extraction.py \
    tcore/finish_tcore_extraction.py vmangos/finish_vmangos_extraction.py mangos-classic/finish_mangos_classic_extraction.py \
    mangos-tbc/finish_wow_tbc_extraction.py mangoszero/finish_wow_classic_extraction.py
custom_completion_script _compare_extracted_data wow/compare_extracted_data.py
custom_completion_script _extraction_stamp wow/extraction_stamp.py
custom_completion_script _apply_migrations_tbc mangos-tbc/apply_migrations_mangos_tbc.py
custom_completion_script _apply_migrations_vmangos vmangos/apply_migrations_vmangos.py
custom_completion_script _update_conf wow/update_conf.py
custom_completion_script _update_conf_classic wow/update_conf_classic.py
custom_completion_script _acore_data_links acore/link_data.sh acore/unlink_data.sh
