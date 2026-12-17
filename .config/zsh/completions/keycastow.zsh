# keycastow, the Linux port of KeyCastOW ({code_root_dir}/dev/cpp/KeyCastOW, linux/main.cpp's
# GOptionEntry table): shows the keys pressed. A second run talks to the running one (--toggle,
# --settings, --quit). The positional is the settings file, as --ini.
#
#   keycastow --backend <Tab>     auto, x11, wayland
#   keycastow --input <Tab>       auto, xi2, libinput

_keycastow() {
    _arguments -s -S \
        '(- *)'{-h,--help}'[print the options]' \
        '(- *)--version[print the version and exit]' \
        '(-s --settings)'{-s,--settings}'[open the settings]' \
        '(-t --toggle)'{-t,--toggle}'[toggle capturing, like the hotkey]' \
        '(-q --quit)'{-q,--quit}'[exit the running instance]' \
        '(-i --ini 1)'{-i+,--ini=}'[the settings file (default keycastow.ini next to the exe, else in $XDG_CONFIG_HOME/keycastow)]:settings:_files -g "*.ini(-.)"' \
        '(-b --backend)'{-b+,--backend=}'[the display backend]:backend:((auto\:"wayland when WAYLAND_DISPLAY is set, else x11" x11 wayland))' \
        '(-n --input)'{-n+,--input=}'[the input backend]:input:((auto\:"xi2 on X11, libinput on Wayland" xi2\:"XInput2 (X11)" libinput\:"libinput (needs access to /dev/input)"))' \
        '--show-injected[show synthetic (XTEST) mouse clicks too]' \
        '(-v --verbose)'{-v,--verbose}'[print debug messages]' \
        '--print-command[print the command line that reproduces this run and exit]' \
        '(-i --ini)1:settings file:_files -g "*.ini(-.)"'
}
custom_completion_register _keycastow keycastow
