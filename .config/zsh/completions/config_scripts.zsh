# The test and tool scripts of the nvim and wezterm configs, in ~/.config, in the dotfiles repo and
# in windows_dots ({code_root_dir}/dev/x/windows_dots):
#
#   nvim/tests/run.sh <Tab>                the specs (the end of their file name is enough)
#   nvim/tests/dump.sh -a <Tab>            the configs in ~/.config (NVIM_APPNAME)
#   nvim/tests/parity.sh -s <Tab>          the sections of the baseline on the line
#   wezterm/tests/run.sh -o <Tab>          the spec files; -b the builds
#   wezterm/tests/dump.sh -v <Tab>         the variants; -s the sections of dump.lua
#   wezterm/tests/tools.sh -o <Tab>        the cases
#   wezterm/tools/copy_config.sh, migrate_old_layout.sh
#
# and dots_stamp.sh (bin/my_scripts), the revision stamps of the dirs a PC shares with the dotfiles repo:
#
#   dots_stamp.sh <Tab>                    the items (from its DOTFILES_ITEMS table), then the options
#   dots_stamp.sh nvim --how <Tab>         deploy or collect, as for --prune
#
# The options are read from the scripts (_shargs.zsh); only the values are given here, from the
# files next to the script. gui_windows.py is only for Windows. The PowerShell twin of dots_stamp.sh
# is dots_stamp.ps1 (config_scripts.ps1 in windows_dots), with -Item, -How, ... and -ShowCmd.

# reply = the words of the bash array NAME=(...) in the file $1
_config_scripts_array_read() {
    local line
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line == "$2=("*")" ]] && { reply=(${=${line#*\(}%\)}); return }
    done
}

# _config_scripts_array <description> <NAME>: the values of an array of the script on the line
_config_scripts_array() {
    local -a reply expl
    [[ -r $words[1] ]] || return 1
    custom_completion_cached "bash array $2 $words[1]" $words[1] -- _config_scripts_array_read $words[1] $2
    _wanted values expl $1 compadd -a reply
}

# --- nvim ----------------------------------------------------------------------------------------

_nvim_config_appnames() {
    local -a expl names=(${XDG_CONFIG_HOME:-$HOME/.config}/*/init.(lua|vim)(N:h:t))
    _wanted appnames expl 'config (NVIM_APPNAME)' compadd -- ${(u)names}
}

_nvim_config_specs() {
    local -a expl names=(${words[1]:h}/spec/*_spec.lua(N:t))
    names=(${names%_spec.lua})
    names=(${names:|words})
    _wanted specs expl 'spec' compadd -a names
}

_nvim_config_dump() {
    _sh_argparse '--appname=_nvim_config_appnames' '--out=_files -/' '--settings=_files -g "*.txt"' \
        '--lsp-wait=(5000 10000 20000 60000)' 'out=_files -/'
}

_nvim_config_run() {
    _sh_argparse 'names=_nvim_config_specs' '--spec=_files -g "*_spec.lua"' \
        '--appname=_nvim_config_appnames' '--settings=_files -g "*.txt"' '--jobs=(1 2 4 8)'
}

# reply = the `## ` headings of a dump, without the counts and the text in brackets
_nvim_config_sections_read() {
    reply=(${${(M)${(f)"$(<$1)"}:#\#\# *}#\#\# })
    reply=(${reply%% \(*})
    # these two go on with a path or a sentence
    reply=(${${reply/#settings */settings}/#options */options})
}

# the sections of the first dump on the line (a file, or a dir with a state.txt)
_nvim_config_sections() {
    local word file
    local -a reply=(settings options maps commands autocmds fixture) expl
    for word in ${words[2,-1]}; do
        [[ $word == -* ]] && continue
        _script_completion_path $word 1
        file=$REPLY
        [[ -d $file ]] && file+=/state.txt
        [[ -f $file && -r $file ]] || continue
        custom_completion_cached "nvim dump sections $file" $file -- _nvim_config_sections_read $file
        break
    done
    _wanted sections expl 'section (the start of its heading)' compadd -M 'm:{a-zA-Z}={A-Za-z}' -a reply
}

_nvim_config_parity() {
    local REPLY
    _arguments \
        '(-b --baseline)'{-b,--baseline}'[the baseline dump]:dump file or dir:_files' \
        '(-n --new)'{-n,--new}'[the new dump]:dump file or dir:_files' \
        '(-s --section)'{-s,--section}'[only this section]:section:_nvim_config_sections' \
        '(-d --debug)'{-d,--debug}'[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:baseline (file or dir):_files' \
        '2:new dump (file or dir):_files'
}

custom_completion_script _nvim_config_dump nvim/tests/dump.sh
custom_completion_script _nvim_config_run nvim/tests/run.sh
custom_completion_script _nvim_config_parity nvim/tests/parity.sh

# --- wezterm -------------------------------------------------------------------------------------

typeset -ga _wezterm_config_builds=('--build=_config_scripts_array build BUILD_NAMES')

# reply = the names in section('...') of dump.lua; a name made with string.format up to its (
_wezterm_config_sections_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ "^ *section\(+'([^'(]*[^'( ])" ]] && reply+=($match[1])
    done
}

