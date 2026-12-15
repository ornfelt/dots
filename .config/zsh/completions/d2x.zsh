# d2x.sh (.d2x): play d2x ({code_root_dir}/dev/c/d2x), run its tools, build it.
#
#   d2x.sh <Tab>                    the commands, the screens, the window:device pairs
#   d2x.sh tool <Tab>               the scripts in the repo's tools/

_d2x_screens() {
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

_d2x_pairs() {
    local -a pairs=({x11,glfw,sdl}:{gl4,gl3,gles3,vk})
    _wanted pairs expl 'window:device' compadd -- $pairs
}

_d2x_build_dirs() {
    local -a dirs=($code_root_dir/dev/c/d2x/build*(N/:t))
    _wanted dirs expl 'build dir' compadd -- $dirs
}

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
    case $words[2] in
        tool)
            (( CURRENT > 3 )) && { _files; return }
            local -a tools=($code_root_dir/dev/c/d2x/tools/*.sh(N:t:r) extract_mpq)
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
