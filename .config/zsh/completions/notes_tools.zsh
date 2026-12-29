# Single tools of {my_notes_path}/scripts: compare_bookmarks.py, merge_passwords.py,
# files/generate_files_json.py and validate_files_json.py, files/git_patching.py,
# files/generate_patches.sh, files/git_scripts/git_revert_author.py,
# process_restarter/process_restarter.py and screen_color_monitor.py,
# replace/py/generate_test_fixtures.py, vim/md_commit_check.py and md_commit_stamp.py (and their
# wezterm wrappers wes/wezterm_md_check.py and wezterm_md_stamp.py), vim/test_nvim_branch.py (builds and
# tests a branch of the neovim checkout for a PR), vim/test_nvim_servers.py (the nvim server setup with the
# installed nvim, the fork and rim), vim/compare_nvim_functests.py (neovim's functional tests on the fork and
# rim), disk/disk_cleanup.py (what can be deleted to free disk space), replace*.sh, setup/setup*.sh.
#
#   git_revert_author.py -a <Tab>          the authors of the repo
#   process_restarter.py -p <Tab>          the running processes
#   md_commit_check.py --file <Tab>        the lua files of the nvim config (windows_dots)
#   md_commit_check.py --rev <Tab>         the recent commits of the nvim config (frozen notes)
#   wezterm_md_check.py --file <Tab>       the lua files of the wezterm config (windows_dots)
#   test_nvim_branch.py <Tab>              the branches of the neovim checkout, then its spec files
#   test_nvim_branch.py --old <Tab>        Vim's own tests in the checkout
#   test_nvim_servers.py --only <Tab>      the steps of the test
#   compare_nvim_functests.py <Tab>        the dirs and spec files of test/functional
#   disk_cleanup.py --cmds <Tab>           the groups whose delete commands it prints

_disk_cleanup() {
    _arguments \
        '*--path=[where to look for build dirs, as the positionals]:dir:_files -/' \
        '--only=[only these parts, comma separated]:parts: _sequence compadd - caches builds clones' \
        '--min-size=[leave out smaller dirs]:MB:(20 50 100 500 1000)' \
        '--stale-days=[a build is old from this age, with --stale-commits]:days:(7 14 30)' \
        '--stale-commits=[... and this many commits since]:commits:(10 20 50)' \
        '--old-days=[old from this age with any commit since]:days:(30 45 90)' \
        '--big=[also the biggest other dirs in the home dir]:count:(10 20 40)' \
        '--cmds=[print the delete commands of these groups instead]::groups: _sequence compadd - recommended more look' \
        '--json[print every row as json]' \
        '--show-cmd[print shell commands for the raw sizes only]' \
        $_py_help_spec '*:only below this dir:_files -/'
}

_compare_bookmarks() {
    _arguments \
        '*--path=[a file or dir to compare, as the positionals]:path:_files' \
        '(-b --base)'{-b+,--base=}'[the base (default the bookmarks in my_notes)]:html file:_files -g "*.html(-.)"' \
        '(-o --out)'{-o+,--out=}'[write the base with the missing urls here]:file:_files -g "*.html(-.)"' \
        '--no-recursive[not the subdirs]' \
        '--case-sensitive[compare urls and folders exactly]' \
        '--exact-urls[a trailing / makes another url]' \
        '(-v --verbose)'{-v,--verbose}'[list changed titles too]' \
        $_py_help_spec '*:bookmarks file or dir:_files'
}

_merge_passwords() {
    _arguments \
        '*--path=[a file or dir to read, as the positionals]:path:_files' \
        '--no-extra[not the files named in the script]' \
        '--no-recursive[not the subdirs]' \
        '(-f --format)'{-f+,--format=}'[the browser the output is for]:format:(chrome edge firefox)' \
        '(-o --out)'{-o+,--out=}'[the output file]:csv file:_files -g "*.csv(-.)"' \
        '(-n --dry-run)'{-n,--dry-run}'[report only]' \
        '--case-sensitive[compare the user names exactly]' \
        '--show-passwords[print the passwords of a conflict]' \
        '(-v --verbose)'{-v,--verbose}'[print what happens to every row]' \
        $_py_help_spec '*:csv file or dir:_files'
}

