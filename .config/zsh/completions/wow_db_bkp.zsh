# wow_db_bkp.py and acore_db_switch.py ({my_notes_path}/sql/wow/bkp): export / import / list the
# databases of the WoW server setups, and switch the shared acore databases between NPCBots and
# playerbots. Both take free words (an action, a setup or variant, a path with a separator) besides
# their argparse options, which are mirrored here.
#
#   python3 wow_db_bkp.py <Tab>                  export import list, then the setups
#   python3 wow_db_bkp.py import vmangos <Tab>   the exports of <backup root>/vmangos, any path
#   python3 wow_db_bkp.py --db <Tab>             the database roles (and the setup's own names)
#   python3 acore_db_switch.py <Tab>             status baseline account list npcbots playerbots
#
# The setups are read from wow_db_bkp.py (_acore_setup / _cmangos_setup / Setup calls, never run);
# the backup root is --root / -r, a path word, else $HOME/<BACKUP_ROOT_LINUX_REL of the script>.

typeset -ga _wow_db_bkp_roles=(
    'world:world (mangos)' 'characters:characters' 'auth:auth (realmd)' 'logs:logs (cmangos)'
    'playerbots:playerbots (acore)' 'eluna:eluna (acore Lua builds)'
)

# reply = <setup>:<label> of the setups in wow_db_bkp.py $1
_wow_db_bkp_setups_read() {
    local text=$(<$1) MATCH MBEGIN MEND match mbegin mend
    local pattern='(_acore_setup|_cmangos_setup|[^A-Za-z_]Setup)\([[:space:]]*"([a-z0-9-]+)",[[:space:]]*"([^"]+)"'
    reply=()
    while [[ $text =~ $pattern ]]; do
        reply+=("$match[2]:$match[3]")
        text=${text[MEND+1,-1]}
    done
}

# reply = the backup root's path under $HOME (BACKUP_ROOT_LINUX_REL of wow_db_bkp.py $1)
_wow_db_bkp_root_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(grep -m1 -E '^BACKUP_ROOT_LINUX_REL[[:space:]]*=' $1)}"; do
        [[ $line =~ '"([^"]+)"' ]] && reply=($match[1])
    done
}

