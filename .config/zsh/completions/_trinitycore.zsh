# The TrinityCore 3.3.5 (with NPCBots) servers' args, shared by the files of the trees that build
# them: trinitycore_rs.zsh (the Rust port and the C++ tree) and trinitycore_cs.zsh (the C# port).
# They are the C++ GetConsoleArguments' options, the same for authserver and worldserver but for
# the default config file names; -s / --service exists on Windows only, so it is in
# _trinitycore.ps1 and not here.
#
#   _trinitycore_server        the _arguments of a server (authserver's defaults)
#   _trinitycore_worldserver   the same with worldserver's defaults

# the _arguments of the server $1: its config file is $1.conf, its config dir $1.conf.d
_trinitycore_server_args() {
    _arguments \
        '(- *)'{-h,--help}'[print usage message]' \
        '(- *)'{-v,--version}'[print version build info]' \
        '(-c --config)'{-c+,--config=}"[the configuration file (default $1.conf)]:config file:_files" \
        '(--config-dir --cd)'{--config-dir=,--cd=}"[the directory with additional config files (default $1.conf.d)]:config dir:_files -/" \
        '(-u --update-databases-only)'{-u,--update-databases-only}'[update the databases and stop]'
}

_trinitycore_server() {
    _trinitycore_server_args authserver
}

_trinitycore_worldserver() {
    _trinitycore_server_args worldserver
}