_generate_files_json() {
    _arguments \
        '(-s --source 1)'{-s+,--source=}'[the files.txt, as the positional]:files.txt:_files -g "*.txt(-.)"' \
        '(-o --output)'{-o+,--output=}'[the files.json to write]:files.json:_files -g "*.json(-.)"' \
        '(-n --dry-run)'{-n,--dry-run}'[print the json only]' \
        '(-f --force)'{-f,--force}'[overwrite without asking]' \
        '--reset-dates[today for every entry]' \
        '--skip-missing[drop files that are not on this pc]' \
        '(-v --verbose)'{-v,--verbose}'[print every rewritten line]' \
        '--no-color[no colors]' \
        $_py_help_spec '(-s --source)1:files.txt:_files -g "*.txt(-.)"'
}

_validate_files_json() {
    _arguments \
        '(-p --path 1)'{-p+,--path=}'[the files.json, as the positional]:files.json:_files -g "*.json(-.)"' \
        '--no-existence-check[no warnings about files that are not on this pc]' \
        '--strict[a warning is an error]' \
        '(-q --quiet)'{-q,--quiet}'[the summary only]' \
        '(-d --debug)'{-d,--debug}'[print what every entry expands to]' \
        '--no-color[no colors]' \
        $_py_help_spec '(-p --path)1:files.json:_files -g "*.json(-.)"'
}

_git_patching() {
    _arguments '1:verbose:((1\:"print more"))'
}

_generate_patches() {
    _arguments '1:repo:_files -/'
}

_git_revert_authors() {
    local REPLY
    local -a _repo_dir_options=(-r --repo)
    _repo_dir || return 1
    _wanted authors expl 'author' compadd -- ${(fu)"$(git -C $REPLY log -n 3000 --format=%an 2>/dev/null)"}
}

_git_revert_refs() {
    local -a _repo_dir_options=(-r --repo)
    _repo_refs heads remotes
}

_git_revert_author() {
    _arguments \
        '(-r --repo 1)'{-r+,--repo=}'[the repo, as the positional]:repo:_files -/' \
        '(-a --author)'{-a+,--author=}'[whose commits]:author:_git_revert_authors' \
        '(-s --since)'{-s+,--since=}'[how far back]:date:("1 week ago" "1 month ago" "3 months ago")' \
        '(-u --until)'{-u+,--until=}'[up to]:date:(yesterday "1 week ago")' \
        '--rev=[the branch to look at (default HEAD)]:ref:_git_revert_refs' \
        '--include-merges[merge commits too]' \
        '--oldest-first[revert the oldest first]' \
        '(-l --list-only)'{-l,--list-only}'[list the commits only]' \
        '(-b --branch)'{-b+,--branch=}'[make and use this branch first]:new branch:' \
        '--squash[one commit for all reverts]' \
        '(-m --message)'{-m+,--message=}'[the message of --squash]:message:' \
        '--no-check-overlap[do not look for later commits on the same files]' \
        '--allow-dirty[go on with a dirty tree]' \
        '(-y --yes)'{-y,--yes}'[no confirmation]' \
        '(-d --debug)'{-d,--debug}'[print the git commands only]' \
        $_py_help_spec '(-r --repo)1:repo:_files -/'
}

_process_restarter() {
    _arguments \
        '--list[list the running processes]' \
        '(-f --filter)'{-f+,--filter=}'[with --list\: names with this in them]:text:' \
        '(-p --process)'{-p+,--process=}'[the process (default firefox)]:process:_proc_stats_names' \
        '(-l --launch-cmd)'{-l+,--launch-cmd=}'[the command that starts it again]:command:_command_names -e' \
        '(-i --interval)'{-i+,--interval=}'[between two restarts]:seconds:(1800 3600 7200)' \
        '(-d --restart-delay)'{-d+,--restart-delay=}'[between the kill and the start]:seconds:(5 10 15)' \
        '--no-immediate[wait one interval first]' \
        $_py_help_spec
}

