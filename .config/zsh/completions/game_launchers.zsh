# The scripts that start the games: ioq3.sh (.ioq3), ioq3rs.sh (.ioq3rs), openjk.sh (.openjk),
# openjk_rs.sh (.openjk_rs), stk.sh (.stk). Nothing runs without run as the first arg; a + starts
# the game's own args (stk: --).
#
#   ioq3.sh run vk glfw map=<Tab>   the Quake 3 maps
#   stk.sh run now track=<Tab>      the tracks in stk-assets

typeset -ga _q3_maps=(q3dm{0..19} q3tourney{1..6} q3ctf{1..4})

_ioq3_launch() {
    (( CURRENT == 2 )) && { _word_run_commands; return }
    [[ -n ${words[(r)+*]} ]] && { _message 'game args (+set <cvar> <value>, +devmap <map>)'; return }
    local maps="($_q3_maps)"
    _word_options $_word_gfx_options \
        'gfx:the gfx renderer' 'opengl1:the OpenGL 1 renderer' 'opengl2:the OpenGL 2 renderer' \
        'dev:start on q3dm0' "dev=:start on this map::$maps" "map=:start on this map::$maps" \
        'bots:add bots to the map' 'nobots:no bots' \
        'connect=:connect to this server::(localhost 127.0.0.1)' \
        'bench:the timedemo benchmark' 'win:windowed 800x600' \
        'qvm:the QVMs, not the game libraries' 'ta:Team Arena' 'fresh:an empty home dir' \
        'log:write qconsole.log' $_word_common_options
}

typeset -ga _ja_mp_maps=(mp/ffa{1..5} mp/duel{1..10} mp/ctf{1..5} mp/siege_hoth mp/siege_desert mp/siege_korriban)
typeset -ga _ja_sp_maps=(
    yavin1 yavin1b yavin2 academy{1..6} t1_{sour,danger,fatal,inter,rail,surprise}
    t2_{dpred,rancor,rogue,trip,wedge} t3_{bounty,byss,hevil,rift,stamp} hoth2 hoth3
    vjun{1..3} taspir{1,2} kor{1,2}
)
typeset -ga _jo_maps=(
    kejim_{post,base} artus_{mine,detention,topside} valley yavin_{temple,trial,swamp,canyon,courtyard,final}
    ns_{streets,hideout,starpad} bespin_{undercity,streets,platform} cairn_{bay,assembly,reactor,dock1}
    doom_{comm,detention,shields}
)

# the mods in the install's and the home's game dirs
_openjk_mods() {
    local -a mods=(${XDG_DATA_HOME:-$HOME/.local/share}/openjk/{,JediAcademy/}*/*.pk3(N:h:t))
    _wanted mods expl 'mod' compadd -- ${${(u)mods}:#base}
}

_openjk_player_mods() {
    _wanted actions expl 'action' compadd -- remove
    _files -/
}

_openjk_launch() {
    (( CURRENT == 2 )) && { _word_run_commands; return }
    [[ -n ${words[(r)+*]} ]] && { _message 'game args (+set <cvar> <value>, +map <map>)'; return }
    local maps="($_ja_mp_maps)"
    (( ${words[(I)(sp|jasp|singleplayer)]} )) && maps="($_ja_sp_maps)"
    (( ${words[(I)(jo|jk2|josp|outcast)]} )) && maps="($_jo_maps)"
    local -a own
    if [[ ${words[1]:t} == openjk_rs.sh ]]; then
        own=('sharedhome:the home dir of the C build (sharehome, chome)' 'home=:this home dir::_files -/')
    else
        own=('config=:this build config::(Debug Release RelWithDebInfo MinSizeRel)'
            'install:install even when it is up to date' 'noinstall:do not install a newer build'
            'yes:extract missing game data without asking')
    fi
    _word_options \
        'mp:Jedi Academy multiplayer (the default; ja)' 'sp:Jedi Academy single player (jasp)' \
        'jo:Jedi Outcast single player (jk2)' 'ded:the dedicated server (server)' \
        'build:build it first' 'tree=:this build dir::_files -/' $own \
        'playermods:install the player model mods first (pmods, mods)' \
        'playermods=:remove them, or install from this dir::_openjk_player_mods' \
        'noscale:the mods keep their own size' 'rend2:the rend2 renderer' \
        'vanilla:the vanilla renderer' 'japp:the JA+ mod (japlus)' 'mod=:this mod::_openjk_mods' \
        'win:windowed' 'full:fullscreen' 'size=:the window size::(1280x720 1600x900 1920x1080 2560x1440)' \
        'nosound:no sound' 'dev:start on the dev map' "dev=:start on this map::$maps" \
        "map=:start on this map::$maps" 'bots:add bots to the map' 'nobots:no bots' \
        'connect=:connect to this server::(localhost 127.0.0.1)' 'fresh:an empty home dir' \
        'log:write qconsole.log' $_word_common_options
}

_stk_assets() {
    local dir
    for dir in $code_root_dir/dev/cpp/(stk-assets|supertuxkart-assets)(N/); do
        _word_dirs $dir/$1 $2
        return
    done
    _message "$1"
}

_stk_trees() {
    local -a trees=($code_root_dir/dev/cpp/stk-code/build*(N/:t))
    _wanted trees expl 'build dir' compadd -- $trees
    _files -/
}

_stk_launch() {
    (( CURRENT == 2 )) && { _word_run_commands; return }
    local -i split=${words[(I)--]}
    if (( split && split < CURRENT )); then
        # supertuxkart's own args (stk.zsh)
        words=(supertuxkart "${(@)words[split+1,-1]}")
        (( CURRENT -= split - 1 ))
        _supertuxkart
        return
    fi
    _word_options \
        'now:start a race right away' 'race:the same, without ready-set-go and the music' \
        'track=:the track::_stk_assets tracks' 'kart=:the kart::_stk_assets karts' \
        'gp=:a Grand Prix' 'karts=:how many karts::(1 2 4 8 12)' 'laps=:how many laps::(1 3 5)' \
        'reverse:the track backwards' 'mode=:the race mode::(normal tt battle soccer ftl ctf)' \
        'difficulty=:the difficulty::(beginner intermediate expert supertux)' \
        'unlock:unlock everything (saved)' 'win:windowed (windowed)' 'full:fullscreen (fullscreen)' \
        'size=:the window size::(1280x720 1600x900 1920x1080)' \
        'preset=:the graphics preset::(1 2 3 4 5 6 7)' 'tree=:this build dir::_stk_trees' \
        'build:build it first' 'connect=:connect to this server::(127.0.0.1)' \
        'lan=:host a LAN server with this name' 'bench:the benchmark' \
        'log=:the log level (0 debug .. 5 fatal)::(0 1 2 3 4 5)' 'version:print the version' \
        '--:the rest goes to supertuxkart' $_word_common_options
}

custom_completion_script _ioq3_launch my_scripts/2025/ioq3.sh my_scripts/2025/ioq3rs.sh
custom_completion_script _openjk_launch my_scripts/2025/openjk.sh my_scripts/2025/openjk_rs.sh
custom_completion_script _stk_launch my_scripts/2025/stk.sh
