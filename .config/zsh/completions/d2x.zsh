# d2x ({code_root_dir}/dev/c/d2x, Diablo II in C): d2x.sh (.d2x), the game, its tools/ and the small
# programs built with it.
#
#   d2x.sh <Tab>                    the commands, the screens, the window:device pairs
#   d2x.sh tool <Tab>               the scripts in the repo's tools/, then that script's own args
#   d2x -screen game:<Tab>          the game's views (src/game/screen/game_start_view.c)
#   d2x -C <Tab>                    the capture scenes (src/app/scenes.c) and the screens
#   tools/gameplay.sh --gear <Tab>  the gear presets, builds and zones, from the C tables
#   d2x_tests <Tab>                 the suites of tests/suites.h
#
# The tools' options are read from the scripts (_shargs.zsh).

_d2x_root() {
    custom_completion_root dev/c/d2x src/app/args.c tools/gameplay.sh
}

# --- values read from the source -----------------------------------------------------------------

# reply = the first group of every match in the file, the second one as the description
_d2x_matches_read() {
    local text=$(<$1) match mbegin mend
    reply=()
    while [[ $text =~ $2 ]]; do
        text=${text[MEND+1,-1]}
        reply+=("${match[1]//:/\\:}${match[2]:+:${match[2]}}")
    done
}

# _d2x_matches <key> <file in the repo> <regex>: reply = those entries, kept until the file changes
_d2x_matches() {
    local REPLY
    reply=()
    _d2x_root || return 1
    [[ -r $REPLY/$2 ]] || return 1
    custom_completion_cached "d2x $1 $REPLY" $REPLY/$2 -- _d2x_matches_read $REPLY/$2 $3
}

# the presets and builds: .name, .description (its first line) and .hero
_d2x_plans_read() {
    local line name= about= match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line =~ '^[[:space:]]+\.name = "([^"]+)"' ]]; then
            name=$match[1] about=
        elif [[ $line =~ '^[[:space:]]+\.description = "([^"]*)"' ]]; then
            about=$match[1]
        elif [[ -n $name && $line =~ '^[[:space:]]+\.hero = HERO_([A-Z]+)' ]]; then
            reply+=("$name:${(C)match[1]}\: ${about//:/\\:}")
            name=
        fi
    done
}

# _d2x_plans <description> <file>: random and list, then the presets or builds
_d2x_plans() {
    local REPLY
    local -a reply plans=('random:by the seed (the default)' 'list:print them')
    _d2x_root && [[ -r $REPLY/$2 ]] || return 1
    custom_completion_cached "d2x plans $2 $REPLY" $REPLY/$2 -- _d2x_plans_read $REPLY/$2
    plans+=($reply)
    _describe -V -t plans $1 plans
}

_d2x_gear() { _d2x_plans 'gear preset' src/game/screen/game_gameplay_gear.c }
_d2x_builds() { _d2x_plans 'build' src/game/screen/game_gameplay_plan.c }

_d2x_zones() {
    local -a reply
    _d2x_matches zones src/game/screen/game_gameplay_plan.c '\{"([a-z0-9]+)", [0-9]+\}[,[:space:]]' || return 1
    [[ $words[1] == */netplay.sh ]] || reply+=(list)
    _wanted -V zones expl 'zone (or a Levels.txt name or id)' compadd -a reply
}

_d2x_suites() {
    local -a reply
    _d2x_matches suites tests/suites.h 'TEST_SUITE_ENTRY\(([a-z0-9_]+)\)' || return 1
    _wanted suites expl 'test suite' compadd -a reply
}

_d2x_comma_suites() {
    local -a reply
    _d2x_matches suites tests/suites.h 'TEST_SUITE_ENTRY\(([a-z0-9_]+)\)' || return 1
    _runner_comma_list suites 'test suite' ${^reply}:
}

