# The command line of the id Tech 3 engines (ioquake3, OpenJK and their ports): console commands after
# a +, each with the words up to the next +:
#
#   ioquake3 +set <Tab>                  the cvars, read from the source
#   ioquake3 +set r_gfxDevice <Tab>      the values of the cvars that have a few
#   ioquake3 +devmap <Tab>               the maps
#
#   _idtech_args <game> <root> <source dir>... [-- <_arguments spec>...]
#       <game> (q3, ja_mp, ja_sp, jo) picks the maps, the renderers and the game types; the specs are
#       the engine's few options that start with -
#
# Another engine's file adds its game to the tables: _idtech_maps[g]=<array of maps>,
# _idtech_renderers[g]=<names>, _idtech_game_type_lists[g]=<array of 'n:name'>, _idtech_mods[g]=<fs_game
# names>; a game not in the last two gets Jedi Academy's game types and mods.

typeset -gA _idtech_maps=(q3 _q3_maps ja_mp _ja_mp_maps ja_sp _ja_sp_maps jo _jo_maps)
typeset -gA _idtech_game_type_lists=() _idtech_mods=()
typeset -gA _idtech_renderers=(
    q3 'opengl1 opengl2 gfx' ja_mp 'rd-vanilla rd-rend2' ja_sp rdsp-vanilla jo rdjosp-vanilla
)

# reply = the names that the source gives to Cvar_Get, or lists with their default in a module's
# table of cvars
_idtech_cvars_read() {
    reply=(${(0)"$(grep -rhzoP --include='*.rs' --include='*.c' --include='*.cpp' --include='*.h' \
        '(?i:cvar_get)\w*\s*\(\s*b?"\K\w+|XCVAR_DEF\(\s*\K\w+|"\K(cg|g|ui|sv|cl|r|s|com|d|pmove|bot)_\w+(?=",\s*b?")' \
        $@ 2>/dev/null)"})
    reply=(${(ou)reply})
}

_idtech_cvars() {
    local -a reply
    custom_completion_cached "idtech cvars $_idtech_root" $_idtech_sources -- _idtech_cvars_read $_idtech_sources
    _wanted cvars expl 'cvar' compadd -a reply
}

_idtech_game_types() {
    local -a types
    if [[ -n ${_idtech_game_type_lists[$_idtech_game]} ]]; then
        types=(${(P)_idtech_game_type_lists[$_idtech_game]})
    elif [[ $_idtech_game == q3 ]]; then
        types=('0:Free For All' '1:Tournament' '2:Single Player' '3:Team Deathmatch' '4:Capture the Flag'
            '5:One Flag CTF (Team Arena)' '6:Overload (Team Arena)' '7:Harvester (Team Arena)')
    else
        types=('0:Free For All' '1:Holocron' '2:Jedi Master' '3:Duel' '4:Power Duel' '5:Single Player'
            '6:Team FFA' '7:Siege' '8:Capture the Flag' '9:Capture the Ysalimari')
    fi
    _describe -V -t types 'game type' types
}

# the value of a cvar
_idtech_value() {
    local -a values
    case ${1:l} in
        r_gfxdevice) _gfx_devices; return ;;
        r_gfxwindow) _gfx_windows; return ;;
        g_gametype) _idtech_game_types; return ;;
        fs_homepath|fs_basepath|fs_cdpath|fs_steampath|fs_gogpath) _files -/; return ;;
        cl_renderer) values=(${=_idtech_renderers[$_idtech_game]}) ;;
        fs_game)
            if [[ -n ${_idtech_mods[$_idtech_game]} ]]; then
                values=(${=_idtech_mods[$_idtech_game]})
            elif [[ $_idtech_game == q3 ]]; then
                values=(missionpack)
            else
                values=(japlus)
            fi ;;
        vm_game|vm_cgame|vm_ui)
            values=('0:the native module' '1:the QVM, interpreted' '2:the QVM, compiled')
            _describe -V -t values 'how the module runs' values
            return ;;
        dedicated)
            values=('0:no' '1:a LAN server' '2:an internet server')
            _describe -V -t values 'dedicated server' values
            return ;;
        logfile)
            values=('0:no log' '1:qconsole.log' '2:qconsole.log, written at once' '3:the same, appended')
            _describe -V -t values 'log' values
            return ;;
        r_mode) values=(-2 -1 {0..11}) ;;
        r_customwidth) values=(1280 1600 1920 2560) ;;
        r_customheight) values=(720 900 1080 1440) ;;
        com_maxfps) values=(0 60 125 144 250) ;;
        s_volume|s_musicvolume) values=(0 0.25 0.5 1) ;;
        *fullscreen|*enable|*enabled|sv_pure|sv_cheats|r_swapinterval|s_initsound|timedemo|in_mouse|in_nograb|developer)
            values=(0 1) ;;
        *) _message "the value of $1"; return ;;
    esac
    _wanted -V values expl "the value of $1" compadd -a values
}

_idtech_args() {
    local _idtech_game=$1 _idtech_root=$2
    local -a _idtech_sources=() expl
    local -i at
    shift 2
    while (( $# )) && [[ $1 != -- ]]; do
        _idtech_sources+=($_idtech_root/$1)
        shift
    done
    (( $# )) && shift
    # the + command that the word belongs to
    for (( at = CURRENT - 1; at > 1; at-- )); do
        [[ $words[at] == +* ]] && break
    done
    if [[ $PREFIX != [+-]* ]] && (( at > 1 )); then
        case ${words[at]:l}:$(( CURRENT - at )) in
            +set:1|+seta:1|+sets:1|+setu:1|+reset:1) _idtech_cvars; return ;;
            +set:2|+seta:2|+sets:2|+setu:2) _idtech_value $words[at+1]; return ;;
            +map:1|+devmap:1|+spmap:1|+spdevmap:1)
                _wanted maps expl 'map' compadd -- ${(P)_idtech_maps[$_idtech_game]}
                return ;;
            +connect:1) _wanted servers expl 'server' compadd localhost 127.0.0.1; return ;;
            +exec:1) _message 'a .cfg in the game dir'; return ;;
            +demo:1) _message 'a demo in demos/'; return ;;
            +vstr:1) _idtech_cvars; return ;;
            +timedemo:1) _idtech_value timedemo; return ;;
        esac
    fi
    if [[ $PREFIX == -* || $words[CURRENT-1] == -* ]]; then
        (( $# )) && _arguments "$@"
        return
    fi
    local -a commands=(
        '+set:set a cvar' '+seta:set a cvar and save it' '+sets:set a cvar that the server info shows'
        '+map:start on a map' '+devmap:start on a map with cheats' '+connect:connect to a server'
        '+exec:run a .cfg' '+demo:play a demo' '+timedemo:1\: play demos as fast as possible'
        '+vstr:run the commands in a cvar' '+quit:quit after the commands before it'
    )
    [[ $_idtech_game == q3 ]] && commands+=('+spmap:a map as a single player game')
    _describe -V -t commands 'console command' commands
}
