# Git searches in {my_notes_path}/scripts: gs.sh (.gs) the history, gb.sh (.gb) the branches,
# git_diff.sh (.git_diff) a filtered diff. They read a value only from the next word.
#
#   gs.sh blame -f <Tab>            the files
#   gb.sh ahead --base <Tab>        the branches

typeset -ga _git_history_dates=('1 day ago' '1 week ago' '1 month ago' '3 months ago' '1 year ago')

_git_history_date() {
    _wanted dates expl 'date (yyyy-mm-dd, "3 weeks ago")' compadd -- $_git_history_dates
}

_gs() {
    _arguments \
        '(-f --files)'{-f,--files}'[file names or globs, comma separated]:files:_sequence _files' \
        '(-e -x --ext)'{-e,-x,--ext}'[extensions, comma separated]:extensions:_sequence compadd - c cpp cs go h java js lua md ps1 py rs sh ts txt zsh' \
        '(-n --count --all)'{-n,--count}'[how many results]:count:(5 10 20 50 100)' \
        '(-n --count)--all[every result]' \
        '(-p --pattern)'{-p,--pattern}'[the regex of searchcode / searchmsg]:pattern:' \
        '--string-match[searchcode\: commits that change the number of matches (git -S)]' \
        '(-o --out)'{-o,--out}'[write the results to a file]:output:_files' \
        '--dry-run[print the git commands only]' \
        '(-b --branch)'{-b,--branch}'[only this branch or ref]:ref: _repo_refs heads remotes tags' \
        '--author[only commits of this author]:author:' \
        '--since[only commits after this date]:date:_git_history_date' \
        '--until[only commits before this date]:date:_git_history_date' \
        '--no-recurse[bare file names match in the repo root only]' \
        '--merges[merge commits too]' \
        '--follow[follow renames (one file)]' \
        '--no-root[stay in the current dir]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:action:((latest\:"the newest commits of the files" first\:"the oldest commits of the files" created\:"when the files were added" dump\:"commits with their patches, to a file" searchcode\:"commits whose diff matches --pattern" searchmsg\:"commits whose message matches --pattern" blame\:"git blame" authors\:"who changed the files most" stats\:"insertions and deletions per commit" refs\:"branches and tags with changes to the files" help\:"print the help"))'
}

_gb() {
    _arguments \
        '(-p --pattern)'{-p,--pattern}'[search\: the pattern, info\: the branch]:pattern: _repo_refs heads remotes' \
        '(-s --scope)'{-s,--scope}'[which branches]:scope:((all\:"local and remote (the default)" local\:"local branches" remote\:"remote branches"))' \
        '(-n --count --all)'{-n,--count}'[how many results]:count:(5 10 20 50)' \
        '(-n --count)--all[every result]' \
        '(-b --branch)'{-b,--branch}'[info\: the branch]:branch: _repo_refs heads remotes' \
        '--base[merged, unmerged, ahead\: compare with this branch]:base: _repo_refs heads remotes tags' \
        '--author[only this author (mine\: instead of you)]:author:' \
        '--since[only commits after this date (active\: the window)]:date:_git_history_date' \
        '--until[only commits before this date]:date:_git_history_date' \
        '--stale-days[stale\: days without a commit]:days:(30 60 90 180)' \
        '(-o --out)'{-o,--out}'[write the results to a file]:output:_files' \
        '--dry-run[print the git commands only]' \
        '--show-hash[the commit hashes too]' \
        '--no-root[stay in the current dir]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:action:((recent\:"by the newest commit (the default)" oldest\:"by the oldest last commit" active\:"by commits since --since" mine\:"whose last commit is yours" merged\:"merged into --base" unmerged\:"not merged into --base" stale\:"no commit for --stale-days" ahead\:"by commits ahead of --base" search\:"by name, with -p" info\:"one branch" gone\:"local branches whose remote one is gone" help\:"print the help"))'
}

_git_diff_sh() {
    _arguments \
        '(-n --commits)'{-n,--commits}'[compare with this many commits ago]:count:(1 2 3 5 10)' \
        '(-b --branch)'{-b,--branch}'[compare with this branch]:branch: _repo_refs heads remotes' \
        '--ref[compare with this commit or tag]:ref:_repo_revs' \
        '--since[compare with the state at this date]:date:_git_history_date' \
        '--merge-base[only what changed since the branch point]' \
        '(-s --source)'{-s,--source}'[what is compared]:source:((working\:"the working tree (the default)" head\:"the committed state" staged\:"the index"))' \
        '(-R --use-remote)'{-R,--use-remote}'[the branch of the remote]' \
        '--remote[this remote (with -R)]:remote:_repo_remotes' \
        '(-u --include-untracked)'{-u,--include-untracked}'[untracked files as new files]' \
        '--case-sensitive[match the filters case sensitively]' \
        '(-e --ext)'{-e,--ext}'[only these extensions, comma separated]:extensions:_sequence compadd - .c .cpp .cs .go .h .java .js .json .lua .md .ps1 .py .rs .sh .ts .zsh' \
        '(-f --files)'{-f,--files}'[only these files, comma separated]:files:_sequence _files' \
        '(-g --pattern)'{-g,--pattern}'[only paths that match this regex]:regex:' \
        '(-x --exclude)'{-x,--exclude}'[not these patterns, comma separated]:patterns:' \
        '(-o --out-file)'{-o,--out-file}'[write the diff to a file]:output:_files' \
        '(-m --format)'{-m,--format}'[the format]:format:((patch\:"the diff (the default)" stat\:"a summary per file" nameonly\:"the file names" namestatus\:"the names and their status" shortstat\:"one line" numstat\:"the line counts"))' \
        '(-c --context)'{-c,--context}'[context lines]:lines:(0 3 10 50)' \
        '(-w --ignore-whitespace)'{-w,--ignore-whitespace}'[ignore whitespace]' \
        '--ignore-blank-lines[ignore blank lines]' \
        '--no-renames[no rename detection]' \
        '--minimal[the smallest possible diff]' \
        '(-p --print-cmd)'{-p,--print-cmd}'[print the git command only]' \
        '(-d --dry-run)'{-d,--dry-run}'[list the files only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:repo:_files -/'
}

custom_completion_script _gs my_scripts/2025/gs.sh git_helper/gs.sh
custom_completion_script _gb my_scripts/2025/gb.sh git_branches/gb.sh
custom_completion_script _git_diff_sh my_scripts/2025/git_diff.sh git_diff/git_diff.sh
