# Custom tab completions: the shared part.
#
# .zshrc sets CUSTOM_COMPLETION_AUTO and CUSTOM_COMPLETION_KEY, then sources this file (after
# compinit), which sources every other *.zsh in this dir (one file per project / exe, files
# starting with _ are skipped). A new file of the same shape is picked up by the next shell,
# nothing else to edit.
#
# CUSTOM_COMPLETION_AUTO=true : Tab completes the registered commands (and zsh-autosuggestions'
#                               completion strategy shows their first match as ghost text)
# CUSTOM_COMPLETION_AUTO=false: Tab completes files as if they had no completion; only the key
#                               completes them
# CUSTOM_COMPLETION_KEY (^[s, Alt+s): always completes the line with its custom completion,
#                               whatever the auto setting says; on any other command it is a
#                               plain complete-word
# Both can be changed in a running shell too: CUSTOM_COMPLETION_AUTO=false
#
# A completion file:
#
#   _foo() { _arguments ... }                    the completion, a normal zsh completion
#                                                function (_arguments, _describe, ...)
#   custom_completion_register _foo foo foo.exe  the commands it is for; a typed path is matched
#                                                on its tail, so foo covers ./foo, build/foo, ...
#                                                and an alias, which zsh expands before it
#                                                completes (alias .foo='.../foo.sh': register
#                                                foo.sh; .foo='_source_or_run .../foo.sh' too,
#                                                through CUSTOM_COMPLETION_WRAPPERS)
#
# and helpers for its value functions:
#
#   custom_completion_root [-m] <dir under $code_root_dir> <marker>...
#       REPLY = the project root: walking up from the typed exe's dir, the words that are paths,
#       then the cwd, to a dir
#       holding every marker (any clone / build dir works, no exact path is checked), else
#       $code_root_dir/<dir>; returns 1 when neither exists. -m: the markers only, no
#       $code_root_dir fallback - for an exe with a common name (client, explorer), whose
#       function falls back to _default outside its project:
#           custom_completion_root -m $dir $markers || { _default "$@"; return }
#   custom_completion_project <table>
#       custom_completion_root -m for several projects: <table> is the name of an assoc array, the
#       dir under $code_root_dir -> its markers. REPLY = the root of the project the line is in,
#       $custom_completion_found = its dir in the table; returns 1 outside them
#   custom_completion_project_exes <table> <exe>=<function>...
#       exes whose names other projects build too, with other args (mangosd, realmd): they complete
#       inside the table's projects. Any number of tables can have the same exe; outside all of them
#       the files are completed
#   _custom_completion_cache   an assoc array for values worth keeping between Tabs
#
# Launchers - the commands that run an app without its exe (dotnet run, cargo run, go run,
# python main.py, a build script; _runners.zsh has them):
#
#   custom_completion_launcher <function> <command>...
#       <function> completes the line when it is its own (inside its project: the root found
#       with custom_completion_root -m) and returns 0, else returns 1 without completing
#       anything. A command can have several (dotnet for every C# project): the first that
#       returns 0 wins, and with none (another verb, outside the projects, auto off) the
#       command's own completion (_cargo, _python, ...) runs as before
#   custom_completion_launcher -l <function> <command>...
#       the same, but asked last, after every function registered without -l (in any file): for what
#       a whole repo shares (_repos.zsh), so a completion file for one of its programs wins
#   custom_completion_launcher -p <function> <pattern>...
#       the same for every command whose name matches the pattern ('*.sh'), asked after those of its
#       name
#
# While the files load, the commands are only collected: one compdef at the end of this file
# registers them all (one call per command took most of the loading time).
#
# Shared parts for several completion files (as _gfx.zsh: gfx's devices, windows and options)
# go in other _*.zsh files: they are sourced first, before the completion files.

if (( ! $+functions[compdef] )); then
    print -u2 "completions: compdef is missing - source _lib.zsh after compinit"
    return 1
fi

