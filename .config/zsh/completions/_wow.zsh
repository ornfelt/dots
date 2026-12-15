# WoW (TBC) values that several completion files share (wow, wow_explorer, ...), and helpers for
# reading a field from the head of the projects' JSON files.

# wow's locales (client/app/locale.c)
_wow_locales() {
    local -a values=(
        'enUS:English (US)' 'enGB:English (GB)' 'koKR:Korean' 'frFR:French' 'deDE:German'
        'zhCN:Chinese (simplified)' 'zhTW:Chinese (traditional)' 'esES:Spanish (Spain)'
        'esMX:Spanish (Mexico)' 'ruRU:Russian' 'jaJP:Japanese'
    )
    _describe -t locales 'locale' values
}

# Map.dbc ids worth a Tab: the continents, the battlegrounds and arenas, the raids
_wow_map_ids() {
    local -a values=(
        '0:Eastern Kingdoms' '1:Kalimdor' '530:Outland'
        '30:Alterac Valley' '489:Warsong Gulch' '529:Arathi Basin' '566:Eye of the Storm'
        '559:Nagrand Arena' "562:Blade's Edge Arena" '572:Ruins of Lordaeron'
        "249:Onyxia's Lair" '409:Molten Core' '469:Blackwing Lair' "509:Ruins of Ahn'Qiraj"
        "531:Temple of Ahn'Qiraj" "309:Zul'Gurub" '532:Karazhan' "565:Gruul's Lair"
        "544:Magtheridon's Lair" '548:Serpentshrine Cavern' '550:Tempest Keep'
        '534:The Battle for Mount Hyjal' '564:Black Temple' "568:Zul'Aman" '580:The Sunwell'
    )
    _describe -t maps 'map id' values
}

# the expansions, by the names that the scripts and apps take
_wow_expansions() {
    local -a expansions=('classic:1.12.1 (vanilla)' 'tbc:2.4.3' 'wotlk:3.3.5a')
    _describe -V -t expansions 'expansion' expansions
}

# the servers, by the names of wow_char_setup, wow_autoplay and wow_transmog (--server)
_wow_servers() {
    local -a servers=(
        'vmangos:classic' 'mangoszero:classic' 'mangos-classic:classic' 'mangos-tbc:tbc'
        'azerothcore:wotlk' 'trinitycore:wotlk'
    )
    _describe -V -t servers 'server' servers
}

# the gameplay modes of my_wow's viewers and wc_server (any case)
_wow_gameplay_modes() {
    local -a modes=(
        'freeroam:walk around' 'wander:creatures that wander' 'freeforall:everyone against everyone'
        'deathmatch:teams' 'spellmap:the spell models' 'creaturemap:the creature models'
        'dungeon:a dungeon' 'realworld:the world as the server has it'
    )
    _describe -V -t modes 'gameplay mode' modes
}

# a data file's name / title is near its top: no more lines than these are read for a field
typeset -gi _wow_json_head_lines=80

# _wow_json_field <file> <field>: REPLY = the first "<field>": "<text>" in the file's first lines
_wow_json_field() {
    local line
    local -i n=0
    REPLY=
    while (( n++ < _wow_json_head_lines )) && IFS= read -r line; do
        if [[ $line =~ "\"$2\"[[:space:]]*:[[:space:]]*\"([^\"]*)\"" ]]; then
            REPLY=$match[1]
            return 0
        fi
    done < $1
    return 1
}

# _wow_json_dir_describe <tag> <description> <dir>: its *.json files as values, "name (mode)" as
# the help (the files' "name" and "mode" fields)
_wow_json_dir_describe() {
    local tag=$1 descr=$2 dir=$3 file name mode
    local -a values=()
    for file in $dir/*.json(N); do
        _wow_json_field $file name
        name=$REPLY
        _wow_json_field $file mode
        mode=$REPLY
        values+=("${file:t:r}:${name:-${file:t:r}}${mode:+ ($mode)}")
    done
    _describe -t $tag $descr values
}
