# The line counters and compare scripts of {my_notes_path}/scripts: files/count_lines.py and
# count_lines_per_file.py, count_lines.{sh,py}, count_lines_v2.py, count_lines_simple.sh,
# random/count_lines.{sh,py}, files/compare_dirs.{sh,py}, files/docx_diff.py, diffs.py and
# diffs/GenerateDiffsC.sh. They share names, so the path decides which args are offered.
#
#   python files/count_lines.py --sort <Tab>
#   ./GenerateDiffsC.sh -Profile <Tab>

# The extensions of the files git knows here, else common ones
_code_extensions() {
    local -aU found=(${(f)"$(git ls-files 2>/dev/null | head -n 5000)"})
    found=(.${^${(M)found:#*.*}:e})
    (( $#found )) || found=(.c .h .cpp .cs .py .rs .go .java .js .ts .lua .sh .ps1)
    _wanted extensions expl 'extension' _sequence compadd - $found
}

_count_lines_dirs() {
    _wanted dirs expl 'dir name' _sequence compadd - build out bin obj target dist node_modules vendor libs .cache
}

_count_lines_files() {
    local -a specs=(
        '(1)--path=[the dir to scan, as the positional]:dir:_files -/'
        '(--all-ext)--ext=[count these extensions, comma separated]:extensions:_code_extensions'
        '(--ext)--all-ext[count every extension]'
        '(--no-exclude)--exclude=[more dirs to skip, comma separated]:dirs:_count_lines_dirs'
        '(--exclude)--no-exclude[skip no dir]'
        '--skip-blank[no blank lines]'
        '--skip-comments[no whole-line comments]'
        '--by-ext[also per extension]'
        '--top=[only this many (0 = all)]:count:(0 10 20 50)'
        '--ascending[smallest first]'
        '--no-bars[no share bars]'
        '--no-recursive[only the files in the dir]'
        '--case-sensitive[match the extensions exactly]'
        '--min-lines=[hide what has fewer lines]:lines:(10 100 1000)'
        '--show-cmd[print the equivalent shell command only]'
        '--cmd-shell=[the shell of --show-cmd]:shell:(auto powershell bash)'
        $_py_help_spec '(--path)1:dir (default the cwd):_files -/'
    )
    if [[ ${words[1]:t} == count_lines_per_file.py ]]; then
        specs+=(
            '--sort=[the order]:key:(lines name ext)'
            '(--no-out-file)--out-file=[the full list (default file_lines.txt)]:file:_files'
            '(--out-file)--no-out-file[write no list]'
        )
    else
        specs+=(
            '--depth=[path levels to group by]:levels:(1 2 3)'
            '--sort=[the order]:key:(lines files name)'
            '--out-file=[also write the report here]:file:_files'
        )
    fi
    _arguments $specs
}

_count_lines_old() {
    _arguments '1:dir:_files -/' '2:count every file:((1\:"all files, not only code"))'
}

_count_lines_v2() {
    _arguments '(--no-filter)--filter[only files with certain extensions]' \
        '(--filter)--no-filter[every file (the default)]' $_py_help_spec
}

_count_lines_simple() {
    _arguments '1:dir:_files -/'
}

_count_lines_random() {
    _arguments '1:mode:((all\:"the default" text textandmarkdown))'
}

_compare_two_dirs() {
    _arguments '1:first dir:_files -/' '2:second dir:_files -/'
}

# The documents' language suffixes: <base>_<LANG>[<suffix>].docx
_docx_diff() {
    local REPLY
    if _list_option --langs -l; then
        _wanted languages expl 'language suffix' compadd - EN SV
        return
    fi
    if _list_option --files -f; then
        _files -g '*.docx(-.)'
        return
    fi
    _arguments \
        '(-d --dir 1)'{-d+,--dir=}'[the dir of the files, as the positional]:dir:_files -/' \
        '(-b --base)'{-b+,--base=}'[the start of the file names]:name:_docx_diff_bases' \
        '(-l --langs)'{-l,--langs}'[the languages (default EN SV)]:language:' \
        '(-s --suffix)'{-s+,--suffix=}'[the end of the newer name]:suffix:(_2 _3)' \
        '(-f --files)'{-f,--files}'[compare these two files]:file:' \
        '(-c --context)'{-c+,--context=}'[unchanged lines around a change]:lines:(0 1 3)' \
        '(-w --words)'{-w,--words}'[mark the changed words]' \
        '--no-color[no colors]' '--debug[print the text of the files only]' \
        $_py_help_spec '(-d --dir)1:dir:_files -/'
}

_docx_diff_bases() {
    local dir=${opt_args[--dir]:-${opt_args[-d]:-${line[1]:-$HOME/Downloads}}}
    local -aU bases=(${(Q)dir/#\~/$HOME}/*.docx(N.:t:r))
    bases=(${bases%_(EN|SV)*})
    _wanted bases expl 'file name start' compadd -- $bases
}

_diffs_py() {
    _arguments '1:first file:_files' '2:second file:_files'
}

_generate_diffs_c() {
    _arguments \
        '(-Profile --profile)'{-Profile,--profile}'[what to compare]:profile:((wc_new_vs_m2_client gfx gfx_vs_voxel gfx_vs_upstream))' \
        '(-Recurse --recurse)'{-Recurse,--recurse}'[the subdirs too]:recurse:(true false)' \
        '(- *)'{-h,--help}'[print the help]'
}

custom_completion_script _count_lines_files files/count_lines.py files/count_lines_per_file.py
custom_completion_script _count_lines_old scripts/count_lines.py scripts/count_lines.sh
custom_completion_script _count_lines_v2 scripts/count_lines_v2.py
custom_completion_script _count_lines_simple scripts/count_lines_simple.sh
custom_completion_script _count_lines_random random/count_lines.py random/count_lines.sh
custom_completion_script _compare_two_dirs files/compare_dirs.py files/compare_dirs.sh
custom_completion_script _docx_diff files/docx_diff.py
custom_completion_script _diffs_py scripts/diffs.py
custom_completion_script _generate_diffs_c diffs/GenerateDiffsC.sh
