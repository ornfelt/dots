# reone ({code_root_dir}/code/cpp/reone), the KotOR engine: engine (options read from
# src/apps/engine/optionsparser.cpp: --name value or --name=value), dataminer (its jobs read from
# main.cpp) and shaderpack (srcdir destdir). The names are common: they complete only inside the
# checkout (a build dir under it), elsewhere the files. launcher and toolkit are GUIs without args.
#
#   ./engine --<Tab>                     the options
#   ./engine --texquality <Tab>          0 high, 1 medium, 2 low
#   ./dataminer --job <Tab>              models, 2daparsers, ...

typeset -gA _reone_projects=(code/cpp/reone 'src/apps/engine/optionsparser.cpp include/reone/system/types.h')

# reply = name|type|help of every ("name", value<type>()..., "help") line
_reone_options_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '\("([a-z0-9_-]+)",[[:space:]]*([a-z:_]*value<[^>]+>)?[^"]*("([^"]*)")?' ]] || continue
        reply+=("$match[1]|${${match[2]#*value<}%>}|$match[4]")
    done
}

_reone_value() {
    case $1 in
        game|k1dir|k2dir|destdir|srcdir) _files -/ ;;
        texquality) _values 'quality' '0[high]' '1[medium]' '2[low]' ;;
        logsev) _values 'severity' '0[debug]' '1[info]' '2[warn]' '3[error]' ;;
        shadowres) _values 'resolution' '0[1024]' '1[2048]' '2[4096]' '3[8192]' ;;
        width) _values 'width' 1024 1280 1920 2560 ;;
        height) _values 'height' 768 720 1080 1440 ;;
        *vol) _values 'percent' 0 50 85 100 ;;
        restype) _message -e types 'a resource extension (mdl, 2da, gff, ...)' ;;
        job)
            local REPLY line match mbegin mend
            local -a jobs=()
            custom_completion_project _reone_projects || return 1
            for line in "${(@f)$(<$REPLY/src/apps/dataminer/main.cpp)}"; do
                [[ $line =~ 'job == "([^"]+)"' ]] && jobs+=($match[1])
            done
            _wanted jobs expl 'job' compadd -a jobs ;;
        *) [[ $2 == bool ]] && _values 'value' 1 0 true false || _message -e values "the value of --$1" ;;
    esac
}

# _reone_app <source under src/apps>
_reone_app() {
    local REPLY
    custom_completion_project _reone_projects || return 1
    local file=$REPLY/src/apps/$1
    local -a reply specs=()
    custom_completion_cached "reone options $file" $file -- _reone_options_read $file
    local entry name type help
    for entry in $reply; do
        IFS='|' read -r name type help <<< "$entry"
        help=${${help:-$name}//[\[\]:]/}
        if [[ -n $type ]]; then
            specs+=("--${name}=[${help}]:${name}: _reone_value ${name} ${type}")
        else
            specs+=("--${name}[${help}]")
        fi
    done
    [[ $1 == shaderpack/* ]] && specs+=('1:source dir:_files -/' '2:destination dir:_files -/')
    _arguments $specs
}
_reone_engine() { _reone_app engine/optionsparser.cpp }
_reone_dataminer() { _reone_app dataminer/main.cpp }
_reone_shaderpack() { _reone_app shaderpack/main.cpp }

custom_completion_project_exes _reone_projects engine=_reone_engine dataminer=_reone_dataminer shaderpack=_reone_shaderpack