_screen_color_monitor() {
    _arguments \
        '--color=[the color to look for]:R,G,B or #RRGGBB:(255,255,255 0,0,0 "#FFFFFF" "#000000")' \
        '--tolerance=[per channel]:0-255:(5 10 30)' \
        '--threshold=[this share of the pixels must match]:percent:(80 90 99)' \
        '--interval=[between two checks]:seconds:(60 300)' \
        '--monitor=[which monitor]:index:((0\:"all of them" 1\:"the first (the default)" 2\:"the second"))' \
        '--sample-step=[look at every Nth pixel]:step:(1 4 8)' \
        '--command=[run this when it matches]:command:' \
        '--oneshot[check once, exit code 0 when it matches]' \
        $_py_help_spec
}

_generate_test_fixtures() {
    _arguments '--seed=[the seed of the filler words]:seed:(42)' \
        '(-y --yes)'{-y,--yes}'[overwrite without asking]' $_py_help_spec
}

# The config the script is about: wezterm for the wezterm_md_* wrappers, else nvim
_md_commit_config() {
    [[ ${words[1]:t} == wezterm_md_* ]] && print -r -- wezterm || print -r -- nvim
}

# --file: the lua files of the scripts' default source, {ps_profile_path}/<config> or else the
# windows_dots clone under {code_root_dir}
_md_commit_source_dir() {
    local config=$(_md_commit_config)
    local dir=${ps_profile_path:+$ps_profile_path/$config}
    print -r -- ${dir:-$code_root_dir/dev/x/windows_dots/$config}
}

_md_commit_files() {
    _files -W "$(_md_commit_source_dir)" -g '*.lua(-.)'
}

# --rev: the last commits of the config, newest first, with date and subject
_md_commit_revs() {
    local -a revs=(${(f)"$(git -C "$(_md_commit_source_dir)" log -n 30 --format='%h:%ad %s' --date=short -- . 2>/dev/null)"})
    _describe -V -t commits "commit of the $(_md_commit_config) config" revs
}

# --<name> and --no-<name> per switch: <name>:<what it does>
_md_commit_scripts() {
    local entry name
    local -a specs=() switches=(
        'short-commit:the short commit id' 'verbose:a line for every file'
        'color:colored output (on by default)' 'debug:print what would be written only'
    )
    [[ ${words[1]:t} == (md_commit|wezterm_md)_check.py ]] && switches+=(
        'only-outdated:only the outdated and missing notes' 'force-update:stamp the outdated notes again'
        'create-missing:create the missing notes (on by default)'
    )
    for entry in $switches; do
        name=${entry%%:*}
        specs+=("(--no-$name)--${name}[${entry#*:}]" "(--$name)--no-${name}[off\: ${entry#*:}]")
    done
    _arguments $specs \
        '(1)--nvim-dir=[the config (nvim or wezterm), as the positional]:dir:_files -/' \
        '--notes-dir=[the dir of the notes]:dir:_files -/' \
        '*--file=[only this lua file or its note (repeatable)]:lua file:_md_commit_files' \
        '--rev=[the lua files and their commits as of this commit (frozen notes)]:commit:_md_commit_revs' \
        $_py_help_spec '(--nvim-dir)1:config dir:_files -/'
}

# The checkout's own branches, newest first, with their last commit
_nvim_checkout_branches() {
    local -a heads=(${(f)"$(git -C $code_root_dir/dev/c/neovim for-each-ref --sort=-committerdate --format='%(refname:short):%(contents:subject)' refs/heads 2>/dev/null)"})
    _describe -V -t branches 'branch of the neovim checkout' heads
}

_test_nvim_branch() {
    local repo=$code_root_dir/dev/c/neovim
    _arguments \
        '(1)--branch=[the branch or commit, as the first positional]:branch:_nvim_checkout_branches' \
        '--repo=[another neovim checkout]:dir:_files -/' \
        '--base=[what the branch is based on]:base:(upstream/master upstream/release-0.13 origin/master)' \
        "*--old=[one of Vim's own tests, run with the fix]:Vim test:_files -W $repo/test/old/testdir -g 'test_*.vim(-.)'" \
        '--filter=[only the tests whose name matches this Lua pattern]:pattern:' \
        '--no-base[skip the run without the fix]' \
        '--no-lint[skip the linters]' \
        '--stylua=[the stylua to check the Lua files with]:stylua:_files' \
        '--work-dir=[where the clone and its build are kept]:dir:_files -/' \
        '--jobs=[parallel build jobs]:jobs:(4 8 12)' \
        '--show-cmd[print the shell commands instead of running them]' \
        '--cmd-shell=[the shell --show-cmd prints for]:shell:(powershell bash)' \
        $_py_help_spec '(--branch)1:branch:_nvim_checkout_branches' \
        "*:spec file:_files -W $repo -g '*_spec.lua(-.)'"
}

