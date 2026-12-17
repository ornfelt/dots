# vim and gvim: the options of the Vim fork ({code_root_dir}/code/c/vim, src/main.c's usage() and
# command_line_scan, src/clientserver.c for --remote*), for its build (src/vim) and an installed vim.
# zsh's _vim lacks the newest of them (--clientserver, --log, --stdio-channel, -Y, ...), and still
# completes vim when CUSTOM_COMPLETION_AUTO is false. A plain `vim` is the alias of nvim here
# (nvim.zsh); this file is for the vim exe itself.
#
#   src/vim -<Tab>                              the options
#   vim --clientserver socket --servername <Tab>   the socket servers running here
#   vim --servername X --remote-tab <Tab>       the files to open there
#   gvim -<Tab>, vim -g -<Tab>                  the GTK GUI's options too
#   src/vimtutor -l <Tab>                       the tutor languages (of the chapter given by -c)
#
# Left out: -F (Farsi, removed: it exits), -P and --windowid (the Windows GUI), --serversend (the
# parser skips it and its arg, nothing reads it).

# the socket servers: the entries of $XDG_RUNTIME_DIR/vim, else $TMPDIR/vim-<uid> or /tmp/vim-<uid>
# (socketserver.c's known_dirs). X11 servers are known only to vim --serverlist, which is not run
_vim_cli_servers() {
    local dir
    local -a names=()
    for dir in ${XDG_RUNTIME_DIR:+$XDG_RUNTIME_DIR/vim} ${TMPDIR:+$TMPDIR/vim-$UID} /tmp/vim-$UID; do
        [[ -d $dir ]] || continue
        names=($dir/*(N=:t))
        break
    done
    if (( $#names )); then
        _wanted servers expl 'vim server' compadd -a names
    else
        _message -e servers 'server name (vim --serverlist lists them)'
    fi
}

# +<cmd> / +N / +/pattern, else the files to edit
_vim_cli_files() {
    case $PREFIX in
        +<->|+) _message -e 'line to start at (+ alone: the last one)' ;;
        +/*) _message -e 'pattern to start at' ;;
        +*) _message -e 'command to run after the first file is loaded' ;;
        *) _files ;;
    esac
}

_vim_cli_args() {
    local curcontext=$curcontext state line at
    local -A opt_args
    # --remote[-wait][-silent][-tab] <files>: the rest of the line goes to the server
    at=${words[(I)--remote(|-*)]}
    if (( at > 1 && at < CURRENT )); then
        case ${words[at]} in
            --remote-send) (( CURRENT == at + 1 )) && { _message -e keys 'keys to send to the server'; return } ;;
            --remote-expr) (( CURRENT == at + 1 )) && { _message -e expressions 'expression to evaluate on the server'; return } ;;
        esac
        _files
        return
    fi
    local -a modes=(-e -E -es -Es -v -y -d --stdio-channel) gui=()
    if [[ ${words[1]:t} == gvim* ]] || (( ${words[(I)-g]} )); then
        gui=(
            '(--nofork)-f[foreground: do not fork when starting the GUI]'
            '(-f)--nofork[foreground: do not fork when starting the GUI]'
            '-U[use this gvimrc]:gvimrc:->gvimrc'
            '(-bg)-background[the background color]:color:_x_color'
            '(-background)-bg[the background color]:color:_x_color'
            '(-fg)-foreground[the color of normal text]:color:_x_color'
            '(-foreground)-fg[the color of normal text]:color:_x_color'
            '(-fn)-font[the font of normal text]:font:_xft_fonts'
            '(-font)-fn[the font of normal text]:font:_xft_fonts'
            '(-geom)-geometry[the initial geometry]:geometry:_x_geometry'
            '(-geometry)-geom[the initial geometry]:geometry:_x_geometry'
            '-iconic[start iconified]'
            '(-rv)-reverse[reverse video]'
            '(-reverse)-rv[reverse video]'
            '(--display)-display[run on this X display]:display:_x_display'
            '(-display)--display[run on this X display]:display:_x_display'
            '--role[a unique role to identify the main window]:role: '
            '--socketid[open inside another GTK widget]:xid: '
            '--echo-wid[echo the window id on stdout]'
            '--gui-dialog-file[for testing: write the dialog text to a file]:file:_files'
        )
    fi
    _arguments -S \
        '(- *)'{-h,--help}'[print the help and exit]' \
        '(- *)--version[print the version and exit]' \
        '*--cmd[run a command before any vimrc]:command: ' \
        '*-c[run a command after the first file is loaded]:command: ' \
        '*-S[source a session file after the first file (none: Session.vim)]::session file:_files -g "*.vim(-.)"' \
        '-s[read Normal mode commands from a file]:script in:_files' \
        '-u[use this vimrc]:vimrc:->vimrc' \
        '-i[use this viminfo file]:viminfo:->viminfo' \
        "($modes)-e[Ex mode (like ex)]" \
        "($modes)-E[improved Ex mode]" \
        "($modes)-es[silent (batch) Ex mode, stdin is read as Ex commands]" \
        "($modes)-Es[silent (batch) improved Ex mode]" \
        "($modes)-v[Vi mode (like vi)]" \
        "($modes)-y[easy mode (like evim), modeless]" \
        "($modes)-d[diff mode (like vimdiff)]" \
        "($modes)--stdio-channel[use stdin and stdout as a channel]" \
        '-g[run the GUI (like gvim)]' \
        '-R[read-only mode (like view)]' \
        '-Z[restricted mode (like rvim)]' \
        '-m[no writing of files]' \
        '-M[no changes to the text, no writing]' \
        '-b[binary mode]' \
        '-l[Lisp mode]' \
        '(-N)-C[compatible with Vi]' \
        '(-C)-N[not fully Vi compatible]' \
        '-V-[verbose level 0-15, a log file may follow in the same word (-V9log.txt)]::level:(0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15)' \
        '-D[debugging mode]' \
        '-n[no swap file, memory only]' \
        '(-L * -t -q)-r[list the swap files, or recover the file given]::file to recover:_files' \
        '(-r * -t -q)-L[list the swap files, or recover the file given]::file to recover:_files' \
        '(-H)-A[Arabic mode]' \
        '(-A)-H[Hebrew mode]' \
        '-T[set the terminal type]:terminal:_terminals' \
        '--not-a-term[no warning when input or output is not a terminal]' \
        '--ttyfail[exit when input or output is not a terminal]' \
        '--noplugin[do not load the plugin scripts]' \
        '(-O -p)-o-[open N windows split horizontally (default: one per file)]::window count: ' \
        '(-o -p)-O-[open N windows split vertically (default: one per file)]::window count: ' \
        '(-o -O)-p-[open N tab pages (default: one per file)]::tab count: ' \
        '(* -q -r -L)-t+[edit the file where a tag is defined]:tag:_complete_tag' \
        '(* -t -r -L)-q+[quickfix mode: load this error file (default errors.err)]::error file:_files' \
        '-w+[append the typed keys to a file (-wN: the window height)]:script out:_files' \
        '-W[write the typed keys to a file, overwriting it]:script out:_files' \
        '-x[edit encrypted files]' \
        '-X[do not connect to the X server]' \
        '-Y[do not connect to the Wayland compositor]' \
        '--clientserver[the backend of the client-server feature]:backend:((socket\:"a socket in \$XDG_RUNTIME_DIR/vim" x11\:"the X server"))' \
        '(- *)--serverlist[list the vim servers and exit]' \
        '--servername[the server to send to, or the name to serve as]:server:_vim_cli_servers' \
        '--remote[edit the files in a vim server]' \
        '--remote-silent[as --remote, no complaint when there is no server]' \
        '--remote-wait[as --remote, wait until the files are edited]' \
        '--remote-wait-silent[as --remote-wait, no complaint when there is no server]' \
        '--remote-tab[as --remote, a tab page per file]' \
        '--remote-tab-silent[as --remote-tab, no complaint when there is no server]' \
        '--remote-tab-wait[as --remote-tab, wait until the files are edited]' \
        '--remote-tab-wait-silent[as --remote-tab-wait, no complaint when there is no server]' \
        '--remote-send[send keys to a vim server and exit]' \
        '--remote-expr[evaluate an expression in a vim server and print it]' \
        '--startuptime[write the startup timing to a file]:log file:_files' \
        '--log[start logging to a file early]:log file:_files' \
        "--clean['nocompatible', Vim defaults, no plugins, no viminfo]" \
        '--literal[do not expand wildcards in the file names]' \
        $gui \
        '(-t -q -r -L)*:file:_vim_cli_files' && return 0
    case $state in
        vimrc)
            _alternative 'special:special:((NONE\:"no vimrc, the plugins still load" NORC\:"no vimrc, no plugins" DEFAULTS\:"defaults.vim only"))' \
                'files:vimrc:_files' ;;
        gvimrc)
            _alternative 'special:special:((NONE\:"no gvimrc"))' 'files:gvimrc:_files' ;;
        viminfo)
            _alternative 'special:special:((NONE\:"no viminfo file"))' 'files:viminfo:_files' ;;
    esac
}

# every vim takes these; with CUSTOM_COMPLETION_AUTO false zsh's _vim runs as before
_vim_cli_launch() {
    _vim_cli_args "$@"
    return 0
}
custom_completion_launcher _vim_cli_launch vim gvim

# --- vimtutor (src/vimtutor) and gvimtutor, which runs vimtutor -g ---------------------------------

# reply = <chapter>:<lang>:<name>, from the script's listOptions
_vimtutor_langs_read() {
    local line chapter match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line =~ 'echo "Chapter: ([0-9]+)"' ]]; then
            chapter=$match[1]
        elif [[ -n $chapter && $line =~ '^([a-z][a-z][a-z]?) (.*[^ \\]) *\\?$' ]]; then
            reply+=("$chapter:$match[1]:${${match[2]//\\/}//:/\\:}")
        elif [[ $line == '    echo "===='* ]]; then
            chapter=
        fi
    done
}

# the languages that have the chapter given on the line (default 1)
_vimtutor_langs() {
    local REPLY script=$words[1] chapter=1 at entry
    if ! grep -qs '^listOptions' $script; then
        custom_completion_root code/c/vim src/vimtutor runtime/tutor || return 1
        script=$REPLY/src/vimtutor
    fi
    at=${words[(I)(-c|--chapter)]}
    (( at && at + 1 < CURRENT )) && chapter=${words[at+1]}
    at=${words[(I)(-c|--chapter)[12]]}
    (( at )) && chapter=${words[at][-1]}
    custom_completion_cached "vimtutor langs $script" $script -- _vimtutor_langs_read $script
    local -a langs=()
    for entry in $reply; do
        [[ $entry == $chapter:* ]] && langs+=(${entry#*:})
    done
    _describe -t languages "language of chapter $chapter" langs
}

_vimtutor() {
    _arguments \
        '(- *)'{-h,--help}'[print the help]' \
        '(- *)--list[list the languages of each chapter]' \
        '(-g --gui)'{-g,--gui}'[run the tutor in gvim]' \
        '(-l --language 1)'{-l+,--language+}'[the tutor language (default: the locale'\''s, else en)]:language:_vimtutor_langs' \
        '(-c --chapter)'{-c+,--chapter+}'[the chapter (default 1)]:chapter:((1\:"the basics" 2\:"more (en, fr)"))' \
        '(-l --language)1:language:_vimtutor_langs'
}
custom_completion_script _vimtutor vimtutor gvimtutor
