# tmux_sessions.py (.tmux) switches to a tmux session, tmux_kill.py (.tmuxk) kills sessions,
# tmux_saved_session.py shows or restores a tmux-resurrect save, tmux_resurrect_active_panes.sh selects
# the active panes of one again. tmux_vim_nav.sh and tmux-git-branch.sh are run by .tmux.conf.
#
#   tmux_kill.py <Tab>              the sessions

_tmux_session_names() {
    local -a sessions=(${(f)"$(tmux list-sessions -F '#{session_name}:#{session_windows} windows' 2>/dev/null)"})
    (( $#sessions )) || { _message 'session (tmux is not running)'; return 1 }
    _describe -t sessions 'session' sessions
}

_tmux_picker_specs() {
    reply=(
        '--picker=[the picker]:picker:((fzf\:fzf python\:"the built-in one" auto\:"fzf when installed (the default)"))'
        '--no-preview[no preview window]'
        '--no-color[no ANSI colors]'
        '(- *)'{-V,--version}'[print the version]'
        '(- *)'{-h,--help}'[print the help]'
    )
}

_tmux_sessions() {
    local -a reply
    _tmux_picker_specs
    _arguments '(-l --list)'{-l,--list}'[print the sessions]' $reply
}

_tmux_kill() {
    local -a reply
    _tmux_picker_specs
    _arguments '(-y --yes)'{-y,--yes}'[no confirmation]' $reply '*:session:_tmux_session_names'
}

_tmux_saves() {
    local dir
    # -U below offers the saves whatever is typed
    [[ $PREFIX == -* ]] && return 1
    for dir in ${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect $HOME/.tmux/resurrect; do
        [[ -d $dir ]] || continue
        _wanted saves expl 'save file' compadd -o nosort -U -- $dir/*.txt(N.om[1,20])
        break
    done
    _files
}

_tmux_saved_session() {
    local -a modes=(${(s: :)${${(M)${(f)"$(<$words[1])"}:#MODES = *}//[^a-z ]/}})
    _arguments \
        '(-p --path 1)'{-p+,--path=}'[the save file or dir, as the positional]:save:_tmux_saves' \
        "(-m --mode)"{-m+,--mode=}"[what to do]:mode:($modes)" \
        '(-c --client)'{-c+,--client=}'[the tmux client of the popup]:client:' \
        '--color=[colors]:when:(auto always never)' \
        '--show-cmd[print the command only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-p --path)1:save file or dir:_tmux_saves'
}

_tmux_resurrect_active_panes() {
    _arguments \
        '(-p --path 1)'{-p,--path}'[the save file or dir, as the positional]:save:_tmux_saves' \
        '--show-cmd[print the tmux commands only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-p --path)1:save file or dir:_tmux_saves'
}

_tmux_vim_nav() {
    _arguments '1:direction:((h\:left j\:down k\:up l\:right))'
}

_tmux_git_branch() {
    _arguments '1:repo (default .):_files -/'
}

custom_completion_script _tmux_sessions my_scripts/tmux_sessions.py
custom_completion_script _tmux_kill my_scripts/tmux_kill.py
custom_completion_script _tmux_saved_session my_scripts/tmux_saved_session.py
custom_completion_script _tmux_resurrect_active_panes my_scripts/tmux_resurrect_active_panes.sh
custom_completion_script _tmux_vim_nav my_scripts/tmux_vim_nav.sh
custom_completion_script _tmux_git_branch my_scripts/tmux-git-branch.sh
