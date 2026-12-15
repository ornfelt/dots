# The scripts behind the window managers' keys and bars, for running them by hand: brightness.sh,
# picom_trans.sh, show_keys.sh, lock_random.sh, autoplay_pause.sh, sysfetch.sh, qr_clip.sh,
# fzf_open.sh, spotify.sh, wm_mem.sh and its wm_mem_plot.py, emojiget.py, alternating_layouts.py,
# copy_command.py and dwm_keybinds.sh.
#
#   picom_trans.sh <Tab>            the steps, --all, --reset
#   wm_mem.sh -w <Tab>              the window managers it knows

# $1 = what a step changes; the steps start with + or -, which _arguments would take for options
_percent_steps() {
    local -a steps=(+5 -5 +10 -10 +20 -20)
    _wanted -V steps expl "$1, in %" compadd -- $steps
}

_screen_brightness() {
    (( CURRENT == 2 )) && _percent_steps 'change of the brightness'
}

_picom_trans() {
    local -a all=(
        '--all:every window, with the step after it' '--reset:every window back to picom.conf'
    )
    if (( CURRENT == 2 )); then
        _percent_steps 'change of the opacity of the focused window'
        _describe -t all 'all windows' all
    elif (( CURRENT == 3 )) && [[ $words[2] == --all ]]; then
        _percent_steps 'change of the opacity'
    fi
}

_show_keys() {
    _arguments \
        '1:window manager:((dwm\:"the running one of dwm, dwmc, dwmr" i3\:i3 hyprland\:"its config file"))' \
        '2:terminal (default wezterm):(wezterm alacritty st urxvt)'
}

_fzf_open() {
    _arguments '1:terminal:(st urxvt alacritty wezterm)'
}

# Its own options come first, the rest goes to i3lock (the image is the script's)
_lock_random() {
    local -a own=()
    if (( ! ${#${(@)words[2,CURRENT-1]}:#(--pause|--mute|--suspend)} )); then
        own=(
            '--pause[pause the music first]' '--mute[mute the volume first]'
            '--suspend[suspend once it is locked]'
        )
    fi
    _arguments $own \
        '(-n --nofork)'{-n,--nofork}'[i3lock\: do not fork after starting]' \
        '(-b --beep)'{-b,--beep}'[i3lock\: beep]' \
        '(-u --no-unlock-indicator)'{-u,--no-unlock-indicator}'[i3lock\: no unlock indicator]' \
        '(-c --color)'{-c,--color=}'[i3lock\: the color without an image]:rrggbb:(000000 282828 ffffff)' \
        '(-t --tiling)'{-t,--tiling}'[i3lock\: tile the image]' \
        '(-p --pointer)'{-p,--pointer=}'[i3lock\: the mouse pointer]:pointer:(win default)' \
        '(-e --ignore-empty-password)'{-e,--ignore-empty-password}'[i3lock\: do not check an empty password]' \
        '(-f --show-failed-attempts)'{-f,--show-failed-attempts}'[i3lock\: show the failed attempts]' \
        '(-k --show-keyboard-layout)'{-k,--show-keyboard-layout}'[i3lock\: show the keyboard layout]'
}

_autoplay_pause() {
    _arguments '--status[print paused or running, change nothing]'
}

_sysfetch() {
    _arguments '--print[print it here instead of a notification]'
}

_qr_clip() {
    _message 'text (default: the clipboard)'
}

_spotify_block() {
    _arguments '*:format:(%artist% %title% %album%)'
}

# wm_mem.sh's arrays of process names, wms=(...) and bars=(...), over several lines
_wm_mem_names_read() {
    local text=$(<$1)
    text=${text#*$'\n'$2=\(}
    reply=(${=text%%\)*})
}

# _wm_mem_names <wms|bars>
_wm_mem_names() {
    local -a reply
    local script=${words[1]:h}/wm_mem.sh
    [[ -r $script ]] && custom_completion_cached "wm_mem $1 $script" $script -- _wm_mem_names_read $script $1
    [[ $1 == bars ]] && reply=(none $reply)
    _wanted names expl 'process name or pid' compadd -- $reply
}

_wm_mem() {
    _arguments \
        '(-p --plot)'{-p,--plot}'[live timecharts]' \
        '(-w --wm 2)'{-w,--wm}'[this window manager]:wm: _wm_mem_names wms' \
        '(-b --bar)'{-b,--bar}'[this bar, or none]:bar: _wm_mem_names bars' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:seconds between samples:(1 2 5 10 30)' \
        '2:wm: _wm_mem_names wms'
}

_wm_mem_plot() {
    _arguments \
        '(-i --interval)'{-i+,--interval=}'[between samples (default 5)]:seconds:(1 2 5 10 30)' \
        '(-w --wm)'{-w+,--wm=}'[this window manager]:wm: _wm_mem_names wms' \
        '(-b --bar)'{-b+,--bar=}'[this bar, or none]:bar: _wm_mem_names bars' \
        '--history=[samples kept per chart (default 2000)]:samples:(500 2000 5000)' \
        '--samples=[stop after this many (0 = no end)]:samples:(0 10 60)' \
        '(- *)'{-h,--help}'[print the help]'
}

_emojiget() {
    _arguments \
        '(-f --filter)'{-f+,--filter=}'[only names with this text]:text:' \
        '(-l --limit)'{-l+,--limit=}'[at most this many (0 = all)]:count:(0 10 50)' \
        '(-N --no-name)'{-N,--no-name}'[the emojis only]' \
        '(-w --wipe)'{-w,--wipe}'[delete the cached emoji files]' \
        '(-c --lower-case)'{-c,--lower-case}'[lower case output]' \
        '(-i --input)'{-i+,--input=}'[a file with more lines]:file:_files' \
        '(- *)'{-h,--help}'[print the help]'
}

_alternating_layouts() {
    _arguments '-p+[write its pid to this file]:pid file:_files' '(- *)-h[print the help]'
}

# the keys of the commands dict: "key": 'command'
_copy_command_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^    "(([^"\\]|\\.)+)": ' ]] && reply+=(${match[1]//\\\"/\"})
    done
}

