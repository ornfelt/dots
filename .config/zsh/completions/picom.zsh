# picom, the picom-animations fork ({code_root_dir}/dev/c/picom-animations): the options of
# src/options.c (longopts / shortopts and get_cfg's switch), with the values of config.c's parsers.
# Only for the fork's build or inside its checkout: the installed picom (/usr/bin/picom) is another
# version with other options, and keeps the plain file completion.
#
#   build/src/picom --animation-for-open-window <Tab>   none, auto, fly-in, zoom, ...
#   build/src/picom --blur-method <Tab>                 the blur algorithms
#   build/src/picom --config <Tab>                      the config files
#
# Left out: what the parser rejects or warns about as removed / deprecated (-n, -a, -s, -F, -z, -m,
# --menu-opacity, --clear-shadow, --refresh-rate, --sw-opti, --respect-prop-shadow, --logpath,
# --shadow-exclude-reg, --vsync-aggressive, --glx-swap-method, --glx-use-gpushader4) and -C / -G
# (removed, not in shortopts since the fork's 90ab20b).

typeset -g _picom_markers='src/picom.c src/options.c src/config.c'

# the conditions of the *-exclude / *-include / rule options
_picom_condition() {
    local -a examples=(
        "class_g = 'Firefox':a window class"
        "name = 'Picture-in-Picture':a window name"
        "window_type = 'dock':a window type (dock, menu, tooltip, notification, ...)"
        "_GTK_FRAME_EXTENTS@\\:c:a window with that property"
    )
    _describe -t conditions 'condition' examples
}

_picom_opacity_rule() {
    _message -e rules "OPACITY:CONDITION, e.g. 90:class_g = 'URxvt'"
}

_picom_animations() {
    local -a animations=(
        'none:no animation' 'auto:picked by the window' 'fly-in:fly in' 'zoom:zoom in'
        'squeeze:squeeze' 'slide-up:slide up' 'slide-down:slide down' 'slide-left:slide left'
        'slide-right:slide right' 'slide-in:slide in, for the workspace switch'
        'slide-out:slide out, for the workspace switch'
    )
    _describe -t animations 'animation' animations
}

