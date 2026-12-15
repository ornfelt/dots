# git_push.sh (.git_push), git_pull.sh (.git_pull), git_status.sh (.git_status) and git_check.sh
# (.git_check): push, pull and check the repos with a token from the environment; copy_git_msg.sh
# (.copy_git_msg).
#
#   git_check.sh <Tab>              the categories, then dirs

_git_push_sh() {
    _arguments \
        '(-d --diff)'{-d,--diff}'[write and commit the diff files of the repo first]' \
        '(-o --output-only)'{-o,--output-only}'[print the commands only]' \
        '(- *)'{-h,--help}'[print the help]'
}

_git_status_sh() {
    _arguments \
        '(-o --output-only)'{-o,--output-only}'[print the suggested command only]' \
        '(- *)'{-h,--help}'[print the help]'
}

_git_pull_sh() {
    _arguments \
        '(- *)'{-h,--help}'[print the help]' \
        '1:any argument:((print\:"print the command only" help\:"print the help"))'
}

_git_check_targets() {
    local -a categories=(
        'all:everything (the default)' 'wow:servers, cores and tools' 'wm:window managers and bars'
        'term:terminals (terminal)' 'dots:wm, term, dmenu and the dotfiles' 'other:the rest (x)'
        'config:every repo in ~/.config'
    )
    _describe -V -t categories 'category' categories
    _files -/
}

_git_check() {
    _arguments -s \
        '-n[do not fetch first]' \
        '(-q)-a[the clean repos too (the default)]' \
        '(-a)-q[only repos with something to do]' \
        '(-p --pull)'{-p,--pull}'[pull the repos that are only behind, without asking]' \
        '(-l --list)'{-l,--list}'[print the repos only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '*:category or dir:_git_check_targets'
}

_copy_git_msg() {
    _arguments '1:any argument:((print\:"print the command only"))'
}

custom_completion_script _git_push_sh my_scripts/git_push.sh
custom_completion_script _git_pull_sh my_scripts/git_pull.sh
custom_completion_script _git_status_sh my_scripts/git_status.sh
custom_completion_script _git_check my_scripts/git_check.sh
custom_completion_script _copy_git_msg my_scripts/2025/copy_git_msg.sh
