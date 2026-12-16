# mangos-classic-rs and mangos-tbc-rs ({code_root_dir}/dev/rs), the Rust ports of CMaNGOS Classic
# and TBC: cargo in their workspaces. The programs' own args are in _cmangos.zsh.
#
#   cargo run --release -p <Tab>                      the packages (mangosd, realmd, the tools)
#   cargo run --release -p mangosd -- --<Tab>
#   cargo build --release -p mangosd --features <Tab>    enable_playerbots, ...
#   ./target/release/mangosd -c <Tab>
#
# copy_runtime_data.py completes from its argparse (_repos.zsh).

_cmangos_rs_launch() {
    local REPLY
    custom_completion_project _cmangos_projects && [[ $custom_completion_found == dev/rs/* ]] || return 1
    _runner_cargo_workspace $REPLY mangosd mangosd=_cmangos_mangosd realmd=_cmangos_realmd \
        ad=_cmangos_ad move_map_gen:MoveMapGen=_cmangos_movemapgen \
        {vmap_extractor=_cmangos_vmap_extractor,vmap_assembler=_cmangos_vmap_assembler}
}

custom_completion_launcher _cmangos_rs_launch cargo
