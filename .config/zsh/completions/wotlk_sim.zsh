# wowsims WotLK ({code_root_dir}/dev/go/wotlk-sim, the fork): wowsimwotlk, the web server (sim/web/main.go,
# go's flag package: a bool's value only after =, -launch=false), and wowsimcli, the command line
# tool (cmd/wowsimcli, cobra), as exes and with go run in the checkout.
#
#   wowsimwotlk -sim <Tab>                  the sims of ui/ (balance_druid, ..., raid)
#   wowsimcli <Tab>                         sim, bulk, decodelink, version, completion, help
#   wowsimcli bulk --<Tab>                  --infile, --replacefile, --output, --verbose
#   go run ./sim/web/main.go -<Tab>         the server's flags; go run ./cmd/wowsimcli <Tab>

typeset -g _wotlk_sim_markers='sim/web/main.go cmd/wowsimcli/cli_main.go'

# the ui dirs with an index.html, but the results page
_wotlk_sim_names() {
    local REPLY
    custom_completion_root dev/go/wotlk-sim ${=_wotlk_sim_markers} || { _message -e sims 'sim (balance_druid, ...)'; return }
    local -a sims=($REPLY/ui/*/index.html(N:h:t))
    sims=(${sims:#detailed_results})
    _wanted sims expl 'sim' compadd -a sims
}

_wowsimwotlk() {
    _arguments \
        '-usefs[the client files from the file system, for development]' \
        '-wasm[the sim in wasm instead of the web server apis, needs -usefs]' \
        '-sim=[the sim to open]:sim:_wotlk_sim_names' \
        '-host=[the address to serve on (default localhost:3333)]:host:(localhost\:3333 0.0.0.0\:3333)' \
        '-launch=-[open the browser (default true)]:bool:(true false)' \
        '-nvc[skip the version check]' \
        '(- *)'{-h,-help}'[print the flags]'
}

_wowsimcli() {
    local -a input=('--infile=[the input file, a RaidSimRequest as protojson (default input.json)]:input:_files -g "*.json(-.)"')
    local -a common=('--verbose[print information while it runs]' '(- *)'{-h,--help}'[help for the command]')
    if (( CURRENT == 2 )) && [[ $PREFIX != -* ]]; then
        local -a commands=(
            'sim:simulate items and settings' 'bulk:simulate item replacements and combinations'
            'decodelink:decode a wowsims link or url' 'version:print the version'
            'completion:the completion script of a shell' 'help:help about a command'
        )
        _describe -t commands 'command' commands
        return
    fi
    local command=$words[2]
    shift words
    (( CURRENT-- ))
    case $command in
        sim) _arguments -s : $input '--outfile=[the output file (default stdout)]:output:_files' $common ;;
        bulk)
            _arguments -s : $input '--replacefile=[the replacement items file, writes a CSV of the items replaced]:items:_files' \
                '--output=[the output file (default stdout)]:output:_files' $common ;;
        decodelink) _arguments '1:link:_urls' '(- *)'{-h,--help}'[help for the command]' ;;
        completion) _arguments '1:shell:(bash fish powershell zsh)' ;;
        help) _arguments '1:command:(sim bulk decodelink version completion)' ;;
        *) _arguments '(- *)'{-h,--help}'[help for the command]' ;;
    esac
}
custom_completion_register _wowsimwotlk wowsimwotlk
custom_completion_register _wowsimcli wowsimcli

# go run <package>: the package word picks the program
_wotlk_sim_go_app() {
    case $_wotlk_sim_package in
        *wowsimcli*) _wowsimcli ;;
        *sim/web*) _wowsimwotlk ;;
        *) _files ;;
    esac
}

_wotlk_sim_launch() {
    local REPLY _wotlk_sim_package word
    custom_completion_root -m dev/go/wotlk-sim ${=_wotlk_sim_markers} || return 1
    for word in ${words[3,CURRENT-1]}; do
        [[ $word == -* ]] || { _wotlk_sim_package=$word; break }
    done
    _runner_go $REPLY _wotlk_sim_go_app
}
custom_completion_launcher _wotlk_sim_launch go
