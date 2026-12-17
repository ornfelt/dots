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

# --- The benilla checkouts themselves -------------------------------------------------------------
# Inside any checkout of the benilla tree ({code_root_dir}/dev/wow/benilla, -gfx, -trimmed, -ref-main,
# -upstream; the markers find it), its programs, cargo and scripts/:
#
#   benilla-extract <Tab>           the clap programs, read from the checkout's own source
#   benilla-world --<Tab>           (_rsargs.zsh): benilla-extract, benilla-auth, benilla-world
#   benilla-visual <Tab>            the hand-written ones: benilla-visual, mpqx, blpx
#   cargo run --bin benilla-extract -- <Tab>   cargo run / build / play, and the program after --
#   scripts/visual.sh <Tab>         cine.sh, doc-tests.sh, genmap.sh, soundprobe.sh, unit-tests.sh,
#                                   visual.sh, gen-message-catalog.py, sync-reference.py, doc-links.py,
#                                   pass-span-lint.py (the argparse ones by _repos.zsh)
#
# benilla and benilla-worldview take no args (env vars, as benilla.sh sets them).

typeset -gA _benilla_projects=(dev/wow/benilla 'crates/benilla-app/Cargo.toml crates/benilla-visual/src/main.rs')

# A clap program of the checkout, from its source
_benilla_clap() {
    local REPLY
    custom_completion_project _benilla_projects || { _default; return }
    _rs_clap_bin $REPLY $1 && _rs_clap -f $REPLY || _default
}
_benilla_extract() { _benilla_clap benilla-extract }
_benilla_auth() { _benilla_clap benilla-auth }
_benilla_world() { _benilla_clap benilla-world }

_benilla_visual_commands() {
    local -a visual_commands=(
        'diff:two PNGs, MAE and a heat map' 'diff-dir:the PNGs of two dirs, by name'
        'flicker:a burst of frames: the envelope and the toggles' 'hotspot:crop the toggling runs into a contact sheet'
        "series:one pixel's rgb / luma per frame" 'flow:sub-pixel motion per frame pair'
        "edge:a silhouette's sub-pixel position along a scanline" 'compose-dir:a | b side by side per image'
        'stat:min / mean / max of an image or a rect' 'crop:cut and zoom a window'
    )
    _describe -V -t commands 'command' visual_commands
}

# Its options go anywhere on the line and every one but -h takes a value
_benilla_visual() {
    local -a positionals=()
    local cmd=
    local -i at
    for (( at = 2; at < CURRENT; at++ )); do
        if [[ $words[at] == -(h|-help) ]]; then
            continue
        elif [[ $words[at] == -* ]]; then
            (( at++ ))
        else
            cmd=$words[at]
            break
        fi
    done
    case $cmd in
        diff) positionals=('2:a.png:_files -g "*.png"' '3:b.png:_files -g "*.png"') ;;
        diff-dir|compose-dir) positionals=('2:dir a:_files -/' '3:dir b:_files -/') ;;
        flicker|hotspot|series|flow|edge) positionals=('2:burst dir:_files -/') ;;
        stat|crop) positionals=('2:image:_files -g "*.png"') ;;
    esac
    _arguments \
        '--out[the output png or dir]:out:_files' \
        '--fail[exit non-zero above this MAE]:mae:(0 0.5 1.5)' \
        '--amplify[heat map gain (default 8)]:gain:(4 8 16)' \
        '--toggle-delta[smallest step that counts as a direction change (default 4)]:delta:(4 8)' \
        '--pad[context pixels around a hotspot crop (default 24)]:pixels:(24)' \
        '--at[pixels: x,y;x,y (series, crop) or x0,y,x1 (edge)]:points:' \
        '--rect[a rect: x,y,w,h]:rect:' \
        '--scale[nearest-neighbour zoom of crop (default 1)]:scale:(1 2 4 8)' \
        '(- *)'{-h,--help}'[print the usage]' \
        '1:command:_benilla_visual_commands' $positionals
}

_benilla_mpqx() {
    _arguments '1:data dir:_files -/' '2:virtual path (as patch.MPQ lists it):' '3:out file:_files'
}

_benilla_blpx() {
    _arguments '1:blp:_files -g "*.(blp|BLP)"' '2:out (.ppm, or .rgba for raw RGBA8):_files'
}

# --- cargo in a checkout ---