# the wow_db_bkp.py next to the script on the line ($1: its name in that dir)
_wow_db_bkp_source() {
    REPLY=${words[1]/#\~/$HOME}
    REPLY=${REPLY:A:h}/wow_db_bkp.py
    [[ -f $REPLY ]]
}

_wow_db_bkp_setups() {
    local REPLY
    local -a reply
    _wow_db_bkp_source || return 1
    custom_completion_cached "wow_db_bkp setups $REPLY" $REPLY -- _wow_db_bkp_setups_read $REPLY
    _describe -t setups 'setup' reply
}

# REPLY = the backup root: -r / --root on the line, a path word, else the script's default
_wow_db_bkp_backup_root() {
    local i word source
    for (( i = 2; i < CURRENT; i++ )); do
        word=${words[i]}
        case $word in
            -r|--root) REPLY=${words[i+1]/#\~/$HOME}; return ;;
            --root=*) REPLY=${${word#--root=}/#\~/$HOME}; return ;;
        esac
    done
    _wow_db_bkp_source || return 1
    source=$REPLY
    local -a reply
    custom_completion_cached "wow_db_bkp root $source" $source -- _wow_db_bkp_root_read $source
    (( $#reply )) || return 1
    REPLY=$HOME/$reply[1]
}

# reply = the free words before the current one, in lower case; $1 = a pattern of the options whose
# value is the next word
_wow_db_bkp_given() {
    local i word
    reply=()
    for (( i = 2; i < CURRENT; i++ )); do
        word=${words[i]}
        if [[ $word == -* ]]; then
            [[ $word != *=* && $word == ${~1} ]] && (( i++ ))
            continue
        fi
        reply+=(${(L)word})
    done
}

# the words of wow_db_bkp.py: an action, a setup, a path (the exports of the setup for import)
_wow_db_bkp_token() {
    local -a given actions=(
        'export:export the databases (mysqldump)'
        'import:recreate the databases from an export'
        'list:list the exports'
    )
    local -A action_words=(export 1 exp 1 dump 1 backup 1 import 1 imp 1 restore 1 load 1 list 1 ls 1)
    local word has_action=0 is_export=0 setup=
    local -a setups reply
    local REPLY
    _wow_db_bkp_given '(-s|--setup|-p|--path|--from|-r|--root|--db|--note|--target-prefix|--config|--host|--port|--cmd-shell)'
    given=($reply)
    if _wow_db_bkp_source; then
        custom_completion_cached "wow_db_bkp setups $REPLY" $REPLY -- _wow_db_bkp_setups_read $REPLY
        setups=($reply)
    fi
    for word in $given; do
        (( ${+action_words[$word]} )) && has_action=1
        [[ $word == (export|exp|dump|backup|list|ls) ]] && is_export=1
        [[ -n ${(M)setups:#${word}:*} ]] && setup=$word
    done
    (( has_action )) || _describe -t actions 'action' actions
    [[ -z $setup ]] && _describe -t setups 'setup' setups
    # the export dirs for import (an export / list path is a backup root)
    if [[ -n $setup ]] && (( ! is_export )) && _wow_db_bkp_backup_root && [[ -d $REPLY/$setup ]]; then
        local -a exports=($REPLY/$setup/*(N/))
        (( $#exports )) && _wanted exports expl "export of $setup" compadd -a exports
    fi
    # a path needs a separator: ./x, ~/x, /x
    [[ $PREFIX == (*/*|.*|\~*) ]] && _files
}

_wow_db_bkp_db() {
    compset -P '*,'
    _describe -t roles 'database (a role or a name)' _wow_db_bkp_roles -q -S ,
}

typeset -ga _wow_db_bkp_common=(
    '--config=[config.txt with the root user]:config file:_files'
    '--host=[mysql host]:host:(127.0.0.1 localhost)'
    '--port=[mysql port]:port:(3306)'
    '--show-cmd[print the equivalent commands, run nothing]'
    '--cmd-shell=[the shell of --show-cmd]:shell:((bash\:"the default here" powershell\:"the default on Windows"))'
    '(-y --yes)'{-y,--yes}'[answer every confirmation with yes]'
)

_wow_db_bkp() {
    _arguments \
        '(-s --setup)'{-s,--setup=}'[server setup]: : _wow_db_bkp_setups' \
        '(-p --path --from)'{-p,--path=,--from=}'[the export dir / dump file (import), the backup root (export / list)]:path:_files' \
        '(-r --root)'{-r,--root=}'[backup root]:backup root:_files -/' \
        '*--db=[only this database, a name or a role (realmd = auth), repeat or comma separate]: : _wow_db_bkp_db' \
        '--note=[export: free text kept in the manifest]: : _message -e notes note' \
        '--no-compress[export: plain .sql, no gzip]' \
        '--checksums[export: a checksum per table, the import verifies them]' \
        '--no-verify[import: skip the checksum check]' \
        '--target-prefix=[import into <prefix><db>, the live databases untouched]:prefix:(bkptest_)' \
        '--backup-first[import: export the databases that get dropped first]' \
        '--no-users[import: no server mysql users / grants]' \
        '--keep-binlog[import: keep binary logging on]' \
        '--keep-going[import: go on with the next database after a failure]' \
        '--no-recursive[list / import: only <root>/<setup>/<export>]' \
        '--force[ignore a running server / keep the selected acore label]' \
        '(-v --verbose)'{-v,--verbose}'[print every mysql command]' \
        $_wow_db_bkp_common \
        $_py_help_spec \
        '*: : _wow_db_bkp_token'
}

# the words of acore_db_switch.py: an action or a variant, then a backup root (a path)
_acore_db_switch_token() {
    local -a given words_left=() reply
    _wow_db_bkp_given '(-r|--root|--keep|--account|--password|--config|--host|--port|--cmd-shell)'
    given=($reply)
    local -A variant_words=(npcbots 1 npcbot 1 npc 1 nb 1 acore-npcbots 1 playerbots 1 playerbot 1 pb 1 acore-playerbots 1)
    local word action= variant=0
    for word in $given; do
        case $word in
            status|baseline|account|list) action=$word ;;
            *) (( ${+variant_words[$word]} )) && variant=1 ;;
        esac
    done
    [[ -z $action ]] && (( ! variant )) && words_left+=(
        'status:what is loaded, the baselines and backups (the default)'
        'baseline:export the loaded databases as the variant'\''s baseline'
        'account:make the account after a fresh switch'
        'list:list the acore exports'
    )
    [[ -z $action || $action == baseline ]] && (( ! variant )) && words_left+=(
        'npcbots:switch to azerothcore + NPCBots'
        'playerbots:switch to azerothcore + playerbots'
    )
    (( $#words_left )) && _describe -t words 'action or variant' words_left
    [[ $PREFIX == (*/*|.*|\~*) ]] && _files -/
}

_acore_db_switch() {
    _arguments \
        '(-r --root)'{-r,--root=}'[backup root]:backup root:_files -/' \
        '--fresh[switch: empty databases although a baseline exists]' \
        '--no-save[switch: no export of the current databases first]' \
        '--keep=[exports of this script kept per kind and variant (0: never prune)]:keep:((2\:"the default" 0\:"never prune" 3))' \
        '--account=[account name (default acore)]:account:(acore)' \
        '--password=[the account'\''s password]: : _message -e passwords password' \
        '--force[go on although a server runs; a baseline without characters]' \
        $_wow_db_bkp_common \
        $_py_help_spec \
        '*: : _acore_db_switch_token'
}

custom_completion_script _wow_db_bkp sql/wow/bkp/wow_db_bkp.py
custom_completion_script _acore_db_switch sql/wow/bkp/acore_db_switch.py
