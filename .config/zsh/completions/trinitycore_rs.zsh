# trinitycore-rs ({code_root_dir}/dev/rs/trinitycore-rs), the Rust port of TrinityCore 3.3.5 with
# NPCBots: a cargo workspace. Its servers have common names (the C++ builds and the other ports have
# an authserver too), so they complete only inside its tree (the typed exe or the cwd):
#
#   ./target/release/authserver -c <Tab>
#   cargo run --release -p <Tab>              the workspace's packages
#   cargo build -p authserver --features <Tab>   the features of the package on the line (else worldserver's)
#   cargo run -p authserver -- --<Tab>
#
# -s / --service exists on Windows only, so it is in trinitycore_rs.ps1 and not here. worldserver
# takes no args until it is ported; it gets the same ones then.

typeset -g _trinitycore_rs_project=dev/rs/trinitycore-rs
typeset -ga _trinitycore_rs_markers=(crates/authserver/Cargo.toml crates/shared/src/realm/client_build_info.rs)

_trinitycore_rs_authserver() {
    local REPLY
    custom_completion_root -m $_trinitycore_rs_project $_trinitycore_rs_markers || { _default "$@"; return }
    _arguments \
        '(- *)'{-h,--help}'[print usage message]' \
        '(- *)'{-v,--version}'[print version build info]' \
        '(-c --config)'{-c+,--config=}'[the configuration file (default authserver.conf)]:config file:_files' \
        '(--config-dir --cd)'{--config-dir=,--cd=}'[the directory with additional config files (default authserver.conf.d)]:config dir:_files -/' \
        '(-u --update-databases-only)'{-u,--update-databases-only}'[update the databases and stop]'
}

custom_completion_register _trinitycore_rs_authserver authserver

# worldserver is what cargo runs without -p
_trinitycore_rs_launch() {
    local REPLY
    custom_completion_root -m $_trinitycore_rs_project $_trinitycore_rs_markers || return 1
    _runner_cargo_workspace $REPLY worldserver {worldserver,authserver}=_trinitycore_rs_authserver
}

custom_completion_launcher _trinitycore_rs_launch cargo
