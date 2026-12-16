# mangos-classic-cs ({code_root_dir}/dev/cs/mangos-classic-cs), the C# port of CMaNGOS Classic: its
# servers and contrib tools, each as its exe and through dotnet run:
#
#   mangosd / realmd   ./artifacts/bin/mangosd/release/mangosd -c <Tab>
#                      dotnet run -c Release --project src/Mangosd -- --<Tab>
#   ad                 ./artifacts/bin/ad/release/ad -i <Tab>
#   vmap_extractor     ./artifacts/bin/vmap_extractor/release/vmap_extractor -d <Tab>
#   vmap_assembler     ./artifacts/bin/vmap_assembler/release/vmap_assembler <Tab>
#   MoveMapGen         ./artifacts/bin/MoveMapGen/release/MoveMapGen --workdir <Tab>
#   dotnet build       dotnet build mangos-classic-cs.slnx -p:BUILD_PLAYERBOTS<Tab>
#
# The exes' args are in _cmangos.zsh, shared with the other CMaNGOS ports. All of it completes only
# inside this project (or with a path into it on the line). The -p: switches and the projects are
# read from the tree.

_mangos_classic_cs_launch() {
    local REPLY
    custom_completion_project _cmangos_projects && [[ $custom_completion_found == dev/cs/mangos-classic-cs ]] || return 1
    _runner_dotnet_solution $REPLY mangos-classic-cs.slnx src/Directory.Build.props $_cmangos_apps
}

custom_completion_launcher _mangos_classic_cs_launch dotnet
