# The ports of MangosZero: mangos-zero-cs ({code_root_dir}/dev/cs), one exe whose first arg picks the
# server, and mangos-zero-rs ({code_root_dir}/dev/rs), a cargo workspace with its tools. Their
# programs take the C++'s args:
#
#   dotnet run -c Release -- <Tab>                     mangosd, realmd or ah-service
#   bin/Release/net9.0/mangos-zero-cs realmd -c <Tab>
#   cargo run --release -p mangosd --features <Tab>    enable_playerbots, luajit, ...
#   cargo run --release -p ah-service -- --<Tab>
#   ./target/release/mangosd -c <Tab>
#   ./target/release/mangos-extractor <Tab>            dbc, gomodels, tile, trans, nav, all
#
# The exes complete only inside the two projects and the C++ tree they come from (dev/cpp/server,
# the same args): the other cores have a mangosd and a realmd too.
# -s takes run / stop here, also install / uninstall on Windows. copy_runtime_data.py is in
# copy_runtime_data.zsh.

# path under code_root_dir -> the markers of its root
typeset -gA _mangoszero_projects=(
    dev/cs/mangos-zero-cs 'mangos-zero-cs.csproj'
    dev/rs/mangos-zero-rs 'crates/ah_worker/Cargo.toml tools/height_check/Cargo.toml'
    dev/cpp/server 'src/modules/AhWorker/Main.cpp src/tools/height-check/HeightCheck.cpp'
)

typeset -g _mangoszero_daemon='command:((run\:"run as a daemon" stop\:"stop the daemon"))'

_mangoszero_mangosd() {
    _arguments \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '-c[the configuration file (default mangosd.conf)]:conf:_files -g "*.conf*"' \
        '(-a --ahbot)'{-a,--ahbot}'[the ahbot configuration file (default ahbot.conf)]:conf:_files -g "*.conf*"' \
        '(-s)-t[run a test of the C++ test harness, which the ports do not have]:test:' \
        '--allow-destructive-tests[with -t\: also the tests that change the database]' \
        "(-t)-s[the daemon command]:$_mangoszero_daemon"
}

_mangoszero_realmd() {
    _arguments \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '-c+[the configuration file (default realmd.conf)]:conf:_files -g "*.conf*"' \
        "-s+[the daemon command]:$_mangoszero_daemon"
}

# mangosd starts it with the port, the secret and the bot
_mangoszero_ah_service() {
    _arguments \
        '--config[the worker'\''s configuration file]:conf:_files -g "*.conf*"' \
        '--port[the port of mangosd'\''s IPC listener]:port:' \
        '--secret[the secret of the IPC handshake (AH_SERVICE_SECRET goes before it)]:secret:' \
        '--botguid[the guid of the auction bot character]:guid:' \
        '--selftest[check the worker alone and exit]' \
        '--poolcheck[check the item pools and exit]' \
        '--snapcheck[check the auction snapshot and exit]' \
        '--dryrun[plan the auctions, send nothing]'
}

_mangoszero_components() {
    local -a components=(
        'dbc:the dbc files' 'gomodels:the game object models' 'tile:the terrain tiles'
        'trans:the transports (also vessels)' 'nav:the navmeshes' 'all:every one of them'
    )
    _describe -V -t components 'component' components -F words
}

_mangoszero_locales() {
    _alternative 'all:every locale:(all)' 'locales:locale:_wow_locales'
}

_mangoszero_extractor() {
    _arguments \
        '--src[the client Data dir (default Data)]:Data dir:_files -/' \
        '--dest[the output dir (default extracted_data)]:output dir:_files -/' \
        '--locale[the locale to read (default the one found)]:locale:_mangoszero_locales' \
        '--map[only this map]:map id: _wow_maps classic' \
        '--threads[the number of threads (default every core)]:threads:(1 2 4 8 16)' \
        '--vessels[the transports file (default vessels.txt)]:file:_files -g "*.txt"' \
        '--offmesh[the off mesh connections file (default offmesh.txt)]:file:_files -g "*.txt"' \
        '--no-menu[no menu without a component]' \
        '(- *)'{-h,--help}'[print the usage]' \
        '*:component:_mangoszero_components'
}

_mangoszero_height_check() {
    _arguments \
        '--verbose[print every probe]' \
        '1:tile dir:_files -/' \
        '2:probes file:_files -g "*.csv"' \
        '3:game object model dir:_files -/'
}

typeset -ga _mangoszero_apps=(
    mangosd=_mangoszero_mangosd
    realmd=_mangoszero_realmd
    ah-service=_mangoszero_ah_service
    mangos-extractor=_mangoszero_extractor
    mangos-height-check=_mangoszero_height_check
)
custom_completion_project_exes _mangoszero_projects $_mangoszero_apps

# an option first is a usage error
_mangos_zero_cs() {
    _runner_first_word '' \
        'mangosd=_mangoszero_mangosd:the world server (the default)' \
        'realmd=_mangoszero_realmd:the login server' \
        'ah-service=_mangoszero_ah_service:the auction house worker'
}
custom_completion_register _mangos_zero_cs mangos-zero-cs mangos-zero-cs.exe

_mangoszero_launch() {
    local REPLY
    custom_completion_project _mangoszero_projects || return 1
    case ${words[1]:t}:$custom_completion_found in
        dotnet:dev/cs/*) _runner_dotnet $REPLY _mangos_zero_cs ;;
        cargo:dev/rs/*) _runner_cargo_workspace $REPLY mangosd $_mangoszero_apps ;;
        *) return 1 ;;
    esac
}
custom_completion_launcher _mangoszero_launch dotnet cargo
