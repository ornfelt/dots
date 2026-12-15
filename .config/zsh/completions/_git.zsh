# Values from a git repo, for the completion files of the git scripts (git_pick, git_checkout,
# gs, gb, ...). The repo is the one of -C / --repo / --directory on the line, else the cwd's. Only
# reading git commands run, nothing when the dir is no repo. In an _arguments spec a helper with
# arguments needs a space before it (':branch: _repo_refs heads'): without it _arguments puts its
# own arguments first.
#
#   _repo_refs [heads] [remotes] [tags]    branches and tags, newest first (default: heads remotes)
#   _repo_commits [<count>]                the newest commits of HEAD
#   _repo_revs                             HEAD, HEAD~1, the refs and the commits
#   _repo_files [changed|untracked|tracked]   paths of the repo, relative to the cwd (default tracked)
#   _repo_remotes                          the remotes
#   _repo_table <Mode|Source> <script>     the names and questions of the MODES / SOURCES table of
#                                          a script under $my_notes_path, read from its source

typeset -ga _repo_dir_options=(-C --repo --directory)

# REPLY = the repo dir; returns 1 outside a repo
_repo_dir() {
    local option
    local -i at
    REPLY=$PWD
    for option in $_repo_dir_options; do
        at=${words[(I)$option]}
        if (( at && at + 1 < CURRENT )); then
            REPLY=${${(Q)words[at+1]}/#\~/$HOME}
        else
            at=${words[(I)$option=*]}
            (( at && at < CURRENT )) && REPLY=${${(Q)words[at]#*=}/#\~/$HOME}
        fi
    done
    git -C $REPLY rev-parse --git-dir &>/dev/null
}

_repo_refs() {
    local REPLY kind
    _repo_dir || { _message 'ref (not in a git repo)'; return 1 }
    local -a globs=() refs
    (( $# )) || set -- heads remotes
    for kind in "$@"; do globs+=(refs/$kind); done
    refs=(${(f)"$(git -C $REPLY for-each-ref --sort=-committerdate --count=300 \
        --format='%(refname:short):%(committerdate:relative)  %(subject)' $globs 2>/dev/null)"})
    # origin/HEAD is only a pointer (its short name is the remote's)
    refs=(${${refs:#*/HEAD:*}:#[^/]#origin:*})
    _describe -V -t refs 'ref' refs
}

_repo_commits() {
    local REPLY
    _repo_dir || { _message 'commit (not in a git repo)'; return 1 }
    local -a commits
    commits=(${(f)"$(git -C $REPLY log -n ${1:-60} --format='%h:%s (%cr)' 2>/dev/null)"})
    _describe -V -t commits 'commit' commits
}

_repo_revs() {
    local -a heads=('HEAD:the current commit' 'HEAD~1:the commit before it')
    _describe -V -t heads 'HEAD' heads
    _repo_refs heads remotes tags
    _repo_commits 40
}

_repo_files() {
    local REPLY
    _repo_dir || { _files; return }
    local -a files git=(git -C $REPLY -c core.quotePath=false)
    case ${1:-tracked} in
        changed) files=(${(f)"$($git diff --name-only --relative HEAD 2>/dev/null)"}) ;;
        untracked) ;;
        *) _files; return ;;
    esac
    files+=(${(f)"$($git ls-files --others --directory --exclude-standard 2>/dev/null)"})
    if (( $#files )); then
        _wanted files expl "$1 file" compadd -f -- $files
    else
        _files
    fi
}

_repo_remotes() {
    local REPLY
    _repo_dir || return 1
    local -a remotes=(${(f)"$(git -C $REPLY remote 2>/dev/null)"})
    _wanted remotes expl 'remote' compadd -- $remotes
}

# The Mode("name", ... "question?") / Source("name", "question") entries: the question is the next
# string after the name's line for a Mode (its line holds the git command), on it for a Source
_repo_table_read() {
    local kind=$1 file=$2 line name= match mbegin mend
    reply=()
    for line in "${(@f)$(<$file)}"; do
        if [[ $line =~ "^    $kind\\(\"([^\"]+)\"(.*)\$" ]]; then
            name=$match[1]
            line=$match[2]
            [[ $kind == Mode ]] && continue
        fi
        [[ -n $name && $line =~ '"([^"]+)"' ]] || continue
        reply+=("${name//:/\\:}:$match[1]")
        name=
    done
}

# $2 is the script under $my_notes_path, for a line that runs its wrapper
_repo_table() {
    local -a reply
    local file=$words[1]
    [[ ${file:t} == ${2:t} ]] || file=$my_notes_path/$2
    [[ -r $file ]] || return 1
    custom_completion_cached "repo table $file" $file -- _repo_table_read $1 $file
    (( $#reply )) && _describe -V -t ${(L)1}s ${(L)1} reply
}
