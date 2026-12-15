# benilla.sh (.benilla) and cenilla.sh (.cenilla): build and start the vanilla WoW clients.
#
#   benilla.sh <Tab>                run, and the checkouts in {code_root_dir}/dev/wow
#   benilla.sh run capture=<Tab>    the capture scenarios (read from the client's source)

# The benilla checkouts (dirs that hold the client crate) and their kinds
_benilla_checkouts() {
    local -a names=($code_root_dir/dev/wow/benilla*/crates/benilla/Cargo.toml(N:h:h:h:t))
    local -a kinds=(
        'plain:the checkout without gfx' 'gfxdll:the checkout with gfx behind a feature'
        'trimmed:the checkout with gfx always'
    )
    _wanted checkouts expl 'checkout' compadd -- $names
    [[ $1 == all ]] && _describe -t kinds 'kind of checkout' kinds
}

# name: "water-noon" (Rust), WORLD("water-noon" and .name = "glue-login" (C)
_nilla_scenarios_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '(name: |name = |^ +[A-Z_]+\()"([a-z0-9-]+)"' ]] && reply+=($match[2])
    done
}

_nilla_scenarios() {
    local -a reply
    local file
    if [[ ${words[1]:t} == cenilla.sh ]]; then
        file=$code_root_dir/dev/wow/cenilla/src/game/capture/scenarios.c
    else
        file=$code_root_dir/dev/wow/benilla/crates/benilla-app/src/capture/scenarios.rs
    fi
    [[ -r $file ]] && custom_completion_cached "scenarios $file" $file -- _nilla_scenarios_read $file
    _wanted scenarios expl 'scenario' compadd -- list $reply
}

_cenilla_trees() {
    local -a trees=($code_root_dir/dev/wow/cenilla/build*(N/:t))
    _wanted trees expl 'build dir' compadd -- $trees
    _files -/
}

# $1.. = the script's own options, then the shared ones
_nilla_options() {
    _word_options "$@" $_word_gfx_options 'build:build it first' \
        'q3:Quake 3 movement (q3_movement)' 'win:windowed at 1600x900 (windowed)' \
        'size=:windowed at this size::(1280x720 1600x900 1920x1080)' \
        'panel:the debug panel open' 'hud:the perf HUD on' 'worldview:the engine viewer' \
        'at=:the engine viewer at <x>,<y>[,<z>]' \
        'host=:the server::(localhost 127.0.0.1 localhost:3724)' 'realm=:the realm' \
        'char=:the character' 'probe:log in as the .probe-identity' 'nosound:no sound' \
        'unattended:reconnect on its own' 'capture=:capture a scenario::_nilla_scenarios' \
        'out=:the capture png::_files' 'fps=:sample this many frames, report, exit::(300 600 1200)' \
        'exit=:exit after this many seconds::(10 30 60)' 'soft:render on the CPU' \
        'validate:the Vulkan validation layer' 'data=:the Data dir of the install::_files -/' \
        $_word_common_options
}

_benilla() {
    if (( CURRENT == 2 )); then
        _word_run_commands
        _benilla_checkouts all
    elif (( ! ${words[(I)run]} )); then
        _word_run_commands
    else
        _nilla_options 'release:the optimized build (the default; rel)' 'debug:the dev profile (dev)' \
            'play:release, built incrementally' 'ship:fat LTO, the shipped build (lto)' \
            'player:release without the dev tools' 'dir=:this checkout::_benilla_checkouts all' \
            'nogfx:a gfxdll checkout without gfx'
    fi
}

_cenilla() {
    (( CURRENT == 2 )) && { _word_run_commands; return }
    _nilla_options 'rel:RelWithDebInfo (the default; release)' 'debug:Debug with sanitizers (dev)' \
        'pgo:Release from a PGO profile (ship)' 'player:no dev tools' \
        'clang:Debug with sanitizers, clang' 'tree=:this build dir::_cenilla_trees'
}

custom_completion_script _benilla my_scripts/2025/benilla.sh
custom_completion_script _cenilla my_scripts/2025/cenilla.sh
