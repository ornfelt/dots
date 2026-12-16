# The few programs with args in repos that have no file of their own:
#
#   craft <Tab>                              small_games' Craft: [server] [port]; server.py, builder.py
#   ./sync_addon.sh <Tab>                    wow_addons/{classic,tbc,wotlk}, also sync_addon_reverse.sh
#   ./gen_diff_from_latest_n_commits.sh      windows_dots: [file] [commits] [output]
#
# wow_addons' python tools complete from their argparse (_repos.zsh).

# --- small_games ({code_root_dir}/dev/cpp/small_games) -------------------------------------------

_craft() { _arguments '1:server (default offline):(127.0.0.1 localhost)' '2:port (default 4080):(4080)' }
_craft_builder() { _arguments '1:server (default 127.0.0.1):(127.0.0.1 localhost)' '2:port (default 4080):(4080)' }
_craft_server() {
    _arguments \
        '1:address or cleanup:((0.0.0.0\:"listen on every address (the default)" 127.0.0.1\:"only this PC" cleanup\:"print the sql that removes the blocks that changed nothing"))' \
        '2:port (default 4080):(4080)'
}
custom_completion_register _craft craft
custom_completion_script _craft_builder small_games/Craft/builder.py
custom_completion_script _craft_server small_games/Craft/server.py

# --- wow_addons ({code_root_dir}/dev/wow/wow_addons) ---------------------------------------------

# the addons of the expansion's repo dir; the name is a prefix, Skada without one
_wow_addons_sync_names() {
    local -a addons=(${words[1]:A:h}/Addons/*(N/:t))
    _wanted addons expl 'addon (default Skada)' compadd -a addons
}

# [addon] [the repo's AddOns dir]
_wow_addons_sync_words() {
    local word
    local -i at given=0
    for (( at = 2; at < CURRENT; at++ )); do
        case $words[at] in
            -a|--addon|-s|--source|-w|--wow-dir) (( at++ )) ;;
            -*) ;;
            *) (( given++ )) ;;
        esac
    done
    case $given in
        0) _wow_addons_sync_names ;;
        1) _files -/ ;;
        *) _message 'no more args' ;;
    esac
}

_wow_addons_sync() {
    _sh_argparse -f ${words[1]:h}/sync_addon.sh '--addon=_wow_addons_sync_names' '--source=_files -/' \
        '--wow-dir=_files -/' 'positional=_wow_addons_sync_words'
}
custom_completion_script _wow_addons_sync wow_addons/{classic,tbc,wotlk}/sync_addon{,_reverse}.sh

# --- windows_dots ({code_root_dir}/dev/x/windows_dots) -------------------------------------------

_windows_dots_gen_diff() {
    _arguments '1:file (default my_scripts/cmake.ps1):_files' '2:commits back (default 5):(1 5 10 20)' \
        '3:output (default the file name and the number, .diff):_files -g "*.diff"'
}
custom_completion_script _windows_dots_gen_diff windows_dots/gen_diff_from_latest_n_commits.sh
