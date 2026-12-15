# wow_cinema ({code_root_dir}/dev/wow/my_wow/c/wow_cinema): its options and movies.
# The shape is described in _lib.zsh; the options mirror src/app/cinema_args.c (wow_cinema -h).
#
#   ./wow_cinema <Tab>                       the movies (titles from their movie.json), tests last
#   ./wow_cinema 16_mage_vs_shaman_v -<Tab>  the options not given yet
#   ./wow_cinema -x <Tab>                    the devices this OS has (no d3d11 / d3d12 on Linux)
#   wow_cinema --post -grain,-<Tab>          the post passes, comma separated

typeset -g _wow_cinema_project=dev/wow/my_wow/c/wow_cinema
typeset -ga _wow_cinema_markers=(movies wow_cinema.conf.example)
# a movie.json's title is near its top: no more lines than these are read for it
typeset -gi _wow_cinema_title_lines=80

# --post's passes (post/post_params.c) and --gx-opt's render options (wow's client/gx/gx_opt.c)
typeset -ga _wow_cinema_post_passes=(
    dof motion_blur bloom grade vignette grain aberration radial flash letterbox haze shafts heat
    clouds lens blaze clouds_upsample key blaze_upsample blaze_depth neutral shake blaze_ease solid
)
typeset -ga _wow_cinema_gx_options=(
    fog wdl wdl_aabb mesh adt_aabb mcnk mcnk_aabb mclq mclq_aabb m2 m2_aabb m2_bones m2_lights
    m2_instanced m2_particles m2_collisions m2_ribbons wmo wmo_aabb wmo_lights wmo_portals
    wmo_liquids wmo_collisions skybox collisions taxi dyn_water ground_effect dyn_shadow
)

