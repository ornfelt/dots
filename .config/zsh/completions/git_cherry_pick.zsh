# git_cherry_pick.py ({my_notes_path}/scripts/files/git_scripts), .gcp: pick commits and
# cherry-pick them. The sources are read from its SOURCES table.
#
#   gcp.sh <Tab>                    the sources (remote, branch, reflog, ...), then revisions
#   gcp.sh branch -b <Tab>          the branches

_git_cherry_pick_first() {
    _repo_table Source scripts/files/git_scripts/git_cherry_pick.py
    _repo_refs heads remotes tags
}

_git_cherry_pick() {
    _arguments -S \
        '(-C --repo)'{-C+,--repo=}'[another repository]:repo:_files -/' \
        '(-s --source)'{-s+,--source=}'[the commits to offer]:source: _repo_table Source scripts/files/git_scripts/git_cherry_pick.py' \
        '(-r --rev)'{-r+,--rev=}'[source rev\: the revision or range (main..feature)]:rev:_repo_revs' \
        '(-b --branch)'{-b+,--branch=}'[source branch\: the branch]:branch: _repo_refs heads remotes' \
        '(-Q --query)'{-Q+,--query=}'[the initial search of the picker]:query:' \
        '(-a --all-candidates)'{-a,--all-candidates}'[every offered commit, no picker]' \
        '(-L --limit)'{-L+,--limit=}'[offer at most this many commits]:count:(50 300 1000)' \
        '--fetch[refresh the remote-tracking branches first]' \
        '--include-current[also the commits this branch has]' \
        '--skip-merges[no merge commits in the picker]' \
        '(-n --debug --dry-run --show-cmd)'{-n,--debug,--dry-run,--show-cmd}'[print the git command only]' \
        '--no-validate[do not check the commits first]' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        '(-q --quiet -v --verbose)'{-q,--quiet}'[no descriptions]' \
        '(-q --quiet -v --verbose)'{-v,--verbose}'[force the descriptions on]' \
        '--picker=[the picker]:picker:((fzf\:"fzf (the default)" python\:"the built-in one" auto\:"fzf when installed"))' \
        '--no-preview[no fzf preview window]' \
        '--preview-mode=[what the preview shows]:mode:((full\:"the diffstat and the patch (the default)" stat\:"the diffstat" patch\:"the patch"))' \
        '--separate[one git command per commit]' \
        '(-m --mainline)'{-m+,--mainline=}'[a merge commit\: the parent to keep]:parent:(1 2)' \
        '--record-origin[note the original commit in the message (-x)]' \
        '--edit[edit the commit message]' \
        '--no-commit[apply without committing]' \
        '--signoff[add a Signed-off-by line]' \
        '--ff[fast forward when possible]' \
        '--allow-empty[do not stop on an empty commit]' \
        '--keep-redundant[keep commits that are already applied]' \
        '(--theirs)--ours[conflicts\: this branch wins]' \
        '(--ours)--theirs[conflicts\: the picked commit wins]' \
        '*'{-X+,--strategy-option=}'[an option for the merge strategy]:strategy option:(ours theirs ignore-space-change ignore-all-space patience)' \
        '*'{-x+,--git-arg=}'[an extra raw argument for git]:git argument:' \
        '(- *)--continue[go on after solving the conflicts]' \
        '(- *)--abort[cancel the cherry-pick in progress]' \
        '(- *)--skip[skip the current commit]' \
        '(- *)--quit[forget the cherry-pick, keep the changes]' \
        '--no-pager[never use the git pager]' \
        '--no-color[no ANSI colors]' \
        '--list-sources[print the source names]' \
        '(- *)--version[print the version]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:source or revision:_git_cherry_pick_first' \
        '*:revision:_repo_revs'
}

custom_completion_script _git_cherry_pick my_scripts/2025/gcp.sh git_scripts/git_cherry_pick.py
