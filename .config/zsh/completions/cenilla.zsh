# The scripts of cenilla ({code_root_dir}/dev/wow/cenilla, the WoW client in C; its launcher
# cenilla.sh is in benilla.zsh). The client itself takes no args: env vars (WOW_CAPTURE,
# WOW_GFX_WINDOW, ...).
#
#   tools/capture_sweep.sh <Tab>    window:device pairs, also lvp:vk (lavapipe) and soft:<device>
#   tools/fps_matrix.sh             <label> <binary> [pairs]
#   tools/sample.sh <Tab>           the running clients
#   tools/sync_shaders.sh <Tab>     the tags and branches of benilla (also sync_ui_assets.sh)
#   difftest/difftest.py <Tab>      its SUITES

_cenilla_pairs() {
    local -a pairs=({x11,glfw,sdl}:{gl4,gl3,gles3,vk} "$@")
    _wanted pairs expl 'window:device' compadd -F words -a pairs
}

_cenilla_capture_sweep() {
    _arguments '*:window\:device: _cenilla_pairs lvp\:vk soft\:gl4 soft\:gl3 soft\:gles3'
}

_cenilla_fps_matrix() {
    _arguments \
        '1:label (a name for the CSV rows):(cenilla benilla)' \
        '2:client binary:_files' \
        '*:window\:device (default all): _cenilla_pairs'
}

# <project>/build*
_cenilla_build_dirs() {
    local -aU dirs=(build-release ${words[1]:h:h}/build*(N/:t))
    _wanted dirs expl 'release build dir (default build-release)' compadd -a dirs
}

_cenilla_clients() {
    local line
    local -a clients=()
    for line in ${(f)"$(pgrep -l 'cenilla|benilla' 2>/dev/null)"}; do
        clients+=("${line%% *}:${line#* }")
    done
    _describe -t processes 'running client' clients
}

_cenilla_sample() {
    _arguments '1:pid:_cenilla_clients' '2:samples (default 300):(300 1000)' \
        '3:interval in seconds (default 0.03):(0.03 0.015)'
}

# the revisions of the benilla checkout the script copies from
_cenilla_benilla_refs() {
    local benilla=${BENILLA_DIR:-${code_root_dir:-$HOME}/dev/wow/benilla}
    local -a refs=(${(f)"$(git -C $benilla for-each-ref --sort=-committerdate --count=100 \
        --format='%(refname:short)' refs/tags refs/heads refs/remotes 2>/dev/null)"})
    _wanted refs expl 'benilla revision (default trimmed-bevy-frozen)' compadd -a refs
}

_cenilla_sync() { _arguments '1:revision:_cenilla_benilla_refs' }

_cenilla_shaders() {
    local -a shaders=(${words[1]:h}/src/*.vs.gfxs(N:t))
    _wanted shaders expl 'shader (default all)' compadd -F words -- ${shaders%.vs.gfxs}
}
_cenilla_compile() { _arguments '*:shader:_cenilla_shaders' }

_cenilla_difftest() { _arguments "*:suite (default all): _py_values suite SUITES ${(q)words[1]}" }

_cenilla_compare_systems() {
    _arguments '1:sampled stacks of the Rust:_files -g "*.json"' '2:sampled stacks of the C:_files -g "*.json"' \
        '3:mean frame time of the Rust in ms:' '4:mean frame time of the C in ms:'
}

custom_completion_script _cenilla_capture_sweep cenilla/tools/capture_sweep.sh
custom_completion_script _cenilla_fps_matrix cenilla/tools/fps_matrix.sh
custom_completion_script _cenilla_sample cenilla/tools/sample.sh
custom_completion_script _cenilla_sync cenilla/tools/sync_shaders.sh cenilla/tools/sync_ui_assets.sh
custom_completion_script _cenilla_compile cenilla/src/render/shaders/compile.sh
custom_completion_script _cenilla_difftest cenilla/difftest/difftest.py
custom_completion_script _cenilla_compare_systems cenilla/tools/compare_systems.py

_cenilla_pgo() { _arguments '1:release build dir:_cenilla_build_dirs' }
custom_completion_script _cenilla_pgo cenilla/tools/pgo.sh
