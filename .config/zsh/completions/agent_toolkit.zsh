# agent-toolkit ({code_root_dir}/dev/x/agent-toolkit, eai-org's skills and rules for coding agents):
# install.sh (a common name: only the clone's, by its path tail), and the check scripts of two of its
# skills, also through the skill links in ~/.claude/skills. install-opinionated-rules.sh keeps the
# _repos fallback, which reads its loop as it is; lib/auto-update.sh --json is the hook's own.
#
#   ./install.sh <Tab>                   the options (not --rules-dir / --rules-only, which it
#                                        refuses, nor the deprecated no-op --skills-only)
#   ./install.sh --exclude <Tab>         the skills of skills/
#   ./install.sh --include <Tab>         the skills in <agents-dir>/excluded-skills
#   check-skill.sh <Tab>                 a skill dir; check-doc.sh <Tab>: markdown files

# reply = the names in an excluded-skills file (one per line, # comments)
_agent_toolkit_excluded_read() {
    local line
    reply=()
    for line in "${(@f)$(<$1)}"; do
        line=${${line%%\#*}//[[:space:]]/}
        [[ -n $line ]] && reply+=($line)
    done
}

_agent_toolkit_skills() {
    local root=${words[1]:A:h}
    local -a skills=($root/skills/*/SKILL.md(N:h:t))
    _wanted skills expl 'skill' compadd -a skills
}

_agent_toolkit_excluded() {
    local agents=$HOME/.agents i
    for (( i = 2; i < CURRENT; i++ )); do
        [[ $words[i] == --agents-dir ]] && agents=${words[i+1]/#\~/$HOME}
    done
    local file=$agents/excluded-skills
    local -a reply
    [[ -r $file ]] || { _message -e skills "skill excluded before (none in $file)"; return }
    custom_completion_cached "agent-toolkit excluded $file" $file -- _agent_toolkit_excluded_read $file
    _wanted skills expl 'excluded skill' compadd -a reply
}

_agent_toolkit_install() {
    _arguments \
        '--agents-dir[the agent-neutral dir (default ~/.agents)]:dir:_files -/' \
        '--skills-dir[the agent'\''s skills dir (default ~/.claude/skills)]:dir:_files -/' \
        '--force[overwrite real files / dirs and foreign symlinks]' \
        '*--exclude[skip this skill and remove the link to it (remembered)]:skill:_agent_toolkit_skills' \
        '*--include[install a skill again after --exclude]:skill:_agent_toolkit_excluded' \
        '(--auto-update)--no-auto-update[no daily self-update hook (remembered)]' \
        '(--no-auto-update)--auto-update[register the hook again after --no-auto-update]' \
        '(- *)'{-h,--help}'[print the help]'
}
custom_completion_script _agent_toolkit_install agent-toolkit/install.sh

_agent_toolkit_check_skill() {
    _arguments '1:skill dir:_files -/'
}
custom_completion_script _agent_toolkit_check_skill compact-skill-creator/scripts/check-skill.sh

_agent_toolkit_check_doc() {
    _arguments '*:markdown file:_files -g "*.md(-.)"'
}
custom_completion_script _agent_toolkit_check_doc compact-docs-writer/scripts/check-doc.sh
