# The clone / pull helpers in {my_notes_path}/repos, run by hand in that dir (the .ps1 twins are
# Windows'). get_repos.sh, update.sh and dir_check.sh read a dir word (any case); the scripts in
# general/ take the dir to work in:
#
#   ./get_repos.sh <Tab>                 code, dev, wow, other (none: code, dev and dev/wow)
#   ./update.sh <Tab>, ./dir_check.sh    other
#   bash general/get.sh <Tab>            the script's own defaultTargetDir lines (most commented out)
#                                        that exist here, then any dir
#   ./run_all.sh <Tab>                   the same (run in general/)
#
# git_reset.sh, find_links.sh, joja/get.sh and suckless/get_suckless.sh take no args.

_notes_repos_get_repos() {
    _arguments '1:repos.txt to clone or pull (none for all three):((code\:"code/repos.txt" dev\:"dev/repos.txt" wow\:"dev/wow/repos.txt, without section dirs" other\:"only the name\: url entries of all three, then empty dirs removed"))'
}

_notes_repos_other() {
    _arguments '1:which repos:((other\:"the other/ tree (also when the cwd path has other in it)"))'
}

# reply = the existing dirs of the defaultTargetDir lines in the script $1 ($HOME, $my_notes_path and
# $code_root_dir expanded; nothing of the line is run)
_notes_repos_dirs_read() {
    local line dir match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^[#[:space:]]*defaultTargetDir[[:space:]]*=[[:space:]]*"([^"]+)"' ]] || continue
        dir=${match[1]//\$\{HOME\}/$HOME}
        dir=${dir//\$HOME/$HOME}
        dir=${dir//\$my_notes_path/$my_notes_path}
        dir=${dir//\$code_root_dir/${code_root_dir%/}}
        [[ $dir != *\$* && -d $dir ]] && reply+=($dir)
    done
}

_notes_repos_target_dir() {
    local script=${words[1]/#\~/$HOME}
    local -a reply
    if [[ -f $script ]]; then
        custom_completion_cached "notes repos dirs ${script:A}" $script -- _notes_repos_dirs_read $script
    fi
    (( $#reply )) && _wanted known expl 'target dir of the script' compadd -a reply
    _files -/
}

_notes_repos_general() {
    _arguments '1:dir to work in (none for the uncommented defaultTargetDir): _notes_repos_target_dir'
}

custom_completion_script _notes_repos_get_repos repos/get_repos.sh
custom_completion_script _notes_repos_other repos/update.sh repos/dir_check.sh
custom_completion_script _notes_repos_general repos/general/clean_dirs.sh repos/general/generate_readme.sh \
    repos/general/get.sh repos/general/remove_git_dirs.sh repos/general/run_all.sh
