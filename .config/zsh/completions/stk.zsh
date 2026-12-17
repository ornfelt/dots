# supertuxkart ({code_root_dir}/dev/cpp/stk-code, the fork): its options are read from src/main.cpp
# (the names that CommandLine::has() tests, described by cmdLineHelp / cmdDebugHelp), so new ones
# need no edit here. Every value goes in the same word: --track=NAME, -t=NAME. The tracks and karts
# come from the stk-assets checkout next to it, the Grand Prix from data/grandprix. Outside the tree
# (an installed supertuxkart) the checkout in {code_root_dir}/dev/cpp is read. stk.sh passes
# what follows its -- on to it (game_launchers.zsh).
#
#   supertuxkart --tr<Tab>          --track=, --trackdir=
#   supertuxkart --track=<Tab>      the tracks
#   supertuxkart --ai=gnu,<Tab>     the karts, comma separated

typeset -g _stk_markers='src/main.cpp data/stk_config.xml'
# the options the game starts its own server process with
typeset -ga _stk_internal=(--parent-process --token --login-id --server-id-file --stdout --stdout-dir -psn -help)

# reply = <name>\x1f<v when it takes a value>\x1f<description>, from main.cpp
_stk_options_read() {
    local line name match mbegin mend MATCH MBEGIN MEND
    local -A described=() valued=()
    local -a names=()
    for line in "${(@f)$(<$1)}"; do
        # "  -t,  --track=NAME       Start track NAME.\n"
        if [[ $line =~ '^[[:space:]]*"[[:space:]]+(-[A-Za-z],[[:space:]]+)?(--[a-z0-9-]+)(=[^[:space:]]*)?[[:space:]]+([^"]*)' ]]; then
            name=$match[2]
            [[ -n ${described[$name]} ]] || described[$name]=${${${match[4]%\\n}%.}//:/\\:}
            [[ -n $match[1] ]] && described[${match[1]%%,*}]=${described[$name]}
        fi
        # CommandLine::has("--track", &s) and has("--debug=all"): a value
        while [[ $line =~ 'CommandLine::has\([[:space:]]*"(-[^"=]+)(=[^"]*)?"[[:space:]]*(,)?' ]]; do
            names+=($match[1])
            [[ -n $match[2]$match[3] ]] && valued[$match[1]]=1
            line=${line[MEND+1,-1]}
        done
    done
    reply=()
    for name in ${(u)names}; do
        (( ${_stk_internal[(Ie)$name]} )) && continue
        reply+=("$name"$'\x1f'"${valued[$name]:+v}"$'\x1f'"${described[$name]:-(not in the help)}")
    done
}

_stk_assets_dir() {
    REPLY=${_stk_root:h}/stk-assets
    [[ -d $REPLY ]] || REPLY=$code_root_dir/dev/cpp/stk-assets
}

_stk_tracks() {
    local REPLY
    _stk_assets_dir
    local -a tracks=($REPLY/tracks/*/track.xml(N:h:t))
    [[ $1 == -l ]] && { _runner_comma_list tracks 'track' $tracks; return }
    _wanted tracks expl 'track' compadd -a tracks
}

_stk_karts() {
    local REPLY
    _stk_assets_dir
    local -a karts=($REPLY/karts/*/kart.xml(N:h:t))
    [[ $1 == -l ]] && { _runner_comma_list karts 'kart' $karts; return }
    _wanted karts expl 'kart' compadd -a karts
}

_stk_grand_prix() {
    local -a gps=($_stk_root/data/grandprix/*.grandprix(N:t:r))
    _wanted gps expl 'Grand Prix' compadd -a gps
}

# the action of an option's value
_stk_value_action() {
    case $1 in
        --track|-t|--cutscene) REPLY=_stk_tracks ;;
        --demo-tracks) REPLY='_stk_tracks -l' ;;
        --kart) REPLY=_stk_karts ;;
        --ai|--aiNP) REPLY='_stk_karts -l' ;;
        --gp) REPLY=_stk_grand_prix ;;
        --mode) REPLY='((0\:normal 1\:time\ trial 2\:battle 3\:soccer 4\:follow\ the\ leader 5\:capture\ the\ flag))' ;;
        --difficulty) REPLY='((0\:beginner 1\:intermediate 2\:expert 3\:SuperTux))' ;;
        --battle-mode) REPLY='((0\:free-for-all 1\:capture\ the\ flag))' ;;
        --xmas|--easter) REPLY='((0\:by\ the\ date 1\:always 2\:never))' ;;
        --log) REPLY='((0\:debug 1\:verbose 2\:info 3\:warn 4\:error 5\:fatal\ only nocolor\:no\ colours))' ;;
        --gfx-preset) REPLY='(1 2 3 4 5 6 7)' ;;
        --geometry-level) REPLY='(0 1 2 3 4 5)' ;;
        --debug) REPLY='(all addons gui flyable memory misc)' ;;
        --render-driver) REPLY='(gl directx9)' ;;
        --screensize|-s) REPLY='(1280x720 1600x900 1920x1080 2560x1440)' ;;
        --numkarts|-k) REPLY='(1 2 4 8 12)' ;;
        --laps) REPLY='(1 3 5)' ;;
        --connect-now) REPLY='(127.0.0.1 127.0.0.1\:2759)' ;;
        --trackdir|--kartdir|--add-gp-dir|--root) REPLY='_files -/' ;;
        --stk-config|--server-config|--benchmark-file|--motd) REPLY=_files ;;
        *) REPLY= ;;
    esac
}

_supertuxkart() {
    local REPLY _stk_root file line
    local -a reply fields specs=()
    custom_completion_root dev/cpp/stk-code ${=_stk_markers} || { _default; return }
    _stk_root=$REPLY
    file=$_stk_root/src/main.cpp
    custom_completion_cached "stk options $file" $file -- _stk_options_read $file
    for line in $reply; do
        fields=("${(@ps:\x1f:)line}")
        if [[ $fields[2] == v ]]; then
            _stk_value_action $fields[1]
            [[ $REPLY == _*\ * && $REPLY != _files* ]] && REPLY=" $REPLY"
            specs+=("$fields[1]=-[${fields[3]//[\[\]]/}]:${${fields[1]##-#}//-/ }:$REPLY")
        else
            specs+=("$fields[1][${fields[3]//[\[\]]/}]")
        fi
    done
    _arguments $specs
}
custom_completion_register _supertuxkart supertuxkart supertuxkart.exe
