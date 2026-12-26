# apply_patches.sh ({code_root_dir}/dev/wow/azerothcore_lua_scripts/patches): puts the local fixes back
# after repos/general/run_all.sh has cloned the repos again. The .ps1 twin has PowerShell's names for the
# options (-DryRun, -Reverse, -ShowCmd).
#
#   ./patches/apply_patches.sh <Tab>    the patches beside the script (lua/lua-battlepass, ...), any number
#   ./patches/apply_patches.sh -<Tab>   the options

typeset -g _acore_lua_patches_script=patches/apply_patches.sh

_acore_lua_patches_names() {
    [[ $PREFIX == -* ]] && return 1
    local REPLY
    _script_completion_path $words[1]
    local dir=${REPLY:h}
    local -a names=($dir/*/*.patch(N:r))
    names=(${names#$dir/})
    names=(${names:|words})
    _wanted patches expl 'patch' compadd -M 'm:{a-zA-Z}={A-Za-z} l:|=* r:|=*' -a names
}

_acore_lua_patches() {
    _arguments \
        '(-n --dry-run)'{-n,--dry-run}'[only show what would happen]' \
        '(-R --reverse)'{-R,--reverse}'[take the fixes out again]' \
        '--show-cmd[print the git commands instead of running them]' \
        '(- *)'{-h,--help}'[show the help]' \
        '*:patch:_acore_lua_patches_names'
}

custom_completion_script _acore_lua_patches $_acore_lua_patches_script
