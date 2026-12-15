# The scripts of the gfx_c programs ({code_root_dir}/dev/x/gfx/gfx_c; the programs are in gfx_c.zsh):
# each one's tools/backend_tests.sh, capture.sh, compare_images.py, fetch_assets.sh and
# generate_all_shaders.sh (shaders*/generate_shaders.sh passes its args on to it), lonely_runner's
# setup, paper, price and verify scripts, and gfx_c's sync_gfx.sh.
#
#   ./tools/backend_tests.sh --view <Tab>        the views of tools/backend_views.txt
#   ./tools/fetch_assets.sh --only <Tab>         the files of assets.manifest
#   ./generate_all_shaders.sh <Tab>              its ALL_SHADERS
#   python verify/gate_brute.py --<Tab>          its own argparse options (_pyargs.zsh)
#
# The sh scripts lower-case an option but read a value from the next word only. The .ps1 twins have
# other names for the same options.

typeset -ga _gfx_tools_show_help=('--show-cmd[print the commands instead of running them]' '(- *)'{-h,--help}'[print the help]')

# The first field of a table of lines (# comments), the rest as the description
_gfx_tools_lines_read() {
    local line
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ -z $line || $line == \#* ]] && continue
        reply+=("${line%%[[:space:]]*}:${${line#*[[:space:]]}##[[:space:]]#}")
    done
}