: ${CUSTOM_COMPLETION_AUTO:=true}
: ${CUSTOM_COMPLETION_KEY:='^[s'}
# Wrappers: functions that run the script in their first argument (.zshrc's aliases expand to
# them: .ioq3 -> _source_or_run .../ioq3.sh). The rest of the line completes as the script's
# own line, so a completion registered for ioq3.sh covers the alias too
(( ${+CUSTOM_COMPLETION_WRAPPERS} )) || typeset -ga CUSTOM_COMPLETION_WRAPPERS=(_source_or_run)

typeset -gA _custom_completion_funcs
typeset -gA _custom_completion_cache
typeset -gi _custom_completion_forced=0
typeset -gA _custom_completion_launchers
typeset -gA _custom_completion_last_launchers
typeset -gA _custom_completion_launcher_orig
typeset -gA _custom_completion_pattern_launchers
typeset -g custom_completion_found
typeset -gA _custom_completion_exe_tables
typeset -gA _custom_completion_exe_funcs
typeset -gi _custom_completion_loading=1
typeset -ga _custom_completion_pending_commands=()
typeset -ga _custom_completion_pending_launchers=()

# custom_completion_register <function> <command>...
custom_completion_register() {
    local fn=$1 cmd
    shift
    for cmd in "$@"; do
        _custom_completion_funcs[$cmd]=$fn
    done
    if (( _custom_completion_loading )); then
        _custom_completion_pending_commands+=("$@")
    else
        compdef _custom_completion_dispatch "$@"
    fi
}

# Every registered command completes through here: its function when the auto completion is on
# or the key was pressed, else the plain file completion
_custom_completion_dispatch() {
    local cmd=${words[1]:t}
    local fn=${_custom_completion_funcs[$cmd]:-${_custom_completion_funcs[${cmd%.exe}]}}
    if [[ -n $fn ]] && { [[ $CUSTOM_COMPLETION_AUTO == true ]] || (( _custom_completion_forced )) }; then
        $fn "$@"
    else
        _default "$@"
    fi
}

# custom_completion_launcher [-l | -p] <function> <command or pattern>...
custom_completion_launcher() {
    local -i last=0
    if [[ $1 == -p ]]; then
        local pattern
        for pattern in "${@[3,-1]}"; do
            # -P: only for the commands that have no completion of their own
            [[ -n ${_custom_completion_pattern_launchers[$pattern]} ]] ||
                compdef -P _custom_completion_launch $pattern
            _custom_completion_pattern_launchers[$pattern]+=" $2"
        done
        return
    fi
    if [[ $1 == -l ]]; then
        last=1
        shift
    fi
    local fn=$1 cmd
    shift
    for cmd in "$@"; do
        if [[ -z ${_custom_completion_launchers[$cmd]}${_custom_completion_last_launchers[$cmd]} ]]; then
            _custom_completion_pending_launchers+=($cmd)
        fi
        if (( last )); then
            _custom_completion_last_launchers[$cmd]+=" $fn"
        else
            _custom_completion_launchers[$cmd]+=" $fn"
        fi
    done
    (( _custom_completion_loading )) || _custom_completion_flush
}

