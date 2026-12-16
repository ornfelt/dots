# ioq3-rs ({code_root_dir}/dev/rs/ioq3-rs), the Rust port of ioquake3: a cargo workspace with a package
# per CMake target.
#
#   cargo xtask <Tab>                               dist, shaders, gfx-release
#   cargo run --release -p ioquake3 -- +set <Tab>   the cvars
#   ./target/dist/release/ioquake3 +devmap <Tab>    the maps
#   cargo build -p renderer_gfx --features <Tab>
#
# The exes complete only inside the project (the C engine's have the same names). ioq3rs.sh, which
# starts the dist build, is in game_launchers.zsh; the engine's command line in _idtech.zsh.

# path under code_root_dir -> the markers of its root
typeset -gA _ioq3_projects=(
    dev/rs/ioq3-rs 'targets/ioquake3/Cargo.toml targets/ioq3ded/Cargo.toml'
)
typeset -ga _ioq3_rs_apps=(ioquake3=_ioq3_rs_client ioq3ded=_ioq3_rs_server)

# -v only as the one arg
_ioq3_rs_engine() {
    local REPLY
    custom_completion_project _ioq3_projects || return 1
    _idtech_args q3 $REPLY code -- '(- *)'{-v,--version}'[print the version and exit]' "$@"
}
_ioq3_rs_client() {
    _ioq3_rs_engine '--uri[connect as a browser link does, the args after it are ignored]:uri:(quake3\://connect/)'
}
_ioq3_rs_server() { _ioq3_rs_engine }
custom_completion_project_exes _ioq3_projects $_ioq3_rs_apps

_ioq3_rs_xtask() {
    local -a specs=(
        '1:task:((dist\:"build everything and lay it out in target/dist" shaders\:"compile the renderer_gfx shaders" gfx-release\:"build the gfx dll as a release"))'
        '--print-only[print the commands, run nothing]'
    )
    [[ $words[2] == dist ]] && specs+=('--release[the release build]')
    _arguments $specs
}

_ioq3_rs_launch() {
    local REPLY
    custom_completion_project _ioq3_projects || return 1
    _runner_cargo_workspace $REPLY ioquake3 $_ioq3_rs_apps xtask=_ioq3_rs_xtask
}
custom_completion_launcher _ioq3_rs_launch cargo