_gfx_tools_views() {
    setopt local_options extended_glob
    local -a reply
    local file=${words[1]:h}/backend_views.txt
    [[ -r $file ]] || return 1
    custom_completion_cached "gfx views $file" $file -- _gfx_tools_lines_read $file
    [[ $words[1] == */lonely_runner/* ]] && reply+=('none:only the keys and drag checks')
    _runner_comma_list views 'view' $reply
}

_gfx_c_backend_tests() {
    if [[ $words[1] == */planet_descent/* ]]; then
        _arguments \
            '*'{-d,--device}'[only these devices]:devices:_gfx_comma_devices' \
            '*'{-w,--window}'[only these windows]:windows:_gfx_comma_windows' \
            '(-c --config)'{-c,--config}'[the build (default release)]:config:(release debug)' \
            '--run-args[the scene to compare]:planet_descent args:' \
            '--wait-ready[wait this long for a window (default 40)]:seconds:(20 40 60)' \
            '(-o --out-dir)'{-o,--out-dir}'[the dir for the captures and logs]:dir:_files -/' \
            '--exe[another planet_descent]:exe:_files' \
            $_gfx_tools_show_help '*:devices:_gfx_comma_devices'
        return
    fi
    local -a specs=()
    [[ $words[1] == */lonely_runner/* ]] && specs=('--no-input[no keys and drag checks]')
    _arguments \
        '(1)--exe[another exe]:exe:_files' \
        '--device[only these devices]:devices:_gfx_comma_devices' \
        '--window[only these windows]:windows:_gfx_comma_windows' \
        '--view[only these views]:views:_gfx_tools_views' \
        '--out-dir[the output dir (default captures/backend)]:dir:_files -/' \
        '--wait-ready[wait this long for a window (default 30)]:seconds:(15 30 60)' \
        '--cli-only[the argument checks only, no window]' \
        '--list[print the pairs and views only]' \
        $specs $_gfx_tools_show_help '(--exe)1:exe:_files'
}

_gfx_c_capture() {
    _arguments \
        '(1)--out[the png to write]:png file:_files -g "*.png"' \
        "--run[start the program with these args first]:program args:" \
        '--delay[wait this long before the capture (default 4)]:seconds:(1 2 4 8)' \
        '--wait-ready[wait at most this long for the window (default 30)]:seconds:(15 30 60)' \
        "--log[the log of the started program]:file:_files" \
        '--close[close the window afterwards]' \
        '--title[the window title to look for]:title:' \
        '--config[the build to start]:config:(release debug)' \
        '--exe[another exe]:exe:_files' \
        $_gfx_tools_show_help '(--out)1:png file:_files -g "*.png"'
}

# assets.manifest: slot|file|sets|url|...
_gfx_tools_manifest_read() {
    local line
    local -a fields
    reply=()
    for line in "${(@f)$(<$1)}"; do
        fields=("${(@s:|:)line}")
        [[ $line == \#* || $#fields -lt 3 || $fields[3] == fallback ]] || reply+=("$fields[2]:$fields[1], $fields[3]")
    done
}

_gfx_tools_assets() {
    local -a reply
    local file=${words[1]:h:h}/assets.manifest
    [[ -r $file ]] || return 1
    custom_completion_cached "gfx assets $file" $file -- _gfx_tools_manifest_read $file
    _runner_comma_list assets 'file' $reply
}

_gfx_c_fetch_assets() {
    _arguments \
        '--set[the size of the textures (default high)]:set:(low high)' \
        '*--only[only these files]:files:_gfx_tools_assets' \
        '--no-fallback[a failed download stays missing]' \
        '(1)--dir[the dir to download into (default ../assets)]:dir:_files -/' \
        $_gfx_tools_show_help '(--dir)1:dir:_files -/'
}

# NAME=(a b c) of a bash script
_gfx_tools_bash_array() {
    local line=${${(M)${(f)"$(<$2)"}:#$1=\(*\)}[1]}
    reply=(${=${line#*\(}%\)*})
}

_gfx_tools_shader_names() {
    local -a reply
    local script=$words[1]
    [[ ${script:t} == generate_shaders.sh ]] && script=${script:h:h}/generate_all_shaders.sh
    [[ -r $script ]] || return 1
    custom_completion_cached "gfx shaders $1 $script" $script -- _gfx_tools_bash_array $1 $script
    _runner_comma_list shaders "$2" $reply
}

_gfx_generate_all_shaders() {
    local -a specs=()
    # generate_shaders.sh gives --dirs and --no-sync itself
    [[ ${words[1]:t} == generate_all_shaders.sh ]] && specs=(
        '--dirs[only these shader dirs (default all but d3)]:dirs: _gfx_tools_shader_names ALL_DIRS dir'
        '--no-sync[leave the copies of the sources in the other dirs alone]'
    )
    _arguments $specs \
        '--shaders[only these shaders]:shaders: _gfx_tools_shader_names ALL_SHADERS shader' \
        '--compiler[another gfx shader compiler]:exe:_files' \
        $_gfx_tools_show_help '*:shaders: _gfx_tools_shader_names ALL_SHADERS shader'
}

_gfx_c_sync() {
    _arguments '1:direction:((false\:"lib/gfx -> wc_clean_new (the default)" true\:"wc_clean_new -> lib/gfx"))'
}

_lonely_runner_setup() {
    local -a specs=('--check-only[only say what is installed]' $_gfx_tools_show_help)
    if [[ ${words[1]:t} == setup_lean.sh ]]; then
        _arguments $specs '--refresh[resolve the dependencies again]' \
            '(1)--project-dir[the Lean project]:dir:_files -/' '(--project-dir)1:Lean project:_files -/'
    else
        _arguments $specs \
            '(1)--install-dir[where tectonic goes]:dir:_files -/' '(--install-dir)1:install dir:_files -/'
    fi
}

_lonely_runner_paper() {
    _arguments \
        '(1)--tex[the document (default lrc.tex)]:tex file:_files -g "*.tex"' \
        '--out-dir[the output dir]:dir:_files -/' \
        '--engine[the TeX engine]:engine:((auto\:"the first one found (the default)" tectonic\: latexmk\:))' \
        '--clean[delete the output first]' \
        $_gfx_tools_show_help '(--tex)1:tex file:_files -g "*.tex"'
}

# the options that are paths though their help does not say so
_lonely_runner_py() {
    _py_argparse '--prover=_files' '--reps=_files' 'reps_pos=_files' '--state=_files' '--list=_files' \
        '--compare=_files -/' '--bin=_files -/' 'bin_pos=_files -/' 'logs=_files' 'lists=_files' \
        '--cover=_files' '--sample-list=_files' 'path=_files' 'list=_files' \
        '--scenario=(all coprime route-ii)'
}

() {
    local app
    for app in fractals fiber_optics planet_descent dobsonian lonely_runner; do
        custom_completion_script _gfx_c_backend_tests $app/tools/backend_tests.sh
        custom_completion_script _gfx_c_capture $app/tools/capture.sh
        custom_completion_script _gfx_generate_all_shaders $app/generate_all_shaders.sh \
            $app/shaders{,_vk}/generate_shaders.sh
    done
    custom_completion_script _gfx_c_fetch_assets {planet_descent,dobsonian}/tools/fetch_assets.sh
    custom_completion_script _py_argparse {fractals,fiber_optics,dobsonian,lonely_runner}/tools/compare_images.py \
        dobsonian/tools/gen_string_ids.py
    custom_completion_script _lonely_runner_py \
        lonely_runner/tools/{jgate_chunks,jgate_orbits,jgate_rep_price,refine_est_price}.py \
        lonely_runner/verify/{bggst_five,cert_to_lean,conjecture_t_check,cross_check,dead_lp,flag_bound}.py \
        lonely_runner/verify/{gate_brute,gate_chain,gate_cost,gate_fibers,jgate_check,jgate_cost}.py \
        lonely_runner/verify/{kind2_reach,lean_cross_check,modcover_check,modcover_to_lean}.py \
        lonely_runner/verify/{multiplicity_gate,scan_check,shape_bound,strict_chain,strict_check,verify_fraction}.py
}
custom_completion_script _gfx_c_sync gfx_c/sync_gfx.sh
custom_completion_script _lonely_runner_setup lonely_runner/tools/setup_lean.sh lonely_runner/tools/setup_tex.sh
custom_completion_script _lonely_runner_paper lonely_runner/proof/paper/build.sh