# The movies under <root>/movies: id and title, the films and the 00_ test scenes as two groups.
# Cached per root until the list of movies changes
_wow_cinema_movies() {
    local REPLY
    if ! custom_completion_root $_wow_cinema_project $_wow_cinema_markers; then
        _message 'movie (no wow_cinema dir with movies/ found)'
        return 1
    fi
    local root=$REPLY
    local key="wow_cinema|$root"
    local -a names=( $root/movies/*/movie.json(N:h:t) ) films=() tests=()
    local name title line ret=1
    local -i n
    if [[ ${_custom_completion_cache[$key]} != ${(j: :)names} ]]; then
        for name in $names; do
            title=
            n=0
            while (( n++ < _wow_cinema_title_lines )) && IFS= read -r line; do
                if [[ $line =~ '"title"[[:space:]]*:[[:space:]]*"([^"]*)"' ]]; then
                    title=$match[1]
                    break
                fi
            done < $root/movies/$name/movie.json
            if [[ $name == 00_* ]]; then
                tests+=("$name:${title:-test scene}")
            else
                films+=("$name:${title:-movie}")
            fi
        done
        _custom_completion_cache[$key]=${(j: :)names}
        _custom_completion_cache[$key|films]=${(pj:\n:)films}
        _custom_completion_cache[$key|tests]=${(pj:\n:)tests}
    fi
    films=( ${(f)_custom_completion_cache[$key|films]} )
    tests=( ${(f)_custom_completion_cache[$key|tests]} )
    _describe -t movies 'movie' films && ret=0
    _describe -t test-scenes 'test scene' tests && ret=0
    return ret
}

# Only what this OS has: x11 on Linux, win32 / d3d11 / d3d12 on Windows (msys / cygwin zsh)
_wow_cinema_devices() {
    local -a devices=('gl4:OpenGL 4' 'gl3:OpenGL 3' 'gles3:OpenGL ES 3' 'vk:Vulkan')
    [[ $OSTYPE == (msys|cygwin)* ]] && devices+=('d3d11:Direct3D 11' 'd3d12:Direct3D 12')
    _describe -t devices 'device' devices
}

_wow_cinema_windows() {
    local -a windows=()
    [[ $OSTYPE == linux* ]] && windows+=('x11:X11')
    [[ $OSTYPE == (msys|cygwin)* ]] && windows+=('win32:Win32')
    windows+=('glfw:GLFW' 'sdl:SDL')
    _describe -t windows 'window backend' windows
}

# A comma separated +name / -name list (--post, --gx-opt): the earlier parts kept, the last one
# completed. _wow_cinema_toggles <description> <names array> [first-part values...]
_wow_cinema_toggles() {
    local descr=$1 name
    local -a values=()
    local -a names=( ${(P)2} )
    shift 2
    (( $# )) && [[ $PREFIX != *,* ]] && values+=( ${^@}":$descr" )
    compset -P '*,'
    for name in $names; do
        values+=("-$name:$name off" "+$name:$name on")
    done
    _describe -t toggles $descr values -S ',' -q
}

_wow_cinema_post() { _wow_cinema_toggles 'post pass' _wow_cinema_post_passes all none }
_wow_cinema_gx_opt() { _wow_cinema_toggles 'render option' _wow_cinema_gx_options }

_wow_cinema_quality() {
    local -a values=('low:low' 'medium:medium' 'high:high (the default)' 'ultra:ultra')
    _describe -t qualities 'quality' values
}

_wow_cinema_resolution() {
    local -a values=('1920x1080:the default' '2560x1440:1440p' '3840x2160:4k' '1280x720:720p' '960x540:quarter 1080p')
    _describe -t resolutions 'resolution (WxH)' values
}

_wow_cinema_seconds() {
    local -a values=('0:the start' '10:10 s' '30:30 s' '60:1 min')
    _describe -t seconds 'seconds' values
}

_wow_cinema_volume() {
    local -a values=('0.5:half' '1:the default (about -21 LUFS)' '2:double' '4:the most')
    _describe -t volumes 'volume (0..4)' values
}

_wow_cinema_av_offset() {
    local -a values=('0:the default' '50:the sound 50 ms later' '100:the sound 100 ms later' '-50:the sound 50 ms earlier')
    _describe -t offsets 'ms' values
}

_wow_cinema_fps() {
    local -a values=('30:30 fps' '60:60 fps' '120:120 fps' '144:144 fps')
    _describe -t rates 'fps' values
}

_wow_cinema_capture() {
    local -a values=(
        '0\:60\:2:a PNG every 2 s of the first minute'
        '1,2.5:PNGs at 1 s and 2.5 s'
        '0\:10\:0.5:a PNG every 0.5 s of the first 10 s'
    )
    _describe -t times 'times ("1,2.5" or from:to:step)' values
}

_wow_cinema() {
    _arguments -s -S \
        '(-m --movie -a --all 1)'{-m+,--movie=}'[the movie (as the positional argument)]:movie:_wow_cinema_movies' \
        '(-a --all -m --movie 1)'{-a,--all}'[every movie in a row]' \
        '(-l --loop)'{-l,--loop}'[start over at the end instead of exiting]' \
        '(-s --start)'{-s+,--start=}'[start at that screen time]:seconds:_wow_cinema_seconds' \
        '(-c --clean)'{-c,--clean}'[recording run - no overlay, no authoring keys (Escape quits)]' \
        '(-n --no-music --music)--music[the music on (off by default)]' \
        '(-n --no-music --music)'{-n,--no-music}'[no music, every other sound plays (the default)]' \
        '--no-sound[no sound at all (no audio device is opened)]' \
        '--volume=[the master volume, 0..4 (default from wow_cinema.conf, else 1)]:volume:_wow_cinema_volume' \
        '--av-offset=[the delay of the sound after the picture (an OBS sync fix, default 0)]:ms:_wow_cinema_av_offset' \
        '--audio-out=[the sound of the movie mixed into a .wav as it plays]:wav file:_files -g "*.wav(-.)"' \
        '--trace=[the cast of every played frame into a text file]:trace file:_files' \
        '(-q --quality)'{-q+,--quality=}'[low, medium, high (default), ultra]:quality:_wow_cinema_quality' \
        '--post=[the post passes - all (default), none, +name / -name, comma separated]:post passes:_wow_cinema_post' \
        '(-x --device)'{-x+,--device=}'[the gfx device (default per OS)]:device:_wow_cinema_devices' \
        '--gx-opt=[the render options of wow on / off - +name / -name, comma separated]:render options:_wow_cinema_gx_opt' \
        '(-w --window)'{-w+,--window=}'[the window backend (default per OS)]:window backend:_wow_cinema_windows' \
        '(-r --resolution)'{-r+,--resolution=}'[the window size (default 1920x1080)]:resolution:_wow_cinema_resolution' \
        '(-W --windowed)'{-W,--windowed}'[a window instead of borderless fullscreen]' \
        '(-p --path)'{-p+,--path=}'[the TBC game install (default WOW_DATA, else per OS)]:game dir:_files -/' \
        '(-f --fps)'{-f+,--fps=}'[a fixed step rate, one step a frame (default the rate of the display)]:fps:_wow_cinema_fps' \
        '(-R --realtime)'{-R,--realtime}'[real elapsed time instead of the fixed step (a preview)]' \
        '--no-vsync[no vsync (with -b the frame cost, not the rate of the display)]' \
        '(-C --capture)'{-C+,--capture=}'[step to each screen time and save a PNG]:capture times:_wow_cinema_capture' \
        '--out=[the capture dir (default captures/<movie id>)]:capture dir:_files -/' \
        '(-b --benchmark)'{-b,--benchmark}'[play once, print the min, avg and 1-percent-low fps per shot]' \
        '--profile[time the phases of the frame, printed at the end]' \
        '--profile-gpu[--profile with the work of the GPU in each phase]' \
        '--check[validate the movie file(s) and exit (no window, no game data)]' \
        '--seeds[print the effective seed of every random event and exit]' \
        '(- 1 *)'{-h,--help}'[the help]' \
        '(-m --movie -a --all)1:movie:_wow_cinema_movies'
}

custom_completion_register _wow_cinema wow_cinema wow_cinema.exe
