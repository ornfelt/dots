# The scripts of the C projects of my_wow ({code_root_dir}/dev/wow/my_wow/c): wow, wow_brawl,
# wow_cinema, wow_client_new, wow_explorer, the wc_* trees and audit/, and the programs next to the
# clients (the test exes, wow_mp_live, image_diff, wow_cinema_catalogue, the shader compiler). The
# clients themselves are in wow.zsh, wow_brawl.zsh, wow_cinema.zsh and wow_explorer.zsh, whose
# helpers (scenes, maps, movies, post passes) are used here.
#
#   tools/capture.sh capture out --scenes <Tab>   the scenes of client/app/capture_scenes.c
#   tools/run_tests.sh <Tab>                      the test suites of tests/test_main.c
#   tools/map_matrix.sh nagrand_arena@<Tab>       the spawns of data/maps.json
#   tools/live.sh <Tab>                           the actions
#   shaders/generate_shaders.sh <Tab>             the shaders next to the script

# --- shared --------------------------------------------------------------------------------------

typeset -ga _wow_c_help_specs=(
    '--show-cmd[print the equivalent bash commands only]'
    '(- *)'{-h,--help}'[print the help]'
)
typeset -ga _wow_c_build_types=(Release Debug RelWithDebInfo)
typeset -ga _wow_c_build_specs=(
    '--build-dir[the build dir (default build)]:build dir:_files -/'
    "--build-type[the CMake build type]:build type:($_wow_c_build_types)"
)

# REPLY = the project of a script: the dir over tools/, tests/ and shaders*/, or the script's own
_wow_c_script_root() {
    REPLY=${words[1]:h}
    [[ ${REPLY:t} == (tools|tests|shaders*) ]] && REPLY=${REPLY:h}
}