_picom_fork() {
    _arguments -s -S \
        '(- *)'{-h,--help}'[print the help and exit]' \
        '(- *)--version[print the version and exit]' \
        '--config[use this config file]:config file:_files -g "*.conf(-.)"' \
        '(-b --daemon)'{-b,--daemon}'[daemonize]' \
        '(-c --shadow)'{-c,--shadow}'[client-side shadows on windows]' \
        '(-r --shadow-radius)'{-r+,--shadow-radius=}'[the blur radius of the shadows (default 12)]:radius:(6 12 20)' \
        '(-o --shadow-opacity)'{-o+,--shadow-opacity=}'[the opacity of the shadows (default .75)]:opacity:(0.5 0.75 1)' \
        '(-l --shadow-offset-x)'{-l+,--shadow-offset-x=}'[the left offset of the shadows (default -15)]:offset:(-15 -7 0)' \
        '(-t --shadow-offset-y)'{-t+,--shadow-offset-y=}'[the top offset of the shadows (default -15)]:offset:(-15 -7 0)' \
        '--shadow-red=[the red of the shadows (0.0 - 1.0)]:red:(0 0.5 1)' \
        '--shadow-green=[the green of the shadows (0.0 - 1.0)]:green:(0 0.5 1)' \
        '--shadow-blue=[the blue of the shadows (0.0 - 1.0)]:blue:(0 0.5 1)' \
        '--shadow-color=[the shadow color as hex (#000000)]:color:(\#000000 \#1d2021)' \
        '*--shadow-exclude=[no shadows on the windows that match]:condition:_picom_condition' \
        '--shadow-ignore-shaped[no shadows on shaped windows]' \
        '*--clip-shadow-above=[clip the shadows of the windows below those that match]:condition:_picom_condition' \
        '--xinerama-shadow-crop[crop the shadows of a window to its monitor]' \
        '(-f --fading)'{-f,--fading}'[fade windows in and out]' \
        '(-I --fade-in-step)'{-I+,--fade-in-step=}'[the opacity change per step when fading in (default 0.028)]:step:(0.028 0.03 0.05)' \
        '(-O --fade-out-step)'{-O+,--fade-out-step=}'[the opacity change per step when fading out (default 0.03)]:step:(0.03 0.05)' \
        '(-D --fade-delta)'{-D+,--fade-delta=}'[the ms between the steps of a fade (default 10)]:ms:(4 5 10)' \
        '--no-fading-openclose[no fading when windows open or close]' \
        '--no-fading-destroyed-argb[no fading of destroyed ARGB windows with a WM frame]' \
        '*--fade-exclude=[no fading of the windows that match]:condition:_picom_condition' \
        '(-i --inactive-opacity)'{-i+,--inactive-opacity=}'[the opacity of inactive windows (0.1 - 1.0)]:opacity:(0.8 0.9 1)' \
        '--active-opacity=[the opacity of the active window (0.1 - 1.0)]:opacity:(0.9 1)' \
        '(-e --frame-opacity)'{-e+,--frame-opacity=}'[the opacity of title bars and borders (0.1 - 1.0)]:opacity:(0.7 0.9 1)' \
        '--inactive-opacity-override[the inactive opacity overrides _NET_WM_WINDOW_OPACITY]' \
        '--inactive-dim=[dim inactive windows (0.0 - 1.0)]:dim:(0.1 0.2)' \
        '--inactive-dim-fixed[a fixed dim, whatever the window opacity]' \
        '*--opacity-rule=[the opacity of the windows that match]:rule:_picom_opacity_rule' \
        '--max-brightness=[dim the windows brighter than this (0.0 - 1.0)]:brightness:(0.9 1)' \
        '*--invert-color-include=[invert the color of the windows that match]:condition:_picom_condition' \
        '--animations[animate window moves and resizes]' \
        '--animation-stiffness=[the stiffness of the animations]:stiffness:(100 200 300)' \
        '--animation-dampening=[the dampening of the animations]:dampening:(20 25 30)' \
        '--animation-window-mass=[the mass of the animated windows]:mass:(0.5 1)' \
        '--animation-clamping[no overshoot]' \
        '--animation-for-open-window=[the animation of a window that opens]:animation:_picom_animations' \
        '--animation-for-transient-window=[the animation of a transient window that opens]:animation:_picom_animations' \
        '--animation-for-unmap-window=[the animation of a window that hides (default auto)]:animation:_picom_animations' \
        '--animation-for-workspace-switch-in=[the animation of the windows that come into view on a workspace switch (default auto)]:animation:_picom_animations' \
        '--animation-for-workspace-switch-out=[the animation of the windows that go out of view on a workspace switch (default auto)]:animation:_picom_animations' \
        '--animation-delta=[the time between the animation steps in ms (default 10)]:ms:(5 7 10 15)' \
        '--animation-force-steps[every animation step, even when the cpu is busy]' \
        '*--animation-exclude=[no animation of the windows that match]:condition:_picom_condition' \
        '--backend=[the backend]:backend:((xrender\:"the X Render backend" glx\:"OpenGL" xr_glx_hybrid\:"xrender painted, glx presented" dummy\:"no painting (debugging)"))' \
        '--experimental-backends[the new backends]' \
        '--opengl[the same as --backend glx]' \
        '--glx-no-stencil[no stencil buffer with glx]' \
        '--glx-no-rebind-pixmap[do not rebind pixmaps with glx]' \
        '--glx-fshader-win=[a custom GLSL fragment shader for windows]:shader:_files' \
        '(--no-vsync)--vsync[vsync]' \
        '(--vsync)--no-vsync[no vsync]' \
        '--vsync-use-glfinish[glFinish instead of glFlush for vsync with glx]' \
        '--xrender-sync-fence[X Sync fences between X Render and glx]' \
        '--blur-background[blur the background of semi-transparent or ARGB windows]' \
        '--blur-background-frame[blur the background of window frames too]' \
        '--blur-background-fixed[a fixed blur strength]' \
        '*--blur-background-exclude=[no blur behind the windows that match]:condition:_picom_condition' \
        '--blur-method=[the blur algorithm]:method:((none\:"no blur" kernel\:"the kernel of --blur-kern" box\:"box blur" gaussian\:"gaussian blur" dual_kawase\:"dual kawase" kawase\:"the same as dual_kawase"))' \
        '--blur-size=[the size of the blur kernel]:size:(3 5 7 12)' \
        '--blur-deviation=[the standard deviation of the gaussian blur]:deviation:(0.84 2 4)' \
        '--blur-strength=[the strength of the dual kawase blur (1 - 20)]:strength:(3 5 7 10)' \
        '--blur-kern=[a blur kernel (WIDTH,HEIGHT,ELE1,...) or a preset]:kernel:(3x3box 5x5box 7x7box 3x3gaussian 5x5gaussian 7x7gaussian)' \
        '--resize-damage=[grow (or shrink) the damaged region by this many pixels]:pixels:(0 2 -2)' \
        '--corner-radius=[the radius of the rounded window corners]:radius:(0 6 10 12)' \
        '*--rounded-corners-exclude=[no rounded corners on the windows that match]:condition:_picom_condition' \
        '--detect-rounded-corners[no shadow or frame opacity on rounded windows]' \
        '--detect-client-opacity[read _NET_WM_WINDOW_OPACITY of the client windows]' \
        '--detect-transient[group transient windows with their parent]' \
        '--detect-client-leader[group windows by their client leader]' \
        '--mark-wmwin-focused[windows without a client window are focused]' \
        '--mark-ovredir-focused[override-redirect windows are focused]' \
        '--use-ewmh-active-win[_NET_WM_ACTIVE_WINDOW decides the focused window]' \
        '*--focus-exclude=[windows that match are always focused]:condition:_picom_condition' \
        '--no-ewmh-fullscreen[do not use _NET_WM_STATE_FULLSCREEN]' \
        '--unredir-if-possible[unredirect when a fullscreen opaque window covers the screen]' \
        '--unredir-if-possible-delay=[the ms before unredirecting]:ms:(0 100 500)' \
        '*--unredir-if-possible-exclude=[windows that match never unredirect]:condition:_picom_condition' \
        '*--paint-exclude=[never paint the windows that match]:condition:_picom_condition' \
        '--transparent-clipping[transparent windows clip the windows below them]' \
        '--force-win-blend[blend every window, as if it were transparent]' \
        '(--no-use-damage)--use-damage[repaint only the damaged regions]' \
        '(--use-damage)--no-use-damage[repaint the whole screen every frame]' \
        '--no-x-selection[do not take the X selection of the compositor]' \
        '--dbus[the D-Bus control interface]' \
        '--benchmark=[paint this many frames and exit]:frames:(100 1000)' \
        '--benchmark-wid=[the window to repaint in benchmark mode]:window id: ' \
        '--monitor-repaint[highlight the repainted areas (xrender)]' \
        '--show-all-xerrors[print every X error]' \
        '--log-level=[the log level (default warn)]:level:(trace debug info warn error)' \
        '--log-file=[log to this file]:log file:_files' \
        '--write-pid-path=[write the pid to this file (an absolute path)]:pid file:_files' \
        '--diagnostics[print diagnostic information and exit]' \
        '--debug-mode[render into a separate window]'
}

# the fork's build or a line inside its checkout; elsewhere picom keeps the files
_picom_launch() {
    local REPLY
    custom_completion_root -m dev/c/picom-animations ${=_picom_markers} || return 1
    _picom_fork "$@"
    return 0
}
custom_completion_launcher _picom_launch picom
