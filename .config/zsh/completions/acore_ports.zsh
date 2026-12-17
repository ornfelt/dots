# The ports of AzerothCore 3.3.5a: azerothcore-wotlk-cs ({code_root_dir}/dev/cs), a dotnet solution,
# and azerothcore-wotlk-rs ({code_root_dir}/dev/rs), a cargo workspace. Their servers and tools take
# the C++'s args:
#
#   dotnet run -c Release --project <Tab>              the projects with an exe
#   dotnet run -c Release --project src/Apps/Worldserver -- --<Tab>
#   dotnet build azerothcore-wotlk-cs.sln -p:<Tab>     Npcbots=true, Playerbots=true, ...
#   cargo run --release -p <Tab>                       the packages
#   cargo build --release -p worldserver --features <Tab>    enable_npcbots, mod_playerbots, ...
#   ./target/release/worldserver --config-policy=<Tab>
#
# The exes complete only inside the two projects and the C++ trees (dev/cpp/azerothcore-wotlk and its
# NPCBots / playerbots forks, the same args; their acore.sh is in acore_dash.zsh): TrinityCore's
# have the same names. -s / --service
# of worldserver exists on Windows only. copy_runtime_data.py is in copy_runtime_data.zsh, the
# other scripts of azerothcore-wotlk-rs complete from their argparse (_repos.zsh).

# path under code_root_dir -> the markers of its root
typeset -gA _acore_projects=(
    dev/cs/azerothcore-wotlk-cs 'azerothcore-wotlk-cs.sln src/Apps/Worldserver/worldserver.csproj'
    dev/rs/azerothcore-wotlk-rs 'apps/worldserver/Cargo.toml tools/vmap4_extractor/Cargo.toml'
    dev/cpp/azerothcore-wotlk 'apps/installer/main.sh src/server/apps/worldserver/Main.cpp'
    dev/cpp/AzerothCore-wotlk-with-NPCBots 'apps/installer/main.sh src/server/apps/worldserver/Main.cpp'
    dev/cpp/azerothcore-wotlk-playerbots 'apps/installer/main.sh src/server/apps/worldserver/Main.cpp'
)

# key=severity, comma separated
_acore_config_policy() {
    compset -P '*,'
    if compset -P '*='; then
        local -a severities=(
            'skip:say nothing' 'warn:a warning' 'error:an error, the server goes on' 'fatal:the server stops'
        )
        _describe -V -t severities 'severity' severities -q -S ,
        return
    fi
    local -a keys=(
        'default:the ones not named' 'missing_file:no configuration file' 'missing_option:an option not in the file'
        'critical_option:a critical option not in the file' 'unknown_option:an option nobody reads'
        'value_error:a value that does not parse'
    )
    _describe -V -t keys 'config problem' keys -S =
}

# _acore_server <its name>
_acore_server() {
    _arguments \
        '(- *)'{-h,--help}'[print the usage]' \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '(-d --dry-run)'{-d,--dry-run}'[load everything, then stop]' \
        '(-c --config)'{-c+,--config=}"[the configuration file (default $1.conf)]:conf:_files -g '*.conf*'" \
        '--config-policy=[what a problem in the configuration does]:policy:_acore_config_policy'
}
_acore_worldserver() { _acore_server worldserver }
_acore_authserver() { _acore_server authserver }
_acore_dbimport() { _acore_server dbimport }

_acore_map_extractor() {
    _arguments \
        '-i[the client dir (default the cwd)]:client dir:_files -/' \
        '-o[the output dir (default the cwd)]:output dir:_files -/' \
        '-e[what to extract, a sum of 1 maps, 2 dbc, 4 cameras]:what:((7\:"all (the default)" 1\:"maps" 2\:"dbc" 4\:"cameras" 3\:"maps and dbc" 5\:"maps and cameras" 6\:"dbc and cameras"))' \
        '-f[store heights as integers]:ints:((1\:"smaller maps, some accuracy lost (the default)" 0\:"floats"))'
}

_acore_vmap4_extractor() {
    _arguments \
        '(-l)-s[small size, ~500MB less vmap data (the default)]' \
        '(-s)-l[large size, ~500MB more vmap data]' \
        '-d[the client Data dir]:Data dir:_files -/' \
        '(- *)-?[print the usage]'
}

_acore_vmap4_assembler() {
    _arguments \
        '1:raw data dir (default Buildings, vmap4_extractor'\''s output):_files -/' \
        '2:vmap dest dir (default vmaps):_files -/'
}

_acore_mmaps_generator() {
    _arguments \
        '1:map id (default every map): _wow_maps wotlk' \
        '--config[the configuration file (default mmaps-config.yaml)]:config:_files -g "*.(yaml|yml)"' \
        '--threads[the number of tiles built at once (default every core)]:threads:(1 2 4 8 16)' \
        '--file[the off mesh connections file]:file:_files' \
        '--tile[build only this tile of the map given, x,y from 0,0 to 63,63]:x,y:' \
        '--silent[no questions and no closing message]'
}

typeset -ga _acore_apps=(
    worldserver=_acore_worldserver
    authserver=_acore_authserver
    dbimport=_acore_dbimport
    map_extractor=_acore_map_extractor
    mmaps_generator=_acore_mmaps_generator
    vmap4_extractor=_acore_vmap4_extractor
    vmap4_assembler=_acore_vmap4_assembler
)
custom_completion_project_exes _acore_projects $_acore_apps

_acore_ports_launch() {
    local REPLY
    custom_completion_project _acore_projects || return 1
    case ${words[1]:t}:$custom_completion_found in
        dotnet:dev/cs/*)
            _runner_dotnet_solution $REPLY azerothcore-wotlk-cs.sln Directory.Build.props $_acore_apps ;;
        cargo:dev/rs/*)
            _runner_cargo_workspace $REPLY worldserver $_acore_apps ;;
        *) return 1 ;;
    esac
}
custom_completion_launcher _acore_ports_launch dotnet cargo

_acore_smoke_test() {
    _py_argparse '--scenario=_py_comma_words scenario SCENARIOS'
}
custom_completion_script _acore_smoke_test azerothcore-wotlk-rs/scripts/smoke_test.py
