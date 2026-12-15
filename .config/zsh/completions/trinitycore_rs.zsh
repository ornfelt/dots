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

# The workspace's packages: the name in each crates/* and tools/* Cargo.toml
_trinitycore_rs_packages() {
    local toml line
    local -a values=()
    for toml in $_trinitycore_rs_root/{crates,tools}/*/Cargo.toml(N); do
        for line in "${(@f)$(<$toml)}"; do
            if [[ $line =~ '^name[[:space:]]*=[[:space:]]*"([^"]+)"' ]]; then
                values+=("$match[1]:${toml:h:h:t}/${toml:h:t}")
                break
            fi
        done
    done
    _describe -t packages 'package' values
}

# cargo in the workspace: _runner_cargo's options plus the package, whose features are offered (the
# workspace's root has none), and the aliases of .cargo/config.toml (worldserver with fixed features)
_trinitycore_rs_launch() {
    local REPLY
    custom_completion_root -m $_trinitycore_rs_project $_trinitycore_rs_markers || return 1
    local _trinitycore_rs_root=$REPLY verb=$words[2] package=worldserver
    [[ $verb == (run|r|build|b|build-nobots|check-nobots|build-upstream|run-nobots) ]] && (( CURRENT > 2 )) || return 1
    local -i split=${words[(i)--]}
    if [[ $verb == (run|r|run-nobots) ]] && (( split < CURRENT )); then
        _runner_app _trinitycore_rs_authserver $_trinitycore_rs_root $split
        return 0
    fi
    [[ "$words" == *authserver* ]] && package=authserver
    local _runner_root=$_trinitycore_rs_root/crates/$package
    shift words
    (( CURRENT-- ))
    _arguments -S \
        '(-p --package)'{-p+,--package=}'[the package (the servers\: authserver, worldserver)]:package:_trinitycore_rs_packages' \
        '(-r --release --profile)'{-r,--release}'[the release profile]' \
        '(-r --release)--profile=[a build profile]:profile:(dev release)' \
        '(-F --features --all-features)'{-F+,--features=}'[features of the package, comma separated]:features:_runner_cargo_features' \
        '--no-default-features[without the default features]' \
        '(-F --features)--all-features[every feature]' \
        '--bin=[the binary target]:bin:(authserver worldserver)' \
        '--target=[the target triple]:triple:(x86_64-unknown-linux-gnu x86_64-pc-windows-msvc)' \
        '(-j --jobs)'{-j+,--jobs=}'[parallel jobs]:jobs:(1 4 8)' \
        '--manifest-path=[the Cargo.toml (default the cwd one)]:manifest:_files -g "*.toml"' \
        '(-q --quiet)'{-q,--quiet}'[no cargo output]' \
        '*'{-v,--verbose}'[more cargo output]' \
        '--locked[Cargo.lock as it is]' \
        '--offline[no network]'
    [[ $verb == (run|r|run-nobots) ]] && _runner_separator
    return 0
}

custom_completion_launcher _trinitycore_rs_launch cargo
