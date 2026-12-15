# wow_exports ({code_root_dir}/dev/x/gfx/wow_exports): the viewers of what the wow client exports, one per
# kind (blp, m2, creature, char, spell, wmo, adt, wdl, wdt, dbc), in python and C#, and the scripts
# around them:
#
#   python m2/py/main.py --anim <Tab>            ./m2/cs/bin/Debug/WowExports.M2 --<Tab>
#   dotnet run --project dbc/cs -- --record <Tab>      (or in dbc/cs: dotnet run -- ...)
#   ./capture.sh m2 --pair <Tab> -- --anim <Tab>       ./make_samples.sh --kinds <Tab>
#   ./common/py/generate_all_shaders.sh --dirs <Tab>   python backend_tests.py --kind <Tab>
#
# A viewer's options are read from the python sources (_pyargs.zsh); the C# ports take the same.

typeset -ga _wow_exports_kinds=(
    'blp:textures' 'm2:models' 'creature:creatures' 'char:characters with gear' 'spell:spell visuals'
    'wmo:buildings' 'adt:terrain tiles' 'wdl:low-res terrain' 'wdt:maps' 'dbc:tables'
)

_wow_exports_comma_kinds() { _runner_comma_list kinds 'kind' $_wow_exports_kinds }

# _wow_exports_viewer <wow_exports dir> <kind>
_wow_exports_viewer() {
    local common=$1/common/py
    local -a sources=(-f $common/viewer_base.py)
    case $2 in
        m2|creature|char|spell) sources+=(-f $common/m2_viewer.py) ;;
        wmo|wdt) sources+=(-f $common/wmo_viewer.py) ;;
        adt) sources+=(-f $1/adt/py/adt_viewer.py) ;;
        dbc) sources+=(-f $1/dbc/py/dbc_viewer.py) ;;
    esac
    _py_argparse $sources \
        'inputs=_files -g "*.json"' '--input=_files -g "*.json"' \
        '-x=_gfx_devices jkg' '-w=_gfx_windows' \
        '-W=(1280 1920 2560)' '-H=(800 1080 1440)' '--exit-after=(5 10 30)' \
        '--anim=(Stand Walk Run Death)' '--speed=(0.125 0.25 0.5 1 2 4 8)' \
        '--doodad-set=(all 0 1 2)' '--locale=(0 1 2 3 4 5 6 7 8)'
}

# <kind>/py/main.py and <kind>/cs/bin/<config>/WowExports.<Kind>: the kind is the dir above py / cs
_wow_exports_app() {
    local file=${${words[1]/#\~/$HOME}:a}
    local dir=${file%/(py|cs)/*}
    [[ -r ${dir:h}/common/py/viewer_base.py ]] || { _default; return }
    _wow_exports_viewer ${dir:h} ${dir:t}
}

# dotnet's project: --project's, or the one in the cwd
_wow_exports_launch() {
    local root= REPLY
    local -i at=${words[(i)--project]}
    if (( at < CURRENT - 1 )); then
        root=${${words[at + 1]/#\~/$HOME}:a}
        [[ -d $root ]] || root=${root:h}
    else
        custom_completion_root -m $_gfx_projects_dir Program.cs && root=$REPLY
    fi
    [[ $root == */cs && -r ${root:h:h}/common/cs/ViewerBaseMain.cs ]] || return 1
    _runner_dotnet $root _wow_exports_app
}

# --- the scripts ---------------------------------------------------------------------------------

_wow_exports_pairs() {
    local -a windows=('x11:Native X.org' 'glfw:GLFW' 'sdl:SDL') devices=('gl4:OpenGL 4' 'gl3:OpenGL 3' 'gles3:OpenGL ES 3' 'vk:Vulkan')
    if compset -P '*:'; then
        _describe -t devices 'gfx device' devices
    else
        _describe -t windows 'gfx window' windows -q -S :
    fi
}

_wow_exports_capture() {
    local -i split=${words[(i)--]} at
    if (( split < CURRENT )); then
        # the viewer's args: its kind is the first bare word, or --kind's
        local kind=
        for (( at = 2; at < split; at++ )); do
            case $words[at] in
                --kind) kind=${words[at+1]}; break ;;
                --pair|--key|--wait) (( at++ )) ;;
                -*) ;;
                *) kind=$words[at]; break ;;
            esac
        done
        local dir=${words[1]:h}
        words=("$dir/${(L)kind}/py/main.py" "${(@)words[split + 1,-1]}")
        (( CURRENT -= split - 1 ))
        _wow_exports_app
        return
    fi
    _arguments -S \
        '(1)--kind[the viewer]:kind:{_describe kind _wow_exports_kinds}' \
        '*--pair[a window\:device to capture, repeatable (default x11\:gl4)]:pair:_wow_exports_pairs' \
        '*--key[a key to press before the screenshot, repeatable]:xdotool key:(space m t h i Next Prior Right Left)' \
        '--wait[after the window shows (default 3)]:seconds:(1 3 5 10)' \
        '--show-cmd[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(--kind)1:kind:{_describe kind _wow_exports_kinds}'
    _runner_separator
}

