# go_flags.py (.go_flags) and rs_flags.py (.rs_flags), {my_notes_path}/scripts/files: the build tags /
# cargo features of a dir, with usage examples. Both take the same args.
#
#   python $my_notes_path/scripts/files/rs_flags/rs_flags.py --test --<Tab>

_lang_flags() {
    _arguments \
        '--test[build with each flag alone]' \
        '(--combos)--all[--test\: also all flags together]' \
        '(--all)--combos[--test\: every combination]' \
        '(-v --verbose)'{-v,--verbose}'[the files of each flag, the build errors]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:dir:_files -/'
}

custom_completion_script _lang_flags go_flags/go_flags.py rs_flags/rs_flags.py
