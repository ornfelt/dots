# nvim: the options of the C fork ({code_root_dir}/dev/c/neovim, src/nvim/main.c's
# command_line_scan), which the installed nvim, the nvimswitch wrapper and rim (dev/rs/rim, the
# Rust port, the same parser) all take. zsh's _vim knows nvim's options only in part (no --clean,
# -l, --server, --remote-*), and still completes nvim when CUSTOM_COMPLETION_AUTO is false. The
# vim / vi aliases expand to nvim, so they complete the same.
#
#   nvim -<Tab>                           the options
#   nvim -u <Tab>                         NONE, NORC, the .lua / .vim files
#   nvim --server <Tab>                   the nvim servers running here (sockets of live pids, the
#                                         wezterm servers in $WEZ_NVIM_DIR, $NVIM)
#   nvim --server <addr> --remote <Tab>   the files to open there
#   nvim -l script.lua <Tab>              what follows the script is its own: files
#
# Left out: -N, -X, -f and -U, which nvim takes for Vim's sake and ignores.

# the servers to connect to: the sockets nvim makes (<appname>.<pid>.<n> in $XDG_RUNTIME_DIR, else
# in stdpath('run') under $TMPDIR/nvim.$USER) whose nvim still runs, the wezterm ones, $NVIM
_nvim_servers() {
    local sock pid
    local -a socks=() descr=()
    for sock in ${XDG_RUNTIME_DIR:+$XDG_RUNTIME_DIR/*.<->.<->(N=)} ${TMPDIR:-/tmp}/nvim.$USER/*/*.<->.<->(N=); do
        pid=${${sock:t}%.*}
        pid=${pid##*.}
        [[ -d /proc/$pid ]] || continue
        socks+=($sock)
        descr+=("${sock//:/\\:}:pid $pid")
    done
    for sock in ${WEZ_NVIM_DIR:+$WEZ_NVIM_DIR/*.sock(N=)}; do
        socks+=($sock)
        descr+=("${sock//:/\\:}:wezterm server ${${sock:t}%.sock}")
    done
    if [[ -n $NVIM ]] && (( ! ${socks[(Ie)$NVIM]} )); then
        descr+=("${NVIM//:/\\:}:the nvim this shell runs in")
    fi
    _describe -t servers 'nvim server' descr || _message -e servers 'address (a socket path or host:port)'
}

# an address to serve on: a socket path or host:port
_nvim_listen() {
    local ret=1
    local -a addrs=('127.0.0.1\:6666:a TCP port on loopback' 'localhost\:6666:a TCP port on loopback')
    _describe -t addresses 'address' addrs && ret=0
    _files && ret=0
    return ret
}

# +<cmd> / +N / +/pattern, else the files to edit
_nvim_files() {
    case $PREFIX in
        +<->|+) _message -e 'line to start at (+ alone: the last one)' ;;
        +/*) _message -e 'pattern to start at' ;;
        +*) _message -e 'command to run after the first file is loaded' ;;
        *) _files ;;
    esac
}

# everything after --remote[-subcommand] goes to the server: --remote-send keys, --remote-expr an
# expression, the other ones files
_nvim_remote_rest() {
    local remote=$1
    case ${words[remote]} in
        --remote-send) (( CURRENT == remote + 1 )) && { _message -e keys 'keys to send to the server'; return } ;;
        --remote-expr) (( CURRENT == remote + 1 )) && { _message -e expressions 'expression to evaluate on the server'; return } ;;
        --remote-ui) _message 'no args after --remote-ui'; return ;;
    esac
    _files
}

_nvim_args() {
    local curcontext=$curcontext state line at
    local -A opt_args
    # -l <script> [args...]: the args after the script are the script's
    at=${words[(I)-l]}
    if (( at > 1 && at + 1 < CURRENT )); then
        _files
        return
    fi
    at=${words[(I)--remote(|-*)]}
    if (( at > 1 && at < CURRENT )); then
        _nvim_remote_rest $at
        return
    fi
    local -a modes=(-e -E -es -Es -d -l)
    _arguments -S \
        '(- *)'{-h,--help}'[print the help and exit]' \
        '(- *)'{-v,--version}'[print the version and exit]' \
        '(- *)--api-info[write the msgpack-encoded API metadata to stdout and exit]' \
        '*--cmd[run an Ex command before any config]:command: ' \
        '*-c[run an Ex command after the config and the first file]:command: ' \
        '(-l)-l[run a Lua script, the args after it are the script'\''s]:lua script:_files -g "*.lua(-.)"' \
        '*-S[source a session file after the first file (none: Session.vim)]::session file:_files -g "*.vim(-.)"' \
        '-s[read Normal mode commands from a file]:script in:_files' \
        '-u[use this config file]:config:->config' \
        '-i[use this shada file]:shada:->shada' \
        '-d[diff mode]' \
        "($modes)-e[Ex mode, stdin is read as Ex commands]" \
        "($modes)-E[improved Ex mode, stdin is read as text]" \
        "($modes)-es[silent (batch) mode, stdin is read as Ex commands]" \
        "($modes)-Es[silent (batch) mode, stdin is read as text]" \
        '-n[no swap file, memory only]' \
        '(-O -p)-o-[open N windows split horizontally (default: one per file)]::window count: ' \
        '(-o -p)-O-[open N windows split vertically (default: one per file)]::window count: ' \
        '(-o -O)-p-[open N tab pages (default: one per file)]::tab count: ' \
        '-R[read-only (view) mode]' \
        '-m[no writing of files]' \
        '-M[no changes to the text, no writing]' \
        '-b[binary mode]' \
        '-D[debug mode: stop at the first command of a script]' \
        '(-H)-A[Arabic mode]' \
        '(-A)-H[Hebrew mode]' \
        '(-L * -t -q)-r[list the swap files, or recover the file given]::file to recover:_files' \
        '(-r * -t -q)-L[list the swap files, or recover the file given]::file to recover:_files' \
        '(* -q -r -L)-t+[edit the file where a tag is defined]:tag:_complete_tag' \
        '(* -t -r -L)-q+[quickfix mode: load this error file]:error file:_files' \
        '-V-[verbose level 0-15, a log file may follow in the same word (-V9log.txt)]::level:(0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15)' \
        '-w+[append the typed keys to a file (-wN: the window height)]:script out:_files' \
        '-W[write the typed keys to a file, overwriting it]:script out:_files' \
        '--clean['\''factory defaults'\'': no user config, plugins or shada]' \
        '--noplugin[do not load the plugins]' \
        '--headless[do not start a user interface]' \
        '--embed[use stdin and stdout as a msgpack-rpc channel]' \
        '--listen[serve the RPC API on this address]:address:_nvim_listen' \
        '--server[connect to this nvim server (with --remote*)]:server:_nvim_servers' \
        '--remote[open the files on the server given by --server]' \
        '--remote-silent[as --remote, no warning when there is no server]' \
        '--remote-tab[as --remote, a tab page per file]' \
        '--remote-tab-silent[as --remote-tab, no warning when there is no server]' \
        '--remote-send[send keys to the server]' \
        '--remote-expr[evaluate an expression on the server and print it]' \
        '--remote-ui[attach this UI to the server]' \
        '--startuptime[write the startup timing to a file]:log file:_files' \
        '--literal[do not expand wildcards in the file names]' \
        '--luamod-dev[load the Lua modules of the runtime from source (nvim development)]' \
        '(-t -q -r -L)*:file:_nvim_files' && return 0
    case $state in
        config)
            _alternative 'special:special:((NONE\:"no config, the plugins still load" NORC\:"no config, no plugins"))' \
                'files:config file:_files -g "*.(lua|vim)(-.)"' ;;
        shada)
            _alternative 'special:special:((NONE\:"no shada file"))' 'files:shada file:_files' ;;
    esac
}

# every nvim takes these; with CUSTOM_COMPLETION_AUTO false zsh's _vim runs as before
_nvim_launch() {
    _nvim_args "$@"
    return 0
}
custom_completion_launcher _nvim_launch nvim
