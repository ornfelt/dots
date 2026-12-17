# What the repos of $code_root_dir share, for the programs and scripts that have no completion file of
# their own: asked last (custom_completion_launcher -l), so a file that knows more wins.
#
#   python x.py --<Tab>         the options of any script that uses argparse (_pyargs.zsh)
#   ./x.sh --<Tab>              the options of any bash script with a loop over its args
#   bash x.sh --<Tab>           (_shargs.zsh)
#   dotnet run -- --<Tab>       the options that the project in the cwd or in --project tests in a
#                               hand-written parser (_csargs.zsh)
#   cargo run -- <Tab>          the clap args of the binary that --bin, -p or the cwd's package names
#                               (_rsargs.zsh), in the workspace above the cwd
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

_repos_sh_launch() {
    local REPLY text
    local -a reply
    local -i at=1
    if (( ${_script_completion_interpreters[(Ie)${words[1]:t}]} )); then
        # the script is the first bare word
        for (( at = 2; at < CURRENT; at++ )); do
            [[ $words[at] == -c ]] && return 1
            [[ $words[at] == -* ]] || break
        done
    fi
    (( at < CURRENT )) || return 1
    _script_completion_path $words[at] ${at:#1}
    [[ -f $REPLY && -r $REPLY ]] || return 1
    text=$(<$REPLY)
    [[ $text == *case\ *esac* && $text == (*\$\#*|*getopts*|*\$@*) ]] || return 1
    # the key _py_argparse keeps them under
    custom_completion_cached "py argparse $REPLY" $REPLY -- _sh_argparse_read $REPLY
    [[ -n $reply ]] || return 1
    words=("$REPLY" "${(@)words[at+1,-1]}")
    (( CURRENT -= at - 1 ))
    _sh_argparse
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

_repos_cargo_launch() {
    [[ $words[2] == (run|r) ]] || return 1
    local -i split=${words[(i)--]} at
    (( split < CURRENT )) || return 1
    local dir=$PWD root= package= bin= line REPLY
    local -a reply
    # the workspace: the topmost Cargo.toml with [workspace] above the cwd, else the nearest one;
    # the cwd's package: the nearest [package]
    while [[ -n $dir ]]; do
        if [[ -f $dir/Cargo.toml ]]; then
            [[ -z $root ]] && root=$dir
            [[ $(<$dir/Cargo.toml) == *'[workspace]'* ]] && root=$dir
            if [[ -z $package ]]; then
                for line in "${(@f)$(<$dir/Cargo.toml)}"; do
                    [[ $line =~ '^name[[:space:]]*=[[:space:]]*"([^"]+)"' ]] && { package=$match[1]; break }
                    [[ $line == \[* && $line != \[package\]* ]] && break
                done
            fi
        fi
        [[ $dir == / ]] && break
        dir=${dir:h}
    done
    [[ -n $root ]] || return 1
    for (( at = 3; at < split; at++ )); do
        case $words[at] in
            --bin) bin=$words[at+1] ;;
            --bin=*) bin=${words[at]#*=} ;;
            -p|--package) package=$words[at+1] ;;
            --package=*|-p?*) package=${${words[at]#--package=}#-p} ;;
        esac
    done
    # cargo run in a virtual workspace: the one package with a binary (of default-members, if any)
    if [[ -z $bin$package ]]; then
        local entry text=$(<$root/Cargo.toml)
        local -a found=() defaults=()
        [[ $text =~ 'default-members[[:space:]]*=[[:space:]]*\[([^]]*)\]' ]] && defaults=(${(Q)${(s:,:)match[1]}})
        custom_completion_cached "cargo packages $root" $root/Cargo.toml \
            $root/{crates,tools,apps,contrib,modules,targets}(N/) -- _runner_cargo_packages_read $root
        for entry in $reply; do
            [[ -f $root/${entry#*:}/src/main.rs ]] || continue
            (( ! $#defaults || ${defaults[(I)${entry#*:}]} )) && found+=(${entry%%:*})
        done
        (( $#found == 1 )) || return 1
        package=$found[1]
    fi
    _rs_clap_bin $root ${bin:-$package} || return 1
    local source=$REPLY
    custom_completion_cached "rs clap files $source" $source -- _rs_clap_files $source
    (( $#reply )) || return 1
    custom_completion_cached "rs clap $source" $reply -- _rs_clap_read $reply
    (( $#reply )) || return 1
    words=("$source" "${(@)words[split+1,-1]}")
    (( CURRENT -= split - 1 ))
    _rs_clap -f $source
}

custom_completion_launcher -l _repos_python_launch python python3 py
custom_completion_launcher -l _repos_dotnet_launch dotnet
custom_completion_launcher -l _repos_cargo_launch cargo
custom_completion_launcher -l _repos_sh_launch bash sh zsh source .
custom_completion_launcher -p _repos_sh_launch '*.sh'