# tests/test_main.c: extern const struct test_suite <name>_tests;
_wow_c_suites_read() {
    local line match mbegin mend
    reply=()
    for line in ${(M)${(f)"$(<$1)"}:#extern*test_suite*}; do
        [[ $line =~ 'test_suite ([a-z0-9_]+)_tests;' ]] && reply+=($match[1])
    done
    reply=(${(u)reply})
}

# _wow_c_suites [<root>]: the filter is a part of "suite::name" (_arguments may pass compadd's
# options instead of a root)
_wow_c_suites() {
    local REPLY
    local -a reply
    if [[ $1 == /* ]]; then REPLY=$1; else _wow_c_script_root; fi
    local file=$REPLY/tests/test_main.c
    [[ -r $file ]] || { _message 'part of suite::name'; return 1 }
    custom_completion_cached "wow_c suites $file" $file -- _wow_c_suites_read $file
    _wanted suites expl 'test suite (or a part of suite::name)' compadd -- $reply
}

# <window>:<device>, of what gfx builds on this OS
_wow_c_pairs() {
    if compset -P '*:'; then
        _gfx_devices jkg
    else
        _wanted windows expl 'gfx window' compadd -S ':' -q x11 glfw sdl
    fi
}

# a comma separated part: the earlier ones kept, the last one completed by <fn>
_wow_c_comma() { compset -P '*,'; "$@" }

# --- wow: build scripts --------------------------------------------------------------------------

_wow_c_rebuild_client() {
    local targets='client all'
    [[ $words[1] == */c/wow/* ]] && targets='client wow_tests image_diff wow_mp_live all'
    _arguments $_wow_c_build_specs $_wow_c_help_specs \
        '(1)--path[the project tree (default the script'"'"'s)]:project dir:_files -/' \
        "--target[the CMake target]:target:($targets)" \
        '(--no-clean)--clean[wipe the build dir first]' \
        '(--clean)--no-clean[an incremental build]' \
        '(--no-run)--run[run the client after the build]' \
        '(--run)--no-run[build only]' \
        '(--path)1:project dir:_files -/'
}

# the libs of the source's lib/ (default ../wow_client_new)
_wow_c_lib_names() {
    local REPLY
    _wow_c_script_root
    local -i at=${words[(I)--source]}
    local source=$REPLY:h/wow_client_new/lib
    (( at )) && source=${${(Q)words[at+1]}/#\~/$HOME}
    [[ -d $source/lib ]] && source+=/lib
    _runner_comma_list libs 'lib' ${^${(@)$(print -rl -- $source/*(N/:t))}}:
}

_wow_c_setup_libs() {
    _arguments $_wow_c_help_specs \
        '(1)--path[the project tree (default the script'"'"'s)]:project dir:_files -/' \
        '--source[copy the libs from here]:source dir:_files -/' \
        '--only[only these libs]:libs:_wow_c_lib_names' \
        '(--path)1:project dir:_files -/'
}

# the shader dir: --dir's, the script's own, else shaders/ of the project
_wow_c_shader_names() {
    local REPLY dir
    _wow_c_script_root
    local -i at=${words[(I)--dir]}
    if (( at )); then
        dir=${${(Q)words[at+1]}/#\~/$HOME}
    elif [[ ${words[1]:h:t} == shaders* ]]; then
        dir=${words[1]:h}
    else
        dir=$REPLY/shaders
    fi
    local -aU names=($dir/*.(vs|fs).gfx(|s)(N:t:r:r))
    (( $#names )) || { _message "shader (none in $dir)"; return 1 }
    _runner_comma_list shaders 'shader' ${^names}:
}

_wow_c_shader_names_or_dir() {
    _wow_c_shader_names
    [[ $PREFIX == *,* ]] || _files -/
}

# generate_all_shaders.sh and generate_shaders.sh of wow, wow_client_new and wow_explorer: what
# each takes differs
_wow_c_generate_shaders() {
    local script=$words[1]
    local -a specs=('(- *)'{-h,--help}'[print the help]' '*--only[only these shaders]:shaders:_wow_c_shader_names')
    if [[ $script == */c/wow/* ]]; then
        specs+=('(--dry-run --debug)--show-cmd[print the commands only]')
    fi
    specs+=('(--show-cmd --debug)--dry-run[print the commands only]' '(--show-cmd --dry-run)--debug[print the commands only]')
    [[ $script == */wow_client_new/* ]] || specs+=('--compiler[the shader compiler to run]:compiler:_files')
    if [[ ${script:t} == generate_all_shaders.sh ]]; then
        _arguments $specs \
            '--root[the project with the shader dirs (default the script'"'"'s)]:project dir:_files -/' \
            '*:shader or project dir:_wow_c_shader_names_or_dir'
    elif [[ ${script:h:t} == shaders* && $script == */c/wow/* ]]; then
        # the wrappers of tools/generate_shaders.sh give the dir themselves
        _arguments $specs '*:shaders:_wow_c_shader_names'
    else
        _arguments $specs \
            '--dir[the shader dir]:shader dir:_files -/' \
            '*:shader or shader dir:_wow_c_shader_names_or_dir'
    fi
}

# compile -t <type> -x <backends> -i <in> -o <out>: only the shader compiler of a tree here
_wow_c_compile() {
    local REPLY
    _script_completion_path $words[1]
    [[ $REPLY == */my_wow/c/* ]] || { _default "$@"; return }
    _arguments '-h[print the usage]' \
        '-t[the shader type]:type:((vs\:"vertex shader" fs\:"fragment shader"))' \
        '-x[the backends]:backends:_wow_c_compile_backends' \
        '-i[the input]:shader source:_files -g "*.gfxs"' \
        '-o[the output]:output file:_files -g "*.gfx"'
}

_wow_c_compile_backends() {
    _runner_comma_list backends 'backend' gl3: gl4: gles3: vk: d3d9: d3d11:
}

# sync_gfx.sh / sync_libwow.sh [true]
_wow_c_sync_lib() {
    _arguments '1:reverse:((false\:"the source into this project (the default)" true\:"this project'"'"'s lib back into the source"))'
}

# --- wow: tools ----------------------------------------------------------------------------------

_wow_c_scenes() { compset -P '*,'; _wow_capture_scenes }

typeset -ga _wow_c_capture_specs=(
    '--build-dir[the build dir (default build)]:build dir:_files -/'
    '(1)--binary[another client binary (the reference build)]:client binary:_files'
    '--data[the game install]:game dir:_files -/'
    '--scenes[only these scenes, comma separated]:scenes:_wow_c_scenes'
    '*--pair[the window and the device]:window\:device:_wow_c_pairs'
)

_wow_c_capture() {
    local -a commands=(
        'list:the scenes' 'capture:every scene into a dir' 'baseline:capture into captures/baseline'
        'diff:capture and diff against the baseline' 'selfcheck:two captures must match'
        'compare:diff two capture dirs, no capture'
    )
    _arguments ${_wow_c_capture_specs/#\(1\)/} $_wow_c_help_specs \
        '--dir[the output dir]:output dir:_files -/' \
        '--fail[fail over this mean error]:mean error:(1.0 2.0 5.0)' \
        '--no-build[do not build first]' \
        '1:command:{_describe -V -t commands "command" commands}' \
        '2:capture dir:_files -/' \
        '3:capture dir to compare with:_files -/'
}

_wow_c_fps_matrix() {
    _arguments $_wow_c_capture_specs $_wow_c_help_specs \
        '--label[the label of the rows]:label:(new ref)' \
        '--frames[the frames a run]:frames:(300 1000 3000)' \
        '--out[the CSV the rows are added to]:CSV:_files -g "*.csv"' \
        '(--binary)1:client binary:_files'
}

# a character's SQL file: save's, diff's and restore's
_wow_c_char_snapshot() {
    _arguments $_wow_c_help_specs \
        '--host[the database server]:host:_hosts' \
        '--user[the database user]:user:' \
        '--password[the database password]:password:' \
        '--db[the characters database]:database:(tbccharacters characters)' \
        '--char[the character (default Jonas)]:character:' \
        '(2)--file[the snapshot]:SQL file:_files -g "*.sql"' \
        '1:action:((save\:"dump the rows" diff\:"what changed since" restore\:"put the changed tables back (offline only)"))' \
        '(--file)2:SQL file:_files -g "*.sql"'
}

typeset -ga _wow_c_live_actions=(
    'start:start the client, it stays in the world' 'wait:until it is in the world (or a state)'
    'state:the state it is in' 'helper:define the chat print helper P(...)'
    'chat:a chat line' 'ask:a Lua expression'"'"'s value' 'key:keys (xdotool names)'
    'keydown:hold a key' 'keyup:let a key go' 'keycode:raw X keycodes'
    'move:move the pointer' 'nudge:move the pointer by steps' 'click:click' 'drag:drag'
    'scroll:the mouse wheel' 'shot:a screenshot' 'stop:stop the client'
)
typeset -ga _wow_c_live_options=(--build-dir --identity --host --pair --stay)
typeset -ga _wow_c_live_args=(
    'ask|Lua expression|expected value' 'chat|chat line' 'keycode|keycode[+keycode...]|seconds held'
    'move|x|y' 'nudge|dx|dy|steps' 'click|x|y|button' 'drag|x0|y0|x1|y1|button' 'scroll||count'
    'shot|name|'
)

_wow_c_live_states() { _wanted states expl 'client state' compadd login loading framexml world }

# the args of live.sh's actions; the options stand before or after the action
_wow_c_live() {
    local action= word
    local -a given=() args
    local -i i
    for (( i = 2; i < CURRENT; i++ )); do
        word=$words[i]
        if (( ${_wow_c_live_options[(Ie)$word]} )); then
            (( i++ ))
        elif [[ $word != --* ]]; then
            if [[ -z $action ]] && (( ${_wow_c_live_actions[(I)${(L)word}:*]} )); then
                action=${(L)word}
            elif [[ -n $action ]]; then
                given+=($word)
            fi
        fi
    done
    if [[ $PREFIX == --* ]] || (( ${_wow_c_live_options[(Ie)$words[CURRENT-1]]} )) || [[ -z $action ]]; then
        _arguments $_wow_c_help_specs \
            '--build-dir[the build dir (default build)]:build dir:_files -/' \
            '--identity[the login (WOW_USER, WOW_PASS, WOW_CHAR)]:identity file:_files' \
            '--host[the realm server]:realm server:_wow_realm_hosts' \
            '--pair[the window and the device]:window\:device:_wow_c_pairs' \
            '--stay[seconds in the world]:seconds:(300 900 3600)' \
            '--any-state[send or shoot whatever the state]' \
            '--sound[with sound (silent by default)]' \
            '1:action:{_describe -V -t actions "action" _wow_c_live_actions}' '*: :_message "argument"'
        return
    fi
    local -i n=$(( $#given + 1 ))
    case $action:$n in
        wait:1|shot:2) _wow_c_live_states ;;
        scroll:1) _wanted directions expl 'direction' compadd up down ;;
        key:*|keydown:*|keyup:*)
            _wanted keys expl 'key (xdotool name)' compadd Return Escape Tab space BackSpace \
                Up Down Left Right shift ctrl alt {F1..F12} ;;
        *)
            args=("${(@s:|:)${(M)_wow_c_live_args:#$action\|*}}")
            [[ -n $args[n+1] ]] && _message -e values $args[n+1] ;;
    esac
}

_wow_c_live_walk() {
    if [[ $PREFIX != -* && ${words[(I)(gps|to|trace)]} -gt 0 ]]; then
        local -i at=${words[(I)(gps|to|trace)]}
        case $words[at]:$(( CURRENT - at )) in
            gps:*) ;;
            trace:1) _message -e values 'count' ;;
            trace:2) _message -e values 'seconds between' ;;
            to:*) _message -e values "${${(s: :):-y x}[(CURRENT - at) % 2 + 1]} (server coordinates)" ;;
        esac
        return
    fi
    _arguments $_wow_c_help_specs \
        '--build-dir[the build dir (default build)]:build dir:_files -/' \
        '--key[the chat colour the OCR keys on]:colour:((magenta\:"the default" cyan\:"purple scenery (Eye of the Storm)"))' \
        '1:action:((gps\:"position and the server'"'"'s floor" to\:"walk to x y pairs" trace\:"count readings, seconds between"))' \
        '*:build dir:_files -/'
}

typeset -ga _wow_c_mp_suites=(transport client world)

_wow_c_mp_live() {
    _arguments $_wow_c_help_specs \
        '(1)--build-dir[the game server build dir (default build_mp)]:build dir:_files -/' \
        '--host[the server]:host:_hosts' \
        "*--suite[only this suite]:suite:($_wow_c_mp_suites)" \
        '*--transport[only this transport]:transport:_wow_transports' \
        '--server-args[WcServer'"'"'s arguments, one quoted word]:arguments:("--world-db\ acore" "--world-db\ trinity")' \
        '--no-server[never start a server]' \
        '--no-build[do not build first]' \
        '(--build-dir)1:build dir:_files -/' \
        '*:: :_wow_c_mp_live_exe'
}

_wow_c_mp_live_exe() {
    _arguments \
        '(1)--host[the server]:host:_hosts' \
        '--port[the port, with one transport]:port:(7878 7879 7880)' \
        '*'{-T,--transport}'[the transport]:transport:_wow_transports' \
        '*'{-s,--suite}"[the suite]:suite:($_wow_c_mp_suites)" \
        '--mode[the gameplay mode]:mode:_wow_gameplay_modes' \
        '--map[the map id]:map id:_wow_map_ids' \
        '--bots[the bot count]:bots:(0 5 12)' \
        '--seconds[how long a suite runs]:seconds:(10 30 60)' \
        '--fight-seconds[how long the fight of the world suite is]:seconds:(30 60)' \
        '--expect-down[succeed when no server answers]' \
        '(-v --verbose)'{-v,--verbose}'[more output]' \
        $_wow_c_help_specs \
        '(--host)1:host:_hosts'
}

_wow_c_ref_build() {
    _arguments $_wow_c_help_specs \
        '(1)--dir[the dir of the copy and the build (default build/ref)]:dir:_files -/' \
        '--source[the wow_client_new tree]:source dir:_files -/' \
        "--build-type[the CMake build type (default Release)]:build type:($_wow_c_build_types)" \
        '--clean[start from a clean copy]' \
        '--no-build[only refresh the copy and apply the patch]' \
        '(--dir)1:dir:_files -/'
}

_wow_c_run_tests() {
    _arguments $_wow_c_build_specs $_wow_c_help_specs \
        '(1)--path[the project tree]:project dir:_files -/' \
        '--filter[only the tests whose suite\:\:name contains this]:filter:_wow_c_suites' \
        '--data[the game install]:game dir:_files -/' \
        '(--path)1:project dir:_files -/'
}

_wow_c_smoke() {
    _arguments $_wow_c_help_specs \
        '(1)--build-dir[the build dir (default build)]:build dir:_files -/' \
        '--identity[the login (WOW_USER, WOW_PASS, WOW_CHAR)]:identity file:_files' \
        '--data[the game install]:game dir:_files -/' \
        '--host[the realm server]:realm server:_wow_realm_hosts' \
        '--pair[the window and the device]:window\:device:_wow_c_pairs' \
        '--timeout[give up after]:seconds:(300 600)' \
        '--no-build[do not build first]' \
        '(--build-dir)1:build dir:_files -/'
}

_wow_c_image_diff() {
    _arguments '--a[the first image]:png:_files -g "*.png"' '--b[the second image]:png:_files -g "*.png"' \
        '--out[the difference image]:png:_files -g "*.png"' '--fail[fail over this mean error]:mean error:(1.0 2.0)' \
        '--show-cmd[print the command only]' '1:first png:_files -g "*.png"' '2:second png:_files -g "*.png"'
}

# wow_tests, wow_brawl_tests and wow_cinema_tests: [--list] [filter]
_wow_c_tests_exe() {
    local REPLY root
    case ${words[1]:t} in
        wow_tests*) root=wow ;;
        wow_brawl_tests*) root=wow_brawl ;;
        *) root=wow_cinema ;;
    esac
    custom_completion_root dev/wow/my_wow/c/$root tests/test_main.c && root=$REPLY
    _arguments '--list[the names only]' "1:filter: _wow_c_suites ${(q)root}"
}

# --- wow_brawl and wow_cinema --------------------------------------------------------------------

_wow_c_project_rebuild() {
    local -a run=('--run[run it after the build, its args one quoted word]:"args":')
    [[ $words[1] == */wow_cinema/* ]] && run=('--run[play after the build, one quoted word]:"args":_wow_cinema_movies')
    _arguments $_wow_c_build_specs $_wow_c_help_specs $run \
        '--clean[wipe the build dir first]' \
        '--no-tests[do not run the tests]' \
        '(--build-dir)1:build dir:_files -/'
}

_wow_c_project_tests() {
    _arguments $_wow_c_build_specs $_wow_c_help_specs \
        '(1)--filter[only the tests whose suite\:\:name contains this]:filter:_wow_c_suites' \
        '--list[list the tests only]' \
        '(--filter)1:filter:_wow_c_suites'
}

_wow_c_project_setup() {
    local -a nav=()
    [[ $words[1] == */wow_brawl/* ]] && nav=('--nav[make the nav data too]')
    _arguments $_wow_c_help_specs $nav \
        '(1)--build-dir[the build dir (default build)]:build dir:_files -/' \
        '--force-libs[make wow'"'"'s lib/ again]' \
        '(--build-dir)1:build dir:_files -/'
}

# tools/scripts/*.txt
_wow_brawl_scripts() {
    local REPLY
    _wow_c_script_root
    local -a scripts=($REPLY/tools/scripts/*.txt(N))
    [[ $REPLY == $PWD ]] && scripts=(${scripts#$PWD/})
    _wanted scripts expl 'input script' compadd -M 'r:|/=* r:|=*' -- $scripts
    _files -g '*.txt'
}

_wow_brawl_capture_sh() {
    _arguments $_wow_c_build_specs $_wow_c_help_specs \
        '(1)--name[the name of the captures]:name:' \
        '--times[PNGs at these seconds]:seconds, comma separated:(3 3,6 6,18,28)' \
        '--game-args[more wow_brawl args, one quoted word]:"args":' \
        '--resolution[the window size]:resolution:_gfx_resolutions' \
        '--timeout[give up after]:seconds:(120 240)' \
        '--bench[measure this long]:seconds:(15 30)' \
        '--borderless[borderless fullscreen]' \
        '(--name)1:name of the captures:'
}

# data/maps.json: the spawns of a map, "<map>@" typed before them
_wow_brawl_map_spawns() {
    local REPLY line inside=0 match mbegin mend
    local map=${(L)${PREFIX%@*}##*,}
    local -a spawns=()
    compset -P '*@'
    custom_completion_root $_wow_brawl_project $_wow_brawl_markers || return 1
    for line in "${(@f)$(<$REPLY/data/maps.json)}"; do
        if [[ $line =~ '"key": *"([^"]+)".*"id":' ]]; then
            [[ ${(L)match[1]} == $map ]] && inside=1 || inside=0
        elif (( inside )) && [[ $line =~ '"key": *"([^"]+)", *"name": *"([^"]+)"' ]]; then
            spawns+=("$match[1]:$match[2]")
        fi
    done
    _describe -t spawns "spawn of $map" spawns
}

_wow_brawl_matrix_maps() {
    if [[ ${PREFIX##*,} == *@* ]]; then
        _wow_brawl_map_spawns
    else
        _wow_c_comma _wow_brawl_maps
    fi
}

_wow_brawl_map_matrix() {
    _arguments $_wow_c_help_specs \
        '--build-dir[the build dir (default build)]:build dir:_files -/' \
        '--name[the matrix (captures/matrix_<name>)]:name:' \
        '*--maps[only these maps, map@spawn for a spawn]:maps:_wow_brawl_matrix_maps' \
        '--modes[the bot modes]:modes: _runner_comma_list modes mode monsters\: players\:' \
        '--mode[the game mode]:mode:(magic bow)' \
        '--long[the long look round (PNGs at 6, 18 and 28 s)]' \
        '--times[PNGs at these seconds]:seconds, comma separated:(4,10 6,18,28)' \
        '--script[the input script]:script:_wow_brawl_scripts' \
        '--timeout[give up after]:seconds:(120 240)' \
        '--game-args[more wow_brawl args, one quoted word]:"args":' \
        '--report-only[the table of an earlier matrix again]' \
        '*:maps:_wow_brawl_matrix_maps'
}

_wow_brawl_nav_data() {
    _arguments $_wow_c_help_specs \
        '(1)--out[the output dir (default cache/nav)]:dir:_files -/' \
        '--install[the game install]:game dir:_files -/' \
        '--extractors[the dir of the extractors]:dir:_files -/' \
        '--maps[only these map ids]:map ids: _wow_c_comma _wow_map_ids' \
        '--threads[the threads of the mmap generator]:threads:(1 2 4 8)' \
        '--tile[one tile of a map]:x,y:' \
        '--skip-maps[keep the maps]' \
        '--skip-vmaps[keep the vmaps]' \
        '--skip-mmaps[keep the mmaps]' \
        '--build-dll[build the TbcNav library first]' \
        '--force[make the mmaps again]' \
        '(--out)1:dir:_files -/'
}

_wow_cinema_audio_expect() {
    if compset -P '*:*:'; then _message -e values 'dBFS, or a ratio'
    elif compset -P '*:'; then _wanted kinds expl 'check' compadd -S ':' loud quiet dull
    else _message -e values 'time (s), then :kind:value'; fi
}

_wow_cinema_audio_check() {
    _arguments $_wow_c_help_specs \
        '(1)--movie[the movie]:movie:_wow_cinema_movies' \
        '--window[seconds a row]:seconds:(0.25 0.5 1)' \
        '--from[the first row]:seconds:' \
        '--to[the last row]:seconds:' \
        '*--expect[a check]:time\:kind\:value:_wow_cinema_audio_expect' \
        '--no-render[measure the last render again]' \
        '--build-dir[the build dir (default build)]:build dir:_files -/' \
        '(--movie)1:movie:_wow_cinema_movies'
}

_wow_cinema_audio_report() {
    _py_argparse '--file=_files -g "*.wav"' '--expect=_wow_cinema_audio_expect' 'wav=_files -g "*.wav"'
}

_wow_cinema_benchmark() {
    _arguments $_wow_c_help_specs \
        '(1)--movie[the movie (default every film)]:movie:_wow_cinema_movies' \
        '--devices[the devices]:devices: _wow_c_comma _gfx_devices jkg' \
        '--size[the size]:size:_gfx_resolutions' \
        '--windowed[a window, not borderless]' \
        '--no-vsync[without vsync\: the cost of a frame]' \
        '--post[post passes on and off]:passes:_wow_cinema_post' \
        '(--profile-gpu)--profile[the CPU cost of each part]' \
        '(--profile)--profile-gpu[the GPU cost of each part (gl4, d3d11)]' \
        '--build-dir[the build dir (default build)]:build dir:_files -/' \
        '(--movie)1:movie:_wow_cinema_movies'
}

_wow_cinema_capture_sh() {
    _arguments $_wow_c_help_specs \
        '(1)--movie[the movie]:movie:_wow_cinema_movies' \
        '(--times)--every[a PNG every]:seconds:(0.25 0.5 1 2)' \
        '(--every)--times[these times only]:times:_wow_cinema_capture' \
        '--device[the device]:device: _gfx_devices jkg' \
        '--size[the size]:size:_gfx_resolutions' \
        '--post[post passes on and off]:passes:_wow_cinema_post' \
        '--quality[the quality tier]:quality:_wow_cinema_quality' \
        '--out[the output dir]:dir:_files -/' \
        '--no-sheet[no contact sheets]' \
        '--build-dir[the build dir (default build)]:build dir:_files -/' \
        '(--movie)1:movie:_wow_cinema_movies'
}

_wow_cinema_queries() {
    local -a kinds=(
        'spell\::a spell id (a bare number too)' 'visual\::a SpellVisual id' 'kit\::a SpellVisualKit id'
        'name\::the Spell.dbc rows named like it' 'model\::the effect models named like it'
        'path\::a model path' 'display\::a CreatureDisplayInfo id' 'list\::the files a glob matches'
        'blp\::a texture, written as a PNG' 'm2\::a model'"'"'s parts'
    )
    _describe -V -t queries 'query' kinds -S ''
}

_wow_cinema_catalogue_sh() {
    _arguments $_wow_c_build_specs $_wow_c_help_specs \
        '--list[the curated list (default docs/spells_list.txt)]:list:_files -g "*.txt"' \
        '--out[the markdown (default docs/spells.md)]:markdown:_files -g "*.md"' \
        '--path[the game install]:game dir:_files -/' \
        '*--query[a query]:query:_wow_cinema_queries' \
        '*:query:_wow_cinema_queries'
}

_wow_cinema_catalogue_exe() {
    _arguments $_wow_c_help_specs \
        '--list[the curated list]:list:_files -g "*.txt"' \
        '(-o --out)'{-o,--out}'[the markdown]:markdown:_files -g "*.md"' \
        '(-p --path)'{-p,--path}'[the game install]:game dir:_files -/' \
        '*:query:_wow_cinema_queries'
}

# --- audit/, the root scripts and validate_shaders.py ---------------------------------------------

# the add_bool(parser, "name", <default>, "help") switches of the audit_*.py (--name / --no-name)
_wow_audit_switches_read() {
    local line match mbegin mend
    reply=()
    for line in ${(M)${(f)"$(<$1)"}:#*add_bool\(parser,*}; do
        [[ $line =~ 'add_bool\(parser, "([^"]+)", (True|False), "([^"]+)"' ]] || continue
        local name=$match[1] default=$match[2] text=${match[3]//:/\\:}
        if [[ $default == True ]]; then
            reply+=("--no-$name[not\\: $text]")
        else
            reply+=("--${name}[$text]")
        fi
    done
}

_wow_audit() {
    local -a reply specs
    custom_completion_cached "wow audit $words[1]" $words[1] -- _wow_audit_switches_read $words[1]
    specs=($reply)
    case ${words[1]:t} in
        audit_commit_check.py|audit_commit_stamp.py) specs+=('--metadata-dir[the metadata dir]:dir:_files -/') ;;
        audit_diff_gen.py) specs+=(
            '--diffs-dir[the output dir]:dir:_files -/'
            '--context[the context lines]:lines:(3 5 10)'
            '--diff-paths[the paths inside the patch]:paths:((mine\:"my repo'"'"'s (the default)" upstream\:"the upstream repo'"'"'s"))'
            '--diff-tool[what makes the hunks]:tool:((difflib\:"the default" git\:"git diff --no-index"))'
        ) ;;
        audit_rebuild_upstream.py) specs+=(
            '--downloads-dir[the dir the clone goes into]:dir:_files -/'
            '--check-script[audit_commit_check.py]:script:_files -g "*.py"'
            '--commit[another ref than the pinned one]:ref:'
            '--jobs[submodule clone jobs]:jobs:(1 4 8 16)'
        ) ;;
    esac
    [[ ${words[1]:t} == audit_rebuild_upstream.py ]] || specs+=(
        '--upstream-root[the upstream root (one project)]:dir:_files -/'
        '*--whitelist[a file with more whitelist patterns]:file:_files'
        '*--exclude[another file name glob to skip]:glob:'
    )
    _arguments $specs $_py_help_spec \
        '(1)--project[the project]:project:(wow_client wc_clean_new all)' \
        '--code-root[instead of $code_root_dir]:dir:_files -/' \
        '(--project)1:project:(wow_client wc_clean_new all)'
}

# the project dirs of the cwd
_wow_audit_cleanup() {
    _arguments '(1)'{-h,--help}'[print the help]' '(-h --help)1:project:_files -/'
}

_wow_audit_restore_ws() { _py_argparse '--path=_files' '--repo=_files -/' '--source=(HEAD)' 'paths=_files' }

_wow_c_validate_shaders() {
    _py_argparse '--base-dir=_files -/' '--file=_files -g "*.gfx"'
}

# cd_and_print.sh <language>
_wow_cd_and_print() {
    _arguments '1:language:((c\:"wc_clean'"'"'s client" cpp\:"tbc (c++)" cs\:"tbc (c#)" go\:tbc java\:tbc python\:"tbc (py)" rust\:"tbc (rs)"))'
}

# --- what runs them ------------------------------------------------------------------------------

custom_completion_script _wow_c_rebuild_client c/{wow,wow_client_new}/rebuild_client.sh
custom_completion_script _wow_c_setup_libs c/wow/setup_libs.sh
custom_completion_script _wow_c_generate_shaders c/{wow,wow_client_new,wow_explorer}/generate_all_shaders.sh \
    c/wow/tools/generate_shaders.sh c/{wow,wow_client_new}/shaders{,_vk,_d3}/generate_shaders.sh \
    c/wow_explorer/generate_shaders.sh
custom_completion_script _gfx_generate_shaders c/wc_clean_new/shaders{,_vk,_d3}/generate_shaders.sh \
    c/wc_simple/shaders{,_vk,_d3}/generate_shaders.sh c/wow_client/shaders/generate_shaders.sh
custom_completion_script _wow_c_sync_lib wow_client_new/sync_gfx.sh wow_client_new/sync_libwow.sh
custom_completion_script _wow_c_capture c/wow/tools/capture.sh
custom_completion_script _wow_c_char_snapshot c/wow/tools/char_snapshot.sh
custom_completion_script _wow_c_fps_matrix c/wow/tools/fps_matrix.sh
custom_completion_script _wow_c_live c/wow/tools/live.sh
custom_completion_script _wow_c_live_walk c/wow/tools/live_walk.sh c/wow/tools/live_walk.py
custom_completion_script _wow_c_mp_live c/wow/tools/mp_live.sh
custom_completion_script _wow_c_ref_build c/wow/tools/ref_build.sh
custom_completion_script _wow_c_run_tests c/wow/tools/run_tests.sh
custom_completion_script _wow_c_smoke c/wow/tools/smoke.sh
custom_completion_script _wow_c_project_rebuild c/{wow_brawl,wow_cinema}/tools/rebuild.sh
custom_completion_script _wow_c_project_tests c/{wow_brawl,wow_cinema}/tools/run_tests.sh
custom_completion_script _wow_c_project_setup c/{wow_brawl,wow_cinema}/tools/setup.sh
custom_completion_script _wow_brawl_capture_sh c/wow_brawl/tools/capture.sh
custom_completion_script _wow_brawl_map_matrix c/wow_brawl/tools/map_matrix.sh
custom_completion_script _wow_brawl_nav_data c/wow_brawl/tools/nav_data.sh
custom_completion_script _wow_cinema_audio_check c/wow_cinema/tools/audio_check.sh
custom_completion_script _wow_cinema_audio_report c/wow_cinema/tools/audio_report.py
custom_completion_script _wow_cinema_benchmark c/wow_cinema/tools/benchmark.sh
custom_completion_script _wow_cinema_capture_sh c/wow_cinema/tools/capture.sh
custom_completion_script _wow_cinema_catalogue_sh c/wow_cinema/tools/catalogue.sh
custom_completion_script _wow_audit c/audit/audit_{commit_check,commit_stamp,diff_gen,rebuild_upstream}.py
custom_completion_script _wow_audit_restore_ws c/audit/restore_ws_only.py
custom_completion_script _wow_audit_cleanup c/audit/cleanup_project.sh
custom_completion_script _wow_c_validate_shaders wc_clean_new/validate_shaders.py
custom_completion_script _wow_cd_and_print my_wow/cd_and_print.sh
# .zshrc's function around it (.mw)
custom_completion_register _wow_cd_and_print mw_cd

custom_completion_register _wow_c_tests_exe wow_tests wow_brawl_tests wow_cinema_tests
custom_completion_register _wow_c_mp_live_exe wow_mp_live
custom_completion_register _wow_c_image_diff image_diff
custom_completion_register _wow_cinema_catalogue_exe wow_cinema_catalogue
custom_completion_register _wow_c_compile compile
