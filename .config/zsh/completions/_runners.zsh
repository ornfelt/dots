# Launchers: the commands that run an app without its exe, for custom_completion_launcher
# (_lib.zsh). Each reads what it offers from the project it is given (its root), so they work for
# any project of their kind:
#
#   _runner_dotnet <root> <app function>   dotnet run [-c ..] [-p:Prop=..] -- <app args>, dotnet
#                                          build: -p: offers the properties the .csproj tests
#                                          ('$(Name)' == 'true')
#   _runner_dotnet_solution <root> <solution> <props file> <project>=<app function>...
#                                          the same for a solution of several exes: --project with the
#                                          solution's projects, -- the args of that project (else the
#                                          cwd's), -p: the switches that the props file gives a default
#                                          (<Name Condition="'$(Name)' == ''">default</Name>)
#   _runner_cargo <root> <app function>    cargo run [--release] [--features ..] -- <app args>,
#                                          cargo build: Cargo.toml's [features], comma separated
#   _runner_cargo_workspace <root> <package> [<package or binary>=<app function>]...
#                                          the same in a workspace: -p / --package with its packages,
#                                          --features those of the package on the line (else of
#                                          <package>, what cargo runs without -p), -- the args of the
#                                          package or --bin on the line; also the aliases of
#                                          .cargo/config.toml (cargo xtask = run -p xtask --). A
#                                          binary named other than its package: <package>:<binary>=;
#                                          <package>= for a program without args
#   _runner_go <root> <app function> [<tags function> [<package>...]]
#                                          go run [-tags ..] . <app args>, go build: the tags of
#                                          the //go:build lines in the root and its dirs, or what the
#                                          tags function offers; the packages, for a root with several
#   _runner_python <root> <app function> <script>   python main.py <app args>
#   _runner_python_named <root> <app function> <script>   only python ...<script> <app args>: one
#                                          script of a dir (the others keep python's completion)
#   _runner_npm <root> <app function>      npm run <script> [-- <app args>], npm start / test: the
#                                          scripts of package.json. The app function finds the name of
#                                          the script in $_runner_npm_script (a package has several)
#   _runner_script <root> <app function> <_arguments spec>...   a build script, the app after --
#
# And one exe of several programs, its first word picks one:
#
#   _runner_first_word <function> <word>=<function>:<description>...
#                                          the args of the program named first; <function> completes
#                                          the options without a name (''  the name must be given)
#
# Each returns 1 when the line is not its own (another verb: cargo test, dotnet new, ...). A
# project's launcher function finds its root, then hands the line to its runner:
#
#   _foo_launch() {
#       local REPLY
#       custom_completion_root -m $_foo_project $_foo_markers || return 1
#       _runner_cargo $REPLY _foo_app
#   }
#   custom_completion_launcher _foo_launch cargo

# The app's args after the launcher's words[1, at]: words and CURRENT shifted so the app function
# sees its own line, the exe inside the root (custom_completion_root finds it from there)
_runner_app() {
    local fn=$1 root=$2
    local -i at=$3
    words=("$root/app" "${(@)words[at+1,-1]}")
    (( CURRENT -= at - 1 ))
    $fn
}

