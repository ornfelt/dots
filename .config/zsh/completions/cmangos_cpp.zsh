# The contrib scripts of the CMaNGOS C++ trees ({code_root_dir}/dev/cpp/mangos-classic and
# mangos-tbc, the forks); their programs are in _cmangos.zsh with the ports'.
#
#   contrib/extractor_scripts/ExtractResources.sh <Tab>     a (all, no questions) or the client dir
#   contrib/extractor_scripts/MoveMapGen.sh maps <Tab>      the output dir, the logs, the threads
#   contrib/DB_Tools/UseDB_Tools.sh -<Tab>

# ExtractResources.sh [a] [client dir] [output dir]: a runs everything without a question
# (EXTRACT_HIGH_RES=1 in the environment for the high-resolution maps and vmaps)
_cmangos_extract_resources() {
    local -i first=2
    [[ $words[2] == a ]] && first=3
    if (( CURRENT == 2 )); then
        _alternative 'all:mode:((a\:"extract everything, no questions"))' 'dirs:client dir:_files -/'
    elif (( CURRENT == first )); then
        _wanted dirs expl 'client dir' _files -/
    elif (( CURRENT == first + 1 )) && [[ $first == 2 ]]; then
        _wanted dirs expl 'output dir' _files -/
    fi
}

# MoveMapGen.sh <maps | offmesh> [output dir log [detailed log [threads | all]]]: the script reads
# the output dir only when a log name follows it (the usage in its header lags behind)
_cmangos_movemapgen_sh() {
    _arguments \
        '1:what:((maps\:"the maps and their offmesh tiles" offmesh\:"only the tiles of the offmesh file"))' \
        '2:output dir (mmaps is made in it):_files -/' \
        '3:log file (default MoveMapGen.log):_files' \
        '4:detailed log file (default MoveMapGen_detailed.log):_files' \
        '5:threads:(all 1 2 4 8 16)'
}

_cmangos_use_db_tools() {
    local dir=${words[1]:a:h}
    _arguments \
        '-i[ask which database each dir is for]' \
        '-q[quiet]' \
        "-f[only this dir]:dir:_path_files -/ -W ${(q)dir}" \
        '-d[use this database]:database:' \
        '(- *)'{-h,-\?}'[print the help]'
}

custom_completion_script _cmangos_extract_resources extractor_scripts/ExtractResources.sh
custom_completion_script _cmangos_movemapgen_sh extractor_scripts/MoveMapGen.sh
custom_completion_script _cmangos_use_db_tools DB_Tools/UseDB_Tools.sh