_d2x_comma_shaders() {
    local REPLY
    _d2x_root || return 1
    local -a shaders=($REPLY/shaders/*.vs.gfxs(N:t))
    _runner_comma_list shaders 'shader' ${^shaders%.vs.gfxs}:
}

# --- screens, views and scenes -------------------------------------------------------------------

_d2x_screens() {
    _d2x_views && return
    local -a screens=(
        'game:the first saved hero' 'charselect:the saved heroes' 'selecthero:a new hero'
        'mainmenu:the main menu' 'gamelist:the TCP/IP games' 'credits:the credits'
        'cinematics:the cinematics' 'mapengine:the map engine test' 'guitest:the GUI playground'
        'monsters:the spawned monsters' 'blizzardintro:the intro'
        'game\:inventory:a game with this panel open' 'game\:character:the character panel'
        'game\:skilltree:the skill tree' 'game\:questlog:the quest log' 'game\:party:the party panel'
        'game\:escape:the escape menu' 'game\:showcase:every skill of a class'
    )
    _describe -V -t screens 'screen' screens
}

# game:<view>, once that much is typed (there are over 200)
_d2x_views() {
    [[ $PREFIX == game:* ]] || return 1
    local -a reply
    _d2x_matches views src/game/screen/game_start_view.c '\[GAME_START_VIEW_[A-Z0-9_]+\] = "([a-z0-9]+)"' || return 1
    compset -P 'game:'
    _wanted views expl 'game view' compadd -a reply
}

# app_screens[] of src/app/app_screens.c
typeset -ga _d2x_app_screens=(
    'trademark:the first screen' 'mainmenu:the main menu' 'multiplayer:its multiplayer menu'
    'tcpip:its TCP/IP menu' 'serverip:its host IP dialog' 'credits:the credits'
    'cinematics:the cinematics menu' 'blizzardintro:the Blizzard North video'
    'guitest:the GUI playground' 'selecthero:the hero creation' 'gamelist:the games of a dedicated server'
    'charselect:the character select' 'mapengine:the map engine test, mapengine\:<region>,<preset>'
    "game:the save directory's first hero, game\\:<view>"
)

_d2x_app_screen() {
    _d2x_views && return
    _describe -V -t screens 'screen' _d2x_app_screens
}

# reply = the scenes of -C: its own ones and the screens
_d2x_scenes_reply() {
    _d2x_matches scenes src/app/scenes.c '\[SCENE_[A-Z_]+\] = \{"([a-z_]+)", "([^"]*)"'
    reply=("${(@)reply//\: /\\: }" $_d2x_app_screens)
}

_d2x_scenes() {
    _d2x_views && return
    local -a reply scenes
    _d2x_scenes_reply
    scenes=('list:name them all' $reply)
    _describe -V -t scenes 'scene' scenes
}

_d2x_comma_scenes() {
    local -a reply
    [[ $PREFIX == *,* ]] && compset -P '*,'
    _d2x_views && return
    _d2x_scenes_reply
    _describe -V -t scenes 'scene' reply -q -S ,
}

# --- windows, devices and build dirs -------------------------------------------------------------

_d2x_pairs() {
    local -a pairs=({x11,glfw,sdl}:{gl4,gl3,gles3,vk})
    _wanted pairs expl 'window:device' compadd -- $pairs
}

_d2x_comma_pairs() {
    compset -P '*,'
    local -a pairs=({x11,glfw,sdl}:{gl4,gl3,gles3,vk})
    _wanted pairs expl 'window:device' compadd -q -S , -- $pairs
}

_d2x_build_dirs() {
    local REPLY
    _d2x_root || return 1
    local -a dirs=($REPLY/build*(N/:t))
    _wanted dirs expl 'build dir' compadd -- $dirs
}

# --- d2x.sh --------------------------------------------------------------------------------------

_d2x_first() {
    local -a commands=(
        'menu:the menu (play, tools, build)' 'tools:list the tools' 'tool:run a tool'
        'build:configure and build d2x' 'help:print the help'
    )
    _describe -V -t commands 'command' commands
    _d2x_play_word
}

_d2x_play_word() {
    _d2x_screens
    _d2x_pairs
}

_d2x() {
    local REPLY
    case $words[2] in
        tool)
            _d2x_root || return 1
            if (( CURRENT > 3 )); then
                local tool=${words[3]%.sh}
                (( $+functions[_d2x_tool_$tool] )) || { _files; return }
                words=("$REPLY/tools/$tool.sh" "${(@)words[4,-1]}")
                (( CURRENT -= 2 ))
                _d2x_tool_$tool
                return
            fi
            local -a tools=($REPLY/tools/*.sh(N:t:r) extract_mpq)
            _wanted tools expl 'tool' compadd -- $tools
            return ;;
        build)
            (( CURRENT > 3 )) && return 1
            local -a types=('release:the default' 'debug:the Debug build')
            _describe -t types 'build type' types
            _d2x_build_dirs
            return ;;
        tools|menu|help) return 1 ;;
    esac
    _arguments -S \
        '(-r --release -D --debug -b --build-dir)'{-r,--release}'[the newest Release build (the default)]' \
        '(-r --release -D --debug -b --build-dir)'{-D,--debug}'[the newest Debug build]' \
        '(-r --release -D --debug -b --build-dir)'{-b,--build-dir}'[this build dir]:build dir:_d2x_build_dirs' \
        '(-s --screen)'{-s,--screen}'[the screen to start on]:screen:_d2x_screens' \
        '(-w --window)'{-w,--window}'[the gfx window]:window:(x11 glfw sdl)' \
        '(-x --device)'{-x,--device}'[the gfx device]:device:(gl4 gl3 gles3 vk)' \
        '(-d --data)'{-d,--data}'[the MPQ dir]:dir:_files -/' \
        '(-S --saves)'{-S,--saves}'[the dir of the saved heroes]:dir:_files -/' \
        '(-j --join)'{-j,--join}'[join a TCP/IP host with the first hero]:host:_hosts' \
        '(-l --log-level)'{-l,--log-level}'[the log level]:level:((0\:none 1\:error 2\:warning 3\:info 4\:more 5\:debug))' \
        '(-n --show-cmd)'{-n,--show-cmd}'[print the command only]' \
        '(- *)'{-m,--menu}'[the menu]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:command, screen or window\:device:_d2x_first' \
        '*:screen or window\:device:_d2x_play_word'
}

custom_completion_script _d2x my_scripts/2025/d2x.sh

# --- the game (src/app/args.c, Go's flag rules: -name value, -name=value, --name) ----------------

_d2x_log_level=':level:((0\:none 1\:fatal 2\:error 3\:warning 4\:"info (the default)" 5\:debug))'

_d2x_app() {
    _arguments \
        '-screen=[start in a screen]:screen:_d2x_app_screen' \
        '-w=[the gfx window backend]:window:_gfx_windows' \
        '-x=[the gfx device backend]:device:_gfx_devices jkg' \
        '-p=[the MPQ dir (beats D2X_DATA)]:dir:_files -/' \
        "-l=[the log level]$_d2x_log_level" \
        '-C=[render a scene, save a PNG and exit]:scene:_d2x_scenes' \
        '-F=[print frame statistics after this many frames and exit]:frames:(600 1200)' \
        '-profile=[profile the program (all but cpu need ENABLE_TRACY)]:profile:(cpu mem block goroutine trace thread mutex)' \
        '-convert=[turn a hero file into another format, with -to]:hero file:_files -g "*.(od2|d2s)"' \
        '-to=[where -convert writes (.od2 or .d2s)]:hero file:_files -g "*.(od2|d2s)"' \
        '-dedicated[start a dedicated server]' \
        "-players=[the dedicated server's max players]:players:(1 2 4 8)" \
        "-games=[how many games heroes may make on it (below 0\\: no list)]:games:" \
        "-difficulty=[the dedicated server's difficulty]:difficulty:((0\\:Normal 1\\:Nightmare 2\\:Hell))" \
        "-hardcore[the dedicated server's game is for hardcore heroes]" \
        "-classic[the dedicated server's game is for Classic heroes]" \
        "-cheats[its games take the terminal's game master commands]" \
        '(- *)-v[print the version]' \
        '(- *)-h[print the help]'
}
custom_completion_register _d2x_app d2x

# --- tools/ --------------------------------------------------------------------------------------

_d2x_tool_args() {
    _sh_argparse "$@" --window=_gfx_windows '--device=_gfx_devices jkg' --pair=_d2x_pairs --build-dir=_d2x_build_dirs
}

_d2x_tool_smoke() { _d2x_tool_args -a '1:window\:device:_d2x_pairs' }
_d2x_tool_fps_matrix() { _d2x_tool_args --pairs=_d2x_comma_pairs pairs=_d2x_comma_pairs --scene=_d2x_app_screen }
_d2x_tool_capture() { _d2x_tool_args --scenes=_d2x_comma_scenes }
_d2x_tool_generate_shaders() { _d2x_tool_args --shaders=_d2x_comma_shaders shaders=_d2x_comma_shaders }
_d2x_tool_bink_check() { _d2x_tool_args }
_d2x_tool_showcase() { _d2x_tool_args '--order=(tree random)' }
_d2x_tool_playthrough() { _d2x_tool_args '--act=(1 2 3 4 5 all)' 'act=(1 2 3 4 5 all)' }
_d2x_tool_gameplay() {
    _d2x_tool_args --gear=_d2x_gear --build=_d2x_builds --zone=_d2x_zones '--saves=_files -/'
}
_d2x_tool_netplay() {
    _d2x_tool_args '--class-a=(ama ass bar dru nec pal sor)' '--class-b=(ama ass bar dru nec pal sor)' \
        --zone=_d2x_zones '--buff=(Might Battle\ Orders Shout)'
}
_d2x_tool_run_tests() {
    _d2x_tool_args --suites=_d2x_comma_suites suites=_d2x_comma_suites \
        '--build-type=(Debug Release RelWithDebInfo)' '--log-level=(0 1 2 3 4 5)' \
        '--cmake-args=(-DENABLE_ASAN=ON)'
}

() {
    local tool
    for tool in smoke fps_matrix capture generate_shaders bink_check showcase playthrough gameplay netplay run_tests; do
        custom_completion_script _d2x_tool_$tool d2x/tools/$tool.sh
    done
}

# --- the small programs --------------------------------------------------------------------------

_d2x_tests() {
    _arguments \
        '(1)--suite[one suite]:suite:_d2x_suites' \
        '(- *)--list[print the suites]' \
        "-v[every case's result]" \
        "-l[the code under test logs at that level]$_d2x_log_level" \
        '--no-color[no colors]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(--suite)1:a part of suite.case:_d2x_suites'
}

_d2x_extract_mpq() {
    _arguments \
        '-o[the output dir (default ./output)]:dir:_files -/' \
        '-v[name each file]' \
        '-c[write no files, print mpq|name|size|crc32]' \
        '-n[the names from a file, for archives without a listfile]:names file:_files -g "*.txt"' \
        '-f[one file of the archive]:name:' \
        '(- *)-h[print the help]' \
        '1:MPQ archive:_files -g "*.(#i)mpq"'
}

_d2x_bink_dump() {
    _arguments \
        '-n[only the first frames]:frames:(50 500)' \
        '-y[write the frames as yuv420p]:yuv file:_files' \
        '-a[write the samples as f32le]:f32 file:_files' \
        "-cy[compare the frames with FFmpeg's]:yuv file:_files -g \"*.yuv\"" \
        "-ca[compare the samples with FFmpeg's]:f32 file:_files -g \"*.f32\"" \
        '-tol[the largest sample difference allowed]:difference:(1e-4)' \
        '(- *)-h[print the help]' \
        '1:Bink video:_files -g "*.bik"'
}

# d2x.sh tool extract_mpq
_d2x_tool_extract_mpq() { _d2x_extract_mpq }

custom_completion_register _d2x_tests d2x_tests
custom_completion_register _d2x_extract_mpq extract_mpq
custom_completion_register _d2x_bink_dump bink_dump
