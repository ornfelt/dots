# Svea-Examples ({code_root_dir}/dev/x/Svea-Examples): run_all.sh [<language>...] runs the examples of
# those languages (all without one; normalize_language takes short names too), setup.sh [clean] puts
# the credentials into the examples and clean takes them out again. Common names: only these
# scripts, the root found from the path or the cwd.
#
#   ./run_all.sh <Tab>      csharp, cpp, fsharp, go, java, javascript, php, python, rust, vb
#   ./setup.sh <Tab>        clean

typeset -g _svea_examples_markers='run_all.sh setup.sh Checkout'

_svea_examples_run_all() {
    local -a langs=(
        'csharp:C# (cs, c#)' 'cpp:C++ (c++)' 'fsharp:F# (fs, f#)' 'go:Go' 'java:Java'
        'javascript:JavaScript (js)' 'php:PHP' 'python:Python (py)' 'rust:Rust' 'vb:VB.NET (vb.net)'
    )
    local -a used=(${words[2,CURRENT-1]})
    langs=(${langs:#(${(j:|:)~${(@b)used}}):*})
    _describe -t languages 'language' langs
}

_svea_examples_setup() {
    (( CURRENT == 2 )) && _arguments '1:mode:((clean\:"take the credentials out of the examples again"))'
}

_svea_examples_launch() {
    local exe=${words[1]/#(\~|\$HOME)/$HOME} REPLY
    custom_completion_root -m dev/x/Svea-Examples ${=_svea_examples_markers} || return 1
    [[ ${exe:a} == $REPLY/${exe:t} || $exe == ${exe:t} && $PWD == $REPLY ]] || return 1
    case ${exe:t} in
        run_all.sh) _svea_examples_run_all ;;
        setup.sh) _svea_examples_setup ;;
    esac
    return 0
}
custom_completion_launcher _svea_examples_launch run_all.sh setup.sh