_benilla_launch() {
    local REPLY
    custom_completion_project _benilla_projects || return 1
    _runner_cargo_workspace $REPLY benilla benilla= benilla-worldview= \
        benilla-formats:benilla-extract=_benilla_extract benilla-formats:mpqx=_benilla_mpqx \
        benilla-blp:blpx=_benilla_blpx benilla-protocol:benilla-auth=_benilla_auth \
        benilla-protocol:benilla-world=_benilla_world benilla-visual=_benilla_visual
}
custom_completion_launcher _benilla_launch cargo
custom_completion_project_exes _benilla_projects benilla-extract=_benilla_extract benilla-auth=_benilla_auth \
    benilla-world=_benilla_world benilla-visual=_benilla_visual mpqx=_benilla_mpqx blpx=_benilla_blpx

# --- scripts/ ---

# the names in probe_key_by_name ("W" => KeyCode::KeyW)
_benilla_probe_keys_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^[[:space:]]+"([A-Za-z0-9]+)" => KeyCode::' ]] && reply+=($match[1])
    done
}

_benilla_probe_keys() {
    local -a reply
    local file=$_benilla_root/crates/benilla-app/src/capture/probes/act.rs
    [[ -r $file ]] && custom_completion_cached "benilla probe keys $file" $file -- _benilla_probe_keys_read $file
    _wanted keys expl 'key to hold' compadd -a reply
}

# The workspace's packages, --workspace first
_benilla_packages() {
    local -a reply packages
    custom_completion_cached "cargo packages $_benilla_root" $_benilla_root/Cargo.toml \
        $_benilla_root/{crates,tools,apps,contrib,modules,targets}(N/) -- _runner_cargo_packages_read $_benilla_root
    packages=(${reply%%:*})
    _wanted packages expl 'package' compadd -a packages
}

_benilla_scripts() {
    local REPLY _benilla_root
    # another repo's script of that name: the bash fallback, else files
    custom_completion_project _benilla_projects || { _repos_sh_launch || _default; return }
    _benilla_root=$REPLY
    local -a reply _runner_packages
    case ${words[1]:t} in
        cine.sh) _arguments \
            '--at[park the body here first]:x,y,z,orientation:(-8913,554,94,0)' \
            '--key[hold this key for 3 s mid-shot]:key:_benilla_probe_keys' \
            '--keep[keep the raw log and trace]' \
            '1:cinematic id (default 81):((81\:the\ human\ intro 41\:the\ dwarf\ intro 61\:the\ night\ elf\ intro))' ;;
        doc-tests.sh) _arguments '--workspace[every workspace library]' '*:package:_benilla_packages' ;;
        genmap.sh) _arguments '--check[write into a scratch dir, for the gates]' ;;
        unit-tests.sh|soundprobe.sh)
            local _runner_root=$_benilla_root/crates/benilla _runner_workspace=$_benilla_root
            _runner_cargo_specs
            [[ ${words[1]:t} == unit-tests.sh ]] && reply+=(
                '--workspace[every package]' '--lib[the library tests]' '--bins[the binary tests]'
                '--tests[the integration tests]' '--doc[the doctests (cargo test only)]'
                '*'{-p+,--package=}'[a package]:package:_benilla_packages'
                '*--exclude=[leave a package out]:package:_benilla_packages'
            )
            _arguments -S $reply ;;
        visual.sh)
            local -a script_commands=(
                'list:print the scenario names' 'capture:capture every scenario into a dir'
                'baseline:capture into target/visual/baseline' 'diff:capture a candidate and diff it with the baseline'
                'selfcheck:capture twice from one build, demand identical'
            )
            if (( CURRENT == 2 )); then
                _describe -V -t commands 'command' script_commands
            elif [[ $words[2] == capture ]] && (( CURRENT == 3 )); then
                _files -/
            elif [[ $words[2] == selfcheck ]] && (( CURRENT == 3 )); then
                _message 'tolerance, MAE (default 0)'
            elif [[ $words[2] == diff ]]; then
                # the rest goes to benilla-visual diff-dir
                words=($words[1] "${(@)words[3,-1]}")
                (( CURRENT-- ))
                _arguments '--fail[exit non-zero above this MAE]:mae:(0 0.5 1.5)' \
                    '--amplify[heat map gain (default 8)]:gain:(4 8 16)'
            fi ;;
        gen-message-catalog.py) _arguments '--check[fail when the .rs is not what it generates]' \
            '1:table (default reference/messages.tsv):_files -g "*.tsv"' ;;
        sync-reference.py) _arguments "--check[compare with the checkout's tables, write nothing]" \
            '1:benilla-re checkout:_files -/' ;;
        doc-links.py) _arguments '--report[the benign counts too]' '(- *)'{-h,--help}'[print the help]' ;;
        pass-span-lint.py) _arguments '*:file or dir (default crates):_files' ;;
        *) _default ;;
    esac
}
custom_completion_script _benilla_scripts scripts/{cine,doc-tests,genmap,unit-tests,soundprobe,visual}.sh \
    scripts/{gen-message-catalog,sync-reference,doc-links,pass-span-lint}.py
