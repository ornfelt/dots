# The launch scripts of the terminals and editors built here: run-custom-wezterm.sh (wez) in
# {code_root_dir}/dev/rs/wezterm, run-custom-wecterm.sh (wec) in dev/c/WecTerm, run-rim.sh (rim) in
# dev/rs/rim. And what those build:
#
#   wecterm <Tab>                   wezterm's own completion (zsh's _wezterm): WecTerm is its port to
#                                   C, with the same options; also wecterm-gui, wecterm-mux-server,
#                                   wecterm-check-config
#   cargo xtask dist --<Tab>        rim's xtask, cargo run in its workspace (nvim's args after --)
#   cargo run --bin wezterm -- <Tab>   cargo run / build in the wezterm fork (dev/rs/wezterm): the
#                                   program's args after -- by zsh's _wezterm, as for wecterm; its
#                                   get-deps script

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

# --- WecTerm's programs --------------------------------------------------------------------------

_wecterm() {
    (( $+functions[_wezterm] )) || { _default; return }
    _wezterm
}

_wecterm_gui() {
    local -i at
    for (( at = 2; at < CURRENT; at++ )); do
        case $words[at] in
            --config|--config-file) (( at++ )) ;;
            -*) ;;
            *) break ;;
        esac
    done
    # its own commands are fewer than wecterm's
    if (( at == CURRENT )) && [[ $PREFIX != -* ]]; then
        local -a commands=(
            'start:start the GUI, optionally running a program' 'ssh:an ssh session' 'serial:a serial port'
            'connect:connect to the multiplexer' 'ls-fonts:about the fonts' 'show-keys:the key assignments'
        )
        _describe -t commands 'command' commands
        return
    fi
    _wecterm
}

typeset -ga _wecterm_config_specs=(
    '(-n --skip-config --config-file)'{-n,--skip-config}'[do not load the config]'
    '(-n --skip-config)--config-file=[another config file]:config:_files -g "*.lua"'
    '*--config=[override a config value]:name=value:'
    '(- *)'{-h,--help}'[print the help]'
)

_wecterm_mux_server() {
    _arguments $_wecterm_config_specs \
        '--daemonize[become a background process]' \
        '--cwd=[the dir of the first program]:dir:_files -/' \
        '(- *)'{-V,--version}'[print the version]' \
        '(-)1:program (default the shell):_command_names -e' \
        '*::args:_normal'
}

_wecterm_check_config() { _arguments $_wecterm_config_specs }

custom_completion_register _wecterm wecterm wecterm.exe
custom_completion_register _wecterm_gui wecterm-gui wecterm-gui.exe
custom_completion_register _wecterm_mux_server wecterm-mux-server wecterm-mux-server.exe
custom_completion_register _wecterm_check_config wecterm-check-config wecterm-check-config.exe

# --- rim's workspace -----------------------------------------------------------------------------

# rim is nvim: the same parser, nvim.zsh has its options
_rim_app() {
    words[1]=nvim
    _nvim_args
}

# the old tests of the Neovim checkout
_rim_old_tests() {
    local neovim=${NEOVIM:-$code_root_dir/dev/c/neovim}
    local -a tests=($neovim/test/old/testdir/test_*.vim(N:t:r))
    _wanted tests expl 'old test' compadd -a tests
}

# the names in xtask/src/bench.rs, with what they time
_rim_benchmarks_read() {
    local line name= match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line =~ '^[[:space:]]+name: "([^"]+)"' ]]; then
            name=$match[1]
        elif [[ -n $name && $line =~ '^[[:space:]]+what: "([^"]+)"' ]]; then
            reply+=("$name:${match[1]//:/\\:}")
            name=
        fi
    done
}

_rim_benchmarks() {
    local -a reply benchmarks
    local file=${words[1]:h}/xtask/src/bench.rs
    [[ -r $file ]] || return 1
    custom_completion_cached "rim benchmarks $file" $file -- _rim_benchmarks_read $file
    benchmarks=($reply)
    _describe -t benchmarks 'benchmark' benchmarks
}

_rim_xtask() {
    local -a commands=(
        'dist:build rim and lay it out like an install' 'pgo:the profile-guided build'
        "oldtest:Neovim's old Vim tests against rim" 'bench:time rim' 'parsers:the tree-sitter parsers'
    )
    if (( CURRENT == 2 )); then
        _describe -V -t commands 'xtask' commands
        return
    fi
    local neovim='--neovim[the Neovim checkout (default $NEOVIM, else dev/c/neovim)]:checkout:_files -/'
    local train='--no-train[with the profile of the last training]'
    local -a specs=()
    case $words[2] in
        dist) specs=(
            '--release[the release build, profile-guided by default]'
            '--no-pgo[the normal release build]' $train $neovim '*:test to train on:_rim_old_tests') ;;
        pgo) specs=($train $neovim '*:test to train on:_rim_old_tests') ;;
        oldtest) specs=(
            "--compare[the checkout's own build too, and what differs]"
            '--no-build[with the build there is]'
            '--pgo[test the PGO build]' $neovim '*:test (default all):_rim_old_tests') ;;
        bench) specs=(
            "--compare[time the checkout's own build too]" '--no-build[with the build there is]'
            '--pgo[time the PGO build too]' $neovim '--runs[runs per benchmark (default 7)]:runs:(3 7 15)'
            '--list[print the benchmarks]' '*:benchmark (default all):_rim_benchmarks') ;;
        *) return 1 ;;
    esac
    # _arguments counts from the command on
    local root_exe=$words[1]
    words=($root_exe "${(@)words[3,-1]}")
    (( CURRENT-- ))
    _arguments '(- *)'{-h,--help}'[print the help]' $specs
}

_rim_launch() {
    local REPLY
    custom_completion_root -m dev/rs/rim run-rim.sh crates/nvim/Cargo.toml || return 1
    _runner_cargo_workspace $REPLY nvim nvim=_rim_app xtask=_rim_xtask
}
custom_completion_launcher _rim_launch cargo

# --- the wezterm fork's workspace ----------------------------------------------------------------

typeset -g _wezterm_markers='wezterm-gui/Cargo.toml wezterm-mux-server/Cargo.toml'

_wezterm_launch() {
    local REPLY
    custom_completion_root -m dev/rs/wezterm ${=_wezterm_markers} || return 1
    _runner_cargo_workspace $REPLY wezterm-gui wezterm=_wecterm wezterm-gui=_wecterm_gui \
        wezterm-mux-server=_wecterm_mux_server strip-ansi-escapes= sync-color-schemes=
}
custom_completion_launcher _wezterm_launch cargo

_wezterm_get_deps() {
    local REPLY
    custom_completion_root -m dev/rs/wezterm ${=_wezterm_markers} || { _repos_sh_launch || _default; return }
    _arguments '--testing[the dependencies of the tests too]' '--docs[the dependencies of the docs too]'
}
custom_completion_script _wezterm_get_deps get-deps