# The collected commands to compdef. A launcher keeps what its command had, so a command that is
# registered too completes by that when no launcher takes the line
_custom_completion_flush() {
    local cmd
    (( $#_custom_completion_pending_commands )) &&
        compdef _custom_completion_dispatch $_custom_completion_pending_commands
    for cmd in $_custom_completion_pending_launchers; do
        _custom_completion_launcher_orig[$cmd]=${_comps[$cmd]:-_default}
    done
    (( $#_custom_completion_pending_launchers )) &&
        compdef _custom_completion_launch $_custom_completion_pending_launchers
    _custom_completion_pending_commands=()
    _custom_completion_pending_launchers=()
}

_custom_completion_launch() {
    local cmd=${words[1]:t} fn pattern
    if [[ $CUSTOM_COMPLETION_AUTO == true ]] || (( _custom_completion_forced )); then
        for fn in ${=_custom_completion_launchers[$cmd]} ${=_custom_completion_last_launchers[$cmd]}; do
            $fn "$@" && return 0
        done
        for pattern in ${(k)_custom_completion_pattern_launchers}; do
            [[ $cmd == ${~pattern} ]] || continue
            for fn in ${=_custom_completion_pattern_launchers[$pattern]}; do
                $fn "$@" && return 0
            done
        done
    fi
    ${_custom_completion_launcher_orig[$cmd]:-_default} "$@"
}

# custom_completion_root [-m] <dir under $code_root_dir> <marker>...: REPLY = the project root
custom_completion_root() {
    local -i markers_only=0 found
    if [[ $1 == -m ]]; then
        markers_only=1
        shift
    fi
    local project=$1 exe=${words[1]/#\~/$HOME} start dir marker
    local -a starts=()
    shift
    [[ $exe == */* ]] && starts+=(${exe:a:h})
    # the words that are paths: a launcher's script, --manifest-path, a typed dir
    local word
    for word in ${words[2,CURRENT-1]}; do
        [[ $word == */* && $word != -* ]] || continue
        word=${word/#\~/$HOME}
        if [[ -d $word ]]; then starts+=(${word:a}); else starts+=(${word:a:h}); fi
    done
    starts+=($PWD)
    if (( $# )); then
        for start in $starts; do
            dir=$start
            while true; do
                found=1
                for marker in "$@"; do
                    [[ -e $dir/$marker ]] || { found=0; break }
                done
                if (( found )); then
                    REPLY=$dir
                    return 0
                fi
                [[ -z $dir || $dir == / ]] && break
                dir=${dir:h}
            done
        done
    fi
    if (( ! markers_only )) && [[ -n $code_root_dir && -d ${code_root_dir%/}/$project ]]; then
        REPLY=${code_root_dir%/}/$project
        return 0
    fi
    REPLY=
    return 1
}

# custom_completion_project <table>: REPLY = the root, custom_completion_found = the dir
custom_completion_project() {
    local -A projects=("${(@Pkv)1}")
    for custom_completion_found in ${(k)projects}; do
        custom_completion_root -m $custom_completion_found ${=projects[$custom_completion_found]} && return 0
    done
    custom_completion_found=
    return 1
}

# custom_completion_project_exes <table> <exe>=<function>...
custom_completion_project_exes() {
    local table=$1 entry name
    shift
    for entry in "$@"; do
        for name in ${entry%%=*}{,.exe}; do
            [[ -n ${_custom_completion_exe_tables[$name]} ]] ||
                custom_completion_launcher _custom_completion_project_exe $name
            _custom_completion_exe_tables[$name]+=" $table"
            _custom_completion_exe_funcs[$table/$name]=${entry#*=}
        done
    done
}

_custom_completion_project_exe() {
    local REPLY name=${words[1]:t} table
    for table in ${=_custom_completion_exe_tables[$name]}; do
        custom_completion_project $table || continue
        ${_custom_completion_exe_funcs[$table/$name]}
        return 0
    done
    return 1
}

# A wrapper's line: the script and its args, completed as if the script were the command
(( $#CUSTOM_COMPLETION_WRAPPERS )) && compdef _precommand $CUSTOM_COMPLETION_WRAPPERS

# The key: the custom completion of the line whatever CUSTOM_COMPLETION_AUTO says
_custom_completion_widget() {
    _custom_completion_forced=1
    zle complete-word
    _custom_completion_forced=0
}
zle -N _custom_completion_widget
bindkey -M viins "$CUSTOM_COMPLETION_KEY" _custom_completion_widget
bindkey -M emacs "$CUSTOM_COMPLETION_KEY" _custom_completion_widget

# The shared parts (_*.zsh but this file) first, then the completion files. At the top level, not
# in a function: a typeset in a sourced file stays global
_custom_completion_dir=${${(%):-%x}:A:h}
for _custom_completion_file in $_custom_completion_dir/_*.zsh(N) $_custom_completion_dir/[^_]*.zsh(N); do
    [[ ${_custom_completion_file:t} == _lib.zsh ]] && continue
    source $_custom_completion_file || print -u2 "completions: ${_custom_completion_file:t} failed to load"
done
unset _custom_completion_file _custom_completion_dir
_custom_completion_loading=0
_custom_completion_flush