_wezterm_config_sections() {
    local file=${words[1]:h}/dump.lua
    local -a reply expl
    [[ -r $file ]] || return 1
    custom_completion_cached "wezterm dump sections $file" $file -- _wezterm_config_sections_read $file
    _wanted sections expl 'section (the start of its name)' compadd -a reply
}

# "<file>: <name>" is what the text is looked for in
_wezterm_config_specs() {
    local dir=${words[1]:h}/specs
    local -a expl names=($dir/*_spec.lua(N:t))
    names=(${names%_spec.lua})
    _wanted specs expl 'text in "<spec file>: <name>"' compadd -S ': ' -q -a names
}

# reply = the names of CASES[<name>]=<function>
_wezterm_config_cases_read() {
    reply=(${${${(M)${(f)"$(<$1)"}:#CASES\[*\]=*}#CASES\[}%%\]=*})
}

_wezterm_config_cases() {
    local -a reply expl
    [[ -r $words[1] ]] || return 1
    custom_completion_cached "wezterm tool cases $words[1]" $words[1] -- _wezterm_config_cases_read $words[1]
    _wanted cases expl 'text in the name of a case' compadd -- ${(u)reply%%:*} $reply
}

_wezterm_config_dump() {
    _sh_argparse '--config=_files -g "*.lua"' 'config=_files -g "*.lua"' '--out=_files -/' '--compare=_files -/' \
        '--build=(installed fork wecterm)' '--variant=_config_scripts_array variant VARIANTS' \
        '--section=_wezterm_config_sections'
}

_wezterm_config_run() {
    _sh_argparse $_wezterm_config_builds '--only=_wezterm_config_specs' '--dir=_files -/' 'dir=_files -/'
}

_wezterm_config_gui() { _sh_argparse $_wezterm_config_builds '--out=_files -/' }
_wezterm_config_tools() { _sh_argparse '--only=_wezterm_config_cases' }
_wezterm_config_migrate() { _sh_argparse '--home=_files -/' 'home=_files -/' }

_wezterm_config_copy() {
    _arguments \
        '(-f --from)'{-f,--from}'[the dir to copy from]:from dir:_files -/' \
        '(-t --to)'{-t,--to}'[the dir to copy to]:to dir:_files -/' \
        '(-l --list)'{-l,--list}'[only say which files differ]' \
        '(-v --verbose)'{-v,--verbose}'[name the files]' \
        '(-n --show-cmd)'{-n,--show-cmd}'[print the command instead of running it]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:from dir:_files -/' \
        '2:to dir:_files -/'
}

custom_completion_script _wezterm_config_dump wezterm/tests/dump.sh
custom_completion_script _wezterm_config_run wezterm/tests/run.sh
custom_completion_script _wezterm_config_gui wezterm/tests/gui.sh
custom_completion_script _wezterm_config_tools wezterm/tests/tools.sh
custom_completion_script _wezterm_config_copy wezterm/tools/copy_config.sh
custom_completion_script _wezterm_config_migrate wezterm/tools/migrate_old_layout.sh

# --- dots_stamp ----------------------------------------------------------------------------------

# reply = all and the items of dots_stamp.sh: the first word of each entry of its DOTFILES_ITEMS table
_dots_stamp_items_read() {
    local line in_table='' match mbegin mend
    reply=(all)
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == 'DOTFILES_ITEMS=(' ]]; then
            in_table=1
        elif [[ -n $in_table && $line == ')'* ]]; then
            return
        elif [[ -n $in_table && $line =~ '^ *"([a-z]+) ' ]]; then
            reply+=($match[1])
        fi
    done
}

_dots_stamp_items() {
    local -a reply expl
    [[ -r $words[1] ]] || return 1
    custom_completion_cached "dots_stamp items $words[1]" $words[1] -- _dots_stamp_items_read $words[1]
    _wanted items expl 'dir (item)' compadd -a reply
}

_dots_stamp() {
    _sh_argparse '--item=_dots_stamp_items' 'item=_dots_stamp_items' '--how=(deploy collect)' \
        '--prune=(deploy collect)' '--repo=_files -/' 'repo=_files -/' '--limit=(0 5 20 50)'
}

custom_completion_script _dots_stamp my_scripts/dots_stamp.sh
