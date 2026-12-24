# trinitycore-cs ({code_root_dir}/dev/cs/trinitycore-cs), the C# port of TrinityCore 3.3.5 with
# NPCBots: its servers as their exes and through dotnet run / build:
#
#   ./artifacts/bin/authserver/release/authserver -c <Tab>
#   ./artifacts/bin/worldserver/release/worldserver --<Tab>
#   dotnet run -c Release --project src/Authserver -- --<Tab>
#   dotnet run -c Release --project src/Worldserver -- --<Tab>
#   dotnet build trinitycore-cs.slnx -p:ENABLE_NPCBOTS<Tab>     the build switches (CMake options)
#   dotnet build <Tab>                                         the projects and the solution
#
# The C++ builds and the other ports have an authserver and a worldserver too, so all of it
# completes only inside this tree. The server args are in _trinitycore.zsh (-s / --service is
# Windows only, so it is in trinitycore_cs.ps1 and not here); worldserver takes the same ones as
# authserver (run 107 of the port, its Main.cpp), with worldserver.conf / worldserver.conf.d as the
# defaults.

typeset -gA _trinitycore_cs_projects=(
    dev/cs/trinitycore-cs 'trinitycore-cs.slnx src/Authserver/authserver.csproj'
)

custom_completion_project_exes _trinitycore_cs_projects authserver=_trinitycore_server worldserver=_trinitycore_worldserver

_trinitycore_cs_launch() {
    local REPLY
    custom_completion_project _trinitycore_cs_projects || return 1
    _runner_dotnet_solution $REPLY trinitycore-cs.slnx src/Directory.Build.props authserver=_trinitycore_server worldserver=_trinitycore_worldserver
}

custom_completion_launcher _trinitycore_cs_launch dotnet
