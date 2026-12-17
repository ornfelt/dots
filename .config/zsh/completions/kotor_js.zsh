# KotOR.js ({code_root_dir}/code/js/KotOR.js): the scripts/ tools that take args, as
# `npm run <script> -- <args>` in the checkout and as `tsx` / `npx tsx scripts/<x>.ts <args>`. The
# options are their parsers' (the header comments lag: compare-saves also has --match-list-by and
# --quiet). The other npm scripts take no args.
#
#   npm run compare-saves -- <Tab>           the options, then the two save dirs
#   npm run export-mdl-ascii -- --game <Tab> k1, k2, both
#   npx tsx scripts/profile-mdl.ts --<Tab>

typeset -ga _kotor_js_help=('(- *)'{-h,--help}'[print the help]')
typeset -ga _kotor_js_export=(
    $_kotor_js_help
    '--k1[the KotOR I install dir (with chitin.key)]:dir:_files -/'
    '--k2[the KotOR II (TSL) install dir]:dir:_files -/'
    '--out[the output root (default exports)]:dir:_files -/'
    '--game[the games to export (default both)]:game:(k1 k2 both)'
    '--concurrency[parallel exports]:count:(4 8 16)'
    '--skip-existing[skip the files that exist]'
)

_kotor_js_compare_saves() {
    _arguments $_kotor_js_help \
        '--label-left[the label of the left side (default left)]:label:' \
        '--label-right[the label of the right side (default right)]:label:' \
        '--float-eps[the float / double equality epsilon (default 1e-4)]:epsilon:(1e-4 1e-6)' \
        '--max-diffs[stop after this many diffs (0: no limit)]:count:(0 50 200)' \
        '*--ignore-field[ignore the GFF fields with this label (substring of the path)]:label:' \
        '*--ignore-path[ignore the archive / file paths with this prefix]:prefix:' \
        '--match-list-by[align GFF list children by]:key:((name\:"by Name"))' \
        '--skip-binary[no binary content diffs (sizes and presence still)]' \
        '--json[write a JSON report]:file:_files' \
        '--quiet[the summary only]' \
        '1:left save dir:_files -/' '2:right save dir:_files -/'
}

_kotor_js_export() { _arguments $_kotor_js_export }

_kotor_js_export_save() {
    _arguments $_kotor_js_help \
        '--k1-saves[the KotOR I saves dir]:dir:_files -/' \
        '--k2-saves[the KotOR II saves dir]:dir:_files -/' \
        '--out[the output root (default exports)]:dir:_files -/' \
        '--game[the games (default both)]:game:(k1 k2 both)' \
        '*--profile[a profile under save/, with --source-folder]:profile:' \
        '*--source-folder[a save slot folder of the --profile before it]:folder:' \
        '--skip-existing[skip the files that exist]' \
        '(--no-skip-binary)--skip-binary[skip non-GFF binaries (the default)]' \
        '(--skip-binary)--no-skip-binary[export non-GFF binaries too]'
}

_kotor_js_profile_mdl() {
    _arguments \
        '--k1[the KotOR I install dir]:dir:_files -/' \
        '--filter[only the models matching (regex, case insensitive)]:regex:' \
        '--iters[iterations (default 3)]:count:(1 3 10)' \
        '--top[the slowest to list (default 25)]:count:(10 25 50)' \
        '--preserve[keep the parsed models between iterations]'
}

_kotor_js_profile_model3d() {
    _arguments \
        '--k1[the KotOR I install dir]:dir:_files -/' \
        '--instances[instances per model (default 10)]:count:(1 10 100)' \
        '--only[only this model]:model:'
}

typeset -gA _kotor_js_scripts=(
    compare-saves _kotor_js_compare_saves export-mdl-ascii _kotor_js_export export-dlg-json _kotor_js_export
    export-wok-ascii _kotor_js_export export-save-gff _kotor_js_export_save profile-mdl _kotor_js_profile_mdl
    profile-model3d _kotor_js_profile_model3d
)

_kotor_js_npm_app() {
    local fn=${_kotor_js_scripts[$_runner_npm_script]}
    [[ -n $fn ]] && $fn || _message 'no args'
}

_kotor_js_launch() {
    local REPLY
    custom_completion_root -m code/js/KotOR.js package.json scripts/compare-saves.ts || return 1
    _runner_npm $REPLY _kotor_js_npm_app
}
custom_completion_launcher _kotor_js_launch npm

() {
    local name
    for name in ${(k)_kotor_js_scripts}; do
        custom_completion_script $_kotor_js_scripts[$name] scripts/$name.ts
    done
}
