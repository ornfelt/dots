# wow_explorer ({code_root_dir}/dev/wow/my_wow/c/wow_explorer), the MPQ file explorer: its exe is
# explorer, a common name, so it completes only inside a wow_explorer tree (the typed exe or the
# cwd under it), else as _default.
# The options mirror src/explorer.c (explorer -h); plain getopt, short options only.

typeset -g _wow_explorer_project=dev/wow/my_wow/c/wow_explorer
typeset -ga _wow_explorer_markers=(src/explorer.c src/gfx_ui)

_wow_explorer() {
    local REPLY
    custom_completion_root -m $_wow_explorer_project $_wow_explorer_markers || { _default "$@"; return }
    local -a reply
    # its own backend table (src/gfx_ui/gfx_app.cpp) has no jkg
    gfx_completion_specs -s -X jkg window device resolution
    _arguments -s -S $reply \
        '-h[show the help]' \
        '-p+[the game path, the dir holding Data/ (default WOW_DATA)]:game dir:_files -/' \
        '-l+[the locale (default enGB)]:locale:_wow_locales' \
        '-s+[the ui scale (default what the display is scaled by)]:scale:((1\:"100 %" 1.25\:"125 %" 1.5\:"150 %" 2\:"200 %"))'
}

custom_completion_register _wow_explorer explorer explorer.exe
