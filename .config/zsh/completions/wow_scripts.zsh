# The WoW server and client scripts: mangos.sh (.mangos), wow.sh (.wow), mangos_update.sh,
# wow_wtf_fix.sh (.wow_wtf_fix), wow_wtf_update.sh, wow_wtf_sync.sh (.wow_wtf_sync), playermap.sh,
# mpq_server.sh, and run_with_args.sh in {code_root_dir}/dev/wow/my_wow/c++/tbc.
#
#   mangos.sh <Tab>                 the vanilla and tbc servers
#   wow_wtf_sync.sh classic --from <Tab>

_wow_expansions() {
    local -a expansions=('classic:1.12.1 (vanilla)' 'tbc:2.4.3' 'wotlk:3.3.5a')
    _describe -V -t expansions 'expansion' expansions
}

_mangos_server() {
    _arguments '1:server:((vmangos\:"the default (v, vm)" cmangos\:"mangos-classic (c, cm, classic)" cmangos-tbc\:"mangos-tbc (t, tbc)" mangoszero\:"(z, zero, mz)"))'
}

_wow_sh() {
    _arguments '1:client (default\: of the running server):((classic\:"1.12.1 (c)" tbc\:"2.4.3 (t)" wotlk\:"3.3.5a (w)" cata\:"4.3.4"))'
}

_mangos_update() {
    _arguments '1:repo (mangos-<name>):((classic\:"mangos-classic (the default)" tbc\:mangos-tbc))'
}

# the account dirs of the classic install's WTF
_wow_wtf_accounts() {
    local -a accounts=(${wow_classic_dir:-/nonexistent}/WTF/Account/*(N/:t))
    accounts=(${accounts:#SavedVariables})
    _wanted accounts expl 'account' compadd -- $accounts
}

_wow_wtf_fix() {
    if (( ${words[(I)(benilla|cenilla)]} && CURRENT > 2 )); then
        if [[ $PREFIX == -* ]]; then
            _arguments '--debug[print the commands only]' '*: :'
        else
            _word_options 'benilla:into the benilla checkouts' 'cenilla:into cenilla' \
                'account=:the account of the account-wide files::_wow_wtf_accounts'
        fi
        return
    fi
    local -a targets=(
        'wotlk:the 3.3.5a install (the default)' 'tbc:the 2.4.3 install' 'classic:the 1.12.1 install'
        'benilla:from the classic install into benilla' 'cenilla:from the classic install into cenilla'
        'help:print the help'
    )
    (( CURRENT == 2 )) && _describe -V -t targets 'target' targets
}

# the benilla checkouts with a state dir of their own
_wow_wtf_checkouts() {
    local -a names=($code_root_dir/dev/wow/benilla*/benilla-config(N-/:h:t))
    _wanted checkouts expl 'checkout' compadd -- $names
    _files -/
}

_wow_wtf_update() {
    if (( ${words[(I)(benilla|cenilla)]} && CURRENT > 2 )); then
        if [[ $PREFIX == -* ]]; then
            _arguments '--debug[print the commands only]' '*: :'
        else
            local -a options=('account=:the account of the account-wide files::_wow_addons_accounts')
            (( ${words[(I)benilla]} )) && options+=('dir=:this checkout::_wow_wtf_checkouts')
            _word_options $options
        fi
        return
    fi
    local -a targets=(
        'wotlk:from the 3.3.5a install (the default)' 'tbc:from the 2.4.3 install'
        'classic:from the 1.12.1 install' 'benilla:from a benilla checkout into classic'
        'cenilla:from cenilla into classic' 'help:print the help'
    )
    (( CURRENT == 2 )) && _describe -V -t targets 'source' targets
}

# the account dirs of wow_addons' classic WTF
_wow_addons_accounts() {
    local -a accounts=($code_root_dir/dev/wow/wow_addons/classic/WTF/Account/*(N/:t))
    accounts=(${accounts:#SavedVariables})
    _wanted accounts expl 'account' compadd -- $accounts
}

_wow_wtf_servers() {
    local -a servers=('vmangos:(vm)' 'cmangos:(cm)' 'mangoszero:(zero, mz)')
    (( ${words[(I)wotlk]} )) && servers=('acore:azerothcore (ac)' 'tcore:trinitycore (tc)')
    _describe -V -t accounts 'account' servers
}

_wow_wtf_sync_first() {
    local -a versions=('classic:the 1.12.1 install (the default)' 'wotlk:the 3.3.5a install')
    _describe -V -t versions 'version' versions
}

_wow_wtf_sync() {
    _arguments \
        '(-f --from)'{-f,--from}'[copy from this account]:account:_wow_wtf_servers' \
        '(-t --to)'{-t,--to}'[copy to these accounts, comma separated]:accounts:_sequence _wow_wtf_servers' \
        '(-d --wow-dir)'{-d,--wow-dir}'[another install]:install:_files -/' \
        '(--debug --dry-run)'{--debug,--dry-run}'[print the commands only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:version:_wow_wtf_sync_first' \
        '2:from account:_wow_wtf_servers' \
        '3:install:_files -/'
}

_playermap() {
    _arguments \
        '--show-cmd[print the command only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:server:((acore\:azerothcore tcore\:trinitycore cmangos\:"mangos-classic (classic)" cmangos-tbc\:"mangos-tbc (tbc)" vmangos\:"(vanilla)" mangoszero\:"(zero)"))' \
        '2:language:((py\:"Python (the default)" js\:JavaScript ts\:TypeScript php\:"PHP (acore, tcore)"))'
}

_mpq_server_arg() {
    local -a languages=('py:Python (the default)' 'js:JavaScript')
    (( ${words[(I)(classic|vanilla|tbc|bc|wotlk|wrath)]} )) || _wow_expansions
    (( ${words[(I)(py|js)]} )) || _describe -V -t languages 'language' languages
}

_mpq_server() {
    _arguments \
        '--localhost[listen on localhost only]' \
        '--show-cmd[print the commands only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '*:expansion or language:_mpq_server_arg'
}

_run_with_args() {
    _arguments '1:any argument:((print\:"print the command only"))'
}

custom_completion_script _mangos_server my_scripts/mangos.sh
custom_completion_script _wow_sh my_scripts/wow.sh
custom_completion_script _mangos_update my_scripts/2025/mangos_update.sh
custom_completion_script _wow_wtf_fix my_scripts/2025/wow_wtf_fix.sh
custom_completion_script _wow_wtf_update my_scripts/2025/wow_wtf_update.sh
custom_completion_script _wow_wtf_sync my_scripts/2025/wow_wtf_sync.sh
custom_completion_script _playermap my_scripts/playermap.sh
custom_completion_script _mpq_server my_scripts/mpq_server.sh
custom_completion_script _run_with_args c++/tbc/run_with_args.sh
