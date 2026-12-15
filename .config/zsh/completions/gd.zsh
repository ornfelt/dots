# git_diff.py ({my_notes_path}/scripts/files/git_scripts), .gd: pick commits or branches, write
# their diff to a file. The modes are read from its MODES table. (.git_diff is another script:
# git_diff.zsh.)
#
#   gd.sh <Tab>                     the modes (range, since, worktree, branch)
#   gd.sh range <Tab>               the start commit, then the end

_gd_rev() {
    if (( ${words[(I)(branch|branches|b|compare)]} )); then
        _repo_refs heads remotes tags
    else
        _repo_revs
    fi
}

_gd() {
    _arguments -S \
        '(-C --repo)'{-C+,--repo=}'[another repository]:repo:_files -/' \
        '(-b --branch)'{-b+,--branch=}'[the branch whose commits are listed]:branch: _repo_refs heads remotes' \
        '(-s --start)'{-s+,--start=}'[the first commit (or branch)]:start:_gd_rev' \
        '(-e --end)'{-e+,--end=}'[the last commit (or branch)]:end:_gd_rev' \
        '(-i --include --no-include)'{-i,--include}'[both ends are part of the diff]' \
        '(-i --include --no-include)--no-include[neither end is part of the diff]' \
        '(--no-include-start)--include-start[the start commit is part of the diff]' \
        '(--include-start)--no-include-start[the start commit is not part of it]' \
        '(--no-include-end)--include-end[the end commit is part of the diff]' \
        '(--include-end)--no-include-end[the end commit is not part of it]' \
        '(-o --output)'{-o+,--output=}'[the diff file]:output:_files -g "*.(diff|patch)"' \
        '--out-dir=[the dir of the diff file]:dir:_files -/' \
        '--append[append to the output file]' \
        '--stdout[print the diff, no file]' \
        '--source=[the refs of the branch picker]:source:((all\:"local and remote (the default)" local\:"local branches" remote\:"remote-tracking branches" tag\:"tags"))' \
        '--fetch[refresh the remote-tracking branches first]' \
        '(-L --limit)'{-L+,--limit=}'[offer at most this many commits]:count:(80 500 2000)' \
        '(--skip-merges --no-merges)'{--skip-merges,--no-merges}'[no merge commits in the picker]' \
        '(-Q --query)'{-Q+,--query=}'[the initial search of the picker]:query:' \
        '*'{-P+,--path=}'[limit the diff to a path]:path:_files' \
        '--merge-base[mode branch\: from the common ancestor (three dots)]' \
        '--stat[a summary instead of the patch]' \
        '--name-only[only the file names]' \
        '--name-status[the file names and their status]' \
        '*'{-x+,--git-arg=}'[an extra raw argument for git (-x=--ignore-all-space)]:git argument:' \
        '(-n --debug --dry-run --show-cmd)'{-n,--debug,--dry-run,--show-cmd}'[print the git command only]' \
        '(-q --quiet -v --verbose)'{-q,--quiet}'[no descriptions]' \
        '(-q --quiet -v --verbose)'{-v,--verbose}'[force the descriptions on]' \
        '(-y --yes)'{-y,--yes}'[overwrite the diff file without asking]' \
        '--picker=[the picker]:picker:((fzf\:"fzf (the default)" python\:"the built-in one" auto\:"fzf when installed"))' \
        '--no-preview[no fzf preview window]' \
        '--preview-mode=[what the preview shows]:mode:(full stat patch)' \
        '--no-swap[keep start and end as given]' \
        '--no-pager[never use the git pager]' \
        '--no-color[no ANSI colors]' \
        '--list-modes[print the mode names]' \
        '(- *)--version[print the version]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:mode: _repo_table Mode scripts/files/git_scripts/git_diff.py' \
        '2:start:_gd_rev' \
        '3:end:_gd_rev'
}

custom_completion_script _gd my_scripts/2025/gd.sh git_scripts/git_diff.py
