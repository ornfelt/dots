# Unvanquished ({code_root_dir}/code/cpp/Unvanquished) on its Daemon engine (the daemon/ submodule):
# daemon, daemonded and daemon-tty (ParseCmdline in daemon/src/engine/framework/System.cpp: -options
# first, then +commands), and download-paks. daemon is a common name: it completes in the project's
# tree (a build dir under it) and after the .unvanq alias (cd build && ./daemon), elsewhere the
# shell's own completion runs. The cvars are read from src/ and daemon/src/ (Cvar::Cvar<T> x("name"
# and Cvar_Get), the maps from the homepath's pkg/map-*.dpk and game/maps/*.navMesh.
#
#   ./daemon -<Tab>                      the options; -set <Tab>: the cvars; -set cvar <Tab>: values
#   ./daemon +devmap <Tab>               the maps the homepath has
#   ./download-paks --tool=<Tab>         aria2c, curl, wget; --mirror=<Tab>: the script's CDNs

typeset -g _unv_markers='daemon/src/engine/framework/System.cpp src/sgame/sg_main.cpp'

# reply = the cvar names of the C++ sources in the dirs
_unv_cvars_read() {
    reply=(${(0)"$(grep -rhzoP --include='*.cpp' --include='*.h' \
        'Cvar::\w+<[^>;]*>\s+\w+\s*\(\s*"\K[\w.]+|Cvar_Get\s*\(\s*"\K\w+' $@ 2>/dev/null)"})
    reply=(${(ou)reply})
}

_unv_cvars() {
    local -a reply dirs=($_unv_root/src $_unv_root/daemon/src)
    custom_completion_cached "unv cvars $_unv_root" $dirs -- _unv_cvars_read $dirs
    _wanted cvars expl 'cvar' compadd -a reply
}

_unv_homepath() {
    local at=${words[(I)-homepath]}
    if (( at && at + 1 < CURRENT )); then
        REPLY=${words[at+1]/#\~/$HOME}
    else
        REPLY=${XDG_DATA_HOME:-$HOME/.local/share}/unvanquished
    fi
}

_unv_maps() {
    local REPLY
    _unv_homepath
    local -a maps=(
        $REPLY/pkg/map-*.dpk(N:t:r) $REPLY/game/maps/*.navMesh(N:t:r)
    )
    maps=(${(u)${${maps#map-}%%[_-]*}})
    (( $#maps )) || { _message -e maps "map (none in $REPLY/pkg)"; return }
    _wanted maps expl 'map' compadd -a maps
}

_unv_value() {
    case ${1:l} in
        g_bot*|*enable*|*debug*|sv_cheats|developer) _values 'value' 0 1 ;;
        r_fullscreen|r_noborder) _values 'value' 0 1 ;;
        *) _message -e values "the value of $1" ;;
    esac
}

_unvanquished() {
    local _unv_root=$1 at
    # -set <cvar> <value>
    if [[ $words[CURRENT-1] == -set ]]; then
        _unv_cvars
        return
    elif [[ $words[CURRENT-2] == -set ]]; then
        _unv_value $words[CURRENT-1]
        return
    fi
    for (( at = CURRENT - 1; at > 1; at-- )); do
        [[ $words[at] == +* ]] && break
    done
    if [[ $PREFIX != [+-]* ]] && (( at > 1 )); then
        case ${words[at]:l}:$(( CURRENT - at )) in
            +set:1|+seta:1|+reset:1|+toggle:1) _unv_cvars; return ;;
            +set:2|+seta:2) _unv_value $words[at+1]; return ;;
            +map:1|+devmap:1) _unv_maps; return ;;
            +connect:1) _values 'server' localhost 127.0.0.1; return ;;
            +exec:1) _message -e files 'a .cfg in the homepath'; return ;;
            +demo:1) _message -e demos 'a demo'; return ;;
        esac
        return 1
    fi
    if [[ $PREFIX == -* || $words[CURRENT-1] == -(homepath|libpath|pakpath|connect|connect-trusted) ]] && (( at == 1 )); then
        _arguments \
            '(- *)'{-h,-help,--help}'[print the help]' \
            '(- *)'{-v,-version,--version}'[print the version]' \
            '-homepath[the dir of the config files and downloaded dpk files]:dir:_files -/' \
            '-libpath[the dir of more executables and libraries]:dir:_files -/' \
            '*-pakpath[add a dir that dpk files are loaded from]:dir:_files -/' \
            '-resetconfig[reset every cvar and keybinding to its default]' \
            '(-forward-only)-noforward[do not forward the commands to a running instance]' \
            '(-noforward)-forward-only[only forward the commands to a running instance]' \
            '-curses[the curses interface]' \
            '-nocrashhandler[no SIGSEGV handler (core dumps)]' \
            '*-set[set a cvar]' \
            '-connect[connect to a server at startup (nothing after it is read)]:uri:(unv\://localhost unv\://127.0.0.1)' \
            '-connect-trusted[-connect without asking]:uri:(unv\://localhost unv\://127.0.0.1)' \
            '*: :->rest'
        return
    fi
    local -a commands=(
        '+set:set a cvar' '+seta:set a cvar and save it' '+map:start on a map'
        '+devmap:start on a map with cheats' '+connect:connect to a server' '+exec:run a .cfg'
        '+demo:play a demo' '+quit:quit after the commands before it'
    )
    _describe -V -t commands 'command (-options come first)' commands
}

# the project root: the line's exe, path words or cwd, else a dir that the line's alias cds to
_unvanquished_launch() {
    local REPLY word first=${${(z)LBUFFER}[1]}
    if ! custom_completion_root -m code/cpp/Unvanquished ${=_unv_markers}; then
        [[ -n $first && -n ${aliases[$first]} ]] || return 1
        for word in ${(z)aliases[$first]}; do
            word=${(e)word}
            [[ $word == /* ]] || continue
            for word in $word $word:h; do
                [[ -e $word/${_unv_markers%% *} ]] && { REPLY=$word; break 2 }
            done
        done
        [[ -n $REPLY ]] || return 1
    fi
    _unvanquished $REPLY
    return 0
}
custom_completion_launcher _unvanquished_launch daemon daemonded daemon-tty

# reply = the CDNs of listCdn in download-paks
_unv_mirrors_read() {
    local line in_list=0
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line == listCdn* ]] && in_list=1
        (( in_list )) || continue
        [[ $line == *EOF && $line != *'<<'* ]] && break
        line=${${line##[[:space:]]#}%%[[:space:]]#}
        [[ $line == http* ]] && reply+=($line)
    done
}

_unv_download_paks() {
    local script=${words[1]:A}
    local -a reply
    custom_completion_cached "unv mirrors $script" $script -- _unv_mirrors_read $script
    local -a mirrors=($reply) version=(${(M)${(f)"$(<$script)"}:#current_unvanquished_version=*})
    version=(${(Q)version#*=})
    _arguments \
        '(- *)'{-h,--help}'[print the help]' \
        '--no-check[do not verify the downloaded files]' \
        '--no-download[do not download, only verify the files]' \
        '(--torrent)--http[download over HTTP (aria2c, curl or wget)]' \
        '(--http)--torrent[download over BitTorrent (aria2c, the default when it exists)]' \
        '--tool=[the download tool]:tool:(aria2c curl wget)' \
        "--mirror=[only this mirror]:mirror:(${(j: :)${mirrors//:/\\:}})" \
        "--version=[the version (default $version)]:version:($version)" \
        '--cache=[cache the downloads in this dir]:dir:_files -/' \
        '--temp=[the dir of the temporary files]:dir:_files -/' \
        '(- *)--list-mirrors[list the known mirrors]' \
        '1:destination dir (default the homepath'\''s pkg):_files -/'
}
custom_completion_script _unv_download_paks Unvanquished/download-paks