_runner_first_word() {
    local default=$1 entry word
    local -a programs=()
    shift
    for entry in "$@"; do
        word=${entry%%=*}
        if (( CURRENT > 2 )) && [[ $words[2] == $word ]]; then
            words=("$words[1]" "${(@)words[3,-1]}")
            (( CURRENT-- ))
            ${${entry#*=}%%:*}
            return
        fi
        programs+=("$word:${entry#*:}")
    done
    if (( CURRENT == 2 )) && [[ -z $default || $PREFIX != -* ]]; then
        _describe -t programs 'program' programs
        return
    fi
    [[ -n $default ]] && $default
}

# -- after the launcher's options
_runner_separator() {
    [[ $PREFIX == (|-|--) ]] || return
    local -a separator=("--:then the app's own args")
    _describe -t separators 'separator' separator
}

# A comma separated list: compset takes the earlier parts, the given names are left out
_runner_comma_list() {
    local tag=$1 descr=$2
    shift 2
    local -a values=("$@") given
    compset -P '*,'
    given=(${(s:,:)IPREFIX##*=})
    local name
    for name in $given; do
        values=(${values:#${name}(|:*)})
    done
    _describe -t $tag $descr values -q -S ,
}

# --- dotnet --------------------------------------------------------------------------------------

typeset -ga _runner_dotnet_skipped=(OS Configuration Platform TargetFramework RuntimeIdentifier)

# -p:'s values: Name=true / Name=false for each '$(Name)' == 'true' / 'false' test of the .csproj
# (read once per shell)
_runner_dotnet_properties() {
    local -a projects=($_runner_root/*.csproj(N))
    (( $#projects )) || return 1
    local key="dotnet-props:$projects[1]" text name
    local pattern="'\\\$\\(([A-Za-z0-9_]+)\\)'[[:space:]]*[!=]=[[:space:]]*'(true|false)'"
    if [[ -z ${_custom_completion_cache[$key]} ]]; then
        local -a names=()
        text=$(<$projects[1])
        while [[ $text =~ $pattern ]]; do
            name=$match[1]
            text=${text[MEND+1,-1]}
            (( ${_runner_dotnet_skipped[(Ie)$name]} || ${names[(Ie)$name]} )) || names+=($name)
        done
        _custom_completion_cache[$key]=${(j: :)names}
    fi
    local -a values=()
    for name in ${=_custom_completion_cache[$key]}; do
        values+=("$name=true:csproj property" "$name=false:csproj property")
    done
    _describe -t properties 'csproj property' values
}

_runner_dotnet() {
    local _runner_root=$1 app=$2 verb=$words[2]
    [[ $verb == (run|build) ]] && (( CURRENT > 2 )) || return 1
    local -i split=${words[(i)--]}
    if [[ $verb == run ]] && (( split < CURRENT )); then
        _runner_app $app $_runner_root $split
        return 0
    fi
    shift words
    (( CURRENT-- ))
    local -a specs=(
        '(-c --configuration)'{-c,--configuration}'[the build configuration]:configuration:(Debug Release)'
        '*-p\:-[a csproj property, -p Name=value]:property:_runner_dotnet_properties'
        '(-f --framework)'{-f,--framework}'[the target framework]:framework:(net9.0 net10.0)'
        '(-r --runtime)'{-r,--runtime}'[the runtime identifier]:runtime:(win-x64 linux-x64 win-arm64 linux-arm64)'
        '--project[the project file or dir (default the cwd one)]:project:_files'
        '--no-restore[no restore before building]'
        '(-v --verbosity)'{-v,--verbosity}'[the MSBuild verbosity]:verbosity:(q m n d diag)'
    )
    [[ $verb == run ]] && specs+=('--no-build[no build before running]')
    _arguments -S $specs
    [[ $verb == run ]] && _runner_separator
    return 0
}

# reply = <Name>=<value>:default <default> of the props file's switches: the default, the other one of
# true / false and ON / OFF, and what the projects test it for
_runner_dotnet_switches_read() {
    local props=$1 line name value default rest text= MATCH
    local -i MBEGIN MEND
    local -a values match mbegin mend
    local pattern="<([A-Za-z0-9_]+) Condition=\"'[^']*' == ''\">([^<]*)</"
    reply=()
    for value in "$@"; do
        text+=$(<$value)
    done
    for line in "${(@f)$(<$props)}"; do
        [[ $line =~ $pattern ]] || continue
        name=$match[1] default=$match[2]
        case $default in
            true|false) values=(true false) ;;
            ON|OFF) values=(ON OFF) ;;
            *)
                values=($default) rest=$text
                while [[ $rest =~ "'\\\$\\($name\\)' *[!=]= *'([A-Za-z0-9_-]+)'" ]]; do
                    values+=($match[1])
                    rest=${rest[MEND+1,-1]}
                done ;;
        esac
        for value in ${(u)values}; do
            reply+=("$name=$value:default $default")
        done
    done
}

_runner_dotnet_switches() {
    local -a reply switches projects=($_runner_root/{*/,*/*/,*/*/*/}*.csproj(N))
    [[ -r $_runner_props ]] || return 1
    custom_completion_cached "dotnet switches $_runner_props" $_runner_props -- \
        _runner_dotnet_switches_read $_runner_props $projects
    switches=($reply)
    _describe -t properties 'build switch' switches
}

# The project dirs, from the cwd when they are below it; $1: run offers only the ones with an exe (the
# specs' space before the function: _arguments then adds no args of its own before $1)
_runner_dotnet_projects() {
    local file dir
    local -a values=()
    for file in $_runner_root/{*/,*/*/,*/*/*/}*.csproj(N); do
        dir=${${file:h}#$PWD/}
        if (( ${+_runner_apps[${file:t:r}]} )); then
            values+=("${dir//:/\\:}:${file:t:r}")
        elif [[ $1 != run ]]; then
            values+=("${dir//:/\\:}:${file:t:r} (library)")
        fi
    done
    [[ $1 == run ]] || values+=("${${_runner_solution#$PWD/}//:/\\:}:every project")
    _describe -t projects 'project' values
}

# REPLY = the app dotnet run starts: the --project on the line's (a dir or a .csproj), else the cwd's
_runner_dotnet_solution_app() {
    local project=$PWD
    local -i i
    for (( i = 3; i < $1; i++ )); do
        case $words[i] in
            --project) project=${words[i+1]/#\~/$HOME} ;;
            --project=*) project=${${words[i]#--project=}/#\~/$HOME} ;;
        esac
    done
    local -a files=($project)
    [[ $project == *.csproj ]] || files=($project/*.csproj(N))
    REPLY=${_runner_apps[${files[1]:t:r}]}
    [[ -n $REPLY ]]
}

_runner_dotnet_solution() {
    local _runner_root=$1 _runner_solution=$1/$2 _runner_props=$1/$3 verb=$words[2] entry REPLY
    local -A _runner_apps=()
    [[ $verb == (run|build) ]] && (( CURRENT > 2 )) || return 1
    for entry in "${@[4,-1]}"; do
        _runner_apps[${entry%%=*}]=${entry#*=}
    done
    local -i split=${words[(i)--]}
    if [[ $verb == run ]] && (( split < CURRENT )); then
        _runner_dotnet_solution_app $split || return 1
        _runner_app $REPLY $_runner_root $split
        return 0
    fi
    shift words
    (( CURRENT-- ))
    local -a specs=(
        '(-c --configuration)'{-c,--configuration}'[the build configuration]:configuration:(Debug Release)'
        '*-p\:-[a build switch, -p Name=value]:switch:_runner_dotnet_switches'
        '--no-restore[no restore before building]'
        '(-v --verbosity)'{-v,--verbosity}'[the MSBuild verbosity]:verbosity:(q m n d diag)'
    )
    if [[ $verb == run ]]; then
        specs+=(
            '--project=[the project to run (default the cwd one)]:project: _runner_dotnet_projects run'
            '--no-build[no build before running]'
        )
    else
        specs+=('1:project: _runner_dotnet_projects build')
    fi
    _arguments -S $specs
    [[ $verb == run ]] && _runner_separator
    return 0
}

# --- cargo ---------------------------------------------------------------------------------------

# Cargo.toml's [features] (default left out): name:its comment line above
_runner_cargo_features() {
    local toml=$_runner_root/Cargo.toml line comment=
    local -i in_features=0
    local -a values=()
    [[ -f $toml ]] || return 1
    for line in "${(@f)$(<$toml)}"; do
        if [[ $line =~ '^[[:space:]]*\[(.+)\][[:space:]]*$' ]]; then
            [[ $match[1] == features ]] && in_features=1 || in_features=0
            continue
        fi
        (( in_features )) || continue
        if [[ $line =~ '^[[:space:]]*#[[:space:]]?(.*)$' ]]; then
            comment=${match[1]//:/\\:}
        elif [[ $line =~ '^[[:space:]]*([A-Za-z0-9_-]+)[[:space:]]*=' ]]; then
            local name=$match[1]
            # no comment above it: the one at the end of its line
            [[ -z $comment && $line =~ '\][[:space:]]*#[[:space:]]*(.*)$' ]] && comment=${match[1]//:/\\:}
            [[ $name == default ]] || values+=("$name:${comment:-feature}")
            comment=
        else
            comment=
        fi
    done
    _runner_comma_list features 'feature' $values
}

# In a workspace they are in its own Cargo.toml, not in the package's
_runner_cargo_profiles() {
    local -a values=('dev:the default (debug)' 'release:optimized')
    local line toml=${_runner_workspace:-$_runner_root}/Cargo.toml
    if [[ -f $toml ]]; then
        for line in "${(@f)$(<$toml)}"; do
            [[ $line =~ '^[[:space:]]*\[profile\.([A-Za-z0-9_-]+)\]' && $match[1] != (dev|release) ]] &&
                values+=("$match[1]:Cargo.toml profile")
        done
    fi
    _describe -t profiles 'profile' values
}

# reply = the _arguments specs of cargo run / build
_runner_cargo_specs() {
    reply=(
        '(-r --release --profile)'{-r,--release}'[the release profile]'
        '(-r --release)--profile=[a build profile]:profile:_runner_cargo_profiles'
        '(-F --features --all-features)'{-F+,--features=}'[Cargo.toml features, comma separated]:features:_runner_cargo_features'
        '--no-default-features[without the default features]'
        '(-F --features)--all-features[every feature]'
        '--example=[an example target]:example:'
        '--target=[the target triple]:triple:(x86_64-unknown-linux-gnu x86_64-pc-windows-msvc)'
        '(-j --jobs)'{-j+,--jobs=}'[parallel jobs]:jobs:(1 4 8)'
        '--manifest-path=[the Cargo.toml (default the cwd one)]:manifest:_files -g "*.toml"'
        '(-q --quiet)'{-q,--quiet}'[no cargo output]'
        '*'{-v,--verbose}'[more cargo output]'
        '--locked[Cargo.lock as it is]'
        '--offline[no network]'
    )
}

_runner_cargo() {
    local _runner_root=$1 app=$2 verb=$words[2]
    local -a reply
    [[ $verb == (run|build|r|b) ]] && (( CURRENT > 2 )) || return 1
    local -i split=${words[(i)--]}
    if [[ $verb == (run|r) ]] && (( split < CURRENT )); then
        _runner_app $app $_runner_root $split
        return 0
    fi
    shift words
    (( CURRENT-- ))
    _runner_cargo_specs
    _arguments -S $reply '--bin=[the binary target]:bin:'
    [[ $verb == (run|r) ]] && _runner_separator
    return 0
}

# reply = <name>:<dir> of the packages, up to three dirs down (the root's own: no dir)
_runner_cargo_packages_read() {
    local toml line
    local -i in_package
    reply=()
    for toml in $1/{,*/,*/*/,*/*/*/}Cargo.toml(N); do
        [[ $toml == $1/target/* ]] && continue
        in_package=0
        for line in "${(@f)$(<$toml)}"; do
            if [[ $line == \[* ]]; then
                (( in_package )) && break
                [[ $line == \[package\]* ]] && in_package=1
            elif (( in_package )) && [[ $line =~ '^name[[:space:]]*=[[:space:]]*"([^"]+)"' ]]; then
                reply+=("$match[1]:${${toml#$1/}%(/|)Cargo.toml}")
                break
            fi
        done
    done
}

# reply = <alias>=<its words> of .cargo/config.toml
_runner_cargo_aliases_read() {
    local line
    local -i in_alias=0
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == \[* ]]; then
            [[ $line == \[alias\]* ]] && in_alias=1 || in_alias=0
        elif (( in_alias )) && [[ $line =~ '^([A-Za-z0-9_-]+)[[:space:]]*=[[:space:]]*"([^"]+)"' ]]; then
            reply+=("$match[1]=$match[2]")
        fi
    done
}

_runner_cargo_packages() {
    _describe -t packages 'package' _runner_packages
}

_runner_cargo_workspace() {
    local root=$1 package=$2 name= entry package_app
    local _runner_workspace=$root
    local -A apps=()
    local -a reply alias_words=() binaries=() _runner_packages
    local -i at split
    (( CURRENT > 2 )) || return 1
    for entry in "${@[3,-1]}"; do
        package_app=${entry%%=*}
        binaries+=(${package_app#*:})
        apps[${package_app%:*}]=${entry#*=}
        apps[${package_app#*:}]=${entry#*=}
    done
    if [[ -r $root/.cargo/config.toml ]]; then
        custom_completion_cached "cargo aliases $root" $root/.cargo/config.toml -- \
            _runner_cargo_aliases_read $root/.cargo/config.toml
        for entry in $reply; do
            [[ $words[2] == ${entry%%=*} ]] && alias_words=(${=entry#*=})
        done
    fi
    local verb=${alias_words[1]:-$words[2]}
    [[ $verb == (run|build|check|r|b|c) ]] || return 1
    if (( $#alias_words )); then
        words=($words[1] $alias_words "${(@)words[3,-1]}")
        (( CURRENT += $#alias_words - 1 ))
    fi
    split=${words[(i)--]}
    for (( at = 3; at < CURRENT && at < split; at++ )); do
        case $words[at] in
            -p|--package|--bin) (( at + 1 < CURRENT )) && name=$words[at+1] ;;
            --package=*|--bin=*) name=${words[at]#*=} ;;
        esac
    done
    if (( split < CURRENT )); then
        name=${name:-$package}
        if (( ${+apps[$name]} )) && [[ -z ${apps[$name]} ]]; then
            _message 'no args'
        else
            _runner_app ${apps[$name]:-_files} $root $split
        fi
        return 0
    fi
    custom_completion_cached "cargo packages $root" $root/Cargo.toml \
        $root/{crates,tools,apps,contrib,modules,targets}(N/) -- \
        _runner_cargo_packages_read $root
    _runner_packages=($reply)
    entry=${_runner_packages[(r)${name:-$package}:*]:-${_runner_packages[(r)$package:*]}}
    local _runner_root=$root/${entry#*:}
    shift words
    (( CURRENT-- ))
    _runner_cargo_specs
    _arguments -S $reply \
        '(-p --package)'{-p+,--package=}'[the package of the workspace]:package:_runner_cargo_packages' \
        "--bin=[the binary target]:bin:($binaries)" \
        '--workspace[every package]'
    [[ $verb == (run|r) ]] && _runner_separator
    return 0
}

# --- go ------------------------------------------------------------------------------------------

# the GOOS / GOARCH / toolchain names of //go:build lines, not tags a build passes
typeset -ga _runner_go_implicit_tags=(windows linux darwin freebsd unix amd64 arm64 386 arm cgo ignore gc gccgo)

# The tags of the root's //go:build lines (and its subdirs' one level down) (read once per shell)
_runner_go_tags() {
    local key="go-tags:$_runner_root" line tag
    if [[ -z ${_custom_completion_cache[$key]} ]]; then
        local -a files=($_runner_root/*.go(N) $_runner_root/*/*.go(N)) tags=()
        (( $#files )) || return 1
        for line in ${(f)"$(head -q -n 5 $files 2>/dev/null)"}; do
            [[ $line == //go:build* ]] || continue
            for tag in ${(s: :)${line#//go:build}//[^A-Za-z0-9_.]/ }; do
                (( ${_runner_go_implicit_tags[(Ie)$tag]} || ${tags[(Ie)$tag]} )) || tags+=($tag)
            done
        done
        _custom_completion_cache[$key]=${(j: :)${(o)tags}}
    fi
    _runner_comma_list tags 'build tag' ${=_custom_completion_cache[$key]}
}

typeset -ga _runner_go_arg_options=(-tags -ldflags -gcflags -mod -o)

_runner_go() {
    local _runner_root=$1 app=$2 tags_fn=${3:-_runner_go_tags} verb=$words[2]
    local -a packages=("${@[4,-1]}")
    [[ $verb == (run|build) ]] && (( CURRENT > 2 )) || return 1
    # go run's package is its first bare word: the app's args follow it
    local -i i split=0
    for (( i = 3; i < CURRENT; i++ )); do
        if (( ${_runner_go_arg_options[(Ie)$words[i]]} )); then
            (( i++ ))
        elif [[ $words[i] != -* ]]; then
            split=$i
            break
        fi
    done
    if [[ $verb == run ]] && (( split )); then
        _runner_app $app $_runner_root $split
        return 0
    fi
    shift words
    (( CURRENT-- ))
    local -a specs=(
        "-tags[build tags, comma separated]:tags:$tags_fn"
        '-race[the race detector]'
        '-v[print the packages built]'
        '-a[rebuild everything]'
        '-trimpath[no file system paths in the binary]'
        '-ldflags[the linker flags]:flags:("-s -w")'
        '-gcflags[the compiler flags]:flags:("all=-N -l")'
        '-mod[the module download mode]:mod:(readonly vendor mod)'
    )
    if (( $#packages )); then
        specs+=("1:package:($packages)")
    else
        specs+=('1:package:((.\:"the package in the cwd"))')
    fi
    [[ $verb == build ]] && specs+=('-o[the output file]:output:_files')
    _arguments $specs
    return 0
}

# --- python --------------------------------------------------------------------------------------

_runner_python() {
    local _runner_root=$1 app=$2 script=$3
    # the script is the first bare word: the app's args follow it
    local -i i split=0
    for (( i = 2; i < CURRENT; i++ )); do
        if [[ $words[i] == -X ]]; then
            (( i++ ))
        elif [[ $words[i] != -* ]]; then
            split=$i
            break
        fi
    done
    if (( split )); then
        _runner_app $app $_runner_root $split
        return 0
    fi
    local relative=$_runner_root/$script
    [[ $relative == $PWD/* ]] && relative=${relative#$PWD/}
    _arguments \
        '-u[unbuffered output]' \
        '-O[no asserts]' \
        '-B[no .pyc files]' \
        '*-X+[an implementation option]:option:(dev utf8 importtime)' \
        "1:script:((${relative//:/\\:}\\:\"the app's script\"))"
    return 0
}

# Only a line that runs a script of that name (python foo.py, python $x/foo.py), once that word is
# given: returns 1 for the script word itself and for every other script, so python's own
# completion goes on there (one script of a dir of several, run from anywhere)
_runner_python_named() {
    local _runner_root=$1 app=$2 script=$3
    local -i i split=0
    for (( i = 2; i < CURRENT; i++ )); do
        if [[ $words[i] == -X ]]; then
            (( i++ ))
        elif [[ $words[i] != -* ]]; then
            split=$i
            break
        fi
    done
    (( split )) && [[ ${${(Q)words[split]}:t} == $script ]] || return 1
    _runner_app $app $_runner_root $split
    return 0
}

# --- npm -----------------------------------------------------------------------------------------

# reply = package.json's "scripts", the command as the description
_runner_npm_scripts_read() {
    local line match mbegin mend
    local -i inside=0
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if (( ! inside )); then
            [[ $line == *'"scripts"'*'{'* ]] && inside=1
        elif [[ $line =~ '^[[:space:]]*}' ]]; then
            break
        elif [[ $line =~ '^[[:space:]]*"([^"]+)":[[:space:]]*"(.*)",?[[:space:]]*$' ]]; then
            reply+=("${match[1]//:/\\:}:$match[2]")
        fi
    done
}

_runner_npm() {
    local _runner_root=$1 app=$2
    local -i at split=${words[(i)--]}
    (( CURRENT > 2 )) || return 1
    case $words[2] in
        run|run-script) at=3 ;;
        start|test) at=2 ;;
        *) return 1 ;;
    esac
    if (( split < CURRENT )); then
        (( split > at )) || return 1
        local _runner_npm_script=$words[at]
        _runner_app $app $_runner_root $split
    elif (( CURRENT == at )); then
        local -a reply scripts
        custom_completion_cached "npm scripts $_runner_root" $_runner_root/package.json -- \
            _runner_npm_scripts_read $_runner_root/package.json
        scripts=($reply)
        _describe -V -t scripts 'package.json script' scripts
    else
        _runner_separator
    fi
    return 0
}

# --- a build script ------------------------------------------------------------------------------

# _runner_script <root> <app function> <_arguments spec>...: the script's options, the app after --
_runner_script() {
    local _runner_root=$1 app=$2 exe=${words[1]/#\~/$HOME}
    shift 2
    # the project's own script, not another one of the same name in $PATH
    [[ $exe == */* ]] || exe=$PWD/$exe
    [[ ${exe:a} == $_runner_root/* ]] || return 1
    local -i split=${words[(i)--]}
    if (( split < CURRENT )); then
        _runner_app $app $_runner_root $split
        return 0
    fi
    _arguments -S "$@"
    _runner_separator
    return 0
}
