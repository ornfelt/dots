# restore_ws_only.py ({my_notes_path}/scripts/files/git_scripts), .gr: restore the files whose only
# change is whitespace.
#
#   restore_ws_only.sh --level <Tab>

_restore_ws_only() {
    _arguments \
        '*'{-p+,--path=}'[limit the scan to a file or dir, as the positional]:path: _repo_files changed' \
        '(-C --repo)'{-C+,--repo=}'[the repository (default the cwd one)]:repo:_files -/' \
        '(-n --dry-run)'{-n,--dry-run}'[report only, never restore]' \
        '--level=[what counts as whitespace]:level:((eol\:"line endings and trailing space (the default)" space\:"also runs of spaces" all\:"every whitespace character"))' \
        '--ignore-blank-lines[added / removed blank lines count as whitespace]' \
        '--source=[compare with and restore from this revision, not the index]:rev:_repo_revs' \
        '--allow-staged[also files with staged changes]' \
        '--chunk=[paths per git restore call]:count:(50 100 500)' \
        '(-i --interactive)'{-i,--interactive}'[ask before restoring]' \
        '--keep-temp[keep the temp dir with the repo copies]' \
        '(-v --verbose)'{-v,--verbose}'[details per file]' \
        '--debug[print every git command, run no changing one]' \
        '--no-color[no ANSI colors]' \
        '(- *)'{-h,--help}'[print the help]' \
        '*:path: _repo_files changed'
}

custom_completion_script _restore_ws_only my_scripts/2025/restore_ws_only.sh git_scripts/restore_ws_only.py
