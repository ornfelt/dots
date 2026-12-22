# The TrinityCore 3.3.5 (with NPCBots) servers' args, shared by the files of the trees that build
# them: trinitycore_rs.zsh (the Rust port and the C++ tree) and trinitycore_cs.zsh (the C# port).
# They are the C++ GetConsoleArguments' options of authserver (worldserver takes the same ones);
# -s / --service exists on Windows only, so it is in _trinitycore.ps1 and not here.
#
#   _trinitycore_server   the _arguments of a server

_trinitycore_server() {
    _arguments \
        '(- *)'{-h,--help}'[print usage message]' \
        '(- *)'{-v,--version}'[print version build info]' \
        '(-c --config)'{-c+,--config=}'[the configuration file (default authserver.conf)]:config file:_files' \
        '(--config-dir --cd)'{--config-dir=,--cd=}'[the directory with additional config files (default authserver.conf.d)]:config dir:_files -/' \
        '(-u --update-databases-only)'{-u,--update-databases-only}'[update the databases and stop]'
}
