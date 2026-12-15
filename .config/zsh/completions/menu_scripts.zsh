# The dmenu / rofi scripts in my_scripts: menu_lib.sh takes --dmenu / --rofi out of the args of every
# script that sources it. bluetooth.sh, launcher.sh, layout_menu.sh, script_copy.sh, dmenuunicode.sh
# and manage_file.sh take args of their own too.
#
#   launcher.sh <Tab>               dmenu, rofi
#   layout_menu.sh --rofi <Tab>     the layouts with a preview

typeset -ga _menu_flags=(
    '(--rofi)--dmenu[show the menu with dmenu]'
    '(--dmenu)--rofi[show the menu with rofi]'
)

_menu_script() {
    _arguments $_menu_flags
}

_bluetooth_menu() {
    _arguments $_menu_flags '--status[print the connected devices, for a bar]'
}

_wm_launcher() {
    _arguments $_menu_flags '1:launcher (default $LAUNCHER, else dmenu):(dmenu rofi)'
}

# the names preview() in the script has a picture for: bstack|tilebottom) cat <<'EOF'
_layout_menu_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^ +([a-z|]+)\) cat ' ]] && reply+=(${(s:|:)match[1]})
    done
}

_layout_menu_names() {
    local -a reply
    custom_completion_cached "layouts $words[1]" $words[1] -- _layout_menu_read $words[1]
    _wanted layouts expl 'layout, in the order of the window manager' compadd -F words -- $reply
}

_layout_menu() {
    _arguments $_menu_flags '*:layout:_layout_menu_names'
}

_script_copy() {
    _arguments $_menu_flags '1:any argument:((type\:"type the command instead of copying it"))'
}

_dmenu_unicode() {
    _arguments $_menu_flags '1:any argument:((type\:"type the emoji instead of copying it"))'
}

_manage_file() {
    _arguments $_menu_flags '1:files, comma separated:_sequence _files'
}

custom_completion_script _menu_script my_scripts/{arch_helper,cale,clip_history,my_cal,nvimswitch_menu}.sh \
    my_scripts/{switch_theme,sysmenu,test_dmenu,wezswitch_menu,wifi_menu,xrandr_helper}.sh \
    my_scripts/2025/st-quickselect-{paths,paths-2,words,words-2}.sh my_scripts/emojipick/emojipick
custom_completion_script _bluetooth_menu my_scripts/bluetooth.sh
custom_completion_script _wm_launcher my_scripts/launcher.sh
custom_completion_script _layout_menu my_scripts/layout_menu.sh
custom_completion_script _script_copy my_scripts/script_copy.sh
custom_completion_script _dmenu_unicode my_scripts/dmenuunicode.sh
custom_completion_script _manage_file my_scripts/manage_file.sh
