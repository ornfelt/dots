# mangos-tbc-cs ({code_root_dir}/dev/cs/mangos-tbc-cs), the C# port of CMaNGOS TBC: one exe, whose
# first arg picks the server (mangosd without one). The servers' args are in _cmangos.zsh.
#
#   dotnet run -c Release -- <Tab>              mangosd or realmd
#   dotnet run -c Release -- mangosd --<Tab>
#   bin/Release/net9.0/mangos-tbc-cs realmd -c <Tab>
#
# copy_runtime_data.py completes from its argparse (_repos.zsh).

_mangos_tbc_cs() {
    local exe=$words[1]
    case $words[2] in
        mangosd|realmd)
            if (( CURRENT > 2 )); then
                local server=$words[2]
                words=("$exe" "${(@)words[3,-1]}")
                (( CURRENT-- ))
                _cmangos_$server
                return
            fi ;;
    esac
    if (( CURRENT == 2 )) && [[ $PREFIX != -* ]]; then
        local -a servers=('mangosd:the world server (the default)' 'realmd:the login server')
        _describe -t servers 'server' servers
        return
    fi
    _cmangos_mangosd
}

custom_completion_register _mangos_tbc_cs mangos-tbc-cs mangos-tbc-cs.exe

_mangos_tbc_cs_launch() {
    local REPLY
    _cmangos_project && [[ $_cmangos_found == dev/cs/mangos-tbc-cs ]] || return 1
    _runner_dotnet $REPLY _mangos_tbc_cs
}

custom_completion_launcher _mangos_tbc_cs_launch dotnet