# The steps, as the script itself lists them
_nvim_server_steps() {
    local -a steps=(${(f)"$(python3 $my_notes_path/scripts/vim/test_nvim_servers.py --list 2>/dev/null)"})
    _describe -V -t steps 'step' steps
}

_test_nvim_servers() {
    _arguments \
        '*'{-o+,--only=}'[only the steps with this in their name (repeatable)]:step:_nvim_server_steps' \
        '(-c --config)'{-c+,--config=}'[the nvim config to use]:dir:_files -/' \
        '(-z --zshrc)'{-z+,--zshrc=}'[where the server functions are]:file:_files' \
        '(-k --keep)'{-k,--keep}"[keep the last variant's scratch dirs]" \
        '(-f --full-diff)'{-f,--full-diff}'[print all lines that differ]' \
        '(-l --list)'{-l,--list}'[print the names of the steps]' \
        '(-n --show-cmd)'{-n,--show-cmd}'[print commands to do it by hand instead]' \
        $_py_help_spec '*:nvim (the first is compared with):(system fork rim)'
}

# The dirs of test/functional and its spec files, by their path below it
_nvim_functional_specs() {
    local dir=$code_root_dir/dev/c/neovim/test/functional
    local -a specs=($dir/**/*_spec.lua(N))
    specs=(${specs#$dir/})
    _multi_parts / specs
}

_compare_nvim_functests() {
    _arguments \
        '(-b --base)'{-b+,--base=}'[the nvim to compare with (default the fork)]:nvim:_files' \
        '(-o --other)'{-o+,--other=}'[the nvim to test (default rim)]:nvim:_files' \
        '(-j --jobs)'{-j+,--jobs=}'[spec files at a time]:jobs:(4 8 12)' \
        '(-r --reruns)'{-r+,--reruns=}'[how often a file whose results differ runs again]:times:(1 3 5)' \
        '(-c --show-common)'{-c,--show-common}'[list the tests that fail with both too]' \
        '(-n --show-cmd)'{-n,--show-cmd}'[print the commands instead of running them]' \
        $_py_help_spec '*:part of a spec path:_nvim_functional_specs'
}

_replace_scripts() {
    _arguments '1:old text:' '2:new text:'
}

_notes_setup() {
    _arguments '1:mode:((clean\:"put the placeholders back"))'
}

custom_completion_script _compare_bookmarks scripts/compare_bookmarks.py
custom_completion_script _disk_cleanup disk/disk_cleanup.py
custom_completion_script _merge_passwords scripts/merge_passwords.py
custom_completion_script _generate_files_json files/generate_files_json.py
custom_completion_script _validate_files_json files/validate_files_json.py
custom_completion_script _git_patching files/git_patching.py
custom_completion_script _generate_patches files/generate_patches.sh
custom_completion_script _git_revert_author git_scripts/git_revert_author.py
custom_completion_script _process_restarter process_restarter/process_restarter.py
custom_completion_script _screen_color_monitor process_restarter/screen_color_monitor.py
custom_completion_script _generate_test_fixtures replace/py/generate_test_fixtures.py
custom_completion_script _md_commit_scripts vim/md_commit_check.py vim/md_commit_stamp.py \
    wes/wezterm_md_check.py wes/wezterm_md_stamp.py
custom_completion_script _test_nvim_branch vim/test_nvim_branch.py
custom_completion_script _test_nvim_servers vim/test_nvim_servers.py
custom_completion_script _compare_nvim_functests vim/compare_nvim_functests.py
custom_completion_script _replace_scripts scripts/replace.sh scripts/replace_all_files.sh \
    scripts/replace_simple.sh
custom_completion_script _notes_setup setup/setup{,_grep,_perl,_perl_faster,_sed,_sed_faster}.sh
