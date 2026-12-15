# The scripts of {my_notes_path}/scripts/env: move_code_dirs.py, update_code_paths.py and
# reconfigure_builds.py (the move to dev/ and code/). The lists are read from the sources.
#
#   update_code_paths.py --scope <Tab>      the scopes, comma separated

# _code_dirs_list <NAME>: a comma separated part of the script's own list
_code_dirs_list() {
    _sequence _py_words "$1" $2 $words[1]
}

_move_code_dirs() {
    _arguments \
        '*--root=[a code root dir]:dir:_files -/' \
        '--steps=[only these steps, comma separated]:steps: _code_dirs_list step STEPS' \
        '(-n --dry-run)'{-n,--dry-run}'[show what would happen]' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        '--clean-cmake-caches[delete the cmake caches of stale build dirs]' \
        '--force[move the Claude state while Claude Code runs too]' \
        $_show_cmd_specs $_py_help_spec '*:code root dir:_files -/'
}

_reconfigure_builds() {
    _arguments \
        '(-n --dry-run)'{-n,--dry-run}'[show what would run]' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        '--only=[only these kinds, comma separated]:kinds: _code_dirs_list kind KINDS' \
        '--show-cmd[print the commands only]' \
        $_py_help_spec '*:only below this dir:_files -/'
}

_update_code_paths() {
    _arguments \
        '*--path=[a dir or file, as the positionals]:path:_files' \
        '--scope=[only these scopes, comma separated]:scopes: _code_dirs_list scope SCOPES' \
        '*--root=[a code root dir]:dir:_files -/' \
        '(-n --dry-run)'{-n,--dry-run}'[change nothing, report only]' \
        '(-d --diff)'{-d,--diff}'[print the changed lines]' \
        '(-v --verbose)'{-v,--verbose}'[list every changed file]' \
        '--case-sensitive[the old names in their own case only]' \
        '--report=[write every change to this file]:file:_files' \
        '--max-size=[skip files bigger than this]:MB:(1 8 32)' \
        $_show_cmd_specs $_py_help_spec '*:dir or file:_files'
}

custom_completion_script _move_code_dirs env/move_code_dirs.py
custom_completion_script _reconfigure_builds env/reconfigure_builds.py
custom_completion_script _update_code_paths env/update_code_paths.py
