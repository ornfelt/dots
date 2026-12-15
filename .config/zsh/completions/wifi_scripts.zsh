# The wifi scripts: wifi_passwords.sh, wifi_preset_add.sh and wifi_preset_list.sh. Only names are
# offered: no helper reads a password or the encrypted presets.
#
#   wifi_preset_add.sh <Tab>        the saved networks and the ones of the last scan

_wifi_ssids() {
    local -a ssids
    ssids=(${${(M)${(f)"$(nmcli -t -f NAME,TYPE connection show 2>/dev/null)"}:#*:802-11-wireless}%:*})
    ssids+=(${(f)"$(nmcli -t -f SSID device wifi list --rescan no 2>/dev/null)"})
    # nmcli -t escapes : and \
    ssids=(${(u)${ssids//\\(#b)(?)/$match[1]}})
    _wanted ssids expl 'network' compadd -- $ssids
}

_wifi_passwords() {
    _arguments '--tsv[tab separated lines without a header, for scripts]'
}

_wifi_preset_add() {
    _arguments \
        '(- *)--import[every saved network with a password]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:network:_wifi_ssids' \
        '2:password (asked when left out):'
}

_wifi_preset_list() {
    _arguments '--ssids[the names only]'
}

custom_completion_script _wifi_passwords my_scripts/wifi_passwords.sh
custom_completion_script _wifi_preset_add my_scripts/wifi_preset_add.sh
custom_completion_script _wifi_preset_list my_scripts/wifi_preset_list.sh
