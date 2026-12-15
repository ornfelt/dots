# gfx ({code_root_dir}/dev/x/gfx/gfx_dll/gfx and its copies in the apps' lib/gfx): what every gfx
# app takes, for the completion files of gfx apps (wow, wow_brawl, wow_cinema, wow_explorer, ...).
#
#   gfx_completion_specs [-s] [-X <devices to leave out, comma separated>] <name>...
#       reply = the _arguments specs of these gfx options: device (-x / --device), window
#       (-w / --window), resolution (-r / --resolution), windowed (-W / --windowed), no-vsync,
#       fullscreen; -s for a plain getopt app (no long options: wow, wow_explorer), which drops
#       the long-only ones. In the completion function:
#           local -a reply; gfx_completion_specs device window; _arguments ... $reply ...
#   _gfx_devices [device to leave out...] / _gfx_windows / _gfx_resolutions
#       the value functions, for an app that spells its options another way
#
# Only what gfx builds on this OS (its CMakeLists): x11 / jkg on Linux, win32 / d3d11 / d3d12 on
# Windows (msys / cygwin zsh). d3d9 and wayland (wl) are commented out of gfx's builds.

# gfx's devices in wow's order (client/app/gfx_backends.c: the first built is the default)
_gfx_devices() {
    local -a devices=('gl4:OpenGL 4' 'gl3:OpenGL 3')
    local excluded
    [[ $OSTYPE == (msys|cygwin)* ]] && devices+=('d3d11:Direct3D 11')
    devices+=('gles3:OpenGL ES 3' 'vk:Vulkan')
    if [[ $OSTYPE == (msys|cygwin)* ]]; then
        devices+=('d3d12:Direct3D 12')
    else
        devices+=('jkg:JKG (custom device)')
    fi
    for excluded in "$@"; do
        devices=( ${devices:#${excluded}:*} )
    done
    _describe -t gfx-devices 'gfx device' devices
}

_gfx_windows() {
    local -a windows=()
    if [[ $OSTYPE == (msys|cygwin)* ]]; then
        windows+=('win32:Native windows')
    else
        windows+=('x11:Native X.org')
    fi
    windows+=('glfw:GLFW library' 'sdl:SDL library')
    _describe -t gfx-windows 'gfx window' windows
}

_gfx_resolutions() {
    local -a values=('1920x1080:1080p' '2560x1440:1440p' '3840x2160:4k' '1600x900:900p' '1280x720:720p' '960x540:quarter 1080p')
    _describe -t resolutions 'resolution (WxH)' values
}

gfx_completion_specs() {
    local -i short=0
    local exclude= name
    while [[ $1 == -* ]]; do
        case $1 in
            -s) short=1; shift ;;
            -X) exclude=${2//,/ }; shift 2 ;;
            *) break ;;
        esac
    done
    reply=()
    for name in "$@"; do
        case $name in
            device)
                if (( short )); then
                    reply+=("-x+[the gfx device backend (default: the build first)]:device:_gfx_devices $exclude")
                else
                    reply+=('(-x --device)'{-x+,--device=}"[the gfx device backend (default: the build first)]:device:_gfx_devices $exclude")
                fi ;;
            window)
                if (( short )); then
                    reply+=('-w+[the gfx window backend (default: the build first)]:window:_gfx_windows')
                else
                    reply+=('(-w --window)'{-w+,--window=}'[the gfx window backend (default: the build first)]:window:_gfx_windows')
                fi ;;
            resolution)
                if (( short )); then
                    reply+=('-r+[the window size]:resolution:_gfx_resolutions')
                else
                    reply+=('(-r --resolution)'{-r+,--resolution=}'[the window size]:resolution:_gfx_resolutions')
                fi ;;
            windowed)
                if (( short )); then
                    reply+=('-W[a window instead of borderless fullscreen]')
                else
                    reply+=('(-W --windowed --fullscreen)'{-W,--windowed}'[a window instead of borderless fullscreen]')
                fi ;;
            no-vsync)
                (( short )) || reply+=('--no-vsync[no vsync]') ;;
            fullscreen)
                (( short )) || reply+=('(-W --windowed --fullscreen)--fullscreen[borderless fullscreen]') ;;
            *)
                print -u2 "_gfx.zsh: no gfx option '$name'" ;;
        esac
    done
}
