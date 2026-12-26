# The database scripts of {my_notes_path}/sql/wow besides acore_db_setup.py (acore_db_setup.zsh) and
# wow_db_bkp.py (wow_db_bkp.zsh): mangos_classic_db_setup.py, mangos_tbc_db_setup.py,
# mangoszero_db_setup.py, vmangos_db_setup.py, tcore_db_setup.py and acore_db_detect.py in auto_create/, and
# ip_fix/fix_realmlist_ip.py. Their options are read from their own argparse (_py_argparse, never
# run); the checkouts they take are the dirs of $code_root_dir/dev/cpp with the script's marker, the
# script's default (its *_REL constant) first:
#
#   python3 mangos_tbc_db_setup.py <Tab>          the checkouts with InstallFullDB.sh (tbc-db first)
#   python3 vmangos_db_setup.py --world-sql <Tab> the world dumps (.7z / .zip / .sql) of dev/cpp/vmangos_db
#   python3 acore_db_detect.py <Tab>              the azerothcore checkouts
#   python3 fix_realmlist_ip.py <Tab>             the realm DBs of its DATABASES list

# reply = path:description of the dirs of $1 holding the marker $2; the dir $3 (relative to
# code_root_dir) first, as the default
_wow_db_setup_checkouts_read() {
    local dir default=${code_root_dir%/}/$3
    reply=()
    [[ -n $3 && -e $default/$2 ]] && reply+=("${default//:/\\:}:${default:t} (the default)")
    for dir in $1/*(N/); do
        [[ -e $dir/$2 && $dir != $default ]] || continue
        reply+=("${dir//:/\\:}:${dir:t}")
    done
}

# reply = the value of the constant $1 = "..." in the script words[1]
_wow_db_setup_constant_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(grep -m1 -E "^$1[[:space:]]*=" $2)}"; do
        [[ $line =~ '"([^"]+)"' ]] && reply=($match[1])
    done
}

# _wow_db_setup_checkouts <marker> [<constant with the default dir>]
_wow_db_setup_checkouts() {
    local marker=$1 constant=$2 default= cpp=${code_root_dir%/}/dev/cpp
    local -a reply
    if [[ -n $constant && -f $words[1] ]]; then
        custom_completion_cached "wow_db_setup $constant $words[1]" $words[1] -- \
            _wow_db_setup_constant_read $constant $words[1]
        default=$reply[1]
    fi
    if [[ -n $code_root_dir && -d $cpp ]]; then
        custom_completion_cached "wow_db_setup checkouts $marker $default" $cpp -- \
            _wow_db_setup_checkouts_read $cpp $marker $default
        _describe -V -t checkouts 'checkout' reply
    fi
    _files -/
}

# the world dumps of the vmangos_db dir (WORLD_DIR_REL), then any file
_wow_db_setup_world_sql() {
    local -a reply dumps
    custom_completion_cached "wow_db_setup WORLD_DIR_REL $words[1]" $words[1] -- \
        _wow_db_setup_constant_read WORLD_DIR_REL $words[1]
    local dir=${code_root_dir%/}/$reply[1]
    [[ -n $reply[1] && -d $dir ]] && dumps=($dir/*.(7z|zip|sql)(N-.))
    (( $#dumps )) && _wanted dumps expl 'world dump' compadd -a dumps
    _files -g '*.(7z|zip|sql)(-.)'
}

_wow_db_setup_cmangos() {
    _py_argparse \
        'db_repo_positional=_wow_db_setup_checkouts InstallFullDB.sh DB_REPO_REL' \
        '--db-repo=_wow_db_setup_checkouts InstallFullDB.sh DB_REPO_REL'
}

_wow_db_setup_mangoszero() {
    _py_argparse \
        'db_repo_positional=_wow_db_setup_checkouts InstallDatabases.sh DB_REPO_REL' \
        '--db-repo=_wow_db_setup_checkouts InstallDatabases.sh DB_REPO_REL'
}

_wow_db_setup_vmangos() {
    _py_argparse \
        'core_positional=_wow_db_setup_checkouts sql/migrations CORE_REPO_REL' \
        '--core=_wow_db_setup_checkouts sql/migrations CORE_REPO_REL' \
        '--world-sql=_wow_db_setup_world_sql' \
        '--realm-address=(127.0.0.1 localhost)' \
        '--realm-port=(8085)'
}

_wow_db_setup_tcore() {
    _py_argparse \
        'repo_positional=_wow_db_setup_checkouts sql/create/create_mysql.sql TCORE_REPO_REL' \
        '--repo=_wow_db_setup_checkouts sql/create/create_mysql.sql TCORE_REPO_REL'
}

_wow_db_setup_acore_detect() {
    _py_argparse \
        'repo_positional=_wow_db_setup_checkouts data/sql/create/create_mysql.sql' \
        '--repo=_wow_db_setup_checkouts data/sql/create/create_mysql.sql' \
        '--host=(127.0.0.1 localhost)' \
        '--port=(3306)'
}

_wow_db_setup_realmlist_db() {
    _py_words 'realm DB' DATABASES $words[1]
}

_wow_db_setup_realmlist() {
    _py_argparse \
        'dbs=_wow_db_setup_realmlist_db' \
        '--db=_wow_db_setup_realmlist_db' \
        '--ip=(127.0.0.1)'
}

custom_completion_script _wow_db_setup_cmangos auto_create/mangos_classic_db_setup.py auto_create/mangos_tbc_db_setup.py
custom_completion_script _wow_db_setup_mangoszero auto_create/mangoszero_db_setup.py
custom_completion_script _wow_db_setup_vmangos auto_create/vmangos_db_setup.py
custom_completion_script _wow_db_setup_tcore auto_create/tcore_db_setup.py
custom_completion_script _wow_db_setup_acore_detect auto_create/acore_db_detect.py
custom_completion_script _wow_db_setup_realmlist ip_fix/fix_realmlist_ip.py