_copy_command() {
    local -a reply
    custom_completion_cached "copy_command $words[1]" $words[1] -- _copy_command_read $words[1]
    (( CURRENT == 2 )) && _wanted commands expl 'command' compadd -- $reply
}

_dwm_keybinds() {
    local -a modes=(
        'status:how many binds there are, per modifier and key'
        'markdown:write the binds to result.md here' 'key:the binds of one key'
    )
    case $CURRENT:$words[3] in
        2:*) _files -g '*.h(-.)'; _wanted help expl 'help' compadd -- help ;;
        3:*) [[ $words[2] == *.h ]] && _describe -t modes 'mode' modes ;;
        4:(markdown|md)) _wanted sort expl 'sorted' compadd -- sort ;;
        4:(key|k)) _message 'key, as in XK_<key>' ;;
    esac
}

custom_completion_script _screen_brightness my_scripts/brightness.sh
custom_completion_script _picom_trans my_scripts/picom_trans.sh
custom_completion_script _show_keys my_scripts/show_keys.sh
custom_completion_script _fzf_open my_scripts/fzf_open.sh
custom_completion_script _lock_random my_scripts/lock_random.sh
custom_completion_script _autoplay_pause my_scripts/autoplay_pause.sh
custom_completion_script _sysfetch my_scripts/sysfetch.sh
custom_completion_script _qr_clip my_scripts/qr_clip.sh
custom_completion_script _spotify_block my_scripts/spotify.sh
custom_completion_script _wm_mem my_scripts/wm_mem.sh
custom_completion_script _wm_mem_plot my_scripts/wm_mem_plot.py
custom_completion_script _emojiget my_scripts/emojipick/emojiget.py
custom_completion_script _alternating_layouts my_scripts/i3-alternating-layout/alternating_layouts.py
custom_completion_script _copy_command my_scripts/copy_command.py
custom_completion_script _dwm_keybinds my_scripts/dwm_keybinds.sh dwm_keybinds/dwm_keybinds.sh
