# The other scripts and small programs of gfx ({code_root_dir}/dev/x/gfx), beside the ones in gfx_c*.zsh,
# gfx_viewers.zsh, wc_testing.zsh and wow_exports.zsh:
#
#   render_exported_backend_tests.py, view_collision_backend_tests.py, wc_testing_backend_tests.py,
#   libwow_dll/libwow_backend_tests.py               python ..._tests.py --lang cs,<Tab>
#   cc_prompt_runner.py, cc_prompt_runner_cfg.py, cc_wecterm_runner.py, send_hotkey.py, send_keys_at.py
#   {my_notes_path}/ai/co_prompt_runner_cfg.py       the copilot one: --project <Tab>
#   dump_lib_exports.py / .sh, find_lib_projects.py, sync_*.py, diff_gfx.py, every sync_libwow.py
#   */generate_shaders.sh                            ./generate_shaders.sh shader3d,<Tab>
#   sync_gfx.sh (gfx_dll/gfx, voxel), wow-rs-gfx/sync_dbg_shaders.sh
#   the shader compiler ports (wc_compiler_{cs,go,java,py,rs}) and their diff / test scripts
#   voxel, wow-rs, wow-rs-gfx and the python demos (lrc, hud_debug, shader_demo, obj_render, rnd)
#
# The python scripts' options are read from their source (_pyargs.zsh): only the values that argparse
# does not know are given here.

# --- the backend tests ---------------------------------------------------------------------------

_gfx_tests_render_projects() {
    local -a names=(${words[1]:h}/render_exported_*(N/:t))
    _runner_comma_list projects 'project' ${${names#render_exported_}/%/:}
}

_gfx_tests_collision_projects() {
    _runner_comma_list projects 'project' py: gfx_py: gfx_cs: gfx_go: gfx_java: gfx_rs:
}

# default: no -x / -w given to the app
_gfx_tests_devices_default() {
    _runner_comma_list devices 'gfx device' "default:the app's own choice" 'gl4:OpenGL 4' 'gl3:OpenGL 3' \
        'gles3:OpenGL ES 3' 'vk:Vulkan'
}

_gfx_tests_windows_default() {
    _runner_comma_list windows 'gfx window' "default:the app's own choice" 'x11:Native X.org' 'glfw:GLFW' \
        'sdl:SDL' 'wayland:Native wayland'
}

_gfx_render_exported_tests() {
    _py_argparse '--lang=_gfx_comma_names language LANGS' '--kind=_gfx_comma_names kind KINDS' \
        '--variant=_gfx_comma_names variant VARIANTS' '--project=_gfx_tests_render_projects' \
        '--device=_gfx_comma_devices' '--window=_gfx_comma_windows' \
        '--category=_gfx_comma_names category CATEGORIES' '--config=_gfx_comma_names configuration CONFIGS' \
        '--m2=_files -g "*.obj"' '--wmo=_files -/'
}

_gfx_view_collision_tests() {
    _py_argparse '--lang=_gfx_comma_names language LANGS' '--variant=_gfx_comma_names variant VARIANTS' \
        '--project=_gfx_tests_collision_projects' \
        '--device=_gfx_comma_devices' '--window=_gfx_comma_windows' \
        '--category=_gfx_comma_names category CATEGORIES' '--config=_gfx_comma_names configuration CONFIGS' \
        '--input=_files -g "*.wctris"'
}

_gfx_wc_testing_tests() {
    _py_argparse '--lang=_gfx_comma_names language LANGS' '--backend=_gfx_comma_names backend BACKENDS' \
        '--app=_gfx_comma_names app APPS' '--mode=_gfx_comma_names mode MODES' \
        '--device=_gfx_tests_devices_default' '--window=_gfx_tests_windows_default' '--game-path=_files -/'
}

# --- keys and the claude runners -----------------------------------------------------------------

# the backends are dicts of classes; send_keys_at.py and the runners import send_hotkey.py's
_gfx_key_backends() {
    local -a names=('auto:the first that works (the default)' 'pynput:python pynput' 'windows:SendInput'
        'xdotool:X11' 'ydotool:uinput, wayland too' 'tmux-keys:keys straight into tmux')
    [[ ${words[1]:t} == send_hotkey.py ]] && names+=('tmux:tabs through tmux' 'wezterm:tabs through wezterm')
    _describe -t backends 'keystroke backend' names
}

_gfx_key_combos() {
    local -a combos=('enter' 'ctrl+tab' 'ctrl+shift+tab' 'alt+h' 'alt+shift+h' 'ctrl+c' 'esc' 'tab')
    [[ ${words[1]:t} == send_keys_at.py ]] && combos+=('1s' '3s' '10s')
    _wanted combos expl 'key combo' compadd -- $combos
}

_gfx_key_scripts() {
    _py_argparse '--backend=_gfx_key_backends' '--hotkey=_gfx_key_combos' 'keys=_gfx_key_combos' '--keys=_gfx_key_combos' \
        '--at=(10am 11pm 23\:00 4am)' '--in=(30s 5m 30m 1h)' '--gap=(0.5s 1s 5s)' '--first=(0 3s 5s 10s)' \
        '--repeat-mode=(round-robin sequential)' '--skill=(/rust-c-wezterm)' '--runs=(0 1 5 10)' \
        '--hook-timeout=(30m 1h 2h)' '--post-delay=(10s 1m 5m)' '--repeat-delay=(10s 1m 5m)'
}

# reply = `<name>:<prompt>` per [project] section of the config $1
_gfx_prompt_projects_read() {
    local line section= name= match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line =~ '^[[:space:]]*\[[[:space:]]*([A-Za-z_]+)[[:space:]]*\]' ]]; then
            section=${(L)match[1]}
            name=
        elif [[ $section == project && $line =~ '^(name|prompt)[[:space:]]*=[[:space:]]*(.*[^[:space:]])' ]]; then
            if [[ $match[1] == name ]]; then
                name=$match[2]
                reply+=("${name//:/\\:}")
            elif [[ -n $name ]]; then
                reply[-1]+=":$match[2]"
            fi
        fi
    done
}

