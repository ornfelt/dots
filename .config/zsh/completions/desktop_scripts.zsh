# keycast.sh (.keycast) shows the keys pressed, display_info.sh (.display_info) the displays,
# audio_helper.sh (.audio_helper) the audio setup, kill_nvim_servers.sh (.kill_nvim_servers) stops
# wezterm's nvim servers, check_installs.sh (.check_installs) compares dwm & co with their sources.
#
#   display_info.sh <Tab>           the connected outputs
#   audio_helper.sh test -t <Tab>   the test sounds

_keycast() {
    _arguments \
        '(-c --cmd 1)'{-c,--cmd=}'[the command, as the positional]:command:(start kill status)' \
        '(-C --corner)'{-C,--corner=}'[where the window is]:corner:(bottom-right bottom-left top-right top-left none)' \
        '--margin=[both margins]:pixels:(0 10 20 40)' \
        '--margin-x=[the gap to the side]:pixels:(0 10 20 40)' \
        '--margin-y=[the gap to the top or bottom]:pixels:(0 10 20 40)' \
        '(-H --height)'{-H,--height=}'[the window height, sets the font size]:pixels:(36 48 64)' \
        '(-W --width)'{-W,--width=}'[the window width]:pixels:(200 400)' \
        '(-n --max-chars)'{-n,--max-chars=}'[characters shown at a time]:count:(8 12 20)' \
        '--screen-size=[do not detect the screen size]:size:_gfx_resolutions' \
        '(-g --geometry)'{-g,--geometry=}'[the exact geometry (WxH+X+Y)]:geometry:' \
        '(-p --position)'{-p,--position=}'[with --corner none]:position:(top center bottom fixed)' \
        '(-s --font-size)'{-s,--font-size=}'[the font size]:size:(small medium large)' \
        '(-t --timeout)'{-t,--timeout=}'[seconds a key stays]:seconds:(1 2 5)' \
        '(-o --opacity)'{-o,--opacity=}'[the background opacity]:opacity:(0 0.5 0.8 1)' \
        '--bg-color=[the background color]:color:(black white)' \
        '--font-color=[the font color]:color:(white black)' \
        '(-k --key-mode)'{-k,--key-mode=}'[how keys are named]:mode:(composed translated keysyms raw)' \
        '(-m --mods-mode)'{-m,--mods-mode=}'[how modifiers are named]:mode:(normal emacs mac win)' \
        '(-l --log)'{-l,--log=}'[the log file]:log:_files' \
        '(-f --foreground)'{-f,--foreground}'[stay in this terminal]' \
        '(-y --yes)'{-y,--yes}'[install screenkey without asking]' \
        '(-d --debug)'{-d,--debug}'[print the commands only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-c --cmd)1:command:((start\:"start screenkey (the default)" kill\:"stop it (stop)" status\:"is it running"))'
}

_display_outputs() {
    local -a outputs=(/sys/class/drm/card*-*/status(N))
    local file
    local -a names=()
    for file in $outputs; do
        [[ $(<$file) == connected ]] && names+=(${${file:h:t}#card<->-})
    done
    _wanted outputs expl 'output' compadd -M 'm:{a-z}={A-Z}' -- $names
}

_display_info() {
    _arguments \
        '(-o --output 1)'{-o,--output=}'[this output, as the positional]:output:_display_outputs' \
        '(-a --all)'{-a,--all}'[every connected output]' \
        '(-b --backend)'{-b,--backend=}'[what is asked]:backend:((auto\:"the default" x11\:X11 wayland\:"the compositor" xrandr\:xrandr wlr\:wlr-randr sway\:swaymsg hypr\:hyprctl kde\:kscreen-doctor gnome\:Mutter))' \
        '(-c --case-sensitive)'{-c,--case-sensitive}'[match the output case sensitively]' \
        '(-j --json)'{-j,--json}'[json output]' \
        '(-d --debug)'{-d,--debug}'[print the commands only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-o --output)1:output:_display_outputs'
}

_audio_devices() {
    local -a devices=(default hw:0,0 plughw:0,0)
    devices+=(${${(f)"$(pactl list short sinks 2>/dev/null)"}/(#b)[0-9]##$'\t'([^$'\t']##)*/$match[1]})
    _wanted devices expl 'device' compadd -- $devices
}

_audio_helper() {
    _arguments \
        '(-b --backend)'{-b,--backend}'[the sound system]:backend:(auto alsa pulse pipewire)' \
        '(-D --device)'{-D,--device}'[the PCM or sink]:device:_audio_devices' \
        '(-c --channels)'{-c,--channels}'[test, record\: channels]:channels:(1 2 6 8)' \
        '(-r --rate)'{-r,--rate}'[test, record\: the sample rate]:hz:(44100 48000 96000)' \
        '(-t --type)'{-t,--type}'[test\: the sound]:sound:(auto speaker pink white wav tone bell)' \
        '(-f --freq)'{-f,--freq}'[test\: the frequency of the tone]:hz:(220 440 1000)' \
        '(-d --duration)'{-d,--duration}'[seconds of the tone or recording]:seconds:(1 3 5 10)' \
        '(-l --loops)'{-l,--loops}'[test\: repeats]:count:(1 2 3)' \
        '(-v --verbose)'{-v,--verbose}'[explain more, show every command]' \
        '(-a --all)'{-a,--all}'[the long lists too]' \
        '(--raw-also)--raw[the raw command output only]' \
        '(--raw)--raw-also[the raw output too]' \
        '(--debug --dry-run)'{--debug,--dry-run}'[print the commands only]' \
        '(--no-color)--color[colors]:when:(auto always never)' \
        '(--color)--no-color[no colors]' \
        '(- *)--version[print the version]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:command:((info\:"an overview" devices\:"the devices (list)" test\:"play a sound (play)" record\:"record and play back (mic)" mixer\:"the volumes (volume)" streams\:"the apps with sound (apps)" config\:"config files and settings" modules\:"the kernel side (kernel)" diagnose\:"health checks (doctor)" deps\:"the audio tools (tools)" help\:"print the help"))'
}

_kill_nvim_servers() {
    _arguments \
        '(-d --dir --state-dir 1)'{-d,--dir,--state-dir}'[the state dir, as the positional]:dir:_files -/' \
        '(-s --scope)'{-s,--scope}'[which servers]:scope:((all\:"every server (the default)" pane\:"the ones of a pane" pool\:"the pooled ones" orphans\:"whose wezterm is gone"))' \
        '(-i --instance)'{-i,--instance}'[only of this wezterm]:pid:_pids' \
        '(-p --pattern)'{-p,--pattern}'[the prefix of the server names]:prefix:(nvim-wez-)' \
        '(-k --keep-state-dir)'{-k,--keep-state-dir}'[keep the .pid and .lease files]' \
        '(-f --force)'{-f,--force}'[no confirmation]' \
        '(-n --dry-run --debug)'{-n,--dry-run,--debug}'[show what would be killed only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-d --dir --state-dir)1:state dir:_files -/'
}

_check_installs() {
    _arguments \
        '-d[detailed\: build the sources, compare every file]' \
        '(- *)-h[print the help]' \
        '*:program:(dwm dwmc dwmr dwmblocks dwmblocksc dwmblocksr dmenu)'
}

custom_completion_script _keycast my_scripts/2025/keycast.sh
custom_completion_script _display_info my_scripts/2025/display_info.sh
custom_completion_script _audio_helper my_scripts/audio_helper.sh
custom_completion_script _kill_nvim_servers my_scripts/2025/kill_nvim_servers.sh
custom_completion_script _check_installs my_scripts/check_installs.sh
