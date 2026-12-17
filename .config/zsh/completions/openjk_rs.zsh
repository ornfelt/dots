# openjk-rs ({code_root_dir}/dev/rs/openjk-rs), the Rust port of OpenJK: a cargo workspace with a
# package per CMake target.
#
#   cargo xtask dist --<Tab>
#   cargo run --release -p openjk -- +set <Tab>                        the cvars
#   ./target/dist/release/JediAcademy/openjk_sp.x86_64 +devmap <Tab>   the maps
#   cargo build --profile <Tab>                                        dev-fast, ...
#
# The exes complete only inside the project. The C++ engine ({code_root_dir}/dev/cpp/OpenJK, the
# fork) builds the same exes with the same args: they complete inside its tree too. openjk_rs.sh,
# which starts the dist build, is in game_launchers.zsh, the player mod scripts in
# openjk_player_mods.zsh, the engine's command line in _idtech.zsh.

# path under code_root_dir -> the markers of its root
typeset -gA _openjk_projects=(
    dev/rs/openjk-rs 'targets/openjk_sp/Cargo.toml targets/openjkded/Cargo.toml'
    dev/cpp/OpenJK 'shared/sys/sys_main.cpp codemp/CMakeLists.txt'
)
typeset -ga _openjk_rs_apps=(
    openjk=_openjk_rs_mp openjkded=_openjk_rs_mp openjk_sp=_openjk_rs_sp openjo_sp=_openjk_rs_jo
)

# _openjk_rs_engine <game> <source dir>...
_openjk_rs_engine() {
    local REPLY game=$1
    shift
    custom_completion_project _openjk_projects || return 1
    _idtech_args $game $REPLY "$@" shared -- \
        '-maxfds[the most files that the engine may open]:files:(1024 4096 8192)'
}
_openjk_rs_mp() { _openjk_rs_engine ja_mp codemp }
_openjk_rs_sp() { _openjk_rs_engine ja_sp code }
_openjk_rs_jo() { _openjk_rs_engine jo code codeJK2 }

# cargo's binaries have no suffix, the ones of xtask dist have the arch
() {
    local app
    for app in $_openjk_rs_apps; do
        custom_completion_project_exes _openjk_projects $app ${app%%=*}.$CPUTYPE=${app#*=}
    done
}

_openjk_rs_xtask() {
    _arguments \
        '1:task:((dist\:"build everything and lay it out in target/dist"))' \
        '--release[the release build]'
}

_openjk_rs_launch() {
    local REPLY
    custom_completion_project _openjk_projects && [[ $custom_completion_found == dev/rs/* ]] || return 1
    _runner_cargo_workspace $REPLY openjk $_openjk_rs_apps xtask=_openjk_rs_xtask
}
custom_completion_launcher _openjk_rs_launch cargo
