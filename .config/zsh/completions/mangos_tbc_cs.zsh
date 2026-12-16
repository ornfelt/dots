# mangos-tbc-cs ({code_root_dir}/dev/cs/mangos-tbc-cs), the C# port of CMaNGOS TBC: one exe, whose
# first arg picks the server (mangosd without one). The servers' args are in _cmangos.zsh.
#
#   dotnet run -c Release -- <Tab>              mangosd or realmd
#   dotnet run -c Release -- mangosd --<Tab>
#   bin/Release/net9.0/mangos-tbc-cs realmd -c <Tab>
#
# copy_runtime_data.py completes from its argparse (_repos.zsh).

_mangos_tbc_cs() {
    _runner_first_word _cmangos_mangosd \
        'mangosd=_cmangos_mangosd:the world server (the default)' 'realmd=_cmangos_realmd:the login server'
}

custom_completion_register _mangos_tbc_cs mangos-tbc-cs mangos-tbc-cs.exe

_mangos_tbc_cs_launch() {
    local REPLY
    custom_completion_project _cmangos_projects && [[ $custom_completion_found == dev/cs/mangos-tbc-cs ]] || return 1
    _runner_dotnet $REPLY _mangos_tbc_cs
}

custom_completion_launcher _mangos_tbc_cs_launch dotnet
