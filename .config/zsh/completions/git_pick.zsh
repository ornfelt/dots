# git_pick.py ({my_notes_path}/scripts/files/git_scripts), .gp: pick files, run a git operation on
# them. The modes are read from its MODES table.
#
#   git_pick.sh <Tab>               the modes (diff, log, blame, ...), then files
#   git_pick.sh show -r <Tab>       HEAD, branches, tags, commits

_git_pick_first() {
    _repo_table Mode scripts/files/git_scripts/git_pick.py
    _repo_files changed
}

# The files of a mode: any file for the ones that read the history, else the changed ones
_git_pick_files() {
    if (( ${words[(I)(log|l|log-patch|lp|logp|blame|b|annotate|show|cat|ls-files|ls|restore-source)]} )); then
        _files
    else
        _repo_files changed
    fi
}

_git_pick() {
    _arguments -S \
        '(-C --repo)'{-C+,--repo=}'[another repository]:repo:_files -/' \
        '*'{-P+,--path=}'[a path, as the positional]:path:_files' \
        '(-r --rev)'{-r+,--rev=}'[the revision to diff / show / restore from]:rev:_repo_revs' \
        '(-a --all)'{-a,--all}'[every candidate file, no file picker]' \
        '(-Q --query)'{-Q+,--query=}'[the initial search of the picker]:query:' \
        '(-o --output)'{-o+,--output=}'[write the output of the command to a file]:output:_files' \
        '--append[append to the output file]' \
        '(-n --debug --dry-run)'{-n,--debug,--dry-run}'[print the git command only]' \
        '(-q --quiet -v --verbose)'{-q,--quiet}'[no descriptions]' \
        '(-q --quiet -v --verbose)'{-v,--verbose}'[force the descriptions on]' \
        '(-y --yes)'{-y,--yes}'[no confirmation for a destructive operation]' \
        '--picker=[the picker]:picker:((fzf\:"fzf (the default)" python\:"the built-in one" auto\:"fzf when installed"))' \
        '--no-preview[no fzf preview window]' \
        '--restore-mode=[what restore touches]:mode:((auto\:"decided from the files (the default)" worktree\:"the working tree" staged\:"the index" both\:"both"))' \
        '--limit=[at most this many commits (0 = all)]:count:(0 10 20 50)' \
        '--follow[the history across renames]' \
        '--stat[a summary instead of the full diff]' \
        '(-d --dirs)'{-d,--dirs}'[clean\: untracked dirs too]' \
        '(-m --message)'{-m+,--message=}'[the message of the stash]:message:' \
        '*'{-x+,--git-arg=}'[an extra raw argument for git (-x=--oneline)]:git argument:' \
        '--no-pager[never use the git pager]' \
        '--no-color[no ANSI colors]' \
        '--list-modes[print the mode names]' \
        '(- *)--version[print the version]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:mode or file:_git_pick_first' \
        '*:file:_git_pick_files'
}

custom_completion_script _git_pick my_scripts/2025/git_pick.sh git_scripts/git_pick.py
