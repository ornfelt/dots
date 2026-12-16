# VimTesting, the keystroke tests of vim / nvcs ({code_root_dir}/dev/cs/my_cs/VimTesting), and the
# scripts of nvcs next to it (nvcs itself has nvcs.zsh).
#
#   VimTesting --<Tab>              the options in Cli/CommandLine.cs (_csargs.zsh)
#   dotnet run --project src/VimTesting -- --<Tab>      the same
#   VimTesting --category <Tab>     the categories in Framework/TestCase.cs
#   VimTesting --test <Tab>         the test ids, <category>/<name>, off the Tests dir
#   nvcs/scripts: build_parser.sh, build_treesitter.sh; nvcs/bench_startup.py

typeset -g _vim_testing_dir=dev/cs/my_cs/VimTesting/src/VimTesting

# reply = the categories, "<C# name> <its string>"
_vim_testing_categories_read() {
    local line
    local -a match mbegin mend
    reply=()
    for line in ${(f)"$(<$1)"}; do
        [[ $line =~ 'const string ([A-Za-z]+) = "([a-z-]+)"' ]] && reply+=("$match[1] $match[2]")
    done
}

# reply = the test ids: the category of a file before each name that it adds
_vim_testing_ids_read() {
    local categories=$1 file line category
    local -A names=()
    local -a match mbegin mend ids=()
    shift
    _vim_testing_categories_read $categories
    for line in $reply; do
        names[${line%% *}]=${line#* }
    done
    for file in "$@"; do
        category=
        for line in ${(M)${(f)"$(<$file)"}:#*(Categories.|.Add\(\")*}; do
            if [[ $line =~ 'Category => Categories\.([A-Za-z]+)' ]]; then
                category=$names[$match[1]]
            elif [[ -n $category && $line =~ 'tests\.Add\("([^"{]+)"' ]]; then
                ids+=($category/$match[1])
            fi
        done
    done
    reply=($ids)
}

_vim_testing_categories() {
    local -a reply
    local file=$root/Framework/TestCase.cs
    [[ -r $file ]] || return 1
    custom_completion_cached "vim testing categories $file" $file -- _vim_testing_categories_read $file
    _cs_comma_values ${reply#* }
}

_vim_testing_ids() {
    local -a reply files=($root/Tests/**/*Tests.cs(N))
    local categories=$root/Framework/TestCase.cs
    [[ -r $categories ]] && (( $#files )) || return 1
    custom_completion_cached "vim testing ids $root" $categories $files -- \
        _vim_testing_ids_read $categories $files
    _cs_comma_values $reply
}

_vim_testing() {
    local REPLY root
    custom_completion_root $_vim_testing_dir VimTesting.csproj || return 1
    root=$REPLY
    [[ -r $root/Cli/CommandLine.cs ]] || return 1
    _cs_argparse -f $root/Cli/CommandLine.cs -a '*:filter:_vim_testing_categories' \
        --test=_vim_testing_ids --category=_vim_testing_categories \
        '--editor=(vim nvim nvcs)' '--workspace=_files -/' '--log-file=_files' \
        '--leader=(ctrl-a ctrl-b)' '--new-tab-key=(t)'
}

_vim_testing_launch() {
    _gfx_projects_launch 'dotnet|VimTesting.csproj|/VimTesting/src/VimTesting|_vim_testing'
}
custom_completion_register _vim_testing VimTesting
custom_completion_launcher _vim_testing_launch dotnet

# --- nvcs's scripts ------------------------------------------------------------------------------

_nvcs_build_parser() {
    _arguments \
        '(-d --dir 1)'{-d,--dir}'[the grammar source dir, or a git url to clone]:dir or url:_files -/' \
        '(-l --lang)'{-l,--lang}'[the language name (default from the dir name)]:language:' \
        '(-o --out)'{-o,--out}'[the output dir]:dir:_files -/' \
        '(-r --ref)'{-r,--ref}'[the git branch or tag to clone]:ref:' \
        '(-c --cc)'{-c,--cc}'[the C compiler]:compiler:(cc gcc clang)' \
        '(-x --cxx)'{-x,--cxx}'[the C++ compiler]:compiler:(c++ g++ clang++)' \
        '(-g --debug)'{-g,--debug}'[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-d --dir)1:grammar dir or git url:_files -/'
}

_nvcs_build_treesitter() {
    _arguments \
        '(-w --workdir 1)'{-w,--workdir}'[the dir to clone and build in]:dir:_files -/' \
        '(-o --out)'{-o,--out}'[the library to write]:file:_files' \
        '(-r --ref)'{-r,--ref}'[the tree-sitter tag]:tag:(v0.25.8)' \
        '(-c --compiler)'{-c,--compiler}'[the C compiler]:compiler:(cc gcc clang)' \
        '--debug[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-w --workdir)1:work dir:_files -/'
}

custom_completion_script _nvcs_build_parser nvcs/scripts/build_parser.sh
custom_completion_script _nvcs_build_treesitter nvcs/scripts/build_treesitter.sh
custom_completion_script _py_argparse nvcs/bench_startup.py
