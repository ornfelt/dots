# devilutionx ({code_root_dir}/dev/cpp/devilutionX, the fork): the options of Source/diablo.cpp's
# DiabloParseFlags. .devx (cd into build, run ./devilutionx) completes the same.
#
#   devilutionx --lang <Tab>      the languages of Translations/*.po
#   devilutionx --demo <Tab>      the demos recorded in the save dir (demo_<n>.dmo)
#
# Left out: -i and +<command>, which only a _DEBUG build takes.

typeset -g _devx_markers='Source/diablo.cpp Translations/devilutionx.pot'

_devx_langs() {
    local REPLY
    custom_completion_root dev/cpp/devilutionX ${=_devx_markers} || { _message -e langs 'language code (en, pt_BR, ...)'; return }
    local -a langs=(en $REPLY/Translations/*.po(N:t:r))
    _wanted langs expl 'language' compadd -a langs
}

# the demo numbers of the save dir: --save-dir on the line, else SDL's pref path
_devx_demos() {
    local dir=${XDG_DATA_HOME:-$HOME/.local/share}/diasurgical/devilution
    local -i at=${words[(I)--save-dir]}
    (( at && at + 1 < CURRENT )) && dir=${~words[at+1]}
    local -a demos=($dir/demo_<->.dmo(N:t:r))
    demos=(${demos#demo_})
    if (( $#demos )); then
        _wanted demos expl 'demo number' compadd -a demos
    else
        _message -e demos 'demo number (demo_<n>.dmo in the save dir)'
    fi
}

_devilutionx() {
    local -a game=(--spawn --diablo --hellfire)
    _arguments -S \
        '(- *)'{-h,--help}'[print the help and exit]' \
        '(- *)--version[print the version and exit]' \
        '--data-dir[the folder of diabdat.mpq]:data dir:_files -/' \
        '--save-dir[the folder of the save files]:save dir:_files -/' \
        '--config-dir[the folder of diablo.ini]:config dir:_files -/' \
        '--lang[the language]:language:_devx_langs' \
        '-n[skip the startup videos]' \
        '-f[show the frames per second]' \
        '--verbose[verbose logging]' \
        '--log-to-file[log to a file instead of stderr]:log file:_files' \
        '(--record)--demo[play a demo]:demo:_devx_demos' \
        '--timedemo[no frame limit while a demo plays]' \
        '(--demo)--record[record a demo]:demo number:(0 1 2 3)' \
        '--create-reference[with --demo: save a reference save game to compare against]' \
        "($game)--spawn[force shareware mode]" \
        "($game)--diablo[force Diablo mode]" \
        "($game)--hellfire[force Hellfire mode]" \
        '--vanilla[save games in the original format (no hotkeys or extra item data)]'
}
custom_completion_register _devilutionx devilutionx
