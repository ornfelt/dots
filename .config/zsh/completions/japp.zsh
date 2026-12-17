# JA++ ({code_root_dir}/dev/cpp/japp, the fork), the Jedi Academy mod: its build.sh / clean.sh take
# plain words in any case and pass the rest of their switches to scons through env vars
# (PROJECT, TOOLS, ...); debug.sh starts an engine under gdb with JA++ loaded, the rest of the line
# the engine's (_idtech.zsh), with JA++'s own cvars.
#
#   ./build.sh <Tab>                release, debug, fastdebug, ...
#   ./debug.sh openjk.x86_64 +set <Tab>

_japp_build() {
    local -a words_specs=(
        'release:no debug info (the default)' 'debug:a debug build' 'fastdebug:debug info, optimized'
        'use_asan:the address sanitizer' 'force32:a 32-bit build' 'nosql:without MySQL (the default)'
        'nonotify:no desktop notifications' 'nocrashhandler:no crash handler' 'nogeoip:no GeoIP'
    )
    [[ ${words[1]:t} == build.sh ]] && words_specs+=('analyse:through scan-build')
    _word_options $words_specs
}

# the engine (default openjk), then its command line with JA++'s cvars
_japp_debug() {
    local root=${words[1]:a:h}
    if (( CURRENT == 2 )) && [[ $PREFIX != +* ]]; then
        _alternative 'engines:engine:(openjk openjk.x86_64 openjkded.x86_64)' 'files:engine:_files'
        return
    fi
    words=($words[1] "${(@)words[3,-1]}")
    (( CURRENT-- ))
    _idtech_args ja_mp $root game cgame ui
}

custom_completion_script _japp_build japp/build.sh japp/clean.sh
custom_completion_script _japp_debug japp/debug.sh
