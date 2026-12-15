# The launch scripts of the terminals and editors built here: run-custom-wezterm.sh (wez) in
# {code_root_dir}/dev/rs/wezterm, run-custom-wecterm.sh (wec) in dev/c/WecTerm, run-rim.sh (rim) in
# dev/rs/rim.

_run_custom_terminal() {
    local -a own=()
    [[ ${words[1]:t} == run-custom-wecterm.sh ]] && own=('--no-run[build only]')
    _arguments \
        '(1)--path[the checkout, as the positional]:checkout:_files -/' \
        '--build[build release first]' $own \
        '--config[another config file]:config:_files -g "*.lua"' \
        '--cwd[the dir of the new window]:dir:_files -/' \
        '--show-cmd[print the commands only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(--path)1:checkout:_files -/'
}

# What the script does not take goes to rim, which takes nvim's args
_run_rim() {
    if (( ${words[(I)--]} && ${words[(I)--]} < CURRENT )); then
        _files
        return
    fi
    _arguments \
        '--path[the checkout]:checkout:_files -/' \
        '--build[build first]' \
        '--no-pgo[a normal release build]' \
        '--no-run[build only]' \
        '--show-cmd[print the commands only]' \
        '(- *)--rim-help[print the help of the script]' \
        '--clean[rim\: no config, no plugins]' \
        '-u[rim\: another config]:config:_files -g "*.(lua|vim)"' \
        '-d[rim\: diff mode]' \
        '-R[rim\: read only]' \
        '-c[rim\: run a command after loading]:command:' \
        '*-S[rim\: source a file]:file:_files' \
        '-p[rim\: a tab page per file]' \
        '-O[rim\: a vertical split per file]' \
        '-o[rim\: a split per file]' \
        '--headless[rim\: no UI]' \
        '--listen[rim\: serve on this address]:address:_files' \
        '*:file:_files'
}

custom_completion_script _run_custom_terminal run-custom-wezterm.sh run-custom-wecterm.sh
custom_completion_script _run_rim run-rim.sh
