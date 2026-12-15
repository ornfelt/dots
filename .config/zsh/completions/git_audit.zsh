# {my_notes_path}/scripts/git_audit: audit_diff_commit_info.py (.audit_diff_commit_info) writes commit
# notes for the files of a diff, audit_diff_restore.py (.audit_diff_restore) rebuilds the files from
# them, module_sync_audit.py (module_sync.sh) checks out modules that fit their core repo,
# git_branch_audit.py diffs a branch from where it started. A switch that is on by default is
# offered as its --no- form.
#
#   audit_diff_commit_info.sh <Tab>  the diff files

_audit_diff_commit_info() {
    _arguments \
        '--output-dir=[the output dir (default\: the name of the diff)]:dir:_files -/' \
        '--short-commit[abbreviated commit ids]' \
        '--verbose[extra path information]' \
        '--no-color[no ANSI colors]' \
        '--debug[dry run\: show what would be written]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:diff (default changes.diff):_files -g "*.(diff|patch)"'
}

_audit_diff_restore() {
    _arguments \
        '--repo-url=[the full repository url]:url:_urls' \
        '(-p --project)'{-p+,--project=}'[the project, added to --base-url]:project:' \
        '--base-url=[the git base url of --project]:url:_urls' \
        '--audit-root=[the dir of the audit clones]:dir:_files -/' \
        '--repo-dir=[use this clone]:clone:_files -/' \
        '--diff=[the diff (default\: the one next to the changes dir)]:diff:_files -g "*.(diff|patch)"' \
        '--output-dir=[the output dir]:dir:_files -/' \
        '--apply-diff[also apply the diff to the restored files]' \
        '--no-fetch[do not fetch origin first]' \
        '--no-verify[do not check the files against the diff]' \
        '--force[apply the diff even when files are missing]' \
        '--verbose[print the git commands]' \
        '--no-color[no ANSI colors]' \
        '--debug[dry run\: show the plan]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:changes dir (default changes):_files -/'
}

_module_sync_audit() {
    _arguments \
        '(-p --path 1)'{-p+,--path=}'[the repository, as the positional]:repo:_files -/' \
        '(-a --all)'{-a,--all}'[every configured repository on this machine]' \
        '(- *)'{-l,--list}'[print the configured repositories and modules]' \
        '--base-ref=[the core ref to compare with (default HEAD)]:ref: _repo_refs heads remotes tags' \
        '--ref=[the module ref to take commits from]:ref:' \
        '--fetch[git fetch --prune in each module first]' \
        '(-y --yes -c --check-only)'{-y,--yes}'[check out the recommended commit without asking]' \
        '(-y --yes -c --check-only)'{-c,--check-only}'[report only (exit code 2 when out of sync)]' \
        '--force[also when the module has local changes]' \
        '--author-date[compare author dates, not committer dates]' \
        '(-v --verbose)'{-v,--verbose}'[print every git command]' \
        '--debug[dry run\: print the checkout command]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-p --path)1:repo (default the cwd):_files -/'
}

_git_branch_audit() {
    _arguments \
        '(-p --project)'{-p+,--project=}'[the project]:project:' \
        '(-b --branch)'{-b+,--branch=}'[the branch to audit]:branch:' \
        '--base-url=[the git base url]:url:_urls' \
        '--audit-root=[the dir of the audit clones]:dir:_files -/' \
        '--output-dir=[the dir of the diffs]:dir:_files -/' \
        '--base-branch=[the branch to compare with (default origin/HEAD)]:branch:(main master develop)' \
        '--strategy=[how the start of the branch is found]:strategy:((first-parent\:"the first parents (the default)" date\:"by date, a guess"))' \
        '--debug[print the git commands, run none]' \
        '(- *)'{-h,--help}'[print the help]'
}

custom_completion_script _audit_diff_commit_info my_scripts/2025/audit_diff_commit_info.sh git_audit/audit_diff_commit_info.py
custom_completion_script _audit_diff_restore my_scripts/2025/audit_diff_restore.sh git_audit/audit_diff_restore.py
custom_completion_script _module_sync_audit my_scripts/2025/module_sync.sh git_audit/module_sync_audit.py
custom_completion_script _git_branch_audit git_audit/git_branch_audit.py
