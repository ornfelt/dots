# git_checkout.py ({my_notes_path}/scripts/files/git_scripts), .gc: pick a branch and switch to
# it. The sources are read from its SOURCES table. --preview-ref is the fzf preview's own.
#
#   gc.sh <Tab>                     the sources (local, remote, recent, ...) and the branches
#   gc.sh origin/dev --create <Tab> the names in use, to start a new one from

_git_checkout_first() {
    _repo_table Source scripts/files/git_scripts/git_checkout.py
    local -a previous=('-:the branch you came from')
    _describe -t previous 'previous' previous
    _repo_refs heads remotes
}

_git_checkout() {
    _arguments -S \
        '(-C --repo)'{-C+,--repo=}'[another repository]:repo:_files -/' \
        '(-b --branch)'{-b+,--branch=}'[the branch, as the positional]:branch: _repo_refs heads remotes tags' \
        '(-s --source)'{-s+,--source=}'[the branches to offer]:source: _repo_table Source scripts/files/git_scripts/git_checkout.py' \
        '--tool=[the git command]:tool:((auto\:"switch when git has it (the default)" switch\:"git switch" checkout\:"git checkout"))' \
        '(-c --create)'{-c+,--create=}'[create this branch, at the picked one]:new branch: _repo_refs heads' \
        '--detach[no local branch, a detached HEAD]' \
        '(--no-track)--track[set the upstream of the new branch]' \
        '(--track)--no-track[no upstream for the new branch]' \
        '(--stash -f --force)--merge[carry the uncommitted changes over]' \
        '(--merge -f --force)--stash[stash the uncommitted changes first]' \
        '(--merge --stash -f --force)'{-f,--force}'[throw the uncommitted changes away]' \
        '--fetch[refresh the remote-tracking branches first]' \
        '--pull[fast forward the branch after switching]' \
        '(-Q --query)'{-Q+,--query=}'[the initial search of the picker]:query:' \
        '--picker=[the picker]:picker:((fzf\:"fzf (the default)" python\:"the built-in one" auto\:"fzf when installed"))' \
        '--no-preview[no fzf preview window]' \
        '--preview-mode=[what the preview shows]:mode:((full\:"the commits and the files (the default)" log\:"the commits" diff\:"the files that differ from HEAD"))' \
        '--preview-log=[commits in the preview]:count:(15 30 50)' \
        '--sort=[the order of the branches]:order:((date\:"newest first (the default)" name\:"by name"))' \
        '--limit=[at most this many branches (0 = all)]:count:(0 20 50 100)' \
        '--only-reflog[only branches of the HEAD reflog]' \
        '(-n --debug --dry-run --show-cmd)'{-n,--debug,--dry-run,--show-cmd}'[print the git command only]' \
        '(-q --quiet -v --verbose)'{-q,--quiet}'[no descriptions]' \
        '(-q --quiet -v --verbose)'{-v,--verbose}'[force the descriptions on]' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        '--no-check[skip the preflight checks]' \
        '*'{-x+,--git-arg=}'[an extra raw argument for git (-x=--no-guess)]:git argument:' \
        '--no-pager[never use the git pager]' \
        '--no-color[no ANSI colors]' \
        '--list-branches[print the branch names]' \
        '--list-sources[print the source names]' \
        '(- *)--version[print the version]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:source or branch:_git_checkout_first' \
        '2:branch: _repo_refs heads remotes tags'
}

custom_completion_script _git_checkout my_scripts/2025/gc.sh git_scripts/git_checkout.py