_wow_exports_make_samples() {
    _arguments \
        '(-k --kinds)'{-k,--kinds}'[only these kinds]:kinds:_wow_exports_comma_kinds' \
        '(-o --out 1)'{-o,--out}'[the output dir (default wow_exports/data)]:dir:_files -/' \
        '(-c --client)'{-c,--client}"[another client binary, built with ENABLE_EXPORT]:client:_files" \
        '--no-textures[no PNG textures]' \
        '--show-cmd[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-o --out)1:output dir:_files -/'
}

# the shaders to build: the .gfxs sources next to the script
_wow_exports_shaders() {
    local dir=${words[1]:h}
    [[ ${words[1]:t} == generate_shaders.sh ]] && dir=${dir:h}
    local -a names=($dir/shaders/*.vs.gfxs(N:t))
    _runner_comma_list shaders 'shader' ${${names%.vs.gfxs}/%/:}
}

_wow_exports_shader_dirs() { _runner_comma_list dirs 'shader dir' 'shaders:OpenGL' 'shaders_vk:Vulkan' 'shaders_d3:Direct3D' }

_wow_exports_generate_shaders() {
    local -a specs=()
    # generate_shaders.sh gives --dirs itself
    [[ ${words[1]:t} == generate_all_shaders.sh ]] && specs=('--dirs[only these shader dirs]:dirs:_wow_exports_shader_dirs')
    _arguments $specs \
        '*--shaders[only these shaders]:shaders:_wow_exports_shaders' \
        '--compiler[another gfx shader compiler]:exe:_files' \
        '--copy-sources[copy the sources into the other dirs too]' \
        '--show-cmd[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[print the help]' \
        '*:shaders:_wow_exports_shaders'
}

_wow_exports_categories() {
    _runner_comma_list categories 'category' 'help:-h / --help' 'check:the documents, no window' \
        'render:a window per pair' 'negative:unknown backends'
}

_wow_exports_backend_tests() {
    _py_argparse '--kind=_wow_exports_comma_kinds' '--device=_gfx_comma_devices' '--window=_gfx_comma_windows' \
        '--category=_wow_exports_categories' \
        '--config=_gfx_comma_names configuration CONFIGS' '--input=_files -g "*.json"'
}

# -------------------------------------------------------------------------------------------------

custom_completion_script _wow_exports_app \
    wow_exports/{blp,m2,creature,char,spell,wmo,adt,wdl,wdt,dbc}/py/main.py
custom_completion_register _wow_exports_app WowExports.{Blp,M2,Creature,Char,Spell,Wmo,Adt,Wdl,Wdt,Dbc}
custom_completion_launcher _wow_exports_launch dotnet
custom_completion_script _wow_exports_capture wow_exports/capture.sh
custom_completion_script _wow_exports_make_samples wow_exports/make_samples.sh
custom_completion_script _wow_exports_generate_shaders wow_exports/common/py/generate_all_shaders.sh \
    wow_exports/common/py/shaders{,_vk,_d3}/generate_shaders.sh
custom_completion_script _wow_exports_backend_tests wow_exports/backend_tests.py
