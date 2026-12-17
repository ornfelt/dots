# The world database repos of the mangos servers ({code_root_dir}/dev/cpp, the forks): the CMaNGOS
# ones (classic-db, tbc-db) install with InstallFullDB.sh, MangosZero's (mangoszero_database) with
# InstallDatabases.sh. Passwords are never offered: a root password is typed by hand.
#
#   ./InstallFullDB.sh -<Tab>               -World, -UpdateWorld, -InstallAll, -Backup, ...
#   ./InstallFullDB.sh -Restore <Tab>       all-databases or a file in backups/
#   ./InstallFullDB.sh -World -NoWait
#   ./InstallDatabases.sh -<Tab>

# -NoWait goes anywhere; the first other word is the command
_mangos_dbs_install_full() {
    local dir=${words[1]:a:h} word cmd
    local -i position=0
    local -a commands=(
        '-World:install the world db with the user of the config'
        '-UpdateWorld:back up the world db, then install it again (after a pull)'
        '-UpdateCore:apply the core updates with the user of the config'
        '-InstallAll:drop every db and make them again (root user and password)'
        '-CreateAllDBandUser:only make the dbs and the user (root user and password)'
        '-Backup:back up the world db (full: every db)'
        '-Restore:restore a backup made by this script'
        '-Config:print the config'
        '-?:print the help'
    )
    for word in "${(@)words[2,CURRENT-1]}"; do
        [[ $word == -NoWait ]] && continue
        [[ -z $cmd ]] && { cmd=$word; continue }
        (( position++ ))
    done
    if [[ -z $cmd ]]; then
        (( ${words[(I)-NoWait]} )) || commands+=('-NoWait:no countdown before a step that discards data')
        _describe -V -t commands 'command' commands
        return
    fi
    case $cmd:$position in
        -InstallAll:0|-CreateAllDBandUser:0) _message 'root user name' ;;
        -InstallAll:1|-CreateAllDBandUser:1) _message 'root password' ;;
        -InstallAll:2|-CreateAllDBandUser:2)
            _wanted values expl 'no question' compadd -- DeleteAll ;;
        -Backup:0) _wanted values expl 'what' compadd -- full ;;
        -Restore:0)
            _alternative 'all:all:((all-databases\:"the latest backup of each db"))' \
                "files:backup:_path_files -W ${(q)dir} -g 'backups/*.sql'"
            ;;
        -Restore:1) _wanted values expl 'ask before restoring' compadd -- true false ;;
        *) (( ${words[(I)-NoWait]} )) || _wanted values expl 'option' compadd -- -NoWait ;;
    esac
}

_mangos_dbs_install_databases() {
    _arguments -s \
        '-s[silent: only ask for the database settings]' \
        '-u[only the updates]' \
        '-d[dump the database settings into the home dir]' \
        '(- *)-h[print the help]'
}

# dump_tables.sh <database> [dump dir]: USERNAME / PASSWORD from the environment, else asked
_mangos_dbs_dump_tables() {
    _arguments \
        '1:database (the install script'\''s default names):(mangos0 character0 realmd)' \
        '2:dump dir:_files -/'
}

custom_completion_script _mangos_dbs_install_full classic-db/InstallFullDB.sh tbc-db/InstallFullDB.sh
custom_completion_script _mangos_dbs_install_databases mangoszero_database/InstallDatabases.sh
custom_completion_script _mangos_dbs_dump_tables mangoszero_database/Tools/dump_tables.sh
