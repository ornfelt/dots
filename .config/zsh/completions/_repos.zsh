# What the repos of $code_root_dir share, for the programs and scripts that have no completion file of
# their own: asked last (custom_completion_launcher -l), so a file that knows more wins.
#
#   python x.py --<Tab>         the options of any script that uses argparse (_pyargs.zsh)
#   dotnet run -- --<Tab>       the options that the project in the cwd or in --project tests in a
#                               hand-written parser (_csargs.zsh)
#
# The source is only parsed. Nothing found in it: the command's own completion goes on as before.

_repos_python_launch() {
    local REPLY
    local -a reply
    local -i at
    # the script is the first bare word
    for (( at = 2; at < CURRENT; at++ )); do
        if [[ $words[at] == -[XW] ]]; then
            (( at++ ))
        elif [[ $words[at] == -[cm]* ]]; then
            return 1
        elif [[ $words[at] != -* ]]; then
            break
        fi
    done
    (( at < CURRENT )) || return 1
    _script_completion_path $words[at] 1
    [[ $REPLY == *.py && -r $REPLY && "$(<$REPLY)" == *.add_argument\(* ]] || return 1
    # the key _py_argparse keeps them under
    custom_completion_cached "py argparse $REPLY" $REPLY -- _py_argparse_read $REPLY
    [[ -n $reply ]] || return 1
    words=("$REPLY" "${(@)words[at+1,-1]}")
    (( CURRENT -= at - 1 ))
    _py_argparse
    return 0
}

_repos_dotnet_app() {
    local -a args=()
    local source
    for source in $_repos_dotnet_sources; do
        args+=(-f $source)
    done
    _cs_argparse $args
}

_repos_dotnet_launch() {
    [[ $words[2] == run ]] && (( CURRENT > 2 )) || return 1
    local root=$PWD source REPLY
    local -a reply _repos_dotnet_sources=() found=()
    local -i at=${words[(i)--project]}
    if (( at < CURRENT - 1 )); then
        _script_completion_path $words[at+1] 1
        root=$REPLY
        [[ $root == *.csproj ]] && root=${root:h}
    fi
    found=($root/*.csproj(N.))
    (( $#found )) || return 1
    _cs_arg_sources $root
    for source in $reply; do
        custom_completion_cached "py argparse $source" $source -- _cs_argparse_read $source
        [[ -n $reply ]] && _repos_dotnet_sources+=($source)
    done
    (( $#_repos_dotnet_sources )) || return 1
    _runner_dotnet $root _repos_dotnet_app
}

custom_completion_launcher -l _repos_python_launch python python3 py
custom_completion_launcher -l _repos_dotnet_launch dotnet
