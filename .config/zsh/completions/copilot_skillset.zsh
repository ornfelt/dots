# The skill tooling in {my_notes_path}/ai/.github/scripts: try_skillset.py (list / check / compare the
# copilot-skills with the installed copies in ~/.copilot/skills) and bootstrap.py (runs one of those
# scripts with Python 3.12+). check_skills.py and scan_secrets.py take no args. The skills' own helper
# scripts (copilot-skills/*/scripts) are run by the agent; the _repos fallback reads their argparse.
#
#   python3 try_skillset.py <Tab>              list check status outdated
#   python3 try_skillset.py status --<Tab>     --local --json --brief
#   python3 bootstrap.py <Tab>                 --which, the scripts of its dir
#   python3 bootstrap.py try_skillset.py <Tab> the script's own args

_copilot_try_skillset() {
    local curcontext=$curcontext state line
    local -A opt_args
    _arguments -C \
        $_py_help_spec \
        '1:command:((list\:"the skills and what they require" check\:"the same as check_skills.py" status\:"the installed skills against the source" outdated\:"is origin/main ahead of this clone"))' \
        '*:: :->args'
    [[ $state == args ]] || return
    case $words[1] in
        list) _arguments $_py_help_spec '--json[print json]' ;;
        check) _arguments $_py_help_spec ;;
        status)
            _arguments $_py_help_spec \
                '*--local=[local skills folder (default ~/.copilot/skills)]:skills folder:_files -/' \
                '--json[print json]' \
                '--brief[print nothing unless something is unshared]' ;;
        outdated)
            _arguments $_py_help_spec \
                '--refresh[fetch now, not the 24h cache]' \
                '--details[show the details]' \
                '--local=[local skills folder (default ~/.copilot/skills)]:skills folder:_files -/' ;;
    esac
}

_copilot_bootstrap() {
    local dir=${${words[1]/#\~/$HOME}:A:h}
    if (( CURRENT == 2 )); then
        local -a scripts=($dir/*.py(N-.:t))
        scripts=(${scripts:#bootstrap.py})
        _describe -t options 'option' '(--which:print\ the\ interpreter\ that\ would\ be\ used --help:print\ the\ help)'
        _wanted scripts expl 'script of scripts/' compadd -a scripts
        [[ $PREFIX == */* ]] && _files -g '*.py(-.)'
        return
    fi
    [[ $words[2] == -* ]] && return
    # the script's own args: as its own line
    local script=$words[2]
    [[ $script == */* ]] || script=$dir/$script
    words=($script "${(@)words[3,-1]}")
    (( CURRENT-- ))
    case ${script:t} in
        try_skillset.py) _copilot_try_skillset ;;
        *) _py_argparse ;;
    esac
}

custom_completion_script _copilot_try_skillset .github/scripts/try_skillset.py
custom_completion_script _copilot_bootstrap .github/scripts/bootstrap.py