# the projects of --config's file, else of the script's own CONFIG_FILE ({my_notes_path}/...)
_gfx_prompt_projects() {
    local file= line
    local -a reply
    local -i at=${words[(I)--config]}
    if (( at && at < CURRENT - 1 )); then
        file=${(Q)words[at+1]}
    elif (( at = ${words[(I)--config=*]} )); then
        file=${(Q)words[at]#*=}
    else
        for line in "${(@f)$(<$words[1])}"; do
            [[ $line == 'CONFIG_FILE = "'* ]] && { file=${${line#*\"}%\"*}; break }
        done
    fi
    file=${${file/#\~/$HOME}/#\{my_notes_path\}/$my_notes_path}
    [[ -r $file ]] || { _message "project (no config $file)"; return 1 }
    custom_completion_cached "prompt runner projects $file" $file -- _gfx_prompt_projects_read $file
    _describe -t projects 'project (or the skill of its prompt)' reply
}

# the overrides for one run; everything else is set in the config file
_gfx_prompt_runner_cfg() {
    _py_argparse -a '1:word:(help)' '--project=_gfx_prompt_projects' '--start-at=(now 22\:00 23\:00 06\:00)' \
        '--config=_files -g "*.cfg"'
}

# --- the libraries -------------------------------------------------------------------------------

typeset -ga _gfx_build_configs=('--configuration=(Debug Release)')

# the .sh takes the options of the .py
_gfx_dump_lib_exports() { _py_argparse -f ${words[1]:r}.py '--path=_files' '--diff-against=_files' }

_gfx_lib_scripts() {
    _py_argparse $_gfx_build_configs '--path=_files -/' '--name=(GfxInterop.cs)' 'target=_files -/' \
        '--lang=(c csharp go java python rust)' 'lang_pos=(c csharp go java python rust)' '--exclude='
}

# a copy of the gfx lib <-> wc_clean_new's; the default differs per copy
_gfx_sync_gfx() {
    if [[ $words[1] == */gfx_dll/gfx/* ]]; then
        _arguments '1:reverse:((true\:"this dir -> wc_clean_new (the default)" false\:"print the command for the other way"))'
    else
        _arguments '1:reverse:((false\:"lib/gfx -> wc_clean_new (the default)" true\:"wc_clean_new -> lib/gfx"))'
    fi
}

_gfx_sync_dbg_shaders() { _arguments '1:mode:((id\:"terrain_debug_id (the default)" tex\:"terrain_debug_tex"))' }

# generate_shaders.sh [<name>[,<name>]]...: the shaders=( ) of the script
_gfx_generate_shaders_read() {
    local line
    local -i inside=0
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == 'shaders=('* ]]; then
            inside=1
        elif (( inside )); then
            [[ $line == \)* ]] && break
            [[ $line =~ '^[[:space:]]*"([^"]+)"' ]] && reply+=("$match[1]:")
        fi
    done
}

_gfx_generate_shaders_names() {
    local -a reply
    [[ -r $words[1] ]] || return 1
    custom_completion_cached "gfx generate $words[1]" $words[1] -- _gfx_generate_shaders_read $words[1]
    _runner_comma_list shaders 'shader' $reply
}

_gfx_generate_shaders() { _arguments '*:shaders (default all):_gfx_generate_shaders_names' }

# --- the shader compiler ports -------------------------------------------------------------------

# every backend: it writes the shaders of the other OS too
_wc_compiler_backends() {
    _runner_comma_list backends 'shader backend' 'gl3:OpenGL 3' 'gl4:OpenGL 4' 'gles3:OpenGL ES 3' \
        'vk:Vulkan (SPIR-V, needs glslangValidator)' 'd3d9:Direct3D 9' 'd3d11:Direct3D 11' 'd3d12:Direct3D 12'
}

_wc_compiler_app() {
    _arguments \
        '-t[the shader type]:type:((vs\:"vertex shader" fs\:"fragment shader" gs\:"geometry shader"))' \
        '-x[the backends to compile for, comma separated]:backends:_wc_compiler_backends' \
        '-i[the source]:gfxs file:_files -g "*.gfxs"' \
        '-o[the compiled shader]:gfx file:_files -g "*.gfx"'
}

_wc_compiler_launch() {
    _gfx_projects_launch \
        'dotnet|wc_compiler_cs.csproj|/wc_compiler_cs|_wc_compiler_app' \
        'go|go.mod|/wc_compiler_go|_wc_compiler_app' \
        'cargo|Cargo.toml|/wc_compiler_rs|_wc_compiler_app' \
        'build.sh|src/main/java|/wc_compiler_java|_wc_compiler_app'
}

# the presets of wc_compiler_test/run_all_tests.py: name -> the dir under $code_root_dir
_wc_compiler_presets_read() {
    local line
    local -i inside=0
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == PRESETS:*'= {' ]]; then
            inside=1
        elif (( inside )); then
            [[ $line == \}* ]] && break
            [[ $line =~ '^[[:space:]]+"([^"]+)":[[:space:]]+"([^"]+)"' ]] && reply+=("$match[1]:$match[2]")
        fi
    done
}

_wc_compiler_presets() {
    local -a reply presets
    local file=${words[1]:h:h}/wc_compiler_test/run_all_tests.py
    [[ -r $file ]] || return 1
    custom_completion_cached "wc_compiler presets $file" $file -- _wc_compiler_presets_read $file
    presets=($reply)
    _describe -t presets 'preset' presets
}

# a preset, or a dir with the shader dirs in it
_wc_compiler_src_roots() { _alternative 'presets:preset:_wc_compiler_presets' 'dirs:shader root:_files -/' }

_wc_compiler_setup_test() { _arguments '1:preset (default wc_clean_new):_wc_compiler_presets' }

_wc_compiler_scripts() {
    _py_argparse '--preset=_wc_compiler_presets' '--src-root=_wc_compiler_src_roots' \
        '--backend=(0 1 2 3 4 5 6 7)' '--max-diff-lines=(50 200 1000)'
}

# --- the programs --------------------------------------------------------------------------------

_gfx_voxel_app() {
    local -a reply
    gfx_completion_specs -s -X jkg device window
    _arguments $reply '(- *)-h[print the help]'
}

_gfx_wow_rs_maps() {
    local -a maps=(
        'azeroth:Eastern Kingdoms' 'kalimdor:Kalimdor' 'expansion01:Outland' 'pvpzone01:Alterac Valley'
        'pvpzone02:Azshara Crater' 'pvpzone03:Warsong Gulch' 'pvpzone04:Arathi Basin' 'pvpzone05:Nagrand Arena'
    )
    _describe -t maps 'map' maps
}

_gfx_wow_rs_app() { _arguments '1:map (default pvpzone05):_gfx_wow_rs_maps' }

_gfx_wow_rs_gfx_app() {
    _arguments \
        '-w[the window backend]:window:_gfx_windows' \
        '-x[the device backend]:device: _gfx_devices jkg' \
        '(1)-m[the map]:map:_gfx_wow_rs_maps' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-m)1:map:_gfx_wow_rs_maps'
}

_gfx_wow_rs_launch() {
    _gfx_projects_launch 'cargo|Cargo.toml|/wow-rs|_gfx_wow_rs_app' 'cargo|Cargo.toml|/wow-rs-gfx|_gfx_wow_rs_gfx_app'
}

_gfx_shader_demos() { _py_values 'shader' DEMO_INFO $words[1] }

_gfx_py_demos() {
    _py_argparse '--device-backend=_gfx_devices jkg' '--window-backend=_gfx_windows' \
        '--width=(960 1280 1920)' '--height=(720 960 1080)' '--runners=(3 4 5 6 7 8)' \
        '--velocities=(0,1,3,4,7 0,1,3,5,7,11)' '--speed=(0.1 0.3 0.8 1 2)' '--pause-on-lonely=(0 1 2 5)' \
        'shader=_gfx_shader_demos' 'files=_files -g "*.glb"' 'model=_files -g "*.glb"'
}

_gfx_arena_elements() {
    local -a reply
    local file=${words[1]:h}/game/spells.py
    [[ -r $file ]] && custom_completion_cached "arena elements" $file -- _py_table_read ELEMENTS $file
    _wanted elements expl 'element' compadd -- ${reply%%:*}
}

_gfx_arena_models() { _py_words 'model' MODEL_KEYS ${words[1]:h}/settings.py }

_gfx_arena_app() {
    _py_argparse '--model=_gfx_arena_models' '--map=((0\:"Sunscar Arena" 1\:"Frostgate Keep"))' '--element=_gfx_arena_elements' \
        '--bots=(1 3 5 7)' '--smoke=(60 300 1000)' '--showcase=_files -g "*.png"'
}

_gfx_pyq3_app() {
    _py_argparse '--bots=(1 3 5 7)' '--fraglimit=(10 20 50)' '--model=((0\:trooper 1\:scout 2\:tank))' \
        '--fov=(90 100 110)' '--width=(1280 1920)' '--height=(720 1080)'
}

_gfx_voxel_pairs() {
    local -a pairs=({x11,glfw,sdl}:{gl4,gl3,gles3,vk})
    _wanted pairs expl 'window:device' compadd -- $pairs
}

_gfx_voxel_save_test() {
    _py_argparse '--pair=_gfx_voxel_pairs' '--scenario=_gfx_comma_names scenario SCENARIOS'
}

# -------------------------------------------------------------------------------------------------

custom_completion_script _gfx_render_exported_tests gfx/render_exported_backend_tests.py
custom_completion_script _gfx_view_collision_tests gfx/view_collision_backend_tests.py
custom_completion_script _gfx_wc_testing_tests gfx/wc_testing_backend_tests.py libwow_dll/libwow_backend_tests.py
custom_completion_script _gfx_key_scripts gfx/{cc_prompt_runner,cc_wecterm_runner,send_hotkey,send_keys_at}.py
custom_completion_script _gfx_prompt_runner_cfg gfx/cc_prompt_runner_cfg.py ai/co_prompt_runner_cfg.py
custom_completion_script _gfx_dump_lib_exports gfx/dump_lib_exports.{py,sh}
custom_completion_script _gfx_lib_scripts \
    gfx/{diff_gfx,find_lib_projects,sync_go_gfx_lib,sync_go_libwow_lib,sync_lib_files,sync_log_templates}.py \
    wc_testing_{go,java,py,rs}/sync_libwow.py libwow_dll/{go,java,py,rs/libwow_demo}/sync_libwow.py \
    wc_testing/setup_libwow_native.py libwow_dll/cs/setup_from_wc_clean_new_cs.py \
    wc_vk_perf/{analyse_wc_vk_fps,vk_prof_instrument}.py
custom_completion_script _gfx_sync_gfx gfx_dll/gfx/sync_gfx.sh voxel/sync_gfx.sh
custom_completion_script _gfx_sync_dbg_shaders wow-rs-gfx/sync_dbg_shaders.sh
custom_completion_script _gfx_generate_shaders \
    {double_slit,hud_debug,gfx_dll/cs,lrc/gfx,render_exported_{m2,wmo}_gfx,view_collision/gfx,wc_testing,wow-rs-gfx/src}/shaders{,_vk}/generate_shaders.sh \
    space/cs/{BlackholeGfx,SolarSystemGfx}/shaders{,_vk}/generate_shaders.sh \
    wc_compiler_py/shader_scripts/generate_shaders.sh

custom_completion_register _wc_compiler_app wc_compiler_cs wc_compiler_rs gfx_compiler_go
custom_completion_launcher _wc_compiler_launch dotnet go cargo build.sh
custom_completion_script _wc_compiler_app wc_compiler_py/gfx_shader_compiler.py
custom_completion_script _wc_compiler_setup_test wc_compiler_cs/setup_test.sh
custom_completion_script _wc_compiler_scripts wc_compiler_cs/diff_shaders.py wc_compiler_test/run_all_tests.py

custom_completion_register _gfx_voxel_app voxel
custom_completion_register _gfx_wow_rs_app wow-rs
custom_completion_register _gfx_wow_rs_gfx_app wow-rs-gfx
custom_completion_launcher _gfx_wow_rs_launch cargo
custom_completion_script _gfx_py_demos lrc/lonely_runner.py lrc/gfx/lrc_gfx.py hud_debug/py/hud_gfx.py \
    shader_demo/py/shader_demo.py obj_render/poke/glb_viewer.py
custom_completion_script _gfx_arena_app elemental-arena/main.py
custom_completion_script _gfx_pyq3_app pyq3/main.py
custom_completion_script _gfx_voxel_save_test voxel/tools/save_test.py
