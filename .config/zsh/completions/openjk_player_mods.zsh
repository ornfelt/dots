# The player model mod scripts in tools/player_mods of OpenJK ({code_root_dir}/dev/cpp/OpenJK) and of
# openjk-rs ({code_root_dir}/dev/rs/openjk-rs), which run the C fork's with a few options more:
#
#   install_player_mods.sh --only <Tab>       the mods of the players dir, comma separated
#   run_test.sh <Tab>                         sp, mp, ded
#   run_test.sh mp --exec "devmap mp/ffa1; quit" --set <Tab>
#   size_check.sh --sheet <Tab>
#
# Every value is the next word (no --only=x). The python tools there complete from their argparse
# (_repos.zsh).

# the port's scripts have options of their own
_player_mods_is_port() { [[ ${words[1]:A} == */openjk-rs/tools/* ]] }

# the dirs of the players dir on the line, else of the default one
_player_mods_names() {
    local players=$HOME/Downloads/star_wars_ja_mods/players
    local -i at=${words[(I)(-p|--players)]}
    (( at && at + 1 < CURRENT )) && players=${(Q)words[at+1]/#\~/$HOME}
    local -a mods=($players/*(N/:t))
    _runner_comma_list mods 'mod' ${mods//:/\\:}
}

typeset -ga _player_mods_debug_specs=(
    '(-d --debug)'{-d,--debug}'[print the commands, run nothing]'
    '(- *)'{-h,--help}'[print the help]'
)
typeset -ga _player_mods_filter_specs=(
    '*--only[only these mods, comma separated]:mods:_player_mods_names'
    '*--exclude[without these mods, comma separated]:mods:_player_mods_names'
)
typeset -g _player_mods_game_spec='[the dir with base/assets*.pk3]:game dir:_files -/'
typeset -g _player_mods_home_spec='--home[the throwaway home dir (default a new temp dir)]:home dir:_files -/'
typeset -g _player_mods_sheet_spec='--sheet[write the contact sheet here]:image:_files -g "*.(jpg|png)"'
typeset -g _player_mods_no_install_spec='--no-install[the mods are in the home already]'
typeset -g _player_mods_offscreen_spec='--offscreen[no display\: SDL'\''s offscreen video and dummy audio]'

_player_mods_install() {
    _arguments \
        '(1 -p --players)'{-p,--players}'[the dir with a dir per mod]:players dir:_files -/' \
        '--dest[the base dir to install to]:base dir:_files -/' \
        '(-g --game)'{-g,--game}$_player_mods_game_spec \
        $_player_mods_filter_specs \
        '(-c --case-sensitive)'{-c,--case-sensitive}'[match --only and --exclude case-sensitively]' \
        '(-u --uninstall)'{-u,--uninstall}'[remove what was installed]' \
        $_player_mods_debug_specs \
        '(-p --players)1:players dir:_files -/'
}

_player_mods_interop_check() {
    local directions='((fork-server\:"the server of this build, a client of the other" stock-server\:"the other way round" both\:"both (the default)"))'
    local -a specs=(
        "(1)--direction[what to check]:direction:$directions"
        $_player_mods_home_spec
        '(-g --game)'{-g,--game}'[the install of the other build]:game dir:_files -/'
        '--port[the port on 127.0.0.1]:port:'
        '--clean[remove the homes afterwards]'
        $_player_mods_debug_specs
        "(--direction)1:direction:$directions"
    )
    _player_mods_is_port && specs+=(
        '(-g --game)--c-build[the C side is the build tree of the C fork]' $_player_mods_offscreen_spec
    )
    _arguments $specs
}

_player_mods_mp_menu_check() {
    _arguments $_player_mods_home_spec $_player_mods_sheet_spec $_player_mods_no_install_spec \
        '--species[the species of the custom character menu, not the model grid]' \
        $_player_mods_filter_specs $_player_mods_debug_specs
}

_player_mods_sp_menu_check() {
    _arguments $_player_mods_home_spec $_player_mods_sheet_spec $_player_mods_no_install_spec \
        '--hilts[the saber hilts, not the species]' \
        $_player_mods_filter_specs $_player_mods_debug_specs
}

_player_mods_size_check() {
    local -a own=()
    _player_mods_is_port && own=($_player_mods_offscreen_spec)
    _arguments "(1)$_player_mods_home_spec" $_player_mods_sheet_spec $_player_mods_no_install_spec \
        '--cfg[the sizes of this modelscale.cfg, not the proposed ones]:cfg:_files -g "*.cfg"' \
        '(-m --model)'{-m,--model}'[only models with one of these in the name, comma separated]:models:' \
        $_player_mods_filter_specs $_player_mods_debug_specs $own \
        '(--home)1:home dir:_files -/'
}

_player_mods_run_test() {
    local -a specs=(
        '1:game:((sp\:"the single player client" mp\:"the multiplayer client" ded\:"the dedicated server"))'
        $_player_mods_home_spec
        '(2)--cfg[the file with the commands, one per line]:cfg:_files -g "*.cfg"'
        '--exec[the commands, separated by ;]:commands:'
        '(-g --game)'{-g,--game}$_player_mods_game_spec
        $_player_mods_filter_specs $_player_mods_no_install_spec
        '--no-mods[without any mod]'
        '--timeout[stop after this many seconds]:seconds:(60 300 600)'
        '--grep[the error lines to look for in the log]:regex:'
        '--baseline[leave out the error lines of this log]:log:_files -g "*.log"'
        '(-c --case-sensitive)'{-c,--case-sensitive}'[match --grep case-sensitively]'
        '--clean[remove the home afterwards]'
        '--mouse[read the mouse, without grabbing it]'
        '*--set[set a cvar before the cfg]:cvar:_player_mods_cvars:value:_player_mods_cvar_value'
        $_player_mods_debug_specs
        '(--cfg)2:cfg:_files -g "*.cfg"'
    )
    _player_mods_is_port && specs+=(
        '--players[the dir with a dir per mod]:players dir:_files -/'
        '--dist[another dist dir (default target/dist/release)]:dist dir:_files -/'
        '--build[cargo xtask dist --release first]' $_player_mods_offscreen_spec
    )
    _arguments $specs
}

# the cvars of the repo that the script is in
_player_mods_cvars() {
    local _idtech_root=${words[1]:A:h:h:h}
    local -a _idtech_sources=($_idtech_root/{code,codemp,shared}(N/))
    _idtech_cvars
}
_player_mods_cvar_value() {
    local _idtech_game=ja_mp
    [[ $words[2] == sp ]] && _idtech_game=ja_sp
    _idtech_value $words[CURRENT-1]
}

() {
    local name repo
    for name in install=install_player_mods.sh interop_check=interop_check.sh size_check=size_check.sh \
        mp_menu_check=mp_menu_check.sh sp_menu_check=sp_menu_check.sh run_test=run_test.sh; do
        custom_completion_script _player_mods_${name%%=*} {OpenJK,openjk-rs}/tools/player_mods/${name#*=}
    done
}
